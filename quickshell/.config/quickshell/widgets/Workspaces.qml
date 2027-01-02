// Workspaces.qml — live Hyprland workspaces, for one screen.
//
// Each existing workspace is a small dot in the colour of its main app; the one
// this screen is showing is covered by a pill, and the focused one takes the
// accent colour. A dot pulses when a window there wants attention. No numbers,
// as in the bar design, until SUPER+N (WorkspaceNumbers.qml): then every dot
// widens into a small pill with its workspace number on it, until SUPER+N again.
// Click to switch, scroll anywhere on the group to cycle.
//
// The pill is one rectangle whose two edges are driven by separate springs. The
// edge in the direction of travel is stiff and arrives first; the trailing edge
// is soft and catches up, so the pill stretches across the gap and then snaps
// back with a little overshoot. A fainter ghost lags further behind, which is
// what smears a quick run of switches. Both spring sets are tunable below.
//
// A bar lists only the workspaces living on its own monitor. Listing all of
// them put the same row on every screen, which says nothing about the screen
// you are looking at — and clicking a pill there dragged you to another
// monitor.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

Item {
  id: root

  // The screen this instance's bar is on. Set by Bar.qml; left unset the row
  // falls back to every workspace, which is the right answer for a single
  // monitor and harmless on more.
  property var barScreen: null

  // Where the window this sits in starts on the screen (the previews are placed
  // on the screen; the island's window doesn't start at its left edge).
  property real windowLeft: 0

  // Dynamic island: a card is open in the pill, so no previews.
  property bool cardOut: false

  // `var`, not HyprlandMonitor: that type is exported from the private
  // Quickshell.Hyprland._Ipc module, and naming a type QML cannot resolve
  // fails the whole shell, not just this widget.
  readonly property var monitor: barScreen ? Hyprland.monitorFor(barScreen) : null

  implicitWidth: row.implicitWidth
  implicitHeight: Skin.mist ? Theme.islandHeight : 18

  // SUPER+N: dots become numbered pills.
  // The Neon skin always shows them, as square tabs: 01, 02, 03.
  // So does Mist, as plain numbers: the current one underlined in the accent,
  // a dot under the others that have windows, empty ones dim.
  readonly property bool numbered: WorkspaceNumbers.shown || Skin.neon || Skin.mist
  readonly property real dotW: Skin.mist ? 24 : Skin.neon ? 22 : numbered ? 17 : 8
  readonly property real dotH: Skin.neon ? 16 : numbered ? 14 : 8
  readonly property real dotRadius: Skin.neon ? 1 : dotH / 2
  // The moving pill: the dot's size, or in Mist a line under the number.
  readonly property real pillH: Skin.mist ? 3 : dotH
  readonly property real pillY: Skin.mist ? height - 3 : (height - pillH) / 2

  function label(id) {
    const l = WorkspaceNumbers.label(id);
    return Skin.neon && /^[0-9]$/.test(String(l)) ? "0" + l : l;
  }

  // Number colour on a dot: dark on a bright colour, light on a dark or faint one.
  function ink(c) {
    if (c.a < 0.6)
      return Theme.fg;
    const lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    return lum > 0.45 ? Qt.rgba(0.04, 0.04, 0.04, 0.9) : Qt.rgba(1, 1, 1, 0.95);
  }

  readonly property var sizeEase: [0.16, 1, 0.3, 1, 1, 1]

  // The slot of the workspace this screen is showing. `rep.count` is read so the
  // binding re-runs once the Repeater has actually built the delegate.
  readonly property Item activeSlot: {
    rep.count;
    const i = wsModel.values.findIndex(w => w.active);
    return i >= 0 ? rep.itemAt(i) : null;
  }

  // Where each edge of the pill wants to be, in this item's coordinates.
  readonly property real targetLeft: activeSlot ? row.x + activeSlot.x : 0
  readonly property real targetRight: activeSlot ? row.x + activeSlot.x + activeSlot.width : 0
  property real previousCentre: -1
  readonly property bool movingRight: (targetLeft + targetRight) / 2 >= previousCentre

  onTargetLeftChanged: Qt.callLater(() => root.previousCentre = (root.targetLeft + root.targetRight) / 2)

  // Stiffness/damping of the two edges. Qt's SpringAnimation: higher spring is
  // snappier, lower damping rings longer.
  readonly property real leadSpring: 9.0
  readonly property real leadDamping: 0.32
  readonly property real tailSpring: 3.8
  readonly property real tailDamping: 0.26

  // No spring on the first placement, or the pill would fly in from x = 0 when
  // the bar starts.
  property bool ready: false
  Timer {
    running: true
    interval: 600
    onTriggered: root.ready = true
  }

  property real edgeLeft: targetLeft
  property real edgeRight: targetRight

  Behavior on edgeLeft {
    enabled: root.ready && root.activeSlot !== null
    SpringAnimation {
      spring: root.movingRight ? root.tailSpring : root.leadSpring
      damping: root.movingRight ? root.tailDamping : root.leadDamping
      epsilon: 0.2
    }
  }
  Behavior on edgeRight {
    enabled: root.ready && root.activeSlot !== null
    SpringAnimation {
      spring: root.movingRight ? root.leadSpring : root.tailSpring
      damping: root.movingRight ? root.leadDamping : root.tailDamping
      epsilon: 0.2
    }
  }

  // The ghost: the same edges again, but eased slowly instead of sprung.
  property real ghostLeft: edgeLeft
  property real ghostRight: edgeRight
  Behavior on ghostLeft {
    enabled: root.ready
    NumberAnimation {
      duration: 260
      easing.type: Easing.OutCubic
    }
  }
  Behavior on ghostRight {
    enabled: root.ready
    NumberAnimation {
      duration: 260
      easing.type: Easing.OutCubic
    }
  }

  // Switching goes through an explicit Lua dispatch rather than Quickshell's
  // own workspace activate() method. That method still sends `dispatch
  // workspace <n>`, which Hyprland 0.57 rejects outright — it parses every
  // dispatch as Lua now, so the old string form is a syntax error and the
  // click silently did nothing. JSON.stringify quotes and escapes the name.
  function focusWorkspace(ws) {
    HyprCompat.dispatch("workspace " + ws.name, "hl.dsp.focus({ workspace = " + JSON.stringify(ws.name) + " })");
  }

  // Hyprland reports workspaces in creation order, so sort by id. Negative ids
  // are special workspaces (your SUPER+S scratchpad) — those get their own
  // indicator rather than a slot in the row.
  //
  // `w.monitor` is null for a moment while Hyprland is still filling a newly
  // created workspace in, so compare by name rather than identity and keep
  // nothing that has no monitor yet.
  ScriptModel {
    id: wsModel
    values: Array.from(Hyprland.workspaces.values).filter(w => w.id > 0 && (!root.monitor || (w.monitor && w.monitor.name === root.monitor.name))).sort((a, b) => WorkspaceNumbers.order(a.id) - WorkspaceNumbers.order(b.id))
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Skin.mist ? 8 : 5

    Repeater {
      id: rep
      model: wsModel

      // The hit target is the full bar height, so the 8px dots stay easy to
      // click.
      delegate: Item {
        id: slot

        required property var modelData
        // `active` is the workspace this screen is currently showing; `focused`
        // is the one the keyboard is in, which is on exactly one screen. Both
        // stretch the dot, but only the focused one takes the full accent — so
        // a glance at the other monitors still tells you where you are.
        readonly property bool active: modelData.active
        readonly property bool focused: modelData.focused
        // Hyprland keeps a workspace urgent until it is visited, even after the
        // window that asked for attention has closed; an empty one has nothing
        // to look at, so it doesn't pulse.
        readonly property bool urgent: modelData.urgent && Hyprland.toplevels.values.some(t => t.workspace && t.workspace.id === modelData.id)

        // The app with the most windows here; the first one found wins a tie.
        readonly property string mainApp: {
          const counts = {};
          let best = "";
          for (const t of Array.from(Hyprland.toplevels.values)) {
            if (!t.workspace || t.workspace.id !== modelData.id)
              continue;
            const cls = (t.wayland ? t.wayland.appId : "") || (t.lastIpcObject ? t.lastIpcObject.class : "") || "";
            if (!cls)
              continue;
            counts[cls] = (counts[cls] ?? 0) + 1;
            if (!best || counts[cls] > counts[best])
              best = cls;
          }
          return best;
        }
        readonly property string appHex: AppColors.colorFor(mainApp)

        function tinted(alpha) {
          const c = Qt.color(appHex);
          return Qt.rgba(c.r, c.g, c.b, alpha);
        }

        // The active slot is wider so the pill has room; the dot itself stays
        // a dot and the pill, drawn above, does the stretching.
        implicitWidth: slot.active && !Skin.mist ? root.dotW + 14 : root.dotW
        implicitHeight: root.implicitHeight

        Behavior on implicitWidth {
          NumberAnimation {
            duration: 140
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1]
          }
        }

        // Neon: dark tabs with the app's colour in the number; only the
        // focused one lights up in cyan.
        // Mist has no tabs; the tone is the underline's, and the number's ink
        // says the rest.
        readonly property color mistInk: slot.urgent ? Theme.crit : slot.active || slot.mainApp || mouse.containsMouse ? Theme.fg : Qt.rgba(Theme.fgDim.r, Theme.fgDim.g, Theme.fgDim.b, 0.62)
        readonly property color tone: Skin.mist ? (slot.urgent ? Theme.crit : slot.focused ? Theme.accent : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.5)) : Skin.neon && !slot.urgent && !slot.focused ? Qt.rgba(1, 1, 1, mouse.containsMouse ? 0.14 : slot.active ? 0.1 : 0.06) : slot.urgent ? Theme.crit : slot.focused ? Theme.accent : slot.appHex ? slot.tinted(mouse.containsMouse ? 1 : slot.active ? 0.95 : 0.75) : slot.active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : mouse.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.55) : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.28)

        Rectangle {
          id: dot

          anchors.centerIn: parent
          width: root.dotW
          height: root.dotH
          radius: root.dotRadius
          color: Skin.mist ? "transparent" : slot.tone

          Behavior on width {
            NumberAnimation {
              duration: 220
              easing.type: Easing.BezierSpline
              easing.bezierCurve: root.sizeEase
            }
          }
          Behavior on height {
            NumberAnimation {
              duration: 220
              easing.type: Easing.BezierSpline
              easing.bezierCurve: root.sizeEase
            }
          }

          Text {
            renderType: Theme.textRender
            anchors.centerIn: parent
            anchors.verticalCenterOffset: Skin.mist ? -3 : 0
            text: root.label(slot.modelData.id)
            color: Skin.mist ? slot.mistInk : Skin.neon && !slot.urgent && !slot.focused ? (slot.appHex ? slot.tinted(1) : Theme.fgDim) : root.ink(slot.tone)
            font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Skin.mist ? 15 : 11
            font.weight: Skin.mist ? (slot.active ? Font.Medium : Font.Normal) : Font.Bold
            opacity: root.numbered ? 1 : 0
            scale: root.numbered ? 1 : 0.5
            Behavior on opacity {
              NumberAnimation {
                duration: 180
              }
            }
            Behavior on scale {
              NumberAnimation {
                duration: 220
                easing.type: Easing.OutBack
              }
            }
          }

          SequentialAnimation on scale {
            running: slot.urgent
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation {
              to: 1.45
              duration: 520
              easing.type: Easing.InOutSine
            }
            NumberAnimation {
              to: 1
              duration: 520
              easing.type: Easing.InOutSine
            }
          }

          Behavior on color {
            ColorAnimation {
              duration: 300
            }
          }
        }

        // Mist: something is open here.
        Rectangle {
          visible: Skin.mist && !slot.active && slot.mainApp !== ""
          anchors.horizontalCenter: parent.horizontalCenter
          y: root.height - 4
          width: 4
          height: 4
          radius: 2
          color: slot.urgent ? Theme.crit : Theme.fgDim
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          anchors.leftMargin: -2
          anchors.rightMargin: -2
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: preview.showFor(slot.modelData, slot, root.windowLeft)
          onExited: preview.hideSoon(slot)
          onClicked: {
            preview.hideNow();
            root.focusWorkspace(slot.modelData);
          }
        }
      }
    }

  }

  Rectangle {
    id: ghost
    // Only while the pill is actually moving; at rest it sits exactly under the
    // pill and anything it adds there reads as a halo.
    visible: root.activeSlot !== null && (Math.abs(root.ghostLeft - root.edgeLeft) > 1.5 || Math.abs(root.ghostRight - root.edgeRight) > 1.5)
    y: root.pillY
    x: Math.min(root.ghostLeft, root.ghostRight)
    width: Math.max(root.dotW, Math.abs(root.ghostRight - root.ghostLeft))
    height: root.pillH
    radius: Math.min(root.dotRadius, height / 2)
    color: pill.color
    opacity: 0.25
  }

  // Flip to bring the glow back.
  readonly property bool glow: false

  // Glow: two wider, fainter copies of the pill's footprint stacked under it.
  // Cheaper than blurring a layer on every frame of a spring, and the bar is
  // always on screen.
  Rectangle {
    visible: root.glow && root.activeSlot !== null
    x: pill.x - 7
    y: (root.height - height) / 2
    width: pill.width + 14
    height: 22
    radius: 11
    color: pill.color
    opacity: 0.05
  }
  Rectangle {
    visible: root.glow && root.activeSlot !== null
    x: pill.x - 3.5
    y: (root.height - height) / 2
    width: pill.width + 7
    height: 15
    radius: 7.5
    color: pill.color
    opacity: 0.11
  }

  Rectangle {
    id: pill
    visible: root.activeSlot !== null
    y: root.pillY
    // Edges can cross for a frame while the springs overshoot; sort them so the
    // width never goes negative, and never shrink below a dot.
    x: Math.min(root.edgeLeft, root.edgeRight)
    width: Math.max(root.dotW, Math.abs(root.edgeRight - root.edgeLeft))
    height: root.pillH
    radius: Math.min(root.dotRadius, height / 2)
    color: root.activeSlot ? root.activeSlot.tone : Theme.accent

    Behavior on height {
      NumberAnimation {
        duration: 220
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.sizeEase
      }
    }

    // The pill covers the active dot, so it carries that number itself.
    Text {
      visible: !Skin.mist
      renderType: Theme.textRender
      anchors.centerIn: parent
      text: root.activeSlot ? root.label(root.activeSlot.modelData.id) : ""
      color: root.ink(pill.color)
      font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: 11
      font.bold: true
      opacity: root.numbered ? 1 : 0
      scale: root.numbered ? 1 : 0.5
      Behavior on opacity {
        NumberAnimation {
          duration: 180
        }
      }
      Behavior on scale {
        NumberAnimation {
          duration: 220
          easing.type: Easing.OutBack
        }
      }
    }

    Behavior on color {
      ColorAnimation {
        duration: 300
      }
    }
  }

  WorkspacePreview {
    id: preview
    busy: root.cardOut
    barScreen: root.barScreen
    onChosen: ws => root.focusWorkspace(ws)
  }

  // Scrolling walks this screen's own pills, wrapping at the ends. `workspace
  // e+1` would wander onto whatever workspace happens to be next globally, and
  // it acts on the focused monitor — not the one being scrolled on.
  WheelHandler {
    onWheel: event => {
      const list = wsModel.values;
      if (!root.monitor || list.length === 0) {
        // Lua, not `workspace e-1`: Hyprland 0.57 parses a dispatch as Lua and
        // rejects the old string form outright ("')' expected near '1'").
        const up = event.angleDelta.y > 0;
        HyprCompat.dispatch(up ? "workspace e-1" : "workspace e+1", up ? 'hl.dsp.focus({ workspace = "e-1" })' : 'hl.dsp.focus({ workspace = "e+1" })');
        return;
      }

      const current = list.findIndex(w => w.active);
      const step = event.angleDelta.y > 0 ? -1 : 1;
      // No active pill yet: start from whichever end the scroll points at.
      const next = current < 0 ? (step > 0 ? 0 : list.length - 1) : (current + step + list.length) % list.length;
      root.focusWorkspace(list[next]);
    }
  }
}
