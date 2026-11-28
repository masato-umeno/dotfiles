# run-dsh.sh・run-claude.sh・run-agy.sh・check-models.sh から読み込む共通の関数。

_common_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# git worktree add で作ったワークツリーでなければ止める。メインのチェックアウトでは動かさない。
require_linked_worktree() {
  local gitdir common
  gitdir=$(git -C "$1" rev-parse --path-format=absolute --git-dir 2>/dev/null) || {
    echo "Git のワークツリーが見つからない: $1" >&2; exit 1
  }
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)
  if [ "$gitdir" = "$common" ]; then
    echo "git worktree add で作ったワークツリー以外では起動しない: $1" >&2; exit 1
  fi
}

# 使う dsh を決める。DSH_BIN があればそれ。macOS の cask は dsh を PATH に入れないので、アプリの中も探す。
dsh_bin() {
  local app="/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh"
  if [ -n "${DSH_BIN:-}" ]; then
    [ -x "$DSH_BIN" ] || return 127
    echo "$DSH_BIN"
  elif command -v dsh >/dev/null 2>&1; then
    command -v dsh
  elif [ -x "$app" ]; then
    echo "$app"
  else
    return 127
  fi
}

# 使う claude を決める。CLAUDE_BIN があればそれ。非対話シェルでも見つかるよう mise の shims も探す。
claude_bin() {
  local mise_shim="$HOME/.local/share/mise/shims/claude"
  local local_bin="$HOME/.local/bin/claude"
  if [ -n "${CLAUDE_BIN:-}" ]; then
    [ -x "$CLAUDE_BIN" ] || return 127
    echo "$CLAUDE_BIN"
  elif command -v claude >/dev/null 2>&1; then
    command -v claude
  elif [ -x "$mise_shim" ]; then
    echo "$mise_shim"
  elif [ -x "$local_bin" ]; then
    echo "$local_bin"
  else
    return 127
  fi
}

# 使う agy（Antigravity CLI）を決める。AGY_BIN があればそれ。
agy_bin() {
  local brew_bin="/opt/homebrew/bin/agy"
  local usr_bin="/usr/local/bin/agy"
  local local_bin="$HOME/.local/bin/agy"
  if [ -n "${AGY_BIN:-}" ]; then
    [ -x "$AGY_BIN" ] || return 127
    echo "$AGY_BIN"
  elif command -v agy >/dev/null 2>&1; then
    command -v agy
  elif [ -x "$brew_bin" ]; then
    echo "$brew_bin"
  elif [ -x "$usr_bin" ]; then
    echo "$usr_bin"
  elif [ -x "$local_bin" ]; then
    echo "$local_bin"
  else
    return 127
  fi
}

# dsh を headless で動かす。使い方: dsh_headless <秒> <dsh の引数...>
# モデルは環境変数 DSH_WORKER_MODEL、effort は DSH_WORKER_EFFORT で渡す（references/dsh-headless.patch.yml）。
dsh_headless() {
  local secs="$1" dsh; shift
  dsh=$(dsh_bin) || return 127
  DSH_TELEMETRY_DISABLED=1 with_timeout "$secs" "$dsh" --profile headless \
    --patch "$_common_dir/../references/dsh-headless.patch.yml" "$@"
}

# dsh で使えるモデルの名前を空白区切りで出す。読めなければ何も出さない。
# 一覧を出すコマンドがないので、ない名前を頼んで API のエラーから読む。モデルは動かないので料金はかからない。
dsh_models() {
  local err
  err=$(cd "${TMPDIR:-/tmp}" && DSH_WORKER_MODEL=no-such-model dsh_headless 30 list 2>&1 >/dev/null </dev/null) || true
  printf '%s\n' "$err" | sed -n 's/.*supported API model names are \(.*\), but you passed.*/\1/p' | tr -d ','
}

# 打ち切り時間つきでコマンドを動かす。切れたら終了コード 124 にする。
# macOS には timeout がないので、perl で代わりにする。ワーカーが起動したコマンドも残らないよう、プロセスグループごと止める。
with_timeout() {
  local secs="$1"; shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@"
  elif command -v gtimeout >/dev/null 2>&1; then
    gtimeout "$secs" "$@"
  else
    perl -e '
      my $secs = shift @ARGV;
      my $pid = fork() // die "fork できない\n";
      if (!$pid) { setpgrp(0, 0); exec { $ARGV[0] } @ARGV or die "起動できない: $ARGV[0]\n"; }
      $SIG{ALRM} = $SIG{TERM} = sub { kill "TERM", -$pid; sleep 5; kill "KILL", -$pid; exit($_[0] eq "ALRM" ? 124 : 143) };
      alarm $secs;
      waitpid($pid, 0);
      exit($? & 127 ? 128 + ($? & 127) : $? >> 8);' "$secs" "$@"
  fi
}
