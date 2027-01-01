// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <chainparams.h>
#include <node/utxo_snapshot.h>
#include <qml/models/snapshotmodel.h>
#include <rpc/protocol.h>
#include <rpc/request.h>
#include <streams.h>
#include <test/mocks/stubnode.h>
#include <test/mocks/testsession.h>
#include <test/qt_test_registry.h>
#include <univalue.h>
#include <util/fs.h>

#include <QMutex>
#include <QSemaphore>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QThread>
#include <QtTest/QtTest>

#include <atomic>
#include <string>

namespace {
constexpr int ASYNC_TIMEOUT_MS{5'000};

class SnapshotNode : public StubNode
{
public:
    std::atomic<int> calls{0};
    std::atomic<int> header_calls{0};
    std::atomic<int> import_calls{0};
    std::atomic<int> import_height{110};
    std::atomic<bool> header_known{true};
    std::atomic<bool> fail_import{false};
    std::atomic<bool> active_snapshot{false};
    std::atomic<bool> validated{false};
    std::atomic<bool> block_states{false};
    std::atomic<bool> block_header{false};
    std::atomic<bool> block_import{false};
    std::atomic<bool> import_returned{false};
    std::atomic<bool> called_on_gui_thread{false};
    std::atomic<bool> gate_timed_out{false};
    QSemaphore states_entered;
    QSemaphore states_release;
    QSemaphore header_entered;
    QSemaphore header_release;
    QSemaphore import_entered;
    QSemaphore import_release;

    UniValue executeRpc(const std::string& method, const UniValue& params, const std::string&) override
    {
        ++calls;
        if (QThread::currentThread() == m_gui_thread) called_on_gui_thread = true;
        if (method == "getchainstates") {
            if (block_states.exchange(false)) {
                states_entered.release();
                if (!states_release.tryAcquire(1, ASYNC_TIMEOUT_MS)) gate_timed_out = true;
            }
            UniValue states{UniValue::VARR};
            if (active_snapshot) {
                UniValue state{UniValue::VOBJ};
                state.pushKV("snapshot_blockhash", Params().AssumeutxoForHeight(import_height)->blockhash.ToString());
                state.pushKV("validated", validated.load());
                states.push_back(state);
            }
            UniValue result{UniValue::VOBJ};
            result.pushKV("chainstates", states);
            return result;
        }
        if (method == "getblockheader") {
            ++header_calls;
            if (block_header.exchange(false)) {
                header_entered.release();
                if (!header_release.tryAcquire(1, ASYNC_TIMEOUT_MS)) gate_timed_out = true;
            }
            if (!header_known) throw JSONRPCError(RPC_INVALID_ADDRESS_OR_KEY, "Block not found");
            UniValue result{UniValue::VOBJ};
            result.pushKV("height", import_height.load());
            return result;
        }
        if (method == "loadtxoutset") {
            ++import_calls;
            {
                QMutexLocker lock{&m_mutex};
                m_import_path = QString::fromStdString(params[0].get_str());
            }
            if (block_import.exchange(false)) {
                import_entered.release();
                if (!import_release.tryAcquire(1, ASYNC_TIMEOUT_MS)) gate_timed_out = true;
            }
            if (fail_import) throw JSONRPCError(RPC_INTERNAL_ERROR, "Snapshot hash does not match");
            UniValue result{UniValue::VOBJ};
            result.pushKV("base_height", import_height.load());
            result.pushKV("tip_hash", Params().AssumeutxoForHeight(import_height)->blockhash.ToString());
            result.pushKV("coins_loaded", uint64_t{111});
            import_returned = true;
            return result;
        }
        throw JSONRPCError(RPC_METHOD_NOT_FOUND, "Unexpected RPC in snapshot test");
    }

    QString importPath()
    {
        QMutexLocker lock{&m_mutex};
        return m_import_path;
    }

private:
    QThread* const m_gui_thread{QThread::currentThread()};
    QMutex m_mutex;
    QString m_import_path;
};

struct SnapshotFixture {
    QTemporaryDir directory;
    SnapshotNode node;
    TestNodeSession ts{node};
    SnapshotModel model;
    bool drained{false};

    explicit SnapshotFixture(bool attach = true)
    {
        if (attach) {
            model.attachNode(ts.session);
        }
        QObject::connect(&model, &SnapshotModel::drained, &model, [this] { drained = true; });
    }

    ~SnapshotFixture()
    {
        // Executor draining is asynchronous. Keep the node and files alive
        // until it drains, including when a test assertion returns early.
        node.states_release.release();
        node.header_release.release();
        node.import_release.release();
        QSignalSpy spy{&model, &SnapshotModel::drained};
        model.beginShutdown();
        if (!drained && !spy.wait(ASYNC_TIMEOUT_MS)) qFatal("Snapshot test strand did not drain");
    }

    QUrl writeSnapshot(int height = 110)
    {
        const auto path = directory.filePath(QStringLiteral("snapshot-%1.dat").arg(height));
        AutoFile file{fsbridge::fopen(fs::u8path(path.toStdString()), "wb")};
        if (file.IsNull()) qFatal("Could not create snapshot test fixture");
        file << node::SnapshotMetadata{Params().MessageStart(), Params().AssumeutxoForHeight(height)->blockhash, 111};
        return QUrl::fromLocalFile(path);
    }
};
} // namespace

class SnapshotModelTests : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase() { SelectParams(ChainType::REGTEST); }
    void preInitSelectionDrainsCleanlyWithoutNode();
    void waitsForInitializationAndExplicitRequest();
    void selectionAloneDoesNotImportAfterInitialization();
    void requestDuringInitialProbe_data();
    void requestDuringInitialProbe();
    void cancellationDuringInitialProbeRestoresActiveSnapshot();
    void retriesWhenBaseHeaderArrives();
    void importsActualMetadataAndRejectsDuplicateRequests();
    void structuredErrorAllowsRetry();
    void changedSelectionDiscardsPendingProbe();
    void shutdownWaitsForImportAndSuppressesCompletion();
    void restoresActiveSnapshot_data();
    void restoresActiveSnapshot();
};

void SnapshotModelTests::preInitSelectionDrainsCleanlyWithoutNode()
{
    SnapshotFixture fixture{/*attach=*/false};
    QVERIFY(fixture.directory.isValid());
    const auto file = fixture.writeSnapshot();
    fixture.model.selectFile(file);
    QCOMPARE(fixture.model.fileName(), QStringLiteral("snapshot-110.dat"));
    QCOMPARE(fixture.model.state(), QStringLiteral("idle"));
    fixture.model.loadSnapshot();
    QCOMPARE(fixture.model.state(), QStringLiteral("waiting"));
    fixture.model.backendInitialized();
    QVERIFY(!fixture.model.backendReady());
    QCOMPARE(fixture.node.calls.load(), 0);

    QSignalSpy drained{&fixture.model, &SnapshotModel::drained};
    fixture.model.beginShutdown();
    QTRY_COMPARE(drained.size(), 1);
    QCOMPARE(fixture.node.calls.load(), 0);
}

void SnapshotModelTests::waitsForInitializationAndExplicitRequest()
{
    SnapshotFixture fixture;
    QVERIFY(fixture.directory.isValid());
    const auto file = fixture.writeSnapshot();
    fixture.model.selectFile(file);
    QCOMPARE(fixture.model.fileName(), QStringLiteral("snapshot-110.dat"));
    QCOMPARE(fixture.model.state(), QStringLiteral("idle"));
    QVERIFY(!fixture.model.backendReady());
    QTest::qWait(20);
    QCOMPARE(fixture.node.calls.load(), 0);

    fixture.model.loadSnapshot();
    QCOMPARE(fixture.model.state(), QStringLiteral("waiting"));
    QTest::qWait(20);
    QCOMPARE(fixture.node.calls.load(), 0);

    fixture.model.backendInitialized();
    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.node.import_calls.load(), 1);
    QCOMPARE(fixture.node.importPath(), file.toLocalFile());
    QVERIFY(!fixture.node.called_on_gui_thread);
}

void SnapshotModelTests::selectionAloneDoesNotImportAfterInitialization()
{
    SnapshotFixture fixture;
    QSignalSpy changes{&fixture.model, &SnapshotModel::changed};
    fixture.model.backendInitialized();
    QTRY_VERIFY(changes.size() >= 2);
    QCOMPARE(fixture.node.calls.load(), 1);
    fixture.model.selectFile(fixture.writeSnapshot());
    QTest::qWait(20);
    QCOMPARE(fixture.node.calls.load(), 1);
    QCOMPARE(fixture.node.import_calls.load(), 0);
    QCOMPARE(fixture.model.state(), QStringLiteral("idle"));
}

void SnapshotModelTests::retriesWhenBaseHeaderArrives()
{
    SnapshotFixture fixture;
    fixture.node.header_known = false;
    fixture.model.selectFile(fixture.writeSnapshot());
    fixture.model.loadSnapshot();
    QSignalSpy changes{&fixture.model, &SnapshotModel::changed};
    fixture.model.backendInitialized();
    QTRY_VERIFY(changes.size() >= 2);
    QCOMPARE(fixture.node.header_calls.load(), 1);
    QCOMPARE(fixture.model.state(), QStringLiteral("waiting"));
    QVERIFY(fixture.model.error().isEmpty());
    QCOMPARE(fixture.node.import_calls.load(), 0);

    // Let the production timer discover the header without another user action.
    fixture.node.header_known = true;
    QTRY_COMPARE_WITH_TIMEOUT(fixture.model.state(), QStringLiteral("loaded"), 7'000);
    QVERIFY(fixture.node.header_calls.load() >= 2);
    QCOMPARE(fixture.node.import_calls.load(), 1);
}

void SnapshotModelTests::requestDuringInitialProbe_data()
{
    QTest::addColumn<bool>("select_after_probe_started");
    QTest::newRow("existing selection") << false;
    QTest::newRow("new selection") << true;
}

void SnapshotModelTests::requestDuringInitialProbe()
{
    QFETCH(bool, select_after_probe_started);
    SnapshotFixture fixture;
    fixture.node.block_states = true;
    const auto file = fixture.writeSnapshot();
    if (!select_after_probe_started) fixture.model.selectFile(file);
    fixture.model.backendInitialized();
    QTRY_VERIFY(fixture.node.states_entered.available() == 1);

    if (select_after_probe_started) fixture.model.selectFile(file);
    fixture.model.loadSnapshot();
    QCOMPARE(fixture.model.state(), QStringLiteral("waiting"));
    QCOMPARE(fixture.node.header_calls.load(), 0);
    QCOMPARE(fixture.node.import_calls.load(), 0);
    fixture.node.states_release.release();

    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.node.header_calls.load(), 1);
    QCOMPARE(fixture.node.import_calls.load(), 1);
    QCOMPARE(fixture.node.importPath(), file.toLocalFile());
    QVERIFY(!fixture.node.gate_timed_out);
}

void SnapshotModelTests::cancellationDuringInitialProbeRestoresActiveSnapshot()
{
    SnapshotFixture fixture;
    fixture.node.block_states = true;
    fixture.node.active_snapshot = true;
    fixture.model.selectFile(fixture.writeSnapshot(200));
    fixture.model.loadSnapshot();
    fixture.model.backendInitialized();
    QTRY_VERIFY(fixture.node.states_entered.available() == 1);

    fixture.model.clearSelection();
    QCOMPARE(fixture.model.state(), QStringLiteral("idle"));
    fixture.node.states_release.release();

    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.model.blockHeight(), 110);
    QCOMPARE(fixture.model.baseHash(), QString::fromStdString(Params().AssumeutxoForHeight(110)->blockhash.ToString()));
    QVERIFY(fixture.model.fileName().isEmpty());
    QVERIFY(fixture.model.backgroundValidation());
    QCOMPARE(fixture.node.import_calls.load(), 0);
    QVERIFY(!fixture.node.gate_timed_out);
}

void SnapshotModelTests::importsActualMetadataAndRejectsDuplicateRequests()
{
    SnapshotFixture fixture;
    fixture.node.block_import = true;
    std::atomic<bool> changed_on_wrong_thread{false};
    QObject observer;
    QObject::connect(&fixture.model, &SnapshotModel::changed, &observer, [&] {
        if (QThread::currentThread() != fixture.model.thread()) changed_on_wrong_thread = true;
    }, Qt::DirectConnection);
    const auto file = fixture.writeSnapshot();
    fixture.model.selectFile(file);
    fixture.model.loadSnapshot();
    fixture.model.backendInitialized();
    QTRY_VERIFY(fixture.node.import_entered.available() == 1);
    QCOMPARE(fixture.model.state(), QStringLiteral("loading"));

    fixture.model.loadSnapshot();
    fixture.model.selectFile(fixture.writeSnapshot(200));
    fixture.model.clearSelection();
    QCOMPARE(fixture.model.fileName(), QStringLiteral("snapshot-110.dat"));
    QCOMPARE(fixture.node.import_calls.load(), 1);
    fixture.node.import_release.release();

    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.model.blockHeight(), 110);
    QCOMPARE(fixture.model.baseHash(), QString::fromStdString(Params().AssumeutxoForHeight(110)->blockhash.ToString()));
    QCOMPARE(fixture.model.coins(), QStringLiteral("111"));
    QVERIFY(fixture.model.backgroundValidation());
    QVERIFY(!fixture.node.called_on_gui_thread);
    QVERIFY(!changed_on_wrong_thread);
    QVERIFY(!fixture.node.gate_timed_out);
    fixture.model.loadSnapshot();
    QCOMPARE(fixture.node.import_calls.load(), 1);
}

void SnapshotModelTests::structuredErrorAllowsRetry()
{
    SnapshotFixture fixture;
    fixture.node.fail_import = true;
    fixture.model.selectFile(fixture.writeSnapshot());
    fixture.model.loadSnapshot();
    fixture.model.backendInitialized();
    QTRY_COMPARE(fixture.model.state(), QStringLiteral("error"));
    QCOMPARE(fixture.model.error(), QStringLiteral("Snapshot hash does not match"));
    QCOMPARE(fixture.node.import_calls.load(), 1);

    fixture.node.fail_import = false;
    fixture.model.loadSnapshot();
    QVERIFY(fixture.model.error().isEmpty());
    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.node.import_calls.load(), 2);
}

void SnapshotModelTests::changedSelectionDiscardsPendingProbe()
{
    SnapshotFixture fixture;
    fixture.node.block_header = true;
    fixture.model.selectFile(fixture.writeSnapshot());
    fixture.model.loadSnapshot();
    fixture.model.backendInitialized();
    QTRY_VERIFY(fixture.node.header_entered.available() == 1);

    const auto replacement = fixture.writeSnapshot(200);
    fixture.node.import_height = 200;
    fixture.model.selectFile(replacement);
    fixture.model.loadSnapshot();
    fixture.node.header_release.release();
    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.node.header_calls.load(), 2);
    QCOMPARE(fixture.node.import_calls.load(), 1);
    QCOMPARE(fixture.node.importPath(), replacement.toLocalFile());
    QCOMPARE(fixture.model.blockHeight(), 200);
    QVERIFY(!fixture.node.gate_timed_out);
}

void SnapshotModelTests::shutdownWaitsForImportAndSuppressesCompletion()
{
    SnapshotFixture fixture;
    fixture.node.block_import = true;
    fixture.model.selectFile(fixture.writeSnapshot());
    fixture.model.loadSnapshot();
    fixture.model.backendInitialized();
    QTRY_VERIFY(fixture.node.import_entered.available() == 1);
    QSignalSpy drained{&fixture.model, &SnapshotModel::drained};
    QSignalSpy changes{&fixture.model, &SnapshotModel::changed};
    std::atomic<bool> drained_before_import_returned{false};
    std::atomic<bool> drained_on_wrong_thread{false};
    QObject observer;
    QObject::connect(&fixture.model, &SnapshotModel::drained, &observer, [&] {
        drained_before_import_returned = !fixture.node.import_returned;
        drained_on_wrong_thread = QThread::currentThread() != fixture.model.thread();
    }, Qt::DirectConnection);
    fixture.model.beginShutdown();
    fixture.model.beginShutdown();
    fixture.model.backendInitialized();
    fixture.model.loadSnapshot();
    QVERIFY(!fixture.model.backendReady());
    QCoreApplication::processEvents();
    QCOMPARE(drained.size(), 0);
    QCOMPARE(fixture.node.import_calls.load(), 1);
    const auto changes_at_shutdown = changes.size();

    fixture.node.import_release.release();
    QTRY_COMPARE(drained.size(), 1);
    QCOMPARE(changes.size(), changes_at_shutdown);
    QCOMPARE(fixture.model.state(), QStringLiteral("loading"));
    QCOMPARE(fixture.node.import_calls.load(), 1);
    QVERIFY(!drained_before_import_returned);
    QVERIFY(!drained_on_wrong_thread);
    QVERIFY(!fixture.node.gate_timed_out);
}

void SnapshotModelTests::restoresActiveSnapshot_data()
{
    QTest::addColumn<bool>("validated");
    QTest::addColumn<bool>("queued_selection");
    QTest::newRow("background validation") << false << false;
    QTest::newRow("validated snapshot") << true << false;
    QTest::newRow("existing snapshot overrides selection") << false << true;
}

void SnapshotModelTests::restoresActiveSnapshot()
{
    QFETCH(bool, validated);
    QFETCH(bool, queued_selection);
    SnapshotFixture fixture;
    fixture.node.active_snapshot = true;
    fixture.node.validated = validated;
    if (queued_selection) {
        fixture.model.selectFile(fixture.writeSnapshot(200));
        fixture.model.loadSnapshot();
    }
    fixture.model.backendInitialized();
    QTRY_COMPARE(fixture.model.state(), QStringLiteral("loaded"));
    QCOMPARE(fixture.model.blockHeight(), 110);
    QCOMPARE(fixture.model.baseHash(), QString::fromStdString(Params().AssumeutxoForHeight(110)->blockhash.ToString()));
    QCOMPARE(fixture.model.backgroundValidation(), !validated);
    QCOMPARE(fixture.node.import_calls.load(), 0);
    QVERIFY(fixture.model.fileName().isEmpty());
    QVERIFY(!fixture.node.called_on_gui_thread);
}

#ifdef BITCOINQML_NO_TEST_MAIN
BITCOINQML_REGISTER_QT_TEST(SnapshotModelTests)
#else
QTEST_MAIN(SnapshotModelTests)
#endif
#include "test_snapshotmodel.moc"
