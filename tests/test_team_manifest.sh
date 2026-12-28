#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
manifest="$root/templates/team-manifest.json"

validate_manifest() {
  python3 - "$1" <<'PY'
import json
import sys
from pathlib import Path

data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))

required_top = ("name", "marketplace_first", "run_modes", "bots")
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
PY
}

validate_manifest "$manifest"
echo 'PASS team manifest JSON, roster, marketplace URLs and non-generated flags'

bad=$(mktemp)
trap 'rm -f "$bad"' EXIT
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
