// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"

AlertPopup {
    id: root
    objectName: "nodeFatalErrorPopup"

    property bool debugLogCopied: false
    property string debugLogText: ""

    function syncOpenState() {
        if (ApplicationModels.nodeModel.startupError.length > 0 && !opened) {
            open()
        }
    }

    function loadDebugLogText() {
        if (ApplicationModels.debugLogModel && ApplicationModels.debugLogModel.fileLoggingEnabled) {
            root.debugLogText = ApplicationModels.debugLogModel.recentLogText(200)
        } else {
            root.debugLogText = ""
        }
        return root.debugLogText
    }

    function copyDebugLog() {
        const text = root.loadDebugLogText()
        if (text.length === 0) return
        Clipboard.setText(text)
        root.debugLogCopied = true
        copiedResetTimer.restart()
    }

    Connections {
        target: ApplicationModels.nodeModel
        function onStartupErrorChanged() {
            root.syncOpenState()
        }
    }

    Component.onCompleted: syncOpenState()

    Timer {
        id: copiedResetTimer
        interval: 2000
        onTriggered: root.debugLogCopied = false
    }

    z: 100
    dismissible: false
    title: qsTr("Fatal node error")
    message: ApplicationModels.nodeModel.startupError
    messageObjectName: "nodeFatalErrorText"
    messageAlignment: Text.AlignLeft
    tone: AlertPopup.Error
    iconSource: "image://images/error"
    implicitWidth: Math.max(480, horizontalActionsWidth + 40)

    content: RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space.s
        visible: !!ApplicationModels.debugLogModel && ApplicationModels.debugLogModel.fileLoggingEnabled

        NeutralButton {
            objectName: "nodeFatalViewDebugLogButton"
            Layout.fillWidth: true
            text: qsTr("View debug log")
            onClicked: {
                root.loadDebugLogText()
                fatalDebugLogPopup.open()
            }
        }

        NeutralButton {
            objectName: "nodeFatalCopyDebugLogButton"
            Layout.fillWidth: true
            text: root.debugLogCopied ? qsTr("Copied") : qsTr("Copy debug log")
            onClicked: root.copyDebugLog()
        }
    }

    AlertAction {
        id: disableBlockFilterAction
        text: qsTr("Disable filters & shut down")
        role: AlertAction.Normal
        buttonObjectName: "nodeFatalDisableBlockFilterButton"
        closesPopup: false
        onTriggered: ApplicationModels.nodeModel.disableBlockFilterIndexAndShutdown()
    }

    AlertAction {
        id: reindexAction
        text: qsTr("Reindex on next start")
        role: AlertAction.Normal
        buttonObjectName: "nodeFatalReindexButton"
        closesPopup: false
        onTriggered: ApplicationModels.nodeModel.scheduleReindexAndShutdown()
    }

    AlertAction {
        id: shutdownAction
        text: qsTr("Shut down")
        role: (ApplicationModels.nodeModel.canReindexToRecover || ApplicationModels.nodeModel.canDisableBlockFilterIndexToRecover)
            ? AlertAction.Destructive : AlertAction.Normal
        buttonObjectName: "nodeFatalShutdownButton"
        closesPopup: false
        onTriggered: ApplicationModels.nodeModel.requestShutdown()
    }

    actionList: {
        const actions = []
        if (ApplicationModels.nodeModel.canDisableBlockFilterIndexToRecover) {
            actions.push(disableBlockFilterAction)
        }
        if (ApplicationModels.nodeModel.canReindexToRecover) {
            actions.push(reindexAction)
        }
        actions.push(shutdownAction)
        return actions
    }

    DialogPopup {
        id: fatalDebugLogPopup
        objectName: "nodeFatalDebugLogPopup"
        parent: root.parent
        z: 200
        modal: true
        title: qsTr("Debug log")
        implicitWidth: Math.min(640, parent ? parent.width - 32 : 640)
        implicitHeight: Math.min(540, parent ? parent.height - 64 : 540)
        padding: Theme.space.xl
        horizontalPadding: Theme.space.xl

        contentItem: ColumnLayout {
            spacing: Theme.space.m
            focus: true

            Keys.onReleased: function(event) {
                if (event.key === Qt.Key_Back) {
                    fatalDebugLogPopup.close()
                    event.accepted = true
                }
            }

            CoreText {
                Layout.fillWidth: true
                text: qsTr("Recent debug log")
                textStyle: Theme.text.subtitle
                color: Theme.color.neutral9
                horizontalAlignment: Text.AlignLeft
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                color: Theme.color.surface2
                radius: Theme.radius.s
                border.color: Theme.color.surfaceDivider
                border.width: 1
                clip: true

                Flickable {
                    id: logFlickable
                    anchors.fill: parent
                    anchors.margins: Theme.space.m
                    contentWidth: width
                    contentHeight: logText.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    CoreText {
                        id: logText
                        objectName: "nodeFatalDebugLogText"
                        width: logFlickable.width
                        text: root.debugLogText.length > 0
                            ? root.debugLogText
                            : qsTr("No debug log entries available.")
                        textStyle: Theme.text.monoCaption
                        color: Theme.color.neutral8
                        horizontalAlignment: Text.AlignLeft
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space.s

                NeutralButton {
                    objectName: "nodeFatalDebugLogCopyButton"
                    Layout.fillWidth: true
                    text: root.debugLogCopied ? qsTr("Copied") : qsTr("Copy")
                    onClicked: root.copyDebugLog()
                }

                NeutralButton {
                    objectName: "nodeFatalDebugLogShareButton"
                    Layout.fillWidth: true
                    visible: !!ApplicationModels.debugLogModel
                        && ApplicationModels.debugLogModel.fileLoggingEnabled
                        && ApplicationModels.debugLogModel.canShareLogFile
                    text: qsTr("Share")
                    onClicked: ApplicationModels.debugLogModel.shareLogFile()
                }

                PrimaryButton {
                    objectName: "nodeFatalDebugLogCloseButton"
                    Layout.fillWidth: true
                    text: qsTr("Close")
                    onClicked: fatalDebugLogPopup.close()
                }
            }
        }
    }
}
