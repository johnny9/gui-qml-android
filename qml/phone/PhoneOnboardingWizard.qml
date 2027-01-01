// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

import "../controls"
import "../pages/onboarding"

Item {
    id: root
    objectName: "phoneOnboardingWizard"
    clip: true

    signal finished()

    required property var settingsModel
    property bool preInit: false
    property bool reducedMotion: Theme.motion.reduced
    property int assumedBlockchainSize: 0
    property int assumedChainstateSize: 0
    // Android uses app-sandboxed internal storage, so custom directory browsing
    // is omitted there while remaining available for desktop -mobile preview.
    property bool skipStorageLocation: Qt.platform.os === "android"

    readonly property alias currentItem: pages.currentItem
    readonly property alias depth: pages.depth
    readonly property alias busy: pages.busy
    readonly property int totalSteps: root.skipStorageLocation ? 6 : 7
    readonly property int currentStep: Math.max(1, Math.min(root.depth, root.totalSteps))
    readonly property real heroScale: {
        const widthFit = Math.max(0.65, (root.width - 48) / 224)
        const heightFit = Math.max(0.65, (root.height - 460) / 224)
        return Math.min(1.0, Math.min(widthFit, heightFit))
    }

    function push(item) {
        return pages.push(item, {}, StackView.Immediate)
    }

    function pop() {
        if (pages.depth > 1) {
            return pages.pop(pages.get(pages.depth - 2), StackView.Immediate)
        }
        return null
    }

    function handleBack() {
        if (pages.depth <= 1) return false
        const current = pages.currentItem
        if (current && current.objectName === "onboardingStrengthen") {
            root.pop()
            motion.toLogo()
            return true
        }
        if (current && current.objectName === "onboardingBlockchain") {
            root.pop()
            motion.backToNetwork()
            return true
        }
        if (current && current.objectName === "onboardingBlockclock") {
            root.pop()
            motion.backToBlocks()
            return true
        }
        if (current && current.objectName === "onboardingConnection") {
            const connectionPage = current as OnboardingConnection
            if (connectionPage && connectionPage.handleBack()) {
                return true
            }
            if (root.settingsModel && typeof root.settingsModel.cancelSubmission === "function") {
                root.settingsModel.cancelSubmission()
            }
        } else if (current && current.objectName === "onboardingStorageLocation") {
            if (root.settingsModel && typeof root.settingsModel.cancelSubmission === "function") {
                root.settingsModel.cancelSubmission()
            }
        }
        root.pop()
        return true
    }

    Item {
        id: topBar
        objectName: "phoneOnboardingHeader"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 52

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.space.m
            anchors.rightMargin: Theme.space.l
            spacing: Theme.space.m

            IconButton {
                id: headerBackButton
                objectName: "phoneOnboardingBackButton"
                visible: pages.depth > 1
                size: 44
                iconSize: Theme.size.icon.l
                iconSource: "qrc:/icons/caret-left.svg"
                iconColor: Theme.color.neutral9
                accessibleName: qsTr("Back")
                onClicked: root.handleBack()
            }

            Item {
                visible: pages.depth <= 1
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
            }

            RowLayout {
                id: progressTrack
                objectName: "phoneOnboardingProgress"
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Theme.space.xs

                Repeater {
                    model: root.totalSteps
                    Rectangle {
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: index < root.currentStep ? Theme.color.accent : Theme.color.surface3

                        Behavior on color {
                            enabled: Theme.motion.animated
                            ColorAnimation { duration: Theme.motion.normal }
                        }
                    }
                }
            }

            CoreText {
                objectName: "phoneOnboardingStepText"
                Layout.alignment: Qt.AlignVCenter
                text: qsTr("%1/%2").arg(root.currentStep).arg(root.totalSteps)
                textStyle: Theme.text.captionStrong
                color: Theme.color.neutral7
                wrap: false
            }
        }
    }

    PageStack {
        id: pages
        objectName: "phoneOnboardingStack"
        anchors.top: topBar.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        clip: true
        initialItem: cover
    }

    Item {
        id: heroLayer
        readonly property var currentPage: pages.currentItem
        anchors.top: topBar.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        clip: true
        visible: !!heroLayer.currentPage &&
            (heroLayer.currentPage.objectName === "onboardingCover" ||
             heroLayer.currentPage.objectName === "onboardingStrengthen" ||
             heroLayer.currentPage.objectName === "onboardingBlockchain" ||
             heroLayer.currentPage.objectName === "onboardingBlockclock")

        OnboardingMotion {
            id: motion
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8 - (heroLayer.currentPage && heroLayer.currentPage.scrollView
                ? heroLayer.currentPage.scrollView.contentItem.contentY : 0)
            scale: root.heroScale
            transformOrigin: Item.Center
            reducedMotion: root.reducedMotion
        }
    }

    Component {
        id: cover
        OnboardingCover {
            useSharedMotion: true
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            animateFooterAfterContent: !root.reducedMotion
            contentAnimationDelay: Theme.motion.delay(1800)
            onNext: {
                root.push(strengthen)
                motion.toNetwork()
            }
        }
    }

    Component {
        id: strengthen
        OnboardingStrengthen {
            useSharedMotion: true
            showBackButton: false
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            contentAnimationDelay: Theme.motion.delay(650)
            onBack: {
                root.pop()
                motion.toLogo()
            }
            onNext: {
                root.push(blockchain)
                motion.toBlocks()
            }
        }
    }

    Component {
        id: blockchain
        OnboardingBlockchain {
            useSharedMotion: true
            showBackButton: false
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            contentAnimationDelay: Theme.motion.delay(650)
            onBack: {
                root.pop()
                motion.backToNetwork()
            }
            onNext: {
                root.push(blockclock)
                motion.toClock()
            }
        }
    }

    Component {
        id: blockclock
        OnboardingBlockclock {
            useSharedMotion: true
            showBackButton: false
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            contentAnimationDelay: Theme.motion.delay(650)
            onBack: {
                root.pop()
                motion.backToBlocks()
            }
            onNext: {
                if (root.skipStorageLocation) {
                    if (root.settingsModel && typeof root.settingsModel.useDefaultDataDir === "function") {
                        root.settingsModel.useDefaultDataDir()
                    }
                    root.push(storageAmount)
                } else {
                    root.push(storageLocation)
                }
            }
        }
    }

    Component {
        id: storageLocation
        OnboardingStorageLocation {
            showBackButton: false
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            settingsModel: root.settingsModel
            assumedChainstateSize: root.assumedChainstateSize
            onBack: root.pop()
            onNext: root.push(storageAmount)
        }
    }

    Component {
        id: storageAmount
        OnboardingStorageAmount {
            showBackButton: false
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            settingsModel: root.settingsModel
            assumedBlockchainSize: root.assumedBlockchainSize
            assumedChainstateSize: root.assumedChainstateSize
            onBack: root.pop()
            onNext: root.push(connection)
        }
    }

    Component {
        id: connection
        OnboardingConnection {
            showBackButton: false
            showNavigationBar: false
            backButtonInFooter: false
            footerFullWidth: true
            contentSidePadding: Theme.space.pageCompact
            animateContent: !root.reducedMotion
            settingsModel: root.settingsModel
            onBack: root.pop()
            onNext: root.finished()
        }
    }
}
