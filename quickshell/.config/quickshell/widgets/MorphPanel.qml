// MorphPanel.qml — a panel that grows out of a bar pill, the way the island
// grows (same curve, same timing).
//
// Closed, the shape sits exactly on top of the status pill, wearing the same
// face, so there is no seam: as it springs open (leftwards and down) the pill's
// icons dissolve into it and the panel's content fades in, so the pill becomes
// the panel rather than sitting on top of it. Closing runs it all back into the
// pill, then the shape hides and the real pill on the bar shows again.
//
// It mirrors Popup.qml's API (opened / open() / close() / toggle(), a default
// property for content, cardWidth, contentSpacing), so a panel can switch
// between the two by changing its base type.
//
// Placed at the top-right of its screen: the pill is assumed to be the bar's
// right-most island.
//
// Dynamic island skin: there the pill itself grows round the panel, as round the
// island's own cards. This window holds only the contents, and says how big they
// are (Skin.grown); DynamicIsland.qml draws the black they sit on. Over a
// fullscreen window there is no pill, and the panel is a card of its own, on a
// neck of liquid that thins and snaps.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs

PanelWindow {
  id: root

  // ------------------------------------------------------------------- api
  property bool opened: false
  property int cardWidth: 360
  property alias contentSpacing: body.spacing
  default property alias content: body.data

  // Accepted for compatibility with Popup.qml, so a panel can switch base type
  // without edits. Position comes from the pill instead.
  property Item anchorItem
  property string align: "right"

  // Panels with a text field that should take typing as soon as they open
  // (the clipboard search) set this; others get focus when clicked.
  property bool grabKeyboard: false

  // Detail panels reached from the control center show a "‹ Control center"
  // link at the top; clicking it emits `back` (StatusCluster.qml handles it).
  property bool showBack: false
  signal back
  readonly property real backHeight: showBack ? 30 : 0

  // ---------------------------------------------------- moving between panels
  // Going from one panel to another doesn't fold back into the pill: the old
  // one's content slides away, and the new one takes over at exactly the old
  // one's size, then springs to its own while its content slides in — one
  // surface navigating, like going deeper into Settings. StatusCluster.qml
  // drives it with leave() on one panel and enterFrom() on the next.
  readonly property real shapeWidth: shape.width
  readonly property real shapeHeight: shape.height

  property bool snap: false        // size changes jump instead of animating
  // Open, or still on the way back. A panel at rest must not animate: its rest
  // size changes with the skin (also at startup, when the saved skin loads), and
  // animating that would map every panel on every screen at once.
  property bool out: false
  readonly property bool moving: (opened || out) && !snap
  property bool useStart: false
  property real startW: 0
  property real startH: 0
  property real slide: 0           // content offset while sliding
  property bool manual: false      // content opacity driven by the slide
  property real manualOpacity: 1
  property bool leaving: false
  property var leaveThen: null

  // Dynamic island: part of the pill (see the top).
  readonly property bool merged: Skin.island && !(Hyprland.monitorFor(root.screen)?.activeWorkspace?.hasFullscreen ?? false)
  readonly property string screenName: root.screen?.name ?? ""
  readonly property real tabWidth: Skin.homeWidths[screenName] ?? 300
  // A panel this wide, or as wide as the pill it is part of.
  function wide(w) {
    return root.merged ? Math.max(w, Math.min(root.tabWidth, 460)) : w;
  }
  // Takes over from whatever else is out of the pill, at that one's size. Not
  // the same as coming back to this panel from a deeper one.
  property bool takingOver: false
  // Not one that only shows while the pointer rests somewhere.
  readonly property bool passing: false

  // Normal open/close: content fades with the shape.
  property real autoOpacity: opened ? 1 : 0
  Behavior on autoOpacity {
    NumberAnimation {
      duration: root.opened ? 200 : 120
    }
  }

  function enterFrom(w, h, dir) {
    root.snap = true;
    root.startW = w;
    root.startH = h;
    root.useStart = true;
    root.manual = true;
    root.manualOpacity = 0;
    root.slide = 36 * dir;
    root.opened = true;
    // One frame at the old panel's size, then spring to ours.
    enterRelease.restart();
  }

  function leave(dir, then) {
    root.leaving = true;
    armGrab.stop();
    grab.active = false;
    root.leaveThen = then;
    root.manualOpacity = body.opacity;
    root.manual = true;
    slideOut.dir = dir;
    slideOut.restart();
  }

  Timer {
    id: enterRelease
    interval: 16
    onTriggered: {
      root.snap = false;
      root.useStart = false;
      slideIn.restart();
    }
  }

  ParallelAnimation {
    id: slideIn
    SequentialAnimation {
      PauseAnimation {
        duration: 90
      }
      NumberAnimation {
        target: root
        property: "manualOpacity"
        to: 1
        duration: 260
        easing.type: Easing.OutQuad
      }
    }
    NumberAnimation {
      target: root
      property: "slide"
      to: 0
      duration: 520
      easing.type: Easing.BezierSpline
      easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1]
    }
    onFinished: root.manual = false
  }

  ParallelAnimation {
    id: slideOut
    property int dir: 1
    NumberAnimation {
      target: root
      property: "manualOpacity"
      to: 0
      duration: 160
      easing.type: Easing.OutQuad
    }
    NumberAnimation {
      target: root
      property: "slide"
      to: -36 * slideOut.dir
      duration: 200
      easing.type: Easing.InCubic
    }
    onFinished: {
      if (root.leaveThen)
        root.leaveThen();
      root.leaveThen = null;
      vanish.restart();
    }
  }

  // The next panel is mapped on top by now; drop this one without shrinking.
  Timer {
    id: vanish
    interval: 70
    onTriggered: {
      root.snap = true;
      root.opened = false;
      root.slide = 0;
      root.manual = false;
      root.leaving = false;
      Qt.callLater(() => root.snap = false);
    }
  }

  // The pill this grows out of: its width, height and gap from the screen's
  // right edge. Its top is centred in the bar like every island.
  property real pillWidth: 100

  // Growing rightwards from a pill on the left instead, at pillLeft.
  property bool fromLeft: false
  property real pillLeft: 0

  // What the pill shows, drawn at the same spot while it dissolves.
  property Component face: statusFace

  Component {
    id: statusFace
    StatusFace {
      lit: true
    }
  }
  readonly property real pillHeight: Theme.islandHeight
  readonly property real pillRight: Skin.island ? 0 : Theme.margin

  // Dynamic island: a drop out of the middle of the pill (see the top).
  readonly property bool centred: Skin.island
  // The pill's bottom edge, as DynamicIsland.qml draws it (28px tall).
  readonly property real homeBottom: Theme.pillTop + Theme.pillHeight

  // What the shape folds back to. Centred, that is nothing at all, just inside
  // the pill's bottom edge: this window is above the pill, so anything higher
  // would cover the pill's face.
  readonly property real closedWidth: merged ? Math.min(cardWidth, tabWidth) : centred ? 150 : pillWidth
  readonly property real closedHeight: centred ? 0 : pillHeight
  // The content holds still in the middle while the shape opens around it.
  readonly property real contentShift: centred ? (shape.width - cardWidth) / 2 : 0
  readonly property real closedTop: merged ? Theme.growTop : centred ? homeBottom - 1 : pillTop

  // The liquid between the pill and the drop, as in DynamicIsland.qml.
  property real tether: 0
  NumberAnimation {
    id: tetherAnim
    target: root
    property: "tether"
    to: 0
    duration: 720
    easing.type: Easing.InQuad
  }

  readonly property real openTop: merged ? Theme.growTop : Skin.island ? Theme.dropTop : root.pillTop
  readonly property real pillTop: (Theme.barHeight - Theme.islandHeight) / 2

  function toggle() {
    opened ? close() : open();
  }
  function open() {
    const other = root.merged && !root.opened ? Skin.grown[root.screenName] ?? null : null;
    if (other && other !== root && other.shapeHeight > 20) {
      root.takingOver = true;
      root.enterFrom(other.shapeWidth, other.shapeHeight, 1);
      root.takingOver = false;
      other.close();
      return;
    }
    root.opened = true;
  }
  function close() {
    root.opened = false;
  }

  // ------------------------------------------------------------- the curves
  readonly property var shapeCurve: [0.34, 1.32, 0.5, 1, 1, 1]
  readonly property int morphMs: 620

  // ----------------------------------------------------------------- window
  anchors {
    top: true
    left: root.fromLeft && !root.centred
    // Neither side: the compositor centres it.
    right: !root.fromLeft && !root.centred
  }
  // Centred: as wide as the widest panel, since one can take over at the size of
  // another (enterFrom).
  implicitWidth: Math.max(cardWidth, centred ? 766 : 0) + 240
  // Mist: room for the fog to thin out below the longest panel.
  implicitHeight: Skin.mist ? Math.max(760, screen ? screen.height : 0) : Skin.island ? 800 : 760
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"

  WlrLayershell.namespace: "quickshell:panel"
  // Overlay so it reliably sits above the bar's own pill while it grows.
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !opened ? WlrKeyboardFocus.None : grabKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

  // Only mapped while open or on its way back to the pill.
  visible: opened || shape.visible

  mask: Region {
    x: !root.opened ? 0 : root.centred ? (root.width - root.openWidth) / 2 : shape.x
    y: root.opened ? root.openTop : 0
    width: root.opened ? root.openWidth : 0
    height: root.opened ? root.openHeight : 0
  }

  readonly property real openWidth: cardWidth
  readonly property real openHeight: 14 + backHeight + body.implicitHeight + 16

  // 0 at the pill, 1 fully open — from the animated height, so anything tied
  // to it moves in exact step with the shape, both ways.
  readonly property real progress: Math.max(0, Math.min(1, (shape.height - closedHeight) / Math.max(1, openHeight - closedHeight)))

  // ---------------------------------------------------------- click outside
  // As Popup.qml: Hyprland refuses a grab for a surface it has not mapped yet,
  // and refuses it silently, so ask until it sticks.
  HyprlandFocusGrab {
    id: grab
    windows: [root]
    onCleared: {
      if (!root.leaving)
        root.close();
    }
  }

  Timer {
    id: armGrab
    property int attempts: 0
    interval: 40
    repeat: true
    onTriggered: {
      if (!root.opened || grab.active || attempts > 25) {
        stop();
        return;
      }
      attempts++;
      grab.active = true;
    }
  }

  onOutChanged: {
    if (root.merged && root.out)
      Skin.setGrown(root.screenName, root);
    else
      Skin.endGrown(root.screenName, root);
  }

  // A Connections block, not onOpenedChanged: panels deriving from this
  // define their own handler, which would replace ours.
  Connections {
    target: root
    function onOpenedChanged() {
      // Not when one panel hands over to the next: nothing leaves the pill.
      tetherAnim.stop();
      root.tether = root.centred && !root.merged && !root.snap ? (root.opened ? 1 : 0.7) : 0;
      if (root.tether > 0)
        tetherAnim.start();
      if (root.opened) {
        root.out = true;
        // Opened again while still on its way back, and another was out since.
        if (root.merged)
          Skin.setGrown(root.screenName, root);
        armGrab.attempts = 0;
        armGrab.restart();
      } else {
        armGrab.stop();
        grab.active = false;
        if (shape.folded)
          root.out = false;
      }
    }
  }

  // ------------------------------------------------------------------ shape
  // The island's soft edge, and a shadow: panels float over the windows.
  Halo {
    target: shape
    shadow: true
    visible: !Skin.neon && !Skin.mist && !root.merged
  }

  // Mist: fog gathering behind the content instead of a pane. Beside the
  // shape, not in it, because the shape clips.
  FogSurface {
    anchors.fill: shape
    // Already thick at the screen's top edge, or the bar's icons show through.
    anchors.topMargin: -40
    visible: Skin.mist && shape.visible
    opacity: Math.min(1, root.progress * 1.6)
  }

  // Cream: the panel is the bar's tab grown longer, still hanging from the line
  // and, on the right, still against the screen's edge.
  CreamTab {
    visible: Skin.cream && shape.visible
    opacity: Theme.creamPanel
    x: shape.x
    width: root.fromLeft ? shape.width : root.width - shape.x
    height: shape.y + shape.height
    radius: shape.radius
    flushRight: !root.fromLeft
  }

  Rectangle {
    id: shape

    // Grows leftwards and down from the pill's top-right corner, or evenly to
    // both sides out of the middle.
    x: root.centred ? (root.width - width) / 2 : root.fromLeft ? root.pillLeft : root.width - root.pillRight - width
    y: root.opened ? root.openTop : root.closedTop
    width: root.useStart ? root.startW : root.opened ? root.openWidth : root.closedWidth
    height: root.useStart ? root.startH : root.opened ? root.openHeight : root.closedHeight
    radius: Skin.neon ? 0 : Math.max(0, Math.min(height / 2, 22))
    clip: true

    color: Skin.neon || Skin.mist || Skin.cream || root.merged ? "transparent" : Theme.glassPanel
    border.width: Skin.neon || Skin.mist || Skin.cream || root.merged ? 0 : 1
    // Light mode: a thin dark line outside and a bright one just inside, the
    // two faces of a pane's edge, so it shows over white pages as well.
    border.color: Theme.isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.16)

    Rectangle {
      visible: Theme.isLight && !Skin.neon && !Skin.creamy && !root.merged
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, parent.radius - 1)
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.75)
    }

    GlassSheen {
      radius: parent.radius
      reach: Math.min(0.55, 70 / Math.max(1, parent.height))
      visible: !Skin.neon && !Skin.mist && !Skin.cream && !Skin.island
    }

    // Neon skin: a dark cut-corner slab, cyan hairline round it and a solid
    // cyan line along the top, like the island's cards.
    CutShape {
      visible: Skin.neon
      cut: Math.min(16, parent.height / 3)
      fill: Qt.rgba(0.012, 0.016, 0.035, 0.95)
      stroke: Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.35)
    }
    Rectangle {
      visible: Skin.neon && root.progress > 0.05
      x: Math.min(16, parent.height / 3)
      width: parent.width - x
      height: 2
      color: Theme.neonInfo
      opacity: Math.min(1, root.progress * 2)
    }

    // Only drawn while open or on the way back; at rest the bar's pill shows.
    visible: root.opened || (root.out && !folded)
    readonly property bool folded: (root.merged || width <= root.closedWidth + 0.5) && height <= root.closedHeight + 0.5
    onFoldedChanged: {
      if (folded && !root.opened)
        root.out = false;
    }

    Behavior on y {
      enabled: Skin.island && root.moving
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }
    Behavior on width {
      enabled: root.moving
      SequentialAnimation {
        // The island starts down before it widens.
        PauseAnimation {
          duration: root.merged && shape.height < 20 ? 60 : 0
        }
        NumberAnimation {
          duration: root.morphMs
          easing.type: Easing.BezierSpline
          easing.bezierCurve: root.shapeCurve
        }
      }
    }
    Behavior on height {
      enabled: root.moving
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }

    // The pill's own face, on the same spot it has on the bar. It dissolves in
    // the first third of the opening and comes back in the last third of the
    // closing, so the pill melts into the panel instead of staying on top.
    // Centred, the pill stays where it is and keeps its face.
    Loader {
      active: !root.centred
      sourceComponent: root.face
      anchors.left: root.fromLeft ? parent.left : undefined
      anchors.right: root.fromLeft ? undefined : parent.right
      anchors.leftMargin: Theme.padding
      anchors.rightMargin: Theme.padding
      y: (root.pillHeight - height) / 2
      opacity: 1 - Math.min(1, root.progress * 3)
      scale: 1 - root.progress * 0.15
      visible: opacity > 0.01
    }

    // ‹ Control center
    Rectangle {
      id: backLink
      visible: root.showBack
      x: 10 + root.slide + root.contentShift
      y: 10
      width: backRow.implicitWidth + 16
      height: 24
      radius: 12
      color: backArea.containsMouse ? Theme.hover : "transparent"
      opacity: body.opacity
      scale: backArea.pressed ? 0.94 : 1

      Behavior on color {
        ColorAnimation {
          duration: Theme.animFast
        }
      }
      Behavior on scale {
        NumberAnimation {
          duration: 260
          easing.type: Easing.BezierSpline
          easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
        }
      }

      Row {
        id: backRow
        anchors.centerIn: parent
        spacing: 4

        Text {
          renderType: Theme.textRender
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.chevronLeft
          font.family: Theme.iconFamily
          font.pixelSize: Theme.iconSize
          color: backArea.containsMouse ? Theme.accent : Theme.fgDim
          // Nudges left on hover, pointing the way.
          transform: Translate {
            x: backArea.containsMouse ? -2 : 0
            Behavior on x {
              NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
              }
            }
          }
        }

        Text {
          renderType: Theme.textRender
          anchors.verticalCenter: parent.verticalCenter
          text: "Control center"
          font.family: Theme.textFamily
          font.features: Theme.tabular
          font.pixelSize: Theme.smallSize + 1
          color: backArea.containsMouse ? Theme.fg : Theme.fgDim
        }
      }

      MouseArea {
        id: backArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.back()
      }
    }

    Column {
      id: body
      x: 14 + root.slide + root.contentShift
      y: 14 + root.backHeight
      width: root.cardWidth - 28
      spacing: 12

      // Fades out quickly on close so the shrinking shape is clean; while
      // moving between panels the slide drives it instead.
      opacity: root.manual ? root.manualOpacity : root.autoOpacity
      // Settles into place as the island opens round it.
      transform: Translate {
        y: root.merged && !root.manual ? -14 * (1 - root.autoOpacity) : 0
      }
    }
  }
  LiquidNeck {
    visible: root.centred && !root.merged && shape.visible && waist > 0.02
    sideways: false
    readonly property real gap: shape.y - root.homeBottom
    x: root.width / 2 - half
    y: root.homeBottom - 5
    width: half * 2
    height: Math.max(0, gap + 10)
    half: Math.min(Skin.homeWidths[root.screen?.name] ?? 300, shape.width) * 0.3
    waist: root.tether * (1 - Math.max(0, gap) / 26)
    fill: Theme.islandBody
  }
}
