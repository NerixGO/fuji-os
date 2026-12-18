#!/usr/bin/env python3
"""System stats for the Quickshell system monitor, streamed as one JSON line every interval.

  sysmon.py [interval-seconds]      (default 0.5)

Reads the kernel directly (/proc, /sys): CPU total + per core (+ frequency, temperature), memory,
swap, network and disk throughput, NVMe temperature, battery and power draw, load, uptime, and the
top processes by *current* CPU use (measured between samples, unlike `ps`, which averages since
the process started). GPU stats come separately from `nvidia-smi` in the monitor itself.
"""
import glob
import json
import os
import sys
import time

INTERVAL = float(sys.argv[1]) if len(sys.argv) > 1 else 0.5
CLK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
NPROC_EVERY = 2  # process list every N samples (it's the most expensive part)


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return default


def hwmon(name):
    for d in glob.glob("/sys/class/hwmon/hwmon*"):
        if read(d + "/name").strip() == name:
            return d
    return None


CORETEMP = hwmon("coretemp")
NVME = hwmon("nvme")
BAT = "/sys/class/power_supply/BAT1"
AC = "/sys/class/power_supply/ACAD/online"


def cpu_times():
    out = []
    for line in read("/proc/stat").splitlines():
        if line.startswith("cpu"):
            f = line.split()
            vals = list(map(int, f[1:9]))
            idle = vals[3] + vals[4]
            out.append((sum(vals), idle))
    return out  # [total, cpu0, cpu1, ...]


def net_bytes():
    rx = tx = 0
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, data = line.split(":", 1)
        name = name.strip()
        if name == "lo" or name.startswith(("veth", "docker", "br-", "virbr")):
            continue
        f = data.split()
        rx += int(f[0])
        tx += int(f[8])
    return rx, tx


def disk_bytes():
    rd = wr = 0
    for line in read("/proc/diskstats").splitlines():
        f = line.split()
        # whole disks only (nvme0n1, sda), not partitions
        if f[2].startswith("nvme") and "p" not in f[2][4:] or (f[2].startswith("sd") and f[2][-1].isalpha()):
            rd += int(f[5]) * 512
            wr += int(f[9]) * 512
    return rd, wr


def meminfo():
    m = {}
    for line in read("/proc/meminfo").splitlines():
        k, v = line.split(":", 1)
        m[k] = int(v.split()[0]) * 1024
    used = m["MemTotal"] - m["MemAvailable"]
    return {
        "total": m["MemTotal"], "used": used, "available": m["MemAvailable"],
        "cached": m.get("Cached", 0) + m.get("Buffers", 0),
        "swapTotal": m.get("SwapTotal", 0), "swapUsed": m.get("SwapTotal", 0) - m.get("SwapFree", 0),
    }


def proc_samples():
    out = {}
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        s = read("/proc/%s/stat" % pid)
        if not s:
            continue
        try:
            r = s.rindex(")")
            name = s[s.index("(") + 1:r]
            f = s[r + 2:].split()
            ticks = int(f[11]) + int(f[12])
            rss = int(f[21]) * PAGE
            out[int(pid)] = (name, ticks, rss)
        except (ValueError, IndexError):
            continue
    return out


def temp(path):
    t = read(path).strip()
    return round(int(t) / 1000, 1) if t else None


prev_cpu = cpu_times()
prev_net = net_bytes()
prev_disk = disk_bytes()
prev_procs = proc_samples()
prev_proc_time = time.monotonic()
prev_time = time.monotonic()
n = 0
procs = []
time.sleep(INTERVAL)

while True:
    now = time.monotonic()
    dt = max(now - prev_time, 1e-3)

    cpu = cpu_times()
    usage = []
    for (t1, i1), (t0, i0) in zip(cpu, prev_cpu):
        dtot = t1 - t0
        usage.append(round(100 * (dtot - (i1 - i0)) / dtot, 1) if dtot > 0 else 0.0)
    prev_cpu = cpu

    net = net_bytes()
    disk = disk_bytes()
    rates = {
        "netDown": (net[0] - prev_net[0]) / dt, "netUp": (net[1] - prev_net[1]) / dt,
        "diskRead": (disk[0] - prev_disk[0]) / dt, "diskWrite": (disk[1] - prev_disk[1]) / dt,
    }
    prev_net, prev_disk = net, disk

    freqs = [int(x) for x in (read(p).strip() for p in glob.glob("/sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq")) if x]

    # Processes: CPU% from ticks used since the last sample (100% = one full core)
    if n % NPROC_EVERY == 0:
        cur = proc_samples()
        pdt = max(now - prev_proc_time, 1e-3)
        rows = []
        for pid, (name, ticks, rss) in cur.items():
            old = prev_procs.get(pid)
            cpu_pct = (ticks - old[1]) / CLK / pdt * 100 if old and old[0] == name else 0.0
            rows.append({"pid": pid, "name": name, "cpu": round(cpu_pct, 1), "mem": rss})
        prev_procs, prev_proc_time = cur, now
        procs = sorted(rows, key=lambda p: (-p["cpu"], -p["mem"]))

    st = os.statvfs("/")
    load = read("/proc/loadavg").split()
    bat_cap = read(BAT + "/capacity").strip()
    power = read(BAT + "/power_now").strip()

    print(json.dumps({
        "cpu": usage[0], "cores": usage[1:],
        "freq": round(sum(freqs) / len(freqs) / 1000) if freqs else 0,
        "cpuTemp": temp(CORETEMP + "/temp1_input") if CORETEMP else None,
        "mem": meminfo(),
        **rates,
        "disk": {"total": st.f_blocks * st.f_frsize, "used": (st.f_blocks - st.f_bfree) * st.f_frsize},
        "nvmeTemp": temp(NVME + "/temp1_input") if NVME else None,
        "battery": int(bat_cap) if bat_cap else None,
        "batteryStatus": read(BAT + "/status").strip(),
        "power": round(int(power) / 1e6, 1) if power else 0,
        "ac": read(AC).strip() == "1",
        "load": [float(x) for x in load[:3]] if load else [0, 0, 0],
        "uptime": float(read("/proc/uptime").split()[0]),
        "procs": procs,  # all of them, busiest first (the monitor filters / re-sorts)
        "procCount": len(procs),
    }), flush=True)

    n += 1
    prev_time = now
    time.sleep(max(0.05, INTERVAL - (time.monotonic() - now)))
