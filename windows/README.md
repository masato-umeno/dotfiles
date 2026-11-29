# Windows のセットアップ

Windows のアプリと CLI ツールはすべて **winget** で管理する（Scoop と Chocolatey は使わない）。

前提：`winget`（アプリ インストーラー）が使えること。

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
cd $HOME\dotfiles
.\windows\bootstrap.ps1
```

## 何が入るか

`bootstrap.ps1` は `$AppsWinget` に並べたアプリと CLI ツール（PowerShell 7、Windows Terminal、Git for Windows、`direnv`、`fzf`、`ghq`、`jq`、`zoxide` など）を winget で入れる。追加したいときは一覧に winget の ID を足す（ID は `winget search <名前>` で調べる）。

更新は `winget upgrade --all` でまとめて行う。

> A5:SQL Mk-2 は winget 経由で Microsoft Store から入るため、Microsoft Store へのサインインが必要になる場合がある。

## シェルと端末の設定

- **PowerShell 7**：`windows/powershell/` から `Documents\PowerShell\` にコピーされる。zsh と同じエイリアス（`ll` / `la` / `lg` / `..` / `j` / `g` / `repo` / `repo-code` (`rc`) / `ai-commit` / Docker Compose）を関数として定義し、Ctrl-R の fzf 履歴検索と zoxide・direnv 連携を入れる。`ls` は PowerShell 組み込み（`Get-ChildItem`）のまま。
- **Windows Terminal**：既定プロファイルを最新の PowerShell 7 に設定する。Windows Terminal を一度も開いていないと設定ファイルが作られていないため、開いてから bootstrap を再実行する。
- **Git Bash**：`windows/git-bash/` から `~/.bashrc`、`~/.bash_profile`、`~/.inputrc` にコピーされる（bootstrap を再実行すると上書きされる）。軽く保つためシェルフレームワークは入れず、zsh と共通のエイリアス・リポジトリ用ヘルパー・zoxide/direnv 連携・fzf 履歴検索・`ai-commit` だけを入れる。

bootstrap の実行後は PowerShell と Git Bash を開き直す。

## Antigravity

bootstrap は Antigravity（Agent Manager）と Antigravity CLI（`agy`）を winget で入れる。初回起動時にそれぞれ Google アカウントでサインインする。

`~/.gemini/config/plugins/agent-workflow/` は、リポジトリの `antigravity/.gemini/config/plugins/agent-workflow/` へのジャンクションとして作る。macOS の Stow と同じく、リポジトリの変更がすぐ反映される。すでに別のフォルダがあるときは置き換えずに止まるので、退避してから bootstrap を再実行する。プラグインのスクリプト（`.sh`）は Git Bash で動かす。

## Node / Python（mise + uv）

ランタイムのバージョンは mise、Python のパッケージと仮想環境は uv で管理する（どちらも winget で入る）。

- グローバル設定は `windows/mise/config.toml` から `~/.config/mise/config.toml` にコピーされる（Node は LTS、Python は 3.13）。macOS の `mise/` パッケージとは別に管理している。
- `%LOCALAPPDATA%\mise\shims` を User PATH の先頭に追加する。シェルの activate ではなく shims を使うため、VS Code や Unity などシェルを通さないアプリからも同じ node / python が見える。
- プロジェクトごとのバージョンは `mise use node@22` などで `mise.toml` に書く。
- Python プロジェクトでは `uv init` / `uv add` / `uv run`、CLI ツールは `uv tool install` を使う（uv は mise が入れた Python を見つけて使う）。
- 更新は `winget upgrade jdx.mise` / `winget upgrade astral-sh.uv` を使う（`mise self-update` は使わない）。

## 手動で片付けるもの

- nvm-windows や pyenv-win が入っていればアンインストールし、User PATH と `NVM_HOME` / `NVM_SYMLINK` を消す。
- 必要に応じて「設定 → アプリ → アプリ実行エイリアス」で `python.exe` / `python3.exe` をオフにする。
