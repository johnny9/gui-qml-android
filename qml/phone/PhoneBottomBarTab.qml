// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import org.bitcoincore.qt 1.0

import "../controls"

AbstractButton {
    id: root

    required property string tabId
    property url iconSource: ""
    property int iconSize: Theme.size.icon.l
    property Component customIcon: null

    readonly property color activeColor: Theme.color.accentText
    readonly property color inactiveColor: Theme.color.neutral7
    readonly property color contentColor: root.checked ? root.activeColor
        : root.pressed ? Theme.color.neutral9 : root.inactiveColor

    checkable: true
    hoverEnabled: AppMode.isDesktop
    focusPolicy: Qt.StrongFocus
    padding: 0
    implicitHeight: 64
    implicitWidth: Math.max(56, contentColumn.implicitWidth + Theme.space.m)

    Accessible.role: Accessible.PageTab
    Accessible.name: root.text
    Accessible.checked: root.checked

    HoverHandler {
        enabled: AppMode.isDesktop
        cursorShape: Qt.PointingHandCursor
    }

    background: Item {
        Rectangle {
            objectName: root.objectName.length > 0 ? root.objectName + "ActiveBar" : ""
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.checked ? 32 : 0
            height: 3
            radius: 1.5
            color: Theme.color.accent
            visible: root.checked

            Behavior on width {
                enabled: Theme.motion.animated && !Theme.motion.reduced
                NumberAnimation { duration: Theme.motion.fast; easing.type: Theme.motion.easing.enter }
            }
        }

        FocusBorder {
            objectName: root.objectName.length > 0 ? root.objectName + "FocusBorder" : ""
            visible: root.visualFocus
            targetRadius: Theme.radius.m
            topMargin: Theme.space.xs
            bottomMargin: Theme.space.xs
            leftMargin: Theme.space.xs
            rightMargin: Theme.space.xs
        }
    }

    contentItem: ColumnLayout {
        id: contentColumn
        spacing: Theme.space.xs

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Theme.space.s
            implicitWidth: 48
            implicitHeight: 28

            StateBackground {
                anchors.fill: parent
                radius: height / 2
                stateColor: root.checked ? Theme.color.accentTint
                    : root.pressed ? Theme.color.surfacePressed
                    : root.hovered ? Theme.color.surfaceHover
                    : "transparent"
            }

            Icon {
                visible: root.customIcon === null && root.iconSource.toString().length > 0
                anchors.centerIn: parent
                source: root.iconSource
                size: root.iconSize
                color: root.contentColor
                animatesColor: false
            }

            Loader {
                anchors.centerIn: parent
                active: root.customIcon !== null
                visible: active
                sourceComponent: root.customIcon
            }
        }

        CoreText {
            Layout.fillWidth: true
            Layout.bottomMargin: Theme.space.xs
            text: root.text
            textStyle: root.checked ? Theme.text.captionStrong : Theme.text.caption
            color: root.contentColor
            horizontalAlignment: Text.AlignHCenter
            wrap: false
            elide: Text.ElideRight
            Accessible.ignored: true
        }
    }
}
