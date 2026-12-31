"""Builds a real database from the migrations and lets SQLite explain every query of the app.

Run by `scripts/typecheck.ps1 -Tests`. Prints "ok" and "FAIL" lines like the tests in Swift.
"""
import re
import sqlite3
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATABASE = ROOT / "Sone" / "Core" / "Database"
failures = 0


def check(is_true, name):
    global failures
    failures += not is_true
    print("ok   " if is_true else "FAIL ", name)


def queries():
    """Every constant SELECT in the code, with the interpolated parts filled in."""
    texts = {path: path.read_text(encoding="utf-8") for path in (ROOT / "Sone").rglob("*.swift")}
    columns = next(m for t in texts.values() if (m := re.search(r'static let trackColumns = """\n(.*?)\n\s*"""', t, re.S)))[1]
    for path, text in texts.items():
        for block, line in re.findall(r'"""\n(.*?)\n[ ]*"""|"((?:SELECT|WITH)\b[^"\n]*)"', text, re.S):
            sql = (block or line).strip()
            if not re.match(r"(SELECT|WITH)\b", sql) or "incoming." in sql or "sqlite_master" in sql:
                continue
            sql = re.sub(r"\\\((?:Self|LibraryDatabase)\.trackColumns\)", lambda _: columns, sql)
            if path.name == "CoverFinder.swift" and r"\(selection)" in sql:
                # Exercise both the visible IDs and the background exclusions, with the real predicate.
                predicate = re.search(r'var missingArtwork: String \{\s*"([^"]+)"', text)[1]
                for operator in ("IN", "NOT IN"):
                    yield path.name, sql.replace(r"\(Self.missingArtwork)", predicate).replace(r"\(selection)", operator)
                continue
            yield path.name, re.sub(r"\\\([^()]*(?:\([^()]*\))?[^()]*\)", "1", sql)


# Part of a query that runs often, and the indexes that its plan needs.
FREQUENT = [
    ("SELECT * FROM play_history ORDER BY started_at", ["history_time"]),
    ("max(started_at) AS last", ["history_track"]),
    ("GROUP BY t.id ORDER BY count(*) DESC,total(h.listened_sec)", ["history_time"]),
    ("count(h.track_id) AS plays, max(h.started_at) AS last_played", ["history_track"]),
    ("ORDER BY h.started_at DESC,h.id DESC LIMIT ?", ["history_time"]),
    ("SELECT playlist_id,track_id,position,added_at FROM playlist_tracks", ["sqlite_autoindex_playlist_tracks"]),
    ("SELECT coalesce(max(position),-1)+1 AS free", ["sqlite_autoindex_playlist_tracks"]),
    ("SELECT 1 FROM favorites WHERE track_id=?", ["sqlite_autoindex_favorites"]),
    ("ORDER BY t.title COLLATE NOCASE,t.id", ["track_title"]),
    ("SELECT id FROM tracks WHERE source=? AND external_id=?", ["sqlite_autoindex_tracks"]),
]


def main():
    with tempfile.TemporaryDirectory() as folder:
        db = sqlite3.connect(str(Path(folder) / "sone.db"), isolation_level=None)
        code = (DATABASE / "SQLite.swift").read_text(encoding="utf-8")
        for pragma in re.findall(r"PRAGMA (?:journal_mode|synchronous)=\w+", code):
            db.execute(pragma)
        check(db.execute("PRAGMA journal_mode").fetchone()[0] == "wal", "database: write-ahead log")
        check(db.execute("PRAGMA synchronous").fetchone()[0] == 1, "database: synchronous is NORMAL")
        for number, path in enumerate(sorted(DATABASE.glob("*.sql")), 1):
            db.executescript(path.read_text(encoding="utf-8"))
            check(db.execute("PRAGMA user_version").fetchone()[0] == number, f"database: migration {path.name}")
        # The journal of the sync makes its tables by itself, beside the schema that all versions share.
        journal = (ROOT / "Sone" / "Core" / "Sync" / "SyncJournal.swift").read_text(encoding="utf-8")
        db.executescript(re.search(r'static let schema = """\n(.*?)\n\s*"""', journal, re.S)[1])
        check(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "database: integrity")

        plans, broken, slow = [], [], []
        for name, sql in queries():
            count = max([sql.count("?")] + [int(n) for n in re.findall(r"\?(\d+)", sql)])
            for values in range(count, -1, -1):
                try:
                    rows = db.execute("EXPLAIN QUERY PLAN " + sql, ["1"] * values).fetchall()
                    break
                except sqlite3.ProgrammingError:
                    continue
                except sqlite3.OperationalError as error:
                    broken.append(f"{name}: {error}: {sql[:90]!r}")
                    rows = None
                    break
            if rows is None:
                continue
            plan = "\n".join(row[3] for row in rows)
            plans.append((sql, plan))
            # Such a part runs once for every row of the query around it.
            inner = {row[0] for row in rows if "CORRELATED" in row[3]}
            slow += [f"{name}: {row[3]}: {sql[:90]!r}" for row in rows if row[1] in inner
                     and row[3].startswith("SCAN") and "USING" not in row[3] and "VIRTUAL" not in row[3]]
        check(len(plans) > 40 and not broken, f"database: {len(plans)} queries fit the schema {broken or ''}")
        check(not slow, f"database: no part of a query reads a whole table for every row {slow or ''}")
        for part, indexes in FREQUENT:
            found = [plan for sql, plan in plans if part in sql]
            fits = found and all(any(index in plan for index in indexes) for plan in found)
            check(bool(fits), f"database: index for {' '.join(part.split())!r}" + ("" if fits else f" {found}"))
        db.close()
    sys.exit(1 if failures else 0)


main()
