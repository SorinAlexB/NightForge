# Project instructions

Read `worker.md` before editing. If it is unavailable, obtain the approved worker kickoff from the task. Respect the nearest repository instructions. Load `poteto-mode` and consult `design-principles`, `project-goals`, and `empirical-research` by default on every run. Prefer a project copy under `.agents/skills/` when present. Otherwise use the global copies in `~/.agents/skills/`.

- Product and boundaries — <purpose, allowed paths and exclusions>
- Setup and entry point — <dependencies and command>
- Static checks — <exact commands and working directory>
- Behavior checks — <exact commands and expected observations>
- Runtime proof — <safe fixture, real user path, expected effect and cleanup>
- Private verification skill — read `.nightforge/skills/verify-app/SKILL.md` by path when it exists

Match the approved Draft PR and revision. Implementation runs as one local CLI attempt in an isolated worktree, or as one Cloud Agent attempt in grok-only mode. Fix the cause, preserve checks, avoid explanatory comments and unsolicited Markdown. Return the diff, exact results, risks and blockers. Keep private artifacts out of Git. Require independent review and human acceptance. Never merge, deploy, spend or publish on your own.
