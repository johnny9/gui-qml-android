// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"

Popup {
    id: root
    objectName: "phoneWalletSheet"

    property alias model: walletList.model
    property real sheetOffset: 0
    property real dragOffset: 0
    readonly property bool fitsParent: visible && parent !== null
    readonly property real maxSheetHeight: fitsParent ? Math.max(280, Math.round(parent.height * 0.78)) : 520

    signal addWallet()
    signal walletSettingsRequested(string name, string format)
    signal closeWalletRequested(string name)

    parent: Overlay.overlay
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    padding: 0

    width: fitsParent ? Math.min(parent.width, 480) : 390
    height: Math.min(implicitHeight, maxSheetHeight)
    implicitHeight: Math.max(260, sheetLayout.implicitHeight)
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? parent.height - height + root.sheetOffset + root.dragOffset : root.sheetOffset + root.dragOffset

    onAboutToShow: {
        root.dragOffset = 0
        if (!Theme.motion.animated) {
            root.sheetOffset = 0
            root.opacity = 1
        }
    }

    onClosed: {
        root.dragOffset = 0
        root.sheetOffset = 0
    }

    Overlay.modal: Rectangle {
        objectName: "dialogPopupDimmer"
        color: Theme.color.modalOverlay
        Behavior on opacity {
            enabled: Theme.motion.animated
            NumberAnimation {
                duration: Theme.motion.fade(Theme.motion.exit)
                easing.type: Theme.motion.easing.move
            }
        }
    }

    enter: Theme.motion.animated ? enterTransition : null
    exit: Theme.motion.animated ? exitTransition : null

    property Transition enterTransition: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: Theme.motion.fade(Theme.motion.normal)
            easing.type: Theme.motion.easing.enter
        }
        NumberAnimation {
            property: "sheetOffset"
            from: Theme.motion.reduced ? 0 : Math.min(root.height, 240)
            to: 0
            duration: Theme.motion.travel(Theme.motion.slow)
            easing.type: Theme.motion.easing.enter
        }
    }

    property Transition exitTransition: Transition {
        NumberAnimation {
            property: "opacity"
            to: 0
            duration: Theme.motion.fade(Theme.motion.exit)
            easing.type: Theme.motion.easing.exit
        }
        NumberAnimation {
            property: "sheetOffset"
            to: Theme.motion.reduced ? 0 : Math.min(root.height, 240)
            duration: Theme.motion.travel(Theme.motion.exit)
            easing.type: Theme.motion.easing.exit
        }
    }

    Connections {
        target: ApplicationModels.walletManager
        function onWalletLoadSucceeded() {
            root.close()
        }
        function onWalletMigrationRequired() {
            root.close()
        }
    }

    background: Item {
        Rectangle {
            objectName: "phoneWalletSheetSurface"
            anchors.fill: parent
            color: Theme.color.surface1
            radius: Theme.radius.sheet
            border.color: Theme.color.surface3
            border.width: 1
        }
        // Square off the bottom corners so the sheet rests flush with the bottom edge.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.radius.sheet
            color: Theme.color.surface1
        }
    }

    contentItem: ColumnLayout {
        id: sheetLayout
        spacing: 0

        Item {
            id: dragHeaderArea
            Layout.fillWidth: true
            implicitHeight: headerColumn.implicitHeight

            DragHandler {
                id: dismissDrag
                target: null
                xAxis.enabled: false
                yAxis.enabled: true
                onTranslationChanged: {
                    if (dismissDrag.active) {
                        root.dragOffset = Math.max(0, dismissDrag.translation.y)
                    }
                }
                onActiveChanged: {
                    if (!dismissDrag.active) {
                        if (root.dragOffset > 64) {
                            root.close()
                        } else {
                            root.dragOffset = 0
                        }
                    }
                }
            }

            ColumnLayout {
                id: headerColumn
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Theme.space.m

                Rectangle {
                    objectName: "phoneWalletSheetHandle"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Theme.space.ml
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 4
                    radius: 2
                    color: Theme.color.neutral4
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.space.l
                    Layout.rightMargin: Theme.space.l
                    Layout.bottomMargin: Theme.space.m
                    spacing: Theme.space.m

                    CoreText {
                        objectName: "phoneWalletSheetTitle"
                        Layout.fillWidth: true
                        text: qsTr("Wallets")
                        textStyle: Theme.text.heading
                        color: Theme.color.neutral9
                        horizontalAlignment: Text.AlignLeft
                        wrap: false
                        elide: Text.ElideRight
                    }

                    CloseButton {
                        objectName: "phoneWalletSheetCloseButton"
                        buttonSize: CloseButton.Medium
                        onClicked: root.close()
                    }
                }
            }
        }

        Separator {
            Layout.fillWidth: true
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            implicitHeight: walletList.count > 0
                ? Math.min(
                    Math.max(walletList.contentHeight + walletList.topMargin + walletList.bottomMargin,
                             68 + walletList.topMargin + walletList.bottomMargin),
                    Math.max(68 + walletList.topMargin + walletList.bottomMargin, root.maxSheetHeight - 150))
                : emptyStateColumn.implicitHeight + Theme.space.xxl * 2

            ListView {
                id: walletList
                objectName: "phoneWalletSheetList"
                anchors.fill: parent
                visible: walletList.count > 0
                clip: true
                spacing: Theme.space.xs
                topMargin: Theme.space.m
                bottomMargin: Theme.space.m
                leftMargin: Theme.space.l
                rightMargin: Theme.space.l
                model: ApplicationModels.walletListModel

                ScrollBar.vertical: ScrollBar {
                    policy: walletList.contentHeight > walletList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                }

                section.property: "walletSection"
                section.criteria: ViewSection.FullString
                section.delegate: CoreText {
                    required property string section
                    objectName: "phoneWalletSheetSection_" + section
                    width: walletList.width - walletList.leftMargin - walletList.rightMargin
                    height: 32
                    leftPadding: 0
                    rightPadding: 0
                    text: section === "open" ? qsTr("Open wallets") : qsTr("Closed wallets")
                    horizontalAlignment: Text.AlignLeft
                    textStyle: Theme.text.captionStrong
                    color: Theme.color.neutral6
                }

                delegate: ItemDelegate {
                    id: walletRow
                    required property var model
                    required property int index
                    required property string name
                    required property string displayName
                    required property string format
                    required property int loadState
                    required property string errorMessage
                    required property string balance
                    required property var balanceSatoshi
                    required property int keySchemeKind
                    required property bool importing
                    readonly property bool historyIncomplete: walletRow.model.historyIncomplete === true

                    readonly property bool selectable: !ApplicationModels.walletManager.walletLoadInProgress
                        && !walletRow.importing
                        && (!ApplicationModels.walletManager.walletImportInProgress || walletRow.loadState === WalletListModel.Open)
                    readonly property bool isActiveWallet: walletRow.loadState === WalletListModel.Open
                        && ApplicationModels.walletManager.selectedWallet !== null
                        && ApplicationModels.walletManager.selectedWallet.name === walletRow.name
                    readonly property string safeName: walletRow.name.replace(/[^A-Za-z0-9_]/g, "_")
                    readonly property string iconSource: {
                        if (walletRow.loadState !== WalletListModel.Open) return "image://images/wallet"
                        const filled = walletRow.isActiveWallet
                        if (walletRow.keySchemeKind === WalletQmlModel.WatchOnly) {
                            return filled ? "image://images/visible-filled" : "image://images/visible"
                        }
                        if (walletRow.keySchemeKind === WalletQmlModel.MultiKey) {
                            return filled ? "image://images/two-keys-filled" : "image://images/two-keys"
                        }
                        return filled ? "image://images/key-filled" : "image://images/key"
                    }
                    readonly property string statusText: {
                        switch (walletRow.loadState) {
                        case WalletListModel.Loading:
                            return walletRow.importing ? qsTr("Importing…") : qsTr("Loading…")
                        case WalletListModel.LoadError:
                            return qsTr("Failed to open wallet")
                        case WalletListModel.Open:
                            if (walletRow.historyIncomplete) return qsTr("History incomplete")
                            return walletRow.balance + " " + (ApplicationModels.optionsModel.displayUnit === BitcoinAmount.SAT
                                ? ApplicationModels.optionsModel.displayUnitLabelForAmount(walletRow.balanceSatoshi)
                                : ApplicationModels.optionsModel.displayUnitLabel)
                        case WalletListModel.Closed:
                        default:
                            return qsTr("Closed")
                        }
                    }

                    objectName: "phoneWalletSheetItem_" + walletRow.safeName
                    width: walletList.width - walletList.leftMargin - walletList.rightMargin
                    height: walletRow.loadState === WalletListModel.Open ? 68 : 56
                    checked: walletRow.isActiveWallet
                    enabled: walletRow.selectable
                    hoverEnabled: AppMode.isDesktop
                    focusPolicy: Qt.StrongFocus
                    leftPadding: Theme.space.ml
                    rightPadding: Theme.space.m
                    topPadding: Theme.space.s
                    bottomPadding: Theme.space.s

                    Accessible.role: Accessible.ListItem
                    Accessible.name: walletRow.displayName
                    Accessible.description: walletRow.loadState === WalletListModel.Open && !walletRow.historyIncomplete && ApplicationModels.optionsModel.hideAmounts
                        ? qsTr("Hidden amount") : walletRow.statusText
                    Accessible.selected: walletRow.isActiveWallet

                    background: StateBackground {
                        radius: Theme.radius.cardInset
                        stateColor: walletRow.down ? Theme.color.surfacePressed
                            : walletRow.isActiveWallet ? Theme.color.surfaceSelected
                            : walletRow.hovered ? Theme.color.surfaceHover
                            : "transparent"

                        FocusBorder {
                            visible: walletRow.visualFocus
                            targetRadius: parent.radius
                        }
                    }

                    contentItem: RowLayout {
                        spacing: Theme.space.ml

                        Icon {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            size: 24
                            source: walletRow.iconSource
                            color: walletRow.isActiveWallet ? Theme.color.accentText : Theme.color.neutral9
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            CoreText {
                                objectName: "phoneWalletSheetName_" + walletRow.safeName
                                Layout.fillWidth: true
                                text: walletRow.displayName
                                horizontalAlignment: Text.AlignLeft
                                textStyle: Theme.text.menuItemStrong
                                color: walletRow.isActiveWallet ? Theme.color.accentText : Theme.color.neutral9
                                wrap: false
                                elide: Text.ElideRight
                                Accessible.ignored: true
                            }

                            BitcoinAmountDisplayLabel {
                                objectName: "phoneWalletSheetStatus_" + walletRow.safeName
                                Layout.fillWidth: true
                                visible: walletRow.statusText.length > 0
                                text: walletRow.statusText
                                horizontalAlignment: Text.AlignLeft
                                textStyle: walletRow.loadState === WalletListModel.Open && !walletRow.historyIncomplete
                                    ? Theme.text.amountCaption : Theme.text.caption
                                color: walletRow.loadState === WalletListModel.LoadError
                                    ? Theme.color.dangerText
                                    : (walletRow.isActiveWallet ? Theme.color.accentText : Theme.color.neutral7)
                                wrap: false
                                elide: Text.ElideRight
                                animateUnitChanges: walletRow.loadState === WalletListModel.Open && !walletRow.historyIncomplete
                                hidesAmount: walletRow.loadState === WalletListModel.Open && !walletRow.historyIncomplete
                            }
                        }

                        Rectangle {
                            objectName: "phoneWalletSheetActiveBadge_" + walletRow.safeName
                            visible: walletRow.isActiveWallet
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 11
                            color: Theme.color.accent

                            Icon {
                                anchors.centerIn: parent
                                size: 14
                                source: "image://images/check-bold"
                                color: Theme.color.accentForeground
                            }
                        }

                        IconButton {
                            objectName: "phoneWalletSheetSettings_" + walletRow.safeName
                            visible: walletRow.loadState === WalletListModel.Open
                            enabled: visible && !ApplicationModels.walletManager.walletLoadInProgress
                            Layout.alignment: Qt.AlignVCenter
                            size: 40
                            iconSize: Theme.size.icon.l
                            iconSource: "image://images/gear-outline"
                            iconColor: Theme.color.neutral7
                            accessibleName: qsTr("Settings for %1").arg(walletRow.displayName)
                            onClicked: {
                                root.close()
                                root.walletSettingsRequested(walletRow.name, walletRow.format)
                            }
                        }

                        IconButton {
                            objectName: "phoneWalletSheetClose_" + walletRow.safeName
                            visible: walletRow.loadState === WalletListModel.Open
                            enabled: visible && !ApplicationModels.walletManager.walletLoadInProgress
                            Layout.alignment: Qt.AlignVCenter
                            size: 40
                            iconSize: Theme.size.icon.l
                            iconSource: "image://images/cross"
                            iconColor: Theme.color.neutral7
                            accessibleName: qsTr("Close %1").arg(walletRow.displayName)
                            onClicked: {
                                root.close()
                                root.closeWalletRequested(walletRow.name)
                            }
                        }

                        SpinningIndicator {
                            Layout.alignment: Qt.AlignVCenter
                            size: Theme.size.icon.l
                            color: Theme.color.neutral7
                            running: walletRow.loadState === WalletListModel.Loading
                            visible: running
                        }
                    }

                    onClicked: {
                        if (!walletRow.selectable) return
                        ApplicationModels.walletManager.setSelectedWallet(walletRow.name, walletRow.format)
                        if (ApplicationModels.walletManager.isWalletOpen(walletRow.name)) {
                            root.close()
                        }
                    }
                }
            }

            ColumnLayout {
                id: emptyStateColumn
                objectName: "phoneWalletSheetEmpty"
                visible: walletList.count === 0
                anchors.centerIn: parent
                width: Math.max(0, parent.width - Theme.space.xxl * 2)
                spacing: Theme.space.m

                Icon {
                    Layout.alignment: Qt.AlignHCenter
                    source: "image://images/wallet"
                    size: 36
                    color: Theme.color.neutral5
                }

                CoreText {
                    Layout.fillWidth: true
                    text: qsTr("No wallets yet")
                    textStyle: Theme.text.heading
                    color: Theme.color.neutral9
                }

                CoreText {
                    Layout.fillWidth: true
                    text: qsTr("Create a new wallet or import an existing backup to start sending and receiving bitcoin.")
                    textStyle: Theme.text.description
                    color: Theme.color.neutral7
                }
            }
        }

        Separator {
            Layout.fillWidth: true
        }

        PrimaryButton {
            objectName: "phoneWalletSheetAddButton"
            Layout.fillWidth: true
            Layout.leftMargin: Theme.space.l
            Layout.rightMargin: Theme.space.l
            Layout.topMargin: Theme.space.l
            Layout.bottomMargin: Theme.space.l
            Layout.preferredHeight: 48
            iconSource: "image://images/plus-filled"
            text: qsTr("Create or import wallet")
            enabled: !ApplicationModels.walletManager.walletLoadInProgress
                && !ApplicationModels.walletManager.walletImportInProgress
            onClicked: {
                root.close()
                root.addWallet()
            }
        }
    }
}
