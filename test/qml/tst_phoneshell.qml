// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Window 2.15
import QtTest 1.2
import org.bitcoincore.qt 1.0
import "../../qml/components"
import "../../qml/controls"
import "../../qml/pages"
import "../../qml/pages/wallet"
import "../../qml/phone"

TestCase {
    id: testCase
    name: "PhoneShell"
    when: windowShown
    visible: true
    width: 390
    height: 844

    property bool walletAvailable: true
    property bool preInitOnboardingRan: false
    property var windowUnderTest: null
    property var paymentUris: []
    property string originalMotionMode: ""
    property string originalPaletteId: ""
    property int originalDisplayUnit: BitcoinAmount.BTC
    property bool originalPrune: false

    Window {
        id: hostWindow
        width: 390
        height: 844
        visible: true
    }

    SignalSpy {
        id: shutdownSpy
        target: nodeModel
        signalName: "requestedShutdown"
    }

    Component {
        id: bottomBarComponent
        PhoneBottomBar {
            width: 390
        }
    }

    Component {
        id: topBarComponent
        PhoneTopBar {
            width: 390
        }
    }

    Component {
        id: nodePageComponent
        PhoneNodePage {
            width: 390
            height: 700
        }
    }

    Component {
        id: walletSheetComponent
        PhoneWalletSheet {}
    }

    Component {
        id: customWalletModelComponent
        ListModel {}
    }

    Component {
        id: phoneShellComponent
        PhoneShell {
            width: 390
            height: 844
        }
    }

    Component {
        id: mobileMainWindowComponent
        MainWindow {
            appModeDesktopForUi: false
            walletAvailableForUi: testCase.walletAvailable
            preInitOnboardingRanForUi: testCase.preInitOnboardingRan
            nativeMenuAvailableForUi: false
        }
    }

    function initTestCase() {
        originalMotionMode = Theme.motion.mode
        originalPaletteId = Theme.paletteId
        originalDisplayUnit = optionsModel.displayUnit
        originalPrune = optionsModel.prune
    }

    function init() {
        resetMocks()
    }

    function cleanup() {
        if (windowUnderTest) {
            windowUnderTest.close()
            windowUnderTest.destroy()
            windowUnderTest = null
            wait(0)
        }
        resetMocks()
        Theme.motion.mode = originalMotionMode
        Theme.paletteId = originalPaletteId
        optionsModel.displayUnit = originalDisplayUnit
        optionsModel.prune = originalPrune
    }

    function resetMocks() {
        walletManager.reset()
        walletManager.setInitialized(true)
        walletManager.setWalletLoaded(true)
        walletManager.setNoWalletsFound(false)
        walletManager.setOpenWallets([testWalletModel])
        walletManager.setSelectedWalletObject(testWalletModel)
        testWalletModel.available = true
        testWalletModel.historyIncomplete = false
        testWalletModel.compactFilterRecovery.reset()
        walletListModel.reset()
        walletListModel.setWalletDirLoaded(true)
        peerTableModel.stopAutoRefresh()
        nodeModel.numPeers = 0
        nodeModel.numInboundPeers = 0
        nodeModel.numOutboundPeers = 0
        nodeModel.initialSyncComplete = false
        nodeModel.verificationProgress = 0
        nodeModel.headerSyncProgress = 0
        nodeModel.remainingSyncTime = 0
        nodeModel.headerSyncActive = false
        nodeModel.headerPresync = false
        nodeModel.pause = false
        nodeModel.faulted = false
        nodeModel.fatalException = false
        nodeModel.setStartupErrorForTest("")
        nodeModel.setWarningsForTest([])
        nodeModel.blockTipHeight = 0
        networkStatusModel.networkOffline = false
        desktopWindowBehaviorModel.minimizeOnClose = false
        desktopTrayIconController.reset()
        paymentUriHandler.clearForTest()
        paymentUris = []
        shutdownSpy.clear()
    }

    function createMobileMain(walletEnabled, preInitOnboarding, noWalletsFound, walletDirLoaded, initialized) {
        const uris = paymentUris
        cleanup()
        for (const uri of uris) paymentUriHandler.queueForTest(uri)
        walletAvailable = walletEnabled
        preInitOnboardingRan = preInitOnboarding || false
        walletManager.setInitialized(initialized === undefined ? true : initialized)
        walletManager.setWalletLoaded(!noWalletsFound)
        walletManager.setNoWalletsFound(noWalletsFound || false)
        walletManager.setOpenWallets(noWalletsFound ? [] : [testWalletModel])
        walletManager.setSelectedWalletObject(noWalletsFound ? null : testWalletModel)
        walletListModel.setWalletDirLoaded(walletDirLoaded === undefined ? true : walletDirLoaded)
        windowUnderTest = mobileMainWindowComponent.createObject(null)
        verify(windowUnderTest !== null)
        wait(0)
        return windowUnderTest
    }

    function test_bottom_bar_wallet_vs_node_only_tabs() {
        const bar = createTemporaryObject(bottomBarComponent, testCase, {
            walletEnabled: true,
            activeTab: "node"
        })
        verify(bar !== null)
        verify(bar.implicitHeight >= 64)

        const activity = findChild(bar, "phoneTabActivity")
        const send = findChild(bar, "phoneTabSend")
        const receive = findChild(bar, "phoneTabReceive")
        const node = findChild(bar, "phoneTabNode")
        const peers = findChild(bar, "phoneTabPeers")
        const settings = findChild(bar, "phoneTabSettings")
        verify(activity !== null && send !== null && receive !== null)
        verify(node !== null && peers !== null && settings !== null)

        compare(activity.visible, true)
        compare(send.visible, true)
        compare(receive.visible, true)
        compare(node.visible, true)
        compare(peers.visible, false)
        compare(settings.visible, true)
        compare(node.checked, true)
        verify(node.implicitHeight >= 64)

        let selected = []
        bar.tabSelected.connect(function(tabId) { selected.push(tabId) })
        activity.clicked()
        send.clicked()
        receive.clicked()
        settings.clicked()
        compare(selected, ["activity", "send", "receive", "settings"])

        bar.walletEnabled = false
        compare(activity.visible, false)
        compare(send.visible, false)
        compare(receive.visible, false)
        compare(node.visible, true)
        compare(peers.visible, true)
        compare(settings.visible, true)

        peers.clicked()
        compare(selected[selected.length - 1], "peers")
    }

    function test_top_bar_wallet_pill_states_and_node_only_mode() {
        const bar = createTemporaryObject(topBarComponent, testCase, {
            walletEnabled: true,
            activeWallet: testWalletModel,
            noWalletLoaded: false,
            walletLoading: false,
            noWalletsFound: false
        })
        verify(bar !== null)

        const pill = findChild(bar, "phoneWalletPill")
        const nameText = findChild(bar, "phoneWalletPillName")
        const balanceText = findChild(bar, "phoneWalletPillBalance")
        const titleRow = findChild(bar, "phoneTopBarTitleRow")
        const skeleton = findChild(bar, "phoneWalletPillSkeleton")
        verify(pill !== null && nameText !== null && balanceText !== null && titleRow !== null && skeleton !== null)

        compare(pill.visible, true)
        compare(titleRow.visible, false)
        compare(skeleton.visible, false)
        compare(nameText.text, testWalletModel.displayName)
        compare(balanceText.visible, true)
        verify(pill.implicitHeight >= 48)

        let pillClicks = 0
        bar.walletPillClicked.connect(function() { pillClicks++ })
        pill.clicked()
        compare(pillClicks, 1)

        optionsModel.displayUnit = BitcoinAmount.SAT
        verify(balanceText.unit === "sat" || balanceText.unit === "sats")
        optionsModel.displayUnit = BitcoinAmount.BTC
        compare(balanceText.unit, "BTC")

        bar.noWalletLoaded = true
        compare(nameText.text, "Select wallet")
        compare(balanceText.visible, false)

        bar.noWalletsFound = true
        compare(nameText.text, "Add wallet")

        bar.walletLoading = true
        compare(skeleton.visible, true)

        bar.walletEnabled = false
        compare(pill.visible, false)
        compare(titleRow.visible, true)
        compare(findChild(bar, "phoneTopBarTitle").text, "Bitcoin Core (johnny9)")
    }

    function test_node_page_status_states_and_peers_drilldown() {
        const page = createTemporaryObject(nodePageComponent, hostWindow.contentItem, {
            walletEnabled: true
        })
        verify(page !== null)

        const stateRow = findChild(page, "phoneNodeStateRow")
        const heightRow = findChild(page, "phoneNodeHeightRow")
        const progressRow = findChild(page, "phoneNodeProgressRow")
        const peersRow = findChild(page, "phoneNodePeersRow")
        const pauseRow = findChild(page, "phoneNodePauseSwitch")
        const peersAction = findChild(page, "phoneNodePeersAction")
        const warningsAction = findChild(page, "phoneNodeWarningsAction")
        verify(stateRow !== null && heightRow !== null && progressRow !== null && peersRow !== null)
        verify(pauseRow !== null && peersAction !== null && warningsAction !== null)

        compare(stateRow.value, "Connecting")
        compare(warningsAction.visible, false)

        nodeModel.numPeers = 4
        nodeModel.numInboundPeers = 1
        nodeModel.numOutboundPeers = 3
        nodeModel.blockTipHeight = 840000
        nodeModel.verificationProgress = 0.5
        compare(stateRow.value, "Syncing blocks")
        compare(progressRow.value, "50%")
        verify(peersRow.value.indexOf("4") >= 0)

        nodeModel.headerSyncActive = true
        nodeModel.headerPresync = true
        compare(stateRow.value, "Pre-syncing headers")
        nodeModel.headerPresync = false
        compare(stateRow.value, "Syncing headers")
        nodeModel.headerSyncActive = false

        nodeModel.initialSyncComplete = true
        compare(stateRow.value, "Synced")
        compare(progressRow.value, "100%")

        nodeModel.pause = true
        compare(stateRow.value, "Paused")
        nodeModel.pause = false

        networkStatusModel.networkOffline = true
        compare(stateRow.value, "Offline")
        networkStatusModel.networkOffline = false

        nodeModel.faulted = true
        compare(stateRow.value, "Error")
        nodeModel.faulted = false

        nodeModel.setWarningsForTest(["Warning test"])
        compare(warningsAction.visible, true)
        nodeModel.setWarningsForTest([])
        compare(warningsAction.visible, false)

        // Wallet-enabled mode pushes nested PeersView and manages auto-refresh.
        compare(page.canGoBack, false)
        peersAction.clicked()
        tryCompare(page, "canGoBack", true)
        tryCompare(peerTableModel, "autoRefreshActive", true)
        verify(findChild(page, "phoneNodePeersView") !== null)

        compare(page.handleBack(), true)
        tryCompare(page, "canGoBack", false)
        tryCompare(peerTableModel, "autoRefreshActive", false)
        compare(page.handleBack(), false)

        // Node-only mode emits peersRequested instead of pushing nested peers.
        let peersSignals = 0
        page.peersRequested.connect(function() { peersSignals++ })
        page.walletEnabled = false
        peersAction.clicked()
        compare(peersSignals, 1)
        compare(page.canGoBack, false)
    }

    function test_wallet_sheet_lists_switches_and_triggers_actions() {
        walletManager.setOpenWallets([testWalletModel, testSecondWalletModel])
        walletManager.setSelectedWalletObject(testWalletModel)
        const model = createTemporaryObject(customWalletModelComponent, testCase)
        verify(model !== null)
        model.append({
            name: testWalletModel.name, displayName: testWalletModel.displayName,
            format: "sqlite", loadState: WalletListModel.Open, errorMessage: "",
            balance: "1.25000000", balanceSatoshi: 125000000, keySchemeKind: 0,
            importing: false, walletSection: "open"
        })
        model.append({
            name: testSecondWalletModel.name, displayName: testSecondWalletModel.displayName,
            format: "sqlite", loadState: WalletListModel.Open, errorMessage: "",
            balance: "0.50000000", balanceSatoshi: 50000000, keySchemeKind: 0,
            importing: false, walletSection: "open"
        })
        model.append({
            name: "cold_backup", displayName: "Cold Backup",
            format: "sqlite", loadState: WalletListModel.Closed, errorMessage: "",
            balance: "0.00000000", balanceSatoshi: 0, keySchemeKind: 0,
            importing: false, walletSection: "closed"
        })

        const sheet = createTemporaryObject(walletSheetComponent, hostWindow.contentItem, {
            model: model
        })
        verify(sheet !== null)

        let addCalls = 0
        let settingsArgs = null
        let closedName = ""
        sheet.addWallet.connect(function() { addCalls++ })
        sheet.walletSettingsRequested.connect(function(name, format) { settingsArgs = [name, format] })
        sheet.closeWalletRequested.connect(function(name) { closedName = name })

        sheet.open()
        tryCompare(sheet, "opened", true)

        const list = findChild(sheet, "phoneWalletSheetList")
        verify(list !== null)
        compare(list.count, 3)

        let firstRow = null
        let secondRow = null
        tryVerify(function() {
            firstRow = findChild(list, "phoneWalletSheetItem_" + testWalletModel.name)
            secondRow = findChild(list, "phoneWalletSheetItem_" + testSecondWalletModel.name)
            return firstRow !== null && firstRow.height > 0 && secondRow !== null && secondRow.height > 0
        })

        const activeBadge = findChild(firstRow, "phoneWalletSheetActiveBadge_" + testWalletModel.name)
        const secondBadge = findChild(secondRow, "phoneWalletSheetActiveBadge_" + testSecondWalletModel.name)
        verify(activeBadge !== null && secondBadge !== null)
        compare(activeBadge.visible, true)
        compare(secondBadge.visible, false)

        // Inline settings action closes sheet and emits walletSettingsRequested.
        const settingsBtn = findChild(firstRow, "phoneWalletSheetSettings_" + testWalletModel.name)
        verify(settingsBtn !== null)
        settingsBtn.clicked()
        tryCompare(sheet, "visible", false)
        compare(settingsArgs, [testWalletModel.name, "sqlite"])

        // Inline close action closes sheet and emits closeWalletRequested.
        sheet.open()
        tryCompare(sheet, "opened", true)
        let closeBtn = null
        tryVerify(function() {
            closeBtn = findChild(list, "phoneWalletSheetClose_" + testWalletModel.name)
            return closeBtn !== null
        })
        closeBtn.clicked()
        tryCompare(sheet, "visible", false)
        compare(closedName, testWalletModel.name)

        // Clicking an open wallet selects it and closes sheet.
        sheet.open()
        tryCompare(sheet, "opened", true)
        tryVerify(function() {
            secondRow = findChild(list, "phoneWalletSheetItem_" + testSecondWalletModel.name)
            return secondRow !== null && secondRow.height > 0
        })
        secondRow.clicked()
        compare(walletManager.lastSelectedWalletName, testSecondWalletModel.name)
        tryCompare(sheet, "visible", false)

        // Add wallet button emits addWallet and closes sheet.
        sheet.open()
        tryCompare(sheet, "opened", true)
        findChild(sheet, "phoneWalletSheetAddButton").clicked()
        tryCompare(sheet, "visible", false)
        compare(addCalls, 1)

        // Empty list renders empty state placeholder.
        model.clear()
        sheet.open()
        tryCompare(sheet, "opened", true)
        tryCompare(list, "count", 0)
        tryCompare(findChild(sheet, "phoneWalletSheetEmpty"), "visible", true)
        sheet.close()
        tryCompare(sheet, "visible", false)
    }

    function test_wallet_sheet_layout_alignment_and_add_button_icon() {
        walletManager.setOpenWallets([testWalletModel])
        walletManager.setSelectedWalletObject(testWalletModel)
        const model = createTemporaryObject(customWalletModelComponent, testCase)
        verify(model !== null)
        model.append({
            name: testWalletModel.name, displayName: testWalletModel.displayName,
            format: "sqlite", loadState: WalletListModel.Open, errorMessage: "",
            balance: "1.25000000", balanceSatoshi: 125000000, keySchemeKind: 0,
            importing: false, walletSection: "open"
        })

        const sheet = createTemporaryObject(walletSheetComponent, hostWindow.contentItem, {
            model: model
        })
        verify(sheet !== null)
        sheet.open()
        tryCompare(sheet, "opened", true)

        const list = findChild(sheet, "phoneWalletSheetList")
        const title = findChild(sheet, "phoneWalletSheetTitle")
        const closeBtn = findChild(sheet, "phoneWalletSheetCloseButton")
        const addBtn = findChild(sheet, "phoneWalletSheetAddButton")
        const addIcon = findChild(addBtn, "phoneWalletSheetAddButtonIcon")
        verify(list !== null && title !== null && closeBtn !== null && addBtn !== null && addIcon !== null)

        let row = null
        tryVerify(function() {
            row = findChild(list, "phoneWalletSheetItem_" + testWalletModel.name)
            return row !== null && row.height > 0
        })

        const sheetContent = sheet.contentItem
        const titlePos = title.mapToItem(sheetContent, 0, 0)
        const closePos = closeBtn.mapToItem(sheetContent, 0, 0)
        const rowPos = row.mapToItem(sheetContent, 0, 0)
        const addPos = addBtn.mapToItem(sheetContent, 0, 0)

        // Header, wallet card, and footer button share identical horizontal margins.
        compare(Math.round(titlePos.x), Theme.space.l)
        compare(Math.round(rowPos.x), Theme.space.l)
        compare(Math.round(addPos.x), Theme.space.l)
        compare(Math.round(sheetContent.width - (closePos.x + closeBtn.width)), Theme.space.l)
        compare(Math.round(sheetContent.width - (rowPos.x + row.width)), Theme.space.l)
        compare(Math.round(sheetContent.width - (addPos.x + addBtn.width)), Theme.space.l)

        // Footer button keeps balanced bottom padding instead of sitting flush on the bottom edge.
        compare(Math.round(sheetContent.height - (addPos.y + addBtn.height)), Theme.space.l)

        // Add button icon uses Theme.size.icon.l without extra Button padding or HiDPI bloat.
        compare(addBtn.iconSize, Theme.size.icon.l)
        compare(Math.round(addIcon.width), Theme.size.icon.l)
        compare(Math.round(addIcon.height), Theme.size.icon.l)

        sheet.close()
        tryCompare(sheet, "visible", false)
    }

    function test_phone_shell_tabs_no_wallet_and_back_navigation() {
        const shell = createTemporaryObject(phoneShellComponent, hostWindow.contentItem, {
            walletEnabled: true
        })
        verify(shell !== null)
        compare(shell.activeTab, "node")
        compare(shell.handleBack(), false)

        // Switch across wallet tabs and verify activeView.currentTab tracks.
        shell.openActivity()
        compare(shell.activeTab, "activity")
        verify(shell.activeView !== null)
        compare(shell.activeView.currentTab, WalletView.Activity)

        shell.openSend()
        compare(shell.activeTab, "send")
        compare(shell.activeView.currentTab, WalletView.Send)

        shell.openReceive()
        compare(shell.activeTab, "receive")
        compare(shell.activeView.currentTab, WalletView.Receive)

        // Back from non-node tab returns to node tab.
        compare(shell.handleBack(), true)
        compare(shell.activeTab, "node")
        compare(shell.handleBack(), false)

        // Settings is lazily loaded and retained; compact detail pops before leaving tab.
        const settingsLoader = findChild(shell, "phoneSettingsLoader")
        verify(settingsLoader !== null)
        compare(settingsLoader.active, false)

        shell.openSettings("display")
        tryCompare(shell, "activeTab", "settings")
        tryCompare(settingsLoader, "active", true)
        tryVerify(function() { return settingsLoader.item !== null })
        const settingsPage = settingsLoader.item
        compare(settingsPage.objectName, "phoneSettingsPage")

        if (settingsPage.splitView && settingsPage.splitView.isCompact) {
            tryCompare(settingsPage.splitView, "compactColumn", NavigationSplitView.Detail)
            compare(shell.handleBack(), true)
            compare(shell.activeTab, "settings")
            tryCompare(settingsPage.splitView, "compactColumn", NavigationSplitView.Primary)
        }
        compare(shell.handleBack(), true)
        compare(shell.activeTab, "node")
        compare(settingsLoader.item, settingsPage)

        // Wallet sheet takes precedence in handleBack().
        shell.openWalletSelection()
        compare(walletListModel.listWalletDirCalls, 1)
        const sheet = findChild(shell, "phoneWalletSheet")
        tryCompare(sheet, "opened", true)
        compare(shell.walletSelectionOpen, true)
        compare(shell.handleBack(), true)
        tryCompare(sheet, "visible", false)
        compare(shell.walletSelectionOpen, false)

        // Close confirmation popup respects prune warning and ignores Return key.
        optionsModel.prune = true
        shell.requestCloseWallet()
        const closePopup = findChild(shell, "walletCloseConfirmationPopup")
        tryCompare(closePopup, "opened", true)
        verify(closePopup.message.indexOf("pruned") !== -1)
        keyClick(Qt.Key_Return)
        compare(closePopup.opened, true)
        compare(shell.handleBack(), true)
        tryCompare(closePopup, "visible", false)

        // When no wallet is loaded, wallet tabs show PhoneNoWalletCard CTA.
        walletManager.setOpenWallets([])
        walletManager.setWalletLoaded(false)
        walletManager.setSelectedWalletObject(null)
        shell.openActivity()
        compare(findChild(shell, "phoneWalletViewsHost").visible, false)
        compare(findChild(shell, "phoneEmptyWalletPages").visible, true)
        compare(findChild(shell, "phoneActivityEmptyCard").visible, true)

        let addRequested = 0
        shell.addWallet.connect(function() { addRequested++ })
        findChild(findChild(shell, "phoneActivityEmptyCard"), "phoneNoWalletCreateButton").clicked()
        compare(addRequested, 1)
    }

    function test_phone_shell_node_only_mode_and_peers_refresh() {
        const shell = createTemporaryObject(phoneShellComponent, hostWindow.contentItem, {
            walletEnabled: false
        })
        verify(shell !== null)
        compare(shell.activeTab, "node")

        // Wallet tab requests are ignored in node-only mode.
        shell.selectTab("activity")
        compare(shell.activeTab, "node")
        shell.openSend()
        compare(shell.activeTab, "node")

        shell.selectTab("peers")
        compare(shell.activeTab, "peers")
        tryCompare(peerTableModel, "autoRefreshActive", true)

        shell.selectTab("settings")
        compare(shell.activeTab, "settings")
        tryCompare(peerTableModel, "autoRefreshActive", false)

        compare(shell.handleBack(), true)
        compare(shell.activeTab, "node")

        // Switching walletEnabled off while on a wallet tab resets to node.
        shell.walletEnabled = true
        shell.openReceive()
        compare(shell.activeTab, "receive")
        shell.walletEnabled = false
        compare(shell.activeTab, "node")
    }

    function test_mainwindow_mobile_routing_wallet_and_node_only() {
        // Wallet-enabled mobile window
        let win = createMobileMain(true)
        compare(win.width, 390)
        compare(win.height, 844)
        compare(win.minimumWidth, 320)
        compare(win.minimumHeight, 568)
        verify(findChild(win, "phoneShellPage") !== null)
        verify(findChild(win, "desktopWalletsPage") === null)
        verify(findChild(win, "nodeRunner") === null)
        verify(win.activePhoneShell !== null)
        compare(win.activeDesktopShell, null)

        // Qt.Key_Back consumes in-shell navigation before requesting shutdown.
        win.activePhoneShell.openSend()
        compare(win.activePhoneShell.activeTab, "send")
        const mainStack = findChild(win, "mainPageStack")
        verify(mainStack !== null)
        mainStack.forceActiveFocus()
        keyRelease(Qt.Key_Back)
        compare(win.activePhoneShell.activeTab, "node")
        compare(shutdownSpy.count, 0)

        // At root node tab, Qt.Key_Back backgrounds the app instead of shutting down.
        quitHandler.reset()
        keyRelease(Qt.Key_Back)
        compare(shutdownSpy.count, 0)
        compare(quitHandler.moveToBackgroundCalls, 1)

        // Node-only mobile window
        win = createMobileMain(false)
        verify(findChild(win, "phoneShellPage") !== null)
        verify(findChild(win, "desktopWalletsPage") === null)
        verify(findChild(win, "nodeRunner") === null)
        compare(win.activePhoneShell.walletEnabled, false)
        compare(findChild(win, "phoneTabPeers").visible, true)
        compare(findChild(win, "phoneTabActivity").visible, false)

        // Node info popup opens from PhoneNodePage action.
        findChild(win, "phoneNodeInfoAction").clicked()
        tryCompare(findChild(win, "nodeInformationPopup"), "opened", true)
        findChild(win, "nodeInformationPopup").close()
        tryCompare(findChild(win, "nodeInformationPopup"), "visible", false)
    }

    function test_mainwindow_mobile_post_onboarding_and_payment_uri() {
        // Post-onboarding with no wallets opens walletCreationModal over PhoneShell.
        let win = createMobileMain(true, true, true, true, true)
        tryCompare(findChild(win, "walletCreationModal"), "visible", true)
        verify(findChild(win, "phoneShellPage") !== null)
        compare(win.activePhoneShell.activeTab, "node")

        // Payment URI routes to Send page in mobile wallet mode.
        testSendRecipient.address.setAddress("")
        paymentUris = ["bitcoin:bcrt1qmobilepaymenturi"]
        win = createMobileMain(true, false, false, true, true)
        tryVerify(function() { return win.activeWalletView !== null })
        const review = findChild(win.activeWalletView.sendPage, "sendPaymentRequestReviewPopup")
        verify(review !== null)
        tryCompare(review, "opened", true)
        compare(win.activePhoneShell.activeTab, "send")
        compare(review.address, "bcrt1qmobilepaymenturi")
        findChild(review, "paymentRequestReviewDiscardButton").clicked()
        tryCompare(paymentUriHandler, "hasPendingRequest", false)

        // Payment URI in wallet-disabled mobile mode opens wallet-disabled notice.
        paymentUris = ["bitcoin:bcrt1qmobiledisabled"]
        win = createMobileMain(false, false, true, true, true)
        const disabledPopup = findChild(win, "paymentUriWalletDisabledPopup")
        tryCompare(disabledPopup, "opened", true)
        let okButton = null
        tryVerify(function() {
            okButton = findChild(disabledPopup.contentItem, "paymentUriWalletDisabledOkButton")
            return okButton !== null
        })
        okButton.clicked()
        tryCompare(paymentUriHandler, "hasPendingRequest", false)
    }

    function test_phone_shell_light_and_dark_theme_toggle_clean() {
        const shell = createTemporaryObject(phoneShellComponent, hostWindow.contentItem, {
            walletEnabled: true
        })
        verify(shell !== null)
        try {
            Theme.paletteId = "core-light"
            compare(Theme.dark, false)
            const lightBg = String(findChild(shell, "phoneTopBar").background.color)
            Theme.paletteId = "core-dark"
            compare(Theme.dark, true)
            const darkBg = String(findChild(shell, "phoneTopBar").background.color)
            verify(lightBg !== darkBg, "Expected distinct light/dark colors, got: " + lightBg)
        } finally {
            Theme.paletteId = originalPaletteId
        }
    }

    function test_phone_top_bar_and_wallet_sheet_hide_balance_when_history_incomplete() {
        const originalIncomplete = testWalletModel.historyIncomplete
        try {
            testWalletModel.historyIncomplete = true
            const bar = createTemporaryObject(topBarComponent, testCase, {
                walletEnabled: true,
                activeWallet: testWalletModel,
                noWalletLoaded: false,
                walletLoading: false,
                noWalletsFound: false
            })
            verify(bar !== null)
            const balanceText = findChild(bar, "phoneWalletPillBalance")
            const recoveryText = findChild(bar, "phoneWalletPillRecoveryText")
            verify(balanceText !== null && recoveryText !== null)
            verify(!balanceText.visible)
            verify(recoveryText.visible)
            compare(recoveryText.text, "History incomplete")

            testWalletModel.historyIncomplete = false
            verify(balanceText.visible)
            verify(!recoveryText.visible)
        } finally {
            testWalletModel.historyIncomplete = originalIncomplete
        }

        const model = createTemporaryObject(customWalletModelComponent, testCase)
        model.append({ name: "recovering", displayName: "Recovering wallet",
            format: "sqlite", loadState: 1, errorMessage: "",
            balance: "12.34", balanceSatoshi: 1234000000, keySchemeKind: 0,
            importing: false, walletSection: "open", historyIncomplete: true })
        const sheet = createTemporaryObject(walletSheetComponent, hostWindow.contentItem, { model: model })
        verify(sheet !== null)
        sheet.open()
        tryCompare(sheet, "opened", true)
        const list = findChild(sheet, "phoneWalletSheetList")
        verify(list !== null)
        tryVerify(function() { return list.itemAtIndex(0) !== null })
        const row = list.itemAtIndex(0)
        const status = findChild(row, "phoneWalletSheetStatus_recovering")
        verify(status !== null)
        compare(status.text, "History incomplete")
        verify(!status.animateUnitChanges)
        verify(!status.hidesAmount)
        model.setProperty(0, "historyIncomplete", false)
        verify(status.animateUnitChanges)
        verify(status.hidesAmount)
        sheet.close()
        tryCompare(sheet, "visible", false)
    }

    function test_phone_shell_shows_wallet_history_recovery_banner() {
        const recovery = testWalletModel.compactFilterRecovery
        verify(recovery !== null)
        try {
            const shell = createTemporaryObject(phoneShellComponent, hostWindow.contentItem, {
                walletEnabled: true
            })
            verify(shell !== null)
            verify(shell.activeView !== null)
            const banner = findChild(shell.activeView, "walletHistoryRecoveryBanner")
            verify(banner !== null)
            compare(banner.visible, false)

            recovery.setStateForTest(WalletHistoryRecoveryController.Scanning, true, true, true, 0.4, "Searching wallet history: 4 of 10 blocks")
            // Non-Activity tabs (like Node) stay clean without a global shell banner.
            compare(shell.activeTab, "node")
            compare(findChild(shell, "phoneWalletViewsHost").visible, false)

            // openSend is blocked while history is incomplete.
            shell.openSend()
            compare(shell.activeTab, "node")

            // Switching to Activity reveals the inline recovery card.
            shell.openActivity()
            compare(shell.activeTab, "activity")
            compare(findChild(shell, "phoneWalletViewsHost").visible, true)
            tryCompare(banner, "visible", true)
            compare(banner.recoveryState, "scanning")
            verify(banner.recoveryIncomplete)

            recovery.reset()
            tryCompare(banner, "visible", false)
        } finally {
            recovery.reset()
        }
    }

    function test_phone_settings_exit_button_confirms_shutdown() {
        const win = createMobileMain(true)
        win.activePhoneShell.activeTab = "settings"
        tryVerify(function() { return findChild(win, "settingsExitButton") !== null })
        const button = findChild(win, "settingsExitButton")
        verify(button !== null)
        verify(button.visible)
        button.clicked()

        const popup = findChild(win, "phoneSettingsExitConfirmationPopup")
        tryCompare(popup, "opened", true)
        const cancelButton = findChild(popup.contentItem, "phoneSettingsExitCancelButton")
        const confirmButton = findChild(popup.contentItem, "phoneSettingsExitConfirmButton")
        verify(cancelButton !== null)
        verify(confirmButton !== null)

        cancelButton.clicked()
        tryCompare(popup, "visible", false)
        compare(shutdownSpy.count, 0)

        button.clicked()
        tryCompare(popup, "opened", true)
        confirmButton.clicked()
        tryCompare(popup, "visible", false)
        compare(shutdownSpy.count, 1)
    }
}
