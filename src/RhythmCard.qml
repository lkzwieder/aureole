import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    property bool compact: false
    property var chartColors: []
    property double nowMs: Date.now()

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
    readonly property string peakText: backend.peakHour >= 0 ? qsTr("Peak %1").arg(pad2(backend.peakHour) + ":00") : qsTr("No peaks yet")
    readonly property int nowHour: new Date(nowMs).getHours()

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 10 : 14
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Label {
                text: qsTr("TODAY'S RHYTHM")
                color: root.accentColor
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.9
            }
            Item { Layout.fillWidth: true }
            Label {
                text: root.peakText
                color: root.dimColor
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: 9
            }
        }

        HourRhythm {
            Layout.fillWidth: true
            Layout.fillHeight: true
            hourly: backend.hourly
            nowHour: root.nowHour
            chartColors: root.chartColors
            inkColor: root.inkColor
            dimColor: root.dimColor
            accentColor: root.accentColor
            lightMode: root.lightMode
        }
    }
}
