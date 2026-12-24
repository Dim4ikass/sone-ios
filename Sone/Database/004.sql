-- Extend the source CHECK without changing IDs, cache paths or dependent rows.
CREATE TABLE tracks_v4(
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 source TEXT NOT NULL DEFAULT 'local' CHECK(source IN ('local','youtube','soundcloud','spotify','deezer')),
 file_path TEXT UNIQUE, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL,
 year INTEGER, duration_sec REAL NOT NULL, format TEXT NOT NULL, sample_rate INTEGER, bit_depth INTEGER,
 cover_path TEXT, added_at INTEGER NOT NULL DEFAULT(unixepoch()), modified TEXT NOT NULL DEFAULT '',
 external_id TEXT, source_url TEXT, cover_url TEXT, resolved_url TEXT,
 cached_path TEXT, cached_size_bytes INTEGER NOT NULL DEFAULT 0, last_accessed_at INTEGER,
 preview INTEGER NOT NULL DEFAULT 0, generic_cover INTEGER NOT NULL DEFAULT 0,
 UNIQUE(source,external_id),
 CHECK((source='local' AND file_path IS NOT NULL AND cached_path IS NULL) OR
       (source!='local' AND file_path IS NULL AND external_id IS NOT NULL AND source_url IS NOT NULL))
);
INSERT INTO tracks_v4 SELECT * FROM tracks;
UPDATE sqlite_sequence SET seq=max(seq,coalesce((SELECT seq FROM sqlite_sequence WHERE name='tracks'),0))
 WHERE name='tracks_v4';
DROP TABLE tracks;
ALTER TABLE tracks_v4 RENAME TO tracks;
CREATE INDEX track_title ON tracks(title COLLATE NOCASE);
CREATE INDEX track_artist ON tracks(artist COLLATE NOCASE);
CREATE INDEX track_album ON tracks(album COLLATE NOCASE);
CREATE INDEX track_lru ON tracks(last_accessed_at) WHERE cached_path IS NOT NULL;
CREATE TRIGGER refresh_lyrics AFTER UPDATE OF artist,title,album ON tracks
 WHEN old.artist!=new.artist OR old.title!=new.title OR old.album!=new.album
 BEGIN DELETE FROM lyrics_cache WHERE track_id=new.id; END;

ALTER TABLE playlists ADD COLUMN exclude_from_mixes INTEGER NOT NULL DEFAULT 0;
ALTER TABLE play_history ADD COLUMN source_playlist_id TEXT REFERENCES playlists ON DELETE SET NULL;
CREATE TABLE mixes(kind TEXT PRIMARY KEY, updated_at INTEGER NOT NULL, fallback INTEGER NOT NULL);
CREATE TABLE mix_tracks(kind TEXT REFERENCES mixes ON DELETE CASCADE,
 track_id INTEGER REFERENCES tracks ON DELETE CASCADE, position INTEGER NOT NULL,
 release_date TEXT, PRIMARY KEY(kind,track_id), UNIQUE(kind,position));
CREATE INDEX mix_track ON mix_tracks(track_id);
INSERT INTO settings VALUES('mix_revision',0);
CREATE TRIGGER mix_exclusion AFTER UPDATE OF exclude_from_mixes ON playlists
 WHEN old.exclude_from_mixes!=new.exclude_from_mixes
 BEGIN
  UPDATE settings SET value=value+1 WHERE key='mix_revision';
  DELETE FROM mixes;
 END;
CREATE TRIGGER mix_added AFTER INSERT ON playlist_tracks
 WHEN EXISTS(SELECT 1 FROM mixes WHERE fallback=1) OR EXISTS(
   SELECT 1 FROM playlist_tracks JOIN playlists ON id=playlist_id WHERE track_id=new.track_id AND exclude_from_mixes=1)
 BEGIN
  UPDATE settings SET value=value+1 WHERE key='mix_revision';
  DELETE FROM mixes;
 END;
CREATE TRIGGER mix_removed AFTER DELETE ON playlist_tracks
 WHEN EXISTS(SELECT 1 FROM mixes WHERE fallback=1) OR EXISTS(
   SELECT 1 FROM playlist_tracks JOIN playlists ON id=playlist_id WHERE track_id=old.track_id AND exclude_from_mixes=1)
 OR EXISTS(SELECT 1 FROM playlists WHERE id=old.playlist_id AND exclude_from_mixes=1)
 BEGIN
  UPDATE settings SET value=value+1 WHERE key='mix_revision';
  DELETE FROM mixes;
 END;
PRAGMA user_version=4;
