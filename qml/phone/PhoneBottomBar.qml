// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"
import "../controls/utils.js" as Utils
import "../components"

Control {
    id: root
    objectName: "phoneBottomBar"

    property bool walletEnabled: AppMode.walletEnabled
    property string activeTab: "node"
    property bool renderingActive: true

    signal tabSelected(string tabId)

    implicitHeight: 68
    padding: 0
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Navigation bar")

    background: Rectangle {
        color: Theme.color.surface1

        Behavior on color {
            enabled: Theme.motion.animated
            ColorAnimation { duration: Theme.motion.normal }
        }

        Separator {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
        }
    }

    contentItem: RowLayout {
        id: tabsRow
        spacing: 0

        PhoneBottomBarTab {
            id: activityTab
            objectName: "phoneTabActivity"
            visible: root.walletEnabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            tabId: "activity"
            text: qsTr("Activity")
            iconSource: "qrc:/icons/arrow-up-down.svg"
            checked: root.activeTab === "activity"
            onClicked: root.tabSelected("activity")
        }

        PhoneBottomBarTab {
            id: sendTab
            objectName: "phoneTabSend"
            visible: root.walletEnabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            tabId: "send"
            text: qsTr("Send")
            iconSource: "qrc:/icons/activity-send.svg"
            checked: root.activeTab === "send"
            onClicked: root.tabSelected("send")
        }

        PhoneBottomBarTab {
            id: receiveTab
            objectName: "phoneTabReceive"
            visible: root.walletEnabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            tabId: "receive"
            text: qsTr("Receive")
            iconSource: "qrc:/icons/activity-receive.svg"
            checked: root.activeTab === "receive"
            onClicked: root.tabSelected("receive")
        }

        PhoneBottomBarTab {
            id: nodeTab
            objectName: "phoneTabNode"
            Layout.fillWidth: true
            Layout.fillHeight: true
            tabId: "node"
            text: qsTr("Node")
            checked: root.activeTab === "node"
            customIcon: Component {
                MiniBlockClock {
                    iconSize: Theme.size.icon.l
                    pageSelected: root.activeTab === "node"
                    selectedColor: Theme.color.accentText
                    renderingActive: root.renderingActive
                }
            }
            onClicked: root.tabSelected("node")
        }

        PhoneBottomBarTab {
            id: peersTab
            objectName: "phoneTabPeers"
            visible: !root.walletEnabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            tabId: "peers"
            text: qsTr("Peers")
            iconSource: Utils.nodeConnectionIcon(ApplicationModels.nodeModel.numPeers)
            iconSize: Theme.size.icon.xl
            checked: root.activeTab === "peers"
            onClicked: root.tabSelected("peers")
        }

        PhoneBottomBarTab {
            id: settingsTab
            objectName: "phoneTabSettings"
            Layout.fillWidth: true
            Layout.fillHeight: true
            tabId: "settings"
            text: qsTr("Settings")
            iconSource: "image://images/gear-outline"
            checked: root.activeTab === "settings"
            onClicked: root.tabSelected("settings")
        }
    }
}
