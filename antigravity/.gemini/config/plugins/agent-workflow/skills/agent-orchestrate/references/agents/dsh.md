# `dsh` を実装ワーカーとして使う

`dsh` は DeepSeek Harness の CLI。`--profile headless` で 1 件の依頼を実行して終了する。主として実装ワーカーに使い、読み取り専用レビューは段階表のレビュー担当（Claude Code・`run-agy.sh`・`pr-reviewer`）が使えないときの予備にする。以下の挙動は macOS 版 `0.2.1-rc.5` で確認済み。版が変わったら `dsh --profile headless --help` を正とする。

## 準備

- `brew install --cask deepseek-harness` はアプリのみを導入し、`dsh` を `PATH` に通さない。実行ファイルはアプリバンドル内の `Contents/Resources/runtime/cli/bin/dsh` にある。`scripts/_common.sh` の `dsh_bin` は `DSH_BIN`、`PATH`、アプリバンドル内の順に探索するため、バックグラウンド実行や非対話シェルでも見つかる（対話シェルでは `zsh/.zprofile` が `PATH` に追加する）。
- 認証は DeepSeek Harness アプリでログイン済みのアカウントを使う。headless は既定で保存済み認証を読まない（`MISSING_CREDENTIAL` で停止する）ため、公式手順どおり `references/dsh-headless.patch.yml` を `--patch` で渡す（`run-dsh.sh` が自動付与）。`ACCOUNT_SIGN_IN_REQUIRED` が出たら、操作者にアプリで再ログインしてもらう。
- 残高はアプリ設定の Account 画面で確認する（CLI からは取得不可）。消費分はここから引かれ、尽きると `ACCOUNT_QUOTA` で停止する（公式ドキュメントで確認済み、実機での枯渇は未確認）。操作者に残高を確認してもらい、段階表の「課金状況」へ記録する。
- API キー（環境変数または `~/.dsh/.env` の `DEEPSEEK_API_KEY`、`provider: deepseek-official`）でも動作する。キー管理は操作者が行い、エージェントは扱わない（この経路は未確認）。

## 実行

```bash
bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-dsh.sh 3600 <ワークツリーのパス> <モデル> <依頼文ファイル> [session id]
```

- `run_command` は短い `WaitMsBeforeAsync` でバックグラウンド化し、完了通知を待つ（`sleep` でポーリングしない）。標準サンドボックスはネットワークとワークツリー外アクセスを遮断するため、まず標準サンドボックスで試し、遮断された場合のみ `BypassSandbox: true` で再実行する。
- 依頼文ファイルと同じフォルダに、イベントログ `w-<ワークツリー名>.jsonl` と最終返答 `r-<ワークツリー名>.md` が出力される（同じワークツリーを再実行すると上書きされる）。
- 終了コードは次のとおり。

| コード | 意味 | 次の対応 |
|---|---|---|
| 0 | 完了 | 最終報告と差分を確認する（0 でも仕様どおりとは限らない） |
| 1 | 失敗・中止 | 標準エラーの `dsh: <コード>: <内容>` とログ末尾を確認する。`ACCOUNT_QUOTA` は残高切れのため操作者へ報告して停止する |
| 2 | 不正なモード | `DSH_PERMISSION_MODE` を見直す |
| 124 | タイムアウト打ち切り | 同じ `session id` で再開する（「継続」を参照） |
| 127 | `dsh` がない | インストール状態と `DSH_BIN` を確認する |

- ログは 1 行 1 JSON で `session` から始まり `final` で終わる。途中に `status`・`thinking`・`text`・`tool_call`・`tool_result` が入る。`final` 以外は 8KiB で切り詰められるため完全な記録ではない。読んだファイル内容が含まれるためリポジトリへコミットしない。
- 利用可能モデルの一覧は `check-models.sh` の「dsh のモデル」で確認する。存在しない名前を指定すると `INVALID_REQUEST` で停止する。

## 継続

`run-dsh.sh` の末尾に `session id` を渡す。`session id` は毎回「結果」行に表示される。

- 同一フォルダでのみ継続できる。別フォルダや存在しない ID では終了コード 1 で停止する。ワークツリーを削除すると継続できない。
- タイムアウト打ち切り後も同じ ID で再開でき、ワークツリー上の変更は保持される。

## 権限（確認済み範囲）

既定は `workspace-write`。`run-dsh.sh` は `workspace-write` と `read-only` のみ許可し、`danger-full-access` を拒否する。

| 操作 | `workspace-write` | `read-only` |
|---|---|---|
| ワークツリー内への書き込み | 可 | 不可 |
| ワークツリー外（ホーム等）への書き込み | 不可 | 不可 |
| 一時フォルダ（`/tmp`、`$TMPDIR`）への書き込み | 可 | 未確認 |
| `git commit`（共有 `.git` への書き込み） | 不可 | 不可 |
| ファイル読み取り（ホーム含む） | 可 | 可 |
| ネットワーク通信 | 可 | 未確認 |
| `gh` の既定認証 | `run-dsh.sh` が隠蔽 | `run-dsh.sh` が隠蔽 |

- ワーカーが `sandbox_permissions` で権限昇格を求めても、headless には承認窓口がないため失敗する（確認済み）。
- サンドボックスが止めるのはファイル書き込みのみ。**読み取りとネットワーク通信は止まらない。** ワーカーは `~/.ssh` やアプリ認証ファイルを読んで外部送信できる。信頼できない Issue やコードは中身を確認してから渡す。公式ドキュメントでもネットワークとプロセス可視性は保証対象外としている。
- `run-dsh.sh` は空の `GH_CONFIG_DIR` を渡し、`GH_TOKEN`・`GITHUB_TOKEN`・`SSH_AUTH_SOCK` を外すことで `gh` を未ログイン状態にする（確認済み）。**これは誤操作防止であり完全な境界ではない。** ワーカーは環境変数の再設定や keyring・SSH 鍵の読み取りが技術的に可能。GitHub 操作は指揮者が行う方針とし依頼文でも禁じるが、強制はできない。
- ワーカーが呼ぶコマンドの出力先がホームのキャッシュになっていると書き込み拒否で失敗する。ゲームエンジン等は環境変数でキャッシュ・設定の出力先をワークツリーまたは一時フォルダへ向ける。切り替えられないコマンドは指揮者が実行する。

## データとプライバシー

- 依頼文、読み取ったファイル、コマンド出力は `api.deepseek.com` へ送信される。Open Platform のプライバシーポリシーでは、データは中国のサーバーに保存されアカウント存続中は保持される。学習利用のオプトアウト窓口はあるが、Harness アカウント経由の入力へ適用されるかは未確認。非公開リポジトリへ適用する前に、操作者が [Harness の利用規約](https://www.deepseek.com/en/harness/terms-of-use/) と [プライバシーポリシー](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html) を確認し、判断を段階表または上書き設定へ記録する。
- `run-dsh.sh` は `DSH_TELEMETRY_DISABLED=1` を設定する（既定でも明示的フィードバック後にのみ送信される仕様）。
- セッション履歴は `~/.dsh/sessions/` に保存される。

## 打ち切り

`run-dsh.sh` に指定した秒数で打ち切り、終了コードは `124` になる。macOS では `with_timeout` がプロセスグループ単位で `TERM` を送り、5 秒後に `KILL` するため、ワーカー配下の子プロセスも残らない（確認済み）。

## 読み取り専用レビュー（予備）

```bash
DSH_PERMISSION_MODE=read-only bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-dsh.sh 600 <PR のワークツリー> <モデル> <依頼文ファイル>
```

- `read-only` サンドボックスにより書き込みを止める。依頼文には手順 4 の要件（編集・`commit` 禁止、正しさのバグに絞る、重大度・ファイル:行・再現手順で返す）と差分の見方（`git diff origin/<base>...HEAD`）を書く。`gh` は使えない。
- PR ブランチをチェックアウトしたワークツリーで実行し、稼働中ワーカーのワークツリーでは動かさない。
- 返ってきた指摘は他のレビュー担当と同様、鵜呑みにせず指揮者が該当箇所を直接確認して採否を決める。

## Windows（未確認）

macOS でのみ動作確認済み。公式ドキュメントによると Windows には次の違いがある。

- ワーカーの既定シェルは bash ではなく PowerShell になる。
- サンドボックスは ACL ベースで `partial` 扱いになる（強制しきれない範囲がある）。
- `dsh` を `PATH` へ通す専用スクリプト（`runtime/cli/command-path.ps1`）がある。見つからない場合は `DSH_BIN` で指定する。
- Git Bash では `timeout` が効かないことがある。超過した場合は手動でプロセスを止める。
