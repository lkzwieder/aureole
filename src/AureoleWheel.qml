import QtQuick
import QtQuick.Controls

// Twenty-four hours wrapped around one luminous ring. Every tracked span is a
// thread of light on its app's lane, coloured by the palette; the budget arc
// runs inside it, the present moment marks the rim. Hovering names an arc and
// clicking isolates its app in the rest of the observatory.
Item {
    id: root
    property var chartColors: []
    property var segments: []
    property real totalSeconds: 0
    property real budgetSeconds: 28800
    property double nowMs: Date.now()
    property string selectedApp: ""
    property string selectedName: ""
    property string selectedCategory: ""
    property real selectedSeconds: 0
    property string selectedPercent: ""
    property color inkColor: "#dcd7ba"
    property color dimColor: "#727169"
    property color accentColor: "#dcd7ba"
    property color deepColor: "#111116"
    property color warningColor: "#e0af68"
    property color dangerColor: "#f7768e"
    property bool lightMode: false
    property bool liveActive: false
    property bool idle: false
    property bool trackerOnline: false
    property bool animate: true
    property string currentApp: ""
    property string budgetStatusText: ""

    property string hoveredApp: ""
    property string hoveredName: ""
    property real hoveredSeconds: 0
    property real hoveredX: 0
    property real hoveredY: 0
    signal appClicked(string app)

    readonly property real span: Math.min(width, height)
    readonly property real centerX: width / 2
    readonly property real centerY: height / 2
    readonly property real outerR: span * 0.412
    readonly property real ringR: span * 0.345
    readonly property real bandW: Math.max(18, span * 0.05)
    readonly property real budgetR: span * 0.268
    readonly property real budgetW: Math.max(2.6, span * 0.0055)
    readonly property real centerFont: Math.max(32, Math.min(58, span * 0.088))
    readonly property real arcWidth: Math.max(9, span * 0.028)

    property bool showingSelected: selectedName !== ""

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
    readonly property string nowLabel: {
        if (liveActive)
            return qsTr("Now: %1").arg(currentApp)
        if (idle)
            return qsTr("Away from the screen")
        if (trackerOnline)
            return qsTr("No focused window")
        return qsTr("Tracker offline")
    }

    // The lists and the clock move every second, but a minute is a quarter of a
    // degree on the ring: repaint for a new span or a new minute only.
    readonly property string paintKey: segments.length + "|" + currentApp + "|" + Math.floor(nowMs / 60000)
    onPaintKeyChanged: wheelCanvas.requestPaint()
    onSelectedAppChanged: wheelCanvas.requestPaint()
    onChartColorsChanged: {
        wheelCanvas.requestPaint()
        astrolabeCanvas.requestPaint()
    }
    onAccentColorChanged: {
        wheelCanvas.requestPaint()
        astrolabeCanvas.requestPaint()
    }
    onInkColorChanged: {
        wheelCanvas.requestPaint()
        astrolabeCanvas.requestPaint()
    }
    onLightModeChanged: {
        wheelCanvas.requestPaint()
        astrolabeCanvas.requestPaint()
    }
    onBudgetSecondsChanged: wheelCanvas.requestPaint()
    onWidthChanged: wheelCanvas.requestPaint()
    onHeightChanged: wheelCanvas.requestPaint()
    onLiveActiveChanged: wheelCanvas.requestPaint()

    Canvas {
        id: wheelCanvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: {
            let ctx = getContext("2d")
            let w = root.width
            let h = root.height
            ctx.clearRect(0, 0, w, h)
            if (w < 120 || h < 120 || root.span < 120)
                return
            let cx = root.centerX
            let cy = root.centerY
            let outer = root.outerR
            let ring = root.ringR
            let band = root.bandW
            let budgetR = root.budgetR
            let budgetW = root.budgetW
            let pi = Math.PI
            let tau = Math.PI * 2
            function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

            // Light pooled behind the hub.
            let glow = ctx.createRadialGradient(cx, cy, ring * 0.12, cx, cy, ring * 1.28)
            glow.addColorStop(0, rgba(root.accentColor, root.lightMode ? 0.07 : 0.13))
            glow.addColorStop(0.5, rgba(root.accentColor, root.lightMode ? 0.02 : 0.04))
            glow.addColorStop(1, rgba(root.accentColor, 0))
            ctx.fillStyle = glow
            ctx.beginPath()
            ctx.arc(cx, cy, ring * 1.28, 0, tau)
            ctx.fill()

            // Thin orbital guides.
            ctx.strokeStyle = rgba(root.inkColor, 0.10)
            ctx.lineWidth = 1
            ctx.beginPath()
            ctx.arc(cx, cy, outer + 1, 0, tau)
            ctx.stroke()
            ctx.strokeStyle = rgba(root.inkColor, 0.065)
            ctx.beginPath()
            ctx.arc(cx, cy, ring - band * 0.64, 0, tau)
            ctx.stroke()

            // A soft halo around the track, then the track itself.
            ctx.beginPath()
            ctx.arc(cx, cy, ring, 0, tau)
            ctx.strokeStyle = rgba(root.accentColor, root.lightMode ? 0.035 : 0.055)
            ctx.lineWidth = band + 20
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(cx, cy, ring, 0, tau)
            ctx.strokeStyle = rgba(root.inkColor, 0.075)
            ctx.lineWidth = band + 3
            ctx.stroke()

            // Hour ticks: every sixth longer, with four labels.
            for (let hour = 0; hour < 24; ++hour) {
                let angle = -pi / 2 + (hour / 24) * tau
                let major = hour % 6 === 0
                let r1 = outer - (major ? 8 : 2)
                let r2 = outer + (major ? 8 : 4)
                ctx.beginPath()
                ctx.moveTo(cx + Math.cos(angle) * r1, cy + Math.sin(angle) * r1)
                ctx.lineTo(cx + Math.cos(angle) * r2, cy + Math.sin(angle) * r2)
                ctx.strokeStyle = rgba(major ? root.accentColor : root.inkColor, major ? 0.62 : 0.28)
                ctx.lineWidth = major ? 1.6 : 1
                ctx.stroke()
            }
            ctx.font = "500 " + Math.max(9, Math.min(12, ring * 0.052)) + "px 'JetBrains Mono Nerd Font', monospace"
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            ctx.fillStyle = rgba(root.inkColor, 0.55)
            let labels = ["00", "06", "12", "18"]
            for (let li = 0; li < 4; ++li) {
                let labelAngle = -pi / 2 + (li * 6 / 24) * tau
                let labelRadius = outer + Math.max(16, ring * 0.08)
                ctx.fillText(labels[li], cx + Math.cos(labelAngle) * labelRadius, cy + Math.sin(labelAngle) * labelRadius)
            }

            // The day's threads: each app keeps its own lane and colour.
            let palette = root.chartColors
            if (palette && palette.length > 0) {
                let arcs = root.segments
                // A span is a filled annular slice rather than a stroked arc:
                // short spans stay crisp slivers instead of round-capped blobs,
                // and the ring reads as one continuous stained-glass ribbon.
                function drawSlice(radius, thick, a0, a1) {
                    const rOut = radius + thick / 2
                    const rIn = Math.max(1, radius - thick / 2)
                    ctx.beginPath()
                    if (a1 - a0 >= tau - 0.0001) {
                        ctx.arc(cx, cy, rOut, 0, tau)
                        ctx.arc(cx, cy, rIn, tau, 0, true)
                    } else {
                        ctx.arc(cx, cy, rOut, a0, a1)
                        ctx.arc(cx, cy, rIn, a1, a0, true)
                    }
                    ctx.closePath()
                    ctx.fill()
                }
                for (let pass = 0; pass < 2; ++pass) {
                    for (let i = 0; i < arcs.length; ++i) {
                        let seg = arcs[i]
                        let chosen = root.selectedApp !== "" && seg.app === root.selectedApp
                        if ((pass === 0) === chosen)
                            continue
                        let startFrac = Math.max(0, Math.min(1, seg.startFrac))
                        let endFrac = Math.max(0, Math.min(1, seg.endFrac))
                        if (endFrac <= startFrac)
                            continue
                        let a0 = -pi / 2 + startFrac * tau
                        let a1 = -pi / 2 + endFrac * tau
                        let color = palette[Math.abs(seg.colorIndex || 0) % palette.length] || root.accentColor
                        let dimmed = root.selectedApp !== "" && !chosen
                        ctx.fillStyle = color
                        const thick = root.arcWidth * (chosen ? 1.16 : 1.0)
                        if (!dimmed && (chosen || seg.isLive)) {
                            ctx.globalAlpha = root.lightMode ? 0.12 : 0.17
                            drawSlice(ring, thick * 1.55, a0, a1)
                        }
                        ctx.globalAlpha = dimmed ? 0.18 : 0.95
                        drawSlice(ring, thick, a0, a1)
                        if (seg.isLive) {
                            const px = cx + Math.cos(a1) * ring
                            const py = cy + Math.sin(a1) * ring
                            ctx.globalAlpha = 0.17
                            ctx.beginPath()
                            ctx.arc(px, py, root.arcWidth * 0.86, 0, tau)
                            ctx.fill()
                            ctx.globalAlpha = 0.95
                            ctx.beginPath()
                            ctx.arc(px, py, root.arcWidth * 0.32, 0, tau)
                            ctx.fill()
                        }
                    }
                }
            }
            ctx.globalAlpha = 1

            // Budget arc inside the day ring: a quiet allowance filling up.
            if (root.budgetSeconds > 0) {
                ctx.beginPath()
                ctx.arc(cx, cy, budgetR, 0, tau)
                ctx.strokeStyle = rgba(root.inkColor, 0.065)
                ctx.lineWidth = budgetW + 2
                ctx.stroke()
                let frac = Math.max(0, Math.min(1, root.totalSeconds / root.budgetSeconds))
                if (frac > 0.001) {
                    let color = frac < 0.75 ? root.accentColor : (frac < 1.0 ? root.warningColor : root.dangerColor)
                    let b0 = -pi / 2
                    let b1 = -pi / 2 + frac * tau
                    ctx.strokeStyle = color
                    if (frac >= 0.75) {
                        ctx.globalAlpha = root.lightMode ? 0.10 : 0.15
                        ctx.lineWidth = budgetW + 7
                        ctx.beginPath()
                        ctx.arc(cx, cy, budgetR, b0, b1)
                        ctx.stroke()
                    }
                    ctx.globalAlpha = frac < 0.75 ? (root.lightMode ? 0.6 : 0.42) : 0.9
                    ctx.lineWidth = budgetW
                    ctx.beginPath()
                    if (frac > 0.999)
                        ctx.arc(cx, cy, budgetR, 0, tau)
                    else
                        ctx.arc(cx, cy, budgetR, b0, b1)
                    ctx.stroke()
                    ctx.fillStyle = color
                    ctx.beginPath()
                    ctx.arc(cx + Math.cos(b1) * budgetR, cy + Math.sin(b1) * budgetR, budgetW * 0.9, 0, tau)
                    ctx.fill()
                    ctx.globalAlpha = 1
                }
            }

            // The present moment: a needle across the rim with a bright bead.
            let now = new Date(root.nowMs)
            let nowFrac = (now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds() + now.getMilliseconds() / 1000) / 86400
            let nowAngle = -pi / 2 + nowFrac * tau
            let markInner = ring - band * 0.58
            let markOuter = outer + Math.min(14, ring * 0.09)
            ctx.strokeStyle = root.accentColor
            ctx.lineWidth = 1.7
            ctx.beginPath()
            ctx.moveTo(cx + Math.cos(nowAngle) * markInner, cy + Math.sin(nowAngle) * markInner)
            ctx.lineTo(cx + Math.cos(nowAngle) * markOuter, cy + Math.sin(nowAngle) * markOuter)
            ctx.stroke()
            const dotX = cx + Math.cos(nowAngle) * (markOuter + 3)
            const dotY = cy + Math.sin(nowAngle) * (markOuter + 3)
            const dotHalo = ctx.createRadialGradient(dotX, dotY, 0, dotX, dotY, 17)
            dotHalo.addColorStop(0, rgba(root.accentColor, root.lightMode ? 0.26 : 0.42))
            dotHalo.addColorStop(1, rgba(root.accentColor, 0))
            ctx.fillStyle = dotHalo
            ctx.beginPath()
            ctx.arc(dotX, dotY, 17, 0, tau)
            ctx.fill()
            ctx.fillStyle = root.accentColor
            ctx.beginPath()
            ctx.arc(dotX, dotY, 3.4, 0, tau)
            ctx.fill()
        }
    }

    // A slow astrolabe of fine ticks and three beads, turning inside the
    // budget ring without repainting the heavy canvas.
    Item {
        id: astrolabe
        anchors.centerIn: parent
        width: root.span * 0.56
        height: width
        visible: root.span > 120
        Timer {
            interval: 80
            repeat: true
            running: root.animate && root.visible && backend.awake
            onTriggered: astrolabe.rotation = (astrolabe.rotation + 0.2057) % 360
        }
        Canvas {
            id: astrolabeCanvas
            anchors.fill: parent
            renderTarget: Canvas.Image
            onPaint: {
                let ctx = getContext("2d")
                let w = width
                let h = height
                ctx.clearRect(0, 0, w, h)
                if (w < 40 || h < 40)
                    return
                let cx = w / 2
                let cy = h / 2
                let r = w * 0.44
                let tau = Math.PI * 2
                function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
                ctx.strokeStyle = rgba(root.inkColor, 0.16)
                ctx.lineWidth = 1
                let ticks = 72
                for (let i = 0; i < ticks; ++i) {
                    if (i % 3 === 0)
                        continue
                    let a = (i / ticks) * tau
                    let inner = i % 9 === 0 ? r - 5 : r - 2.5
                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(a) * inner, cy + Math.sin(a) * inner)
                    ctx.lineTo(cx + Math.cos(a) * r, cy + Math.sin(a) * r)
                    ctx.stroke()
                }
                ctx.strokeStyle = rgba(root.accentColor, 0.22)
                ctx.lineWidth = 1.2
                for (let i = 0; i < 3; ++i) {
                    let a0 = (i / 3) * tau + 0.12
                    ctx.beginPath()
                    ctx.arc(cx, cy, r + 6, a0, a0 + 0.72)
                    ctx.stroke()
                }
                let beads = [0.2, 0.53, 0.86]
                for (let i = 0; i < beads.length; ++i) {
                    let a = beads[i] * tau
                    let c = root.chartColors && root.chartColors.length > i
                            ? root.chartColors[(i * 2 + 1) % root.chartColors.length]
                            : root.accentColor
                    const bx = cx + Math.cos(a) * r
                    const by = cy + Math.sin(a) * r
                    const core = i === 1 ? 2.4 : 1.8
                    ctx.fillStyle = c
                    ctx.globalAlpha = root.lightMode ? 0.12 : 0.18
                    ctx.beginPath()
                    ctx.arc(bx, by, core * 2.8, 0, tau)
                    ctx.fill()
                    ctx.globalAlpha = 1
                    ctx.beginPath()
                    ctx.arc(bx, by, core, 0, tau)
                    ctx.fill()
                }
            }
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        preventStealing: true

        function locate(x, y) {
            let dx = x - root.centerX
            let dy = y - root.centerY
            let dist = Math.sqrt(dx * dx + dy * dy)
            if (Math.abs(dist - root.ringR) > root.bandW * 0.7)
                return null
            let angle = Math.atan2(dy, dx) + Math.PI / 2
            let frac = ((angle / (Math.PI * 2)) % 1 + 1) % 1
            let arcs = root.segments
            for (let i = 0; i < arcs.length; ++i) {
                if (frac >= arcs[i].startFrac && frac <= arcs[i].endFrac)
                    return arcs[i]
            }
            return null
        }

        onPositionChanged: function(mouse) {
            let seg = locate(mouse.x, mouse.y)
            if (seg) {
                root.hoveredApp = seg.app
                root.hoveredName = seg.name
                root.hoveredSeconds = seg.seconds
                root.hoveredX = mouse.x
                root.hoveredY = mouse.y
            } else {
                root.hoveredApp = ""
            }
        }
        onExited: root.hoveredApp = ""
        onClicked: function(mouse) {
            let seg = locate(mouse.x, mouse.y)
            if (seg)
                root.appClicked(seg.app)
        }
    }

    // The hub: today's total, or the chosen app, with the live pulse beneath.
    Column {
        anchors.centerIn: parent
        width: Math.min(root.width * 0.62, root.ringR * 1.62)
        spacing: Math.max(4, root.centerFont * 0.10)

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.showingSelected
                  ? root.compactDuration(root.selectedSeconds)
                  : root.compactDuration(root.totalSeconds)
            color: root.showingSelected ? root.selectedColor() : root.inkColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: root.centerFont
            font.bold: true
            elide: Text.ElideRight
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.showingSelected
                  ? root.selectedName
                  : qsTr("ON SCREEN TODAY")
            color: root.accentColor
            opacity: 0.9
            font.family: "Adwaita Sans"
            font.pixelSize: root.showingSelected ? Math.max(13, Math.min(18, root.span * 0.026)) : 10
            font.bold: true
            font.letterSpacing: root.showingSelected ? 0.4 : 2.2
            elide: Text.ElideRight
        }
        Item {
            width: 1
            height: Math.max(2, root.centerFont * 0.06)
        }
        Label {
            visible: root.showingSelected
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("%1 of today's screen time").arg(root.selectedPercent)
            color: root.dimColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: Math.max(9, Math.min(12, root.span * 0.017))
            elide: Text.ElideRight
        }
        Row {
            visible: !root.showingSelected
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 7
            Rectangle {
                width: 7
                height: 7
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: root.liveActive ? root.accentColor : Qt.rgba(root.dimColor.r, root.dimColor.g, root.dimColor.b, 0.8)
                opacity: root.liveActive ? 0.95 : 0.5
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.parent.width - 16)
                text: root.nowLabel
                color: root.liveActive ? root.inkColor : root.dimColor
                font.family: "JetBrains Mono Nerd Font"
                font.pixelSize: Math.max(10, Math.min(12, root.span * 0.019))
                elide: Text.ElideRight
            }
        }
        Label {
            visible: !root.showingSelected && root.budgetStatusText.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.budgetStatusText
            color: root.dimColor
            opacity: 1.0
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: Math.max(9, Math.min(11, root.span * 0.0165))
            elide: Text.ElideRight
        }
    }

    function selectedColor() {
        if (!root.selectedApp || !root.chartColors || root.chartColors.length === 0)
            return root.accentColor
        let idx = 0
        for (let i = 0; i < root.segments.length; ++i) {
            if (root.segments[i].app === root.selectedApp) {
                idx = Math.abs(root.segments[i].colorIndex || 0) % root.chartColors.length
                break
            }
        }
        return root.chartColors[idx] || root.accentColor
    }

    // Hover card beside the pointer, never pinned to a corner.
    Rectangle {
        visible: root.hoveredApp !== ""
        x: Math.min(root.width - width - 8, Math.max(8, root.hoveredX + 16))
        y: Math.min(root.height - height - 8, Math.max(8, root.hoveredY - height - 12))
        width: hoverLabel.implicitWidth + 22
        height: 30
        radius: Math.min(4, theme.radius)
        color: Qt.rgba(root.deepColor.r, root.deepColor.g, root.deepColor.b, 0.96)
        border.color: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.35)
        border.width: 1
        Label {
            id: hoverLabel
            anchors.centerIn: parent
            text: root.hoveredName + "  ·  " + root.compactDuration(root.hoveredSeconds)
            color: root.inkColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: 12
        }
    }
}
