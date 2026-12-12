// SkinPicker.qml — choose the shell's look. Grows out of the palette button at
// the right end of the bar: one small desktop per skin, drawn in that skin over
// the current wallpaper and in its current colours, so you see what you'd get.
// A click wears it straight away and leaves the picker open for comparing.
//
// From a shell or a key bind: qs ipc call panel open skins
import QtQuick
import Quickshell.Widgets
import qs

MorphPanel {
  id: root

  cardWidth: 460
  contentSpacing: 12

  readonly property real tileWidth: (cardWidth - 28 - 12 * (Skin.skins.length - 1)) / Skin.skins.length

  Text {
    renderType: Theme.textRender
    text: "Skin"
    font.family: Theme.textFamily
    font.pixelSize: Theme.fontSize + 3
    font.weight: Skin.mist ? Font.Normal : Font.Bold
    color: Theme.fg
  }

  Row {
    spacing: 12

    Repeater {
      model: Skin.skins

      delegate: Item {
        id: tile

        required property var modelData
        readonly property bool current: modelData.id === Skin.skin
        readonly property bool glass: modelData.id === "glass"
        readonly property bool neon: modelData.id === "neon"
        readonly property bool mist: modelData.id === "mist"

        // That skin's own colours, whichever one is on now.
        readonly property color ground: neon ? Qt.rgba(0.012, 0.016, 0.035, 0.95) : mist ? Theme.fog : Qt.rgba(Theme.walBg.r, Theme.walBg.g, Theme.walBg.b, 0.55)
        readonly property color edge: neon ? Theme.neonInfo : Qt.rgba(1, 1, 1, 0.3)
        readonly property color mark: neon ? Theme.neonInfo : mist ? Theme.mistAccent : Theme.accentRaw

        width: root.tileWidth
        height: frame.height + 8 + label.height
        scale: area.pressed ? 0.97 : 1

        Behavior on scale {
          NumberAnimation {
            duration: Theme.motionQuick
            easing.type: Easing.OutCubic
          }
        }

        ClippingRectangle {
          id: frame
          width: parent.width
          height: Math.round(width * 0.64)
          radius: Theme.corner(12)
          color: Theme.raised

          Image {
            anchors.fill: parent
            source: Wallpaper.current ? "file://" + Wallpaper.thumbFor(Wallpaper.current) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 360
          }

          // Workspaces, the island and the status, as that skin's bar has them.
          Rectangle {
            x: 5
            y: 5
            width: 32
            height: 9
            radius: tile.glass ? height / 2 : 0
            color: tile.mist ? "transparent" : tile.ground
            border.width: tile.mist ? 0 : 1
            border.color: tile.edge

            Row {
              anchors.centerIn: parent
              spacing: 3
              Repeater {
                model: 3
                delegate: Rectangle {
                  required property int index
                  anchors.verticalCenter: parent.verticalCenter
                  width: index === 0 ? 9 : 4
                  height: tile.mist && index === 0 ? 2 : 4
                  radius: tile.neon ? 0 : height / 2
                  color: index === 0 ? tile.mark : Qt.rgba(1, 1, 1, 0.75)
                }
              }
            }
          }
          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 5
            width: 30
            height: 9
            radius: tile.neon ? 0 : height / 2
            color: tile.mist ? Qt.rgba(0.03, 0.03, 0.04, 0.78) : "#050403"
            border.width: 1
            border.color: tile.neon ? tile.edge : Qt.rgba(1, 1, 1, 0.2)
          }

          // A panel with a couple of lines and a switch.
          Item {
            x: parent.width - width - (tile.mist ? 10 : 6)
            y: 20
            width: 54
            height: 46

            FogSurface {
              visible: tile.mist
              reach: 14
              radius: 8
            }
            Rectangle {
              anchors.fill: parent
              visible: !tile.mist
              radius: tile.neon ? 0 : 7
              color: tile.ground
              border.width: 1
              border.color: tile.edge
            }
            Rectangle {
              visible: tile.neon
              width: parent.width
              height: 2
              color: Theme.neonLive
            }
            Column {
              x: 6
              y: 8
              spacing: 6
              Repeater {
                model: 3
                delegate: Item {
                  required property int index
                  width: 42
                  height: 6
                  Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: index === 1 ? 18 : 24
                    height: 3
                    radius: tile.neon ? 0 : 1.5
                    color: Qt.rgba(1, 1, 1, 0.75)
                  }
                  Rectangle {
                    anchors.right: parent.right
                    width: 11
                    height: 6
                    radius: tile.neon ? 0 : 3
                    color: index === 1 ? Qt.rgba(1, 1, 1, 0.25) : tile.mark
                  }
                }
              }
            }
          }
        }

        // The one you're wearing, and the one under the pointer.
        Rectangle {
          anchors.fill: frame
          anchors.margins: -3
          radius: Theme.corner(15)
          color: "transparent"
          border.width: 2
          border.color: tile.current ? Theme.accent : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, area.containsMouse ? 0.4 : 0)

          Behavior on border.color {
            ColorAnimation {
              duration: Theme.animFast
            }
          }
        }

        Text {
          id: label
          renderType: Theme.textRender
          anchors.top: frame.bottom
          anchors.topMargin: 8
          anchors.horizontalCenter: parent.horizontalCenter
          text: tile.modelData.name
          font.family: Theme.textFamily
          font.pixelSize: Theme.fontSize + 1
          font.weight: tile.current ? Font.Medium : Font.Normal
          color: tile.current ? Theme.accent : Theme.fg
        }

        MouseArea {
          id: area
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: Skin.set(tile.modelData.id)
        }
      }
    }
  }
}
