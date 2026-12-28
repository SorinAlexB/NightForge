# NightForge Grok Bots bootstrap

Idempotent. Safe to re-run. Read `templates/team-manifest.json` and `templates/team-standard-skill.md` before any create or install. Every NightForge bot uses the installed `pstack` plugin and consults `design-principles`, `project-goals`, and `empirical-research`.

## Hard rules

- Never touch or modify the user's starred main Grok Bot.
- Check existing bots by name. Skip any bot already present.
- Marketplace-first: any bot with `"source": "marketplace"` is installed from its `template_url`. Never recreate it. Never overwrite it. Never ask `dr eggbot` to clone it.
- Never recreate or vendor the official `pstack` Marketplace plugin. Install it from the Marketplace (`9717366`).
- Create only NightForge custom bots (`"source": "custom"`) that the chosen run mode requires and that are still missing.
- `codex-only` creates no Grok Bots and skips installing the `pstack` Grok Bot plugin.

## Inputs

Confirm these before changing anything:

1. Run mode: `grok-plus-codex`, `grok-only`, or `codex-only`.
2. Optional specialists the owner wants: `Staff Developer` (only optional in `grok-plus-codex`), `Documentation & Onboarding Lead`, `Research Scientist`, `Market & Strategy Advisor`.
3. Whether to install recommended Marketplace bots `dr eggbot` and `tinkabot`. Default: install them when the run mode uses Grok Bots.

If the run mode is missing, stop and ask.

## Step 1 — Install the pstack plugin and Marketplace bots

For `grok-plus-codex` and `grok-only`, install the required Marketplace plugin before any bot:

1. Check whether `pstack` (`9717366`) is already installed with `SearchPlugins("pstack")`.
2. If it is missing, install it with `InstallPlugin`, or open `https://cursor.com/grok-bot/link/v1/marketplace?tab=plugins`.
3. Skip this plugin in `codex-only`.

For each manifest bot with `"source": "marketplace"` that this run needs:

1. If a bot with that exact name already exists, skip it.
2. Otherwise install it from `template_url` (`grokbot://app/v1/bot-template?id=...`) or `SearchBotTemplates` using that same id.
3. Confirm the installed bot kept its Marketplace instructions. Do not rewrite its core.

Required Marketplace bot for Grok modes:

- Engineering Lead — `grokbot://app/v1/bot-template?id=Ks3X7JpD-6I86s3zkJFRh`

Recommended Marketplace bots:

- dr eggbot — `grokbot://app/v1/bot-template?id=_jOdbfkB16zxu7MRcmReE`
- tinkabot — `grokbot://app/v1/bot-template?id=-hmCmHB0ynJGvSKxeINfS`

After Engineering Lead is installed, optionally link `poteto-team-standard` or `nightforge-team-standard`. Do not replace its Marketplace core.

## Step 2 — Save the shared skills and create missing custom bots

Save these four skills into the user's global Grok Bot skills library with `UpdateSkill` and `scope: user`. Skip any skill that already exists unless the owner asked to refresh it.

1. `nightforge-team-standard` from `templates/team-standard-skill.md`
2. `design-principles` from `templates/skills/design-principles/SKILL.md`
3. `project-goals` from `templates/skills/project-goals/SKILL.md`
4. `empirical-research` from `templates/skills/empirical-research/SKILL.md`

Then create the missing custom bots:

1. Create each missing custom bot whose `include_in` contains the chosen run mode.
2. In `grok-only`, include `Staff Developer` even though its tier is optional.
3. In `grok-plus-codex`, create `Staff Developer` only when the owner opted in.
4. Create other optional specialists only when the owner opted in.
5. Skip `Builder Bridge` in `grok-only` and `codex-only`.
6. Give each new custom bot the `job` and `anti_jobs` from the manifest, plus `nightforge-team-standard`. That skill tells every bot to use the installed `pstack` plugin and to consult `design-principles`, `project-goals`, and `empirical-research`: prefer a target repo's `.agents/skills/` copy when present, otherwise the shared library skills. Give Research Scientist `empirical-research` as its core operating skill.
7. Skip any custom bot whose name already exists. Do not rewrite an existing custom bot unless the owner asked.

## Done

Report:

- run mode
- pstack plugin installed, already present, or skipped in codex-only
- shared skills saved or already present: `nightforge-team-standard`, `design-principles`, `project-goals`, `empirical-research`
- Marketplace bots installed or skipped
- custom bots created or skipped
- optional specialists included
- confirmation that the starred main Grok Bot was left unchanged
