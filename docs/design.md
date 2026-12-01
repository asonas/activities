# activities 設計書

- 日付: 2026-05-15
- ステータス: Draft (User Review待ち)
- 関連: `~/.claude/skills/morning/SKILL.md` (Phase 5で改訂)

## 1. 目的

日々の活動ログ (GitHub・Calendar・ブラウザ履歴・macOSマイク/カメラ・Claude Codeセッション・Apple Watch) を1日1ファイルのMarkdownとしてObsidian Vaultに蓄積する。/morningでのカレンダー→Things3個別タスク登録をやめ、活動ログとタスク管理を分離する。

Gmailは「自分宛のメールは大したものが届かない」という運用実態に基づきスコープから外す。必要が出てきたら後追いで Phase を切る。

ねらい:

- 「昨日何をやったか」「いつ集中してたか」「いつミーティングだったか」を後から振り返れるようにする
- Obsidian Graph ViewやBasesから可視化できる構造にする
- Claude Code側 (cm-search) と並ぶ第二の記憶層として、コードを書いていない時間も記録する

## 2. スコープ

### In scope

- 上記6ソースの自動収集と Markdown 出力
- 当日ファイルの冪等な再生成 (collectorが何度走っても重複しない)
- /morning スキルの活動ログ参照への切り替え (Phase 5)

### Out of scope

- 可視化Web UI (将来検討)
- 他デバイス (iPhone単体・iPad) のログ
- リアルタイム通知・アラート
- 統計ダッシュボード

## 3. アーキテクチャ概要

コード (`~/workspace/activities/`) とデータ (`/Users/asonas/Documents/asonas/activities/`) を物理的に分離する。

```
~/workspace/activities/                  # Code (Ruby + launchd)
├─ Gemfile / Gemfile.lock
├─ .mise.toml
├─ config.yml
├─ lib/
│  ├─ activities/
│  │  ├─ vault_writer.rb
│  │  ├─ frontmatter.rb
│  │  ├─ sync_state.rb
│  │  └─ event.rb
│  └─ collectors/
│     ├─ base.rb
│     ├─ github.rb
│     ├─ browser.rb
│     ├─ mac_av.rb
│     ├─ claude_code.rb
│     └─ healthkit.rb            # Phase 4
│     # calendar は collector を持たず /morning から render するのみ
├─ bin/
│  ├─ activities-collect
│  ├─ activities-render
│  ├─ activities-backfill
│  └─ activities-browser-search   # ブラウザ履歴DBに対するクエリ
├─ launchd/
│  ├─ asonas.activities.github.plist
│  ├─ asonas.activities.browser.plist
│  ├─ asonas.activities.claude.plist
│  └─ asonas.activities.mac-av.plist
├─ data/
│  └─ browser.db                  # 全件ブラウザ履歴 (SQLite)
├─ .state/                        # gitignore対象、各collectorのカーソル
│  └─ {source}.yml
├─ .cache/                        # gitignore対象、生データJSONL
│  └─ {source}/YYYY-MM-DD.jsonl
└─ docs/
   └─ design.md                   # 本書

/Users/asonas/Documents/asonas/activities/   # Data
└─ YYYY-MM-DD.md
```

### 役割分担

| 層 | 役割 | 場所 |
|---|---|---|
| Collector | 各ソースから差分取得 → `.cache/{source}/YYYY-MM-DD.jsonl` に追記 | `lib/collectors/` |
| State | collectorごとの最終取得カーソル | `.state/{source}.yml` |
| Cache | 取得した生データ (raw payload) | `.cache/{source}/YYYY-MM-DD.jsonl` |
| Renderer | cacheから当日のMarkdownを生成、`<!-- BEGIN: X -->` 〜 `<!-- END: X -->` の間のみを書き換える | `lib/activities/vault_writer.rb` |
| Browser DB | ブラウザ履歴のフル保存と検索 | `data/browser.db` (vault外) |

**Single source of truth は `.cache` のJSONL**。Markdownは投影であり、いつでも再生成できる。`.cache` を消したら過去日は再構築できないが、機微情報を含むため git には含めない (gitignore)。バックアップは外部の暗号化済みストレージで別途行う想定 (本書のスコープ外)。

### データフロー

```
[GitHub API]                ─┐
[Safari/Chrome/Firefox DB]  ─├─> Collector ─> .cache/{source}/YYYY-MM-DD.jsonl ─> Renderer ─> vault/activities/YYYY-MM-DD.md
[log stream (mic/cam)]      ─┤                                                       │
[~/.claude/projects/]       ─┘                                                       ├─> data/browser.db (ブラウザのみ全件)
                                                                                     │
[GCal MCP (via /morning)] ───────────────────────────────────────> Renderer ─────────┤
                                                                                     │
                                                                                     └─> daily note が embed
```

## 4. Markdown仕様

### ファイル名

`activities/YYYY-MM-DD.md` (1日1ファイル)。曜日は frontmatter に持つ。

### Frontmatter

```yaml
---
type: activity
date: 2026-05-15
day: thu
sources_updated:
  github: 2026-05-15T17:45:00+09:00
  calendar: 2026-05-15T08:30:00+09:00
  claude_code: 2026-05-15T17:45:00+09:00
  browser: 2026-05-15T17:00:00+09:00
  mac_av: 2026-05-15T18:00:00+09:00
tags: [activity]
---
```

`sources_updated` はソースごとの最終 render 時刻。collector が途中でこけたソースが分かる。

### セクション

各ソースは `<!-- BEGIN: X -->` 〜 `<!-- END: X -->` で囲む。collectorはマーカー間のみを置換し、外側のユーザー手書き追記には触れない。

Vaultは Obsidian Sync で複数のマシンに共有される。そのマシンでしか見えない `claude_code` と `browser` は、マシンごとの `<!-- BEGIN: X@<マシン名> -->` に書き、見出しにもマシン名を付ける。マシン名はホスト名から作り、`VAULT_HOST` で上書きできる（yarukoto・save-conversation と共通）。マシン名の無い古いセクションは、そのマシンが最初に書く時に置き換える。アカウント単位の `github`、`calendar`、`bluesky`、`scrapbox` は1つのセクションのまま。

セクション順序:

1. `calendar` — その日の予定一覧 (テーブル)
2. `github` — PR/Issue/Review/コミットの時系列
3. `claude_code` — Claude Codeセッションの時系列
4. `browser` — 当日のtop 20訪問 + 検索用DBへのリンク
5. `mac_av` — マイク/カメラON/OFF区間 + 使用app名
6. `healthkit` (Phase 4) — 歩数・心拍・睡眠

### サンプル

```markdown
---
type: activity
date: 2026-05-15
day: thu
sources_updated:
  github: 2026-05-15T17:45:00+09:00
  calendar: 2026-05-15T08:30:00+09:00
tags: [activity]
---

[[daily/2026-05-15]] | [[activities/2026-05-14|前日]] | [[activities/2026-05-16|翌日]]

<!-- BEGIN: calendar -->
## カレンダー

| 時刻 | 予定 |
|------|------|
| 10:00-10:30 | 朝会 |
| 14:00-15:00 | 1on1 |
<!-- END: calendar -->

<!-- BEGIN: github -->
## GitHub

- 10:15 [[asonas/dotfiles]] PR #42 opened: "Add activities collector"
- 14:30 [[ivry-inc/foo]] PR #341 reviewed (approved)
- 16:02 [[asonas/dotfiles]] pushed 3 commits to `feature/activities`
<!-- END: github -->

<!-- BEGIN: claude_code -->
## Claude Code

- 09:00-10:30 [[ivry-monorepo-design]] (約1.5h, 45 turns)
- 13:00-14:00 [[personal-feed]] (約1h, 12 turns)
<!-- END: claude_code -->

<!-- BEGIN: browser -->
## ブラウザ履歴 (top 20)

全件はSQLite (`~/workspace/activities/data/browser.db`) に保存。`activities-browser-search <query>` で検索可能。

- 09:15 [GitHub PR一覧](https://...)
- 10:32 [Claude Docs](https://...)
<!-- END: browser -->

<!-- BEGIN: mac_av -->
## マイク・カメラ

| 区間 | マイク | カメラ | 主なapp |
|------|--------|--------|---------|
| 10:00-10:32 | ON | ON | zoom.us |
| 14:01-14:58 | ON | OFF | Google Meet (Chrome) |

合計: マイクON 1h30m / カメラON 32m
<!-- END: mac_av -->
```

### Wikilinkポリシー

- リポジトリ名は `[[org/repo]]` でリンク (Graph Viewでハブ化)
- プロジェクト名 (workspace直下のディレクトリ名) も `[[name]]` でリンク
- カレンダー予定の参加者名は `[[人名]]` でリンク (既存ノートがある場合)
- 一般名詞・URLそのものはリンクにしない

## 5. ソースごとの実装方針

### 5.1 GitHub

| 項目 | 内容 |
|---|---|
| 認証 | `gh auth token` の出力を環境変数 `GITHUB_TOKEN` に注入 |
| gem | `octokit` (REST) |
| API | `/users/asonas/events` (PublicEventsで概ね必要なものは取れる) + 必要なら PRs/Issues 個別取得 |
| 取得 | 自分のイベント (PR opened/closed/reviewed、Issue opened/commented、Pushイベント) |
| 差分 | `.state/github.yml` に `last_event_id` を保存。それより新しいIDのみ追加 |
| 頻度 | launchd で15分ごと |
| 制限 | プライベートリポジトリのイベントは GitHub Enterprise 含めて自分が見える範囲だけ |

### 5.2 Google Calendar

カレンダーは独立した collector を持たず、**/morning スキル実行時に Google Calendar MCP で取得して `activities/YYYY-MM-DD.md` に書き込む**方式とする。

| 項目 | 内容 |
|---|---|
| 取得元 | `mcp__google-calendar__list-events` (Claude Code内) |
| 書き込み主体 | /morning skill (Phase 5で対応) |
| 出力先 | `<!-- BEGIN: calendar -->` セクション |
| 頻度 | 朝1回 (/morningが実行されたタイミング) |
| Ruby collector | 不要 (launchd plist も不要) |
| 既存連携の撤去 | /morning の Step 6a (Things3への個別タスク追加) を撤去 (Phase 5) |

**理由:** Calendar MCPはClaude Code内からしか叩けず、Ruby collectorで取得するとOAuth設定が二重化する。/morning は元々毎朝1回回るため、そのタイミングで取得・書き込みするのが最短経路。

**制約:** 当日中に予定が追加・変更されても自動反映されない。手動で `/morning` を再実行するか、`activities/YYYY-MM-DD.md` の calendar セクションを手書きで直す。リアルタイム同期は本書のスコープ外。

### 5.3 ブラウザ履歴

| 項目 | 内容 |
|---|---|
| 対象 | Safari, Chrome, Firefox の3ブラウザ |
| gem | `sqlite3` |
| 手順 | 各ブラウザのHistory DBを `.cache/browser/snapshot-{browser}.db` に `cp` (ロック回避) → SELECTで差分抽出 → `data/browser.db` にUPSERT |
| 保存先 | 全件は `data/browser.db` (vault外、SQLite)。Markdownにはtop 20のみ |
| top 20選定 | 訪問回数 × 滞在推定 で重みづけ。ローカル/社内/認証画面除外 |
| 差分 | `.state/browser.yml` に各ブラウザの `last_visit_time` を保存 |
| 頻度 | 1時間ごと |
| 検索 | `activities-browser-search <query>` で `data/browser.db` をFTS5検索 |

#### 各ブラウザのソースDB

| ブラウザ | ファイル | 主テーブル | 時刻形式 |
|---|---|---|---|
| Safari | `~/Library/Safari/History.db` | `history_items` (URL) + `history_visits` (時刻) を JOIN | Cocoa epoch (秒、2001-01-01基準) |
| Chrome | `~/Library/Application Support/Google/Chrome/Default/History` | `urls` + `visits` を JOIN | WebKit epoch (マイクロ秒、1601-01-01基準) |
| Firefox | `~/Library/Application Support/Firefox/Profiles/*.default*/places.sqlite` | `moz_places` (`url`, `title`, `last_visit_date`, `visit_count`) | PRTime (マイクロ秒、Unix epoch) |

`time_normalizer` ヘルパで各形式を `Time` オブジェクトに正規化してから `data/browser.db` に格納。

Firefoxのプロファイルディレクトリは `*.default*` でグロブして見つかった最新のものを使う。複数プロファイル運用時は `config.yml` の `browser.firefox.profile_path` で明示できるようにする。

#### Chromeのプロファイル考慮

Default以外のプロファイル (`Profile 1`, `Profile 2` 等) も使っている場合は `config.yml` の `browser.chrome.profiles` でリスト指定。デフォルトは `["Default"]`。

`data/browser.db` のスキーマ:

```sql
CREATE TABLE visits (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  browser      TEXT NOT NULL,        -- 'safari' | 'chrome' | 'arc'
  url          TEXT NOT NULL,
  title        TEXT,
  visited_at   TEXT NOT NULL,        -- ISO8601
  visit_count  INTEGER,
  source_id    TEXT,                 -- ブラウザDB側のID (重複検出用)
  UNIQUE(browser, source_id)
);
CREATE INDEX idx_visits_visited_at ON visits(visited_at);
CREATE VIRTUAL TABLE visits_fts USING fts5(url, title, content='visits', content_rowid='id');
```

### 5.4 macOSマイク・カメラ

| 項目 | 内容 |
|---|---|
| 取得方法 | `log stream --style ndjson --predicate '...'` を `Open3.popen3` でtail |
| predicate | `subsystem == "com.apple.coremedia.audiocapture"` / `subsystem == "com.apple.cmio"` 等 (動作確認のうえ確定) |
| 抽出 | プロセスが capture を開始/停止するイベント → `(start_at, end_at, app_name, kind=mic|camera)` |
| 出力 | `.cache/mac_av/YYYY-MM-DD.jsonl` に区間を append |
| 頻度 | 常駐 (launchd KeepAlive=true) |
| プライバシー | 区間 + プロセス名のみ。録音内容には一切触れない (そもそもアクセス権なし) |

予測リスク: 上記 predicate は macOS バージョンで仕様が動く。代替として `lsof` を1分ごとに走らせて `/dev/audio*` `/dev/video*` をopenしているプロセスを検出する案もある。Phase 3着手時に両者をPoCして決定する。

### 5.5 Claude Code セッション

| 項目 | 内容 |
|---|---|
| 取得元 | `~/.claude/projects/*/conversations/*.jsonl` |
| 抽出 | 各セッションの開始時刻・最終ターン時刻・ターン数・プロジェクト名 |
| 既存連携 | cm-search の `search.db` は本プロジェクトでは使わず、ファイルを直接スキャン (依存を減らすため) |
| 差分 | `.state/claude_code.yml` に `last_seen_mtime` を保存 |
| 頻度 | 30分ごと |

### 5.6 HealthKit (Phase 4)

| 項目 | 内容 |
|---|---|
| 取得 | iOS Shortcuts: 毎晩 23:50 に当日の歩数・心拍・睡眠・運動を JSON 化してiCloud Drive に書き出し |
| Mac側 | `~/Library/Mobile Documents/iCloud~.../activities/health/YYYY-MM-DD.json` を取り込む |
| 頻度 | 日次 (深夜) |
| 範囲 | サマリーのみ (詳細波形は対象外) |

## 6. CLI

```
activities-collect [--source=NAME] [--date=YYYY-MM-DD]
  全collectorを順に実行。--source指定で特定collectorのみ。

activities-render [--date=YYYY-MM-DD] [--source=NAME]
  .cache から Markdown を再生成。日付未指定なら当日。
  --source指定でそのセクションだけ再生成。

activities-backfill --from=YYYY-MM-DD [--to=YYYY-MM-DD]
  指定期間の.cacheを読み直してMarkdownを再構築。
  collectorによる新規取得はしない (raw を持っていない過去日はそのまま)。

activities-browser-search <query> [--limit=20] [--since=YYYY-MM-DD]
  data/browser.db をFTS5検索。
```

すべて `bundle exec` 前提。`mise` で Ruby バージョン固定。

## 7. State / Cache の形式

### .state/{source}.yml

```yaml
# 例: .state/github.yml
last_event_id: "12345678901"
last_run_at: 2026-05-15T17:45:00+09:00
last_success_at: 2026-05-15T17:45:00+09:00
last_error: null
```

### .cache/{source}/YYYY-MM-DD.jsonl

```jsonl
{"id":"github:event:12345","ts":"2026-05-15T10:15:00+09:00","kind":"pr.opened","repo":"asonas/dotfiles","number":42,"title":"...","url":"...","raw":{...}}
{"id":"github:event:12346","ts":"2026-05-15T14:30:00+09:00","kind":"pr.reviewed","repo":"ivry-inc/foo","number":341,"state":"approved","url":"...","raw":{...}}
```

冪等性は `id` フィールドで担保。Renderer は `id` で dedupe してから時系列ソートして出力。

## 8. Renderer の挙動

1. 対象日の `.cache/*/YYYY-MM-DD.jsonl` を全部読む
2. 既存の `vault/activities/YYYY-MM-DD.md` を読む (なければ scaffold する)
3. ソースごとに `<!-- BEGIN: X -->` 〜 `<!-- END: X -->` の中身を再生成
4. マーカーが見つからないソースは ファイル末尾に追加 (順序は §4「セクション順序」)
5. frontmatter の `sources_updated.X` を現在時刻で更新
6. 書き戻し

ユーザーがマーカー外に手書きで書いた内容は保持される。

## 9. スケジューリング (launchd)

各collectorに `~/Library/LaunchAgents/asonas.activities.{source}.plist` を配置:

| ファイル | 種類 | 頻度 |
|---|---|---|
| github.plist | StartInterval | 15分 |
| browser.plist | StartInterval | 60分 |
| claude.plist | StartInterval | 30分 |
| mac-av.plist | KeepAlive | 常駐 |
| healthkit.plist | StartCalendarInterval | 毎日00:30 (Phase 4) |

Calendarは launchd ではなく /morning skill 内で取得する (§5.3 参照)。

ログは `~/workspace/activities/.state/launchd-{source}.log`。エラー時の通知 (`terminal-notifier`) は Phase 2 で追加。

## 10. /morning の改訂 (Phase 5)

`~/.claude/skills/morning/SKILL.md` の変更:

**撤去:**

- Step 6a「カレンダー予定 → Things3個別タスク (タグ: Calendar)」全体
- これに伴い `~/.claude/scripts/things-add.sh` のCalendar呼び出しを停止 (スクリプト自体は前日タスク追加で継続使用)

**追加 (新Step):**

- 「カレンダー → activities書き込み」ステップを追加する。`mcp__google-calendar__list-events` の結果を整形して `activities/YYYY-MM-DD.md` の `<!-- BEGIN: calendar --> ... <!-- END: calendar -->` セクションに書く。ファイルが未作成なら frontmatter ごと scaffold する。Renderer (vault_writer) は Ruby 側にあるので、/morning からは `bin/activities-render --source=calendar --input=- < calendar.json` のようにJSON渡しで呼ぶ
- activities ファイル更新後、`![[activities/YYYY-MM-DD#カレンダー]]` を daily note の「## 今日の予定」セクションに transclude する

**変更:**

- Step 2「Today's Calendar Events取得」: MCPで取得する点は変わらないが、取得結果の使い道が増える (Things3への追加は撤去、activitiesへの書き込みが追加)
- Step 7「Daily note作成」: 「## 今日の予定」テーブルを手書き生成する代わりに `![[activities/YYYY-MM-DD#カレンダー]]` で transclude

**残す:**

- Step 6b (前日未完了タスク → Things3): タスク管理はThings3、活動ログはactivities、と役割分担

## 11. 段階リリース

| Phase | 内容 | 完了基準 |
|---|---|---|
| **0** | プロジェクト骨格 (Gemfile, .mise.toml, lib/activities/, bin/, README) | `bundle install` が通る |
| **1** | vault_writer, sync_state, Claude Code collector, GitHub collector, activities-render, activities-collect | 当日Markdownに2ソース分のセクションが書ける |
| **2** | Browser history collector (data/browser.db含む、Safari/Chrome/Firefox)、activities-browser-search | ブラウザ履歴のSQLite保存と全文検索が動く |
| **3** | mac_av collector (launchd常駐) | マイク/カメラON/OFF区間とapp名が記録される |
| **4** | HealthKit (Shortcutsセットアップ込み) | 睡眠・歩数・心拍が記録される |
| **5** | /morning skill 改訂、Things3カレンダー連携撤去 | 朝の作業フロー切り替え |

各Phaseは独立に動作確認・コミット可能。

## 12. プライバシー方針

- **ブラウザ履歴** — 全件 SQLite に保存するが Markdown に出すのは top 20。`config.yml` の blocklist で社内ドメイン・localhost・パスワードマネージャ・銀行ドメインを除外
- **マイク・カメラ** — 区間 + 使用app名のみ。録音/録画内容にはアクセスしない
- **vault は単一ユーザーのローカル**。クラウド同期 (Obsidian Sync等) は本人判断で
- **`data/browser.db`** は vault 外。Obsidian の検索インデックスに乗らない

## 13. 想定リスクと回避策

| リスク | 影響 | 回避策 |
|---|---|---|
| Safari/Chrome History.db のロック | collectorがエラー | `cp` してから読む。書き込みはしない |
| `log stream` の predicate がmacOSバージョンで動かない | mac_av動かず | Phase 3で `lsof` 案と比較してPoC |
| Google OAuth トークン失効 | calendar取得停止 | 既存 `/morning` の経路で再認証 |
| collectorの並行実行で `.cache` 競合 | データロス | `.state/{source}.lock` でadvisory lock、もしくは `flock` |
| `.cache` 肥大化 | ディスク圧迫 | 月次で旧月の `.cache` を zstd 圧縮 (Phase 1 では未対応、Phase 2以降に追加) |
| 過去日のMarkdownをユーザーが手で編集後にrenderで上書き | 手書き内容消失 | マーカー外は触らない設計。マーカー内に手書きすると消える点はREADMEで明示 |

## 14. 確認事項 / Open Questions

なし (本書執筆時点で主要な判断は確定)。

実装着手前に解像度を上げるべき項目:

- `log stream` の正確な predicate (Phase 3 着手時にPoC)
- Linear Issue 連携を activities に含めるか (現状 /morning では取得しているが、本書ではスコープ外)

## 15. 関連ドキュメント

- `~/.claude/skills/morning/SKILL.md` — 改訂対象 (Phase 5)
- `~/.claude/CLAUDE.md` の Obsidian セクション — vault運用ルール
- `~/ghq/github.com/asonas/dotfiles/.claude/rules/obsidian-vault.md` — vault 構造ルール
