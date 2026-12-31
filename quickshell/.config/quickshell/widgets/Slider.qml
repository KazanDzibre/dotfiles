// Slider.qml — a themed horizontal slider.
//
// Reports drags through `moved` rather than writing `value` itself, so the
// owner stays the single source of truth (the real volume, not the knob).
import QtQuick
import qs

Item {
  id: root

  property real value: 0            // 0..1
  property color fill: Skin.mist ? Theme.fg : Theme.accent
  // A fat pill with the readout inside the fill, like the control centre tiles.
  property bool pill: false
  property string readout: ""

  // `enabled` is Item's own property — setting it false already blocks the
  // MouseArea, so we only need to reflect it visually.
  signal moved(real value)

  implicitHeight: Skin.island ? 28 : root.pill ? 26 : 20

  function clamp(v) {
    return Math.max(0, Math.min(1, v));
  }

  // Dynamic island: a ruler of ticks.
  Loader {
    anchors.fill: parent
    active: Skin.island
    sourceComponent: TickRuler {
      value: root.value
      tint: root.fill === Theme.accent ? Ticks.plain : () => root.fill
      onMoved: v => root.moved(v)
    }
  }

  Rectangle {
    id: track
    visible: !Skin.island

    anchors.verticalCenter: parent.verticalCenter
    width: parent.width
    height: root.pill ? 26 : 6
    radius: Theme.corner(height / 2)
    // Mist: a thin track with a round, light handle; a touch brighter so it
    // shows on fog.
    color: Skin.mist ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.2) : Theme.raised
    clip: root.pill

    Rectangle {
      width: Math.max(height, track.width * root.clamp(root.value))
      height: parent.height
      radius: Theme.corner(height / 2)
      color: root.enabled ? root.fill : Theme.fgDim
      // Neon: the fill runs from the info colour into the live one.
      gradient: Skin.neon && root.enabled ? neonFill : null

      Gradient {
        id: neonFill
        orientation: Gradient.Horizontal
        GradientStop {
          position: 0
          color: Theme.neonInfo
        }
        GradientStop {
          position: 1
          color: Theme.neonLive
        }
      }

      Behavior on width {
        NumberAnimation {
          duration: 90
        }
      }
      Behavior on color {
        ColorAnimation {
          duration: Theme.animFast
        }
      }

      Text {
        renderType: Theme.textRender
        visible: root.pill && root.readout !== ""
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        text: root.readout
        font.family: Theme.textFamily
        font.features: Theme.tabular
        font.pixelSize: Theme.smallSize + 1
        font.bold: true
        color: parent.width > implicitWidth + 22 ? Theme.base : Theme.fg
      }
    }
  }

  Rectangle {
    id: knob
    visible: !root.pill && !Skin.island

    x: (track.width - width) * root.clamp(root.value)
    anchors.verticalCenter: parent.verticalCenter
    width: Skin.mist ? 18 : 12
    height: width
    radius: Theme.corner(width / 2)
    color: root.enabled ? root.fill : Theme.fgDim
    border.width: Skin.mist ? 0 : 2
    border.color: Theme.base
    scale: mouse.pressed ? (Skin.mist ? 1.12 : 1.25) : 1

    Behavior on x {
      NumberAnimation {
        duration: 90
      }
    }
    Behavior on scale {
      NumberAnimation {
        duration: Theme.animFast
      }
    }
  }

  MouseArea {
    id: mouse
    enabled: !Skin.island

    anchors.fill: parent
    anchors.margins: -6      // easier to grab than a 6px track
    cursorShape: Qt.PointingHandCursor

    function report(mouseX) {
      root.moved(root.clamp((mouseX - 6) / track.width));
    }

    onPressed: event => report(event.x)
    onPositionChanged: event => {
      if (pressed)
        report(event.x);
    }
  }
}
