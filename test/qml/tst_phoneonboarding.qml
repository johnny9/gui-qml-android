// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtTest 1.2
import org.bitcoincore.qt 1.0
import "../../qml/controls"
import "../../qml/pages"
import "../../qml/phone"

TestCase {
    id: testCase
    name: "PhoneOnboarding"
    when: windowShown
    visible: true
    width: 390
    height: 844

    property string originalMotionMode: ""
    property string originalPaletteId: ""
    property var preInitWindowUnderTest: null

    Component {
        id: phoneWizardComponent
        PhoneOnboardingWizard {
            width: 390
            height: 844
            settingsModel: optionsModel
            preInit: true
            reducedMotion: true
            assumedBlockchainSize: 610
            assumedChainstateSize: 12
        }
    }

    // Dynamic loader helper so we can instantiate qml/pages/preinit.qml directly.
    function createPreInitWindow(desktopMode) {
        if (preInitWindowUnderTest) {
            preInitWindowUnderTest.close()
            preInitWindowUnderTest.destroy()
            preInitWindowUnderTest = null
            wait(0)
        }
        const comp = Qt.createComponent("qrc:/qml/pages/preinit.qml")
        compare(comp.status, Component.Ready, comp.errorString())
        preInitWindowUnderTest = comp.createObject(null, {
            appModeDesktopForUi: desktopMode
        })
        verify(preInitWindowUnderTest !== null)
        wait(0)
        return preInitWindowUnderTest
    }

    function triggerButton(rootItem, objectName) {
        const button = findChild(rootItem, objectName)
        verify(button !== null, "Missing button: " + objectName)
        button.clicked()
    }

    function initTestCase() {
        originalMotionMode = Theme.motion.mode
        originalPaletteId = Theme.paletteId
    }

    function init() {
        ApplicationModels.setPreInitForTest(true)
        optionsModel.clearCoreSettingStatusesForTest()
        optionsModel.cancelSubmission()
        optionsModel.existingProfile = false
        optionsModel.prune = true
        optionsModel.pruneSizeGB = 2
        optionsModel.useDefaultDataDir()
        optionsModel.setCustomDataDirString("")
        optionsModel.setStorageStatusForTest(false, 123, "", "")
    }

    function cleanup() {
        if (preInitWindowUnderTest) {
            preInitWindowUnderTest.close()
            preInitWindowUnderTest.destroy()
            preInitWindowUnderTest = null
            wait(0)
        }
        optionsModel.cancelSubmission()
        Theme.motion.mode = originalMotionMode
        Theme.paletteId = originalPaletteId
        ApplicationModels.setPreInitForTest(false)
    }

    function test_phone_onboarding_full_7_step_flow_and_back() {
        const wizard = createTemporaryObject(phoneWizardComponent, testCase, {
            skipStorageLocation: false
        })
        verify(wizard !== null)

        let finishedCount = 0
        wizard.finished.connect(function() { finishedCount++ })

        const backButton = findChild(wizard, "phoneOnboardingBackButton")
        const stepText = findChild(wizard, "phoneOnboardingStepText")
        verify(backButton !== null && stepText !== null)

        compare(wizard.totalSteps, 7)
        compare(wizard.currentStep, 1)
        compare(stepText.text, "1/7")
        compare(backButton.visible, false)
        compare(wizard.currentItem.objectName, "onboardingCover")
        compare(wizard.handleBack(), false)

        // Step 1 -> 2
        triggerButton(wizard.currentItem, "onboardingCoverButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStrengthen")
        compare(wizard.currentStep, 2)
        compare(stepText.text, "2/7")
        compare(backButton.visible, true)

        // Back via header button returns to cover
        backButton.clicked()
        tryCompare(wizard.currentItem, "objectName", "onboardingCover")
        compare(wizard.currentStep, 1)
        compare(backButton.visible, false)

        // Advance through all 7 steps
        triggerButton(wizard.currentItem, "onboardingCoverButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStrengthen")
        triggerButton(wizard.currentItem, "onboardingStrengthenButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingBlockchain")
        compare(stepText.text, "3/7")

        triggerButton(wizard.currentItem, "onboardingBlockchainButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingBlockclock")
        compare(stepText.text, "4/7")

        triggerButton(wizard.currentItem, "onboardingBlockclockButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStorageLocation")
        compare(stepText.text, "5/7")

        triggerButton(wizard.currentItem, "onboardingStorageLocationButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStorageAmount")
        compare(stepText.text, "6/7")

        // Verify handleBack steps back from StorageAmount to StorageLocation
        compare(wizard.handleBack(), true)
        tryCompare(wizard.currentItem, "objectName", "onboardingStorageLocation")
        compare(stepText.text, "5/7")

        triggerButton(wizard.currentItem, "onboardingStorageLocationButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStorageAmount")
        triggerButton(wizard.currentItem, "onboardingStorageAmountButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingConnection")
        compare(stepText.text, "7/7")

        triggerButton(wizard.currentItem, "onboardingConnectionButton")
        compare(finishedCount, 1)
    }

    function test_phone_onboarding_android_skips_storage_location() {
        optionsModel.selectCustomDataDir("/tmp/previous-custom-dir")
        const wizard = createTemporaryObject(phoneWizardComponent, testCase, {
            skipStorageLocation: true
        })
        verify(wizard !== null)

        let finishedCount = 0
        wizard.finished.connect(function() { finishedCount++ })

        const stepText = findChild(wizard, "phoneOnboardingStepText")
        compare(wizard.totalSteps, 6)
        compare(stepText.text, "1/6")

        triggerButton(wizard.currentItem, "onboardingCoverButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStrengthen")
        triggerButton(wizard.currentItem, "onboardingStrengthenButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingBlockchain")
        triggerButton(wizard.currentItem, "onboardingBlockchainButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingBlockclock")
        compare(stepText.text, "4/6")

        // Advancing from Blockclock skips StorageLocation and resets to default datadir.
        triggerButton(wizard.currentItem, "onboardingBlockclockButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingStorageAmount")
        compare(stepText.text, "5/6")
        compare(optionsModel.dataDir, optionsModel.getDefaultDataDirString)

        triggerButton(wizard.currentItem, "onboardingStorageAmountButton")
        tryCompare(wizard.currentItem, "objectName", "onboardingConnection")
        compare(stepText.text, "6/6")

        triggerButton(wizard.currentItem, "onboardingConnectionButton")
        compare(finishedCount, 1)
    }

    function test_phone_onboarding_hero_scales_on_compact_viewports() {
        const wizard = createTemporaryObject(phoneWizardComponent, testCase, {
            width: 390,
            height: 844
        })
        verify(wizard !== null)
        compare(wizard.heroScale, 1.0)

        wizard.width = 320
        wizard.height = 568
        verify(wizard.heroScale >= 0.65 && wizard.heroScale < 1.0)
    }

    function test_preinit_mobile_and_desktop_modes() {
        // Mobile mode loads PhoneOnboardingWizard with 390x844 phone defaults.
        const mobileWin = createPreInitWindow(false)
        compare(mobileWin.width, 390)
        compare(mobileWin.height, 844)
        compare(mobileWin.minimumWidth, 320)
        compare(mobileWin.minimumHeight, 568)
        verify(mobileWin.phoneWizard !== null)
        compare(mobileWin.desktopWizard, null)
        compare(mobileWin.currentWizardItem.objectName, "onboardingCover")

        // Advance one step and verify Qt.Key_Back steps back inside PhoneOnboardingWizard.
        triggerButton(mobileWin.currentWizardItem, "onboardingCoverButton")
        tryCompare(mobileWin.currentWizardItem, "objectName", "onboardingStrengthen")
        mobileWin.phoneWizard.forceActiveFocus()
        keyRelease(Qt.Key_Back)
        tryCompare(mobileWin.currentWizardItem, "objectName", "onboardingCover")

        // Finish approval marks preinit window completed and starting.
        let finishedSignals = 0
        mobileWin.finished.connect(function() { finishedSignals++ })
        optionsModel.finishApproved()
        compare(mobileWin.completed, true)
        compare(mobileWin.starting, true)
        compare(finishedSignals, 1)

        // Desktop mode still loads OnboardingWizard with 800x665 defaults.
        const desktopWin = createPreInitWindow(true)
        compare(desktopWin.width, 800)
        compare(desktopWin.height, 665)
        verify(desktopWin.desktopWizard !== null)
        compare(desktopWin.phoneWizard, null)
    }
}
