#--------------------------------------------------------------------------------
# 表示
#--------------------------------------------------------------------------------
# プロンプトにはカレントディレクトリ(%1~)だけを表示する
PROMPT='%F{cyan}%1~ %#%f '
# ls の色付け(ディレクトリを太字の紫にする)
# GNU ls 用
LS_COLORS='rs=0:di=01;35:'
export LS_COLORS
# macOS BSD ls 用
LSCOLORS='Fxfxcxdxbxegedabagacad'
export LSCOLORS

#--------------------------------------------------------------------------------
# 履歴
#--------------------------------------------------------------------------------
HISTFILE=$HOME/.zsh_history # 保存先
HISTSIZE=100000             # メモリ上の履歴件数
SAVEHIST=1000000            # ディスク上の履歴件数($HISTFILE)
# 履歴の重複を無視し、すべてのセッションで即座に共有する
setopt hist_ignore_dups
setopt share_history

# Ctrl-R でコマンド履歴を検索する(新しい順・重複除外)
if command -v fzf >/dev/null 2>&1; then
  fzf-history-widget() {
    local selected
    selected=$(fc -rln 1 \
      | awk '!seen[$0]++' \
      | fzf +s --query="$LBUFFER") || return

    BUFFER="$selected"
    CURSOR=${#BUFFER}
    zle reset-prompt
  }

  zle -N fzf-history-widget
  bindkey '^R' fzf-history-widget
fi

#--------------------------------------------------------------------------------
# 補完
#--------------------------------------------------------------------------------
# 補完を有効にする
autoload -Uz compinit && compinit
# 自動補完を有効にする
setopt auto_cd
# コマンドの自動補完を有効にする
setopt complete_in_word
# 補完候補をハイライトする
zstyle ':completion:*:default' menu select=1
# キャッシュで補完を高速化する
zstyle ':completion::complete:*' use-cache true
# 補完時に大文字小文字を区別しない
# 例: 'ls' と 'LS' を同じものとして扱う
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
# 補完候補を絞り込む
setopt list_packed
# cd したら自動で ls を実行する
function chpwd() {
  # エージェントなどの非対話シェルでは、cd の出力を増やさない
  [[ -o interactive ]] || return
  # ターミナルのタイトルを更新する
  print -Pn "\e]0;%2~\a"
  # カレントディレクトリの情報を表示する
  print -P "%~"
  ls
}

#--------------------------------------------------------------------------------
# ツールのパス
#--------------------------------------------------------------------------------

if command -v direnv >/dev/null 2>&1; then
  eval "$(direnv hook zsh)"
fi

if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate zsh)"
fi

if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

#--------------------------------------------------------------------------------
# エイリアス
#--------------------------------------------------------------------------------
# 便利系
alias ls='ls --color=auto'
alias ll='ls -l --color=auto'
alias la='ls -la --color=auto'
alias grep='grep --color=auto'
alias lg='ls -la --color=auto | grep'
alias ..='cd ../'
alias ...='cd ../../'
alias j=z

# ghq からリポジトリを選び、そのフルパスを返す
repo_path() {
  local dir
  dir="$(ghq list | fzf)" || return
  printf '%s\n' "$(ghq root)/$dir"
}

# 選んだリポジトリへ移動する。コマンド置換で使われた場合はパスを出力する
repo() {
  local selected_repo_path
  selected_repo_path="$(repo_path)" || return

  if [[ -t 1 ]]; then
    cd "$selected_repo_path" || return
    return
  fi

  printf '%s\n' "$selected_repo_path"
}

repo-code() {
  local selected_repo_path
  selected_repo_path="$(repo_path)" || return
  code -r "$selected_repo_path"
}

alias rc='repo-code'

# git(サブコマンドのエイリアスは ~/.config/git/config に定義)
alias g='git'

# ステージ済みの差分からコミットメッセージを生成し、論理的な単位のコミットに分割する
ai-commit() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "claude: command not found" >&2
    return 127
  fi

  if ! command -v jq >/dev/null 2>&1; then
    echo "jq: command not found" >&2
    return 127
  fi

  if git diff --cached --quiet; then
    echo "No staged changes."
    return 1
  fi

  local diff plan confirm entry msg f
  local -a files

  diff="$(git diff --cached)"

  if ! plan="$(claude -p <<EOF
Analyze the following git diff and split it into logical commits.

Return JSON:
[
  {
    "message": "...",
    "files": ["..."]
  }
]

Rules:
- Use Conventional Commits
- Group by logical concern
- Avoid mixing unrelated changes
- Output only the JSON array, without code fences or prose

Diff:
$diff
EOF
)"; then
    echo "ai-commit: claude failed" >&2
    return 1
  fi

  if ! printf '%s\n' "$plan" | jq -e 'type == "array"' >/dev/null 2>&1; then
    echo "ai-commit: invalid JSON plan from claude" >&2
    printf '%s\n' "$plan" >&2
    return 1
  fi

  echo "---- Proposed commit plan ----"
  printf '%s\n' "$plan"
  echo "------------------------------"

  read -r "confirm?Proceed with this plan? (y/N): "
  [[ "$confirm" != "y" ]] && return 0

  printf '%s\n' "$plan" | jq -c '.[]' | while IFS= read -r entry; do
    msg="$(printf '%s\n' "$entry" | jq -r '.message')"
    files=()
    while IFS= read -r f; do
      [[ -n "$f" ]] && files+=("$f")
    done < <(printf '%s\n' "$entry" | jq -r '.files[]')
    (( ${#files[@]} > 0 )) || continue

    git reset || return 1
    git add -- "${files[@]}" || return 1

    echo "Committing: $msg"
    git commit -F - <<< "$msg" || return 1
  done
}

# docker
alias dc='docker compose'
alias dcb='docker compose build'
alias dcr='docker compose restart'
alias dcu='docker compose up -d'
alias dce='docker compose exec'
alias dcd='docker compose down'

# Unity CLI
if [[ -r "$HOME/.unity/env" ]]; then
  . "$HOME/.unity/env"
fi
