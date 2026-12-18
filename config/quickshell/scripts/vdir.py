"""Synced calendar folders (vdirsyncer) for fuji_calendar.py.

vdirsyncer keeps online calendars (Google, iCloud, Nextcloud, Fastmail… anything CalDAV) in sync
with plain folders of .ics files: one folder per calendar, one file per event, plus `displayname`
and `color` files. The panel reads those folders (fast, works offline) and writes events into them;
after every change a background `vdirsyncer sync` sends it online.

Folders come from the filesystem storages in ~/.config/vdirsyncer/config (fileext ".ics"); without
a config, ~/.local/share/calendars is used if it exists.
"""
import configparser
import datetime as dt
import json
import os
import re
import secrets
import shutil
import subprocess

import gcal

HOME = os.path.expanduser("~")
CONFIG = f"{HOME}/.config/vdirsyncer/config"
DEFAULT_ROOT = f"{HOME}/.local/share/calendars"
STATUS_DIR = f"{HOME}/.local/share/vdirsyncer/status"
STATE_FILE = f"{HOME}/.cache/fuji/calsync.json"  # result of the last sync: {"ok", "message", "time"}
SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fuji_calendar.py")
FREQ = {"DAILY": "daily", "WEEKLY": "weekly", "MONTHLY": "monthly", "YEARLY": "yearly"}


def installed():
    return shutil.which("vdirsyncer") is not None


def roots():
    """Folders that hold calendar collections."""
    found = []
    try:
        cp = configparser.ConfigParser(interpolation=None)
        cp.read(CONFIG)
        for section in cp.sections():
            if not section.startswith("storage "):
                continue
            opts = {k: v.strip().strip('"') for k, v in cp[section].items()}
            if opts.get("type") == "filesystem" and opts.get("fileext", ".ics") == ".ics" and opts.get("path"):
                found.append(os.path.expanduser(opts["path"]))
    except (configparser.Error, OSError):
        pass
    if not found and os.path.isdir(DEFAULT_ROOT):
        found.append(DEFAULT_ROOT)
    return found


def read_meta(folder, name, default=""):
    try:
        with open(os.path.join(folder, name)) as f:
            return f.read().strip().strip('"') or default
    except OSError:
        return default


def collections():
    """[{id: folder path, name, color, count}]"""
    out = []
    for root in roots():
        if not os.path.isdir(root):
            continue
        for entry in sorted(os.listdir(root)):
            folder = os.path.join(root, entry)
            if not os.path.isdir(folder):
                continue
            files = [f for f in os.listdir(folder) if f.endswith(".ics")]
            color = read_meta(folder, "color")
            out.append({"id": folder, "name": read_meta(folder, "displayname", entry),
                        "color": color[:7] if re.fullmatch(r"#[0-9a-fA-F]{6,8}", color) else "",
                        "count": len(files)})
    return out


def last_sync():
    """Milliseconds since the epoch of the last finished sync (status files change on every sync)."""
    newest = 0
    for base, _, files in os.walk(STATUS_DIR):
        for f in files:
            newest = max(newest, os.path.getmtime(os.path.join(base, f)))
    return int(newest * 1000)


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def events(win_start, win_end, enabled, expand_ics):
    """Events in the window from every shown folder. `expand_ics` is fuji_calendar's ICS expander."""
    res = []
    lo, hi = (win_start - dt.timedelta(days=2)).strftime("%Y%m%d"), (win_end + dt.timedelta(days=2)).strftime("%Y%m%d")
    for col in collections():
        if not enabled.get(col["id"], True):
            continue
        sub = {"id": col["id"], "name": col["name"], "color": col["color"]}
        for name in os.listdir(col["id"]):
            if not name.endswith(".ics"):
                continue
            try:
                text = read(os.path.join(col["id"], name))
            except OSError:
                continue
            # Skip one-off events far from the window without parsing them (folders can hold years)
            if "RRULE" not in text:
                m = re.search(r"^DTSTART[^:\n]*:(\d{8})", text, re.M)
                n = re.search(r"^DTEND[^:\n]*:(\d{8})", text, re.M)
                if m and (m.group(1) > hi or (n.group(1) if n else m.group(1)) < lo):
                    continue
            try:
                _, evs = expand_ics(text, win_start, win_end, sub)
            except Exception:
                continue
            rule = re.search(r"^RRULE:(.*)$", text, re.M)
            rrule = rule.group(1).strip() if rule else ""
            f = re.search(r"FREQ=(\w+)", rrule)
            repeat = FREQ.get(f.group(1), "custom") if f else "none"
            first = re.search(r"^DTSTART([^:\n]*):(\S+)", text, re.M)
            series_start = ""
            if first:
                params = dict(p.split("=", 1) for p in first.group(1).split(";") if "=" in p)
                st, ad = gcal.ical_time(params, first.group(2))
                series_start = st.date().isoformat() if ad else st.isoformat()
            for e in evs:
                e.update({"id": name, "uid": e["id"], "source": "vdir", "editable": True, "repeat": repeat,
                          "rrule": rrule, "seriesStart": series_start})
                e.pop("webLink", None)
                e.pop("google", None)
                imp = re.search(r"^X-FUJI-IMPORTANCE:(\w+)", text, re.M)
                e["importance"] = imp.group(1) if imp else "normal"
            res += evs
    return res


# ---------------------------------------------------------------- writing

def esc(text):
    return text.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")


def fold(line):
    """iCal lines are at most 75 bytes; longer ones continue on lines starting with a space."""
    out, b = [], line.encode()
    while len(b) > 75:
        cut = 75 if not out else 74
        while cut > 0 and (b[cut] & 0xC0) == 0x80:  # don't split a UTF-8 character
            cut -= 1
        out.append(b[:cut].decode())
        b = b[cut:]
    out.append(b.decode())
    return "\r\n ".join(out)


def when_lines(fields):
    day = dt.date.fromisoformat(fields["date"])
    if fields.get("allDay"):
        return [f"DTSTART;VALUE=DATE:{day:%Y%m%d}", f"DTEND;VALUE=DATE:{day + dt.timedelta(days=1):%Y%m%d}"]
    start = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("start") or "09:00")).astimezone()
    end = dt.datetime.combine(day, dt.time.fromisoformat(fields.get("end") or "10:00")).astimezone()
    if end <= start:
        end = start + dt.timedelta(hours=1)
    utc = dt.timezone.utc
    return [f"DTSTART:{start.astimezone(utc):%Y%m%dT%H%M%SZ}", f"DTEND:{end.astimezone(utc):%Y%m%dT%H%M%SZ}"]


def rrule_line(fields):
    import fuji_calendar
    rule = fuji_calendar.rule_of(fields)
    return ["RRULE:" + rule] if rule else []


def alarm_lines(fields):
    import fuji_calendar
    out = []
    for m in fuji_calendar.clean_reminders(fields.get("reminders")):
        trigger = "-PT%dM" % m if m > 0 else "PT%dM" % -m
        out += ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:Reminder", "TRIGGER:" + trigger, "END:VALARM"]
    return out


def extra_lines(fields):
    """Notes (with the tags line), tags as CATEGORIES"""
    import fuji_calendar
    tags = fuji_calendar.clean_tags(fields.get("tags"))
    out = []
    notes = fuji_calendar.with_tag_line(fields.get("description") or "", tags)
    if notes:
        out.append("DESCRIPTION:" + esc(notes))
    if tags:
        out.append("CATEGORIES:" + ",".join(esc(t) for t in tags))
    return out


def stamp():
    return f"{dt.datetime.now(dt.timezone.utc):%Y%m%dT%H%M%SZ}"


def check_folder(folder):
    if not any(c["id"] == folder for c in collections()):
        raise ValueError("That calendar folder isn't synced any more")


def write_file(path, text):
    tmp = path + ".fuji-tmp"
    with open(tmp, "w", encoding="utf-8", newline="") as f:
        f.write(text)
    os.replace(tmp, path)


def add(folder, fields):
    check_folder(folder)
    uid = secrets.token_hex(12) + "@fuji"
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Fuji OS//Calendar//EN", "BEGIN:VEVENT",
             f"UID:{uid}", f"DTSTAMP:{stamp()}", f"CREATED:{stamp()}", f"LAST-MODIFIED:{stamp()}",
             "SUMMARY:" + esc(fields.get("title", "").strip() or "(no title)")]
    lines += when_lines(fields) + rrule_line(fields)
    if fields.get("location"):
        lines.append("LOCATION:" + esc(fields["location"]))
    lines += extra_lines(fields)
    if fields.get("importance", "normal") != "normal":
        lines.append("X-FUJI-IMPORTANCE:" + fields["importance"])
    lines += alarm_lines(fields) + ["END:VEVENT", "END:VCALENDAR"]
    write_file(os.path.join(folder, uid.replace("@", "-") + ".ics"), "\r\n".join(fold(l) for l in lines) + "\r\n")


def update(folder, name, fields):
    """Changes the event in place: everything the panel doesn't edit (attendees, reminders,
    description, exceptions of a repeating event…) stays as it was."""
    check_folder(folder)
    path = os.path.join(folder, os.path.basename(name))
    lines = []
    for raw in read(path).replace("\r\n", "\n").split("\n"):
        if raw[:1] in (" ", "\t") and lines:
            lines[-1] += raw[1:]
        elif raw:
            lines.append(raw)
    replace = ("SUMMARY", "DTSTART", "DTEND", "DURATION", "LAST-MODIFIED", "DTSTAMP", "X-FUJI-IMPORTANCE", "SEQUENCE",
               "LOCATION", "DESCRIPTION", "CATEGORIES")
    if fields.get("repeatChanged"):
        replace += ("RRULE",)
    new_alarms = "reminders" in fields and fields.get("remindersChanged", True)
    out, master_done, in_master, in_alarm, seq = [], False, False, False, 0
    for line in lines:
        key = re.split(r"[;:]", line, 1)[0].upper()
        if in_master and line == "BEGIN:VALARM":
            in_alarm = True
        if in_alarm:  # a reminder block: kept as it is, or replaced by the editor's reminders
            if not new_alarms:
                out.append(line)
            if line == "END:VALARM":
                in_alarm = False
            continue
        if line == "BEGIN:VEVENT":
            in_master = not master_done
            out.append(line)
            continue
        if in_master and line == "END:VEVENT":
            # the master has no RECURRENCE-ID (otherwise it's a moved occurrence: leave it)
            new = ["SUMMARY:" + esc(fields.get("title", "").strip() or "(no title)")] + when_lines(fields)
            new += [f"DTSTAMP:{stamp()}", f"LAST-MODIFIED:{stamp()}", f"SEQUENCE:{seq + 1}"]
            if fields.get("repeatChanged"):
                new += rrule_line(fields)
            if fields.get("location"):
                new.append("LOCATION:" + esc(fields["location"]))
            new += extra_lines(fields)
            if fields.get("importance", "normal") != "normal":
                new.append("X-FUJI-IMPORTANCE:" + fields["importance"])
            if new_alarms:
                new += alarm_lines(fields)
            out += new + [line]
            in_master, master_done = False, True
            continue
        if in_master and key == "RECURRENCE-ID":
            in_master = False  # not the master after all
        if in_master and key in replace:
            if key == "SEQUENCE":
                try:
                    seq = int(line.split(":", 1)[1])
                except ValueError:
                    pass
            continue
        out.append(line)
    write_file(path, "\r\n".join(fold(l) for l in out) + "\r\n")


def delete(folder, name):
    check_folder(folder)
    os.remove(os.path.join(folder, os.path.basename(name)))


# ---------------------------------------------------------------- syncing

def sync_later():
    """Send changes online in the background (the panel doesn't wait)."""
    if installed() and os.path.exists(CONFIG):
        subprocess.Popen(["python3", SCRIPT, "sync"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         stdin=subprocess.DEVNULL, start_new_session=True)


def last_state():
    try:
        with open(STATE_FILE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def sync_now():
    """-> (ok, message). The result is kept for the panel (also for the 15-minute timer's syncs)."""
    ok, message = _sync()
    os.makedirs(os.path.dirname(STATE_FILE), exist_ok=True)
    with open(STATE_FILE, "w") as f:
        json.dump({"ok": ok, "message": message, "time": int(dt.datetime.now().timestamp() * 1000)}, f)
    return ok, message


def _sync():
    if not installed():
        return False, "vdirsyncer isn't installed"
    if not os.path.exists(CONFIG):
        return False, "Sync isn't set up yet"
    try:
        subprocess.run(["vdirsyncer", "metasync"], capture_output=True, timeout=60, stdin=subprocess.DEVNULL)
        r = subprocess.run(["vdirsyncer", "sync"], capture_output=True, text=True, timeout=180, stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired:
        return False, "Sync took too long (no internet?)"
    if r.returncode == 0:
        return True, ""
    text = (r.stderr or r.stdout).strip().splitlines()
    errors = [l for l in text if "error" in l.lower()]
    msg = errors[-1] if errors else (text[-1] if text else "sync failed")
    if "invalid_grant" in msg or "token" in msg.lower():
        msg = "Google sign-in expired: press Set up sync again"
    return False, re.sub(r"^error:\s*", "", msg, flags=re.I)
