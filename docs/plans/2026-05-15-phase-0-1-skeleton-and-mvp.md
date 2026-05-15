# activities Phase 0+1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** activities プロジェクトの土台と、Claude Code セッション + GitHub イベントを当日Markdownに書き込めるところまで作る。

**Architecture:** Ruby製のcollectorがソースから差分を取得し `.cache/{source}/YYYY-MM-DD.jsonl` に追記。Rendererがcacheを読んで `~/Documents/asonas/activities/YYYY-MM-DD.md` のマーカー区切りセクション (`<!-- BEGIN: X -->` 〜 `<!-- END: X -->`) を冪等に書き換える。CLIで全体を一発実行できる。

**Tech Stack:** Ruby 3.3+ / RSpec / octokit / WebMock / YAML / JSON / mise

**Spec:** `~/workspace/activities/docs/design.md` (§5.1 GitHub / §5.5 Claude Code / §3 アーキテクチャ / §8 Renderer)

**Scope:** Phase 0 (skeleton) と Phase 1 (Claude Code + GitHub collector, vault_writer, render, CLI)。Phase 2以降 (ブラウザ / mac_av / HealthKit / /morning改訂) は別プラン。

---

## Cross-cutting conventions (apply to every task)

- **Git layout:** `~/workspace/` is the parent git repository. `~/workspace/activities/` is tracked as plain content inside that repo (no nested `.git`). All git operations target the parent repo via `git -C ~/workspace ...`.
- **Commits:** Use `git ai-commit` (NOT `git commit -m`) per user policy (`~/.claude/CLAUDE.md`). Each task's "Commit" step means:
  ```bash
  git -C ~/workspace add activities/<paths-changed>
  cd ~/workspace && git ai-commit
  ```
  `git ai-commit` opens an editor with a generated message and commits when saved. In non-interactive subagent execution, the configured Ollama-based generator returns a message directly. If `git ai-commit` is unavailable in the subagent environment, fall back to `git commit` with a concise English subject line in Title Case (per user's CLAUDE.md commit style guidance).
- **Single logical context per commit:** Per user policy, each commit must contain a single logical context. Task X's commit step bundles exactly the files Task X created/modified.
- **Working directory:** All file paths in this plan are relative to `~/workspace/activities/`. Run `bundle exec` and `bin/...` from inside that directory.

---

## File Structure

すべて `~/workspace/activities/` 配下:

```
Gemfile
Gemfile.lock                       (auto-generated)
.mise.toml
.gitignore
.rspec
README.md
config.example.yml
lib/
├─ activities.rb                   # ルートrequire
├─ activities/
│  ├─ config.rb                    # config.yml ロード
│  ├─ event.rb                     # Data.define で Event
│  ├─ sync_state.rb                # .state/{source}.yml の atomic R/W
│  ├─ frontmatter.rb               # Markdown frontmatter parse/serialize
│  ├─ vault_writer.rb              # マーカー間置換 + frontmatter更新
│  ├─ renderer.rb                  # .cache → セクション本文
│  └─ section_renderers/
│     ├─ base.rb
│     ├─ github.rb
│     └─ claude_code.rb
└─ collectors/
   ├─ base.rb
   ├─ claude_code.rb
   └─ github.rb
bin/
├─ activities-collect
└─ activities-render
spec/
├─ spec_helper.rb
├─ support/
│  └─ tmp_paths.rb                 # 一時ディレクトリ helper
├─ activities/
│  ├─ event_spec.rb
│  ├─ sync_state_spec.rb
│  ├─ frontmatter_spec.rb
│  ├─ vault_writer_spec.rb
│  ├─ renderer_spec.rb
│  └─ section_renderers/
│     ├─ github_spec.rb
│     └─ claude_code_spec.rb
└─ collectors/
   ├─ claude_code_spec.rb
   └─ github_spec.rb
```

各ファイル1責務:

- `Event`: ソース横断のイベント値オブジェクト。JSONL行と相互変換する
- `SyncState`: collectorのカーソル永続化のみ
- `Frontmatter`: YAMLフロントマター部分の入出力のみ
- `VaultWriter`: 既存ファイルを読んで指定セクションをマーカー間置換、frontmatterの `sources_updated` だけ更新
- `Renderer`: `.cache/{source}/YYYY-MM-DD.jsonl` を読んで対応する `SectionRenderer` でMarkdown断片に変換、`VaultWriter` に渡す
- `SectionRenderers::*`: ソース別に「イベント配列 → Markdown本文」だけを担当
- `Collectors::*`: 外部APIにアクセスして `.cache` へ追記する

---

## Phase 0 — Project Skeleton

### Task 1: Ruby project init

**Files:**
- Create: `~/workspace/activities/.mise.toml`
- Create: `~/workspace/activities/Gemfile`
- Create: `~/workspace/activities/.gitignore`
- Create: `~/workspace/activities/.rspec`
- Create: `~/workspace/activities/README.md`

- [ ] **Step 1: Write `.mise.toml`**

```toml
[tools]
ruby = "3.3.6"
```

- [ ] **Step 2: Write `Gemfile`**

```ruby
# frozen_string_literal: true

source "https://rubygems.org"

ruby "~> 3.3"

gem "octokit", "~> 9.0"

group :development, :test do
  gem "rspec", "~> 3.13"
  gem "webmock", "~> 3.24"
end
```

- [ ] **Step 3: Write `.gitignore`**

```
/.bundle/
/vendor/bundle/
/Gemfile.lock
/.state/
/.cache/
/data/
/tmp/
.DS_Store
```

`Gemfile.lock` は個人ツールでバージョン固定したい場合は外す。今回はvendorしないので入れる派にしてもよいが、まずはgitignoreで開始。

- [ ] **Step 4: Write `.rspec`**

```
--require spec_helper
--format documentation
--color
```

- [ ] **Step 5: Write `README.md`**

```markdown
# activities

Personal activity logger. See `docs/design.md` for design.

## Setup

    mise install
    bundle install

## Run

    bundle exec bin/activities-collect           # 全collector実行
    bundle exec bin/activities-render            # 当日Markdown再生成
```

- [ ] **Step 6: Install dependencies**

Run: `cd ~/workspace/activities && mise install && bundle install`
Expected: gems installed successfully, no errors.

- [ ] **Step 7: Commit** (per Cross-cutting conventions: `git ai-commit` from `~/workspace`)

```bash
git -C ~/workspace add activities/.mise.toml activities/Gemfile activities/.gitignore activities/.rspec activities/README.md activities/docs/
cd ~/workspace && git ai-commit
```

### Task 2: RSpec setup

**Files:**
- Create: `~/workspace/activities/spec/spec_helper.rb`
- Create: `~/workspace/activities/spec/support/tmp_paths.rb`

- [ ] **Step 1: Write spec_helper.rb**

```ruby
# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

# Tests assume JST. Date.strftime("%Y-%m-%d") on getlocal Time depends on TZ.
ENV["TZ"] = "Asia/Tokyo"

require "fileutils"
require "tmpdir"
require "json"
require "yaml"
require "time"
require "date"
require "webmock/rspec"

Dir[File.expand_path("support/**/*.rb", __dir__)].each { |f| require f }

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed
end
```

- [ ] **Step 2: Write support/tmp_paths.rb**

```ruby
# frozen_string_literal: true

module TmpPaths
  def with_tmpdir
    Dir.mktmpdir("activities-spec") do |dir|
      yield Pathname.new(dir)
    end
  end
end

RSpec.configure { |c| c.include TmpPaths }
```

- [ ] **Step 3: Add a sanity test**

Create `spec/sanity_spec.rb`:

```ruby
# frozen_string_literal: true

RSpec.describe "sanity" do
  it "loads spec_helper" do
    expect(true).to be true
  end

  it "provides with_tmpdir helper" do
    with_tmpdir do |dir|
      expect(dir).to be_a(Pathname)
      expect(dir).to be_directory
    end
  end
end
```

- [ ] **Step 4: Run tests**

Run: `cd ~/workspace/activities && bundle exec rspec spec/sanity_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add spec/spec_helper.rb spec/support/tmp_paths.rb spec/sanity_spec.rb
git commit -m "Add RSpec scaffolding with tmp_paths helper"
```

### Task 3: Config loader

**Files:**
- Create: `~/workspace/activities/lib/activities.rb`
- Create: `~/workspace/activities/lib/activities/config.rb`
- Create: `~/workspace/activities/config.example.yml`
- Create: `~/workspace/activities/spec/activities/config_spec.rb`

- [ ] **Step 1: Write failing test for Config**

Create `spec/activities/config_spec.rb`:

```ruby
# frozen_string_literal: true

require "activities/config"

RSpec.describe Activities::Config do
  it "loads vault_path from YAML and expands ~" do
    with_tmpdir do |dir|
      path = dir.join("config.yml")
      path.write(<<~YAML)
        vault_path: "~/Documents/asonas/activities"
      YAML

      config = described_class.load(path)
      expect(config.vault_path).to eq(Pathname.new(Dir.home).join("Documents/asonas/activities"))
    end
  end

  it "raises when vault_path is missing" do
    with_tmpdir do |dir|
      path = dir.join("config.yml")
      path.write("{}\n")
      expect { described_class.load(path) }.to raise_error(KeyError)
    end
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/config_spec.rb`
Expected: FAIL with `cannot load such file -- activities/config`.

- [ ] **Step 3: Implement Activities::Config**

Create `lib/activities.rb`:

```ruby
# frozen_string_literal: true

module Activities
  ROOT = Pathname.new(File.expand_path("..", __dir__))
end
```

Create `lib/activities/config.rb`:

```ruby
# frozen_string_literal: true

require "pathname"
require "yaml"

module Activities
  Config = Data.define(:vault_path, :code_root) do
    def self.load(path)
      raw = YAML.safe_load_file(path, permitted_classes: [Symbol]) || {}
      vault_path = Pathname.new(File.expand_path(raw.fetch("vault_path")))
      code_root = Pathname.new(File.expand_path(raw["code_root"] || Activities::ROOT.to_s))
      new(vault_path: vault_path, code_root: code_root)
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/config_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Write config.example.yml**

```yaml
# Copy to config.yml and edit
vault_path: "~/Documents/asonas/activities"
# code_root: defaults to the activities project root
```

- [ ] **Step 6: Commit**

```bash
git add lib/activities.rb lib/activities/config.rb config.example.yml spec/activities/config_spec.rb
git commit -m "Add Activities::Config YAML loader"
```

---

## Phase 1 — Core Types

### Task 4: Event value object

**Files:**
- Create: `~/workspace/activities/lib/activities/event.rb`
- Create: `~/workspace/activities/spec/activities/event_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/event"

RSpec.describe Activities::Event do
  let(:event) do
    described_class.new(
      id: "github:event:12345",
      source: "github",
      kind: "pr.opened",
      ts: Time.parse("2026-05-15T10:15:00+09:00"),
      title: "Add activities collector",
      url: "https://github.com/asonas/dotfiles/pull/42",
      attrs: { "repo" => "asonas/dotfiles", "number" => 42 }
    )
  end

  it "serializes to a JSON line with ISO8601 timestamp" do
    line = event.to_jsonl
    parsed = JSON.parse(line)
    expect(parsed.fetch("id")).to eq("github:event:12345")
    expect(parsed.fetch("source")).to eq("github")
    expect(parsed.fetch("ts")).to eq("2026-05-15T10:15:00+09:00")
    expect(parsed.fetch("attrs")).to eq("repo" => "asonas/dotfiles", "number" => 42)
  end

  it "round-trips through to_jsonl / from_jsonl" do
    restored = described_class.from_jsonl(event.to_jsonl)
    expect(restored.id).to eq(event.id)
    expect(restored.source).to eq(event.source)
    expect(restored.kind).to eq(event.kind)
    expect(restored.ts).to eq(event.ts)
    expect(restored.title).to eq(event.title)
    expect(restored.url).to eq(event.url)
    expect(restored.attrs).to eq(event.attrs)
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/event_spec.rb`
Expected: FAIL with `cannot load such file -- activities/event`.

- [ ] **Step 3: Implement Event**

Create `lib/activities/event.rb`:

```ruby
# frozen_string_literal: true

require "json"
require "time"

module Activities
  Event = Data.define(:id, :source, :kind, :ts, :title, :url, :attrs) do
    def self.new(id:, source:, kind:, ts:, title: nil, url: nil, attrs: {})
      super
    end

    def to_jsonl
      JSON.generate(
        "id" => id,
        "source" => source,
        "kind" => kind,
        "ts" => ts.iso8601,
        "title" => title,
        "url" => url,
        "attrs" => attrs
      )
    end

    def self.from_jsonl(line)
      h = JSON.parse(line)
      new(
        id: h.fetch("id"),
        source: h.fetch("source"),
        kind: h.fetch("kind"),
        ts: Time.iso8601(h.fetch("ts")),
        title: h["title"],
        url: h["url"],
        attrs: h["attrs"] || {}
      )
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/event_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/event.rb spec/activities/event_spec.rb
git commit -m "Add Activities::Event value object with JSONL round-trip"
```

### Task 5: SyncState (atomic YAML R/W)

**Files:**
- Create: `~/workspace/activities/lib/activities/sync_state.rb`
- Create: `~/workspace/activities/spec/activities/sync_state_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/sync_state"

RSpec.describe Activities::SyncState do
  it "returns an empty hash when the file does not exist" do
    with_tmpdir do |dir|
      state = described_class.new(dir.join("github.yml"))
      expect(state.read).to eq({})
    end
  end

  it "round-trips through write/read" do
    with_tmpdir do |dir|
      state = described_class.new(dir.join("github.yml"))
      state.write("last_event_id" => "12345", "last_run_at" => "2026-05-15T10:00:00+09:00")
      expect(state.read).to eq(
        "last_event_id" => "12345",
        "last_run_at" => "2026-05-15T10:00:00+09:00"
      )
    end
  end

  it "writes atomically via temp file + rename" do
    with_tmpdir do |dir|
      path = dir.join("github.yml")
      path.write("last_event_id: old\n")
      state = described_class.new(path)
      state.write("last_event_id" => "new")
      # No leftover temp files
      expect(dir.children.map(&:basename).map(&:to_s)).to eq(["github.yml"])
      expect(YAML.safe_load_file(path)).to eq("last_event_id" => "new")
    end
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/sync_state_spec.rb`
Expected: FAIL with `cannot load such file`.

- [ ] **Step 3: Implement SyncState**

Create `lib/activities/sync_state.rb`:

```ruby
# frozen_string_literal: true

require "yaml"
require "fileutils"

module Activities
  class SyncState
    def initialize(path)
      @path = Pathname.new(path)
    end

    def read
      return {} unless @path.exist?

      YAML.safe_load_file(@path, permitted_classes: [Time]) || {}
    end

    def write(data)
      FileUtils.mkdir_p(@path.dirname)
      tmp = @path.sub_ext(".yml.tmp.#{Process.pid}")
      tmp.write(YAML.dump(data))
      File.rename(tmp, @path)
    end

    def update
      data = read
      yield data
      write(data)
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/sync_state_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/sync_state.rb spec/activities/sync_state_spec.rb
git commit -m "Add Activities::SyncState with atomic YAML writes"
```

### Task 6: Frontmatter parse/serialize

**Files:**
- Create: `~/workspace/activities/lib/activities/frontmatter.rb`
- Create: `~/workspace/activities/spec/activities/frontmatter_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/frontmatter"

RSpec.describe Activities::Frontmatter do
  let(:doc_with_fm) do
    <<~MD
      ---
      type: activity
      date: 2026-05-15
      ---

      body content
    MD
  end

  it "parses frontmatter and body" do
    result = described_class.parse(doc_with_fm)
    expect(result.frontmatter).to eq("type" => "activity", "date" => Date.new(2026, 5, 15))
    expect(result.body).to eq("body content\n")
  end

  it "returns nil frontmatter and full body for docs without frontmatter" do
    result = described_class.parse("just body\n")
    expect(result.frontmatter).to be_nil
    expect(result.body).to eq("just body\n")
  end

  it "serializes back to a fenced YAML block followed by a blank line and body" do
    result = described_class.parse(doc_with_fm)
    rendered = described_class.render(result.frontmatter, result.body)
    expect(rendered).to start_with("---\n")
    expect(rendered).to include("type: activity")
    expect(rendered).to include("date: 2026-05-15")
    expect(rendered).to end_with("body content\n")
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/frontmatter_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement Frontmatter**

Create `lib/activities/frontmatter.rb`:

```ruby
# frozen_string_literal: true

require "yaml"
require "date"

module Activities
  module Frontmatter
    Parsed = Data.define(:frontmatter, :body)

    FENCE = "---"

    def self.parse(text)
      lines = text.lines
      if lines.first&.chomp == FENCE
        end_index = lines[1..].index { |l| l.chomp == FENCE }
        if end_index
          yaml_text = lines[1..end_index].join
          fm = YAML.safe_load(yaml_text, permitted_classes: [Date, Time]) || {}
          body_start = end_index + 2
          body_start += 1 if lines[body_start]&.chomp == ""
          body = lines[body_start..].join
          return Parsed.new(frontmatter: fm, body: body)
        end
      end
      Parsed.new(frontmatter: nil, body: text)
    end

    def self.render(frontmatter, body)
      return body if frontmatter.nil? || frontmatter.empty?

      yaml = YAML.dump(frontmatter).sub(/\A---\n/, "")
      "#{FENCE}\n#{yaml}#{FENCE}\n\n#{body}"
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/frontmatter_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/frontmatter.rb spec/activities/frontmatter_spec.rb
git commit -m "Add Activities::Frontmatter parser/renderer"
```

---

## Phase 1 — VaultWriter

### Task 7: VaultWriter scaffolds new files

**Files:**
- Create: `~/workspace/activities/lib/activities/vault_writer.rb`
- Create: `~/workspace/activities/spec/activities/vault_writer_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/vault_writer"

RSpec.describe Activities::VaultWriter do
  let(:date) { Date.new(2026, 5, 15) }

  it "creates the file with frontmatter and scaffold links when missing" do
    with_tmpdir do |vault_root|
      writer = described_class.new(vault_root: vault_root)
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- item\n", now: Time.parse("2026-05-15T17:45:00+09:00"))

      file = vault_root.join("2026-05-15.md")
      expect(file).to exist
      content = file.read

      expect(content).to include("type: activity")
      expect(content).to include("date: 2026-05-15")
      expect(content).to include("day: fri")
      expect(content).to include("[[daily/2026-05-15]]")
      expect(content).to include("[[activities/2026-05-14|前日]]")
      expect(content).to include("[[activities/2026-05-16|翌日]]")
      expect(content).to include("<!-- BEGIN: github -->\n## GitHub\n\n- item\n<!-- END: github -->")
      expect(content).to include("github: '2026-05-15T17:45:00+09:00'")
    end
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/vault_writer_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement VaultWriter (scaffold path only)**

Create `lib/activities/vault_writer.rb`:

```ruby
# frozen_string_literal: true

require "pathname"
require "date"
require "time"
require "fileutils"
require "yaml"
require "activities/frontmatter"

module Activities
  class VaultWriter
    SECTION_ORDER = %w[calendar github claude_code browser mac_av healthkit].freeze

    DAY_ABBR = %w[sun mon tue wed thu fri sat].freeze

    def initialize(vault_root:)
      @vault_root = Pathname.new(vault_root)
    end

    def upsert_section(date:, source:, body:, now: Time.now)
      file = file_for(date)
      doc = file.exist? ? Frontmatter.parse(file.read) : scaffold(date)
      fm = doc.frontmatter.dup
      fm["sources_updated"] ||= {}
      fm["sources_updated"][source] = now.iso8601
      new_body = replace_or_append_section(doc.body, source, body)
      file.parent.mkpath
      file.write(Frontmatter.render(fm, new_body))
    end

    private

    def file_for(date)
      @vault_root.join("#{date.strftime('%Y-%m-%d')}.md")
    end

    def scaffold(date)
      prev = (date - 1).strftime("%Y-%m-%d")
      nxt = (date + 1).strftime("%Y-%m-%d")
      fm = {
        "type" => "activity",
        "date" => date,
        "day" => DAY_ABBR[date.wday],
        "sources_updated" => {},
        "tags" => ["activity"]
      }
      body = "[[daily/#{date.strftime('%Y-%m-%d')}]] | [[activities/#{prev}|前日]] | [[activities/#{nxt}|翌日]]\n\n"
      Frontmatter::Parsed.new(frontmatter: fm, body: body)
    end

    def replace_or_append_section(body, source, content)
      begin_marker = "<!-- BEGIN: #{source} -->"
      end_marker = "<!-- END: #{source} -->"
      new_block = "#{begin_marker}\n#{content.chomp}\n#{end_marker}"

      if body.include?(begin_marker) && body.include?(end_marker)
        pattern = /#{Regexp.escape(begin_marker)}.*?#{Regexp.escape(end_marker)}/m
        body.sub(pattern, new_block)
      else
        suffix = body.end_with?("\n\n") ? "" : body.end_with?("\n") ? "\n" : "\n\n"
        "#{body}#{suffix}#{new_block}\n"
      end
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/vault_writer_spec.rb`
Expected: 1 example, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/vault_writer.rb spec/activities/vault_writer_spec.rb
git commit -m "Add VaultWriter scaffolding new activity files"
```

### Task 8: VaultWriter replaces existing section idempotently

**Files:**
- Modify: `~/workspace/activities/spec/activities/vault_writer_spec.rb`

- [ ] **Step 1: Add failing tests for idempotent replace + preservation**

Append to `spec/activities/vault_writer_spec.rb`:

```ruby
  it "replaces only the targeted section, leaving other sections untouched" do
    with_tmpdir do |vault_root|
      writer = described_class.new(vault_root: vault_root)
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- v1\n", now: Time.parse("2026-05-15T10:00:00+09:00"))
      writer.upsert_section(date: date, source: "claude_code", body: "## Claude Code\n\n- session\n", now: Time.parse("2026-05-15T11:00:00+09:00"))
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- v2\n", now: Time.parse("2026-05-15T12:00:00+09:00"))

      content = vault_root.join("2026-05-15.md").read
      expect(content).to include("- v2")
      expect(content).not_to include("- v1")
      expect(content).to include("<!-- BEGIN: claude_code -->\n## Claude Code\n\n- session\n<!-- END: claude_code -->")
    end
  end

  it "preserves user-written content outside markers" do
    with_tmpdir do |vault_root|
      file = vault_root.join("2026-05-15.md")
      file.parent.mkpath
      file.write(<<~MD)
        ---
        type: activity
        date: 2026-05-15
        day: fri
        sources_updated: {}
        tags:
        - activity
        ---

        [[daily/2026-05-15]]

        ## My personal note

        free-form text the user typed

        <!-- BEGIN: github -->
        old
        <!-- END: github -->
      MD

      writer = described_class.new(vault_root: vault_root)
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- new\n", now: Time.parse("2026-05-15T13:00:00+09:00"))

      content = file.read
      expect(content).to include("## My personal note")
      expect(content).to include("free-form text the user typed")
      expect(content).to include("- new")
      expect(content).not_to include("old\n<!-- END: github -->")
    end
  end
```

- [ ] **Step 2: Run tests and verify they pass (idempotency already implemented in Task 7)**

Run: `bundle exec rspec spec/activities/vault_writer_spec.rb`
Expected: 3 examples, 0 failures. If anything fails, fix `replace_or_append_section`.

- [ ] **Step 3: Commit**

```bash
git add spec/activities/vault_writer_spec.rb
git commit -m "Add VaultWriter tests for idempotent section replacement"
```

---

## Phase 1 — Section Renderers

### Task 9: SectionRenderers::Base + ClaudeCode

**Files:**
- Create: `~/workspace/activities/lib/activities/section_renderers/base.rb`
- Create: `~/workspace/activities/lib/activities/section_renderers/claude_code.rb`
- Create: `~/workspace/activities/spec/activities/section_renderers/claude_code_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/claude_code"

RSpec.describe Activities::SectionRenderers::ClaudeCode do
  it "renders an empty section when no events" do
    body = described_class.new.render([])
    expect(body).to eq("## Claude Code\n\n_セッションなし_\n")
  end

  it "renders sessions grouped by project with duration and turn count" do
    events = [
      Activities::Event.new(
        id: "claude:session:abc",
        source: "claude_code",
        kind: "session",
        ts: Time.parse("2026-05-15T09:00:00+09:00"),
        title: nil,
        url: nil,
        attrs: {
          "project_path" => "/Users/asonas/workspace/ivry-monorepo-design",
          "session_id" => "abc",
          "started_at" => "2026-05-15T09:00:00+09:00",
          "ended_at" => "2026-05-15T10:30:00+09:00",
          "message_count" => 45
        }
      ),
      Activities::Event.new(
        id: "claude:session:def",
        source: "claude_code",
        kind: "session",
        ts: Time.parse("2026-05-15T13:00:00+09:00"),
        title: nil,
        url: nil,
        attrs: {
          "project_path" => "/Users/asonas/workspace/personal-feed",
          "session_id" => "def",
          "started_at" => "2026-05-15T13:00:00+09:00",
          "ended_at" => "2026-05-15T14:00:00+09:00",
          "message_count" => 12
        }
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("## Claude Code")
    expect(body).to include("09:00-10:30 [[ivry-monorepo-design]] (1h30m, 45 turns)")
    expect(body).to include("13:00-14:00 [[personal-feed]] (1h, 12 turns)")
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/section_renderers/claude_code_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement Base and ClaudeCode renderer**

Create `lib/activities/section_renderers/base.rb`:

```ruby
# frozen_string_literal: true

module Activities
  module SectionRenderers
    class Base
      def render(events)
        raise NotImplementedError
      end

      private

      def hm(time)
        time.strftime("%H:%M")
      end

      def duration(seconds)
        hours = seconds.to_i / 3600
        minutes = (seconds.to_i % 3600) / 60
        if hours.zero?
          "#{minutes}m"
        elsif minutes.zero?
          "#{hours}h"
        else
          "#{hours}h#{minutes}m"
        end
      end
    end
  end
end
```

Create `lib/activities/section_renderers/claude_code.rb`:

```ruby
# frozen_string_literal: true

require "time"
require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class ClaudeCode < Base
      def render(events)
        return "## Claude Code\n\n_セッションなし_\n" if events.empty?

        lines = ["## Claude Code", ""]
        events.sort_by { |e| Time.iso8601(e.attrs.fetch("started_at")) }.each do |e|
          started = Time.iso8601(e.attrs.fetch("started_at"))
          ended = Time.iso8601(e.attrs.fetch("ended_at"))
          project = File.basename(e.attrs.fetch("project_path"))
          turns = e.attrs.fetch("message_count")
          lines << "- #{hm(started)}-#{hm(ended)} [[#{project}]] (#{duration(ended - started)}, #{turns} turns)"
        end
        "#{lines.join("\n")}\n"
      end
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/section_renderers/claude_code_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/section_renderers/base.rb lib/activities/section_renderers/claude_code.rb spec/activities/section_renderers/claude_code_spec.rb
git commit -m "Add ClaudeCode section renderer"
```

### Task 10: SectionRenderers::GitHub

**Files:**
- Create: `~/workspace/activities/lib/activities/section_renderers/github.rb`
- Create: `~/workspace/activities/spec/activities/section_renderers/github_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/github"

RSpec.describe Activities::SectionRenderers::GitHub do
  it "renders an empty section when no events" do
    body = described_class.new.render([])
    expect(body).to eq("## GitHub\n\n_イベントなし_\n")
  end

  it "renders pr.opened, pr.reviewed and push events with timestamps and repo wikilinks" do
    events = [
      Activities::Event.new(
        id: "github:event:1",
        source: "github",
        kind: "pr.opened",
        ts: Time.parse("2026-05-15T10:15:00+09:00"),
        title: "Add activities collector",
        url: "https://github.com/asonas/dotfiles/pull/42",
        attrs: { "repo" => "asonas/dotfiles", "number" => 42 }
      ),
      Activities::Event.new(
        id: "github:event:2",
        source: "github",
        kind: "pr.reviewed",
        ts: Time.parse("2026-05-15T14:30:00+09:00"),
        title: "Refactor monorepo build",
        url: "https://github.com/ivry-inc/foo/pull/341",
        attrs: { "repo" => "ivry-inc/foo", "number" => 341, "state" => "approved" }
      ),
      Activities::Event.new(
        id: "github:event:3",
        source: "github",
        kind: "push",
        ts: Time.parse("2026-05-15T16:02:00+09:00"),
        title: nil,
        url: nil,
        attrs: { "repo" => "asonas/dotfiles", "ref" => "refs/heads/feature/activities", "commits" => 3 }
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("## GitHub")
    expect(body).to include("10:15 [[asonas/dotfiles]] PR [#42](https://github.com/asonas/dotfiles/pull/42) opened: \"Add activities collector\"")
    expect(body).to include("14:30 [[ivry-inc/foo]] PR [#341](https://github.com/ivry-inc/foo/pull/341) reviewed (approved)")
    expect(body).to include("16:02 [[asonas/dotfiles]] pushed 3 commits to `feature/activities`")
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/section_renderers/github_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement GitHub renderer**

Create `lib/activities/section_renderers/github.rb`:

```ruby
# frozen_string_literal: true

require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class GitHub < Base
      def render(events)
        return "## GitHub\n\n_イベントなし_\n" if events.empty?

        lines = ["## GitHub", ""]
        events.sort_by(&:ts).each do |e|
          lines << format_event(e)
        end
        "#{lines.join("\n")}\n"
      end

      private

      def format_event(e)
        repo = e.attrs.fetch("repo")
        time = hm(e.ts)
        case e.kind
        when "pr.opened"
          "- #{time} [[#{repo}]] PR [##{e.attrs.fetch('number')}](#{e.url}) opened: \"#{e.title}\""
        when "pr.closed"
          merged = e.attrs["merged"] ? "merged" : "closed"
          "- #{time} [[#{repo}]] PR [##{e.attrs.fetch('number')}](#{e.url}) #{merged}: \"#{e.title}\""
        when "pr.reviewed"
          "- #{time} [[#{repo}]] PR [##{e.attrs.fetch('number')}](#{e.url}) reviewed (#{e.attrs.fetch('state')})"
        when "issue.opened"
          "- #{time} [[#{repo}]] issue [##{e.attrs.fetch('number')}](#{e.url}) opened: \"#{e.title}\""
        when "issue.commented"
          "- #{time} [[#{repo}]] commented on [##{e.attrs.fetch('number')}](#{e.url})"
        when "push"
          branch = e.attrs.fetch("ref").sub(%r{\Arefs/heads/}, "")
          commits = e.attrs.fetch("commits")
          "- #{time} [[#{repo}]] pushed #{commits} commits to `#{branch}`"
        else
          "- #{time} [[#{repo}]] #{e.kind}"
        end
      end
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/section_renderers/github_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/section_renderers/github.rb spec/activities/section_renderers/github_spec.rb
git commit -m "Add GitHub section renderer"
```

---

## Phase 1 — Renderer

### Task 11: Renderer reads cache and dispatches per source

**Files:**
- Create: `~/workspace/activities/lib/activities/renderer.rb`
- Create: `~/workspace/activities/spec/activities/renderer_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "activities/event"
require "activities/renderer"

RSpec.describe Activities::Renderer do
  let(:date) { Date.new(2026, 5, 15) }

  it "reads .cache files for the date, dedupes by id, and writes per-source sections" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      vault_root = root.join("vault")

      cache_root.join("github").mkpath
      gh_file = cache_root.join("github/2026-05-15.jsonl")
      ev = Activities::Event.new(
        id: "github:event:1",
        source: "github",
        kind: "pr.opened",
        ts: Time.parse("2026-05-15T10:15:00+09:00"),
        title: "Add activities collector",
        url: "https://github.com/asonas/dotfiles/pull/42",
        attrs: { "repo" => "asonas/dotfiles", "number" => 42 }
      )
      # Same event written twice to ensure dedupe
      gh_file.write("#{ev.to_jsonl}\n#{ev.to_jsonl}\n")

      renderer = described_class.new(cache_root: cache_root, vault_root: vault_root)
      renderer.render(date: date, sources: ["github"], now: Time.parse("2026-05-15T17:45:00+09:00"))

      content = vault_root.join("2026-05-15.md").read
      expect(content).to include("<!-- BEGIN: github -->")
      expect(content).to include("- 10:15 [[asonas/dotfiles]] PR [#42]")
      # Dedupe: only one bullet for the same id
      expect(content.scan("PR [#42]").size).to eq(1)
    end
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/activities/renderer_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement Renderer**

Create `lib/activities/renderer.rb`:

```ruby
# frozen_string_literal: true

require "pathname"
require "activities/event"
require "activities/vault_writer"
require "activities/section_renderers/github"
require "activities/section_renderers/claude_code"

module Activities
  class Renderer
    SECTION_RENDERERS = {
      "github" => SectionRenderers::GitHub,
      "claude_code" => SectionRenderers::ClaudeCode
    }.freeze

    def initialize(cache_root:, vault_root:)
      @cache_root = Pathname.new(cache_root)
      @vault_writer = VaultWriter.new(vault_root: vault_root)
    end

    def render(date:, sources: SECTION_RENDERERS.keys, now: Time.now)
      sources.each do |source|
        klass = SECTION_RENDERERS.fetch(source) { raise ArgumentError, "unknown source: #{source}" }
        events = load_events(source, date)
        body = klass.new.render(events)
        @vault_writer.upsert_section(date: date, source: source, body: body, now: now)
      end
    end

    private

    def load_events(source, date)
      file = @cache_root.join(source, "#{date.strftime('%Y-%m-%d')}.jsonl")
      return [] unless file.exist?

      seen = {}
      file.each_line do |line|
        next if line.strip.empty?

        ev = Event.from_jsonl(line)
        seen[ev.id] = ev
      end
      seen.values
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/activities/renderer_spec.rb`
Expected: 1 example, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/activities/renderer.rb spec/activities/renderer_spec.rb
git commit -m "Add Renderer dispatching per-source section rendering"
```

---

## Phase 1 — Collectors

### Task 12: Collectors::Base

**Files:**
- Create: `~/workspace/activities/lib/collectors/base.rb`

- [ ] **Step 1: Implement Base** (no test — abstract class, exercised by subclass tests)

Create `lib/collectors/base.rb`:

```ruby
# frozen_string_literal: true

require "fileutils"
require "pathname"
require "time"
require "json"
require "activities/event"
require "activities/sync_state"

module Collectors
  class Base
    def initialize(cache_root:, state_root:)
      @cache_root = Pathname.new(cache_root)
      @state_root = Pathname.new(state_root)
    end

    def source
      raise NotImplementedError
    end

    def run(now: Time.now)
      raise NotImplementedError
    end

    protected

    def state
      @state ||= Activities::SyncState.new(@state_root.join("#{source}.yml"))
    end

    def append_events(events)
      events.group_by { |e| e.ts.getlocal.strftime("%Y-%m-%d") }.each do |date_str, group|
        path = @cache_root.join(source, "#{date_str}.jsonl")
        path.parent.mkpath
        File.open(path, "a") do |f|
          group.each { |e| f.puts(e.to_jsonl) }
        end
      end
    end
  end
end
```

- [ ] **Step 2: Commit**

```bash
git add lib/collectors/base.rb
git commit -m "Add Collectors::Base abstract class"
```

### Task 13: Collectors::ClaudeCode

**Files:**
- Create: `~/workspace/activities/lib/collectors/claude_code.rb`
- Create: `~/workspace/activities/spec/collectors/claude_code_spec.rb`

- [ ] **Step 1: Write failing test**

```ruby
# frozen_string_literal: true

require "collectors/claude_code"

RSpec.describe Collectors::ClaudeCode do
  it "ingests sessions from sessions-index.json across project directories" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj1 = claude_root.join("-Users-asonas-workspace-ivry-monorepo-design")
      proj1.mkpath
      proj1.join("sessions-index.json").write(JSON.dump(
        "version" => 1,
        "entries" => [
          {
            "sessionId" => "abc",
            "projectPath" => "/Users/asonas/workspace/ivry-monorepo-design",
            "created" => "2026-05-15T09:00:00+09:00",
            "modified" => "2026-05-15T10:30:00+09:00",
            "messageCount" => 45,
            "isSidechain" => false
          },
          {
            "sessionId" => "old",
            "projectPath" => "/Users/asonas/workspace/ivry-monorepo-design",
            "created" => "2026-05-10T09:00:00+09:00",
            "modified" => "2026-05-10T10:00:00+09:00",
            "messageCount" => 5,
            "isSidechain" => false
          }
        ]
      ))

      proj2 = claude_root.join("-Users-asonas-workspace-personal-feed")
      proj2.mkpath
      proj2.join("sessions-index.json").write(JSON.dump(
        "version" => 1,
        "entries" => [
          {
            "sessionId" => "def",
            "projectPath" => "/Users/asonas/workspace/personal-feed",
            "created" => "2026-05-15T13:00:00+09:00",
            "modified" => "2026-05-15T14:00:00+09:00",
            "messageCount" => 12,
            "isSidechain" => false
          },
          {
            "sessionId" => "side",
            "projectPath" => "/Users/asonas/workspace/personal-feed",
            "created" => "2026-05-15T13:30:00+09:00",
            "modified" => "2026-05-15T13:35:00+09:00",
            "messageCount" => 2,
            "isSidechain" => true
          }
        ]
      ))

      collector = described_class.new(
        cache_root: cache_root,
        state_root: state_root,
        claude_projects_root: claude_root
      )
      collector.run(now: Time.parse("2026-05-15T18:00:00+09:00"))

      out = cache_root.join("claude_code/2026-05-15.jsonl").each_line.map { |l| JSON.parse(l) }
      ids = out.map { |h| h.fetch("id") }
      expect(ids).to contain_exactly("claude_code:session:abc", "claude_code:session:def")
      abc = out.find { |h| h["id"] == "claude_code:session:abc" }
      expect(abc.fetch("attrs").fetch("project_path")).to eq("/Users/asonas/workspace/ivry-monorepo-design")
      expect(abc.fetch("attrs").fetch("message_count")).to eq(45)
      expect(abc.fetch("attrs").fetch("ended_at")).to eq("2026-05-15T10:30:00+09:00")
    end
  end

  it "is idempotent — running twice does not duplicate cache lines" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")
      proj = claude_root.join("-Users-asonas-workspace-foo")
      proj.mkpath
      proj.join("sessions-index.json").write(JSON.dump(
        "version" => 1,
        "entries" => [{
          "sessionId" => "s1",
          "projectPath" => "/Users/asonas/workspace/foo",
          "created" => "2026-05-15T09:00:00+09:00",
          "modified" => "2026-05-15T09:30:00+09:00",
          "messageCount" => 3,
          "isSidechain" => false
        }]
      ))

      collector = described_class.new(cache_root: cache_root, state_root: state_root, claude_projects_root: claude_root)
      collector.run(now: Time.parse("2026-05-15T10:00:00+09:00"))
      collector.run(now: Time.parse("2026-05-15T11:00:00+09:00"))

      lines = cache_root.join("claude_code/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)
    end
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/collectors/claude_code_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement ClaudeCode collector**

Create `lib/collectors/claude_code.rb`:

```ruby
# frozen_string_literal: true

require "json"
require "set"
require "collectors/base"

module Collectors
  class ClaudeCode < Base
    def initialize(cache_root:, state_root:, claude_projects_root: Pathname.new(File.expand_path("~/.claude/projects")))
      super(cache_root: cache_root, state_root: state_root)
      @claude_projects_root = Pathname.new(claude_projects_root)
    end

    def source
      "claude_code"
    end

    def run(now: Time.now)
      today = now.getlocal.strftime("%Y-%m-%d")
      seen_ids = load_seen_ids
      new_events = []

      Dir.glob(@claude_projects_root.join("*/sessions-index.json")).each do |index_path|
        index = JSON.parse(File.read(index_path))
        Array(index["entries"]).each do |entry|
          next if entry["isSidechain"]
          next unless Time.iso8601(entry.fetch("created")).getlocal.strftime("%Y-%m-%d") == today

          id = "claude_code:session:#{entry.fetch('sessionId')}"
          next if seen_ids.include?(id)

          new_events << Activities::Event.new(
            id: id,
            source: source,
            kind: "session",
            ts: Time.iso8601(entry.fetch("created")),
            title: entry["firstPrompt"]&.then { |s| s[0, 80] },
            url: nil,
            attrs: {
              "session_id" => entry.fetch("sessionId"),
              "project_path" => entry.fetch("projectPath"),
              "started_at" => entry.fetch("created"),
              "ended_at" => entry.fetch("modified"),
              "message_count" => entry.fetch("messageCount")
            }
          )
        end
      end

      append_events(new_events)
      state.update { |s| s["last_run_at"] = now.iso8601 }
    end

    private

    def load_seen_ids
      ids = Set.new
      Dir.glob(@cache_root.join(source, "*.jsonl")).each do |path|
        File.foreach(path) do |line|
          next if line.strip.empty?

          h = JSON.parse(line)
          ids << h["id"]
        end
      end
      ids
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/collectors/claude_code_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/collectors/claude_code.rb spec/collectors/claude_code_spec.rb
git commit -m "Add ClaudeCode collector reading sessions-index.json"
```

### Task 14: Collectors::GitHub

**Files:**
- Create: `~/workspace/activities/lib/collectors/github.rb`
- Create: `~/workspace/activities/spec/collectors/github_spec.rb`

- [ ] **Step 1: Write failing test using WebMock**

```ruby
# frozen_string_literal: true

require "collectors/github"

RSpec.describe Collectors::GitHub do
  let(:user) { "asonas" }

  def stub_events(events)
    stub_request(:get, %r{\Ahttps://api\.github\.com/users/#{user}/events})
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: JSON.dump(events))
  end

  it "ingests today's PullRequestEvent (opened) and PushEvent" do
    today = "2026-05-15T10:15:00+09:00"
    stub_events([
      {
        "id" => "111",
        "type" => "PullRequestEvent",
        "repo" => { "name" => "asonas/dotfiles" },
        "created_at" => Time.parse(today).utc.iso8601,
        "payload" => {
          "action" => "opened",
          "number" => 42,
          "pull_request" => {
            "title" => "Add activities collector",
            "html_url" => "https://github.com/asonas/dotfiles/pull/42"
          }
        }
      },
      {
        "id" => "112",
        "type" => "PushEvent",
        "repo" => { "name" => "asonas/dotfiles" },
        "created_at" => Time.parse("2026-05-15T16:02:00+09:00").utc.iso8601,
        "payload" => {
          "ref" => "refs/heads/feature/activities",
          "commits" => [{ "sha" => "a" }, { "sha" => "b" }, { "sha" => "c" }]
        }
      }
    ])

    with_tmpdir do |root|
      collector = described_class.new(
        cache_root: root.join("cache"),
        state_root: root.join("state"),
        user: user,
        token: "test-token"
      )
      collector.run(now: Time.parse("2026-05-15T18:00:00+09:00"))

      events = root.join("cache/github/2026-05-15.jsonl").each_line.map { |l| JSON.parse(l) }
      kinds = events.map { |h| h.fetch("kind") }
      expect(kinds).to contain_exactly("pr.opened", "push")
      pr = events.find { |h| h["kind"] == "pr.opened" }
      expect(pr.fetch("attrs").fetch("repo")).to eq("asonas/dotfiles")
      expect(pr.fetch("attrs").fetch("number")).to eq(42)
      expect(pr.fetch("url")).to eq("https://github.com/asonas/dotfiles/pull/42")
    end
  end

  it "stores last_event_id and skips events at or below the cursor on next run" do
    today_utc = Time.parse("2026-05-15T10:15:00+09:00").utc.iso8601

    with_tmpdir do |root|
      collector = described_class.new(
        cache_root: root.join("cache"),
        state_root: root.join("state"),
        user: user,
        token: "test-token"
      )

      stub_events([
        {
          "id" => "200",
          "type" => "PullRequestEvent",
          "repo" => { "name" => "asonas/foo" },
          "created_at" => today_utc,
          "payload" => {
            "action" => "opened", "number" => 1,
            "pull_request" => { "title" => "x", "html_url" => "u" }
          }
        }
      ])
      collector.run(now: Time.parse("2026-05-15T10:30:00+09:00"))

      # Same id served again — should NOT be re-appended
      collector.run(now: Time.parse("2026-05-15T10:45:00+09:00"))

      lines = root.join("cache/github/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)

      state = YAML.safe_load_file(root.join("state/github.yml"))
      expect(state.fetch("last_event_id")).to eq("200")
    end
  end
end
```

- [ ] **Step 2: Run test and verify it fails**

Run: `bundle exec rspec spec/collectors/github_spec.rb`
Expected: FAIL.

- [ ] **Step 3: Implement GitHub collector**

Create `lib/collectors/github.rb`:

```ruby
# frozen_string_literal: true

require "octokit"
require "collectors/base"

module Collectors
  class GitHub < Base
    def initialize(cache_root:, state_root:, user:, token:)
      super(cache_root: cache_root, state_root: state_root)
      @user = user
      @client = Octokit::Client.new(access_token: token, auto_paginate: false)
    end

    def source
      "github"
    end

    def run(now: Time.now)
      today = now.getlocal.strftime("%Y-%m-%d")
      last_id = state.read["last_event_id"]
      new_events = []
      highest_id = last_id

      raw_events = @client.user_events(@user, per_page: 100)
      raw_events.each do |re|
        id = re[:id].to_s
        break if last_id && id.to_i <= last_id.to_i

        highest_id = id if highest_id.nil? || id.to_i > highest_id.to_i

        ts = re[:created_at].to_time
        next unless ts.getlocal.strftime("%Y-%m-%d") == today

        event = convert(re)
        new_events << event if event
      end

      append_events(new_events)
      state.update do |s|
        s["last_event_id"] = highest_id if highest_id
        s["last_run_at"] = now.iso8601
      end
    end

    private

    def convert(re)
      type = re[:type]
      repo = re[:repo][:name]
      payload = re[:payload]
      ts = re[:created_at].to_time
      base_id = "github:event:#{re[:id]}"

      case type
      when "PullRequestEvent"
        action = payload[:action]
        kind = action == "closed" ? "pr.closed" : "pr.opened"
        return nil unless %w[opened closed].include?(action)

        pr = payload[:pull_request]
        Activities::Event.new(
          id: base_id, source: source, kind: kind, ts: ts,
          title: pr[:title], url: pr[:html_url],
          attrs: { "repo" => repo, "number" => payload[:number], "merged" => pr[:merged] }.compact
        )
      when "PullRequestReviewEvent"
        review = payload[:review]
        pr = payload[:pull_request]
        Activities::Event.new(
          id: base_id, source: source, kind: "pr.reviewed", ts: ts,
          title: pr[:title], url: pr[:html_url],
          attrs: { "repo" => repo, "number" => pr[:number], "state" => review[:state] }
        )
      when "IssuesEvent"
        return nil unless payload[:action] == "opened"

        issue = payload[:issue]
        Activities::Event.new(
          id: base_id, source: source, kind: "issue.opened", ts: ts,
          title: issue[:title], url: issue[:html_url],
          attrs: { "repo" => repo, "number" => issue[:number] }
        )
      when "IssueCommentEvent"
        issue = payload[:issue]
        Activities::Event.new(
          id: base_id, source: source, kind: "issue.commented", ts: ts,
          title: issue[:title], url: issue[:html_url],
          attrs: { "repo" => repo, "number" => issue[:number] }
        )
      when "PushEvent"
        Activities::Event.new(
          id: base_id, source: source, kind: "push", ts: ts,
          title: nil, url: nil,
          attrs: { "repo" => repo, "ref" => payload[:ref], "commits" => Array(payload[:commits]).size }
        )
      end
    end
  end
end
```

- [ ] **Step 4: Run test and verify it passes**

Run: `bundle exec rspec spec/collectors/github_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add lib/collectors/github.rb spec/collectors/github_spec.rb
git commit -m "Add GitHub collector with cursor-based dedup"
```

---

## Phase 1 — CLI

### Task 15: bin/activities-render

**Files:**
- Create: `~/workspace/activities/bin/activities-render`

- [ ] **Step 1: Write the CLI**

Create `bin/activities-render`:

```ruby
#!/usr/bin/env ruby
# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "optparse"
require "date"
require "time"
require "pathname"
require "activities/config"
require "activities/renderer"

options = { date: Date.today, sources: nil, config_path: nil }
OptionParser.new do |o|
  o.banner = "Usage: activities-render [options]"
  o.on("--date YYYY-MM-DD") { |v| options[:date] = Date.parse(v) }
  o.on("--source NAME (repeatable)") { |v| (options[:sources] ||= []) << v }
  o.on("--config PATH") { |v| options[:config_path] = v }
end.parse!

config_path = options[:config_path] || Pathname.new(__dir__).parent.join("config.yml")
config = Activities::Config.load(config_path)

cache_root = config.code_root.join(".cache")
renderer = Activities::Renderer.new(cache_root: cache_root, vault_root: config.vault_path)
sources = options[:sources] || Activities::Renderer::SECTION_RENDERERS.keys
renderer.render(date: options[:date], sources: sources)
puts "Rendered #{options[:date]} for sources: #{sources.join(', ')}"
```

- [ ] **Step 2: Make it executable**

Run: `chmod +x bin/activities-render`

- [ ] **Step 3: Manual smoke test**

```bash
cp config.example.yml config.yml
mkdir -p .cache/github
echo '{"id":"github:event:1","source":"github","kind":"pr.opened","ts":"2026-05-15T10:15:00+09:00","title":"Test","url":"https://example.com","attrs":{"repo":"a/b","number":1}}' > .cache/github/$(date +%Y-%m-%d).jsonl
bundle exec bin/activities-render --date $(date +%Y-%m-%d) --source github
```

Expected: prints `Rendered <date> for sources: github`. Inspect `~/Documents/asonas/activities/<date>.md`. Remove test file afterward: `rm .cache/github/$(date +%Y-%m-%d).jsonl`.

- [ ] **Step 4: Commit**

```bash
git add bin/activities-render
git commit -m "Add activities-render CLI"
```

### Task 16: bin/activities-collect

**Files:**
- Create: `~/workspace/activities/bin/activities-collect`

- [ ] **Step 1: Write the CLI**

Create `bin/activities-collect`:

```ruby
#!/usr/bin/env ruby
# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "optparse"
require "pathname"
require "time"
require "activities/config"
require "activities/renderer"
require "collectors/claude_code"
require "collectors/github"

options = { sources: nil, config_path: nil, render: true }
OptionParser.new do |o|
  o.banner = "Usage: activities-collect [options]"
  o.on("--source NAME (repeatable)") { |v| (options[:sources] ||= []) << v }
  o.on("--config PATH") { |v| options[:config_path] = v }
  o.on("--no-render") { options[:render] = false }
end.parse!

config_path = options[:config_path] || Pathname.new(__dir__).parent.join("config.yml")
config = Activities::Config.load(config_path)

cache_root = config.code_root.join(".cache")
state_root = config.code_root.join(".state")

collectors = {
  "claude_code" => -> { Collectors::ClaudeCode.new(cache_root: cache_root, state_root: state_root) },
  "github" => lambda {
    token = ENV.fetch("GITHUB_TOKEN") { `gh auth token`.strip }
    Collectors::GitHub.new(cache_root: cache_root, state_root: state_root, user: ENV.fetch("GITHUB_USER", "asonas"), token: token)
  }
}

selected = options[:sources] || collectors.keys
selected.each do |name|
  factory = collectors.fetch(name) { raise "unknown source: #{name}" }
  factory.call.run(now: Time.now)
  puts "Collected: #{name}"
end

if options[:render]
  renderer = Activities::Renderer.new(cache_root: cache_root, vault_root: config.vault_path)
  renderer.render(date: Date.today, sources: selected, now: Time.now)
  puts "Rendered: #{selected.join(', ')}"
end
```

- [ ] **Step 2: Make it executable**

Run: `chmod +x bin/activities-collect`

- [ ] **Step 3: Manual smoke test (claude_code only)**

```bash
bundle exec bin/activities-collect --source claude_code
```

Expected: `Collected: claude_code` and `Rendered: claude_code`. Inspect today's activities file in the vault — should have a Claude Code section listing any sessions from today (or `_セッションなし_` if none).

- [ ] **Step 4: Manual smoke test (github, requires `gh auth login`)**

```bash
bundle exec bin/activities-collect --source github
```

Expected: `Collected: github` and `Rendered: github`. Inspect today's activities file — GitHub section populated.

- [ ] **Step 5: Commit**

```bash
git add bin/activities-collect
git commit -m "Add activities-collect CLI"
```

---

## Phase 1 — launchd

### Task 17: launchd plists for github + claude_code

**Files:**
- Create: `~/workspace/activities/launchd/asonas.activities.github.plist`
- Create: `~/workspace/activities/launchd/asonas.activities.claude.plist`
- Create: `~/workspace/activities/launchd/README.md`

- [ ] **Step 1: Write github plist**

Create `launchd/asonas.activities.github.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>asonas.activities.github</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/zsh</string>
    <string>-lc</string>
    <string>cd /Users/asonas/workspace/activities &amp;&amp; mise exec -- bundle exec bin/activities-collect --source github</string>
  </array>
  <key>StartInterval</key>
  <integer>900</integer>
  <key>StandardOutPath</key>
  <string>/Users/asonas/workspace/activities/.state/launchd-github.log</string>
  <key>StandardErrorPath</key>
  <string>/Users/asonas/workspace/activities/.state/launchd-github.err</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>/Users/asonas/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string>
  </dict>
</dict>
</plist>
```

- [ ] **Step 2: Write claude plist**

Create `launchd/asonas.activities.claude.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>asonas.activities.claude</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/zsh</string>
    <string>-lc</string>
    <string>cd /Users/asonas/workspace/activities &amp;&amp; mise exec -- bundle exec bin/activities-collect --source claude_code</string>
  </array>
  <key>StartInterval</key>
  <integer>1800</integer>
  <key>StandardOutPath</key>
  <string>/Users/asonas/workspace/activities/.state/launchd-claude.log</string>
  <key>StandardErrorPath</key>
  <string>/Users/asonas/workspace/activities/.state/launchd-claude.err</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>/Users/asonas/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string>
  </dict>
</dict>
</plist>
```

- [ ] **Step 3: Write launchd/README.md**

```markdown
# launchd plists

## Install

    cp launchd/asonas.activities.github.plist ~/Library/LaunchAgents/
    cp launchd/asonas.activities.claude.plist ~/Library/LaunchAgents/
    launchctl load ~/Library/LaunchAgents/asonas.activities.github.plist
    launchctl load ~/Library/LaunchAgents/asonas.activities.claude.plist

## Trigger a run manually

    launchctl start asonas.activities.github
    launchctl start asonas.activities.claude

## Uninstall

    launchctl unload ~/Library/LaunchAgents/asonas.activities.github.plist
    launchctl unload ~/Library/LaunchAgents/asonas.activities.claude.plist
    rm ~/Library/LaunchAgents/asonas.activities.{github,claude}.plist

## Logs

    tail -f .state/launchd-github.log .state/launchd-github.err
    tail -f .state/launchd-claude.log .state/launchd-claude.err
```

- [ ] **Step 4: Install and trigger manually to verify**

```bash
mkdir -p .state
cp launchd/asonas.activities.claude.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/asonas.activities.claude.plist
launchctl start asonas.activities.claude
sleep 3
cat .state/launchd-claude.log
cat .state/launchd-claude.err
```

Expected: `.state/launchd-claude.log` shows `Collected: claude_code` and `Rendered: claude_code`. `.err` is empty. If `.err` is non-empty, inspect the error and fix (commonly: mise/Ruby PATH issues — adjust `EnvironmentVariables.PATH`).

- [ ] **Step 5: Commit**

```bash
git add launchd/
git commit -m "Add launchd plists for github and claude collectors"
```

---

## Definition of Done

Phase 0+1 is complete when:

1. `bundle exec rspec` passes (all suites green)
2. `bundle exec bin/activities-collect` populates today's `~/Documents/asonas/activities/<date>.md` with `## GitHub` and `## Claude Code` sections
3. Re-running `bin/activities-collect` does not duplicate bullets in either section
4. User-written content outside `<!-- BEGIN: ... -->` markers in the activities markdown survives a re-run
5. launchd jobs run at their scheduled intervals and write logs

Out of scope for this plan (next plans):

- Phase 2: Browser history (Safari/Chrome/Firefox) → `data/browser.db` + `activities-browser-search`
- Phase 3: macOS マイク・カメラ ON/OFF (launchd常駐)
- Phase 4: HealthKit via iOS Shortcuts → iCloud Drive
- Phase 5: /morning スキルの改訂 (Calendar取得・transclude・Things3カレンダー連携撤去)

各PhaseはこのPhase 1の構造 (`Collectors::Base`, `SectionRenderers`, `Renderer::SECTION_RENDERERS`, `VaultWriter::SECTION_ORDER`) に新しいソースを追加するだけで載る設計。
