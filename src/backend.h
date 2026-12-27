#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

#include "store.h"

// Everything the window shows. It reads gnomon's tracker files and turns a day
// into properties and models, rebuilding on file changes and once a second
// while a live span is open so the ring and the timers keep pace. The daily
// budget is the only thing it writes, in its own config file.
class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(qlonglong todaySeconds READ todaySeconds NOTIFY changed)
    Q_PROPERTY(QVariantList apps READ apps NOTIFY changed)
    Q_PROPERTY(QVariantList sites READ sites NOTIFY changed)
    Q_PROPERTY(QVariantList categories READ categories NOTIFY changed)
    Q_PROPERTY(QVariantList week READ week NOTIFY changed)
    Q_PROPERTY(QVariantList timeline READ timeline NOTIFY changed)
    Q_PROPERTY(QVariantList hourly READ hourly NOTIFY changed)
    Q_PROPERTY(bool trackerOnline READ trackerOnline NOTIFY changed)
    Q_PROPERTY(bool idle READ idle NOTIFY changed)
    Q_PROPERTY(bool liveActive READ liveActive NOTIFY changed)
    Q_PROPERTY(QString currentAppId READ currentAppId NOTIFY changed)
    Q_PROPERTY(QString currentApp READ currentApp NOTIFY changed)
    Q_PROPERTY(QString currentAppCategoryKey READ currentAppCategoryKey NOTIFY changed)
    Q_PROPERTY(QString liveSite READ liveSite NOTIFY changed)
    Q_PROPERTY(bool extensionSeen READ extensionSeen NOTIFY changed)
    Q_PROPERTY(qlonglong currentStartMs READ currentStartMs NOTIFY changed)
    Q_PROPERTY(int currentSeconds READ currentSeconds NOTIFY changed)
    Q_PROPERTY(int peakHour READ peakHour NOTIFY changed)
    Q_PROPERTY(qlonglong longestSessionSec READ longestSessionSec NOTIFY changed)
    Q_PROPERTY(qlonglong deepSeconds READ deepSeconds NOTIFY changed)
    Q_PROPERTY(qlonglong deepBlockSec READ deepBlockSec NOTIFY changed)
    Q_PROPERTY(qlonglong screenRunSec READ screenRunSec NOTIFY changed)
    Q_PROPERTY(double switchRatePerHour READ switchRatePerHour NOTIFY changed)
    Q_PROPERTY(int focusScore READ focusScore NOTIFY changed)
    Q_PROPERTY(int switches READ switches NOTIFY changed)
    Q_PROPERTY(int appCount READ appCount NOTIFY changed)
    Q_PROPERTY(qlonglong budgetSeconds READ budgetSeconds NOTIFY changed)
    Q_PROPERTY(qlonglong budgetRemainingSeconds READ budgetRemainingSeconds NOTIFY changed)
    Q_PROPERTY(qlonglong baselineAvgSeconds READ baselineAvgSeconds NOTIFY changed)
    Q_PROPERTY(int baselineDays READ baselineDays NOTIFY changed)
    Q_PROPERTY(QString topCategoryKey READ topCategoryKey NOTIFY changed)
    Q_PROPERTY(double topCategoryShare READ topCategoryShare NOTIFY changed)
    Q_PROPERTY(qlonglong otherSeconds READ otherSeconds NOTIFY changed)
    Q_PROPERTY(bool hasData READ hasData NOTIFY changed)
    Q_PROPERTY(QString configError READ configError NOTIFY changed)
    Q_PROPERTY(bool awake READ awake NOTIFY awakeChanged)

public:
    // fixedNowMs pins "today" and the live span; tests use it for deterministic
    // days, the window passes 0 and follows the wall clock.
    explicit Backend(const QString &stateDir = {}, const QString &configDir = {}, qint64 fixedNowMs = 0,
                     QObject *parent = nullptr);
    ~Backend() override;

    qlonglong todaySeconds() const { return m_summary.todaySeconds; }
    QVariantList apps() const { return m_apps; }
    QVariantList sites() const { return m_sites; }
    QVariantList categories() const { return m_categories; }
    QVariantList week() const { return m_week; }
    QVariantList timeline() const { return m_timeline; }
    QVariantList hourly() const { return m_hourly; }
    bool trackerOnline() const { return m_summary.trackerOnline; }
    bool idle() const { return m_summary.idle; }
    bool liveActive() const { return m_summary.liveActive; }
    QString currentAppId() const { return m_summary.liveActive ? m_summary.liveApp : QString(); }
    QString currentApp() const { return m_currentAppName; }
    QString currentAppCategoryKey() const { return m_currentCategoryKey; }
    QString liveSite() const { return m_liveSite; }
    bool extensionSeen() const { return m_summary.extensionSeen; }
    qlonglong currentStartMs() const { return m_summary.liveStartMs; }
    int currentSeconds() const { return static_cast<int>(m_summary.liveElapsedSec); }
    int peakHour() const { return m_summary.peakHour; }
    qlonglong longestSessionSec() const { return m_summary.longestSessionSec; }
    qlonglong deepSeconds() const { return m_summary.deepSeconds; }
    qlonglong deepBlockSec() const { return m_summary.deepBlockSec; }
    qlonglong screenRunSec() const { return m_summary.screenRunSec; }
    double switchRatePerHour() const { return m_summary.switchRatePerHour; }
    int focusScore() const { return m_summary.focusScore; }
    int switches() const { return m_summary.switches; }
    int appCount() const { return m_summary.totalAppCount; }
    qlonglong budgetSeconds() const { return m_budgetSeconds; }
    qlonglong budgetRemainingSeconds() const { return m_budgetSeconds - m_summary.todaySeconds; }
    qlonglong baselineAvgSeconds() const { return m_summary.baselineAvgSeconds; }
    int baselineDays() const { return m_summary.baselineDays; }
    QString topCategoryKey() const { return m_summary.topCategoryKey; }
    double topCategoryShare() const { return m_summary.topCategoryShare; }
    qlonglong otherSeconds() const { return m_summary.otherSeconds; }
    bool hasData() const { return !m_summary.apps.isEmpty(); }
    QString configError() const { return m_configError; }
    bool awake() const { return m_awake; }
    void setAwake(bool awake);

    Q_INVOKABLE QString exportJson() const;
    Q_INVOKABLE qint64 clockMs() const;
    Q_INVOKABLE QVariantList sitesFor(const QString &appId) const;
    Q_INVOKABLE bool isBrowserApp(const QString &appId) const;
    Q_INVOKABLE void refresh() { reload(); }
    Q_INVOKABLE bool setBudgetMinutes(int minutes);
    Q_INVOKABLE bool adjustBudgetMinutes(int deltaMinutes);

signals:
    void changed();
    void awakeChanged();

private:
    void reload();
    void rebuild();
    void armWatcher();
    void scheduleMidnight();

    QString m_stateDir;
    QString m_configDir;
    qint64 m_fixedNowMs = 0;
    qint64 m_budgetSeconds = 8 * 3600;
    QString m_configError;
    bool m_awake = true;
    aureole::Summary m_summary;
    QVariantList m_apps;
    QVariantList m_sites;
    QVariantList m_categories;
    QVariantList m_week;
    QVariantList m_timeline;
    QVariantList m_hourly;
    QString m_currentAppName;
    QString m_currentCategoryKey;
    QString m_liveSite;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QTimer m_tick;
    QTimer m_midnight;
};
