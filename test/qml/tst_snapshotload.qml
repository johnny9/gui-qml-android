// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Window 2.15
import QtTest 1.2
import org.bitcoincore.qt 1.0
import "../../qml/components"
import "../../qml/pages/onboarding"
import "../../qml/pages/settings"
import "../../qml/phone"

TestCase {
    id: testCase
    name: "SnapshotLoad"
    when: windowShown
    visible: true
    width: 640
    height: 700

    Window {
        id: phoneWindow
        width: 390
        height: 844
        visible: false
    }

    QtObject {
        id: model
        property string state: "idle"
        property string fileName: ""
        property string error: ""
        property int blockHeight: 0
        property string baseHash: ""
        property string coins: ""
        property bool backgroundValidation: true
        property bool backendReady: false
        property int loadCalls: 0
        property int clearCalls: 0
        function selectFile(url) {
            fileName = decodeURIComponent(String(url).split("/").pop())
            state = "idle"
            error = ""
        }
        function loadSnapshot() {
            loadCalls++
            state = backendReady ? "loading" : "waiting"
        }
        function clearSelection() {
            clearCalls++
            fileName = ""
            state = "idle"
        }
    }

    Component {
        id: pageComponent
        SettingsSnapshotLoad {
            width: 532
            height: 504
            snapshotModelRef: model
            property int backCalls: 0
            onBack: backCalls++
        }
    }
    Component {
        id: bannerComponent
        SnapshotStatusBanner {
            width: 640
            snapshotModelRef: model
        }
    }
    Component {
        id: connectionComponent
        OnboardingConnection {
            width: 640
            height: 665
            settingsModel: optionsModel
            snapshotModelRef: model
        }
    }
    Component {
        id: storageComponent
        StorageSettingsPage {
            width: 640
            height: 665
            settingsModel: optionsModel
            snapshotModelRef: model
        }
    }
    Component {
        id: phoneWizardComponent
        PhoneOnboardingWizard {
            width: 390
            height: 844
            settingsModel: optionsModel
            preInit: true
            reducedMotion: true
            skipStorageLocation: true
        }
    }
    Component {
        id: phoneNodePageComponent
        PhoneNodePage {
            width: 390
            height: 700
        }
    }
    Component {
        id: phoneShellComponent
        PhoneShell {
            width: 390
            height: 844
        }
    }

    function init() {
        model.state = "idle"
        model.fileName = ""
        model.error = ""
        model.blockHeight = 0
        model.baseHash = ""
        model.coins = ""
        model.backgroundValidation = true
        model.backendReady = false
        model.loadCalls = 0
        model.clearCalls = 0
        optionsModel.cancelSubmission()
        snapshotModel.resetForTest()
    }

    function cleanup() {
        phoneWindow.visible = false
        optionsModel.cancelSubmission()
        snapshotModel.resetForTest()
    }

    function test_selecting_file_requires_explicit_load() {
        const page = createTemporaryObject(pageComponent, testCase)
        verify(page !== null)
        const dialog = findChild(page, "snapshotFileDialog")
        verify(dialog !== null)
        mouseClick(page.primaryButton)
        compare(dialog.openCalls, 1)
        dialog.selectAndAccept("file:///tmp/snapshot%20%3Cb%3E.dat")
        compare(model.fileName, "snapshot <b>.dat")
        compare(model.loadCalls, 0)
        compare(page.primaryButtonText, "Load snapshot")
        compare(findChild(page, "snapshotFileName").textFormat, Text.PlainText)
        model.backendReady = true
        mouseClick(page.primaryButton)
        compare(model.loadCalls, 1)
        compare(model.state, "loading")
    }

    function test_queued_onboarding_snapshot_can_be_cleared() {
        const page = createTemporaryObject(pageComponent, testCase, {onboarding: true})
        verify(page !== null)
        model.selectFile("file:///tmp/snapshot.dat")
        compare(page.primaryButtonText, "Use snapshot")
        mouseClick(page.primaryButton)
        compare(model.state, "waiting")
        verify(page.subheading.indexOf("Start your node") >= 0)
        waitForRendering(page)
        const fileName = findChild(page, "snapshotFileName")
        verify(fileName.mapToItem(page.scrollView, 0, 0).y >= 0)
        verify(fileName.mapToItem(page.scrollView, 0, fileName.height).y <= page.scrollView.height,
               "The selected filename must be visible above the footer without scrolling")
        mouseClick(page.secondaryButton)
        compare(model.clearCalls, 1)
        compare(model.state, "idle")
        compare(model.fileName, "")
        compare(page.backCalls, 1)
    }

    function test_loading_can_close_without_canceling_or_restarting_import() {
        model.backendReady = true
        model.selectFile("file:///tmp/snapshot.dat")
        model.loadSnapshot()
        const page = createTemporaryObject(pageComponent, testCase)
        verify(page !== null)
        const progress = findChild(page, "snapshotLoadingProgress")
        compare(progress.visible, true)
        compare(progress.indeterminate, true)
        compare(page.secondaryButtonText, "")
        mouseClick(page.primaryButton)
        compare(page.backCalls, 1)
        compare(model.state, "loading")
        compare(model.loadCalls, 1)
        compare(model.clearCalls, 0)
    }

    function test_error_preserves_plain_text_and_retry_action() {
        model.selectFile("file:///tmp/snapshot.dat")
        model.state = "error"
        model.error = "Unsupported snapshot <b>network</b>"
        const page = createTemporaryObject(pageComponent, testCase)
        verify(page !== null)
        const errorText = findChild(page, "snapshotErrorText")
        compare(errorText.text, model.error)
        compare(errorText.textFormat, Text.PlainText)
        compare(page.primaryButtonText, "Try again")
        mouseClick(page.primaryButton)
        compare(model.loadCalls, 1)
    }

    function test_loaded_metadata_does_not_claim_sync_complete() {
        model.state = "loaded"
        model.blockHeight = 840000
        model.coins = "200000000"
        model.baseHash = "0000000000000000000320283a032748cef8227873ff4872689bf23f1cda83a5"
        const page = createTemporaryObject(pageComponent, testCase)
        verify(page !== null)
        compare(findChild(page, "snapshotDetails").visible, true)
        compare(findChild(page, "snapshotBlockHeight").value, "840000")
        compare(findChild(page, "snapshotCoins").value, "200000000")
        compare(findChild(page, "snapshotBaseHash").text, model.baseHash)
        verify(page.subheading.indexOf("does not mean synchronization is complete") >= 0)
        compare(page.secondaryButtonText, "")
    }

    function test_failed_snapshot_can_return_to_standard_sync() {
        model.selectFile("file:///tmp/snapshot.dat")
        model.state = "error"
        model.error = "Unsupported snapshot"
        const page = createTemporaryObject(pageComponent, testCase)
        const banner = createTemporaryObject(bannerComponent, testCase)
        verify(page !== null)
        verify(banner !== null)
        compare(banner.visible, true)
        compare(findChild(page, "snapshotChooseAnotherFile").visible, true)
        compare(page.secondaryButtonText, "Use standard synchronization")
        mouseClick(page.secondaryButton)
        compare(model.clearCalls, 1)
        compare(model.state, "idle")
        compare(banner.visible, false)
        compare(page.backCalls, 1)
    }

    function test_reopened_snapshot_hides_unavailable_output_count() {
        model.state = "loaded"
        model.blockHeight = 840000
        model.backgroundValidation = false
        const page = createTemporaryObject(pageComponent, testCase)
        verify(page !== null)
        compare(findChild(page, "snapshotCoins").visible, false)
        verify(page.subheading.indexOf("earlier blocks have been verified") >= 0)
        verify(page.subheading.indexOf("newer blocks") >= 0)
    }

    function test_onboarding_selection_is_visible_and_popup_reopens() {
        const page = createTemporaryObject(connectionComponent, testCase)
        verify(page !== null)
        const link = findChild(page, "onboardingSnapshotButton")
        compare(link.text, "Use a snapshot")
        model.selectFile("file:///tmp/snapshot.dat")
        model.loadSnapshot()
        compare(link.text, "Review snapshot")
        compare(findChild(page, "onboardingSnapshotFile").text, "Selected snapshot: snapshot.dat")
        link.forceActiveFocus()
        tryVerify(function() {
            page.ensureFocusedItemVisible()
            const pos = link.mapToItem(page.scrollView, 0, 0)
            return pos.y >= 0 && pos.y + link.height <= page.scrollView.height
        })
        waitForRendering(page)
        mouseClick(link)
        const popup = findChild(page, "onboardingSnapshotPopup")
        tryCompare(popup, "opened", true)
        compare(popup.pageStack.currentItem.snapshotModelRef, model)
        popup.close()
        tryCompare(popup, "visible", false)
        compare(model.state, "waiting")
    }

    function test_runtime_storage_routes_to_shared_snapshot_state() {
        const page = createTemporaryObject(storageComponent, testCase)
        verify(page !== null)
        const row = findChild(page, "storageSnapshotRow")
        verify(row !== null)
        row.clicked()
        const popup = findChild(page, "storageSnapshotPopup")
        tryCompare(popup, "opened", true)
        compare(popup.pageStack.currentItem.snapshotModelRef, model)
        compare(popup.pageStack.currentItem.onboarding, false)
        popup.close()
        tryCompare(popup, "visible", false)
    }

    function test_persistent_status_shows_failures_and_background_verification() {
        const banner = createTemporaryObject(bannerComponent, testCase)
        verify(banner !== null)
        compare(banner.visible, false)
        model.state = "waiting"
        compare(banner.visible, true)
        const content = findChild(banner, "snapshotStatusContent")
        compare(content.showsCloseButton, false)
        model.state = "error"
        compare(banner.visible, true)
        compare(content.title, "Could not load snapshot")
        content.primaryClicked()
        const popup = findChild(banner, "snapshotStatusPopup")
        tryCompare(popup, "opened", true)
        compare(popup.pageStack.currentItem.snapshotModelRef, model)
        popup.close()
        tryCompare(popup, "visible", false)
        compare(banner.visible, true)
        model.state = "loaded"
        compare(content.title, "Verifying earlier blocks")
        model.backgroundValidation = false
        compare(banner.visible, false)
    }

    function test_phone_onboarding_snapshot_popup_and_back() {
        phoneWindow.visible = true
        const wizard = createTemporaryObject(phoneWizardComponent, phoneWindow.contentItem)
        verify(wizard !== null)
        const steps = [
            "onboardingCoverButton",
            "onboardingStrengthenButton",
            "onboardingBlockchainButton",
            "onboardingBlockclockButton",
            "onboardingStorageAmountButton"
        ]
        for (const buttonName of steps) {
            const btn = findChild(wizard.currentItem, buttonName)
            verify(btn !== null, buttonName)
            btn.clicked()
        }
        tryCompare(wizard.currentItem, "objectName", "onboardingConnection")

        const snapshotButton = findChild(wizard.currentItem, "onboardingSnapshotButton")
        verify(snapshotButton !== null)
        compare(snapshotButton.text, "Use a snapshot")
        snapshotButton.clicked()
        const popup = findChild(wizard.currentItem, "onboardingSnapshotPopup")
        verify(popup !== null)
        tryCompare(popup, "opened", true)

        // Android Back closes the open snapshot popup without popping the onboarding step.
        compare(wizard.handleBack(), true)
        tryCompare(popup, "visible", false)
        compare(wizard.currentItem.objectName, "onboardingConnection")

        // Next Back pops from OnboardingConnection to OnboardingStorageAmount.
        compare(wizard.handleBack(), true)
        tryCompare(wizard.currentItem, "objectName", "onboardingStorageAmount")
    }

    function test_phone_shell_and_node_page_snapshot_banner() {
        phoneWindow.visible = true
        const shell = createTemporaryObject(phoneShellComponent, phoneWindow.contentItem, {
            walletEnabled: true
        })
        verify(shell !== null)
        const shellBanner = findChild(shell, "phoneSnapshotStatusBanner")
        verify(shellBanner !== null)
        compare(shellBanner.visible, false)

        snapshotModel.selectFile("file:///tmp/phone-snapshot.dat")
        snapshotModel.loadSnapshot()
        compare(shellBanner.visible, true)

        // Open popup from PhoneShell banner and dismiss via handleBack().
        findChild(shellBanner, "snapshotStatusContent").primaryClicked()
        const shellPopup = findChild(shellBanner, "snapshotStatusPopup")
        tryCompare(shellPopup, "opened", true)
        compare(shell.handleBack(), true)
        tryCompare(shellPopup, "visible", false)

        // Standalone PhoneNodePage shows its own SnapshotStatusBanner when active.
        const nodePage = createTemporaryObject(phoneNodePageComponent, phoneWindow.contentItem)
        verify(nodePage !== null)
        const nodeBanner = findChild(nodePage, "snapshotStatusBanner")
        verify(nodeBanner !== null)
        compare(nodeBanner.visible, true)
        findChild(nodeBanner, "snapshotStatusContent").primaryClicked()
        const nodePopup = findChild(nodeBanner, "snapshotStatusPopup")
        tryCompare(nodePopup, "opened", true)
        compare(nodePage.handleBack(), true)
        tryCompare(nodePopup, "visible", false)
    }
}
