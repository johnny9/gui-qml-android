// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15

import "../controls"
import "../components"

Page {
    id: root
    objectName: "phoneSettingsPage"
    background: null
    padding: 0
    clip: true

    property alias walletSettingsProvided: settingsView.walletSettingsProvided
    property alias activeWalletName: settingsView.activeWalletName
    property alias wallet: settingsView.wallet
    property PageStack activeWalletSettingsStack: null

    readonly property Item walletSettingsHost: settingsView.walletSettingsHost
    readonly property string selectedSectionId: settingsView.selectedSectionId
    readonly property SettingsView settingsView: settingsView
    readonly property NavigationSplitView splitView: settingsView.contentItem as NavigationSplitView

    signal selectWalletRequested()
    signal walletSettingsResetRequested()
    signal exitRequested()

    function selectSection(sectionId) {
        settingsView.showSectionPage(sectionId)
    }

    function showSectionList() {
        if (root.splitView && root.splitView.isCompact) {
            root.splitView.showPrimary()
        }
    }

    function handleBack() {
        if (exitConfirmationPopup.visible) {
            exitConfirmationPopup.cancel()
            return true
        }
        if (settingsView.selectedSectionId === "wallet"
                && root.activeWalletSettingsStack !== null
                && root.activeWalletSettingsStack.depth > 1) {
            root.activeWalletSettingsStack.pop()
            return true
        }
        if (settingsView.pageContainer && settingsView.pageContainer.canGoBack) {
            settingsView.pageContainer.pop()
            return true
        }
        if (root.splitView && root.splitView.isCompact
                && root.splitView.compactColumn === NavigationSplitView.Detail) {
            root.splitView.showPrimary()
            return true
        }
        return false
    }

    contentItem: SettingsView {
        id: settingsView
        objectName: "phoneSettingsView"
        showDoneButton: false
        showExitButton: true
        onSelectWalletRequested: root.selectWalletRequested()
        onWalletSettingsResetRequested: root.walletSettingsResetRequested()
        onExitRequested: exitConfirmationPopup.open()
    }

    AlertPopup {
        id: exitConfirmationPopup
        objectName: "phoneSettingsExitConfirmationPopup"
        parent: Overlay.overlay
        confirmOnReturn: false
        title: qsTr("Shut down Bitcoin Core?")
        message: qsTr("Shutting down stops the node and pauses syncing.")

        AlertAction {
            text: qsTr("Cancel")
            role: AlertAction.Cancel
            buttonObjectName: "phoneSettingsExitCancelButton"
        }

        AlertAction {
            text: qsTr("Shut down")
            role: AlertAction.Destructive
            buttonObjectName: "phoneSettingsExitConfirmButton"
            onTriggered: root.exitRequested()
        }
    }
}
