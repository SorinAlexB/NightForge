## Goal

<One user-visible outcome and why it matters>

## Context

- Repository, PR owner and feature branch — <owner/repo, lead, branch>
- Base and starting head — <branch, SHA, SHA>
- Dependency — <parent PR or none>
- Baseline — <current behavior, existing failures and reproduction>

## Constraints

- Allowed files or components — <scope>
- Out of scope — <exclusions>
- Worker kickoff — <path in this checkout or inline instructions>
- Budget — included subscription usage only. Stop if unavailable or uncertain.

## Acceptance criteria

- [ ] <action, observable result and side effect>
- [ ] <edge case or regression>

## Verification commands

<Exact working directory, setup, safe commands, expected observations and cleanup>

## Builder dispatch

Engineering Lead writes the approved brief. In `grok-plus-codex` mode, Builder Bridge runs one local attempt on the owner's computer. In `grok-only` mode, Staff Developer builds with Cloud Agents. In `codex-only` mode, the owner runs local Codex CLI:

```text
nf-codex-run --repo <path> --task <slug> --attempt <N> --brief <file> --verify '<checks>'
```

Default model is `astra-6.3` with `--reasoning high` and `--sandbox workspace-write`. Add `--push` only after Codex and `--verify` succeed. Retries use a new `--attempt`, the original brief and the prior diff. Never call `codex exec resume`.

- Attempt, worktree, branch and `result.json` — <record artifacts or blocked>
- Model and effort — <requested and observed separately, unknown if unavailable>
- Optional review — `@codex review` / `@codex security review` only. These comments do not implement code.

## Verification output

- Candidate head and base — <SHAs>
- Checks — <commands, exit codes, totals, skips and CI links>
- Runtime — <actual user path, observed outcome and sanitized evidence>
- Independent review — <finding, fix or disproof, reviewer and revision>

## Risks

<Remaining uncertainty, rollback, or blocked step and next action>

## Checklist

- [ ] Scope met without unrequested Markdown or explanatory comments.
- [ ] No secrets, private configuration or tracked `.nightforge/` files.
- [ ] CI passed on this exact head. Missing, skipped and failed checks are disclosed.
- [ ] QA demonstrated the behavior and a separate reviewer verified the patch.
- [ ] Owner notified for final acceptance. No automatic merge or deployment.
