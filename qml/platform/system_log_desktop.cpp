// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/platform/system_log.h>

#include <QString>

namespace qml::platform {

void WriteSystemLog(QtMsgType type, const QString& message)
{
    Q_UNUSED(type);
    Q_UNUSED(message);
}

} // namespace qml::platform
