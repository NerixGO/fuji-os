#!/usr/bin/env python3
"""Claude Code activity from its local session logs (~/.claude/projects/*/*.jsonl).
Prints JSON: {"messages", "sessions", "outputTokens", "inputTokens", "models": {model: messages}}
for today, plus "week": [{"date": "YYYY-MM-DD", "messages": n}] for the last 7 days (oldest first).

The logs only grow, so each run reads just the new part of each file: per-day totals and how far
each file was read are kept in ~/.cache/fuji/agentstats.json (a run is then milliseconds, not a
re-read of 100+ MB every minute).
"""
import datetime as dt
import glob
import json
import os

CACHE = os.path.expanduser("~/.cache/fuji/agentstats.json")
today = dt.date.today()
days = [today - dt.timedelta(days=i) for i in range(6, -1, -1)]
week_start = dt.datetime.combine(days[0], dt.time()).astimezone().timestamp()
keep = {d.isoformat() for d in days}

try:
    with open(CACHE) as f:
        cache = json.load(f)
    if cache.get("v") != 2:
        raise ValueError
except (OSError, ValueError):
    cache = {"v": 2, "files": {}}


def new_day():
    return {"messages": 0, "outputTokens": 0, "inputTokens": 0, "models": {}, "sessions": []}


for path in glob.glob(os.path.expanduser("~/.claude/projects/*/*.jsonl")):
    try:
        st = os.stat(path)
    except OSError:
        continue
    if st.st_mtime < week_start:
        cache["files"].pop(path, None)
        continue
    entry = cache["files"].get(path)
    if not entry or entry.get("ino") != st.st_ino or st.st_size < entry.get("offset", 0):
        entry = {"ino": st.st_ino, "offset": 0, "last": [], "days": {}}  # new or rewritten file
    if st.st_size == entry["offset"]:
        cache["files"][path] = entry
        continue
    recent = list(entry["last"])  # ids of the latest messages (one message is logged in several chunks)
    with open(path, "rb") as f:
        f.seek(entry["offset"])
        data = f.read()
    end = data.rfind(b"\n") + 1  # only whole lines; a half-written last line is read next time
    for raw in data[:end].splitlines():
        if b'"assistant"' not in raw:
            continue
        try:
            e = json.loads(raw)
        except ValueError:
            continue
        if e.get("type") != "assistant":
            continue
        msg = e.get("message", {})
        model = msg.get("model", "unknown")
        if model.startswith("<"):  # "<synthetic>": placeholders Claude Code writes itself, not replies
            continue
        key = msg.get("id") or e.get("uuid")
        if key in recent:
            continue
        recent = (recent + [key])[-50:]
        try:
            ts = dt.datetime.fromisoformat(e.get("timestamp", "").replace("Z", "+00:00")).timestamp()
        except ValueError:
            continue
        if ts < week_start:
            continue
        day = dt.datetime.fromtimestamp(ts).date().isoformat()
        d = entry["days"].setdefault(day, new_day())
        u = msg.get("usage", {})
        d["messages"] += 1
        d["outputTokens"] += u.get("output_tokens", 0)
        d["inputTokens"] += u.get("input_tokens", 0) + u.get("cache_creation_input_tokens", 0) + u.get("cache_read_input_tokens", 0)
        d["models"][model] = d["models"].get(model, 0) + 1
        sid = e.get("sessionId")
        if sid and sid not in d["sessions"]:
            d["sessions"].append(sid)
    entry["offset"] += end
    entry["last"] = recent
    entry["days"] = {k: v for k, v in entry["days"].items() if k in keep}
    cache["files"][path] = entry

# Add the files up
stats = {"messages": 0, "sessions": 0, "outputTokens": 0, "inputTokens": 0, "models": {}}
per_day = {d.isoformat(): 0 for d in days}
sessions = set()
for entry in cache["files"].values():
    for day, d in entry["days"].items():
        if day in per_day:
            per_day[day] += d["messages"]
        if day == today.isoformat():
            for k in ("messages", "outputTokens", "inputTokens"):
                stats[k] += d[k]
            for m, n in d["models"].items():
                stats["models"][m] = stats["models"].get(m, 0) + n
            sessions.update(d["sessions"])
stats["sessions"] = len(sessions)
stats["week"] = [{"date": d, "messages": n} for d, n in per_day.items()]

os.makedirs(os.path.dirname(CACHE), exist_ok=True)
tmp = CACHE + ".tmp"
with open(tmp, "w") as f:
    json.dump(cache, f)
os.replace(tmp, CACHE)
print(json.dumps(stats))
