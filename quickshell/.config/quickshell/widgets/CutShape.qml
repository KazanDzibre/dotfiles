// CutShape.qml — the Neon skin's outline: a rectangle with its top-left and
// bottom-right corners cut off at 45°. Fills its parent; `grow` pushes it
// outward on every side (for the glow outlines drawn around a pill).
import QtQuick
import QtQuick.Shapes

Shape {
  id: root

  property real cut: 8
  property real grow: 0
  property color fill: "transparent"
  property color stroke: "transparent"
  property real strokeWidth: 1

  readonly property real c: cut + grow * 0.42
  readonly property real w: width + grow * 2
  readonly property real h: height + grow * 2

  anchors.fill: parent
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    fillColor: root.fill
    strokeColor: root.stroke
    strokeWidth: root.strokeWidth
    joinStyle: ShapePath.MiterJoin

    startX: root.c - root.grow
    startY: -root.grow
    PathLine {
      x: root.w - root.grow
      y: -root.grow
    }
    PathLine {
      x: root.w - root.grow
      y: root.h - root.grow - root.c
    }
    PathLine {
      x: root.w - root.grow - root.c
      y: root.h - root.grow
    }
    PathLine {
      x: -root.grow
      y: root.h - root.grow
    }
    PathLine {
      x: -root.grow
      y: root.c - root.grow
    }
    PathLine {
      x: root.c - root.grow
      y: -root.grow
    }
  }
}
