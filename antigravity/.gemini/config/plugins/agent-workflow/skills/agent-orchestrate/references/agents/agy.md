# Antigravity CLI（`agy`）をレビュー・視覚検証担当として使う

`run-agy.sh` は Antigravity CLI の非対話モード（`agy -p`）を打ち切り時間つきで動かすラッパー。既定は `read-only` で、PR の読み取り専用レビューとスクリーンショットによる視覚検証（一次ゲート）に使う。パターン A（Opus 5.5 メイン）の標準レビュー担当として Claude の枠を温存しつつ、異種モデルによるクロスチェックと画像込みレビューを担う。パターン B（Neon メイン）でも、視覚検証を独立セッションへ切り出したいときに使える。以下の挙動は macOS 版 `agy` `1.5.x` で確認済み。版が変わったら `agy --help` を正とする。

## 準備

- `scripts/_common.sh` の `agy_bin` は `AGY_BIN`、`PATH`、`/opt/homebrew/bin/agy`、`/usr/local/bin/agy`、`~/.local/bin/agy` の順に探索する。
- 認証は `agy` でログイン済みの Google アカウントを使う。未ログインや期限切れで失敗したら、操作者にログイン状態を確認してもらう。

## 実行

**レビュー・視覚検証（既定：`read-only`）**

```bash
bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-agy.sh 600 <ワークツリーのパス> gemini-4-neon-high <依頼文ファイル> [conversation id]
```

**ワークツリー外（`/tmp` 外など）の画像フォルダも読ませるとき**

```bash
AGY_ADD_DIRS=<画像フォルダ1>:<画像フォルダ2> bash ~/.gemini/config/plugins/agent-workflow/skills/agent-orchestrate/scripts/run-agy.sh 600 <ワークツリーのパス> gemini-4-neon-high <依頼文ファイル>
```

- モデルは小〜中規模のコードレビューなら `gemini-4-neon-medium`、大規模・共通基盤・画像込みの視覚検証は `gemini-4-neon-high` を目安にする。
- effort は環境変数 `AGY_WORKER_EFFORT`（`low`・`medium`・`high`・`xhigh`・`max`）で渡せる。付けなければモデルの既定で動く。
- `run_command` は短い `WaitMsBeforeAsync` でバックグラウンド化し、完了の通知を待つ（`sleep` でポーリングしない）。認証や API 通信が必要な実実行では標準サンドボックスで遮断されることがあるため、その場合は `BypassSandbox: true` で再実行する。
- 依頼文ファイルと同じフォルダに、次の 3 つが出る（`run-dsh.sh`・`run-claude.sh` と衝突しない）。同じワークツリーをもう一度動かすと上書きされる。
  - `w-<ワークツリー名>-agy.json`：`agy` の JSON 出力
  - `w-<ワークツリー名>-agy.err`：標準エラー
  - `r-<ワークツリー名>-agy.md`：最後の返答
- 終了コードは次のとおり。

| コード | 意味 | 次の対応 |
|---|---|---|
| 0 | 完了 | 返答と指摘を確認する（JSON の `status` が `SUCCESS` 以外ならスクリプトが 1 に変えて返す） |
| 1 | 失敗・中止 | `w-<ワークツリー名>-agy.err` と `r-<ワークツリー名>-agy.md` を確認する。追加ディレクトリの指定誤りやログイン切れを調べる |
| 2 | 引数・モード・effort の誤り | 引数、`AGY_PERMISSION_MODE`、`AGY_WORKER_EFFORT` を見直す |
| 124 | タイムアウト打ち切り | 同じ `conversation id` で再開する（「継続」を参照） |
| 127 | `agy` がない | インストール状態と `AGY_BIN` を確認する |

## 継続

`run-agy.sh` の最後に `conversation id` を付けると `--resume` で同じ会話を続ける。`conversation id` は実行のたびに「結果」の行に出るほか、`w-<ワークツリー名>-agy.json` の `conversation_id` でも分かる。同じ PR の修正後の再レビューや、画像差し替え後の再確認に使う。

## 視覚検証（スクリーンショットレビュー）

`dsh` などのテキスト実装ワーカーは、自動テストを通したまま見た目の不具合を残しやすい。見た目の変更がある PR では、次の流れで Neon を一次ゲートにする。

1. **撮影 → Neon で視覚＋差分レビュー → ズレを数値・部位で `dsh` に差し戻す**（操作者に見せる前に明らかな崩れを潰す）。
2. **モデルは `gemini-4-neon-high` を使う。** 細部のめり込みや反転ずれは軽量モデルだと見落としやすい。
3. **1 回に渡す画像は 5〜10 枚単位に絞る。** 大量に一気に渡すより、変更対象の画面やモーションの代表フレーム・前後比較に絞る方が検出力が落ちない。
4. **画像の置き場所**：`/tmp` 配下の画像は `--sandbox` のまま直接読めることを確認済み。`/tmp` 外のディレクトリに画像を置く場合は `AGY_ADD_DIRS=<画像フォルダ>` で渡す。
5. **観察を強制するチェックリストを依頼文に入れる。** 「問題ありますか？」と漠然と聞くと甘く通過しがちなので、下の 5 観点ごとに「画像上で実際に見えた状態」を 1 行ずつ書かせ、異常があれば部位・方向・修正目安値まで返させる。

### 視覚検証チェックリスト（依頼文に貼る目安）

- **接地**：足・台座・設置物が床や地面にめり込んでいないか／宙に浮いていないか
- **接続と向き**：武器・手元・装飾・エフェクトが持ち手や基準位置から離れていないか、左右反転や上下の向きが逆になっていないか
- **UI・テキスト**：枠からの文字・ゲージのはみ出し、要素同士の重なり、画面占有率やサイズ比の破綻、空の帯やタブがないか
- **描画抜け・素材**：影・テクスチャ・パーツの欠損、意図しない別素材の流用や仮素材の置き忘れがないか
- **視認性・遮蔽**：背景とのコントラスト不足、演出や対象が窓・UI・手前のレイヤーで隠れていないか

## 権限と安全策

- `--sandbox`・`--disable-slash-commands`・`--print-timeout` を常に付ける。
- `read-only`（既定）ではプロンプト先頭に編集・`git commit`/`push`/`checkout`/`reset`/`stash`・`gh` 書き込み禁止の制約を自動付与する。
- `workspace-write` は `git worktree add` で作った連結ワークツリーでしか起動しない（`require_linked_worktree`）。
- 連結ワークツリーで `git diff` / `status` が動くよう、`git rev-parse --git-common-dir` の実体を `--add-dir` で自動追加する。
- 空の `GH_CONFIG_DIR` を渡し、`GH_TOKEN`・`GITHUB_TOKEN`・`SSH_AUTH_SOCK` を外す。誤操作を防ぐ仕組みであり完全な隔離ではないため、信頼できない Issue やコードは中身を確かめてから渡す。

## データとログ

- 依頼文、読んだファイル、画像、コマンドの出力は Google の API に送られる。非公開リポジトリでの扱いは操作者の契約プランの規約に従う。
- `w-<ワークツリー名>-agy.json` と `r-<ワークツリー名>-agy.md` にはコードや出力が入るので、リポジトリにコミットしない。ワークツリーの外の一時フォルダに置く。
