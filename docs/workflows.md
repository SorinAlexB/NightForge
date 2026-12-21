# Operating guide

## Choose a starting point

| Situation | First move | Evidence to require |
| --- | --- | --- |
| An idea, no files | `nightforge start ./new --idea "…"` then `nightforge -C ./new prompt plan` | One user journey, constraints, open choices and a test |
| Empty Git checkout | Run `start . --idea "…"` at its root | First milestone can work before the first commit |
| Existing folder without Git | `onboard .` | All regular files and symlink targets enter the fingerprint |
| Existing Git project | `onboard .`, inspect policies, status, native checks and CI | Establish baseline failures before edits |
| Existing project with a new objective | `brief "…"` then `prompt plan` | Preserve existing behavior and approval scope |
| Monorepo | Register checks with `check --cwd subdir name -- command` | Include affected packages and shared interfaces |
| Third-party contribution | Check maintainer rules and work in your own isolated checkout | Focused diff and applicable checks, no personal config in PR |
| Concurrent work | Separate checkouts or worktrees, one owner per checkout | Each root requires its own profile, then reverify combined changes |
| Offline / unavailable AI | Use local create, approval, verify, review and finish | Same executable checks and owner inspection |

`start` creates a directory if absent. It never picks a language, initializes Git, installs a toolchain or writes application files. A plain directory can later become a Git repository at the same path. Refresh onboarding and reverify after that change. To explore evolving requirements, update the brief and create a distinct task per milestone. Never edit an approved JSON record directly.

## Task contract

Use [the self-test task](../examples/self.json) as a template. Required fields are a unique project-local `id`, a nonempty `objective`, one or more `acceptance_criteria` and 1–16 registered check names in `verification`. Identifiers begin with an ASCII letter or digit and permit letters, digits, hyphens and underscores up to 64 characters. Additional fields are optional.

| Field | Rule |
| --- | --- |
| kind | Defaults to feature. See below. |
| depends_on | Earlier project task IDs. Each must reach finished status before execution. |
| non_goals | List of out-of-scope changes |
| max_attempts | 1–10, default 2 per check and independently per implementation, per approval |
| timeout_seconds | 1–3600, default 300 per subprocess |
| project_id | If supplied, must equal the root directory name |
| requires_human_approval | Only true is accepted |

See [advanced operations](operations.md) for guarded checks, recovery, scheduled work and the dashboard.

Unknown fields, command strings in place of check IDs and duplicate task IDs fail validation. A check must be registered before import. For a new stack you can approve a known interpreter and future test path before that file exists, then inspect generated tests before running them.

### Selecting an engineering workflow

| kind | Example | Strong evidence |
| --- | --- | --- |
| idea | Choose storage for a local notebook | Tested assumption and explicit unresolved tradeoffs |
| prototype | Puzzle bounds | Edge cases and a minimal playable or executable slice |
| feature | Web form | Success, validation error, keyboard and runtime checks |
| bug | Zero retries ignored | Failing reproduction then passing regression |
| refactor | Extract parser | Characterization tests and unchanged public output |
| migration | Schema evolution | Disposable data, compatibility check and rollback rehearsal |
| audit | Defensive configuration review | Read-only findings with test fixtures and mitigations |
| maintenance | Update a library | Baseline, dependency changes and compatibility checks |
| performance | Response time budget | Repeatable workload and before/after distribution |
| release | Candidate validation | Reproducible build, smoke checks, recovery plan |
| docs | CLI tutorial | Execute examples from a clean environment |
| test | Financial rounding | Independently calculated reference values and boundary cases |

These kinds change the handoff instructions. You define the actual checks. Audit and release tasks disallow the built-in Codex implementation path. Use read-only review and trusted checks. An issue, prompt or task kind cannot grant authorization to access systems.

## Approval, verification and repair

1. Read `profile` and `task list`. Inspect the proposed task with `evidence show --task ID`. Check commands and project scripts, then `approve --task ID` to capture a baseline and command definitions.
2. Implement manually or use the [agent guide](configuration.md). A baseline failure can be recorded by verifying before implementation. This consumes one check attempt.
3. Run `verify --task ID`. Use `--check NAME` for one criterion. A single check pass can leave the task approved. Every required check must pass on the same current tree for verified status.
4. Inspect the JSON evidence and log paths. Review tracked and staged edits, new files, tests and actual runtime results. If a fix is needed use `review revise --task ID --by owner --note "explanation"`, correct the problem and verify again.
5. Use `review accept --task ID --by owner --note "evidence inspected"` then `finish --task ID`. Closing is local bookkeeping. Commit, merge and deploy separately according to policy.
6. Use `learn "lesson"` for reviewed, project-specific guidance. Prefer implementing recurring fixes as regression tests, rule changes or safer APIs. Use `report` for counts, check duration and task status. Counts include failed attempts and earlier approvals.

### Recovery

| Result | Action |
| --- | --- |
| fail | Read the log and fix the root cause. Do not mask the error. |
| timeout / interrupted | Inspect remaining processes and local files. A started attempt remains recorded. Resume explicitly. |
| not_run | Restore the missing executable or working directory. Re-register changed commands and approve again. |
| empty_suite | Python unittest reported zero tests. Correct discovery or add tests. Other frameworks need their own empty-suite guard. |
| changed | A check or read-only agent changed observed files. Inspect the change, put generated artifacts elsewhere and rerun. |
| stale | Files, Git state or approved commands changed. Reapprove if needed and rerun all checks and review. |
| blocked / exhausted | Review previous evidence before renewing approval. Reapproval resets budgets, preserves history and discards current acceptance. |
| wrong scope | `cancel --task ID` and create a corrected task with a new ID. Finished and cancelled records are terminal. |
| project busy | Another invocation holds the project lock. To interrupt foreground work use Ctrl-C in its terminal. Cancel prevents future work after the lock is released. |

Execution commands return 0 for successful subprocess results or an idle scheduler, 1 for failed or blocked execution, 2 for invalid input, policy rejection or an operational error. Inspection commands can return 0 while reporting failed historical checks. Read the status field. An agent process exiting 0 is never a review decision.

## Autonomy

| Level | Maximum built-in agent operation |
| --- | --- |
| 0 | Manual work, local checks and printable prompts |
| 1 (default) | Read-only Codex planning and review |
| 2 | Explicit implementation of approved tasks |
| 3 | `run --task ID` uses bounded implement → verify → retry on ordinary failure → read-only review |
| 4 | An external scheduler may invoke a queued level 3 job once |

Levels are inclusive and per project. There is deliberately no automatic acceptance level. No command schedules cloud services. Before any unattended invocation use an isolated environment, enforce provider budgets outside NightForge and review the exact checks. A level 3 or 4 run will execute checks on newly written code.

```sh
nightforge level 4
nightforge schedule --task NF-002 --at "2030-01-01T22:00:00+02:00"
nightforge tick
nightforge report
nightforge level 1
```

Replace the example ID and time. Supply a timezone. Configure your scheduler to invoke the installed binary with `-C /absolute/project tick` and the same user, PATH, HOME and state location. Each tick claims at most one due job in ID order. Recurring audit and briefing routines run when no one-shot implementation is claimed. A changed project blocks the scheduled run. Jobs are claimed before execution and never replayed automatically after interruption. Lowering the level pauses queued work. Cancel queued tasks to retire them permanently. Explicit reapproval replaces queued status. Review the project before restarting. No monetary cap, recurring service or automatic model selection is built in.
