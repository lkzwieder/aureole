import QtQuick

// An eclipse with a bright ring and a satellite bead: light around a dark sun.
Item {
    id: root
    property color inkColor: "#dcd7ba"
    property color accentColor: "#dcd7ba"
    width: 34
    height: 34

    onInkColorChanged: canvas.requestPaint()
    onAccentColorChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: {
            let ctx = getContext("2d")
            let w = root.width
            let h = root.height
            ctx.clearRect(0, 0, w, h)
            let cx = w * 0.5
            let cy = h * 0.5
            let r = Math.min(w, h) * 0.36
            let tau = Math.PI * 2
            function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

            // Faint outer orbit.
            ctx.strokeStyle = rgba(root.inkColor, 0.32)
            ctx.lineWidth = 1
            ctx.save()
            ctx.translate(cx, cy)
            ctx.scale(1, 0.52)
            ctx.beginPath()
            ctx.arc(0, 0, w * 0.44, 0, tau)
            ctx.stroke()
            ctx.restore()

            // The bright ring, opened at one point where the satellite sits.
            ctx.strokeStyle = rgba(root.accentColor, 0.22)
            ctx.lineWidth = Math.max(3.2, r * 0.40)
            ctx.beginPath()
            ctx.arc(cx, cy, r, -Math.PI * 0.38, Math.PI * 0.82)
            ctx.stroke()
            ctx.strokeStyle = root.accentColor
            ctx.lineWidth = Math.max(1.4, r * 0.16)
            ctx.beginPath()
            ctx.arc(cx, cy, r, -Math.PI * 0.38, Math.PI * 0.82)
            ctx.stroke()

            // Dark core.
            ctx.fillStyle = rgba(root.inkColor, 0.18)
            ctx.beginPath()
            ctx.arc(cx, cy, r * 0.62, 0, tau)
            ctx.fill()

            // Satellite bead on the orbit.
            let a = -Math.PI * 0.58
            ctx.fillStyle = root.accentColor
            ctx.beginPath()
            ctx.arc(cx + Math.cos(a) * r * 1.28, cy + Math.sin(a) * r * 0.75, Math.max(1.8, r * 0.2), 0, tau)
            ctx.fill()
        }
    }
}
