CREATE TABLE urls (
  id INTEGER PRIMARY KEY,
  url TEXT NOT NULL,
  title TEXT,
  visit_count INTEGER
);
CREATE TABLE visits (
  id INTEGER PRIMARY KEY,
  url INTEGER NOT NULL,
  visit_time INTEGER NOT NULL  -- WebKit microseconds since 1601-01-01
);

INSERT INTO urls (id, url, title, visit_count) VALUES
  (10, 'https://example.com/c1', 'Chrome One', 5),
  (11, 'https://example.com/c2', 'Chrome Two', 2);

-- WebKit epoch (1601-01-01 UTC) microseconds.
-- visit_time = (Time.utc(YYYY,MM,DD,HH) - Time.utc(1601,1,1)).to_i * 1_000_000
-- 2026-05-14 12:00:00 UTC -> 13_423_233_600_000_000 (before since-boundary)
-- 2026-05-15 09:00:00 UTC -> 13_423_309_200_000_000 (after since-boundary)
INSERT INTO visits (id, url, visit_time) VALUES
  (100, 10, 13423233600000000),
  (101, 11, 13423309200000000);
