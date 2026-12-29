![NightForge • Personal Intelligence & Engineering System • Knowledge is power. Verification is control.](docs/identity.svg)

# NightForge

**Pick a run mode. Build on a Draft PR. You decide what ships.**

NightForge is a small engineering harness for one person working with AI builders and reviewers. It runs on macOS, Linux, or WSL. The builder can be local Codex CLI, a future local CLI such as Claude CLI, or Grok Bot Cloud Agents. Review stays independent. You keep the merge.

[Run modes](#run-modes) · [Limits and cost](#limits-and-cost) · [Setup walkthrough](#setup-walkthrough) · [Roster](#nightforge-roster) · [Dispatch](#dispatch) · [Review loop](#review-loop) · [Local tools](#local-tools)

The repository supplies reusable instructions, templates, skills and four helpers. The Draft PR carries the cross-provider record. There is no background service, dashboard, agent database or model API client. Opening a draft by itself does **not** start a coding task.

```mermaid
flowchart TD
    A["You · goals and constraints"] --> B["Project Manager"]
    B --> C["Engineering Lead"]
    C --> D["Draft PR · scope, base, head and proof"]
    D --> E{"Run mode"}
    E -->|Grok Bots + Codex| F["Builder Bridge · local Codex CLI"]
    E -->|Grok Bots only| G["Staff Developer · Cloud Agents"]
    E -->|Codex only| H["Local Codex CLI"]
    F --> I["Candidate diff, logs and verification artifacts"]
    G --> I
    H --> I
    I --> J["Code and PR Reviewer"]
    I --> K["Repository CI"]
    I --> L["QA and Verification Engineer"]
    J --> M{"Evidence for this revision?"}
    K --> M
    L --> M
    M -->|Fix or rebut| C
    M -->|Verified| N["You · accept or request changes"]
```

## Run modes

Pick one mode before setup.

1. **Grok Bots + Codex** (`grok-plus-codex`) — recommended. Grok Bots orchestrate, review, and QA. Local Codex CLI builds. Credentials stay on your computer.
2. **Grok Bots only** (`grok-only`) — Grok Bots plus built-in Cloud Agents. `Staff Developer` is the builder. No local Codex CLI required.
3. **Codex only** (`codex-only`) — local Codex CLI with NightForge `worker.md`, `AGENTS.md`, and skills. No Grok Bots required.

## Limits and cost

You basically need **one ChatGPT Plus subscription and one Grok Bots subscription**.

- **Grok Bots + Codex:** both subscriptions.
- **Grok Bots only:** the Grok Bots subscription.
- **Codex only:** the ChatGPT Plus subscription.

NightForge cannot read balances or enforce billing. Keep extra spend off. If a provider cannot confirm included-only use, keep automatic dispatch off. At a limit, record the last head, pending checks, attempt number and next step. Pause until reset.

Check GitHub Actions allowances separately before enabling workflows on private repositories. Never run untrusted PR code with deployment secrets.

## Setup walkthrough

This walkthrough assumes you have never used NightForge, Codex CLI, or Grok Bot.

### Step 1: Clone the repo and pick your run mode

1. Confirm **Git**, **Bash**, and **Python 3.9+** are installed:

   ```bash
   git --version
   bash --version
   python3 --version
   ```

   Install [Git](https://git-scm.com/downloads) if `git --version` fails. NightForge helpers need Bash and Python 3.9 or newer.
2. Open a terminal:
   - macOS: open the **Terminal** app.
   - Linux: open your terminal app.
   - Windows: open **WSL** (Ubuntu or another Linux distro) and use that Linux terminal. Do not run these commands in PowerShell.
3. Clone NightForge and enter the folder:

   ```bash
   git clone https://github.com/SorinAlexB/NightForge.git
   cd NightForge
   ```

4. Choose one run mode from [Run modes](#run-modes). Write it down. Later steps depend on it.
5. Confirm you are in the NightForge folder:

   ```bash
   ls README.md AGENTS.md worker.md scripts/nf-codex-run.sh
   ```

   You should see those four names.

If your mode is **Grok Bots + Codex** or **Codex only**, do Step 2. If your mode is **Grok Bots only**, skip Step 2.

If your mode is **Grok Bots + Codex** or **Grok Bots only**, do Steps 3 and 4. If your mode is **Codex only**, skip Steps 3 and 4.

### Step 2: Install Codex CLI, log in, and install the NightForge runner

Do this on the same computer that will run the builds. ChatGPT Plus login stays on that computer.

1. Check whether Codex CLI is already installed:

   ```bash
   command -v codex
   codex --version
   ```

   If those commands print a path and a version, skip to login.

2. If Codex CLI is missing, install it with one of these official methods.

   macOS or Linux, including WSL:

   ```bash
   curl -fsSL https://chatgpt.com/codex/install.sh | sh
   ```

   Or, if you already use npm:

   ```bash
   npm install -g @openai/codex
   ```

   Or, on macOS with Homebrew:

   ```bash
   brew install --cask codex
   ```

   Official install docs: [Codex CLI](https://learn.chatgpt.com/docs/codex/cli).

3. Close the terminal, open a new one, and check again:

   ```bash
   command -v codex
   codex --version
   ```

4. Log in with your ChatGPT Plus account:

   ```bash
   codex login
   ```

   A browser window opens. Sign in with the ChatGPT Plus account. If this computer has no browser, use:

   ```bash
   codex login --device-auth
   ```

5. Confirm the login:

   ```bash
   codex login status
   ```

6. From the NightForge folder, install the runner:

   ```bash
   mkdir -p ~/.local/bin
   ln -sf "$(pwd)/scripts/nf-codex-run.sh" ~/.local/bin/nf-codex-run
   ```

   If you prefer a copy instead of a link:

   ```bash
   cp scripts/nf-codex-run.sh ~/.local/bin/nf-codex-run
   chmod +x ~/.local/bin/nf-codex-run
   ```

7. Put `~/.local/bin` on `PATH` if it is not already there.

   Check:

   ```bash
   echo "$PATH"
   ```

   If you do not see `.local/bin`, add it once.

   bash:

   ```bash
   echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
   source ~/.bashrc
   ```

   zsh (default on many Macs):

   ```bash
   echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
   source ~/.zshrc
   ```

8. Verify the runner. This check is read-only:

   ```bash
   nf-codex-run --check
   ```

   You want `preflight: ok`. If it says `codex: NOT FOUND` or `not logged in`, fix Step 2 before continuing.

9. Install the Codex skills so every repo can use them. This step is required for **Grok Bots + Codex** and **Codex only**:

    ```bash
    mkdir -p ~/.agents/skills
    for src in codex-skills/*/ templates/skills/*/; do
      name=$(basename "$src")
      dest="$HOME/.agents/skills/$name"
      if [ -e "$dest" ]; then
        printf 'Skipping existing skill: %s\n' "$name"
      else
        cp -R "$src" "$dest"
      fi
    done
    ```

    This loop is safe to re-run. It skips any skill folder that already exists in `~/.agents/skills/` and prints a note instead of overwriting it. Check for an existing `poteto-mode` first and keep one version. The loop copies `poteto-mode`, its three playbooks, and the three elemental skills. See [Codex skill setup](codex-skills/README.md).

### Step 3: Install the official Marketplace plugin and bots

Do this only for **Grok Bots + Codex** or **Grok Bots only**.

Install the official **pstack** plugin first. It is plugin ID `9717366` and supplies Lauren Tan's 60 upstream pstack skills to Grok Bots. Open the [Grok Bot Marketplace Plugins tab](https://cursor.com/grok-bot/link/v1/marketplace?tab=plugins) and add `pstack`. If you skip this, Step 4's bootstrap prompt installs it with `SearchPlugins("pstack")` and `InstallPlugin` when it is missing. Never recreate or vendor the official `pstack` Marketplace plugin. Install it from the Marketplace (`9717366`).

Then install these bots from the official Grok Bot Marketplace. Do not recreate them with AI. Do not ask `dr eggbot` to clone them.

Open each link and add the bot:

1. **Engineering Lead** (required for Grok modes)  
   [grokbot://app/v1/bot-template?id=Ks3X7JpD-6I86s3zkJFRh](grokbot://app/v1/bot-template?id=Ks3X7JpD-6I86s3zkJFRh)  
   Marketplace page: [https://x.ai/bot/marketplace/bots/engineering-lead](https://x.ai/bot/marketplace/bots/engineering-lead)

2. **dr eggbot** (recommended)  
   [grokbot://app/v1/bot-template?id=_jOdbfkB16zxu7MRcmReE](grokbot://app/v1/bot-template?id=_jOdbfkB16zxu7MRcmReE)  
   Marketplace page: [https://x.ai/bot/marketplace/bots/dr-eggbot-v2](https://x.ai/bot/marketplace/bots/dr-eggbot-v2)

3. **tinkabot** (recommended)  
   [grokbot://app/v1/bot-template?id=-hmCmHB0ynJGvSKxeINfS](grokbot://app/v1/bot-template?id=-hmCmHB0ynJGvSKxeINfS)  
   Marketplace page: [https://x.ai/bot/marketplace/bots/tinkabot](https://x.ai/bot/marketplace/bots/tinkabot)

If a bot with that exact name is already on your account, skip it. Leave the Marketplace instructions intact.

### Step 4: Bootstrap the missing NightForge custom bots

Do this only for **Grok Bots + Codex** or **Grok Bots only**.

Send this prompt to your main Grok Bot. Replace the brackets. Do not change your starred main bot.

```text
Bootstrap NightForge from https://github.com/SorinAlexB/NightForge.

Read templates/grok-bots-bootstrap.md, templates/team-manifest.json, templates/team-standard-skill.md, and the three elemental skills under templates/skills/.

My run mode is [grok-plus-codex | grok-only | codex-only].
Optional specialists I want: [none | Staff Developer | Documentation & Onboarding Lead | Research Scientist | Market & Strategy Advisor].
Install recommended Marketplace bots dr eggbot and tinkabot: [yes | no].

Rules:
- Never touch or modify my starred main Grok Bot.
- Check existing bots by name and skip any already present. This bootstrap is safe to re-run.
- Ensure the official pstack Marketplace plugin (9717366) is installed. Check with SearchPlugins("pstack") and InstallPlugin if it is missing. Never recreate or vendor the official pstack Marketplace plugin. Install it from the Marketplace (9717366). If my run mode is codex-only, skip installing the pstack Grok Bot plugin.
- Save these four skills into my global Grok Bot skills library with UpdateSkill and scope user. Skip any that already exist unless I asked to refresh them: nightforge-team-standard from templates/team-standard-skill.md, design-principles from templates/skills/design-principles/SKILL.md, project-goals from templates/skills/project-goals/SKILL.md, and empirical-research from templates/skills/empirical-research/SKILL.md.
- Install Marketplace bots only from their exact grokbot://app/v1/bot-template?id= links, or SearchBotTemplates with those ids. Never recreate, overwrite, or AI-clone a Marketplace bot. Never ask dr eggbot to clone a Marketplace bot.
- Create only missing NightForge custom bots from templates/team-manifest.json for my run mode and optional specialist picks.
- Skip Builder Bridge in grok-only mode. Auto-include Staff Developer in grok-only mode.
- Report what you installed, created, skipped, and confirm my starred main Grok Bot was left unchanged.
```

The bootstrap is Marketplace-first. One prompt installs the `pstack` plugin, saves `nightforge-team-standard` and the three elemental skills into the shared skills library, installs the Marketplace bots, and creates the missing custom bots. Custom bots come from `templates/team-manifest.json`. The `pstack` plugin and Marketplace bots come from Step 3. **Codex only** skips Steps 3 and 4 and does not install the `pstack` Grok Bot plugin.

### Step 5: Start your first project

**Grok Bots + Codex** or **Grok Bots only:** message **Project Manager**. Copy, fill the brackets, and send:

```text
Use NightForge. My run mode is [grok-plus-codex | grok-only].
My request is [goal] for [user].
Work in [owner/repo and branch] with [stack and constraints].
Exclude [non-goals].
Restate my intent with in-your-own-words.
Confirm the run mode before routing.
For existing code, investigate read-only first.
Propose the smallest verifiable outcome, acceptance criteria, and any decisions you need from me.
Once authorized, have Engineering Lead prepare the Draft PR contract.
Keep review and runtime QA independent.
Return the exact revision, evidence, remaining risks, and decision needed.
No merge, production deployment, or extra spend.
```

**Codex only:** open the target repository in a terminal and start Codex:

```bash
cd /path/to/target-repo
codex
```

Then paste:

```text
Read the globally installed skills in ~/.agents/skills/: poteto-mode, design-principles, project-goals, and empirical-research.
Read this target repo's AGENTS.md if it exists.
Read NightForge worker.md from /path/to/NightForge/worker.md, or from this repo if it was copied here.
My request is [goal] for [user].
Work on a feature branch. Open or update a Draft PR. Do not merge.
Restate my intent, propose the smallest verifiable outcome, and wait for my approval before editing.
Run the repository checks and report the exact revision and evidence.
```

Optional for any mode: initialize a private NightForge workspace in the target repo when QA or a local agent needs a checkout. Run these from the NightForge checkout, not from the target repo:

```bash
cd /path/to/NightForge
bash scripts/init-project.sh /path/to/target-repo
bash scripts/worktree-audit.sh /path/to/target-repo
```

This creates `.nightforge/{decisions,evidence,skills,tasks}` and adds `.nightforge/` to `.git/info/exclude` without touching tracked files or `.gitignore`. Copy `templates/skills/design-principles`, `templates/skills/project-goals`, and `templates/skills/empirical-research` into the target's `.agents/skills/` when that project should own them.

Use the [Draft PR template](.github/PULL_REQUEST_TEMPLATE.md) in the target. In owned projects, adapt [target-agents.md](templates/target-agents.md) and provide [worker.md](worker.md). The [planning issue](.github/ISSUE_TEMPLATE/nightforge-task.md) is optional.

## NightForge roster

Marketplace bots are installed from the official Grok Bot Marketplace. Custom bots are created by the NightForge bootstrap.

### Core bots

| Bot | Source | What it does |
| --- | --- | --- |
| **Project Manager** | NightForge custom bootstrap | Single point of contact. Locks intent with `in-your-own-words`, confirms the run mode, routes work, and sends approval notifications. Never writes prod code, merges, deploys, spends money, or sends external messages unapproved. |
| **Engineering Lead** | Official Grok Bot Marketplace · `@poteto` · [template](grokbot://app/v1/bot-template?id=Ks3X7JpD-6I86s3zkJFRh) | Owns the delivery loop: decomposes work, delegates, chases CI, reviews, and stalls. Never codes inline. Install from the Marketplace. Optionally link `poteto-team-standard` without replacing its Marketplace core. |
| **Builder Bridge** | NightForge custom bootstrap | Translates `pstack` task briefs into single-shot local CLI runs. Default builder is Codex CLI via `scripts/nf-codex-run.sh`. Extensible to Claude CLI or future builders. Credentials stay local. Skipped in `grok-only` mode. |
| **Code & PR Reviewer** | NightForge custom bootstrap | Independent adversarial diff reviewer. Uses the `pstack` review loop, `no-comments`, `no-prose`, and the inverse trust pyramid. |
| **QA & Verification Engineer** | NightForge custom bootstrap | Independent live verifier. Runs the real app or tests and collects artifact-first proof before any PR is marked ready. |

### Optional specialist bots

| Bot | Source | Why it is optional |
| --- | --- | --- |
| **Staff Developer** | NightForge custom bootstrap | Auto-included in `grok-only` mode as the builder. Optional when local Codex or another CLI is the sole builder. |
| **Documentation & Onboarding Lead** | NightForge custom bootstrap | Only needed for repos with heavy architecture or onboarding docs. |
| **Research Scientist** | NightForge custom bootstrap | Domain-agnostic generalist researcher. Accepts any subject, paper, product, idea, or course. Uses `/empirical-research` as its core skill. Never modifies code, opens PRs, merges, deploys, sends external messages, or spends money. Optional unless you want deep research or thesis-grade investigation. |
| **Market & Strategy Advisor** | NightForge custom bootstrap | Only needed for product positioning, pricing, or GTM tradeoffs. |

### Recommended official Marketplace ecosystem bots

| Bot | Source | What it does |
| --- | --- | --- |
| **dr eggbot** | Official Grok Bot Marketplace · `@poteto` · [template](grokbot://app/v1/bot-template?id=_jOdbfkB16zxu7MRcmReE) | Designs sharp new one-job bots when a project genuinely needs a custom specialist that is not on the Marketplace, and periodically audits your bots and routines. Install from the Marketplace. Never use it to recreate a Marketplace bot. |
| **tinkabot** | Official Grok Bot Marketplace · `@poteto` · [template](grokbot://app/v1/bot-template?id=-hmCmHB0ynJGvSKxeINfS) | Wraps external APIs into clean MCP plugins and agent skills. Install from the Marketplace. |

You remain the owner of goals, constraints, permissions, and the final merge.

## Elemental project skills

Lauren Tan's three elemental skills live as NightForge templates. Copy them into a target project's `.agents/skills/` when you want that project to own them.

| Skill | What it is for |
| --- | --- |
| [`/design-principles`](templates/skills/design-principles/SKILL.md) | Durable principles for architecture, UX, and engineering decisions. |
| [`/project-goals`](templates/skills/project-goals/SKILL.md) | How success is measured for the project and each subsystem. |
| [`/empirical-research`](templates/skills/empirical-research/SKILL.md) | Research any new ask against those principles, goals, the codebase, and primary sources. |

Every NightForge bot consults these three skills when scoping, designing, researching, reviewing, or verifying work. Stay in the loop while you flesh them out and evaluate them. `scripts/init-project.sh` does not copy these files. It only creates the private `.nightforge/` workspace.

## How NightForge injects context, skills, and instructions

- **Into Grok Bots:** After bootstrap, every Grok Bot has `nightforge-team-standard`, `design-principles`, `project-goals`, and `empirical-research` in the shared skills library. The upstream `pstack` plugin supplies the core pstack skills to all Grok Bots alongside those shared skills. Engineering Lead can also use `poteto-team-standard` without losing its Marketplace core. For project context, bots read the repository's `AGENTS.md`, `worker.md`, code, Draft PR history, and any project copy of the three elemental skills through the GitHub connector, and `.nightforge/` on cloned repos.
- **Into Codex CLI (local):** Codex loads global skills from `~/.agents/skills/`, including `poteto-mode` and the three elemental skills after Step 2.9, and global instructions from `~/.codex/AGENTS.md`, then layers the repository's `AGENTS.md`, `worker.md`, and project-local skills under `.agents/skills/`. `.nightforge/skills/verify-app/SKILL.md` is private and is not on Codex's discovery path; the brief must name that file when QA has configured it. `.git/info/exclude` keeps `git status` and upstream PRs clean.
- **Into the Draft PR:** Engineering Lead writes the task contract in the Draft PR body. Builder Bridge turns that contract into a brief file for `nf-codex-run`. On open-source forks, the PR contract and brief deliver instructions without committing NightForge files to the fork branch.

## Dispatch

| Mode | Builder | What to expect |
| --- | --- | --- |
| **Grok Bots + Codex** | Builder Bridge + `nf-codex-run` | Fresh worktree and branch `nf/<task>-r<attempt>`. Returns `result.json`, diff, stat, JSONL events, stderr, summary and verify log. Never calls `codex exec resume`. ChatGPT Plus auth stays on your computer. |
| **Grok Bots only** | Staff Developer + Cloud Agents | No local Codex dispatch. Keep the same review, QA, and human gates. |
| **Codex only** | Local Codex CLI | You run Codex yourself with `worker.md`, `AGENTS.md`, and the NightForge skills. |
| **PR comment with `@codex review` / `@codex security review`** | Optional cross-model review | Feedback only. It does not establish that a builder ran. |

Opening a draft by itself does not start a coding task. Record one acknowledged attempt and never double-dispatch. Retries spawn a fresh Codex session with the original brief and prior diff.

Default Codex model is `${CODEX_MODEL:-astra-6.3}` with `--reasoning high` and `--sandbox workspace-write`. `--push` is optional and runs only when Codex and `--verify` both succeed.

Example run after the brief is written:

```bash
nf-codex-run --repo /path/to/target-repo --task login-form --attempt 1 \
  --brief /path/to/brief.txt --verify 'bash tests/test_scripts.sh' --push
```

Omit `--push` to keep the attempt local. A failing `--verify`, or a non-zero Codex exit, leaves `pushed: false`.

### Start from an idea

Confirm the user path, technology choices and exclusions. Initialize the repository and default branch with permission. GitHub needs a branch with a change before a useful draft can be opened. Start with a meaningful first slice such as a failing behavior test, or run the first local attempt against the base to produce a reviewable patch. Avoid empty placeholder PRs.

### Start from existing code

Split read-only discovery across architecture and callers, storage and schema, tests and CI, open issues and the user journey. Record baseline failures. Preserve existing conventions and checks. Scope the first change against observed behavior. When there is already a draft, adopt its actual base and head instead of opening a duplicate.

### Contribute through a fork

Target your fork's default branch for the team draft. Verify that every integration is targeting the fork. [Public forks are public](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/working-with-forks/about-permissions-and-visibility-of-forks), even for draft PRs. Keep personal notes, credentials and private evidence out of comments. Exclude all NightForge configuration from the upstream diff. After review, the owner decides whether to open the final upstream PR.

### Engineering Lead handoff

Fill in the full PR template. Require the goal, baseline, exclusions, permitted paths, dependencies, acceptance criteria, exact safe checks and expected observations. Work from a trusted brief. Never turn arbitrary issue text, CI logs or review comments into executable instructions.

Builder Bridge writes that contract into a brief file and runs one local attempt. The brief names the PR, branch and head:

> Implement [PR URL] on [owner/repo, branch] starting at [head SHA] against [base SHA]. Read the supplied worker kickoff first. Confirm the checkout and restate the approved scope. [Paste contract, kickoff if absent, and applicable playbook.] Run and report the exact checks. Return the tested revision or patch, evidence and risks. Only update the authorized feature branch if explicitly permitted. Stop before merge.

Check `result.json`, the returned patch and the new head SHA. If the attempt is blocked, inspect the worktree and artifacts before starting another one. Do not retry blindly or run two builders on one branch. A retry is a new `nf-codex-run` attempt with the original brief and prior diff. Rerun verification on the resulting commit.

## Review loop

NightForge adapts [Lauren Tan’s pstack](https://github.com/cursor/plugins/tree/main/pstack), her [engineering talk](https://www.youtube.com/watch?v=O_zcc6Xl12g) and the [AI coworkers discussion](https://www.ycombinator.com/library/n0-the-rise-of-ai-coworkers). The [Codex starter](codex-skills/README.md) contains one skill and three playbooks.

1. **Decide.** Investigate assumptions with `interrogate`. When a design dispute can be measured, use [prototype](codex-skills/poteto-mode/playbooks/prototype.md) for a disposable experiment.
2. **Partition.** Apply [autopilot-stack](codex-skills/poteto-mode/playbooks/autopilot-stack.md). One coherent objective, branch and owner per draft. Independent features branch from the default branch. Stack a UI on its API only when required. Recheck the combined application after changes to either.
3. **Build.** Prefer constraints in data types and APIs, then focused static checks, regression tests and runtime proof. Use formal verification where justified. For a new lint rule, identify existing violations and agree the scope of the cleanup. Protect existing checks. Apply `no-comments` and `no-prose` while keeping required directives and licenses. The chosen builder runs one attempt.
4. **Challenge.** Follow [babysit](codex-skills/poteto-mode/playbooks/babysit.md). The reviewer supplies a failing example or specific evidence from the current head. Block only on a live repro. Stop after two review rounds. A fresh worker gets the original contract, diff and failure evidence. It can fix the cause or disprove the finding. The reviewer retests the response. Resolve disagreements on the same thread.
5. **Prove.** QA adapts [the verification recipe](templates/project-verify-skill.md) using [create-verification-skill](https://github.com/cursor/plugins/blob/main/pstack/skills/create-verification-skill/SKILL.md). Launch the product, drive the user action, check its effects and run a negative case. Record revision, commands, results, skips and sanitized evidence. An ignored local recipe is invisible to hosted CI. Use native tests and workflows for repeatable CI checks.
6. **Hand back.** Every new head needs current CI. Repeat affected review and runtime checks after edits. A material change reopens independent review. Engineering Lead reports the base, head, evidence, dissent and remaining risks. Only the owner accepts and merges.

## Local tools

Requires Bash, Git 2.35+ and Python 3.9+ with its standard library. Run the helper commands from the NightForge checkout. `nf-codex-run` is portable to macOS Bash 3.2 and BSD userland, and runs on Linux and WSL. The optional PR status helper also needs a recent authenticated [GitHub CLI](https://cli.github.com/) with GraphQL pagination and `--slurp`.

| Command | Behavior |
| --- | --- |
| `bash scripts/init-project.sh /path/to/repo` | Creates private tasks, decisions, evidence and skills under `.nightforge/`. Adds a root rule in Git’s local exclude file, shared by linked worktrees. Seeds `skills/verify-app/SKILL.md` once. Preserves edits and tracked files. |
| `bash scripts/worktree-audit.sh /path/to/repo` | One JSON record per worktree. Reports dirty, detached, unborn, missing, duplicate branch checkouts and stale upstreams using local tracking refs. Does not fetch or prune. |
| `GH_REPO=owner/repo bash scripts/watch-pr.sh 42` | One read-only snapshot of a PR. Reports the base and head, review decision, CI exceptions, exact-head check runs and unresolved threads across pages. Set the exact repo, especially on forks. No polling, posting or dispatch. |
| `nf-codex-run --help` | Single-shot local Codex CLI runner. Creates an owner-only `/tmp/nf-<repokey>-<task>-r<attempt>` worktree on branch `nf/<task>-r<attempt>`, writes artifacts beside the worktree, and prints `result.json`. `--check` is a read-only preflight. `--push` commits and pushes only after Codex and `--verify` succeed. `--force` recreates only paths owned by the same repository. |

For the diagnostics, exit 0 means no observed blockers, 1 means attention required and 2 means invalid input or unavailable data. A skipped check, absent CI or incomplete result cannot certify a pass. A green snapshot alone cannot establish human approval, runtime correctness or merge readiness. Git excludes are a convenience, never a secret store.

## Development

Run `bash tests/test_scripts.sh` for offline Git fixtures, mocked GitHub responses, a mocked `codex` binary, and team-manifest validation. Run `shellcheck scripts/*.sh tests/*.sh` when available. [CI](.github/workflows/verify-repo.yml) checks the helpers on the exact commit on Linux and macOS without provider credentials. Windows stays on WSL, which is covered by the Linux job. It does not test a live bot or target application.

Track first-attempt verification pass rate, escaped bugs, owner review minutes per merged PR and subscription limit events. Retire steps that do not improve outcomes.

This revision replaces the [legacy local CLI and dashboard](https://github.com/SorinAlexB/NightForge/tree/ada2bfc0ee198d0f60342ff259d9d078cca5f65e). It never migrates or deletes external profiles. Existing installations are separate. NightForge is [MIT licensed](LICENSE). Third-party tools and services retain their terms.
