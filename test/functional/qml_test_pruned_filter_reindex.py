#!/usr/bin/env python3
# Copyright (c) 2026 The Bitcoin Core developers
# Distributed under the MIT software license, see the accompanying
# file COPYING or http://www.opensource.org/licenses/mit-license.php.
"""End-to-end tests for pruned compact-filter recovery and reindexing UI.

Exercises the real bitcoin-core-app binary in -mobile mode against an archival
bitcoind on regtest across three scenarios:
1. Startup with blockfilterindex=1 after blocks are pruned -> NodeFatalErrorPopup
   stays alive past backend shutdown polling, exposes debug log and recovery
   actions, and clicking "Reindex on next start" relaunches into an automatic
   reindex that syncs the basic block filter index.
2. Same startup failure -> clicking "Disable filters & shut down" persists
   blockfilterindex="0" and lets the next launch boot cleanly without reindex.
3. Running pruned node with blockfilterindex off -> Settings -> Storage shows
   live prune height, toggling Compact block filters opens the reindex-required
   dialog without a bare Enable button, and "Enable, reindex & shut down"
   persists blockfilterindex="1" and triggers an automatic reindex on relaunch.
"""

import json
import os
import sys
import time
import traceback

from qml_driver import QmlDriverError
from qml_wallet_test_lib import WalletFlowHarness, rpc_call, wait_for_rpc


MINER = "prune_reindex_miner"
MOBILE_ARGS = ["-mobile", "-dbcache=64"]
PRUNE_SETTINGS = {"prune": 1, "blockfilterindex": "0"}


def wait_until(predicate, description, timeout=30):
    deadline = time.monotonic() + timeout
    last_error = None
    while time.monotonic() < deadline:
        try:
            if predicate():
                return
        except (RuntimeError, ConnectionError, OSError, QmlDriverError) as error:
            last_error = error
        time.sleep(0.05)
    raise AssertionError(f"Timed out waiting for {description}; last error: {last_error}")


def sync_app(harness):
    target = rpc_call(harness.source_rpc_port, "getbestblockhash")
    wait_until(lambda: rpc_call(harness.gui_rpc_port, "getbestblockhash") == target,
               "GUI node chain synchronization", timeout=60)


def connect_archive(harness):
    rpc_call(harness.gui_rpc_port, "setnetworkactive", [True])
    rpc_call(harness.gui_rpc_port, "addnode", [f"127.0.0.1:{harness.source_p2p_port}", "onetry"])
    wait_until(lambda: any(int(peer["services"], 16) & 1
                           for peer in rpc_call(harness.gui_rpc_port, "getpeerinfo")),
               "archival peer connection")


def wait_for_filter_index(harness):
    height = rpc_call(harness.gui_rpc_port, "getblockcount")

    def ready():
        info = rpc_call(harness.gui_rpc_port, "getindexinfo").get("basic block filter index", {})
        return info.get("synced") is True and info.get("best_block_height", -1) >= height

    wait_until(ready, "basic block filter index synchronization", timeout=60)


def wait_for_process_exit(harness, expected_codes=(0, 1), timeout=30):
    proc = harness.gui_process
    assert proc is not None
    try:
        rc = proc.wait(timeout=timeout)
    except Exception:
        output = harness.process_output(proc)
        raise AssertionError(f"GUI did not exit within {timeout}s; output:\n{output}") from None
    output = harness.process_output(proc)
    assert rc in expected_codes, f"Unexpected GUI exit code {rc}; expected {expected_codes}; output:\n{output}"
    harness.gui_process = None
    if harness.driver:
        harness.driver.close()
        harness.driver = None
    return rc


def read_settings_json(harness):
    with open(harness.gui_settings_path, "r", encoding="utf8") as settings_file:
        return json.load(settings_file)


def start_archival_source_and_mine(harness):
    harness.start_source_node(extra_args=["-listen=1", f"-bind=127.0.0.1:{harness.source_p2p_port}"])
    rpc_call(harness.source_rpc_port, "createwallet", {"wallet_name": MINER})
    addr = rpc_call(harness.source_rpc_port, "getnewaddress", wallet=MINER)
    # 1000 blocks rolls over fastprune block files cleanly past the 288-block keep window.
    rpc_call(harness.source_rpc_port, "generatetoaddress", [1000, addr])
    return addr


def sync_and_prune_gui_without_filters(harness, fastprune_args):
    os.makedirs(os.path.dirname(harness.gui_settings_path), exist_ok=True)
    harness.update_gui_settings(PRUNE_SETTINGS)
    harness.start_gui(extra_args=MOBILE_ARGS + fastprune_args)
    wait_for_rpc(harness.gui_rpc_port)
    connect_archive(harness)
    sync_app(harness)
    tip = rpc_call(harness.gui_rpc_port, "getblockcount")
    prune_height = rpc_call(harness.gui_rpc_port, "pruneblockchain", [tip])
    assert prune_height > 0, f"Expected blocks to be pruned, got prune_height={prune_height}"
    info = rpc_call(harness.gui_rpc_port, "getblockchaininfo")
    assert info["pruned"] is True and info["pruneheight"] > 0, info
    print(f"  Prepared pruned node at tip={tip}, pruneheight={info['pruneheight']}")
    harness.stop_gui()
    return tip, info["pruneheight"]


def assert_fatal_popup_stays_alive(harness):
    gui = harness.driver
    gui.wait_for_property("nodeFatalErrorPopup", "opened", True, timeout_ms=20000)
    # Wait past QmlInitExecutor's 200ms backendShutdownRequested poll interval to
    # confirm the popup stays interactive instead of shutting down automatically.
    time.sleep(1.0)
    assert harness.gui_process.poll() is None, (
        f"GUI exited prematurely while fatal recovery popup should remain open: "
        f"{harness.process_output(harness.gui_process)}"
    )
    assert gui.get_property("nodeFatalErrorPopup", "opened") is True
    assert not gui.get_property("nodeRuntimeDialog", "opened"), "Runtime dialog hijacked fatal error"
    err_text = gui.get_property("nodeFatalErrorText", "text")
    assert "goes beyond pruned data" in err_text, err_text
    for button in (
        "nodeFatalDisableBlockFilterButton",
        "nodeFatalReindexButton",
        "nodeFatalViewDebugLogButton",
        "nodeFatalCopyDebugLogButton",
        "nodeFatalShutdownButton",
    ):
        assert gui.get_property(button, "visible") is True, button
    return gui


def case_fatal_popup_reindex():
    print("Scenario 1: Pruned startup fatal error -> View debug log -> Reindex on next start")
    harness = WalletFlowHarness("pruned_filter_reindex_s1")
    try:
        fastprune_args = ["-fastprune"]
        start_archival_source_and_mine(harness)
        sync_and_prune_gui_without_filters(harness, fastprune_args)

        harness.update_gui_settings({"blockfilterindex": "1"})
        harness.start_gui(extra_args=MOBILE_ARGS + fastprune_args)
        gui = assert_fatal_popup_stays_alive(harness)

        gui.click("nodeFatalViewDebugLogButton")
        gui.wait_for_property("nodeFatalDebugLogPopup", "opened", True, timeout_ms=5000)
        log_text = gui.get_property("nodeFatalDebugLogText", "text")
        assert "goes beyond pruned data" in log_text, log_text
        gui.click("nodeFatalDebugLogCloseButton")
        gui.wait_for_property("nodeFatalDebugLogPopup", "opened", False, timeout_ms=5000)

        gui.click("nodeFatalReindexButton")
        wait_for_process_exit(harness, expected_codes=(0, 1), timeout=30)

        # Relaunch WITHOUT -reindex CLI arg; the one-shot flag must trigger reindex automatically.
        harness.start_gui(extra_args=MOBILE_ARGS + fastprune_args)
        wait_for_rpc(harness.gui_rpc_port)
        connect_archive(harness)
        sync_app(harness)
        wait_for_filter_index(harness)
        assert not harness.driver.get_property("nodeFatalErrorPopup", "opened")
        print("  PASSED: automatic reindex synced basic block filter index")
    finally:
        harness.stop()


def case_disable_then_settings_reindex():
    print("Scenario 2 & 3: Disable filters -> Clean boot -> Settings reindex dialog -> Relaunch")
    harness = WalletFlowHarness("pruned_filter_reindex_s23")
    try:
        fastprune_args = ["-fastprune"]
        start_archival_source_and_mine(harness)
        tip, prune_height = sync_and_prune_gui_without_filters(harness, fastprune_args)

        # Scenario 2: fatal popup -> Disable filters & shut down -> clean boot without reindex.
        harness.update_gui_settings({"blockfilterindex": "1"})
        harness.start_gui(extra_args=MOBILE_ARGS + fastprune_args)
        gui = assert_fatal_popup_stays_alive(harness)
        gui.click("nodeFatalDisableBlockFilterButton")
        wait_for_process_exit(harness, expected_codes=(0, 1), timeout=30)

        saved = read_settings_json(harness)
        assert saved.get("blockfilterindex") == "0", saved

        harness.start_gui(extra_args=MOBILE_ARGS + fastprune_args)
        wait_for_rpc(harness.gui_rpc_port)
        gui = harness.driver
        assert not gui.get_property("nodeFatalErrorPopup", "opened")
        info = rpc_call(harness.gui_rpc_port, "getblockchaininfo")
        assert info["blocks"] >= tip and info["pruneheight"] >= prune_height, info
        print("  PASSED Scenario 2: disable filters restored clean boot on pruned chain")

        # Scenario 3: navigate mobile Settings -> Storage -> toggle compact block filters ON.
        gui.click("phoneTabSettings")
        gui.wait_for_property("settingsSidebar_storage", "visible", True, timeout_ms=10000)
        gui.click("settingsSidebar_storage")
        gui.wait_for_property("storageSettingsPage", "visible", True, timeout_ms=10000)

        wait_until(
            lambda: "already pruned" in gui.get_property("blockFilterIndexRow", "supportingText"),
            "live prune height detection in Storage settings",
            timeout=15,
        )
        supporting = gui.get_property("blockFilterIndexRow", "supportingText")
        assert str(info["pruneheight"]) in supporting, (info["pruneheight"], supporting)

        gui.click("blockFilterIndexSwitch")
        gui.wait_for_property("enableBlockFilterConfirmationPopup", "opened", True, timeout_ms=10000)
        assert gui.get_property("enableBlockFilterConfirmationPopup", "title") == (
            "Reindex required for compact block filters"
        )
        assert not gui.object_exists("enableBlockFilterConfirm")
        assert gui.get_property("enableBlockFilterReindexConfirm", "visible") is True
        assert gui.get_property("enableBlockFilterReindexShutdown", "visible") is True

        gui.click("enableBlockFilterReindexShutdown")
        wait_for_process_exit(harness, expected_codes=(0, 1), timeout=30)

        saved = read_settings_json(harness)
        assert saved.get("blockfilterindex") == "1", saved

        # Relaunch WITHOUT -reindex CLI arg; must reindex and sync basic block filter index.
        harness.start_gui(extra_args=MOBILE_ARGS + fastprune_args)
        wait_for_rpc(harness.gui_rpc_port)
        connect_archive(harness)
        sync_app(harness)
        wait_for_filter_index(harness)
        assert not harness.driver.get_property("nodeFatalErrorPopup", "opened")
        print("  PASSED Scenario 3: Settings reindex dialog triggered automatic reindex and filter sync")
    finally:
        harness.stop()


def main():
    try:
        case_fatal_popup_reindex()
        case_disable_then_settings_reindex()
        print("ALL pruned filter reindex integration scenarios passed.")
    except Exception:
        traceback.print_exc()
        sys.exit(1)


if __name__ == "__main__":
    main()
