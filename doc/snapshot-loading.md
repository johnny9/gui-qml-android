# Loading a UTXO snapshot

Snapshot loading is optional. During onboarding, select **Use a snapshot** on
the final setup page, choose a local snapshot file, and select **Use snapshot**.
The selected filename remains visible before starting the node. After setup,
open **Settings → Storage → Load a snapshot** to import a file or inspect the
current import.

The snapshot must match the selected network and a snapshot base supported by
the pinned Bitcoin Core version. The app does not download snapshots. It keeps
the selected path for the current application session only and leaves the source
file in place. Choosing a file does not start an import until the user selects
**Use snapshot** or **Load snapshot**.

An import waits for node initialization and the snapshot's actual base header.
While waiting, **Use standard synchronization** removes the queued selection.
During import, closing the snapshot view leaves the operation running. Closing
the application interrupts Core and drains the snapshot worker before destroying
the node. Core validates the snapshot and reports import errors; the user can
retry or select another file while ordinary synchronization continues.

Successful import does not mean synchronization or background validation is
complete. The app displays the imported base height and block hash returned by
Core, restores them from the snapshot chainstate after restart, and queries
Core's background validation state. An indeterminate indicator is used during
import because the current Core interface does not expose numeric import progress.

## Implementation

`SnapshotModel` carries the selection between the pre-initialization and runtime
QML engines through `ApplicationModels.snapshotModel`. File parsing, header
eligibility checks, chainstate queries, and `loadtxoutset` execute through
`NodeSession::run()` on `NodeSession::consoleExecutor()` via
`execution::AsyncTask` once `NodeSession` is attached, keeping long-running
snapshot imports from blocking normal node queries. Results are delivered on
the GUI thread. The model closes admission on
`QmlShutdownCoordinator::shutdownStarted` and participates in
`QmlShutdownCoordinator` after interruption so Core teardown waits for its
in-flight import to drain.

This is a port of D33r-Gee's [snapshot-loading PR #488](https://github.com/bitcoin-core/gui-qml/pull/488)
onto the current Qt 6 UX (both desktop and phone layouts). It retains the
current Core submodule instead of the draft's fork and uses the complete
`loadtxoutset` operation, including its peer-service updates.

## Regression coverage

The `SnapshotModelTests` C++ class covers pre-initialization selection, header
waiting, error recovery, actual snapshot metadata, stale asynchronous results,
duplicate import prevention, and shutdown draining. `SnapshotLoad` QML tests
cover the shared onboarding/settings flow, phone integration, and plain-text
error presentation.

`test/functional/qml_test_snapshot.py` uses Core's deterministic regtest snapshot
fixture. It selects a snapshot during onboarding, starts with its base header
missing, supplies that header, verifies a real import and peer services, and
checks snapshot details after restart. Build with test automation, IPC, daemon,
and CLI support, then run with the app path and Core test configuration:

```sh
BITCOIN_CORE_APP="$PWD/build/bin/bitcoin-core-app" \
BITCOIND="$PWD/build/bin/bitcoind" \
BITCOINCLI="$PWD/build/bin/bitcoin-cli" \
  python3 test/functional/qml_test_snapshot.py \
  --configfile="$PWD/build/bitcoin/test/config.ini"
```
