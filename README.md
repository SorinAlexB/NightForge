# NIGHTFORGE

**A portable engineering harness for taking an idea or an existing codebase through implementation, verification and human review.**

Use the same CLI for a game, a defensive security project, a web application or a simulation. Each project keeps its own tools, permissions and evidence. You choose the outcome and approve commands. Codex can implement changes. A Grok Bot can coordinate tasks. Local verification works offline with neither provider configured.

[Configuration](docs/configuration.md) · [Scenarios and commands](docs/workflows.md) · [Design, origins and trust boundaries](docs/design.md) · [Examples](examples/)

## What happens when you bring an idea?

Suppose you want a board game but have no code, repository or engine. Start with one sentence. NightForge creates a directory if needed, keeps the brief outside it and generates a planning handoff. You or a planner turn that into a first testable slice. In this example the first decision is what happens when the player reaches the edge. That can be tested before choosing artwork or a renderer.

For existing code, onboarding finds the Git root, records local changes and suggests checks from familiar project files. You can register any trusted executable, including for stacks the discovery rules have never seen. A task may reference approved check names only.

```mermaid
flowchart LR
  A[Idea] --> P[Brief and planning]
  B[Existing checkout] --> C[Project profile]
  P --> C
  C --> T[Draft task]
  T --> H[Owner approval]
  H --> I[Implement]
  I --> V[Run native checks]
  V -->|Defect| I
  V -->|Current evidence| R[Review]
  R -->|Revision| I
  R --> F[Owner closes task]
```

## Install and try it

Requires Python 3.11+ on macOS or Linux, Git for Git projects and any tools needed by your own checks. No runtime Python dependencies. Use a virtual environment outside target repositories. These examples assume a POSIX shell and start in the NightForge checkout.

```sh
git clone https://github.com/SorinAlexB/NightForge.git
cd NightForge
python3 -m venv "$HOME/.venvs/nightforge"
source "$HOME/.venvs/nightforge/bin/activate"
python -m pip install .
nightforge --help
python examples/demo.py
# Optional second scenario with Node.js 22+
python examples/demo.py --with-node
```

The demo uses temporary projects and deletes only its own temporary data. It requires a failed first run and a successful correction. To work directly from source, substitute `python3 -m nightforge` for `nightforge` from the checkout.

## Walk through an empty project

Run from the NightForge checkout. Choose a fresh directory. The two copy commands supply a regression test and sample implementation so the walkthrough also works without an AI account. In your own project, replace these with the approved work.

```sh
game="$(mktemp -d)/board"
nightforge start "$game" --idea "Build a ten-cell puzzle. Moves must stay on the board."
nightforge -C "$game" prompt plan
nightforge -C "$game" check movement -- python -m unittest discover -v
nightforge -C "$game" task create --file examples/game/task.json
nightforge -C "$game" approve --task GAME-1
cp examples/game/test_move.py "$game/"
nightforge -C "$game" verify --task GAME-1  # expected failure, missing move.py
cp examples/game/move.py "$game/"
nightforge -C "$game" verify --task GAME-1
nightforge -C "$game" evidence show --task GAME-1
```

Read the tests, implementation and logs. Only after confirming the criteria, record the review and finish.

```sh
nightforge -C "$game" review accept --task GAME-1 --by owner --note "Checked normal movement and both edges."
nightforge -C "$game" finish --task GAME-1
nightforge -C "$game" learn "Keep board rules independent of rendering and test both boundaries."
nightforge -C "$game" report
```

## Walk through an existing project

Use NightForge itself as the first real project. Inspect the repository and commands before running them.

```sh
nightforge onboard .
nightforge check unit -- python -m unittest discover -v
nightforge task create --file examples/self.json
nightforge approve --task NF-001
nightforge verify --task NF-001 --check unit
nightforge evidence show --task NF-001
nightforge export --task NF-001
```

A successful check covers its own assertions. Review the diff, negative cases and runtime behavior separately. A modified source tree invalidates current verification. A closed task remains a historical record. Use a new ID for a new task.

## Configuration

| Component | How it connects | Required? |
| --- | --- | --- |
| Local CLI | External project profile, trusted executable checks, JSON evidence | Yes |
| Codex | Copy a prompt or explicitly invoke `codex exec` through the CLI | Optional |
| Grok Bots | Exchange JSON or import a proposed GitHub issue with GitHub CLI | Optional |
| Poteto stack | Pin five reviewed skill documents from a local community port checkout | Optional |
| Scheduler | Your own clock invokes one due job per `tick` | Optional |

Read [the configuration guide](docs/configuration.md) before enabling agents. It includes a coordinator instruction template, Codex setup, pstack revision, GitHub handoff and a no-cloud fallback. See [the operating guide](docs/workflows.md) for all twelve task kinds, autonomy levels and recovery.

**Execution boundary.** Use trusted projects or a disposable environment. Verification runs local processes with your OS permissions. A command allowlist cannot make repository code safe. NightForge does not install agents, start a daemon, change Git history, submit PRs, deploy or merge. Provider calls and external tools can incur charges and have their own permissions.

## Development

```sh
python -m unittest discover -v
python -m pip install ruff==0.15.12
ruff check .
ruff format --check .
python examples/demo.py --with-node
```

CI exercises the installed CLI and tests on macOS and Linux. Provider tests use doubles. No live account or API billing is needed for tests. See [design notes](docs/design.md) for attribution and limits.
