# Phase 2: Browser History Collector

ステータス: 完了 (2026-05-15)
作成日: 2026-05-15
対象: `~/workspace/activities/`
親設計: `docs/design.md` §5.3, §11

## ゴール

Safari / Chrome / Firefox の履歴を毎時収集し、

1. 全件を `data/browser.db` (vault 外、SQLite) に蓄積する
2. 当日の top 20 を `activities/YYYY-MM-DD.md` の `<!-- BEGIN: browser --> ... <!-- END: browser -->` に出力する
3. `activities-browser-search <query>` で `data/browser.db` を FTS5 検索できる

## Cross-cutting conventions (Phase 0+1 から継承)

- ~/workspace は親git。activities/ 配下に独自 .git は作らない
- コミットは必ず `git ai-commit`。`git commit -m` は禁止
- git 操作は `git -C ~/workspace ...` 形式
- `bundle exec rspec` を毎タスク末に流す。TZ=Asia/Tokyo で固定
- Markdown 全体書き換え後は `mdv` プレビュー

## Test List (Canon TDD)

### Task 1: sqlite3 依存追加と起動確認 (structural)

- [x] `Gemfile` に `gem "sqlite3", "~> 2.1"` を追加
- [x] `bundle install` 成功
- [x] `require "sqlite3"` がspec_helper経由で読める

### Task 2: TimeNormalizer (behavioral)

ヘルパ。3 つのブラウザ独自エポックを Ruby の `Time` に変換する。

テスト:

- [x] `TimeNormalizer.cocoa(0)` → `2001-01-01 00:00:00 UTC`
- [x] `TimeNormalizer.cocoa(700_000_000)` → 2023年付近の妥当な値
- [x] `TimeNormalizer.webkit(0)` → `1601-01-01 00:00:00 UTC`
- [x] `TimeNormalizer.webkit(13_300_000_000_000_000)` → 2022年付近の妥当な値
- [x] `TimeNormalizer.prtime(0)` → `1970-01-01 00:00:00 UTC`
- [x] `TimeNormalizer.prtime(1_700_000_000_000_000)` → 2023年付近の妥当な値
- [x] nil/0 入力で `nil` を返す (visit_time が無いレコード対策)

ファイル:
- `lib/activities/time_normalizer.rb`
- `spec/activities/time_normalizer_spec.rb`

### Task 3: BrowserDB スキーマ管理 (behavioral)

`data/browser.db` の作成・マイグレーション・UPSERT・FTS5 同期。

テスト:

- [x] 存在しないパスに対し `BrowserDB.new(path).bootstrap!` で `visits` と `visits_fts` が作られる
- [x] 同じ `(browser, source_id)` の `upsert` を 2 回呼んでも 1 行のまま (UNIQUE が効く)
- [x] `upsert` 後に `visits_fts` 経由で URL/title が検索できる
- [x] `search(query, limit:)` がマッチ順に `Visit` value object の配列を返す
- [x] `search(query, since:)` で日付範囲を絞れる
- [x] FTS5 が無い SQLite だと bootstrap! が明示的なエラーを返す

ファイル:
- `lib/activities/browser_db.rb`
- `spec/activities/browser_db_spec.rb`

### Task 4: SafariReader (behavioral)

`~/Library/Safari/History.db` をスナップショットして差分を読む。

テスト (フィクスチャ DB を `spec/fixtures/safari_history.db` として SQL で生成):

- [x] `history_items` と `history_visits` を JOIN し `Visit` を返す
- [x] `since:` で渡した時刻より後だけ拾う
- [x] 元 DB を直接開かず `tmpdir/snapshot-safari.db` にコピーしてから読む (実ファイルは触らない)
- [x] `visit_time` が Cocoa epoch で正規化される
- [x] `History.db` が存在しないときは空配列

ファイル:
- `lib/activities/browser_readers/safari.rb`
- `spec/activities/browser_readers/safari_spec.rb`
- `spec/fixtures/safari_history.sql` (リポジトリ追跡、specの`before(:all)`でDBに展開)

### Task 5: ChromeReader (behavioral)

`~/Library/Application Support/Google/Chrome/Default/History` を読む。

テスト:

- [x] `urls` × `visits` JOIN → `Visit` 配列
- [x] WebKit epoch から `visited_at` 正規化
- [x] 複数プロファイル (`profiles: ["Default", "Profile 1"]`) を順に処理し `source_id` に profile 名 prefix
- [x] スナップショットコピー経由で読む
- [x] プロファイルディレクトリが無いプロファイルはスキップ (エラーにしない)

ファイル:
- `lib/activities/browser_readers/chrome.rb`
- `spec/activities/browser_readers/chrome_spec.rb`
- `spec/fixtures/chrome_history.sql`

### Task 6: FirefoxReader (behavioral)

`~/Library/Application Support/Firefox/Profiles/*.default*/places.sqlite` を読む。

テスト:

- [x] `moz_places` から `url`/`title`/`last_visit_date`/`visit_count` を取り出す
- [x] PRTime から `visited_at` 正規化
- [x] `*.default*` グロブで複数候補があれば mtime 新しい方を選ぶ
- [x] `browser.firefox.profile_path` が config にあればそれを最優先
- [x] ディレクトリが無いときは空配列

ファイル:
- `lib/activities/browser_readers/firefox.rb`
- `spec/activities/browser_readers/firefox_spec.rb`
- `spec/fixtures/firefox_places.sql`

### Task 7: BrowserCollector (behavioral)

3 readers をまとめ、`data/browser.db` UPSERT と `.cache/browser/YYYY-MM-DD.jsonl` 追記を行う。

テスト:

- [x] `source` が `"browser"`
- [x] readers から得た `Visit` を JST 日付で grouping し対応する JSONL に append
- [x] 各 Visit を `BrowserDB#upsert` でも保存
- [x] `.state/browser.yml` に `last_visit_time` をブラウザ別に保存し、次回はそれより後だけ拾う
- [x] 同じ visit を 2 回 run しても重複しない (event id ベース dedupe)
- [x] blocklist (`browser.blocklist`) にマッチした URL は JSONL に **書かない** (data/browser.db には残す)。テストで `example.com` を blocklist 指定して除外を検証
- [x] reader が例外を投げても他の reader の処理は止めない (例外を `.state` の `last_error` に記録)

ファイル:
- `lib/collectors/browser.rb`
- `spec/collectors/browser_spec.rb`

### Task 8: BrowserSectionRenderer (behavioral)

当日 JSONL から top 20 を Markdown 化。

テスト:

- [x] イベントが 0 件なら `_履歴なし_`
- [x] `visit_count` 降順で先頭 20 件を `1. [{title}]({url}) — {count}回` 形式で出力
- [x] 同 URL は集計してから top 20 に並べる (Safari と Chrome の同 URL を統合)
- [x] フッタに `(全件: data/browser.db, 検索: \`bin/activities-browser-search\`)` を追加
- [x] title が nil なら URL の host を fallback タイトルにする

ファイル:
- `lib/activities/section_renderers/browser.rb`
- `spec/activities/section_renderers/browser_spec.rb`
- `lib/activities/renderer.rb` の `SECTION_RENDERERS` に `"browser" => ...` を追加

### Task 9: activities-browser-search CLI (behavioral)

テスト:

- [x] `bin/activities-browser-search ruby` で `BrowserDB#search` を呼び結果を整形出力
- [x] `--limit 5` で件数指定
- [x] `--since 2026-05-01` で日付絞り
- [x] DB 不在時はわかりやすいエラーメッセージで終了 (`stderr` + non-zero exit)
- [x] 出力は 1 行 1 件、`YYYY-MM-DD HH:MM  TITLE  URL` 形式

ファイル:
- `bin/activities-browser-search`
- `spec/bin/activities_browser_search_spec.rb` (Open3 経由)

### Task 10: activities-collect / render 統合 (structural)

- [x] `bin/activities-collect` の collector 一覧に browser を追加 (lambda で遅延初期化、`BrowserDB` も config 経由で生成)
- [x] `bin/activities-render` の `--source=browser` で browser セクションだけ再生成できる
- [x] `config.example.yml` に browser 設定の雛形を書く (`browser.firefox.profile_path`, `browser.chrome.profiles`, `browser.blocklist`, `data_dir`)

### Task 11: launchd plist (structural)

- [x] `launchd/asonas.activities.browser.plist` を追加 (StartInterval 3600)
- [x] `launchd/README.md` に install/uninstall 手順追記

### Task 12: 最終検証 (behavioral verification, 手動)

- [x] 全 spec green
- [x] 実環境で `bin/activities-collect --source=browser` 実行 → `data/browser.db` と `activities/2026-05-15.md` に section 反映
- [x] `bin/activities-browser-search rails` で結果が返る
- [x] `launchctl load` 後、1 時間以内に自動実行されてログが出る

## ファイル構造 (新規)

```
lib/activities/time_normalizer.rb
lib/activities/browser_db.rb
lib/activities/browser_readers/
  safari.rb
  chrome.rb
  firefox.rb
lib/activities/section_renderers/browser.rb
lib/collectors/browser.rb
bin/activities-browser-search
launchd/asonas.activities.browser.plist
spec/activities/time_normalizer_spec.rb
spec/activities/browser_db_spec.rb
spec/activities/browser_readers/safari_spec.rb
spec/activities/browser_readers/chrome_spec.rb
spec/activities/browser_readers/firefox_spec.rb
spec/activities/section_renderers/browser_spec.rb
spec/collectors/browser_spec.rb
spec/bin/activities_browser_search_spec.rb
spec/fixtures/safari_history.sql
spec/fixtures/chrome_history.sql
spec/fixtures/firefox_places.sql
data/  (gitignored; 自動生成)
```

## 設計メモ

- **テスト戦略**: 実ブラウザ DB は触らない。`spec/fixtures/*.sql` に各ブラウザ固有スキーマ + サンプルデータを書き、テスト内で `SQLite3::Database` に流し込んでフィクスチャ DB を作る (`before(:all)`)。実環境動作確認は Task 12 の手動検証で行う
- **値オブジェクト**: `Visit = Data.define(:browser, :url, :title, :visited_at, :visit_count, :source_id)`。Event との対応: `Event#id = "browser:#{browser}:#{source_id}"`, `Event#kind = "visit"`, `Event#attrs = {visit_count:, title:, host:}`
- **JSONL と data/browser.db の関係**: JSONL = renderer 用 (top 20 抽出元)。`data/browser.db` = 全件検索用。両方に書くが、`BrowserCollector#run` 内で同じ Visit を 1 度の取得から流す
- **冪等性**: `data/browser.db` は UNIQUE(browser, source_id) で UPSERT。JSONL は Event#id でレンダラ側 dedup (既存 Renderer の dedup ロジックを使う)
- **blocklist**: `data/browser.db` には残す (将来 unblock したくなった時のため)。JSONL/Markdown だけ除外
- **暗黙の決定**: top 20 の集計単位は「URL」(同じ URL の複数 visit は count 合算)、Safari と Chrome で同 URL が出たら合算して 1 件として top 20 に並ぶ
- **HISTORY DB のロック対策**: 必ず `FileUtils.cp(src, tmpdir/"snapshot.db")` → そのコピーを SQLite で開く。読み取り専用モード (`readonly: true`) も併用

## リスクと回避

| リスク | 回避策 |
|---|---|
| Chrome の History が WAL モードでコピー後に整合性が崩れる | コピー後に PRAGMA で `wal_checkpoint` 不要。差分が次回拾えれば十分なので少しの取りこぼしは許容 |
| Firefox places.sqlite に lock | 同上、cp で回避 |
| `sqlite3` gem が macOS デフォルトの SQLite で FTS5 を持っていない | gem の同梱 SQLite は FTS5 有効。Task 3 のテストで明示的に検証 |
| 大量履歴で `data/browser.db` が肥大化 | 当面放置。Phase 2 では archive/圧縮を入れない |

## 進め方

Phase 0+1 と同様、各 Task は subagent に振る (implementer → spec reviewer → code quality reviewer) 想定。完了したらこのプランの該当チェックボックスを更新し、`git ai-commit` で behavioral/structural を分けてコミット。
