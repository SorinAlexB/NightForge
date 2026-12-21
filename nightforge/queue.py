"""One-shot jobs invoked by an external scheduler. No polling daemon."""

from datetime import datetime, timezone

from .agents import prepare
from .core import authorized, now, require, snapshot


def enqueue(s, t, when):
    authorized(s, t)
    require(s.data["level"] == 4, "Scheduled work requires level 4")
    require(
        t["status"] == "approved" and t["kind"] not in ("audit", "release"),
        "Queue approved implementation tasks only",
    )
    due = datetime.fromisoformat(when)
    require(due.tzinfo is not None, "Use a timezone offset")
    t["job"] = {"due": due.isoformat(), "snapshot": snapshot(s.root), "claimed": None}
    t["status"] = "queued"
    s.store(t)
    return t["job"]


def tick(s):
    require(s.data["level"] == 4, "Scheduler disabled")
    for t in s.tasks():
        if t["status"] != "queued":
            continue
        job = t["job"]
        if datetime.fromisoformat(job["due"]) > datetime.now(timezone.utc):
            continue
        t["status"] = "approved"
        job["claimed"] = now()
        if job["snapshot"] != snapshot(s.root):
            t["status"] = "blocked"
            s.store(t)
            return {"status": "blocked", "task": t["id"], "reason": "Project changed"}
        s.store(t)
        return dict(
            task=t["id"], result=(result := prepare(s, t)), status=result["status"]
        )
    from .orchestration import due

    return due(s)
