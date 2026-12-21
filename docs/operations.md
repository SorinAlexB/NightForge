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

Review a proposed response outside the project. Save a single JSON object such as `{"verdict":"revise","note":"Show the empty input case."}` and run `nightforge assess --task NF-001 --file ../review.json`. The two verdicts are accept and revise. The command requires fresh verification. It records advisory feedback only. A revise note is included in the next implementation handoff. Imported acceptance cannot close a task.

## Resource limits

`nightforge policy` reports the no-send rule. The harness has no automatic AI calls, pricing inputs, API keys or billing fallback. Verification attempts and process timeouts still apply. Provider balances and subscription windows are outside the harness.

## Private working copies

```sh
nightforge level 3
nightforge parallel NF-001 NF-002 --jobs 2
nightforge briefing
```

Approve independent tasks on the same baseline. The runner accepts up to eight IDs and four concurrent workers. Each gets a local handoff, a new source copy and separate evidence under the private batches directory. These copies omit Git metadata and ignored dependencies. Use external toolchains and relative paths. No branch or worktree is created. This isolation protects against accidental file overlap, not hostile agents. Check absolute paths in arguments, shared caches and access to external services.

Implement separately in each returned directory. Use `nightforge conflicts --task NF-001` to rescan after editing. Inspect the returned directories and conflict report. Overlap detection is by changed path. It cannot catch semantic conflicts. The original task enters `working_copy`. Integrate chosen edits into the main project manually, reapprove, rerun checks and review the combined result. If interrupted, inspect the batch directory recorded in the task before retrying. There is no automatic merge.

## Scheduling

```sh
nightforge level 4
nightforge routine morning --every 1440
nightforge routine quality --every 60 --task AUDIT-1
nightforge tick
nightforge unschedule quality
nightforge level 1
```

Use a previously approved task of kind audit with network-disabled Docker checks only. Host checks are blocked for recurring work. Intervals are in minutes. Routines are first due immediately. Call `tick` from your own scheduler with the correct project, credentials and state directory. Each invocation handles one due one-shot handoff first, then one due routine if no implementation was claimed. A briefing is written under private state. Audit routines stop working on drift, approval change or exhausted attempts. Reapprove and re-register after inspection. Use `schedule` for a single handoff as described in [workflows](workflows.md). Registering a routine never starts a service or sends a message.

## Emergency pause

`nightforge stop` creates a pause flag across projects sharing NIGHTFORGE_HOME, even when a project is locked. The runner checks it during local process execution and terminates the supervised process group. This cannot cancel already submitted remote requests or independently detached processes. Keep the pause in place until jobs have exited. Inspect recorded attempts and files, then use `nightforge resume`. Resuming only clears the flag. It never reruns a task.

## Dashboard

Run `nightforge dashboard` in the project. Keep the printed URL private. A random fragment token permits reading project data and approving a specific unchanged draft. The local server binds to 127.0.0.1 and polls the project every few seconds in the browser. Review commands and criteria before approving. The server has no endpoint for launching checks, running agents or closing a task. Anyone who obtains the URL and can reach the server could approve drafts. Close the server with Ctrl-C when finished.
