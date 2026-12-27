import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Seven pillars, oldest on the left and today on the right, with a dashed line
// for the two-week average when there is a baseline to compare against.
Item {
    id: root
    property var week: []
    property real baselineAvgSeconds: 0
    property int baselineDays: 0
    property var dateLocale: Qt.locale()
    property var chartColors: []
    property color inkColor: "#dcd7ba"
    property color dimColor: "#727169"
    property color accentColor: "#dcd7ba"
    property color faintColor: "#363646"
    property bool lightMode: false

    readonly property real plotTop: 16
    readonly property real plotBottom: Math.max(40, height - 20)
    readonly property real plotHeight: Math.max(8, plotBottom - plotTop)
    readonly property real maxSeconds: {
        let top = Math.max(1, baselineDays > 0 ? baselineAvgSeconds : 1)
        for (let i = 0; i < week.length; ++i) {
            if (week[i].seconds > top)
                top = week[i].seconds
        }
        return top
    }

    onMaxSecondsChanged: grid.requestPaint()
    onBaselineAvgSecondsChanged: grid.requestPaint()
    onBaselineDaysChanged: grid.requestPaint()
    onInkColorChanged: grid.requestPaint()
    onAccentColorChanged: grid.requestPaint()
    onWidthChanged: grid.requestPaint()
    onHeightChanged: grid.requestPaint()

    function compactDuration(seconds) {
        if (seconds <= 0)
            return ""
        let hours = Math.floor(seconds / 3600)
        let minutes = Math.floor((seconds % 3600) / 60)
        if (hours > 0)
            return hours + "h " + (minutes < 10 ? "0" : "") + minutes + "m"
        return Math.max(1, Math.floor(seconds / 60)) + "m"
    }

    Canvas {
        id: grid
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: {
            let ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (width < 10 || height < 10)
                return
            for (let row = 1; row <= 3; ++row) {
                let y = Math.round(root.plotTop + root.plotHeight * row / 4) + 0.5
                ctx.strokeStyle = Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.065)
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.moveTo(0, y)
                ctx.lineTo(width, y)
                ctx.stroke()
            }
            if (root.baselineDays > 0 && root.baselineAvgSeconds > 1 && root.maxSeconds > 0) {
                let y = root.plotBottom - root.plotHeight * Math.min(1, root.baselineAvgSeconds / root.maxSeconds)
                ctx.strokeStyle = Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.42)
                ctx.lineWidth = 1
                ctx.beginPath()
                for (let x = 0; x < width; x += 9) {
                    ctx.moveTo(x, y)
                    ctx.lineTo(Math.min(x + 5, width), y)
                }
                ctx.stroke()
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Repeater {
            model: root.week
            delegate: Item {
                id: dayCell
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.fillHeight: true

                readonly property color barColor: modelData.isToday
                    ? root.accentColor
                    : (root.chartColors.length > 2 ? root.chartColors[2] : root.accentColor)
                readonly property real barHeight: modelData.seconds > 0
                    ? Math.max(4, root.plotHeight * modelData.seconds / root.maxSeconds)
                    : 2
                readonly property real columnWidth: Math.min(24, Math.max(8, width * 0.42))

                Label {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.compactDuration(modelData.seconds)
                    visible: text.length > 0
                    color: modelData.isToday ? root.inkColor : root.dimColor
                    opacity: 0.82
                    font.family: "JetBrains Mono Nerd Font"
                    font.pixelSize: 9
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, parent.width - 2)
                    horizontalAlignment: Text.AlignHCenter
                }

                Rectangle {
                    id: track
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.plotTop
                    width: dayCell.columnWidth
                    height: root.plotHeight
                    radius: Math.min(4, theme.radius)
                    color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.035)
                    border.color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.06)
                    border.width: 1
                }

                Rectangle {
                    anchors.horizontalCenter: track.horizontalCenter
                    anchors.bottom: track.bottom
                    anchors.bottomMargin: 2
                    width: track.width + 7
                    height: bar.height
                    radius: Math.min(6, theme.radius)
                    color: Qt.rgba(dayCell.barColor.r, dayCell.barColor.g, dayCell.barColor.b, dayCell.modelData.isToday ? 0.16 : 0.07)
                }

                Rectangle {
                    id: bar
                    objectName: "weekBar" + dayCell.index
                    anchors.horizontalCenter: track.horizontalCenter
                    anchors.bottom: track.bottom
                    anchors.bottomMargin: 2
                    width: track.width
                    height: Math.max(2, Math.min(root.plotHeight, dayCell.barHeight) - 2)
                    radius: Math.min(3, theme.radius)
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: dayCell.modelData.isToday ? dayCell.barColor : Qt.lighter(dayCell.barColor, 1.16)
                        }
                        GradientStop {
                            position: 1.0
                            color: Qt.rgba(dayCell.barColor.r, dayCell.barColor.g, dayCell.barColor.b, 0.22)
                        }
                    }
                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 1
                        height: 2
                        radius: 1
                        color: Qt.rgba(1, 1, 1, dayCell.modelData.isToday ? 0.5 : 0.24)
                    }
                }

                Label {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: dayCell.modelData.isToday ? qsTr("Today") : root.dateLocale.toString(new Date(dayCell.modelData.atMs), "ddd")
                    color: dayCell.modelData.isToday ? root.accentColor : root.dimColor
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.bold: dayCell.modelData.isToday
                    font.letterSpacing: 0.5
                }
            }
        }
    }
}
