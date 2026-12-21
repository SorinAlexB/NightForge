"""One project per invocation. Execution requires explicit local approval."""

import argparse
import os
import subprocess
import sys
import uuid
from pathlib import Path

from . import core as c
from . import evidence as ev
from .agents import ROUTES, handoff, pin, prepare, prompt, report
from .bridge import issue
from .queue import enqueue, tick
from .runner import fresh, review, verify


def parser():
    p = argparse.ArgumentParser(prog="nightforge")
    p.add_argument(
        "-C", "--project", default=".", help="project directory (default current)"
    )
    sub = p.add_subparsers(dest="op", required=True)

    def command(name, help):
        return sub.add_parser(name, help=help)

    command("setup", "Start the local project wizard")
    command("policy", "Show subscription safeguards without connecting to a provider")
    for name in ("start", "onboard"):
        x = command(
            name,
            "Register project and "
            + ("capture an idea" if name == "start" else "discover possible checks"),
        )
        x.add_argument("path", nargs="?")
        if name == "start":
            x.add_argument("--idea", required=True)
    command("brief", "Update the planning brief").add_argument("text")
    command("profile", "Inspect private project configuration")
    x = command("check", "Approve a local command, with arguments after --")
    x.add_argument("--image", help="Local Docker image for isolated execution")
    x.add_argument("--cwd", default=".")
    x.add_argument("name")
    x.add_argument("argv", nargs=argparse.REMAINDER)
    command("level", "Set maximum agent autonomy").add_argument(
        "number", type=int, choices=range(5)
    )
    x = command("pstack", "Pin reviewed skill files, or use off")
    x.add_argument("path")
    x.add_argument(
        "--inline",
        action="store_true",
        help="Include reviewed skill text in provider prompts",
    )
    command("learn", "Record an owner-reviewed project lesson").add_argument("text")
    x = command("task", "Create or inspect tasks").add_subparsers(
        dest="verb", required=True
    )
    x.add_parser("create").add_argument("--file", type=Path, required=True)
    imp = x.add_parser("import-issue", help="Read one GitHub issue as a draft via gh")
    imp.add_argument("--repo", required=True)
    imp.add_argument("--number", required=True, type=int)
    x.add_parser("list")
    for name, help in [
        ("approve", "Approve a draft or renew the attempt budget"),
        ("verify", "Run approved checks"),
        ("evidence", "Inspect recorded results"),
        ("review", "Record a human review"),
        ("finish", "Confirm accepted work locally"),
        ("cancel", "Stop future execution"),
        ("export", "Summarize for a coordinator without raw logs"),
        ("run", "Prepare the next local handoff without sending it"),
    ]:
        x = command(name, help)
        if name == "evidence":
            x.add_argument("verb", choices=["show"])
        x.add_argument("--task", required=True)
        if name == "verify":
            x.add_argument("--check")
        if name == "review":
            x.add_argument("verdict", choices=["accept", "revise"])
            x.add_argument("--by", required=True)
            x.add_argument("--note", required=True)
    for name in ("prompt", "codex"):
        x = command(
            name,
            "Print a handoff"
            if name == "prompt"
            else "Save a private prompt for manual use in Codex",
        )
        x.add_argument("role", choices=["plan", "implement", "review"])
        x.add_argument("--task")
    command("report", "Summarize project progress and stale results")
    command("tick", "Claim at most one due job")
    x = command("schedule", "Queue an approved implementation once")
    x.add_argument("--task", required=True)
    x.add_argument("--at", required=True)
    from .operations import extend

    extend(command)
    return p


def status(s, t):
    state = t["status"]
    if state in ("verified", "ready_for_human") and (
        c.checks(s, t) != t["commands"] or not fresh(s, t)
    ):
        return "stale"
    return state


def dispatch(s, a):
    op = a.op
    d = s.data
    if op in ("start", "onboard"):
        if op == "start":
            c.require(
                a.idea.strip() and not d.get("idea"),
                "Supply a new idea once per project",
            )
            d["idea"] = a.idea
        s.onboard()
        return dict(profile=str(s.profile), **d)
    c.require(s.profile.exists(), "Run start or onboard first")
    from .operations import operate

    result = operate(s, a)
    if result is not None:
        return result
    if op == "tick":
        c.running()
    if op == "tick":
        return tick(s)
    if op == "schedule":
        return enqueue(s, s.task(a.task), a.at)
    if op == "profile":
        return d
    if op == "brief":
        c.require(a.text.strip(), "Empty brief")
        d["idea"] = a.text
    elif op == "check":
        folder = (s.root / a.cwd).resolve(strict=True)
        c.require(
            folder.is_dir() and folder.is_relative_to(s.root), "Invalid check directory"
        )
        if a.image:
            c.require(a.argv and all(a.argv), "Supply container command")
            d["checks"][c.key(a.name)] = dict(
                image=a.image, argv=a.argv, cwd=str(folder.relative_to(s.root))
            )
        else:
            d["checks"][c.key(a.name)] = dict(
                argv=c.approved_command(a.argv), cwd=str(folder.relative_to(s.root))
            )
    elif op == "level":
        d["level"] = a.number
    elif op == "learn":
        c.require(a.text.strip(), "Empty lesson")
        d["lessons"].append({"at": c.now(), "text": a.text})
    elif op == "pstack":
        d["inline_skills"] = a.inline and a.path != "off"
        if a.path == "off":
            d.pop("pstack", None)
        else:
            d["pstack"] = pin(a.path)
    else:
        return task_op(s, a)
    s.write()
    return d


def task_op(s, a):
    op = a.op
    if op == "task" and a.verb != "list":
        source = None
        if a.verb == "create":
            obj = c.read(a.file)
        else:
            obj, source = issue(a.repo, a.number)
        c.require(isinstance(obj, dict), "Expected task JSON")
        kind = obj.setdefault("kind", "feature")
        c.require(
            isinstance(kind, str) and kind in ROUTES,
            "Choose kind from " + ", ".join(ROUTES),
        )
        t = c.create(s, obj)
        if source:
            t["source"] = source
            s.store(t)
        return t
    if op in ("task", "report"):
        tasks = s.tasks()
        if op == "task":
            return [
                dict(id=t["id"], objective=t["objective"], status=status(s, t))
                for t in tasks
            ]
        runs = [r for t in tasks for r in t["runs"]]
        return dict(
            tasks={t["id"]: status(s, t) for t in tasks},
            checks=len(runs),
            passed=sum(r["status"] == "pass" for r in runs),
            seconds=sum(r.get("duration", 0) for r in runs),
            lessons=len(s.data["lessons"]),
        )
    if op in ("prompt", "codex"):
        c.require(a.role == "plan" or a.task, "Supply --task")
        t = s.task(a.task) if a.task else None
        if a.role == "implement":
            c.authorized(s, t)
        if op == "prompt":
            return prompt(s, a.role, t)
        c.require(s.data["level"] >= 1, "Agents disabled")
        return handoff(s, a.role, t)
    t = s.task(a.task)
    if op == "evidence":
        return dict(t, status=status(s, t))
    if op == "export":
        return dict(report(t), status=status(s, t))
    if op == "run":
        return prepare(s, t)
    if op == "verify":
        results = verify(s, t, a.check)
        return dict(
            status="pass" if all(r["status"] == "pass" for r in results) else "blocked",
            task_status=t["status"],
            results=results,
        )
    c.require(t["status"] not in ("finished", "cancelled"), "Task closed")
    if op == "approve":
        t["guard"] = ev.guard(s)
        t.update(
            status="approved",
            approval=uuid.uuid4().hex,
            commands=c.checks(s, t),
            baseline=c.snapshot(s.root),
        )
        t.setdefault("approvals", []).append(
            dict(
                at=c.now(),
                id=t["approval"],
                commands=t["commands"],
                baseline=t["baseline"],
            )
        )
    elif op == "review":
        review(s, t, a.verdict, a.note, a.by)
    elif op == "cancel":
        t["status"] = "cancelled"
    elif op == "finish":
        c.require(
            status(s, t) == "ready_for_human"
            and t["reviewed"] == c.snapshot(s.root)["fingerprint"],
            "Fresh accepted review required",
        )
        t.update(status="finished", finished=c.now())
    s.store(t)
    return t


def main():
    a = parser().parse_args()
    old = os.umask(0o077)
    try:
        if a.op in ("setup", "policy"):
            from .setup import POLICY, setup

            print(c.dump(setup() if a.op == "setup" else POLICY))
            return 0
        if a.op in ("stop", "resume"):
            flag = c.home_path() / "STOP"
            if a.op == "stop":
                c.save(flag, {"at": c.now()})
            else:
                flag.unlink(missing_ok=True)
            print(c.dump({"paused": flag.exists()}))
            return 0
        path = (
            Path(getattr(a, "path", None) or a.project)
            if a.op in ("start", "onboard")
            else Path(a.project)
        )
        if a.op == "start":
            c.require(a.idea.strip(), "Empty idea")
            path.expanduser().mkdir(parents=True, exist_ok=True)
            c.require(
                c.root_of(path) == path.expanduser().resolve(),
                "Start at repository root",
            )
        s = c.Session(path)
        try:
            result = dispatch(s, a)
        finally:
            s.lock.close()
        print(result if isinstance(result, str) else c.dump(result))
        if a.op in ("codex", "run", "verify", "tick", "parallel") and result[
            "status"
        ] not in (
            "pass",
            "idle",
            "handoff_ready",
        ):
            return 1
        return 0
    except KeyboardInterrupt:
        print("Interrupted. Inspect task evidence before retrying.", file=sys.stderr)
        return 130
    except (EOFError, OSError, c.Error, ValueError, subprocess.SubprocessError) as e:
        print(f"nightforge: {e}", file=sys.stderr)
        return 2
    finally:
        os.umask(old)
