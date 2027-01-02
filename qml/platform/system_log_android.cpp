// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/platform/system_log.h>

#include <android/log.h>

#include <QByteArray>
#include <QString>

namespace qml::platform {

void WriteSystemLog(QtMsgType type, const QString& message)
{
    int priority{ANDROID_LOG_WARN};
    switch (type) {
    case QtWarningMsg:
        priority = ANDROID_LOG_WARN;
        break;
    case QtCriticalMsg:
        priority = ANDROID_LOG_ERROR;
        break;
    case QtFatalMsg:
        priority = ANDROID_LOG_FATAL;
        break;
    case QtDebugMsg:
    case QtInfoMsg:
        return;
    }

    const QByteArray utf8{message.toUtf8()};
    __android_log_write(priority, "BitcoinCoreQml", utf8.isEmpty() ? "" : utf8.constData());
}

} // namespace qml::platform
