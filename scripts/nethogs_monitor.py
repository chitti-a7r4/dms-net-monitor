#!/usr/bin/env python3
"""Stream per-app and per-process network TX/RX rates via nethogs as JSON lines."""

import argparse
import json
import os
import pwd
import select
import shutil
import signal
import subprocess
import sys
import time
from typing import Dict, List, Optional, Tuple

VIRTUAL_PREFIXES = (
    "lo",
    "docker",
    "br-",
    "veth",
    "virbr",
    "waydroid",
    "vmnet",
    "vboxnet",
    "cni-",
    "flannel",
    "kube-",
    "cali",
    "tap",
)

FRIENDLY_APP_MAP = {
    "firefox": "Firefox",
    "firefox-bin": "Firefox",
    "chromium": "Chromium",
    "chrome": "Google Chrome",
    "google-chrome": "Google Chrome",
    "brave": "Brave",
    "vivaldi-bin": "Vivaldi",
    "telegram-desktop": "Telegram",
    "discord": "Discord",
    "slack": "Slack",
    "spotify": "Spotify",
    "agy": "Antigravity (agy)",
    "antigravity-ide": "Antigravity IDE",
    "code": "VS Code",
    "cursor": "Cursor",
    "codex": "Codex",
    "kdeconnectd": "KDE Connect",
    "whoopsie": "whoopsie (Crash Uploader)",
    "systemd-resolved": "systemd-resolved (DNS)",
    "snapd": "snapd",
    "apt": "apt",
    "apt-get": "apt-get",
    "dpkg": "dpkg",
    "warp-svc": "Cloudflare WARP",
    "tailscaled": "Tailscale",
    "syncthing": "Syncthing",
    "rclone": "rclone",
    "qbittorrent": "qBittorrent",
    "transmission-gtk": "Transmission",
    "curl": "curl",
    "wget": "wget",
    "git": "git",
    "ssh": "ssh",
    "scp": "scp",
    "rsync": "rsync",
    "python3": "Python",
    "node": "Node.js",
    "adb": "ADB",
    "scrcpy": "scrcpy",
}

_UID_CACHE: Dict[int, str] = {}
_CURRENT_UID = os.getuid()
_STOP = False


def _handle_signal(signum, frame):
    global _STOP
    _STOP = True


signal.signal(signal.SIGTERM, _handle_signal)
signal.signal(signal.SIGINT, _handle_signal)


def get_username(uid: int) -> str:
    if uid in _UID_CACHE:
        return _UID_CACHE[uid]
    try:
        name = pwd.getpwuid(uid).pw_name
    except KeyError:
        name = str(uid)
    _UID_CACHE[uid] = name
    return name


def read_sys_str(path: str) -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def get_active_interfaces(include_virtual: bool = False) -> List[str]:
    net_dir = "/sys/class/net"
    if not os.path.isdir(net_dir):
        return []
    active = []
    for iface in sorted(os.listdir(net_dir)):
        if iface == "lo":
            continue
        if not include_virtual and iface.startswith(VIRTUAL_PREFIXES):
            continue
        base = os.path.join(net_dir, iface)
        flags_raw = read_sys_str(os.path.join(base, "flags"))
        try:
            flags = int(flags_raw, 16)
        except ValueError:
            continue
        if not (flags & 0x1):  # IFF_UP
            continue
        state = read_sys_str(os.path.join(base, "operstate")).lower()
        carrier = read_sys_str(os.path.join(base, "carrier"))
        if state == "up" or carrier == "1":
            active.append(iface)
    return active


def find_nethogs() -> Optional[str]:
    for candidate in (shutil.which("nethogs"), "/usr/sbin/nethogs", "/usr/bin/nethogs", "/sbin/nethogs"):
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None


def resolve_proc_name(raw_prog: str, pid: int) -> Tuple[str, str]:
    """Return (friendly_name, raw_key) for a nethogs program path."""
    if raw_prog == "unknown TCP":
        return ("Unknown / Short-lived (TCP)", "unknown_tcp")
    if raw_prog == "unknown UDP":
        return ("Unknown / Short-lived (UDP)", "unknown_udp")
    if ":" in raw_prog and "-" in raw_prog and not raw_prog.startswith("/"):
        return (f"Socket ({raw_prog})", raw_prog)

    base = os.path.basename(raw_prog.rstrip("/")) or raw_prog

    # Handle Chromium/Electron /proc/self/exe subprocesses when readable
    if raw_prog == "/proc/self/exe" and pid > 0:
        cmdline = read_sys_str(f"/proc/{pid}/cmdline").replace("\x00", " ")
        if "Antigravity IDE" in cmdline:
            return ("Antigravity IDE", "antigravity-ide")
        comm = read_sys_str(f"/proc/{pid}/comm")
        if comm:
            base = comm

    if base in ("exe", "chrome", "chromium") and pid > 0:
        cmdline = read_sys_str(f"/proc/{pid}/cmdline").replace("\x00", " ")
        if "Antigravity IDE" in cmdline:
            return ("Antigravity IDE", "antigravity-ide")

    lower = base.lower()
    friendly = FRIENDLY_APP_MAP.get(lower, base)
    return (friendly, lower)


def parse_nethogs_line(line: str) -> Optional[dict]:
    """Parse one tab-separated nethogs -t line: <prog>/<pid>/<uid>\t<tx_kb>\t<rx_kb>."""
    if "\t" not in line:
        return None
    parts = line.rstrip("\r\n").split("\t")
    if len(parts) < 3:
        return None
    left, tx_s, rx_s = parts[0], parts[1], parts[2]
    try:
        tx_bps = max(0.0, float(tx_s) * 1024.0)
        rx_bps = max(0.0, float(rx_s) * 1024.0)
    except ValueError:
        return None

    proc_parts = left.rsplit("/", 2)
    if len(proc_parts) == 3 and proc_parts[1].isdigit() and proc_parts[2].isdigit():
        raw_prog = proc_parts[0]
        pid = int(proc_parts[1])
        uid = int(proc_parts[2])
    else:
        raw_prog = left
        pid = 0
        uid = 0

    friendly, raw_key = resolve_proc_name(raw_prog, pid)
    is_unknown = raw_key in ("unknown_tcp", "unknown_udp") or (pid == 0 and ":" in raw_prog and "-" in raw_prog)
    username = "kernel" if is_unknown and uid == 0 else get_username(uid)
    is_system = (uid != _CURRENT_UID) or is_unknown

    return {
        "pid": pid,
        "uid": uid,
        "user": username,
        "isSystem": is_system,
        "isUnknown": is_unknown,
        "app": friendly,
        "rawKey": raw_key,
        "raw": raw_prog,
        "txBps": round(tx_bps, 1),
        "rxBps": round(rx_bps, 1),
    }


def emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def build_snapshot(entries: List[dict], interfaces: List[str]) -> dict:
    total_tx = 0.0
    total_rx = 0.0
    grouped: Dict[Tuple[str, str], dict] = {}
    procs: List[dict] = []

    for item in entries:
        tx = item["txBps"]
        rx = item["rxBps"]
        total_tx += tx
        total_rx += rx

        if tx < 10.0 and rx < 10.0:
            continue

        if item["pid"] > 0 or item["isUnknown"]:
            procs.append({
                "pid": item["pid"],
                "app": item["app"],
                "raw": item["raw"],
                "user": item["user"],
                "isSystem": item["isSystem"],
                "isUnknown": item["isUnknown"],
                "txBps": round(tx, 1),
                "rxBps": round(rx, 1),
            })

        gkey = (item["rawKey"], item["user"])
        if gkey not in grouped:
            grouped[gkey] = {
                "app": item["app"],
                "rawKey": item["rawKey"],
                "user": item["user"],
                "isSystem": item["isSystem"],
                "isUnknown": item["isUnknown"],
                "pids": [item["pid"]] if item["pid"] > 0 else [],
                "txBps": tx,
                "rxBps": rx,
            }
        else:
            g = grouped[gkey]
            g["txBps"] += tx
            g["rxBps"] += rx
            if item["pid"] > 0 and item["pid"] not in g["pids"]:
                g["pids"].append(item["pid"])

    apps = []
    for g in grouped.values():
        g["txBps"] = round(g["txBps"], 1)
        g["rxBps"] = round(g["rxBps"], 1)
        apps.append(g)

    apps.sort(key=lambda x: (x["txBps"] + x["rxBps"], x["txBps"]), reverse=True)
    procs.sort(key=lambda x: (x["txBps"] + x["rxBps"], x["txBps"]), reverse=True)

    # Prefer named apps over "Unknown / Short-lived" when picking top bar badge if a named app has meaningful traffic
    named_tx = [a for a in apps if not a["isUnknown"] and a["txBps"] >= 100.0]
    named_rx = [a for a in apps if not a["isUnknown"] and a["rxBps"] >= 100.0]

    tx_candidates = named_tx or [a for a in apps if a["txBps"] >= 100.0]
    rx_candidates = named_rx or [a for a in apps if a["rxBps"] >= 100.0]

    top_tx = max(tx_candidates, key=lambda x: x["txBps"], default=None)
    top_rx = max(rx_candidates, key=lambda x: x["rxBps"], default=None)

    return {
        "status": "ok",
        "ts": round(time.time(), 2),
        "interfaces": interfaces,
        "totalTxBps": round(total_tx, 1),
        "totalRxBps": round(total_rx, 1),
        "topTx": top_tx,
        "topRx": top_rx,
        "apps": apps,
        "processes": procs,
    }


def terminate_proc(proc: Optional[subprocess.Popen]) -> None:
    if proc is None or proc.poll() is not None:
        return
    try:
        proc.terminate()
        proc.wait(timeout=1.5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()
    except OSError:
        pass


def main() -> int:
    parser = argparse.ArgumentParser(description="Stream nethogs per-app speeds as JSON lines")
    parser.add_argument("--interval", type=int, default=2, help="Refresh interval in seconds")
    parser.add_argument("--include-virtual", action="store_true", help="Include bridge/docker/veth interfaces")
    args = parser.parse_args()

    interval = max(1, min(30, args.interval))
    nethogs_bin = find_nethogs()
    if not nethogs_bin:
        emit({
            "status": "needs_setup",
            "error": "nethogs binary not found. Install nethogs with your package manager, then grant capture capabilities:",
            "command": "sudo setcap \"cap_net_admin,cap_net_raw,cap_dac_read_search,cap_sys_ptrace=eip\" \"$(command -v nethogs || echo /usr/sbin/nethogs)\"",
        })
        return 1

    while not _STOP:
        ifaces = get_active_interfaces(args.include_virtual)
        if not ifaces:
            emit({
                "status": "idle",
                "ts": round(time.time(), 2),
                "interfaces": [],
                "totalTxBps": 0.0,
                "totalRxBps": 0.0,
                "topTx": None,
                "topRx": None,
                "apps": [],
                "processes": [],
            })
            time.sleep(2.0)
            continue

        cmd = [nethogs_bin, "-t", "-C", "-d", str(interval), "-v", "0", *ifaces]
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )

        current_batch: List[dict] = []
        in_refresh = False
        last_iface_check = time.monotonic()

        try:
            while not _STOP and proc.poll() is None:
                now = time.monotonic()
                if now - last_iface_check >= 2.5:
                    last_iface_check = now
                    new_ifaces = get_active_interfaces(args.include_virtual)
                    if new_ifaces != ifaces:
                        break

                readable, _, _ = select.select([proc.stdout], [], [], 1.0)
                if not readable:
                    continue

                line = proc.stdout.readline()
                if not line:
                    break

                stripped = line.strip()
                if stripped == "Refreshing:":
                    if in_refresh:
                        emit(build_snapshot(current_batch, ifaces))
                    current_batch = []
                    in_refresh = True
                    continue

                if in_refresh and "\t" in line:
                    parsed = parse_nethogs_line(line)
                    if parsed is not None:
                        current_batch.append(parsed)

            rc = proc.poll()
            if rc is not None and rc != 0 and not _STOP:
                err_text = (proc.stderr.read() or "").strip() if proc.stderr else ""
                needs_caps = any(
                    tok in err_text.lower()
                    for tok in ("operation not permitted", "creating socket failed", "permission", "cap_")
                )
                emit({
                    "status": "needs_setup" if needs_caps else "error",
                    "error": err_text or f"nethogs exited with code {rc}",
                    "command": f"sudo setcap \"cap_net_admin,cap_net_raw,cap_dac_read_search,cap_sys_ptrace=eip\" {nethogs_bin}",
                })
                time.sleep(5.0)
        finally:
            terminate_proc(proc)

    return 0


if __name__ == "__main__":
    sys.exit(main())
