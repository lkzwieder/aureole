import QtQuick

// The room behind the instrument: a deep wash, slow colour veils drifting like
// an aurora, a faint dot grid, twinkling dust and a vignette. The heavy wash is
// painted once per size or theme change; the veils are small cached canvases
// the compositor moves, so the motion costs almost nothing.
Item {
    id: root
    property color baseColor: "#1f1f28"
    property color deepColor: "#111116"
    property color inkColor: "#dcd7ba"
    property color accentColor: "#dcd7ba"
    property bool lightMode: false
    property bool animate: true
    property var chartColors: []

    onBaseColorChanged: baseCanvas.requestPaint()
    onDeepColorChanged: baseCanvas.requestPaint()
    onInkColorChanged: baseCanvas.requestPaint()
    onAccentColorChanged: baseCanvas.requestPaint()
    onLightModeChanged: baseCanvas.requestPaint()
    onChartColorsChanged: {
        baseCanvas.requestPaint()
        veinBlue.requestPaint()
        veinMagenta.requestPaint()
        veinCyan.requestPaint()
    }
    onWidthChanged: baseCanvas.requestPaint()
    onHeightChanged: baseCanvas.requestPaint()

    function colorAt(index, fallback) {
        let list = root.chartColors
        if (!list || list.length === 0)
            return fallback
        return list[Math.abs(index) % list.length] || fallback
    }

    // The veils are blurs: painted small and scaled up they look the same and
    // cost a fraction of a window-sized image each.
    readonly property int veilSize: 256

    Canvas {
        id: baseCanvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: {
            let ctx = getContext("2d")
            let w = root.width
            let h = root.height
            ctx.clearRect(0, 0, w, h)
            if (w < 4 || h < 4)
                return
            let span = Math.max(w, h)
            function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

            let base = ctx.createLinearGradient(0, 0, w * 0.82, h)
            base.addColorStop(0, root.deepColor)
            base.addColorStop(0.46, root.baseColor)
            base.addColorStop(1, root.deepColor)
            ctx.fillStyle = base
            ctx.fillRect(0, 0, w, h)

            // A faint dot lattice gives the glass something to float over.
            ctx.fillStyle = rgba(root.inkColor, root.lightMode ? 0.07 : 0.085)
            let step = Math.max(34, Math.round(span / 38))
            for (let y = step * 0.5; y < h; y += step) {
                for (let x = step * 0.5; x < w; x += step) {
                    ctx.beginPath()
                    ctx.arc(x, y, 0.8, 0, Math.PI * 2)
                    ctx.fill()
                }
            }

            // Two thin diagonal sheens, like light across a dome.
            for (let k = 0; k < 2; ++k) {
                let y0 = h * (0.15 + k * 0.45)
                let sheen = ctx.createLinearGradient(w * 0.05, y0 + h * 0.25, w * 0.95, y0 - h * 0.12)
                sheen.addColorStop(0, rgba(root.inkColor, 0))
                sheen.addColorStop(0.47, rgba(root.inkColor, 0))
                sheen.addColorStop(0.50, rgba(root.inkColor, root.lightMode ? 0.03 : 0.026))
                sheen.addColorStop(0.53, rgba(root.inkColor, 0))
                sheen.addColorStop(1, rgba(root.inkColor, 0))
                ctx.fillStyle = sheen
                ctx.fillRect(0, y0, w, h * 0.55)
            }

            let vignette = ctx.createLinearGradient(0, h * 0.55, 0, h)
            vignette.addColorStop(0, rgba(root.deepColor, 0))
            vignette.addColorStop(1, rgba(root.deepColor, root.lightMode ? 0.10 : 0.55))
            ctx.fillStyle = vignette
            ctx.fillRect(0, 0, w, h)

            let topFade = ctx.createLinearGradient(0, 0, 0, h * 0.18)
            topFade.addColorStop(0, rgba(root.deepColor, root.lightMode ? 0.10 : 0.45))
            topFade.addColorStop(1, rgba(root.deepColor, 0))
            ctx.fillStyle = topFade
            ctx.fillRect(0, 0, w, h * 0.18)
        }
    }

    // Slow colour veils. Painted once at a fixed size, then drifted by GPU
    // transforms; each theme paints them from the palette's chart colours.
    Canvas {
        id: veinBlue
        property color tint: root.chartColors && root.chartColors.length > 2 ? root.chartColors[2] : root.accentColor
        readonly property real side: Math.max(root.width * 0.82, root.height * 1.18)
        width: root.veilSize
        height: width
        x: -side * 0.36
        y: -side * 0.30
        scale: side / width
        transformOrigin: Item.TopLeft
        renderTarget: Canvas.Image
        opacity: root.lightMode ? 0.42 : 1.0
        onTintChanged: veinBlue.requestPaint()
        onPaint: {
            let ctx = getContext("2d")
            let w = width
            let h = height
            ctx.clearRect(0, 0, w, h)
            let g = ctx.createRadialGradient(w * 0.5, h * 0.5, 0, w * 0.5, h * 0.5, w * 0.5)
            let a = root.lightMode ? 0.17 : 0.32
            g.addColorStop(0, Qt.rgba(tint.r, tint.g, tint.b, a))
            g.addColorStop(0.42, Qt.rgba(tint.r, tint.g, tint.b, a * 0.38))
            g.addColorStop(1, Qt.rgba(tint.r, tint.g, tint.b, 0))
            ctx.fillStyle = g
            ctx.fillRect(0, 0, w, h)
        }
    }

    Canvas {
        id: veinMagenta
        property color tint: root.chartColors && root.chartColors.length > 1 ? root.chartColors[1] : root.accentColor
        readonly property real side: Math.max(root.width * 0.72, root.height * 1.06)
        width: root.veilSize
        height: width
        x: root.width * 0.56
        y: -side * 0.26
        scale: side / width
        transformOrigin: Item.TopLeft
        renderTarget: Canvas.Image
        opacity: root.lightMode ? 0.36 : 0.9
        onTintChanged: veinMagenta.requestPaint()
        onPaint: {
            let ctx = getContext("2d")
            let w = width
            let h = height
            ctx.clearRect(0, 0, w, h)
            let g = ctx.createRadialGradient(w * 0.5, h * 0.5, 0, w * 0.5, h * 0.5, w * 0.5)
            let a = root.lightMode ? 0.15 : 0.25
            g.addColorStop(0, Qt.rgba(tint.r, tint.g, tint.b, a))
            g.addColorStop(0.44, Qt.rgba(tint.r, tint.g, tint.b, a * 0.36))
            g.addColorStop(1, Qt.rgba(tint.r, tint.g, tint.b, 0))
            ctx.fillStyle = g
            ctx.fillRect(0, 0, w, h)
        }
    }

    Canvas {
        id: veinCyan
        property color tint: root.chartColors && root.chartColors.length > 0 ? root.chartColors[0] : root.accentColor
        readonly property real side: Math.max(root.width * 0.8, root.height * 1.18)
        width: root.veilSize
        height: width
        x: root.width * 0.22
        y: root.height * 0.34
        scale: side / width
        transformOrigin: Item.TopLeft
        renderTarget: Canvas.Image
        opacity: root.lightMode ? 0.34 : 0.8
        onTintChanged: veinCyan.requestPaint()
        onPaint: {
            let ctx = getContext("2d")
            let w = width
            let h = height
            ctx.clearRect(0, 0, w, h)
            let g = ctx.createRadialGradient(w * 0.5, h * 0.5, 0, w * 0.5, h * 0.5, w * 0.5)
            let a = root.lightMode ? 0.14 : 0.22
            g.addColorStop(0, Qt.rgba(tint.r, tint.g, tint.b, a))
            g.addColorStop(0.45, Qt.rgba(tint.r, tint.g, tint.b, a * 0.34))
            g.addColorStop(1, Qt.rgba(tint.r, tint.g, tint.b, 0))
            ctx.fillStyle = g
            ctx.fillRect(0, 0, w, h)
        }
    }

    // Dust motes, hidden on light themes where they would read as specks.
    Repeater {
        model: [
            { fx: 0.06, fy: 0.22, r: 1.6, dur: 6200, phase: 0 },
            { fx: 0.14, fy: 0.64, r: 1.2, dur: 7400, phase: 900 },
            { fx: 0.22, fy: 0.12, r: 1.8, dur: 6900, phase: 2300 },
            { fx: 0.31, fy: 0.86, r: 1.3, dur: 5600, phase: 1500 },
            { fx: 0.40, fy: 0.20, r: 1.1, dur: 7800, phase: 3200 },
            { fx: 0.49, fy: 0.78, r: 1.7, dur: 6400, phase: 500 },
            { fx: 0.57, fy: 0.10, r: 1.2, dur: 7200, phase: 4100 },
            { fx: 0.64, fy: 0.52, r: 1.4, dur: 6000, phase: 1800 },
            { fx: 0.72, fy: 0.90, r: 1.2, dur: 8200, phase: 2700 },
            { fx: 0.81, fy: 0.28, r: 1.6, dur: 6700, phase: 700 },
            { fx: 0.89, fy: 0.70, r: 1.3, dur: 5900, phase: 3600 },
            { fx: 0.95, fy: 0.14, r: 1.1, dur: 7500, phase: 1200 },
            { fx: 0.18, fy: 0.42, r: 1.1, dur: 8500, phase: 4400 },
            { fx: 0.68, fy: 0.18, r: 1.3, dur: 7100, phase: 5200 },
            { fx: 0.84, fy: 0.48, r: 1.1, dur: 6300, phase: 2000 },
            { fx: 0.37, fy: 0.56, r: 1.2, dur: 7700, phase: 600 },
            { fx: 0.53, fy: 0.34, r: 1.0, dur: 6800, phase: 2900 },
            { fx: 0.10, fy: 0.84, r: 1.4, dur: 7300, phase: 3900 },
            { fx: 0.77, fy: 0.08, r: 1.0, dur: 6600, phase: 4700 },
            { fx: 0.92, fy: 0.36, r: 1.2, dur: 7900, phase: 900 },
            { fx: 0.27, fy: 0.32, r: 1.0, dur: 7000, phase: 3400 },
            { fx: 0.60, fy: 0.66, r: 1.1, dur: 6100, phase: 2500 }
        ]
        delegate: Rectangle {
            required property var modelData
            x: root.width * modelData.fx
            y: root.height * modelData.fy
            width: modelData.r
            height: width
            radius: width / 2
            color: root.inkColor
            opacity: root.lightMode ? 0 : 0.20 + 0.22 * Math.abs(Math.sin(modelData.phase))
            visible: !root.lightMode
        }
    }
}
