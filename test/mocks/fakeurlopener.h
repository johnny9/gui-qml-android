// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_QML_TEST_MOCKS_FAKEURLOPENER_H
#define BITCOIN_QML_TEST_MOCKS_FAKEURLOPENER_H

#include <qml/urlopener.h>

#include <QList>
#include <QStringList>
#include <QUrl>

//! Test double for UrlOpener that intercepts the OS handoff while still
//! exercising the production validation and file:// conversion logic.
class FakeUrlOpener : public UrlOpener
{
public:
    struct SharedFileCall {
        QString path;
        QString mime_type;
        QString title;
    };

    explicit FakeUrlOpener(bool open_result = true, QObject* parent = nullptr)
        : UrlOpener(parent)
        , m_open_result(open_result)
    {
    }

    void setOpenResult(bool ok) { m_open_result = ok; }
    void setShareResult(bool ok) { m_share_result = ok; }
    void setRevealResult(bool ok) { m_reveal_result = ok; }
    void setCapabilities(qml::platform::FileActionCapabilities capabilities) { m_capabilities = capabilities; }

    qml::platform::FileActionCapabilities fileActionCapabilities() const override { return m_capabilities; }

    const QList<QUrl>& openedUrls() const { return m_opened_urls; }
    QUrl lastOpenedUrl() const { return m_opened_urls.isEmpty() ? QUrl{} : m_opened_urls.last(); }
    const QList<SharedFileCall>& sharedFiles() const { return m_shared_files; }
    const QStringList& revealedPaths() const { return m_revealed_paths; }
    void clear()
    {
        m_opened_urls.clear();
        m_shared_files.clear();
        m_revealed_paths.clear();
    }

protected:
    bool openExternal(const QUrl& url) const override
    {
        m_opened_urls.append(url);
        return m_open_result;
    }

    bool shareExternal(const QString& path, const QString& mime_type, const QString& title) const override
    {
        m_shared_files.append(SharedFileCall{path, mime_type, title});
        return m_share_result;
    }

    bool revealExternal(const QString& path) const override
    {
        m_revealed_paths.append(path);
        return m_reveal_result;
    }

private:
    bool m_open_result{true};
    bool m_share_result{true};
    bool m_reveal_result{true};
    qml::platform::FileActionCapabilities m_capabilities{qml::platform::DefaultFileActionCapabilities()};
    mutable QList<QUrl> m_opened_urls;
    mutable QList<SharedFileCall> m_shared_files;
    mutable QStringList m_revealed_paths;
};

#endif // BITCOIN_QML_TEST_MOCKS_FAKEURLOPENER_H
