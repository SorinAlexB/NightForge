import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

from nightforge.agents import ROUTES
from nightforge.cli import main
from nightforge.core import Session


class HarnessCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.root = self.base / "sample project"
        self.root.mkdir()
        env = patch.dict(os.environ, NIGHTFORGE_HOME=str(self.base / "private"))
        env.start()
        self.addCleanup(env.stop)
        self.spec = {
            "id": "NF-1",
            "kind": "bug",
            "objective": "Fix score",
            "acceptance_criteria": ["score counts once"],
            "verification": ["unit"],
        }
        self.call("onboard")

    def call(self, *args, code=0):
        out, err = io.StringIO(), io.StringIO()
        with (
            patch.object(
                sys, "argv", ["nightforge", "-C", str(self.root), *map(str, args)]
            ),
            redirect_stdout(out),
            redirect_stderr(err),
        ):
            rc = main()
        self.assertEqual(rc, code, err.getvalue() + out.getvalue())
        if rc == 2:
            return err.getvalue()
        try:
            return json.loads(out.getvalue())
        except ValueError:
            return out.getvalue()

    def task(self, *args, **kw):
        return self.call(*args, "--task", "NF-1", **kw)

    def create(self, code=0):
        f = self.base / "incoming.json"
        f.write_text(json.dumps(self.spec))
        return self.call("task", "create", "--file", f, code=code)

    def register(self, source="pass", name="unit"):
        self.call("check", name, "--", sys.executable, "-c", source)

    def ready(self, source="pass"):
        self.register(source)
        self.create()
        self.task("approve")

    def accept(self, code=0):
        self.task("review", "accept", "--by", "owner", "--note", "inspected", code=code)


class Workflow(HarnessCase):
    def test_blank(self):
        self.root = self.base / "new"
        self.call("start", "--idea", "numeric utility")
        self.assertIn("numeric utility", self.call("prompt", "plan"))
        self.assertEqual(list(self.root.iterdir()), [])
        self.call("start", "--idea", "overwrite", code=2)

    def test_git(self):
        def git(*args):
            return subprocess.check_output(["git", "-C", self.root, *args])

        git("init", "-q")
        (self.root / "Cargo.toml").write_text("")
        self.assertIn("rust", self.call("onboard")["suggestions"])
        git("add", ".")
        git(
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.org",
            "-c",
            "commit.gpgsign=false",
            "commit",
            "-qm",
            "fixture",
        )
        (self.root / "Cargo.toml").write_text("# local edit")
        self.ready()
        self.assertTrue(self.task("verify")["results"][0]["before"]["head"])
        self.assertEqual(git("status", "--porcelain"), b" M Cargo.toml\n")

    def test_workflow(self):
        self.ready()
        self.accept(2)
        self.task("verify")
        self.accept()
        self.task("finish")
        self.assertEqual(self.call("report")["tasks"]["NF-1"], "finished")
        self.task("verify", code=2)
        self.assertNotIn("log", self.task("export")["checks"][0])

    def test_stale(self):
        self.ready()
        self.task("verify")
        self.accept()
        (self.root / "change").touch()
        self.task("finish", code=2)
        self.assertEqual(self.task("evidence", "show")["status"], "stale")

    def test_reapprove(self):
        self.ready()
        self.register("print(3)")
        self.task("verify", code=2)
        self.task("approve")
        self.task("verify")

    def test_partial(self):
        self.spec["verification"].append("lint")
        self.register(name="lint")
        self.ready()
        self.task("verify", "--check", "unit")
        self.accept(2)
        self.task("verify", "--check", "lint")
        self.accept()

    def test_draft(self):
        self.register()
        self.create()
        self.create(2)
        self.task("verify", code=2)
        self.task("cancel")
        self.task("approve", code=2)

    def test_malformed(self):
        self.create(2)
        self.register()
        for k, v in [
            ("id", "../bad"),
            ("acceptance_criteria", []),
            ("max_attempts", True),
            ("status", "approved"),
            ("timeout_seconds", 0),
            ("verification", ["unauthorized"]),
            ("argv", ["echo"]),
            ("kind", []),
        ]:
            with patch.dict(self.spec, {k: v}):
                self.create(2)

    def test_containment(self):
        self.call("check", "--cwd", "..", "x", "--", sys.executable, code=2)
        with patch.dict(os.environ, NIGHTFORGE_HOME=str(self.root / "state")):
            self.call("onboard", code=2)
        self.task("evidence", "show", code=2)

    def test_busy(self):
        s = Session(self.root)
        try:
            self.call("onboard", code=2)
        finally:
            s.lock.close()

    def test_isolation(self):
        self.call("learn", "private")
        self.root = self.base / "other"
        self.root.mkdir()
        self.assertFalse(self.call("onboard")["lessons"])

    def test_limits(self):
        self.ready("raise SystemExit(4)")
        for _ in range(2):
            self.assertEqual(self.task("verify", code=1)["results"][0]["exit_code"], 4)
        self.task("verify", code=2)
        self.accept(2)

    def test_timeout(self):
        self.spec["timeout_seconds"] = 1
        self.ready("import time; time.sleep(20)")
        self.assertEqual(self.task("verify", code=1)["results"][0]["status"], "timeout")

    def test_missing(self):
        exe = self.base / "tool"
        exe.symlink_to(sys.executable)
        self.call("check", "unit", "--", exe)
        self.create()
        self.task("approve")
        exe.unlink()
        self.assertEqual(self.task("verify", code=1)["results"][0]["status"], "not_run")

    def test_changed(self):
        self.ready("open('surprise','w').close()")
        self.assertEqual(self.task("verify", code=1)["results"][0]["status"], "changed")

    def test_no_tests(self):
        self.ready("print('Ran 0 tests in 0s')")
        self.task("verify", code=1)

    def test_redact(self):
        self.ready("print('TOKEN=abcdef')")
        log = Path(self.task("verify")["results"][0]["log"])
        self.assertNotIn("abcdef", log.read_text())

    def test_routes(self):
        self.register()
        for kind in ROUTES:
            self.spec.update(kind=kind, id=kind)
            self.create()
            self.assertIn(ROUTES[kind], self.call("prompt", "review", "--task", kind))

    def test_levels(self):
        self.ready()
        self.task("codex", "implement", code=2)
        self.task("run", code=2)
        self.call("level", 0)
        self.call("codex", "plan", code=2)

    def test_schedule_drift(self):
        self.ready()
        self.call("level", 4)
        self.task("schedule", "--at", "2000-01-01T00:00:00Z")
        (self.root / "a").touch()
        self.call("tick", code=1)
        self.assertEqual(self.call("tick")["status"], "idle")

    def test_codex_double(self):
        fake = self.base / "codex"
        fake.write_text(
            '#!/bin/sh\ncat >/dev/null\ncase "$*" in *workspace-write*) echo ok > score;; *read-only*) echo reviewed;; *) exit 2;; esac\n'
        )
        fake.chmod(0o700)
        self.ready("assert open('score').read().strip()=='ok'")
        self.call("level", 4)
        self.task("schedule", "--at", "2000-01-01T00:00:00Z")
        with patch.dict(os.environ, PATH=str(self.base) + ":" + os.environ["PATH"]):
            self.call("tick")
            self.call("tick")
        t = self.task("evidence", "show")
        self.assertEqual(t["status"], "verified")
        self.assertEqual([x["role"] for x in t["agents"]], ["implement", "review"])

    def test_issue(self):
        self.register()
        response = json.dumps(
            {
                "body": "```json\n" + json.dumps(self.spec) + "\n```",
                "url": "https://example.org/1",
            }
        )
        with patch(
            "nightforge.bridge.subprocess.run",
            return_value=subprocess.CompletedProcess([], 0, stdout=response),
        ):
            t = self.call(
                "task", "import-issue", "--repo", "example/demo", "--number", 1
            )
        self.assertEqual(t["status"], "draft")
        self.assertIn("body_sha256", t["source"])
        self.task("verify", code=2)

    def test_pstack(self):
        for name in (
            "poteto-mode",
            "interrogate",
            "tdd",
            "blast-radius",
            "show-me-your-work",
        ):
            path = self.base / "plugins/pstack/skills" / name / "SKILL.md"
            path.parent.mkdir(parents=True)
            path.write_text(name)
        self.call("pstack", self.base)
        self.assertIn("poteto-mode", self.call("prompt", "plan"))
        path.write_text("changed")
        self.call("prompt", "plan", code=2)
        self.call("pstack", "off")
        self.call("prompt", "plan")

    def test_revision(self):
        self.ready()
        self.task("verify")
        self.task("review", "revise", "--by", "owner", "--note", "missing tests")
        self.accept(2)
        self.task("verify")
        self.accept()

    def test_monorepo(self):
        folder = self.root / "web"
        folder.mkdir()
        self.call(
            "check",
            "--cwd",
            "web",
            "unit",
            "--",
            sys.executable,
            "-c",
            "import os; assert os.getcwd().endswith('/web')",
        )
        self.create()
        self.task("approve")
        self.task("verify")
        folder.rmdir()
        folder.symlink_to(self.base)
        self.task("verify", code=1)

    def test_cli_no_shell(self):
        self.call(
            "check",
            "unit",
            "--",
            sys.executable,
            "-c",
            "import sys; assert sys.argv[1].startswith(';')",
            "; touch FAIL",
        )
        self.create()
        self.task("approve")
        self.task("verify")
        self.assertFalse((self.root / "FAIL").exists())

    def test_audit_policy(self):
        self.spec["kind"] = "audit"
        self.ready()
        self.call("level", 4)
        self.task("run", code=2)
        self.task("schedule", "--at", "2000-01-01T00:00:00Z", code=2)
