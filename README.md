# dotfiles

個人用の dotfiles リポジトリ。編集はこのリポジトリのチェックアウト上で行う（既存のチェックアウトは `ghq list -p` で探せる）。

- **macOS**：ユーザー設定は GNU Stow、CLI ツールとアプリはルートの `Brewfile` で管理する。
- **Windows**：`windows/` に別のセットアップがある（詳細は [windows/README.md](windows/README.md)）。
- **プロジェクトごとの開発環境**：Nix はグローバルでは使わず、必要な各プロジェクトのリポジトリ側で定義する。

## 構成

トップレベルのディレクトリが Stow パッケージになっており、中身は `$HOME` 以下のパスをそのまま再現している。

- `zsh/`：`~/.zshrc`、`~/.zprofile`
- `git/`：`~/.config/git/config`、`~/.config/git/ignore`
- `ghq/`：`~/.config/ghq/config.yml`（ルートは `~/ghq`）
- `ghostty/`、`mise/`、`nix/`、`vim/`：各ツールの設定
- `vscode/`：macOS の VS Code 設定（`~/Library/Application Support/Code/User/settings.json`）と拡張一覧（`vscode/.config/Code/extensions.txt`）
- `antigravity/`：Antigravity のプラグイン（`~/.gemini/config/plugins/agent-workflow/`）と Antigravity IDE の設定
- `claude/`：Claude Code のグローバル設定・指示・スキル・サブエージェント（`~/.claude/`）
- `windows/`：Windows 向けセットアップ一式

## セットアップ（macOS）

### 1. コミット前のフックを有効にする

このリポジトリは公開前提なので、コミット時に `.githooks/pre-commit` で空白ミスと秘密情報（gitleaks）をチェックする。クローン後に一度だけ有効にする。

```shell
git config core.hooksPath .githooks
```

gitleaks は `Brewfile`（macOS）と `windows/bootstrap.ps1`（Windows）で入る。

### 2. Homebrew パッケージを入れる

```shell
brew bundle install --file=Brewfile
```

よく使う確認コマンド：

```shell
# Brewfile の内容とマシンが一致しているか確認
brew bundle check --file=Brewfile

# Brewfile に書いていないインストール済みパッケージを確認
brew bundle cleanup --file=Brewfile
```

MacTeX を入れた場合は、TeX Live も更新しておく。

```shell
sudo tlmgr update --self && sudo tlmgr update --all
```

### 3. Stow でリンクする

リポジトリのルートで実行する（前提：GNU Stow）。

```shell
packages=(antigravity claude ghostty ghq git mise nix vim vscode zsh)
stow --simulate --target="$HOME" "${packages[@]}"
stow --target="$HOME" "${packages[@]}"
```

パッケージのファイル構成を変えたときは `--restow`、リンクを外すときは `--delete` を使う。

```shell
stow --restow --target="$HOME" zsh
stow --delete --target="$HOME" zsh
```

Stow は既存ファイルがあると上書きせず停止する。`--adopt` はリポジトリ側の内容を上書きすることがあるため、差分を確認せずに使わない。

### 4. Git のローカル設定を作る

名前・メールアドレスやマシン固有の Git 設定は、リポジトリと Stow の外にある `~/.config/git/config.local` に置く（共有の `git/.config/git/config` から読み込まれる）。

```shell
git config --file "$HOME/.config/git/config.local" user.name "YOUR_COMMIT_NAME"
git config --file "$HOME/.config/git/config.local" user.email "YOUR_COMMIT_EMAIL"
```

コミットに使う名前とメールアドレスは公開されて問題ないものを選ぶ。設定をローカルに分けても、コミット履歴や GitHub アカウント上の作者情報は残る。

## ツール別の補足

### プロジェクトごとの Nix

`flake.nix`、`flake.lock` などの開発環境定義は各プロジェクトのリポジトリに置く。環境には `nix develop` で入るか、`use flake` を書いた `.envrc` で `direnv` を使う。

### ghq

ルートは `~/ghq` に設定しているため、GitHub のリポジトリは `~/ghq/github.com/OWNER/REPO` に置かれる。

```shell
ghq get https://github.com/OWNER/REPO
ghq list
```

### Antigravity

`Brewfile` で次の 3 つが入る。初回起動時にそれぞれ Google アカウントでサインインする。

- **Antigravity**（Agent Manager）：複数エージェントを並行して動かすデスクトップアプリ
- **Antigravity CLI**（`agy`）：ターミナル用エージェント
- **Antigravity IDE**（`antigravity-ide`）：エディタ

`antigravity` パッケージは `~/.gemini/config/plugins/agent-workflow/`（グローバル方針・PR レビュー用サブエージェント・運用スキル）と Antigravity IDE の `settings.json` をリンクする。

次のファイルはアプリがマシンごとに書き換えるため管理対象外にしている。

- `~/Library/Application Support/Antigravity/`（Agent Manager の設定）
- `~/.gemini/antigravity-cli/settings.json`（CLI の設定。残したい場合はリポジトリ外にバックアップする）
- `~/.gemini/oauth_creds.json` と keychain（認証情報）

### Claude Code

`claude` パッケージは `~/.claude/CLAUDE.md`、`settings.json`、`skills/`、`agents/` をリンクする。認証情報・セッション・キャッシュなどの実行時データは管理しない。

- `settings.json` はリンクされているため、Claude Code 側で設定を変えるとリポジトリにも差分が出る。コミット前に確認する。
- マルチエージェント運用（ワーカー `dsh` やレビュー担当の使い分け）の詳細は、各パッケージ内のルール・`agent-orchestrate` スキルとローカルの `~/.config/agent-orchestrate/models.md` で管理する。
- ワーカーの `dsh` を使う場合は DeepSeek Harness アプリをインストールしてログインしておく（詳細は `claude/.claude/skills/agent-orchestrate/references/agents/dsh.md`）。
