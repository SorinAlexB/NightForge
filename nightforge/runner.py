"""Bounded subprocesses, evidence and review gates."""

import os
import re
import selectors
import signal
import subprocess
import time
import uuid

from .core import Error, authorized, home_path, now, require, running, snapshot
from .evidence import changed, container_command


def redact(text):
    text = re.sub(
        r"(?i)((?:password|secret|token|api[_-]?key|authorization)\s*[:=]\s*).+",
        r"\1[redacted]",
        text,
    )
    return re.sub(r"(?:gh[pousr]_|github_pat_|sk-)[\w-]{10,}", "[redacted]", text)


def execute(s, cmd, timeout, stdin=None, folder="."):
    running()
    start = time.monotonic()
    env = {
        k: v
        for k, v in os.environ.items()
        if k
        in ("PATH", "HOME", "TMPDIR", "LANG", "LC_ALL", "VIRTUAL_ENV", "SYSTEMROOT")
    }
    env.update(PYTHONDONTWRITEBYTECODE="1", CI="true", GIT_TERMINAL_PROMPT="0")
    cwd = (s.root / folder).resolve(strict=True)
    require(cwd.is_relative_to(s.root), "Check outside project")
    record = dict(
        start=now(),
        cwd=str(cwd),
        argv=cmd,
        timeout_seconds=timeout,
        status="not_run",
        exit_code=None,
    )
    log = s.base / "logs" / (uuid.uuid4().hex + ".txt")
    log.parent.mkdir(exist_ok=True)
    data = bytearray()
    truncated = False
    try:
        p = subprocess.Popen(
            cmd,
            cwd=cwd,
            env=env,
            stdin=stdin or subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
    except OSError as e:
        data.extend(str(e).encode())
    else:
        try:
            with selectors.DefaultSelector() as selector:
                selector.register(p.stdout, selectors.EVENT_READ)
                while True:
                    left = timeout - (time.monotonic() - start)
                    if (home_path() / "STOP").exists():
                        raise InterruptedError
                    if left <= 0:
                        raise subprocess.TimeoutExpired(cmd, timeout)
                    if not selector.select(min(0.25, left)):
                        continue
                    chunk = os.read(p.stdout.fileno(), 65536)
                    if not chunk:
                        break
                    space = 1048576 - len(data)
                    data.extend(chunk[:space])
                    truncated |= len(chunk) > space
                while p.poll() is None:
                    if (home_path() / "STOP").exists():
                        raise InterruptedError
                    if time.monotonic() - start >= timeout:
                        raise subprocess.TimeoutExpired(cmd, timeout)
                    time.sleep(0.02)
                code = p.returncode
                record.update(exit_code=code, status="pass" if code == 0 else "fail")
        except InterruptedError:
            record["status"] = "stopped"
        except subprocess.TimeoutExpired:
            record["status"] = "timeout"
        finally:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            p.wait()
            p.stdout.close()
    output = redact(data.decode(errors="replace"))
    log.write_text(output, encoding="utf8")
    if record["status"] == "pass" and re.search(r"(?m)^Ran 0 tests? in ", output):
        record.update(status="empty_suite")
    record.update(
        duration=round(time.monotonic() - start, 3),
        log=str(log),
        truncated=truncated,
        end=now(),
    )
    return record


def fresh(s, t):
    if "guard" not in t or changed(s, t):
        return False
    head = snapshot(s.root)["fingerprint"]
    for name in t["verification"]:
        last = next(
            (
                r
                for r in reversed(t["runs"])
                if r["check"] == name and r["approval"] == t.get("approval")
            ),
            None,
        )
        if not last or last["status"] != "pass" or last["after"]["fingerprint"] != head:
            return False
    return True


def verify(s, t, only=None):
    authorized(s, t)
    require(only is None or only in t["commands"], "Check outside task")
    selected = [only] if only else t["verification"]
    for name in selected:
        used = sum(
            r["check"] == name and r["approval"] == t["approval"] for r in t["runs"]
        )
        require(used < t["max_attempts"], f"{name} budget exhausted. Reapprove task.")
    result = []
    for name in selected:
        spec = t["commands"][name]
        drift = changed(s, t)
        require(
            not drift,
            "Protected files changed. Inspect and reapprove: " + ", ".join(drift),
        )
        before = snapshot(s.root)
        run = {
            "check": name,
            "before": before,
            "status": "interrupted",
            "approval": t["approval"],
        }
        t["status"] = "approved"
        t["runs"].append(run)
        s.store(t)
        try:
            cmd = spec["argv"]
            require(
                os.path.basename(cmd[0]).lower()
                not in ("codex", "grok", "grok-build", "openai", "claude"),
                "AI clients cannot be verification checks",
            )
            if spec.get("image"):
                cmd = container_command(s.root, spec["cwd"], spec["image"], cmd)
            if spec.get("image"):
                container = "nightforge-" + uuid.uuid4().hex
                cmd[2:2] = ["--name", container]
                try:
                    rec = execute(s, cmd, t["timeout_seconds"], folder=spec["cwd"])
                finally:
                    subprocess.run(
                        [cmd[0], "rm", "--force", container],
                        timeout=15,
                        capture_output=True,
                        check=False,
                    )
            else:
                rec = execute(s, cmd, t["timeout_seconds"], folder=spec["cwd"])
            after = snapshot(s.root)
            run.update(rec, after=after)
            if before != after and run["status"] == "pass":
                run["status"] = "changed"
            prior = next(
                (
                    r
                    for r in t["runs"][:-1]
                    if r["check"] == name
                    and r["approval"] == t["approval"]
                    and r["before"] == t["baseline"]
                    and r["status"] in ("pass", "fail")
                ),
                None,
            )
            if prior:
                run["comparison"] = {
                    ("pass", "fail"): "regression",
                    ("fail", "pass"): "fixed",
                    ("fail", "fail"): "still_failing",
                    ("pass", "pass"): "stable",
                }.get((prior["status"], run["status"]), "inconclusive")

        except (Error, OSError) as exc:
            run.update(status="not_run", reason=str(exc))
        s.store(t)
        result.append(run)
    if fresh(s, t):
        t["status"] = "verified"
    s.store(t)
    return result


def review(s, t, verdict, comment, reviewer):
    authorized(s, t)
    require(
        comment.strip() and reviewer.strip(), "Review requires author and explanation"
    )
    if verdict == "accept":
        require(t["status"] == "verified" and fresh(s, t), "Verify current files first")
        t["status"] = "ready_for_human"
        t["reviewed"] = snapshot(s.root)["fingerprint"]
    else:
        t["status"] = "changes_requested"
    t["reviews"].append(dict(author=reviewer, verdict=verdict, note=comment, at=now()))
    s.store(t)
