// TickDial.qml — the Dynamic island's dial: a ring of ticks lit up to `value`,
// with a bright marker, and a number or a glyph in the middle. With `sweeps` it
// runs all the way round and back whenever `out` turns true, like a car's when
// you turn the key.
import QtQuick
import qs

Item {
  id: root

  property real value: 0
  // A number, or else a glyph.
  property string number: ""
  property string glyph: ""
  property color ink: Theme.fg
  // A colour for a place along the ticks, 0..1 (Ticks.qml).
  property var tint: Ticks.plain

  property real radius: 29
  property int ticks: 31
  property real tickLength: 5
  property real tickWidth: 1.6
  property int numberSize: 18
  property int glyphSize: 20
  property bool glows: true

  // How loud it is right now, 0..1: the lit ticks grow inwards with it.
  property real level: 0
  property real reachIn: 6

  property bool sweeps: true
  property bool out: true
  property int delay: 0

  // Where the marker is, 0..1 along the ticks.
  property real at: 0
  readonly property int tip: Math.round(at * (ticks - 1))
  readonly property bool lit: at > 0.005
  readonly property real target: Math.max(0, Math.min(1, value))

  implicitWidth: radius * 2
  implicitHeight: radius * 2

  Component.onCompleted: {
    if (!sweeps)
      at = target;
  }
  onOutChanged: {
    settle.stop();
    if (out && sweeps) {
      at = 0;
      sweep.restart();
    } else {
      sweep.stop();
    }
  }
  onValueChanged: {
    if (out && !sweep.running)
      settleNow();
  }
  // Told where to go rather than bound: a binding may still hold the previous
  // reading when this runs.
  function settleNow() {
    settle.stop();
    settle.to = Math.max(0, Math.min(1, value));
    settle.start();
  }

  SequentialAnimation {
    id: sweep
    PauseAnimation {
      duration: root.delay
    }
    NumberAnimation {
      target: root
      property: "at"
      from: 0
      to: 1
      duration: 340
      easing.type: Easing.InOutQuad
    }
    NumberAnimation {
      target: root
      property: "at"
      to: root.target
      duration: 560
      easing.type: Easing.InOutQuad
    }
    onFinished: root.settleNow()
  }
  NumberAnimation {
    id: settle
    target: root
    property: "at"
    duration: 220
    easing.type: Easing.OutCubic
  }

  TickGlow {
    readonly property real angle: Math.PI * (0.75 + 1.5 * root.at)
    readonly property real ring: root.radius - root.tickLength / 2
    visible: root.glows && root.lit
    tint: root.tint(root.at)
    x: root.width / 2 + Math.cos(angle) * ring - reach
    y: root.height / 2 + Math.sin(angle) * ring - reach
  }

  Repeater {
    model: root.ticks

    delegate: Item {
      id: tick
      required property int index
      readonly property bool head: index === root.tip && root.lit
      readonly property bool on: index <= root.tip && root.lit
      readonly property real extra: on && !head ? root.reachIn * Math.max(0, Math.min(1, root.level * 1.6 - index / (root.ticks - 1) * 0.6)) : 0

      x: root.width / 2
      y: root.height / 2
      rotation: 135 + 270 * index / (root.ticks - 1)
      transformOrigin: Item.TopLeft

      Rectangle {
        x: root.radius - root.tickLength - (tick.head ? root.tickLength * 0.4 : tick.extra)
        y: -height / 2
        width: root.tickLength * (tick.head ? 1.8 : 1) + tick.extra
        height: root.tickWidth * (tick.head ? 1.5 : 1)
        antialiasing: true
        color: Ticks.color(root.tint(tick.index / (root.ticks - 1)), tick.index / Math.max(1, root.tip), tick.on, tick.head)
      }
    }
  }

  Text {
    renderType: Theme.textRender
    visible: root.glyph === ""
    anchors.centerIn: parent
    text: root.number
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: root.numberSize - (root.number.length > 2 ? 2 : 0)
    font.weight: Font.DemiBold
    color: root.ink
  }
  GlyphSwap {
    visible: root.glyph !== ""
    anchors.centerIn: parent
    text: root.glyph
    font.pixelSize: root.glyphSize
    color: root.ink
  }
}
