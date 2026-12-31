pragma Singleton

// Ticks.qml — the colours of the Dynamic island's dials and rulers
// (widgets/TickDial.qml, TickRuler.qml). The functions that end up as a `tint`
// each take a place along the ticks, 0..1.

import Quickshell
import QtQuick

Singleton {
  id: root

  readonly property bool pale: Skin.creamy
  readonly property color amber: pale ? Theme.warn : "#f9b35e"
  readonly property color hot: pale ? Theme.crit : "#ff5438"
  readonly property color green: pale ? "#2f7d46" : "#78d28c"
  readonly property color sun: pale ? Theme.warn : "#fff4d6"

  function blend(a, b, t) {
    const k = Math.max(0, Math.min(1, t));
    return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1);
  }

  function plain(v) {
    return Theme.accent;
  }
  // The accent up to about half, then orange, then red.
  function loud(v) {
    const t = (v - 0.45) / 0.5;
    return t < 0.5 ? root.blend(Theme.accent, root.amber, t * 2 - 0.3) : root.blend(root.amber, root.hot, t * 2 - 1);
  }
  function light(v) {
    return root.blend(Theme.accent, root.sun, v);
  }
  function glow(v) {
    return root.blend(Theme.accent, root.amber, v * 1.4);
  }
  function charge(v) {
    return root.green;
  }

  // One tick: the marker, one that is lit, or one that isn't.
  function color(tint, share, lit, head) {
    if (head)
      return root.pale ? Theme.fg : "white";
    return lit ? Qt.rgba(tint.r, tint.g, tint.b, 0.55 + 0.45 * share) : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, root.pale ? 0.28 : 0.2);
  }
}
