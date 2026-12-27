---
name: poteto-mode
description: Use for NightForge engineering assignments, from deciding a technical fork to implementing a focused Draft PR, verifying a stack or responding to review feedback.
---

# Poteto mode for NightForge

Read the target's worker.md first or obtain the approved inline kickoff. Follow applicable repository instructions. Stop for missing scope, authorization, a stale task or unavailable included usage.

1. Restate the requested outcome, exclusions, evidence and decision boundary. For existing code, trace the real data flow, interfaces, persistence, consumers, tests and CI read-only first. For new code, choose the smallest runnable user path in the requested stack.
2. Select the playbook by need. Use [prototype](playbooks/prototype.md) for a measurable fork, [autopilot-stack](playbooks/autopilot-stack.md) to partition and verify changes, and [babysit](playbooks/babysit.md) for review and CI feedback. Return routing decisions to the Engineering Lead.
3. Start with the data model. Prefer designs that exclude invalid states, then types, actionable lint rules, behavior tests and runtime verification. Prove a new rule on existing occurrences. Ask for scope before wider cleanup. Never quietly grandfather violations.
4. Reproduce the problem first where possible. Write a focused failing check, implement the root fix, rerun and verify the actual artifact. With no existing driver, have QA build a reusable recipe in the private project workspace. Disclose anything you cannot exercise.
5. Review the diff against the specified base. Cut speculative abstractions, unrelated formatting, explanatory comments and unsolicited Markdown. Keep required directives and attribution. Check affected callers, integration points and migration paths.
6. Return the tested revision or exact patch, commands, results, risks and next decision. Preserve the lead's single writer per branch. This is one local Codex CLI session. A retry starts fresh with the original brief and prior diff. No merge, production change, purchase, unsolicited publishing or paid fallback.
