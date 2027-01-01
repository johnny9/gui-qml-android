// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0
import "../controls"

Pane {
    id: root
    objectName: "walletHistoryRecoveryBanner"

    property var recovery: null
    readonly property int recoveryStateEnum: root.recovery ? root.recovery.state : WalletHistoryRecoveryController.Disabled
    readonly property string recoveryState: root.recovery ? root.recovery.stateName : "disabled"
    readonly property bool recoveryIncomplete: root.recovery ? root.recovery.incomplete : false
    readonly property bool cancelAvailable: root.recovery !== null && root.recovery.canCancel
    readonly property bool retryAvailable: root.recovery !== null && root.recovery.canRetry
    readonly property bool unlockAvailable: root.recovery !== null && root.recovery.canUnlock
    readonly property bool progressVisible: root.recoveryStateEnum !== WalletHistoryRecoveryController.Error
        && root.recoveryStateEnum !== WalletHistoryRecoveryController.Cancelled
    property bool ready: false

    Component.onCompleted: root.ready = true
    onRecoveryChanged: if (root.ready) unlockPopup.close()

    function handleBack() {
        if (unlockPopup.visible) {
            unlockPopup.close()
            return true
        }
        return false
    }

    visible: root.recovery !== null && root.recovery.visible
    leftPadding: root.width < 640 ? 16 : 40
    rightPadding: root.leftPadding
    topPadding: 12
    bottomPadding: 12

    background: Rectangle {
        color: Theme.color.neutral1
        Separator {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
        }
    }

    contentItem: ColumnLayout {
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            CoreText {
                id: statusLabel
                objectName: "recoveryStatusText"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.recovery ? root.recovery.statusText : ""
                textStyle: Theme.text.captionStrong
                horizontalAlignment: Text.AlignLeft
                Accessible.role: Accessible.StaticText
                Accessible.name: statusLabel.text
            }

            NeutralButton {
                objectName: "recoveryCancelButton"
                visible: root.cancelAvailable
                text: qsTr("Cancel")
                onClicked: if (root.recovery) root.recovery.cancel()
            }

            NeutralButton {
                objectName: "recoveryUnlockButton"
                visible: root.unlockAvailable
                enabled: root.recovery !== null && !root.recovery.active
                text: qsTr("Unlock")
                onClicked: unlockPopup.open()
            }

            NeutralButton {
                objectName: "recoveryRetryButton"
                visible: root.retryAvailable
                enabled: root.recovery !== null && !root.recovery.active
                text: qsTr("Retry")
                onClicked: if (root.recovery) root.recovery.retry()
            }
        }

        ProgressBar {
            id: progressBar
            objectName: "recoveryProgressBar"
            Layout.fillWidth: true
            visible: root.progressVisible
            from: 0
            to: 1
            value: root.recovery ? root.recovery.progress : 0
            indeterminate: root.recovery ? root.recovery.indeterminate : true
            Accessible.name: qsTr("Wallet history recovery")
            Accessible.description: statusLabel.text

            property real indicatorPosition: 0
            NumberAnimation on indicatorPosition {
                from: -0.25
                to: 1
                duration: 1200
                loops: Animation.Infinite
                running: root.visible && progressBar.visible && progressBar.indeterminate
            }

            background: Rectangle {
                implicitHeight: 6
                radius: 3
                color: Theme.color.neutral3
            }

            contentItem: Item {
                implicitHeight: 6
                clip: true
                Rectangle {
                    width: parent.width * (progressBar.indeterminate ? 0.25 : progressBar.visualPosition)
                    height: parent.height
                    x: progressBar.indeterminate ? progressBar.indicatorPosition * parent.width : 0
                    radius: 3
                    color: Theme.color.accent
                }
            }
        }

        CoreText {
            objectName: "recoveryIncompleteText"
            Layout.fillWidth: true
            visible: root.recoveryIncomplete && !root.progressVisible
            text: qsTr("Wallet history and balance are incomplete.")
            color: Theme.color.neutral7
            textStyle: Theme.text.caption
            horizontalAlignment: Text.AlignLeft
        }

        CoreText {
            id: errorLabel
            objectName: "recoveryErrorText"
            Layout.fillWidth: true
            visible: errorLabel.text.length > 0
            text: root.recovery ? root.recovery.errorText : ""
            color: Theme.color.dangerText
            textStyle: Theme.text.caption
            horizontalAlignment: Text.AlignLeft
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }

    WalletPassphrasePopup {
        id: unlockPopup
        parent: Overlay.overlay
        width: parent ? Math.min(420, parent.width - 32) : 420
        popupObjectName: "recoveryUnlockPopup"
        titleText: qsTr("Unlock wallet")
        descriptionText: qsTr("Enter your wallet password to recover its transaction history.")
        confirmText: qsTr("Recover history")
        passphraseFieldObjectName: "recoveryPassphraseInput"
        cancelButtonObjectName: "recoveryUnlockCancelButton"
        confirmButtonObjectName: "recoveryUnlockConfirmButton"
        onSubmitted: (passphrase) => {
            if (root.recovery) root.recovery.unlockAndRetry(passphrase)
            unlockPopup.close()
        }
    }
}
