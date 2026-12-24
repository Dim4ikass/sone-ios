-- Rebuild the table because v1 has CHECK(source='local') and a required file_path.
CREATE TABLE tracks_v2(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 source TEXT NOT NULL DEFAULT 'local' CHECK(source IN ('local','youtube','soundcloud','spotify')),
 file_path TEXT UNIQUE, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL,
 year INTEGER, duration_sec REAL NOT NULL, format TEXT NOT NULL, sample_rate INTEGER, bit_depth INTEGER,
 cover_path TEXT, added_at INTEGER NOT NULL DEFAULT(unixepoch()), modified TEXT NOT NULL DEFAULT '',
 external_id TEXT, source_url TEXT, cover_url TEXT, youtube_url TEXT,
 cached_path TEXT, cached_size_bytes INTEGER NOT NULL DEFAULT 0, last_accessed_at INTEGER,
 preview INTEGER NOT NULL DEFAULT 0,
 UNIQUE(source,external_id),
 CHECK((source='local' AND file_path IS NOT NULL AND cached_path IS NULL) OR
       (source!='local' AND file_path IS NULL AND external_id IS NOT NULL AND source_url IS NOT NULL))
);
INSERT INTO tracks_v2(id,source,file_path,title,artist,album,year,duration_sec,format,sample_rate,bit_depth,cover_path,added_at,modified)
 SELECT id,source,file_path,title,artist,album,year,duration_sec,format,sample_rate,bit_depth,cover_path,added_at,modified FROM tracks;
UPDATE sqlite_sequence SET seq=max(seq,coalesce((SELECT seq FROM sqlite_sequence WHERE name='tracks'),0))
 WHERE name='tracks_v2';
DROP TABLE tracks;
ALTER TABLE tracks_v2 RENAME TO tracks;
CREATE INDEX track_title ON tracks(title COLLATE NOCASE);
CREATE INDEX track_artist ON tracks(artist COLLATE NOCASE);
CREATE INDEX track_album ON tracks(album COLLATE NOCASE);
CREATE INDEX track_lru ON tracks(last_accessed_at) WHERE cached_path IS NOT NULL;

CREATE TABLE lyrics_cache(
 track_id INTEGER PRIMARY KEY REFERENCES tracks ON DELETE CASCADE,
 synced_lrc TEXT, plain_text TEXT, source TEXT NOT NULL, updated_at INTEGER NOT NULL DEFAULT(unixepoch())
);
CREATE TRIGGER refresh_lyrics AFTER UPDATE OF artist,title,album ON tracks
 WHEN old.artist!=new.artist OR old.title!=new.title OR old.album!=new.album
 BEGIN DELETE FROM lyrics_cache WHERE track_id=new.id; END;
CREATE TABLE settings(key TEXT PRIMARY KEY, value INTEGER NOT NULL);
INSERT INTO settings VALUES('cache_limit_bytes',2147483648);
PRAGMA user_version=2;
