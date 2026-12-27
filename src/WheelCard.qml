import QtQuick

Item {
    id: root
    property var chartColors: []
    property double nowMs: Date.now()
    property string selectedApp: ""
    property string selectedName: ""
    property string selectedCategory: ""
    property real selectedSeconds: 0
    property string selectedPercent: ""
    property string budgetStatusText: ""
    property bool animate: true
    signal appClicked(string app)

    readonly property bool lightMode: theme.light
    readonly property color deepColor: lightMode ? Qt.darker(theme.background, 1.035)
                                                : (theme.colors.darker_background || Qt.darker(theme.background, 1.24))
    readonly property color inkColor: theme.foreground
    readonly property color dimColor: lightMode
                                     ? (theme.colors.muted || theme.colors.dark_foreground || Qt.darker(theme.foreground, 1.5))
                                     : Qt.lighter(theme.colors.dark_foreground || theme.colors.muted || Qt.darker(theme.foreground, 1.5), 1.16)
    readonly property color accentColor: theme.accent
    readonly property color dangerColor: theme.colors.bright_red || theme.colors.red
    readonly property color warningColor: theme.colors.bright_yellow || theme.colors.yellow || theme.colors.orange || theme.accent

    AureoleWheel {
        anchors.fill: parent
        anchors.margins: 2
        chartColors: root.chartColors
        segments: backend.timeline
        totalSeconds: backend.todaySeconds
        budgetSeconds: backend.budgetSeconds
        nowMs: root.nowMs
        selectedApp: root.selectedApp
        selectedName: root.selectedName
        selectedCategory: root.selectedCategory
        selectedSeconds: root.selectedSeconds
        selectedPercent: root.selectedPercent
        inkColor: root.inkColor
        dimColor: root.dimColor
        accentColor: root.accentColor
        deepColor: root.deepColor
        warningColor: root.warningColor
        dangerColor: root.dangerColor
        lightMode: root.lightMode
        liveActive: backend.liveActive
        idle: backend.idle
        trackerOnline: backend.trackerOnline
        currentApp: backend.currentApp
        budgetStatusText: root.budgetStatusText
        animate: root.animate
        onAppClicked: function(app) { root.appClicked(app) }
    }
}
