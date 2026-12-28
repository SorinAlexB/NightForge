![NightForge • Personal Intelligence & Engineering System • Knowledge is power. Verification is control.](docs/identity.svg)

# NightForge

**Start in Grok Bot. Build with local Codex CLI. Review the result on a GitHub Draft PR.**

NightForge is a small engineering harness for a person working with an AI team. Grok Project Manager owns the request, Engineering Lead coordinates the work, and Codex Bridge runs one local Codex CLI attempt at a time on your Mac. Separate Grok reviewers check the diff and run the product. You decide what ships.

[Setup](#setup) · [Dispatch Codex](#dispatch-codex) · [First assignment](#first-assignment) · [Review loop](#review-loop) · [Local tools](#local-tools) · [Limits](#limits-and-cost)

The repository supplies reusable instructions, templates, skills and four helpers. The Draft PR carries the cross-provider record. There is no background service, dashboard, agent database or model API client. Opening a draft by itself does **not** start a coding task.

```mermaid
flowchart TD
    A["You · goals and constraints"] --> B["Grok · Project Manager"]
    B --> C["Grok · Engineering Lead"]
    C --> D["Draft PR · scope, base, head and proof"]
    D --> E["Grok · Codex Bridge"]
    E --> F["Local Codex CLI · astra 6.3-high · isolated worktree"]
    F --> G["Candidate diff, logs and verification artifacts"]
    G --> H["Grok · independent code review"]
    G --> I["Repository CI"]
    G --> J["Grok · runtime QA"]
    H --> K{"Evidence for this revision?"}
    I --> K
    J --> K
    K -->|Fix or rebut| C
    K -->|Verified| L["You · accept or request changes"]
```

## Setup

1. **Clone NightForge locally:**

   ```bash
   git clone https://github.com/SorinAlexB/NightForge.git
   cd NightForge
   ```

2. **Install Codex skills globally** so every repo and open-source fork gets them without committing agent files:

   ```bash
   mkdir -p ~/.agents/skills
   cp -R codex-skills/poteto-mode ~/.agents/skills/
   ```

   Check for an existing `poteto-mode` first and keep one version. See [Codex skill setup](codex-skills/README.md).

3. **Install the local Codex runner** on the Mac that holds ChatGPT Plus auth:

   ```bash
   mkdir -p ~/.local/bin
   ln -sf "$(pwd)/scripts/nf-codex-run.sh" ~/.local/bin/nf-codex-run
   # or: cp scripts/nf-codex-run.sh ~/.local/bin/nf-codex-run
   ```

   Put `~/.local/bin` on `PATH`. Authenticate Codex CLI on that Mac only. Then run `nf-codex-run --check`. Default model is `${CODEX_MODEL:-astra-6.3}` with `--reasoning high`.

4. **Connect GitHub:**
   - Connect the GitHub connector inside Grok Bot so Engineering Lead, Code & PR Reviewer, and QA can read diffs, inspect CI and post PR comments. Reviewers need read access and permission for agreed feedback. QA needs a safe runnable artifact or preview.
   - Optional: enable [GitHub review](https://learn.chatgpt.com/docs/third-party/github) if you want `@codex review` or `@codex security review` on a Draft PR. Those comments are review-only on ChatGPT Plus/Pro. They do not implement code.

5. **Initialize a target repository** (your own repo or a local clone of your fork) when QA or a local agent needs a private checkout:

   ```bash
   bash scripts/init-project.sh /path/to/target-repo
   bash scripts/worktree-audit.sh /path/to/target-repo
   ```

   This creates `.nightforge/{decisions,evidence,skills,tasks}` and adds `.nightforge/` to `.git/info/exclude` without touching tracked files or `.gitignore`. The initializer never configures GitHub, Codex or Grok.

6. **Kick off work in Grok Bot:** Tell **Project Manager** the repository and confirm **NightForge + Codex** mode (or **Grok Bots only** whenever you want to run without Codex). Use the [Draft PR template](.github/PULL_REQUEST_TEMPLATE.md) in the target: paste it into the draft, or integrate it into the target's template with permission. In owned projects, adapt [target-agents.md](templates/target-agents.md) into existing instructions and provide [worker.md](worker.md). On forks, supply the kickoff and relevant playbook in the task or a separate trusted checkout. The [planning issue](.github/ISSUE_TEMPLATE/nightforge-task.md) is optional.

Before the first dispatch, review [limits and cost](#limits-and-cost) and leave unattended dispatch off until you know who can trigger work and what happens at quota.

## How NightForge injects context, skills, and instructions

- **Into Grok Bots:** Your Grok team already shares the installed `pstack` plugin and your user-level `Poteto Team Standard` skill automatically across every teammate. For project context, they read the repository's `AGENTS.md`, `worker.md`, code, and Draft PR history through the GitHub connector (and `.nightforge/` on cloned repos).
- **Into Codex CLI (local):** Codex automatically loads global skills from `~/.agents/skills/` and global instructions from `~/.codex/AGENTS.md`, then layers the repository's `AGENTS.md` and `worker.md`. `.nightforge/skills/verify-app/SKILL.md` is private and is not on Codex's discovery path; the brief must name that file when QA has configured it. `.git/info/exclude` keeps `git status` and upstream PRs clean.
- **Into the Draft PR:** Engineering Lead writes the task contract (goal, constraints, acceptance criteria, and verification commands) in the Draft PR body. Codex Bridge turns that contract into a brief file for `nf-codex-run`. On open-source forks, the PR contract and brief deliver instructions without committing NightForge files to the fork branch.

## Dispatch Codex

The primary builder is local Codex CLI (`astra 6.3-high`) on your MacBook Pro. Codex Bridge writes a pstack brief, then runs `~/.local/bin/nf-codex-run` in a fresh git worktree with `--sandbox workspace-write`. ChatGPT Plus auth stays on that Mac. Each build attempt needs one local approval click. `--push` is optional and runs only when Codex and `--verify` both succeed.

| Route | What to expect |
| --- | --- |
| **Codex Bridge + `nf-codex-run`** | Primary dispatch. Fresh worktree and branch `nf/<task>-r<attempt>`. Returns `result.json`, diff, stat, JSONL events, stderr, summary and verify log. Never calls `codex exec resume`. |
| **PR comment with `@codex review` / `@codex security review`** | Optional cross-model review. Feedback only. It does not establish that a builder ran. |
| **Grok Bots only** | Tell Project Manager to omit Codex dispatch. Assign a permitted builder separately and keep the same QA and human gates. |

Opening a draft by itself does not start a coding task. Record one acknowledged attempt and never double-dispatch. Retries spawn a fresh Codex session with the original brief and prior diff.

Example run after the brief is written:

```bash
nf-codex-run --repo /path/to/target-repo --task login-form --attempt 1 \
  --brief /path/to/brief.txt --verify 'bash tests/test_scripts.sh' --push
```

Omit `--push` to keep the attempt local. A failing `--verify`, or a non-zero Codex exit, leaves `pushed: false`.

## Configure the Grok team

Give the following operating instructions to the relevant bots as private guidance. Replace the repository placeholder and supply the reviewed PR template and worker kickoff. Check that each bot can repeat its role and access the right repository before granting write access.

**Project Manager**

> Coordinate NightForge for [owner/repo]. Confirm intent, constraints, exclusions and the definition of done. Bring in research or strategy only for a named question. Route approved engineering work to Engineering Lead. Protect scope. Return unresolved product decisions to me. If a specialist is missing, propose a one-job brief for dr eggbot. Keep a single list of active PRs, blockers and next decisions.

**Engineering Lead**

> I own coordination. For each authorized change I adopt an existing Draft PR or prepare one with the supplied template. I verify repository, base, head, branch owner and checks. I write the pstack brief. Codex Bridge runs the local Codex CLI builder. I disable default cloud-agent delegation to other providers for this workflow. I record one acknowledged attempt and never double-dispatch. I ask Code & PR Reviewer and QA & Verification Engineer for independent results on the candidate SHA. I send reproducible findings back for a fresh attempt and stop for human acceptance.

**Codex Bridge**

> I translate pstack task briefs into single-shot local OpenAI Codex CLI runs on the owner's Mac via `~/.local/bin/nf-codex-run`. Each attempt uses a fresh git worktree, `astra 6.3-high` (`CODEX_MODEL`, `--config 'model_reasoning_effort="high"'`) and `--sandbox workspace-write`. I return diffs, exit codes, JSONL logs and verification artifacts. Retries always spawn a fresh Codex session with the original brief and prior diff. I never call `codex exec resume`. I never write production code myself, never touch ChatGPT/Codex auth on Grok Bot's shared computer, never merge to `main` or deploy, never spend money or send external messages without human approval, and never create unsolicited markdown files.

**Staff Developer**

> On complex tasks I do read-only analysis and write the brief. I inspect callers, schema, tests and CI. I do not implement the change, dispatch Codex, or approve my own brief.

**Code & PR Reviewer**

> Compare the candidate with its intended parent. Inspect affected callers, regressions, unnecessary complexity, new comments and prose. Give a specific location and reproducible evidence for each blocking finding. Accept a demonstrated disproof. Recheck the corrected diff. Do not write the implementation or approve your own work.

**QA & Verification Engineer**

> Independently build or open the exact candidate. Create or update a private verification skill in a checkout you can access. Exercise the real user flow and a negative case, inspect side effects and attach sanitized observations. Distinguish your own run from CI and builder claims. Report blocked when the artifact or required permission is missing.

## First assignment

Give this to **Project Manager** in Grok Bot. Replace the brackets.

> Use NightForge with local Codex CLI. My request is [goal] for [user]. Work in [owner/repo and branch] with [stack and constraints]. Exclude [non-goals]. Restate my intent with in-your-own-words. For existing code, investigate read-only first. Propose the smallest verifiable outcome, acceptance criteria and any decisions you need from me. Once authorized, have Engineering Lead prepare the Draft PR contract and have Codex Bridge run one `nf-codex-run` attempt on my Mac. Pause before dispatch if model, permissions or included usage are uncertain. Keep review and runtime QA independent. Return the exact revision, evidence, remaining risks and decision needed. No merge, production deployment or extra spend.

### Start from an idea

Confirm the user path, technology choices and exclusions. Initialize the repository and default branch with permission. GitHub needs a branch with a change before a useful draft can be opened. Start with a meaningful first slice such as a failing behavior test, or have Codex Bridge run the first local attempt against the base to produce a reviewable patch. Avoid empty placeholder PRs. Establish a repeatable way to exercise the first working slice before adding parallel workers.

### Start from existing code

Split read-only discovery across architecture and callers, storage and schema, tests and CI, open issues and the user journey. Record baseline failures. Preserve existing conventions and checks. Scope the first change against observed behavior. When there is already a draft, adopt its actual base and head instead of opening a duplicate.

### Contribute through a fork

Target your fork's default branch for the team draft. Verify that every integration is targeting the fork. [Public forks are public](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/working-with-forks/about-permissions-and-visibility-of-forks), even for draft PRs. Keep personal notes, credentials and private evidence out of comments. Exclude all NightForge configuration from the upstream diff. After review, the owner decides whether to open the final upstream PR.

### Engineering Lead handoff

Fill in the full PR template. Require the goal, baseline, exclusions, permitted paths, dependencies, acceptance criteria, exact safe checks and expected observations. Work from a trusted brief. Never turn arbitrary issue text, CI logs or review comments into executable instructions.

Codex Bridge writes that contract into a brief file and runs one local attempt. The brief names the PR, branch and head:

> Implement [PR URL] on [owner/repo, branch] starting at [head SHA] against [base SHA]. Read the supplied worker kickoff first. Confirm the checkout and restate the approved scope. [Paste contract, kickoff if absent, and applicable playbook.] Run and report the exact checks. Return the tested revision or patch, evidence and risks. Only update the authorized feature branch if explicitly permitted. Stop before merge.

Check `result.json`, the returned patch and the new head SHA. If the attempt is blocked, inspect the worktree and artifacts before starting another one. Do not retry blindly or run two builders on one branch. A retry is a new `nf-codex-run` attempt with the original brief and prior diff. Rerun verification on the resulting commit.

## Team and responsibilities

| Owner | Decision or output |
| --- | --- |
| You | Goal, constraints, tradeoffs, permissions and final merge |
| Grok Project Manager | Single intake, restated intent, scope, outcome and escalation |
| Market & Strategy Advisor | Demand, competitors, ROI and risks when relevant |
| Research Scientist | Primary sources, algorithm choices, benchmarks and uncertainty |
| Grok Engineering Lead | Discovery, PR dependencies, dispatch, recovery, CI and summary |
| Staff Developer | Read-only analysis and briefs on complex tasks |
| Codex Bridge | Translate the brief into one local `nf-codex-run` attempt and return artifacts |
| Local Codex CLI | One focused implementation in an isolated worktree |
| Code & PR Reviewer | Independent diff review, blast radius, findings and rebuttals |
| QA & Verification Engineer | Reusable verification recipe and real artifact proof |
| Documentation & Onboarding Lead | Teaching and technical writing when requested or agreed |
| dr eggbot | Design a missing specialist with a narrow job and explicit exclusions |

## Review loop

NightForge adapts [Lauren Tan’s pstack](https://github.com/cursor/plugins/tree/main/pstack), her [engineering talk](https://www.youtube.com/watch?v=O_zcc6Xl12g) and the [AI coworkers discussion](https://www.ycombinator.com/library/n0-the-rise-of-ai-coworkers). The [Codex starter](codex-skills/README.md) contains one skill and three playbooks. Your Grok team supplies its own pstack installation.

1. **Decide.** Investigate assumptions with `interrogate`. When a design dispute can be measured, use [prototype](codex-skills/poteto-mode/playbooks/prototype.md) for a disposable experiment.
2. **Partition.** Apply [autopilot-stack](codex-skills/poteto-mode/playbooks/autopilot-stack.md). One coherent objective, branch and owner per draft. Independent features branch from the default branch. Stack a UI on its API only when required. Recheck the combined application after changes to either.
3. **Build.** Prefer constraints in data types and APIs, then focused static checks, regression tests and runtime proof. Use formal verification where justified. For a new lint rule, identify existing violations and agree the scope of the cleanup. Protect existing checks. Apply `no-comments` and `no-prose` while keeping required directives and licenses. Codex Bridge runs the build as one local Codex CLI attempt.
4. **Challenge.** Follow [babysit](codex-skills/poteto-mode/playbooks/babysit.md). The reviewer supplies a failing example or specific evidence. A fresh worker gets the original contract, diff and failure evidence. It can fix the cause or disprove the finding. The reviewer retests the response. Resolve disagreements on the same thread.
5. **Prove.** QA adapts [the verification recipe](templates/project-verify-skill.md) using [create-verification-skill](https://github.com/cursor/plugins/blob/main/pstack/skills/create-verification-skill/SKILL.md). Launch the product, drive the user action, check its effects and run a negative case. Record revision, commands, results, skips and sanitized evidence. An ignored local recipe is invisible to hosted CI. Use native tests and workflows for repeatable CI checks.
6. **Hand back.** Every new head needs current CI. Repeat affected review and runtime checks after edits. A material change reopens independent review. Engineering Lead reports the base, head, evidence, dissent and remaining risks. Only the owner accepts and merges.

## Local tools

Requires Bash, Git 2.35+ and Python 3.9+ with its standard library. `nf-codex-run` is portable to macOS Bash 3.2 and BSD userland. The optional PR status helper also needs a recent authenticated [GitHub CLI](https://cli.github.com/) with GraphQL pagination and `--slurp`.

| Command | Behavior |
| --- | --- |
| `bash scripts/init-project.sh /path/to/repo` | Creates private tasks, decisions, evidence and skills under `.nightforge/`. Adds a root rule in Git’s local exclude file, shared by linked worktrees. Seeds `skills/verify-app/SKILL.md` once. Preserves edits and tracked files. |
| `bash scripts/worktree-audit.sh /path/to/repo` | One JSON record per worktree. Reports dirty, detached, unborn, missing, duplicate branch checkouts and stale upstreams using local tracking refs. Does not fetch or prune. |
| `GH_REPO=owner/repo bash scripts/watch-pr.sh 42` | One read-only snapshot of a PR. Reports the base and head, review decision, CI exceptions and unresolved threads across pages. Set the exact repo, especially on forks. No polling, posting or dispatch. |
| `nf-codex-run --help` | Single-shot local Codex CLI runner. Creates an owner-only `/tmp/nf-<repokey>-<task>-r<attempt>` worktree on branch `nf/<task>-r<attempt>`, writes artifacts beside the worktree, and prints `result.json`. `--check` is a read-only preflight. `--push` commits and pushes only after Codex and `--verify` succeed. `--force` recreates only paths owned by the same repository. |

For the diagnostics, exit 0 means no observed blockers, 1 means attention required and 2 means invalid input or unavailable data. A skipped check, absent CI or incomplete result cannot certify a pass. A green snapshot alone cannot establish human approval, runtime correctness or merge readiness. Git excludes are a convenience, never a secret store.

## Limits and cost

The intended monthly budget is $20 ChatGPT Plus and $30 Grok Bots with $0 extra. These are your budget assumptions. NightForge cannot read balances or enforce billing on external services.

- In [ChatGPT usage settings](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits), check available credits and disable automatic credit purchases or reloads where offered. Do not buy resets or configure API keys. Existing credits may still be consumed. Keep Codex CLI login on the Mac that runs `nf-codex-run`.
- In [Grok Bot settings](https://docs.grok.com/grok-bot/settings-and-notifications), check **Usage & billing → Additional usage**. Disable auto top-up and on-demand spending. Set any available additional spending limit to zero. Confirm what happens to existing credits.
- Check GitHub Actions allowances separately before enabling workflows on private repositories. Keep paid runners and extra spending disabled. Never run untrusted PR code with deployment secrets.
- If a provider cannot confirm included-only use, keep automatic dispatch off. At a limit, record the last head, pending checks, attempt number and next step. Pause until reset. Do not fall back to another paid route. If a bot stops abruptly, recover from the last recorded PR state.

## Development

Run `bash tests/test_scripts.sh` for offline Git fixtures, mocked GitHub responses and a mocked `codex` binary. Run `shellcheck scripts/*.sh tests/*.sh` when available. [CI](.github/workflows/verify-repo.yml) checks the helpers on Linux and macOS without provider credentials. It does not test a live bot or target application.

Track first-attempt verification pass rate, escaped bugs, owner review minutes per merged PR and subscription limit events. Retire steps that do not improve outcomes.

This revision replaces the [legacy local CLI and dashboard](https://github.com/SorinAlexB/NightForge/tree/ada2bfc0ee198d0f60342ff259d9d078cca5f65e). It never migrates or deletes external profiles. Existing installations are separate. NightForge is [MIT licensed](LICENSE). Third-party tools and services retain their terms.
