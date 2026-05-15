CREATE TABLE history_items (
  id INTEGER PRIMARY KEY,
  url TEXT NOT NULL,
  visit_count INTEGER
);
CREATE TABLE history_visits (
  id INTEGER PRIMARY KEY,
  history_item INTEGER NOT NULL,
  visit_time REAL NOT NULL,    -- Cocoa epoch seconds
  title TEXT
);

INSERT INTO history_items (id, url, visit_count) VALUES
  (1, 'https://example.com/foo', 3),
  (2, 'https://example.com/bar', 1),
  (3, 'https://www.ruby-lang.org/', 7);

-- Cocoa epoch (2001-01-01 UTC) values that translate to known dates.
-- 2026-05-14 12:00:00 UTC = (Time.utc(2026,5,14,12,0,0) - Time.utc(2001,1,1)).to_i = 800452800
-- 2026-05-15 03:00:00 UTC = 800506800
-- 2026-05-15 09:00:00 UTC = 800528400
INSERT INTO history_visits (id, history_item, visit_time, title) VALUES
  (100, 1, 800452800, 'Foo Page'),
  (101, 2, 800506800, 'Bar Page'),
  (102, 3, 800528400, 'Ruby');
