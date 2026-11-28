# dotfiles

dotfiles の正本。編集はこのリポジトリのチェックアウトでのみ行う。既存のチェックアウトは
`ghq list -p` で探す。

ユーザー設定は GNU Stow で、グローバルなコマンドラインツールと macOS アプリはルートの
`Brewfile` で管理する。Nix は各プロジェクトのリポジトリで定義する開発環境専用とする。

## コミット前の検査

このリポジトリは公開する前提なので、コミットのたびに `.githooks/pre-commit` が空白の誤りと秘密情報を
gitleaks で調べる。gitleaks は `Brewfile`(macOS)と `windows/bootstrap.ps1`(Windows)で入る。
クローンしたら一度だけフックを有効にする:

```shell
git config core.hooksPath .githooks
```

## Stow で適用する

前提: GNU Stow。このリポジトリのチェックアウトのルートで実行する。

```shell
packages=(antigravity claude ghostty ghq git mise nix vim vscode zsh)
stow --simulate --target="$HOME" "${packages[@]}"
stow --target="$HOME" "${packages[@]}"
```

パッケージの中身を変えたあとは `--restow` を、パッケージのリンクを外すときは `--delete` を使う:

```shell
stow --restow --target="$HOME" zsh
stow --delete --target="$HOME" zsh
```

Stow は既存ファイルを置き換えず、競合があると停止する。移行中は、対応するパッケージを適用する前に
Home Manager が作ったリンクやファイルを削除するかバックアップする。`--adopt` はリポジトリの内容を
上書きすることがあるため、変更を確認せずに使わない。

## 個人用の Git 設定

共有の Git 設定は、識別情報とマシン固有の上書き設定のために `~/.config/git/config.local` を読み込む。
このファイルはローカルマシン上の、このリポジトリと Stow パッケージの外に置く。使うコミット用の識別情報は
そこで設定する:

```shell
git config --file "$HOME/.config/git/config.local" user.name "YOUR_COMMIT_NAME"
git config --file "$HOME/.config/git/config.local" user.email "YOUR_COMMIT_EMAIL"
```

コミットの名前とメールアドレスは公開されてよいものを選ぶ。設定をローカルに置いても、Git のコミットに
記録される作者情報は隠れない。現在のファイルから個人情報を消しても、既存の Git 履歴や GitHub
アカウントのメタデータからは消えない。

## Homebrew

`Brewfile` で宣言したものをすべてインストールする:

```shell
brew bundle install --file=Brewfile
```

MacTeX をインストールしたら、TeX Live のパッケージマネージャーとインストール済みパッケージを更新する:

```shell
sudo tlmgr update --self && sudo tlmgr update --all
```

マシンの状態が宣言と一致しているか確認する:

```shell
brew bundle check --file=Brewfile
```

削除する前に、インストール済みだが宣言されていないパッケージを確認する:

```shell
brew bundle cleanup --file=Brewfile
```

## 構成

各トップレベルのパッケージは `$HOME` 以下のパスをそのまま再現する:

- `zsh/.zshrc` は `~/.zshrc` になる。
- `git/.config/git/config` は `~/.config/git/config` になる。
- `claude/.claude/` は Claude Code のグローバルな指示、設定、スキル、サブエージェントを提供する。
- `antigravity/.gemini/config/plugins/agent-workflow/` は Antigravity のグローバルプラグイン
  （ルール、サブエージェント、スキル）として `~/.gemini/config/plugins/agent-workflow/` に配置される。
- `antigravity/Library/Application Support/Antigravity IDE/User/settings.json` は macOS の
  Antigravity IDE 設定パスに配置される。
- `vscode/Library/Application Support/Code/User/settings.json` は macOS の VS Code
  設定パスに配置される。拡張一覧は `vscode/.config/Code/extensions.txt` にある。
- `windows/` には Windows 用の別セットアップがある。

## プロジェクトごとの Nix

`flake.nix`、`flake.lock`、開発用の依存関係は、必要な各プロジェクトに置く。プロジェクトの環境には
`nix develop` で入るか、`use flake` を呼ぶ `.envrc` を用意して `direnv` を使う。

## ghq

```shell
ghq get https://github.com/OWNER/REPO
ghq list
```

このリポジトリは `ghq` の設定も管理する。ルートは `~/ghq` なので、GitHub のリポジトリは
`~/ghq/github.com/OWNER/REPO` に置かれる。

`ghq get` でクローンし、`$(ghq root)` 以下のリポジトリに移動する。

## Antigravity

`Brewfile` で Google Antigravity の 3 つを入れる。初回起動時にそれぞれ Google アカウントでサインインする。

- `Antigravity`(Agent Manager): 複数のエージェントを並行して動かすデスクトップアプリ。
- `Antigravity CLI`(`agy`): ターミナルから使うエージェント。`agy` で起動する。
- `Antigravity IDE`: エディタ。`antigravity-ide` で起動する。

`antigravity` Stow パッケージは、次の 2 つをリンクする。

- `~/.gemini/config/plugins/agent-workflow/`：グローバルな作業方針（`rules/AGENTS.md`）、
  読むだけの PR レビュー用サブエージェント（`agents/pr-reviewer.md`）、マルチエージェント運用スキル
  （`skills/agent-orchestrate/`、`skills/agent-models-refresh/`、`skills/shutdown-handoff/`）をまとめた
  プラグイン。
- `~/Library/Application Support/Antigravity IDE/User/settings.json`：Antigravity IDE の設定。

開発の分担は、全体管理が Antigravity（Gemini Neon）、実装が DeepSeek Harness（`dsh`）を主軸とする。
ローカルの段階表（`~/.config/agent-orchestrate/models.md`）に利用期限内の Claude Code を置いている間は
`run-claude.sh` をレビューや補助実装に併用でき、期限後や枠節約時は `pr-reviewer` サブエージェントを使う。
詳しくは `antigravity/.gemini/config/plugins/agent-workflow/rules/AGENTS.md` と `agent-orchestrate` スキルに書いている。

次のものはアプリがマシン固有の状態として書き換えるため、リンクしない。

- Agent Manager の設定は `~/Library/Application Support/Antigravity/` にある。
- CLI の設定は `~/.gemini/antigravity-cli/settings.json` にあり、起動のたびに書き直される。
- 認証情報は `~/.gemini/oauth_creds.json` と keychain に入る。

CLI の設定を残したいときは、`~/.gemini/antigravity-cli/settings.json` をリポジトリの外に
バックアップする。

## Claude Code

`claude` Stow パッケージは `~/.claude/CLAUDE.md`、`~/.claude/settings.json`、
`~/.claude/skills/`、`~/.claude/agents/` をリンクする。グローバルな作業方針は `CLAUDE.md` に書く。

Claude Code 単独で全体管理を行う場合の分担は、全体管理が Opus 5.5、実装が DeepSeek のモデル、レビューが
Claude Code のサブエージェント（`agents/pr-reviewer.md`）。指摘を直すかどうかは Opus が決める。詳しくは
`claude/.claude/CLAUDE.md` と `claude/.claude/skills/agent-orchestrate/` に書いている。

実装のワーカーは DeepSeek Harness の `dsh` で動かし、作業ツリーは `git worktree` で分ける。DeepSeek Harness の
アプリを入れて DeepSeek のアカウントでログインしておく。ワーカーの権限やデータの送り先は、
`claude/.claude/skills/agent-orchestrate/references/agents/dsh.md` に書いている。

`settings.json` は Pro プランでの開発向けに既定を Opus 5.5 の medium effort にし、よくある秘密情報の
場所の読み取りを拒否する。ファイルはリンクされているため、
Claude Code がユーザー設定に保存した変更はこのリポジトリに反映される。コミット前に確認する。
認証情報、セッション、キャッシュなどの実行時の状態は管理しない。

Windows については `windows/README.md` を参照。
