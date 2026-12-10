pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string status: "starting"
    property string errorMessage: ""
    property string setupCommand: ""
    property var interfaces: []
    property real totalTxBps: 0
    property real totalRxBps: 0
    property var topTx: null
    property var topRx: null
    property var apps: []
    property var processes: []

    property int refreshInterval: 2
    property bool includeVirtual: false
    property int _consumerCount: 0
    property bool _restarting: false
    property bool _runningEnabled: _consumerCount > 0

    readonly property string scriptPath: Qt.resolvedUrl("../scripts/nethogs_monitor.py").toString().replace(/^file:\/\//, "")

    function registerConsumer() {
        _consumerCount += 1;
    }

    function unregisterConsumer() {
        _consumerCount = Math.max(0, _consumerCount - 1);
    }

    function configure(intervalSec, virt) {
        const clamped = Math.max(1, Math.min(30, parseInt(intervalSec, 10) || 2));
        const nextVirt = !!virt;
        const changed = (clamped !== refreshInterval) || (nextVirt !== includeVirtual);
        refreshInterval = clamped;
        includeVirtual = nextVirt;
        if (changed && _runningEnabled) {
            restartMonitor();
        }
    }

    function restartMonitor() {
        _restarting = true;
        restartTimer.restart();
    }

    function formatRate(bytesPerSec) {
        if (!isFinite(bytesPerSec) || bytesPerSec <= 0)
            return "0 B/s";
        if (bytesPerSec < 1024)
            return bytesPerSec.toFixed(0) + " B/s";
        if (bytesPerSec < 1024 * 1024)
            return (bytesPerSec / 1024).toFixed(1) + " KB/s";
        if (bytesPerSec < 1024 * 1024 * 1024)
            return (bytesPerSec / (1024 * 1024)).toFixed(1) + " MB/s";
        return (bytesPerSec / (1024 * 1024 * 1024)).toFixed(2) + " GB/s";
    }

    function formatCompact(bytesPerSec) {
        if (!isFinite(bytesPerSec) || bytesPerSec <= 0)
            return "0K";
        if (bytesPerSec < 1024)
            return bytesPerSec.toFixed(0) + "B";
        if (bytesPerSec < 1024 * 1024)
            return Math.max(1, Math.round(bytesPerSec / 1024)) + "K";
        if (bytesPerSec < 1024 * 1024 * 1024)
            return (bytesPerSec / (1024 * 1024)).toFixed(1) + "M";
        return (bytesPerSec / (1024 * 1024 * 1024)).toFixed(1) + "G";
    }

    function _buildCommand() {
        const cmd = ["python3", root.scriptPath, "--interval", String(root.refreshInterval)];
        if (root.includeVirtual)
            cmd.push("--include-virtual");
        return cmd;
    }

    Timer {
        id: restartTimer
        interval: 250
        repeat: false
        onTriggered: {
            root._restarting = false;
        }
    }

    Process {
        id: monitorProcess
        command: root._buildCommand()
        running: root._runningEnabled && !root._restarting

        stdout: SplitParser {
            onRead: line => {
                const trimmed = line.trim();
                if (!trimmed)
                    return;
                let data;
                try {
                    data = JSON.parse(trimmed);
                } catch (e) {
                    return;
                }
                root.status = data.status || "ok";
                root.errorMessage = data.error || "";
                root.setupCommand = data.command || "";
                root.interfaces = Array.isArray(data.interfaces) ? data.interfaces : [];
                root.totalTxBps = Number(data.totalTxBps) || 0;
                root.totalRxBps = Number(data.totalRxBps) || 0;
                root.topTx = data.topTx || null;
                root.topRx = data.topRx || null;
                root.apps = Array.isArray(data.apps) ? data.apps : [];
                root.processes = Array.isArray(data.processes) ? data.processes : [];
            }
        }

        stderr: SplitParser {
            onRead: line => {
                if (line && line.trim())
                    console.warn("NetHogService stderr:", line.trim());
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (root._runningEnabled) {
                if (root.status !== "needs_setup")
                    root.status = "error";
                root._restarting = true;
                restartTimer.interval = root.status === "needs_setup" ? 5000 : 1500;
                restartTimer.restart();
            }
        }
    }
}
