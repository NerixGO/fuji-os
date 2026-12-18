#!/usr/bin/env python3
"""Look up radio stations ahead of time, for the built-in player (MusicPlayer.qml).

  stations.py '<json: [{label, query, chosen?}]>'
  → one JSON line per station: {"label", "id", "title", "thumb", "url", "options": [{id, title}]}

For each station: the first YouTube *live* stream for its search, and that stream's direct
address (valid a few hours), so pressing the station later starts it in ~3 s.
"""
import json
import subprocess
import sys


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=40).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


for st in json.loads(sys.argv[1]):
    entries = []
    for line in run("yt-dlp", "--flat-playlist", "-j", "--no-warnings", "ytsearch8:" + st["query"]).splitlines():
        try:
            entries.append(json.loads(line))
        except ValueError:
            pass
    lives = [e for e in entries if e.get("live_status") == "is_live" or not e.get("duration")]
    # the stream picked with ⏭ while it's still on air, else the first live one
    live = next((e for e in lives if e["id"] == st.get("chosen")), None) or (lives[0] if lives else None)
    if not live:
        continue
    url = run("yt-dlp", "-g", "-f", "bestaudio/worst", "--no-warnings", "https://www.youtube.com/watch?v=" + live["id"]).strip().split("\n")[0]
    thumbs = live.get("thumbnails") or []
    print(json.dumps({"label": st["label"], "id": live["id"], "title": live.get("title", ""),
                      "thumb": thumbs[-1]["url"] if thumbs else "", "url": url if url.startswith("http") else "",
                      "options": [{"id": e["id"], "title": e.get("title", "")} for e in lives]}), flush=True)
