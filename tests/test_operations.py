import json
import subprocess
import sys
from pathlib import Path
from unittest.mock import patch

from nightforge.core import Session
from nightforge.dashboard import summary

from . import test_cli


class Operations(test_cli.HarnessCase):
    def test_scaffold(self):
        self.call("brief", "Normalize import values.")
        self.call("scaffold", "python")
        self.call("scaffold", "node", code=2)
        self.call("check", "unit", "--", sys.executable, "-m", "unittest", "discover")
        plan = self.call(
            "plan",
            "--user",
            "engineers",
            "--outcome",
            "import one file",
            "--constraint",
            "no networking",
            "--check",
            "unit",
            "--create",
        )
        self.assertEqual(len(plan["milestones"]), 3)
        for name in ("M-1", "M-2"):
            self.call("approve", "--task", name)
        self.call("verify", "--task", "M-2", code=2)
        self.call("verify", "--task", "M-1")
        self.call(
            "review", "accept", "--by", "test", "--note", "checked", "--task", "M-1"
        )
        self.call("finish", "--task", "M-1")
        self.call("verify", "--task", "M-2")

    def test_guard(self):
        p = self.root / "test_calc.py"
        p.write_text("assert 1")
        self.ready()
        p.write_text("")
        self.task("verify", code=2)
        self.task("approve")
        self.task("verify")

    def test_fix(self):
        self.ready("assert __import__('os').path.isfile('ok')")
        self.task("verify", code=1)
        (self.root / "ok").touch()
        self.assertEqual(self.task("verify")["results"][0]["comparison"], "fixed")
        self.assertEqual(self.call("findings")["candidates"][0]["task"], "NF-1")

    def test_shared(self):
        self.call("share", "reviewed", "boundaries matter")
        self.assertFalse(self.call("recall", "boundaries"))
        self.assertEqual(len(self.call("recall", "boundaries", "--shared")), 1)
        self.assertNotIn("boundaries matter", self.call("prompt", "plan"))

    def test_checkpoint(self):
        f = self.root / "source"
        f.write_text("original")
        self.call("checkpoint", "v1")
        f.write_text("modified")
        dest = self.base / "recover"
        self.call("restore", "v1", dest)
        self.assertEqual((dest / "source").read_text(), "original")
        self.assertEqual(f.read_text(), "modified")
        self.call("restore", "v1", dest, code=2)

    def test_no_external_links(self):
        (self.root / "link").symlink_to(self.base)
        self.call("checkpoint", "v1", code=2)

    def test_patch(self):
        def git(*args):
            subprocess.run(
                [
                    "git",
                    "-C",
                    self.root,
                    "-c",
                    "user.name=test",
                    "-c",
                    "user.email=a@example.org",
                    "-c",
                    "commit.gpgsign=false",
                    *args,
                ],
                check=True,
            )

        git("init", "-q")
        file = self.root / "code"
        file.write_text("a\n")
        git("add", ".")
        git("commit", "-qm", "first")
        self.ready()
        file.write_text("b\n")
        info = self.task("attach", "--patch")
        self.assertIn("+b", Path(info["path"]).read_text())
        self.assertEqual(len(self.task("attach", "--file", file)["sha256"]), 64)

    def test_graph(self):
        for name, src in (
            ("a.py", "import b"),
            ("b.py", "import a"),
            ("c.py", "import a"),
            ("d.ts", "import './e'"),
            ("e.ts", "export const x=1;"),
        ):
            (self.root / name).write_text(src)
        result = self.call("analyze", "--focus", "a.py")
        self.assertEqual(result["cycles"], [["a.py", "b.py"]])
        self.assertEqual(result["affected"], ["b.py", "c.py"])
        self.assertEqual(result["imports"]["d.ts"], ["e.ts"])

    def test_global_pause(self):
        self.ready()
        s = Session(self.root)
        try:
            self.call("stop")
        finally:
            s.lock.close()
        self.task("verify", code=2)
        self.call("resume")
        self.task("verify")

    def test_reviewer(self):
        self.ready()
        self.task("verify")
        f = self.base / "review.json"
        f.write_text("invalid")
        self.task("assess", "--file", f, code=2)
        f.write_text('{"verdict":"revise","note":"check boundaries"}')
        self.task("assess", "--file", f)
        self.accept(2)
        self.assertEqual(self.task("evidence", "show")["status"], "changes_requested")

    def test_routine(self):
        self.call("level", 4)
        self.call("routine", "daily", "--every", 1440)
        self.assertTrue(Path(self.call("tick")["report"]).is_file())
        self.assertEqual(self.call("tick")["status"], "idle")
        self.call("unschedule", "daily")

    def test_recurring_audit_requires_isolation(self):
        self.spec["kind"] = "audit"
        self.ready()
        self.call("level", 4)
        self.task("routine", "audit", "--every", 60, code=2)
        self.call(
            "check", "--image", "python:3.13-slim", "unit", "--", "python", "test.py"
        )
        self.task("approve")
        self.task("routine", "audit", "--every", 60)
        with patch("nightforge.evidence.shutil.which", return_value=None):
            self.call("tick", code=1)

    def test_conflicts(self):
        self.ready()
        self.spec["id"] = "NF-2"
        self.create()
        self.call("approve", "--task", "NF-2")
        self.call("level", 3)
        with patch(
            "subprocess.Popen", side_effect=AssertionError("Unexpected process")
        ):
            result = self.call("parallel", "NF-1", "NF-2")
        for r in result["results"]:
            (Path(r["directory"]) / "shared").write_text(r["task"])
            self.assertTrue(Path(r["handoff"]).is_file())
        self.assertEqual(
            self.task("conflicts")["overlaps"], {"shared": ["NF-1", "NF-2"]}
        )
        self.assertFalse((self.root / "shared").exists())

    def test_no_ai_execution(self):
        self.ready()
        self.call("level", 4)
        with patch(
            "subprocess.Popen", side_effect=AssertionError("Unexpected process")
        ):
            for role in ["plan", "implement", "review"]:
                self.assertFalse(self.task("codex", role)["sent"])
            self.assertFalse(self.task("run")["sent"])
        self.assertFalse(self.task("evidence", "show")["agents"])

    def test_dashboard(self):
        self.ready()
        s = Session(self.root)
        try:
            self.assertEqual(summary(s)["rows"][0]["state"], "approved")
        finally:
            s.lock.close()

    def test_docker(self):
        self.call(
            "check", "--image", "python:3.13-slim", "unit", "--", "python", "test.py"
        )
        self.create()
        self.task("approve")
        with patch("nightforge.evidence.shutil.which", return_value=None):
            self.assertEqual(
                self.task("verify", code=1)["results"][0]["status"], "not_run"
            )

    def test_inline(self):
        for name in (
            "poteto-mode",
            "interrogate",
            "tdd",
            "blast-radius",
            "show-me-your-work",
        ):
            p = self.base / "plugins/pstack/skills" / name / "SKILL.md"
            p.parent.mkdir(parents=True)
            p.write_text("body_" + name)
        self.call("pstack", "--inline", self.base)
        self.ready()
        self.assertIn("body_interrogate", self.call("prompt", "plan"))
        self.assertIn("body_tdd", self.task("prompt", "implement"))
        self.assertIn("body_blast-radius", self.task("prompt", "review"))
        self.assertNotIn("body_tdd", self.task("prompt", "review"))

    def test_legacy_config(self):
        self.ready()
        self.call("level", 3)
        s = Session(self.root)
        s.data.update(reviewer=["codex", "exec"], budget={"usd": 20})
        s.write()
        s.lock.close()
        self.assertNotIn("reviewer", self.call("profile"))
        self.assertNotIn("budget", self.call("profile"))
        with patch(
            "subprocess.Popen", side_effect=AssertionError("Unexpected process")
        ):
            self.task("run")

    def test_check_blocks_provider_client(self):
        fake = self.base / "codex"
        fake.write_text("#!/bin/sh\ntouch unwanted\n")
        fake.chmod(0o700)
        self.call("check", "unit", "--", fake)
        self.create()
        self.task("approve")
        self.task("verify", code=1)
        self.assertFalse((self.root / "unwanted").exists())

    def test_import_never_finishes(self):
        self.ready()
        self.task("verify")
        f = self.base / "review.json"
        f.write_text('{"verdict":"accept","note":"reviewed"}')
        self.task("assess", "--file", f)
        self.task("finish", code=2)

    def test_edited_snapshot(self):
        self.ready()
        self.task("verify")
        (self.root / "edit").touch()
        self.assertEqual(self.call("briefing")["work"][0]["status"], "stale")

    def test_setup_local(self):
        target = self.base / "new"
        with (
            patch("builtins.input", side_effect=["1", str(target), "Local conversion"]),
            patch("subprocess.Popen", side_effect=AssertionError("unexpected client")),
        ):
            raw = self.call("setup")
            result = json.loads(raw[raw.index("{") :])
            self.assertFalse(result["planning"]["sent"])
            self.assertEqual(list(target.iterdir()), [])
            self.assertFalse(self.call("policy")["automatic_ai_requests"])
