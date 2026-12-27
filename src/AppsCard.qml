import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    objectName: "appsCard"
    property bool compact: false
    property var chartColors: []
    property string selectedApp: ""
    property string selectedName: ""
    property var sites: []
    property bool extensionSuggested: false
    readonly property bool showingSites: selectedApp !== "" && sites.length > 0
    readonly property var rowsModel: showingSites ? sites : backend.apps
    signal rowChosen(int index)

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
    readonly property int appRowHeight: compact ? 30 : 40

    color: panelFill
    radius: theme.radius
    border.width: 1
    border.color: panelBorder
    clip: true

    function colorAt(index) {
        let list = root.chartColors
        if (!list || list.length === 0)
            return root.accentColor
        let i = ((index % list.length) + list.length) % list.length
        return list[i]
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
    function percentText(seconds, total) {
        let _ = translator.language
        return Math.round(seconds / Math.max(1, total) * 100) + "%"
    }
    readonly property var categoryNames: ({
        "Work": qsTr("Work"), "Code": qsTr("Code"), "Web": qsTr("Web"), "Comms": qsTr("Comms"),
        "Media": qsTr("Media"), "Creative": qsTr("Creative"), "Other": qsTr("Other")
    })
    function categoryLabel(key) {
        let _ = translator.language
        return categoryNames[key] || qsTr("Other")
    }
    function appName(app) {
        let _ = translator.language
        if (!app)
            return ""
        if (app.id === "__other")
            return qsTr("Other apps")
        return app.name
    }
    readonly property string emptyHint: backend.trackerOnline
                                             ? qsTr("Focus a window and the day will fill this orbit.")
                                             : qsTr("The tracker is not running. Start it with: systemctl --user enable --now gnomon-tracker")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? 12 : 16
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label {
                text: root.showingSites ? qsTr("WEBS IN %1").arg(root.selectedName) : qsTr("WHERE IT GOES")
                color: root.accentColor
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 1.9
                elide: Text.ElideRight
            }
            Item { Layout.fillWidth: true }
            Label {
                text: root.showingSites ? qsTr("%1 webs").arg(root.sites.length)
                                        : (backend.appCount > 0 ? qsTr("%1 apps").arg(backend.appCount) : "")
                color: root.dimColor
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: 10
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: appList
                objectName: "appList"
                anchors.fill: parent
                clip: true
                spacing: 2
                interactive: false
                model: root.rowsModel

                delegate: Rectangle {
                    id: appRow
                    required property int index
                    required property var modelData
                    property bool rowHovered: false
                    width: appList.width
                    height: root.appRowHeight
                    radius: Math.min(4, theme.radius)
                    color: modelData.id === root.selectedApp
                           ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.11)
                           : (rowHovered ? Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.045) : "transparent")

                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: parent.height - (root.compact ? 10 : 14)
                        radius: 1
                        color: root.colorAt(appRow.modelData.colorIndex)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 13
                        anchors.rightMargin: 4
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: root.appName(appRow.modelData)
                                color: appRow.modelData.id === root.selectedApp ? root.accentColor : root.inkColor
                                font.family: "Adwaita Sans"
                                font.pixelSize: root.compact ? 13 : 14
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                text: root.categoryLabel(appRow.modelData.categoryKey)
                                color: root.dimColor
                                font.pixelSize: root.compact ? 8 : 9
                                font.bold: true
                                font.letterSpacing: 1.1
                                elide: Text.ElideRight
                            }
                        }
                        Label {
                            text: root.compactDuration(appRow.modelData.seconds)
                            color: root.inkColor
                            opacity: 0.9
                            font.family: "JetBrains Mono Nerd Font"
                            font.pixelSize: root.compact ? 10 : 11
                        }
                        Label {
                            Layout.preferredWidth: root.compact ? 32 : 38
                            horizontalAlignment: Text.AlignRight
                            text: root.percentText(appRow.modelData.seconds, backend.todaySeconds)
                            color: root.accentColor
                            font.family: "JetBrains Mono Nerd Font"
                            font.pixelSize: root.compact ? 9 : 10
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 13
                        anchors.rightMargin: 4
                        height: 1.5
                        color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.07)
                        Rectangle {
                            width: parent.width * Math.min(1, appRow.modelData.seconds / Math.max(1, backend.todaySeconds))
                            height: parent.height
                            color: root.colorAt(appRow.modelData.colorIndex)
                            opacity: 0.9
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: appRow.rowHovered = true
                        onExited: appRow.rowHovered = false
                        onClicked: {
                            if (!root.showingSites)
                                root.rowChosen(appRow.index)
                        }
                    }
                }
            }

            Column {
                visible: backend.apps.length === 0
                anchors.centerIn: parent
                width: Math.min(parent.width - 16, 340)
                spacing: 8
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: qsTr("No screen time logged today yet")
                    color: root.inkColor
                    font.family: "Adwaita Sans"
                    font.pixelSize: root.compact ? 15 : 17
                    font.bold: true
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.emptyHint
                    color: root.dimColor
                    font.family: "JetBrains Mono Nerd Font"
                    font.pixelSize: 10
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? (root.compact ? 40 : 48) : 0
            visible: backend.categories.length > 0
            clip: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 5

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 7
                    clip: true
                    Row {
                        id: categoryRow
                        width: parent.width
                        height: parent.height
                        spacing: 2
                        Repeater {
                            model: backend.categories
                            delegate: Rectangle {
                                required property var modelData
                                width: Math.max(3, (categoryRow.width - Math.max(0, backend.categories.length - 1) * 2)
                                                   * modelData.seconds / Math.max(1, backend.todaySeconds))
                                height: categoryRow.height
                                radius: Math.min(3, theme.radius)
                                color: root.colorAt(modelData.colorIndex)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Repeater {
                        model: Math.min(3, backend.categories.length)
                        delegate: RowLayout {
                            required property int index
                            spacing: 5
                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                Layout.alignment: Qt.AlignVCenter
                                radius: 3
                                color: root.colorAt(backend.categories[index].colorIndex)
                            }
                            Label {
                                text: root.categoryLabel(backend.categories[index].key) + " "
                                      + root.percentText(backend.categories[index].seconds, backend.todaySeconds)
                                color: root.dimColor
                                font.family: "JetBrains Mono Nerd Font"
                                font.pixelSize: root.compact ? 8 : 9
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }

        Label {
            objectName: "extensionHint"
            Layout.fillWidth: true
            visible: root.extensionSuggested
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("Install the browser extension to see which webs take your time: gnomon browser install")
            color: root.dimColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: 9
        }
    }
}
