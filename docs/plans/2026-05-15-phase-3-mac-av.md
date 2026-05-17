# Phase 3: macOS マイク・カメラ使用区間トラッキング

ステータス: 計画中 (2026-05-15)
作成日: 2026-05-15
対象: `~/workspace/activities/`
親設計: `docs/design.md` §5.4, §11

## ゴール

macOS のマイク・カメラ使用 (start/stop) を区間 (start_at, end_at, app, kind) として記録し、

1. 全件を `data/mac_av.jsonl` または `data/mac_av.db` に蓄積する
2. 当日の使用合計時間 + アプリ別 breakdown を `activities/YYYY-MM-DD.md` の `<!-- BEGIN: mac_av --> ... <!-- END: mac_av -->` に出力する
3. プライバシー: 区間とアプリ名のみ。録音/映像内容には一切触れない (そもそもアクセス権なし)

## Phase 2 までと違う設計上のポイント

`log stream --predicate` で安定したシグネチャが取れない (24h さかのぼっても `com.apple.coremedia.audiocapture` は 0件) ことを PoC で確認済み。
そこで **小さい Swift 製の常駐 CLI** が CoreAudio / CoreMediaIO の Property Listener を listen して JSONL を吐き、Ruby Collector はそれを正規化する 2段構成にする。

```
┌──────────────────────────┐         ┌────────────────────────────────┐
│ activities-mac-av-daemon │  JSONL  │ Collectors::MacAV (Ruby)       │
│  (Swift, launchd常駐)    │ ──────> │  - .raw/mac_av.jsonl を読む    │
│  CoreAudio/CMIO listener │         │  - 区間化して                  │
│                          │         │  - .cache/mac_av/YYYY.jsonl    │
└──────────────────────────┘         └────────────────────────────────┘
```

- Swift 側は **start/stop イベント** を 1行ずつ append。区間化は Ruby 側で行う (Swift をシンプルに保つ)
- Swift CLI は Apple 公式 API のみ使用 (private API 禁止)
- Swift CLI のテストは XCTest を別ディレクトリで管理。Ruby 側は RSpec
- Swift CLI が落ちても Ruby Collector は最後に書かれた JSONL から続きを読む (冪等)

## Cross-cutting conventions (Phase 0+1+2 から継承)

- ~/workspace は親git。activities/ 配下に独自 .git は作らない
- コミットは必ず `git ai-commit`。`git commit -m` は禁止
- git 操作は `git -C ~/workspace ...` 形式
- `mise exec -- bundle exec rspec` を毎タスク末に流す。TZ=Asia/Tokyo で固定
- Markdown 全体書き換え後は `mdv` プレビュー
- `log` コマンドは zsh の builtin と衝突するので `command log ...` で呼ぶ

## Test List (Canon TDD)

### Task 1: Swift PoC でマイク/カメラ検知方法を確定 (research/spike)

事前調査。テストではなく **動作確認**。

候補API:
1. CoreAudio: `kAudioObjectPropertyListenerProc` で `kAudioHardwareServiceDeviceProperty_VirtualMainVolume` / `kAudioDevicePropertyDeviceIsRunningSomewhere` を listen
2. CoreMediaIO: `CMIOObjectAddPropertyListener` で `kCMIODevicePropertyDeviceIsRunningSomewhere` (camera) を listen
3. `AVCaptureDevice.isInUseByAnotherApplication` (deprecated だが iOS/macOS で現役)
4. `kAudioHardwarePropertyProcesses` で audio session を持つプロセス一覧を polling

- [ ] `mac-av-daemon/poc/audio_listener.swift` で audio device の running 状態が拾えるか確認
- [ ] `mac-av-daemon/poc/camera_listener.swift` で camera device の running 状態が拾えるか確認
- [ ] **app 名** (どのプロセスがマイク/カメラを使っているか) が取得できるか確認
  - 取得できない場合は `kAudioObjectPropertyListenerProc` の代替として `kAudioHardwarePropertyProcessIsRunning` + 自プロセスとの差分で推測する案
- [ ] 実際にマイク使用 (例: QuickTime Player の新規オーディオ収録開始) で event が発火することを確認
- [ ] 実際にカメラ使用 (Photo Booth / FaceTime) で event が発火することを確認
- [ ] **コード署名/権限**: Swift CLI バイナリに special entitlement が必要か確認 (TCC への登録)。NSMicrophoneUsageDescription / NSCameraUsageDescription を Info.plist に持たないと拒否される可能性

PoC の成果物: `docs/plans/2026-05-15-phase-3-poc-notes.md` に「どの API でどう拾うか」を書く。
これが Task 2 以降の仕様になる。

### Task 2: Swift CLI スキルトン (structural)

- [ ] `mac-av-daemon/` ディレクトリ作成
- [ ] `Package.swift` (Swift Package Manager で `activities-mac-av-daemon` 実行可能ターゲット)
- [ ] `Sources/MacAVDaemon/main.swift`: stdin で `--output-jsonl=PATH` を受けて、PATH に1行ずつ JSON を append するだけのスケルトン
- [ ] `swift build -c release` でビルドし、`.build/release/activities-mac-av-daemon` バイナリが生成される
- [ ] バイナリを実行して `^C` で正常終了
- [ ] `mac-av-daemon/README.md` でビルド・実行手順を書く

JSON フォーマット (1行 = 1 event):
```json
{"ts":"2026-05-15T15:30:00+09:00","kind":"mic","action":"start","app":"com.apple.Safari","pid":1234,"device":"MacBook Pro Microphone"}
{"ts":"2026-05-15T15:35:12+09:00","kind":"mic","action":"stop","app":"com.apple.Safari","pid":1234,"device":"MacBook Pro Microphone"}
```

### Task 3: Swift CLI のマイク検知 (behavioral)

Task 1 PoC の結果で確定した API を使って実装。

- [ ] CoreAudio listener を登録し、device が running になったら `{"kind":"mic","action":"start"}` を append
- [ ] running から停止したら `{"kind":"mic","action":"stop"}` を append
- [ ] アプリ識別: 可能なら `audit_token` から bundle id を取る。取れなければ `app=nil`
- [ ] XCTest で **JSONL に少なくとも1行書き込まれること** を検証 (実マイクを起こす shell ヘルパを `tests/start_mic.sh` に書き、CI 不要。手元のみ)
- [ ] バイナリ起動状態で `say "hello"` などを実行してログが出るか確認

### Task 4: Swift CLI のカメラ検知 (behavioral)

- [ ] CoreMediaIO listener で同様に start/stop を JSONL に append
- [ ] `kind: "camera"` で出力
- [ ] Photo Booth を起動して event が出るか確認

### Task 5: Ruby Collectors::MacAV (behavioral)

- [ ] `lib/collectors/mac_av.rb`: `Collectors::MacAV < Collectors::Base`
- [ ] Swift CLI の出力 JSONL (`.raw/mac_av.jsonl`) を読み、`start`/`stop` ペアを区間化する
  - `start` で session を開き、同じ `(kind, app, pid, device)` の `stop` でクローズ
  - クローズされない start は **当該イベント以降の JSONL に stop が出るまで保留** (`.state/mac_av.yml` に `pending` を保存)
- [ ] 1区間 = `{"start_at":..., "end_at":..., "kind":..., "app":..., "device":..., "duration_seconds":N}` として `.cache/mac_av/YYYY-MM-DD.jsonl` に書く
- [ ] `.state/mac_av.yml` に `last_offset` を保存し、次回はそれ以降だけ処理
- [ ] **edge cases**:
  - JSONL の途中行が壊れていてもスキップして処理継続
  - `start` のみで `stop` が無いまま日付をまたいだ場合、その時点までの区間として翌日にもう一度 `start` を仮想生成する (区間を分割)
- [ ] RSpec で:
  - 単純な start/stop ペアが区間になる
  - 複数の重複 session が並行している (Safari と Slack が同時にマイク) ケース
  - stop なしで EOF: 状態保持
  - 日付またぎ
  - 壊れた行のスキップ

ファイル:
- `lib/collectors/mac_av.rb`
- `spec/collectors/mac_av_spec.rb`

### Task 6: Section Renderer (behavioral)

- [ ] `lib/activities/section_renderers/mac_av.rb`
- [ ] 当日 cache JSONL から:
  - 上部: `合計マイク: HH:MM, 合計カメラ: HH:MM`
  - アプリ別 breakdown: `- {app}: マイク HH:MM / カメラ HH:MM`
  - 区間が無い日は `_使用なし_`
- [ ] アプリ識別子 (bundle id) は表示用にマップ (`com.apple.Safari` → `Safari` 等)。未知 id は素のまま
- [ ] テストで:
  - 0件 → `_使用なし_`
  - 1区間 → 単一アプリのフォーマット
  - 同じアプリで複数区間 → 合算
  - app=nil の event は `unknown` カテゴリに入れる
- [ ] `lib/activities/renderer.rb` の SECTION_RENDERERS に `"mac_av" => ...` を追加

ファイル:
- `lib/activities/section_renderers/mac_av.rb`
- `spec/activities/section_renderers/mac_av_spec.rb`

### Task 7: activities-collect 統合 (structural)

- [ ] `bin/activities-collect` の collectors hash に `"mac_av"` 追加
- [ ] `--source mac_av` で単独実行可能
- [ ] `config.example.yml` に mac_av セクション追加
  - `mac_av.raw_jsonl_path`: デフォルト `<data_dir>/raw/mac_av.jsonl` (Swift CLI の出力先)
  - `mac_av.app_aliases`: bundle id → 表示名のマップ

### Task 8: launchd plist 2本 (structural)

- [ ] `launchd/asonas.activities.mac-av-daemon.plist`
  - Swift バイナリを `KeepAlive=true` で常駐起動
  - `RunAtLoad=true`
  - `ProgramArguments`: `["/Users/asonas/workspace/activities/mac-av-daemon/.build/release/activities-mac-av-daemon", "--output-jsonl", "/Users/asonas/workspace/activities/data/raw/mac_av.jsonl"]`
  - `StandardOutPath` / `StandardErrorPath` を `.state/launchd-mac-av-daemon.{log,err}` に
- [ ] `launchd/asonas.activities.mac-av-collector.plist`
  - Ruby Collector を `StartInterval=300` (5分)
  - これは Swift JSONL → cache JSONL の正規化を担当
- [ ] `launchd/README.md` に 2本の追加を反映 (intervals 表に mac-av-daemon: continuous / mac-av-collector: 5min)

### Task 9: 最終検証 (manual, behavioral)

- [ ] `swift build -c release` 成功
- [ ] バイナリ単独で実行して `say "test"` でマイク event が JSONL に書かれる
- [ ] FaceTime/Photo Booth でカメラ event が JSONL に書かれる
- [ ] `bin/activities-collect --source mac_av` で `.cache/mac_av/2026-05-15.jsonl` が出来る
- [ ] `bin/activities-render --source mac_av` で当日 Markdown に区間が書かれる
- [ ] `launchctl load` 後、再起動なしで daemon が常駐し、Activity Monitor で `activities-mac-av-daemon` が見える
- [ ] 全 RSpec green

## ファイル構造 (新規)

```
mac-av-daemon/
  Package.swift
  Sources/MacAVDaemon/
    main.swift
    AudioMonitor.swift
    CameraMonitor.swift
    EventWriter.swift
  Tests/MacAVDaemonTests/
    EventWriterTests.swift
  README.md

lib/collectors/mac_av.rb
lib/activities/section_renderers/mac_av.rb
spec/collectors/mac_av_spec.rb
spec/activities/section_renderers/mac_av_spec.rb
launchd/asonas.activities.mac-av-daemon.plist
launchd/asonas.activities.mac-av-collector.plist
data/raw/   (gitignored; Swift CLI の出力先)
```

## 設計メモ

- **責務分割**: Swift は「点 (start/stop event)」を出すだけ。「線 (区間化)」は Ruby が責任を持つ。これで Swift コードを最小化
- **app 識別**: bundle id が取れない場合は pid → ps コマンドで実行ファイルパスを取る fallback もありうるが、まずは取れる範囲で行く
- **Ringbuffer 化**: `.raw/mac_av.jsonl` は append-only でずっと太る。Phase 3 では rotation 入れない。Phase 4 以降で `logrotate` 的な仕組みを検討
- **冪等性**: Ruby Collector は `.state/mac_av.yml` の `last_offset` で読み込み済み位置を覚える。Swift CLI が再起動して JSONL が truncate されたら offset を 0 にリセット
- **テスト戦略**: Swift 側は XCTest で EventWriter (純粋関数) 部分のみカバー。AudioMonitor/CameraMonitor 自体は実機を要するので手動検証。Ruby 側は RSpec で JSONL fixture を使って区間化ロジックを TDD

## リスクと回避

| リスク | 回避策 |
|---|---|
| Swift CLI に TCC 権限が必要で起動できない | Info.plist に `NSMicrophoneUsageDescription` / `NSCameraUsageDescription` を入れる。それでもダメなら `tccutil reset` / システム設定で許可 |
| bundle id 取得不可 | `app=nil` で記録し、Renderer 側で `unknown` グループに入れる |
| Swift バイナリのクラッシュ | launchd `KeepAlive=true` で自動再起動。`ThrottleInterval` で再起動ループを抑制 |
| `kCMIODevicePropertyDeviceIsRunningSomewhere` が macOS 26 で動かない | PoC (Task 1) で動作確認。動かなければ `AVCaptureDevice.isInUseByAnotherApplication` 案にスイッチ |
| アプリが連続して on/off を高速繰り返し (フリッカ) | Ruby Collector 側で 1秒未満の区間は捨てる |

## 進め方

各 Task は subagent (implementer → spec reviewer → code quality reviewer) に振る想定。
PoC (Task 1) は **ユーザ立ち会いの手動検証** が必要。マイク/カメラを実際に起こすため。
完了したらこのプランの該当チェックボックスを更新し、`git ai-commit` でコミット。
