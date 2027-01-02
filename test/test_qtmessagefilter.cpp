// Copyright (c) 2026 The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <QtTest/QtTest>

#include <qml/bitcoin.h>
#include <qml/qtmessagehandler.h>

#include <logging.h>

#include <string>
#include <vector>

#include <QMessageLogContext>
#include <QString>

namespace {

struct CapturedSystemLog {
    QtMsgType type;
    QString message;
};

struct LogCapture {
    std::vector<std::string> core_lines;
    std::vector<CapturedSystemLog> system_lines;
    bool prev_print_to_file{false};
    bool prev_print_to_console{false};
    bool prev_qt_enabled{false};
    std::list<std::function<void(const std::string&)>>::iterator callback;

    LogCapture()
        : prev_print_to_file{LogInstance().m_print_to_file},
          prev_print_to_console{LogInstance().m_print_to_console},
          prev_qt_enabled{(LogInstance().GetCategoryMask() & BCLog::QT) != 0}
    {
        LogInstance().m_print_to_file = false;
        LogInstance().m_print_to_console = false;
        callback = LogInstance().PushBackCallback([this](const std::string& str) {
            core_lines.push_back(str);
        });
        LogInstance().StartLogging();
    }

    ~LogCapture()
    {
        LogInstance().DeleteCallback(callback);
        LogInstance().DisconnectTestLogger();
        LogInstance().m_print_to_file = prev_print_to_file;
        LogInstance().m_print_to_console = prev_print_to_console;
        if (prev_qt_enabled) {
            LogInstance().EnableCategory(BCLog::QT);
        } else {
            LogInstance().DisableCategory(BCLog::QT);
        }
    }

    qml::logging::SystemLogSink sink()
    {
        return [this](QtMsgType type, const QString& msg) {
            system_lines.push_back(CapturedSystemLog{type, msg});
        };
    }

    void clear()
    {
        core_lines.clear();
        system_lines.clear();
    }
};

} // namespace

class QtMessageFilterTests : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void benignFontWarning_matches();
    void benignFontWarning_rejectsOther();
    void formatQtMessage_preservesCategoryAndLocation();
    void shouldForwardToSystemLog_filtersBySeverity();
    void routeQtMessage_debugRespectsQtCategoryAndSkipsSystemLog();
    void routeQtMessage_benignFontWarningStaysDebugAndSkipsSystemLog();
    void routeQtMessage_infoLogsCoreOnly();
    void routeQtMessage_warningAndErrorsRouteToCoreAndSystemLog();
    void directCoreLogs_neverInvokeSystemLogSink();
};

void QtMessageFilterTests::benignFontWarning_matches()
{
    QVERIFY(IsBenignQtFontWarning(QStringLiteral("OpenType support missing for \"BitcoinCoreSans\", script 18")));
    // The prefix alone is enough; the trailing script details vary.
    QVERIFY(IsBenignQtFontWarning(QStringLiteral("OpenType support missing for")));
}

void QtMessageFilterTests::benignFontWarning_rejectsOther()
{
    QVERIFY(!IsBenignQtFontWarning(QString()));
    QVERIFY(!IsBenignQtFontWarning(QStringLiteral("Some unrelated Qt warning")));
    // Match is case sensitive, mirroring the exact text Qt emits.
    QVERIFY(!IsBenignQtFontWarning(QStringLiteral("opentype support missing for")));
}

void QtMessageFilterTests::formatQtMessage_preservesCategoryAndLocation()
{
    const QMessageLogContext default_ctx{nullptr, 0, nullptr, "default"};
    QCOMPARE(qml::logging::FormatQtMessage(default_ctx, QStringLiteral("plain")), QStringLiteral("plain"));

    const QMessageLogContext category_ctx{nullptr, 0, nullptr, "bitcoin.qml.startup"};
    QCOMPARE(qml::logging::FormatQtMessage(category_ctx, QStringLiteral("ready")),
             QStringLiteral("bitcoin.qml.startup: ready"));

    const QMessageLogContext file_ctx{"qrc:/qml/pages/Main.qml", 42, nullptr, "default"};
    QCOMPARE(qml::logging::FormatQtMessage(file_ctx, QStringLiteral("TypeError: bad")),
             QStringLiteral("qrc:/qml/pages/Main.qml:42: TypeError: bad"));

    const QMessageLogContext file_no_line_ctx{"qrc:/qml/pages/Main.qml", 0, nullptr, "qml"};
    QCOMPARE(qml::logging::FormatQtMessage(file_no_line_ctx, QStringLiteral("warning")),
             QStringLiteral("qml: qrc:/qml/pages/Main.qml: warning"));

    QCOMPARE(qml::logging::FormatQtMessage(file_ctx, QStringLiteral("qrc:/qml/pages/Main.qml:42: already included")),
             QStringLiteral("qrc:/qml/pages/Main.qml:42: already included"));
}

void QtMessageFilterTests::shouldForwardToSystemLog_filtersBySeverity()
{
    QVERIFY(!qml::logging::ShouldForwardToSystemLog(QtDebugMsg, QStringLiteral("debug")));
    QVERIFY(!qml::logging::ShouldForwardToSystemLog(QtInfoMsg, QStringLiteral("info")));
    QVERIFY(!qml::logging::ShouldForwardToSystemLog(
        QtWarningMsg, QStringLiteral("OpenType support missing for \"BitcoinCoreSans\", script 18")));
    QVERIFY(qml::logging::ShouldForwardToSystemLog(QtWarningMsg, QStringLiteral("real warning")));
    QVERIFY(qml::logging::ShouldForwardToSystemLog(QtCriticalMsg, QStringLiteral("critical error")));
    QVERIFY(qml::logging::ShouldForwardToSystemLog(QtFatalMsg, QStringLiteral("fatal error")));
}

void QtMessageFilterTests::routeQtMessage_debugRespectsQtCategoryAndSkipsSystemLog()
{
    LogCapture capture;
    const QMessageLogContext ctx{nullptr, 0, nullptr, "default"};

    LogInstance().DisableCategory(BCLog::QT);
    qml::logging::RouteQtMessage(QtDebugMsg, ctx, QStringLiteral("hidden debug"), capture.sink());
    QVERIFY(capture.core_lines.empty());
    QVERIFY(capture.system_lines.empty());

    LogInstance().EnableCategory(BCLog::QT);
    qml::logging::RouteQtMessage(QtDebugMsg, ctx, QStringLiteral("visible debug"), capture.sink());
    QCOMPARE(capture.core_lines.size(), std::size_t{1});
    QVERIFY(capture.core_lines.front().find("[qt]") != std::string::npos);
    QVERIFY(capture.core_lines.front().find("GUI: visible debug") != std::string::npos);
    QVERIFY(capture.system_lines.empty());
}

void QtMessageFilterTests::routeQtMessage_benignFontWarningStaysDebugAndSkipsSystemLog()
{
    LogCapture capture;
    const QMessageLogContext ctx{nullptr, 0, nullptr, "qt.text.font"};
    const QString msg{QStringLiteral("OpenType support missing for \"BitcoinCoreSans\", script 18")};

    LogInstance().DisableCategory(BCLog::QT);
    qml::logging::RouteQtMessage(QtWarningMsg, ctx, msg, capture.sink());
    QVERIFY(capture.core_lines.empty());
    QVERIFY(capture.system_lines.empty());

    LogInstance().EnableCategory(BCLog::QT);
    qml::logging::RouteQtMessage(QtWarningMsg, ctx, msg, capture.sink());
    QCOMPARE(capture.core_lines.size(), std::size_t{1});
    QVERIFY(capture.core_lines.front().find("[qt]") != std::string::npos);
    QVERIFY(capture.core_lines.front().find("[warning]") == std::string::npos);
    QVERIFY(capture.core_lines.front().find("qt.text.font: OpenType support missing for") != std::string::npos);
    QVERIFY(capture.system_lines.empty());
}

void QtMessageFilterTests::routeQtMessage_infoLogsCoreOnly()
{
    LogCapture capture;
    const QMessageLogContext ctx{nullptr, 0, nullptr, "default"};

    qml::logging::RouteQtMessage(QtInfoMsg, ctx, QStringLiteral("info message"), capture.sink());
    QCOMPARE(capture.core_lines.size(), std::size_t{1});
    QVERIFY(capture.core_lines.front().find("GUI: info message") != std::string::npos);
    QVERIFY(capture.core_lines.front().find("[warning]") == std::string::npos);
    QVERIFY(capture.core_lines.front().find("[error]") == std::string::npos);
    QVERIFY(capture.system_lines.empty());
}

void QtMessageFilterTests::routeQtMessage_warningAndErrorsRouteToCoreAndSystemLog()
{
    LogCapture capture;
    const QMessageLogContext warn_ctx{"qrc:/qml/pages/Main.qml", 12, nullptr, "qml"};
    qml::logging::RouteQtMessage(QtWarningMsg, warn_ctx, QStringLiteral("binding warning"), capture.sink());
    QCOMPARE(capture.core_lines.size(), std::size_t{1});
    QVERIFY(capture.core_lines.front().find("[warning] GUI: qml: qrc:/qml/pages/Main.qml:12: binding warning") != std::string::npos);
    QCOMPARE(capture.system_lines.size(), std::size_t{1});
    QCOMPARE(capture.system_lines.front().type, QtWarningMsg);
    QCOMPARE(capture.system_lines.front().message, QStringLiteral("qml: qrc:/qml/pages/Main.qml:12: binding warning"));

    capture.clear();
    const QMessageLogContext crit_ctx{nullptr, 0, nullptr, "default"};
    qml::logging::RouteQtMessage(QtCriticalMsg, crit_ctx, QStringLiteral("critical failure"), capture.sink());
    QCOMPARE(capture.core_lines.size(), std::size_t{1});
    QVERIFY(capture.core_lines.front().find("[error] GUI: critical failure") != std::string::npos);
    QCOMPARE(capture.system_lines.size(), std::size_t{1});
    QCOMPARE(capture.system_lines.front().type, QtCriticalMsg);
    QCOMPARE(capture.system_lines.front().message, QStringLiteral("critical failure"));

    capture.clear();
    qml::logging::RouteQtMessage(QtFatalMsg, crit_ctx, QStringLiteral("fatal failure"), capture.sink());
    QCOMPARE(capture.core_lines.size(), std::size_t{1});
    QVERIFY(capture.core_lines.front().find("[error] GUI: fatal failure") != std::string::npos);
    QCOMPARE(capture.system_lines.size(), std::size_t{1});
    QCOMPARE(capture.system_lines.front().type, QtFatalMsg);
    QCOMPARE(capture.system_lines.front().message, QStringLiteral("fatal failure"));
}

void QtMessageFilterTests::directCoreLogs_neverInvokeSystemLogSink()
{
    LogCapture capture;
    LogWarning("core warning only\n");
    LogError("core error only\n");

    QCOMPARE(capture.core_lines.size(), std::size_t{2});
    QVERIFY(capture.core_lines.at(0).find("[warning] core warning only") != std::string::npos);
    QVERIFY(capture.core_lines.at(1).find("[error] core error only") != std::string::npos);
    QVERIFY(capture.system_lines.empty());
}

#ifdef BITCOINQML_NO_TEST_MAIN
#include <test/qt_test_registry.h>
BITCOINQML_REGISTER_QT_TEST(QtMessageFilterTests)
#else
QTEST_MAIN(QtMessageFilterTests)
#endif
#include "test_qtmessagefilter.moc"
