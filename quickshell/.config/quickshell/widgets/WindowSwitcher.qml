// WindowSwitcher.qml — the window-title pill, opened out into every open
// window. Same morph as the control center, growing rightwards from the left
// of the bar. Click a window to go to it, × closes it.
//
// Neon: cut-corner tiles with a hairline that lights up on hover, the active
// window in the hot colour with a solid underline, numbered slots, and a
// monospace HUD header.
//
// Thumbnails refresh about once a second rather than every frame, so this
// stays smooth with a lot of windows open.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs

MorphPanel {
  id: root

  cardWidth: 560
  fromLeft: true
  contentSpacing: 10

  readonly property int columns: 3
  readonly property int tileGap: 10
  readonly property real tileWidth: (cardWidth - 28 - tileGap * (columns - 1)) / columns

  readonly property var windows: Array.from(ToplevelManager.toplevels.values)

  // The last window closing leaves nothing to show.
  onWindowsChanged: {
    if (windows.length === 0 && opened)
      close();
  }

  Item {
    width: parent.width
    height: 22

    Text {
      renderType: Theme.textRender
      anchors.verticalCenter: parent.verticalCenter
      text: Skin.neon ? "OPEN WINDOWS" : "Open windows"
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      font.bold: true
      font.letterSpacing: Skin.neon ? 2 : 0
      color: Skin.neon ? Theme.neonInfo : Theme.fg
    }

    Text {
      renderType: Theme.textRender
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: Skin.neon ? "[" + String(root.windows.length).padStart(2, "0") + "]" : root.windows.length
      font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      color: Skin.neon ? Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.6) : Theme.fgDim
    }
  }

  Grid {
    columns: root.columns
    spacing: root.tileGap

    Repeater {
      model: root.windows

      delegate: Rectangle {
        id: tile

        required property var modelData
        required property int index

        readonly property bool isActive: modelData === ToplevelManager.activeToplevel
        readonly property string iconUrl: Icons.themeIconFor(modelData.appId)

        property bool arrived: false

        // Neon: the active window's colour, else the hairline's.
        readonly property color neonTone: isActive ? Theme.neonLive : Theme.neonInfo

        width: root.tileWidth
        height: 136
        radius: Skin.neon ? 0 : 14
        color: Skin.neon ? "transparent" : tileArea.containsMouse ? Theme.hover : Theme.raised
        border.width: !Skin.neon && isActive ? 2 : 0
        border.color: Theme.accent

        // ------------------------------------------------------ neon tile
        Item {
          anchors.fill: parent
          visible: Skin.neon

          // Glow, only while hovered or active.
          Repeater {
            model: tileArea.containsMouse || tile.isActive ? [[1, 0.24], [2, 0.12], [3, 0.06], [4, 0.025]] : []

            delegate: CutShape {
              required property var modelData
              cut: 10
              grow: modelData[0]
              stroke: Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, modelData[1])
            }
          }

          CutShape {
            cut: 10
            fill: tileArea.containsMouse ? Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, 0.08) : Qt.rgba(1, 1, 1, 0.025)
            stroke: Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, tile.isActive ? 0.85 : tileArea.containsMouse ? 0.7 : 0.25)
          }

          // The active window's underline.
          Rectangle {
            visible: tile.isActive
            x: 0
            y: parent.height - 2
            width: parent.width - 10
            height: 2
            color: Theme.neonLive
          }
        }

        // One after another, while the panel is still opening.
        opacity: arrived ? 1 : 0
        transform: Translate {
          y: tile.arrived ? 0 : 14
          Behavior on y {
            NumberAnimation {
              duration: 560
              easing.type: Easing.BezierSpline
              easing.bezierCurve: [0.34, 1.4, 0.5, 1, 1, 1]
            }
          }
        }

        Behavior on opacity {
          NumberAnimation {
            duration: 300
          }
        }
        Behavior on color {
          ColorAnimation {
            duration: Theme.animFast
          }
        }

        Timer {
          running: root.opened
          interval: 90 + tile.index * 45
          onTriggered: tile.arrived = true
        }

        Connections {
          target: root
          function onOpenedChanged() {
            if (!root.opened)
              tile.arrived = false;
          }
        }

        MouseArea {
          id: tileArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            tile.modelData.activate();
            root.close();
          }
        }

        ClippingRectangle {
          x: 7
          y: 7
          width: parent.width - 14
          height: 92
          radius: Theme.corner(9)
          color: Theme.base

          IconImage {
            anchors.centerIn: parent
            visible: !capture.hasContent
            implicitSize: 32
            source: tile.iconUrl
          }

          ScreencopyView {
            id: capture

            readonly property real aspect: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 1.6

            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height * aspect)
            height: width / aspect
            captureSource: root.opened ? tile.modelData : null
            live: false
            constraintSize: Qt.size(Math.round(root.tileWidth * 2), 184)

            onCaptureSourceChanged: {
              if (captureSource)
                captureFrame();
            }
          }

          Timer {
            running: root.opened
            repeat: true
            interval: 1000
            onTriggered: capture.captureFrame()
          }
        }

        // Neon: the slot's number over the thumbnail's corner.
        Rectangle {
          visible: Skin.neon
          x: 7
          y: 7
          width: slotNo.implicitWidth + 8
          height: 14
          color: tile.isActive ? Theme.neonLive : Qt.rgba(0, 0, 0, 0.75)

          Text {
            renderType: Theme.textRender
            id: slotNo
            anchors.centerIn: parent
            text: String(tile.index + 1).padStart(2, "0")
            font.family: Theme.monoFamily
            font.pixelSize: 10
            color: tile.isActive ? Theme.neonInk : Theme.neonInfo
          }
        }

        Row {
          x: 10
          y: 108
          spacing: 7

          IconImage {
            anchors.verticalCenter: parent.verticalCenter
            visible: tile.iconUrl !== ""
            source: tile.iconUrl
            implicitSize: 15
            asynchronous: true
          }

          Text {
            renderType: Theme.textRender
            anchors.verticalCenter: parent.verticalCenter
            width: tile.width - 42
            text: tile.modelData.title
            elide: Text.ElideRight
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.smallSize + 1
            color: Skin.neon && tile.isActive ? Theme.neonLive : Theme.fg
          }
        }

        Rectangle {
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 12
          width: 22
          height: 22
          radius: Skin.neon ? 0 : 11
          opacity: tileArea.containsMouse || closeArea.containsMouse ? 1 : 0
          color: closeArea.containsMouse ? Theme.crit : Qt.rgba(0.02, 0.02, 0.02, 0.72)
          border.width: Skin.neon ? 1 : 0
          border.color: Qt.rgba(Theme.crit.r, Theme.crit.g, Theme.crit.b, 0.7)

          Behavior on opacity {
            NumberAnimation {
              duration: Theme.animFast
            }
          }

          Text {
            renderType: Theme.textRender
            anchors.centerIn: parent
            text: Icons.close
            font.family: Theme.iconFamily
            font.pixelSize: Theme.smallSize + 1
            color: "white"
          }

          MouseArea {
            id: closeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.modelData.close()
          }
        }
      }
    }
  }
}
