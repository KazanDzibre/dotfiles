// WorkspacePreview.qml — the live thumbnail that grows out of a workspace dot.
//
// Each window is captured separately and placed where it sits on that
// workspace, over the current wallpaper. Captures refresh about once a second
// rather than every frame: a dozen full-rate captures would cost far more than
// a thumbnail is worth.
//
// Dynamic island skin: the pill itself grows round it, as round the island's own
// cards and the panels (Skin.grown). It is as wide as the pill, so the dots stay
// where they are under the pointer, with the windows listed beside the picture.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs

PanelWindow {
  id: root

  property var barScreen
  screen: barScreen

  signal chosen(var workspace)

  property var workspace: null
  // Dynamic island: a card is open in the pill.
  property bool busy: false
  property bool shown: false
  property real targetX: 0

  // The screen's, not the window's: that has no width until it first shows.
  readonly property real screenWidth: root.screen ? root.screen.width : root.width
  readonly property int fullWidth: liquid ? Math.max(300, Math.min(homeWidth, 460)) : 336
  readonly property int fullHeight: liquid ? shotHeight + 22 + (beside ? 0 : 28) : 236
  // Room for the list.
  readonly property bool beside: liquid && fullWidth >= 400
  readonly property int shotWidth: !liquid ? 316 : beside ? fullWidth - 28 - 150 : fullWidth - 28
  readonly property int shotHeight: liquid ? Math.round(shotWidth * (screen ? screen.height / screen.width : 0.6)) : 190

  // ---------------------------------------- dynamic island: part of the pill
  // What DynamicIsland.qml goes by, as with a panel.
  readonly property bool opened: shown
  readonly property bool passing: true
  readonly property real openWidth: fullWidth
  readonly property real shapeWidth: card.width
  readonly property real shapeHeight: card.height
  function close() {
    root.hideNow();
  }
  onOutChanged: {
    if (out)
      Skin.setGrown(screenName, root);
    else
      Skin.endGrown(screenName, root);
  }
  readonly property string screenName: root.screen?.name ?? ""
  readonly property bool liquid: Skin.island
  // The island's own spring and timing.
  readonly property var shapeCurve: [0.34, 1.32, 0.5, 1, 1, 1]
  readonly property int morphMs: 620
  readonly property real homeWidth: Skin.homeWidths[screenName] ?? 300
  // Out, or still on the way back in.
  property bool out: false

  onShownChanged: {
    if (root.liquid && !root.shown && card.folded)
      root.out = false;
  }

  // Moving from one dot to the next, or from a dot onto the card, shouldn't
  // close it, so hiding waits a moment.
  //
  // The card hangs centred under the hovered dot, and follows it while open:
  // the Dynamic island can still change width under it (the clock opens it up).
  property Item anchorItem: null
  property real anchorLeft: 0

  function place() {
    if (root.liquid) {
      root.targetX = (root.screenWidth - root.fullWidth) / 2;
      return;
    }
    if (!root.anchorItem)
      return;
    const mid = root.anchorItem.mapToItem(null, root.anchorItem.width / 2, 0).x + root.anchorLeft;
    // Clamped to the screen, so a dot near either edge keeps the card on it.
    root.targetX = Math.max(4, Math.min(mid - root.fullWidth / 2, root.screenWidth - root.fullWidth - 4));
  }

  function showFor(ws, item, left) {
    // Something else is out of the pill already.
    const other = root.liquid ? Skin.grown[root.screenName] ?? null : null;
    if (root.busy || (other && other !== root))
      return;
    hideTimer.stop();
    root.anchorItem = item;
    root.anchorLeft = left;
    root.place();
    if (!root.shown) {
      Hyprland.refreshToplevels();
      root.workspace = ws;
      // First, so the drop is already allowed to move when it opens.
      root.out = root.liquid;
      if (root.out)
        Skin.setGrown(root.screenName, root);
      root.shown = true;
    } else if (ws !== root.workspace) {
      root.pendingWs = ws;
      swap.restart();
    }
  }

  FrameAnimation {
    running: root.shown && root.anchorItem !== null
    onTriggered: root.place()
  }

  // Leaving a dot says so only after the next one has been entered: then it is
  // that one's preview now.
  function hideSoon(item) {
    if (item && item !== root.anchorItem)
      return;
    hideTimer.restart();
  }

  function hideNow() {
    hideTimer.stop();
    root.shown = false;
  }

  property var pendingWs: null

  Timer {
    id: hideTimer
    interval: 200
    onTriggered: root.shown = false
  }

  SequentialAnimation {
    id: swap
    NumberAnimation {
      target: shot
      property: "opacity"
      to: 0
      duration: 80
    }
    ScriptAction {
      script: root.workspace = root.pendingWs
    }
    NumberAnimation {
      target: shot
      property: "opacity"
      to: 1
      duration: 180
    }
  }

  readonly property var windows: workspace ? Array.from(Hyprland.toplevels.values).filter(t => t.workspace && t.workspace.id === workspace.id && t.wayland) : []

  // Full width, so the card can follow a dot anywhere along the bar; the mask
  // below keeps the rest of the strip click-through.
  anchors {
    top: true
    left: true
    right: true
  }
  implicitHeight: liquid ? 360 : 290
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"
  focusable: false

  WlrLayershell.namespace: "quickshell:workspace-preview"
  // Over the island, which it is the inside of.
  WlrLayershell.layer: liquid ? WlrLayer.Overlay : WlrLayer.Top

  visible: shown || (liquid ? out : card.opacity > 0.01)

  mask: Region {
    x: root.shown ? root.targetX : 0
    y: root.shown ? card.openTop : 0
    width: root.shown ? root.fullWidth : 0
    height: root.shown ? root.fullHeight : 0
  }

  Rectangle {
    id: card

    readonly property real openTop: root.liquid ? Theme.growTop : Theme.barHeight + 2
    // Folded away, it is nothing at all, just inside the pill's edge.
    readonly property bool tucked: root.liquid && !root.shown
    readonly property bool folded: height <= 0.5
    onFoldedChanged: if (folded && !root.shown)
      root.out = false

    // Followed by its middle, so it opens evenly to both sides of the dot.
    property real middle: root.targetX + root.fullWidth / 2
    x: middle - width / 2
    y: openTop
    width: root.fullWidth
    height: tucked ? 0 : root.fullHeight
    visible: !root.liquid || (root.out && !(folded && !root.shown))
    clip: root.liquid
    radius: Skin.neon ? 0 : root.liquid ? Math.max(0, Math.min(height / 2, 22)) : 20
    color: Skin.neon || Skin.mist || root.liquid ? "transparent" : Theme.glassPanel
    border.width: Skin.neon || Skin.mist || root.liquid ? 0 : 1
    border.color: Theme.border

    Behavior on height {
      enabled: root.liquid && root.out
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }

    NeonSurface {}

    FogSurface {}

    GlassSheen {
      visible: !Skin.neon && !Skin.mist && !Skin.creamy && !root.liquid
      radius: parent.radius
      reach: Math.min(0.55, 70 / Math.max(1, parent.height))
    }

    opacity: root.liquid ? 1 : 0
    scale: root.liquid ? 1 : 0.25
    // Grows down out of the dot it hangs from.
    transformOrigin: Item.Top

    states: State {
      name: "shown"
      when: root.shown && !root.liquid
      PropertyChanges {
        card.opacity: 1
        card.scale: 1
      }
    }

    transitions: [
      Transition {
        to: "shown"
        NumberAnimation {
          property: "opacity"
          duration: 220
        }
        NumberAnimation {
          property: "scale"
          duration: 560
          easing.type: Easing.BezierSpline
          easing.bezierCurve: [0.34, 1.32, 0.5, 1, 1, 1]
        }
      },
      Transition {
        from: "shown"
        NumberAnimation {
          properties: "opacity,scale"
          duration: 200
          easing.type: Easing.InCubic
        }
      }
    ]

    Behavior on middle {
      enabled: root.shown && !root.liquid
      NumberAnimation {
        duration: 420
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1]
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: hideTimer.stop()
      onExited: root.hideSoon()
      onClicked: {
        root.chosen(root.workspace);
        root.hideNow();
      }
    }

    // Settles into place as the island opens round it.
    Item {
      id: inside
      y: root.liquid ? -14 * (1 - opacity) : 0
      width: root.fullWidth
      height: root.fullHeight
      opacity: card.tucked ? 0 : 1
      Behavior on opacity {
        enabled: root.liquid
        NumberAnimation {
          duration: root.shown ? 200 : 120
        }
      }

      ClippingRectangle {
        id: shot

        x: root.liquid ? 14 : 10
        y: 10
        width: root.shotWidth
        height: root.shotHeight
        radius: Skin.neon ? 2 : 13
        color: Theme.raised

        readonly property real factor: root.screen ? width / root.screen.width : 0.25

        Image {
          anchors.fill: parent
          source: Wallpaper.current ? "file://" + Wallpaper.thumbFor(Wallpaper.current) : ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 720
        }

        Repeater {
          // Kept while fading out, so the windows leave with the card.
          model: root.visible ? root.windows : []

          delegate: Rectangle {
            id: thumb

            required property var modelData
            readonly property var info: modelData.lastIpcObject

            x: info && info.at ? (info.at[0] - root.screen.x) * shot.factor : 0
            y: info && info.at ? (info.at[1] - root.screen.y) * shot.factor : 0
            width: info && info.size ? info.size[0] * shot.factor : shot.width
            height: info && info.size ? info.size[1] * shot.factor : shot.height
            radius: Skin.neon ? 1 : 4
            color: Theme.base
            border.width: Skin.neon ? 1 : 0
            border.color: Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.6)

            // Stands in until the capture lands, or if it can't be captured.
            IconImage {
              anchors.centerIn: parent
              visible: !capture.hasContent
              implicitSize: 26
              source: Icons.themeIconFor(thumb.modelData.wayland.appId)
            }

            ScreencopyView {
              id: capture
              anchors.fill: parent
              captureSource: thumb.modelData.wayland
              live: false
              constraintSize: Qt.size(Math.max(1, Math.round(thumb.width * 2)), Math.max(1, Math.round(thumb.height * 2)))
              Component.onCompleted: captureFrame()
            }

            Timer {
              running: root.shown
              repeat: true
              interval: 1000
              onTriggered: capture.captureFrame()
            }
          }
        }
      }

      // Dynamic island: which workspace, and its windows by name.
      Column {
        visible: root.beside
        x: shot.x + shot.width + 16
        y: shot.y + 4
        width: root.fullWidth - x - 14
        spacing: 9

        Column {
          width: parent.width
          spacing: 1

          Text {
            renderType: Theme.textRender
            text: root.workspace ? "Workspace " + WorkspaceNumbers.label(root.workspace.id) : ""
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.fontSize + 1
            font.weight: Font.DemiBold
            color: Theme.fg
          }
          Text {
            renderType: Theme.textRender
            text: root.windows.length === 0 ? "Empty" : root.windows.length === 1 ? "1 window" : root.windows.length + " windows"
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.smallSize + 1
            color: Theme.fgDim
          }
        }

        Repeater {
          model: root.beside && root.visible ? root.windows.slice(0, 4) : []

          delegate: Row {
            id: entry
            required property var modelData
            spacing: 8

            IconImage {
              anchors.verticalCenter: parent.verticalCenter
              implicitSize: 16
              source: Icons.themeIconFor(entry.modelData.wayland.appId)
            }
            Text {
              renderType: Theme.textRender
              anchors.verticalCenter: parent.verticalCenter
              width: root.fullWidth - 14 - (shot.x + shot.width + 16) - 24
              text: entry.modelData.title
              textFormat: Text.PlainText
              elide: Text.ElideRight
              font.family: Theme.textFamily
              font.pixelSize: Theme.smallSize + 1
              color: Theme.fg
            }
          }
        }
      }

      Item {
        visible: !root.beside
        x: 18
        y: root.liquid ? shot.y + shot.height + 6 : 204
        width: parent.width - 36
        height: 22

        Text {
          renderType: Theme.textRender
          anchors.verticalCenter: parent.verticalCenter
          // Neon reads like the bar's tabs: WS 02.
          text: !root.workspace ? "" : Skin.neon ? "WS " + String(WorkspaceNumbers.label(root.workspace.id)).padStart(2, "0") : "Workspace " + WorkspaceNumbers.label(root.workspace.id)
          font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
          font.features: Theme.tabular
          font.pixelSize: Theme.fontSize
          font.letterSpacing: Skin.neon ? 2 : 0
          color: Skin.neon ? Theme.neonInfo : Theme.fg
        }

        Text {
          renderType: Theme.textRender
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: {
            const t = root.windows.length === 0 ? "Empty" : root.windows.length === 1 ? "1 window" : root.windows.length + " windows";
            return Skin.neon ? t.toUpperCase() : t;
          }
          font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
          font.letterSpacing: Skin.neon ? 1.5 : 0
          font.features: Theme.tabular
          font.pixelSize: Theme.smallSize + 1
          color: Theme.fgDim
        }
      }
    }
  }
}
