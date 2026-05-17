# Phase 5: /morning skill 改訂 + Calendar セクション

ステータス: 計画中 (2026-05-17)
作成日: 2026-05-17
対象: `~/workspace/activities/` および `~/.claude/skills/morning/SKILL.md`
親設計: `docs/design.md` §5.3, §10

## ゴール

1. `activities/YYYY-MM-DD.md` に **calendar セクション** が出力できる
2. `/morning` skill から calendar を取得して `.cache/calendar/YYYY-MM-DD.jsonl` に書き出し、`bin/activities-render --source=calendar` で activities ファイルに反映
3. `/morning` の daily note (Obsidian `daily/YYYY-MM-DD.md`) は「## 今日の予定」を表として手書きする代わりに `![[activities/YYYY-MM-DD#カレンダー]]` で transclude
4. Things3 への calendar 個別タスク追加 (Step 6a) を撤去。前日未完了タスク追加 (Step 6b) は残す

## 設計選択

- **A 案** (採用): /morning が `.cache/calendar/YYYY-MM-DD.jsonl` を書き、Renderer は通常通り JSONL を読んで render する。他ソース (github, claude_code, browser) と完全に同じフロー。design.md §10 の "stdin JSON" 案 (B) は採用しない
- 理由:
  - 他ソースと同じ「JSONL → Renderer → Markdown」フローを維持できる
  - `bin/activities-render --source=calendar` だけで再生成可能
  - 将来「カレンダーも collector で自動収集」に切り替えたくなったら、JSONL を書く主体だけ差し替えれば済む

## Cross-cutting conventions (Phase 0+1+2 から継承)

- ~/workspace は親git。activities/ 配下に独自 .git は作らない
- コミットは必ず `git ai-commit`。`git commit -m` は禁止
- git 操作は `git -C ~/workspace ...` 形式
- `mise exec -- bundle exec rspec` を毎タスク末に流す。TZ=Asia/Tokyo で固定
- Markdown 全体書き換え後は `mdv` プレビュー

## Test List (Canon TDD)

### Task 1: CalendarSectionRenderer (behavioral)

JSONL から渡された Event 配列を Markdown table に変換する。

テスト:

- [ ] 0件 → `_予定なし_` を含むセクションを返す
- [ ] 通常イベント (時刻あり) → `| HH:MM-HH:MM | タイトル |` 行 (JST)
- [ ] 終了時刻なしのイベント → `| HH:MM | タイトル |`
- [ ] 終日イベント (`attrs["all_day"] == true`) → `| 終日 | タイトル |`
- [ ] 複数イベントは開始時刻昇順で並ぶ
- [ ] title が nil なら `(無題)` を表示

Event 形式:
```json
{"id":"calendar:event:<gcal-id>","source":"calendar","kind":"event","ts":"<start>","title":"朝会","url":"https://...","attrs":{"start":"...","end":"...","all_day":false}}
```

出力例:
```markdown
## カレンダー

| 時刻 | 予定 |
|------|------|
| 10:00-10:30 | 朝会 |
| 14:00-15:00 | 1on1 |
```

ファイル:
- `lib/activities/section_renderers/calendar.rb`
- `spec/activities/section_renderers/calendar_spec.rb`

### Task 2: Renderer に calendar を統合 (structural)

- [ ] `lib/activities/renderer.rb` の `SECTION_RENDERERS` に `"calendar" => SectionRenderers::Calendar` を追加
- [ ] `require "activities/section_renderers/calendar"` を追加
- [ ] 既存の spec が引き続き green
- [ ] `bin/activities-render --source=calendar` で `.cache/calendar/YYYY-MM-DD.jsonl` を読んで render できる (実 jsonl は手で用意して動作確認)

### Task 3: VaultWriter のセクション順序確認 (structural)

- [ ] `lib/activities/vault_writer.rb` の `SECTION_ORDER` に `"calendar"` が含まれていることを確認 (既に含まれているはず)
- [ ] もし含まれていなければ追加。順序は `calendar` を先頭に

### Task 4: /morning skill 改訂 (behavioral)

`~/.claude/skills/morning/SKILL.md` を以下のように変更。

**撤去**:
- Step 6a 全体 (カレンダー予定 → Things3個別タスク)

**追加**:
- Step 6c (新規) "Calendar Events を activities cache に書き出す":
  1. Step 2 で取得した GCal events を `Event` JSONL 1行 = 1イベントに整形
  2. `~/workspace/activities/.cache/calendar/YYYY-MM-DD.jsonl` に書き込む (上書き)
  3. `mise exec -- bundle exec bin/activities-render --source=calendar --date YYYY-MM-DD` を呼んで activities/YYYY-MM-DD.md に反映

**変更**:
- Step 7 の daily note format から「## 今日の予定」テーブルを削除し、`![[activities/YYYY-MM-DD#カレンダー]]` で transclude に置き換える

**残す**:
- Step 6b (前日未完了タスク → Things3) はそのまま

Calendar JSONL の生成は skill 内で完結。
書き込み形式:
```jsonl
{"id":"calendar:event:abc123","source":"calendar","kind":"event","ts":"2026-05-17T10:00:00+09:00","title":"朝会","url":"https://calendar.google.com/...","attrs":{"start":"2026-05-17T10:00:00+09:00","end":"2026-05-17T10:30:00+09:00","all_day":false}}
```

manual verification:
- [ ] /morning を実行して `.cache/calendar/2026-05-17.jsonl` が生成される
- [ ] `activities/2026-05-17.md` の `<!-- BEGIN: calendar --> ... <!-- END: calendar -->` セクションに table が反映される
- [ ] daily note `daily/2026-05-17.md` に `![[activities/2026-05-17#カレンダー]]` の transclude が書かれ、Obsidian で見ると table が embed されている

### Task 5: 動作確認・後片付け (manual verification)

- [ ] 全 RSpec green (期待 84 examples 程度)
- [ ] `/morning` 実行 → calendar セクションが activities ファイルに書き込まれる
- [ ] daily note の transclude が Obsidian で展開表示される
- [ ] `things-add.sh` の Calendar 呼び出しは止まっているが、前日未完了タスクの追加は動く

## ファイル構造 (新規・編集)

```
新規:
  lib/activities/section_renderers/calendar.rb
  spec/activities/section_renderers/calendar_spec.rb

編集:
  lib/activities/renderer.rb            # SECTION_RENDERERS に calendar 追加
  ~/.claude/skills/morning/SKILL.md     # Step 6a 撤去、Step 6c 追加、Step 7 変更
```

## 設計メモ

- **JSONL の冪等性**: /morning は毎日同じ日について複数回実行されうる (1日に1回だが、テストで実行する場合も)。なので `.cache/calendar/YYYY-MM-DD.jsonl` は append ではなく **上書き** にする。calendar は collector ではなく skill が書くため、append 方式だと前回実行の event が残ってしまう
- **Event の `id`**: Google Calendar event id をそのまま `calendar:event:<id>` として使う。同じ event は同じ id になるので Renderer 側の dedupe で吸収される (ただし上書きしている時点で dedupe 不要)
- **時刻**: GCal API の `start.dateTime` (RFC 3339) をそのまま `ts` と `attrs["start"]` に入れる。`end.dateTime` を `attrs["end"]` に。終日イベントは `start.date` のみ来るので `attrs["all_day"] = true`
- **title**: GCal の `summary` を入れる
- **declined events**: 既存 Step 6a と同様、自分が `declined` のイベントは JSONL に含めない (calendar セクションにも表示しない)
- **特殊ブロッカー**: 「子の送迎や会社移動の時間」「送迎で不在」も従来通り Things3 には入れないが、calendar セクションには **表示する** (活動ログとしては事実なので)

## リスクと回避

| リスク | 回避策 |
|---|---|
| /morning から `bin/activities-render` を呼ぶときの cwd / mise 環境 | skill 内で `cd ~/workspace/activities && mise exec -- bundle exec bin/activities-render ...` パターン (browser plist と同じ) |
| transclude `![[activities/2026-05-17#カレンダー]]` が動かない | Obsidian の transclude は heading 名 (`## カレンダー`) に依存。Section renderer の出力が `## カレンダー\n\n| 時刻 | 予定 |\n...` であることをテストで担保 |
| calendar の JSONL が壊れて render が失敗 | Renderer の `load_events` は壊れた行をスキップしないが、calendar は skill が毎回上書きするので壊れた状態が残らない |

## 進め方

1. Task 1 (CalendarSectionRenderer) を TDD で実装
2. Task 2-3 (Renderer/VaultWriter 統合) を structural として
3. Task 4 (SKILL.md 改訂) を編集
4. Task 5 (実機での動作確認)

各 Task 完了で `git ai-commit`。SKILL.md は activities リポジトリではなく `~/ghq/github.com/asonas/dotfiles/` 配下のはずなので、コミット先が異なる点に注意。
