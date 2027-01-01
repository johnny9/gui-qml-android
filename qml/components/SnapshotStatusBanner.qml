// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import org.bitcoincore.qt 1.0
import "../controls"
import "../pages/settings"

Item {
    id: root
    objectName: "snapshotStatusBanner"
    property var snapshotModelRef: ApplicationModels.snapshotModel
    property bool shown: true
    property int horizontalInset: Theme.space.l
    property int verticalInset: Theme.space.l
    readonly property string snapshotState: snapshotModelRef ? snapshotModelRef.state : "idle"
    readonly property bool backgroundValidation: snapshotModelRef ? snapshotModelRef.backgroundValidation : false
    readonly property bool hasActiveStatus: snapshotState === "waiting" || snapshotState === "loading" || snapshotState === "error"
        || (snapshotState === "loaded" && backgroundValidation)
    readonly property bool popupOpen: snapshotPopup.visible

    visible: shown && hasActiveStatus
    implicitHeight: visible ? banner.implicitHeight + verticalInset * 2 : 0

    function handleBack() {
        if (snapshotPopup.visible) {
            snapshotPopup.close()
            return true
        }
        return false
    }

    InfoBanner {
        id: banner
        objectName: "snapshotStatusContent"
        anchors.top: parent.top
        anchors.topMargin: root.verticalInset
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(0, Math.min(720, root.width - root.horizontalInset * 2))
        bannerLayout: width < 480 ? InfoBanner.Layout.Vertical : InfoBanner.Layout.Horizontal
        contentMargin: Theme.space.l
        //: Persistent, non-fatal snapshot import status shown in the application shell.
        title: root.snapshotState === "error" ? qsTr("Could not load snapshot")
            : root.snapshotState === "loading" ? qsTr("Loading snapshot")
            : root.snapshotState === "loaded" ? qsTr("Verifying earlier blocks")
            : qsTr("Snapshot waiting")
        //: Explain why a snapshot is waiting, still loading, failed, or undergoing background validation.
        message: root.snapshotState === "error"
            ? qsTr("Your node can continue with standard synchronization. Review the error or choose another snapshot.")
            : root.snapshotState === "loading"
                ? qsTr("Import is in progress. You can continue using the application.")
            : root.snapshotState === "loaded"
                ? qsTr("The snapshot is loaded. Your node is still verifying the earlier blocks in the background.")
                : qsTr("Loading will begin when the required block headers are available.")
        //: Open the snapshot's status, error details, or cancellation action.
        primaryButtonText: qsTr("View snapshot")
        primaryButtonOutlined: true
        onPrimaryClicked: snapshotPopup.open()
    }

    OnboardingSettingsPopup {
        id: snapshotPopup
        objectName: "snapshotStatusPopup"
        closeButtonObjectName: "snapshotStatusCloseButton"
        initialPage: SettingsSnapshotLoad {
            snapshotModelRef: root.snapshotModelRef
            onBack: snapshotPopup.close()
        }
    }
}
