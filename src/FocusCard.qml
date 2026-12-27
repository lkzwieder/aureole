import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    property bool compact: false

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

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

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
    readonly property string switchRateText: {
        let _ = translator.language
        return backend.switchRatePerHour.toLocaleString(Qt.locale(), 'f', 1)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 13 : 16
        spacing: 4

        Label {
            text: qsTr("FOCUS INDEX")
            color: root.accentColor
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 1.9
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            FocusGauge {
                Layout.preferredWidth: root.compact ? 100 : 136
                Layout.preferredHeight: root.compact ? 100 : 136
                Layout.alignment: Qt.AlignVCenter
                score: backend.focusScore
                accentColor: root.accentColor
                inkColor: root.inkColor
                dimColor: root.dimColor
                lightMode: root.lightMode
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: root.compact ? 4 : 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Deep focus")
                        color: root.dimColor
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.8
                        elide: Text.ElideRight
                    }
                    Label {
                        text: root.compactDuration(backend.deepSeconds)
                        color: root.inkColor
                        font.family: "JetBrains Mono Nerd Font"
                        font.pixelSize: root.compact ? 13 : 17
                        font.bold: true
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Switches / h")
                        color: root.dimColor
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.8
                        elide: Text.ElideRight
                    }
                    Label {
                        text: root.switchRateText
                        color: root.inkColor
                        font.family: "JetBrains Mono Nerd Font"
                        font.pixelSize: root.compact ? 13 : 17
                        font.bold: true
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Longest flow")
                        color: root.dimColor
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.8
                        elide: Text.ElideRight
                    }
                    Label {
                        text: root.compactDuration(backend.deepBlockSec)
                        color: root.inkColor
                        font.family: "JetBrains Mono Nerd Font"
                        font.pixelSize: root.compact ? 13 : 17
                        font.bold: true
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            visible: !root.compact
            text: qsTr("Deep focus: Work, Code or Creative held for 15 minutes or more.")
            color: root.dimColor
            font.pixelSize: 9
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }
}
