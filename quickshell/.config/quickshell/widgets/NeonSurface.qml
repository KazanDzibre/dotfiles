// NeonSurface.qml — the Neon skin's panel: a dark cut-corner slab, a hairline
// in the signal colour, a soft glow drawn as fainter outlines round it, and
// optionally a solid line along the top. Fills its parent; visible only in
// Neon. The parent clears its own glass look (radius, colour, border, sheen)
// while Skin.neon is on and declares this first, so its content sits above.
import QtQuick
import qs

Item {
  id: root

  property real cut: 14
  property color accent: Theme.neonInfo
  property color fill: Qt.rgba(0.012, 0.016, 0.035, 0.95)
  property bool topLine: true
  property bool glow: true

  anchors.fill: parent
  visible: Skin.neon
  enabled: false

  Repeater {
    model: root.glow ? [[1, 0.22], [2, 0.14], [3, 0.09], [4, 0.06], [6, 0.035], [8, 0.015]] : []

    delegate: CutShape {
      required property var modelData
      cut: root.cut
      grow: modelData[0]
      stroke: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, modelData[1])
    }
  }

  CutShape {
    cut: root.cut
    fill: root.fill
    stroke: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.55)
  }

  Rectangle {
    visible: root.topLine
    x: root.cut
    width: parent.width - root.cut
    height: 2
    color: root.accent
  }
}
