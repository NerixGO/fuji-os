#!/usr/bin/env python3
"""Share a Wi-Fi network as a QR code (phones join by scanning it), for the bar's Network panel.

  wifiqr.py <ssid>   → {"ssid", "security", "password", "image"}   or {"error": "..."}

The password comes from NetworkManager's saved profile; the QR picture is written to the private
runtime folder ($XDG_RUNTIME_DIR, memory only, readable just by you) and replaced every time.
"""
import json
import os
import subprocess
import sys


def nm(*args):
    return subprocess.run(["nmcli", *args], capture_output=True, text=True, timeout=10).stdout.strip()


def profile_for(ssid):
    """The saved connection whose SSID is this one (its name can differ)."""
    for line in nm("-t", "-f", "NAME,TYPE", "connection", "show").splitlines():
        name, _, kind = line.rpartition(":")
        if kind == "802-11-wireless" and nm("-g", "802-11-wireless.ssid", "connection", "show", "id", name.replace("\\:", ":")) == ssid:
            return name.replace("\\:", ":")
    return None


def esc(s):
    for ch in "\\;,:\"":
        s = s.replace(ch, "\\" + ch)
    return s


def main():
    if len(sys.argv) != 2:
        print(json.dumps({"error": "usage: wifiqr.py <ssid>"}))
        return
    ssid = sys.argv[1]
    profile = profile_for(ssid)
    if not profile:
        print(json.dumps({"error": "This network isn't saved on this computer"}))
        return
    keymgmt = nm("-g", "802-11-wireless-security.key-mgmt", "connection", "show", "id", profile)
    password = nm("-s", "-g", "802-11-wireless-security.psk", "connection", "show", "id", profile)
    security = "nopass" if not keymgmt or keymgmt == "none" else "WEP" if keymgmt == "ieee8021x" and not password else "WPA"
    if security != "nopass" and not password:
        print(json.dumps({"error": "Couldn't read the saved password"}))
        return

    import segno
    text = f"WIFI:T:{security};S:{esc(ssid)};" + (f"P:{esc(password)};" if security != "nopass" else "") + ";"
    folder = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    image = os.path.join(folder, "fuji-wifi-qr.png")
    segno.make(text, error="m").save(image, scale=10, border=2, dark="#15151f", light="#ffffff")
    os.chmod(image, 0o600)
    print(json.dumps({"ssid": ssid, "security": security, "password": password, "image": image}))


if __name__ == "__main__":
    main()
