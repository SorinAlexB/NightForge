---
name: verify-app
description: Drive the actual application for this project and collect repeatable evidence for an independent reviewer.
---

# Verify the application

**Unconfigured.** QA must replace the placeholders and prove this recipe on a real build before reporting a pass. A missing driver or unavailable environment means blocked.

1. Inspect manifests, entry points, existing tests and CI. Record the platform, prerequisites, safe test account or disposable data, and how to reset it.
2. Identify the exact revision and any uncommitted changes. Record the base result and what this feature should change.
3. Build with <command>. Start <artifact> with <command>. Wait for <observable readiness signal> with a finite timeout.
4. Exercise <user action> through <real UI, CLI or protocol>. Assert <observable result> and independently inspect <side effect>. Include a negative case. For persistence, restart and inspect again.
5. For a regression, reproduce on the base, then repeat against the candidate. Verify existing behavior outside the change.
6. Stop the process and clean up only the test data you created. Record limitations, failures and skipped steps explicitly.

Keep drivers beside this file. Store sanitized outputs, screenshots or traces under `.nightforge/evidence/<task>/<head>/` locally. Report the head, commands, actual results and evidence accessible to reviewers. Never cite a private path as remote proof. Refresh stale steps whenever the product changes.
