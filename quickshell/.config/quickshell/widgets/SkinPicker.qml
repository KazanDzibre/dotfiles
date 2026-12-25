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

  // The previews are drawn to a fixed scale, so the card widens with them.
  cardWidth: 28 + 136 * Skin.skins.length + 12 * (Skin.skins.length - 1)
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
        readonly property bool cream: modelData.id === "cream"
        readonly property bool island: modelData.id === "island"
        // Hanging from a line along the top, and on cream paper or not.
        readonly property bool hanging: cream || island
        readonly property bool creamy: cream || (island && Skin.islandColor === "cream")
        readonly property color line: creamy ? Theme.creamInk : "#ffffff"

        // That skin's own colours, whichever one is on now.
        readonly property color ground: creamy ? Theme.cream : island ? "#050403" : neon ? Qt.rgba(0.012, 0.016, 0.035, 0.95) : mist ? Theme.fog : Qt.rgba(Theme.walBg.r, Theme.walBg.g, Theme.walBg.b, 0.55)
        readonly property color edge: creamy ? "transparent" : neon ? Theme.neonInfo : Qt.rgba(1, 1, 1, 0.3)
        readonly property color mark: creamy ? Qt.hsva(Theme.accentHue, Math.max(0.45, Theme.accentRaw.hsvSaturation), 0.6, 1) : neon ? Theme.neonInfo : mist ? Theme.mistAccent : Theme.accentRaw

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

          // The line along the top.
          Rectangle {
            visible: tile.cream
            width: parent.width
            height: 3
            color: tile.ground
          }

          // Workspaces, the island and the status, as that skin's bar has them.
          // (The Dynamic island has them all in its one pill.)
          Rectangle {
            visible: !tile.island
            x: tile.cream ? 0 : 5
            y: tile.cream ? 0 : 5
            width: tile.cream ? 38 : 32
            height: tile.cream ? 14 : 9
            radius: tile.glass ? height / 2 : 0
            bottomRightRadius: tile.cream ? 6 : radius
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
                  color: index === 0 ? tile.mark : Qt.rgba(tile.line.r, tile.line.g, tile.line.b, 0.75)
                }
              }
            }
          }
          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: tile.hanging ? 0 : 5
            width: tile.island ? 60 : 30
            height: tile.hanging ? 14 : 9
            radius: tile.neon ? 0 : height / 2
            topLeftRadius: tile.hanging ? 0 : radius
            topRightRadius: tile.hanging ? 0 : radius
            color: tile.creamy ? Theme.cream : tile.mist ? Qt.rgba(0.03, 0.03, 0.04, 0.78) : "#050403"
            border.width: tile.island ? 0 : 1
            border.color: tile.neon ? tile.edge : Qt.rgba(1, 1, 1, 0.2)

            Row {
              visible: tile.island
              anchors.horizontalCenter: parent.horizontalCenter
              y: 6
              spacing: 3
              Repeater {
                model: tile.island ? 3 : 0
                delegate: Rectangle {
                  required property int index
                  width: index === 0 ? 9 : 4
                  height: 4
                  radius: 2
                  color: index === 0 ? tile.mark : Qt.rgba(tile.line.r, tile.line.g, tile.line.b, 0.6)
                }
              }
            }
          }

          // A panel with a couple of lines and a switch.
          Item {
            x: tile.island ? (parent.width - width) / 2 : parent.width - width - (tile.cream ? 0 : tile.mist ? 10 : 6)
            y: tile.cream ? 0 : 20
            width: 54
            height: tile.cream ? 60 : 46

            FogSurface {
              visible: tile.mist
              reach: 14
              radius: 8
            }
            Rectangle {
              anchors.fill: parent
              visible: !tile.mist
              radius: tile.neon || tile.cream ? 0 : 7
              bottomLeftRadius: tile.cream ? 9 : radius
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
              y: tile.cream ? 18 : 8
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
                    color: Qt.rgba(tile.line.r, tile.line.g, tile.line.b, 0.75)
                  }
                  Rectangle {
                    anchors.right: parent.right
                    width: 11
                    height: 6
                    radius: tile.neon ? 0 : 3
                    color: index === 1 ? Qt.rgba(tile.line.r, tile.line.g, tile.line.b, 0.25) : tile.mark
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

  // Cream's two finishes and the Dynamic island's two colours, each only while
  // that skin is on.
  Choice {
    visible: Skin.cream
    title: "Finish"
    options: [["solid", "Solid"], ["frosted", "Frosted"]]
    value: Skin.finish
    onPicked: id => Skin.setFinish(id)
  }
  Choice {
    visible: Skin.island
    title: "Colour"
    options: [["black", "Black"], ["cream", "Cream"]]
    value: Skin.islandColor
    onPicked: id => Skin.setIslandColor(id)
  }
  Choice {
    visible: Skin.island
    title: "Border"
    options: [["on", "On"], ["off", "Off"]]
    value: Skin.islandBorder ? "on" : "off"
    onPicked: id => Skin.setIslandBorder(id === "on")
  }

  component Choice: Row {
    id: choice

    property string title: ""
    property var options: []
    property string value: ""
    signal picked(string id)

    spacing: 8

    Text {
      renderType: Theme.textRender
      anchors.verticalCenter: parent.verticalCenter
      text: choice.title
      rightPadding: 6
      font.family: Theme.textFamily
      font.pixelSize: Theme.fontSize
      color: Theme.fgDim
    }

    Repeater {
      model: choice.options

      delegate: Rectangle {
        id: chip

        required property var modelData
        readonly property bool current: choice.value === modelData[0]

        width: chipText.implicitWidth + 26
        height: 28
        radius: height / 2
        color: current ? Theme.accent : chipArea.containsMouse ? Theme.hover : Theme.raised

        Text {
          id: chipText
          renderType: Theme.textRender
          anchors.centerIn: parent
          text: chip.modelData[1]
          font.family: Theme.textFamily
          font.pixelSize: Theme.fontSize
          color: chip.current ? Theme.base : Theme.fg
        }

        MouseArea {
          id: chipArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: choice.picked(chip.modelData[0])
        }
      }
    }
  }
}
