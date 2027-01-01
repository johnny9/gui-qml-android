// Copyright (c) 2022 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0
import "../../controls"
import "../../components"
import "../settings"

OnboardingView {
    id: root
    objectName: "onboardingConnection"
    signal back()
    signal next()
    required property var settingsModel
    property var snapshotModelRef: ApplicationModels.snapshotModel
    readonly property bool snapshotQueued: !!snapshotModelRef && snapshotModelRef.state === "waiting"

    function handleBack() {
        if (snapshotPopup.visible) {
            snapshotPopup.close()
            return true
        }
        if (connectionPopup.visible) {
            connectionPopup.close()
            return true
        }
        return false
    }

    surfaceLevel: 0
    backButtonInFooter: true
    backButtonObjectName: "onboardingWizardBackButton"
    autoNavigateBack: false
    maximumContentWidth: 640
    childTopMargin: 24
    //: Final onboarding heading when a snapshot is queued for import.
    heading: root.snapshotQueued ? qsTr("Start with your snapshot") : qsTr("Connect to the network")
    //: Describe startup with a selected snapshot and the separate background verification.
    subheading: root.snapshotQueued
        ? qsTr("Your node will connect to the Bitcoin network, download block headers, and load your snapshot. Earlier blocks will still be downloaded and verified in the background.")
        : qsTr("The application will connect to the Bitcoin network and start downloading and verifying transactions. This may take several hours, or even days, based on your connection.")
    imageSource: Theme.image.storage
    imageSize: 200
    primaryButtonText: qsTr("Start")
    primaryButtonObjectName: "onboardingConnectionButton"
    primaryButtonEnabled: root.settingsModel.canFinish
    onBackClicked: {
        root.settingsModel.cancelSubmission()
        root.back()
    }
    onPrimaryClicked: root.next()

    childView: ColumnLayout {
        spacing: Theme.space.l

        CoreText {
            objectName: "onboardingSnapshotFile"
            Layout.fillWidth: true
            visible: root.snapshotQueued
            //: The name of the UTXO snapshot selected during onboarding.
            text: root.snapshotQueued && root.snapshotModelRef
                ? qsTr("Selected snapshot: %1").arg(root.snapshotModelRef.fileName) : ""
            textFormat: Text.PlainText
            color: Theme.color.neutral7
            textStyle: Theme.text.caption
            wrap: true
            wrapMode: Text.WrapAnywhere
            horizontalAlignment: Text.AlignHCenter
        }

        LinkButton {
            objectName: "onboardingSnapshotButton"
            Layout.alignment: Qt.AlignHCenter
            visible: !!root.snapshotModelRef
            enabled: !root.settingsModel.submissionPending
            //: Open snapshot selection or review the already queued snapshot.
            text: root.snapshotQueued ? qsTr("Review snapshot") : qsTr("Use a snapshot")
            onClicked: snapshotPopup.open()
        }

        LinkButton {
            objectName: "connectionSettingsButton"
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Network settings")
            enabled: !root.settingsModel.submissionPending
            onClicked: connectionPopup.open()
        }

        CoreText {
            objectName: "onboardingConnectionSubmissionError"
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.settingsModel.submissionError
            color: Theme.color.dangerText
            textStyle: Theme.text.description
        }
    }

    OnboardingSettingsPopup {
        id: connectionPopup
        objectName: "onboardingConnectionSettingsPopup"
        closeButtonObjectName: "onboardingConnectionSettingsCloseButton"
        initialPage: ConnectionSettingsPage {
            settingsModel: root.settingsModel
            onboardingModal: true
        }
    }

    OnboardingSettingsPopup {
        id: snapshotPopup
        objectName: "onboardingSnapshotPopup"
        closeButtonObjectName: "onboardingSnapshotCloseButton"
        initialPage: SettingsSnapshotLoad {
            onboarding: true
            snapshotModelRef: root.snapshotModelRef
            onBack: snapshotPopup.close()
        }
    }
}
