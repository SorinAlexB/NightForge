#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 1 || -z $1 ]]; then
  echo 'usage: init-project.sh <target-repo-path>' >&2
  exit 2
fi
umask 077
script_dir=$(python3 -c 'import os,sys; print(os.path.dirname(os.path.realpath(sys.argv[1])))' "$0")
exec python3 - "$1" "$script_dir/../templates/project-verify-skill.md" <<'PY'
import os
import subprocess
import sys
from pathlib import Path

target, template = map(Path, sys.argv[1:])
if not target.is_dir():
    sys.exit("Expected an existing Git working directory")
for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE"):
    os.environ.pop(key, None)


def git(*args):
    return subprocess.check_output(["git", "-C", str(target.resolve()), *args])


try:
    root = Path(os.fsdecode(git("rev-parse", "--show-toplevel")[:-1]))
    if root != target.resolve():
        sys.exit(f"Pass the repository root: {root}")
    private = root / ".nightforge"
    if git("ls-files", "-z", "--", ".nightforge"):
        sys.exit("Refusing to initialize a tracked .nightforge path")
    common = root / os.fsdecode(git("rev-parse", "--git-common-dir")[:-1])
    info = common / "info"
    exclude = info / "exclude"
    skill = private / "skills" / "verify-app" / "SKILL.md"
    dirs = [info, private, *(private / d for d in ("decisions", "evidence", "skills", "tasks")), skill.parent]
    for path in [*dirs, exclude, skill]:
        if path.is_symlink() or (path.exists() and not (path.is_dir() if path in dirs else path.is_file())):
            sys.exit(f"Unsafe path: {path}")
    if exclude.exists() and exclude.stat().st_nlink != 1:
        sys.exit("Refusing to edit a hard-linked exclude file")
    starter = template.read_bytes()
    info.mkdir(exist_ok=True)
    rule = b"/.nightforge/"
    with exclude.open("a+b") as output:
        output.seek(0)
        data = output.read()
        appended = rule not in data.splitlines()
        if appended:
            output.write((b"\n" if data and not data.endswith(b"\n") else b"") + rule + b"\n")
            output.flush()
        paths = [".nightforge/" + p for p in ("skills/verify-app/SKILL.md", "evidence/result", "tasks/brief", "decisions/record")]
        created_private = False
        try:
            ignored = git("check-ignore", "--", *paths)
            if ignored.splitlines() != [os.fsencode(p) for p in paths]:
                raise ValueError("Unsafe ignore rules")
            if not private.exists():
                private.mkdir()
                created_private = True
            ignored_dir = git("check-ignore", "--", ".nightforge/")
            if ignored_dir.splitlines() != [b".nightforge/"]:
                raise ValueError("Unsafe ignore rules")
        except (ValueError, subprocess.CalledProcessError):
            if created_private:
                private.rmdir()
            if appended and os.fstat(output.fileno()).st_size == output.tell():
                output.truncate(len(data))
            sys.exit("Git excludes do not protect the workspace. Inspect repository ignore rules.")
    for path in dirs[1:]:
        path.mkdir(exist_ok=True)
    if not skill.exists():
        with skill.open("xb") as output:
            output.write(starter)
    print(f"Private workspace: {private}\nVerification skill: {skill}")
except (OSError, subprocess.CalledProcessError) as error:
    sys.exit(f"Initialization failed: {error}")
PY
