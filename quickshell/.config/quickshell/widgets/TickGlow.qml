// TickGlow.qml — the light round a dial's or ruler's marker.
import QtQuick
import QtQuick.Shapes

Shape {
  id: light

  property color tint
  property real reach: 10.5

  width: reach * 2
  height: reach * 2
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    strokeWidth: -1
    fillGradient: RadialGradient {
      centerX: light.reach
      centerY: light.reach
      focalX: light.reach
      focalY: light.reach
      centerRadius: light.reach
      GradientStop {
        position: 0
        color: Qt.rgba(light.tint.r, light.tint.g, light.tint.b, 0.55)
      }
      GradientStop {
        position: 1
        color: Qt.rgba(light.tint.r, light.tint.g, light.tint.b, 0)
      }
    }
    PathAngleArc {
      centerX: light.reach
      centerY: light.reach
      radiusX: light.reach
      radiusY: light.reach
      startAngle: 0
      sweepAngle: 360
    }
  }
}
