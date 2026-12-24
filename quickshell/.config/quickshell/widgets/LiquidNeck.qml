// LiquidNeck.qml — the thread of liquid between two drops of the Dynamic
// island skin while one pinches off the other: as wide as the drops where it
// meets them, drawn in at the waist, thinner the further they part, then gone.
//
// Placed over the gap, reaching `bite` px into the drop at each end. Drawn as a
// shape, not a blur: it costs nothing at rest and follows every frame of a morph.
import QtQuick
import QtQuick.Shapes

Shape {
  id: root

  // Along the gap: true for drops side by side, false for one under the other.
  property bool sideways: true
  // Half the thickness where it meets the drops, and what is left at the waist
  // (0..1).
  property real half: 9
  property real waist: 0
  property color fill: "#050403"
  property color rim: "transparent"

  readonly property real len: sideways ? width : height
  readonly property real mid: (sideways ? height : width) / 2
  // A quadratic's middle sits halfway to its control point.
  readonly property real pull: half * (2 * waist - 1)

  function at(along, across) {
    return root.sideways ? Qt.point(along, across) : Qt.point(across, along);
  }

  visible: waist > 0.02 && len > 1
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    fillColor: root.fill
    strokeColor: "transparent"
    startX: root.at(0, root.mid - root.half).x
    startY: root.at(0, root.mid - root.half).y
    PathQuad {
      x: root.at(root.len, 0).x + (root.sideways ? 0 : root.mid - root.half)
      y: root.at(root.len, 0).y + (root.sideways ? root.mid - root.half : 0)
      controlX: root.at(root.len / 2, root.mid - root.pull).x
      controlY: root.at(root.len / 2, root.mid - root.pull).y
    }
    PathLine {
      x: root.at(root.len, root.mid + root.half).x
      y: root.at(root.len, root.mid + root.half).y
    }
    PathQuad {
      x: root.at(0, root.mid + root.half).x
      y: root.at(0, root.mid + root.half).y
      controlX: root.at(root.len / 2, root.mid + root.pull).x
      controlY: root.at(root.len / 2, root.mid + root.pull).y
    }
  }
}
