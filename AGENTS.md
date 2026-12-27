# Working on NightForge

Read [worker.md](worker.md) before work and [README.md](README.md) for the team workflow.

- `scripts/` contains the private workspace initializer, two read-only diagnostics, and `nf-codex-run.sh` for one local Codex CLI attempt.
- `templates/` supplies optional target instructions and a verification recipe.
- `codex-skills/poteto-mode/` contains the Codex starter skill and three playbooks.
- `.github/` contains the Draft PR contract, optional planning issue and CI.
- `tests/test_scripts.sh` exercises the helpers offline with temporary Git repositories and a fake GitHub CLI.

Run from the root:

```bash
for file in scripts/*.sh tests/*.sh; do bash -n "$file" || exit 1; done
shellcheck scripts/*.sh tests/*.sh
bash tests/test_scripts.sh
```

Report ShellCheck as skipped if unavailable. Keep Python dependencies in the standard library. Add regression coverage for behavior changes. Never require tokens or contact a provider in tests.

Preserve local-only initialization, strict handoff fields, private state and human acceptance. Keep diagnostics read-only. Fix root causes. Do not weaken tests, add explanatory comments or generate unsolicited prose. Never change global configuration, publish, merge, deploy or spend on behalf of this harness.
