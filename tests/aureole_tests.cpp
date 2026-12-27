#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QtTest>

#include "backend.h"
#include "theme.h"
#include "translator.h"

namespace {

// Helpers for the screen-time fixtures.
QString dayPath(const QString &stateDir, const QDate &date) {
    return stateDir + "/days/" + date.toString("yyyy-MM-dd") + ".jsonl";
}

qint64 atMs(const QDate &date, int hour, int minute, int second = 0) {
    return QDateTime(date, QTime(hour, minute, second)).toMSecsSinceEpoch();
}

void appendSpan(const QString &stateDir, const QDate &date, const QString &app, qint64 startMs, qint64 endMs,
                const QString &site = QString()) {
    QDir().mkpath(stateDir + "/days");
    QFile file(dayPath(stateDir, date));
    if (!file.open(QIODevice::WriteOnly | QIODevice::Append))
        return;
    QJsonObject object{{"app", app}, {"s", double(startMs)}, {"e", double(endMs)}};
    if (!site.isEmpty())
        object.insert("site", site);
    file.write(QJsonDocument(object).toJson(QJsonDocument::Compact) + "\n");
}

void writeLive(const QString &stateDir, bool active, const QString &app, qint64 startMs, qint64 updatedMs,
               bool idle = false, const QString &site = QString(), bool extension = false) {
    QDir().mkpath(stateDir);
    QFile file(stateDir + "/live.json");
    if (!file.open(QIODevice::WriteOnly))
        return;
    QJsonObject object{{"active", active}, {"app", app}, {"idle", idle},
                       {"start", double(startMs)}, {"updated", double(updatedMs)}};
    if (!site.isEmpty())
        object.insert("site", site);
    if (extension)
        object.insert("extension", true);
    file.write(QJsonDocument(object).toJson(QJsonDocument::Compact));
}

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

} // namespace

class AureoleTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() {
        QQuickStyle::setStyle("Material");
        // The machine's own site rules must not change what the tests see.
        qputenv("GNOMON_SITE_RULES", "/nonexistent/sites.json");
    }

    void budgetDefaultsToEightHoursAndPersists() {
        QTemporaryDir config;
        QCOMPARE(aureole::readBudgetSeconds(config.path()), qint64(8 * 3600));
        QVERIFY(aureole::writeBudgetSeconds(config.path(), 450 * 60));
        QCOMPARE(aureole::readBudgetSeconds(config.path()), qint64(450 * 60));
        // Out-of-range values clamp to fifteen minutes and a full day.
        QVERIFY(aureole::writeBudgetSeconds(config.path(), 1));
        QCOMPARE(aureole::readBudgetSeconds(config.path()), qint64(15 * 60));
        QVERIFY(aureole::writeBudgetSeconds(config.path(), 100000));
        QCOMPARE(aureole::readBudgetSeconds(config.path()), qint64(24 * 3600));
    }

    void summaryCountsSpansAndLiveFocus() {
        QTemporaryDir state;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "foot", atMs(today, 9, 0), atMs(today, 9, 30));
        appendSpan(state.path(), today, "slack", atMs(today, 9, 30), atMs(today, 9, 45));
        appendSpan(state.path(), today, "foot", atMs(today, 10, 0), atMs(today, 10, 10));
        appendSpan(state.path(), today, "brave-web.whatsapp.com__-Default", atMs(today, 10, 10), atMs(today, 10, 20));
        appendSpan(state.path(), today, "brave-browser", atMs(today, 10, 20), atMs(today, 10, 25));
        const qint64 now = atMs(today, 12, 0);
        writeLive(state.path(), true, "slack", atMs(today, 11, 58), now);

        const aureole::Summary summary = aureole::buildSummary(state.path(), today, now);
        QCOMPARE(summary.todaySeconds, qint64(4200 + 120));
        QVERIFY(summary.trackerOnline);
        QVERIFY(summary.liveActive);
        QCOMPARE(summary.liveApp, QString("slack"));
        QCOMPARE(summary.liveElapsedSec, qint64(120));
        QCOMPARE(summary.totalAppCount, 4);
        QCOMPARE(summary.apps.first().name, QString("Foot"));
        QCOMPARE(summary.apps.first().category, QString("Code"));
        const QString whatsappKey = "brave-web.whatsapp.com__-Default";
        QVERIFY(summary.apps.first().id != whatsappKey);
        bool foundWhatsApp = false;
        for (const auto &app : summary.apps)
            if (app.name == "WhatsApp" && app.category == "Comms")
                foundWhatsApp = true;
        QVERIFY(foundWhatsApp);
        QCOMPARE(summary.peakHour, 9);
        QCOMPARE(summary.longestSessionSec, qint64(1800));
        QCOMPARE(summary.deepSeconds, qint64(1800));
        QCOMPARE(summary.deepBlockSec, qint64(1800));
        QVERIFY(summary.switches >= 4);
        QVERIFY(summary.focusScore > 0 && summary.focusScore <= 100);
        QCOMPARE(summary.topCategoryKey, QString("Code"));
        QVERIFY(summary.topCategoryShare > 0.5 && summary.topCategoryShare < 0.6);
        QCOMPARE(summary.week.size(), 7);
        QCOMPARE(summary.week.last().date, today);
        QCOMPARE(summary.week.last().seconds, summary.todaySeconds);
    }

    void sitesBreakDownBrowserTimeAndSuggestExtension() {
        QTemporaryDir state;
        QTemporaryDir config;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "brave-browser", atMs(today, 9, 0), atMs(today, 9, 10), "github.com");
        appendSpan(state.path(), today, "brave-browser", atMs(today, 9, 10), atMs(today, 9, 15));
        appendSpan(state.path(), today, "brave-browser", atMs(today, 9, 15), atMs(today, 9, 25), "youtube.com");
        appendSpan(state.path(), today, "foot", atMs(today, 9, 25), atMs(today, 9, 35));
        const qint64 now = atMs(today, 12, 0);
        writeLive(state.path(), true, "brave-browser", atMs(today, 11, 58), now, false, "chatgpt.com", true);
        const aureole::Summary summary = aureole::buildSummary(state.path(), today, now);
        QVERIFY(summary.extensionSeen);
        QCOMPARE(summary.liveSite, QString("chatgpt.com"));
        QCOMPARE(summary.sites.size(), 3);
        bool githubFound = false;
        bool chatFound = false;
        for (const auto &site : summary.sites) {
            if (site.host == "github.com") {
                githubFound = true;
                QCOMPARE(site.category, QString("Code"));
                QCOMPARE(site.seconds, qint64(600));
            } else if (site.host == "chatgpt.com") {
                chatFound = true;
                QCOMPARE(site.app, QString("brave-browser"));
                QCOMPARE(site.category, QString("Work"));
                QCOMPARE(site.seconds, qint64(120));
            }
        }
        QVERIFY(githubFound);
        QVERIFY(chatFound);
        QCOMPARE(aureole::categoryForSite("youtube.com"), QString("Media"));
        QCOMPARE(aureole::categoryForSite("claude.ai"), QString("Work"));
        QCOMPARE(aureole::categoryForApp("claude-desktop"), QString("Work"));
        QCOMPARE(aureole::appDisplayName("claude-desktop"), QString("Claude"));
        QVERIFY(aureole::isBrowserApp("brave-browser"));
        QVERIFY(!aureole::isBrowserApp("brave-web.whatsapp.com__-Default"));

        Backend backend(state.path(), config.path(), now);
        QCOMPARE(backend.sitesFor("brave-browser").size(), 3);
        QCOMPARE(backend.sitesFor("foot").size(), 0);
        QVERIFY(backend.extensionSeen());
        QVERIFY(backend.isBrowserApp("brave-browser"));
        const QJsonObject json = QJsonDocument::fromJson(backend.exportJson().toUtf8()).object();
        QCOMPARE(json.value("liveSite").toString(), QString("chatgpt.com"));
        QVERIFY(json.value("extensionSeen").toBool());
        QCOMPARE(json.value("sites").toArray().size(), 3);
    }

    void windowShowsWebsWhenBrowserSelectedAndHintsExtension() {
        QTemporaryDir state;
        QTemporaryDir config;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "brave-browser", atMs(today, 9, 0), atMs(today, 9, 20), "github.com");
        const qint64 now = atMs(today, 12, 0);
        writeLive(state.path(), false, "", 0, now);

        QTemporaryDir dir;
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(state.path(), config.path(), now);
        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        auto *hint = item(window->contentItem(), "extensionHint");
        QVERIFY(hint);
        QVERIFY(hint->isVisible());
        auto *card = item(window->contentItem(), "appsCard");
        QVERIFY(card);
        QVERIFY(!card->property("showingSites").toBool());
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(card->property("showingSites").toBool());
        QCOMPARE(card->property("sites").toList().size(), 1);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }

    void screenRunJoinsGapsUnderFiveMinutes() {
        QTemporaryDir state;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "foot", atMs(today, 10, 0), atMs(today, 10, 24));
        appendSpan(state.path(), today, "foot", atMs(today, 10, 30), atMs(today, 10, 57));
        const qint64 now = atMs(today, 12, 0);
        writeLive(state.path(), true, "slack", atMs(today, 11, 0), now);
        const aureole::Summary summary = aureole::buildSummary(state.path(), today, now);
        QVERIFY(summary.liveActive);
        // The live hour plus the 10:30 block (3 minutes away) form one run;
        // the 10:00 block sits six minutes earlier and starts a new one.
        QCOMPARE(summary.screenRunSec, qint64(5400));
    }

    void staleLiveStateReportsOffline() {
        QTemporaryDir state;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "foot", atMs(today, 9, 0), atMs(today, 9, 30));
        const qint64 now = atMs(today, 12, 0);
        writeLive(state.path(), true, "slack", atMs(today, 11, 0), now - 20000);
        const aureole::Summary summary = aureole::buildSummary(state.path(), today, now);
        QVERIFY(!summary.trackerOnline);
        QVERIFY(!summary.liveActive);
        QCOMPARE(summary.todaySeconds, qint64(1800));
        QCOMPARE(summary.screenRunSec, qint64(0));
    }

    void weekAndBaselineComeFromPastDays() {
        QTemporaryDir state;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today.addDays(-3), "foot", atMs(today.addDays(-3), 9, 0),
                   atMs(today.addDays(-3), 11, 0));
        appendSpan(state.path(), today.addDays(-1), "foot", atMs(today.addDays(-1), 9, 0),
                   atMs(today.addDays(-1), 10, 0));
        appendSpan(state.path(), today, "slack", atMs(today, 9, 0), atMs(today, 9, 30));
        const qint64 now = atMs(today, 12, 0);
        const aureole::Summary summary = aureole::buildSummary(state.path(), today, now);
        QCOMPARE(summary.week.at(3).seconds, qint64(7200));
        QCOMPARE(summary.week.at(5).seconds, qint64(3600));
        QCOMPARE(summary.week.at(6).seconds, qint64(1800));
        QCOMPARE(summary.baselineDays, 2);
        QCOMPARE(summary.baselineAvgSeconds, qint64(5400));

        QTemporaryDir config;
        const QJsonObject json = aureole::summaryJson(summary, 8 * 3600);
        QCOMPARE(json.value("todaySeconds").toInt(), 1800);
        QCOMPARE(json.value("budgetRemainingSeconds").toInt(), 8 * 3600 - 1800);
        QCOMPARE(json.value("baselineDays").toInt(), 2);
        QCOMPARE(json.value("focusScore").toInt(), summary.focusScore);
    }

    void pastDaysAreReadAgainWhenTheirFileChanges() {
        QTemporaryDir state;
        const QDate today(2026, 1, 15);
        const QDate past = today.addDays(-2);
        const qint64 now = atMs(today, 12, 0);
        QCOMPARE(aureole::buildSummary(state.path(), today, now).week.at(4).seconds, qint64(0));
        appendSpan(state.path(), past, "foot", atMs(past, 9, 0), atMs(past, 10, 0));
        QCOMPARE(aureole::buildSummary(state.path(), today, now).week.at(4).seconds, qint64(3600));
        appendSpan(state.path(), past, "foot", atMs(past, 11, 0), atMs(past, 12, 0));
        QCOMPARE(aureole::buildSummary(state.path(), today, now).week.at(4).seconds, qint64(7200));
        QVERIFY(QFile::remove(dayPath(state.path(), past)));
        QCOMPARE(aureole::buildSummary(state.path(), today, now).week.at(4).seconds, qint64(0));
    }

    void budgetLineSaysHowFarOver() {
        QCOMPARE(aureole::budgetLine(8 * 3600, 3 * 3600), QString("5h 0m left of 8h 0m"));
        QCOMPARE(aureole::budgetLine(8 * 3600, 8 * 3600), QString("0s left of 8h 0m"));
        QCOMPARE(aureole::budgetLine(8 * 3600, 9 * 3600 + 300), QString("1h 5m over 8h 0m"));
    }

    void siteRulesFileExtendsTheTable() {
        QTemporaryDir rules;
        const QString path = rules.path() + "/sites.json";
        QVERIFY(write(path, R"({"example.com": "Work", "chat.example.com": "Comms", "bad.example": "Nope"})"));
        const QByteArray before = qgetenv("GNOMON_SITE_RULES");
        qputenv("GNOMON_SITE_RULES", path.toUtf8());
        const QString sub = aureole::categoryForSite("docs.example.com");
        const QString chat = aureole::categoryForSite("chat.example.com");
        const QString bad = aureole::categoryForSite("bad.example");
        qputenv("GNOMON_SITE_RULES", before);
        QCOMPARE(sub, QString("Work"));
        QCOMPARE(chat, QString("Comms"));
        QCOMPARE(bad, QString("Web"));
    }

    void hiddenWindowRestsAndCatchesUp() {
        QTemporaryDir state;
        QTemporaryDir config;
        const QDate today(2026, 1, 15);
        Backend backend(state.path(), config.path(), atMs(today, 12, 0));
        backend.setAwake(false);
        appendSpan(state.path(), today, "foot", atMs(today, 9, 0), atMs(today, 9, 30));
        backend.refresh();
        QCOMPARE(backend.todaySeconds(), qint64(0));
        backend.setAwake(true);
        QCOMPARE(backend.todaySeconds(), qint64(1800));
    }

    void backendBudgetAndExportWork() {
        QTemporaryDir state;
        QTemporaryDir config;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "foot", atMs(today, 9, 0), atMs(today, 9, 30));
        const qint64 now = atMs(today, 12, 0);
        Backend backend(state.path(), config.path(), now);
        QCOMPARE(backend.budgetSeconds(), qint64(8 * 3600));
        QVERIFY(backend.setBudgetMinutes(450));
        QCOMPARE(backend.budgetSeconds(), qint64(450 * 60));
        QCOMPARE(backend.todaySeconds(), qint64(1800));
        QVERIFY(backend.adjustBudgetMinutes(30));
        QCOMPARE(backend.budgetSeconds(), qint64(480 * 60));

        const QJsonDocument document = QJsonDocument::fromJson(backend.exportJson().toUtf8());
        QVERIFY(document.isObject());
        QCOMPARE(document.object().value("todaySeconds").toInt(), 1800);
        QCOMPARE(document.object().value("budgetSeconds").toInt(), 480 * 60);
        QCOMPARE(document.object().value("apps").toArray().size(), 1);

        // A second backend pointed at the same config sees the saved budget.
        Backend again(state.path(), config.path(), now);
        QCOMPARE(again.budgetSeconds(), qint64(480 * 60));
    }

    void themeFallsBack() {
        QTemporaryDir dir;
        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#FFD60A"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void canvasShadowsStayOutForPerformance() {
        // Canvas shadowBlur compiles a CPU box blur in QQuickContext2D::flush
        // on the GUI thread and can freeze the window on expose. Glows are
        // layered strokes and gradients instead.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        const QFileInfoList files = QDir(sources).entryInfoList({"*.qml"}, QDir::Files);
        QVERIFY(!files.isEmpty());
        for (const QFileInfo &file : files) {
            QFile source(file.filePath());
            QVERIFY(source.open(QIODevice::ReadOnly));
            const QString code = QString::fromUtf8(source.readAll());
            QVERIFY2(!code.contains("shadowBlur"), qPrintable(file.fileName() + " uses Canvas shadowBlur"));
        }
    }

    void pluginTextIsPlainAndTranslated() {
        // The plugin runs inside the shell: app names must never become markup.
        const QDir plugin(QFileInfo(QFINDTESTDATA("../omarchy-plugin/Card.qml")).absolutePath());
        static const QRegularExpression text("\\bText \\{\\s*(\\S+ \\S+)");
        QString code;
        for (const QFileInfo &file : plugin.entryInfoList({"*.qml"}, QDir::Files)) {
            QFile source(file.filePath());
            QVERIFY(source.open(QIODevice::ReadOnly));
            code += QString::fromUtf8(source.readAll());
        }
        int texts = 0;
        for (auto it = text.globalMatch(code); it.hasNext(); ++texts)
            QCOMPARE(it.next().captured(1), QString("textFormat: Text.PlainText"));
        QVERIFY(texts > 0);

        const QJsonObject english = readCatalog(plugin.filePath("i18n/en.json"));
        QVERIFY(!english.isEmpty());
        for (const QFileInfo &file : QDir(plugin.filePath("i18n")).entryInfoList({"*.json"}, QDir::Files)) {
            const QJsonObject catalog = readCatalog(file.filePath());
            QCOMPARE(catalog.keys(), english.keys());
            for (const QString &key : english.keys())
                QCOMPARE(placeholders(catalog.value(key).toString()), placeholders(english.value(key).toString()));
        }
    }

    void windowLoadsAndAnswersTheKeyboard() {
        QTemporaryDir state;
        QTemporaryDir config;
        const QDate today(2026, 1, 15);
        appendSpan(state.path(), today, "foot", atMs(today, 9, 0), atMs(today, 9, 30));
        appendSpan(state.path(), today, "slack", atMs(today, 9, 30), atMs(today, 9, 45));
        const qint64 now = atMs(today, 12, 0);
        writeLive(state.path(), true, "slack", atMs(today, 11, 58), now);

        QTemporaryDir dir;
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(state.path(), config.path(), now);

        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        auto *nowTitle = item(window->contentItem(), "nowTitle");
        QVERIFY(nowTitle);
        QCOMPARE(nowTitle->property("text").toString(), QString("Slack"));
        auto *clock = item(window->contentItem(), "currentClock");
        QVERIFY(clock);
        QCOMPARE(clock->property("text").toString(), QString("00:02:00"));
        auto *budget = item(window->contentItem(), "budgetHeadline");
        QVERIFY(budget);
        QVERIFY(budget->property("text").toString().contains("left"));
        auto *wheel = item(window->contentItem(), "wheel");
        QVERIFY(wheel);

        // Down chooses the first app on the wheel; Escape clears it.
        QTest::keyClick(window, Qt::Key_Down);
        QCOMPARE(wheel->property("selectedName").toString(), QString("Foot"));
        QTest::keyClick(window, Qt::Key_Escape);
        QCOMPARE(wheel->property("selectedName").toString(), QString(""));

        // Space isolates the wheel; Space brings the dashboard back.
        QTest::keyClick(window, Qt::Key_Space);
        QVERIFY(window->property("zen").toBool());
        QTest::keyClick(window, Qt::Key_Space);
        QVERIFY(!window->property("zen").toBool());

        // B opens the budget dialog; Escape dismisses it.
        auto *budgetDialog = window->findChild<QObject *>("budgetDialog");
        QVERIFY(budgetDialog);
        QTest::keyClick(window, 'B');
        QTRY_VERIFY(budgetDialog->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!budgetDialog->property("visible").toBool());

        // The shortcut sheet opens with ? and closes with Escape.
        auto *help = window->findChild<QObject *>("help");
        QVERIFY(help);
        QTest::keyClick(window, '?');
        QTRY_VERIFY(help->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }
};

QTEST_MAIN(AureoleTests)
#include "aureole_tests.moc"
