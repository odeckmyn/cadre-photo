#!/usr/bin/env python3
"""Export a random set of photos from a Photos album into an iCloud Drive folder.

The iPad app reads that folder instead of the iCloud Photos library, so the iPad
does not need iCloud Photos (which does not fit on a 64 GB iPad).

Each run writes a new set:

    iCloud Drive/CadrePhoto/<set id>/001.jpg … 050.jpg + manifest.json

The manifest gives, for each photo, its date, place (city from the reverse
geocoding Photos already did), pixel size and "focus": the centre of the faces of
--person, so the iPad can crop around them.

The set is written under a "_staging-…" name and renamed when complete, so the iPad
never sees half a set. Older sets beyond --keep are deleted. Photos shown in the
last 7 sets are avoided when the album is big enough.

Usage:
    python3 export_daily.py --album "Cadre Léa" --person "Léa"
    python3 export_daily.py --album "Cadre Léa" --count 5 --dry-run
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import plistlib
import random
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import sync_album as photos

DEFAULT_DEST = Path.home() / "Library" / "Mobile Documents" / "com~apple~CloudDocs" / "CadrePhoto"
HISTORY = Path.home() / "Library" / "Application Support" / "CadrePhoto" / "history.json"
HISTORY_SETS = 7
APPLE_EPOCH = 978307200  # 2001-01-01 in Unix time


def album_photos(conn, title: str) -> dict[str, dt.datetime | None]:
    """Photos (not videos) of a regular album: UUID -> creation date (UTC)."""
    album = conn.execute(
        "SELECT Z_PK FROM ZGENERICALBUM WHERE ZTITLE = ? AND ZKIND = ? AND ZTRASHEDSTATE = 0",
        (title, photos.ALBUM_KIND_REGULAR),
    ).fetchone()
    if not album:
        sys.exit(f"No album named {title!r} in Photos.")
    table, album_col, asset_col = photos.album_join_table(conn)
    rows = conn.execute(
        f"""
        SELECT a.ZUUID, a.ZDATECREATED
        FROM {table} j JOIN ZASSET a ON a.Z_PK = j.{asset_col}
        WHERE j.{album_col} = ? AND a.ZKIND = 0 AND a.ZTRASHEDSTATE = 0
        """,
        (album[0],),
    ).fetchall()
    return {
        uuid: dt.datetime.fromtimestamp(created + APPLE_EPOCH, dt.timezone.utc) if created else None
        for uuid, created in rows
    }


def place_from_revgeo(blob: bytes, home_country: str) -> str | None:
    """City from Photos' reverse geocoding (an NSKeyedArchiver plist), with the
    country when it is not `home_country`."""
    archive = plistlib.loads(blob)
    objects = archive["$objects"]

    def deref(value):
        value = objects[value.data] if isinstance(value, plistlib.UID) else value
        return None if value == "$null" else value

    root = deref(archive["$top"]["root"])
    address = deref(root.get("postalAddress")) if isinstance(root, dict) else None
    if not isinstance(address, dict):
        return None
    city = next((deref(address.get(k)) for k in ("_city", "_subAdministrativeArea", "_state")
                 if deref(address.get(k))), None)
    country = deref(address.get("_country"))
    if (deref(address.get("_ISOCountryCode")) or "").upper() == home_country.upper():
        return city
    return ", ".join(x for x in (city, country) if x) or None


def place_of(conn, uuid: str, home_country: str) -> str | None:
    row = conn.execute(
        """
        SELECT aa.ZREVERSELOCATIONDATA, aa.ZREVERSELOCATIONDATAISVALID, m.ZTITLE
        FROM ZASSET a
        LEFT JOIN ZADDITIONALASSETATTRIBUTES aa ON aa.ZASSET = a.Z_PK
        LEFT JOIN ZMOMENT m ON m.Z_PK = a.ZMOMENT
        WHERE a.ZUUID = ?
        """,
        (uuid,),
    ).fetchone()
    if not row:
        return None
    blob, valid, moment_title = row
    if blob and valid:
        try:
            place = place_from_revgeo(blob, home_country)
            if place:
                return place
        except Exception as err:  # an unexpected archive format must not stop the export
            photos.log(f"place unreadable for {uuid}: {err}")
    return moment_title or None


def focus_of(conn, uuid: str, person_ids: list[int]) -> dict | None:
    """Centre of the person's faces (any face if none is theirs), weighted by face size.
    Normalised, origin top left (Photos stores y from the bottom)."""
    rows = conn.execute(
        """
        SELECT f.ZCENTERX, f.ZCENTERY, f.ZSIZE, f.ZPERSONFORFACE
        FROM ZDETECTEDFACE f JOIN ZASSET a ON a.Z_PK = f.ZASSETFORFACE
        WHERE a.ZUUID = ? AND f.ZSIZE > 0
        """,
        (uuid,),
    ).fetchall()
    faces = [r for r in rows if r[3] in person_ids] or rows
    weight = sum(r[2] for r in faces)
    if not weight:
        return None
    x = sum(r[0] * r[2] for r in faces) / weight
    y = 1 - sum(r[1] * r[2] for r in faces) / weight
    return {"x": round(x, 3), "y": round(y, 3)}


def pixel_size(image: Path) -> tuple[int, int] | None:
    res = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(image)],
                         capture_output=True, text=True)
    values = [int(line.split(":")[1]) for line in res.stdout.splitlines() if "pixel" in line]
    return (values[0], values[1]) if len(values) == 2 else None


def load_history() -> dict[str, list[str]]:
    try:
        return json.loads(HISTORY.read_text())
    except (OSError, ValueError):
        return {}


def save_history(history: dict[str, list[str]]) -> None:
    kept = sorted(history)[-HISTORY_SETS:]
    HISTORY.parent.mkdir(parents=True, exist_ok=True)
    HISTORY.write_text(json.dumps({k: history[k] for k in kept}))


def export_one(uuid: str, folder: Path) -> Path | None:
    """Asks Photos to export one photo (downloading it from iCloud if needed)."""
    folder.mkdir(parents=True, exist_ok=True)
    try:
        photos.run_applescript(
            f"""
            with timeout of 300 seconds
                tell application "Photos" to export {{media item id "{uuid}/L0/001"}} to POSIX file "{folder}"
            end timeout
            """
        )
    except RuntimeError as err:
        photos.log(f"export failed for {uuid}: {err}")
        return None
    files = [f for f in folder.iterdir() if not f.name.startswith(".")]
    return files[0] if files else None


def resize(src: Path, dst: Path, size: int) -> bool:
    res = subprocess.run(
        ["sips", "-Z", str(size), "-s", "format", "jpeg", "-s", "formatOptions", "85", str(src), "--out", str(dst)],
        capture_output=True, text=True,
    )
    if res.returncode != 0:
        photos.log(f"resize failed for {src.name}: {res.stderr.strip()}")
    return res.returncode == 0 and dst.exists()


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--album", required=True, help="Album to draw from")
    p.add_argument("--person", action="append", default=[],
                   help="Person whose faces the iPad keeps in frame (repeatable)")
    p.add_argument("--home-country", default="FR", help="ISO code: places there show no country")
    p.add_argument("--count", type=int, default=50, help="Photos per set")
    p.add_argument("--size", type=int, default=2160, help="Longest side in pixels")
    p.add_argument("--dest", type=Path, default=DEFAULT_DEST, help="Folder read by the iPad")
    p.add_argument("--keep", type=int, default=2, help="Sets kept in the folder")
    p.add_argument("--library", type=Path, default=photos.DEFAULT_LIBRARY)
    p.add_argument("--dry-run", action="store_true", help="Only print the draw")
    args = p.parse_args()

    conn = photos.open_db(args.library)
    candidates = album_photos(conn, args.album)
    focus_ids = photos.person_ids(conn, args.person) if args.person else []
    if not candidates:
        sys.exit(f"Album {args.album!r} has no photos.")

    history = load_history()
    recent = {u for uuids in history.values() for u in uuids}
    shuffled = random.sample(sorted(candidates), len(candidates))
    pool = [u for u in shuffled if u not in recent] + [u for u in shuffled if u in recent]
    photos.log(f"album {args.album!r}: {len(candidates)} photos, {len(recent & set(candidates))} shown recently")
    if args.dry_run:
        photos.log(f"would export: {pool[:args.count]}")
        return

    set_id = dt.datetime.now().strftime("%Y-%m-%dT%H%M%S")
    args.dest.mkdir(parents=True, exist_ok=True)
    staging = args.dest / f"_staging-{set_id}"
    shutil.rmtree(staging, ignore_errors=True)
    staging.mkdir()

    entries, used = [], []
    with tempfile.TemporaryDirectory() as tmp:
        for uuid in pool:
            if len(entries) >= args.count:
                break
            exported = export_one(uuid, Path(tmp) / uuid)
            if not exported:
                continue
            name = f"{len(entries) + 1:03d}.jpg"
            if not resize(exported, staging / name, args.size):
                continue
            date = candidates[uuid]
            entry = {"file": name, "date": date.strftime("%Y-%m-%dT%H:%M:%SZ") if date else None,
                     "place": place_of(conn, uuid, args.home_country),
                     "focus": focus_of(conn, uuid, focus_ids)}
            size = pixel_size(staging / name)
            if size:
                entry["width"], entry["height"] = size
            entries.append(entry)
            used.append(uuid)
            if len(entries) % 10 == 0:
                photos.log(f"exported {len(entries)}/{args.count}")

    conn.close()
    if not entries:
        shutil.rmtree(staging, ignore_errors=True)
        sys.exit("No photo could be exported.")

    # The manifest is written last, then the folder renamed: the iPad only reads complete sets.
    manifest = {"id": set_id, "created": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "photos": entries}
    (staging / "manifest.json").write_text(json.dumps(manifest, indent=1))
    staging.rename(args.dest / set_id)

    sets = sorted(d for d in args.dest.iterdir() if d.is_dir() and d.name[:1].isdigit())
    for old in sets[:-args.keep]:
        shutil.rmtree(old, ignore_errors=True)
    for stale in args.dest.glob("_staging-*"):
        shutil.rmtree(stale, ignore_errors=True)

    history[set_id] = used
    save_history(history)
    photos.log(f"set {set_id}: {len(entries)} photos in {args.dest}")


if __name__ == "__main__":
    main()
