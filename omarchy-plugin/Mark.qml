import QtQuick
import QtQuick.Shapes

// Aureole's eclipse: an open ring around a dark sun, with a bead in the gap.
Item {
  id: root
  property color color: "white"

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.color
      strokeWidth: root.width * 0.12
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: root.width / 2; centerY: root.height / 2
        radiusX: root.width * 0.42; radiusY: root.height * 0.42
        startAngle: -60; sweepAngle: 250
      }
    }
  }
  Rectangle {
    anchors.centerIn: parent
    width: root.width * 0.34
    height: width
    radius: width / 2
    color: root.color
    opacity: 0.55
  }
  Rectangle {
    x: root.width * 0.24 - width / 2
    y: root.height * 0.13 - height / 2
    width: root.width * 0.2
    height: width
    radius: width / 2
    color: root.color
  }
}
