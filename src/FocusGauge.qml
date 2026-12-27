import QtQuick
import QtQuick.Controls

// The day's focus index as a small open gauge: a single arc that fills with
// the score and a number set inside it.
Item {
    id: root
    property int score: 0
    property color accentColor: "#dcd7ba"
    property color inkColor: "#dcd7ba"
    property color dimColor: "#727169"
    property bool lightMode: false

    onScoreChanged: canvas.requestPaint()
    onAccentColorChanged: canvas.requestPaint()
    onInkColorChanged: canvas.requestPaint()
    onLightModeChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: {
            let ctx = getContext("2d")
            let w = root.width
            let h = root.height
            ctx.clearRect(0, 0, w, h)
            if (w < 24 || h < 24)
                return
            let cx = w / 2
            let cy = h / 2
            let r = Math.min(w, h) * 0.39
            let lw = Math.max(4, Math.min(w, h) * 0.075)
            let tau = Math.PI * 2
            function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

            ctx.strokeStyle = rgba(root.inkColor, root.lightMode ? 0.10 : 0.11)
            ctx.lineWidth = lw
            ctx.beginPath()
            ctx.arc(cx, cy, r, 0, tau)
            ctx.stroke()

            let frac = Math.max(0, Math.min(1, root.score / 100))
            if (frac > 0.004) {
                let sweep = -Math.PI / 2 + frac * tau
                ctx.lineCap = "round"
                ctx.strokeStyle = Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, root.lightMode ? 0.12 : 0.18)
                ctx.lineWidth = lw * 1.9
                ctx.beginPath()
                ctx.arc(cx, cy, r, -Math.PI / 2, sweep)
                ctx.stroke()
                ctx.strokeStyle = root.accentColor
                ctx.lineWidth = lw
                ctx.beginPath()
                ctx.arc(cx, cy, r, -Math.PI / 2, sweep)
                ctx.stroke()
                ctx.lineCap = "butt"
            }

            // Four quiet marks on the rim so the gauge reads as an instrument.
            ctx.strokeStyle = rgba(root.inkColor, 0.18)
            ctx.lineWidth = 1
            for (let i = 0; i < 12; ++i) {
                let a = (i / 12) * tau
                let r1 = Math.min(w, h) * 0.455
                let r2 = Math.min(w, h) * 0.48
                ctx.beginPath()
                ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1)
                ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2)
                ctx.stroke()
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: -3

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            text: root.score
            color: root.inkColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: Math.max(20, Math.min(32, Math.min(root.width, root.height) * 0.30))
            font.bold: true
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "/100"
            color: root.dimColor
            font.family: "JetBrains Mono Nerd Font"
            font.pixelSize: 9
        }
    }
}
