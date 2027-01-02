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
    readonly property bool isError: root.recoveryStateEnum === WalletHistoryRecoveryController.Error
    readonly property bool isComplete: root.recoveryStateEnum === WalletHistoryRecoveryController.Complete
    readonly property bool isPausedOrLocked: root.recoveryStateEnum === WalletHistoryRecoveryController.Cancelled
        || root.unlockAvailable
    readonly property bool showSpinner: root.progressVisible && !root.isComplete && !root.unlockAvailable
    readonly property bool hasAnyAction: root.cancelAvailable || root.unlockAvailable || root.retryAvailable
    readonly property bool hasMultipleActions: (root.cancelAvailable ? 1 : 0)
        + (root.unlockAvailable ? 1 : 0) + (root.retryAvailable ? 1 : 0) > 1
    readonly property bool stackActionsBelow: root.hasMultipleActions || root.width < 300
    readonly property color toneColor: root.isError ? Theme.color.danger
        : root.isComplete ? Theme.color.success
        : root.isPausedOrLocked ? Theme.color.warning
        : Theme.color.accent
    readonly property color toneIconColor: root.isError ? Theme.color.dangerText
        : root.isComplete ? Theme.color.successText
        : root.isPausedOrLocked ? Theme.color.warningIcon
        : Theme.color.accentText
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
    leftPadding: Theme.space.ml
    rightPadding: Theme.space.ml
    topPadding: Theme.space.ml
    bottomPadding: Theme.space.ml

    background: Rectangle {
        radius: Theme.radius.cardInset
        color: Theme.color.surface1
        border.width: 1
        border.color: root.isError
            ? Qt.rgba(Theme.color.danger.r, Theme.color.danger.g, Theme.color.danger.b, 0.35)
            : root.isPausedOrLocked
                ? Qt.rgba(Theme.color.warning.r, Theme.color.warning.g, Theme.color.warning.b, 0.28)
                : Theme.color.surface3

        Behavior on color {
            enabled: Theme.motion.animated
            ColorAnimation { duration: Theme.motion.normal }
        }
    }

    contentItem: ColumnLayout {
        spacing: Theme.space.m

        GridLayout {
            Layout.fillWidth: true
            columns: root.stackActionsBelow ? 1 : 2
            columnSpacing: Theme.space.ml
            rowSpacing: Theme.space.m

            RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Theme.space.ml

                Rectangle {
                    objectName: "recoveryStatusIconBadge"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: Theme.color.tint(root.toneColor)

                    SpinningIndicator {
                        anchors.centerIn: parent
                        visible: root.showSpinner
                        running: root.visible && root.showSpinner
                        size: Theme.size.icon.m
                        color: Theme.color.accentText
                    }

                    Icon {
                        anchors.centerIn: parent
                        visible: !root.showSpinner
                        size: root.isComplete ? Theme.size.icon.s : Theme.size.icon.m
                        source: root.unlockAvailable ? "qrc:/icons/lock.fill.svg"
                            : root.isComplete ? "image://images/check-bold"
                            : "image://images/alert-filled"
                        color: root.toneIconColor
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    spacing: Theme.space.xxs

                    CoreText {
                        id: statusLabel
                        objectName: "recoveryStatusText"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: root.recovery ? root.recovery.statusText : ""
                        textStyle: Theme.text.menuItemStrong
                        color: Theme.color.neutral9
                        horizontalAlignment: Text.AlignLeft
                        wrap: true
                        Accessible.role: Accessible.StaticText
                        Accessible.name: statusLabel.text
                    }

                    CoreText {
                        objectName: "recoveryIncompleteText"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        visible: root.recoveryIncomplete && !root.progressVisible
                        text: qsTr("Wallet history and balance are incomplete.")
                        color: Theme.color.neutral7
                        textStyle: Theme.text.caption
                        horizontalAlignment: Text.AlignLeft
                        wrap: true
                    }

                    CoreText {
                        id: errorLabel
                        objectName: "recoveryErrorText"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        visible: errorLabel.text.length > 0
                        text: root.recovery ? root.recovery.errorText : ""
                        color: Theme.color.dangerText
                        textStyle: Theme.text.caption
                        horizontalAlignment: Text.AlignLeft
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                }
            }

            RowLayout {
                visible: root.hasAnyAction
                Layout.alignment: root.stackActionsBelow ? Qt.AlignLeft : Qt.AlignVCenter
                Layout.leftMargin: root.stackActionsBelow ? (32 + Theme.space.ml) : 0
                spacing: Theme.space.m

                NeutralButton {
                    objectName: "recoveryUnlockButton"
                    visible: root.unlockAvailable
                    enabled: root.recovery !== null && !root.recovery.active
                    surfaceLevel: 1
                    text: qsTr("Unlock")
                    onClicked: unlockPopup.open()
                }

                NeutralButton {
                    objectName: "recoveryRetryButton"
                    visible: root.retryAvailable
                    enabled: root.recovery !== null && !root.recovery.active
                    surfaceLevel: 1
                    text: qsTr("Retry")
                    onClicked: if (root.recovery) root.recovery.retry()
                }

                NeutralButton {
                    objectName: "recoveryCancelButton"
                    visible: root.cancelAvailable
                    surfaceLevel: 1
                    text: qsTr("Cancel")
                    onClicked: if (root.recovery) root.recovery.cancel()
                }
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
                running: root.visible && progressBar.visible && progressBar.indeterminate && Theme.motion.decorativeLoops
            }

            background: Rectangle {
                implicitHeight: 4
                radius: 2
                color: Theme.color.surface3
            }

            contentItem: Item {
                implicitHeight: 4
                clip: true
                Rectangle {
                    width: parent.width * (progressBar.indeterminate ? 0.25 : progressBar.visualPosition)
                    height: parent.height
                    x: progressBar.indeterminate ? progressBar.indicatorPosition * parent.width : 0
                    radius: 2
                    color: Theme.color.accent
                }
            }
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
