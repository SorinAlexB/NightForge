"""Private state, repository snapshots and task contracts."""

import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import UTC, datetime
from pathlib import Path


class Error(Exception):
    pass


def require(condition, message):
    if not condition:
        raise Error(message)


def now():
    return datetime.now(UTC).isoformat()


def key(value):
    require(
        isinstance(value, str)
        and re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}", value),
        "Invalid identifier",
    )
    return value


def dump(data):
    return json.dumps(data, indent=2, ensure_ascii=False, allow_nan=False)


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        mode="w", dir=path.parent, delete=False, encoding="utf8"
    ) as f:
        f.write(dump(data) + "\n")
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, path)


def read(path):
    require(path.is_file(), f"Missing file: {path}")
    return json.loads(path.read_text(encoding="utf8"))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git(root, *args):
    cmd = [
        "git",
        "--no-optional-locks",
        "-c",
        "core.fsmonitor=false",
        "-C",
        str(root),
        *args,
    ]
    p = subprocess.run(cmd, capture_output=True, timeout=60)
    if p.returncode:
        raise Error(f"git {args[0]} failed: {p.stderr.decode(errors='replace')[:300]}")
    return p.stdout


def root_of(path):
    root = Path(path).expanduser().resolve(strict=True)
    require(root.is_dir(), "Expected a directory")
    for folder in [root, *root.parents]:
        if (folder / ".git").exists():
            return Path(
                os.fsdecode(git(root, "rev-parse", "--show-toplevel")).rstrip("\n")
            ).resolve()
    return root


def snapshot(root):
    is_git = (root / ".git").exists()
    info = {"head": None, "branch": None, "changes": []}
    if is_git:
        info["branch"] = git(root, "branch", "--show-current").decode().strip()
        head = git(root, "rev-parse", "--revs-only", "HEAD").decode().strip()
        info["head"] = head or None
        info["changes"] = (
            git(root, "status", "--porcelain=v1", "-uall")
            .decode(errors="replace")
            .splitlines()
        )
        info["index"] = digest(git(root, "ls-files", "--stage", "-z"))
        if info["head"]:
            info["diff_stat"] = (
                git(
                    root,
                    "diff",
                    "--no-ext-diff",
                    "--no-textconv",
                    "--stat",
                    "HEAD",
                    "--",
                )
                .decode(errors="replace")
                .splitlines()
            )
        names = set(
            git(
                root, "ls-files", "-z", "--cached", "--others", "--exclude-standard"
            ).split(b"\0")
        ) - {b""}
        files = sorted(os.fsdecode(n) for n in names)
    else:
        files = sorted(
            str(p.relative_to(root))
            for p in root.rglob("*")
            if p.is_symlink() or p.is_file()
        )
    h = hashlib.sha256(dump(info).encode())
    for name in files:
        p = root / name
        require(p.parent.resolve().is_relative_to(root), "Path leaves project")
        h.update(os.fsencode(name) + b"\0")
        if p.is_symlink():
            h.update(b"link" + os.fsencode(os.readlink(p)))
        elif p.is_file():
            h.update(str(p.stat().st_mode).encode())
            with p.open("rb") as f:
                h.update(hashlib.file_digest(f, "sha256").digest())
        elif not p.exists():
            h.update(b"deleted")
        else:
            raise Error(f"Unsupported directory entry or submodule: {name}")
    info["fingerprint"] = h.hexdigest()
    return info


def discover(root):
    candidates = {}
    for marker, name, cmd in [
        (
            "pyproject.toml",
            "unit",
            [sys.executable, "-m", "unittest", "discover", "-v"],
        ),
        ("tests", "unit", [sys.executable, "-m", "unittest", "discover", "-v"]),
        ("Cargo.toml", "rust", ["cargo", "test", "--offline"]),
        ("go.mod", "go", ["go", "test", "./..."]),
        ("package.json", "js", ["npm", "test"]),
        ("Makefile", "make", ["make", "test"]),
        ("project.godot", "godot", ["godot", "--headless", "--quit"]),
        ("pom.xml", "java", ["mvn", "-o", "test"]),
    ]:
        if (root / marker).exists():
            candidates[name] = cmd
    docs = [
        p
        for p in ("README.md", "AGENTS.md", "CONTRIBUTING.md", ".github/workflows")
        if (root / p).exists()
    ]
    return {"suggestions": candidates, "inspect": docs}


def home_path():
    default = (
        Path.home()
        / (
            "Library/Application Support"
            if sys.platform == "darwin"
            else ".local/share"
        )
        / "nightforge"
    )
    return Path(os.environ.get("NIGHTFORGE_HOME", default)).expanduser().resolve()


def running():
    require(
        not (home_path() / "STOP").exists(), "Global pause active. Run resume to clear."
    )


class Session:
    def __init__(self, path):
        self.root = root_of(path)
        home = home_path()
        require(
            not home.is_relative_to(self.root) and not self.root.is_relative_to(home),
            "Keep NIGHTFORGE_HOME separate from project",
        )
        self.base = home / digest(os.fsencode(self.root))
        require(not self.base.is_symlink(), "Unsafe state directory")
        self.base.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.lock = (self.base / "lock").open("a")
        try:
            fcntl.flock(self.lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            self.lock.close()
            raise Error("Project busy") from None
        self.profile = self.base / "profile.json"
        self.data = (
            read(self.profile)
            if self.profile.exists()
            else {"root": str(self.root), "checks": {}, "level": 1, "lessons": []}
        )
        # Legacy provider commands and prices are inactive on every load.
        self.data.pop("reviewer", None)
        self.data.pop("budget", None)
        require(self.data["root"] == str(self.root), "Repository identity changed")

    def onboard(self):
        self.data.update(discover(self.root))
        self.data.setdefault("baseline", snapshot(self.root))
        self.write()

    def write(self):
        save(self.profile, self.data)

    def task_path(self, name):
        return self.base / "tasks" / (key(name) + ".json")

    def task(self, name):
        return read(self.task_path(name))

    def store(self, t):
        save(self.task_path(t["id"]), t)

    def tasks(self):
        return [read(p) for p in sorted((self.base / "tasks").glob("*.json"))]


def approved_command(argv):
    require(
        argv and all(isinstance(s, str) and s and "\0" not in s for s in argv),
        "Expected executable and arguments",
    )
    require(
        "/" not in argv[0] or Path(argv[0]).is_absolute(),
        "Use PATH name or absolute executable",
    )
    exe = shutil.which(argv[0])
    require(exe and Path(exe).is_absolute(), "Executable missing or relative PATH")
    return [exe, *argv[1:]]


def create(s, d):
    require(isinstance(d, dict), "Expected task object")
    required = {"id", "objective", "acceptance_criteria", "verification"}
    require(
        required
        <= d.keys()
        <= required
        | {
            "kind",
            "depends_on",
            "non_goals",
            "max_attempts",
            "timeout_seconds",
            "project_id",
            "requires_human_approval",
        },
        "Missing or extra task fields",
    )
    require(d.get("requires_human_approval", True) is True, "Approval required")
    require(d.get("project_id", s.root.name) == s.root.name, "Wrong project")
    require(not s.task_path(d["id"]).exists(), "Task already exists")
    require(
        isinstance(d["objective"], str) and d["objective"].strip(), "Empty objective"
    )
    for k in ("acceptance_criteria", "verification", "non_goals"):
        a = d.get(k, [])
        require(
            isinstance(a, list)
            and (a or k == "non_goals")
            and all(isinstance(x, str) and x.strip() for x in a),
            f"Invalid {k}",
        )
    deps = d.setdefault("depends_on", [])
    require(isinstance(deps, list), "Invalid dependencies")
    for dep in deps:
        require(
            s.task_path(dep).is_file() and key(dep) != d["id"], "Unknown dependency"
        )
    for name in d["verification"]:
        require(key(name) in s.data["checks"], f"Unapproved check: {name}")
    for k, default, limit in [("max_attempts", 2, 10), ("timeout_seconds", 300, 3600)]:
        v = d.setdefault(k, default)
        require(type(v) is int and 1 <= v <= limit, f"Invalid {k}")
    require(len(d["verification"]) <= 16, "Limit tasks to 16 checks")
    d["verification"] = list(dict.fromkeys(d["verification"]))
    d.update(status="draft", runs=[], agents=[], reviews=[], created=now())
    s.store(d)
    return d


def checks(s, t):
    return {k: s.data["checks"][k] for k in t["verification"]}


def authorized(s, t):
    running()
    require("guard" in t, "Legacy approval. Inspect and reapprove task.")
    for dep in t.get("depends_on", []):
        require(s.task(dep)["status"] == "finished", f"Waiting for {dep}")
    require(
        t["status"] in ("approved", "verified", "changes_requested"),
        "Task needs approval or is closed",
    )
    require(checks(s, t) == t["commands"], "Check definition changed. Reapprove task.")
