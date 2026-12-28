---
name: project-goals
description: How success is measured for the overall project and each subsystem. Use when scoping, prioritizing, verifying, or judging whether work is done.
disable-model-invocation: true
---

# Project goals

**Unconfigured.** The owner writes the goals. Agents measure against them. Until a goal has an observable metric, a target threshold, and a verification method, treat it as a draft and keep the owner in the loop.

Read `/design-principles` before proposing a tradeoff. A goal that violates an accepted principle is a conflict to surface.

## Overall project

- Outcome: <who benefits and what changes>
- Metric: <observable measure>
- Target: <threshold and unit>
- Verification: <command, artifact, or user path>
- Non-goals: <explicit exclusions>

## Subsystems

Repeat for each subsystem.

- Name: <subsystem>
- Metric: <observable measure>
- Target: <threshold and unit>
- Verification: <command, artifact, or user path>
- Non-goals: <explicit exclusions>

## While fleshing out

1. Prefer a metric a stranger can recompute from an artifact.
2. Ask the owner to accept, edit, or reject each draft goal.
3. Eval accepted goals against a real run. Drop any goal that cannot be checked.
4. After the set is evaluated, refuse work that cannot name the goal it moves.

A skipped check, missing baseline, or proxy such as "the build passed" does not meet a goal.
