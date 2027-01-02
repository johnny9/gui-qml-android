// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/qtmessagehandler.h>

#include <qml/bitcoin.h>
#include <qml/platform/system_log.h>

#include <logging.h>

#include <cstring>

#include <QLatin1String>
#include <QMessageLogContext>
#include <QStringBuilder>

// Qt emits "OpenType support missing for ..." warnings when BitcoinCoreSans
// lacks glyphs for a script and Qt falls back to another font. These are
// harmless and noisy, so treat them like debug output rather than printing
// them unconditionally. Defined at global scope so the classification can be
// unit tested via qml/bitcoin.h.
bool IsBenignQtFontWarning(const QString& msg)
{
    return msg.startsWith(QLatin1String("OpenType support missing for"));
}

namespace qml::logging {

namespace {

void RouteQtMessageImpl(QtMsgType type, const QMessageLogContext& context, const QString& msg, const SystemLogSink* system_log_sink)
{
    const QString formatted{FormatQtMessage(context, msg)};
    const bool benign_font_warning{type == QtWarningMsg && IsBenignQtFontWarning(msg)};

    if (type == QtDebugMsg || benign_font_warning) {
        LogDebug(BCLog::QT, "GUI: %s\n", formatted.toStdString());
        return;
    }

    switch (type) {
    case QtInfoMsg:
        LogInfo("GUI: %s\n", formatted.toStdString());
        return;
    case QtWarningMsg:
        LogWarning("GUI: %s\n", formatted.toStdString());
        break;
    case QtCriticalMsg:
    case QtFatalMsg:
        LogError("GUI: %s\n", formatted.toStdString());
        break;
    case QtDebugMsg:
        return;
    }

    if (ShouldForwardToSystemLog(type, msg)) {
        if (system_log_sink) {
            if (*system_log_sink) {
                (*system_log_sink)(type, formatted);
            }
        } else {
            qml::platform::WriteSystemLog(type, formatted);
        }
    }
}

} // namespace

QString FormatQtMessage(const QMessageLogContext& context, const QString& msg)
{
    QString prefix;
    if (context.category && context.category[0] != '\0' && std::strcmp(context.category, "default") != 0) {
        prefix = prefix % QLatin1String(context.category) % QLatin1String(": ");
    }
    if (context.file && context.file[0] != '\0') {
        const QLatin1String file{context.file};
        if (!msg.contains(file)) {
            prefix = prefix % file;
            if (context.line > 0) {
                prefix = prefix % QLatin1Char(':') % QString::number(context.line);
            }
            prefix = prefix % QLatin1String(": ");
        }
    }
    if (prefix.isEmpty()) {
        return msg;
    }
    return prefix % msg;
}

bool ShouldForwardToSystemLog(QtMsgType type, const QString& raw_msg)
{
    switch (type) {
    case QtWarningMsg:
        return !IsBenignQtFontWarning(raw_msg);
    case QtCriticalMsg:
    case QtFatalMsg:
        return true;
    case QtDebugMsg:
    case QtInfoMsg:
        return false;
    }
    return false;
}

void RouteQtMessage(QtMsgType type, const QMessageLogContext& context, const QString& msg)
{
    RouteQtMessageImpl(type, context, msg, nullptr);
}

void RouteQtMessage(QtMsgType type, const QMessageLogContext& context, const QString& msg, const SystemLogSink& system_log_sink)
{
    RouteQtMessageImpl(type, context, msg, &system_log_sink);
}

} // namespace qml::logging
