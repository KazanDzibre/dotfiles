// MistSky.qml — the Mist skin's bar has no pills: its content sits straight on
// the wallpaper, over this soft darkening from the top of the screen, which
// keeps it readable on bright snow. One per screen, above the wallpaper and
// under the windows; not mapped in the other skins.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

Variants {
  model: Skin.mist ? Quickshell.screens : []

  PanelWindow {
    id: sky

    required property var modelData
    screen: modelData

    anchors {
      top: true
      left: true
      right: true
    }
    implicitHeight: 130
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    focusable: false

    WlrLayershell.namespace: "quickshell:sky"
    WlrLayershell.layer: WlrLayer.Bottom

    mask: Region {}

    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop {
          position: 0
          color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.86)
        }
        GradientStop {
          position: 0.42
          color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.56)
        }
        GradientStop {
          position: 1
          color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0)
        }
      }
    }
  }
}
