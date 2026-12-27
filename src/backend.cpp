#include "backend.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QSet>

Backend::Backend(const QString &stateDir, const QString &configDir, qint64 fixedNowMs, QObject *parent)
    : QObject(parent),
      m_stateDir(stateDir.isEmpty() ? aureole::defaultStateDir() : stateDir),
      m_configDir(configDir.isEmpty() ? aureole::defaultConfigDir() : configDir),
      m_fixedNowMs(fixedNowMs) {
    if (m_fixedNowMs <= 0) {
        bool ok = false;
        const qint64 fromEnv = qEnvironmentVariable("GNOMON_NOW_MS").toLongLong(&ok);
        if (ok && fromEnv > 0)
            m_fixedNowMs = fromEnv;
    }
    m_budgetSeconds = aureole::readBudgetSeconds(m_configDir);

    m_debounce.setSingleShot(true);
    m_debounce.setInterval(120);
    connect(&m_debounce, &QTimer::timeout, this, &Backend::reload);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_debounce.start(); });
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_debounce.start(); });

    m_tick.setInterval(1000);
    connect(&m_tick, &QTimer::timeout, this, &Backend::rebuild);

    m_midnight.setSingleShot(true);
    connect(&m_midnight, &QTimer::timeout, this, &Backend::reload);

    reload();
}

Backend::~Backend() = default;

qint64 Backend::clockMs() const {
    return m_fixedNowMs > 0 ? m_fixedNowMs : QDateTime::currentMSecsSinceEpoch();
}

QVariantList Backend::sitesFor(const QString &appId) const {
    QVariantList rows;
    for (const QVariant &value : m_sites) {
        const QVariantMap site = value.toMap();
        if (site.value("app").toString() == appId)
            rows.append(site);
    }
    return rows;
}

bool Backend::isBrowserApp(const QString &appId) const {
    return aureole::isBrowserApp(appId);
}

QString Backend::exportJson() const {
    const qint64 nowMs = clockMs();
    const QDate today = QDateTime::fromMSecsSinceEpoch(nowMs).date();
    const aureole::Summary fresh = aureole::buildSummary(m_stateDir, today, nowMs);
    return QString::fromUtf8(
        QJsonDocument(aureole::summaryJson(fresh, m_budgetSeconds)).toJson(QJsonDocument::Compact));
}

bool Backend::setBudgetMinutes(int minutes) {
    const qint64 seconds = qBound(15, minutes, 24 * 60) * 60LL;
    if (!aureole::writeBudgetSeconds(m_configDir, seconds)) {
        m_configError = "Could not write config.json";
        emit changed();
        return false;
    }
    m_configError.clear();
    m_budgetSeconds = aureole::readBudgetSeconds(m_configDir);
    rebuild();
    return true;
}

bool Backend::adjustBudgetMinutes(int deltaMinutes) {
    const int current = static_cast<int>(m_budgetSeconds / 60);
    return setBudgetMinutes(qBound(15, current + deltaMinutes, 24 * 60));
}

void Backend::setAwake(bool awake) {
    if (m_awake == awake)
        return;
    m_awake = awake;
    if (m_awake)
        reload();
    else
        m_tick.stop();
    emit awakeChanged();
}

void Backend::reload() {
    // Waking reloads everything, so nothing is lost by resting.
    if (!m_awake)
        return;
    rebuild();
    armWatcher();
    scheduleMidnight();
}

void Backend::rebuild() {
    const qint64 nowMs = clockMs();
    const QDate today = QDateTime::fromMSecsSinceEpoch(nowMs).date();
    m_summary = aureole::buildSummary(m_stateDir, today, nowMs);

    m_apps.clear();
    const int totalApps = m_summary.apps.size();
    const int listed = qMin(6, totalApps);
    for (int i = 0; i < listed; ++i) {
        const aureole::AppSlice &app = m_summary.apps.at(i);
        m_apps.append(QVariantMap{{"id", app.id},
                                  {"name", app.name},
                                  {"categoryKey", app.category},
                                  {"seconds", app.seconds},
                                  {"colorIndex", app.colorIndex}});
    }
    if (totalApps > listed) {
        m_apps.append(QVariantMap{{"id", "__other"},
                                  {"name", "Other apps"},
                                  {"categoryKey", "Other"},
                                  {"seconds", m_summary.otherSeconds},
                                  {"colorIndex", 7}});
    }

    m_sites.clear();
    for (const aureole::SiteSlice &site : m_summary.sites) {
        m_sites.append(QVariantMap{{"app", site.app},
                                   {"host", site.host},
                                   {"name", site.host},
                                   {"categoryKey", site.category},
                                   {"seconds", site.seconds},
                                   {"colorIndex", site.colorIndex}});
    }

    m_categories.clear();
    for (const aureole::CategorySlice &category : m_summary.categories) {
        m_categories.append(QVariantMap{{"key", category.key},
                                        {"seconds", category.seconds},
                                        {"colorIndex", category.colorIndex}});
    }

    m_week.clear();
    for (const aureole::DaySlice &day : m_summary.week) {
        const qint64 atMs = QDateTime(day.date, QTime(0, 0)).toMSecsSinceEpoch();
        m_week.append(QVariantMap{{"atMs", atMs},
                                  {"seconds", day.seconds},
                                  {"isToday", day.date == m_summary.today}});
    }

    m_timeline.clear();
    const qint64 dayStart = QDateTime(m_summary.today, QTime(0, 0)).toMSecsSinceEpoch();
    const double dayMs = 86400000.0;
    for (const aureole::Span &span : m_summary.todaySpans) {
        const double startFrac = qBound(0.0, (span.startMs - dayStart) / dayMs, 1.0);
        const double endFrac = qBound(startFrac, (span.endMs - dayStart) / dayMs, 1.0);
        if (endFrac <= startFrac)
            continue;
        m_timeline.append(QVariantMap{{"app", span.app},
                                      {"site", span.site},
                                      {"name", aureole::appDisplayName(span.app)},
                                      {"categoryKey", aureole::categoryForSpan(span.app, span.site)},
                                      {"seconds", (span.endMs - span.startMs) / 1000},
                                      {"colorIndex", aureole::appColorIndex(span.app)},
                                      {"startFrac", startFrac},
                                      {"endFrac", endFrac},
                                      {"startMs", span.startMs},
                                      {"endMs", span.endMs},
                                      {"isLive", span.live}});
    }

    m_hourly.clear();
    for (const qint64 seconds : m_summary.hourlySeconds)
        m_hourly.append(seconds);

    m_currentAppName = m_summary.liveActive ? aureole::appDisplayName(m_summary.liveApp) : QString();
    m_currentCategoryKey = m_summary.liveActive
                               ? aureole::categoryForSpan(m_summary.liveApp, m_summary.liveSite)
                               : QString();
    m_liveSite = m_summary.liveActive ? m_summary.liveSite : QString();

    if (m_fixedNowMs <= 0) {
        if (m_awake && m_summary.liveActive && !m_tick.isActive())
            m_tick.start();
        else if (!m_summary.liveActive && m_tick.isActive())
            m_tick.stop();
    }

    emit changed();
}

void Backend::armWatcher() {
    const QStringList watched = m_watcher.files() + m_watcher.directories();
    if (!watched.isEmpty())
        m_watcher.removePaths(watched);

    QString ancestor = m_stateDir;
    while (!QFileInfo::exists(ancestor) && ancestor != "/")
        ancestor = QFileInfo(ancestor).absolutePath();

    const QStringList candidates{ancestor,
                                 m_stateDir,
                                 QDir(m_stateDir).filePath("days"),
                                 QDir(m_stateDir).filePath("live.json"),
                                 aureole::dayFile(m_stateDir, m_summary.today)};
    QStringList unique;
    for (const QString &path : candidates) {
        if (!path.isEmpty() && QFileInfo::exists(path) && !unique.contains(path))
            unique.append(path);
    }
    if (!unique.isEmpty())
        m_watcher.addPaths(unique);
}

void Backend::scheduleMidnight() {
    if (m_midnight.isActive())
        m_midnight.stop();
    const QDateTime now = QDateTime::currentDateTime();
    const QDateTime midnight(now.date().addDays(1), QTime(0, 0));
    const qint64 ms = qMax<qint64>(1000, midnight.toMSecsSinceEpoch() - now.toMSecsSinceEpoch() + 1000);
    m_midnight.start(static_cast<int>(qMin<qint64>(ms, 86400000)));
}
