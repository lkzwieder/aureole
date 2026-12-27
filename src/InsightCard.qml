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
    readonly property var categoryNames: ({
        "Work": qsTr("Work"), "Code": qsTr("Code"), "Web": qsTr("Web"), "Comms": qsTr("Comms"),
        "Media": qsTr("Media"), "Creative": qsTr("Creative"), "Other": qsTr("Other")
    })
    function categoryLabel(key) {
        let _ = translator.language
        return categoryNames[key] || qsTr("Other")
    }
    readonly property string insightText: {
        let _ = translator.language
        if (!backend.hasData)
            return qsTr("Focus a window and the day starts writing itself.")
        if (backend.topCategoryKey === "" || backend.topCategoryShare <= 0)
            return qsTr("No clear lead yet.")
        let share = Math.round(backend.topCategoryShare * 100)
        return qsTr("%1 holds %2% of your screen time today.").arg(categoryLabel(backend.topCategoryKey)).arg(share)
    }
    readonly property string insightSecond: {
        let _ = translator.language
        if (!backend.hasData)
            return ""
        if (backend.baselineDays >= 1 && backend.baselineAvgSeconds > 0) {
            let diff = backend.todaySeconds - backend.baselineAvgSeconds
            if (diff >= 0)
                return qsTr("%1 above your 14-day average.").arg(compactDuration(diff))
            return qsTr("%1 below your 14-day average.").arg(compactDuration(-diff))
        }
        return qsTr("Your baseline builds over the next two weeks.")
    }

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 11 : 14
        spacing: 2

        Label {
            text: qsTr("READING THE DAY")
            color: root.accentColor
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 1.9
        }
        Label {
            objectName: "insight"
            Layout.fillWidth: true
            text: root.insightText
            color: root.inkColor
            font.family: "Adwaita Sans"
            font.pixelSize: root.compact ? 10 : 11
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Label {
            Layout.fillWidth: true
            visible: root.insightSecond !== ""
            text: root.insightSecond
            color: root.dimColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: root.compact ? 8 : 9
            elide: Text.ElideRight
        }
    }
}
