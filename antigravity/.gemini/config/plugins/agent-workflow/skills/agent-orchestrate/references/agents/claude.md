# Claude Code をレビュー・補助ワーカーとして使う

`run-claude.sh` は Claude Code の非対話モード（`claude -p`）を打ち切り時間つきで動かすラッパー。既定は `read-only` で、パターン B（Neon メイン）における PR の読み取り専用レビューに使う。難関 Issue や画像確認を伴う Issue のみ、`CLAUDE_PERMISSION_MODE=workspace-write` で補助実装ワーカーとして使える。利用可否と期限は段階表（`~/.config/agent-orchestrate/models.md`）に従い、枠上限や期限切れ時は `pr-reviewer` や `dsh` へ切り替える。以下の挙動は macOS 版 Claude Code `2.1.x` で確認済み。版が変わったら `claude --help` を正とする。

## 準備

- `scripts/_common.sh` の `claude_bin` は `CLAUDE_BIN`、`PATH`、`~/.local/share/mise/shims/claude`、`~/.local/bin/claude` の順に探索するため、非対話シェルでも見つかる。
- 認証は Claude Code でログイン済みのアカウントを使う。未ログインや期限切れで失敗したら、操作者に `claude auth` の状態と段階表の条件を確認してもらう。
- 利用枠（5 時間枠・週枠）はデスクトップアプリや Claude Code の使用量表示で確認し、段階表の「課金状況」へ記録する。利用期限がある場合は段階表の「条件・期限」列に `YYYY-MM-DD まで` と書く。

## 実行

**レビュー（既定：`read-only`）**

```bash
bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-claude.sh 600 <ワークツリーのパス> <モデル> <依頼文ファイル> [session id]
```

**補助実装（`workspace-write`、`git worktree add` のワークツリー限定）**

```bash
CLAUDE_PERMISSION_MODE=workspace-write bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-claude.sh 3600 <ワークツリーのパス> <モデル> <依頼文ファイル> [session id]
```

- モデルは `sonnet`・`opus` などのエイリアス、または正式モデル名を指定する。
- effort は環境変数 `CLAUDE_WORKER_EFFORT`（`low`・`medium`・`high`・`xhigh`・`max`）で渡せる（未指定なら既定）。
- `run_command` は短い `WaitMsBeforeAsync` でバックグラウンド化し、完了通知を待つ（`sleep` でポーリングしない）。まず標準サンドボックスで試し、認証や API 通信が遮断された場合のみ `BypassSandbox: true` で再実行する。
- 依頼文ファイルと同じフォルダに、次の 3 つが出力される（`run-dsh.sh`・`run-agy.sh` と衝突しない。同一ワークツリーを再実行すると上書きされる）。
  - `w-<ワークツリー名>-claude.json`：Claude Code の JSON 出力
  - `w-<ワークツリー名>-claude.err`：標準エラー
  - `r-<ワークツリー名>-claude.md`：最終返答
- 終了コードは次のとおり。

| コード | 意味 | 次の対応 |
|---|---|---|
| 0 | 完了 | 返答と差分を確認する（JSON の `is_error` や `error_during_execution` が立っていればスクリプトが 1 に変えて返す） |
| 1 | 失敗・中止 | `w-<ワークツリー名>-claude.err` と `r-<ワークツリー名>-claude.md` を確認する。枠上限や認証切れなら操作者へ報告して止め、`pr-reviewer` や `dsh` へ切り替える |
| 2 | 引数・モード・effort の誤り | 引数、`CLAUDE_PERMISSION_MODE`、`CLAUDE_WORKER_EFFORT` を見直す |
| 124 | タイムアウト打ち切り | 同じ `session id` で再開する（「継続」を参照） |
| 127 | `claude` がない | インストール状態と `CLAUDE_BIN` を確認する |

## 継続

`run-claude.sh` の末尾に `session id` を渡すと `--resume` で同一セッションを継続する。`session id` は毎回「結果」行に表示されるほか、`w-<ワークツリー名>-claude.json` の `session_id` でも確認できる。

- 同一ワークツリーで継続する。打ち切り後もワークツリー上の変更は保持される。

## 権限と安全策

すべてのモードで `--permission-prompts none` を付与する。承認プロンプトが必要な操作は待機せず自動拒否される。

| 操作 | `read-only`（既定） | `workspace-write` |
|---|---|---|
| ワークツリー内への書き込み | 不可（`Edit`・`Write` 等を禁止） | 可（`--permission-mode auto`） |
| `git diff` / `log` / `show` / `status`、`ls`、`rg` | 可（`--allowedTools` で許可） | 可 |
| `git commit` / `git push` / `gh` | 不可（`dontAsk` で拒否） | 不可（`--disallowedTools` で禁止） |
| メインチェックアウトでの起動 | 可（読み取り専用のため） | 拒否（`require_linked_worktree`） |
| `gh` の既定認証 | `run-claude.sh` が隠蔽 | `run-claude.sh` が隠蔽 |

- `read-only` は `--tools "Read,Grep,Glob,Bash"` と `--permission-mode dontAsk` を組み合わせ、読み取り系コマンド以外を拒否する。依頼文にも `agents/pr-reviewer.md` の方針（編集・`commit` 禁止、正しさのバグに絞る、重大度・ファイル:行・再現手順で返す）を書く。
- `run-claude.sh` は空の `GH_CONFIG_DIR` を渡し、`GH_TOKEN`・`GITHUB_TOKEN`・`SSH_AUTH_SOCK` を外す。誤操作防止であり完全な隔離ではないため、信頼できない Issue やコードは中身を確認してから渡す。

## データとログ

- 依頼文、読み取ったファイル、コマンド出力は Anthropic の API へ送信される。非公開リポジトリでの扱いは操作者の契約プラン規約に従う。
- `w-<ワークツリー名>-claude.json` と `r-<ワークツリー名>-claude.md` にはコードや出力が含まれるためリポジトリへコミットしない。ワークツリー外の一時フォルダに置く。

## 打ち切り

`run-claude.sh` に指定した秒数で打ち切り、終了コードは `124` になる。macOS では `with_timeout` がプロセスグループ単位で `TERM` を送り、5 秒後に `KILL` する。
