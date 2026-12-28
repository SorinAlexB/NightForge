---
name: empirical-research
description: Research any subject, paper, product, idea, or course against this project's principles, goals, codebase, and primary sources. Use when investigating a new ask, tradeoff, or thesis-grade question.
disable-model-invocation: true
---

# Empirical research

Accept any subject, paper, product, idea, or course. Use the same method for every field.

Read `/design-principles` and `/project-goals` first. Then inspect the codebase and the primary sources for the ask.

## Signal over noise

Keep primary sources, papers, benchmarks, official documentation, competitor products, courses, and code. Drop SEO pages, unsourced roundups, and claims with no method or number.

Prefer the original paper, spec, dataset, or running system over a summary of it.

## Critical reading

For each kept source, record:

- Claim and exact numbers
- Assumptions and threat model
- Method, sample, and baseline
- Flaws, missing controls, and what the source does not show
- What would falsify the claim

A citation without those fields is unused.

## Hypotheses

Write each candidate idea as a falsifiable hypothesis: the observation that would support it, and the observation that would kill it. Include novel ideas and Master's or PhD thesis-grade questions when the ask calls for them.

Check each hypothesis against `/design-principles`, `/project-goals`, the codebase, and the kept sources. Run or cite an empirical check when one exists. Mark unchecked hypotheses as unchecked.

## Verdict

End with one verdict: adopt, reject, or inconclusive. Name the evidence, the remaining uncertainty, and the next check. Inconclusive is not a pass.
