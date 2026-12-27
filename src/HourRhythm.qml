import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Every hour of today as a pillar. The current hour burns in the accent and
// the rest take the sky's blue, so the shape of the day reads at a glance.
Item {
    id: root
    property var hourly: []
    property int nowHour: new Date().getHours()
    property var chartColors: []
    property color inkColor: "#dcd7ba"
    property color dimColor: "#727169"
    property color accentColor: "#dcd7ba"
    property bool lightMode: false

    readonly property real maxSeconds: {
        let top = 1
        for (let i = 0; i < hourly.length; ++i) {
            if (hourly[i] > top)
                top = hourly[i]
        }
        return top
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Repeater {
            model: 24
            delegate: Item {
                id: hourCell
                required property int index
                Layout.fillWidth: true
                Layout.fillHeight: true

                readonly property real plotHeight: Math.max(6, height - 14)
                readonly property real seconds: index < root.hourly.length ? root.hourly[index] : 0
                readonly property real barHeight: seconds > 0
                    ? Math.max(2.5, plotHeight * seconds / root.maxSeconds)
                    : 1.5
                readonly property bool current: index === root.nowHour
                readonly property color barColor: current
                    ? root.accentColor
                    : (root.chartColors.length > 5 ? root.chartColors[5] : root.accentColor)

                Label {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: index % 3 === 0 ? (index < 10 ? "0" + index : "" + index) : ""
                    color: hourCell.current ? root.accentColor : root.dimColor
                    opacity: hourCell.current ? 0.95 : 0.55
                    font.family: "JetBrains Mono Nerd Font"
                    font.pixelSize: 9
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 13
                    width: Math.max(3, Math.min(18, parent.width * 0.44))
                    height: Math.min(hourCell.plotHeight, hourCell.barHeight)
                    radius: Math.min(3, theme.radius)
                    opacity: hourCell.current ? 1.0 : (hourCell.seconds > 0 ? 0.62 : 0.32)
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: hourCell.current ? Qt.lighter(hourCell.barColor, 1.12)
                                                    : Qt.rgba(hourCell.barColor.r, hourCell.barColor.g, hourCell.barColor.b, 0.95)
                        }
                        GradientStop {
                            position: 1.0
                            color: Qt.rgba(hourCell.barColor.r, hourCell.barColor.g, hourCell.barColor.b, 0.18)
                        }
                    }
                    Rectangle {
                        visible: hourCell.current
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 1
                        height: 2
                        radius: 1
                        color: Qt.rgba(1, 1, 1, 0.55)
                    }
                }
            }
        }
    }
}
