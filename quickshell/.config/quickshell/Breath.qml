pragma Singleton

// Breath.qml — the slow fade of everything in the bar that breathes: the clock's
// colon, a bubble's glyph, the keep-awake dot, a recording's light. One value for
// all of them, ten steps a second. An Animation would redraw the whole island
// sixty times a second, all day, for a few pixels; at this size and speed the
// steps can't be seen.
//
//   opacity: Breath.fade(0.3)      // between 0.3 and 1

import Quickshell
import QtQuick

Singleton {
  id: root

  readonly property int period: 1800
  // 1 at the top, 0 at the bottom, a sine between.
  property real wave: 1

  function fade(low) {
    return low + (1 - low) * root.wave;
  }

  Timer {
    interval: 100
    repeat: true
    running: true
    onTriggered: root.wave = Math.round((0.5 + 0.5 * Math.cos(2 * Math.PI * (Date.now() % root.period) / root.period)) * 50) / 50
  }
}
