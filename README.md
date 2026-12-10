# Network Monitor by App (`netProcessMonitor`)

A [Dux Modular Shell (DMS)](https://github.com/duxlabs-dev/dux-shell) DankBar plugin that shows **system-wide per-app and per-service upload and download speeds** in real time, powered by `nethogs`.

Instead of only seeing total `↓` / `↑` bandwidth, you can immediately see **which app, browser, or background system service** (including `root`/system daemons and UDP/QUIC traffic) is using your connection — right from DankBar and its live popout.

![Network Monitor by App](screenshot.png)

## Why `nethogs` + `setcap`?

Unprivileged Linux tools (reading `/proc/<pid>/fd` + `tcp_diag`) have two blind spots:
1. **System/root services** (e.g., `whoopsie`, `snapd`, `systemd-resolved`, VPN daemons) cannot be mapped to a process by an unprivileged user.
2. **UDP traffic** (e.g., HTTP/3 QUIC in browsers, WireGuard/VPNs, WebRTC) has no per-socket kernel byte counters in `tcp_diag`.

Granting `nethogs` Linux packet-capture and process-lookup capabilities once (`setcap`) lets it inspect **all** active interfaces passively without running your desktop shell as root.

> **Does this use extra internet/network data?**
> **No — 0 bytes of extra network traffic.** `nethogs` uses `libpcap` to passively read packet headers already passing through your local kernel network interfaces. Its only overhead is local CPU time when scanning `/proc` on each refresh tick (configurable from `1s` to `5s`).

## Features

- **System-wide visibility**: Tracks user apps (`firefox`, `telegram-desktop`, IDEs, `curl`, etc.), system services (`whoopsie`, `systemd-resolved`, `geoclue`, `snapd`), and both **TCP + UDP/QUIC**.
- **3 DankBar display modes**:
  - `Speeds + Top Active App`: shows total `↓` / `↑` plus a live badge for the #1 active app (e.g. `• ↑ whoopsie`).
  - `Top Active App Only`: compact pill showing only the top active app and its speed.
  - `Total Speeds Only`: clean rate pill; click to inspect per-app traffic.
- **Upload highlight alert**: Highlights upload icon & rate when total upload exceeds a configurable KB/s threshold.
- **Interactive popout**:
  - Sort by **Upload ↑** (default), **Download ↓**, or **Total ⇅**.
  - Filter by **All**, **My Apps**, or **System / Root**.
  - Toggle between **Grouped by App** (combines multi-process browsers/IDEs) and **PIDs**.
  - Visual bandwidth share bars per row and a quick button to open DMS's built-in **System Monitor**.
- **Auto-interface tracking**: Automatically switches monitored interfaces as Wi-Fi, Ethernet, USB tethering (`enx*`), or VPN tunnels come up/down, while excluding local container bridges (`lo`, `docker*`, `br-*`, `veth*`) by default.

## Prerequisites

1. **Install `nethogs` and `python3`:**
   - **Ubuntu / Debian:**
     ```bash
     sudo apt install -y nethogs python3
     ```
   - **Arch Linux:**
     ```bash
     sudo pacman -S nethogs python
     ```
   - **Fedora:**
     ```bash
     sudo dnf install -y nethogs python3
     ```

2. **Grant passwordless packet-capture capabilities to `nethogs` (one-time):**
   ```bash
   sudo setcap "cap_net_admin,cap_net_raw,cap_dac_read_search,cap_sys_ptrace=eip" "$(command -v nethogs || echo /usr/sbin/nethogs)"
   ```
   *(Note: Linux package upgrades to `nethogs` overwrite file capabilities, so re-run this command if `nethogs` is ever updated.)*

## Installation

### Quick install (recommended)
```bash
git clone https://github.com/chitti-a7r4/dms-net-monitor.git
cd dms-net-monitor
./install.sh
```

### Manual install
```bash
ln -sfn /path/to/dms-net-monitor ~/.config/dms/plugins/netProcessMonitor
dms ipc call plugin-scan scan
dms ipc call plugins enable netProcessMonitor
```

Then open **DMS Settings → DankBar** and add **Network Monitor by App** (`netProcessMonitor`) to your bar (you can place it alongside or instead of the built-in `network_speed_monitor`).

## Settings

Configure in **DMS Settings → Plugins → Network Monitor by App**:

| Setting | Default | Description |
| --- | --- | --- |
| **DankBar Display Mode** | `Speeds + Top Active App` | Choose between `rates_and_top`, `top_only`, or `rates_only` |
| **Refresh Interval** | `2 seconds` | `1s`, `2s`, `3s`, or `5s` (`3s`/`5s` reduces CPU overhead) |
| **Upload Highlight Threshold** | `250 KB/s` | Highlight upload in red above this rate (`50–2000 KB/s`) |
| **Group Processes by App** | `true` | Combine multi-process apps (Firefox, Chromium, IDEs) into one row |
| **Hide Top App Label When Idle** | `true` | Hide the top app badge in the bar below `2 KB/s` |
| **Show System / User Badges** | `true` | Tag background/root services and short-lived sockets in the popout |
| **Include Virtual & Bridge Interfaces** | `false` | Monitor `docker*` / `br-*` / `veth*` traffic too |

## Troubleshooting

- **Popout shows "Packet Capture Capabilities Required":**
  Run the `sudo setcap ...` command printed in the banner (and verify with `getcap "$(command -v nethogs || echo /usr/sbin/nethogs)"`).
- **Seeing `Unknown / Short-lived (TCP/UDP)`:**
  Very brief connections (e.g., 100 ms `curl` calls or quick DNS lookups) can close between `nethogs` `/proc` scans. Long-lived transfers (uploads, downloads, streams, background sync) are mapped to their exact process and user.
- **High CPU usage on machines with many open FDs:**
  Increase **Refresh Interval** to `3 seconds` or `5 seconds` in plugin settings.

## Uninstall

```bash
dms ipc call plugins disable netProcessMonitor
rm -f ~/.config/dms/plugins/netProcessMonitor
```

To also remove the capabilities from `nethogs`:
```bash
sudo setcap -r "$(command -v nethogs || echo /usr/sbin/nethogs)"
```

## License

[MIT](LICENSE)
