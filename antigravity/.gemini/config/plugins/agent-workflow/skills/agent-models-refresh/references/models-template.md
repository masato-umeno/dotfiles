# コストと実力の段階表

`agent-orchestrate` が参照し、`agent-models-refresh` が更新する。リポジトリにはコミットしない。

更新日：YYYY-MM-DD
調査日：YYYY-MM-DD

## 課金状況

| サービス | プラン・契約 | 利用枠・残り | メモ |
|---|---|---|---|
| （例：Antigravity） | （例：Google アカウントのプラン） | （例：パターン B の指揮、パターン A のレビュー・視覚検証で使う） | |
| （例：Claude） | （例：月額プラン） | （例：5 時間枠と週枠、確認日） | （例：利用期限がある場合は `YYYY-MM-DD まで` と書く） |
| （例：DeepSeek） | （例：DeepSeek Harness アカウント、従量課金） | （例：残高） | |

- 今月かけてよい追加費用：
- 今の方針：

## 運用パターン（2 系統）

作業の性質と Claude の利用枠に応じて、次の 2 系統を使い分け・相互引き継ぎする。

- **パターン A（Opus 5.5 メイン）**：指揮 Claude Code（Opus 5.5）× 実装 `dsh`（`deepseek-flash`）× レビュー・視覚検証 `run-agy.sh`（`gemini-4-neon-high` / `medium`、`read-only`）。設計一貫性重視・新基盤向け。Claude の 5 時間枠が 80% を超えたらパターン B へ引き継ぐ。
- **パターン B（Neon メイン）**：指揮 Antigravity（Gemini 4 Neon）× 実装 `dsh`（`deepseek-flash`）× レビュー `run-claude.sh`（`opus` / `sonnet`、`read-only`、枠節約時は `pr-reviewer`）。長時間大量処理・Claude 枠温存向け。見た目変更 PR の視覚検証は Neon 側で一次ゲートを行う。

## 段階

役割ごとにコストの安い順で並べる。実装は Issue の内容に合うモデルから始め、止まったら次のモデルへ切り替える。期限のある行は「条件・期限」列に `YYYY-MM-DD まで` と書くと、`check-models.sh` が期限間近・期限切れを検出する。

| 役割 | エージェント | モデル | 向く仕事 | 止まりやすい仕事 | 条件・期限 |
|---|---|---|---|---|---|
| 全体管理（パターン A） | Claude Code | （例：Opus 5.5） | 設計一貫性重視・新基盤の計画、依頼文、切り替え、採否判断 | | （例：月額プラン枠内） |
| 全体管理（パターン B） | Antigravity | （例：Gemini 4 Neon） | 長時間大量処理・枠温存時の計画、依頼文、切り替え、採否判断 | | |
| 実装（主軸） | `dsh` | （例：deepseek-flash） | | | |
| 実装（予備） | `dsh` | （例：deepseek-v4-pro） | | | |
| 実装（補助） | Claude Code（`run-claude.sh`） | （例：sonnet / opus） | 難関 Issue、画像確認を伴う Issue | | （例：期限付きなら `YYYY-MM-DD まで`） |
| レビュー（パターン A） | Antigravity CLI（`run-agy.sh` の `read-only`） | （例：`gemini-4-neon-high` / `medium`） | 読み取り専用レビュー・異種モデル検証・視覚検証 | | |
| レビュー（パターン B） | Claude Code（`run-claude.sh` の `read-only`） | （例：opus / sonnet） | 読み取り専用レビュー（大型・共通基盤は opus） | | （例：期限付きなら `YYYY-MM-DD まで`） |
| レビュー（枠節約・予備） | `pr-reviewer` サブエージェント | （例：既定） | 読み取り専用レビュー（外部 CLI 不可時・枠節約時） | | |

## 候補と見送り

調査したが段階へ採用していないモデル。`check-models.sh` は段階表に名前が載っているモデルを調査済みとみなす。

| モデル | 判断 | 理由・条件 | 出典 | 調べた日 |
|---|---|---|---|---|

## 実績

`agent-orchestrate` がワーカー結果を受け取るたびに 1 行追記する。

| 日付 | リポジトリ | Issue の種類 | エージェント・モデル | 結果 | 止まった理由 |
|---|---|---|---|---|---|
