// TickRow.qml — a line of small ticks that lights up from left to right: the
// Dynamic island's way of saying "this one".
import QtQuick
import qs

Item {
  id: root

  property int ticks: Math.max(2, Math.floor(width / 5))
  // How far it is lit, 0..1.
  property real lit: 0
  Behavior on lit {
    NumberAnimation {
      duration: 360
      easing.type: Easing.InOutQuad
    }
  }

  implicitHeight: 5

  Repeater {
    model: root.visible ? root.ticks : 0

    delegate: Rectangle {
      required property int index

      x: index * (root.width - width) / (root.ticks - 1)
      width: 1.4
      height: root.height
      antialiasing: true
      color: Ticks.color(Theme.accent, index / (root.ticks - 1), root.lit * root.ticks > index, false)
    }
  }
}
