// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/platform/file_actions.h>

#include <QDesktopServices>
#include <QUrl>

namespace qml::platform {

FileActionCapabilities DefaultFileActionCapabilities()
{
    return FileActionCapabilities{
        .can_open = true,
        .can_share = false,
        .can_reveal = false,
    };
}

FileActionResult OpenLocalFile(const QString& path)
{
    if (path.isEmpty()) return {};
    return FileActionResult{
        .ok = QDesktopServices::openUrl(QUrl::fromLocalFile(path)),
        .error = {},
    };
}

FileActionResult ShareLocalFile(const QString& path, const QString& mime_type, const QString& title)
{
    Q_UNUSED(path);
    Q_UNUSED(mime_type);
    Q_UNUSED(title);
    return {};
}

FileActionResult RevealLocalFile(const QString& path)
{
    Q_UNUSED(path);
    return {};
}

} // namespace qml::platform
