#!/usr/bin/env python3
"""Chat history for the Fuji Claude app (ChatWindow.qml / Chats.qml).

Each chat is one JSON file in ~/.local/share/fuji/chats/<id>.json:
  {id, title, model, sessionId, pinned, web, created, updated, messages: [{role, text, time}]}

Commands (JSON on stdout):
  list                    all chats, newest first (pinned first): id, title, model, pinned, updated, preview
  get <id>                one chat
  save                    write the chat JSON read from stdin (updated = now)
  delete <id>
  search <text>           ids of chats whose title or messages contain the text
"""
import json
import os
import sys
import time

DIR = os.path.expanduser("~/.local/share/fuji/chats")


def path(cid):
    safe = "".join(c for c in cid if c.isalnum() or c in "-_")
    return os.path.join(DIR, safe + ".json")


def load(cid):
    try:
        with open(path(cid)) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def all_chats():
    out = []
    if not os.path.isdir(DIR):
        return out
    for name in os.listdir(DIR):
        if name.endswith(".json"):
            c = load(name[:-5])
            if c:
                out.append(c)
    return out


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else "list"
    if cmd == "list":
        rows = []
        for c in all_chats():
            last = next((m["text"] for m in reversed(c.get("messages", [])) if m.get("text")), "")
            rows.append({"id": c["id"], "title": c.get("title") or "New chat", "model": c.get("model", ""),
                         "pinned": bool(c.get("pinned")), "updated": c.get("updated", 0),
                         "preview": " ".join(last.split())[:90]})
        rows.sort(key=lambda r: (not r["pinned"], -r["updated"]))
        print(json.dumps(rows))
    elif cmd == "get" and len(a) == 2:
        print(json.dumps(load(a[1]) or {"error": "not found"}))
    elif cmd == "save":
        c = json.load(sys.stdin)
        c["updated"] = int(time.time() * 1000)
        os.makedirs(DIR, exist_ok=True)
        tmp = path(c["id"]) + ".tmp"
        with open(tmp, "w") as f:
            json.dump(c, f, ensure_ascii=False)
        os.replace(tmp, path(c["id"]))
        print(json.dumps({"ok": True, "updated": c["updated"]}))
    elif cmd == "delete" and len(a) == 2:
        try:
            os.remove(path(a[1]))
        except OSError:
            pass
        print(json.dumps({"ok": True}))
    elif cmd == "search" and len(a) == 2:
        q = a[1].lower()
        ids = [c["id"] for c in all_chats()
               if q in (c.get("title") or "").lower() or any(q in (m.get("text") or "").lower() for m in c.get("messages", []))]
        print(json.dumps(ids))
    else:
        print(json.dumps({"error": "usage"}))
        sys.exit(1)


if __name__ == "__main__":
    main()
