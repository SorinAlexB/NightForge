#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
runner="$root/scripts/nf-codex-run.sh"
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
task="nft$$"
attempts="1 2 3 4 5 6 7 8 9"
repo_key=""
other_key=""
tmp_root=$(cd /tmp && pwd -P)
cleanup_repo_paths() {
  local repo=$1 key=$2 attempt
  [ -n "$key" ] || return 0
  for attempt in $attempts; do
    git -C "$repo" worktree remove --force "${tmp_root}/nf-${key}-${task}-r${attempt}" >/dev/null 2>&1 || true
    rm -rf "${tmp_root}/nf-${key}-${task}-r${attempt}" "${tmp_root}/nf-${key}-${task}-r${attempt}-artifacts"
    git -C "$repo" branch -D "nf/${task}-r${attempt}" >/dev/null 2>&1 || true
  done
}
cleanup() {
  git -C "$tmp/work" worktree remove --force "$tmp/user-wt-r9" >/dev/null 2>&1 || true
  cleanup_repo_paths "$tmp/work" "$repo_key"
  cleanup_repo_paths "$tmp/other" "$other_key"
  rm -rf "$tmp"
}
trap cleanup EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GH_TOKEN GITHUB_TOKEN CODEX_MODEL
export GIT_AUTHOR_NAME=Fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
export GIT_COMMITTER_NAME=Fixture GIT_COMMITTER_EMAIL=fixture@example.invalid
mkdir -p "$tmp/bin" "$tmp/mock"
export PATH="$tmp/bin:$PATH"
export CODEX_MOCK_DIR="$tmp/mock"
export CODEX_MOCK_EXIT=0
export CODEX_MOCK_NO_CHANGES=0
export CODEX_MOCK_MULTI_TURN=0
export CODEX_MOCK_VERIFY_MARKER="$tmp/verify-ran"

cat >"$tmp/bin/codex" <<'MOCK'
#!/usr/bin/env python3
import json
import os
import sys
from pathlib import Path

args = sys.argv[1:]
mock = Path(os.environ["CODEX_MOCK_DIR"])
calls = mock / "calls.jsonl"
record = {"argv": args}
if args[:1] == ["--version"]:
    record["stdin"] = ""
    with calls.open("a") as fh:
        fh.write(json.dumps(record) + "\n")
    print("codex-cli mock 0.0.0")
    sys.exit(0)
if args[:2] == ["login", "status"]:
    record["stdin"] = ""
    with calls.open("a") as fh:
        fh.write(json.dumps(record) + "\n")
    print("logged in (mock)")
    sys.exit(0)
if args[:2] == ["exec", "resume"] or "resume" in args:
    record["stdin"] = sys.stdin.read()
    with calls.open("a") as fh:
        fh.write(json.dumps(record) + "\n")
    sys.stderr.write("resume is forbidden\n")
    sys.exit(99)
stdin = sys.stdin.read()
record["stdin"] = stdin
with calls.open("a") as fh:
    fh.write(json.dumps(record) + "\n")
cd = None
summary = None
i = 0
while i < len(args):
    if args[i] == "--cd" and i + 1 < len(args):
        cd = args[i + 1]
        i += 2
        continue
    if args[i] == "--output-last-message" and i + 1 < len(args):
        summary = args[i + 1]
        i += 2
        continue
    i += 1
if cd and os.environ.get("CODEX_MOCK_NO_CHANGES", "0") != "1":
    work = Path(cd)
    (work / "tracked.txt").write_text("changed by mock\n")
    (work / "untracked.txt").write_text("untracked by mock\n")
if summary:
    Path(summary).write_text("mock summary\n")
print(json.dumps({"type": "item.started", "item": {"id": "1"}}))
print(json.dumps({
    "type": "turn.completed",
    "usage": {"input_tokens": 11, "cached_input_tokens": 3, "output_tokens": 7},
}))
if os.environ.get("CODEX_MOCK_MULTI_TURN", "0") == "1":
    print(json.dumps({
        "type": "turn.completed",
        "usage": {"input_tokens": 5, "cached_input_tokens": 2, "output_tokens": 4},
    }))
sys.exit(int(os.environ.get("CODEX_MOCK_EXIT", "0")))
MOCK
chmod +x "$tmp/bin/codex"

fail() {
  printf '%s\n' "$*" >&2
  cat "$tmp/output" "$tmp/errors" >&2 || true
  exit 1
}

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

json_get() {
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1]));
keys=sys.argv[2].split(".");
cur=d
for k in keys:
    cur=cur[k]
print(cur if not isinstance(cur, bool) else ("true" if cur else "false"))' "$1" "$2"
}

last_exec() {
  python3 - "$CODEX_MOCK_DIR/calls.jsonl" <<'PY'
import json, sys
execs = []
with open(sys.argv[1]) as fh:
    for line in fh:
        rec = json.loads(line)
        argv = rec["argv"]
        if argv[:1] == ["exec"]:
            execs.append(rec)
if not execs:
    raise SystemExit("no codex exec invocation recorded")
print(json.dumps(execs[-1]))
PY
}

repo_key_for() {
  python3 - "$1" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
raw = subprocess.check_output(["git", "-C", root, "rev-parse", "--git-common-dir"], text=True).strip()
path = raw if os.path.isabs(raw) else os.path.join(root, raw)
common = os.path.realpath(path)
cksum = subprocess.check_output(["cksum"], input=common + "\n", text=True).split()[0]
print(cksum)
PY
}

mode_of() {
  python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))' "$1"
}

wt_path() { printf '%s/nf-%s-%s-r%s\n' "$tmp_root" "$1" "$task" "$2"; }
art_path() { printf '%s/nf-%s-%s-r%s-artifacts\n' "$tmp_root" "$1" "$task" "$2"; }

git init -q --bare "$tmp/origin.git"
git init -q -b main "$tmp/work"
printf 'base\n' >"$tmp/work/tracked.txt"
git -C "$tmp/work" add tracked.txt
git -C "$tmp/work" commit -qm base
git -C "$tmp/work" remote add origin "$tmp/origin.git"
git -C "$tmp/work" push -q -u origin main
printf 'Implement the fixture change.\nDo not resume.\n' >"$tmp/brief.txt"
repo_key=$(repo_key_for "$tmp/work")
wt1=$(wt_path "$repo_key" 1)
art1=$(art_path "$repo_key" 1)

expect 0 "$runner" --help
grep -q 'nf-codex-run' "$tmp/output"
grep -q 'codex exec resume' "$tmp/output"
grep -q 'push.log' "$tmp/output"
test ! -e "$wt1"
echo 'PASS nf-codex-run --help'

before_status=$(git -C "$tmp/work" status --porcelain)
before_head=$(git -C "$tmp/work" rev-parse HEAD)
expect 0 "$runner" --check
grep -q 'preflight: ok' "$tmp/output"
grep -q 'git:' "$tmp/output"
grep -q 'codex:' "$tmp/output"
test "$(git -C "$tmp/work" status --porcelain)" = "$before_status"
test "$(git -C "$tmp/work" rev-parse HEAD)" = "$before_head"
test ! -e "$wt1"
test ! -e "$art1"
python3 - "$CODEX_MOCK_DIR/calls.jsonl" <<'PY'
import json, sys
calls = [json.loads(line)["argv"] for line in open(sys.argv[1])]
assert ["--version"] in calls
assert ["login", "status"] in calls
assert not any(argv[:1] == ["exec"] for argv in calls)
PY
echo 'PASS nf-codex-run --check is read-only'

: >"$CODEX_MOCK_DIR/calls.jsonl"
expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 1 --brief "$tmp/brief.txt" --verify "test -f untracked.txt"
test -d "$wt1"
test "$(git -C "$tmp/work" rev-parse --abbrev-ref HEAD)" = main
git -C "$tmp/work" show-ref --verify --quiet "refs/heads/nf/${task}-r1"
test "$(git -C "$wt1" rev-parse --abbrev-ref HEAD)" = "nf/${task}-r1"
test -f "$art1/result.json"
python3 - "$tmp/output" "$art1/result.json" <<'PY'
import json, sys
printed = json.load(open(sys.argv[1]))
stored = json.load(open(sys.argv[2]))
assert printed == stored
assert stored["status"] == "ok"
assert stored["branch"] == "nf/" + stored["task"] + "-r1"
assert stored["codex_exit_code"] == 0
assert stored["verify_exit_code"] == 0
assert stored["verify_skipped"] is False
assert stored["pushed"] is False
assert stored["model"] == "astra-6.3"
assert stored["reasoning"] == "high"
assert stored["token_usage"]["input_tokens"] == 11
assert stored["token_usage"]["cached_input_tokens"] == 3
assert stored["token_usage"]["output_tokens"] == 7
PY
grep -q 'untracked.txt' "$art1/diff.patch"
grep -q 'untracked.txt' "$art1/diff.stat"
grep -q 'tracked.txt' "$art1/diff.patch"
python3 - "$tmp/brief.txt" "$(last_exec)" "$wt1" "$art1/summary.txt" <<'PY'
import json, sys
brief = open(sys.argv[1]).read()
rec = json.loads(sys.argv[2])
argv = rec["argv"]
assert "resume" not in argv
assert argv[0] == "exec"
assert argv[argv.index("--cd") + 1] == sys.argv[3]
assert argv[argv.index("--model") + 1] == "astra-6.3"
assert argv[argv.index("--config") + 1] == 'model_reasoning_effort="high"'
assert argv[argv.index("--sandbox") + 1] == "workspace-write"
assert "--json" in argv
assert argv[argv.index("--output-last-message") + 1] == sys.argv[4]
assert argv[-1] == "-"
assert rec["stdin"] == brief
PY
test "$(mode_of "$wt1")" = 0o700
test "$(mode_of "$art1")" = 0o700
test "$(mode_of "$art1/result.json")" = 0o600
test "$(mode_of "$art1/diff.patch")" = 0o600
test "$(mode_of "$art1/owner")" = 0o600
echo 'PASS nf-codex-run happy path with --verify'

expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 1 --brief "$tmp/brief.txt"
grep -q 'already exists' "$tmp/errors"
test -d "$wt1"
printf 'stale\n' >"$wt1/stale.txt"
expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 1 --brief "$tmp/brief.txt" --force --verify "test -f untracked.txt"
test ! -e "$wt1/stale.txt"
test -f "$wt1/untracked.txt"
echo 'PASS nf-codex-run duplicate guard and --force recreation'

git init -q -b main "$tmp/other"
printf 'other\n' >"$tmp/other/tracked.txt"
git -C "$tmp/other" add tracked.txt
git -C "$tmp/other" commit -qm base
other_key=$(repo_key_for "$tmp/other")
test "$other_key" != "$repo_key"
printf 'keep-from-first\n' >"$wt1/keep-from-first.txt"
expect 0 "$runner" --repo "$tmp/other" --task "$task" --attempt 1 --brief "$tmp/brief.txt" --force
test -f "$wt1/keep-from-first.txt"
test -d "$(wt_path "$other_key" 1)"
test "$(json_get "$art1/result.json" repo)" = "$(cd "$tmp/work" && pwd -P)"
echo 'PASS nf-codex-run --force does not delete another repository attempt'

rm -f "$CODEX_MOCK_VERIFY_MARKER"
expect 1 "$runner" --repo "$tmp/work" --task "$task" --attempt 2 --brief "$tmp/brief.txt" --verify "exit 1" --push
test "$(json_get "$(art_path "$repo_key" 2)/result.json" pushed)" = false
test "$(json_get "$(art_path "$repo_key" 2)/result.json" verify_exit_code)" = 1
if git -C "$tmp/origin.git" show-ref --verify --quiet "refs/heads/nf/${task}-r2"; then
  fail "failing --verify pushed nf/${task}-r2"
fi
echo 'PASS nf-codex-run failing --verify blocks --push'

expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 3 --brief "$tmp/brief.txt" --verify "test -f untracked.txt" --push
test "$(json_get "$(art_path "$repo_key" 3)/result.json" pushed)" = true
git -C "$tmp/origin.git" show-ref --verify --quiet "refs/heads/nf/${task}-r3"
test "$(git -C "$(wt_path "$repo_key" 3)" log -1 --pretty=%s)" = "nf(${task}): attempt 3"
echo 'PASS nf-codex-run passing --verify commits and pushes'

export CODEX_MOCK_EXIT=7
rm -f "$tmp/verify-should-not-run"
expect 1 "$runner" --repo "$tmp/work" --task "$task" --attempt 4 --brief "$tmp/brief.txt" --verify "touch '$tmp/verify-should-not-run'" --push
test ! -e "$tmp/verify-should-not-run"
test "$(json_get "$(art_path "$repo_key" 4)/result.json" pushed)" = false
test "$(json_get "$(art_path "$repo_key" 4)/result.json" verify_skipped)" = true
test "$(json_get "$(art_path "$repo_key" 4)/result.json" verify_exit_code)" = None
grep -q 'verify skipped: codex exited 7' "$(art_path "$repo_key" 4)/verify.log"
if git -C "$tmp/origin.git" show-ref --verify --quiet "refs/heads/nf/${task}-r4"; then
  fail "non-zero codex exit pushed nf/${task}-r4"
fi
python3 - "$CODEX_MOCK_DIR/calls.jsonl" <<'PY'
import json, sys
for line in open(sys.argv[1]):
    argv = json.loads(line)["argv"]
    assert "resume" not in argv
    assert argv[:2] != ["exec", "resume"]
PY
echo 'PASS nf-codex-run non-zero codex skips --verify and blocks --push'

export CODEX_MOCK_EXIT=0
expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 5 --brief "$tmp/brief.txt" --reasoning 'high"'
test ! -e "$(wt_path "$repo_key" 5)"
test ! -e "$(art_path "$repo_key" 5)"
expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 5 --brief "$tmp/brief.txt" --reasoning turbo
test ! -e "$(wt_path "$repo_key" 5)"
expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 5 --brief "$tmp/brief.txt" --reasoning medium
test "$(json_get "$(art_path "$repo_key" 5)/result.json" reasoning)" = medium
echo 'PASS nf-codex-run --reasoning allowlist'

export CODEX_MOCK_MULTI_TURN=1
expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 6 --brief "$tmp/brief.txt"
test "$(json_get "$(art_path "$repo_key" 6)/result.json" token_usage.input_tokens)" = 16
test "$(json_get "$(art_path "$repo_key" 6)/result.json" token_usage.cached_input_tokens)" = 5
test "$(json_get "$(art_path "$repo_key" 6)/result.json" token_usage.output_tokens)" = 11
export CODEX_MOCK_MULTI_TURN=0
echo 'PASS nf-codex-run sums token usage across turn.completed events'

export CODEX_MOCK_NO_CHANGES=1
expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 7 --brief "$tmp/brief.txt" --push
test "$(json_get "$(art_path "$repo_key" 7)/result.json" pushed)" = false
test "$(git -C "$(wt_path "$repo_key" 7)" rev-parse HEAD)" = "$(git -C "$tmp/work" rev-parse HEAD)"
grep -q 'HEAD equals base_commit' "$(art_path "$repo_key" 7)/push.log"
if git -C "$tmp/origin.git" show-ref --verify --quiet "refs/heads/nf/${task}-r7"; then
  fail "unchanged HEAD pushed nf/${task}-r7"
fi
export CODEX_MOCK_NO_CHANGES=0
echo 'PASS nf-codex-run --push skips unchanged HEAD'

expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 8 --brief "$tmp/brief.txt" --verify ""
test ! -e "$(wt_path "$repo_key" 8)"
test ! -e "$(art_path "$repo_key" 8)"
expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 8 --brief "$tmp/brief.txt" --verify "   "
test ! -e "$(wt_path "$repo_key" 8)"
test ! -e "$(art_path "$repo_key" 8)"
echo 'PASS nf-codex-run rejects empty --verify'

expect 2 "$runner" --repo "$tmp/work" --task 'a..b' --attempt 1 --brief "$tmp/brief.txt"
expect 2 "$runner" --repo "$tmp/work" --task 'foo.lock' --attempt 1 --brief "$tmp/brief.txt"
test ! -e "${tmp_root}/nf-${repo_key}-a..b-r1"
test ! -e "${tmp_root}/nf-${repo_key}-foo.lock-r1"
echo 'PASS nf-codex-run rejects git-invalid --task refs'

user_wt="$tmp/user-wt-r9"
git -C "$tmp/work" worktree add -q -b "nf/${task}-r9" "$user_wt" HEAD
printf 'keep this wip\n' >"$user_wt/wip.txt"
expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 9 --brief "$tmp/brief.txt" --force
grep -q "$user_wt" "$tmp/errors"
test -d "$user_wt"
test -f "$user_wt/wip.txt"
test "$(cat "$user_wt/wip.txt")" = "keep this wip"
test "$(git -C "$user_wt" rev-parse --abbrev-ref HEAD)" = "nf/${task}-r9"
test ! -e "$(wt_path "$repo_key" 9)"
test ! -e "$(art_path "$repo_key" 9)"
echo 'PASS nf-codex-run --force refuses another same-repo worktree'
