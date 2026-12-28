# Codex skill setup

This is a small, independently written adaptation of Lauren Tan’s [pstack](https://github.com/cursor/plugins/tree/main/pstack). It provides a router and three playbooks. The three elemental skills live under `templates/skills/`. Check for an existing skill named `poteto-mode` first and choose one version to avoid ambiguous routing.

## Local Codex

From the NightForge checkout, for personal use across projects including forks, run the following yourself. This is required for `grok-plus-codex` and `codex-only`. It changes your user-level skill directory.

```bash
mkdir -p ~/.agents/skills
for src in codex-skills/*/ templates/skills/*/; do
  name=$(basename "$src")
  dest="$HOME/.agents/skills/$name"
  if [ -e "$dest" ]; then
    printf 'Skipping existing skill: %s\n' "$name"
  else
    cp -R "$src" "$dest"
  fi
done
```

That installs `poteto-mode`, its three playbooks, `design-principles`, `project-goals`, and `empirical-research` into `~/.agents/skills/`, so Codex CLI has them globally on every repo. The loop is safe to re-run. It skips any skill folder that already exists and prints a note instead of overwriting it.

Install the runner on the same computer that holds Codex CLI login:

```bash
mkdir -p ~/.local/bin
ln -sf "$(pwd)/scripts/nf-codex-run.sh" ~/.local/bin/nf-codex-run
```

For one owned repository, copy the same directories into `/absolute/path/to/repo/.agents/skills/` instead. Review the files before tracking them. To try a skill without installing anything, ask the worker to read it by path in an accessible checkout.

Open a fresh session in the target. Invoke `$poteto-mode`, consult `design-principles`, `project-goals`, and `empirical-research`, and ask the worker to name the applicable playbook and restate the task without editing. See [Codex skill discovery](https://developers.openai.com/codex/skills/). Builder Bridge supplies `worker.md`, the brief and any private `.nightforge/skills/verify-app/SKILL.md` path in the `nf-codex-run` brief. A retry is a new session with the original brief and prior diff.

## Owned projects and forks

- **Owned project** — merge the relevant [target guidance](../templates/target-agents.md) into existing instructions and provide [worker.md](../worker.md) with the owner's approval.
- **No tracked agent files** — supply the kickoff, skill and applicable playbook text directly in the brief. State which checkout is writable.

Ask the worker to confirm the repository, expected branch and head, name the kickoff source and restate the proof required before changing code. A missing file must be reported. The lead supplies any missing instructions. A GitHub `@codex review` comment does not provision this environment and does not implement code.

## Routing

| Decision | NightForge | Upstream reference |
| --- | --- | --- |
| Select the smallest useful workflow | [poteto-mode](poteto-mode/SKILL.md) | [mode](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/SKILL.md) |
| Settle a design question experimentally | [prototype](poteto-mode/playbooks/prototype.md) | [prototype](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/prototype.md) |
| Divide and verify a change | [autopilot-stack](poteto-mode/playbooks/autopilot-stack.md) | [stack](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/autopilot-stack.md) and [full](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/autopilot-full.md) |
| Resolve PR feedback | [babysit](poteto-mode/playbooks/babysit.md) | [babysit](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/babysit.md) |

Grok Engineering Lead owns dispatch. Builder Bridge runs one local Codex CLI attempt. The Codex worker operates on the single assigned change. Providers, tool access, budgets and permissions are established outside the skill. The owner retains final approval.
