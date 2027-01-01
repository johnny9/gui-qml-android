// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

import "../controls"

Item {
    id: root
    objectName: "phoneNoWalletCard"

    property url iconSource: "image://images/wallet"
    property string heading: qsTr("No wallet open")
    property string description: qsTr("Create a new wallet or open an existing one to get started.")
    property bool loading: false
    property bool noWalletsFound: false
    property bool actionsEnabled: true

    signal addWalletRequested()
    signal openWalletSelectionRequested()

    ScrollView {
        id: scrollView
        anchors.fill: parent
        clip: true
        contentWidth: scrollView.availableWidth
        contentHeight: contentFrame.height
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        Item {
            id: contentFrame
            width: scrollView.availableWidth
            height: Math.max(root.height, card.implicitHeight + Theme.space.xxl * 2)

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: Math.max(0, Math.min(parent.width - Theme.space.pageCompact * 2, 420))
                implicitHeight: cardColumn.implicitHeight + Theme.space.xxl * 2
                radius: Theme.radius.card
                color: Theme.color.surface1

                Behavior on color {
                    enabled: Theme.motion.animated
                    ColorAnimation { duration: Theme.motion.normal }
                }

                ColumnLayout {
                    id: cardColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Theme.space.xxl
                    spacing: Theme.space.l

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        radius: 28
                        color: Theme.color.accentTint

                        SpinningIndicator {
                            anchors.centerIn: parent
                            visible: root.loading
                            running: root.loading
                            size: Theme.size.icon.xl
                            color: Theme.color.accentText
                        }

                        Icon {
                            anchors.centerIn: parent
                            visible: !root.loading
                            source: root.iconSource
                            size: 28
                            color: Theme.color.accentText
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.space.m

                        CoreText {
                            objectName: "phoneNoWalletHeading"
                            Layout.fillWidth: true
                            text: root.loading ? qsTr("Loading wallets…") : root.heading
                            textStyle: Theme.text.title
                            color: Theme.color.neutral9
                        }

                        CoreText {
                            objectName: "phoneNoWalletDescription"
                            Layout.fillWidth: true
                            visible: !root.loading && root.description.length > 0
                            text: root.description
                            textStyle: Theme.text.description
                            color: Theme.color.neutral7
                        }
                    }

                    ColumnLayout {
                        visible: !root.loading
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space.m
                        spacing: Theme.space.ml

                        PrimaryButton {
                            objectName: "phoneNoWalletCreateButton"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 48
                            enabled: root.actionsEnabled
                            iconSource: "image://images/plus-filled"
                            text: qsTr("Create or import wallet")
                            onClicked: root.addWalletRequested()
                        }

                        NeutralButton {
                            objectName: "phoneNoWalletOpenButton"
                            visible: !root.noWalletsFound
                            Layout.fillWidth: true
                            Layout.preferredHeight: 48
                            buttonSize: NeutralButton.Large
                            surfaceLevel: 1
                            enabled: root.actionsEnabled
                            text: qsTr("Open existing wallet")
                            onClicked: root.openWalletSelectionRequested()
                        }
                    }
                }
            }
        }
    }
}
