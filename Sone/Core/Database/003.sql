BEGIN IMMEDIATE;
ALTER TABLE tracks RENAME COLUMN youtube_url TO resolved_url;
ALTER TABLE tracks ADD COLUMN generic_cover INTEGER NOT NULL DEFAULT 0;
UPDATE tracks SET generic_cover=1 WHERE source='spotify' AND
 (cover_url IS NULL OR cover_url LIKE '%/ab67706%' OR cover_url IN
 (SELECT cover_url FROM tracks WHERE source='spotify' AND album=title GROUP BY cover_url HAVING count(*)>1));
ALTER TABLE playlists ADD COLUMN source_url TEXT;
ALTER TABLE playlists ADD COLUMN legacy INTEGER NOT NULL DEFAULT 0;
UPDATE playlists SET legacy=1 WHERE folder_id IS NULL;
CREATE UNIQUE INDEX playlist_source ON playlists(source_url);
PRAGMA user_version=3;
COMMIT;
