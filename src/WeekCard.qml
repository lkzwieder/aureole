import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    property bool compact: false
    property var chartColors: []
    property var dateLocale: Qt.locale()

    readonly property bool lightMode: theme.light
    readonly property color raisedColor: Qt.lighter(theme.background, lightMode ? 1.035 : 1.12)
    readonly property color panelFill: lightMode ? Qt.rgba(1, 1, 1, 0.66)
                                                 : Qt.rgba(raisedColor.r, raisedColor.g, raisedColor.b, 0.62)
    readonly property color panelBorder: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, lightMode ? 0.20 : 0.14)
    readonly property color inkColor: theme.foreground
    readonly property color dimColor: lightMode
                                     ? (theme.colors.muted || theme.colors.dark_foreground || Qt.darker(theme.foreground, 1.5))
                                     : Qt.lighter(theme.colors.dark_foreground || theme.colors.muted || Qt.darker(theme.foreground, 1.5), 1.16)
    readonly property color accentColor: theme.accent

    function pad2(value) {
        return value < 10 ? "0" + value : "" + value
    }
    function compactDuration(seconds) {
        if (seconds <= 0)
            return "0m"
        if (seconds < 60)
            return qsTr("<1m")
        let hours = Math.floor(seconds / 3600)
        let minutes = Math.floor((seconds % 3600) / 60)
        if (hours > 0)
            return hours + "h " + pad2(minutes) + "m"
        return minutes + "m"
    }
    readonly property string baselineText: backend.baselineDays > 0
                                            ? qsTr("avg %1").arg(compactDuration(backend.baselineAvgSeconds))
                                            : qsTr("no earlier days yet")

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 10 : 14
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Label {
                text: qsTr("SEVEN DAYS")
                color: root.accentColor
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.9
            }
            Item { Layout.fillWidth: true }
            Label {
                text: root.baselineText
                color: root.dimColor
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: 9
            }
        }

        WeekColumns {
            Layout.fillWidth: true
            Layout.fillHeight: true
            week: backend.week
            baselineAvgSeconds: backend.baselineAvgSeconds
            baselineDays: backend.baselineDays
            dateLocale: root.dateLocale
            chartColors: root.chartColors
            inkColor: root.inkColor
            dimColor: root.dimColor
            accentColor: root.accentColor
            lightMode: root.lightMode
        }
    }
}
