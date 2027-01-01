// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_QUITHANDLER_H
#define BITCOIN_QML_QUITHANDLER_H

#include <QCoreApplication>
#include <QEvent>
#include <QMetaObject>
#include <QObject>

#ifdef __ANDROID__
#include <QJniObject>
#endif

class QmlQuitHandler : public QObject
{
    Q_OBJECT
public:
    QmlQuitHandler() { QCoreApplication::instance()->installEventFilter(this); }
    bool isQuitRequested() const { return m_quit_requested; }

    Q_INVOKABLE bool moveToBackground()
    {
#ifdef __ANDROID__
        QJniObject::callStaticMethod<void>(
            "io/github/johnny9/bitcoincore/BitcoinQtActivity",
            "moveToBackground",
            "()V");
        return true;
#else
        return false;
#endif
    }

    void requestQuitFromPlatform()
    {
        QMetaObject::invokeMethod(this, [this] {
            m_quit_requested = true;
            Q_EMIT quitRequested();
        }, Qt::QueuedConnection);
    }

Q_SIGNALS:
    void quitRequested();

protected:
    bool eventFilter(QObject* watched, QEvent* event) override
    {
        if (watched != QCoreApplication::instance() || event->type() != QEvent::Quit) {
            return QObject::eventFilter(watched, event);
        }
        event->ignore();
        m_quit_requested = true;
        Q_EMIT quitRequested();
        return true;
    }

private:
    bool m_quit_requested{false};
};

#endif // BITCOIN_QML_QUITHANDLER_H
