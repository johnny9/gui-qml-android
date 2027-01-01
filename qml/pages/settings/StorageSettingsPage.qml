// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

import QtQuick 2.15
import org.bitcoincore.qt 1.0
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

import "../../controls"
import "../../components"

SettingsPage {
    id: root
    objectName: "storageSettingsPage"
    title: qsTr("Storage")
    showBackButton: false

    required property var settingsModel
    property var snapshotModelRef: ApplicationModels.snapshotModel
    property var nodeModelRef: ApplicationModels.nodeModel
    property bool onboarding: false
    readonly property bool blocksAlreadyPruned: !root.onboarding && !!root.nodeModelRef && root.nodeModelRef.blocksAlreadyPruned
    readonly property int pruneHeight: (!root.onboarding && root.nodeModelRef) ? root.nodeModelRef.pruneHeight : 0
    property CoreSettingsModel coreSettingsModel: settingsModel.coreSettings
    readonly property CoreSettingEntryModel pruneSetting: coreSettingsModel.entry("prune")
    readonly property CoreSettingEntryModel blockFilterIndexSetting: coreSettingsModel.entry("blockfilterindex")
    property string pruneTargetError: ""

    signal pruneTargetCommitted(int target)

    Component.onCompleted: {
        if (!root.onboarding && root.nodeModelRef && root.nodeModelRef.refreshPruneStatus) {
            root.nodeModelRef.refreshPruneStatus()
        }
    }

    function resetPruneTarget() {
        pruneTargetRow.reset()
        pruneTargetError = ""
    }

    FormSection {
        Layout.fillWidth: true
        title: qsTr("Block storage")
        surfaceLevel: root.onboarding ? 1 : 0

        SwitchRow {
            Layout.fillWidth: true
            objectName: "pruneModeRow"
            title: qsTr("Store recent blocks only")
            dividerColor: Theme.color.surfaceDivider
            supportingText: root.onboarding && root.settingsModel.keepingCurrentStorage
                && root.settingsModel.currentPruneTargetMiB === 1
                //: Explains the automatic-pruning switch when onboarding an existing manually pruned node. Turning it off after enabling it selects full storage.
                ? qsTr("Manual pruning is currently selected. Turning this switch on enables automatic pruning; turning it off afterwards selects full storage.")
                : root.pruneSetting.infoText
            enabled: root.pruneSetting.canEdit
            switchObjectName: "pruneSwitch"
            checked: root.pruneSetting.enabled
            onToggled: {
                if (!checked && !root.onboarding && root.pruneSetting.enabled) {
                    unpruneConfirmationPopup.open()
                } else {
                    root.pruneSetting.enabled = checked
                }
            }
        }

        TextFieldRow {
            id: pruneTargetRow
            Layout.fillWidth: true
            title: qsTr("Block storage limit (GB)")
            enabled: root.pruneSetting.enabled && root.pruneSetting.canEdit
            fieldObjectName: "pruneTargetInput"
            fieldWidth: 80
            tracksValue: true
            value: String(root.pruneSetting.value)
            validator: IntegerInputValidator {
                id: pruneTargetValidator
                bottom: 1
                onInputRejected: pruneTargetRow.editingFinished()
            }
            errorText: root.pruneTargetError
            supportingText: root.pruneTargetError.length === 0 ? root.pruneSetting.infoText : ""
            dividerColor: Theme.color.surfaceDivider
            showDivider: true
            onTextEdited: root.pruneTargetError = ""
            onEditingFinished: {
                root.pruneTargetError = root.settingsModel.commitPruneSizeGB(
                    pruneTargetRow.text, pruneTargetValidator.locale)
                if (root.pruneTargetError.length === 0) {
                    pruneTargetRow.reset()
                    root.pruneTargetCommitted(root.pruneSetting.value)
                }
            }
        }

        SwitchRow {
            id: blockFilterIndexRow
            Layout.fillWidth: true
            objectName: "blockFilterIndexRow"
            title: qsTr("Compact block filters")
            description: qsTr("Store compact block filters (~13 GB on mainnet) so pruned wallets can recover past transactions.")
            supportingText: root.blockFilterIndexSetting.infoText.length > 0
                ? root.blockFilterIndexSetting.infoText
                : !root.blockFilterIndexSetting.enabled && root.pruneSetting.enabled
                    ? (root.onboarding
                        ? qsTr("Turning this off saves space, but pruned wallets will not be able to recover older transaction history.")
                        : root.blocksAlreadyPruned
                            ? qsTr("Blocks before height %1 are already pruned. Turning this on requires reindexing.").arg(root.pruneHeight)
                            : qsTr("If blocks have already been pruned, turning this back on may require reindexing after restart."))
                    : ""
            enabled: root.blockFilterIndexSetting.canEdit
            switchObjectName: "blockFilterIndexSwitch"
            checked: root.blockFilterIndexSetting.enabled
            showDivider: false
            onToggled: {
                if (checked && !root.onboarding && root.pruneSetting.enabled && !root.blockFilterIndexSetting.enabled) {
                    checked = Qt.binding(function() { return root.blockFilterIndexSetting.enabled })
                    if (root.nodeModelRef && root.nodeModelRef.refreshPruneStatus) {
                        root.nodeModelRef.refreshPruneStatus()
                    }
                    enableBlockFilterConfirmationPopup.open()
                } else {
                    root.blockFilterIndexSetting.enabled = checked
                }
            }
        }
    }

    FormSection {
        Layout.fillWidth: true
        title: qsTr("Data directory")
        surfaceLevel: root.onboarding ? 1 : 0
        description: qsTr("Selected before startup. The data directory cannot be changed while the node is running.")

        FormRow {
            Layout.fillWidth: true
            title: qsTr("Location")
            showDivider: false
            bodyItem: CoreText {
                objectName: "dataDirectoryValue"
                Layout.fillWidth: true
                text: root.settingsModel.dataDir
                color: Theme.color.neutral7
                textStyle: Theme.text.monoCaption
                horizontalAlignment: Text.AlignLeft
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }
        }
    }

    FormSection {
        Layout.fillWidth: true
        visible: !root.onboarding && !!root.snapshotModelRef
        //: Storage settings section for AssumeUTXO snapshots.
        title: qsTr("Snapshots")
        surfaceLevel: root.onboarding ? 1 : 0

        ListRow {
            objectName: "storageSnapshotRow"
            Layout.fillWidth: true
            //: Open the snapshot import flow from storage settings.
            title: qsTr("Load a snapshot")
            //: Explain the optional snapshot import action.
            description: qsTr("Start from a recent set of unspent outputs while earlier blocks are verified in the background.")
            //: Current snapshot import status in the storage settings list.
            supportingText: !root.snapshotModelRef ? ""
                : root.snapshotModelRef.state === "loading" ? qsTr("Loading snapshot")
                : root.snapshotModelRef.state === "waiting" ? qsTr("Waiting for block headers")
                : root.snapshotModelRef.state === "loaded" ? qsTr("Snapshot loaded")
                : root.snapshotModelRef.state === "error" ? qsTr("Could not load snapshot") : ""
            showDivider: false
            showsDisclosureIndicator: true
            onClicked: snapshotPopup.open()
        }
    }

    FormSection {
        Layout.fillWidth: true
        visible: !root.onboarding
        title: qsTr("Maintenance")
        surfaceLevel: 0

        ListRow {
            objectName: "reindexBlockchainRow"
            Layout.fillWidth: true
            title: qsTr("Reindex blockchain")
            description: qsTr("Rebuild the block database and indexes on next start. Pruned nodes will re-download the blockchain.")
            supportingText: !root.onboarding && root.settingsModel.pendingReindex
                ? qsTr("Scheduled for next restart.")
                : ""
            showDivider: false
            showsDisclosureIndicator: true
            onClicked: reindexConfirmationPopup.open()
        }
    }

    OnboardingSettingsPopup {
        id: snapshotPopup
        objectName: "storageSnapshotPopup"
        closeButtonObjectName: "storageSnapshotCloseButton"
        initialPage: SettingsSnapshotLoad {
            snapshotModelRef: root.snapshotModelRef
            onBack: snapshotPopup.close()
        }
    }

    ToastBanner {
        objectName: "storageRestartNotice"
        shown: !root.onboarding && root.settingsModel.storageSettingsDirty
        Layout.fillWidth: true
        Layout.maximumWidth: root.contentLayout.width
        text: !root.onboarding && root.settingsModel.pendingReindex
            ? qsTr("Restart the application to reindex and apply these changes.")
            : qsTr("Restart the application for these changes to take effect.")
    }

    AlertPopup {
        id: enableBlockFilterConfirmationPopup
        objectName: "enableBlockFilterConfirmationPopup"
        parent: Overlay.overlay
        confirmOnReturn: false
        title: root.blocksAlreadyPruned
            ? qsTr("Reindex required for compact block filters")
            : qsTr("Enable compact block filters?")
        message: root.blocksAlreadyPruned
            ? qsTr("Blocks before height %1 have already been pruned. Enabling compact block filters requires reindexing and downloading the blockchain again. Your wallets are preserved.").arg(root.pruneHeight)
            : qsTr("If older blocks have already been pruned, building compact block filters requires reindexing and downloading the blockchain again after restarting.")

        AlertAction {
            id: enableBlockFilterCancelAction
            text: qsTr("Cancel")
            role: AlertAction.Cancel
            buttonObjectName: "enableBlockFilterCancel"
        }

        AlertAction {
            id: enableBlockFilterConfirmAction
            text: qsTr("Enable")
            role: AlertAction.Normal
            buttonObjectName: "enableBlockFilterConfirm"
            onTriggered: root.blockFilterIndexSetting.enabled = true
        }

        AlertAction {
            id: enableBlockFilterReindexConfirmAction
            text: root.blocksAlreadyPruned
                ? qsTr("Enable & reindex on next start")
                : qsTr("Enable & reindex")
            role: root.blocksAlreadyPruned ? AlertAction.Normal : AlertAction.Destructive
            buttonObjectName: "enableBlockFilterReindexConfirm"
            onTriggered: root.settingsModel.enableBlockFilterIndexAndReindex(false)
        }

        AlertAction {
            id: enableBlockFilterReindexShutdownAction
            text: qsTr("Enable, reindex & shut down")
            role: AlertAction.Destructive
            buttonObjectName: "enableBlockFilterReindexShutdown"
            onTriggered: root.settingsModel.enableBlockFilterIndexAndReindex(true)
        }

        actionList: root.blocksAlreadyPruned
            ? [enableBlockFilterCancelAction, enableBlockFilterReindexConfirmAction, enableBlockFilterReindexShutdownAction]
            : [enableBlockFilterCancelAction, enableBlockFilterConfirmAction, enableBlockFilterReindexConfirmAction]
    }

    AlertPopup {
        id: reindexConfirmationPopup
        objectName: "reindexConfirmationPopup"
        parent: Overlay.overlay
        confirmOnReturn: false
        title: qsTr("Reindex on next start?")
        message: qsTr("The block database and active indexes will be rebuilt when you restart the application. If pruning is enabled, the blockchain will be downloaded again. Your wallets are preserved.")

        AlertAction {
            text: qsTr("Cancel")
            role: AlertAction.Cancel
            buttonObjectName: "reindexConfirmationCancel"
        }

        AlertAction {
            text: qsTr("Reindex on next start")
            role: AlertAction.Normal
            buttonObjectName: "reindexConfirmationConfirm"
            onTriggered: root.settingsModel.scheduleReindexOnRestart(false)
        }

        AlertAction {
            text: qsTr("Reindex & shut down")
            role: AlertAction.Destructive
            buttonObjectName: "reindexConfirmationShutdown"
            onTriggered: root.settingsModel.scheduleReindexOnRestart(true)
        }
    }

    AlertPopup {
        id: unpruneConfirmationPopup
        objectName: "unpruneConfirmationPopup"
        parent: Overlay.overlay
        title: qsTr("Disable pruning?")
        message: qsTr("Turning off pruning requires downloading and rebuilding the entire block database after restarting.")

        AlertAction {
            text: qsTr("Cancel")
            role: AlertAction.Cancel
            buttonObjectName: "unpruneConfirmationCancel"
        }

        AlertAction {
            text: qsTr("Disable pruning")
            role: AlertAction.Destructive
            buttonObjectName: "unpruneConfirmationConfirm"
            onTriggered: root.pruneSetting.enabled = false
        }
    }
}
