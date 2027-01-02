// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_PLATFORM_SYSTEM_LOG_H
#define BITCOIN_QML_PLATFORM_SYSTEM_LOG_H

#include <QtGlobal>

class QString;

namespace qml::platform {

//! Writes Qt/QML warnings and errors to the platform system log (Android
//! logcat). Messages below warning level are ignored and desktop builds are a
//! no-op. Bitcoin Core logs never pass through this interface.
void WriteSystemLog(QtMsgType type, const QString& message);

} // namespace qml::platform

#endif // BITCOIN_QML_PLATFORM_SYSTEM_LOG_H
