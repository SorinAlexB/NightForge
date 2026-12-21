![NightForge • Personal Intelligence & Engineering System • Knowledge is power. Verification is control.](docs/identity.svg)

# NightForge

**NightForge is a personal engineering harness.** It gives you a repeatable way to go from a sentence or a repository to a reviewed change. The harness lives alongside your development tools. Your application does not import it, adopt a particular architecture or depend on an AI account.

[Install](#install-and-try-it) · [First project](#walk-through-an-empty-project) · [Existing repository](#walk-through-an-existing-project) · [Codex, Grok and pstack](#configuration) · [Operations](docs/operations.md) · [Design](docs/design.md)

## Subscription-only use

**NightForge prepares AI handoffs locally. It never submits them.** No API keys, paid fallback, automated AI calls or credit purchases. This holds at every level, including queued jobs and parallel copies. Open `NightForge.command` on macOS or run `nightforge setup` to choose a project and prepare a brief.

If you manually send a prompt in ChatGPT, Codex or Grok Bot, that app controls its own usage. NightForge cannot read or guarantee a provider cutoff. See [account precautions](docs/configuration.md#subscription-limits). Review project checks independently. Arbitrary host programs can contact outside services. Use offline container checks for stronger isolation.

## Why it exists

An agent can say a bug is fixed while a test still fails, a feature is missing or the wrong version was checked. NightForge records what you asked for, what actually ran and which files were present. It keeps implementation, verification and acceptance separate. You can hand the same task to a different tool without giving up the record of previous work.

The design draws on [Lauren Tan’s engineering talk](https://ai.engineer/talks/O_zcc6Xl12g-all-code-is-slop-except-mine), [pstack](https://github.com/cursor/plugins/tree/main/pstack) and [OpenAI’s account of harness engineering](https://openai.com/index/harness-engineering/). The practical rule is to make recurring mistakes harder to repeat. Prefer a safer API, then a compiler or test that catches the mistake, then runtime evidence. Keep written instructions for context and judgment. People decide when the result meets the goal.

## How to read the workflow

![Five stages with revision and learning loops](docs/workflow.svg)

| Stage | What you do | What the harness keeps |
| --- | --- | --- |
| Define | Describe the user, outcome and exclusions. Start from an idea or inspect an existing project. | A private brief and repository profile |
| Approve | Inspect check commands and their underlying scripts. Choose a bounded task. | Exact arguments, source fingerprint, protected file hashes and attempt limits |
| Build | Implement directly or use a manual handoff. | Task history, optional checkpoints and handoff paths |
| Verify | Run the project’s own checks. Compare failure and correction. | Exit codes, timestamps, logs, fingerprints and optional attachments |
| Review | Inspect the actual changes and evidence. Ask for revisions or accept. | Review notes, a separate local completion decision and lessons |

An **approved** task is authorized for work. **Verified** means every required command most recently passed on the current observed files. **Ready for human** means a reviewer recorded acceptance. **Finished** is the owner's local decision. None of these states merges or deploys anything. A changed tree makes open verification stale. Reapproval renews attempts and establishes a new baseline.

## Before you run anything

- Start on a trusted project. A registered check can execute arbitrary code with your account permissions. For unfamiliar sources use a disposable environment. The optional [Docker runner](docs/operations.md#isolated-checks) isolates individual checks.
- Your private state lives outside the project. Set `NIGHTFORGE_HOME` to an absolute, private directory outside all checkouts if needed. Keep this setting consistent across shells. See [storage and setup](docs/configuration.md#1-establish-a-local-project-first).
- The global `-C` option selects your project. Run it before the subcommand. A task file path is relative to the shell. Check working directories are relative to the project root.
- Local planning, tests, recovery, search, analysis and the dashboard work offline. Review handoffs before manually sharing them. Read [permissions and limitations](docs/design.md) before enabling them.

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

## From an idea to milestones

Use `nightforge start ./project --idea "Normalize timestamps from imported logs"`. Inside that directory, `nightforge plan` asks about the user, outcome and scope. Inspect the proposed steps. For an empty directory, `nightforge scaffold python` or `nightforge scaffold node` creates a minimal contract test and identity function. Replace that contract with the intended behavior. Register a check and use `nightforge plan --create --check unit` to create linked drafts. A milestone can run only after its predecessors are finished. The planner uses local templates. Use `prompt plan` to print the design prompt or `codex plan` to save a private text file.

Use `nightforge analyze --focus app.py` for local imports, cycles and affected callers. `nightforge findings` proposes lessons from failed checks and review history. Search reviewed lessons with `nightforge recall "timestamps"`. `nightforge share timestamp-policy "Use UTC for storage"` explicitly adds a new shared lesson. Search that library with `recall --shared`. Shared records stay out of provider prompts unless you deliberately copy a lesson into the current project with `learn`.

## Walk through an empty project

Run from the NightForge checkout. Choose a fresh directory. The two copy commands supply a regression test and sample implementation so the walkthrough also works without an AI account. In your own project, replace these with the approved work.

```sh
project="$(mktemp -d)/project"
nightforge start "$project" --idea "Clamp numeric inputs to a configured range."
nightforge -C "$project" prompt plan
nightforge -C "$project" check bounds -- python -m unittest discover -v
nightforge -C "$project" task create --file examples/project/task.json
cp examples/project/test_limits.py "$project/"
nightforge -C "$project" approve --task NF-101
nightforge -C "$project" verify --task NF-101  # expected failure, missing limits.py
cp examples/project/limits.py "$project/"
nightforge -C "$project" verify --task NF-101
nightforge -C "$project" evidence show --task NF-101
```

The first verify exits 1 because the implementation is missing. The second reports a pass and a `fixed` comparison against the same approved baseline. Read the tests, implementation and logs. Only after confirming the criteria, record the review and finish.

```sh
nightforge -C "$project" review accept --task NF-101 --by owner --note "Checked normal, out-of-range and inverted limits."
nightforge -C "$project" finish --task NF-101
nightforge -C "$project" learn "Test inverted limits alongside normal boundary cases."
nightforge -C "$project" report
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
| Codex | Print or save a local prompt | Optional |
| Grok Bots | Exchange JSON or import a proposed GitHub issue with GitHub CLI | Optional |
| Poteto stack | Pin five reviewed skill documents from a local community port checkout | Optional |
| Scheduler | Your own clock invokes one due job per `tick` | Optional |

### How pstack fits

[Poteto’s pstack](https://github.com/cursor/plugins/tree/main/pstack) supplies workflow guidance. NightForge handles task state and runs the approved checks. The optional adapter uses the [community port at a tested revision](https://github.com/michael-denyer/pstack-claude/tree/ef14a979d2c0769e98d11ec2d45ac0a41ceaea6c). After reviewing the source, register it once per project using the [pstack setup instructions](docs/configuration.md#3-poteto-stack-pstack).

| Handoff | Skills selected | What to look for |
| --- | --- | --- |
| `prompt plan` | poteto-mode, interrogate, show-me-your-work | Assumptions, decisions, testable milestones |
| `prompt implement --task ID` | poteto-mode, tdd, show-me-your-work | Reproduction, targeted correction, evidence |
| `prompt review --task ID` | poteto-mode, blast-radius, show-me-your-work | Affected callers, behavior changes, missing checks |

The same routing applies to `codex` invocations. By default the prompt references local files. With `pstack --inline /path/to/port` it embeds the three selected documents. Inspect the prompt before sharing, especially in inline mode. NightForge checks the five pinned files before each handoff. It does not install plugin hooks, run a separate pstack agent or guarantee that a model followed a skill. Use `nightforge pstack off` to disconnect.

### How to use one or several agents

1. **You + local tools.** Follow either walkthrough. You can stop here and use all local verification features.
2. **Codex.** Print with `prompt plan` or save with `codex plan`. At level 2, save an implementation prompt for an approved task. At level 3, `run --task ID` prepares the next handoff. No command starts Codex.
3. **Grok Bot.** Give one coordinator just the goal, constraints and check names. Use [the copyable instructions](docs/configuration.md#4-grok-bots). Save the proposal as JSON or use `task import-issue --repo OWNER/REPO --number 42`. It enters as a draft. You inspect and approve it locally. Return a reviewed `export --task ID` and relevant evidence. A bot cannot invoke your local CLI through this exchange.
4. **Separate reviewer.** Inspect the reviewer's JSON locally and import with `assess --task ID --file ../review.json`. Revision notes appear in the next handoff. Final acceptance stays with you.

### Operating more than one project

Run `nightforge dashboard` inside a registered project. Open the private link printed in the terminal. Search tasks and lessons, inspect the exact commands, approve drafts and monitor results. Stop with Ctrl-C. The dashboard never launches implementation or verification.

| Need | Starting command | Details |
| --- | --- | --- |
| Save work before a risky change | `checkpoint before-change` | [Recovery and evidence](docs/operations.md#recovery-and-evidence) |
| Guard a custom check | `protect 'ci/**'` before approval | [Check integrity](docs/operations.md#check-integrity) |
| Understand a change | `analyze --focus app.py` | [Source analysis](docs/operations.md#source-analysis) |
| Check subscription policy | `policy` | [Resource limits](docs/operations.md#resource-limits) |
| Run independent tasks | `parallel A B --jobs 2` | [Private working copies](docs/operations.md#private-working-copies) |
| Schedule an audit or briefing | `routine --help` | [Scheduling](docs/operations.md#scheduling) |
| Pause execution | `stop` then `resume` after inspection | [Emergency pause](docs/operations.md#emergency-pause) |

Each row omits the `nightforge` prefix. See the [full operating guide](docs/workflows.md) for all 12 task kinds, task schema, exit codes, recovery and autonomy levels.

## Compatibility and validation

This build targets macOS and Linux with Python 3.11+. The test suite exercises provider adapters with local doubles. Live account access, exact model behavior, plugin hook execution and bot provisioning remain outside that guarantee. Existing 0.1 profiles remain readable. Inspect and reapprove open tasks created before the protected-file checks. Re-register old example IDs only in a fresh project.

## Development

```sh
python -m unittest discover -v
python -m pip install ruff==0.15.12
ruff check .
ruff format --check .
python examples/demo.py --with-node
```

CI exercises the installed CLI and tests on macOS and Linux. Tests check that handoffs launch no provider processes. No live account or API billing is needed for tests. See [design notes](docs/design.md) for attribution and limits.

## License

Copyright © 2026 Sorin Birchi. NightForge is available under the [MIT License](LICENSE). Keep the copyright and permission notice in copies or substantial portions of the software. External services and separately installed tools, including pstack, retain their own terms.
