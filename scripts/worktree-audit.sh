#!/usr/bin/env bash
set -euo pipefail
if (( $# > 1 )); then
  echo 'usage: worktree-audit.sh [repo-path]' >&2
  exit 2
fi
export GIT_OPTIONAL_LOCKS=0
exec python3 - "${1:-.}" <<'PY'
import collections
import json
import os
import subprocess
import sys


def git(path, *args):
    return subprocess.check_output(["git", "-C", path, *args])


def audit(repo):
    raw = os.fsdecode(git(repo, "worktree", "list", "--porcelain", "-z"))
    trees = []
    for record in raw.split("\0\0"):
        if record:
            trees.append(dict(field.partition(" ")[::2] for field in record.split("\0") if field))
    owners = collections.Counter(t["branch"] for t in trees if "branch" in t)
    unsafe = False
    for tree in trees:
        path = tree["worktree"]
        branch = tree.get("branch")
        flags = []
        if "bare" in tree:
            flags.append("bare")
        elif "prunable" in tree or not os.path.isdir(path):
            flags.append("stale-worktree")
        else:
            if git(path, "status", "--porcelain=v1", "-z", "--untracked-files=all"):
                flags.append("dirty")
            if not branch:
                flags.append("detached")
            elif tree.get("HEAD", "").strip("0"):
                fmt = "%(upstream)%00%(upstream:track,nobracket)"
                tracking = git(path, "for-each-ref", "--format=" + fmt, "--count=1", branch)
                upstream, _, state = tracking.partition(b"\0")
                if upstream:
                    if b"gone" in state:
                        flags.append("stale-upstream-gone")
                    elif b"behind" in state:
                        flags.append("stale-behind-upstream")
            else:
                flags.append("unborn")
        if branch and owners[branch] > 1:
            flags.append("branch-collision")
        unsafe |= bool(flags)
        print(json.dumps({"path": path, "branch": branch, "head": tree.get("HEAD"), "problems": flags}))
    return int(unsafe or not trees)


os.environ["LC_ALL"] = "C"
for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE"):
    os.environ.pop(key, None)
try:
    sys.exit(audit(sys.argv[1]))
except (OSError, subprocess.CalledProcessError, KeyError) as error:
    print(f"Cannot audit worktrees: {error}", file=sys.stderr)
    sys.exit(2)
PY
