#!/usr/bin/env python3
# Copyright (c) 2026 The Bitcoin Core developers
# Distributed under the MIT software license, see the accompanying
# file COPYING or http://www.opensource.org/licenses/mit-license.php.
"""Import Core's deterministic regtest snapshot through onboarding and the GUI.

Run with BITCOIN_CORE_APP set and --configfile pointing to the built Core
test/config.ini. The fixture matches Core's feature_assumeutxo.py snapshot.
"""

from pathlib import Path
import os
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "bitcoin" / "test" / "functional"))

from test_framework.test_framework import BitcoinTestFramework
from test_framework.util import assert_equal
from test_framework.wallet import MiniWallet

from qml_process_checks import check_gui_exit, report_gui_failure
from qml_test_harness import QmlTestHarness, assert_node_shell_visible, walk_onboarding_to_connection


def capture(gui, name):
    directory = os.getenv("QML_SNAPSHOT_SCREENSHOT_DIR")
    if directory:
        gui.save_screenshot(str(Path(directory) / f"{name}.png"))


class QmlSnapshotTest(BitcoinTestFramework):
    def set_test_params(self):
        self.num_nodes = 2
        self.extra_args = [[], ["-disablewallet"]]

    def setup_network(self):
        self.add_nodes(self.num_nodes, self.extra_args)
        self.start_nodes()

    def run_test(self):
        source, target = self.nodes
        wallet = MiniWallet(source)
        for node in self.nodes:
            node.setmocktime(node.getblockheader(node.getbestblockhash())["time"])
        assert_equal(source.getblockcount(), 199)
        for index in range(100):
            if index % 3 == 0:
                wallet.send_self_transfer(from_node=source)
            self.generate(source, nblocks=1, sync_fun=self.no_op)
            if index == 4:
                tip = source.getbestblockhash()
                source.invalidateblock(tip)
                stale = self.generateblock(source, output="raw(aaaa)", transactions=[], sync_fun=self.no_op)["hash"]
                source.invalidateblock(stale)
                source.reconsiderblock(tip)

        snapshot = source.dumptxoutset("gui-snapshot.dat", "latest")
        assert_equal(snapshot["txoutset_hash"], "106b2c56233e378a824cf0d5ff2be42ed32c72f1605c9be288d00942908a40ac")
        base_hash = source.getbestblockhash()
        # Leave the actual base header unavailable until the GUI is waiting.
        for height in range(200, 299):
            target.submitheader(source.getblockheader(source.getblockhash(height), False))
        self.stop_node(1)

        harness = QmlTestHarness(datadir=str(target.datadir_path), start_onboarded=False, no_listen_arg=False,
                                 extra_args=["-regtest", "-disablewallet", "-prune=0", "-qml_onboarded=0", "-connect=0"])
        try:
            harness.start()
            gui = harness.driver
            walk_onboarding_to_connection(gui)
            gui.invoke("onboardingSnapshotButton", "forceActiveFocus")
            gui.settle()
            gui.click("onboardingSnapshotButton")
            gui.wait_for_property("onboardingSnapshotPopup", "opened", True)
            gui.wait_for_object("snapshotFileDialog")
            gui.set_property("snapshotFileDialog", "selectedFile", Path(snapshot["path"]).as_uri())
            gui.invoke("snapshotFileDialog", "accepted")
            gui.click("snapshotPrimaryButton")
            gui.wait_for_property("settingsSnapshotLoad", "snapshotState", "waiting")
            capture(gui, "onboarding-snapshot")
            gui.click("snapshotPrimaryButton")
            gui.wait_for_property("onboardingSnapshotPopup", "visible", False)
            gui.wait_for_property("onboardingSnapshotFile", "visible", True)
            gui.wait_for_property("onboardingConnectionButton", "enabled", True)
            gui.settle()
            capture(gui, "onboarding-ready-to-start")
            gui.click("onboardingConnectionButton")
            gui = harness.wait_for_main_window_reconnect()
            assert_node_shell_visible(gui)
            gui.click("nodeSettingsButton")
            gui.wait_for_page("settingsSidebar_storage")
            gui.click("settingsSidebar_storage")
            gui.wait_for_page("storageSnapshotRow")
            gui.click("storageSnapshotRow")
            gui.wait_for_property("storageSnapshotPopup", "opened", True)
            gui.wait_for_property("settingsSnapshotLoad", "snapshotState", "waiting")
            gui.wait_for_property("settingsSnapshotLoad", "snapshotModelRef.backendReady", True, timeout_ms=30000)
            capture(gui, "snapshot-waiting-for-header")

            rpc = target.create_new_rpc_connection()
            assert_equal(rpc.getblockcount(), 199)
            assert "NETWORK" in rpc.getnetworkinfo()["localservicesnames"]
            rpc.submitheader(source.getblockheader(base_hash, False))
            gui.wait_for_property("settingsSnapshotLoad", "snapshotState", "loaded", timeout_ms=30000)
            assert_equal(gui.get_property("snapshotBlockHeight", "value"), "299")
            assert_equal(gui.get_property("snapshotBaseHash", "text"), base_hash)
            assert_equal(rpc.getblockcount(), 299)
            assert "NETWORK" not in rpc.getnetworkinfo()["localservicesnames"]
            assert "NETWORK_LIMITED" in rpc.getnetworkinfo()["localservicesnames"]
            capture(gui, "snapshot-loaded")
            gui.request_quit()
            _, stderr = harness.process.communicate(timeout=30)
            check_gui_exit(harness.process.returncode, stderr.decode("utf8", errors="replace"), socket_path=harness.socket_path)
        except Exception:
            report_gui_failure(harness.process, "snapshot onboarding and import")
            raise
        finally:
            harness.stop()

        # Restore the actual snapshot base after an application restart.
        harness = QmlTestHarness(datadir=str(target.datadir_path), no_listen_arg=False,
                                 extra_args=["-regtest", "-disablewallet", "-prune=0", "-connect=0"])
        try:
            harness.start()
            gui = harness.driver
            assert_node_shell_visible(gui)
            gui.click("nodeSettingsButton")
            gui.wait_for_page("settingsSidebar_storage")
            gui.click("settingsSidebar_storage")
            gui.wait_for_page("storageSnapshotRow")
            gui.click("storageSnapshotRow")
            gui.wait_for_property("storageSnapshotPopup", "opened", True)
            gui.wait_for_property("settingsSnapshotLoad", "snapshotState", "loaded", timeout_ms=30000)
            assert_equal(gui.get_property("snapshotBaseHash", "text"), base_hash)
            assert_equal(gui.get_property("snapshotBlockHeight", "value"), "299")
            capture(gui, "snapshot-restored")
            gui.request_quit()
            _, stderr = harness.process.communicate(timeout=30)
            check_gui_exit(harness.process.returncode, stderr.decode("utf8", errors="replace"), socket_path=harness.socket_path)
        except Exception:
            report_gui_failure(harness.process, "snapshot restart")
            raise
        finally:
            harness.stop()


if __name__ == "__main__":
    QmlSnapshotTest(__file__).main()
