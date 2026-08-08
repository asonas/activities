# Bluesky Activities Collector

ason.as の Bluesky 上の活動を activities に取り込み、daily note からの transclude 対象とする。tempest CLI をラップする pull 型 collector として実装する。

## 背景と目的

activities は現在 calendar / github / browser / claude_code の4ソースを `.cache/<source>/YYYY-MM-DD.jsonl` に蓄積し、`activities-render` で vault 内 `activities/YYYY-MM-DD.md` の対応セクションを上書きする pull 型のデータパイプラインとして動いている。

ユーザーは自身が開発している tempest CLI（`/Users/asonas/ghq/github.com/asonas/tempest`）から Bluesky に投稿しており、その投稿履歴を1日の活動ログの一部として保存したい。tempest は accounts.json で認証情報を保持し `set-default` でデフォルトアカウントを切替できるため、activities 側で改めて認証フローを持つ必要はない。

目的は2点に整理できる。

1. その日に Bluesky で何を発信したかを後から振り返れるようにする
2. daily note の `## Bluesky` セクションを transclude で生成し、`/morning` の流れに統合する

## スコープ

### In scope (Phase 1)
- tempest CLI の `feed me --format=json` を実行して **自分のオリジナル投稿（リプライ含む）** を取得する
- `.cache/bluesky/YYYY-MM-DD.jsonl` への保存
- `activities/YYYY-MM-DD.md` の `<!-- BEGIN: bluesky -->` 〜 `<!-- END: bluesky -->` セクションを箇条書きでレンダリング
- `activities-collect` から他コレクタと並んで自動収集できるようにする
- 手動再取り込み CLI `activities-bluesky-import`（日付・期間指定）
- `/morning` の Step 6a の後段で当日分の Bluesky を取り込み・レンダリングする

### Out of scope（将来検討）
- **リポスト** と **いいね**: 現行 tempest は `getAuthorFeed` のレスポンスから `entry["reason"]` を捨てており、`getActorLikes` を叩く subcommand も持たない。Phase 2 として tempest 側に下記いずれかの拡張を加えるのが前提
  - `tempest feed me --include-reposts` で `reasonRepost` 行を残した raw 出力
  - `tempest likes me --format=json` 相当の新 subcommand
- `tempest909.bsky.social` 等、default アカウント以外の収集（必要になったら `--user` 渡しで対応可能だが、初期実装では default のみ）
- 他人の投稿の収集
- 自分宛リプライの通知ストリーム
- Bluesky メディア（画像 / 動画）のローカル保存
- Jetstream 等のリアルタイム購読

## tempest CLI への前提

ユーザーは tempest の開発者で、main ブランチがリリースより先行することがある。そのため activities collector は **インストール済みの gem ではなく、リポジトリ作業コピーの `bundle exec exe/tempest` を直接呼ぶ**。

- 実行ディレクトリ: `/Users/asonas/ghq/github.com/asonas/tempest`（`config.yml` で設定可、上書き可）
- 実行コマンド: `bundle exec exe/tempest feed me --format=json --since <iso8601> --until <iso8601> --limit <n>`
- 認証情報は tempest 側の `accounts.json` をそのまま使う（activities は認証に関与しない）
- 既定アカウントは `tempest accounts set-default` で `ason.as` に設定済みである前提
- tempest のページング最大は `MAX_LIMIT = 100`（feed.rb 参照）

`feed me --format=json` の各行は1ポストの JSON で、下記キーを持つ（実測済み）。

```json
{"uri":"at://did:plc:.../app.bsky.feed.post/3mm...",
 "cid":"...",
 "author":{"did":"...","handle":"ason.as","display_name":"asonas"},
 "text":"パトレイバーの読み切りよかった...",
 "created_at":"2026-05-20T00:30:25.563Z",
 "indexed_at":"2026-05-20T00:30:26.572Z",
 "langs":["ja"],
 "reply":null,
 "facets":[{"kind":"link","uri":"...","byte_start":0,"byte_end":36}],
 "embed":{"kind":"external"},
 "like_count":0,"repost_count":0,"reply_count":0}
```

## データモデル

### `.cache/bluesky/YYYY-MM-DD.jsonl`

1行1レコードの JSONL。日付は `created_at` を JST に変換した日で日割りする（`Collectors::Base#append_events` の既存挙動を踏襲）。

| field | type | 説明 |
|---|---|---|
| `id` | string | `bluesky:post:<at-uri>` 形式。重複排除に使う |
| `source` | string | 固定で `"bluesky"` |
| `kind` | string | `"post"`（`reply` が非 null なら `"reply"`） |
| `ts` | string (ISO 8601) | `created_at` をそのまま |
| `handle` | string | 行為者ハンドル（初期は `ason.as`） |
| `did` | string | 行為者 DID |
| `subject` | object | 下記参照 |
| `raw` | object | tempest のレスポンス本体（後方互換のため保持） |

`subject` の構造:

```json
{
  "uri": "at://.../app.bsky.feed.post/3mm...",
  "cid": "...",
  "text": "本文",
  "langs": ["ja"],
  "reply_parent_uri": null,
  "reply_root_uri": null,
  "links": ["https://example.com/..."],
  "embed_kind": "external",
  "like_count": 0,
  "repost_count": 0,
  "reply_count": 0
}
```

`kind` の判定は `record.reply` ＝ tempest 出力では `reply` キーの有無で行う。`reply` が non-null なら `"reply"`、それ以外は `"post"`。

### 同期状態: `.state/bluesky.yml`

`Activities::SyncState` を流用し、ハンドル別に最終取得時刻を持つ。

```yaml
ason.as:
  last_indexed_at: "2026-05-20T00:30:26.572Z"
```

差分取得は「`last_indexed_at` 以降の `indexed_at` を持つレコードのみ append」。`activities-collect` は state を読んで `--since` を自動算出する。手動 import で `--since` を明示した場合は state を読み書きしない。

## アーキテクチャ

### モジュール構成

```
lib/
  collectors/
    bluesky.rb               # Collectors::Bluesky < Collectors::Base
  activities/
    bluesky_runner.rb        # tempest CLI を Open3 で呼ぶ薄いラッパ
    renderers/
      bluesky.rb             # 箇条書きレンダラ
bin/
  activities-bluesky-import  # 手動取り込み CLI
```

### `Activities::BlueskyRunner`

tempest CLI を `Open3.capture3` で呼ぶだけの薄いラッパ。テスト時はモックで差し替えられるよう、interface を細く切る。

```ruby
class Activities::BlueskyRunner
  def initialize(tempest_repo:, handle: nil)
    @tempest_repo = Pathname.new(tempest_repo).expand_path
    @handle = handle
  end

  # 指定期間の自分の投稿を JSON Lines 風出力で受け取り、各行を JSON.parse して配列で返す
  def feed_me(since:, until_at:, limit: 100)
    cmd = ["bundle", "exec", "exe/tempest"]
    cmd += ["--user", @handle] if @handle  # default 以外を使う場合のみ
    cmd += ["feed", "me", "--format=json", "--limit", limit.to_s]
    cmd += ["--since", since.iso8601] if since
    cmd += ["--until", until_at.iso8601] if until_at
    stdout, stderr, status = Open3.capture3(*cmd, chdir: @tempest_repo.to_s)
    raise "tempest exited #{status.exitstatus}: #{stderr}" unless status.success?
    stdout.each_line.map { |l| JSON.parse(l) }
  end
end
```

### `Collectors::Bluesky`

`Collectors::Base` を継承し、`source = "bluesky"` を返す。`run` はカーソル方式で動く。

1. `state` から `last_indexed_at` を読み、`since = max(last_indexed_at, now - backfill_window_days)` を算出（state 空 / 不在時は `now - backfill_window_days`）
2. `BlueskyRunner#feed_me(since:, until_at: now, limit:)` で取得
3. `id` (`bluesky:post:<at-uri>`) で重複排除し、既に該当日の cache に書かれている uri は無視（再実行に対する idempotency）
4. `Activities::Event` に詰めて `append_events`（`created_at` JST で日割り）
5. 取得レコード中の最大 `indexed_at` を state に保存
6. 副作用として「更新された日付の Set」を stdout に1行 JSON で吐く（例: `{"updated_dates":["2026-05-19","2026-05-20"]}`）。`/morning` がこれを読んで該当日のみ追加で render することも将来可能。Phase 1 では `/morning` 側は前日 + 今日固定で良い

カーソル更新の単位は **レコードを cache に正常に書き終えた後**。書き込み前に state を進めてしまうとクラッシュ時に取りこぼす。

### 設定 (`config.yml`)

```yaml
bluesky:
  tempest_repo: ~/ghq/github.com/asonas/tempest   # tempest CLI のリポジトリパス
  handle: ason.as                                  # 取得対象ハンドル（tempest の default と一致する想定）
  page_size: 100                                   # tempest 側 MAX_LIMIT
  backfill_window_days: 7                          # state 空のときの遡り日数の上限
```

`tempest_repo` の存在確認と `bundle exec exe/tempest` が走るかの sanity check は collector 初期化時に行い、失敗時は分かりやすいエラーで停止する。

### `activities-collect` への統合

`bin/activities-collect` の `collectors` Hash に下記を追加する。

```ruby
"bluesky" => lambda {
  Collectors::Bluesky.new(
    cache_root: cache_root,
    state_root: state_root,
    config: config.bluesky,
  )
},
```

`--source bluesky` での個別実行と、引数なしの全ソース実行の両方をサポートする。

### `activities-bluesky-import` CLI

calendar のパターンに合わせる。tempest CLI に直接渡せる薄いラッパ。

```
Usage: activities-bluesky-import [options]
  --since YYYY-MM-DD       取得開始（指定日 00:00 JST 以降）
  --until YYYY-MM-DD       取得終了（既定: today 23:59 JST）
  --config PATH
  --reset-state            state を消してから取り込む
```

state を使わない単発取得を想定し、`--since`/`--until` 指定時は state を読み書きしない。

## レンダリング

`activities/YYYY-MM-DD.md` の `<!-- BEGIN: bluesky -->` ブロックに **timestamp - 本文 [link]** 形式の箇条書きを出力する。時系列降順（最新が上）。

```markdown
<!-- BEGIN: bluesky -->
## Bluesky

- 09:30 パトレイバーの読み切りよかった... [post](https://bsky.app/profile/ason.as/post/3mm...)
- 23:18 6月のマシンライブに向けて、ケーブルの配線をしている... [link](https://www.soundhouse.co.jp/products/detail/item/289511/) [post](https://bsky.app/profile/ason.as/post/3mm...)
<!-- END: bluesky -->
```

ルール:

- 時刻は `created_at` を JST にして `HH:MM`
- 本文は単一行に整形（改行→半角スペース1つ）、80文字を超える場合は `…` で打ち切る
- `facets` の link は本文末尾に `[link](<URI>)` を追加。複数 link なら `[link] [link]` と並べる（短縮ラベルは付けない）
- 投稿パーマリンクは必ず末尾に `[post](https://bsky.app/profile/<handle>/post/<rkey>)` を付ける（`<rkey>` は `at-uri` 末尾セグメント）
- `kind=reply` のものは行頭に `↩ ` を付ける（自分起点の発言とリプライを視覚的に区別）
- レコード0件のときは `_イベントなし_` を出力（既存 collector と統一）

### renderer への登録

`lib/activities/renderer.rb` の `SECTION_RENDERERS`（Phase 5 で導入された Hash）に `"bluesky" => Activities::Renderers::Bluesky.new` を追加する。

## エラー処理

tempest CLI の呼び出しに集約されるため、失敗パターンは shellout の失敗に集約される。

- `bundle exec exe/tempest` の exit 非0: stderr をそのまま例外メッセージに乗せて collector を失敗させる
- JSON.parse 失敗: tempest 出力の互換が壊れた可能性。該当行のみスキップせず、全体を失敗させる（部分書き込み防止）
- tempest CLI が見つからない / `tempest_repo` が存在しない: collector 初期化時にエラー
- tempest accounts.json が無い / refresh token 失効: tempest 側のエラーがそのまま伝播するので、ユーザーに `tempest login` を促すメッセージを stderr に含める
- `append_events` 失敗時の部分書き込み防止: 既存 base.rb の挙動どおり、1日分はオンメモリで集約してから JSONL に追記

リトライは行わない。tempest 側の transient エラー（429 / 5xx）は次回の collect 実行で取り込まれる。

## /morning との統合

方針はカーソル方式に統一する。`/morning` は「前日固定で1日分取る」ことはせず、`.state/bluesky.yml` の `last_indexed_at` 以降を全部追従する。週末や祝日で `/morning` を回さなかった日があっても、次回実行時に取りこぼし分をまとめて拾える。

### Step 6a への追加

calendar 直後に下記2ステップを差し込む。

```bash
cd /Users/asonas/workspace/activities

# 既存: カレンダー
cat /tmp/activities-calendar-events.json | mise exec -- bundle exec bin/activities-calendar-import --date YYYY-MM-DD
mise exec -- bundle exec bin/activities-render --source calendar --date YYYY-MM-DD

# 追加: Bluesky（カーソル方式）
# 取得: state を見て前回実行以降の差分を取り込む（backfill_window_days=7 が上限）
mise exec -- bundle exec bin/activities-collect --source bluesky

# 描画: 前日 + 今日を再生成。state が進んだ範囲はこの2日で必ず覆われる前提
YESTERDAY=$(date -v-1d +%Y-%m-%d)
TODAY=$(date +%Y-%m-%d)
mise exec -- bundle exec bin/activities-render --source bluesky --date $YESTERDAY
mise exec -- bundle exec bin/activities-render --source bluesky --date $TODAY
```

カーソルを進める責務は `activities-collect` に集約され、`/morning` は「取り込み」と「描画」を区別して呼ぶ。`/wrapup` でも同じ2ステップを回す（その日の追加投稿が反映される）。

### なぜ「前日 + 今日」だけを再描画するか

state が進んだ範囲は **最大でも `backfill_window_days` 日分**。通常運用（毎日 `/morning` が回る）なら state は1日以内しか進まないため、前日と今日の2日を再生成すれば十分。

長期間 `/morning` を回さず state が大きく遡って進んだ場合の運用は「サニタイズ」の項に書く。

### import CLI の位置づけ

`activities-bluesky-import --since --until` は **state を介さない単発取得用** に残す。具体的な用途:

- 大きく遡ってバックフィルしたいとき（`--reset-state` 併用）
- 特定日の取り込みをやり直したいとき
- カーソルが詰まった等の異常時の手動介入

通常の `/morning` / `/wrapup` フローでは使わない。

### 失敗時の挙動

`/morning` 全体を止めない方が良いので、`activities-collect --source bluesky` が失敗した場合は警告メッセージだけ出して次のステップに進む。`mise exec ... || echo "Warning: bluesky collect failed, skipping"` のように囲む。描画ステップも失敗を吸収する。

### サニタイズ運用

長期不在後など、state が大きく後ろにある状態で `activities-collect` を回すと、当日と前日以外の日付の `.cache/bluesky/*.jsonl` も更新される。その場合は手動で `activities-render --source bluesky --date YYYY-MM-DD` を該当日分だけ追加で回す。collect 側で「更新された日付一覧」を stdout に出すようにしておくと運用が楽（実装メモ参照）。

### Daily note の transclude

既に daily note は `![[activities/YYYY-MM-DD#カレンダー]]` で transclude しているので、Bluesky を表示したい場合は手動で `![[activities/YYYY-MM-DD#Bluesky]]` を追加するか、`/morning` の Step 7 の daily note テンプレートに最初から含めるかを選ぶ。

提案: テンプレートには含めず、`/wrapup` の段階で「今日 Bluesky に何か投稿しましたか」を見て transclude を足す判断にする。朝の段階ではほぼ空なので、デフォルトで貼ると無意味な空表が並ぶ。

## セキュリティ

- tempest が `accounts.json` に保存している refresh token / access JWT は activities 側で触らない
- ログ出力時に tempest の標準出力（投稿本文を含む）を再ログしない方針にする。エラー時の stderr のみ転送
- activities リポジトリ内に Bluesky の認証情報を保存しない（`.gitignore` への追加も不要）

## オペレーション

### 初回セットアップ

1. tempest に `ason.as` で `tempest login` 済みであり、`tempest accounts set-default ason.as` 済みであることを確認
2. `bundle exec exe/tempest feed me --format=json --limit 1` が手元で通ることを確認
3. `config.yml` に `bluesky` セクションを追加
4. `bin/activities-bluesky-import --since 2026-05-13` でバックフィル
5. `bin/activities-render --source bluesky --date 2026-05-20` でセクションが書き換わることを確認

### tempest 側を main で先行運用しているときの注意

`bundle exec` 経由なので、tempest の main 直近の変更で `feed me --format=json` の出力スキーマが壊れると collector も失敗する。スキーマ変更時は activities 側のテスト fixtures を更新する。互換破壊が頻繁に起きるようなら tempest の release タグを `config.yml` で固定できるよう拡張する（現時点では不要）。

### state リセット

`.state/bluesky.yml` を消すか `--reset-state` を渡せばバックフィルになる。バックフィル範囲は `backfill_window_days` に従う。

## テスト戦略

`Activities::BlueskyRunner` を実行時に DI できる構造にしておき、`Collectors::Bluesky` のテストではモックランナーで tempest 呼び出しを差し替える。

- `spec/activities/bluesky_runner_spec.rb`
  - `feed_me` がコマンドラインを正しく組み立てる（`--since`, `--until`, `--limit`）
  - tempest が exit 非0 のとき例外を上げる
- `spec/collectors/bluesky_spec.rb`
  - state 空のときの since が `now - backfill_window_days`
  - state 進行後の since が `last_indexed_at`
  - 同じ uri が2回返ってきても重複しない
  - `reply` キー非 null の record は kind=reply
  - JST 日付境界での日割り
- `spec/activities/renderers/bluesky_spec.rb`
  - 0件のとき `_イベントなし_`
  - reply 行頭に `↩ `
  - 80文字超の本文が `…` で打ち切られる
  - link facet → `[link](...)`、post パーマリンク末尾追加

`spec/fixtures/bluesky/feed_me.jsonl` に tempest の `--format=json` 出力サンプルを置く。

## デリバラブル

新規:

- `lib/activities/bluesky_runner.rb`
- `lib/collectors/bluesky.rb`
- `lib/activities/renderers/bluesky.rb`
- `bin/activities-bluesky-import`
- `spec/activities/bluesky_runner_spec.rb`
- `spec/collectors/bluesky_spec.rb`
- `spec/activities/renderers/bluesky_spec.rb`
- `spec/fixtures/bluesky/feed_me.jsonl`

変更:

- `bin/activities-collect`: `bluesky` collector を `collectors` Hash に追加
- `lib/activities/config.rb`: `bluesky` セクションのパース（`tempest_repo`, `handle`, `page_size`, `backfill_window_days`）
- `lib/activities/renderer.rb`: `SECTION_RENDERERS` に `bluesky` を登録
- `config.example.yml`: `bluesky` セクションの例を追加
- `config.yml`: 実稼働用に `bluesky.tempest_repo: ~/ghq/github.com/asonas/tempest`, `bluesky.handle: ason.as` を追加
- `~/.claude/skills/morning/SKILL.md`: Step 6a の calendar 直後に `activities-collect --source bluesky` と前日 + 今日の render を追加
- `~/.claude/skills/wrapup/SKILL.md`（存在すれば）: 同様の追記
- `README.md`: Bluesky セクションのセットアップ手順

## Phase 2 への前振り（tempest 側で必要なこと）

Phase 2 でリポストといいねを取り込むには、tempest CLI に下記いずれかの拡張が必要。activities 側は `BlueskyRunner` の interface を増やすだけで対応できるよう、Phase 1 のうちは過剰抽象化しないが、`feed_me` メソッド名のみ将来 `posts`, `reposts`, `likes` に分けやすい形にしておく。

提案する tempest 側の拡張（user 判断）:

- `tempest feed me --include-reposts` で `reasonRepost` を保ったまま出力するモード（raw か json 拡張）
  - feed.rb の `page_items = Array(response["feed"]).map { |entry| entry["post"] }` を `entry` ごと保持するルートを追加
  - `Tempest::PostView.from_feed_view` に reason 引数を足し、JSON 出力に `reason: { type: "repost", indexed_at: ... }` を含める
- `tempest likes me --format=json [--since --until --limit]`
  - `app.bsky.feed.getActorLikes` をラップする新 subcommand
  - 出力スキーマは `feed me` と統一する（PostView に `liked_at` を追加するか、ラッパオブジェクトで包む）

これらが入った後、activities 側は `BlueskyRunner#reposts_me` と `BlueskyRunner#likes_me` を追加し、collector で post / repost / like の3 bucket に振り分ける。レンダラは小見出しを `### 投稿` `### リポスト` `### いいね` に分けて出力する。

## Current Status

設計確定済み。実装着手前。

確定事項:

- データソースは tempest CLI 一本（独自 ATProto クライアントは持たない）
- Phase 1 は自分のオリジナル投稿（と reply）のみ。リポスト・いいねは将来 tempest 側に subcommand が増えてから対応する
- `/morning` および `/wrapup` はカーソル方式（`activities-collect --source bluesky` が state を進める）。前日固定では取らない
- 描画は `/morning` で「前日 + 今日」の2日を再生成する
- `activities-bluesky-import --since --until` は state を介さない手動再取り込み専用に残す
- 失敗時は警告のみで `/morning` 全体は止めない
- データモデル: `id = bluesky:post:<at-uri>`、`kind = post|reply`、`source = bluesky`、`.cache/bluesky/YYYY-MM-DD.jsonl` に created_at 日割りで保存
- レンダリング: 箇条書き、reply は行頭 `↩ `、本文80文字打ち切り、link facet と post パーマリンクを末尾に並べる
- セキュリティ: tempest の `accounts.json` には触らない、stderr のみ転送

未確定（実装時に決める or 運用しながら調整）:

1. tempest_repo パスを env 変数 `TEMPEST_REPO` でも上書きできるようにするか（config 固定でも実害は薄いので、必要になったら追加）
2. 80文字打ち切りの長さ（実運用で見て調整）
3. daily note テンプレートに `![[activities/YYYY-MM-DD#Bluesky]]` を最初から入れるか、`/wrapup` 時に判断するか
4. Phase 2 の tempest 側拡張インタフェース（`--include-reposts` / `likes me`）は実装時にユーザー判断
