CREATE TABLE moz_places (
  id INTEGER PRIMARY KEY,
  url TEXT NOT NULL,
  title TEXT,
  visit_count INTEGER,
  last_visit_date INTEGER  -- PRTime: microseconds since 1970-01-01
);

-- PRTime (Unix epoch microseconds).
-- last_visit_date = Time.utc(YYYY,MM,DD,HH).to_i * 1_000_000
-- 2026-05-14 12:00:00 UTC -> 1_778_760_000_000_000 (before since-boundary)
-- 2026-05-15 09:00:00 UTC -> 1_778_835_600_000_000 (after since-boundary)
INSERT INTO moz_places (id, url, title, visit_count, last_visit_date) VALUES
  (1, 'https://example.com/f1', 'Fox One', 4, 1778760000000000),
  (2, 'https://example.com/f2', 'Fox Two', 1, 1778835600000000),
  (3, 'https://example.com/f3', 'Empty Visit', 0, NULL);
