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
    objectName: "phoneReceivePage"
    background: Rectangle { color: Theme.color.background }
    padding: 0
    clip: true

    property WalletQmlModel wallet: null
    property bool loading: false
    property bool noWalletsFound: false
    property bool actionsEnabled: true
    readonly property ReceivePage receivePage: receiveLoader.item as ReceivePage

    signal addWalletRequested()
    signal openWalletSelectionRequested()
    signal addressHistoryRequested()
    signal paymentRequestCreated()
    signal repeatPaymentRequestRequested(WalletQmlModel requestWallet, string requestId)

    Loader {
        id: receiveLoader
        anchors.fill: parent
        active: root.wallet !== null
        visible: active
        sourceComponent: Component {
            ReceivePage {
                wallet: root.wallet
                onAddressHistoryRequested: root.addressHistoryRequested()
                onPaymentRequestCreated: root.paymentRequestCreated()
                onRepeatPaymentRequestRequested: function(requestWallet, requestId) {
                    root.repeatPaymentRequestRequested(requestWallet, requestId)
                }
            }
        }
    }

    PhoneNoWalletCard {
        objectName: "phoneReceiveEmptyCard"
        anchors.fill: parent
        visible: root.wallet === null
        iconSource: "qrc:/icons/activity-receive.svg"
        heading: qsTr("No wallet open")
        description: qsTr("Create or open a wallet to generate receiving addresses and payment requests.")
        loading: root.loading
        noWalletsFound: root.noWalletsFound
        actionsEnabled: root.actionsEnabled
        onAddWalletRequested: root.addWalletRequested()
        onOpenWalletSelectionRequested: root.openWalletSelectionRequested()
    }
}
