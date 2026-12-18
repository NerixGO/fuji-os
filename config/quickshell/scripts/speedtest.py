#!/usr/bin/env python3
"""Internet speed test for the bar's Network panel (Cloudflare's speed test servers, no account).

Prints one JSON object per line while it runs, so the panel can show the numbers live:
  {"phase": "ping", "ms": 14.2}
  {"phase": "download", "mbps": 87.5, "done": false}   (repeatedly, then done: true)
  {"phase": "upload", "mbps": 21.3, "done": false}
  {"phase": "finished"}            or {"phase": "error", "message": "..."}
"""
import json
import os
import sys
import time
import urllib.request

BASE = "https://speed.cloudflare.com"
UA = {"User-Agent": "Fuji-Speedtest/1.0"}


def say(**obj):
    print(json.dumps(obj), flush=True)


def ping():
    """Round trip to Cloudflare: a real ping (ICMP); without it, the median of tiny web requests."""
    import re
    import subprocess
    try:
        out = subprocess.run(["ping", "-c", "5", "-i", "0.2", "-q", "1.1.1.1"], capture_output=True, text=True, timeout=8).stdout
        m = re.search(r"= [\d.]+/([\d.]+)/", out)
        if m:
            return float(m.group(1))
    except (OSError, subprocess.TimeoutExpired):
        pass
    times = []
    for _ in range(6):
        t = time.perf_counter()
        with urllib.request.urlopen(urllib.request.Request(BASE + "/__down?bytes=0", headers=UA), timeout=8) as r:
            r.read()
        times.append((time.perf_counter() - t) * 1000)
    times.sort()
    return times[len(times) // 2]


def download(seconds=8):
    """Download big chunks for a few seconds, reporting the running speed."""
    total, start, last = 0, time.perf_counter(), 0
    while time.perf_counter() - start < seconds:
        req = urllib.request.Request(BASE + "/__down?bytes=50000000", headers=UA)
        with urllib.request.urlopen(req, timeout=15) as r:
            while True:
                chunk = r.read(65536)
                if not chunk:
                    break
                total += len(chunk)
                now = time.perf_counter()
                if now - last > 0.25:
                    say(phase="download", mbps=round(total * 8 / (now - start) / 1e6, 1), done=False)
                    last = now
                if now - start >= seconds:
                    break
    return total * 8 / (time.perf_counter() - start) / 1e6


def upload(seconds=6):
    """Upload chunks for a few seconds."""
    payload = os.urandom(4_000_000)
    total, start = 0, time.perf_counter()
    while time.perf_counter() - start < seconds:
        req = urllib.request.Request(BASE + "/__up", data=payload, headers=dict(UA, **{"Content-Type": "application/octet-stream"}), method="POST")
        with urllib.request.urlopen(req, timeout=20) as r:
            r.read()
        total += len(payload)
        say(phase="upload", mbps=round(total * 8 / (time.perf_counter() - start) / 1e6, 1), done=False)
    return total * 8 / (time.perf_counter() - start) / 1e6


def main():
    try:
        say(phase="ping", ms=round(ping(), 1))
        say(phase="download", mbps=round(download(), 1), done=True)
        say(phase="upload", mbps=round(upload(), 1), done=True)
        say(phase="finished")
    except Exception as e:
        say(phase="error", message="No connection to the speed test" if "urlopen" in repr(e) or "timed out" in str(e) else str(e))
        sys.exit(1)


if __name__ == "__main__":
    main()
