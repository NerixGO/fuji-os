#!/usr/bin/env python3
"""Edit the app menu the way KDE's menu editor does: changes go into a personal copy of the app's
.desktop file in ~/.local/share/applications (which overrides the system one); the originals are
never touched.

  move <id> <categories>      e.g. move org.kde.kmines "Game;"   ("" = Other)
  edit <id> <json>            {"name", "exec", "icon", "categories"} (any subset)
  new <json>                  same fields; creates custom-<name>.desktop
  hide <id>                   remove from the menu (NoDisplay=true)
  restore <id>                drop the personal copy, back to the original
"""
import json
import os
import re
import shutil
import sys

USER_DIR = os.path.expanduser("~/.local/share/applications")
SYSTEM_DIRS = [
    "/usr/local/share/applications",
    "/usr/share/applications",
    os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
    "/var/lib/flatpak/exports/share/applications",
]


def fail(msg):
    print(json.dumps({"error": msg}))
    sys.exit(1)


def user_path(app_id):
    return os.path.join(USER_DIR, app_id + ".desktop")


def system_path(app_id):
    for d in SYSTEM_DIRS:
        p = os.path.join(d, app_id + ".desktop")
        if os.path.exists(p):
            return p
    return None


def ensure_user_copy(app_id):
    dest = user_path(app_id)
    if not os.path.exists(dest):
        src = system_path(app_id)
        if not src:
            fail("Can't find the app " + app_id)
        os.makedirs(USER_DIR, exist_ok=True)
        shutil.copy(src, dest)
    return dest


def set_keys(path, values):
    """Set keys in the [Desktop Entry] group; editing Name/GenericName drops their translations."""
    with open(path) as f:
        lines = f.read().splitlines()
    out, group, done = [], None, set()
    for line in lines:
        m = re.match(r"^\[(.+)\]\s*$", line)
        if m:
            if group == "Desktop Entry":
                blanks = 0
                while out and out[-1].strip() == "":
                    out.pop()
                    blanks += 1
                out.extend("%s=%s" % (k, v) for k, v in values.items() if k not in done)
                out.extend([""] * blanks)
                done.update(values)
            group = m.group(1)
            out.append(line)
            continue
        if group == "Desktop Entry":
            key = line.split("=", 1)[0].strip()
            base = key.split("[", 1)[0]
            if base in values:
                if key == base and base not in done:
                    out.append("%s=%s" % (base, values[base]))
                    done.add(base)
                continue  # replaced, or a translation of an edited key
        out.append(line)
    if group == "Desktop Entry":
        out.extend("%s=%s" % (k, v) for k, v in values.items() if k not in done)
    # Write a new file and swap it in: the app list only notices new files, not in-place edits
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write("\n".join(out) + "\n")
    os.chmod(tmp, os.stat(path).st_mode)
    os.replace(tmp, path)


def fields_to_keys(fields):
    keys = {}
    if fields.get("name"):
        keys["Name"] = fields["name"]
    if fields.get("exec"):
        keys["Exec"] = fields["exec"]
    if "icon" in fields and fields["icon"]:
        keys["Icon"] = fields["icon"]
    if "categories" in fields:
        keys["Categories"] = fields["categories"]
    return keys


def main():
    a = sys.argv[1:]
    if not a:
        fail("usage")
    cmd = a[0]
    if cmd == "move" and len(a) == 3:
        set_keys(ensure_user_copy(a[1]), {"Categories": a[2]})
    elif cmd == "edit" and len(a) == 3:
        set_keys(ensure_user_copy(a[1]), fields_to_keys(json.loads(a[2])))
    elif cmd == "new" and len(a) == 2:
        fields = json.loads(a[1])
        if not fields.get("name") or not fields.get("exec"):
            fail("Name and command are required")
        slug = re.sub(r"[^a-z0-9]+", "-", fields["name"].lower()).strip("-") or "app"
        path = user_path("custom-" + slug)
        os.makedirs(USER_DIR, exist_ok=True)
        with open(path, "w") as f:
            f.write("[Desktop Entry]\nType=Application\n")
        set_keys(path, fields_to_keys(fields))
        os.chmod(path, 0o755)
    elif cmd == "hide" and len(a) == 2:
        if a[1].startswith("custom-"):
            os.remove(user_path(a[1]))  # our own entry: really delete it
        else:
            set_keys(ensure_user_copy(a[1]), {"NoDisplay": "true"})
    elif cmd == "restore" and len(a) == 2:
        if system_path(a[1]) and os.path.exists(user_path(a[1])):
            os.remove(user_path(a[1]))
    else:
        fail("usage")
    print(json.dumps({"ok": True}))


if __name__ == "__main__":
    main()
