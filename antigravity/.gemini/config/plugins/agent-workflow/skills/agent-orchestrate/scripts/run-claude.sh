#!/usr/bin/env bash
# Claude Code を非対話（claude -p）で打ち切り時間つきで動かす。
# 使い方: run-claude.sh <秒> <ワークツリー> <モデル> <依頼文ファイル> [session id]
# session id を付けると、同じワークツリーのセッションを --resume で続ける。
# 依頼文ファイルと同じフォルダに、JSON 出力 w-<ワークツリー名>-claude.json、標準エラー w-<ワークツリー名>-claude.err、
# 最後の返答 r-<ワークツリー名>-claude.md が出る（run-dsh.sh とファイル名がぶつからないように分けている）。
# 終了コードは claude のまま（0 は完了、1 は失敗や中止）。打ち切りは 124、claude がないときは 127、使えないモードは 2。
# 既定は CLAUDE_PERMISSION_MODE=read-only（レビュー・読むだけ用）。
# CLAUDE_PERMISSION_MODE=workspace-write は git worktree add で作ったワークツリーでしか動かさない。
# effort は環境変数 CLAUDE_WORKER_EFFORT（low / medium / high / xhigh / max）で渡せる。
set -euo pipefail
# shellcheck source=_common.sh
. "$(dirname "$0")/_common.sh"

if [ "$#" -lt 4 ] || [ "$#" -gt 5 ]; then
  echo "使い方: run-claude.sh <秒> <ワークツリー> <モデル> <依頼文ファイル> [session id]" >&2
  exit 2
fi

secs="$1"; wt="$2"; model="$3"; prompt="$4"; session="${5:-}"
mode="${CLAUDE_PERMISSION_MODE:-read-only}"
effort="${CLAUDE_WORKER_EFFORT:-}"

case "$mode" in
  read-only) ;;
  workspace-write) require_linked_worktree "$wt" ;;
  *) echo "run-claude.sh: $mode では動かさない" >&2; exit 2 ;;
esac

if [ -n "$effort" ]; then
  case "$effort" in
    low|medium|high|xhigh|max) ;;
    *) echo "run-claude.sh: 使えない effort: $effort" >&2; exit 2 ;;
  esac
fi

claude=$(claude_bin) || { echo "run-claude.sh: claude がない" >&2; exit 127; }
PY=$(command -v python3 || command -v python) || { echo "run-claude.sh: python がない" >&2; exit 1; }
[ -d "$wt" ] || { echo "run-claude.sh: ワークツリーが見つからない: $wt" >&2; exit 1; }
[ -f "$prompt" ] || { echo "run-claude.sh: 依頼文ファイルが見つからない: $prompt" >&2; exit 1; }

wt=$(cd "$wt" && pwd)
prompt="$(cd "$(dirname "$prompt")" && pwd)/$(basename "$prompt")"
base="$(dirname "$prompt")"
name="$(basename "$wt")"
log="$base/w-$name-claude.json"
errlog="$base/w-$name-claude.err"
result="$base/r-$name-claude.md"

# 誤って GitHub を操作しないよう、gh と SSH の認証を見えなくする。
GH_CONFIG_DIR=$(mktemp -d)
export GH_CONFIG_DIR
trap 'rm -rf "${GH_CONFIG_DIR:?}"' EXIT
unset GH_TOKEN GITHUB_TOKEN SSH_AUTH_SOCK

args=(-p --output-format json --model "$model" --permission-prompts none)
if [ -n "$effort" ]; then
  args+=(--effort "$effort")
fi
if [ -n "$session" ]; then
  args+=(--resume "$session")
fi

if [ "$mode" = "read-only" ]; then
  args+=(
    --tools "Read,Grep,Glob,Bash"
    --permission-mode dontAsk
    --allowedTools "Read,Grep,Glob,Bash(git diff*),Bash(git log*),Bash(git show*),Bash(git status*),Bash(git -C * diff*),Bash(git -C * log*),Bash(git -C * show*),Bash(git -C * status*),Bash(ls *),Bash(rg *)"
    --disallowedTools "Edit,Write,MultiEdit,NotebookEdit"
  )
else
  args+=(
    --permission-mode auto
    --disallowedTools "Bash(git commit*),Bash(git push*),Bash(gh *)"
  )
fi

cd "$wt"
rc=0
with_timeout "$secs" "$claude" "${args[@]}" < "$prompt" > "$log" 2> "$errlog" || rc=$?

parsed=$("$PY" - "$log" "$errlog" "$result" <<'PY'
import json
import sys

log_path, err_path, result_path = sys.argv[1:4]
raw = open(log_path, encoding="utf-8", errors="replace").read().strip()
err = open(err_path, encoding="utf-8", errors="replace").read().strip()

session = ""
final = ""
is_error = "0"

if raw:
    try:
        data = json.loads(raw)
        if isinstance(data, dict):
            session = str(data.get("session_id") or "")
            final = str(data.get("result") or "")
            if data.get("is_error") or data.get("subtype") == "error_during_execution":
                is_error = "1"
    except ValueError:
        final = raw
        is_error = "1"
elif err:
    final = err
    is_error = "1"

if not final and err:
    final = err

open(result_path, "w", encoding="utf-8").write(final + "\n")
print(f"{is_error}\t{session}")
PY
)

is_error="${parsed%%	*}"
session="${parsed#*	}"
if [ "$rc" -eq 0 ] && [ "$is_error" = "1" ]; then
  rc=1
fi

echo "--- 結果: 終了コード $rc、mode $mode、session $session"
echo "--- ログ: $log"
[ -s "$errlog" ] && echo "--- 標準エラー: $errlog"
echo "--- 返答: $result"
cat "$result"
exit "$rc"
