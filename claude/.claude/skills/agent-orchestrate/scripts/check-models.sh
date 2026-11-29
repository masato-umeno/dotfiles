#!/usr/bin/env bash
# 段階表が今のモデル一覧・期限・一次ソース根拠に追いついているか確認する。
# dsh の一覧はエラーの応答から読む。claude / agy CLI の有無と、段階表の期限（YYYY-MM-DD）・根拠記録も併せて出す。
# 「要調査: はい」なら agent-models-refresh の「自動調査」に進む。
set -euo pipefail
# shellcheck source=_common.sh
. "$(dirname "$0")/_common.sh"

models=$(dsh_models)
claude_ver=""
if declare -f claude_bin >/dev/null 2>&1 && cbin=$(claude_bin 2>/dev/null); then
  claude_ver=$("$cbin" --version 2>/dev/null | head -1 || true)
elif cbin=$(command -v claude 2>/dev/null); then
  claude_ver=$("$cbin" --version 2>/dev/null | head -1 || true)
fi
agy_ver=""
if abin=$(agy_bin 2>/dev/null); then
  agy_ver=$("$abin" --version 2>/dev/null | head -1 || true)
fi

PY=$(command -v python3 || command -v python) || { echo "check-models.sh: python がない" >&2; exit 1; }
DSH_MODELS="$models" CLAUDE_VER="$claude_ver" AGY_VER="$agy_ver" PYTHONIOENCODING=utf-8 "$PY" - <<'PY'
import datetime
import os
import re

MAX_AGE_DAYS = 7
WARN_EXPIRY_DAYS = 3

names = []
unreadable = []

dsh_names = os.environ.get("DSH_MODELS", "").split()
if dsh_names:
    print("dsh のモデル: " + ", ".join(dsh_names))
    names += dsh_names
else:
    unreadable.append("dsh")

claude_ver = os.environ.get("CLAUDE_VER", "").strip()
print("claude CLI: " + (claude_ver if claude_ver else "なし"))

agy_ver = os.environ.get("AGY_VER", "").strip()
print("agy CLI: " + (agy_ver if agy_ver else "なし"))

if unreadable:
    print("読めない一覧: " + ", ".join(unreadable))
status = 1 if unreadable else 0

table_path = os.path.expanduser(
    os.environ.get("MODELS_TABLE_PATH", "~/.config/agent-orchestrate/models.md")
)
if not os.path.exists(table_path):
    print("段階表: なし")
    print("要調査の理由: 段階表なし")
    print("要調査: はい")
    raise SystemExit(status)

with open(table_path, encoding="utf-8") as f:
    table = f.read()
today = datetime.date.today()

found = re.search(r"調査日：(\d{4}-\d{2}-\d{2})", table)
age = None
if found:
    age = (today - datetime.date.fromisoformat(found.group(1))).days
print(f"調査日: {found.group(1)}（{age} 日前）" if found else "調査日: なし")

# 「課金状況」「段階」セクションにある期限（YYYY-MM-DD）を拾って期限切れ・期限間近を通知する。
# また「モデルの根拠」セクションで、モデル名と https:// 出典 URL の両方がある行を集める。
expired = []
expiring = []
sourced_tokens = set()
section = ""
token_re = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9._/:-]*[A-Za-z0-9])?")

for line in table.splitlines():
    if line.startswith("## "):
        section = line[3:].strip()
        continue
    if section == "モデルの根拠" and line.startswith("|") and "https://" in line:
        row_tokens = set(token_re.findall(line))
        sourced_tokens |= row_tokens
        sourced_tokens |= {t.rsplit("/", 1)[-1] for t in row_tokens}
    if section not in ("課金状況", "段階"):
        continue
    if not line.startswith("|") or ("期限" not in line and "まで" not in line):
        continue
    for m in re.finditer(r"(\d{4}-\d{2}-\d{2})", line):
        try:
            d = datetime.date.fromisoformat(m.group(1))
        except ValueError:
            continue
        days = (d - today).days
        cols = [c.strip() for c in line.strip("|").split("|")]
        label = " / ".join(cols[:3]) if len(cols) >= 3 else line.strip()
        if days < 0:
            expired.append(f"{label}（{m.group(1)} 期限切れ）")
        elif days <= WARN_EXPIRY_DAYS:
            expiring.append(f"{label}（あと {days} 日: {m.group(1)} まで）")

if expired:
    print("期限切れ: " + "; ".join(expired))
if expiring:
    print("期限間近: " + "; ".join(expiring))

# 部分一致だと、段階表の deepseek-v9-pro で deepseek-v9 を見落とすため名前全体で比べる。
tokens = set(token_re.findall(table))
tokens |= {token.rsplit("/", 1)[-1] for token in tokens}
missing = [name for name in names if name.rsplit("/", 1)[-1] not in tokens]
print("段階表にないモデル: " + (", ".join(missing) if missing else "なし"))

unsourced = [name for name in names if name.rsplit("/", 1)[-1] not in sourced_tokens]
print("根拠未記録のモデル: " + (", ".join(unsourced) if unsourced else "なし"))

reasons = []
if missing:
    reasons.append("段階表にないモデル")
if unsourced:
    reasons.append("根拠未記録")
if expired:
    reasons.append("期限切れ")
if age is None:
    reasons.append("調査日なし")
elif age > MAX_AGE_DAYS:
    reasons.append(f"調査日が {MAX_AGE_DAYS} 日超")

needed = bool(reasons)
if reasons:
    print("要調査の理由: " + "・".join(reasons))
print("要調査: " + ("はい" if needed else "不明" if unreadable else "いいえ"))
raise SystemExit(status)
PY
