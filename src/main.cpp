// aureole — screen time turned into a living sky of attention.

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeySequence>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

#include "backend.h"
#include "store.h"
#include "theme.h"
#include "translator.h"

namespace {

constexpr const char *kVersion = "0.1.0";

void printUsage() {
    std::fputs("aureole: screen time turned into a living sky of attention.\n"
               "\n"
               "Usage:\n"
               "  aureole                    open the observatory\n"
               "  aureole open               open the observatory\n"
               "  aureole summary [--json]   show today's attention summary\n"
               "  aureole export [--json]    the same summary for agents\n"
               "  aureole --help | --version\n"
               "\n"
               "It reads the focused-app spans written by gnomon's tracker under\n"
               "~/.local/state/gnomon (GNOMON_STATE_DIR overrides). No window titles\n"
               "or paths are stored or read: only the focused application, its site\n"
               "when the browser extension is installed, and its span.\n",
               stdout);
}

using aureole::formatDuration;

int runSummary(bool json) {
    const QString stateDir = aureole::defaultStateDir();
    const QString configDir = aureole::defaultConfigDir();
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    const QDate today = QDateTime::fromMSecsSinceEpoch(nowMs).date();
    const aureole::Summary summary = aureole::buildSummary(stateDir, today, nowMs);
    const qint64 budget = aureole::readBudgetSeconds(configDir);
    if (json) {
        const QJsonObject object = aureole::summaryJson(summary, budget);
        std::fputs(QJsonDocument(object).toJson(QJsonDocument::Compact).constData(), stdout);
        std::fputc('\n', stdout);
        return 0;
    }
    std::printf("%s: %s on screen, %d apps\n", summary.today.toString(Qt::ISODate).toUtf8().constData(),
                formatDuration(summary.todaySeconds).toUtf8().constData(), summary.totalAppCount);
    if (summary.liveActive) {
        const QString site = summary.liveSite.isEmpty() ? QString() : " · " + summary.liveSite;
        std::printf("now: %s%s (%s)\n", aureole::appDisplayName(summary.liveApp).toUtf8().constData(),
                    site.toUtf8().constData(), formatDuration(summary.liveElapsedSec).toUtf8().constData());
    }
    else if (!summary.trackerOnline)
        std::fputs("tracker: offline\n", stdout);
    else if (summary.idle)
        std::fputs("tracker: online, away from the screen\n", stdout);
    std::printf("focus: %d/100, deep %s, %d switches (%0.1f/h), longest flow %s\n", summary.focusScore,
                formatDuration(summary.deepSeconds).toUtf8().constData(), summary.switches,
                summary.switchRatePerHour, formatDuration(summary.deepBlockSec).toUtf8().constData());
    std::printf("budget: %s\n", aureole::budgetLine(budget, summary.todaySeconds).toUtf8().constData());
    for (const auto &app : summary.apps)
        std::printf("  %-24s %8s  (%s)\n", app.name.toUtf8().constData(),
                    formatDuration(app.seconds).toUtf8().constData(), app.category.toUtf8().constData());
    if (!summary.sites.isEmpty()) {
        std::fputs("webs:\n", stdout);
        const int shown = qMin(8, static_cast<int>(summary.sites.size()));
        for (int i = 0; i < shown; ++i) {
            const auto &site = summary.sites.at(i);
            std::printf("  %-24s %8s  (%s)\n", site.host.toUtf8().constData(),
                        formatDuration(site.seconds).toUtf8().constData(),
                        site.category.toUtf8().constData());
        }
    }
    if (summary.trackerOnline && !summary.extensionSeen)
        std::fputs("browser extension: not connected (run: gnomon browser install)\n", stdout);
    std::fputs("week:", stdout);
    for (const auto &day : summary.week)
        std::printf(" %s=%s", day.date.toString("ddd").toUtf8().constData(),
                    formatDuration(day.seconds).toUtf8().constData());
    std::fputc('\n', stdout);
    return 0;
}

// The compositor stops exposing a window nobody can see, such as one on another
// workspace. The backend and the animations rest until it is back.
class ExposeWatcher : public QObject {
public:
    explicit ExposeWatcher(Backend *backend) : m_backend(backend) {}

protected:
    bool eventFilter(QObject *watched, QEvent *event) override {
        if (event->type() == QEvent::Expose)
            m_backend->setAwake(static_cast<QWindow *>(watched)->isExposed());
        return false;
    }

private:
    Backend *m_backend;
};

} // namespace

int main(int argc, char *argv[]) {
    QStringList args;
    for (int i = 1; i < argc; ++i)
        args.append(QString::fromLocal8Bit(argv[i]));

    const QString command = args.isEmpty() ? QString("open") : args.first();
    if (command == "--help" || command == "-h" || command == "help") {
        printUsage();
        return 0;
    }
    if (command == "--version" || command == "-v") {
        std::printf("aureole %s\n", kVersion);
        return 0;
    }
    if (command == "summary" || command == "export") {
        QCoreApplication app(argc, argv);
        app.setApplicationName("aureole");
        app.setApplicationVersion(kVersion);
        return runSummary(args.contains("--json"));
    }
    if (command != "open") {
        std::fprintf(stderr, "aureole: unknown command '%s'\n", command.toUtf8().constData());
        printUsage();
        return 2;
    }

    QGuiApplication app(argc, argv);
    app.setApplicationName("aureole");
    app.setApplicationVersion(kVersion);

    // Matches the window to aureole.desktop, so the compositor (Wayland app_id)
    // and the launcher pick up the installed icon. The compiled-in copy covers
    // a run from build/, and needs qt6-svg's icon engine.
    app.setDesktopFileName("aureole");
    app.setWindowIcon(QIcon::fromTheme("aureole", QIcon(":/aureole.svg")));

    QQuickStyle::setStyle("Material");

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Backend backend;

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    ExposeWatcher exposeWatcher(&backend);
    engine.rootObjects().constFirst()->installEventFilter(&exposeWatcher);

    // `omarchy agent look app` runs the app offscreen with these set, to see
    // the window without a display: size it to OMARCHY_LOOK_SIZE when given,
    // press the keys in OMARCHY_LOOK_KEYS through the window's Shortcuts,
    // save it once it has settled, and quit.
    if (const QString shot = qEnvironmentVariable("OMARCHY_LOOK_SCREENSHOT"); !shot.isEmpty()) {
        const QStringList size = qEnvironmentVariable("OMARCHY_LOOK_SIZE").split('x');
        if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()); window && size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        const QStringList keys = qEnvironmentVariable("OMARCHY_LOOK_KEYS").split(' ', Qt::SkipEmptyParts);
        for (int i = 0; i < keys.size(); ++i) {
            QTimer::singleShot(800 + i * 300, &app, [&engine, key = QKeySequence(keys[i])] {
                for (QObject *shortcut : engine.rootObjects().constFirst()->findChildren<QObject *>()) {
                    if (qstrcmp(shortcut->metaObject()->className(), "QQuickShortcut") == 0
                        && shortcut->property("enabled").toBool()
                        && QKeySequence(shortcut->property("sequence").toString()) == key) {
                        QMetaObject::invokeMethod(shortcut, "activated");
                        break;
                    }
                }
            });
        }
        const int delay = qEnvironmentVariableIsSet("OMARCHY_LOOK_DELAY_MS") ? qEnvironmentVariableIntValue("OMARCHY_LOOK_DELAY_MS") : 1500;
        QTimer::singleShot(800 + keys.size() * 300 + delay, &app, [&engine, shot] {
            if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst()))
                window->grabWindow().save(shot);
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
