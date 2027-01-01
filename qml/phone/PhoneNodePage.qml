// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"
import "../controls/utils.js" as Utils
import "../components"
import "../pages/node"

Page {
    id: root
    objectName: "phoneNodePage"
    background: null
    padding: 0

    property bool walletEnabled: AppMode.walletEnabled
    property bool renderingActive: true
    property bool showSnapshotBanner: true
    property SnapshotStatusBanner activeSnapshotBanner: null
    readonly property bool canGoBack: nodeStack.depth > 1

    signal peersRequested()

    function openWindowPopup(methodName) {
        const win = ApplicationWindow.window
        if (win && typeof win[methodName] === "function") {
            win[methodName]()
        }
    }

    function openPeers() {
        ApplicationModels.peerTableModel.startAutoRefresh()
        if (nodeStack.depth > 1) return
        nodeStack.push(peersPageComponent)
    }

    function resetToRoot() {
        ApplicationModels.peerTableModel.stopAutoRefresh()
        if (nodeStack.depth > 1) {
            nodeStack.pop(null, StackView.Immediate)
        }
    }

    function handleBack() {
        if (root.activeSnapshotBanner && root.activeSnapshotBanner.handleBack()) {
            return true
        }
        if (nodeStack.depth > 1) {
            nodeStack.pop()
            ApplicationModels.peerTableModel.stopAutoRefresh()
            return true
        }
        return false
    }

    Component.onDestruction: {
        if (nodeStack.depth > 1) {
            ApplicationModels.peerTableModel.stopAutoRefresh()
        }
    }

    PageStack {
        id: nodeStack
        objectName: "phoneNodeStack"
        anchors.fill: parent
        initialItem: dashboardPage
    }

    Component {
        id: dashboardPage

        Page {
            id: dashboard
            objectName: "phoneNodeDashboard"
            background: Rectangle { color: Theme.color.background }
            padding: 0

            readonly property bool connected: ApplicationModels.nodeModel.numPeers > 0
            readonly property bool synced: ApplicationModels.nodeModel.initialSyncComplete
            readonly property bool paused: ApplicationModels.nodeModel.pause
            readonly property bool faulted: ApplicationModels.nodeModel.faulted
            readonly property bool offline: typeof networkStatusModel !== "undefined"
                && ApplicationModels.networkStatusModel !== null
                && ApplicationModels.networkStatusModel.networkOffline
            readonly property bool headerSyncActive: ApplicationModels.nodeModel.headerSyncActive
            readonly property real progressFraction: headerSyncActive
                ? ApplicationModels.nodeModel.headerSyncProgress
                : ApplicationModels.nodeModel.verificationProgress
            readonly property var syncState: Utils.formatRemainingSyncTime(ApplicationModels.nodeModel.remainingSyncTime)

            readonly property string statusSummaryText: {
                if (dashboard.faulted) return qsTr("Error")
                if (dashboard.offline) return qsTr("Offline")
                if (dashboard.paused) return qsTr("Paused")
                if (dashboard.connected && dashboard.synced) return qsTr("Synced")
                if (dashboard.connected && dashboard.headerSyncActive) {
                    return ApplicationModels.nodeModel.headerPresync
                        ? qsTr("Pre-syncing headers")
                        : qsTr("Syncing headers")
                }
                if (dashboard.connected) return qsTr("Syncing blocks")
                return qsTr("Connecting")
            }

            readonly property color statusSummaryColor: {
                if (dashboard.faulted || dashboard.offline) return Theme.color.dangerText
                if (dashboard.paused) return Theme.color.warningText
                if (dashboard.connected && dashboard.synced) return Theme.color.successText
                return Theme.color.accentText
            }

            readonly property string progressDisplayText: {
                if (dashboard.synced) return "100%"
                const pct = dashboard.progressFraction * 100
                let formatted = "0%"
                if (pct >= 99.9) formatted = "99.9%"
                else if (pct >= 1) formatted = Math.round(pct) + "%"
                else if (pct >= 0.1) formatted = pct.toFixed(1) + "%"
                else if (pct >= 0.01) formatted = pct.toFixed(2) + "%"
                if (dashboard.connected && !dashboard.paused && !dashboard.offline
                        && !dashboard.faulted && !dashboard.headerSyncActive
                        && !dashboard.syncState.estimating) {
                    return qsTr("%1 (%2)").arg(formatted).arg(dashboard.syncState.text)
                }
                return formatted
            }

            ScrollView {
                id: scrollView
                objectName: "phoneNodeScrollView"
                anchors.fill: parent
                clip: true
                contentWidth: scrollView.availableWidth
                contentHeight: contentColumn.implicitHeight + Theme.space.xxl * 2
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    id: contentColumn
                    anchors.top: parent.top
                    anchors.topMargin: Theme.space.xl
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.max(0, Math.min(scrollView.availableWidth - Theme.space.pageCompact * 2, 540))
                    spacing: Theme.space.xl

                    SnapshotStatusBanner {
                        id: dashboardSnapshotBanner
                        Layout.fillWidth: true
                        shown: root.showSnapshotBanner
                        horizontalInset: 0
                        verticalInset: 0
                        Component.onCompleted: root.activeSnapshotBanner = dashboardSnapshotBanner
                        Component.onDestruction: {
                            if (root.activeSnapshotBanner === dashboardSnapshotBanner) {
                                root.activeSnapshotBanner = null
                            }
                        }
                    }

                    Item {
                        id: clockHero
                        objectName: "phoneNodeBlockClockHero"
                        Layout.fillWidth: true
                        implicitHeight: Math.max(210, blockClock.height + Theme.space.m)

                        BlockClock {
                            id: blockClock
                            anchors.centerIn: parent
                            parentWidth: Math.max(160, Math.min(clockHero.width, 300))
                            parentHeight: Math.min(blockClock.parentWidth, 240)
                            showNetworkIndicator: false
                            renderingActive: root.renderingActive && nodeStack.depth === 1
                        }
                    }

                    FormSection {
                        id: statusSection
                        objectName: "phoneNodeStatusSection"
                        Layout.fillWidth: true
                        title: qsTr("Node status")

                        ValueRow {
                            objectName: "phoneNodeStateRow"
                            Layout.fillWidth: true
                            title: qsTr("Status")
                            value: dashboard.statusSummaryText
                            valueColor: dashboard.statusSummaryColor
                        }

                        ValueRow {
                            objectName: "phoneNodeHeightRow"
                            Layout.fillWidth: true
                            title: qsTr("Block height")
                            value: Number(ApplicationModels.nodeModel.blockTipHeight).toLocaleString(Qt.locale(), 'f', 0)
                            valueTextStyle: Theme.text.monoDescription
                        }

                        ValueRow {
                            objectName: "phoneNodeProgressRow"
                            Layout.fillWidth: true
                            title: qsTr("Sync progress")
                            value: dashboard.progressDisplayText
                        }

                        ValueRow {
                            objectName: "phoneNodePeersRow"
                            Layout.fillWidth: true
                            title: qsTr("Peers")
                            value: qsTr("%1 (%2 in / %3 out)")
                                .arg(ApplicationModels.nodeModel.numPeers)
                                .arg(ApplicationModels.nodeModel.numInboundPeers)
                                .arg(ApplicationModels.nodeModel.numOutboundPeers)
                            valueIconSource: Utils.nodeConnectionIcon(ApplicationModels.nodeModel.numPeers)
                            valueIconColor: Theme.color.neutral7
                        }

                        SwitchRow {
                            id: pauseSwitchRow
                            objectName: "phoneNodePauseSwitch"
                            Layout.fillWidth: true
                            title: qsTr("Pause network activity")
                            description: ApplicationModels.nodeModel.networkActionError.length > 0
                                ? ApplicationModels.nodeModel.networkActionError
                                : (dashboard.paused
                                    ? qsTr("Network sync is paused.")
                                    : qsTr("Temporarily pause peer connections and block downloads."))
                            checked: ApplicationModels.nodeModel.pause
                            enabled: ApplicationModels.nodeModel.networkActionReady
                                && !ApplicationModels.nodeModel.networkActionPending
                            showDivider: false
                            onToggled: ApplicationModels.nodeModel.pause = pauseSwitchRow.checked
                        }
                    }

                    FormSection {
                        id: actionsSection
                        objectName: "phoneNodeActionsSection"
                        Layout.fillWidth: true
                        title: qsTr("Network & diagnostics")

                        ListRow {
                            objectName: "phoneNodePeersAction"
                            Layout.fillWidth: true
                            title: qsTr("Peers")
                            description: ApplicationModels.nodeModel.numPeers === 1
                                ? qsTr("1 connected peer")
                                : qsTr("%1 connected peers").arg(ApplicationModels.nodeModel.numPeers)
                            showsDisclosureIndicator: true
                            onClicked: {
                                if (root.walletEnabled) {
                                    root.openPeers()
                                } else {
                                    root.peersRequested()
                                }
                            }
                        }

                        ListRow {
                            objectName: "phoneNodeInfoAction"
                            Layout.fillWidth: true
                            title: qsTr("Node information")
                            description: BuildInfo.fullClientVersion
                            showsDisclosureIndicator: true
                            showDivider: ApplicationModels.nodeModel.hasWarnings
                            onClicked: root.openWindowPopup("openNodeInformation")
                        }

                        ListRow {
                            objectName: "phoneNodeWarningsAction"
                            visible: ApplicationModels.nodeModel.hasWarnings
                            Layout.fillWidth: true
                            title: qsTr("Node warnings")
                            description: ApplicationModels.nodeModel.warnings
                            showsDisclosureIndicator: true
                            showDivider: false
                            onClicked: root.openWindowPopup("openNodeWarnings")
                        }
                    }
                }
            }
        }
    }

    Component {
        id: peersPageComponent

        PeersView {
            objectName: "phoneNodePeersView"
            showHeader: true
            showBackButton: true
            onBack: {
                nodeStack.pop()
                ApplicationModels.peerTableModel.stopAutoRefresh()
            }
        }
    }
}
