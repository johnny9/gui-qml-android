// Copyright (c) 2023-present The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"

ColumnLayout {
    id: root
    property var snapshotModelRef: ApplicationModels.snapshotModel
    readonly property string snapshotState: snapshotModelRef ? snapshotModelRef.state : "idle"
    readonly property bool hasFile: !!snapshotModelRef && snapshotModelRef.fileName.length > 0
    spacing: Theme.space.l

    function chooseFile() {
        if (root.snapshotModelRef && root.snapshotState !== "loading" && root.snapshotState !== "loaded")
            fileDialog.open()
    }

    AppFileDialog {
        id: fileDialog
        objectName: "snapshotFileDialog"
        //: Title of the file chooser for an AssumeUTXO snapshot.
        title: qsTr("Choose snapshot file")
        fileMode: AppFileDialog.OpenFile
        //: File filters for a Bitcoin Core UTXO snapshot.
        nameFilters: [qsTr("Snapshot files (*.dat)"), qsTr("All files (*)")]
        onAccepted: if (root.snapshotModelRef) root.snapshotModelRef.selectFile(fileDialog.selectedFile)
    }

    FormSection {
        Layout.fillWidth: true
        visible: root.hasFile
        surfaceLevel: 1

        FormRow {
            Layout.fillWidth: true
            //: Label for the snapshot file selected by the user.
            title: qsTr("Snapshot file")
            showDivider: false
            bodyItem: CoreText {
                objectName: "snapshotFileName"
                Layout.fillWidth: true
                text: root.snapshotModelRef ? root.snapshotModelRef.fileName : ""
                textFormat: Text.PlainText
                color: Theme.color.neutral7
                textStyle: Theme.text.monoCaption
                wrap: true
                wrapMode: Text.WrapAnywhere
                horizontalAlignment: Text.AlignLeft
            }
        }
    }

    ProgressBar {
        objectName: "snapshotLoadingProgress"
        Layout.fillWidth: true
        visible: root.snapshotState === "loading"
        indeterminate: visible
        //: Accessible label for an indeterminate snapshot import indicator.
        Accessible.name: qsTr("Loading snapshot")
    }

    CoreText {
        objectName: "snapshotErrorText"
        Layout.fillWidth: true
        visible: root.snapshotState === "error"
        text: root.snapshotModelRef ? root.snapshotModelRef.error : ""
        textFormat: Text.PlainText
        color: Theme.color.dangerText
        textStyle: Theme.text.caption
        wrap: true
        wrapMode: Text.WrapAnywhere
        horizontalAlignment: Text.AlignLeft
    }

    LinkButton {
        objectName: "snapshotChooseAnotherFile"
        Layout.alignment: Qt.AlignHCenter
        visible: root.snapshotState === "error"
        //: Choose a different snapshot after an import failure.
        text: qsTr("Choose another file")
        onClicked: root.chooseFile()
    }

    FormSection {
        objectName: "snapshotDetails"
        Layout.fillWidth: true
        visible: root.snapshotState === "loaded"
        surfaceLevel: 1
        //: Heading for the metadata returned after importing a snapshot.
        title: qsTr("Snapshot details")

        FormRow {
            objectName: "snapshotBlockHeight"
            Layout.fillWidth: true
            //: Block height at the base of the imported snapshot.
            title: qsTr("Block height")
            property string value: root.snapshotModelRef ? String(root.snapshotModelRef.blockHeight) : ""
            trailingItem: CoreText {
                objectName: "snapshotBlockHeightValue"
                text: root.snapshotModelRef ? String(root.snapshotModelRef.blockHeight) : ""
                textFormat: Text.PlainText
                textStyle: Theme.text.description
                horizontalAlignment: Text.AlignRight
            }
        }
        FormRow {
            objectName: "snapshotCoins"
            Layout.fillWidth: true
            visible: !!root.snapshotModelRef && String(root.snapshotModelRef.coins).length > 0
            //: Number of unspent transaction outputs in the imported snapshot.
            title: qsTr("Unspent outputs")
            property string value: root.snapshotModelRef ? String(root.snapshotModelRef.coins) : ""
            trailingItem: CoreText {
                objectName: "snapshotCoinsValue"
                text: root.snapshotModelRef ? String(root.snapshotModelRef.coins) : ""
                textFormat: Text.PlainText
                textStyle: Theme.text.description
                horizontalAlignment: Text.AlignRight
            }
        }
        FormRow {
            Layout.fillWidth: true
            //: Hash of the block at the base of the imported snapshot.
            title: qsTr("Base block hash")
            showDivider: false
            bodyItem: CoreText {
                objectName: "snapshotBaseHash"
                Layout.fillWidth: true
                text: root.snapshotModelRef ? root.snapshotModelRef.baseHash : ""
                textFormat: Text.PlainText
                color: Theme.color.neutral7
                textStyle: Theme.text.monoCaption
                wrap: true
                wrapMode: Text.WrapAnywhere
                horizontalAlignment: Text.AlignLeft
            }
        }
    }
}
