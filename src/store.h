#pragma once

#include <QDate>
#include <QJsonObject>
#include <QString>
#include <QVector>

// The on-disk model shared by the command line and the window. It reads the
// screen-time spans that gnomon's tracker writes under ~/.local/state/gnomon
// (app, start ms, end ms) and turns a day into attention figures. Nothing here
// talks to QML directly: Backend turns this into properties and models.
namespace aureole {

struct Span {
    QString app;
    qint64 startMs = 0;
    qint64 endMs = 0;
    QString site;
    bool live = false;
};

struct LiveState {
    bool active = false;
    bool idle = false;
    QString app;
    QString site;
    bool extension = false;
    qint64 startMs = 0;
    qint64 updatedMs = 0;
};

struct SiteSlice {
    QString app;
    QString host;
    QString category;
    qint64 seconds = 0;
    int colorIndex = 0;
};

struct AppSlice {
    QString id;
    QString name;
    QString category;
    qint64 seconds = 0;
    int colorIndex = 0;
};

struct CategorySlice {
    QString key;
    qint64 seconds = 0;
    int colorIndex = 0;
};

struct DaySlice {
    QDate date;
    qint64 seconds = 0;
};

struct Summary {
    QDate today;
    qint64 todaySeconds = 0;
    QVector<Span> todaySpans;
    QVector<AppSlice> apps;
    QVector<CategorySlice> categories;
    QVector<DaySlice> week;
    QVector<qint64> hourlySeconds;
    int peakHour = -1;
    qint64 longestSessionSec = 0;
    int switches = 0;
    bool liveActive = false;
    bool idle = false;
    bool trackerOnline = false;
    QString liveApp;
    QString liveSite;
    bool extensionSeen = false;
    QVector<SiteSlice> sites;
    qint64 liveStartMs = 0;
    qint64 liveElapsedSec = 0;
    int totalAppCount = 0;

    // Attention figures particular to Aureole.
    qint64 deepSeconds = 0;       // Work, Code or Creative held 15 min or more.
    qint64 deepBlockSec = 0;      // Longest uninterrupted eligible block.
    qint64 screenRunSec = 0;      // Current stretch without a 5-minute break.
    double switchRatePerHour = 0; // Context switches per hour of screen time.
    int focusScore = 0;           // 0-100, see buildSummary for the formula.
    qint64 baselineAvgSeconds = 0;
    int baselineDays = 0;
    QString topCategoryKey;
    double topCategoryShare = 0;
    qint64 otherSeconds = 0;      // Every app past the top six.
};

QString defaultStateDir();
QString defaultConfigDir();
QString dayFile(const QString &stateDir, const QDate &date);

LiveState readLiveState(const QString &stateDir, bool *ok = nullptr);

// Reads at most the previous two weeks and today; files are small and the
// window rebuilds only when something on disk changes or a live second ticks.
Summary buildSummary(const QString &stateDir, const QDate &today = QDate::currentDate(),
                     qint64 nowMs = 0);
QJsonObject summaryJson(const Summary &summary, qint64 budgetSeconds);

// Daily budget in seconds, kept in configDir/config.json. The default is eight
// hours; a value outside [15 min, 24 h] is clamped, and an unreadable config
// leaves the default untouched.
QString formatDuration(qint64 seconds);

// "2h 5m left of 8h 0m", or "1h 5m over 8h 0m" once the budget is spent.
QString budgetLine(qint64 budgetSeconds, qint64 todaySeconds);

qint64 readBudgetSeconds(const QString &configDir);
bool writeBudgetSeconds(const QString &configDir, qint64 seconds);

QString categoryForApp(const QString &appId);
QString categoryForSite(const QString &site);
QString categoryForSpan(const QString &appId, const QString &site);
QString categoryLabel(const QString &key);
bool isBrowserApp(const QString &appId);
QString sanitizeSite(const QString &raw);
int categoryColorIndex(const QString &key);
int appColorIndex(const QString &appId);
QString appDisplayName(const QString &appId);
QString cleanAppId(const QString &rawClass);

} // namespace aureole
