// CutShape.qml — the Neon skin's outline: a rectangle with its top-left and
// bottom-right corners cut off at 45°. Fills its parent; `grow` pushes it
// outward on every side (for the glow outlines drawn around a pill).
//
// The stroke sits just inside the outline (half its width in), so a 1px line
// on a pill at whole pixels covers one pixel row instead of smearing across
// two, and the glow rings at grow 1, 2, 3... land on whole pixels too.
import QtQuick
import QtQuick.Shapes

Shape {
  id: root

  property real cut: 8
  property real grow: 0
  property color fill: "transparent"
  property color stroke: "transparent"
  property real strokeWidth: 1

  readonly property real g: grow - strokeWidth / 2
  readonly property real c: cut + grow * 0.42
  readonly property real w: width + g * 2
  readonly property real h: height + g * 2

  anchors.fill: parent
  // Not antialiased: the straight edges are whole pixels anyway (see the
  // stroke offset above), and the 45° cuts come out as a hard pixel step,
  // which suits the skin better than a soft smear.
  preferredRendererType: Shape.GeometryRenderer
  antialiasing: false

  ShapePath {
    fillColor: root.fill
    strokeColor: root.stroke
    strokeWidth: root.strokeWidth
    joinStyle: ShapePath.MiterJoin

    startX: root.c - root.g
    startY: -root.g
    PathLine {
      x: root.w - root.g
      y: -root.g
    }
    PathLine {
      x: root.w - root.g
      y: root.h - root.g - root.c
    }
    PathLine {
      x: root.w - root.g - root.c
      y: root.h - root.g
    }
    PathLine {
      x: -root.g
      y: root.h - root.g
    }
    PathLine {
      x: -root.g
      y: root.c - root.g
    }
    PathLine {
      x: root.c - root.g
      y: -root.g
    }
  }
}
