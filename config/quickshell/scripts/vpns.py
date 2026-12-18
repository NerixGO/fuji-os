#!/usr/bin/env python3
"""VPN and proxy services for the bar's Network panel: everything that's installed, each with on / off.

  vpns.py list            → [{"id", "name", "kind", "active", "detail"}]
  vpns.py toggle <id>     → {"ok": true} or {"error": "..."}

Knows: NetworkManager VPN and WireGuard profiles, Tailscale, Mullvad, Cloudflare WARP, ZeroTier,
ProtonVPN, NordVPN, the system proxy, and proxy programs run as systemd services (Xray, V2Ray,
sing-box, Clash / Mihomo, Shadowsocks, Tor, …).

Anything else: add it to ~/.config/fuji/services.json —
  [{"name": "Work proxy", "kind": "Proxy",
    "status": "systemctl --user is-active -q myproxy",   (exit 0 = on)
    "on": "systemctl --user start myproxy", "off": "systemctl --user stop myproxy"}]
A new built-in kind = one entry in KINDS below. Things that need admin rights go through pkexec (Fuji's
password dialog).
"""
import json
import os
import shutil
import subprocess
import sys


def run(*cmd, timeout=10):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.returncode, (r.stdout + r.stderr).strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, str(e)


def admin(*cmd):
    """Try as you; if that's not allowed, ask for the password (pkexec)."""
    code, out = run(*cmd, timeout=30)
    if code != 0 and any(w in out.lower() for w in ("access denied", "permission", "operator", "not permitted", "root")):
        code, out = run("pkexec", *cmd, timeout=60)
    return code, out


# ---------------------------------------------------------------- the kinds

def nm_list():
    out = []
    code, text = run("nmcli", "-t", "-f", "NAME,TYPE,ACTIVE", "connection", "show")
    for line in text.splitlines():
        parts = line.replace("\\:", "\0").split(":")
        if len(parts) != 3:
            continue
        name, kind, active = (p.replace("\0", ":") for p in parts)
        if kind in ("vpn", "wireguard"):
            out.append({"id": "nm:" + name, "name": name, "kind": "WireGuard" if kind == "wireguard" else "VPN",
                        "active": active == "yes", "detail": ""})
    return out


def nm_toggle(name, active):
    return run("nmcli", "connection", "down" if active else "up", "id", name, timeout=40)


def tailscale_list():
    if not shutil.which("tailscale"):
        return []
    code, text = run("tailscale", "status", "--json")
    try:
        d = json.loads(text)
    except ValueError:
        return [{"id": "tailscale", "name": "Tailscale", "kind": "Mesh VPN", "active": False, "detail": "not running"}]
    on = d.get("BackendState") == "Running"
    ips = (d.get("Self") or {}).get("TailscaleIPs") or []
    peers = sum(1 for p in (d.get("Peer") or {}).values() if p.get("Online"))
    detail = (ips[0] + ("  ·  " + str(peers) + (" device online" if peers == 1 else " devices online") if peers else "")) if on and ips else d.get("BackendState", "")
    return [{"id": "tailscale", "name": "Tailscale", "kind": "Mesh VPN", "active": on, "detail": detail}]


def mullvad_list():
    if not shutil.which("mullvad"):
        return []
    code, text = run("mullvad", "status")
    on = text.lower().startswith("connected")
    return [{"id": "mullvad", "name": "Mullvad", "kind": "VPN", "active": on, "detail": text.splitlines()[0] if text else ""}]


def warp_list():
    if not shutil.which("warp-cli"):
        return []
    code, text = run("warp-cli", "status")
    on = "connected" in text.lower() and "disconnected" not in text.lower()
    return [{"id": "warp", "name": "Cloudflare WARP", "kind": "VPN", "active": on, "detail": ""}]


def zerotier_list():
    if not shutil.which("zerotier-cli"):
        return []
    code, _ = run("systemctl", "is-active", "--quiet", "zerotier-one")
    return [{"id": "zerotier", "name": "ZeroTier", "kind": "Mesh VPN", "active": code == 0, "detail": ""}]


def proton_list():
    if not shutil.which("protonvpn-cli"):
        return []
    code, text = run("protonvpn-cli", "status")
    on = "connected" in text.lower() and "no active" not in text.lower()
    return [{"id": "proton", "name": "Proton VPN", "kind": "VPN", "active": on, "detail": ""}]


def nord_list():
    if not shutil.which("nordvpn"):
        return []
    code, text = run("nordvpn", "status")
    on = "status: connected" in text.lower()
    return [{"id": "nord", "name": "NordVPN", "kind": "VPN", "active": on, "detail": ""}]


def system_proxy_list():
    """The desktop's proxy setting (apps that follow GNOME's proxy settings). Only shown once set up."""
    if not shutil.which("gsettings"):
        return []
    code, host = run("gsettings", "get", "org.gnome.system.proxy.socks", "host")
    code2, http = run("gsettings", "get", "org.gnome.system.proxy.http", "host")
    _, mode = run("gsettings", "get", "org.gnome.system.proxy", "mode")
    _, auto = run("gsettings", "get", "org.gnome.system.proxy", "autoconfig-url")
    target = next((h.strip("'") for h in (host, http) if h.strip("'")), "") or auto.strip("'")
    if not target and mode.strip("'") == "none":
        return []
    on = mode.strip("'") in ("manual", "auto")
    return [{"id": "sysproxy", "name": "System proxy", "kind": "Proxy", "active": on, "detail": target}]


# proxy programs usually run as systemd units (yours or the system's)
PROXY_UNITS = {
    "xray": "Xray", "v2ray": "V2Ray", "sing-box": "sing-box", "clash": "Clash", "mihomo": "Mihomo",
    "clash-meta": "Clash Meta", "shadowsocks-libev": "Shadowsocks", "ss-local": "Shadowsocks",
    "hysteria": "Hysteria", "tor": "Tor", "privoxy": "Privoxy", "dnscrypt-proxy": "DNSCrypt",
    "openvpn-client@": "OpenVPN", "wg-quick@": "WireGuard",
}


def units(user):
    base = ["systemctl"] + (["--user"] if user else [])
    _, text = run(*base, "list-unit-files", "--type=service", "--no-legend", "--plain")
    _, active = run(*base, "list-units", "--type=service", "--no-legend", "--plain", "--state=active")
    running = {line.split()[0] for line in active.splitlines() if line.split()}
    names = {line.split()[0] for line in text.splitlines() if line.split()} | running
    out = []
    for unit in sorted(names):
        stem = unit.removesuffix(".service")
        for key, label in PROXY_UNITS.items():
            if key.endswith("@") and stem.startswith(key) and stem != key:
                label = label + " " + stem[len(key):]
            elif stem != key:
                continue
            elif key.endswith("@"):
                continue
            out.append({"id": ("user:" if user else "sys:") + unit, "name": label,
                        "kind": "VPN" if key in ("openvpn-client@", "wg-quick@") else "Proxy",
                        "active": unit in running, "detail": "" if user else "system service"})
            break
    return out


def units_list():
    return units(True) + units(False)


CUSTOM = os.path.expanduser("~/.config/fuji/services.json")


def custom_services():
    try:
        with open(CUSTOM) as f:
            return [s for s in json.load(f) if s.get("name") and s.get("on") and s.get("off")]
    except (OSError, ValueError, AttributeError):
        return []


def custom_list():
    out = []
    for i, s in enumerate(custom_services()):
        on = bool(s.get("status")) and subprocess.run(["sh", "-c", s["status"]], capture_output=True, timeout=10).returncode == 0
        out.append({"id": "custom:" + str(i), "name": s["name"], "kind": s.get("kind", "VPN"), "active": on,
                    "detail": s.get("detail", "")})
    return out


KINDS = [nm_list, tailscale_list, mullvad_list, warp_list, zerotier_list, proton_list, nord_list,
         system_proxy_list, units_list, custom_list]


def toggle(sid):
    current = next((s for s in all_services() if s["id"] == sid), None)
    if not current:
        return 1, "Not found"
    on = current["active"]
    if sid.startswith("nm:"):
        return nm_toggle(sid[3:], on)
    if sid == "tailscale":
        code, out = run("tailscale", "down" if on else "up", timeout=30)
        if code != 0:
            # not allowed yet: ask the password once and make you Tailscale's operator, so next time it just works
            user = os.environ.get("USER", "")
            code, out = run("pkexec", "sh", "-c", f'tailscale set --operator="$1" && tailscale {"down" if on else "up"}', "sh", user, timeout=60)
        return code, out
    if sid == "mullvad":
        return run("mullvad", "disconnect" if on else "connect", timeout=30)
    if sid == "warp":
        return run("warp-cli", "disconnect" if on else "connect", timeout=30)
    if sid == "proton":
        return run("protonvpn-cli", "disconnect", timeout=30) if on else run("protonvpn-cli", "connect", "--fastest", timeout=60)
    if sid == "nord":
        return run("nordvpn", "disconnect" if on else "connect", timeout=60)
    if sid == "sysproxy":
        if on:
            return run("gsettings", "set", "org.gnome.system.proxy", "mode", "none")
        _, auto = run("gsettings", "get", "org.gnome.system.proxy", "autoconfig-url")
        return run("gsettings", "set", "org.gnome.system.proxy", "mode", "auto" if auto.strip("'") else "manual")
    if sid.startswith("user:"):
        return run("systemctl", "--user", "stop" if on else "start", sid[5:], timeout=30)
    if sid.startswith("sys:"):
        return run("pkexec", "systemctl", "stop" if on else "start", sid[4:], timeout=60)
    if sid.startswith("custom:"):
        s = custom_services()[int(sid[7:])]
        r = subprocess.run(["sh", "-c", s["off" if on else "on"]], capture_output=True, text=True, timeout=60)
        return r.returncode, (r.stdout + r.stderr).strip()
    if sid == "zerotier":
        return run("pkexec", "systemctl", "stop" if on else "start", "zerotier-one", timeout=60)
    return 1, "Unknown service"


def all_services():
    out = []
    for kind in KINDS:
        try:
            out += kind()
        except Exception:
            continue
    return out


def main():
    a = sys.argv[1:]
    if not a or a[0] == "list":
        print(json.dumps(all_services()))
    elif a[0] == "toggle" and len(a) == 2:
        code, out = toggle(a[1])
        print(json.dumps({"ok": True} if code == 0 else {"error": out.splitlines()[-1] if out else "Didn't work"}))
    else:
        print(json.dumps({"error": "usage"}))


if __name__ == "__main__":
    main()
