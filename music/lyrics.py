#!/usr/bin/env python3
# [rice-recovery] Fetch lyrics for one song from lrclib.net (free, no key) for Lyrics.qml.
#   lyrics.py TITLE ARTIST [DURATION_SECONDS]
# Prints one JSON object: {"ok", "synced": LRC text or "", "plain": text or "", "instrumental", "duration"}.
# Tries an exact lookup, then a search with "feat." and remaster tags stripped, and prefers synced
# lyrics whose length is closest to DURATION. Results (including misses) are cached for a week.
# Source of truth: ~/.local/share/ii-overlay/music/lyrics.py
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://lrclib.net/api"
USER_AGENT = "ii-overlay-lyrics/1.0 (https://github.com/exbyte-dev)"
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "ii-overlay", "lyrics")
CACHE_SECONDS = 7 * 24 * 3600


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


def get(path, params):
    url = f"{API}/{path}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def clean(title):
    title = re.sub(r"\s*[\(\[](?:feat|ft|with)\.?\s[^\)\]]*[\)\]]", "", title, flags=re.I)
    title = re.sub(r"\s*[\(\[][^\)\]]*(?:remaster|version|edit|mix|live)[^\)\]]*[\)\]]", "", title, flags=re.I)
    title = re.sub(r"\s+-\s+.*(?:remaster|version|edit|mix|live).*$", "", title, flags=re.I)
    return title.strip()


def first_artist(artist):
    return re.split(r"\s*(?:,|&| x | and |feat\.?|ft\.?)\s*", artist, maxsplit=1, flags=re.I)[0].strip()


def shape(rec):
    return {
        "ok": True,
        "synced": rec.get("syncedLyrics") or "",
        "plain": rec.get("plainLyrics") or "",
        "instrumental": bool(rec.get("instrumental")),
        "duration": rec.get("duration") or 0,
        "track": rec.get("trackName") or "",
        "artist": rec.get("artistName") or "",
    }


def best(records, duration):
    def score(r):
        has_synced = 0 if r.get("syncedLyrics") else 1
        off = abs((r.get("duration") or 0) - duration) if duration else 0
        return (has_synced, off)
    records = [r for r in records if r.get("syncedLyrics") or r.get("plainLyrics") or r.get("instrumental")]
    return min(records, key=score) if records else None


def fetch(title, artist, duration):
    params = {"track_name": title, "artist_name": artist}
    if duration:
        params["duration"] = int(round(duration))
    rec = get("get", params)
    if rec and (rec.get("syncedLyrics") or rec.get("instrumental")):
        return shape(rec)
    candidates = [rec] if rec else []
    for t, a in ((clean(title), artist), (clean(title), first_artist(artist))):
        candidates += get("search", {"track_name": t, "artist_name": a}) or []
        pick = best(candidates, duration)
        if pick and pick.get("syncedLyrics"):
            return shape(pick)
    candidates += get("search", {"q": f"{clean(title)} {first_artist(artist)}"}) or []
    pick = best(candidates, duration)
    return shape(pick) if pick else {"ok": True, "synced": "", "plain": "", "instrumental": False, "duration": 0, "notFound": True}


def main(argv):
    if len(argv) < 3 or not argv[1].strip():
        out({"ok": False, "error": "usage: lyrics.py TITLE ARTIST [DURATION]"})
    title, artist = argv[1].strip(), argv[2].strip()
    try:
        duration = float(argv[3]) if len(argv) > 3 and argv[3] else 0
    except ValueError:
        duration = 0

    key = hashlib.sha1(f"{title.lower()}|{artist.lower()}".encode()).hexdigest()
    cache = os.path.join(CACHE_DIR, key + ".json")
    try:
        if time.time() - os.path.getmtime(cache) < CACHE_SECONDS:
            with open(cache) as f:
                out(json.load(f))
    except (OSError, ValueError):
        pass

    try:
        result = fetch(title, artist, duration)
    except Exception as e:  # noqa: BLE001 - network trouble: report, don't cache
        out({"ok": False, "error": str(e) or type(e).__name__})
    os.makedirs(CACHE_DIR, exist_ok=True)
    with open(cache, "w") as f:
        json.dump(result, f)
    out(result)


if __name__ == "__main__":
    main(sys.argv)
