#!/usr/bin/env python3
"""Google Calendar helper for the Quickshell bar.

Two ways to connect:
- Secret iCal address (no Google Cloud setup): read-only here; add / edit / delete open Google
  Calendar in the browser, pre-filled. Saved in ~/.config/quickshell/gcal/ical_urls (one per line).
- OAuth (full editing inside the panel): put your OAuth "Desktop app" client JSON at
~/.config/quickshell/gcal/client_secret.json, then run `gcal.py auth` (the bar's Calendar
panel has a Connect button that does this). The token is stored, readable only by you, in
~/.local/share/quickshell/gcal-token.json.

Commands (all print JSON):
  status
  seticalurl <url>                         check and save a secret iCal address
  forgetical
  addlink <json>                           Google Calendar "new event" page for the fields below
  auth
  events <from-date> <to-date>             dates as YYYY-MM-DD, inclusive
  add <json>                               {"title","date","allDay","start","end","importance","calendarId"?}
  update <calendarId> <eventId> <json>     same fields as add
  delete <calendarId> <eventId>

Importance is stored as the event color: normal = green (Basil), important = yellow (Banana),
urgent = red (Tomato).
"""
import base64
import datetime as dt
import re
import zoneinfo
import hashlib
import http.server
import json
import os
import secrets
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

CLIENT_FILE = os.path.expanduser("~/.config/quickshell/gcal/client_secret.json")
TOKEN_FILE = os.path.expanduser("~/.local/share/quickshell/gcal-token.json")
SCOPES = "https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.readonly"
API = "https://www.googleapis.com/calendar/v3/"
ICAL_FILE = os.path.expanduser("~/.config/quickshell/gcal/ical_urls")
ICAL_CACHE = os.path.expanduser("~/.cache/quickshell/gcal")

COLOR_FOR = {"normal": "10", "important": "5", "urgent": "11"}
IMPORTANCE_FOR = {"11": "urgent", "4": "urgent", "5": "important", "6": "important"}


def done(obj):
    print(json.dumps(obj))
    sys.exit(0)


def fail(message, code="error"):
    print(json.dumps({"error": code, "message": message}))
    sys.exit(1)


def client():
    if not os.path.exists(CLIENT_FILE):
        fail("No OAuth client yet: save it as " + CLIENT_FILE, "no_client")
    with open(CLIENT_FILE) as f:
        data = json.load(f)
    c = data.get("installed") or data.get("web") or {}
    if "client_id" not in c:
        fail("client_secret.json doesn't look like an OAuth client file", "bad_client")
    return c["client_id"], c.get("client_secret", "")


def save_token(token):
    os.makedirs(os.path.dirname(TOKEN_FILE), exist_ok=True)
    fd = os.open(TOKEN_FILE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(token, f)


def post_form(url, fields):
    req = urllib.request.Request(url, data=urllib.parse.urlencode(fields).encode(), method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        raw = e.read().decode(errors="replace")
        try:
            err = json.loads(raw)
        except ValueError:
            err = {"error": "unknown", "error_description": raw[:200]}
        if err.get("error") == "disabled_client":
            fail("Google has disabled this OAuth client. Enable it again in Cloud Console (or create a new "
                 "Desktop client) and save its JSON as " + CLIENT_FILE, "client_disabled")
        if err.get("error") in ("invalid_client", "unauthorized_client"):
            fail("Google doesn't accept this OAuth client (" + err.get("error_description", "") + ")", "client_disabled")
        if err.get("error") == "invalid_grant":
            forget_token()
            fail("Your Google sign-in expired or was revoked. Connect again.", "no_token")
        fail("Google sign-in failed: " + err.get("error_description", err.get("error", "")), "auth_failed")


def forget_token():
    if os.path.exists(TOKEN_FILE):
        os.remove(TOKEN_FILE)


def auth():
    client_id, client_secret = client()
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    state = secrets.token_urlsafe(16)
    result = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            if q.get("state", [""])[0] == state:
                result["code"] = q.get("code", [""])[0]
                result["error"] = q.get("error", [""])[0]
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write("<h2 style='font-family:sans-serif'>Done. You can close this tab.</h2>".encode())

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    server.timeout = 300
    redirect = "http://127.0.0.1:%d" % server.server_port
    url = "https://accounts.google.com/o/oauth2/v2/auth?" + urllib.parse.urlencode({
        "client_id": client_id, "redirect_uri": redirect, "response_type": "code", "scope": SCOPES,
        "code_challenge": challenge, "code_challenge_method": "S256", "access_type": "offline",
        "prompt": "consent", "state": state,
    })
    subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    server.handle_request()
    if not result.get("code"):
        fail("Sign-in was cancelled or timed out " + result.get("error", ""), "auth_failed")

    token = post_form("https://oauth2.googleapis.com/token", {
        "client_id": client_id, "client_secret": client_secret, "code": result["code"],
        "code_verifier": verifier, "grant_type": "authorization_code", "redirect_uri": redirect,
    })
    token["expires_at"] = int(dt.datetime.now().timestamp()) + int(token.get("expires_in", 3600))
    save_token(token)
    done({"ok": True})


def access_token(force_refresh=False):
    if not os.path.exists(TOKEN_FILE):
        fail("Not connected to Google Calendar yet", "no_token")
    with open(TOKEN_FILE) as f:
        token = json.load(f)
    if force_refresh or token.get("expires_at", 0) - 60 < dt.datetime.now().timestamp():
        client_id, client_secret = client()
        fresh = post_form("https://oauth2.googleapis.com/token", {
            "client_id": client_id, "client_secret": client_secret,
            "refresh_token": token["refresh_token"], "grant_type": "refresh_token",
        })
        token.update(fresh)
        token["expires_at"] = int(dt.datetime.now().timestamp()) + int(fresh.get("expires_in", 3600))
        save_token(token)
    return token["access_token"]


def api(method, path, body=None, params=None, retried=False):
    url = API + path + ("?" + urllib.parse.urlencode(params) if params else "")
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None)
    req.add_header("Authorization", "Bearer " + access_token(force_refresh=retried))
    if body is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        if e.code == 401 and not retried:
            return api(method, path, body, params, retried=True)  # token revoked early: refresh once
        detail = e.read().decode(errors="replace")
        try:
            detail = json.loads(detail)["error"]["message"]
        except Exception:
            pass
        fail("Google Calendar: " + detail, "api_error")
    except urllib.error.URLError as e:
        fail("No connection to Google: " + str(e.reason), "offline")


def local_tz():
    try:
        return os.path.realpath("/etc/localtime").split("zoneinfo/")[1]
    except IndexError:
        return "UTC"


def events(date_from, date_to):
    start = dt.datetime.fromisoformat(date_from).astimezone()
    end = (dt.datetime.fromisoformat(date_to) + dt.timedelta(days=1)).astimezone()
    out = []
    for cal in api("GET", "users/me/calendarList").get("items", []):
        if cal.get("selected") is False or cal.get("hidden"):
            continue
        writable = cal.get("accessRole") in ("owner", "writer")
        page = api("GET", "calendars/%s/events" % urllib.parse.quote(cal["id"]), params={
            "timeMin": start.isoformat(), "timeMax": end.isoformat(), "singleEvents": "true",
            "orderBy": "startTime", "maxResults": "250",
        })
        for e in page.get("items", []):
            if e.get("status") == "cancelled":
                continue
            s, en = e.get("start", {}), e.get("end", {})
            all_day = "date" in s
            out.append({
                "id": e["id"],
                "calendarId": cal["id"],
                "calendar": cal.get("summaryOverride") or cal.get("summary", ""),
                "title": e.get("summary", "(no title)"),
                "location": e.get("location", ""),
                "description": e.get("description", ""),
                "allDay": all_day,
                "start": s.get("date") or s.get("dateTime"),
                "end": en.get("date") or en.get("dateTime"),
                "importance": IMPORTANCE_FOR.get(e.get("colorId", ""), "normal"),
                "editable": writable and e.get("eventType", "default") == "default",
            })
    out.sort(key=lambda e: dt.datetime.fromisoformat(e["start"]).astimezone().timestamp())
    done(out)


def event_body(fields):
    body = {"summary": fields.get("title", "").strip() or "(no title)"}
    if fields.get("location") is not None:
        body["location"] = fields["location"]
    day = dt.date.fromisoformat(fields["date"])
    if fields.get("allDay"):
        body["start"] = {"date": day.isoformat()}
        body["end"] = {"date": (day + dt.timedelta(days=1)).isoformat()}
    else:
        tz = local_tz()
        start = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("start") or "09:00"))
        end = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("end") or fields.get("start") or "10:00"))
        if end <= start:
            end = start + dt.timedelta(hours=1)
        body["start"] = {"dateTime": start.isoformat(), "timeZone": tz}
        body["end"] = {"dateTime": end.isoformat(), "timeZone": tz}
    body["colorId"] = COLOR_FOR.get(fields.get("importance", "normal"), "10")
    if fields.get("description") is not None or fields.get("tags"):
        import fuji_calendar as _fc
        body["description"] = _fc.with_tag_line(fields.get("description") or "", _fc.clean_tags(fields.get("tags")))
    if fields.get("reminders") is not None:
        body["reminders"] = {"useDefault": False, "overrides": [{"method": "popup", "minutes": int(m)}
                                                                for m in fields["reminders"] if 0 <= int(m) <= 40320][:5]}
    import fuji_calendar
    rule = fuji_calendar.rule_of(fields)
    if rule:
        body["recurrence"] = ["RRULE:" + rule]
    elif fields.get("repeatChanged"):
        body["recurrence"] = []
    return body


# ---------------------------------------------------------------- iCal (secret address) mode

def ical_urls():
    if not os.path.exists(ICAL_FILE):
        return []
    with open(ICAL_FILE) as f:
        return [line.strip() for line in f if line.strip().startswith("http")]


def fetch_ics(url, index):
    """Download a feed; fall back to the last good copy when offline."""
    os.makedirs(ICAL_CACHE, exist_ok=True)
    cache = os.path.join(ICAL_CACHE, "feed%d.ics" % index)
    try:
        with urllib.request.urlopen(url, timeout=20) as r:
            text = r.read().decode("utf-8", errors="replace")
        if "BEGIN:VCALENDAR" not in text:
            raise ValueError("not a calendar")
        with open(cache, "w") as f:
            f.write(text)
        return text
    except (urllib.error.URLError, ValueError, OSError):
        if os.path.exists(cache):
            with open(cache) as f:
                return f.read()
        raise


def parse_ics(text):
    """-> (calendar name, [event dicts with raw properties])"""
    lines = []
    for raw in text.replace("\r\n", "\n").split("\n"):
        if raw[:1] in (" ", "\t") and lines:
            lines[-1] += raw[1:]  # folded line
        else:
            lines.append(raw)
    name, events, cur, alarm = "", [], None, False
    for line in lines:
        if line == "BEGIN:VALARM":
            alarm = True
        elif line == "END:VALARM":
            alarm = False
        elif alarm:  # reminder block: only its trigger matters (its DESCRIPTION isn't the event's)
            if cur is not None and line.upper().startswith("TRIGGER"):
                head, value = line.split(":", 1)
                params = dict(p.split("=", 1) for p in head.split(";")[1:] if "=" in p)
                cur.setdefault("_TRIGGER", []).append((params, value))
        elif line == "BEGIN:VEVENT":
            cur = {}
        elif line == "END:VEVENT":
            if cur is not None:
                events.append(cur)
            cur = None
        elif ":" in line:
            head, value = line.split(":", 1)
            key, *params = head.split(";")
            params = dict(p.split("=", 1) for p in params if "=" in p)
            if cur is None:
                if key == "X-WR-CALNAME":
                    name = value
            else:
                cur.setdefault(key, []).append((params, value))
    return name, events


def ical_text(value):
    return value.replace("\\n", "\n").replace("\\,", ",").replace("\\;", ";").replace("\\\\", "\\")


def ical_time(params, value):
    """-> (datetime, all_day). All-day values become local midnight."""
    local = dt.datetime.now().astimezone().tzinfo
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", value):
        d = dt.datetime.strptime(value[:8], "%Y%m%d")
        return d.replace(tzinfo=local), True
    t = dt.datetime.strptime(value.rstrip("Z")[:15], "%Y%m%dT%H%M%S")
    if value.endswith("Z"):
        t = t.replace(tzinfo=dt.timezone.utc)
    elif "TZID" in params:
        try:
            t = t.replace(tzinfo=zoneinfo.ZoneInfo(params["TZID"].strip('"')))
        except (zoneinfo.ZoneInfoNotFoundError, ValueError):
            t = t.replace(tzinfo=local)
    else:
        t = t.replace(tzinfo=local)
    return t, False


def ical_duration(value):
    m = re.fullmatch(r"([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", value)
    if not m:
        return dt.timedelta()
    sign, w, d, h, mi, s = m.groups()
    delta = dt.timedelta(weeks=int(w or 0), days=int(d or 0), hours=int(h or 0), minutes=int(mi or 0), seconds=int(s or 0))
    return -delta if sign == "-" else delta


def web_link(uid, calendar_id, start, all_day, recurring):
    """Google Calendar's page for an event (to edit / delete it in the browser)."""
    event_id = uid.split("@")[0]
    if recurring:
        event_id += "_" + (start.strftime("%Y%m%d") if all_day else start.astimezone(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ"))
    eid = base64.urlsafe_b64encode(("%s %s" % (event_id, calendar_id)).encode()).decode().rstrip("=")
    return "https://calendar.google.com/calendar/event?eid=" + eid


def ical_events(date_from, date_to):
    from dateutil.rrule import rrulestr

    local = dt.datetime.now().astimezone().tzinfo
    win_start = dt.datetime.fromisoformat(date_from).replace(tzinfo=local)
    win_end = (dt.datetime.fromisoformat(date_to) + dt.timedelta(days=1)).replace(tzinfo=local)
    out = []

    for index, url in enumerate(ical_urls()):
        m = re.search(r"/calendar/ical/([^/]+)/", url)
        calendar_id = urllib.parse.unquote(m.group(1)) if m else ""
        try:
            name, events = parse_ics(fetch_ics(url, index))
        except Exception as e:
            fail("Couldn't load your calendar feed: " + str(e), "offline")

        overrides = {}  # (uid, original start) -> event: moved/changed single occurrences
        for ev in events:
            if "RECURRENCE-ID" in ev:
                p, v = ev["RECURRENCE-ID"][0]
                overrides[(ev.get("UID", [({}, "")])[0][1], ical_time(p, v)[0])] = ev

        def emit(ev, start, all_day, length, recurring):
            end = start + length
            if end <= win_start or start >= win_end:
                return
            if ev.get("STATUS", [({}, "")])[0][1] == "CANCELLED":
                return
            uid = ev.get("UID", [({}, "")])[0][1]
            out.append({
                "id": uid, "calendarId": calendar_id, "calendar": name,
                "title": ical_text(ev.get("SUMMARY", [({}, "(no title)")])[0][1]),
                "location": ical_text(ev.get("LOCATION", [({}, "")])[0][1]),
                "description": ical_text(ev.get("DESCRIPTION", [({}, "")])[0][1]),
                "allDay": all_day,
                "start": start.date().isoformat() if all_day else start.isoformat(),
                "end": end.date().isoformat() if all_day else end.isoformat(),
                "importance": "normal",
                "editable": True,
                "webLink": web_link(uid, calendar_id, start, all_day, recurring),
            })

        for ev in events:
            if "DTSTART" not in ev or "RECURRENCE-ID" in ev:
                continue
            start, all_day = ical_time(*ev["DTSTART"][0])
            if "DTEND" in ev:
                length = ical_time(*ev["DTEND"][0])[0] - start
            elif "DURATION" in ev:
                length = ical_duration(ev["DURATION"][0][1])
            else:
                length = dt.timedelta(days=1) if all_day else dt.timedelta()
            uid = ev.get("UID", [({}, "")])[0][1]

            if "RRULE" not in ev:
                emit(ev, start, all_day, length, False)
                continue

            exdates = set()
            for p, v in ev.get("EXDATE", []):
                for part in v.split(","):
                    exdates.add(ical_time(p, part)[0])
            rule_start = start if not all_day else start.replace(tzinfo=None)
            rule = rrulestr(ev["RRULE"][0][1], dtstart=rule_start)
            lo = win_start - length - dt.timedelta(days=1)
            hi = win_end
            if all_day:
                lo, hi = lo.replace(tzinfo=None), hi.replace(tzinfo=None)
            for occ in rule.between(lo, hi, inc=True):
                if all_day:
                    occ = occ.replace(tzinfo=local)
                if occ in exdates:
                    continue
                moved = overrides.get((uid, occ))
                if moved:
                    s2, ad2 = ical_time(*moved["DTSTART"][0])
                    l2 = ical_time(*moved["DTEND"][0])[0] - s2 if "DTEND" in moved else length
                    emit(moved, s2, ad2, l2, True)
                else:
                    emit(ev, occ, all_day, length, True)

    out.sort(key=lambda e: dt.datetime.fromisoformat(e["start"]).astimezone().timestamp())
    done(out)


def add_link(fields):
    """Google Calendar's pre-filled "new event" page (the iCal feed itself is read-only)."""
    day = dt.date.fromisoformat(fields["date"])
    if fields.get("allDay"):
        dates = "%s/%s" % (day.strftime("%Y%m%d"), (day + dt.timedelta(days=1)).strftime("%Y%m%d"))
    else:
        start = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("start") or "09:00"))
        end = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("end") or "10:00"))
        if end <= start:
            end = start + dt.timedelta(hours=1)
        dates = "%s/%s" % (start.strftime("%Y%m%dT%H%M%S"), end.strftime("%Y%m%dT%H%M%S"))
    done({"url": "https://calendar.google.com/calendar/render?" + urllib.parse.urlencode({
        "action": "TEMPLATE", "text": fields.get("title", ""), "dates": dates, "ctz": local_tz()})})


def set_ical_url(url):
    url = url.strip()
    if url.startswith("webcal://"):
        url = "https://" + url[len("webcal://"):]
    if not re.match(r"^https://", url) or ".ics" not in url:
        fail("That doesn't look like an iCal address (it should end in .ics)", "bad_url")
    try:
        with urllib.request.urlopen(url, timeout=20) as r:
            text = r.read().decode("utf-8", errors="replace")
    except Exception as e:
        fail("Couldn't open that address: " + str(e), "bad_url")
    if "BEGIN:VCALENDAR" not in text:
        fail("That address isn't a calendar feed", "bad_url")
    name, events = parse_ics(text)
    forget_token()  # switching to iCal mode: drop any (possibly broken) OAuth sign-in
    urls = [u for u in ical_urls() if u != url] + [url]
    os.makedirs(os.path.dirname(ICAL_FILE), exist_ok=True)
    fd = os.open(ICAL_FILE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write("\n".join(urls) + "\n")
    done({"ok": True, "calendar": name, "events": len(events)})


def use_ical():
    """iCal mode when there's a secret address and no working OAuth sign-in."""
    return bool(ical_urls()) and not os.path.exists(TOKEN_FILE)


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "status"
    if cmd == "status":
        done({"client": os.path.exists(CLIENT_FILE), "connected": os.path.exists(TOKEN_FILE), "ical": bool(ical_urls())})
    elif cmd == "seticalurl" and len(args) == 2:
        set_ical_url(args[1])
    elif cmd == "forgetical":
        if os.path.exists(ICAL_FILE):
            os.remove(ICAL_FILE)
        done({"ok": True})
    elif cmd == "addlink" and len(args) == 2:
        add_link(json.loads(args[1]))
    elif cmd == "events" and len(args) == 3 and use_ical():
        ical_events(args[1], args[2])
    elif cmd == "auth":
        auth()
    elif cmd == "events" and len(args) == 3:
        events(args[1], args[2])
    elif cmd == "add" and len(args) == 2:
        fields = json.loads(args[1])
        cal = urllib.parse.quote(fields.get("calendarId") or "primary")
        done(api("POST", "calendars/%s/events" % cal, event_body(fields)))
    elif cmd == "update" and len(args) == 4:
        done(api("PATCH", "calendars/%s/events/%s" % (urllib.parse.quote(args[1]), urllib.parse.quote(args[2])),
                 event_body(json.loads(args[3]))))
    elif cmd == "delete" and len(args) == 3:
        api("DELETE", "calendars/%s/events/%s" % (urllib.parse.quote(args[1]), urllib.parse.quote(args[2])))
        done({"ok": True})
    else:
        fail("Unknown command: " + " ".join(args), "usage")


if __name__ == "__main__":
    main()
