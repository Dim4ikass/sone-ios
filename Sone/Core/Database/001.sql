BEGIN IMMEDIATE;
CREATE TABLE library_folders(id INTEGER PRIMARY KEY, path TEXT UNIQUE NOT NULL);
CREATE TABLE tracks(
 id INTEGER PRIMARY KEY AUTOINCREMENT, source TEXT NOT NULL DEFAULT 'local' CHECK(source='local'),
 file_path TEXT UNIQUE NOT NULL, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL,
 year INTEGER, duration_sec REAL NOT NULL, format TEXT NOT NULL, sample_rate INTEGER, bit_depth INTEGER,
 cover_path TEXT, added_at INTEGER NOT NULL DEFAULT(unixepoch()), modified TEXT NOT NULL
);
CREATE INDEX track_title ON tracks(title COLLATE NOCASE);
CREATE INDEX track_artist ON tracks(artist COLLATE NOCASE);
CREATE INDEX track_album ON tracks(album COLLATE NOCASE);
CREATE TABLE folder_tracks(folder_id INTEGER REFERENCES library_folders ON DELETE CASCADE,
 track_id INTEGER REFERENCES tracks ON DELETE CASCADE, PRIMARY KEY(folder_id,track_id));
CREATE INDEX folder_track ON folder_tracks(track_id);
CREATE TABLE favorites(track_id INTEGER UNIQUE NOT NULL REFERENCES tracks ON DELETE CASCADE,
 created_at INTEGER NOT NULL DEFAULT(unixepoch()));
CREATE TABLE folders(id TEXT PRIMARY KEY, title TEXT NOT NULL);
CREATE TABLE playlists(id TEXT PRIMARY KEY, title TEXT NOT NULL, folder_id TEXT REFERENCES folders ON DELETE SET NULL);
CREATE TABLE playlist_tracks(playlist_id TEXT REFERENCES playlists ON DELETE CASCADE,
 track_id INTEGER REFERENCES tracks ON DELETE CASCADE, position INTEGER NOT NULL,
 PRIMARY KEY(playlist_id,track_id), UNIQUE(playlist_id,position));
CREATE INDEX playlist_track ON playlist_tracks(track_id);
CREATE TABLE saved(kind TEXT NOT NULL,id TEXT NOT NULL,PRIMARY KEY(kind,id));
CREATE TABLE play_history(id INTEGER PRIMARY KEY,track_id INTEGER REFERENCES tracks ON DELETE SET NULL,
 started_at INTEGER NOT NULL, listened_sec REAL NOT NULL CHECK(listened_sec>0));
CREATE INDEX history_time ON play_history(started_at);
CREATE INDEX history_track ON play_history(track_id);
PRAGMA user_version=1;
COMMIT;
