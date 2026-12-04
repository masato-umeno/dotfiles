# `agy` を読み取り専用のレビュー担当として使う

`agy` は Antigravity CLI。`agy -p`（headless モード）で 1 件の依頼を実行して終了する。パターン A（Claude Code が指揮）で、撮影画像の見た目確認と大きな差分の 2 人目のレビューに使う。実装には使わない。以下の挙動は macOS 版 `1.5.24` で確認済み。バージョンが変わったら `agy --help` と `agy changelog` を確認する。

## 規約上の前提

Antigravity の規約 6 条と FAQ（2026-12-04 確認）は、改造していない CLI を公式のインターフェース（headless モードを含む）で、別のハーネスから tool や subagent として呼ぶことを認めている。この範囲を外れないよう、次を守る。

- `agy` 本体には手を加えず、公式のオプション（`-p`・`--settings`・`--add-dir` など）だけで呼ぶ。`run-agy.sh` もこの形だけを使う。
- Antigravity のログイン（OAuth トークンなど）や設定フォルダの認証情報を読まない・取り出さない・他のツールへ渡さない。認証は `agy` 自身に任せる。
- モデルをただ中継するプロキシとして使わない。頼むのはレビューや見た目確認などエージェントとしての仕事で、`agy` の返答を別のエージェントのモデル出力として流し込まない。Gemini のモデルを他社のエージェントへ直接つなぐ必要があるなら、FAQ のとおり AI Studio の API キーを使う（このスキルでは使わない）。
- 個人の利用枠を他の人と共有・融通しない。
- 違反すると Antigravity の利用が停止されうる（Google アカウント全体には及ばない）。規約が変わっていないか、`agent-models-refresh` の調査でときどき確かめる。

出典：[FAQ](https://antigravity.google/docs/faq/)、[利用規約](https://antigravity.google/terms)、[headless モード](https://antigravity.google/docs/cli/headless)、[権限](https://antigravity.google/docs/permissions)。

逆向き（Antigravity など他社のエージェントから `claude -p` を呼ぶ）は Anthropic の規約を調べていないため使わない。

## 準備

- `scripts/_common.sh` の `agy_bin` は `AGY_BIN`、`PATH`、`/opt/homebrew/bin/agy`、`/usr/local/bin/agy`、`~/.local/bin/agy` の順に探す。
- 認証は、ユーザーが一度対話モードの `agy` でログインしたアカウントを使う。ログインが切れていると headless では認証エラーで止まるので、ユーザーに対話モードで入り直してもらう。
- 使えるモデルは `agy models`、Gemini の残り枠（5 時間枠・週枠）は `agy usage` で見る。`check-models.sh` が両方の要点を 1 行で出す。

## 実行

```bash
bash ~/.claude/skills/agent-orchestrate/scripts/run-agy.sh 900 <PR のワークツリー> <モデル> <依頼文ファイル> origin/<base> [conversation id]
```

画像などワークツリー外のフォルダも読ませるとき：

```bash
AGY_ADD_DIRS=<撮影画像のフォルダ> bash ~/.claude/skills/agent-orchestrate/scripts/run-agy.sh 900 <PR のワークツリー> gemini-4-neon-high <依頼文ファイル> origin/<base>
```

- モデルは、見た目確認と大きな差分・共通基盤・CI のレビューに `gemini-4-neon-high`、小〜中の差分に `gemini-4-neon-medium` を使う。モデル名に effort が入っているので、`--effort` は使わない。
- `run_in_background: true` で実行し、完了通知を待つ（`sleep` でポーリングしない）。秒数は 600〜900 を目安にする。
- 依頼文ファイルはワークツリーの外（一時フォルダなど）に置く。中にあると止める。
- `run-agy.sh` は次を自動で行う。
  - `git diff --stat` と `git diff <基点>...HEAD` を `agy-<ワークツリー名>/diff.patch` に書き出し、そのフォルダを `--add-dir` で読めるようにする（`agy` はシェルを使えないため、差分はこちらで用意する）。
  - 依頼文の前に、読み取り専用の約束・差分ファイルの場所・外部データの扱い・出力形式を付ける。依頼文には PR 固有のことだけを書けばよい。
  - `--output-format json`・`--disable-slash-commands`・`--sandbox`・`--print-timeout`・`--settings references/agy-review.settings.json` を付ける。
- 依頼文ファイルと同じフォルダに、次が出る（同じワークツリーで再実行すると上書きされる）。
  - `agy-<ワークツリー名>/diff.patch`：渡した差分
  - `w-<ワークツリー名>-agy.json`：`agy` の JSON 出力（`conversation_id`・`status`・`response`・`error`・`finished_reason`・`usage`）
  - `w-<ワークツリー名>-agy.err`：標準エラー（拒否された操作の通知もここに出る）
  - `r-<ワークツリー名>-agy.md`：最終返答
- 終了コードは次のとおり。

| コード | 意味 | 次の対応 |
|---|---|---|
| 0 | 完了（`status` が `SUCCESS`） | 返答の指摘を確認する。権限で拒否された操作があっても 0 で終わるので、`.err` も一度見る |
| 1 | 失敗（`status` が `SUCCESS` 以外、またはモデル名の誤りなど） | `r-*-agy.md` の「エラー:」行と `.err` を確認する。認証エラーならユーザーに再ログインを頼む |
| 2 | 引数の誤り（基点が見つからない、追加フォルダがない、依頼文がワークツリー内など） | 引数と `AGY_ADD_DIRS` を見直す |
| 4 | 実行の前後でワークツリーが変わった | `git -C <ワークツリー> status` で中身を確かめる。`agy` の書き込みなら権限設定が効いていないので使用を止めて報告する。別の作業の変更なら、稼働中のワークツリーをレビューしていないか見直す |
| 124 | 打ち切り（`--print-timeout` の超過。`agy` 自体は終了コード 3 を返す） | 秒数を増やすか、差分や画像を絞って再実行する |
| 127 | `agy` がない | インストール状態と `AGY_BIN` を確認する。それまでは `pr-reviewer` で回す |

## 依頼文の雛形

`run-agy.sh` が出力形式と制約を付けるので、依頼文には次だけを書く。

```markdown
PR #<番号>（<タイトル>）のレビュー。ワークツリー: <絶対パス>

## 受け入れ条件
- <Issue の受け入れ条件を箇条書きで転記する>

## 見てほしいところ
- <正しさのバグに絞る。仕様との食い違い、境界値、状態遷移、エラー処理、競合、データ形式の互換性、テストが実際の挙動を確かめているか>
- <2 人目のレビューなら、1 人目（pr-reviewer）の指摘の要点。同じ指摘を繰り返させない>

## 画像（見た目確認のときだけ）
- <撮影画像の絶対パス。5〜10 枚に絞る>
- 観点: <選んだプロファイルの視覚観点。なければ下の 5 観点>

## ワーカーが確認できなかったこと
- <あれば>
```

既定の 5 観点（ジャンル別プロファイルがないとき）：配置・レイアウト、整合性・向き、UI・テキスト、描画抜け・素材、視認性・重なり（詳しくは `~/.claude/agents/pr-reviewer.md`）。

## 継続

同じ PR の再レビューは、`run-agy.sh` の末尾に前回の `conversation id`（「結果」行か JSON の `conversation_id`）を渡すと `--conversation` で同じ会話を続ける。依頼文には前回の指摘と直した点を書く。

## 権限（確認済み範囲）

`references/agy-review.settings.json` を `--settings` で渡す。この設定はそのセッション限りで、`~/.gemini/antigravity-cli/settings.json` には保存されない。

| 操作 | 結果 |
|---|---|
| ファイルの読み取り（ワークツリーと `--add-dir` のフォルダ） | 可 |
| 画像の読み取り（パスを依頼文に書く） | 可（色の判別まで確認） |
| ファイルの作成・編集（`write_file(*)` を deny） | 拒否 |
| シェルコマンド（`command(*)` を deny。`git` や `ls` も含む） | 拒否 |
| URL の取得（`read_url`・`execute_url`・`download_url` を deny） | 拒否 |
| MCP（`mcp(*)` を deny） | deny 済み（実機では試していない） |
| Web 検索（`search_web`） | 止められない。検索語は Google に送られる |

- 公式ドキュメントのとおり、規則は deny が allow より優先される。承認が要る操作は headless では承認できないため拒否され、実行は続いて終了コード 0 で終わる（標準エラーに通知が出る）。
- シェルを `--sandbox` だけで動かすと、ワークスペースへの書き込み（`touch` など）が通ることを確かめた。そのためシェルは丸ごと deny し、差分は `run-agy.sh` が用意する。
- `--mode plan` は依頼文の頭に計画用の指示を付けるだけで、書き込みを技術的に止めるとは書かれていない。使わない。
- 最後の守りとして、`run-agy.sh` は実行前後のワークツリー（`HEAD`・`status`・追跡ファイルの差分・未追跡ファイルの中身）を比べ、変わっていれば終了コード 4 にする。`.gitignore` 対象のファイルは比べない。
- `gh` と SSH の認証は、空の `GH_CONFIG_DIR` と `GH_TOKEN`・`GITHUB_TOKEN`・`SSH_AUTH_SOCK` の除去で見えなくする（シェルは deny 済みなので念のため）。
- 読み取りは止めていない。`agy` はホームのファイルも読めるので、信頼できない Issue やコードを渡す前に中身を確かめる。

## データとログ

- 依頼文、差分、読んだファイル、画像は Google に送られる。非公開リポジトリでの扱いはユーザーの Google のプランの規約に従う。
- 会話は `agy` の会話履歴（`agy conversations list`）に残る。
- 出力ファイルにはコードや差分が入るため、リポジトリにコミットしない。

## Windows（未確認）

macOS でのみ確認した。Windows ではシェルの許可規則が行全体の一致になるなど違いがある（公式ドキュメント）。`run-agy.sh` は bash と python を前提にしている。
