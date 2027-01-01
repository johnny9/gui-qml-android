// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"
import "../components"
import "../pages/node"
import "../pages/wallet"

Page {
    id: root
    objectName: "phoneShell"
    background: null
    padding: 0

    property bool walletEnabled: AppMode.walletEnabled
    property string activeTab: "node"
    property string pendingMigrationPath: ""

    readonly property WalletQmlModel activeWallet: root.walletEnabled
        && ApplicationModels.walletManager !== null
        && ApplicationModels.walletManager.isWalletLoaded
        ? ApplicationModels.walletManager.selectedWallet : null
    readonly property WalletHistoryRecoveryController compactFilterRecovery: root.activeWallet ? root.activeWallet.compactFilterRecovery : null
    readonly property WalletView activeView: {
        walletViews.count
        return root.viewForWallet(root.activeWallet)
    }
    readonly property bool walletTabSelected: root.walletEnabled
        && (root.activeTab === "activity" || root.activeTab === "send" || root.activeTab === "receive")
    readonly property Item walletSettingsHost: settingsLoader.item
        ? (settingsLoader.item as PhoneSettingsPage).walletSettingsHost : null
    readonly property bool walletSelectionOpen: walletSheet.visible
        || migrationRequiredPopup.visible
        || migrationPassphrasePopup.visible
        || (root.walletEnabled && ApplicationModels.walletManager !== null
            && ApplicationModels.walletManager.walletMigrationInProgress)
    readonly property alias walletViews: walletViews
    readonly property alias navigationController: navigationController

    signal addWallet()
    signal exitRequested()

    onWalletEnabledChanged: {
        if (!root.walletEnabled && (root.activeTab === "activity" || root.activeTab === "send" || root.activeTab === "receive")) {
            root.activeTab = "node"
        }
        if (root.walletEnabled && root.activeTab === "peers") {
            root.activeTab = "node"
        }
    }

    onActiveTabChanged: {
        if (root.activeTab === "peers" && !root.walletEnabled) {
            ApplicationModels.peerTableModel.startAutoRefresh()
        } else if (root.activeTab !== "node" || !phoneNodePage.canGoBack) {
            ApplicationModels.peerTableModel.stopAutoRefresh()
        }
        if (root.walletTabSelected && root.activeView) {
            root.activeView.currentTab = root.walletTabForId(root.activeTab)
        }
    }

    onActiveViewChanged: {
        if (root.walletTabSelected && root.activeView) {
            root.activeView.currentTab = root.walletTabForId(root.activeTab)
        }
    }

    Component.onDestruction: {
        ApplicationModels.peerTableModel.stopAutoRefresh()
    }

    function walletTabForId(tabId) {
        if (tabId === "send") return WalletView.Send
        if (tabId === "receive") return WalletView.Receive
        return WalletView.Activity
    }

    function tabIdForWalletTab(tab) {
        if (tab === WalletView.Send) return "send"
        if (tab === WalletView.Receive) return "receive"
        return "activity"
    }

    function viewForWallet(wallet) {
        if (!wallet) return null
        for (let index = 0; index < walletViews.count; ++index) {
            const view = walletViews.itemAt(index) as WalletView
            if (view && view.wallet === wallet) return view
        }
        return null
    }

    function selectTab(tabId) {
        if (!root.walletEnabled && (tabId === "activity" || tabId === "send" || tabId === "receive")) {
            return
        }
        if (root.walletEnabled && tabId === "peers") {
            root.openPeers()
            return
        }
        if (tabId === root.activeTab) {
            if (tabId === "node" && phoneNodePage.canGoBack) {
                phoneNodePage.resetToRoot()
            } else if (tabId === "settings" && settingsLoader.item) {
                (settingsLoader.item as PhoneSettingsPage).showSectionList()
            } else if (tabId === "activity" && root.activeView) {
                root.activeView.activityPage.returnToList()
            } else if (tabId === "send" && root.activeView) {
                root.activeView.sendPage.returnToSendForm()
            }
            return
        }
        root.activeTab = tabId
    }

    function showWalletTab(tab) {
        if (!root.walletEnabled) return
        const tabId = root.tabIdForWalletTab(tab)
        root.activeTab = tabId
        if (root.activeView) {
            root.activeView.currentTab = tab
        }
    }

    function navigateToTransaction(txid, outputIndex) {
        if (root.activeView) root.activeView.navigateToTransaction(txid, outputIndex)
    }

    function requestCloseWallet() {
        if (!root.activeWallet) return
        closeConfirmationPopup.walletName = root.activeWallet.name
        closeConfirmationPopup.open()
    }

    function startWalletBackup() {
        root.openSettingsRoute("backup")
    }

    function openWalletPassword(updating) {
        root.openSettingsRoute("password", updating)
    }

    function openSignVerifyMessage(initialTab) {
        root.openSettingsRoute("sign-verify-message", initialTab)
    }

    function openSettings(section) {
        root.openSettingsRoute(section)
    }

    function openUriImporter() {
        if (root.activeView) root.activeView.openUriImporter()
    }

    function openPsbtImporter() {
        if (root.activeView) root.activeView.openPsbtImporter()
    }

    function openConsole() {
        root.openSettings("rpc-console")
    }

    function openPeers() {
        if (!root.walletEnabled) {
            root.activeTab = "peers"
            return
        }
        root.activeTab = "node"
        phoneNodePage.openPeers()
    }

    function openNetworkTraffic() {
        root.openSettings("network-traffic")
    }

    function openNode() {
        phoneNodePage.resetToRoot()
        root.activeTab = "node"
    }

    function openWallet(wallet) {
        if (!root.walletEnabled || !wallet || wallet.available === false
                || !ApplicationModels.walletManager
                || ApplicationModels.walletManager.openWallets.indexOf(wallet) < 0) {
            return
        }
        if (ApplicationModels.walletManager.selectedWallet !== wallet) {
            ApplicationModels.walletManager.setSelectedWallet(wallet.name)
        }
        if (root.activeWallet === wallet) {
            root.showWalletTab(WalletView.Activity)
        }
    }

    function openActivity() {
        if (root.walletEnabled) root.showWalletTab(WalletView.Activity)
    }

    function openSend() {
        if (root.activeWallet !== null && root.activeWallet.historyIncomplete) return
        if (root.walletEnabled) root.showWalletTab(WalletView.Send)
    }

    function openReceive() {
        if (root.walletEnabled) root.showWalletTab(WalletView.Receive)
    }

    function toggleWalletSelection() {
        if (!root.walletEnabled || !ApplicationModels.walletManager || !ApplicationModels.walletManager.initialized) {
            return
        }
        if (walletSheet.visible) {
            walletSheet.close()
            return
        }
        ApplicationModels.walletListModel.listWalletDir()
        if (ApplicationModels.walletManager.noWalletsFound) {
            root.addWallet()
        } else {
            walletSheet.open()
        }
    }

    function openWalletSelection() {
        if (!root.walletEnabled || !ApplicationModels.walletManager || !ApplicationModels.walletManager.initialized) {
            return
        }
        ApplicationModels.walletListModel.listWalletDir()
        if (ApplicationModels.walletManager.noWalletsFound) {
            root.addWallet()
        } else {
            walletSheet.open()
        }
    }

    function openSettingsRoute(route, argument) {
        const walletRoutes = ["wallet", "addresses", "backup", "password", "sign-verify-message"]
        if (root.walletEnabled && walletRoutes.indexOf(route) >= 0 && route !== "wallet" && root.activeView) {
            root.activeView.openSettingsRoute(route, argument)
            return
        }
        const targetSection = walletRoutes.indexOf(route) >= 0 ? "wallet" : (route || "")
        if (targetSection.length === 0) {
            root.activeTab = "settings"
            if (settingsLoader.item) (settingsLoader.item as PhoneSettingsPage).showSectionList()
            return
        }
        root.showSettingsSection(targetSection)
    }

    function showSettingsSection(section) {
        navigationController.requestSettingsSection(section)
    }

    function handleBack() {
        if (walletSheet.visible) {
            walletSheet.close()
            return true
        }
        if (closeConfirmationPopup.visible) {
            closeConfirmationPopup.close()
            return true
        }
        if (loadErrorPopup.visible) {
            loadErrorPopup.close()
            return true
        }
        if (migrationRequiredPopup.visible && !migrationRequiredPopup.busy) {
            migrationRequiredPopup.close()
            return true
        }
        if (migrationPassphrasePopup.visible && !migrationPassphrasePopup.busy) {
            migrationPassphrasePopup.close()
            return true
        }
        if (snapshotStatusBanner.handleBack()) {
            return true
        }
        if (walletHistoryRecoveryBanner.handleBack()) {
            return true
        }
        if (root.activeTab === "node" && phoneNodePage.handleBack()) {
            return true
        }
        if (root.activeTab === "settings" && settingsLoader.item
                && (settingsLoader.item as PhoneSettingsPage).handleBack()) {
            return true
        }
        if (root.activeTab === "activity" && root.activeView && root.activeView.activityPage.depth > 1) {
            root.activeView.activityPage.returnToList()
            return true
        }
        if (root.activeTab === "send" && root.activeView && root.activeView.sendPage.depth > 1) {
            root.activeView.sendPage.returnToSendForm()
            return true
        }
        if (root.activeTab !== "node") {
            root.activeTab = "node"
            return true
        }
        return false
    }

    WalletNavigationController {
        id: navigationController
        activeWallet: root.activeWallet
        settingsTabActive: root.activeTab === "settings"
        settingsViewReady: settingsLoader.status === Loader.Ready && settingsLoader.item !== null
        walletSettingsVisible: root.activeView !== null && root.activeView.settingsVisible

        onOpenSettingsTabRequested: root.activeTab = "settings"
        onSelectSettingsSectionRequested: function(section) {
            if (settingsLoader.item) {
                (settingsLoader.item as PhoneSettingsPage).selectSection(section)
            }
        }
    }

    Connections {
        target: root.walletEnabled ? ApplicationModels.walletManager : null
        function onWalletLoadStateChanged(name, state, error) {
            if (state === WalletListModel.LoadError) {
                loadErrorPopup.message = error
                loadErrorPopup.open()
            }
        }
        function onWalletMigrationRequired(path) {
            root.pendingMigrationPath = path
            migrationRequiredPopup.errorText = ""
            migrationRequiredPopup.open()
        }
        function onWalletMigrationPassphraseRequired(path) {
            root.pendingMigrationPath = path
            migrationRequiredPopup.close()
            migrationPassphrasePopup.busy = false
            migrationPassphrasePopup.errorText = ""
            migrationPassphrasePopup.open()
        }
        function onWalletMigrationSucceeded() {
            root.pendingMigrationPath = ""
            migrationRequiredPopup.close()
            migrationPassphrasePopup.close()
        }
        function onWalletMigrationFailed() {
            if (root.pendingMigrationPath.length === 0) return
            if (ApplicationModels.walletManager.walletMigrationError.toLowerCase().indexOf("passphrase") !== -1) {
                const showPassphraseError = migrationPassphrasePopup.opened
                migrationRequiredPopup.close()
                migrationPassphrasePopup.busy = false
                migrationPassphrasePopup.errorText = showPassphraseError
                    ? ApplicationModels.walletManager.walletMigrationError : ""
                migrationPassphrasePopup.open()
            } else {
                migrationPassphrasePopup.busy = false
                migrationPassphrasePopup.close()
                migrationRequiredPopup.busy = false
                migrationRequiredPopup.errorText = ApplicationModels.walletManager.walletMigrationError
                migrationRequiredPopup.open()
            }
        }
    }

    header: PhoneTopBar {
        id: topBar
        walletEnabled: root.walletEnabled
        walletSheetOpen: walletSheet.visible
        activeWallet: root.activeWallet
        walletLoading: root.walletEnabled && ApplicationModels.walletManager !== null
            && !ApplicationModels.walletManager.initialized
        noWalletLoaded: !root.walletEnabled
            || ApplicationModels.walletManager === null
            || !ApplicationModels.walletManager.isWalletLoaded
            || root.activeWallet === null
            || !root.activeWallet.available
        noWalletsFound: root.walletEnabled && ApplicationModels.walletManager !== null
            && ApplicationModels.walletManager.noWalletsFound
        onWalletPillClicked: root.toggleWalletSelection()
    }

    footer: PhoneBottomBar {
        id: bottomBar
        walletEnabled: root.walletEnabled
        activeTab: root.activeTab
        renderingActive: root.visible
        onTabSelected: function(tabId) {
            root.selectTab(tabId)
        }
    }

    contentItem: Item {
        clip: true

        ColumnLayout {
            id: phoneBannerSlot
            objectName: "phoneBannerSlot"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 0
            z: 1

            SnapshotStatusBanner {
                id: snapshotStatusBanner
                objectName: "phoneSnapshotStatusBanner"
                Layout.fillWidth: true
                horizontalInset: Theme.space.pageCompact
                verticalInset: Theme.space.s
            }

            WalletHistoryRecovery {
                id: walletHistoryRecoveryBanner
                Layout.fillWidth: true
                recovery: root.compactFilterRecovery
                visible: root.walletEnabled
                    && ApplicationModels.walletManager !== null
                    && ApplicationModels.walletManager.isWalletLoaded
                    && root.compactFilterRecovery !== null
                    && root.compactFilterRecovery.visible
            }
        }

        Item {
            id: phoneContentHost
            anchors.top: phoneBannerSlot.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            clip: true

            Item {
                id: walletViewsHost
                objectName: "phoneWalletViewsHost"
                anchors.fill: parent
                visible: root.walletTabSelected && root.activeView !== null

                Repeater {
                    id: walletViews
                    model: root.walletEnabled && ApplicationModels.walletManager !== null
                        ? ApplicationModels.walletManager.openWalletsModel : null

                    WalletView {
                        id: walletView
                        anchors.fill: parent
                        navigationController: root.navigationController
                        active: walletView.wallet === root.activeWallet
                        visible: walletView.active
                        settingsHost: root.walletSettingsHost
                        focusFallback: root
                        onTabRequested: function(tab) {
                            if (walletView.active) root.showWalletTab(tab)
                        }
                        onSettingsRequested: {
                            if (walletView.active) root.showSettingsSection("wallet")
                        }
                        onWalletSelectionRequested: root.openWalletSelection()
                    }
                }
            }

            StackLayout {
                id: emptyWalletPages
                objectName: "phoneEmptyWalletPages"
                anchors.fill: parent
                visible: root.walletTabSelected && root.activeView === null
                currentIndex: root.activeTab === "send" ? 1 : (root.activeTab === "receive" ? 2 : 0)

                PhoneActivityPage {
                    wallet: null
                    loading: root.walletEnabled && ApplicationModels.walletManager !== null
                        && (!ApplicationModels.walletManager.initialized || ApplicationModels.walletManager.walletLoadInProgress)
                    noWalletsFound: root.walletEnabled && ApplicationModels.walletManager !== null
                        && ApplicationModels.walletManager.noWalletsFound
                    actionsEnabled: root.walletEnabled && ApplicationModels.walletManager !== null
                        && !ApplicationModels.walletManager.walletImportInProgress
                    onAddWalletRequested: root.addWallet()
                    onOpenWalletSelectionRequested: root.openWalletSelection()
                }

                PhoneSendPage {
                    wallet: null
                    loading: root.walletEnabled && ApplicationModels.walletManager !== null
                        && (!ApplicationModels.walletManager.initialized || ApplicationModels.walletManager.walletLoadInProgress)
                    noWalletsFound: root.walletEnabled && ApplicationModels.walletManager !== null
                        && ApplicationModels.walletManager.noWalletsFound
                    actionsEnabled: root.walletEnabled && ApplicationModels.walletManager !== null
                        && !ApplicationModels.walletManager.walletImportInProgress
                    onAddWalletRequested: root.addWallet()
                    onOpenWalletSelectionRequested: root.openWalletSelection()
                }

                PhoneReceivePage {
                    wallet: null
                    loading: root.walletEnabled && ApplicationModels.walletManager !== null
                        && (!ApplicationModels.walletManager.initialized || ApplicationModels.walletManager.walletLoadInProgress)
                    noWalletsFound: root.walletEnabled && ApplicationModels.walletManager !== null
                        && ApplicationModels.walletManager.noWalletsFound
                    actionsEnabled: root.walletEnabled && ApplicationModels.walletManager !== null
                        && !ApplicationModels.walletManager.walletImportInProgress
                    onAddWalletRequested: root.addWallet()
                    onOpenWalletSelectionRequested: root.openWalletSelection()
                }
            }

            StackLayout {
                id: sharedPages
                objectName: "phoneSharedPages"
                anchors.fill: parent
                visible: !root.walletTabSelected
                currentIndex: root.activeTab === "peers" ? 1 : (root.activeTab === "settings" ? 2 : 0)

                PhoneNodePage {
                    id: phoneNodePage
                    walletEnabled: root.walletEnabled
                    renderingActive: root.visible && root.activeTab === "node"
                    showSnapshotBanner: false
                    onPeersRequested: root.openPeers()
                }

                PeersView {
                    id: nodeOnlyPeersView
                    objectName: "phonePeersView"
                    showHeader: false
                    showBackButton: false
                }

                Item {
                    Loader {
                        id: settingsLoader
                        objectName: "phoneSettingsLoader"
                        anchors.fill: parent
                        property bool retainItem: false

                        active: root.activeTab === "settings" || retainItem
                        onLoaded: retainItem = true
                        sourceComponent: PhoneSettingsPage {
                            walletSettingsProvided: root.walletEnabled && root.activeView !== null
                            activeWalletName: root.activeWallet ? root.activeWallet.name : ""
                            activeWalletSettingsStack: root.activeView ? root.activeView.settingsStack : null
                            onSelectWalletRequested: root.openWalletSelection()
                            onExitRequested: root.exitRequested()
                            onWalletSettingsResetRequested: {
                                if (root.activeView) root.activeView.settingsStack.resetToRoot()
                            }
                        }
                    }
                }
            }
        }
    }

    PhoneWalletSheet {
        id: walletSheet
        model: root.walletEnabled ? ApplicationModels.walletListModel : null
        onAddWallet: root.addWallet()
        onWalletSettingsRequested: function(name, format) {
            ApplicationModels.walletManager.setSelectedWallet(name, format)
            root.openSettingsRoute("wallet")
        }
        onCloseWalletRequested: function(name) {
            closeConfirmationPopup.walletName = name
            closeConfirmationPopup.open()
        }
    }

    WalletMigrationPopup {
        id: migrationRequiredPopup
        parent: Overlay.overlay
        popupObjectName: "walletMigrationPopup"
        errorTextObjectName: "walletMigrationErrorText"
        cancelButtonObjectName: "walletMigrationCancelButton"
        confirmButtonObjectName: "walletMigrationConfirmButton"
        descriptionText: qsTr("This wallet uses a legacy format and needs to be updated before it can be opened.")
        busy: root.walletEnabled && ApplicationModels.walletManager !== null
            && ApplicationModels.walletManager.walletMigrationInProgress
        onConfirmed: {
            migrationRequiredPopup.errorText = ""
            migrationRequiredPopup.close()
            ApplicationModels.walletManager.migrateWallet(root.pendingMigrationPath, "")
        }
    }

    WalletPassphrasePopup {
        id: migrationPassphrasePopup
        parent: Overlay.overlay
        popupObjectName: "walletMigrationPassphrasePopup"
        passphraseFieldObjectName: "walletMigrationPassphraseField"
        errorTextObjectName: "walletMigrationPassphraseErrorText"
        cancelButtonObjectName: "walletMigrationPassphraseCancelButton"
        confirmButtonObjectName: "walletMigrationPassphraseConfirmButton"
        titleText: qsTr("Enter wallet password")
        descriptionText: qsTr("Enter the wallet password to complete the legacy wallet update.")
        confirmText: qsTr("Unlock and update")
        busyConfirmText: qsTr("Updating…")
        onSubmitted: function(passphrase) {
            migrationPassphrasePopup.busy = true
            ApplicationModels.walletManager.migrateWallet(root.pendingMigrationPath, passphrase)
        }
    }

    AlertPopup {
        id: loadErrorPopup
        objectName: "walletLoadErrorPopup"
        parent: Overlay.overlay
        title: qsTr("Failed to open wallet")
        messageObjectName: "walletLoadErrorPopupText"

        AlertAction {
            text: qsTr("OK")
            buttonObjectName: "walletLoadErrorPopupDismissButton"
        }
    }

    AlertPopup {
        id: closeConfirmationPopup
        objectName: "walletCloseConfirmationPopup"
        parent: Overlay.overlay
        confirmOnReturn: false
        title: qsTr("Close wallet?")

        property string walletName: ""
        message: ApplicationModels.optionsModel && ApplicationModels.optionsModel.prune
            ? qsTr("Do you want to close the wallet \"%1\"?\n\nThis node is pruned. Reopening a wallet later may require rescanning blocks that have been pruned.").arg(closeConfirmationPopup.walletName)
            : qsTr("Do you want to close the wallet \"%1\"?").arg(closeConfirmationPopup.walletName)

        AlertAction {
            text: qsTr("Cancel")
            role: AlertAction.Cancel
            buttonObjectName: "walletCloseConfirmationCancelButton"
        }
        AlertAction {
            text: qsTr("Close wallet")
            buttonObjectName: "walletCloseConfirmationConfirmButton"
            onTriggered: ApplicationModels.walletManager.closeWallet(closeConfirmationPopup.walletName)
        }
    }
}
