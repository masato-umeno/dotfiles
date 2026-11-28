# Claude Code をレビュー・補助ワーカーにする

`run-claude.sh` は Claude Code の非対話モード（`claude -p`）を打ち切り時間つきで動かすラッパー。既定は `read-only` で、PR の読むだけのレビューに使う。難関 Issue や画像確認が要る Issue だけ、`CLAUDE_PERMISSION_MODE=workspace-write` で補助の実装ワーカーとして使える。段階表（`~/.config/agent-orchestrate/models.md`）に利用期限内の記載がある間だけ使い、期限切れ後は `pr-reviewer` や `dsh` に切り替える。ここに書いた挙動は macOS の Claude Code 2.1.x で確かめた。版が変わったら `claude --help` を正とする。

## 準備

- `scripts/_common.sh` の `claude_bin` は `CLAUDE_BIN`、`PATH`、`~/.local/share/mise/shims/claude`、`~/.local/bin/claude` の順に探すので、非対話シェルでも見つかる。
- 認証は Claude Code でログイン済みのアカウントを使う。未ログインや期限切れで失敗したら、操作者に `claude auth` の状態と段階表の期限を確かめてもらう。
- 利用枠（5 時間枠と週の枠）はデスクトップアプリや Claude Code の使用量表示で確認し、段階表の「課金状況」に記録する。利用期限がある場合は段階表の「条件・期限」列に `YYYY-MM-DD まで` と書く。

## 動かす

**レビュー（既定：`read-only`）**

```bash
bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-claude.sh 600 <ワークツリーのパス> <モデル> <依頼文ファイル> [session id]
```

**補助実装（`workspace-write`、`git worktree add` のワークツリー限定）**

```bash
CLAUDE_PERMISSION_MODE=workspace-write bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-claude.sh 3600 <ワークツリーのパス> <モデル> <依頼文ファイル> [session id]
```

- モデルは `sonnet`・`opus` などのエイリアス、または正式なモデル名を指定する。
- effort は環境変数 `CLAUDE_WORKER_EFFORT`（`low`・`medium`・`high`・`xhigh`・`max`）で渡せる。付けなければ Claude Code の既定で動く。
- `run_command` は短い `WaitMsBeforeAsync` でバックグラウンド化し、完了の通知を待つ（`sleep` でポーリングしない）。認証や API 通信が必要な実実行では標準サンドボックスで遮断されることがあるため、その場合は `BypassSandbox: true` で再実行する。
- 依頼文ファイルと同じフォルダに、次の 3 つが出る（`run-dsh.sh` とファイル名がぶつからないように分けている）。同じワークツリーをもう一度動かすと上書きされる。
  - `w-<ワークツリー名>-claude.json`：Claude Code の JSON 出力
  - `w-<ワークツリー名>-claude.err`：標準エラー
  - `r-<ワークツリー名>-claude.md`：最後の返答
- 終了コードは次のとおり。

| コード | 意味 | 次にすること |
|---|---|---|
| 0 | 完了 | 返答と差分を確かめる。JSON の `is_error` や `error_during_execution` が立っていた場合は、スクリプトが 1 に変えて返す |
| 1 | 失敗や中止 | `w-<ワークツリー名>-claude.err` と `r-<ワークツリー名>-claude.md` を見る。枠の上限や認証切れなら操作者に伝えて止め、`pr-reviewer` や `dsh` に切り替える |
| 2 | 引数・モード・effort の誤り | 引数、`CLAUDE_PERMISSION_MODE`、`CLAUDE_WORKER_EFFORT` を見直す |
| 124 | 打ち切り | 同じ session id で続ける（下の「続ける」） |
| 127 | `claude` がない | インストールと `CLAUDE_BIN` を確かめる |

## 続ける

`run-claude.sh` の最後に `session id` を付けると `--resume` で同じセッションを続ける。`session id` は実行のたびに「結果」の行に出るほか、`w-<ワークツリー名>-claude.json` の `session_id` でも分かる。

- 同じワークツリーで続ける。打ち切りのあとも、ワークツリーの変更はそのまま残る。

## 権限と安全策

すべてのモードで `--permission-prompts none` を付ける。承認プロンプトが必要な操作は待機せず自動で拒否される。

| 操作 | `read-only`（既定） | `workspace-write` |
|---|---|---|
| ワークツリーの中に書く | できない（`Edit`・`Write` 等を禁止） | できる（`--permission-mode auto`） |
| `git diff` / `log` / `show` / `status`、`ls`、`rg` | できる（`--allowedTools` で許可） | できる |
| `git commit` / `git push` / `gh` | できない（`dontAsk` で拒否） | できない（`--disallowedTools` で禁止） |
| メインのチェックアウトでの起動 | できる（読むだけのため） | 拒否（`require_linked_worktree`） |
| `gh` の既定の認証 | `run-claude.sh` が隠す | `run-claude.sh` が隠す |

- `read-only` は `--tools "Read,Grep,Glob,Bash"` と `--permission-mode dontAsk` を組み合わせ、読み取りコマンド以外を拒否する。依頼文にも `agents/pr-reviewer.md` と同じ方針（編集・commit しない、正しさのバグだけ、重大度・ファイル:行・起きる手順で返す）を書く。
- `run-claude.sh` は空の `GH_CONFIG_DIR` を渡し、`GH_TOKEN`・`GITHUB_TOKEN`・`SSH_AUTH_SOCK` を外す。誤操作を防ぐ仕組みであり完全な隔離ではないため、信頼できない Issue やコードは中身を確かめてから渡す。

## データとログ

- 依頼文、読んだファイル、コマンドの出力は Anthropic の API に送られる。非公開リポジトリでの扱いは操作者の契約プランの規約に従う。
- `w-<ワークツリー名>-claude.json` と `r-<ワークツリー名>-claude.md` にはコードや出力が入るので、リポジトリにコミットしない。ワークツリーの外の一時フォルダに置く。

## 打ち切り

`run-claude.sh` の秒数で止まり、終了コードは 124 になる。macOS では `with_timeout` がプロセスグループに TERM を送り、5 秒後に KILL する。
