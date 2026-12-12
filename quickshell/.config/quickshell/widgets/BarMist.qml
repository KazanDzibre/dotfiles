// BarMist.qml — the Mist skin's bar has no pills, so a faint patch of mist
// sits behind each end of it, only as wide as what's there, to keep the light
// text readable on a pale sky. On a dark wallpaper it all but disappears.
//
// Its own window, under the app windows, because the mist fades out further
// down than the bar is tall. Not mapped in the other skins.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs

PanelWindow {
  id: root

  // Where the bar's left group ends and its right group starts.
  property real leftEnd: 0
  property real rightStart: width

  // How much of it there is.
  readonly property real strength: 0.42

  visible: Skin.mist
  anchors {
    top: true
    left: true
    right: true
  }
  implicitHeight: 90
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"
  focusable: false
  mask: Region {}

  WlrLayershell.namespace: "quickshell:bar-mist"
  WlrLayershell.layer: WlrLayer.Bottom

  component Patch: RectangularShadow {
    y: -20
    height: 20 + Theme.barHeight - 4
    radius: 16
    blur: 44
    spread: 4
    color: Qt.rgba(Theme.mistDeep.r, Theme.mistDeep.g, Theme.mistDeep.b, root.strength)

    Behavior on width {
      NumberAnimation {
        duration: 380
        easing.type: Easing.OutCubic
      }
    }
  }

  // Both start off-screen, so they only ever fade inwards and down.
  Patch {
    x: -30
    width: root.leftEnd + 30
  }
  Patch {
    x: root.width + 30 - width
    width: root.width - root.rightStart + 30
  }
}
