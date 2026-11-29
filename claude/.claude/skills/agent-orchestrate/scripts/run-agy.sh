#!/usr/bin/env bash
# Antigravity CLI（agy -p）を非対話・打ち切り時間つきで動かす。
# 使い方: run-agy.sh <秒> <ワークツリー> <モデル> <依頼文ファイル> [conversation id]
# conversation id を付けると、同じ会話を --resume で続ける。
# 依頼文ファイルと同じフォルダに、JSON 出力 w-<ワークツリー名>-agy.json、標準エラー w-<ワークツリー名>-agy.err、
# 最後の返答 r-<ワークツリー名>-agy.md が出る（run-dsh.sh / run-claude.sh と衝突しない）。
# 終了コードは agy のまま（0 は完了、1 は失敗や中止）。打ち切りは 124、agy がないときは 127、使えないモードは 2。
# 既定は AGY_PERMISSION_MODE=read-only（読むだけレビュー用）。
# AGY_PERMISSION_MODE=workspace-write は git worktree add で作ったワークツリーでしか動かさない。
# effort は環境変数 AGY_WORKER_EFFORT（low / medium / high / xhigh / max）で渡せる。
# ワークツリー外（/tmp 外など）の画像や参照フォルダを読ませたいときは、AGY_ADD_DIRS にコロン区切りで渡す。
set -euo pipefail
# shellcheck source=_common.sh
. "$(dirname "$0")/_common.sh"

if [ "$#" -lt 4 ] || [ "$#" -gt 5 ]; then
  echo "使い方: run-agy.sh <秒> <ワークツリー> <モデル> <依頼文ファイル> [conversation id]" >&2
  exit 2
fi

secs="$1"; wt="$2"; model="$3"; prompt="$4"; session="${5:-}"
mode="${AGY_PERMISSION_MODE:-read-only}"
effort="${AGY_WORKER_EFFORT:-}"

case "$mode" in
  read-only) ;;
  workspace-write) require_linked_worktree "$wt" ;;
  *) echo "run-agy.sh: $mode では動かさない" >&2; exit 2 ;;
esac

if [ -n "$effort" ]; then
  case "$effort" in
    low|medium|high|xhigh|max) ;;
    *) echo "run-agy.sh: 使えない effort: $effort" >&2; exit 2 ;;
  esac
fi

agy=$(agy_bin) || { echo "run-agy.sh: agy がない" >&2; exit 127; }
PY=$(command -v python3 || command -v python) || { echo "run-agy.sh: python がない" >&2; exit 1; }
[ -d "$wt" ] || { echo "run-agy.sh: ワークツリーが見つからない: $wt" >&2; exit 1; }
[ -f "$prompt" ] || { echo "run-agy.sh: 依頼文ファイルが見つからない: $prompt" >&2; exit 1; }

wt=$(cd "$wt" && pwd)
prompt="$(cd "$(dirname "$prompt")" && pwd)/$(basename "$prompt")"
base="$(dirname "$prompt")"
name="$(basename "$wt")"
log="$base/w-$name-agy.json"
errlog="$base/w-$name-agy.err"
result="$base/r-$name-agy.md"

# 誤って GitHub を操作しないよう、gh と SSH の認証を見えなくする。
GH_CONFIG_DIR=$(mktemp -d)
export GH_CONFIG_DIR
trap 'rmdir "$GH_CONFIG_DIR"' EXIT
unset GH_TOKEN GITHUB_TOKEN SSH_AUTH_SOCK

# サンドボックス内でも git diff / log / status が ~/.config/git/config.local で失敗しないようにする。
export GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL=/dev/null

prompt_body=$(cat "$prompt")
if [ "$mode" = "read-only" ]; then
  prompt_body="【制約: 読むだけレビュー】ファイルの編集・作成・削除、git commit/push/checkout/reset/stash、gh の書き込み操作は一切禁止。差分と周辺コード・指示された画像を読むだけで指摘を返してください。

$prompt_body"
fi

args=(
  -p "$prompt_body"
  --model "$model"
  --output-format json
  --disable-slash-commands
  --sandbox
  --print-timeout "${secs}s"
)
if [ -n "$effort" ]; then
  args+=(--effort "$effort")
fi
if [ -n "$session" ]; then
  args+=(--resume "$session")
fi

# 連結ワークツリーでは .git の実体がワークツリーの外にあるため、git diff 等が読めるよう追加する。
git_common=$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
if [ -n "$git_common" ] && [ -d "$git_common" ]; then
  args+=(--add-dir "$git_common")
fi

# 追加の読み取り対象フォルダ（撮影画像置き場など）があれば --add-dir で渡す。
if [ -n "${AGY_ADD_DIRS:-}" ]; then
  IFS=':' read -r -a _extra_dirs <<<"$AGY_ADD_DIRS"
  for _d in "${_extra_dirs[@]}"; do
    [ -z "$_d" ] && continue
    [ -d "$_d" ] || { echo "run-agy.sh: 追加ディレクトリが見つからない: $_d" >&2; exit 1; }
    _d=$(cd "$_d" && pwd)
    args+=(--add-dir "$_d")
  done
fi

cd "$wt"
rc=0
with_timeout "$((secs + 30))" "$agy" "${args[@]}" > "$log" 2> "$errlog" || rc=$?

parsed=$("$PY" - "$log" "$errlog" "$result" <<'PY'
import json
import sys

log_path, err_path, result_path = sys.argv[1:4]
raw = open(log_path, encoding="utf-8", errors="replace").read().strip()
err = open(err_path, encoding="utf-8", errors="replace").read().strip()

session = ""
final = ""
is_error = "0"
tokens = ""

if raw:
    try:
        # 先頭に警告行が混ざる場合に備え、最後の JSON オブジェクト行から順に探す。
        data = None
        for candidate in [raw] + [line for line in reversed(raw.splitlines()) if line.strip().startswith("{")]:
            try:
                parsed = json.loads(candidate)
                if isinstance(parsed, dict):
                    data = parsed
                    break
            except ValueError:
                continue
        if data is not None:
            session = str(data.get("conversation_id") or "")
            final = str(data.get("response") or "")
            status = str(data.get("status") or "")
            if status and status.upper() != "SUCCESS":
                is_error = "1"
            usage = data.get("usage")
            if isinstance(usage, dict):
                total = usage.get("total_tokens")
                inp = usage.get("input_tokens")
                out = usage.get("output_tokens")
                cache = usage.get("cache_read_tokens")
                if total is not None:
                    tokens = f"total={total} (in={inp}, out={out}, cache={cache})"
        else:
            final = raw
            is_error = "1"
    except Exception:
        final = raw
        is_error = "1"
elif err:
    final = err
    is_error = "1"

if not final and err:
    final = err

open(result_path, "w", encoding="utf-8").write(final.rstrip("\n") + "\n")
print(f"{is_error}\t{session}\t{tokens}")
PY
)

IFS=$'\t' read -r is_error session tokens <<<"$parsed"
if [ "$rc" -eq 0 ] && [ "$is_error" = "1" ]; then
  rc=1
fi

echo "--- 結果: 終了コード $rc、mode $mode、conversation $session"
[ -n "$tokens" ] && echo "--- トークン: $tokens"
echo "--- ログ: $log"
[ -s "$errlog" ] && echo "--- 標準エラー: $errlog"
echo "--- 返答: $result"
cat "$result"
exit "$rc"
