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

## `@codex` dispatch comment guide

Engineering Lead sends one approved assignment for this head. In Cloud, select the model and effort in the composer. For a previously proven mention route, copy the following into a separate PR comment. Replace all placeholders.

```text
@codex Implement the approved goal of <PR URL> on <branch> at <SHA>. Read worker.md or the supplied kickoff. Respect the scope and exclusions above. Run the stated checks, report the tested revision, actual output and remaining risks. Return a patch if you cannot update this branch. Stop before merge or deployment.
```

- Attempt, dispatch mode and task link — <record actual acknowledgment or blocked>
- Model and effort — <requested and observed separately, unknown if unavailable>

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
- [ ] CI passed on this head. Missing, skipped and failed checks are disclosed.
- [ ] QA demonstrated the behavior and a separate reviewer verified the patch.
- [ ] Owner notified for final acceptance. No automatic merge or deployment.
