import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    property bool compact: false
    signal editRequested()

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

    readonly property bool budgetOver: backend.budgetRemainingSeconds < 0
    readonly property string budgetHeadline: budgetOver
        ? qsTr("%1 over").arg(compactDuration(-backend.budgetRemainingSeconds))
        : qsTr("%1 left").arg(compactDuration(backend.budgetRemainingSeconds))
    readonly property string budgetSub: qsTr("%1 budget").arg(compactDuration(backend.budgetSeconds))
    readonly property string budgetErrorText: backend.configError !== "" ? qsTr("Could not save the budget") : ""
    readonly property real budgetFraction: Math.max(0, Math.min(1, backend.todaySeconds / Math.max(1, backend.budgetSeconds)))
    readonly property color budgetBarColor: budgetFraction < 0.75 ? accentColor : (budgetFraction < 1 ? warningColor : dangerColor)

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.editRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 12 : 14
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label {
                text: qsTr("DAILY BUDGET")
                color: root.accentColor
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.9
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 18
                radius: Math.min(4, theme.radius)
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.24)
                Label {
                    anchors.centerIn: parent
                    text: "B"
                    color: root.dimColor
                    font.family: "JetBrains Mono Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label {
                objectName: "budgetHeadline"
                text: root.budgetHeadline
                color: root.budgetOver ? root.dangerColor : root.inkColor
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: root.compact ? 20 : 24
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            Label {
                Layout.alignment: Qt.AlignBottom
                text: root.budgetSub
                color: root.dimColor
                font.pixelSize: root.compact ? 9 : 10
                elide: Text.ElideRight
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.09)
            }
            Rectangle {
                width: parent.width * root.budgetFraction
                height: parent.height
                radius: height / 2
                color: root.budgetBarColor
                opacity: 0.95
            }
        }

        Label {
            visible: root.budgetErrorText !== ""
            text: root.budgetErrorText
            color: root.dangerColor
            font.pixelSize: 10
        }
    }
}
