"""End-to-end smoke tests for the installed CLI in disposable directories."""

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

here = Path(__file__).resolve().parent


def demo(base, js):
    env = dict(os.environ, NIGHTFORGE_HOME=str(base / "private"))
    project = base / "empty project"

    def run(root, *args, expected=0):
        proc = subprocess.run(
            ["nightforge", "-C", str(root), *args],
            capture_output=True,
            env=env,
            text=True,
        )
        if proc.returncode != expected:
            raise RuntimeError(
                f"{args} returned {proc.returncode}: {proc.stderr} {proc.stdout}"
            )
        return proc.stdout

    def task(root, folder, name, command):
        run(root, "check", name, "--", *command)
        data = json.loads(
            run(root, "task", "create", "--file", here / folder / "task.json")
        )
        run(root, "approve", "--task", data["id"])

    run(project, "start", "--idea", "Clamp numeric inputs to a configured range.")
    if "Clamp" not in run(project, "prompt", "plan") or list(project.iterdir()):
        raise RuntimeError("Bad planning handoff")
    shutil.copy(here / "project/test_limits.py", project)
    task(
        project,
        "project",
        "bounds",
        [sys.executable, "-m", "unittest", "discover", "-v"],
    )
    run(project, "verify", "--task", "NF-101", expected=1)
    shutil.copy(here / "project/limits.py", project)
    run(project, "verify", "--task", "NF-101")
    print(
        "New Python project: missing implementation failed, bounds and edge tests passed after implementation."
    )
    if not js:
        return
    repo = base / "existing"
    repo.mkdir()
    subprocess.run(["git", "init", "-q", repo], check=True)
    (repo / "retry.mjs").write_text("export const limit = value => value || 3;\n")
    shutil.copy(here / "maintenance/retry.test.mjs", repo)
    run(repo, "onboard")
    task(repo, "maintenance", "regression", ["node", "--test", "retry.test.mjs"])
    run(repo, "verify", "--task", "JS-1", expected=1)
    shutil.copy(here / "maintenance/retry.mjs", repo)
    run(repo, "verify", "--task", "JS-1")
    print(
        "Existing JavaScript project: reproduced zero-limit bug, both tests passed after correction."
    )
    print(run(repo, "report"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--with-node", action="store_true")
    with tempfile.TemporaryDirectory() as tmp:
        demo(Path(tmp), parser.parse_args().with_node)
