#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
manifest="$root/templates/team-manifest.json"

validate_manifest() {
  python3 - "$1" "$root" <<'PY'
import json
import re
import sys
from pathlib import Path

data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
root = Path(sys.argv[2])

required_top = ("name", "marketplace_first", "run_modes", "elemental_skills", "required_plugins", "bots")
for key in required_top:
    if key not in data:
        raise SystemExit(f"missing top-level field: {key}")

if data["name"] != "NightForge":
    raise SystemExit("manifest name must be NightForge")
if data["marketplace_first"] is not True:
    raise SystemExit("marketplace_first must be true")
if data["run_modes"] != ["grok-plus-codex", "grok-only", "codex-only"]:
    raise SystemExit("run_modes must list the three NightForge modes")
if not isinstance(data["bots"], list) or not data["bots"]:
    raise SystemExit("bots must be a non-empty list")
plugins = data["required_plugins"]
if not isinstance(plugins, list) or not plugins:
    raise SystemExit("required_plugins must be a non-empty list")
pstack = next((plugin for plugin in plugins if isinstance(plugin, dict) and plugin.get("name") == "pstack"), None)
if pstack is None:
    raise SystemExit("required_plugins must include pstack")
if pstack.get("plugin_id") != "9717366":
    raise SystemExit("pstack plugin_id must be 9717366")
if pstack.get("source") != "marketplace":
    raise SystemExit("pstack source must be marketplace")
if pstack.get("include_in") != ["grok-plus-codex", "grok-only"]:
    raise SystemExit("pstack include_in must be grok-plus-codex and grok-only")
if pstack.get("marketplace_url") != "https://cursor.com/grok-bot/link/v1/marketplace?tab=plugins":
    raise SystemExit("pstack marketplace_url mismatch")

expected_skills = (
    ("design-principles", "templates/skills/design-principles/SKILL.md"),
    ("project-goals", "templates/skills/project-goals/SKILL.md"),
    ("empirical-research", "templates/skills/empirical-research/SKILL.md"),
)
skills = data["elemental_skills"]
if not isinstance(skills, list) or len(skills) != 3:
    raise SystemExit("elemental_skills must list the three NightForge skills")
for skill, (name, template) in zip(skills, expected_skills):
    if not isinstance(skill, dict):
        raise SystemExit("each elemental skill must be an object")
    if skill.get("name") != name or skill.get("template") != template:
        raise SystemExit(f"elemental skill mismatch: {skill!r}")
    path = root / template
    if not path.is_file():
        raise SystemExit(f"missing elemental skill template: {template}")
    text = path.read_text(encoding="utf-8")
    if not text.startswith("---\n"):
        raise SystemExit(f"{template} missing frontmatter")
    try:
        front = text.split("---\n", 2)[1]
    except IndexError as error:
        raise SystemExit(f"{template} missing frontmatter") from error
    fields = {}
    for line in front.splitlines():
        if ":" not in line:
            raise SystemExit(f"{template} invalid frontmatter line: {line}")
        key, value = line.split(":", 1)
        fields[key.strip()] = value.strip()
    if fields.get("name") != name:
        raise SystemExit(f"{template} name must be {name}")
    if not fields.get("description"):
        raise SystemExit(f"{template} needs a description")
    if fields.get("disable-model-invocation") != "true":
        raise SystemExit(f"{template} must set disable-model-invocation: true")
    parts = text.split("---\n", 2)
    if len(parts) != 3 or not parts[2].strip():
        raise SystemExit(f"{template} needs a body beyond frontmatter")
    body = parts[2]
    required_headings = {
        "design-principles": ("# Design principles", "## How to record a principle", "## Principles"),
        "project-goals": ("# Project goals", "## Overall project", "## Subsystems"),
        "empirical-research": ("# Empirical research", "## Critical reading", "## Verdict"),
    }
    for heading in required_headings[name]:
        if heading not in body:
            raise SystemExit(f"{template} missing heading: {heading}")
standard = (root / "templates" / "team-standard-skill.md").read_text(encoding="utf-8")
for name, _template in expected_skills:
    if name not in standard:
        raise SystemExit(f"team-standard-skill.md must reference {name}")
if "9717366" not in standard or "pstack" not in standard:
    raise SystemExit("team-standard-skill.md must instruct bots to use pstack plugin 9717366")
for relative in ("README.md", "AGENTS.md", "templates/grok-bots-bootstrap.md"):
    doc = (root / relative).read_text(encoding="utf-8")
    for name, _template in expected_skills:
        if name not in doc:
            raise SystemExit(f"{relative} must reference {name}")
    if "9717366" not in doc or "pstack" not in doc:
        raise SystemExit(f"{relative} must reference pstack plugin 9717366")
    if "nightforge-team-standard" not in doc:
        raise SystemExit(f"{relative} must save nightforge-team-standard")
    if "shared" not in doc.lower() and "global" not in doc.lower():
        raise SystemExit(f"{relative} must save skills into the shared Grok Bot skills library")
readme = (root / "README.md").read_text(encoding="utf-8")
codex_readme = (root / "codex-skills" / "README.md").read_text(encoding="utf-8")
install_loop = 'for src in codex-skills/*/ templates/skills/*/;'
if install_loop not in readme or install_loop not in codex_readme:
    raise SystemExit("Codex skill install must use the non-clobbering skills loop")
if "Skipping existing skill:" not in readme or "Skipping existing skill:" not in codex_readme:
    raise SystemExit("Codex skill install must skip existing skill folders")
if "Optional: install the Codex skills" in readme:
    raise SystemExit("README.md Step 2 must not label Codex skill install as Optional")
for relative in ("worker.md", "templates/target-agents.md"):
    doc = (root / relative).read_text(encoding="utf-8")
    for name in ("poteto-mode", "design-principles", "project-goals", "empirical-research"):
        if name not in doc:
            raise SystemExit(f"{relative} must reference {name}")

expected = {
    "Project Manager": ("custom", True, "core"),
    "Engineering Lead": ("marketplace", False, "core"),
    "Builder Bridge": ("custom", True, "core"),
    "Code & PR Reviewer": ("custom", True, "core"),
    "QA & Verification Engineer": ("custom", True, "core"),
    "Staff Developer": ("custom", True, "optional"),
    "Documentation & Onboarding Lead": ("custom", True, "optional"),
    "Research Scientist": ("custom", True, "optional"),
    "Market & Strategy Advisor": ("custom", True, "optional"),
    "dr eggbot": ("marketplace", False, "recommended"),
    "tinkabot": ("marketplace", False, "recommended"),
}
marketplace_urls = {
    "Engineering Lead": "grokbot://app/v1/bot-template?id=Ks3X7JpD-6I86s3zkJFRh",
    "dr eggbot": "grokbot://app/v1/bot-template?id=_jOdbfkB16zxu7MRcmReE",
    "tinkabot": "grokbot://app/v1/bot-template?id=-hmCmHB0ynJGvSKxeINfS",
}

seen = []
for bot in data["bots"]:
    if not isinstance(bot, dict):
        raise SystemExit("each bot must be an object")
    for key in ("name", "source", "generated", "tier", "job"):
        if key not in bot:
            raise SystemExit(f"bot missing {key}: {bot!r}")
    name = bot["name"]
    if name not in expected:
        raise SystemExit(f"unexpected bot: {name}")
    source, generated, tier = expected[name]
    if bot["source"] != source:
        raise SystemExit(f"{name} source must be {source}")
    if bot["generated"] is not generated:
        raise SystemExit(f"{name} generated must be {generated}")
    if bot["tier"] != tier:
        raise SystemExit(f"{name} tier must be {tier}")
    if bot["source"] == "marketplace":
        url = bot.get("template_url", "")
        if not isinstance(url, str) or not url.startswith("grokbot://app/v1/bot-template?id="):
            raise SystemExit(f"{name} marketplace bot needs a grokbot://app/v1/bot-template?id= URL")
        if url != marketplace_urls[name]:
            raise SystemExit(f"{name} template_url mismatch")
        if bot.get("generated") is not False:
            raise SystemExit(f"{name} marketplace bot must be marked non-generated")
        if bot.get("creator") != "@poteto":
            raise SystemExit(f"{name} creator must be @poteto")
    elif "template_url" in bot:
        raise SystemExit(f"{name} custom bot must not carry a marketplace template_url")
    if bot["tier"] == "optional" and not bot.get("optional_reason"):
        raise SystemExit(f"{name} optional bot needs optional_reason")
    seen.append(name)

if seen != list(expected):
    raise SystemExit(f"roster order or membership mismatch: {seen}")

builder = next(bot for bot in data["bots"] if bot["name"] == "Builder Bridge")
if "grok-only" not in builder.get("skip_in", []):
    raise SystemExit("Builder Bridge must be skipped in grok-only mode")
staff = next(bot for bot in data["bots"] if bot["name"] == "Staff Developer")
if "grok-only" not in staff.get("include_in", []):
    raise SystemExit("Staff Developer must be auto-included in grok-only mode")
research = next(bot for bot in data["bots"] if bot["name"] == "Research Scientist")
if research.get("core_skill") != "empirical-research":
    raise SystemExit("Research Scientist core_skill must be empirical-research")
job = research.get("job", "")
if "any subject" not in job or "empirical-research" not in job:
    raise SystemExit("Research Scientist must be a domain-agnostic empirical researcher")
readme = (root / "README.md").read_text(encoding="utf-8")
research_rows = [line for line in readme.splitlines() if "**Research Scientist**" in line]
if len(research_rows) != 1:
    raise SystemExit("README.md must have one Research Scientist row")
haystacks = (
    job.lower(),
    research.get("optional_reason", "").lower(),
    research_rows[0].lower(),
)
banned_phrases = (
    "cybersecurity",
    "cyber",
    "ai and ml",
    "ai/ml",
    "machine learning",
    "artificial intelligence",
    "security researcher",
    "security, or r&d",
    "r&d-heavy",
)
for hay in haystacks:
    if any(phrase in hay for phrase in banned_phrases):
        raise SystemExit("Research Scientist must not be specialized to one domain")
    if re.search(r"\b(ai|ml)\b", hay):
        raise SystemExit("Research Scientist must not be specialized to one domain")
required_anti = (
    "never modifies code",
    "never opens PRs",
    "never merges",
    "never deploys",
    "never sends external messages",
    "never spends money",
)
if research.get("anti_jobs") != list(required_anti):
    raise SystemExit("Research Scientist anti_jobs mismatch")
PY
}

validate_manifest "$manifest"
echo 'PASS team manifest JSON, roster, marketplace URLs, elemental skills and non-generated flags'

bad=$(mktemp)
skills_home=$(mktemp -d)
trap 'rm -rf "$bad" "$skills_home"' EXIT
python3 - "$manifest" "$bad" <<'PY'
import json
import sys
from pathlib import Path

data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
for bot in data["bots"]:
    if bot["name"] == "Engineering Lead":
        bot["generated"] = True
        bot["template_url"] = "https://example.invalid/clone"
Path(sys.argv[2]).write_text(json.dumps(data), encoding="utf-8")
PY
if validate_manifest "$bad" >/dev/null 2>&1; then
  echo 'Expected mutated marketplace bot to fail validation' >&2
  exit 1
fi
echo 'PASS team manifest rejects generated marketplace clones'

mkdir -p "$skills_home/.agents/skills/poteto-mode"
printf 'keep-me\n' > "$skills_home/.agents/skills/poteto-mode/SKILL.md"
(
  cd "$root"
  HOME="$skills_home" bash -c '
    set -eu
    mkdir -p ~/.agents/skills
    for src in codex-skills/*/ templates/skills/*/; do
      name=$(basename "$src")
      dest="$HOME/.agents/skills/$name"
      if [ -e "$dest" ]; then
        printf "Skipping existing skill: %s\n" "$name"
      else
        cp -R "$src" "$dest"
      fi
    done
  '
) >"$skills_home/install.log"
grep -qx keep-me "$skills_home/.agents/skills/poteto-mode/SKILL.md"
grep -q 'Skipping existing skill: poteto-mode' "$skills_home/install.log"
test -f "$skills_home/.agents/skills/design-principles/SKILL.md"
test -f "$skills_home/.agents/skills/project-goals/SKILL.md"
test -f "$skills_home/.agents/skills/empirical-research/SKILL.md"
echo 'PASS Codex skill install skips existing skill folders'
