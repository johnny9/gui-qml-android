// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import org.bitcoincore.qt 1.0
import "../controls"
import "../phone"
import "./onboarding"

ApplicationWindow {
    id: appWindow
    objectName: "preInitWindow"
    title: qsTr("Bitcoin Core (johnny9)")
    property bool appModeDesktopForUi: AppMode.isDesktop
    readonly property bool isAndroidPlatform: Qt.platform.os === "android"
    minimumWidth: appModeDesktopForUi ? 800 : (isAndroidPlatform ? 0 : 320)
    minimumHeight: appModeDesktopForUi ? 665 : (isAndroidPlatform ? 0 : 568)
    width: appModeDesktopForUi ? minimumWidth : 390
    height: appModeDesktopForUi ? minimumHeight : 844
    color: Theme.color.background
    LayoutMirroring.enabled: AppLocale.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true
    palette.highlight: Theme.color.selection
    palette.highlightedText: Theme.color.selectedText
    visible: true

    property bool completed: false
    property bool starting: false
    readonly property Item wizard: wizardLoader.item as Item
    readonly property OnboardingWizard desktopWizard: wizardLoader.item as OnboardingWizard
    readonly property PhoneOnboardingWizard phoneWizard: wizardLoader.item as PhoneOnboardingWizard
    readonly property Item currentWizardItem: appWindow.desktopWizard
        ? appWindow.desktopWizard.currentItem
        : (appWindow.phoneWizard ? appWindow.phoneWizard.currentItem : null)
    signal finished()
    signal startupErrorAcknowledged()

    // Startup errors while this window is open show here instead of in a
    // second window.
    function showStartupError(text) {
        startupErrorAlert.message = text
        startupErrorAlert.open()
    }

    Loader {
        id: wizardLoader
        anchors.fill: parent
        anchors.bottomMargin: previewError.visible ? previewError.height + 40 : 0
        focus: true
        sourceComponent: appWindow.appModeDesktopForUi ? desktopWizardComponent : phoneWizardComponent
        Keys.onReleased: function(event) {
            if (event.key === Qt.Key_Back && appWindow.phoneWizard && appWindow.phoneWizard.handleBack()) {
                event.accepted = true
            }
        }
    }

    Component {
        id: desktopWizardComponent
        OnboardingWizard {
            preInit: true
            settingsModel: ApplicationModels.onboardingOptionsModel
            assumedBlockchainSize: ApplicationModels.onboardingOptionsModel.assumedBlockchainSize
            assumedChainstateSize: ApplicationModels.onboardingOptionsModel.assumedChainstateSize
            onFinished: ApplicationModels.onboardingOptionsModel.requestFinish()
        }
    }

    Component {
        id: phoneWizardComponent
        PhoneOnboardingWizard {
            preInit: true
            settingsModel: ApplicationModels.onboardingOptionsModel
            assumedBlockchainSize: ApplicationModels.onboardingOptionsModel.assumedBlockchainSize
            assumedChainstateSize: ApplicationModels.onboardingOptionsModel.assumedChainstateSize
            onFinished: ApplicationModels.onboardingOptionsModel.requestFinish()
        }
    }

    Connections {
        target: ApplicationModels.onboardingOptionsModel
        function onFinishApproved() {
            appWindow.completed = true
            appWindow.starting = true
            appWindow.finished()
        }
    }

    CoreText {
        id: previewError
        objectName: "preInitPreviewErrorText"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 20
        // Storage location already shows preview errors beside the selection.
        visible: !appWindow.starting && !(appWindow.currentWizardItem instanceof OnboardingStorageLocation)
            && ApplicationModels.onboardingOptionsModel.previewError.length > 0
        text: ApplicationModels.onboardingOptionsModel.previewError
        color: Theme.color.dangerText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        textStyle: Theme.text.description
    }

    Item {
        objectName: "preInitStartupOverlay"
        anchors.fill: parent
        visible: appWindow.starting
        z: 100

        Rectangle {
            anchors.fill: parent
            color: Theme.color.background
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
        }

        SpinningIndicator {
            objectName: "preInitStartupBusyIndicator"
            anchors.centerIn: parent
            width: 32
            height: 32
            strokeWidth: 3
            running: appWindow.starting
        }

        focus: visible
        onVisibleChanged: {
            if (visible) {
                forceActiveFocus()
            }
        }
        Keys.onPressed: (event) => {
            event.accepted = true
        }
    }

    AlertPopup {
        id: startupErrorAlert
        objectName: "preInitStartupErrorPopup"
        title: qsTr("There was an issue starting up.")
        messageObjectName: "preInitStartupErrorMessage"
        messageTextFormat: Text.PlainText

        AlertAction {
            text: qsTr("Close")
            buttonObjectName: "preInitStartupErrorCloseButton"
        }

        onClosed: appWindow.startupErrorAcknowledged()
    }
}
