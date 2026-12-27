import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1440
    height: 900
    minimumWidth: 1120
    minimumHeight: 720
    visible: true
    title: "Aureole"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property bool lightMode: theme.light
    readonly property bool compact: height < 820 || width < 1280
    readonly property bool portrait: height > width * 1.12
    readonly property string languageTag: translator.language
    readonly property var dateLocale: Qt.locale(languageTag === "da" ? "da-DK" : languageTag === "ar" ? "ar-AE" : languageTag === "es" ? "es-AR" : languageTag)
    readonly property color deepColor: lightMode ? Qt.darker(theme.background, 1.035)
                                                : (theme.colors.darker_background || Qt.darker(theme.background, 1.24))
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
    readonly property real leftWidth: Math.max(290, Math.min(340, width * 0.24))
    readonly property real rightWidth: Math.max(300, Math.min(368, width * 0.26))

    // Data colours follow the palette, not fixed hex values, so a theme switch
    // repaints every wheel, pillar and veil together.
    readonly property var chartColors: {
        let c = theme.colors
        if (lightMode) {
            return [c.cyan || c.blue, c.magenta || c.purple || c.blue, c.blue, c.green, c.yellow || c.orange,
                    c.orange || c.yellow, c.red, c.muted || c.dark_foreground || c.blue]
        }
        return [c.bright_cyan || c.cyan, c.bright_magenta || c.magenta || c.purple, c.bright_blue || c.blue,
                c.bright_green || c.green, c.bright_yellow || c.yellow, c.orange || c.yellow,
                c.bright_red || c.red, c.muted || c.light_foreground || c.blue]
    }

    property double nowMs: backend.clockMs()
    property bool zen: false
    property string selectedApp: ""
    readonly property bool typing: budgetDialog.opened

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
        let _ = languageTag
        return Math.round(seconds / Math.max(1, total) * 100) + "%"
    }
    readonly property var categoryNames: ({
        "Work": qsTr("Work"),
        "Code": qsTr("Code"),
        "Web": qsTr("Web"),
        "Comms": qsTr("Comms"),
        "Media": qsTr("Media"),
        "Creative": qsTr("Creative"),
        "Other": qsTr("Other")
    })
    function categoryLabel(key) {
        let _ = languageTag
        return categoryNames[key] || qsTr("Other")
    }
    function appName(app) {
        let _ = languageTag
        if (!app)
            return ""
        if (app.id === "__other")
            return qsTr("Other apps")
        return app.name
    }
    function selectStep(delta) {
        let ids = []
        for (let i = 0; i < backend.apps.length; ++i) {
            if (backend.apps[i].id !== "__other")
                ids.push(backend.apps[i].id)
        }
        if (ids.length === 0)
            return
        let idx = ids.indexOf(selectedApp)
        if (idx === -1)
            idx = delta > 0 ? 0 : ids.length - 1
        else
            idx = (idx + delta + ids.length) % ids.length
        selectedApp = ids[idx]
    }
    function toggleAppSelection(appId) {
        selectedApp = selectedApp === appId ? "" : appId
    }
    function selectRow(index) {
        if (index < 0 || index >= backend.apps.length)
            return
        let id = backend.apps[index].id
        if (id === "__other")
            selectedApp = ""
        else
            toggleAppSelection(id)
    }
    function toggleFullScreen() {
        if (win.visibility === Window.FullScreen)
            win.showNormal()
        else
            win.showFullScreen()
    }

    readonly property string dateText: {
        let _ = languageTag
        return dateLocale.toString(new Date(nowMs), "dddd d MMMM")
    }
    readonly property string clockText: {
        let _ = languageTag
        return dateLocale.toString(new Date(nowMs), "HH:mm")
    }

    readonly property var selectedInfo: {
        if (selectedApp === "")
            return null
        for (let i = 0; i < backend.apps.length; ++i) {
            let a = backend.apps[i]
            if (a.id === selectedApp)
                return { id: a.id, name: appName(a), categoryKey: a.categoryKey, seconds: a.seconds }
        }
        let seconds = 0
        let name = ""
        let categoryKey = ""
        for (let j = 0; j < backend.timeline.length; ++j) {
            let seg = backend.timeline[j]
            if (seg.app === selectedApp) {
                seconds += seg.seconds
                name = seg.name
                categoryKey = seg.categoryKey
            }
        }
        if (seconds > 0)
            return { id: selectedApp, name: name, categoryKey: categoryKey, seconds: seconds }
        return null
    }
    readonly property var selectedSites: {
        let all = backend.sites
        if (selectedApp === "")
            return []
        return backend.sitesFor(selectedApp)
    }
    readonly property bool browserSelected: selectedApp !== "" && backend.isBrowserApp(selectedApp)
    readonly property bool extensionSuggested: backend.trackerOnline && !backend.extensionSeen
    readonly property string selectedName: selectedInfo ? selectedInfo.name : ""
    readonly property string selectedCategory: selectedInfo ? categoryLabel(selectedInfo.categoryKey) : ""
    readonly property real selectedSeconds: selectedInfo ? selectedInfo.seconds : 0
    readonly property string selectedPercent: selectedInfo ? percentText(selectedSeconds, backend.todaySeconds) : ""
    readonly property string budgetStatusText: backend.budgetRemainingSeconds < 0
        ? qsTr("%1 over").arg(compactDuration(-backend.budgetRemainingSeconds))
        : qsTr("%1 left").arg(compactDuration(backend.budgetRemainingSeconds))

    Timer {
        interval: 1000
        running: win.visible && backend.awake
        triggeredOnStart: true
        repeat: true
        onTriggered: win.nowMs = backend.clockMs()
    }

    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "F1"; enabled: !win.typing; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Escape"; onActivated: {
        if (budgetDialog.opened)
            budgetDialog.reject()
        else if (help.opened)
            help.close()
        else if (win.selectedApp !== "")
            win.selectedApp = ""
        else if (win.zen)
            win.zen = false
    } }
    Shortcut { sequence: "Q"; enabled: !win.typing && !help.opened; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; enabled: !win.typing && !help.opened; onActivated: win.zen = !win.zen }
    Shortcut { sequence: "Up"; enabled: !win.typing && !help.opened; onActivated: win.selectStep(-1) }
    Shortcut { sequence: "Down"; enabled: !win.typing && !help.opened; onActivated: win.selectStep(1) }
    Shortcut { sequence: "B"; enabled: !win.typing && !help.opened; onActivated: budgetDialog.open() }
    Shortcut { sequence: "F"; enabled: !win.typing && !help.opened; onActivated: win.toggleFullScreen() }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        AuroraBackdrop {
            anchors.fill: parent
            baseColor: theme.background
            deepColor: win.deepColor
            inkColor: win.inkColor
            accentColor: win.accentColor
            lightMode: win.lightMode
            chartColors: win.chartColors
            animate: win.visible
        }

        ColumnLayout {
            visible: !win.zen
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: win.compact ? 10 : 12

            // Top bar: eclipse mark, wordmark, live pill, date and clock.
            RowLayout {
                id: topBar
                Layout.fillWidth: true
                Layout.preferredHeight: win.compact ? 38 : 44
                spacing: 12

                Logomark {
                    Layout.preferredWidth: win.compact ? 28 : 32
                    Layout.preferredHeight: win.compact ? 28 : 32
                    inkColor: win.dimColor
                    accentColor: win.accentColor
                }
                ColumnLayout {
                    spacing: 0
                    Label {
                        text: "AUREOLE"
                        color: win.inkColor
                        font.family: "Adwaita Sans"
                        font.pixelSize: win.compact ? 17 : 20
                        font.bold: true
                        font.letterSpacing: 5
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("YOUR ATTENTION IN ORBIT")
                        color: win.dimColor
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 1.8
                        elide: Text.ElideRight
                    }
                }
                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 27
                    Layout.preferredWidth: statusRow.implicitWidth + 24
                    radius: height / 2
                    color: Qt.rgba(win.inkColor.r, win.inkColor.g, win.inkColor.b, 0.035)
                    border.width: 1
                    border.color: !backend.trackerOnline
                                  ? Qt.rgba(win.dangerColor.r, win.dangerColor.g, win.dangerColor.b, 0.55)
                                  : Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, backend.idle ? 0.25 : 0.4)

                    RowLayout {
                        id: statusRow
                        anchors.centerIn: parent
                        spacing: 8
                        Rectangle {
                            Layout.preferredWidth: 7
                            Layout.preferredHeight: 7
                            Layout.alignment: Qt.AlignVCenter
                            radius: 4
                            property bool blinkOn: true
                            color: !backend.trackerOnline ? win.dangerColor : (backend.idle ? win.dimColor : win.accentColor)
                            opacity: backend.trackerOnline && !backend.idle ? (blinkOn ? 1.0 : 0.35) : 0.75
                            Timer {
                                interval: 900
                                repeat: true
                                running: backend.awake && backend.trackerOnline && !backend.idle
                                onTriggered: parent.blinkOn = !parent.blinkOn
                            }
                        }
                        Label {
                            text: !backend.trackerOnline ? qsTr("TRACKER OFFLINE")
                                                         : (backend.idle ? qsTr("AWAY") : qsTr("LIVE"))
                            color: !backend.trackerOnline ? win.dangerColor
                                                          : (backend.idle ? win.dimColor : win.accentColor)
                            font.family: "JetBrains Mono Nerd Font"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.3
                        }
                    }
                }

                ColumnLayout {
                    spacing: 0
                    Label {
                        Layout.alignment: Qt.AlignRight
                        Layout.fillWidth: true
                        text: win.dateText
                        color: win.inkColor
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.bold: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.alignment: Qt.AlignRight
                        Layout.fillWidth: true
                        text: win.clockText
                        color: win.accentColor
                        font.family: "JetBrains Mono Nerd Font"
                        font.pixelSize: 11
                        horizontalAlignment: Text.AlignRight
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 27
                    Layout.preferredHeight: 27
                    radius: 14
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(win.inkColor.r, win.inkColor.g, win.inkColor.b, 0.22)
                    Label {
                        anchors.centerIn: parent
                        text: "?"
                        color: win.dimColor
                        font.family: "JetBrains Mono Nerd Font"
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: help.opened ? help.close() : help.open()
                    }
                }
            }

            // Wide observatory: three columns around the wheel.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !win.portrait

                RowLayout {
                    anchors.fill: parent
                    spacing: win.compact ? 10 : 14

                    ColumnLayout {
                        Layout.preferredWidth: win.leftWidth
                        Layout.fillWidth: false
                        Layout.minimumWidth: 288
                        Layout.fillHeight: true
                        spacing: win.compact ? 10 : 12

                        NowCard {
                            Layout.fillWidth: true
                            Layout.preferredHeight: win.compact ? 136 : 160
                            compact: win.compact
                        }
                        FocusCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 190
                            compact: win.compact
                        }
                        BudgetCard {
                            Layout.fillWidth: true
                            Layout.preferredHeight: win.compact ? 90 : 104
                            compact: win.compact
                            onEditRequested: budgetDialog.open()
                        }
                    }

                    WheelCard {
                        objectName: "wheel"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        chartColors: win.chartColors
                        nowMs: win.nowMs
                        selectedApp: win.selectedApp
                        selectedName: win.selectedName
                        selectedCategory: win.selectedCategory
                        selectedSeconds: win.selectedSeconds
                        selectedPercent: win.selectedPercent
                        budgetStatusText: win.budgetStatusText
                        animate: win.visible
                        onAppClicked: function(app) { win.toggleAppSelection(app) }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: win.rightWidth
                        Layout.fillWidth: false
                        Layout.minimumWidth: 294
                        Layout.fillHeight: true
                        spacing: win.compact ? 10 : 12

                        AppsCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 210
                            compact: win.compact
                            chartColors: win.chartColors
                            selectedApp: win.selectedApp
                            selectedName: win.selectedName
                            sites: win.browserSelected ? win.selectedSites : []
                            extensionSuggested: win.extensionSuggested
                            onRowChosen: function(index) { win.selectRow(index) }
                        }
                        WeekCard {
                            Layout.fillWidth: true
                            Layout.preferredHeight: win.compact ? 124 : 148
                            compact: win.compact
                            chartColors: win.chartColors
                            dateLocale: win.dateLocale
                        }
                        InsightCard {
                            Layout.fillWidth: true
                            Layout.preferredHeight: win.compact ? 66 : 80
                            compact: win.compact
                        }
                    }
                }
            }

            // Tall observatory: the wheel spans the width, then summaries
            // and the ledger share two rows underneath.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.portrait

                ColumnLayout {
                    anchors.fill: parent
                    spacing: win.compact ? 10 : 12

                    WheelCard {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(win.width - 48, Math.round(win.height * 0.42))
                        chartColors: win.chartColors
                        nowMs: win.nowMs
                        selectedApp: win.selectedApp
                        selectedName: win.selectedName
                        selectedCategory: win.selectedCategory
                        selectedSeconds: win.selectedSeconds
                        selectedPercent: win.selectedPercent
                        budgetStatusText: win.budgetStatusText
                        animate: win.visible
                        onAppClicked: function(app) { win.toggleAppSelection(app) }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: win.compact ? 152 : 176
                        spacing: win.compact ? 10 : 12

                        NowCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            compact: win.compact
                        }
                        FocusCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            compact: win.compact
                        }
                        BudgetCard {
                            Layout.preferredWidth: Math.min(250, win.leftWidth)
                            Layout.fillWidth: false
                            Layout.fillHeight: true
                            compact: win.compact
                            onEditRequested: budgetDialog.open()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: win.compact ? 10 : 12

                        AppsCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            compact: win.compact
                            chartColors: win.chartColors
                            selectedApp: win.selectedApp
                            selectedName: win.selectedName
                            sites: win.browserSelected ? win.selectedSites : []
                            extensionSuggested: win.extensionSuggested
                            onRowChosen: function(index) { win.selectRow(index) }
                        }
                        ColumnLayout {
                            Layout.preferredWidth: Math.min(win.rightWidth + 20, 320)
                            Layout.fillWidth: false
                            Layout.fillHeight: true
                            spacing: win.compact ? 10 : 12

                            WeekCard {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 124
                                compact: win.compact
                                chartColors: win.chartColors
                                dateLocale: win.dateLocale
                            }
                            InsightCard {
                                Layout.fillWidth: true
                                Layout.preferredHeight: win.compact ? 66 : 80
                                compact: win.compact
                            }
                        }
                    }
                }
            }

            // Bottom strip: the 24-hour rhythm.
            RhythmCard {
                Layout.fillWidth: true
                Layout.preferredHeight: win.compact ? 76 : 92
                compact: win.compact
                chartColors: win.chartColors
                nowMs: win.nowMs
            }
        }

        // Immersion: the wheel alone, huge, in the aurora.
        Item {
            visible: win.zen
            anchors.fill: parent

            WheelCard {
                objectName: "zenWheel"
                anchors.fill: parent
                anchors.margins: win.compact ? 14 : 20
                chartColors: win.chartColors
                nowMs: win.nowMs
                selectedApp: win.selectedApp
                selectedName: win.selectedName
                selectedCategory: win.selectedCategory
                selectedSeconds: win.selectedSeconds
                selectedPercent: win.selectedPercent
                budgetStatusText: win.budgetStatusText
                animate: win.visible
                onAppClicked: function(app) { win.toggleAppSelection(app) }
            }
        }
    }

    // Shortcut sheet.
    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        Overlay.modal: Rectangle {
            color: theme.light ? "#33000000" : "#99000000"
        }
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
        }

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: "AUREOLE"
                color: theme.accent
                font.family: "Adwaita Sans"
                font.pixelSize: 15
                font.bold: true
                font.letterSpacing: 4
            }
            Repeater {
                model: [
                    { keys: "Space", action: qsTr("Enter or leave immersion") },
                    { keys: "↑ ↓", action: qsTr("Choose an app") },
                    { keys: qsTr("Click"), action: qsTr("Isolate an app on the wheel") },
                    { keys: "Esc", action: qsTr("Clear the choice or leave immersion") },
                    { keys: "B", action: qsTr("Set the daily budget") },
                    { keys: "F", action: qsTr("Toggle full screen") },
                    { keys: "? / F1", action: qsTr("Show or hide these shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 24

                    Label {
                        Layout.preferredWidth: 78
                        text: modelData.keys
                        color: theme.accent
                        font.family: "JetBrains Mono Nerd Font"
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Label {
                        text: modelData.action
                        color: theme.foreground
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    // Daily budget dialog.
    Dialog {
        id: budgetDialog
        objectName: "budgetDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        title: qsTr("Daily budget")
        Material.roundedScale: theme.radius
        Overlay.modal: Rectangle {
            color: theme.light ? "#33000000" : "#99000000"
        }
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
        }
        onOpened: {
            budgetField.text = Math.round(backend.budgetSeconds / 60)
            budgetField.forceActiveFocus()
            budgetField.selectAll()
        }
        onAccepted: {
            let minutes = parseInt(budgetField.text, 10)
            if (!isNaN(minutes))
                backend.setBudgetMinutes(minutes)
        }

        ColumnLayout {
            spacing: 10
            implicitWidth: 330
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("Screen time allowance for the day, in minutes")
                color: theme.foreground
                font.family: "Adwaita Sans"
                font.pixelSize: 12
            }
            TextField {
                id: budgetField
                objectName: "budgetField"
                Layout.fillWidth: true
                horizontalAlignment: TextInput.AlignHCenter
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: 20
                validator: IntValidator { bottom: 15; top: 1440 }
                inputMethodHints: Qt.ImhDigitsOnly
                placeholderText: "480"
                onAccepted: budgetDialog.accept()
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("From 15 minutes to 24 hours")
                color: theme.colors.muted || theme.colors.dark_foreground || theme.foreground
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: 10
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }
                Button {
                    id: cancelBudgetButton
                    text: qsTr("Cancel")
                    flat: true
                    focusPolicy: Qt.NoFocus
                    background: Item {}
                    onClicked: budgetDialog.reject()
                    contentItem: Label {
                        text: cancelBudgetButton.text
                        font: cancelBudgetButton.font
                        color: theme.foreground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
                Button {
                    id: saveBudgetButton
                    text: qsTr("Save")
                    focusPolicy: Qt.NoFocus
                    onClicked: budgetDialog.accept()
                    background: Rectangle {
                        implicitWidth: 78
                        implicitHeight: 34
                        radius: theme.radius
                        color: theme.accent
                    }
                    contentItem: Label {
                        text: saveBudgetButton.text
                        font: saveBudgetButton.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
