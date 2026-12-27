import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    property bool compact: false
    implicitHeight: compact ? 136 : 160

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
    readonly property color dangerColor: theme.colors.bright_red || theme.colors.red
    readonly property color warningColor: theme.colors.bright_yellow || theme.colors.yellow || theme.colors.orange || theme.accent

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

    readonly property var categoryNames: ({
        "Work": qsTr("Work"), "Code": qsTr("Code"), "Web": qsTr("Web"), "Comms": qsTr("Comms"),
        "Media": qsTr("Media"), "Creative": qsTr("Creative"), "Other": qsTr("Other")
    })
    function categoryLabel(key) {
        let _ = translator.language
        return categoryNames[key] || qsTr("Other")
    }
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
    function clockDuration(seconds) {
        let s = Math.max(0, Math.floor(seconds))
        return pad2(Math.floor(s / 3600)) + ":" + pad2(Math.floor((s % 3600) / 60)) + ":" + pad2(s % 60)
    }

    readonly property string nowTitle: {
        if (backend.liveActive)
            return backend.currentApp
        if (!backend.trackerOnline)
            return qsTr("Tracker offline")
        if (backend.idle)
            return qsTr("Away from the screen")
        return qsTr("No focused window")
    }
    readonly property string nowDetail: {
        if (backend.liveActive)
            return categoryLabel(backend.currentAppCategoryKey) + " · " + qsTr("holding focus")
        if (!backend.trackerOnline)
            return qsTr("Start it with: systemctl --user enable --now gnomon-tracker")
        if (backend.idle)
            return qsTr("The clock pauses while you are gone.")
        return qsTr("Focus a window to start measuring.")
    }
    readonly property string nowClock: backend.liveActive ? clockDuration(backend.currentSeconds) : ""
    readonly property bool screenRunWarn: backend.liveActive && backend.screenRunSec >= 2700
    readonly property string screenRunText: qsTr("Screen run %1").arg(compactDuration(backend.screenRunSec))

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 14 : 16
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                Layout.alignment: Qt.AlignVCenter
                radius: 4
                property bool blinkOn: true
                color: backend.liveActive ? root.accentColor
                                          : (backend.trackerOnline ? root.dimColor : root.dangerColor)
                opacity: backend.liveActive ? (blinkOn ? 1.0 : 0.35)
                                            : (backend.trackerOnline ? 0.6 : 1.0)
                Timer {
                    interval: 620
                    repeat: true
                    running: backend.awake && backend.liveActive
                    onTriggered: parent.blinkOn = !parent.blinkOn
                }
            }
            Label {
                text: qsTr("NOW")
                color: root.accentColor
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 2.2
            }
            Item { Layout.fillWidth: true }
            PulseWave {
                Layout.preferredWidth: 60
                Layout.preferredHeight: 22
                active: backend.liveActive
                barColor: root.accentColor
                lightMode: root.lightMode
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label {
                    objectName: "nowTitle"
                    Layout.fillWidth: true
                    text: root.nowTitle
                    color: !backend.trackerOnline ? root.dangerColor : root.inkColor
                    font.family: "Adwaita Sans"
                    font.pixelSize: root.compact ? 20 : 26
                    font.bold: true
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: root.nowDetail
                    color: root.dimColor
                    font.family: backend.liveActive ? "Adwaita Sans" : "JetBrains Mono Nerd Font"
                    font.pixelSize: root.compact ? 9 : 10
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 0
                visible: backend.liveActive
                Label {
                    objectName: "currentClock"
                    Layout.alignment: Qt.AlignRight
                    text: root.nowClock
                    color: root.accentColor
                    font.family: "JetBrains Mono Nerd Font"
                    font.pixelSize: root.compact ? 24 : 31
                    font.bold: true
                }
                Label {
                    Layout.alignment: Qt.AlignRight
                    text: qsTr("IN FOCUS")
                    color: root.dimColor
                    font.pixelSize: 8
                    font.bold: true
                    font.letterSpacing: 1.5
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: backend.liveActive
            spacing: 8
            Label {
                Layout.fillWidth: true
                text: root.screenRunText
                color: root.screenRunWarn ? root.warningColor : root.dimColor
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: root.compact ? 9 : 10
                elide: Text.ElideRight
            }
            Label {
                text: qsTr("Time for a break")
                visible: root.screenRunWarn
                color: root.warningColor
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                font.bold: true
            }
        }
    }
}
