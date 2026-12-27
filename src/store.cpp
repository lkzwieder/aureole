// Reading and classifying focus spans follows gnomon's store, extended
// here with attention figures and the daily budget.
#include "store.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QObject>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <algorithm>
#include <cmath>

namespace aureole {

namespace {

constexpr qint64 kLiveFreshMs = 15000;
constexpr qint64 kDeepBlockMs = 15 * 60 * 1000;
constexpr qint64 kMergeGapMs = 2 * 60 * 1000;
constexpr qint64 kBreakGapMs = 5 * 60 * 1000;
constexpr qint64 kMinBudgetSec = 15 * 60;
constexpr qint64 kMaxBudgetSec = 24 * 3600;
constexpr qint64 kDefaultBudgetSec = 8 * 3600;

QString stateFile(const QString &stateDir, const QString &name) {
    return QDir(stateDir).filePath(name);
}

QString normalizeDir(const QString &stateDir) {
    return stateDir.isEmpty() ? defaultStateDir() : stateDir;
}

QString prettyId(const QString &raw) {
    QString text = raw;
    if (text.endsWith(".desktop", Qt::CaseInsensitive))
        text.chop(8);
    // Reverse-DNS ids such as org.gnome.Nautilus read best by their last part.
    if (text.contains('.') && !text.contains(' ')) {
        const QStringList parts = text.split('.', Qt::SkipEmptyParts);
        if (parts.size() > 1)
            text = parts.last();
    }
    text.replace('-', ' ').replace('_', ' ');
    text = text.simplified();
    if (text.isEmpty())
        return {};
    text[0] = text[0].toUpper();
    return text.left(28);
}

QString desktopNameFor(const QString &appId) {
    static QHash<QString, QString> cache;
    const QString key = appId.toLower();
    if (cache.contains(key))
        return cache.value(key);
    QString found;
    const QStringList dirs{QDir::homePath() + "/.local/share/applications", "/usr/share/applications",
                           "/var/lib/flatpak/exports/share/applications"};
    for (const QString &dir : dirs) {
        const QFileInfoList entries = QDir(dir).entryInfoList({"*.desktop"}, QDir::Files);
        for (const QFileInfo &entry : entries) {
            QFile file(entry.filePath());
            if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
                continue;
            bool inEntry = false;
            QString startupClass, name;
            while (!file.atEnd()) {
                const QString line = QString::fromUtf8(file.readLine()).trimmed();
                if (line.startsWith('[')) {
                    inEntry = line == "[Desktop Entry]";
                    continue;
                }
                if (!inEntry)
                    continue;
                if (line.startsWith("StartupWMClass=") && startupClass.isEmpty())
                    startupClass = line.mid(15).trimmed().toLower();
                else if (line.startsWith("Name=") && name.isEmpty() && !line.startsWith("Name["))
                    name = line.mid(5).trimmed();
            }
            if (name.isEmpty())
                continue;
            if (startupClass == key || entry.completeBaseName().toLower() == key) {
                found = name;
                break;
            }
        }
        if (!found.isEmpty())
            break;
    }
    cache.insert(key, found);
    return found;
}

qint64 dayStartMs(const QDate &date) {
    return QDateTime(date, QTime(0, 0)).toMSecsSinceEpoch();
}

// Seconds of tracked focus already written for one past day. The window asks
// once a second and these files no longer grow, so each is parsed once.
qint64 closedDaySeconds(const QString &dir, const QDate &date) {
    struct Entry {
        QDateTime modified;
        qint64 size;
        qint64 seconds;
    };
    static QHash<QString, Entry> cache;
    const QString path = dayFile(dir, date);
    const QFileInfo info(path);
    if (!info.exists())
        return 0;
    const QDateTime modified = info.lastModified();
    const auto known = cache.constFind(path);
    if (known != cache.constEnd() && known->modified == modified && known->size == info.size())
        return known->seconds;

    const qint64 from = dayStartMs(date);
    const qint64 to = dayStartMs(date.addDays(1));
    qint64 ms = 0;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return 0;
    while (!file.atEnd()) {
        const QJsonDocument document = QJsonDocument::fromJson(file.readLine());
        if (!document.isObject())
            continue;
        const QJsonObject object = document.object();
        const QString app = cleanAppId(object.value("app").toString());
        const qint64 start = static_cast<qint64>(object.value("s").toDouble(0));
        const qint64 end = static_cast<qint64>(object.value("e").toDouble(0));
        if (app.isEmpty() || end <= start)
            continue;
        const qint64 clippedStart = qMax(start, from);
        const qint64 clippedEnd = qMin(end, to);
        if (clippedEnd > clippedStart)
            ms += clippedEnd - clippedStart;
    }
    cache.insert(path, {modified, info.size(), ms / 1000});
    return ms / 1000;
}

bool deepCategory(const QString &key) {
    return key == "Work" || key == "Code" || key == "Creative";
}

QString siteRulesPath() {
    const QString fromEnv = qEnvironmentVariable("GNOMON_SITE_RULES");
    if (!fromEnv.isEmpty())
        return fromEnv;
    const QString configHome = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = configHome.isEmpty() ? QDir::homePath() + "/.config" : configHome;
    return QDir(base).filePath("gnomon/sites.json");
}

bool knownCategory(const QString &key) {
    return key == "Work" || key == "Code" || key == "Web" || key == "Comms" || key == "Media"
           || key == "Creative" || key == "Other";
}

QHash<QString, QString> siteRules() {
    static QString cachedPath;
    static qint64 cachedMtime = -1;
    static QHash<QString, QString> cache;
    const QString path = siteRulesPath();
    const QFileInfo info(path);
    const qint64 mtime = info.exists() ? info.lastModified().toMSecsSinceEpoch() : 0;
    if (path == cachedPath && mtime == cachedMtime)
        return cache;

    QHash<QString, QString> rules;
    auto add = [&rules](const char *host, const char *category) {
        rules.insert(QString::fromLatin1(host), QString::fromLatin1(category));
    };
    for (const char *host : {"web.whatsapp.com", "web.telegram.org", "mail.google.com", "teams.microsoft.com",
                             "teams.cloud.microsoft", "outlook.live.com", "outlook.office.com",
                             "outlook.office365.com", "mail.proton.me", "app.slack.com", "slack.com",
                             "discord.com", "meet.google.com"})
        add(host, "Comms");
    for (const char *host : {"youtube.com", "youtu.be", "open.spotify.com", "spotify.com", "x.com",
                             "twitter.com", "instagram.com", "facebook.com", "reddit.com", "kick.com",
                             "twitch.tv", "netflix.com"})
        add(host, "Media");
    for (const char *host : {"hackerone.com", "bugcrowd.com", "linear.app", "sharepoint.com", "docs.google.com", "drive.google.com", "calendar.google.com",
                             "claude.ai", "chatgpt.com", "nvd.nist.gov",
                             "stripe.com", "invoice.stripe.com", "notion.so", "linkedin.com"})
        add(host, "Work");
    for (const char *host : {"github.com", "gitlab.com", "huggingface.co", "hub.docker.com", "stackoverflow.com",
                             "localhost", "127.0.0.1"})
        add(host, "Code");
    for (const char *host : {"figma.com", "canva.com", "comfy.org", "kdenlive.org"})
        add(host, "Creative");

    QFile file(path);
    if (file.open(QIODevice::ReadOnly)) {
        const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
        if (document.isObject()) {
            const QJsonObject object = document.object();
            for (auto it = object.begin(); it != object.end(); ++it) {
                const QString host = sanitizeSite(it.key());
                const QString category = it.value().toString();
                if (!host.isEmpty() && knownCategory(category))
                    rules.insert(host, category);
            }
        }
    }
    cachedPath = path;
    cachedMtime = mtime;
    cache = rules;
    return cache;
}

} // namespace

QString defaultStateDir() {
    const QString fromEnv = qEnvironmentVariable("GNOMON_STATE_DIR");
    return fromEnv.isEmpty() ? QDir::homePath() + "/.local/state/gnomon" : fromEnv;
}

QString defaultConfigDir() {
    const QString fromEnv = qEnvironmentVariable("AUREOLE_CONFIG_DIR");
    if (!fromEnv.isEmpty())
        return fromEnv;
    const QString configHome = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = configHome.isEmpty() ? QDir::homePath() + "/.config" : configHome;
    return QDir(base).filePath("aureole");
}

QString dayFile(const QString &stateDir, const QDate &date) {
    return QDir(normalizeDir(stateDir)).filePath("days/" + date.toString("yyyy-MM-dd") + ".jsonl");
}

QString cleanAppId(const QString &raw) {
    const QString trimmed = raw.trimmed();
    if (trimmed.isEmpty() || trimmed == "~")
        return {};
    return trimmed.left(200);
}

QString sanitizeSite(const QString &raw) {
    QString text = raw.trimmed().toLower();
    if (text.isEmpty())
        return {};
    const qsizetype scheme = text.indexOf("://");
    if (scheme >= 0)
        text = text.mid(scheme + 3);
    const qsizetype slash = text.indexOf('/');
    if (slash >= 0)
        text = text.left(slash);
    const qsizetype question = text.indexOf('?');
    if (question >= 0)
        text = text.left(question);
    const qsizetype hash = text.indexOf('#');
    if (hash >= 0)
        text = text.left(hash);
    const qsizetype at = text.indexOf('@');
    if (at >= 0)
        text = text.mid(at + 1);
    if (text.startsWith("www."))
        text = text.mid(4);
    while (text.endsWith('.'))
        text.chop(1);
    if (text.isEmpty() || text.size() > 253)
        return {};
    for (const QChar c : text) {
        if (!(c.isLetterOrNumber() || c == '.' || c == '-' || c == '_' || c == ':'))
            return {};
    }
    return text;
}

LiveState readLiveState(const QString &stateDir, bool *ok) {
    LiveState live;
    if (ok)
        *ok = false;
    QFile file(stateFile(normalizeDir(stateDir), "live.json"));
    if (!file.open(QIODevice::ReadOnly))
        return live;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject())
        return live;
    const QJsonObject object = document.object();
    live.active = object.value("active").toBool(false);
    live.idle = object.value("idle").toBool(false);
    live.app = cleanAppId(object.value("app").toString());
    live.site = sanitizeSite(object.value("site").toString());
    live.extension = object.value("extension").toBool(false);
    live.startMs = static_cast<qint64>(object.value("start").toDouble(0));
    live.updatedMs = static_cast<qint64>(object.value("updated").toDouble(0));
    if (live.idle)
        live.active = false;
    if (live.app.isEmpty())
        live.active = false;
    if (ok)
        *ok = true;
    return live;
}

int appColorIndex(const QString &appId) {
    // FNV-1a keeps an app on the same palette slot across restarts.
    quint32 hash = 2166136261u;
    for (const char ch : appId.toUtf8()) {
        hash ^= static_cast<quint8>(ch);
        hash *= 16777619u;
    }
    return static_cast<int>(hash % 8u);
}

int categoryColorIndex(const QString &key) {
    if (key == "Work") return 0;
    if (key == "Code") return 1;
    if (key == "Web") return 2;
    if (key == "Comms") return 3;
    if (key == "Media") return 4;
    if (key == "Creative") return 5;
    return 7;
}

QString categoryForApp(const QString &appId) {
    const QString id = appId.toLower();
    auto has = [&id](std::initializer_list<const char *> needles) {
        for (const char *needle : needles)
            if (id.contains(QLatin1String(needle)))
                return true;
        return false;
    };
    if (has({"whatsapp", "telegram", "slack", "discord", "thunderbird", "proton-mail", "protonmail",
             "teams", "zoom", "signal", "element", "mailspring", "mail"}))
        return "Comms";
    if (has({"youtube", "spotify", "mpv", "vlc", "multiviewer", "audacious", "rhythmbox", "music",
             "podcast", "media"}))
        return "Media";
    if (has({"granola", "obsidian", "notion", "libreoffice", "soffice", "sparkdash", "fileblade",
             "folio", "nautilus", "thunar", "dolphin", "keepass", "bitwarden", "claude", "chatgpt"}))
        return "Work";
    if (has({"obs", "blender", "kdenlive", "gimp", "inkscape", "krita", "figma", "davinci", "shotcut",
             "audacity", "comfy"}))
        return "Creative";
    if (has({"brave", "chromium", "chrome", "firefox", "librewolf", "vivaldi", "opera", "edge", "zen"}))
        return "Web";
    if (has({"foot", "kitty", "alacritty", "ghostty", "wezterm", "code", "cursor", "zed", "nvim",
             "vim", "emacs", "clion", "idea", "pycharm", "android-studio", "docker", "lazydocker",
             "github", "opencode"}))
        return "Code";
    return "Other";
}

QString categoryForSite(const QString &site) {
    const QString host = sanitizeSite(site);
    if (host.isEmpty())
        return "Web";
    const QHash<QString, QString> rules = siteRules();
    QString matchHost = host;
    const qsizetype colon = matchHost.lastIndexOf(':');
    if (colon > 0 && matchHost.indexOf(':') == colon)
        matchHost = matchHost.left(colon);
    QString bestCategory;
    qsizetype bestLength = -1;
    for (auto it = rules.constBegin(); it != rules.constEnd(); ++it) {
        const QString &rule = it.key();
        if (matchHost == rule || matchHost.endsWith("." + rule)) {
            if (rule.size() > bestLength) {
                bestLength = rule.size();
                bestCategory = it.value();
            }
        }
    }
    return bestCategory.isEmpty() ? QStringLiteral("Web") : bestCategory;
}

QString categoryForSpan(const QString &appId, const QString &site) {
    if (!site.trimmed().isEmpty())
        return categoryForSite(site);
    return categoryForApp(appId);
}

bool isBrowserApp(const QString &appId) {
    QString id = appId.trimmed().toLower();
    if (id.endsWith(".desktop"))
        id.chop(8);
    if (id.isEmpty() || id.contains("web."))
        return false;
    static const QStringList prefixes{"brave-browser", "brave", "chromium", "google-chrome", "chrome",
                                      "microsoft-edge", "vivaldi", "opera", "firefox", "librewolf", "zen"};
    for (const QString &prefix : prefixes) {
        if (id == prefix || id.startsWith(prefix + "-") || id.startsWith(prefix + "_"))
            return true;
    }
    return false;
}

QString categoryLabel(const QString &key) {
    if (key == "Work") return "Work";
    if (key == "Code") return "Code";
    if (key == "Web") return "Web";
    if (key == "Comms") return "Comms";
    if (key == "Media") return "Media";
    if (key == "Creative") return "Creative";
    return "Other";
}

QString appDisplayName(const QString &appId) {
    const QString id = appId.toLower();
    auto has = [&id](const char *needle) { return id.contains(QLatin1String(needle)); };
    if (has("whatsapp")) return "WhatsApp";
    if (has("youtube")) return "YouTube";
    if (has("sparkdash")) return "sparkDash";
    if (has("thunderbird")) return "Thunderbird";
    if (has("brave")) return "Brave";
    if (has("chromium")) return "Chromium";
    if (has("google-chrome") || id == "chrome") return "Chrome";
    if (has("firefox")) return "Firefox";
    if (has("proton-mail") || has("protonmail")) return "Proton Mail";
    if (id == "foot") return "Foot";
    if (has("kitty")) return "Kitty";
    if (has("alacritty")) return "Alacritty";
    if (has("ghostty")) return "Ghostty";
    if (has("wezterm")) return "WezTerm";
    if (id == "code" || has("vscode") || has("code-oss") || has("code-insiders")) return "VS Code";
    if (has("vscodium")) return "VSCodium";
    if (has("cursor")) return "Cursor";
    if (has("slack")) return "Slack";
    if (has("discord")) return "Discord";
    if (has("telegram")) return "Telegram";
    if (has("spotify")) return "Spotify";
    if (has("obsidian")) return "Obsidian";
    if (has("granola")) return "Granola";
    if (has("claude")) return "Claude";
    if (has("opencode")) return "OpenCode";
    if (has("obsproject") || id == "obs") return "OBS Studio";
    if (has("multiviewer")) return "F1 Multiviewer";
    if (has("nautilus")) return "Files";
    if (has("keepass")) return "KeePassXC";
    if (has("bitwarden")) return "Bitwarden";

    const QString desktop = desktopNameFor(appId);
    if (!desktop.isEmpty())
        return desktop;
    return prettyId(appId);
}

Summary buildSummary(const QString &stateDir, const QDate &today, qint64 nowMs) {
    const QString dir = normalizeDir(stateDir);
    if (nowMs <= 0)
        nowMs = QDateTime::currentMSecsSinceEpoch();

    Summary summary;
    summary.today = today;
    summary.hourlySeconds.fill(0, 24);

    const qint64 todayStart = dayStartMs(today);
    const qint64 tomorrowStart = dayStartMs(today.addDays(1));

    // Last seven days for the rhythm strip.
    QHash<QDate, qint64> pastSeconds;
    for (int offset = -6; offset <= 0; ++offset) {
        const QDate date = today.addDays(offset);
        summary.week.append({date, 0});
        if (offset < 0)
            pastSeconds.insert(date, closedDaySeconds(dir, date));
    }
    for (int offset = -6; offset < 0; ++offset)
        summary.week[offset + 6].seconds = pastSeconds.value(today.addDays(offset));

    // The two weeks before today are the baseline the day is read against.
    qint64 baselineSum = 0;
    int baselineDays = 0;
    for (int offset = -14; offset < 0; ++offset) {
        const QDate date = today.addDays(offset);
        const qint64 seconds = pastSeconds.contains(date) ? pastSeconds.value(date) : closedDaySeconds(dir, date);
        if (seconds > 0) {
            baselineSum += seconds;
            ++baselineDays;
        }
    }
    summary.baselineDays = baselineDays;
    summary.baselineAvgSeconds = baselineDays > 0 ? baselineSum / baselineDays : 0;

    // Today's closed spans.
    {
        const qint64 todayLast = qMin(nowMs, tomorrowStart - 1);
        QFile file(dayFile(dir, today));
        if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
            while (!file.atEnd()) {
                const QJsonDocument document = QJsonDocument::fromJson(file.readLine());
                if (!document.isObject())
                    continue;
                const QJsonObject object = document.object();
                const QString app = cleanAppId(object.value("app").toString());
                const qint64 start = static_cast<qint64>(object.value("s").toDouble(0));
                const qint64 end = static_cast<qint64>(object.value("e").toDouble(0));
                if (app.isEmpty() || end <= start)
                    continue;
                const qint64 clippedStart = qMax(start, todayStart);
                const qint64 clippedEnd = qMin(end, todayLast);
                if (clippedEnd > clippedStart) {
                    const QString site = sanitizeSite(object.value("site").toString());
                    summary.todaySpans.append({app, clippedStart, clippedEnd, site, false});
                }
            }
        }
    }

    // A live span that is fresh and active is counted in memory even before it
    // is written to disk, so the window ticks along with the tracker.
    bool liveOk = false;
    const LiveState live = readLiveState(dir, &liveOk);
    if (liveOk && live.updatedMs > 0 && nowMs >= live.updatedMs - 5000 && nowMs - live.updatedMs <= kLiveFreshMs)
        summary.trackerOnline = true;
    summary.idle = liveOk && live.idle;
    summary.extensionSeen = liveOk && live.extension;
    if (summary.trackerOnline && live.active && !live.idle && !live.app.isEmpty() && live.startMs > 0) {
        const qint64 clippedStart = qMax(live.startMs, todayStart);
        const qint64 clippedEnd = qMin(nowMs, tomorrowStart - 1);
        if (clippedEnd > clippedStart) {
            summary.todaySpans.append({live.app, clippedStart, clippedEnd, live.site, true});
            summary.liveActive = true;
            summary.liveApp = live.app;
            summary.liveSite = live.site;
            summary.liveStartMs = live.startMs;
            summary.liveElapsedSec = qMax<qint64>(0, (nowMs - live.startMs) / 1000);
        }
    }

    std::sort(summary.todaySpans.begin(), summary.todaySpans.end(),
              [](const Span &a, const Span &b) { return a.startMs < b.startMs; });

    QHash<QString, qint64> appMs;
    QHash<QString, qint64> categoryMs;
    QMap<QPair<QString, QString>, qint64> siteMs;
    QVector<qint64> hourlyMs(24, 0);
    QHash<QString, QVector<QPair<qint64, qint64>>> categorySessions;
    qint64 longest = 0;
    int switches = 0;
    QString previousApp;
    for (int i = 0; i < summary.todaySpans.size(); ++i) {
        const Span &span = summary.todaySpans.at(i);
        const qint64 ms = span.endMs - span.startMs;
        if (ms <= 0)
            continue;
        const QString category = categoryForSpan(span.app, span.site);
        appMs[span.app] += ms;
        categoryMs[category] += ms;
        if (!span.site.isEmpty())
            siteMs[{span.app, span.site}] += ms;
        longest = qMax(longest, ms / 1000);
        if (i > 0 && span.app != previousApp)
            ++switches;
        previousApp = span.app;

        // Consecutive spans of one category within a two-minute glance away
        // count as one block. Only Work, Code and Creative can be deep focus.
        auto &sessions = categorySessions[category];
        if (!sessions.isEmpty() && span.startMs <= sessions.last().second + kMergeGapMs)
            sessions.last().second = qMax(sessions.last().second, span.endMs);
        else
            sessions.append({span.startMs, span.endMs});

        for (int hour = 0; hour < 24; ++hour) {
            const qint64 slotStart = todayStart + hour * 3600000LL;
            const qint64 slotEnd = slotStart + 3600000LL;
            const qint64 overlapStart = qMax(span.startMs, slotStart);
            const qint64 overlapEnd = qMin(span.endMs, slotEnd);
            if (overlapEnd > overlapStart)
                hourlyMs[hour] += overlapEnd - overlapStart;
        }
    }

    qint64 todayMs = 0;
    for (const Span &span : summary.todaySpans)
        todayMs += qMax<qint64>(0, span.endMs - span.startMs);
    summary.todaySeconds = todayMs / 1000;
    summary.week[6].seconds = summary.todaySeconds;

    qint64 deepMs = 0;
    qint64 deepBlockMs = 0;
    for (auto it = categorySessions.constBegin(); it != categorySessions.constEnd(); ++it) {
        if (!deepCategory(it.key()))
            continue;
        for (const auto &session : it.value()) {
            const qint64 length = session.second - session.first;
            if (length > deepBlockMs)
                deepBlockMs = length;
            if (length >= kDeepBlockMs)
                deepMs += length;
        }
    }
    summary.deepSeconds = deepMs / 1000;
    summary.deepBlockSec = deepBlockMs / 1000;

    // The open stretch: how long the screen has been busy without a gap of
    // five minutes or more. It only means something while a span is open.
    if (summary.liveActive) {
        qint64 runStart = -1;
        for (int i = summary.todaySpans.size() - 1; i >= 0; --i) {
            const Span &span = summary.todaySpans.at(i);
            if (span.endMs <= span.startMs)
                continue;
            if (runStart < 0 || span.endMs >= runStart - kBreakGapMs)
                runStart = qMin(runStart < 0 ? span.startMs : runStart, span.startMs);
            else
                break;
        }
        if (runStart >= 0)
            summary.screenRunSec = qMax<qint64>(0, (nowMs - runStart) / 1000);
    }

    qint64 peakMs = 0;
    for (int hour = 0; hour < 24; ++hour) {
        summary.hourlySeconds[hour] = hourlyMs.at(hour) / 1000;
        if (hourlyMs.at(hour) > peakMs) {
            peakMs = hourlyMs.at(hour);
            summary.peakHour = hour;
        }
    }
    summary.longestSessionSec = longest;
    summary.switches = switches;
    summary.switchRatePerHour = summary.todaySeconds > 0
                                    ? static_cast<double>(switches) / (static_cast<double>(summary.todaySeconds) / 3600.0)
                                    : 0.0;

    // Focus index: half for how much of the day is deep focus (50% is full
    // marks), a third for a steady hand (30 switches an hour is zero), and a
    // fifth for the longest block reaching an hour. No time on screen, no score.
    if (summary.todaySeconds >= 60) {
        const double deepShare = static_cast<double>(summary.deepSeconds) / static_cast<double>(summary.todaySeconds);
        const double deepScore = qBound(0.0, deepShare / 0.5, 1.0);
        const double steady = qBound(0.0, 1.0 - summary.switchRatePerHour / 30.0, 1.0);
        const double block = qBound(0.0, static_cast<double>(summary.deepBlockSec) / 3600.0, 1.0);
        summary.focusScore = static_cast<int>(std::lround(100.0 * (0.5 * deepScore + 0.3 * steady + 0.2 * block)));
    }

    QVector<QPair<QString, qint64>> appPairs;
    appPairs.reserve(appMs.size());
    for (auto it = appMs.constBegin(); it != appMs.constEnd(); ++it)
        if (it.value() > 0)
            appPairs.append({it.key(), it.value()});
    std::sort(appPairs.begin(), appPairs.end(), [](const auto &a, const auto &b) {
        if (a.second != b.second)
            return a.second > b.second;
        return a.first < b.first;
    });
    summary.totalAppCount = appPairs.size();
    for (int i = 0; i < appPairs.size(); ++i) {
        const auto &pair = appPairs.at(i);
        summary.apps.append({pair.first, appDisplayName(pair.first), categoryForApp(pair.first),
                             pair.second / 1000, appColorIndex(pair.first)});
        if (i >= 6)
            summary.otherSeconds += pair.second / 1000;
    }

    QVector<QPair<QString, qint64>> categoryPairs;
    for (auto it = categoryMs.constBegin(); it != categoryMs.constEnd(); ++it)
        if (it.value() > 0)
            categoryPairs.append({it.key(), it.value()});
    std::sort(categoryPairs.begin(), categoryPairs.end(), [](const auto &a, const auto &b) {
        if (a.second != b.second)
            return a.second > b.second;
        return a.first < b.first;
    });
    for (const auto &pair : categoryPairs)
        summary.categories.append({pair.first, pair.second / 1000, categoryColorIndex(pair.first)});

    QVector<QPair<QPair<QString, QString>, qint64>> sitePairs;
    sitePairs.reserve(siteMs.size());
    for (auto it = siteMs.constBegin(); it != siteMs.constEnd(); ++it)
        if (it.value() > 0)
            sitePairs.append({it.key(), it.value()});
    std::sort(sitePairs.begin(), sitePairs.end(), [](const auto &a, const auto &b) {
        if (a.second != b.second)
            return a.second > b.second;
        if (a.first.first != b.first.first)
            return a.first.first < b.first.first;
        return a.first.second < b.first.second;
    });
    for (const auto &pair : sitePairs) {
        const QString &host = pair.first.second;
        summary.sites.append({pair.first.first, host, categoryForSite(host), pair.second / 1000,
                              appColorIndex(host)});
    }
    if (!summary.categories.isEmpty() && summary.todaySeconds > 0) {
        summary.topCategoryKey = summary.categories.first().key;
        summary.topCategoryShare = static_cast<double>(summary.categories.first().seconds)
                                   / static_cast<double>(summary.todaySeconds);
    }

    return summary;
}

QJsonObject summaryJson(const Summary &summary, qint64 budgetSeconds) {
    QJsonObject object;
    object.insert("today", summary.today.toString(Qt::ISODate));
    object.insert("todaySeconds", summary.todaySeconds);
    object.insert("trackerOnline", summary.trackerOnline);
    object.insert("liveActive", summary.liveActive);
    object.insert("idle", summary.idle);
    object.insert("liveApp", summary.liveApp);
    object.insert("liveSite", summary.liveSite);
    object.insert("liveSeconds", summary.liveElapsedSec);
    object.insert("extensionSeen", summary.extensionSeen);
    object.insert("peakHour", summary.peakHour);
    object.insert("longestSessionSec", summary.longestSessionSec);
    object.insert("deepSeconds", summary.deepSeconds);
    object.insert("deepBlockSec", summary.deepBlockSec);
    object.insert("screenRunSec", summary.screenRunSec);
    object.insert("switchRatePerHour", summary.switchRatePerHour);
    object.insert("focusScore", summary.focusScore);
    object.insert("switches", summary.switches);
    object.insert("totalAppCount", summary.totalAppCount);
    object.insert("budgetSeconds", budgetSeconds);
    object.insert("budgetRemainingSeconds", budgetSeconds - summary.todaySeconds);
    object.insert("baselineAvgSeconds", summary.baselineAvgSeconds);
    object.insert("baselineDays", summary.baselineDays);
    object.insert("topCategory", summary.topCategoryKey);
    object.insert("topCategoryShare", summary.topCategoryShare);

    QJsonArray apps;
    for (const auto &app : summary.apps)
        apps.append(QJsonObject{{"id", app.id}, {"name", app.name}, {"category", app.category},
                                {"seconds", app.seconds}, {"colorIndex", app.colorIndex}});
    object.insert("apps", apps);

    QJsonArray categories;
    for (const auto &category : summary.categories)
        categories.append(QJsonObject{{"key", category.key}, {"seconds", category.seconds},
                                      {"colorIndex", category.colorIndex}});
    object.insert("categories", categories);

    QJsonArray sites;
    for (const auto &site : summary.sites)
        sites.append(QJsonObject{{"app", site.app}, {"host", site.host}, {"category", site.category},
                                 {"seconds", site.seconds}});
    object.insert("sites", sites);

    QJsonArray week;
    for (const auto &day : summary.week)
        week.append(QJsonObject{{"date", day.date.toString(Qt::ISODate)}, {"seconds", day.seconds}});
    object.insert("week", week);

    QJsonArray hourly;
    for (const qint64 seconds : summary.hourlySeconds)
        hourly.append(seconds);
    object.insert("hourlySeconds", hourly);
    return object;
}

QString formatDuration(qint64 seconds) {
    if (seconds < 60)
        return QString::number(seconds) + "s";
    const qint64 hours = seconds / 3600;
    const qint64 minutes = (seconds % 3600) / 60;
    if (hours > 0)
        return QString::number(hours) + "h " + QString::number(minutes) + "m";
    return QString::number(minutes) + "m";
}

QString budgetLine(qint64 budgetSeconds, qint64 todaySeconds) {
    const qint64 left = budgetSeconds - todaySeconds;
    return left < 0 ? formatDuration(-left) + " over " + formatDuration(budgetSeconds)
                    : formatDuration(left) + " left of " + formatDuration(budgetSeconds);
}

qint64 readBudgetSeconds(const QString &configDir) {
    const QString dir = configDir.isEmpty() ? defaultConfigDir() : configDir;
    QFile file(QDir(dir).filePath("config.json"));
    if (!file.open(QIODevice::ReadOnly))
        return kDefaultBudgetSec;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject())
        return kDefaultBudgetSec;
    const QJsonValue value = document.object().value("budgetSeconds");
    if (!value.isDouble() || value.toDouble() <= 0)
        return kDefaultBudgetSec;
    return qBound(kMinBudgetSec, static_cast<qint64>(value.toDouble()), kMaxBudgetSec);
}

bool writeBudgetSeconds(const QString &configDir, qint64 seconds) {
    const QString dir = configDir.isEmpty() ? defaultConfigDir() : configDir;
    if (!QDir().mkpath(dir))
        return false;
    const qint64 clamped = qBound(kMinBudgetSec, seconds, kMaxBudgetSec);
    QSaveFile file(QDir(dir).filePath("config.json"));
    file.setDirectWriteFallback(false);
    if (!file.open(QIODevice::WriteOnly))
        return false;
    const QJsonObject object{{"budgetSeconds", clamped}};
    const QByteArray bytes = QJsonDocument(object).toJson(QJsonDocument::Compact) + "\n";
    if (file.write(bytes) != bytes.size())
        return false;
    return file.commit();
}

} // namespace aureole
