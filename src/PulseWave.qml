import QtQuick

// A small equalizer that only breathes while a live span is open. A low-rate
// timer moves the bars instead of ten 60 fps animations, keeping the GUI
// thread quiet.
Item {
    id: root
    property bool active: false
    property color barColor: "#dcd7ba"
    property bool lightMode: false
    property int tick: 0
    width: 60
    height: 24
    opacity: active ? 1 : 0.32

    Timer {
        interval: 120
        repeat: true
        running: root.active && backend.awake
        onTriggered: root.tick = (root.tick + 1) % 10000
    }

    Row {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        spacing: 3
        Repeater {
            model: [7, 14, 9, 20, 12, 22, 8, 17, 11, 19]
            delegate: Rectangle {
                required property int index
                required property var modelData
                width: 2.5
                radius: 1
                color: root.barColor
                opacity: 0.85
                readonly property real beat: 0.5 + 0.5 * Math.sin(root.tick * 0.85 + index * 1.7)
                height: root.active
                        ? Math.min(24, Math.max(3, modelData * (0.45 + 0.8 * beat)))
                        : modelData * 0.55
            }
        }
    }
}
