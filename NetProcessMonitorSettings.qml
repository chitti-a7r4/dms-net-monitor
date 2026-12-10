import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "netProcessMonitor"

    StyledText {
        width: parent.width
        text: "Network Monitor by App"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "System-wide per-app upload and download tracking via nethogs (includes user apps, root/system services, and TCP+UDP)."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    SelectionSetting {
        settingKey: "barMode"
        label: "DankBar Display Mode"
        description: "Choose what the pill displays directly in the bar"
        options: [
            {
                label: "Speeds + Top Active App (e.g. ↓ 17 KB/s ↑ 838 KB/s • ↑ whoopsie)",
                value: "rates_and_top"
            },
            {
                label: "Top Active App Only (e.g. ↑ whoopsie 838 KB/s)",
                value: "top_only"
            },
            {
                label: "Total Speeds Only (click to inspect apps)",
                value: "rates_only"
            }
        ]
        defaultValue: "rates_and_top"
    }

    SelectionSetting {
        settingKey: "refreshInterval"
        label: "Refresh Interval"
        description: "How often nethogs emits updated per-app speeds"
        options: [
            { label: "1 second (responsive)", value: "1" },
            { label: "2 seconds (balanced)", value: "2" },
            { label: "3 seconds", value: "3" },
            { label: "5 seconds (low overhead)", value: "5" }
        ]
        defaultValue: "2"
    }

    SliderSetting {
        settingKey: "uploadAlertKbps"
        label: "Upload Highlight Threshold"
        description: "Highlight upload speed in red when total upload exceeds this rate"
        minimum: 50
        maximum: 2000
        defaultValue: 250
        unit: "KB/s"
    }

    ToggleSetting {
        settingKey: "groupByApp"
        label: "Group Processes by App"
        description: "Combine multiple tabs/subprocesses (e.g., Firefox, Antigravity) into one row by default"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "hideIdleTopApp"
        label: "Hide Top App Label When Idle"
        description: "Hide the active app name in the bar pill when traffic is under 2 KB/s"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showSystemTag"
        label: "Show System / User Badges"
        description: "Badge background/root services (e.g., whoopsie, systemd-resolved) in the popout"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "includeVirtual"
        label: "Include Virtual & Bridge Interfaces"
        description: "Also monitor docker/br-/veth interfaces (off by default to avoid local container noise)"
        defaultValue: false
    }
}
