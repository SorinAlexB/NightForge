"""Read-only GitHub issue intake for Grok Bot and human coordinators."""

import json
import re
import subprocess

from .core import digest, require


def issue(repo, number):
    require(
        re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9-]*/[a-zA-Z0-9_][a-zA-Z0-9_.-]*", repo)
        and number > 0,
        "Use OWNER/REPO and a positive issue number",
    )
    response = subprocess.run(
        ["gh", "issue", "view", str(number), "--repo", repo, "--json", "body,url"],
        timeout=30,
        capture_output=True,
        check=True,
    )
    data = json.loads(response.stdout)
    require(
        isinstance(data, dict)
        and isinstance(data.get("body"), str)
        and isinstance(data.get("url"), str),
        "Invalid issue response",
    )
    body = data["body"].strip()
    if body.startswith("```json") and body.endswith("```"):
        body = body[7:-3].strip()
    return json.loads(body), {"url": data["url"], "body_sha256": digest(body.encode())}
