// TickRuler.qml — the Dynamic island's slider: a ruler of ticks lit up to
// `value`. Like Slider.qml it reports drags through `moved` and never writes
// `value` itself.
import QtQuick
import qs

Item {
  id: root

  property real value: 0
  property var tint: Ticks.plain
  readonly property bool dragging: area.pressed
  signal moved(real v)

  // Even spacing whatever the width.
  readonly property int ticks: Math.max(12, Math.floor((width - 6) / 3.96) + 1)
  readonly property real step: (width - 6) / (ticks - 1)
  readonly property int tip: Math.round(Math.max(0, Math.min(1, value)) * (ticks - 1))

  implicitHeight: 34

  TickGlow {
    visible: root.enabled
    reach: Math.min(16, root.height / 2)
    tint: root.tint(root.value)
    x: 3 + root.tip * root.step - reach
    y: root.height / 2 - reach
  }

  Repeater {
    model: root.ticks

    delegate: Rectangle {
      required property int index
      readonly property bool head: index === root.tip && root.enabled

      x: 3 + index * root.step - width / 2
      y: (root.height - height) / 2
      width: head ? 2.4 : 1.6
      height: head ? 24 : index % 10 === 0 ? 16 : 11
      antialiasing: true
      color: Ticks.color(root.tint(index / (root.ticks - 1)), index / Math.max(1, root.tip), index <= root.tip && root.enabled, head)

      Behavior on height {
        NumberAnimation {
          duration: 160
          easing.type: Easing.OutCubic
        }
      }
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    preventStealing: true
    cursorShape: Qt.PointingHandCursor
    function to(x) {
      root.moved(Math.max(0, Math.min(1, (x - 3) / (width - 6))));
    }
    onPressed: mouse => to(mouse.x)
    onPositionChanged: mouse => to(mouse.x)
    onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? 0.02 : -0.02))))
  }
}
