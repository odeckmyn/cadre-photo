#!/usr/bin/env python3
"""Fill a regular Photos album with every photo of one or more recognized people.

Apple does not let third-party apps read the "People" albums, but a regular
album syncs through iCloud and any app can read it. This script reads the
Photos database (read-only) to find the photos of the given people, then asks
the Photos app (AppleScript) to add the missing ones to the album.

It only adds: Photos' AppleScript dictionary cannot remove items from an album.

Usage:
    python3 sync_album.py --person "Léa" --album "Cadre Léa"
    python3 sync_album.py --person "Léa" --album "Cadre Léa" --dry-run
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

DEFAULT_LIBRARY = Path.home() / "Pictures" / "Photos Library.photoslibrary"
ALBUM_KIND_REGULAR = 2


def log(msg: str) -> None:
    print(f"{dt.datetime.now():%Y-%m-%d %H:%M:%S} {msg}", flush=True)


def open_db(library: Path) -> sqlite3.Connection:
    db = library / "database" / "Photos.sqlite"
    if not db.exists():
        sys.exit(f"Photos database not found: {db}")
    return sqlite3.connect(f"file:{db}?mode=ro", uri=True)


def person_ids(conn: sqlite3.Connection, names: list[str]) -> list[int]:
    ids = []
    for name in names:
        rows = conn.execute(
            "SELECT Z_PK FROM ZPERSON WHERE ZFULLNAME = ? OR ZDISPLAYNAME = ?",
            (name, name),
        ).fetchall()
        if not rows:
            sys.exit(f"No person named {name!r} in Photos.")
        ids += [r[0] for r in rows]
    return ids


def photos_of(conn: sqlite3.Connection, pids: list[int]) -> set[str]:
    marks = ",".join("?" * len(pids))
    rows = conn.execute(
        f"""
        SELECT DISTINCT a.ZUUID
        FROM ZDETECTEDFACE f JOIN ZASSET a ON a.Z_PK = f.ZASSETFORFACE
        WHERE f.ZPERSONFORFACE IN ({marks})
          AND a.ZTRASHEDSTATE = 0
          AND a.ZHIDDEN = 0
          AND a.ZVISIBILITYSTATE = 0
          AND a.ZKIND = 0
        """,
        pids,
    ).fetchall()
    return {r[0] for r in rows}


def album_join_table(conn: sqlite3.Connection) -> tuple[str, str, str]:
    """The album<->asset join table is named Z_<n>ASSETS; <n> varies by macOS version."""
    for (name,) in conn.execute("SELECT name FROM sqlite_master WHERE type='table'"):
        if not re.fullmatch(r"Z_\d+ASSETS", name):
            continue
        cols = [c[1] for c in conn.execute(f"PRAGMA table_info({name})")]
        album_col = next((c for c in cols if re.fullmatch(r"Z_\d+ALBUMS", c)), None)
        asset_col = next((c for c in cols if re.fullmatch(r"Z_\d+ASSETS", c)), None)
        if album_col and asset_col:
            return name, album_col, asset_col
    sys.exit("Could not find the album/asset join table in the Photos database.")


def album_members(conn: sqlite3.Connection, title: str) -> set[str] | None:
    """UUIDs already in the album, or None when the album does not exist yet."""
    albums = conn.execute(
        "SELECT Z_PK FROM ZGENERICALBUM WHERE ZTITLE = ? AND ZKIND = ? AND ZTRASHEDSTATE = 0",
        (title, ALBUM_KIND_REGULAR),
    ).fetchall()
    if not albums:
        return None
    if len(albums) > 1:
        sys.exit(f"Several albums are named {title!r}: rename the extra ones.")
    table, album_col, asset_col = album_join_table(conn)
    rows = conn.execute(
        f"SELECT a.ZUUID FROM {table} j JOIN ZASSET a ON a.Z_PK = j.{asset_col} "
        f"WHERE j.{album_col} = ?",
        (albums[0][0],),
    ).fetchall()
    return {r[0] for r in rows}


def applescript_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def run_applescript(script: str) -> str:
    res = subprocess.run(["osascript", "-"], input=script, text=True, capture_output=True)
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip())
    return res.stdout.strip()


def ensure_album(title: str) -> None:
    run_applescript(
        f"""
        tell application "Photos"
            if not (exists album {applescript_str(title)}) then
                make new album named {applescript_str(title)}
            end if
        end tell
        """
    )


def add_to_album(title: str, uuids: list[str], batch: int) -> int:
    added = 0
    for i in range(0, len(uuids), batch):
        chunk = uuids[i : i + batch]
        items = ", ".join(f'media item id "{u}/L0/001"' for u in chunk)
        try:
            run_applescript(
                f"""
                tell application "Photos"
                    add {{{items}}} to album {applescript_str(title)}
                end tell
                """
            )
            added += len(chunk)
        except RuntimeError as err:
            # One unknown id fails the whole batch: retry it one photo at a time.
            log(f"batch failed ({err}); retrying one by one")
            for u in chunk:
                try:
                    run_applescript(
                        f'tell application "Photos" to add {{media item id "{u}/L0/001"}} '
                        f"to album {applescript_str(title)}"
                    )
                    added += 1
                except RuntimeError as e:
                    log(f"skip {u}: {e}")
        log(f"added {added}/{len(uuids)}")
    return added


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--person", action="append", required=True, help="Name in People (repeatable)")
    p.add_argument("--album", required=True, help="Regular album to fill")
    p.add_argument("--library", type=Path, default=DEFAULT_LIBRARY)
    # Photos (macOS 27) asks for confirmation when one command touches more than ~50 photos.
    p.add_argument("--batch", type=int, default=50)
    p.add_argument("--dry-run", action="store_true", help="Only print what would be added")
    args = p.parse_args()

    conn = open_db(args.library)
    wanted = photos_of(conn, person_ids(conn, args.person))
    present = album_members(conn, args.album)
    conn.close()

    missing = sorted(wanted - (present or set()))
    log(
        f"{len(wanted)} photos of {', '.join(args.person)}; "
        f"album {args.album!r}: {'absent' if present is None else len(present)}; "
        f"to add: {len(missing)}"
    )
    if args.dry_run:
        return

    # Always talks to Photos, even with nothing to add: it opens Photos (which keeps
    # iCloud sync and face analysis going) and shows at once if permission is missing.
    ensure_album(args.album)
    if missing:
        add_to_album(args.album, missing, args.batch)
    log("done")


if __name__ == "__main__":
    main()
