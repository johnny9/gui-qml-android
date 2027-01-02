// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_PLATFORM_FILE_ACTIONS_H
#define BITCOIN_QML_PLATFORM_FILE_ACTIONS_H

#include <QString>

namespace qml::platform {

struct FileActionResult {
    bool ok{false};
    QString error;
};

struct FileActionCapabilities {
    bool can_open{false};
    bool can_share{false};
    bool can_reveal{false};
};

FileActionCapabilities DefaultFileActionCapabilities();
FileActionResult OpenLocalFile(const QString& path);
FileActionResult ShareLocalFile(const QString& path, const QString& mime_type, const QString& title);
FileActionResult RevealLocalFile(const QString& path);

} // namespace qml::platform

#endif // BITCOIN_QML_PLATFORM_FILE_ACTIONS_H
