# Antigravity CLI（`agy`）をレビュー・見た目確認に使う

`run-agy.sh` は Antigravity CLI の非対話モード（`agy -p`）をタイムアウト付きで動かすラッパー。既定は `read-only` で、PR の読み取り専用レビューとスクリーンショットの見た目確認に使う。パターン A（Opus 5.5 メイン）の標準レビュー担当として Claude の枠を温存しつつ、異種モデルでのチェックと画像込みレビューを行う。パターン B（Neon メイン）でも、見た目確認を別セッションへ分けたいときに使える。以下の挙動は macOS 版 `agy` `1.5.x` で確認済み。バージョンが変わったら `agy --help` を確認する。

## 準備

- `scripts/_common.sh` の `agy_bin` は `AGY_BIN`、`PATH`、`/opt/homebrew/bin/agy`、`/usr/local/bin/agy`、`~/.local/bin/agy` の順に探す。
- 認証は `agy` でログイン済みの Google アカウントを使う。未ログインや期限切れで失敗したら、ユーザーにログイン状態を確認してもらう。

## 実行

**レビュー・見た目確認（既定：`read-only`）**

```bash
bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-agy.sh 600 <ワークツリーのパス> gemini-4-neon-high <依頼文ファイル> [conversation id]
```

**ワークツリー外（`/tmp` 外など）の画像フォルダも読ませるとき**

```bash
AGY_ADD_DIRS=<画像フォルダ1>:<画像フォルダ2> bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-agy.sh 600 <ワークツリーのパス> gemini-4-neon-high <依頼文ファイル>
```

- モデルは小〜中規模のコードレビューなら `gemini-4-neon-medium`、大規模・共通基盤・画像込みの見た目確認は `gemini-4-neon-high` を目安にする。
- effort は環境変数 `AGY_WORKER_EFFORT`（`low`・`medium`・`high`・`xhigh`・`max`）で渡せる。指定しなければモデルの既定で動く。
- `run_command` は短い `WaitMsBeforeAsync` でバックグラウンド実行し、完了通知を待つ（`sleep` でポーリングしない）。認証や API 通信が標準サンドボックスで遮断された場合だけ `BypassSandbox: true` で再実行する。
- 依頼文ファイルと同じフォルダに、次の 3 つが出力される（`run-dsh.sh`・`run-claude.sh` と衝突しない。同じワークツリーを再実行すると上書きされる）。
  - `w-<ワークツリー名>-agy.json`：`agy` の JSON 出力
  - `w-<ワークツリー名>-agy.err`：標準エラー
  - `r-<ワークツリー名>-agy.md`：最終返答
- 終了コードは次のとおり。

| コード | 意味 | 次の対応 |
|---|---|---|
| 0 | 完了 | 返答と指摘を確認する（JSON の `status` が `SUCCESS` 以外ならスクリプトが 1 に変えて返す） |
| 1 | 失敗・中止 | `w-<ワークツリー名>-agy.err` と `r-<ワークツリー名>-agy.md` を確認し、追加フォルダ指定の誤りやログイン切れを調べる |
| 2 | 引数・モード・effort の誤り | 引数、`AGY_PERMISSION_MODE`、`AGY_WORKER_EFFORT` を見直す |
| 124 | タイムアウト打ち切り | 同じ `conversation id` で再開する（「継続」を参照） |
| 127 | `agy` がない | インストール状態と `AGY_BIN` を確認する |

## 継続

`run-agy.sh` の最後に `conversation id` を付けると `--resume` で同じ会話を続けられる。`conversation id` は実行ごとの「結果」行か、`w-<ワークツリー名>-agy.json` の `conversation_id` で確認できる。同じ PR の修正後の再レビューや、画像差し替え後の再確認に使う。

## 見た目確認（スクリーンショットレビュー）

`dsh` などのテキスト実装ワーカーは、自動テストを通したまま見た目の不具合を残しやすい。見た目の変更がある PR では、次の流れでユーザーに見せる前に明らかな崩れを潰す。

1. **撮影 → Neon で画像＋差分レビュー → ズレを数値・箇所でワーカーへ差し戻す**。
2. **モデルは `gemini-4-neon-high` を使う。** 細部のズレや見切れは軽量モデルだと見落としやすい。
3. **1 回に渡す画像は 5〜10 枚に絞る。** 大量に渡すより、変更対象の画面や代表フレーム・前後比較に絞る方が検出力が落ちない。
4. **画像の置き場所**：`/tmp` 配下の画像は `--sandbox` のまま読める。`/tmp` 外に置く場合は `AGY_ADD_DIRS=<画像フォルダ>` で渡す。
5. **観点ごとに状態を書かせる。** 「問題ありますか？」と漠然と聞くと甘く通過しがちなので、ジャンル別プロファイル（`references/profiles/*.md`）の視覚検証チェックリスト（該当がなければ下の 5 観点）を依頼文に入れ、「画像上で実際に見えた状態」を 1 行ずつ書かせたうえで、異常があれば箇所・方向・修正目安値まで返させる。

### 既定のチェック観点（ジャンル別プロファイルがない場合）

- **配置・レイアウト**：要素の位置ずれ、不自然な余白・見切れ・はみ出しがないか
- **整合性・向き**：接続箇所のズレ、左右・上下反転、状態との食い違いがないか
- **UI・テキスト**：枠からの文字・要素のはみ出し、重なり、サイズ比の崩れがないか
- **描画抜け・素材**：パーツ・画像・影の欠損、素材の取り違えや仮素材の残存がないか
- **視認性・重なり**：背景とのコントラスト不足、他要素やレイヤーによる隠れがないか

## 権限と安全策

- `--sandbox`・`--disable-slash-commands`・`--print-timeout` を常に付ける。
- `read-only`（既定）ではプロンプト先頭に編集・`git commit`/`push`/`checkout`/`reset`/`stash`・`gh` 書き込み禁止の制約を自動で付ける。
- `workspace-write` は `git worktree add` で作ったワークツリーでしか起動しない（`require_linked_worktree`）。
- ワークツリー内で `git diff` / `status` が動くよう、`git rev-parse --git-common-dir` のパスを `--add-dir` で自動追加する。
- 空の `GH_CONFIG_DIR` を渡し、`GH_TOKEN`・`GITHUB_TOKEN`・`SSH_AUTH_SOCK` を外す。誤操作防止であり完全な隔離ではないため、信頼できない Issue やコードは中身を確認してから渡す。

## データとログ

- 依頼文、読んだファイル、画像、コマンド出力は Google の API に送られる。非公開リポジトリでの扱いは契約プランの規約に従う。
- `w-<ワークツリー名>-agy.json` と `r-<ワークツリー名>-agy.md` にはコードや出力が入るためリポジトリにコミットしない。ワークツリー外の一時フォルダに置く。
