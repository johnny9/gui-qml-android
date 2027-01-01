// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_MODELS_SNAPSHOTMODEL_H
#define BITCOIN_QML_MODELS_SNAPSHOTMODEL_H

#include <qml/asynctask.h>

#include <QObject>
#include <QPointer>
#include <QString>
#include <QTimer>
#include <QUrl>

#include <atomic>
#include <memory>

class NodeSession;

/** Carries an optional onboarding selection into a managed, asynchronous import. */
class SnapshotModel : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString fileName READ fileName NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(int blockHeight READ blockHeight NOTIFY changed)
    Q_PROPERTY(QString baseHash READ baseHash NOTIFY changed)
    Q_PROPERTY(QString coins READ coins NOTIFY changed)
    Q_PROPERTY(bool backendReady READ backendReady NOTIFY changed)
    Q_PROPERTY(bool backgroundValidation READ backgroundValidation NOTIFY changed)

public:
    explicit SnapshotModel(QObject* parent = nullptr);
    ~SnapshotModel() override;

    QString state() const { return m_state; }
    QString fileName() const;
    QString error() const { return m_error; }
    int blockHeight() const { return m_block_height; }
    QString baseHash() const { return m_base_hash; }
    QString coins() const { return m_coins; }
    bool backendReady() const { return m_backend_ready; }
    bool backgroundValidation() const { return m_background_validation; }

    void attachNode(NodeSession& session);
    void backendInitialized();
    void closeAdmission();
    void beginShutdown();

    Q_INVOKABLE void selectFile(const QUrl& file);
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE void loadSnapshot();

Q_SIGNALS:
    void changed();
    void drained();

private:
    void checkSnapshot();
    void importSnapshot();

    std::shared_ptr<std::atomic<SnapshotModel*>> m_alive;
    QPointer<NodeSession> m_session;
    std::unique_ptr<execution::AsyncTask> m_task;
    QTimer m_retry_timer;
    QString m_path;
    QString m_state{QStringLiteral("idle")};
    QString m_error;
    QString m_base_hash;
    QString m_coins;
    int m_block_height{0};
    bool m_backend_ready{false};
    bool m_background_validation{true};
    bool m_busy{false};
    bool m_stopping{false};
    bool m_shutdown_drain_started{false};
    unsigned int m_selection_generation{0};
};

#endif // BITCOIN_QML_MODELS_SNAPSHOTMODEL_H
