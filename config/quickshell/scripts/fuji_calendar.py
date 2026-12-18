#!/usr/bin/env python3
"""Calendar helper for the Fuji bar: a local calendar plus any online calendars, merged.

Sources
- Local (always there, works offline): events you add in the panel, stored in
  ~/.local/share/fuji/calendar/local.json. Repeats: daily / weekly / monthly / yearly.
- Subscriptions (read-only): any iCal / ICS link: Google Calendar's secret address, Outlook /
  Microsoft 365 "published calendar", iCloud public calendars, Proton, Nextcloud, Fastmail,
  holiday calendars… Listed in ~/.config/fuji/calendars.json; the last good copy is used offline.
- Synced folders (editable, offline): calendars that vdirsyncer keeps in sync with Google /
  iCloud / Nextcloud / any CalDAV account (see vdir.py). Changes are synced in the background.
- Google (optional, editable): sign in with your own OAuth client (see gcal.py), then Google
  events can be added / edited / deleted from the panel.

Commands (all print JSON):
  sources                                  the calendars, their colors and whether they're on
  events <from> <to>                       {"events": [...], "warnings": [...]}, dates YYYY-MM-DD inclusive
  add <json>                               {"title","date","allDay","start","end","importance","repeat","location","target"}
                                           target: "local" (default), "google" (signed in) or
                                           "google-web" (opens Google's pre-filled new-event page)
  update <source> <calendarId> <id> <json>
  delete <source> <calendarId> <id>
  subscribe <url> [name]                   check and add an ICS link
  unsubscribe <id>
  toggle <id> <on|off>                     show / hide a calendar ("local", "google" or a subscription id)
  import <file.ics>                        copy the events of an .ics file into the local calendar
  sync                                     run vdirsyncer now
  auth | signout                           Google sign-in (needs gcal/client_secret.json)
"""
import datetime as dt
import json
import os
import re
import secrets
import sys
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcal  # noqa: E402  (Google API + the iCal parser)
import vdir  # noqa: E402  (calendar folders kept in sync by vdirsyncer)

HOME = os.path.expanduser("~")
LOCAL_FILE = f"{HOME}/.local/share/fuji/calendar/local.json"
SOURCES_FILE = f"{HOME}/.config/fuji/calendars.json"
CACHE_DIR = f"{HOME}/.cache/fuji/calendars"
PALETTE = ["#7aa2f7", "#bb9af7", "#f7768e", "#e0af68", "#9ece6a", "#7dcfff", "#ff9e64", "#c0caf5"]


class Result(Exception):
    """gcal.py's done() / fail() print and exit; here they raise so several sources can be merged."""

    def __init__(self, value, error=False):
        super().__init__(value)
        self.value, self.error = value, error


def _done(obj):
    raise Result(obj)


def _fail(message, code="error"):
    raise Result({"error": code, "message": message}, error=True)


def call(fn, *args):
    old = gcal.done, gcal.fail
    gcal.done, gcal.fail = _done, _fail
    try:
        fn(*args)
        return None
    except Result as r:
        return r.value
    finally:
        gcal.done, gcal.fail = old


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


def err(message, code="error"):
    print(json.dumps({"error": code, "message": message}))
    sys.exit(1)


def write_json(path, obj, private=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600 if private else 0o644)
    with os.fdopen(fd, "w") as f:
        json.dump(obj, f, indent=2)
    os.replace(tmp, path)


# ---------------------------------------------------------------- sources

def load_sources():
    try:
        with open(SOURCES_FILE) as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    data.setdefault("local", {"enabled": True})
    data.setdefault("google", {"enabled": True})
    data.setdefault("vdir", {})
    subs = data.setdefault("subscriptions", [])
    # Older setup: secret Google iCal addresses in gcal/ical_urls → subscriptions
    if not data.get("migrated"):
        for url in gcal.ical_urls():
            if not any(s["url"] == url for s in subs):
                subs.append({"id": secrets.token_hex(4), "name": "Google Calendar", "url": url,
                             "color": PALETTE[len(subs) % len(PALETTE)], "enabled": True})
        data["migrated"] = True
        write_json(SOURCES_FILE, data, private=True)
    return data


def google_connected():
    return os.path.exists(gcal.TOKEN_FILE)


def sources_info(data):
    return {
        "local": {"enabled": data["local"].get("enabled", True), "count": len(load_local())},
        "google": {"enabled": data["google"].get("enabled", True), "connected": google_connected(),
                   "client": os.path.exists(gcal.CLIENT_FILE)},
        "subscriptions": [{k: s.get(k) for k in ("id", "name", "url", "color", "enabled")} for s in data["subscriptions"]],
        "vdir": {"installed": vdir.installed(), "configured": os.path.exists(vdir.CONFIG), "lastSync": vdir.last_sync(), "lastError": "" if vdir.last_state().get("ok", True) else vdir.last_state().get("message", ""),
                 "calendars": [dict(c, enabled=data["vdir"].get(c["id"], True)) for c in vdir.collections()]},
        "googleFeed": any("calendar.google.com" in s["url"] for s in data["subscriptions"]),
    }


# ---------------------------------------------------------------- local calendar

def load_local():
    try:
        with open(LOCAL_FILE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return []


def save_local(events):
    write_json(LOCAL_FILE, events)


RRULE_OK = re.compile(r"^FREQ=(DAILY|WEEKLY|MONTHLY|YEARLY)(;(INTERVAL=\d{1,3}|COUNT=\d{1,4}|UNTIL=\d{8}(T\d{6}Z)?|"
                      r"BYDAY=[-+]?\d?(MO|TU|WE|TH|FR|SA|SU)(,[-+]?\d?(MO|TU|WE|TH|FR|SA|SU))*|BYMONTHDAY=-?\d{1,2}|WKST=MO))*$")


TAG_LINE = re.compile(r"^\s*(#[^\s#,]+\s*)+$")


def clean_tags(tags):
    """["#Exam", "work", "exam"] → ["Exam", "work"] (no spaces / commas / #, case-insensitive unique)"""
    out, seen = [], set()
    for t in tags or []:
        t = re.sub(r"[\s,#]+", "", str(t))[:30]
        if t and t.lower() not in seen:
            seen.add(t.lower())
            out.append(t)
    return out[:12]


def split_tags(description):
    """Notes ending in a "#exam #work" line → (notes without it, ["exam", "work"])"""
    lines = (description or "").rstrip().split("\n")
    if lines and TAG_LINE.match(lines[-1]):
        return "\n".join(lines[:-1]).rstrip(), [t for t in lines[-1].split() if t.startswith("#")]
    return (description or "").rstrip(), []


def with_tag_line(description, tags):
    """Tags also go at the end of the notes, so calendars that drop CATEGORIES (Google) keep them."""
    description = split_tags(description)[0]
    if not tags:
        return description
    return (description + "\n\n" if description else "") + " ".join("#" + t for t in tags)


def clean_reminders(values):
    """Minutes before the start (negative = after, e.g. -540 = 9:00 on an all-day event's day)."""
    out = []
    for v in values or []:
        try:
            m = int(v)
        except (TypeError, ValueError):
            continue
        if -1440 <= m <= 40320 and m not in out:
            out.append(m)
    return sorted(out)[:6]


def rule_of(fields):
    """The event's repeat rule (RRULE value without "RRULE:"), from the editor's "rrule" or the old "repeat"."""
    r = (fields.get("rrule") or "").strip().upper()
    if r.startswith("RRULE:"):
        r = r[6:]
    if r and RRULE_OK.match(r):
        return r
    rep_ = fields.get("repeat", "none")
    return "FREQ=" + rep_.upper() if rep_ in ("daily", "weekly", "monthly", "yearly") else ""


def local_fields(fields, event_id=None):
    """Panel form fields → a stored local event."""
    day = dt.date.fromisoformat(fields["date"])
    ev = {"id": event_id or secrets.token_hex(8), "title": fields.get("title", "").strip() or "(no title)",
          "location": fields.get("location", "") or "", "importance": fields.get("importance", "normal"),
          "repeat": fields.get("repeat", "none") if fields.get("repeat") in ("daily", "weekly", "monthly", "yearly") else "none",
          "allDay": bool(fields.get("allDay")), "description": split_tags(fields.get("description", "") or "")[0],
          "tags": clean_tags(fields.get("tags")), "reminders": clean_reminders(fields.get("reminders"))}
    rule = rule_of(fields)
    if rule:
        ev["rrule"] = rule
        ev["repeat"] = re.match(r"FREQ=(\w+)", rule).group(1).lower()
    if ev["allDay"]:
        ev["start"], ev["end"] = day.isoformat(), (day + dt.timedelta(days=1)).isoformat()
    else:
        start = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("start") or "09:00")).astimezone()
        end = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("end") or "10:00")).astimezone()
        if end <= start:
            end = start + dt.timedelta(hours=1)
        ev["start"], ev["end"] = start.isoformat(), end.isoformat()
    return ev


def shift(start, repeat, n):
    """The n-th repeat of a start date / datetime (months and years clamp to the month's last day)."""
    if repeat == "daily":
        return start + dt.timedelta(days=n)
    if repeat == "weekly":
        return start + dt.timedelta(weeks=n)
    months = n * (12 if repeat == "yearly" else 1)
    y, m = divmod(start.month - 1 + months, 12)
    y, m = start.year + y, m + 1
    import calendar as _cal
    return start.replace(year=y, month=m, day=min(start.day, _cal.monthrange(y, m)[1]))


def local_events(win_start, win_end):
    res = []
    for ev in load_local():
        all_day = ev.get("allDay", False)
        parse = (lambda s: dt.datetime.fromisoformat(s).replace(tzinfo=win_start.tzinfo)) if all_day else \
            (lambda s: dt.datetime.fromisoformat(s).astimezone())
        start, end = parse(ev["start"]), parse(ev["end"])
        length = end - start
        repeat = ev.get("repeat", "none")
        occurrences = [start]
        if ev.get("rrule"):
            from dateutil.rrule import rrulestr
            try:
                if all_day:
                    rule = rrulestr(ev["rrule"], dtstart=start.replace(tzinfo=None))
                    lo, hi = (win_start - length).replace(tzinfo=None), win_end.replace(tzinfo=None)
                    occurrences = [o.replace(tzinfo=win_start.tzinfo) for o in rule.between(lo - dt.timedelta(days=1), hi, inc=True)]
                else:
                    rule = rrulestr(ev["rrule"], dtstart=start)
                    occurrences = rule.between(win_start - length - dt.timedelta(days=1), win_end, inc=True)
            except (ValueError, TypeError):
                occurrences = [start]
        elif repeat != "none":
            occurrences, n = [], 0
            while n < 5000:
                s = shift(start, repeat, n)
                if s >= win_end:
                    break
                if s + length > win_start:
                    occurrences.append(s)
                n += 1
        for s in occurrences:
            e = s + length
            if e <= win_start or s >= win_end:
                continue
            res.append({"id": ev["id"], "source": "local", "calendarId": "local", "calendar": "This computer",
                        "title": ev.get("title", ""), "location": ev.get("location", ""), "description": ev.get("description", ""),
                        "rrule": ev.get("rrule") or ("FREQ=" + repeat.upper() if repeat != "none" else ""),
                        "seriesStart": ev["start"],
                        "allDay": all_day,
                        "start": s.date().isoformat() if all_day else s.isoformat(),
                        "end": e.date().isoformat() if all_day else e.isoformat(),
                        "importance": ev.get("importance", "normal"), "repeat": repeat,
                        "tags": ev.get("tags", []), "reminders": ev.get("reminders", []),
                        "editable": True})
    return res


# ---------------------------------------------------------------- subscriptions (ICS)

def fetch(url, sub_id):
    os.makedirs(CACHE_DIR, exist_ok=True)
    cache = os.path.join(CACHE_DIR, sub_id + ".ics")
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Fuji-Calendar/1.0"})
        with urllib.request.urlopen(req, timeout=15) as r:
            text = r.read().decode("utf-8", errors="replace")
        if "BEGIN:VCALENDAR" not in text:
            raise ValueError("not a calendar feed")
        with open(cache, "w") as f:
            f.write(text)
        return text, False
    except (urllib.error.URLError, ValueError, OSError, TimeoutError):
        if os.path.exists(cache):
            with open(cache) as f:
                return f.read(), True  # offline: last good copy
        raise


def expand_ics(text, win_start, win_end, sub):
    """ICS text → event dicts in the window (repeats, exceptions, moved occurrences)."""
    from dateutil.rrule import rrulestr

    local = win_start.tzinfo
    name, events = gcal.parse_ics(text)
    m = re.search(r"/calendar/ical/([^/]+)/", sub.get("url", ""))
    google_id = urllib.parse.unquote(m.group(1)) if m else ""
    res = []
    overrides = {}
    for ev in events:
        if "RECURRENCE-ID" in ev:
            p, v = ev["RECURRENCE-ID"][0]
            overrides[(ev.get("UID", [({}, "")])[0][1], gcal.ical_time(p, v)[0])] = ev

    def emit(ev, start, all_day, length, recurring):
        end = start + length
        if end <= win_start or start >= win_end or ev.get("STATUS", [({}, "")])[0][1] == "CANCELLED":
            return
        uid = ev.get("UID", [({}, "")])[0][1]
        notes, line_tags = split_tags(gcal.ical_text(ev.get("DESCRIPTION", [({}, "")])[0][1]))
        cats = [c for p, v in ev.get("CATEGORIES", []) for c in gcal.ical_text(v).split(",")]
        reminders = []
        for p, v in ev.get("_TRIGGER", []):
            if p.get("VALUE") != "DATE-TIME" and p.get("RELATED", "START") == "START":
                reminders.append(-int(gcal.ical_duration(v).total_seconds() // 60))
        item = {"id": uid, "source": "ics", "tags": clean_tags(cats + line_tags), "reminders": clean_reminders(reminders), "calendarId": sub["id"], "calendar": sub.get("name") or name,
                "title": gcal.ical_text(ev.get("SUMMARY", [({}, "(no title)")])[0][1]),
                "location": gcal.ical_text(ev.get("LOCATION", [({}, "")])[0][1]),
                "description": notes,
                "allDay": all_day,
                "start": start.date().isoformat() if all_day else start.isoformat(),
                "end": end.date().isoformat() if all_day else end.isoformat(),
                "importance": "normal", "color": sub.get("color", ""), "editable": False}
        if google_id:  # Google's page for the event: edit / delete it there
            item["webLink"] = gcal.web_link(uid, google_id, start, all_day, recurring)
            item["google"] = True
        res.append(item)

    for ev in events:
        if "DTSTART" not in ev or "RECURRENCE-ID" in ev:
            continue
        try:
            start, all_day = gcal.ical_time(*ev["DTSTART"][0])
            if "DTEND" in ev:
                length = gcal.ical_time(*ev["DTEND"][0])[0] - start
            elif "DURATION" in ev:
                length = gcal.ical_duration(ev["DURATION"][0][1])
            else:
                length = dt.timedelta(days=1) if all_day else dt.timedelta()
            uid = ev.get("UID", [({}, "")])[0][1]
            if "RRULE" not in ev:
                emit(ev, start, all_day, length, False)
                continue
            exdates = set()
            for p, v in ev.get("EXDATE", []):
                for part in v.split(","):
                    exdates.add(gcal.ical_time(p, part)[0])
            rule = rrulestr(ev["RRULE"][0][1], dtstart=start if not all_day else start.replace(tzinfo=None))
            lo, hi = win_start - length - dt.timedelta(days=1), win_end
            if all_day:
                lo, hi = lo.replace(tzinfo=None), hi.replace(tzinfo=None)
            for occ in rule.between(lo, hi, inc=True):
                if all_day:
                    occ = occ.replace(tzinfo=local)
                if occ in exdates:
                    continue
                moved = overrides.get((uid, occ))
                if moved:
                    s2, ad2 = gcal.ical_time(*moved["DTSTART"][0])
                    l2 = gcal.ical_time(*moved["DTEND"][0])[0] - s2 if "DTEND" in moved else length
                    emit(moved, s2, ad2, l2, True)
                else:
                    emit(ev, occ, all_day, length, True)
        except Exception:
            continue  # one odd event never hides the rest
    return name, res


def normalize_url(url):
    url = url.strip()
    if url.startswith("webcal://"):
        url = "https://" + url[len("webcal://"):]
    return url


def subscribe(url, name=""):
    url = normalize_url(url)
    if not re.match(r"^https?://", url):
        err("Paste a calendar link that starts with https:// or webcal://", "bad_url")
    data = load_sources()
    if any(s["url"] == url for s in data["subscriptions"]):
        err("That calendar is already added", "exists")
    sub = {"id": secrets.token_hex(4), "name": name.strip(), "url": url,
           "color": PALETTE[len(data["subscriptions"]) % len(PALETTE)], "enabled": True}
    try:
        text, _ = fetch(url, sub["id"])
    except Exception as e:
        err("Couldn't open that link: " + str(e), "bad_url")
    cal_name, events = gcal.parse_ics(text)
    if not sub["name"]:
        host = urllib.parse.urlparse(url).hostname or ""
        sub["name"] = cal_name or ("Google Calendar" if "google" in host else "Outlook" if "outlook" in host or "office" in host
                                   else "iCloud" if "icloud" in host else host or "Calendar")
    data["subscriptions"].append(sub)
    write_json(SOURCES_FILE, data, private=True)
    out({"ok": True, "name": sub["name"], "events": len(events)})


# ---------------------------------------------------------------- merged events

def search_index():
    """Every event from a year ago to two years ahead, one row per event (a repeating one shows its
    next date), for the panel's search."""
    today = dt.date.today()
    events, _ = collect((today - dt.timedelta(days=365)).isoformat(), (today + dt.timedelta(days=730)).isoformat())
    now = dt.datetime.now().astimezone()
    local = now.tzinfo
    best = {}
    for e in events:
        key = (e.get("source"), e.get("calendarId"), e.get("id"))
        end = dt.datetime.fromisoformat(e["end"])
        end = end.replace(tzinfo=local) if end.tzinfo is None else end
        upcoming = end >= now
        cur = best.get(key)
        if cur is None or not cur[0]:  # sorted by date: the first upcoming one wins, else the latest past one
            best[key] = (upcoming, e)
    out({"events": [v[1] for v in best.values()]})


def all_events(date_from, date_to):
    events, warnings = collect(date_from, date_to)
    out({"events": events, "warnings": warnings})


def collect(date_from, date_to):
    local = dt.datetime.now().astimezone().tzinfo
    win_start = dt.datetime.fromisoformat(date_from).replace(tzinfo=local)
    win_end = (dt.datetime.fromisoformat(date_to) + dt.timedelta(days=1)).replace(tzinfo=local)
    data = load_sources()
    events, warnings = [], []

    if data["local"].get("enabled", True):
        events += local_events(win_start, win_end)

    for sub in data["subscriptions"]:
        if not sub.get("enabled", True):
            continue
        try:
            text, stale = fetch(sub["url"], sub["id"])
            _, evs = expand_ics(text, win_start, win_end, sub)
            events += evs
            if stale:
                warnings.append(f"{sub.get('name') or 'A calendar'}: offline, showing the last copy")
        except Exception as e:
            warnings.append(f"{sub.get('name') or 'A calendar'}: couldn't load ({e})")

    synced = vdir.events(win_start, win_end, data["vdir"], expand_ics)
    events += synced

    if google_connected() and data["google"].get("enabled", True):
        r = call(gcal.events, date_from, date_to)
        if isinstance(r, list):
            seen = {(e["title"], e["start"]) for e in synced}  # the same Google calendar synced as a folder
            for e in r:
                e["source"] = "google"
            events += [e for e in r if (e.get("title"), e.get("start")) not in seen]
        elif isinstance(r, dict) and r.get("error"):
            warnings.append("Google: " + r.get("message", "couldn't load"))

    def key(e):
        s = dt.datetime.fromisoformat(e["start"])
        return (s.replace(tzinfo=local) if s.tzinfo is None else s).timestamp()

    events.sort(key=key)
    return events, warnings


# ---------------------------------------------------------------- edit

def add(fields):
    if fields.get("target") == "google-web":  # no sign-in: Google's own pre-filled "new event" page
        r = call(gcal.add_link, fields)
        out(r if isinstance(r, dict) else {"error": "error", "message": "Couldn't make the Google link"})
    if fields.get("target") == "google":
        r = call(lambda: gcal.done(gcal.api("POST", "calendars/%s/events" % urllib.parse.quote(fields.get("calendarId") or "primary"),
                                            gcal.event_body(fields))))
        out(r if isinstance(r, dict) else {"ok": True})
    if fields.get("target", "").startswith("vdir:"):
        try:
            vdir.add(fields["target"][5:], fields)
        except (OSError, ValueError) as e:
            err("Couldn't save: " + str(e))
        vdir.sync_later()
        out({"ok": True})
    events = load_local()
    events.append(local_fields(fields))
    save_local(events)
    out({"ok": True})


def update(source, calendar_id, event_id, fields):
    if source == "google":
        r = call(lambda: gcal.done(gcal.api("PATCH", "calendars/%s/events/%s" % (urllib.parse.quote(calendar_id), urllib.parse.quote(event_id)),
                                            gcal.event_body(fields))))
        out(r if isinstance(r, dict) else {"ok": True})
    if source == "vdir":
        try:
            vdir.update(calendar_id, event_id, fields)
        except (OSError, ValueError) as e:
            err("Couldn't save: " + str(e))
        vdir.sync_later()
        out({"ok": True})
    if source != "local":
        err("This calendar is read-only here", "read_only")
    events = [local_fields(fields, event_id) if e["id"] == event_id else e for e in load_local()]
    save_local(events)
    out({"ok": True})


def delete(source, calendar_id, event_id):
    if source == "google":
        r = call(lambda: (gcal.api("DELETE", "calendars/%s/events/%s" % (urllib.parse.quote(calendar_id), urllib.parse.quote(event_id))),
                          gcal.done({"ok": True})))
        out(r if isinstance(r, dict) else {"ok": True})
    if source == "vdir":
        try:
            vdir.delete(calendar_id, event_id)
        except (OSError, ValueError) as e:
            err("Couldn't delete: " + str(e))
        vdir.sync_later()
        out({"ok": True})
    if source != "local":
        err("This calendar is read-only here", "read_only")
    save_local([e for e in load_local() if e["id"] != event_id])
    out({"ok": True})


def import_ics(path):
    try:
        with open(os.path.expanduser(path), encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError as e:
        err("Couldn't read the file: " + str(e), "bad_file")
    if "BEGIN:VCALENDAR" not in text:
        err("That file isn't a calendar (.ics)", "bad_file")
    _, raw = gcal.parse_ics(text)
    events, n = load_local(), 0
    freq = {"DAILY": "daily", "WEEKLY": "weekly", "MONTHLY": "monthly", "YEARLY": "yearly"}
    for ev in raw:
        if "DTSTART" not in ev or "RECURRENCE-ID" in ev:
            continue
        try:
            start, all_day = gcal.ical_time(*ev["DTSTART"][0])
            end = gcal.ical_time(*ev["DTEND"][0])[0] if "DTEND" in ev else start + (dt.timedelta(days=1) if all_day else dt.timedelta(hours=1))
            rr = ev.get("RRULE", [({}, "")])[0][1]
            m = re.search(r"FREQ=(\w+)", rr)
            events.append({"id": secrets.token_hex(8), "title": gcal.ical_text(ev.get("SUMMARY", [({}, "(no title)")])[0][1]),
                           "location": gcal.ical_text(ev.get("LOCATION", [({}, "")])[0][1]), "importance": "normal",
                           "repeat": freq.get(m.group(1), "none") if m and "INTERVAL" not in rr else "none",
                           "allDay": all_day,
                           "start": start.date().isoformat() if all_day else start.astimezone().isoformat(),
                           "end": end.date().isoformat() if all_day else end.astimezone().isoformat()})
            n += 1
        except Exception:
            continue
    save_local(events)
    out({"ok": True, "imported": n})


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else "sources"
    if cmd == "sources":
        out(sources_info(load_sources()))
    elif cmd == "events" and len(a) == 3:
        all_events(a[1], a[2])
    elif cmd == "add" and len(a) == 2:
        add(json.loads(a[1]))
    elif cmd == "update" and len(a) == 5:
        update(a[1], a[2], a[3], json.loads(a[4]))
    elif cmd == "delete" and len(a) == 4:
        delete(a[1], a[2], a[3])
    elif cmd == "subscribe" and len(a) in (2, 3):
        subscribe(a[1], a[2] if len(a) == 3 else "")
    elif cmd == "unsubscribe" and len(a) == 2:
        data = load_sources()
        data["subscriptions"] = [s for s in data["subscriptions"] if s["id"] != a[1]]
        write_json(SOURCES_FILE, data, private=True)
        out({"ok": True})
    elif cmd == "toggle" and len(a) == 3:
        data = load_sources()
        on = a[2] == "on"
        if a[1] in ("local", "google"):
            data[a[1]]["enabled"] = on
        for s in data["subscriptions"]:
            if s["id"] == a[1]:
                s["enabled"] = on
        if any(c["id"] == a[1] for c in vdir.collections()):
            data["vdir"][a[1]] = on
        write_json(SOURCES_FILE, data, private=True)
        out({"ok": True})
    elif cmd == "import" and len(a) == 2:
        import_ics(a[1])
    elif cmd == "search":
        search_index()
    elif cmd == "sync":
        ok, message = vdir.sync_now()
        out({"ok": True} if ok else {"error": "sync", "message": message})
    elif cmd == "auth":
        r = call(gcal.auth)
        out(r or {"ok": True})
    elif cmd == "signout":
        gcal.forget_token()
        out({"ok": True})
    else:
        err("Unknown command: " + " ".join(a), "usage")


if __name__ == "__main__":
    main()
