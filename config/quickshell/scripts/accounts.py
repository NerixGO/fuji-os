#!/usr/bin/env python3
"""User accounts for Fuji Settings, through AccountsService (the same data KDE / the login
screen use). Changes that need admin rights show a password prompt (polkit agent).

  accounts.py list                          JSON: [{uid, name, realName, email, icon, admin, current}]
  accounts.py set <uid> realname <text>
  accounts.py set <uid> email <text>
  accounts.py set <uid> icon <image path>    also links ~/.face for the current user
  accounts.py set <uid> admin <0|1>
  accounts.py create <username> <full name> <0|1 admin>
  accounts.py delete <uid> <0|1 remove home>
"""
import json
import os
import subprocess
import sys

BUS = ["busctl", "--system", "--allow-interactive-authorization=yes"]
SVC = "org.freedesktop.Accounts"
USER_IF = "org.freedesktop.Accounts.User"


def call(path, iface, method, sig, *args):
    r = subprocess.run(BUS + ["call", SVC, path, iface, method, sig, *map(str, args)], capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(r.stderr.strip() or "failed")
    return r.stdout.strip()


def prop(path, name):
    r = subprocess.run(BUS + ["--json=short", "get-property", SVC, path, USER_IF, name], capture_output=True, text=True)
    try:
        return json.loads(r.stdout)["data"]
    except (ValueError, KeyError):
        return None


def users():
    out = call("/org/freedesktop/Accounts", SVC, "ListCachedUsers", "")
    paths = [p.strip('"') for p in out.split()[2:]]
    me = os.getuid()
    result = []
    for p in paths:
        uid = prop(p, "Uid")
        icon = prop(p, "IconFile") or ""
        result.append({
            "uid": uid, "name": prop(p, "UserName"), "realName": prop(p, "RealName") or "",
            "email": prop(p, "Email") or "", "icon": icon if os.path.exists(icon) else "",
            "admin": prop(p, "AccountType") == 1, "current": uid == me,
        })
    return sorted(result, key=lambda u: (not u["current"], u["uid"]))


def path_of(uid):
    return f"/org/freedesktop/Accounts/User{int(uid)}"


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "list":
        print(json.dumps(users()))
    elif cmd == "set":
        uid, field, value = sys.argv[2], sys.argv[3], sys.argv[4]
        p = path_of(uid)
        if field == "realname":
            call(p, USER_IF, "SetRealName", "s", value)
        elif field == "email":
            call(p, USER_IF, "SetEmail", "s", value)
        elif field == "icon":
            call(p, USER_IF, "SetIconFile", "s", value)
            if int(uid) == os.getuid():
                face = os.path.expanduser("~/.face")
                if os.path.islink(face) or os.path.exists(face):
                    os.remove(face)
                os.symlink(value, face)
        elif field == "admin":
            call(p, USER_IF, "SetAccountType", "i", 1 if value == "1" else 0)
    elif cmd == "create":
        name, full, admin = sys.argv[2], sys.argv[3], sys.argv[4]
        call("/org/freedesktop/Accounts", SVC, "CreateUser", "ssi", name, full, 1 if admin == "1" else 0)
    elif cmd == "delete":
        uid, remove = sys.argv[2], sys.argv[3]
        if int(uid) == os.getuid():
            sys.exit("can't delete the account you're using")
        call("/org/freedesktop/Accounts", SVC, "DeleteUser", "xb", int(uid), "true" if remove == "1" else "false")


if __name__ == "__main__":
    main()
