// Copyright (c) 2024-present The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import org.bitcoincore.qt 1.0
import "../../controls"
import "../../components"

OnboardingView {
    id: root
    objectName: "settingsSnapshotLoad"
    signal back()
    property bool onboarding: false
    property var snapshotModelRef: ApplicationModels.snapshotModel
    readonly property string snapshotState: snapshotModelRef ? snapshotModelRef.state : "idle"
    readonly property bool hasFile: !!snapshotModelRef && snapshotModelRef.fileName.length > 0
    readonly property bool importStarted: snapshotState === "waiting" || snapshotState === "loading" || snapshotState === "loaded"
    readonly property bool backgroundValidation: snapshotModelRef ? snapshotModelRef.backgroundValidation : true

    surfaceLevel: 1
    showBackButton: false
    showNavigationBar: false
    autoNavigateBack: false
    maximumContentWidth: 640
    contentSidePadding: Theme.space.xxl
    childTopMargin: Theme.space.l
    imageSource: Theme.image.storage
    imageSize: 64
    headingObjectName: "snapshotHeading"
    subheadingObjectName: "snapshotDescription"
    //: Snapshot import heading, before a file is imported.
    heading: root.snapshotState === "loading" ? qsTr("Loading snapshot")
        : root.snapshotState === "loaded" ? qsTr("Snapshot loaded")
        : root.snapshotState === "error" ? qsTr("Could not load snapshot")
        : root.snapshotState === "waiting" ? qsTr("Snapshot selected")
        : qsTr("Start with a snapshot")
    //: Explain snapshot import, including the separate background verification of historical blocks.
    subheading: root.snapshotState === "loading"
        ? qsTr("Importing the snapshot may take a while. You can close this view and loading will continue.")
        : root.snapshotState === "loaded"
            ? (root.backgroundValidation
                ? qsTr("Your node will download newer blocks and verify earlier blocks in the background. Loading a snapshot does not mean synchronization is complete.")
                : qsTr("The snapshot's earlier blocks have been verified. Your node continues synchronizing any newer blocks."))
        : root.snapshotState === "waiting"
            ? (root.onboarding
                ? qsTr("Start your node to load this snapshot. Loading begins after the required block headers are available.")
                : qsTr("Waiting for your node and the required block headers before loading the snapshot."))
        : root.snapshotState === "error"
            ? qsTr("Review the error below, then try again or choose another snapshot file. You can also continue with standard synchronization.")
        : qsTr("A UTXO snapshot can make your node ready sooner. Bitcoin Core checks the snapshot, then downloads and verifies the earlier blocks in the background. Choose a snapshot file for this network supported by this version of Bitcoin Core.")
    //: Primary action in the snapshot import flow.
    primaryButtonText: root.importStarted ? qsTr("Done")
        : !root.hasFile ? qsTr("Choose snapshot file")
        : root.snapshotState === "error" ? qsTr("Try again")
        : root.onboarding ? qsTr("Use snapshot") : qsTr("Load snapshot")
    primaryButtonEnabled: !!root.snapshotModelRef
    primaryButtonObjectName: "snapshotPrimaryButton"
    //: Secondary action for a chosen snapshot. Standard synchronization removes a queued snapshot.
    secondaryButtonText: root.snapshotState === "loading" || root.snapshotState === "loaded" ? ""
        : root.snapshotState === "waiting" || root.snapshotState === "error" ? qsTr("Use standard synchronization")
        : root.hasFile ? qsTr("Choose another file") : ""
    secondaryButtonObjectName: "snapshotSecondaryButton"
    secondaryButtonIsLink: true
    onPrimaryClicked: {
        if (root.importStarted) {
            root.back()
        } else if (!root.hasFile) {
            const content = root.loadedChildView as SnapshotLoadSettings
            if (content) content.chooseFile()
        } else if (root.snapshotModelRef) {
            root.snapshotModelRef.loadSnapshot()
        }
    }
    onSecondaryClicked: {
        if (root.snapshotState === "waiting" || root.snapshotState === "error") {
            if (root.snapshotModelRef) root.snapshotModelRef.clearSelection()
            root.back()
        } else {
            const content = root.loadedChildView as SnapshotLoadSettings
            if (content) content.chooseFile()
        }
    }

    childView: SnapshotLoadSettings {
        snapshotModelRef: root.snapshotModelRef
    }
}
