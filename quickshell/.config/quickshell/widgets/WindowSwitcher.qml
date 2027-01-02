// WindowSwitcher.qml — the window-title pill, opened out into every open
// window. Same morph as the control center, growing rightwards from the left
// of the bar (in the Dynamic island skin, out of the middle of the pill). Click a
// window to go to it, × closes it.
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

  // Alt+Tab: while Alt is held, Tab steps the pick through the windows
  // (Shift+Tab back); letting go of Alt goes to it. Started from a click
  // instead, nothing is picked and the switcher works by mouse as before.
  property int selected: -1
  property bool cycling: false
  grabKeyboard: cycling

  function step(dir) {
    const n = root.windows.length;
    if (n === 0)
      return;
    if (!root.cycling || root.selected < 0) {
      const here = root.windows.indexOf(ToplevelManager.activeToplevel);
      root.selected = ((here < 0 ? 0 : here) + dir + n) % n;
      root.cycling = true;
      if (!root.opened)
        root.open();
    } else {
      root.selected = (root.selected + dir + n) % n;
    }
  }

  function commit() {
    if (!root.cycling)
      return;
    const w = root.windows[root.selected];
    root.cycling = false;
    root.selected = -1;
    if (w)
      w.activate();
    root.close();
  }

  onOpenedChanged: {
    if (!opened) {
      cycling = false;
      selected = -1;
    }
  }

  // The last window closing leaves nothing to show.
  onWindowsChanged: {
    if (windows.length === 0 && opened)
      close();
  }

  Item {
    width: parent.width
    height: 22

    // With the keyboard held while cycling: Alt coming up picks (in case
    // Hyprland's release bind didn't), Escape lets go without switching.
    focus: root.cycling
    Keys.onReleased: event => {
      if (event.key === Qt.Key_Alt || event.key === Qt.Key_Meta)
        root.commit();
    }
    Keys.onEscapePressed: root.close()
    Keys.onReturnPressed: root.commit()

    // Neon: hazard stripes before the label.
    Rectangle {
      id: hazard
      visible: Skin.neon
      anchors.verticalCenter: parent.verticalCenter
      width: 30
      height: 9
      color: Theme.neonHazard
      Row {
        anchors.fill: parent
        spacing: 4
        clip: true
        Repeater {
          model: 5
          Rectangle {
            y: -4
            width: 3
            height: 17
            rotation: 35
            color: Theme.neonInk
          }
        }
      }
    }

    Text {
      renderType: Theme.textRender
      anchors.verticalCenter: parent.verticalCenter
      x: Skin.neon ? hazard.width + 12 : 0
      text: Skin.neon ? "// OPEN WINDOWS" : "Open windows"
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      font.bold: true
      font.letterSpacing: Skin.neon ? 3 : 0
      color: Skin.neon ? Theme.neonInfo : Theme.fg
    }

    Text {
      renderType: Theme.textRender
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: Skin.neon ? "ACTIVE [" + String(root.windows.length).padStart(2, "0") + "]" : root.windows.length
      font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      font.letterSpacing: Skin.neon ? 2 : 0
      color: Skin.neon ? Theme.neonLive : Theme.fgDim
    }
  }

  // Neon: a rule under the header, info fading into live.
  Rectangle {
    visible: Skin.neon
    width: parent.width
    height: 1
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop {
        position: 0
        color: Theme.neonInfo
      }
      GradientStop {
        position: 0.7
        color: Qt.rgba(Theme.neonLive.r, Theme.neonLive.g, Theme.neonLive.b, 0.6)
      }
      GradientStop {
        position: 1
        color: "transparent"
      }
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
        // Picked with Alt+Tab, or under the pointer.
        readonly property bool isPicked: root.selected === index
        readonly property bool lit: isPicked || (!root.cycling && tileArea.containsMouse)
        readonly property string iconUrl: Icons.themeIconFor(modelData.appId)

        property bool arrived: false

        // Neon: the active window's colour, else the hairline's.
        readonly property color neonTone: isActive ? Theme.neonLive : Theme.neonInfo

        width: root.tileWidth
        height: Skin.neon ? 150 : 136
        radius: Skin.neon ? 0 : 14
        color: Skin.neon ? "transparent" : tile.lit ? Theme.hover : Theme.raised
        border.width: !Skin.neon && (isActive || isPicked) ? 2 : 0
        border.color: Theme.accent

        // ------------------------------------------------------ neon tile
        Item {
          anchors.fill: parent
          visible: Skin.neon

          // Glow: faint always, full while hovered or active.
          Repeater {
            model: tile.lit || (tile.isActive && !root.cycling) ? [[1, 0.3], [2, 0.16], [3, 0.08], [4, 0.04], [5, 0.02]] : [[1, 0.1], [2, 0.04]]

            delegate: CutShape {
              required property var modelData
              cut: 10
              grow: modelData[0]
              stroke: Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, modelData[1])
            }
          }

          CutShape {
            cut: 10
            fill: Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, tile.lit ? 0.1 : tile.isActive ? 0.06 : 0.025)
            stroke: Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, tile.lit ? 1 : tile.isActive ? (root.cycling ? 0.6 : 0.95) : 0.45)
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

          // Neon: a tint over inactive windows that lifts on hover, and
          // scanlines over every thumbnail.
          Rectangle {
            visible: Skin.neon
            anchors.fill: parent
            color: Theme.neonInk
            opacity: tile.isActive || tile.lit ? 0 : 0.35
            Behavior on opacity {
              NumberAnimation {
                duration: Theme.animFast
              }
            }
          }
          Column {
            visible: Skin.neon
            anchors.fill: parent
            Repeater {
              model: Skin.neon ? 46 : 0
              Item {
                width: parent.width
                height: 2
                Rectangle {
                  width: parent.width
                  height: 1
                  color: Qt.rgba(0, 0, 0, 0.28)
                }
              }
            }
          }
        }

        // Neon: corner brackets on the thumbnail, in the tile's colour.
        Repeater {
          model: Skin.neon ? [[0, 0], [1, 0], [0, 1], [1, 1]] : []
          delegate: Item {
            required property var modelData
            readonly property real len: 9
            x: modelData[0] ? tile.width - 7 - len + 2 : 5
            y: modelData[1] ? 7 + 92 - len + 2 : 5
            width: len
            height: len
            opacity: tile.isActive || tile.lit ? 1 : 0.5
            Rectangle {
              y: parent.modelData[1] ? parent.height - 1.5 : 0
              width: parent.width
              height: 1.5
              color: tile.neonTone
            }
            Rectangle {
              x: parent.modelData[0] ? parent.width - 1.5 : 0
              width: 1.5
              height: parent.height
              color: tile.neonTone
            }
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
            // Not asynchronous: the icon library isn't safe to use from two threads,
            // and crashed the shell when both loaded at once.
          }

          Text {
            renderType: Theme.textRender
            anchors.verticalCenter: parent.verticalCenter
            width: tile.width - 42
            text: tile.modelData.title
            elide: Text.ElideRight
            font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.smallSize + 1
            color: Skin.neon ? (tile.isActive ? Theme.neonLive : tile.lit ? Theme.neonInfo : Theme.fg) : Theme.fg
          }
        }

        // Neon: the app, as a HUD readout, and ACTIVE on the current one.
        Text {
          visible: Skin.neon
          renderType: Theme.textRender
          x: 10
          y: 128
          width: tile.width - 74
          elide: Text.ElideRight
          text: "> " + (tile.modelData.appId || "unknown").replace(/^.*\./, "").toUpperCase()
          font.family: Theme.monoFamily
          font.pixelSize: 10
          font.letterSpacing: 1.5
          color: Qt.rgba(tile.neonTone.r, tile.neonTone.g, tile.neonTone.b, 0.6)
        }
        Rectangle {
          visible: Skin.neon && tile.isActive
          anchors.right: parent.right
          anchors.rightMargin: 16
          y: 128
          width: activeTag.implicitWidth + 10
          height: 13
          color: "transparent"
          border.width: 1
          border.color: Theme.neonLive
          Text {
            id: activeTag
            renderType: Theme.textRender
            anchors.centerIn: parent
            text: "ACTIVE"
            font.family: Theme.monoFamily
            font.pixelSize: 9
            font.letterSpacing: 1.5
            color: Theme.neonLive
          }
        }

        Rectangle {
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 12
          width: 22
          height: 22
          radius: Skin.neon ? 0 : 11
          opacity: (!root.cycling && tileArea.containsMouse) || closeArea.containsMouse ? 1 : 0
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

  // Neon: key hints along the bottom.
  Text {
    visible: Skin.neon
    renderType: Theme.textRender
    width: parent.width
    horizontalAlignment: Text.AlignRight
    text: "CLICK  FOCUS   ·   ×  CLOSE"
    font.family: Theme.monoFamily
    font.pixelSize: 10
    font.letterSpacing: 2
    color: Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.45)
  }
}
