# リポジトリガイドライン

## プロジェクト構成とモジュール

このリポジトリは GNU Stow で管理する dotfiles の正本。ファイルはトップレベルの Stow パッケージディレクトリに置き、`$HOME` 以下の配置先パスをそのまま再現する。macOS のグローバルパッケージはルートの `Brewfile` で管理し、Windows 固有のセットアップは `windows/` に置く。

## ビルド、テスト、開発コマンド

- `stow --simulate --target="$HOME" antigravity claude ghostty ghq git mise nix vim vscode zsh` — macOS の既定リンクをプレビューする。
- `stow --target="$HOME" antigravity claude ghostty ghq git mise nix vim vscode zsh` — macOS の既定リンクを適用する。
- `brew bundle check --file=Brewfile` — Homebrew の状態が宣言と一致するか確認する。

ビルドシステムはない。確認は「テスト方針」に従う。

## コーディングスタイルと命名規則

- 編集は最小限にし、既存ファイルのスタイルに合わせる。
- ファイル名は小文字にし、慣例的な dot-config パスを使う(例: `app/.config/app/...`)。

## テスト方針

自動テストはない。変更に当てはまる確認だけを行い、実行できなかった確認は理由とともに報告に書く。コミットは単一の検証可能な変更にまとめる。

| 変更 | 確認 |
|---|---|
| すべて | コミット時に `.githooks/pre-commit` が `git diff --cached --check` と gitleaks を実行する。`git config core.hooksPath` が `.githooks` でなければ設定する。`--no-verify` でフックを飛ばさない |
| パッケージのファイルの追加・移動・削除 | 上の `stow --simulate` を実行する。Stow で適用していない環境では、`--target` に `mktemp -d` の空のフォルダを渡す |
| シェルスクリプト・シェル設定 | `bash -n <ファイル>` と `git show :<ファイル> \| shellcheck -s bash -` を実行し、警告を増やさない。Windows の作業ツリーは CRLF のことがあるので、ステージ済みの内容を渡す |
| 実行するスクリプト | 通常の実行に加えて、依存するコマンドがないときと失敗するときの動作を確かめる。失敗が成功に見える出力にしない |
| アプリの設定 | アプリを開き直すか新しいシェルを起動して、期待どおり動くか確かめる |

## 注意事項

このリポジトリは GitHub で公開する前提。パスはホーム相対にし、例は汎用的なものにする。個人の識別情報やマシン固有の値は、リポジトリと Stow パッケージの外にあるローカルファイルに置く。Git の ignore ルールは Stow の配置対象から除外しない。

次のものはコミットしない。

- ユーザー名・マシン名を含む絶対パス（`C:\Users\<名前>\...`、`/Users/<名前>/...`）。`~`、`$HOME`、`%USERPROFILE%`、`$env:LOCALAPPDATA` などで書く。
- アプリが書き込むマシン固有の値：インストール先やランタイムのハッシュ入りパス、アプリの版、パイプ名、セッションや端末の ID など。Stow で配置した設定ファイルをアプリが書き換えることがある（例：Claude Code が `settings.json` に設定を書き足す）。その差分はコミットせず、必要ならローカルの設定に分ける。
- トークン・API キー・認証ファイル、メールアドレス（GitHub の noreply を除く）、ホスト名・IP アドレス、非公開のプロジェクトの名前・リポジトリ・ID。
- 特定のプロジェクトに固有の決まり。エージェントのスキルなどは汎用に書き、プロジェクト固有の値は各リポジトリの側（例：`.agents/<スキル名>.md`）に書く。

コミットの前に `git diff --cached` を見て、上に当たるものが入っていないか確かめる。エージェントは、作業と関係のない変更（アプリが書き換えた設定ファイルなど）をステージしない。操作者が含めるよう頼んだときは、別のコミットに分ける。

グローバルなエージェント方針は `antigravity/.gemini/config/plugins/agent-workflow/rules/AGENTS.md`（Antigravity 用）と `claude/.claude/CLAUDE.md`（Claude Code 用）にある。このファイルはリポジトリ固有のガイダンスに絞る。
