BEGIN IMMEDIATE;
-- NULL means "not measured yet". A changed file or another matched stream needs a new measurement.
ALTER TABLE tracks ADD COLUMN loudness_gain_db REAL;
CREATE TRIGGER loudness_stale AFTER UPDATE OF modified,resolved_url ON tracks
 WHEN old.loudness_gain_db IS NOT NULL AND (old.modified!=new.modified OR old.resolved_url IS NOT new.resolved_url)
 BEGIN UPDATE tracks SET loudness_gain_db=NULL WHERE id=new.id; END;

-- Keys are normalized names, so a dislike covers the same song from every source
-- and outlives the preview row that it was set on.
CREATE TABLE IF NOT EXISTS disliked_recommendations(
 entity_type TEXT NOT NULL CHECK(entity_type IN ('track','artist')),
 key TEXT NOT NULL, title TEXT NOT NULL DEFAULT '', artist TEXT NOT NULL, source_id TEXT,
 created_at INTEGER NOT NULL DEFAULT(unixepoch()), PRIMARY KEY(entity_type,key)
);

INSERT OR IGNORE INTO settings VALUES
 ('eq_enabled',0),('eq_preset','music'),('eq_preamp_db',0),('eq_bands_json','[0,0,0,0,0,0,0,0,0,0]'),
 ('normalization_enabled',0),('crossfade_secs',0),('gapless_enabled',1);
PRAGMA user_version=5;
COMMIT;
