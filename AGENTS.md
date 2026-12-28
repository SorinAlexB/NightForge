# Working on NightForge

Read [worker.md](worker.md) before work and [README.md](README.md) for the team workflow.

- `scripts/` contains the private workspace initializer, two read-only diagnostics, and `nf-codex-run.sh` for one local Codex CLI attempt.
- `templates/` supplies optional target instructions, a verification recipe, the Marketplace-first team bootstrap, and the three elemental project-local skills under `templates/skills/`.
- `codex-skills/poteto-mode/` contains the Codex starter skill and three playbooks.
- `.github/` contains the Draft PR contract, optional planning issue and CI.
- `tests/test_scripts.sh` exercises the helpers offline with temporary Git repositories and a fake GitHub CLI.

## Bootstrap NightForge

When asked to bootstrap NightForge, set up the Grok Bot team, or install the NightForge roster:

1. Read [templates/grok-bots-bootstrap.md](templates/grok-bots-bootstrap.md).
2. Read [templates/team-manifest.json](templates/team-manifest.json).
3. Save [templates/team-standard-skill.md](templates/team-standard-skill.md) as the shared team skill.
4. For `grok-plus-codex` and `grok-only`, install the `pstack` Marketplace plugin (`9717366`) if `SearchPlugins("pstack")` shows it missing.
5. Install Marketplace bots only from the `template_url` values in the manifest. Never recreate a Marketplace bot.
6. Create only missing NightForge custom bots for the confirmed run mode.
7. Instruct every bot, through `templates/team-standard-skill.md`, to consult `/design-principles`, `/project-goals`, and `/empirical-research`. If a project copy exists under `.agents/skills/`, read that. Otherwise read the NightForge templates under `templates/skills/`. Copy those templates into a target project's `.agents/skills/` when the owner wants them project-local. `scripts/init-project.sh` only seeds the private `.nightforge/` workspace.

Run from the root:

```bash
for file in scripts/*.sh tests/*.sh; do bash -n "$file" || exit 1; done
shellcheck scripts/*.sh tests/*.sh
bash tests/test_scripts.sh
```

Report ShellCheck as skipped if unavailable. Keep Python dependencies in the standard library. Add regression coverage for behavior changes. Never require tokens or contact a provider in tests.

Preserve local-only initialization, strict handoff fields, private state and human acceptance. Keep diagnostics read-only. Fix root causes. Do not weaken tests, add explanatory comments or generate unsolicited prose. Never change global configuration, publish, merge, deploy or spend on behalf of this harness.
