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
    objectName: "phoneActivityPage"
    background: Rectangle { color: Theme.color.background }
    padding: 0
    clip: true

    property WalletQmlModel wallet: null
    property bool loading: false
    property bool noWalletsFound: false
    property bool actionsEnabled: true
    readonly property ActivityList activityList: activityLoader.item as ActivityList

    signal addWalletRequested()
    signal openWalletSelectionRequested()
    signal repeatPaymentRequestRequested(WalletQmlModel requestWallet, string requestId)

    function handleBack() {
        if (root.activityList && root.activityList.depth > 1) {
            root.activityList.returnToList()
            return true
        }
        return false
    }

    Loader {
        id: activityLoader
        anchors.fill: parent
        active: root.wallet !== null
        visible: active
        sourceComponent: Component {
            ActivityList {
                wallet: root.wallet
                onRepeatPaymentRequestRequested: function(requestWallet, requestId) {
                    root.repeatPaymentRequestRequested(requestWallet, requestId)
                }
            }
        }
    }

    PhoneNoWalletCard {
        objectName: "phoneActivityEmptyCard"
        anchors.fill: parent
        visible: root.wallet === null
        iconSource: "qrc:/icons/arrow-up-down.svg"
        heading: qsTr("No wallet open")
        description: qsTr("Create or open a wallet to view your transaction history and payment requests.")
        loading: root.loading
        noWalletsFound: root.noWalletsFound
        actionsEnabled: root.actionsEnabled
        onAddWalletRequested: root.addWalletRequested()
        onOpenWalletSelectionRequested: root.openWalletSelectionRequested()
    }
}
