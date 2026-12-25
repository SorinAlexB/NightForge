# Autopilot stack

1. Read the worker kickoff. The lead confirms the approved queue, scope, owners, usage boundaries and stop conditions. Establish a repeatable check and a real behavior demonstration on one change before expanding parallel work.
2. Draw the dependencies. Give each coherent outcome one owner and one feature branch. Independent PRs target the default branch. Dependents target the parent branch. Agree shared interfaces before concurrent edits. Consolidate inseparable work.
3. Start each draft with a meaningful change. Attach the contract, current revision and next check. Delegate one attempt per head, verify acknowledgment and preserve the decision trail. A fresh worker replaces a stopped worker only with the full prior context.
4. The owner proves the patch on the real artifact, cleans the diff and reports the candidate SHA. Independent workers rerun checks, inspect affected callers and exercise the user path. Use the babysit playbook for failures. Require evidence before dismissing, accepting or blocking a finding.
5. When a parent changes, notify the owner to refresh dependent branches safely. Inspect downstream diffs relative to their parents and test the combined result. Every new head needs current CI. Repeat affected checks on small fixes and full independent verification for new behavior or material changes. Recheck integration after base changes.
6. Return each PR, head, evidence, remaining risks and verdict to the human. Hold any change that weakens a gate. Never bypass approvals. Stop before merge, deployment or any further push after handoff.
