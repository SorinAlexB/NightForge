#!/usr/bin/env bash
# nf-codex-run: single-shot, idempotent runner for local Codex CLI.
# Portable to macOS /bin/bash 3.2 and BSD userland.
set -euo pipefail

PROG="nf-codex-run"

usage() {
  cat <<'EOF'
nf-codex-run - run one Codex CLI attempt in an isolated git worktree.

USAGE
  nf-codex-run --repo <path> --task <slug> --attempt <N> --brief <file> [options]
  nf-codex-run --check
  nf-codex-run --help

REQUIRED (for a run)
  --repo <path>        Git repository to work from.
  --task <slug>        Task slug; only characters [A-Za-z0-9._-] are allowed.
  --attempt <N>        Positive integer attempt number.
  --brief <file>       Prompt/brief file fed to "codex exec" on stdin.

OPTIONS
  --base <ref>         Base ref for the new branch. Default: origin/main if it
                       exists in the repo, otherwise main. Fails if neither exists.
  --verify <cmd>       Shell command run with "bash -c" inside the worktree after
                       codex finishes. Only runs if codex exited 0; otherwise it is
                       skipped and verify_exit_code is null. Empty values are
                       rejected.
  --model <id>         Model id. Default: ${CODEX_MODEL:-astra-6.3}.
  --reasoning <effort> Reasoning effort. Default: high. Allowed values:
                       minimal, low, medium, high, xhigh.
  --push               Push branch nf/<task>-r<attempt> to origin, but only if
                       codex exited 0 AND (no --verify was given OR --verify
                       exited 0). If the worktree has uncommitted changes, they
                       are staged (git add -A) and committed as
                       "nf(<task>): attempt <attempt>" before pushing. Commits
                       codex made itself are pushed as they are. If HEAD still
                       equals the base commit after that, the unchanged branch
                       is not pushed. The push is
                       "git push -u origin nf/<task>-r<attempt>". Off by default.
  --force              If this repository's worktree, branch
                       nf/<task>-r<attempt>, or artifacts directory already
                       exists, remove them and recreate. Without --force an
                       existing one is a clean error. Paths owned by another
                       repository are never removed.
  --check              Read-only preflight: check git and codex are installed,
                       print their versions, and run "codex login status".
                       Modifies nothing.
  -h, --help           Show this help and exit 0.

LAYOUT
  Branch:     nf/<task>-r<attempt>
  Worktree:   /tmp/nf-<repokey>-<task>-r<attempt>
  Artifacts:  /tmp/nf-<repokey>-<task>-r<attempt>-artifacts
              (outside the worktree; owner-only permissions)
              diff.patch, diff.stat, status.txt, summary.txt, events.jsonl,
              codex.stderr, verify.log, push.log, result.json, owner
  <repokey> is a checksum of this repository's resolved git common directory.

CODEX COMMAND
  codex exec --cd <worktree> --model <model> \
    --config 'model_reasoning_effort="<effort>"' --sandbox workspace-write \
    --json --output-last-message <artifacts>/summary.txt - < <brief>
  "codex exec resume" is never used.

OUTPUT
  result.json is written to the artifacts directory and printed to stdout.
  Exit status is 0 only when codex exited 0, --verify (if given) exited 0, and
  --push (if given) succeeded. Usage or setup errors exit 2.
EOF
}

die() {
  printf '%s: error: %s\n' "$PROG" "$*" >&2
  exit 2
}

abs_dir() {
  (cd "$1" 2>/dev/null && pwd -P)
}

canon_path() {
  local p d b
  p="$1"
  if [ -d "$p" ]; then
    abs_dir "$p" && return 0
  fi
  d=$(dirname "$p")
  b=$(basename "$p")
  if d=$(abs_dir "$d"); then
    printf '%s/%s\n' "$d" "$b"
  else
    printf '%s\n' "$p"
  fi
}

abs_file() {
  local d b
  d=$(dirname "$1")
  b=$(basename "$1")
  d=$(abs_dir "$d") || return 1
  printf '%s/%s\n' "$d" "$b"
}

need_value() {
  # $1 flag name, $2 remaining arg count
  if [ "$2" -lt 2 ]; then
    die "$1 requires a value"
  fi
}

do_check() {
  local rc=0 git_path codex_path v
  printf 'nf-codex-run preflight (read-only)\n'
  git_path=$(command -v git 2>/dev/null || true)
  if [ -n "$git_path" ]; then
    v=$(git --version 2>&1 || true)
    printf 'git:   found at %s (%s)\n' "$git_path" "$v"
  else
    printf 'git:   NOT FOUND\n'
    rc=1
  fi
  codex_path=$(command -v codex 2>/dev/null || true)
  if [ -n "$codex_path" ]; then
    v=$(codex --version 2>&1 || true)
    printf 'codex: found at %s (%s)\n' "$codex_path" "$v"
    printf 'codex login status:\n'
    set +e
    codex login status
    local lrc=$?
    set -e
    if [ "$lrc" -eq 0 ]; then
      printf 'codex login status: ok\n'
    else
      printf 'codex login status: not logged in or unavailable (exit %s)\n' "$lrc"
      rc=1
    fi
  else
    printf 'codex: NOT FOUND\n'
    rc=1
  fi
  if [ "$rc" -eq 0 ]; then
    printf 'preflight: ok\n'
  else
    printf 'preflight: problems found\n'
  fi
  return "$rc"
}

# ---------- argument parsing ----------
mode="run"
repo=""
task=""
attempt=""
brief=""
base=""
base_set=0
verify=""
verify_set=0
model="${CODEX_MODEL:-astra-6.3}"
reasoning="high"
push=0
force=0

if [ "$#" -eq 0 ]; then
  usage >&2
  exit 2
fi

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --check) mode="check"; shift ;;
    --repo) need_value "$1" "$#"; repo="$2"; shift 2 ;;
    --task) need_value "$1" "$#"; task="$2"; shift 2 ;;
    --attempt) need_value "$1" "$#"; attempt="$2"; shift 2 ;;
    --brief) need_value "$1" "$#"; brief="$2"; shift 2 ;;
    --base) need_value "$1" "$#"; base="$2"; base_set=1; shift 2 ;;
    --verify) need_value "$1" "$#"; verify="$2"; verify_set=1; shift 2 ;;
    --model) need_value "$1" "$#"; model="$2"; shift 2 ;;
    --reasoning) need_value "$1" "$#"; reasoning="$2"; shift 2 ;;
    --push) push=1; shift ;;
    --force) force=1; shift ;;
    --repo=*|--task=*|--attempt=*|--brief=*|--base=*|--verify=*|--model=*|--reasoning=*)
      die "use a space between flag and value: ${1%%=*} <value>" ;;
    --) shift; break ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done

if [ "$mode" = "check" ]; then
  set +e
  do_check
  exit $?
fi

if [ "$#" -gt 0 ]; then
  die "unexpected positional argument: $1"
fi

[ -n "$repo" ] || die "--repo is required"
[ -n "$task" ] || die "--task is required"
[ -n "$attempt" ] || die "--attempt is required"
[ -n "$brief" ] || die "--brief is required"

case "$task" in
  *[!A-Za-z0-9._-]*) die "--task may only contain characters [A-Za-z0-9._-]: $task" ;;
  .|..) die "--task may not be '.' or '..'" ;;
esac

case "$attempt" in
  *[!0-9]*|"") die "--attempt must be a positive integer: $attempt" ;;
esac
case "$attempt" in
  0*) die "--attempt must be a positive integer without leading zeros: $attempt" ;;
esac

[ -n "$model" ] || die "--model must not be empty"
[ -n "$reasoning" ] || die "--reasoning must not be empty"
case "$reasoning" in
  minimal|low|medium|high|xhigh) ;;
  *) die "--reasoning must be one of: minimal, low, medium, high, xhigh" ;;
esac
if [ "$verify_set" -eq 1 ] && [ -z "$verify" ]; then
  die "--verify must not be empty"
fi

command -v git >/dev/null 2>&1 || die "git not found in PATH"
command -v codex >/dev/null 2>&1 || die "codex not found in PATH"

branch="nf/${task}-r${attempt}"
git check-ref-format --branch "$task" >/dev/null 2>&1 \
  || die "invalid --task ref: $task"
git check-ref-format --branch "$branch" >/dev/null 2>&1 \
  || die "invalid branch name: $branch"

[ -d "$repo" ] || die "--repo is not a directory: $repo"
repo_abs=$(abs_dir "$repo") || die "cannot resolve --repo: $repo"
git -C "$repo_abs" rev-parse --git-dir >/dev/null 2>&1 || die "--repo is not a git repository: $repo_abs"

[ -f "$brief" ] || die "--brief is not a file: $brief"
[ -r "$brief" ] || die "--brief is not readable: $brief"
brief_abs=$(abs_file "$brief") || die "cannot resolve --brief: $brief"

# ---------- resolve base ----------
ref_exists() {
  git -C "$repo_abs" rev-parse --verify --quiet "$1^{commit}" >/dev/null 2>&1
}

if [ "$base_set" -eq 1 ]; then
  [ -n "$base" ] || die "--base must not be empty"
  ref_exists "$base" || die "--base ref does not exist in $repo_abs: $base"
else
  if ref_exists "origin/main"; then
    base="origin/main"
  elif ref_exists "main"; then
    base="main"
  else
    die "neither origin/main nor main exists in $repo_abs; pass --base <ref>"
  fi
fi
base_commit=$(git -C "$repo_abs" rev-parse --verify "$base^{commit}")

git_common_abs() {
  local root raw
  root="$1"
  raw=$(git -C "$root" rev-parse --git-common-dir 2>/dev/null) || return 1
  case "$raw" in
    /*) abs_dir "$raw" ;;
    *) abs_dir "$root/$raw" ;;
  esac
}

common_abs=$(git_common_abs "$repo_abs") || die "cannot resolve git common directory for $repo_abs"
repo_key=$(printf '%s\n' "$common_abs" | cksum | awk '{print $1}')
[ -n "$repo_key" ] || die "cannot compute repository key for $repo_abs"

# ---------- paths ----------
tmp_root=$(abs_dir /tmp) || die "cannot resolve /tmp"
worktree="${tmp_root}/nf-${repo_key}-${task}-r${attempt}"
artifacts="${tmp_root}/nf-${repo_key}-${task}-r${attempt}-artifacts"
owner_file="$artifacts/owner"

branch_exists() {
  git -C "$repo_abs" show-ref --verify --quiet "refs/heads/$branch"
}

registered_worktree_for_branch() {
  git -C "$repo_abs" worktree list --porcelain 2>/dev/null | awk -v b="branch refs/heads/$branch" '
    /^worktree / { wt = substr($0, 10) }
    $0 == b { print wt }
  '
}

conflicts=""
if [ -e "$worktree" ] || [ -L "$worktree" ]; then
  conflicts="$conflicts worktree-path($worktree)"
fi
if branch_exists; then
  conflicts="$conflicts branch($branch)"
fi
if [ -e "$artifacts" ] || [ -L "$artifacts" ]; then
  conflicts="$conflicts artifacts($artifacts)"
fi
other_wt=$(registered_worktree_for_branch || true)
worktree_canon=$(canon_path "$worktree")
other_wt_canon=""
if [ -n "$other_wt" ]; then
  other_wt_canon=$(canon_path "$other_wt")
fi
if [ -n "$other_wt" ] && [ "$other_wt_canon" != "$worktree_canon" ]; then
  conflicts="$conflicts branch-checked-out-at($other_wt)"
fi

worktree_owned_by_repo() {
  local wt_common
  [ -d "$worktree" ] || return 1
  [ ! -L "$worktree" ] || return 1
  wt_common=$(git_common_abs "$worktree") || return 1
  [ "$wt_common" = "$common_abs" ]
}

artifacts_owned_by_repo() {
  local recorded
  [ -d "$artifacts" ] || return 1
  [ ! -L "$artifacts" ] || return 1
  [ -f "$owner_file" ] || return 1
  recorded=$(cat "$owner_file" 2>/dev/null || true)
  [ "$recorded" = "$common_abs" ]
}

if [ -e "$worktree" ] || [ -L "$worktree" ]; then
  worktree_owned_by_repo || die "worktree $worktree is not owned by $repo_abs"
fi
if [ -e "$artifacts" ] || [ -L "$artifacts" ]; then
  artifacts_owned_by_repo || die "artifacts $artifacts are not owned by $repo_abs"
fi

if [ -n "$conflicts" ]; then
  if [ "$force" -ne 1 ]; then
    die "already exists:$conflicts. Use --force to remove and recreate, or pick a new --attempt."
  fi
  if [ -n "$other_wt" ] && [ "$other_wt_canon" != "$worktree_canon" ]; then
    other_common=$(git_common_abs "$other_wt") || die "cannot resolve worktree $other_wt"
    [ "$other_common" = "$common_abs" ] || die "refusing to remove unrelated worktree $other_wt"
    git -C "$repo_abs" worktree remove --force "$other_wt" >/dev/null 2>&1 || true
  fi
  git -C "$repo_abs" worktree remove --force "$worktree" >/dev/null 2>&1 || true
  git -C "$repo_abs" worktree prune >/dev/null 2>&1 || true
  if [ -e "$worktree" ] || [ -L "$worktree" ]; then
    worktree_owned_by_repo || die "refusing to remove unowned worktree $worktree"
    rm -rf "$worktree"
  fi
  git -C "$repo_abs" worktree prune >/dev/null 2>&1 || true
  if branch_exists; then
    git -C "$repo_abs" branch -D "$branch" >/dev/null 2>&1 \
      || die "--force could not delete branch $branch (is it checked out in another worktree?)"
  fi
  if [ -e "$artifacts" ] || [ -L "$artifacts" ]; then
    artifacts_owned_by_repo || die "refusing to remove unowned artifacts $artifacts"
    rm -rf "$artifacts"
  fi
fi

umask 077
git -C "$repo_abs" worktree add -b "$branch" "$worktree" "$base_commit" >/dev/null 2>&1 \
  || die "failed to create worktree $worktree on branch $branch from $base"
chmod 700 "$worktree" || die "failed to restrict worktree permissions: $worktree"
mkdir -p "$artifacts" || die "failed to create artifacts directory $artifacts"
chmod 700 "$artifacts" || die "failed to restrict artifacts permissions: $artifacts"
printf '%s\n' "$common_abs" > "$owner_file" || die "failed to write $owner_file"

summary_file="$artifacts/summary.txt"
events_file="$artifacts/events.jsonl"
codex_stderr_file="$artifacts/codex.stderr"
verify_log="$artifacts/verify.log"
diff_file="$artifacts/diff.patch"
stat_file="$artifacts/diff.stat"
status_file="$artifacts/status.txt"
result_file="$artifacts/result.json"

# ---------- codex ----------
set +e
codex exec \
  --cd "$worktree" \
  --model "$model" \
  --config "model_reasoning_effort=\"$reasoning\"" \
  --sandbox workspace-write \
  --json \
  --output-last-message "$summary_file" \
  - < "$brief_abs" > "$events_file" 2> "$codex_stderr_file"
codex_exit_code=$?
set -e

# ---------- verify ----------
verify_exit_code="null"
verify_skipped="false"
if [ "$verify_set" -eq 1 ]; then
  if [ "$codex_exit_code" -eq 0 ]; then
    set +e
    (cd "$worktree" && bash -c "$verify") > "$verify_log" 2>&1
    verify_exit_code=$?
    set -e
  else
    verify_skipped="true"
    printf 'verify skipped: codex exited %s\n' "$codex_exit_code" > "$verify_log"
  fi
else
  printf 'no --verify command given\n' > "$verify_log"
fi

# ---------- diff capture (includes untracked files via intent-to-add) ----------
git -C "$worktree" add -N -- . >/dev/null 2>&1 || true
git -C "$worktree" status --short > "$status_file" 2>/dev/null || true
git -C "$worktree" diff --stat "$base_commit" > "$stat_file" 2>/dev/null || true
git -C "$worktree" diff "$base_commit" > "$diff_file" 2>/dev/null || true

# ---------- push ----------
pushed="false"
push_failed="false"
push_log="$artifacts/push.log"
: > "$push_log"
verify_ok=1
if [ "$verify_set" -eq 1 ] && [ "$verify_exit_code" != "0" ]; then
  verify_ok=0
fi

if [ "$push" -eq 1 ]; then
  if [ "$codex_exit_code" -eq 0 ] && [ "$verify_ok" -eq 1 ]; then
    push_ok=1
    if [ -n "$(git -C "$worktree" status --porcelain 2>/dev/null)" ]; then
      if ! git -C "$worktree" add -A >> "$push_log" 2>&1; then
        push_ok=0
        printf 'push: git add failed\n' >> "$push_log"
      elif ! git -C "$worktree" commit --quiet -m "nf(${task}): attempt ${attempt}" >> "$push_log" 2>&1; then
        push_ok=0
        printf 'push: git commit failed\n' >> "$push_log"
      fi
    fi
    if [ "$push_ok" -eq 1 ]; then
      head_commit=$(git -C "$worktree" rev-parse HEAD)
      if [ "$head_commit" = "$base_commit" ]; then
        printf 'push skipped: HEAD equals base_commit; no changes to push\n' >> "$push_log"
      elif git -C "$worktree" push -u origin "$branch" >> "$push_log" 2>&1; then
        pushed="true"
      else
        push_ok=0
        printf 'push: git push failed\n' >> "$push_log"
      fi
    fi
    if [ "$push_ok" -ne 1 ]; then
      push_failed="true"
    fi
  else
    printf 'push skipped: codex or verify did not succeed\n' >> "$push_log"
  fi
fi

# ---------- token usage ----------
tok_in="null"
tok_cached="null"
tok_out="null"
tokens=""
if command -v python3 >/dev/null 2>&1; then
  tokens=$(python3 - "$events_file" <<'PY' 2>/dev/null || true
import json, sys
keys = ("input_tokens", "cached_input_tokens", "output_tokens")
totals = {k: None for k in keys}
try:
    with open(sys.argv[1], "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except Exception:
                continue
            if not (isinstance(obj, dict) and obj.get("type") == "turn.completed"):
                continue
            usage = obj.get("usage")
            if not isinstance(usage, dict):
                continue
            for k in keys:
                v = usage.get(k)
                if isinstance(v, bool) or not isinstance(v, (int, float)):
                    continue
                totals[k] = v if totals[k] is None else totals[k] + v
except Exception:
    totals = {k: None for k in keys}
def fmt(v):
    if v is None:
        return "null"
    if isinstance(v, float) and v.is_integer():
        return str(int(v))
    return str(v)
print(fmt(totals["input_tokens"]), fmt(totals["cached_input_tokens"]), fmt(totals["output_tokens"]))
PY
)
fi
if [ -n "$tokens" ]; then
  tok_in=$(printf '%s\n' "$tokens" | awk '{print $1}')
  tok_cached=$(printf '%s\n' "$tokens" | awk '{print $2}')
  tok_out=$(printf '%s\n' "$tokens" | awk '{print $3}')
elif command -v jq >/dev/null 2>&1; then
  tokens=$(jq -R -s -r '
    [split("\n")[] | select(length > 0) | fromjson? | select(type=="object" and .type=="turn.completed") | .usage // empty | select(type=="object")] as $u
    | def sumf($k):
        [$u[] | .[$k] | select(type=="number")] as $n
        | if ($n | length) == 0 then null else ($n | add) end;
      [sumf("input_tokens"), sumf("cached_input_tokens"), sumf("output_tokens")] | @tsv
  ' "$events_file" 2>/dev/null || true)
  if [ -n "$tokens" ]; then
    tok_in=$(printf '%s\n' "$tokens" | awk -F '\t' '{print ($1=="" ? "null" : $1)}')
    tok_cached=$(printf '%s\n' "$tokens" | awk -F '\t' '{print ($2=="" ? "null" : $2)}')
    tok_out=$(printf '%s\n' "$tokens" | awk -F '\t' '{print ($3=="" ? "null" : $3)}')
  fi
fi
sanitize_token() {
  local tv="$1"
  case "$tv" in
    null|-*[0-9]*|[0-9]*) ;;
    *) tv="null" ;;
  esac
  case "$tv" in
    *[!0-9.-]*) tv="null" ;;
  esac
  printf '%s\n' "$tv"
}

tok_in=$(sanitize_token "$tok_in")
tok_cached=$(sanitize_token "$tok_cached")
tok_out=$(sanitize_token "$tok_out")

# ---------- status ----------
status="ok"
exit_code=0
if [ "$codex_exit_code" -ne 0 ]; then
  status="failed"
  exit_code=1
fi
if [ "$verify_set" -eq 1 ] && [ "$verify_exit_code" != "0" ] && [ "$verify_exit_code" != "null" ]; then
  status="failed"
  exit_code=1
fi
if [ "$verify_set" -eq 1 ] && [ "$verify_skipped" = "true" ]; then
  status="failed"
  exit_code=1
fi
if [ "$push_failed" = "true" ]; then
  status="failed"
  exit_code=1
fi

json_escape() {
  # Escape a string for JSON without python; handles backslash, quote, and control chars.
  local s="$1"
  s=$(printf '%s' "$s" | awk '
    BEGIN { ORS = "" }
    {
      if (NR > 1) printf "\\n"
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (c == "\\") printf "\\\\"
        else if (c == "\"") printf "\\\""
        else if (c == "\t") printf "\\t"
        else if (c == "\r") printf "\\r"
        else printf "%s", c
      }
    }')
  printf '%s' "$s"
}

attempt_json="$attempt"

write_result() {
  cat <<EOF
{
  "status": "$status",
  "repo": "$(json_escape "$repo_abs")",
  "task": "$(json_escape "$task")",
  "attempt": $attempt_json,
  "branch": "$(json_escape "$branch")",
  "base_ref": "$(json_escape "$base")",
  "base_commit": "$(json_escape "$base_commit")",
  "worktree": "$(json_escape "$worktree")",
  "model": "$(json_escape "$model")",
  "reasoning": "$(json_escape "$reasoning")",
  "codex_exit_code": $codex_exit_code,
  "verify_exit_code": $verify_exit_code,
  "verify_skipped": $verify_skipped,
  "pushed": $pushed,
  "push_requested": $([ "$push" -eq 1 ] && printf true || printf false),
  "token_usage": {
    "input_tokens": $tok_in,
    "cached_input_tokens": $tok_cached,
    "output_tokens": $tok_out
  },
  "artifacts": {
    "dir": "$(json_escape "$artifacts")",
    "diff": "$(json_escape "$diff_file")",
    "stat": "$(json_escape "$stat_file")",
    "status": "$(json_escape "$status_file")",
    "summary": "$(json_escape "$summary_file")",
    "events": "$(json_escape "$events_file")",
    "codex_stderr": "$(json_escape "$codex_stderr_file")",
    "verify_log": "$(json_escape "$verify_log")",
    "push_log": "$(json_escape "$push_log")",
    "result_json": "$(json_escape "$result_file")"
  }
}
EOF
}

write_result > "$result_file"
cat "$result_file"
exit "$exit_code"
