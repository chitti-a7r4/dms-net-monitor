import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "./services"

PluginComponent {
    id: root

    layerNamespacePlugin: "net-process-monitor"

    property var popoutService: null

    readonly property string barMode: pluginData.barMode || "rates_and_top"
    readonly property int refreshInterval: Math.max(1, Math.min(30, parseInt(pluginData.refreshInterval || "2", 10) || 2))
    readonly property bool groupByAppDefault: pluginData.groupByApp !== undefined ? !!pluginData.groupByApp : true
    readonly property bool showSystemTag: pluginData.showSystemTag !== undefined ? !!pluginData.showSystemTag : true
    readonly property bool hideIdleTopApp: pluginData.hideIdleTopApp !== undefined ? !!pluginData.hideIdleTopApp : true
    readonly property bool includeVirtual: pluginData.includeVirtual !== undefined ? !!pluginData.includeVirtual : false
    readonly property real uploadAlertKbps: pluginData.uploadAlertKbps !== undefined ? Number(pluginData.uploadAlertKbps) : 250

    property string sortMode: "tx"      // "tx" | "rx" | "total"
    property string ownerFilter: "all"  // "all" | "user" | "system"
    property bool groupByApp: groupByAppDefault

    onGroupByAppDefaultChanged: groupByApp = groupByAppDefault

    function syncServiceConfig() {
        NetHogService.configure(refreshInterval, includeVirtual);
    }

    Component.onCompleted: {
        syncServiceConfig();
        NetHogService.registerConsumer();
    }

    Component.onDestruction: {
        NetHogService.unregisterConsumer();
    }

    onRefreshIntervalChanged: syncServiceConfig()
    onIncludeVirtualChanged: syncServiceConfig()

    readonly property real minTopBps: hideIdleTopApp ? 2048 : 100
    readonly property var dominantTopEntry: {
        const tx = NetHogService.topTx;
        const rx = NetHogService.topRx;
        const txVal = tx ? (Number(tx.txBps) || 0) : 0;
        const rxVal = rx ? (Number(rx.rxBps) || 0) : 0;
        if (txVal >= minTopBps && txVal >= rxVal) {
            return {
                dir: "↑",
                app: tx.app,
                bps: txVal,
                isUpload: true,
                isSystem: !!tx.isSystem
            };
        }
        if (rxVal >= minTopBps) {
            return {
                dir: "↓",
                app: rx.app,
                bps: rxVal,
                isUpload: false,
                isSystem: !!rx.isSystem
            };
        }
        return null;
    }

    readonly property bool uploadHigh: NetHogService.totalTxBps >= (uploadAlertKbps * 1024)
    readonly property string reserveRate: "88.8 MB/s"

    function shortAppName(name) {
        if (!name)
            return "";
        if (name.length <= 16)
            return name;
        return name.slice(0, 15) + "…";
    }

    function iconForApp(entry) {
        if (!entry)
            return "apps";
        if (entry.isUnknown)
            return "help_outline";
        const key = (entry.rawKey || entry.app || "").toLowerCase();
        if (key.includes("firefox") || key.includes("chrome") || key.includes("chromium") || key.includes("brave") || key.includes("vivaldi"))
            return "public";
        if (key.includes("telegram") || key.includes("discord") || key.includes("slack"))
            return "chat";
        if (key.includes("kdeconnect"))
            return "phonelink";
        if (key.includes("warp") || key.includes("tailscale"))
            return "vpn_lock";
        if (key.includes("agy") || key.includes("antigravity") || key.includes("code") || key.includes("codex") || key.includes("git") || key.includes("ssh") || key.includes("curl") || key.includes("python") || key.includes("node"))
            return "terminal";
        if (entry.isSystem)
            return "admin_panel_settings";
        return "apps";
    }

    popoutWidth: 480
    popoutHeight: 460

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingS

            DIcon {
                name: NetHogService.status === "needs_setup" ? "warning" : "swap_vert"
                size: root.iconSize
                color: {
                    if (NetHogService.status === "needs_setup")
                        return Theme.warning;
                    if (root.uploadHigh)
                        return Theme.error;
                    return Theme.widgetIconColor;
                }
                anchors.verticalCenter: parent.verticalCenter
            }

            // Mode: top_only
            Row {
                visible: root.barMode === "top_only"
                spacing: Theme.spacingXS
                anchors.verticalCenter: parent.verticalCenter

                StyledText {
                    visible: root.dominantTopEntry !== null
                    text: root.dominantTopEntry ? root.dominantTopEntry.dir : ""
                    font.pixelSize: root.textSize
                    font.weight: Theme.fontWeightBold
                    color: root.dominantTopEntry?.isUpload ? Theme.error : Theme.info
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    text: {
                        if (NetHogService.status === "needs_setup")
                            return "Setup needed";
                        if (root.dominantTopEntry)
                            return root.shortAppName(root.dominantTopEntry.app);
                        return "Net Idle";
                    }
                    font.pixelSize: root.textSize
                    color: root.dominantTopEntry?.isSystem ? Theme.warning : Theme.surfaceText
                    anchors.verticalCenter: parent.verticalCenter
                }

                NumericText {
                    visible: root.dominantTopEntry !== null
                    text: root.dominantTopEntry ? NetHogService.formatRate(root.dominantTopEntry.bps) : ""
                    reserveText: root.reserveRate
                    font.pixelSize: root.textSize
                    color: Theme.surfaceVariantText
                    horizontalAlignment: Text.AlignLeft
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Mode: rates_and_top or rates_only
            Row {
                visible: root.barMode !== "top_only"
                spacing: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    spacing: Theme.spacingXS
                    anchors.verticalCenter: parent.verticalCenter

                    StyledText {
                        text: "↓"
                        font.pixelSize: root.textSize
                        color: Theme.info
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    NumericText {
                        text: NetHogService.formatRate(NetHogService.totalRxBps)
                        reserveText: root.reserveRate
                        font.pixelSize: root.textSize
                        color: Theme.surfaceText
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideNone
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    spacing: Theme.spacingXS
                    anchors.verticalCenter: parent.verticalCenter

                    StyledText {
                        text: "↑"
                        font.pixelSize: root.textSize
                        color: Theme.error
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    NumericText {
                        text: NetHogService.formatRate(NetHogService.totalTxBps)
                        reserveText: root.reserveRate
                        font.pixelSize: root.textSize
                        color: root.uploadHigh ? Theme.error : Theme.surfaceText
                        font.weight: root.uploadHigh ? Theme.fontWeightBold : Theme.fontWeight
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideNone
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    visible: root.barMode === "rates_and_top" && (root.dominantTopEntry !== null || NetHogService.status === "needs_setup")
                    spacing: Theme.spacingXS
                    anchors.verticalCenter: parent.verticalCenter

                    StyledText {
                        text: "•"
                        font.pixelSize: root.textSize
                        color: Theme.surfaceVariantText
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    StyledText {
                        text: {
                            if (NetHogService.status === "needs_setup")
                                return "Setup";
                            if (!root.dominantTopEntry)
                                return "";
                            return root.dominantTopEntry.dir + " " + root.shortAppName(root.dominantTopEntry.app);
                        }
                        font.pixelSize: root.textSize
                        font.weight: Theme.fontWeightMedium
                        color: {
                            if (NetHogService.status === "needs_setup")
                                return Theme.warning;
                            if (root.dominantTopEntry?.isUpload)
                                return Theme.error;
                            return Theme.info;
                        }
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXXS

            DIcon {
                name: NetHogService.status === "needs_setup" ? "warning" : "swap_vert"
                size: root.iconSize
                color: root.uploadHigh ? Theme.error : Theme.widgetIconColor
                anchors.horizontalCenter: parent.horizontalCenter
            }

            NumericText {
                text: NetHogService.formatCompact(NetHogService.totalRxBps)
                font.pixelSize: root.textSize
                color: Theme.info
                anchors.horizontalCenter: parent.horizontalCenter
            }

            NumericText {
                text: NetHogService.formatCompact(NetHogService.totalTxBps)
                font.pixelSize: root.textSize
                color: Theme.error
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            id: popoutCol

            headerText: "Network Usage by App"
            detailsText: {
                const ifaces = NetHogService.interfaces.length > 0 ? NetHogService.interfaces.join(", ") : "No active interfaces";
                return ifaces + "  •  ↓ " + NetHogService.formatRate(NetHogService.totalRxBps) + "  •  ↑ " + NetHogService.formatRate(NetHogService.totalTxBps);
            }

            Column {
                id: bodyCol
                width: parent.width
                spacing: Theme.spacingS

                readonly property var displayedRows: {
                    const source = root.groupByApp ? NetHogService.apps : NetHogService.processes;
                    let list = (source || []).slice();
                    if (root.ownerFilter === "user") {
                        list = list.filter(item => !item.isSystem);
                    } else if (root.ownerFilter === "system") {
                        list = list.filter(item => !!item.isSystem);
                    }
                    list.sort((a, b) => {
                        if (root.sortMode === "tx") {
                            if (b.txBps !== a.txBps)
                                return b.txBps - a.txBps;
                            return b.rxBps - a.rxBps;
                        }
                        if (root.sortMode === "rx") {
                            if (b.rxBps !== a.rxBps)
                                return b.rxBps - a.rxBps;
                            return b.txBps - a.txBps;
                        }
                        return (b.txBps + b.rxBps) - (a.txBps + a.rxBps);
                    });
                    return list;
                }

                // Controls Row 1: Sort direction + Group toggle
                RowLayout {
                    width: parent.width
                    spacing: Theme.spacingS

                    DFilterChips {
                        Layout.fillWidth: true
                        model: ["Upload ↑", "Download ↓", "Total ⇅"]
                        currentIndex: root.sortMode === "tx" ? 0 : (root.sortMode === "rx" ? 1 : 2)
                        showCounts: false
                        chipPadding: Theme.spacingS
                        onSelectionChanged: index => {
                            root.sortMode = index === 0 ? "tx" : (index === 1 ? "rx" : "total");
                        }
                    }

                    DButton {
                        text: root.groupByApp ? "Grouped" : "PIDs"
                        iconName: root.groupByApp ? "layers" : "format_list_numbered"
                        variant: "tonal"
                        buttonHeight: Theme.buttonHeightXXS
                        onClicked: root.groupByApp = !root.groupByApp
                    }
                }

                // Controls Row 2: Owner filter
                DFilterChips {
                    width: parent.width
                    model: ["All", "My Apps", "System / Root"]
                    currentIndex: root.ownerFilter === "all" ? 0 : (root.ownerFilter === "user" ? 1 : 2)
                    showCounts: false
                    chipPadding: Theme.spacingM
                    onSelectionChanged: index => {
                        root.ownerFilter = index === 0 ? "all" : (index === 1 ? "user" : "system");
                    }
                }

                // Needs Setup / Error Banner
                StyledRect {
                    visible: NetHogService.status === "needs_setup" || NetHogService.status === "error"
                    width: parent.width
                    implicitHeight: setupCol.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.errorContainer

                    Column {
                        id: setupCol
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        StyledText {
                            width: parent.width
                            text: NetHogService.status === "needs_setup" ? "Packet Capture Capabilities Required" : "Monitor Error"
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Theme.fontWeightBold
                            color: Theme.onErrorContainer
                        }

                        StyledText {
                            width: parent.width
                            text: NetHogService.errorMessage || "Unable to read network traffic via nethogs."
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.onErrorContainer
                            wrapMode: Text.WordWrap
                        }

                        StyledText {
                            visible: NetHogService.setupCommand !== ""
                            width: parent.width
                            text: NetHogService.setupCommand
                            font.pixelSize: Theme.fontSizeSmall
                            font.family: Theme.monoFontFamily
                            color: Theme.onErrorContainer
                            wrapMode: Text.WrapAnywhere
                        }
                    }
                }

                // Empty State
                StyledRect {
                    visible: NetHogService.status === "ok" && bodyCol.displayedRows.length === 0
                    width: parent.width
                    height: Theme.listItemHeight * 2
                    radius: Theme.cornerRadius
                    color: Theme.cardSurface

                    Column {
                        anchors.centerIn: parent
                        spacing: Theme.spacingXS

                        DIcon {
                            name: "wifi_tethering"
                            size: Theme.iconSize
                            color: Theme.surfaceVariantText
                            anchors.horizontalCenter: parent.horizontalCenter
                        }

                        StyledText {
                            text: "No active network traffic right now"
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceVariantText
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }
                }

                // Live Per-App / Per-Process List
                DListView {
                    id: trafficList
                    visible: bodyCol.displayedRows.length > 0
                    width: parent.width
                    height: Math.min(Theme.listItemHeight * 6, Math.max(Theme.listItemHeight * 2, contentHeight))
                    clip: true
                    spacing: Theme.spacingXS
                    model: bodyCol.displayedRows

                    delegate: StyledRect {
                        required property var modelData
                        required property int index

                        width: trafficList.width
                        height: Theme.listItemHeight
                        radius: Theme.cornerRadius
                        color: rowMouse.containsMouse ? Theme.chipSurface : Theme.cardSurface

                        readonly property real shareRatio: {
                            if (root.sortMode === "tx") {
                                return NetHogService.totalTxBps > 0 ? Math.min(1, modelData.txBps / NetHogService.totalTxBps) : 0;
                            }
                            if (root.sortMode === "rx") {
                                return NetHogService.totalRxBps > 0 ? Math.min(1, modelData.rxBps / NetHogService.totalRxBps) : 0;
                            }
                            const tot = NetHogService.totalTxBps + NetHogService.totalRxBps;
                            return tot > 0 ? Math.min(1, (modelData.txBps + modelData.rxBps) / tot) : 0;
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.spacingM
                            anchors.rightMargin: Theme.spacingM
                            anchors.topMargin: Theme.spacingXS
                            anchors.bottomMargin: Theme.spacingS
                            spacing: Theme.spacingS

                            DIcon {
                                name: root.iconForApp(modelData)
                                size: Theme.iconSizeMedium
                                color: modelData.isSystem ? Theme.warning : Theme.primary
                                Layout.alignment: Qt.AlignVCenter
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spacingXXS

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spacingXS

                                    StyledText {
                                        text: modelData.app || "Unknown"
                                        font.pixelSize: Theme.fontSizeMedium
                                        font.weight: Theme.fontWeightMedium
                                        color: Theme.surfaceText
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    StyledRect {
                                        visible: root.showSystemTag && !!modelData.isSystem
                                        implicitWidth: sysTxt.implicitWidth + Theme.spacingS * 2
                                        implicitHeight: Theme.iconSizeSmall
                                        radius: Theme.cornerRadiusFull
                                        color: modelData.isUnknown ? Theme.chipSurface : Theme.warningHover

                                        StyledText {
                                            id: sysTxt
                                            anchors.centerIn: parent
                                            text: modelData.isUnknown ? "short-lived" : modelData.user
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.weight: Theme.fontWeightMedium
                                            color: modelData.isUnknown ? Theme.surfaceVariantText : Theme.warning
                                        }
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: {
                                        if (root.groupByApp) {
                                            const pids = modelData.pids || [];
                                            const pidStr = pids.length === 0 ? "kernel" : (pids.length === 1 ? "PID " + pids[0] : pids.length + " PIDs");
                                            return (modelData.user || "root") + "  •  " + pidStr;
                                        }
                                        return (modelData.user || "root") + (modelData.pid > 0 ? "  •  PID " + modelData.pid : "");
                                    }
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.surfaceVariantText
                                    elide: Text.ElideRight
                                }
                            }

                            ColumnLayout {
                                Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                                spacing: Theme.spacingXXS

                                Row {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: Theme.spacingXS

                                    StyledText {
                                        text: "↑"
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: modelData.txBps >= 100 ? Theme.error : Theme.surfaceVariantText
                                    }

                                    NumericText {
                                        text: NetHogService.formatRate(modelData.txBps)
                                        reserveText: "88.8 MB/s"
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: modelData.txBps >= 1024 ? Theme.fontWeightBold : Theme.fontWeight
                                        color: modelData.txBps >= 1024 ? Theme.error : Theme.surfaceVariantText
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                Row {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: Theme.spacingXS

                                    StyledText {
                                        text: "↓"
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: modelData.rxBps >= 100 ? Theme.info : Theme.surfaceVariantText
                                    }

                                    NumericText {
                                        text: NetHogService.formatRate(modelData.rxBps)
                                        reserveText: "88.8 MB/s"
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: modelData.rxBps >= 1024 ? Theme.fontWeightBold : Theme.fontWeight
                                        color: modelData.rxBps >= 1024 ? Theme.info : Theme.surfaceVariantText
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                            }
                        }

                        // Bandwidth proportion bar along bottom edge
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: Theme.spacingM
                            anchors.rightMargin: Theme.spacingM
                            anchors.bottomMargin: Theme.spacingXS
                            height: Theme.spacingXXS
                            radius: Theme.cornerRadiusXXS
                            color: Theme.outlineVariant
                            opacity: 0.45

                            Rectangle {
                                width: parent.width * shareRatio
                                height: parent.height
                                radius: Theme.cornerRadiusXXS
                                color: root.sortMode === "rx" ? Theme.info : (root.sortMode === "tx" ? Theme.error : Theme.primary)
                            }
                        }
                    }
                }

                // Footer
                RowLayout {
                    width: parent.width
                    spacing: Theme.spacingS

                    StyledText {
                        Layout.fillWidth: true
                        text: "nethogs (TCP+UDP) • " + root.refreshInterval + "s refresh"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                    }

                    DButton {
                        text: "System Monitor"
                        iconName: "monitoring"
                        variant: "tonal"
                        buttonHeight: Theme.buttonHeightXXS
                        onClicked: {
                            popoutCol.closePopout?.();
                            root.popoutService?.showProcessListModal();
                        }
                    }
                }
            }
        }
    }
}
