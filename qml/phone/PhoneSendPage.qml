// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import org.bitcoincore.qt 1.0

import "../controls"
import "../pages/wallet"

Page {
    id: root
    objectName: "phoneSendPage"
    background: Rectangle { color: Theme.color.background }
    padding: 0
    clip: true

    property WalletQmlModel wallet: null
    property bool loading: false
    property bool noWalletsFound: false
    property bool actionsEnabled: true
    readonly property SendCreate sendCreate: sendLoader.item as SendCreate

    signal addWalletRequested()
    signal openWalletSelectionRequested()
    signal viewTransactionInActivity(string txid)

    function handleBack() {
        if (root.sendCreate && root.sendCreate.depth > 1) {
            root.sendCreate.returnToSendForm()
            return true
        }
        return false
    }

    Loader {
        id: sendLoader
        anchors.fill: parent
        active: root.wallet !== null
        visible: active
        sourceComponent: Component {
            SendCreate {
                wallet: root.wallet
                onViewTransactionInActivity: function(txid) {
                    root.viewTransactionInActivity(txid)
                }
            }
        }
    }

    PhoneNoWalletCard {
        objectName: "phoneSendEmptyCard"
        anchors.fill: parent
        visible: root.wallet === null
        iconSource: "qrc:/icons/activity-send.svg"
        heading: qsTr("No wallet open")
        description: qsTr("Create or open a wallet to prepare and send bitcoin transactions.")
        loading: root.loading
        noWalletsFound: root.noWalletsFound
        actionsEnabled: root.actionsEnabled
        onAddWalletRequested: root.addWalletRequested()
        onOpenWalletSelectionRequested: root.openWalletSelectionRequested()
    }
}
