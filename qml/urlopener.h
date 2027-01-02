// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_URLOPENER_H
#define BITCOIN_QML_URLOPENER_H

#include <QDesktopServices>
#include <QObject>
#include <QString>
#include <QUrl>

#ifdef __ANDROID__
#include <QJniObject>
#endif

//! Hands an external URL or local path to the operating system's default handler.
//!
//! This is the single point where the app leaves for an external application:
//! - QML callers go through openUrl(), which enforces an http/https allowlist
//!   so a future caller cannot inherit an unchecked handoff to the OS handler
//!   registry.
//! - C++ callers with validated paths (such as debug.log or a wallet folder)
//!   go through the non-invokable openLocalPath().
//!
//! Test doubles subclass UrlOpener and override openExternal() so the real
//! scheme validation and file:// conversion still run without launching an
//! external application.
class UrlOpener : public QObject
{
    Q_OBJECT

public:
    explicit UrlOpener(QObject* parent = nullptr)
        : QObject(parent)
    {
    }

    ~UrlOpener() override = default;

    //! Returns false when the URL is malformed, uses a scheme other than
    //! http/https, or no handler could be launched for it.
    //!
    //! Note that a launched handler that later fails still reports success:
    //! the platform only tells us whether a handler was started.
    Q_INVOKABLE bool openUrl(const QString& url) const
    {
        const QUrl parsed(url, QUrl::StrictMode);
        if (!parsed.isValid() || parsed.host().isEmpty()) return false;
        const QString scheme = parsed.scheme().toLower();
        if (scheme != QStringLiteral("http") && scheme != QStringLiteral("https")) return false;
        return openExternal(parsed);
    }

    //! Hands a local file or directory path to the OS handler.
    //! Intentionally not Q_INVOKABLE: only C++ callers with validated paths
    //! may open local files or directories.
    bool openLocalPath(const QString& path) const
    {
        if (path.isEmpty()) return false;
        return openExternal(QUrl::fromLocalFile(path));
    }

    //! Shares a local file via the platform share sheet on Android, or falls
    //! back to openLocalPath() on desktop. Intentionally not Q_INVOKABLE.
    bool shareLocalFile(const QString& path,
                        const QString& mime_type = QStringLiteral("text/plain"),
                        const QString& title = {}) const
    {
        if (path.isEmpty()) return false;
        return shareExternal(path, mime_type, title);
    }

protected:
    virtual bool openExternal(const QUrl& url) const
    {
        return QDesktopServices::openUrl(url);
    }

    virtual bool shareExternal(const QString& path, const QString& mime_type, const QString& title) const
    {
#ifdef __ANDROID__
        const jboolean ok = QJniObject::callStaticMethod<jboolean>(
            "io/github/johnny9/bitcoincore/BitcoinQtActivity",
            "shareFile",
            "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z",
            QJniObject::fromString(path).object<jstring>(),
            QJniObject::fromString(mime_type).object<jstring>(),
            QJniObject::fromString(title).object<jstring>());
        return ok != JNI_FALSE;
#else
        Q_UNUSED(mime_type);
        Q_UNUSED(title);
        return openLocalPath(path);
#endif
    }
};

#endif // BITCOIN_QML_URLOPENER_H
