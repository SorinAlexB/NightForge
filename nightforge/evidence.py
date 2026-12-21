"""Private recovery copies, check integrity and bounded verification."""

import fnmatch
import os
import shutil
import tempfile
import uuid
from pathlib import Path

from .core import digest, git, now, read, require, save, snapshot

RULES = (
    "test_*.py",
    "*_test.py",
    "*.test.*",
    "*.spec.*",
    "*_test.go",
    "tests/*",
    "*/tests/*",
    ".github/workflows/*",
    "pyproject.toml",
    "package.json",
    "Makefile",
    "Cargo.toml",
    "conftest.py",
    "pytest.ini",
)


def paths(root):
    if (root / ".git").exists():
        names = git(
            root, "ls-files", "-z", "--cached", "--others", "--exclude-standard"
        ).split(b"\0")
        return [root / os.fsdecode(n) for n in sorted(set(names)) if n]
    return [p for p in root.rglob("*") if p.is_file() or p.is_symlink()]


def guard(s):
    out = {}
    for p in paths(s.root):
        name = p.relative_to(s.root).as_posix()
        if any(
            fnmatch.fnmatchcase(name, pat)
            for pat in RULES + tuple(s.data.get("protect", []))
        ):
            require(
                p.parent.resolve().is_relative_to(s.root) and not p.is_symlink(),
                "Unsafe check path",
            )
            if p.is_file():
                out[name] = digest(p.read_bytes())
    return out


def changed(s, t):
    current = guard(s)
    return sorted(k for k, v in t.get("guard", {}).items() if current.get(k) != v)


def copy_tree(root, dest):
    dest.mkdir(parents=True, exist_ok=False)
    hashes = {}
    for p in paths(root):
        require(
            not p.is_symlink() and p.resolve().is_relative_to(root),
            "Recovery copies require regular project files",
        )
        if not p.exists():
            continue
        rel = p.relative_to(root)
        require(p.is_file() and ".git" not in rel.parts, "Unsupported entry")
        q = dest / rel
        q.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, q)
        hashes[str(rel)] = digest(q.read_bytes())
    return hashes


def checkpoint(s, name):
    base = s.base / "snapshots" / name
    before = snapshot(s.root)
    files = copy_tree(s.root, base / "files")
    require(
        before == snapshot(s.root),
        "Files changed during copy. Use a fresh checkpoint ID.",
    )
    save(base / "manifest.json", dict(files=files, at=now(), source=before))
    return dict(name=name, files=len(files), path=str(base))


def restore(s, name, dest):
    dest = Path(dest).expanduser().resolve()
    require(
        not dest.is_relative_to(s.root) and not dest.is_relative_to(s.base.parent),
        "Use an external destination",
    )
    base = s.base / "snapshots" / name
    manifest = read(base / "manifest.json")
    hashes = copy_tree(base / "files", dest)
    require(
        hashes == manifest["files"],
        "Integrity mismatch. Do not use this recovery copy.",
    )
    return dict(destination=str(dest), verified=len(hashes))


def attach(s, t, path):
    path = Path(path).expanduser()
    require(
        path.is_file()
        and not path.is_symlink()
        and path.stat().st_size <= 100 * 1024**2,
        "Expected a regular file up to 100 MiB",
    )
    out = s.base / "artifacts" / uuid.uuid4().hex / path.name
    out.parent.mkdir(parents=True)
    shutil.copyfile(path, out)
    entry = {
        "path": str(out),
        "sha256": digest(out.read_bytes()),
        "snapshot": snapshot(s.root)["fingerprint"],
        "at": now(),
    }
    t.setdefault("artifacts", []).append(entry)
    s.store(t)
    return entry


def patch_file(s, t):
    require((s.root / ".git").exists(), "Patch capture requires Git")
    head = t["baseline"]["head"]
    require(head, "Patch capture requires a baseline commit")
    content = git(
        s.root, "diff", "--binary", "--no-ext-diff", "--no-textconv", head, "--"
    )
    with tempfile.TemporaryDirectory(dir=s.base) as tmp:
        path = Path(tmp) / "tracked.patch"
        path.write_bytes(content)
        return attach(s, t, path)


def container_command(root, folder, image, argv):
    require(shutil.which("docker"), "Docker required")
    require(
        image and not image.startswith("-") and "," not in str(root),
        "Invalid mount or image",
    )
    return [
        shutil.which("docker"),
        "run",
        "--rm",
        "--pull=never",
        "--network=none",
        "--read-only",
        "--cap-drop=ALL",
        "--security-opt=no-new-privileges",
        "--user=65534:65534",
        "--pids-limit=128",
        "--cpus=1",
        "--memory=512m",
        "--tmpfs=/tmp:rw,noexec,nosuid,size=64m",
        "--mount",
        f"type=bind,source={root},target=/src,readonly",
        "--workdir",
        "/src/" + folder,
        "--env",
        "PYTHONDONTWRITEBYTECODE=1",
        image,
        *argv,
    ]
