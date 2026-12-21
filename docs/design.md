# Design and provenance

## Why a portable harness?

The owner should be able to move from a blank prototype to an established software repository without copying a private agent environment into either project. The stable parts are a small task contract, explicit local approval, reproducible checks and a decision record. The variable parts are the toolchain, acceptance criteria, project policy and available agents.

The original NightForge proposal and the owner's Lauren Tan setup guide motivated this independent implementation. [Lauren Tan's All Code Is Slop (Except Mine)](https://ai.engineer/talks/O_zcc6Xl12g-all-code-is-slop-except-mine) and [OpenAI's harness engineering account](https://openai.com/index/harness-engineering/) inform the design. Prefer APIs that rule out invalid states, then native static checks and executable feedback, then concise judgment-oriented instructions and human review. Convert recurring defects into durable checks. Add parallel workers only after proving one task can be evaluated.

The [Cursor pstack project](https://github.com/cursor/plugins/tree/main/pstack) and [community port](https://github.com/michael-denyer/pstack-claude) are optional sources of workflow guidance. The harness does not redistribute their code. No affiliation, provider endorsement or measured productivity improvement is claimed.

## Boundaries

| Layer | Contents | Owner |
| --- | --- | --- |
| Personal | CLI installation, optional Codex skills, provider preferences | Engineer |
| Private project | Approved checks, task records, logs, project brief and lessons | Engineer |
| Repository | Source, tests, build, CI, architecture and contribution policies | Maintainers |

The initial codenames map to responsibilities. HEIMDALL is coordination, HEPHAESTUS implementation, AEGIS verification, MIMIR decisions and evidence, SENTINEL review, BIFROST handoffs and CHRONOS scheduled jobs. LEGION runs tasks in private copies. ARACHNE maps source imports and their callers. These are responsibilities inside one harness.

## Implementation map

- [core.py](../nightforge/core.py) discovers project roots, stores profiles, validates tasks and computes snapshots. A per-project advisory lock serializes cooperative CLI invocations. JSON files are replaced atomically. Project identity uses the canonical checkout path.
- [runner.py](../nightforge/runner.py) starts approved argument vectors without implicit shell expansion, records pre/post state and limits output and time. Each check starts with an interrupted marker so crashes cannot leave an older pass as the newest attempt. Human review requires current evidence.
- [agents.py](../nightforge/agents.py) routes twelve kinds of work into prompts, references pinned skills and invokes Codex. The loop retries ordinary verification failures within budget. A fresh Codex review invocation can share model blind spots. Independent review needs a separate person or provider.
- [bridge.py](../nightforge/bridge.py) reads GitHub issues into the same draft validator used for files. No issue contents become command lines.
- [queue.py](../nightforge/queue.py) stores a due time and snapshot, rejects drift and claims one job. [cli.py](../nightforge/cli.py) owns user-facing transitions and reports.
- [evidence.py](../nightforge/evidence.py) handles protected paths, checkpoints, attachments and isolated checks. [insights.py](../nightforge/insights.py) covers planning, lessons, starter templates and source graphs.
- [orchestration.py](../nightforge/orchestration.py) coordinates advisory reviews, isolated worker copies and recurring jobs. [dashboard.py](../nightforge/dashboard.py) serves a local project console.
- [Tests](../tests/test_cli.py) exercise the local workflow, negative cases and provider doubles. [Demo](../examples/demo.py) exercises the installed entry point.

## What evidence means

Git snapshots include HEAD, branch, status, tracked diff statistics, index digest and file content fingerprint for tracked and non-ignored untracked paths. Plain directories use regular files and symlink text. Symlink targets outside the project, ignored dependencies, environment changes, tool versions and remote services are outside the fingerprint. Submodule directories are rejected. Use a separate checkout for each component. Large repositories incur full-file hashing cost.

Evidence contains command arguments, working directory, timestamps, duration, exit code, outcome and a private log path. Logs retain the first MiB of merged stdout and stderr with best-effort redaction. Diff statistics are not a patch archive. Inspect actual files, new files and Git diffs before review. A passing test cannot establish untested behavior. Finished records describe the reviewed point in time.

## Trust model and limits

- Only use trusted checkouts and toolchains on the host. Git can consult local configuration and filters. Approved commands can load changed scripts, access the network, write files and read HOME. Environment filtering and process groups do not isolate hostile code. Use a disposable VM or container with minimal credentials for unfamiliar code. Review changed tests and CI before relying on them.
- Private files and reviewer names rely on local OS account integrity. Anyone with the same access can edit state. This is a personal workflow, not tamper-proof attestation or authenticated separation of duties. Keep the state location private and outside target folders. Do not share it between untrusted accounts.
- Never put secrets in command arguments, notes, issue bodies or briefs. Logs may contain secrets despite redaction. Review exports, prompts, diffs and provider retention policies before sending anything. Codex calls can transmit project context. Grok receives only what you choose to share or separately connect.
- Timeout handling kills the started process group. Independently detached jobs and external services may persist. Attempt and time limits do not bound API charges. Use separate provider limits. File snapshots cannot prevent concurrent edits by unrelated tools. Keep one task owner per checkout.
- The CLI provides no automatic merge, publishing, remote write, bot provisioning or implicit cross-project lesson sharing. Pinning skills checks only the five referenced documents. Scheduled work needs an external clock. macOS and Linux are targeted. Native Windows lacks the POSIX locking and process semantics used here.

## Technical references

[Python subprocess](https://docs.python.org/3/library/subprocess.html) · [File locks](https://docs.python.org/3/library/fcntl.html) · [Git status](https://git-scm.com/docs/git-status) · [Git ls-files](https://git-scm.com/docs/git-ls-files) · [GitHub CLI](https://cli.github.com/manual/gh_issue_view) · [Codex](https://developers.openai.com/codex/noninteractive/) · [Grok Bot](https://docs.grok.com/grok-bot/overview) · [Setuptools](https://setuptools.pypa.io/) · [Ruff](https://docs.astral.sh/ruff/) · [GitHub Actions](https://docs.github.com/actions)
