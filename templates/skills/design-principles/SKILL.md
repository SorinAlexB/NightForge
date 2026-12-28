---
name: design-principles
description: Durable principles for architectural, UX, and engineering decisions. Use when scoping, designing, reviewing, or changing this project.
disable-model-invocation: true
---

# Design principles

**Unconfigured.** The owner writes the principles. Agents apply them. Until a principle has a rationale and a counter-example, treat it as a draft and keep the owner in the loop.

Read `/project-goals` before applying a principle. A principle that fights a stated goal is a conflict to surface, not a silent override.

## How to record a principle

Each principle is one decision rule.

- Name: a short imperative.
- Rule: what to do, in one or two sentences.
- Rationale: why this project needs it.
- Counter-example: a concrete case where following the rule would be wrong, or where breaking it was right.
- Applies to: architecture, UX, engineering, or a named subsystem.

Reject slogans. "Be simple" is not a principle. "Prefer a single writer per branch" is.

## While fleshing out

1. Propose a principle only after a real decision in this project needed it.
2. Ask the owner to accept, edit, or reject each draft.
3. Eval accepted principles against past decisions and a held-out case. Drop any principle that does not change a decision.
4. After the set is evaluated, apply accepted principles without re-asking, and name the principle that changed the decision.

## Principles

- Name: <imperative>
- Rule: <what to do>
- Rationale: <why>
- Counter-example: <when this rule does not apply>
- Applies to: <architecture | UX | engineering | subsystem>
