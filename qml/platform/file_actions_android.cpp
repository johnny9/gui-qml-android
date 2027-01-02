// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/platform/file_actions.h>

#include <QDesktopServices>
#include <QJniObject>
#include <QUrl>

namespace qml::platform {

FileActionCapabilities DefaultFileActionCapabilities()
{
    return FileActionCapabilities{
        .can_open = false,
        .can_share = true,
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
    if (path.isEmpty()) return {};
    const jboolean ok = QJniObject::callStaticMethod<jboolean>(
        "io/github/johnny9/bitcoincore/BitcoinQtActivity",
        "shareFile",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z",
        QJniObject::fromString(path).object<jstring>(),
        QJniObject::fromString(mime_type).object<jstring>(),
        QJniObject::fromString(title).object<jstring>());
    return FileActionResult{
        .ok = ok != JNI_FALSE,
        .error = {},
    };
}

FileActionResult RevealLocalFile(const QString& path)
{
    Q_UNUSED(path);
    return {};
}

} // namespace qml::platform
