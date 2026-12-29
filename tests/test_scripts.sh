#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GH_TOKEN GITHUB_TOKEN
export GIT_AUTHOR_NAME=Fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
export GIT_COMMITTER_NAME=Fixture GIT_COMMITTER_EMAIL=fixture@example.invalid
init="$root/scripts/init-project.sh"
audit="$root/scripts/worktree-audit.sh"
watch="$root/scripts/watch-pr.sh"
repo="$tmp/target project"
cd "$tmp"

expect() {
  local expected=$1 status=0
  shift
  "$@" >"$tmp/output" 2>"$tmp/errors" || status=$?
  if [[ $status != "$expected" ]]; then
    cat "$tmp/output" "$tmp/errors" >&2
    printf 'Expected %s, got %s running %s\n' "$expected" "$status" "$*" >&2
    exit 1
  fi
}

git init -q -b main "$repo"
expect 2 "$init"
expect 1 "$init" "$tmp/missing"
mkdir "$repo/sub"
expect 1 "$init" "$repo/sub"
expect 1 "$audit" "$repo"
grep -q unborn output
printf 'local-only' > "$repo/.git/info/exclude"
printf 'build/\n' > "$repo/.gitignore"
git -C "$repo" add .gitignore
git -C "$repo" commit -qm base
expect 0 "$init" "$repo"
for dir in decisions evidence tasks skills; do
  test -d "$repo/.nightforge/$dir"
done
skill="$repo/.nightforge/skills/verify-app/SKILL.md"
cmp "$root/templates/project-verify-skill.md" "$skill"
printf 'custom\n' > "$skill"
expect 0 "$init" "$repo"
grep -qx custom "$skill"
printf 'local-only\n/.nightforge/\n' | cmp - "$repo/.git/info/exclude"
git -C "$repo" check-ignore -q .nightforge/evidence/output
git -C "$repo" diff --exit-code HEAD
test -z "$(git -C "$repo" status --porcelain)"
symlink_repo="$tmp/symlink target"
git init -q -b main "$symlink_repo"
git -C "$symlink_repo" commit --allow-empty -qm base
ln -s "$init" "$tmp/init-abs-link"
expect 0 "$tmp/init-abs-link" "$symlink_repo"
cmp "$root/templates/project-verify-skill.md" "$symlink_repo/.nightforge/skills/verify-app/SKILL.md"
rel_init=$(python3 -c 'import os,sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))' "$init" "$(pwd -P)")
ln -s "$rel_init" "$tmp/init-rel-link"
symlink_rel_repo="$tmp/symlink relative target"
git init -q -b main "$symlink_rel_repo"
git -C "$symlink_rel_repo" commit --allow-empty -qm base
expect 0 ./init-rel-link "$symlink_rel_repo"
cmp "$root/templates/project-verify-skill.md" "$symlink_rel_repo/.nightforge/skills/verify-app/SKILL.md"
echo 'PASS initialization, idempotency, privacy and tracked files'

git init -q -b main unsafe
ln -s "$repo" unsafe/.nightforge
expect 1 "$init" unsafe
test ! -e "$repo/decisions"
git init -q -b main tracked
mkdir tracked/.nightforge
touch tracked/.nightforge/existing
git -C tracked add .nightforge
expect 1 "$init" tracked
test ! -d tracked/.nightforge/tasks
git init -q -b main exposed
echo '!/.nightforge/' >exposed/.gitignore
cp exposed/.git/info/exclude saved-exclude
expect 1 "$init" exposed
cmp saved-exclude exposed/.git/info/exclude
test ! -e exposed/.nightforge
git init -q -b main whitelist
printf '*\n!*/\n!*.py\n' >whitelist/.gitignore
git -C whitelist add -f .gitignore
git -C whitelist commit -qm ignore
cp whitelist/.git/info/exclude whitelist-exclude
expect 1 "$init" whitelist
cmp whitelist-exclude whitelist/.git/info/exclude
test ! -e whitelist/.nightforge
echo 'PASS symlink, tracked workspace and unsafe ignore guards'

expect 0 "$audit" "$repo"
touch "$repo/untracked"
expect 1 "$audit" "$repo"
grep -q dirty output
mv "$repo/untracked" .
git -C "$repo" switch -q --detach
expect 1 "$audit" "$repo"
grep -q detached output
git -C "$repo" switch -q main
git -C "$repo" branch reference
git -C "$repo" branch --set-upstream-to=reference main >/dev/null
git -C "$repo" switch -q reference
git -C "$repo" commit --allow-empty -qm newer
git -C "$repo" switch -q main
expect 1 "$audit" "$repo"
grep -q stale-behind-upstream output
git -C "$repo" branch -D reference >/dev/null
expect 1 "$audit" "$repo"
grep -q stale-upstream-gone output
git -C "$repo" branch --unset-upstream
expect 0 "$audit" "$repo"
echo 'PASS worktree cleanliness, detached head and stale tracking branches'

mkdir bin
export PATH="$tmp/bin:$PATH"
export REAL_GIT
REAL_GIT=$(command -v git)
cat >bin/git <<'GIT'
#!/usr/bin/env bash
if [[ $3 == worktree && $4 == list ]]; then
  for tree in "$2" "$PWD/peer"; do
    printf 'worktree %s\0HEAD aa\0branch refs/heads/main\0\0' "$tree"
  done
  exit 0
fi
exec "$REAL_GIT" "$@"
GIT
chmod +x bin/git
"$REAL_GIT" init -q -b main peer
touch peer/dirty
expect 1 "$audit" "$repo"
test "$(grep -c branch-collision output)" = 2
grep -q dirty output
mv bin/git git-stub
echo 'PASS duplicate branch ownership and dirty sibling detection'

cat >bin/gh <<'MOCK'
#!/usr/bin/env python3
import json
import os
import sys
from pathlib import Path

args = sys.argv[1:]
case = os.environ["SCENARIO"]
calls = Path("calls")
with calls.open("a") as log:
    print(*args, file=log)
head = "a" * 40
if args[:3] == ["pr", "view", "7"]:
    if case == "moving" and calls.read_text().count("pr view") > 1:
        head = "b" * 40
    print(json.dumps(dict(number=7, state="OPEN", isDraft=True, url="https://github.com/acme/demo/pull/7",
                          headRefOid=head, baseRefOid="c" * 40, mergeable="MERGEABLE", mergeStateStatus="DRAFT",
                          reviewDecision="CHANGES_REQUESTED" if case == "changes" else "")))
elif args[:3] == ["pr", "checks", "7"]:
    if case == "malformed":
        print("{")
    else:
        bucket = case if case in ("pending", "skipping", "cancel", "fail") else "pass"
        print(json.dumps([] if case == "empty" else [dict(name="suite", bucket=bucket)]))
    sys.exit({"fail": 1, "pending": 8}.get(case, 0))
elif args[:2] == ["api", "graphql"]:
    assert "--paginate" in args and "--slurp" in args and "number=7" in args
    assert "owner=acme" in args and "repo=demo" in args
    if case == "denied":
        sys.exit(1)
    def page(more, resolved):
        threads = dict(nodes=[dict(id="thread", isResolved=resolved, path="app", line=3)],
                       pageInfo=dict(hasNextPage=more))
        pr = dict(headRefOid=head, reviewThreads=threads)
        return dict(data=dict(repository=dict(pullRequest=pr)))
    pages = [page(True, True)]
    if case != "partial":
        pages.append(page(False, case != "thread"))
    print(json.dumps(pages))
elif args[:1] == ["api"] and len(args) > 1 and "check-runs" in args[1]:
    assert args[1].startswith("repos/acme/demo/commits/")
    assert args[1].endswith("/check-runs?per_page=100")
    if case == "badruns":
        print("{")
    else:
        sha = ("b" * 40) if case == "sha" else head
        runs = [] if case == "noruns" else [dict(head_sha=sha, name="suite",
                                                 status="completed", conclusion="success")]
        total = 2 if case == "shortpage" else len(runs)
        print(json.dumps(dict(total_count=total, check_runs=runs)))
else:
    sys.exit(99)
MOCK
chmod +x bin/gh
export SCENARIO=ok
expect 2 "$watch"
expect 2 "$watch" 0
expect 2 "$watch" --help
expect 2 "$watch" 7 8
test ! -e calls
expect 0 "$watch" 7
python3 -c 'import json; d=json.load(open("output")); assert d["blockers"] == [] and d["draft"] and d["checks"] == 1 and d["checkRuns"] == 1'
for SCENARIO in thread fail pending cancel skipping changes empty sha noruns shortpage; do
  expect 1 "$watch" 7
  python3 -c 'import json; assert json.load(open("output"))["blockers"]'
done
for SCENARIO in malformed denied partial moving badruns; do
  : >calls
  expect 2 "$watch" 7
done
echo 'PASS PR input, checks, reviews, pagination, missing data and moving heads'

workflow="$root/.github/workflows/verify-repo.yml"
grep -q 'pull_request.head.sha' "$workflow"
grep -q 'git rev-parse HEAD' "$workflow"
grep -q 'mktemp' "$workflow"
grep -q -- '-ge 20' "$workflow"
echo 'PASS exact-commit CI checkout and zero-work guard'

bash "$root/tests/test_nf_codex_run.sh"
bash "$root/tests/test_team_manifest.sh"
