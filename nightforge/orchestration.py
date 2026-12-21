"""Bounded jobs, private working copies and operational reports."""

import copy
import itertools
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from pathlib import Path

from .agents import prepare
from .core import Error, authorized, key, now, read, require, save, snapshot
from .evidence import copy_tree, paths
from .runner import verify


def totals(t):
    agents = t["agents"]
    return dict(
        seconds=round(sum(x.get("duration", 0) for x in agents + t["runs"]), 3),
    )


def briefing(s):
    from .cli import status

    tasks = [dict(t, status=status(s, t)) for t in s.tasks()]
    return dict(
        project=s.root.name,
        at=now(),
        work=[
            dict(
                id=t["id"],
                objective=t["objective"],
                status=t["status"],
                waiting=[
                    d
                    for d in t.get("depends_on", [])
                    if s.task(d)["status"] != "finished"
                ],
                **totals(t),
            )
            for t in tasks
        ],
        decisions=[
            t["id"]
            for t in tasks
            if t["status"]
            in ("draft", "verified", "ready_for_human", "blocked", "changes_requested")
        ],
        failures=[
            dict(task=t["id"], check=r["check"], result=r["status"])
            for t in tasks
            for r in t["runs"]
            if r["status"] != "pass"
        ],
        workers=[read(p) for p in (s.base / "batches").glob("*/summary.json")],
    )


def assess(s, t, path):

    from .runner import fresh

    authorized(s, t)
    require(
        s.data["level"] >= 1 and t["status"] == "verified" and fresh(s, t),
        "Verify current files first",
    )
    obj = read(path)
    require(
        isinstance(obj, dict)
        and obj.get("verdict") in ("accept", "revise")
        and isinstance(obj.get("note"), str)
        and obj["note"].strip(),
        "Invalid review",
    )
    t["reviews"].append(
        dict(author="imported", at=now(), verdict=obj["verdict"], note=obj["note"])
    )
    if obj["verdict"] == "revise":
        t["status"] = "changes_requested"
    s.store(t)
    return obj


def worker(s, t, base):
    child = copy.copy(s)
    child.base = base / t["id"]
    child.root = child.base / "source"
    child.profile = child.base / "profile.json"
    child.data = copy.deepcopy(s.data)
    child.data["root"] = str(child.root)
    child.data["origin"] = str(s.root)
    child.data["parent_task"] = t["id"]
    try:
        hashes = copy_tree(s.root, child.root)
        child.write()
        child.store(t)
        for dep in t.get("depends_on", []):
            child.store(s.task(dep))
        save(child.base / "original.json", hashes)
        result = prepare(child, t)
        from .core import digest

        after = {
            str(p.relative_to(child.root)): digest(p.read_bytes())
            for p in paths(child.root)
            if p.is_file()
            and not p.is_symlink()
            and p.resolve().is_relative_to(child.root)
        }
        return dict(
            task=t["id"],
            directory=str(child.root),
            status=result["status"],
            handoff=result["path"],
            files=sorted(
                k for k in set(hashes) | set(after) if hashes.get(k) != after.get(k)
            ),
            usage=totals(t),
        )
    except (Error, OSError, ValueError) as exc:
        return dict(
            task=t["id"],
            directory=str(child.root),
            status="blocked",
            files=[],
            reason=str(exc),
        )


def parallel(s, ids, jobs):
    require(
        s.data["level"] >= 3 and 1 <= jobs <= 4 and len(set(ids)) == len(ids) <= 8,
        "Select 1–8 distinct tasks and 1–4 workers at level 3+",
    )
    tasks = [s.task(name) for name in ids]
    head = snapshot(s.root)
    for t in tasks:
        authorized(s, t)
        require(
            t["status"] == "approved"
            and t["baseline"] == head
            and t["kind"] not in ("audit", "release"),
            "Approve each task on the current baseline",
        )
        for spec in t["commands"].values():
            require(
                not Path(spec["argv"][0]).is_relative_to(s.root),
                "Use an external executable for parallel checks",
            )
    base = s.base / "batches" / uuid.uuid4().hex
    originals = copy.deepcopy(tasks)
    for t in tasks:
        t["status"] = "working_copy"
        t["batch"] = str(base)
        s.store(t)
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        results = list(pool.map(lambda t: worker(s, t, base), originals))
    conflicts = [
        {
            "tasks": [a["task"], b["task"]],
            "paths": sorted(set(a["files"]) & set(b["files"])),
        }
        for a, b in itertools.combinations(results, 2)
        if set(a["files"]) & set(b["files"])
    ]
    status = (
        "pass"
        if not conflicts
        and all(r["status"] == "handoff_ready" for r in results)
        and snapshot(s.root) == head
        else "blocked"
    )
    summary = dict(at=now(), status=status, results=results, conflicts=conflicts)
    save(base / "summary.json", summary)
    return summary


def routine(s, a):
    require(a.every >= 1 and a.every <= 525600, "Use 1–525600 minutes")
    if a.task:
        t = s.task(a.task)
        authorized(s, t)
        require(
            all(spec.get("image") for spec in t["commands"].values()),
            "Scheduled checks require offline Docker images",
        )
        require(t["kind"] == "audit", "Recurring execution requires an audit task")
    item = dict(
        task=a.task,
        approval=t["approval"] if a.task else None,
        interval=a.every,
        next=now(),
        snapshot=snapshot(s.root) if a.task else None,
    )
    s.data.setdefault("routines", {})[key(a.name)] = item
    s.write()
    return item


def due(s):
    for name, item in s.data.get("routines", {}).items():
        if datetime.fromisoformat(item["next"]) > datetime.now(UTC):
            continue
        item["next"] = (
            datetime.now(UTC) + timedelta(minutes=item["interval"])
        ).isoformat()
        s.write()
        if item["task"]:
            t = s.task(item["task"])
            require(
                t["approval"] == item["approval"]
                and snapshot(s.root) == item["snapshot"],
                "Re-register routine after approval or source change",
            )
            require(
                all(spec.get("image") for spec in t["commands"].values()),
                "Scheduled checks require offline Docker images",
            )
            verify(s, t)
            result = dict(
                status="pass" if t["status"] == "verified" else "blocked", routine=name
            )
        else:
            report = briefing(s)
            path = s.base / "briefings" / (uuid.uuid4().hex + ".json")
            save(path, report)
            result = dict(status="pass", routine=name, report=str(path))
        return result
    return {"status": "idle"}


def rescan(s, t):
    from .core import digest

    require("batch" in t, "No batch for this task")
    base = Path(t["batch"])
    require(base.resolve().parent == s.base / "batches", "Invalid batch")
    summary = read(base / "summary.json")
    owners = {}
    for job in summary["results"]:
        folder = base / key(job["task"])
        root = folder / "source"
        require(
            root.resolve() == root and root.is_dir(), "Missing or unsafe working copy"
        )
        before = read(folder / "original.json")
        after = {}
        for p in paths(root):
            require(
                not p.is_symlink() and p.resolve().is_relative_to(root),
                "Invalid worker path",
            )
            if p.is_file():
                after[str(p.relative_to(root))] = digest(p.read_bytes())
        job["files"] = sorted(
            k for k in set(before) | set(after) if before.get(k) != after.get(k)
        )
        for name in job["files"]:
            owners.setdefault(name, []).append(job["task"])
    return dict(
        results=summary["results"],
        overlaps={k: v for k, v in owners.items() if len(v) > 1},
    )
