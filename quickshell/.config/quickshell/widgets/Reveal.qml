// Reveal.qml — something in a row that slides open and shut (the Dynamic
// island skin's title, date and tray, which only show under the pointer).
// `target` is the width it is heading for, so the pill can go there with it.
import QtQuick
import qs

Item {
  id: root

  default property alias content: inner.data
  property bool shown: false
  property int lead: 12
  property int duration: 620
  property var curve: [0.34, 1.32, 0.5, 1, 1, 1]

  readonly property real target: shown && inner.implicitWidth > 0 ? inner.implicitWidth + lead : 0
  property real now: target
  Behavior on now {
    NumberAnimation {
      duration: root.duration
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.curve
    }
  }

  width: Math.max(0, now)
  height: parent ? parent.height : 0
  clip: true
  enabled: shown
  visible: width > 0.5
  opacity: shown ? 1 : 0
  Behavior on opacity {
    NumberAnimation {
      duration: root.shown ? 320 : 120
    }
  }

  Row {
    id: inner
    x: root.lead
    height: parent.height
    spacing: 10
  }
}
