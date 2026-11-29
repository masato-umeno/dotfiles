# リポジトリガイドライン

## 構成

GNU Stow で管理する dotfiles リポジトリ。トップレベルのパッケージディレクトリに、`$HOME` 以下の配置先パスをそのまま再現している。macOS のパッケージ一覧はルートの `Brewfile`、Windows 用のセットアップは `windows/` に置く。

## よく使うコマンド

- `stow --simulate --target="$HOME" antigravity claude ghostty ghq git mise nix vim vscode zsh` — macOS 向けリンクの事前確認
- `stow --target="$HOME" antigravity claude ghostty ghq git mise nix vim vscode zsh` — リンクの適用
- `brew bundle check --file=Brewfile` — Homebrew の状態が `Brewfile` と一致するか確認

## 編集方針

- 変更は最小限にし、既存ファイルの書き方に合わせる。
- ファイル名は小文字にし、慣例的な配置パスを使う（例：`app/.config/app/...`）。
- コミットは確認しやすい単位に分ける。

## 確認手順

自動テストはない。変更内容に当てはまる確認だけを行い、実行できなかった項目は理由とともに報告する。

| 変更内容 | 確認すること |
|---|---|
| すべて | コミット時に `.githooks/pre-commit` が `git diff --cached --check` と gitleaks を実行する。`git config core.hooksPath` が `.githooks` でなければ設定する。`--no-verify` は使わない |
| パッケージ内ファイルの追加・移動・削除 | 上の `stow --simulate` を実行する。Stow 未適用の環境では `--target` に `mktemp -d` の空ディレクトリを渡す |
| シェルスクリプト・シェル設定 | `bash -n <ファイル>` と `git show :<ファイル> \| shellcheck -s bash -` を実行し、警告を増やさない（Windows で CRLF になり得るためステージ済みの内容を渡す） |
| 実行スクリプト | 正常系に加えて、依存コマンドがない場合や失敗時の挙動を確かめる。失敗が成功に見える出力にしない |
| アプリの設定 | アプリを開き直すか新しいシェルを起動して動作を確かめる |

## 公開リポジトリとしての注意点

このリポジトリは GitHub で公開する前提のため、パスはホーム相対にし、例には汎用的な値を使う。個人情報やマシン固有の値は、リポジトリと Stow の外にあるローカルファイルに置く。Git の ignore ルールを Stow 対象から除外しない。

次のものはコミットしない。

- ユーザー名・マシン名を含む絶対パス（`/Users/<名前>/...`、`C:\Users\<名前>\...`）。`~`、`$HOME`、`%USERPROFILE%`、`$env:LOCALAPPDATA` などで書く。
- アプリが書き込むマシン固有の値（インストール先のハッシュ入りパス、バージョン、パイプ名、セッション・端末 ID など）。Stow でリンクした設定ファイルをアプリが自動編集することがある（例：Claude Code の `settings.json`）ため、その差分はコミットせず、必要ならローカル設定に分ける。
- トークン・API キー・認証ファイル、メールアドレス（GitHub の noreply を除く）、ホスト名・IP アドレス、非公開プロジェクトの名前・リポジトリ・ID。
- 特定プロジェクト固有の決まり。エージェントのスキルやルールは汎用に書き、プロジェクト固有の値は各リポジトリ側（例：`.agents/<スキル名>.md`）に置く。

コミット前に `git diff --cached` を確認し、上記が混ざっていないか確かめる。作業と関係ない差分（アプリが書き換えた設定ファイルなど）はステージしない。ユーザーから含めるよう指示された場合は別コミットに分ける。

グローバルなエージェント方針は `antigravity/.gemini/config/plugins/agent-workflow/rules/AGENTS.md`（Antigravity 用）と `claude/.claude/CLAUDE.md`（Claude Code 用）にある。このファイルにはこのリポジトリ固有の決まりだけを書く。
