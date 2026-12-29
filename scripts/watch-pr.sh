#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 1 || ! $1 =~ ^[1-9][0-9]*$ ]]; then
  echo 'usage: watch-pr.sh <positive-pr-number>' >&2
  exit 2
fi
export GH_PROMPT_DISABLED=1
exec python3 - "$1" <<'PY'
import json
import subprocess
import sys
from urllib.parse import urlsplit

number = sys.argv[1]
fields = "number,url,state,isDraft,baseRefOid,headRefOid,reviewDecision,mergeable,mergeStateStatus"
query = """
query($owner:String!, $repo:String!, $number:Int!, $endCursor:String) {
  repository(owner:$owner, name:$repo) {
    pullRequest(number:$number) {
      headRefOid
      reviewThreads(first:100, after:$endCursor) {
        nodes { id isResolved path line }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
"""


def gh(*args, codes=(0,)):
    result = subprocess.run(["gh", *args], stdout=subprocess.PIPE, timeout=90)
    if result.returncode not in codes or not result.stdout.strip():
        raise ValueError(f"no usable gh {args[0]} result (exit {result.returncode})")
    return json.loads(result.stdout), result.returncode


def snapshot():
    pr, _ = gh("pr", "view", number, "--json", fields)
    if str(pr["number"]) != number or not pr["headRefOid"] or not pr["baseRefOid"]:
        raise ValueError("missing or mismatched PR identity")
    return pr


def repo_from_pr(pr):
    url = urlsplit(pr["url"])
    owner, repo, kind, value = url.path.strip("/").split("/")
    if url.scheme != "https" or not url.hostname or kind != "pull" or value != number:
        raise ValueError("invalid PR URL")
    return url, owner, repo


def unresolved(pr):
    url, owner, repo = repo_from_pr(pr)
    pages, _ = gh("api", "graphql", "--hostname", url.hostname, "--paginate", "--slurp",
                  "-f", "query=" + query, "-f", "owner=" + owner, "-f", "repo=" + repo,
                  "-F", "number=" + number)
    if not pages:
        raise ValueError("no review data")
    pending = []
    for index, page in enumerate(pages):
        if page.get("errors"):
            raise ValueError("incomplete GitHub review data")
        review = page["data"]["repository"]["pullRequest"]
        if review["headRefOid"] != pr["headRefOid"]:
            raise ValueError("PR changed during review lookup")
        threads = review["reviewThreads"]
        if threads["pageInfo"]["hasNextPage"] != (index + 1 < len(pages)):
            raise ValueError("incomplete review pagination")
        pending.extend(t for t in threads["nodes"] if t["isResolved"] is not True)
    return pending


def check_runs(pr):
    _, owner, repo = repo_from_pr(pr)
    payload, _ = gh("api", "repos/%s/%s/commits/%s/check-runs?per_page=100" % (
        owner, repo, pr["headRefOid"]))
    runs = payload.get("check_runs")
    total = payload.get("total_count")
    if not isinstance(runs, list) or not isinstance(total, int):
        raise ValueError("invalid check run result")
    return runs, total


def main():
    before = snapshot()
    checks, status = gh("pr", "checks", number, "--json", "name,bucket", codes=(0, 1, 8))
    if not isinstance(checks, list):
        raise ValueError("invalid check result")
    threads = unresolved(before)
    pr = snapshot()
    if any(before[k] != pr[k] for k in ("url", "baseRefOid", "headRefOid")):
        raise ValueError("base or head changed during inspection, retry")
    runs, total = check_runs(pr)
    blockers = []
    if pr["state"] != "OPEN":
        blockers.append("PR is not open")
    if pr["reviewDecision"] in ("CHANGES_REQUESTED", "REVIEW_REQUIRED"):
        blockers.append(pr["reviewDecision"])
    if pr["mergeable"] != "MERGEABLE" or pr["mergeStateStatus"] not in ("CLEAN", "DRAFT", "HAS_HOOKS"):
        blockers.append("merge state " + pr["mergeStateStatus"])
    if threads:
        blockers.append("unresolved review threads")
    if not checks:
        blockers.append("no checks reported")
    attention = [check for check in checks if check["bucket"] != "pass"]
    if status or attention:
        blockers.append("checks incomplete or unsuccessful")
    if total != len(runs):
        blockers.append("incomplete check runs")
    if not runs:
        blockers.append("no check runs on head")
    elif any(run.get("head_sha") != pr["headRefOid"] for run in runs):
        blockers.append("check run SHA mismatch")
    print(json.dumps({"pr": pr["url"], "head": pr["headRefOid"], "base": pr["baseRefOid"],
                      "draft": pr["isDraft"], "review": pr["reviewDecision"],
                      "mergeState": pr["mergeStateStatus"], "checks": len(checks),
                      "checkRuns": len(runs), "checkDetails": attention,
                      "unresolved": threads, "blockers": blockers},
                     indent=2))
    return int(bool(blockers))


try:
    sys.exit(main())
except (OSError, ValueError, TypeError, KeyError, AttributeError, subprocess.TimeoutExpired) as error:
    print(json.dumps({"error": str(error)}), file=sys.stderr)
    sys.exit(2)
PY
