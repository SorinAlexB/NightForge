#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
runner="$root/scripts/nf-codex-run.sh"
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
task="nft$$"
attempts="1 2 3 4 5 6 7 8"
cleanup() {
  local attempt
  for attempt in $attempts; do
    git -C "$tmp/work" worktree remove --force "/tmp/nf-${task}-r${attempt}" >/dev/null 2>&1 || true
    rm -rf "/tmp/nf-${task}-r${attempt}" "/tmp/nf-${task}-r${attempt}-artifacts"
    git -C "$tmp/work" branch -D "nf/${task}-r${attempt}" >/dev/null 2>&1 || true
  done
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
if cd:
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

git init -q --bare "$tmp/origin.git"
git init -q -b main "$tmp/work"
printf 'base\n' >"$tmp/work/tracked.txt"
git -C "$tmp/work" add tracked.txt
git -C "$tmp/work" commit -qm base
git -C "$tmp/work" remote add origin "$tmp/origin.git"
git -C "$tmp/work" push -q -u origin main
printf 'Implement the fixture change.\nDo not resume.\n' >"$tmp/brief.txt"

expect 0 "$runner" --help
grep -q 'nf-codex-run' "$tmp/output"
grep -q 'codex exec resume' "$tmp/output"
test ! -e "/tmp/nf-${task}-r1"
echo 'PASS nf-codex-run --help'

before_status=$(git -C "$tmp/work" status --porcelain)
before_head=$(git -C "$tmp/work" rev-parse HEAD)
expect 0 "$runner" --check
grep -q 'preflight: ok' "$tmp/output"
grep -q 'git:' "$tmp/output"
grep -q 'codex:' "$tmp/output"
test "$(git -C "$tmp/work" status --porcelain)" = "$before_status"
test "$(git -C "$tmp/work" rev-parse HEAD)" = "$before_head"
test ! -e "/tmp/nf-${task}-r1"
test ! -e "/tmp/nf-${task}-r1-artifacts"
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
test -d "/tmp/nf-${task}-r1"
test "$(git -C "$tmp/work" rev-parse --abbrev-ref HEAD)" = main
git -C "$tmp/work" show-ref --verify --quiet "refs/heads/nf/${task}-r1"
test "$(git -C "/tmp/nf-${task}-r1" rev-parse --abbrev-ref HEAD)" = "nf/${task}-r1"
test -f "/tmp/nf-${task}-r1-artifacts/result.json"
python3 - "$tmp/output" "/tmp/nf-${task}-r1-artifacts/result.json" <<'PY'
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
grep -q 'untracked.txt' "/tmp/nf-${task}-r1-artifacts/diff.patch"
grep -q 'untracked.txt' "/tmp/nf-${task}-r1-artifacts/diff.stat"
grep -q 'tracked.txt' "/tmp/nf-${task}-r1-artifacts/diff.patch"
python3 - "$tmp/brief.txt" "$(last_exec)" "/tmp/nf-${task}-r1" "/tmp/nf-${task}-r1-artifacts/summary.txt" <<'PY'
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
echo 'PASS nf-codex-run happy path with --verify'

expect 2 "$runner" --repo "$tmp/work" --task "$task" --attempt 1 --brief "$tmp/brief.txt"
grep -q 'already exists' "$tmp/errors"
test -d "/tmp/nf-${task}-r1"
printf 'stale\n' >"/tmp/nf-${task}-r1/stale.txt"
expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 1 --brief "$tmp/brief.txt" --force --verify "test -f untracked.txt"
test ! -e "/tmp/nf-${task}-r1/stale.txt"
test -f "/tmp/nf-${task}-r1/untracked.txt"
echo 'PASS nf-codex-run duplicate guard and --force recreation'

rm -f "$CODEX_MOCK_VERIFY_MARKER"
expect 1 "$runner" --repo "$tmp/work" --task "$task" --attempt 2 --brief "$tmp/brief.txt" --verify "exit 1" --push
test "$(json_get "/tmp/nf-${task}-r2-artifacts/result.json" pushed)" = false
test "$(json_get "/tmp/nf-${task}-r2-artifacts/result.json" verify_exit_code)" = 1
if git -C "$tmp/origin.git" show-ref --verify --quiet "refs/heads/nf/${task}-r2"; then
  fail "failing --verify pushed nf/${task}-r2"
fi
echo 'PASS nf-codex-run failing --verify blocks --push'

expect 0 "$runner" --repo "$tmp/work" --task "$task" --attempt 3 --brief "$tmp/brief.txt" --verify "test -f untracked.txt" --push
test "$(json_get "/tmp/nf-${task}-r3-artifacts/result.json" pushed)" = true
git -C "$tmp/origin.git" show-ref --verify --quiet "refs/heads/nf/${task}-r3"
test "$(git -C "/tmp/nf-${task}-r3" log -1 --pretty=%s)" = "nf(${task}): attempt 3"
echo 'PASS nf-codex-run passing --verify commits and pushes'

export CODEX_MOCK_EXIT=7
rm -f "$tmp/verify-should-not-run"
expect 1 "$runner" --repo "$tmp/work" --task "$task" --attempt 4 --brief "$tmp/brief.txt" --verify "touch '$tmp/verify-should-not-run'" --push
test ! -e "$tmp/verify-should-not-run"
test "$(json_get "/tmp/nf-${task}-r4-artifacts/result.json" pushed)" = false
test "$(json_get "/tmp/nf-${task}-r4-artifacts/result.json" verify_skipped)" = true
test "$(json_get "/tmp/nf-${task}-r4-artifacts/result.json" verify_exit_code)" = None
grep -q 'verify skipped: codex exited 7' "/tmp/nf-${task}-r4-artifacts/verify.log"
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
