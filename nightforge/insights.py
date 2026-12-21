"""Local project knowledge and source dependency inspection. No code imports."""

import ast
import re
from collections import Counter
from pathlib import Path

from .core import create, home_path, key, now, read, require, save
from .evidence import paths


def memory(s, query="", shared=False):
    items = list(s.data["lessons"])
    if shared:
        items.extend(read(p) for p in (home_path() / "shared").glob("*.json"))
    terms = set(re.findall(r"\w+", query.casefold()))
    lines = []
    for item in reversed(items):
        words = set(re.findall(r"\w+", item["text"].casefold()))
        if not terms or words & terms:
            lines.append((len(words & terms), item))
    return [v for k, v in sorted(lines, key=lambda x: -x[0])]


def share(s, name, text):
    require(text.strip(), "Empty lesson")
    path = home_path() / "shared" / (key(name) + ".json")
    require(not path.exists(), "Shared ID already used")
    item = dict(at=now(), text=text, shared=name)
    save(path, item)
    return item


def findings(s):
    failures = Counter()
    suggestions = []
    for t in s.tasks():
        for r in t["runs"]:
            if r["status"] == "fail":
                failures[r["check"]] += 1
            if r.get("comparison") == "fixed":
                suggestions.append(
                    dict(
                        task=t["id"],
                        text=f"Keep a regression case for {t['objective']} in {r['check']}.",
                    )
                )
        for r in t["reviews"]:
            if r["verdict"] == "revise":
                suggestions.append(dict(task=t["id"], text=r["note"]))
    return dict(
        repeated_failures={k: n for k, n in failures.items() if n > 1},
        candidates=suggestions,
    )


def graph(s, focus):
    files = {
        str(p.relative_to(s.root)): p
        for p in paths(s.root)
        if p.is_file()
        and not p.is_symlink()
        and p.suffix in (".py", ".js", ".jsx", ".ts", ".tsx", ".mjs")
        and p.resolve().is_relative_to(s.root)
    }
    edges = {name: set() for name in files}
    errors = []
    for name, p in files.items():
        try:
            src = p.read_text(encoding="utf8")
            if p.suffix == ".py":
                parents = list(Path(name).parent.parts)
                for n in ast.walk(ast.parse(src)):
                    if isinstance(n, ast.Import):
                        modules = [x.name for x in n.names]
                    elif isinstance(n, ast.ImportFrom):
                        prefix = (
                            parents[: max(0, len(parents) + 1 - n.level)]
                            if n.level
                            else []
                        )
                        mod = ".".join(prefix + ([n.module] if n.module else []))
                        modules = [mod] + [
                            ".".join(filter(None, [mod, x.name])) for x in n.names
                        ]
                    else:
                        continue
                    for mod in modules:
                        if not mod:
                            continue
                        stem = mod.replace(".", "/")
                        for f in (
                            stem + ".py",
                            stem + "/__init__.py",
                            "src/" + stem + ".py",
                            "src/" + stem + "/__init__.py",
                        ):
                            if f in files and f != name:
                                edges[name].add(f)
                                break
            else:
                for ref in re.findall(
                    r"""(?:from\s*|import\s*|require\(\s*)['"](\.[^'"]+)['"]""", src
                ):
                    target = (p.parent / ref).resolve()
                    if not target.is_relative_to(s.root):
                        continue
                    for ext in (
                        "",
                        ".ts",
                        ".tsx",
                        ".mjs",
                        ".js",
                        ".jsx",
                        "/index.ts",
                        "/index.js",
                    ):
                        f = str(target.relative_to(s.root)) + ext
                        if f in files:
                            edges[name].add(f)
                            break
        except (UnicodeError, SyntaxError):
            errors.append(name)
    reverse = {name: set() for name in files}
    for a, out in edges.items():
        for b in out:
            reverse[b].add(a)

    def reach(start, adj):
        seen = set()
        todo = [start]
        while todo:
            node = todo.pop()
            if node not in seen:
                seen.add(node)
                todo.extend(adj[node] - seen)
        return seen

    cycles = []
    visited = set()
    # Iterative finishing order keeps deep import trees off the call stack.
    order = []
    for name in edges:
        stack = [(name, False)]
        while stack:
            node, end = stack.pop()
            if end:
                order.append(node)
            elif node not in visited:
                visited.add(node)
                stack.append((node, True))
                stack.extend((v, False) for v in edges[node])
    seen = set()
    for node in reversed(order):
        if node in seen:
            continue
        group = set()
        todo = [node]
        while todo:
            n = todo.pop()
            if n not in seen:
                group.add(n)
                seen.add(n)
                todo.extend(reverse[n] - seen)
        if len(group) > 1:
            cycles.append(sorted(group))
    require(not focus or focus in files, "Use an indexed root-relative source file")
    return dict(
        imports={k: sorted(v) for k, v in edges.items()},
        cycles=cycles,
        skipped=errors,
        affected=sorted(reach(focus, reverse) - {focus}) if focus else [],
    )


def plan(s, a):
    brief = s.data.get("idea")
    require(brief, "Set a brief first")
    user = a.user or input("Who will use this? ").strip()
    outcome = a.outcome or input("What must they be able to do? ").strip()
    constraint = a.constraint or input("What must stay out of scope? ").strip()
    require(all(x.strip() for x in (user, outcome, constraint)), "All answers required")
    steps = a.step or [
        f"Deliver the smallest working version for {user}: {outcome}",
        f"Exercise failure and boundary cases for {outcome}",
        f"Document how {user} can reproduce the result",
    ]
    require(all(x.strip() for x in steps), "Empty milestone")
    checks = a.check or list(s.data["checks"])
    proposals = []
    for i, step in enumerate(steps, 1):
        name = key(f"{a.prefix}-{i}")
        proposals.append(
            dict(
                id=name,
                kind=("prototype" if i == 1 else "feature")
                if a.step
                else ["prototype", "test", "docs"][i - 1],
                objective=step,
                acceptance_criteria=[outcome, step],
                non_goals=[constraint],
                verification=checks,
                depends_on=[proposals[-1]["id"]] if proposals else [],
            )
        )
    if a.create:
        require(
            checks and len(checks) <= 16 and set(checks) <= s.data["checks"].keys(),
            "Register and select approved checks",
        )
        require(
            all(not s.task_path(p["id"]).exists() for p in proposals),
            "Choose a fresh prefix",
        )
        for p in proposals:
            create(s, p.copy())
    s.data["plan"] = dict(
        brief=brief,
        user=user,
        outcome=outcome,
        constraint=constraint,
        milestones=proposals,
    )
    s.write()
    return s.data["plan"]


STARTERS = {
    "python": {
        "app.py": "def transform(value):\n    return value\n",
        "test_app.py": "import unittest\nfrom app import transform\n\nclass TestContract(unittest.TestCase):\n    def test_initial_contract(self):\n        self.assertEqual(transform('sample'), 'sample')\n",
    },
    "node": {
        "app.mjs": "export const transform = value => value;\n",
        "app.test.mjs": "import assert from 'node:assert/strict';\nimport test from 'node:test';\nimport {transform} from './app.mjs';\ntest('initial contract', () => assert.equal(transform('sample'), 'sample'));\n",
    },
}


def scaffold(s, stack):
    require(
        not any(p.name != ".git" for p in s.root.iterdir()),
        "Scaffold requires an empty directory",
    )
    for name, body in STARTERS[stack].items():
        with (s.root / name).open("x") as f:
            f.write(body)
    s.onboard()
    return dict(
        files=list(STARTERS[stack]),
        suggested_check="python3 -m unittest discover -v"
        if stack == "python"
        else "node --test app.test.mjs",
    )
