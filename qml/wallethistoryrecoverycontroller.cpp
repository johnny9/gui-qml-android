// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/wallethistoryrecoverycontroller.h>

#include <interfaces/handler.h>
#include <interfaces/node.h>
#include <interfaces/wallet.h>
#include <qml/guithread.h>
#include <qml/models/walletunlock.h>
#include <qml/nodesession.h>
#include <qml/util.h>
#include <qml/walletsession.h>

#include <QMetaObject>
#include <QPointer>
#include <QScopeGuard>
#include <QThread>

#include <algorithm>
#include <atomic>
#include <exception>
#include <mutex>
#include <utility>

using wallet_history::Outcome;
using wallet_history::Phase;

struct WalletHistoryRecoveryController::WalletBridgeState {
    std::mutex mutex;
    std::unique_ptr<interfaces::Handler> state_handler;
    std::atomic<bool> relock_on_finish{false};
    std::atomic<bool> active_or_started{false};
    std::atomic<bool> subscribed{false};
    std::atomic<bool> stopping{false};
    std::atomic<bool> cancelled{false};

    void disconnectHandler()
    {
        std::unique_ptr<interfaces::Handler> handler;
        {
            const std::lock_guard lock{mutex};
            handler = std::move(state_handler);
        }
        if (handler) handler->disconnect();
    }
};

namespace {
constexpr int RETRY_INTERVAL_MS{2000};
constexpr int COMPLETION_HIDE_MS{5000};

#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
Phase MapPhase(interfaces::HistoryRecoveryPhase phase)
{
    switch (phase) {
    case interfaces::HistoryRecoveryPhase::Checking: return Phase::Checking;
    case interfaces::HistoryRecoveryPhase::WaitingForNode: return Phase::WaitingForNode;
    case interfaces::HistoryRecoveryPhase::WaitingForFilters: return Phase::WaitingForFilters;
    case interfaces::HistoryRecoveryPhase::WaitingForWallet: return Phase::WaitingForWallet;
    case interfaces::HistoryRecoveryPhase::Scanning: return Phase::Scanning;
    case interfaces::HistoryRecoveryPhase::Downloading: return Phase::Downloading;
    case interfaces::HistoryRecoveryPhase::Rescanning: return Phase::Rescanning;
    case interfaces::HistoryRecoveryPhase::Complete: return Phase::Complete;
    case interfaces::HistoryRecoveryPhase::Disabled: return Phase::Disabled;
    case interfaces::HistoryRecoveryPhase::Failed: return Phase::Failed;
    case interfaces::HistoryRecoveryPhase::Cancelled: return Phase::Cancelled;
    }
    return Phase::Failed;
}

wallet_history::Progress MapStateToProgress(const interfaces::HistoryRecoveryState& state)
{
    return wallet_history::Progress{
        .phase = MapPhase(state.phase),
        .current = state.current,
        .total = state.total,
        .scanned_blocks = state.scanned_blocks,
        .total_blocks = state.total_blocks,
        .matched_blocks = state.matched_blocks,
        .downloaded_blocks = state.downloaded_blocks,
        .rescanned_blocks = state.rescanned_blocks,
        .detail = state.error,
        .needs_unlock = state.needs_unlock,
    };
}

bool IsTerminalWalletState(const interfaces::HistoryRecoveryState& state)
{
    using WalletPhase = interfaces::HistoryRecoveryPhase;
    return !state.active &&
           (state.phase == WalletPhase::Complete ||
            state.phase == WalletPhase::Disabled ||
            state.phase == WalletPhase::Failed ||
            state.phase == WalletPhase::Cancelled);
}
#endif // BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
} // namespace

WalletHistoryRecoveryController::WalletHistoryRecoveryController(QObject* parent)
    : QObject(parent)
{
    setObjectName(QStringLiteral("walletHistoryRecoveryController"));
    m_published = computePublished();
    m_retry_timer.setSingleShot(true);
    m_retry_timer.setInterval(RETRY_INTERVAL_MS);
    connect(&m_retry_timer, &QTimer::timeout, this, [this] { run(); });
    m_completion_timer.setSingleShot(true);
    m_completion_timer.setInterval(COMPLETION_HIDE_MS);
    connect(&m_completion_timer, &QTimer::timeout, this, [this] {
        m_hide_complete = true;
        publish();
    });
}

WalletHistoryRecoveryController::WalletHistoryRecoveryController(
    std::shared_ptr<WalletSession> session,
    NodeSession* node_session,
    const QString& wallet_name,
    QObject* parent)
    : WalletHistoryRecoveryController(parent)
{
    m_session = std::move(session);
    m_node_session = node_session;
    m_wallet_name = wallet_name;
    if (m_session) {
        m_executor = &m_session->pool();
#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
        m_bridge = std::make_shared<WalletBridgeState>();
#endif
    }
}

WalletHistoryRecoveryController::WalletHistoryRecoveryController(
    Work work, execution::Executor& executor, QObject* parent)
    : WalletHistoryRecoveryController(parent)
{
    m_work = std::move(work);
    m_executor = &executor;
}

WalletHistoryRecoveryController::~WalletHistoryRecoveryController()
{
    shutdown();
}

void WalletHistoryRecoveryController::setNodeSession(NodeSession* node_session)
{
    if (m_node_tip_connection) {
        QObject::disconnect(m_node_tip_connection);
        m_node_tip_connection = {};
    }
    m_node_session = node_session;
}

void WalletHistoryRecoveryController::start()
{
    Q_ASSERT(QThread::currentThread() == thread());
    if (m_started || m_stopping) return;

#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
    if (m_bridge) {
        if (!m_session || !m_node_session || m_session->isClosing() || m_node_session->isClosing()) {
            m_progress.phase = Phase::Disabled;
            publish();
            return;
        }
        m_started = true;
        m_drained = false;

        const QPointer<WalletHistoryRecoveryController> self{this};
        const auto bridge = m_bridge;
        const auto session = m_session;

        auto apply_wallet_state = [self, bridge](const interfaces::HistoryRecoveryState& state) {
            if (!self || self->m_stopping || bridge->stopping.load(std::memory_order_acquire)) return;
            if (self->m_cancelled && state.phase != interfaces::HistoryRecoveryPhase::Cancelled && state.active) {
                return;
            }
            const bool was_running{self->m_running};
            const Phase prev_phase{self->m_progress.phase};
            self->m_progress = MapStateToProgress(state);
            self->m_running = state.active;
            self->m_error = QString::fromStdString(state.error);
            if (self->m_progress.phase == Phase::Complete && prev_phase != Phase::Complete) {
                self->m_hide_complete = false;
                self->m_completion_timer.start();
            } else if (self->m_progress.phase != Phase::Complete) {
                self->m_hide_complete = false;
                self->m_completion_timer.stop();
            }
            const bool became_finished{
                (was_running && !self->m_running) ||
                (prev_phase != self->m_progress.phase && IsTerminalWalletState(state))};
            const QPointer<WalletHistoryRecoveryController> guard{self};
            self->publish();
            if (guard && became_finished) Q_EMIT guard->finished();
        };

        // Check whether the node has a live NodeContext (skips mock nodes without context).
        const bool probe_posted = m_node_session->post([self, bridge, session, apply_wallet_state](interfaces::Node& node) {
            const bool has_context{node.context() != nullptr};
            if (!has_context || bridge->stopping.load(std::memory_order_acquire)) {
                guithread::PostToGui([self, bridge] {
                    if (!self) return;
                    if (!bridge->stopping.load(std::memory_order_acquire)) {
                        self->m_started = false;
                        self->m_progress.phase = Phase::Disabled;
                        self->m_running = false;
                        self->m_drained = true;
                        self->publish();
                    }
                });
                return;
            }

            if (!session->post([self, bridge, session, apply_wallet_state](interfaces::Wallet& wallet) {
                    if (bridge->stopping.load(std::memory_order_acquire)) return;

                    auto handler = wallet.handleHistoryRecoveryChanged(
                        [self, bridge, session, apply_wallet_state](const interfaces::HistoryRecoveryState& state) {
                            if (bridge->stopping.load(std::memory_order_acquire)) return;
                            // Relock on the wallet strand before notifying QML so
                            // Complete is never observed while the wallet is unlocked.
                            if (IsTerminalWalletState(state) && bridge->relock_on_finish.exchange(false, std::memory_order_acq_rel)) {
                                if (!session->post([self, bridge, state, apply_wallet_state](interfaces::Wallet& w) {
                                        w.lock();
                                        if (bridge->stopping.load(std::memory_order_acquire)) return;
                                        guithread::PostToGui([state, apply_wallet_state] {
                                            apply_wallet_state(state);
                                        });
                                    })) {
                                    return;
                                }
                                return;
                            }
                            guithread::PostToGui([state, apply_wallet_state] {
                                apply_wallet_state(state);
                            });
                        });
                    {
                        const std::lock_guard lock{bridge->mutex};
                        if (bridge->stopping.load(std::memory_order_acquire)) {
                            // Release outside lock below.
                        } else {
                            bridge->state_handler = std::move(handler);
                            bridge->subscribed.store(true, std::memory_order_release);
                        }
                    }
                    if (handler) {
                        handler->disconnect();
                        return;
                    }

                    const auto current{wallet.getHistoryRecoveryState()};
                    bridge->active_or_started.store(true, std::memory_order_release);
                    if (current.started) {
                        guithread::PostToGui([current, apply_wallet_state] {
                            apply_wallet_state(current);
                        });
                    } else {
                        guithread::PostToGui([self, bridge] {
                            if (!self || self->m_stopping || bridge->stopping.load(std::memory_order_acquire)) return;
                            if (self->m_progress.phase == Phase::Disabled && !self->m_cancelled) {
                                self->m_progress = {};
                                self->m_progress.phase = Phase::Checking;
                                self->m_running = true;
                                self->publish();
                            }
                        });
                        wallet.startHistoryRecovery();
                    }
                })) {
                guithread::PostToGui([self] {
                    if (!self) return;
                    self->m_running = false;
                    self->m_drained = true;
                    const QPointer<WalletHistoryRecoveryController> guard{self};
                    self->publish();
                    if (guard && guard->m_stopping) Q_EMIT guard->drained();
                });
            }
        });
        if (!probe_posted) {
            m_started = false;
            m_progress.phase = Phase::Disabled;
            m_drained = true;
            publish();
        }
        return;
    }
#endif // BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER

    if (!m_work || !m_executor) return;
    m_started = true;
    if (m_node_session && !m_node_tip_connection) {
        m_node_tip_connection = connect(
            m_node_session, &NodeSession::notificationsReceived, this,
            [this](const NodeSession::NotificationBatch& batch) {
                if (batch.block) onNodeBlockTipChanged();
            });
    }
    run();
}

void WalletHistoryRecoveryController::onNodeBlockTipChanged()
{
    if (m_stopping || m_cancelled) return;
    if (m_running) {
        if (m_control) m_control->notify();
        return;
    }
    const State current{state()};
    if (current == State::WaitingForNode || current == State::WaitingForFilters) {
        if (m_tip_wakeup_pending) return;
        m_tip_wakeup_pending = true;
        m_retry_timer.stop();
        const QPointer<WalletHistoryRecoveryController> self{this};
        QMetaObject::invokeMethod(this, [self] {
            if (!self) return;
            self->m_tip_wakeup_pending = false;
            if (!self->m_stopping && !self->m_cancelled && !self->m_running) {
                self->run();
            }
        }, Qt::QueuedConnection);
    }
}

void WalletHistoryRecoveryController::run(std::optional<SecureString> passphrase)
{
    Q_ASSERT(QThread::currentThread() == thread());
    auto clear_pass = [&passphrase] {
        if (passphrase.has_value()) {
            QmlUtil::ClearSecureString(*passphrase);
            passphrase.reset();
        }
    };
    if (m_running || m_stopping || m_cancelled || !m_work || !m_executor) {
        clear_pass();
        return;
    }
    if (!m_strand) {
        m_strand = std::make_unique<execution::Strand>(*m_executor);
        m_drained = false;
    }

    auto control = std::make_shared<wallet_history::Control>();
    auto pending = std::make_shared<std::atomic<bool>>(false);
    const QPointer<WalletHistoryRecoveryController> self{this};
    const std::weak_ptr<wallet_history::Control> weak_control{control};
    control->setOnProgress([self, weak_control, pending]() {
        if (!pending->exchange(true, std::memory_order_acq_rel)) {
            guithread::PostToGui([self, weak_control, pending] {
                pending->store(false, std::memory_order_release);
                if (self) {
                    if (const auto locked = weak_control.lock()) {
                        self->applyProgress(locked);
                    }
                }
            });
        }
    });

    m_control = std::move(control);
    m_running = true;
    m_error.clear();
    m_hide_complete = false;
    m_completion_timer.stop();
    if (m_progress.phase == Phase::Failed || m_progress.phase == Phase::Cancelled) m_progress = {};

    const auto completion = std::make_shared<std::promise<void>>();
    m_completion = completion->get_future().share();
    const QPointer<WalletHistoryRecoveryController> guard{this};
    publish();
    if (!guard || m_stopping || m_cancelled) {
        clear_pass();
        m_running = false;
        if (m_control) m_control->cancel();
        completion->set_value();
        if (guard) publish();
        return;
    }

    auto secret = std::make_shared<std::optional<SecureString>>(std::move(passphrase));
    const bool submitted = m_strand->post([self, work = m_work, control = m_control, completion, secret]() mutable {
        const auto finished = qScopeGuard([&] {
            if (secret && secret->has_value()) {
                QmlUtil::ClearSecureString(**secret);
                secret->reset();
            }
            completion->set_value();
        });
        wallet_history::Result result{Outcome::Failed, "Wallet history recovery failed."};
        try {
            result = work(control, std::move(*secret));
        } catch (const std::exception& e) {
            result = {Outcome::Failed, e.what()};
        } catch (...) {
            result = {Outcome::Failed, "Wallet history recovery failed."};
        }
        guithread::PostToGui([self, control, result = std::move(result)]() mutable {
            if (!self || control != self->m_control) return;
            self->complete(std::move(result));
        });
    });
    if (!submitted) {
        if (secret && secret->has_value()) {
            QmlUtil::ClearSecureString(**secret);
            secret->reset();
        }
        m_running = false;
        completion->set_value();
        if (!m_stopping) {
            m_progress.phase = Phase::Failed;
            m_error = tr("Wallet history recovery could not start.");
            publish();
        }
    }
}

void WalletHistoryRecoveryController::applyProgress(const std::shared_ptr<wallet_history::Control>& control)
{
    if (m_stopping || m_cancelled || !m_running || control != m_control) return;
    m_progress = control->snapshot();
    publish();
}

void WalletHistoryRecoveryController::complete(wallet_history::Result result)
{
    if (m_stopping) return;
    if (m_control) {
        m_control->setOnProgress({});
        m_progress = m_control->snapshot();
    }
    m_running = false;
    if (m_cancelled || result.outcome == Outcome::Cancelled) {
        m_progress.phase = Phase::Cancelled;
    } else {
        switch (result.outcome) {
        case Outcome::Complete:
            m_progress.phase = Phase::Complete;
            m_progress.current = 1;
            m_progress.total = 1;
            m_progress.needs_unlock = false;
            m_completion_timer.start();
            break;
        case Outcome::Disabled:
            m_progress.phase = Phase::Disabled;
            break;
        case Outcome::Retry:
            m_retry_timer.start();
            break;
        case Outcome::Failed:
            m_progress.phase = Phase::Failed;
            m_error = QString::fromStdString(result.error);
            break;
        case Outcome::Cancelled:
            break;
        }
    }
    const QPointer<WalletHistoryRecoveryController> guard{this};
    publish();
    if (guard) Q_EMIT finished();
}

void WalletHistoryRecoveryController::cancel()
{
    if (m_stopping || !incomplete()) return;
    m_cancelled = true;
    m_retry_timer.stop();
#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
    if (m_bridge) {
        m_bridge->cancelled.store(true, std::memory_order_release);
        if (m_session) {
            const auto bridge = m_bridge;
            m_session->post([bridge](interfaces::Wallet& wallet) {
                wallet.cancelHistoryRecovery();
                if (bridge->relock_on_finish.exchange(false, std::memory_order_acq_rel)) {
                    wallet.lock();
                }
            });
        }
        m_progress.phase = Phase::Cancelled;
        m_error.clear();
        publish();
        return;
    }
#endif
    if (m_control) m_control->cancel();
    m_progress.phase = Phase::Cancelled;
    m_error.clear();
    publish();
}

void WalletHistoryRecoveryController::retry()
{
    if (m_stopping || m_running) return;
#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
    if (m_bridge) {
        if (!m_bridge->subscribed.load(std::memory_order_acquire)) {
            m_cancelled = false;
            m_bridge->cancelled.store(false, std::memory_order_release);
            m_started = false;
            start();
            return;
        }
        m_started = true;
        m_cancelled = false;
        m_bridge->cancelled.store(false, std::memory_order_release);
        m_error.clear();
        m_hide_complete = false;
        m_completion_timer.stop();
        if (m_session) {
            m_session->post([](interfaces::Wallet& wallet) {
                wallet.retryHistoryRecovery();
            });
        }
        return;
    }
#endif
    m_started = true;
    m_cancelled = false;
    m_retry_timer.stop();
    run();
}

void WalletHistoryRecoveryController::unlockAndRetry(const QString& passphrase)
{
    if (m_stopping || m_running || !needsUnlock()) return;
#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
    if (m_bridge) {
        m_cancelled = false;
        m_bridge->cancelled.store(false, std::memory_order_release);
        m_error.clear();

        if (!m_session) return;
        const auto completion = std::make_shared<std::promise<void>>();
        m_completion = completion->get_future().share();
        auto secret = std::make_shared<std::optional<SecureString>>(QmlUtil::SecureStringFromQString(passphrase));
        const QPointer<WalletHistoryRecoveryController> self{this};
        const auto bridge = m_bridge;

        const bool submitted = m_session->post([self, bridge, completion, secret](interfaces::Wallet& wallet) mutable {
            const auto finished = qScopeGuard([&] {
                if (secret && secret->has_value()) {
                    QmlUtil::ClearSecureString(**secret);
                    secret->reset();
                }
                completion->set_value();
            });
            if (bridge->stopping.load(std::memory_order_acquire)) return;
            try {
                const bool was_locked{wallet.isLocked()};
                if (was_locked) {
                    bridge->relock_on_finish.store(true, std::memory_order_release);
                }
                const auto unlocked = TryUnlockWithPassphrase(wallet, **secret);
                QmlUtil::ClearSecureString(**secret);
                secret->reset();
                if (unlocked == WalletUnlockResult::IncorrectPassphrase) {
                    if (was_locked) bridge->relock_on_finish.store(false, std::memory_order_release);
                    guithread::PostToGui([self] {
                        if (!self || self->m_stopping) return;
                        self->m_progress.phase = Phase::Failed;
                        self->m_progress.needs_unlock = true;
                        self->m_error = tr("The wallet password is incorrect.");
                        const QPointer<WalletHistoryRecoveryController> guard{self};
                        self->publish();
                        if (guard) Q_EMIT guard->finished();
                    });
                    return;
                }
                if (unlocked != WalletUnlockResult::UnlockedNowRelockRequired) {
                    bridge->relock_on_finish.store(false, std::memory_order_release);
                }
                wallet.retryHistoryRecovery();
            } catch (...) {
                bridge->relock_on_finish.store(false, std::memory_order_release);
                guithread::PostToGui([self] {
                    if (!self || self->m_stopping) return;
                    self->m_progress.phase = Phase::Failed;
                    self->m_progress.needs_unlock = true;
                    self->m_error = tr("Wallet unlock failed.");
                    const QPointer<WalletHistoryRecoveryController> guard{self};
                    self->publish();
                    if (guard) Q_EMIT guard->finished();
                });
            }
        });
        if (!submitted) {
            if (secret && secret->has_value()) {
                QmlUtil::ClearSecureString(**secret);
                secret->reset();
            }
            completion->set_value();
        }
        return;
    }
#endif
    m_cancelled = false;
    m_retry_timer.stop();
    run(QmlUtil::SecureStringFromQString(passphrase));
}

void WalletHistoryRecoveryController::shutdown()
{
    if (m_stopping) return;
    m_stopping = true;
    m_retry_timer.stop();
    m_completion_timer.stop();
    if (m_node_tip_connection) {
        QObject::disconnect(m_node_tip_connection);
        m_node_tip_connection = {};
    }

#ifdef BITCOIN_WALLET_HAS_HISTORY_RECOVERY_CONTROLLER
    if (m_bridge) {
        m_bridge->stopping.store(true, std::memory_order_release);
        const QPointer<WalletHistoryRecoveryController> self{this};
        const auto bridge = m_bridge;
        const bool cleanup_posted = m_session && m_session->post([self, bridge](interfaces::Wallet& wallet) {
            bridge->disconnectHandler();
            if (bridge->active_or_started.load(std::memory_order_acquire)) {
                wallet.cancelHistoryRecovery();
            }
            if (bridge->relock_on_finish.exchange(false, std::memory_order_acq_rel)) {
                wallet.lock();
            }
            guithread::PostToGui([self] {
                if (!self) return;
                self->m_running = false;
                self->m_drained = true;
                const QPointer<WalletHistoryRecoveryController> guard{self};
                self->publish();
                if (guard) Q_EMIT guard->drained();
            });
        });
        if (!cleanup_posted) {
            bridge->disconnectHandler();
            m_running = false;
            m_drained = true;
            const QPointer<WalletHistoryRecoveryController> guard{this};
            publish();
            if (guard) Q_EMIT drained();
        }
        return;
    }
#endif

    if (m_control) {
        m_control->setOnProgress({});
        m_control->cancel();
    }
    if (m_strand) {
        m_strand->close();
        const QPointer<WalletHistoryRecoveryController> self{this};
        m_strand->whenDrained([self] {
            guithread::PostToGui([self] {
                if (!self) return;
                self->m_running = false;
                self->m_drained = true;
                const QPointer<WalletHistoryRecoveryController> guard{self};
                self->publish();
                if (guard) Q_EMIT guard->drained();
            });
        });
    } else {
        m_running = false;
        m_drained = true;
    }
}

WalletHistoryRecoveryController::State WalletHistoryRecoveryController::state() const
{
    if (!m_started) return State::Disabled;
    switch (m_progress.phase) {
    case Phase::Checking: return State::Checking;
    case Phase::WaitingForNode: return State::WaitingForNode;
    case Phase::WaitingForFilters: return State::WaitingForFilters;
    case Phase::WaitingForWallet: return State::WaitingForWallet;
    case Phase::Scanning: return State::Scanning;
    case Phase::Downloading: return State::Downloading;
    case Phase::Rescanning: return State::Rescanning;
    case Phase::Complete: return State::Complete;
    case Phase::Disabled: return State::Disabled;
    case Phase::Failed: return State::Error;
    case Phase::Cancelled: return State::Cancelled;
    }
    return State::Disabled;
}

QString WalletHistoryRecoveryController::stateName() const
{
    switch (state()) {
    case State::Checking: return QStringLiteral("checking");
    case State::WaitingForNode: return QStringLiteral("waiting-node");
    case State::WaitingForFilters: return QStringLiteral("waiting-filters");
    case State::WaitingForWallet: return QStringLiteral("waiting-wallet");
    case State::Scanning: return QStringLiteral("scanning");
    case State::Downloading: return QStringLiteral("downloading");
    case State::Rescanning: return QStringLiteral("rescanning");
    case State::Complete: return QStringLiteral("complete");
    case State::Disabled: return QStringLiteral("disabled");
    case State::Error: return QStringLiteral("error");
    case State::Cancelled: return QStringLiteral("cancelled");
    }
    return {};
}

bool WalletHistoryRecoveryController::enabled() const
{
    const State current{state()};
    return m_started && current != State::Disabled && current != State::Checking;
}

bool WalletHistoryRecoveryController::incomplete() const
{
    const State current{state()};
    return m_started && current != State::Disabled && current != State::Complete;
}

bool WalletHistoryRecoveryController::visible() const
{
    return m_started && state() != State::Disabled && !m_hide_complete;
}

bool WalletHistoryRecoveryController::indeterminate() const
{
    return m_progress.total <= 0 && state() != State::Complete;
}

bool WalletHistoryRecoveryController::canUnlock() const
{
    return needsUnlock() && incomplete() && state() != State::Cancelled;
}

bool WalletHistoryRecoveryController::canRetry() const
{
    const State current{state()};
    return (current == State::Error || current == State::Cancelled) && !canUnlock();
}

bool WalletHistoryRecoveryController::canCancel() const
{
    const State current{state()};
    const bool retry_state{current == State::Error || current == State::Cancelled};
    return incomplete() && (!retry_state || canUnlock());
}

double WalletHistoryRecoveryController::progress() const
{
    if (state() == State::Complete) return 1.0;
    return m_progress.total > 0 ? std::clamp(double(m_progress.current) / m_progress.total, 0.0, 1.0) : 0.0;
}

QString WalletHistoryRecoveryController::statusText() const
{
    switch (state()) {
    case State::Checking: return tr("Checking wallet history…");
    case State::WaitingForNode: return tr("Waiting for the node to finish syncing…");
    case State::WaitingForFilters: return tr("Waiting for the block filter index…");
    case State::WaitingForWallet:
        return needsUnlock() ? tr("Unlock the wallet to recover its history.") : tr("Waiting for the wallet…");
    case State::Scanning: return tr("Searching wallet history: %1 of %2 blocks").arg(m_progress.current).arg(m_progress.total);
    case State::Downloading: return tr("Downloading wallet history: %1 of %2 blocks").arg(m_progress.current).arg(m_progress.total);
    case State::Rescanning: return tr("Recovering wallet transactions: %1 of %2 blocks").arg(m_progress.current).arg(m_progress.total);
    case State::Complete: return tr("Wallet history recovered");
    case State::Error: return tr("Wallet history is incomplete");
    case State::Cancelled: return m_running ? tr("Stopping wallet history recovery…") : tr("Wallet history recovery paused");
    case State::Disabled: return {};
    }
    return {};
}

WalletHistoryRecoveryController::PublishedState WalletHistoryRecoveryController::computePublished() const
{
    return {
        .state = state(),
        .enabled = enabled(),
        .active = active(),
        .incomplete = incomplete(),
        .visible = visible(),
        .indeterminate = indeterminate(),
        .needs_unlock = needsUnlock(),
        .can_cancel = canCancel(),
        .can_retry = canRetry(),
        .can_unlock = canUnlock(),
        .progress = progress(),
        .scanned_blocks = scannedBlocks(),
        .total_blocks = totalBlocks(),
        .matched_blocks = matchedBlocks(),
        .downloaded_blocks = downloadedBlocks(),
        .rescanned_blocks = rescannedBlocks(),
        .status_text = statusText(),
        .error_text = errorText(),
    };
}

void WalletHistoryRecoveryController::publish()
{
    const PublishedState prev{m_published};
    const PublishedState next{computePublished()};
    m_published = next;

    const QPointer<WalletHistoryRecoveryController> guard{this};
    if (prev.state != next.state || prev.enabled != next.enabled) {
        Q_EMIT stateChanged();
        if (!guard) return;
    }
    if (prev.active != next.active) {
        Q_EMIT activeChanged();
        if (!guard) return;
    }
    if (prev.incomplete != next.incomplete) {
        Q_EMIT incompleteChanged();
        if (!guard) return;
    }
    if (prev.visible != next.visible) {
        Q_EMIT visibleChanged();
        if (!guard) return;
    }
    if (prev.needs_unlock != next.needs_unlock) {
        Q_EMIT needsUnlockChanged();
        if (!guard) return;
    }
    if (prev.can_cancel != next.can_cancel || prev.can_retry != next.can_retry || prev.can_unlock != next.can_unlock) {
        Q_EMIT actionsChanged();
        if (!guard) return;
    }
    if (prev.progress != next.progress || prev.indeterminate != next.indeterminate ||
        prev.scanned_blocks != next.scanned_blocks || prev.total_blocks != next.total_blocks ||
        prev.matched_blocks != next.matched_blocks || prev.downloaded_blocks != next.downloaded_blocks ||
        prev.rescanned_blocks != next.rescanned_blocks) {
        Q_EMIT progressChanged();
        if (!guard) return;
    }
    if (prev.status_text != next.status_text) {
        Q_EMIT statusTextChanged();
        if (!guard) return;
    }
    if (prev.error_text != next.error_text) {
        Q_EMIT errorTextChanged();
    }
}
