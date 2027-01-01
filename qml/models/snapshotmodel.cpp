// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/models/snapshotmodel.h>

#include <chainparams.h>
#include <interfaces/node.h>
#include <node/utxo_snapshot.h>
#include <qml/guithread.h>
#include <qml/nodesession.h>
#include <rpc/protocol.h>
#include <streams.h>
#include <univalue.h>
#include <util/fs.h>

#include <QFileInfo>

#include <exception>

namespace {
struct SnapshotResult {
    QString error;
    QString base_hash;
    QString coins;
    int height{0};
    bool active{false};
    bool ready{false};
    bool background_validation{true};
};

QString SnapshotError(const UniValue& error)
{
    const auto& message = error["message"];
    return message.isStr() ? QString::fromStdString(message.get_str()) : QObject::tr("The snapshot operation failed.");
}

// All file and node access stays off the GUI thread on NodeSession's executor.
// A missing base header is a waiting state, not an import failure or an
// estimate from block-sync progress.
SnapshotResult CheckSnapshot(interfaces::Node& node, const QString& path)
{
    SnapshotResult result;
    try {
        const auto states = node.executeRpc("getchainstates", UniValue{UniValue::VARR}, "");
        for (const auto& chainstate : states["chainstates"].getValues()) {
            if (!chainstate["snapshot_blockhash"].isStr()) continue;
            result.base_hash = QString::fromStdString(chainstate["snapshot_blockhash"].get_str());
            UniValue params{UniValue::VARR};
            params.push_back(result.base_hash.toStdString());
            const auto header = node.executeRpc("getblockheader", params, "");
            result.height = header["height"].getInt<int>();
            result.background_validation = !chainstate["validated"].get_bool();
            result.active = true;
            return result;
        }
        if (path.isEmpty()) return result;

        AutoFile file{fsbridge::fopen(fs::u8path(path.toStdString()), "rb")};
        if (file.IsNull()) {
            result.error = QObject::tr("Could not open the snapshot file. Choose a readable local file.");
            return result;
        }
        node::SnapshotMetadata metadata{Params().MessageStart()};
        file >> metadata;
        const auto supported = Params().AssumeutxoForBlockhash(metadata.m_base_blockhash);
        if (!supported) {
            result.error = QObject::tr("This snapshot is not supported by this version of Bitcoin Core on the selected network. Choose a supported snapshot.");
            return result;
        }
        result.base_hash = QString::fromStdString(metadata.m_base_blockhash.ToString());
        result.height = supported->height;
        UniValue params{UniValue::VARR};
        params.push_back(metadata.m_base_blockhash.ToString());
        try {
            node.executeRpc("getblockheader", params, "");
        } catch (const UniValue& error) {
            if (error["code"].isNum() && error["code"].getInt<int>() == RPC_INVALID_ADDRESS_OR_KEY) return result;
            throw;
        }
        result.ready = true;
    } catch (const UniValue& error) {
        result.error = SnapshotError(error);
    } catch (const std::exception& error) {
        result.error = QString::fromUtf8(error.what());
    }
    return result;
}

SnapshotResult ImportSnapshot(interfaces::Node& node, const QString& path)
{
    SnapshotResult result;
    try {
        UniValue params{UniValue::VARR};
        params.push_back(path.toStdString());
        // Use the complete Core operation, including its peer service updates.
        const auto loaded = node.executeRpc("loadtxoutset", params, "");
        result.base_hash = QString::fromStdString(loaded["tip_hash"].get_str());
        result.height = loaded["base_height"].getInt<int>();
        result.coins = QString::fromStdString(loaded["coins_loaded"].getValStr());
        result.active = true;
    } catch (const UniValue& error) {
        result.error = SnapshotError(error);
    } catch (const std::exception& error) {
        result.error = QString::fromUtf8(error.what());
    }
    return result;
}
} // namespace

SnapshotModel::SnapshotModel(QObject* parent)
    : QObject(parent),
      m_alive{std::make_shared<std::atomic<SnapshotModel*>>(this)}
{
    m_retry_timer.setInterval(5000);
    connect(&m_retry_timer, &QTimer::timeout, this, &SnapshotModel::checkSnapshot);
}

SnapshotModel::~SnapshotModel()
{
    m_alive->store(nullptr, std::memory_order_release);
    m_stopping = true;
    m_retry_timer.stop();
    if (m_task) m_task->stop();
}

QString SnapshotModel::fileName() const
{
    return QFileInfo{m_path}.fileName();
}

void SnapshotModel::attachNode(NodeSession& session)
{
    Q_ASSERT(!m_session);
    m_session = &session;
    m_task = std::make_unique<execution::AsyncTask>(
        session.consoleExecutor(), execution::SingleFlightPolicy::RejectIfBusy);
}

void SnapshotModel::backendInitialized()
{
    if (m_stopping || !m_session || !m_task || m_session->isClosing()) return;
    m_backend_ready = true;
    Q_EMIT changed();
    checkSnapshot();
}

void SnapshotModel::selectFile(const QUrl& file)
{
    if (m_stopping || m_state == QLatin1String("loading") || m_state == QLatin1String("loaded")) return;
    clearSelection();
    if (!file.isLocalFile() || !QFileInfo{file.toLocalFile()}.isAbsolute()) {
        m_error = tr("Choose a local snapshot file.");
        m_state = QStringLiteral("error");
    } else {
        m_path = file.toLocalFile();
    }
    Q_EMIT changed();
}

void SnapshotModel::clearSelection()
{
    if (m_stopping || m_state == QLatin1String("loading") || m_state == QLatin1String("loaded")) return;
    ++m_selection_generation;
    m_retry_timer.stop();
    m_path.clear();
    m_error.clear();
    m_base_hash.clear();
    m_coins.clear();
    m_block_height = 0;
    m_state = QStringLiteral("idle");
    Q_EMIT changed();
}

void SnapshotModel::loadSnapshot()
{
    if (m_stopping || m_path.isEmpty() || m_state == QLatin1String("loading") || m_state == QLatin1String("loaded")) return;
    m_error.clear();
    m_state = QStringLiteral("waiting");
    Q_EMIT changed();
    checkSnapshot();
}

void SnapshotModel::checkSnapshot()
{
    if (m_stopping || !m_backend_ready || !m_session || !m_task || m_session->isClosing() || m_busy) return;
    m_busy = true;
    const bool requested = m_state == QLatin1String("waiting");
    const unsigned int generation = m_selection_generation;
    const bool accepted = m_session->run(
        *m_task,
        [path = requested ? m_path : QString{}](interfaces::Node& node) {
            return CheckSnapshot(node, path);
        },
        [this, generation, requested](SnapshotResult result) {
            m_busy = false;
            if (m_stopping) return;
            if (generation != m_selection_generation) {
                checkSnapshot();
                return;
            }
            if (!result.error.isEmpty()) {
                m_retry_timer.stop();
                m_error = result.error;
                m_state = QStringLiteral("error");
            } else if (result.active) {
                m_retry_timer.stop();
                // A snapshot already active at startup takes precedence over a
                // queued file. Do not label that chainstate with an unused filename.
                if (m_state != QLatin1String("loaded")) m_path.clear();
                m_state = QStringLiteral("loaded");
                m_base_hash = result.base_hash;
                m_block_height = result.height;
                m_background_validation = result.background_validation;
                if (m_background_validation) m_retry_timer.start();
            } else if (requested) {
                if (result.ready) {
                    importSnapshot();
                    return;
                }
                m_retry_timer.start();
            } else if (m_state == QLatin1String("waiting")) {
                checkSnapshot();
            }
            Q_EMIT changed();
        },
        [this](std::exception_ptr) {
            m_busy = false;
            if (m_stopping) return;
            m_retry_timer.stop();
            m_error = tr("The snapshot operation failed.");
            m_state = QStringLiteral("error");
            Q_EMIT changed();
        });
    if (!accepted) {
        m_busy = false;
    }
}

void SnapshotModel::importSnapshot()
{
    if (m_stopping || !m_session || !m_task || m_session->isClosing()) return;
    m_retry_timer.stop();
    m_busy = true;
    m_state = QStringLiteral("loading");
    Q_EMIT changed();
    const bool accepted = m_session->run(
        *m_task,
        [path = m_path](interfaces::Node& node) {
            return ImportSnapshot(node, path);
        },
        [this](SnapshotResult result) {
            m_busy = false;
            if (m_stopping) return;
            m_error = result.error;
            m_state = result.active ? QStringLiteral("loaded") : QStringLiteral("error");
            m_base_hash = result.base_hash;
            m_block_height = result.height;
            m_coins = result.coins;
            m_background_validation = result.background_validation;
            if (result.active && m_background_validation) m_retry_timer.start();
            Q_EMIT changed();
        },
        [this](std::exception_ptr) {
            m_busy = false;
            if (m_stopping) return;
            m_error = tr("The snapshot operation failed.");
            m_state = QStringLiteral("error");
            Q_EMIT changed();
        });
    if (!accepted) {
        m_busy = false;
    }
}

void SnapshotModel::closeAdmission()
{
    if (m_stopping) return;
    m_stopping = true;
    m_backend_ready = false;
    m_retry_timer.stop();
    if (m_task) m_task->stop();
    Q_EMIT changed();
}

void SnapshotModel::beginShutdown()
{
    closeAdmission();
    if (m_shutdown_drain_started) return;
    m_shutdown_drain_started = true;
    auto notify_drained = [alive = m_alive] {
        guithread::PostToGui([alive] {
            if (auto* self = alive->load(std::memory_order_acquire)) {
                Q_EMIT self->drained();
            }
        });
    };
    const bool posted = m_session && m_session->consoleExecutor().post(notify_drained);
    if (!posted) {
        notify_drained();
    }
}
