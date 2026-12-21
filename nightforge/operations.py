"""Optional higher-level operator commands."""

import argparse
import math

from . import core as c
from . import evidence as ev
from . import insights as ins
from . import orchestration as jobs


def extend(command):
    for name, help in [
        ("stop", "Pause execution across this state directory"),
        ("resume", "Clear the global pause"),
        ("findings", "Inspect regression candidates"),
        ("briefing", "Summarize outstanding decisions and resource use"),
        ("dashboard", "Serve a private local dashboard until interrupted"),
    ]:
        command(name, help)
    command("clear-budget", "Remove this project’s Codex usage thresholds")
    x = command("plan", "Turn a brief into proposed milestones")
    for arg in ("user", "outcome", "constraint"):
        x.add_argument("--" + arg)
    for arg in ("step", "check"):
        x.add_argument("--" + arg, action="append")
    x.add_argument("--prefix", default="M")
    x.add_argument("--create", action="store_true")
    command(
        "scaffold", "Create a minimal, executable starter in an empty directory"
    ).add_argument("stack", choices=["python", "node"])
    x = command("share", "Write an explicit shared lesson")
    x.add_argument("name")
    x.add_argument("text")
    x = command("recall", "Rank matching lessons")
    x.add_argument("query", nargs="?", default="")
    x.add_argument("--shared", action="store_true")
    command("analyze", "Map local imports and affected callers").add_argument("--focus")
    command("protect", "Add a root-relative check protection glob").add_argument(
        "pattern"
    )
    command("checkpoint", "Save a private recovery copy").add_argument("name")
    x = command("restore", "Restore a checkpoint to a new directory")
    x.add_argument("name")
    x.add_argument("destination")
    x = command("attach", "Archive runtime evidence")
    x.add_argument("--task", required=True)
    choice = x.add_mutually_exclusive_group(required=True)
    choice.add_argument("--file")
    choice.add_argument("--patch", action="store_true")
    command("reviewer", "Configure a trusted review CLI or off").add_argument(
        "argv", nargs=argparse.REMAINDER
    )
    command("assess", "Request an advisory structured review").add_argument(
        "--task", required=True
    )
    x = command(
        "budget",
        "Set per-task agent launch thresholds. Rates are USD per million tokens.",
    )
    for name in ("input", "output", "usd", "tokens", "seconds"):
        x.add_argument("--" + name, type=float, required=True)
    x = command("parallel", "Implement approved tasks in separate private copies")
    x.add_argument("ids", nargs="+")
    x.add_argument("--jobs", default=2, type=int)
    x = command("routine", "Register a recurring briefing or audit")
    x.add_argument("name")
    x.add_argument("--every", type=int, required=True, help="Interval in minutes")
    x.add_argument("--task")
    command("unschedule", "Remove a recurring routine").add_argument("name")


def operate(s, a):
    op = a.op
    if op == "plan":
        return ins.plan(s, a)
    if op == "scaffold":
        return ins.scaffold(s, a.stack)
    if op == "recall":
        return ins.memory(s, a.query, a.shared)
    if op == "share":
        return ins.share(s, a.name, a.text)
    if op == "analyze":
        return ins.graph(s, a.focus)
    if op == "findings":
        return ins.findings(s)
    if op == "checkpoint":
        return ev.checkpoint(s, c.key(a.name))
    if op == "restore":
        return ev.restore(s, c.key(a.name), a.destination)
    if op == "attach":
        t = s.task(a.task)
        c.require(
            t.get("approval") and t["status"] not in ("finished", "cancelled"),
            "Approve an open task first",
        )
        return ev.patch_file(s, t) if a.patch else ev.attach(s, t, a.file)
    if op == "parallel":
        return jobs.parallel(s, a.ids, a.jobs)
    if op == "routine":
        return jobs.routine(s, a)
    if op == "assess":
        return jobs.assess(s, s.task(a.task))
    if op == "briefing":
        return jobs.briefing(s)
    if op == "dashboard":
        from .dashboard import serve

        return serve(s)
    if op == "clear-budget":
        s.data.pop("budget", None)
    elif op == "protect":
        s.data.setdefault("protect", []).append(a.pattern)
    elif op == "unschedule":
        c.require(a.name in s.data.get("routines", {}), "Routine missing")
        del s.data["routines"][a.name]
    elif op == "budget":
        c.require(
            not s.data.get("reviewer"), "Use reviewer off before setting Codex budgets"
        )
        budget = {
            k: getattr(a, k) for k in ("input", "output", "usd", "tokens", "seconds")
        }
        c.require(
            all(math.isfinite(x) and x > 0 for x in budget.values()),
            "Use positive finite limits",
        )
        s.data["budget"] = budget
    elif op == "reviewer":
        if a.argv == ["off"]:
            s.data.pop("reviewer", None)
        else:
            c.require(
                not s.data.get("budget"),
                "External reviewer is unmetered. Use the Codex reviewer for budgeted work.",
            )
            s.data["reviewer"] = c.approved_command(a.argv)
    else:
        return None
    s.write()
    return s.data
