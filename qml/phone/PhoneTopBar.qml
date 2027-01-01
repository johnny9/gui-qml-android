// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"
import "../components"

Control {
    id: root
    objectName: "phoneTopBar"

    property bool walletEnabled: AppMode.walletEnabled
    property bool walletSheetOpen: false
    property WalletQmlModel activeWallet: null
    property bool walletLoading: false
    property bool noWalletLoaded: true
    property bool noWalletsFound: false
    property string title: qsTr("Bitcoin Core (johnny9)")

    readonly property int walletKeySchemeKind: root.activeWallet ? root.activeWallet.keySchemeKind : WalletQmlModel.SingleKey
    readonly property string walletDisplayName: root.activeWallet ? root.activeWallet.displayName : ""
    readonly property string walletBalance: root.activeWallet ? root.activeWallet.balance : ""
    readonly property var walletBalanceSatoshi: root.activeWallet ? root.activeWallet.balanceSatoshi : 0
    readonly property bool walletHistoryIncomplete: root.activeWallet !== null && root.activeWallet.historyIncomplete

    signal walletPillClicked()

    implicitHeight: 58
    leftPadding: Theme.space.ml
    rightPadding: Theme.space.ml
    topPadding: Theme.space.xs
    bottomPadding: Theme.space.xs

    background: Rectangle {
        color: Theme.color.background

        Behavior on color {
            enabled: Theme.motion.animated
            ColorAnimation { duration: Theme.motion.normal }
        }

        Separator {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
        }
    }

    contentItem: RowLayout {
        spacing: Theme.space.m

        AbstractButton {
            id: walletPill
            objectName: "phoneWalletPill"
            visible: root.walletEnabled
            checked: root.walletSheetOpen
            hoverEnabled: AppMode.isDesktop
            focusPolicy: Qt.StrongFocus
            implicitHeight: 48
            Layout.fillWidth: true
            Layout.maximumWidth: 260
            Layout.alignment: Qt.AlignVCenter
            leftPadding: Theme.space.ml
            rightPadding: Theme.space.m
            topPadding: Theme.space.xs
            bottomPadding: Theme.space.xs

            Accessible.role: Accessible.Button
            Accessible.name: root.walletLoading
                ? qsTr("Loading wallets")
                : root.noWalletLoaded
                    ? (root.noWalletsFound ? qsTr("Add wallet") : qsTr("Select wallet"))
                    : qsTr("Switch wallet: %1").arg(root.walletDisplayName)

            onClicked: root.walletPillClicked()

            HoverHandler {
                enabled: AppMode.isDesktop
                cursorShape: Qt.PointingHandCursor
            }

            background: StateBackground {
                radius: Theme.radius.cardInset
                stateColor: walletPill.pressed ? Theme.color.surfacePressed
                    : walletPill.checked ? Theme.color.surfaceSelected
                    : walletPill.hovered ? Theme.color.surfaceHover
                    : Theme.color.surface1

                FocusBorder {
                    objectName: "phoneWalletPillFocusBorder"
                    visible: walletPill.visualFocus
                    targetRadius: parent.radius
                }
            }

            contentItem: RowLayout {
                spacing: Theme.space.m

                RowLayout {
                    objectName: "phoneWalletPillSkeleton"
                    visible: root.walletLoading
                    Layout.fillWidth: true
                    spacing: Theme.space.m

                    Skeleton {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        loading: root.walletLoading
                        radius: 4
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Skeleton {
                            Layout.fillWidth: true
                            Layout.maximumWidth: 84
                            Layout.preferredHeight: 11
                            loading: root.walletLoading
                        }
                        Skeleton {
                            Layout.fillWidth: true
                            Layout.maximumWidth: 108
                            Layout.preferredHeight: 9
                            loading: root.walletLoading
                        }
                    }
                }

                Icon {
                    objectName: "phoneWalletPillIcon"
                    visible: !root.walletLoading
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    size: 20
                    source: {
                        if (root.noWalletLoaded) return "image://images/wallet"
                        if (root.walletKeySchemeKind === WalletQmlModel.WatchOnly) return "image://images/visible-filled"
                        if (root.walletKeySchemeKind === WalletQmlModel.MultiKey) return "image://images/two-keys-filled"
                        return "image://images/key-filled"
                    }
                    color: root.noWalletLoaded ? Theme.color.accentText : Theme.color.neutral9
                }

                ColumnLayout {
                    visible: !root.walletLoading
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 1

                    CoreText {
                        objectName: "phoneWalletPillName"
                        Layout.fillWidth: true
                        text: root.noWalletLoaded
                            ? (root.noWalletsFound ? qsTr("Add wallet") : qsTr("Select wallet"))
                            : root.walletDisplayName
                        textStyle: Theme.text.subheading
                        color: Theme.color.neutral9
                        horizontalAlignment: Text.AlignLeft
                        wrap: false
                        elide: Text.ElideRight
                        Accessible.ignored: true
                    }

                    BitcoinAmountDisplayLabel {
                        objectName: "phoneWalletPillBalance"
                        Layout.fillWidth: true
                        visible: !root.walletLoading && !root.noWalletLoaded && !root.walletHistoryIncomplete
                        hidesAmount: true
                        amount: root.walletBalance
                        unit: ApplicationModels.optionsModel !== null
                            ? (ApplicationModels.optionsModel.displayUnit === BitcoinAmount.SAT
                                ? ApplicationModels.optionsModel.displayUnitLabelForAmount(root.walletBalanceSatoshi)
                                : ApplicationModels.optionsModel.displayUnitLabel)
                            : ""
                        color: Theme.color.neutral7
                        textStyle: Theme.text.amountCaption
                        horizontalAlignment: Text.AlignLeft
                        wrap: false
                        elide: Text.ElideRight
                    }

                    CoreText {
                        objectName: "phoneWalletPillRecoveryText"
                        Layout.fillWidth: true
                        visible: !root.walletLoading && !root.noWalletLoaded && root.walletHistoryIncomplete
                        text: qsTr("History incomplete")
                        color: Theme.color.neutral7
                        textStyle: Theme.text.caption
                        horizontalAlignment: Text.AlignLeft
                        wrap: false
                        elide: Text.ElideRight
                        Accessible.ignored: true
                    }
                }

                Icon {
                    visible: !root.walletLoading
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    size: 14
                    source: "image://images/caret-down-medium-filled"
                    color: Theme.color.neutral6
                }
            }
        }

        RowLayout {
            id: nodeOnlyBrand
            objectName: "phoneTopBarTitleRow"
            visible: !root.walletEnabled
            Layout.fillWidth: true
            spacing: Theme.space.m

            Icon {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                size: 24
                source: "image://images/bitcoin-circle"
                color: Theme.color.accent
            }

            CoreText {
                objectName: "phoneTopBarTitle"
                Layout.fillWidth: true
                text: root.title
                textStyle: Theme.text.heading
                color: Theme.color.neutral9
                horizontalAlignment: Text.AlignLeft
                wrap: false
                elide: Text.ElideRight
            }
        }

        Item {
            visible: root.walletEnabled
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        }

        NetworkIndicator {
            objectName: "phoneTopBarNetworkIndicator"
            Layout.alignment: Qt.AlignVCenter
            textStyle: Theme.text.caption
            shorten: true
        }

        NodeStatusActions {
            objectName: "phoneTopBarNodeActions"
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
