// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_QTMESSAGEHANDLER_H
#define BITCOIN_QML_QTMESSAGEHANDLER_H

#include <functional>

#include <QString>
#include <QtGlobal>

class QMessageLogContext;

namespace qml::logging {

using SystemLogSink = std::function<void(QtMsgType, const QString&)>;

//! Formats a Qt log message, preserving non-default category and source
//! location when not already present in @p msg.
QString FormatQtMessage(const QMessageLogContext& context, const QString& msg);

//! Returns true if a Qt/QML message should be forwarded to the platform system
//! log (Android logcat). Benign OpenType font warnings and debug/info messages
//! are excluded.
bool ShouldForwardToSystemLog(QtMsgType type, const QString& raw_msg);

//! Routes a Qt/QML log message to Bitcoin Core's logger with matching severity
//! and forwards non-benign warnings and above to the platform system log.
void RouteQtMessage(QtMsgType type, const QMessageLogContext& context, const QString& msg);

//! Overload accepting an explicit system-log sink for unit testing.
void RouteQtMessage(QtMsgType type, const QMessageLogContext& context, const QString& msg, const SystemLogSink& system_log_sink);

} // namespace qml::logging

#endif // BITCOIN_QML_QTMESSAGEHANDLER_H
