# Operating the harness

All examples assume the target directory is already registered. Read [the first walkthrough](../README.md) before enabling automation. Use `nightforge SUBCOMMAND --help` for argument order.

## Check integrity

Approve commands from a trusted toolchain. A named check resolves to an executable, arguments, working directory and optional container image. A change to this definition requires reapproval. If you have an older profile with no protected file hashes, reapprove its open tasks.

```sh
nightforge protect 'ci/**'
nightforge check unit -- python3 -m unittest discover -v
nightforge approve --task NF-001
nightforge verify --task NF-001
```

Approval also snapshots existing test files, CI workflows, common build metadata and matching custom patterns. See [the precise patterns](../nightforge/evidence.py). Changes to or deletion of protected files block verification. Review the diff before approving the new definition. New tests are allowed. Review them too. File hashing cannot establish whether a test is meaningful or which code it loads.

Run a baseline check immediately after approval. Rechecking after edits can yield `fixed`, `regression`, `stable` or `still_failing`. These compare exit outcomes for a check, not individual assertions. A pre-existing failure still blocks acceptance. A baseline attempt counts against the budget.

## Isolated checks

Requires [Docker](https://docs.docker.com/engine/containers/run/) with a trusted local image. Check its digest first and pin it for repeatability. Docker must be able to read the checkout as UID 65534. Create a separate disposable copy if needed. Do not loosen permissions on sensitive projects.

```sh
nightforge check --image python:3.13-slim unit -- python -m unittest discover -v
nightforge approve --task NF-001
nightforge verify --task NF-001
```

The runner uses no pulls, no network, a read-only filesystem, a read-only project bind mount, a 64 MiB writable temporary area, one CPU, 512 MiB RAM, 128 processes, dropped capabilities and no privilege escalation. An unavailable runner or image never falls back to local execution. The entire directory, including ignored files and .git, is visible to the container. Use a sanitized checkout. This boundary covers only the check. It does not isolate Git discovery, providers, reviewers or the Docker daemon. Inspect Docker for leftover jobs if the host is interrupted.

## Recovery and evidence

```sh
nightforge checkpoint before-change
nightforge restore before-change ../recovered-copy
nightforge attach --task NF-001 --file ../preview.png
nightforge attach --task NF-001 --patch
nightforge evidence show --task NF-001
```

Checkpoint is an opt-in copy of tracked and non-ignored untracked files, or regular files in a plain directory. Symlinks and submodules are unsupported. Restore writes to a new external directory and compares file hashes. It never resets an active checkout. Git history, empty directories, ignored dependencies and metadata are outside the recovery contract. Review the recovered copy and carry back the changes you want. Keep independent backups.

Attach archives one existing file up to 100 MiB, including screenshots, recordings and test reports. Its digest and observed project fingerprint go into the task. Patch capture saves a binary-capable Git diff against the commit at approval, including any pre-existing tracked edits. Supply new files separately. Attachments are supplied evidence, never automatic proof. Protect the private directory because logs and patches may contain sensitive material.

## Source analysis

```sh
nightforge analyze
nightforge analyze --focus src/service.py
nightforge findings
nightforge learn "Test both sides of the import boundary."
nightforge recall "import boundary"
```

Python imports use AST parsing. JavaScript and TypeScript use relative import patterns. The report lists local edges, cycles, skipped syntax and transitive callers of a root-relative file. Treat it as a starting point for inspection. Dynamic imports, aliases and generated code may be missed. Other languages can register their native analysis tools as checks. Findings are suggestions derived from repeated failures, changes requested and baseline fixes. The owner chooses which to promote. Shared knowledge is a separate, explicit library. Local prompt retrieval ranks up to ten matching lessons and falls back to the latest lessons.

## Independent review

```sh
nightforge reviewer /absolute/path/to/trusted-review-command
nightforge assess --task NF-001
nightforge reviewer off
```

The command runs in the project as your user. It receives the review prompt on stdin. Give it only the access it needs. It must output a single JSON object, for example `{"verdict":"revise","note":"Show the empty input case."}`. The only verdicts are accept and revise. Nonzero exit, invalid JSON or a changed source tree interrupts the flow. In the automatic loop a revise result feeds the note back to implementation within remaining attempts. Acceptance stays advisory. It never calls `review accept` or `finish`. The built-in fallback runs a fresh Codex review and records output for a person to interpret. It is not a second model family.

## Resource limits

```sh
nightforge budget --input 1 --output 4 --usd 2 --tokens 50000 --seconds 900
nightforge briefing
```

Numbers are examples. Supply your own USD per million input and output tokens. Rates are stored per project. Thresholds apply to each task’s recorded Codex usage. Reports sum available JSON usage events and subprocess durations. They do not reconstruct provider billing, caching, failed requests or unreported costs. Standalone planning without a task and external tools are outside this meter. A configured budget blocks later task calls if usage is missing. Historical totals persist through reapproval. A single call can exceed a token or cost threshold. Enforce hard billing limits at the provider. A budget and a custom reviewer cannot be combined. Use `nightforge clear-budget` to explicitly remove this project’s thresholds.

## Private working copies

```sh
nightforge level 3
nightforge parallel NF-001 NF-002 --jobs 2
nightforge briefing
```

Approve independent tasks on the same baseline. The runner accepts up to eight IDs and four concurrent workers. Each gets a new source copy and separate evidence under the private batches directory. These copies omit Git metadata and ignored dependencies. Use external toolchains and relative paths. No branch or worktree is created. This isolation protects against accidental file overlap, not hostile agents. Check absolute paths in arguments, shared caches and access to external services.

Inspect the returned directories and conflict report. Overlap detection is by changed path. It cannot catch semantic conflicts. The original task enters `working_copy`. Integrate chosen edits into the main project manually, reapprove, rerun checks and review the combined result. If interrupted, inspect the batch directory recorded in the task before retrying. There is no automatic merge.

## Scheduling

```sh
nightforge level 4
nightforge routine morning --every 1440
nightforge routine quality --every 60 --task AUDIT-1
nightforge tick
nightforge unschedule quality
nightforge level 1
```

Use a previously approved task of kind audit for recurring checks. Intervals are in minutes. Routines are first due immediately. Call `tick` from your own scheduler with the correct project, credentials and state directory. Each invocation handles one due one-shot implementation first, then one due routine if no implementation was claimed. A briefing is written under private state. Audit routines stop working on drift, approval change or exhausted attempts. Reapprove and re-register after inspection. Use `schedule` for a single implementation as described in [workflows](workflows.md). Registering a routine never starts a service or sends a message.

## Emergency pause

`nightforge stop` creates a pause flag across projects sharing NIGHTFORGE_HOME, even when a project is locked. The runner checks it during local process execution and terminates the supervised process group. This cannot cancel already submitted remote requests or independently detached processes. Keep the pause in place until jobs have exited. Inspect recorded attempts and files, then use `nightforge resume`. Resuming only clears the flag. It never reruns a task.

## Dashboard

Run `nightforge dashboard` in the project. Keep the printed URL private. A random fragment token permits reading project data and approving a specific unchanged draft. The local server binds to 127.0.0.1 and polls the project every few seconds in the browser. Review commands and criteria before approving. The server has no endpoint for launching checks, running agents or closing a task. Anyone who obtains the URL and can reach the server could approve drafts. Close the server with Ctrl-C when finished.
