BEGIN IMMEDIATE;
CREATE TABLE artist_subscriptions(
 artist_key TEXT UNIQUE NOT NULL, name TEXT NOT NULL, deezer_id INTEGER, cover_url TEXT,
 subscribed_at INTEGER NOT NULL DEFAULT(unixepoch())
);
-- Catalog data only. Tracks of a release are stored as previews once somebody opens it.
CREATE TABLE artist_releases_cache(
 artist_key TEXT NOT NULL, release_id INTEGER NOT NULL, title TEXT NOT NULL, cover_url TEXT,
 record_type TEXT NOT NULL, release_date TEXT NOT NULL, unread INTEGER NOT NULL,
 discovered_at INTEGER NOT NULL DEFAULT(unixepoch()), PRIMARY KEY(artist_key,release_id)
);
CREATE INDEX release_date ON artist_releases_cache(release_date);
-- When an artist was looked up, even if there was nothing new.
CREATE TABLE artist_release_checks(
 artist_key TEXT PRIMARY KEY, deezer_id INTEGER, checked_at INTEGER NOT NULL
);
ALTER TABLE playlists ADD COLUMN custom_cover_path TEXT;
PRAGMA user_version=6;
COMMIT;
