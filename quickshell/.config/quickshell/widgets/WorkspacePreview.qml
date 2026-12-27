// WorkspacePreview.qml — the live thumbnail that grows out of a workspace dot.
//
// Each window is captured separately and placed where it sits on that
// workspace, over the current wallpaper. Captures refresh about once a second
// rather than every frame: a dozen full-rate captures would cost far more than
// a thumbnail is worth.
//
// Dynamic island skin: a drop like the island's own cards (DynamicIsland.qml,
// MorphPanel.qml). It springs out from under the pill, below the dot, on a neck
// of liquid that thins and snaps, and goes back the same way.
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
  property bool shown: false
  property real targetX: 0

  // The screen's, not the window's: that has no width until it first shows.
  readonly property real screenWidth: root.screen ? root.screen.width : root.width
  readonly property int fullWidth: 336
  readonly property int fullHeight: 236

  // ------------------------------------------------- dynamic island: the drop
  readonly property bool liquid: Skin.island
  // The island's own spring and timing.
  readonly property var shapeCurve: [0.34, 1.32, 0.5, 1, 1, 1]
  readonly property int morphMs: 620
  // The pill's bottom edge, and its straight stretch along it: the neck has to
  // leave from there, however close to the end the dot is.
  readonly property real homeBottom: Theme.pillTop + Theme.pillHeight
  readonly property real homeWidth: Skin.homeWidths[root.screen?.name] ?? 300
  readonly property real homeFrom: (root.screenWidth - homeWidth) / 2 + 14
  readonly property real homeTo: (root.screenWidth + homeWidth) / 2 - 14
  // Out, or still on the way back in.
  property bool out: false

  // The liquid between the pill and the drop: thick as they part, then gone.
  property real tether: 0
  NumberAnimation {
    id: tetherAnim
    target: root
    property: "tether"
    to: 0
    duration: 720
    easing.type: Easing.InQuad
  }

  onShownChanged: {
    if (!root.liquid)
      return;
    tetherAnim.stop();
    root.tether = root.shown ? 1 : 0.7;
    tetherAnim.start();
    if (!root.shown && card.folded)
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
    if (!root.anchorItem)
      return;
    const mid = root.anchorItem.mapToItem(null, root.anchorItem.width / 2, 0).x + root.anchorLeft;
    // Clamped to the screen, so a dot near either edge keeps the card on it.
    root.targetX = Math.max(4, Math.min(mid - root.fullWidth / 2, root.screenWidth - root.fullWidth - 4));
  }

  function showFor(ws, item, left) {
    hideTimer.stop();
    root.anchorItem = item;
    root.anchorLeft = left;
    root.place();
    if (!root.shown) {
      Hyprland.refreshToplevels();
      root.workspace = ws;
      // First, so the drop is already allowed to move when it opens.
      root.out = root.liquid;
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

  function hideSoon() {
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
  implicitHeight: 290
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"
  focusable: false

  WlrLayershell.namespace: "quickshell:workspace-preview"
  WlrLayershell.layer: WlrLayer.Top

  visible: shown || (liquid ? out : card.opacity > 0.01)

  mask: Region {
    x: root.shown ? root.targetX : 0
    y: root.shown ? card.openTop : 0
    width: root.shown ? root.fullWidth : 0
    height: root.shown ? root.fullHeight : 0
  }

  Halo {
    target: card
    shadow: true
    visible: root.liquid && card.visible
  }

  Rectangle {
    id: card

    readonly property real openTop: root.liquid ? Theme.dropTop : Theme.barHeight + 2
    // Folded away, the drop is nothing at all, just inside the pill's edge.
    readonly property bool tucked: root.liquid && !root.shown
    readonly property bool folded: height <= 0.5
    onFoldedChanged: if (folded && !root.shown)
      root.out = false

    // Followed by its middle, so it opens evenly to both sides of the dot.
    property real middle: root.targetX + root.fullWidth / 2
    x: middle - width / 2
    y: tucked ? root.homeBottom - 1 : openTop
    width: tucked ? 90 : root.fullWidth
    height: tucked ? 0 : root.fullHeight
    visible: !root.liquid || (root.out && !(folded && !root.shown))
    clip: root.liquid
    radius: Skin.neon ? 0 : root.liquid ? Math.max(0, Math.min(height / 2, 22)) : 20
    color: Skin.neon || Skin.mist ? "transparent" : Theme.glassPanel
    border.width: Skin.neon || Skin.mist ? 0 : 1
    border.color: !root.liquid ? Theme.border : Theme.isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.16)

    Behavior on y {
      enabled: root.liquid && root.out
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }
    Behavior on width {
      enabled: root.liquid && root.out
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }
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
      enabled: root.shown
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

    // Grows with the drop, always whole and inside its round corners.
    Item {
      x: (card.width - width) / 2
      transformOrigin: Item.Top
      scale: root.liquid ? Math.max(0, Math.min(1, card.width / root.fullWidth, card.height / root.fullHeight)) : 1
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

        x: 10
        y: 10
        width: 316
        height: 190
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

      Item {
        x: 18
        y: 204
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

  LiquidNeck {
    visible: root.liquid && card.visible && waist > 0.02
    sideways: false
    readonly property real gap: card.y - root.homeBottom
    // Where the pill and the drop are above one another.
    readonly property real from: Math.max(root.homeFrom, card.x + card.radius)
    readonly property real to: Math.min(root.homeTo, card.x + card.width - card.radius)
    half: Math.max(0, Math.min(card.width * 0.3, (to - from) / 2))
    x: Math.max(from, Math.min(card.middle - half, to - half * 2))
    y: root.homeBottom - 5
    width: half * 2
    height: Math.max(0, gap + 10)
    waist: root.tether * (1 - Math.max(0, gap) / 26)
    fill: Theme.islandBody
  }
}
