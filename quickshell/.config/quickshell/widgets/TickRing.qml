// TickRing.qml — a full circle of ticks for the Dynamic island's cards, from
// twelve o'clock: the first `lit` of them in `tint`, with a marker on the last
// if `head`. (TickDial.qml is the three-quarter dial with a number in it.)
import QtQuick
import qs

Item {
  id: root

  property int ticks: 60
  property int lit: ticks
  property bool head: false
  property real radius: 73
  property real length: 9
  property real thick: 2
  property color tint: Theme.accent

  implicitWidth: radius * 2
  implicitHeight: radius * 2

  Repeater {
    model: root.ticks

    delegate: Item {
      id: tick
      required property int index
      readonly property bool marker: root.head && index === root.lit - 1

      x: root.width / 2
      y: root.height / 2
      rotation: 360 * index / root.ticks - 90
      transformOrigin: Item.TopLeft

      Rectangle {
        x: root.radius - width + (tick.marker ? 2 : 0)
        y: -height / 2
        width: root.length + (tick.marker ? 4 : 0)
        height: root.thick * (tick.marker ? 1.6 : 1)
        antialiasing: true
        color: Ticks.color(root.tint, tick.index / Math.max(1, root.lit), tick.index < root.lit, tick.marker)
      }
    }
  }
}
