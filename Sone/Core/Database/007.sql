BEGIN IMMEDIATE;
-- When a track came into a playlist or into the favorites, in milliseconds. Within one list no two times are equal, so
-- the order never depends on chance.
-- Nobody noted the time before. Rows are numbered as they were added, also after the user moved them by hand.
ALTER TABLE playlist_tracks ADD COLUMN added_at INTEGER NOT NULL DEFAULT 0;
UPDATE playlist_tracks SET added_at=o.at FROM (
 SELECT rowid AS id, 1000*(unixepoch()-count(*) OVER (PARTITION BY playlist_id)
  +row_number() OVER (PARTITION BY playlist_id ORDER BY rowid)) AS at FROM playlist_tracks
) o WHERE playlist_tracks.rowid=o.id;

-- Favorites had whole seconds. Those that share one keep their order.
CREATE TABLE favorites_v7(track_id INTEGER UNIQUE NOT NULL REFERENCES tracks ON DELETE CASCADE,
 added_at INTEGER NOT NULL DEFAULT(CAST(unixepoch('subsec')*1000 AS INTEGER)));
INSERT INTO favorites_v7(track_id,added_at)
 SELECT track_id, 1000*created_at-1+row_number() OVER (PARTITION BY created_at ORDER BY rowid) FROM favorites ORDER BY created_at,rowid;
DROP TABLE favorites;
ALTER TABLE favorites_v7 RENAME TO favorites;
PRAGMA user_version=7;
COMMIT;
