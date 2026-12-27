// SoundDrops.qml — Mod+A: every app making sound drips out of the island as a
// drop, filled with liquid up to its volume. The surface moves with the sound.
//
//   drag up or down, or scroll   its volume
//   click                        mute
//   pull it off the island       the outputs pop up under it: let go over one to
//                                play there, anywhere else to hear only that app
//
// Mixer.qml knows the apps and does the work. Same springs and necks as the
// drops for files (DropActions.qml), stepped once a frame while they are out.
import QtQuick
import QtQuick.Shapes
import Quickshell
import qs
import "drops.js" as Draw

Item {
  id: root

  property real pillX: width / 2
  property real pillWidth: 150
  property real pillBottom: 36
  property real cardTop: 39
  property color body: "#050403"
  property color ink: "#f4efe2"
  property color hot: "white"
  property color rim: Qt.rgba(1, 1, 1, 0.2)
  property string screenName: ""

  readonly property bool open: Mixer.open && Mixer.screenName === screenName
  readonly property int count: Mixer.keys.length
  readonly property int many: Mixer.outputs.length > 1 ? Mixer.outputs.length : 0

  readonly property real r: 44
  readonly property real step: 108
  readonly property real outY: cardTop + 316
  readonly property real zoneWidth: Math.max(count * step, many * 104, 240) + 80
  readonly property real zoneHeight: outY + 70

  // How far to pull before a drop comes loose, and how far is a full volume.
  readonly property real pullDown: 130
  readonly property real pullAside: 74
  readonly property real travel: 130

  function slotX(i) {
    return width / 2 + (i - (count - 1) / 2) * step;
  }
  function slotY(i) {
    return cardTop + 92 - Math.min(3, Math.abs(i - (count - 1) / 2)) * 9;
  }
  function outX(j) {
    return width / 2 + (j - (many - 1) / 2) * 104;
  }

  // --------------------------------------------------------- what it says
  property string said: ""
  property real saidFor: 0
  readonly property string say: !open ? "" : count === 0 ? "Nothing is playing" : saidFor > 0 ? said : ""
  function tell(text, seconds) {
    root.said = text;
    root.saidFor = seconds ?? 1.3;
  }

  // -------------------------------------------------------------- in the hand
  property string held: ""
  property bool loose: false
  property bool moved: false
  property real sx: 0
  property real sy: 0
  property real px: 0
  property real py: 0
  property real from: 0
  property int over: -1

  function dropAt(x, y) {
    for (let i = 0; i < drops.count; i++) {
      const d = drops.itemAt(i);
      if (d && Math.hypot(x - d.cx, y - d.cy) < root.r + 6)
        return d;
    }
    return null;
  }

  function percent(d) {
    return d.name + " " + Math.round(Mixer.volume(d.key) * 100) + "%";
  }

  function press(x, y) {
    const d = root.dropAt(x, y);
    if (!d)
      return false;
    root.sx = root.px = x;
    root.sy = root.py = y;
    root.from = Mixer.volume(d.key);
    root.moved = root.loose = false;
    root.held = d.key;
    Mixer.busy = true;
    return true;
  }

  function drag(x, y) {
    root.px = x;
    root.py = y;
    const d = root.dropFor(root.held);
    if (!d)
      return;
    if (Math.hypot(x - root.sx, y - root.sy) > 5)
      root.moved = true;
    if (!root.moved)
      return;
    if (!root.loose && (y - root.sy > root.pullDown || Math.abs(x - root.sx) > root.pullAside)) {
      // Off it comes, as loud as it was.
      root.loose = true;
      Mixer.setVolume(d.key, root.from);
    }
    if (!root.loose) {
      const v = Draw.clamp(root.from - (y - root.sy) / root.travel, 0, 1);
      Mixer.setVolume(d.key, v);
      if (v > 0.01 && Mixer.muted(d.key))
        Mixer.setMuted(d.key, false);
      root.tell(root.percent(d));
      return;
    }
    let hit = -1;
    for (let j = 0; j < root.many; j++) {
      if (Math.hypot(x - root.outX(j), y - root.outY) < 58)
        hit = j;
    }
    root.over = hit;
    root.tell(hit >= 0 ? d.name + " to " + Mixer.outputs[hit].label : Mixer.solo === d.key ? "Bring the others back" : "Only " + d.name, 0.4);
  }

  function release() {
    const d = root.dropFor(root.held);
    if (d && !root.moved) {
      if (Mixer.solo !== "" && Mixer.solo !== d.key) {
        Mixer.hearAll();
        root.tell("Everything back on");
      } else {
        const on = !Mixer.muted(d.key);
        Mixer.setMuted(d.key, on);
        root.tell(on ? d.name + " muted" : root.percent(d));
      }
    } else if (d && root.loose) {
      if (root.over >= 0) {
        Mixer.send(d.key, Mixer.outputs[root.over]);
        root.tell(d.name + " on " + Mixer.outputs[root.over].label, 1.6);
      } else if (Mixer.solo === d.key) {
        Mixer.hearAll();
        root.tell("Everything back on");
      } else if (root.count > 1) {
        Mixer.hearOnly(d.key);
        root.tell("Only " + d.name, 1.6);
      }
    }
    root.letGo();
  }

  function letGo() {
    root.held = "";
    root.loose = false;
    root.over = -1;
    Mixer.busy = false;
  }

  function dropFor(key) {
    for (let i = 0; i < drops.count; i++) {
      if (key !== "" && drops.itemAt(i)?.key === key)
        return drops.itemAt(i);
    }
    return null;
  }

  MouseArea {
    id: hand
    x: (root.width - width) / 2
    y: root.pillBottom
    width: root.zoneWidth
    height: root.zoneHeight - y
    enabled: root.open
    hoverEnabled: true
    cursorShape: root.held !== "" ? Qt.ClosedHandCursor : root.dropAt(x + mouseX, y + mouseY) ? Qt.OpenHandCursor : Qt.ArrowCursor
    onPressed: event => {
      // Beside the drops: put them away.
      if (!root.press(x + event.x, y + event.y) && Mixer.sticky)
        Mixer.hide();
    }
    onPositionChanged: event => {
      if (root.held !== "")
        root.drag(x + event.x, y + event.y);
    }
    onReleased: root.release()
    onCanceled: root.letGo()
    onWheel: wheel => {
      const d = root.dropAt(x + wheel.x, y + wheel.y);
      if (!d || root.held !== "")
        return;
      Mixer.setVolume(d.key, Draw.clamp(Mixer.volume(d.key) + wheel.angleDelta.y / 120 * 0.05, 0, 1));
      if (Mixer.muted(d.key))
        Mixer.setMuted(d.key, false);
      root.tell(root.percent(d));
    }
  }

  // ----------------------------------------------------------------- motion
  property real clock: 0
  property real since: 9
  readonly property real tether: (open ? 1 : 0.7) * Math.max(0, 1 - Math.pow(since / 0.85, 2))
  property bool still: true

  onOpenChanged: {
    still = false;
    since = 0;
    if (open) {
      saidFor = 0;
    } else {
      root.held = "";
      root.loose = false;
      root.over = -1;
    }
  }
  // The apps stay known until the last drop is back inside.
  onStillChanged: Mixer.folding = !still && !open

  FrameAnimation {
    running: root.open || !root.still
    onTriggered: root.advance(Math.min(0.033, frameTime))
  }

  function spring(o, value, speed, to, stiff, damp, dt) {
    o[speed] += ((to - o[value]) * stiff - o[speed] * damp) * dt;
    o[value] += o[speed] * dt;
  }

  function advance(dt) {
    root.clock += dt;
    root.since += dt;
    if (root.saidFor > 0)
      root.saidFor -= dt;
    const loud = root.open ? Mixer.levels() : {};
    let calm = true, path = "";
    for (let i = 0; i < drops.count; i++) {
      const d = drops.itemAt(i);
      if (!d)
        continue;
      const mine = d.key === root.held, free = mine && root.loose;
      const out = root.open && root.since > Math.abs(i - (root.count - 1) / 2) * 0.06;
      root.spring(d, "k", "kv", out ? 1 : 0, out ? 230 : 300, out ? 17 : 32, dt);

      // The liquid pours in once the drop is nearly out, and sloshes as it rises
      // and as the drop is pulled about.
      const level = d.level, pull = d.oxv;
      root.spring(d, "level", "levelv", out && d.k > 0.7 && !d.muted ? d.volume : 0, 120, 12, dt);
      const gx = !mine ? 0 : free ? root.px - root.slotX(i) : (root.px - root.sx) * 0.12;
      const gy = !mine ? 0 : free ? root.py - root.slotY(i) : Draw.clamp((root.py - root.sy) * 0.1, -8, 13);
      root.spring(d, "ox", "oxv", gx, free ? 620 : 260, free ? 38 : 19, dt);
      root.spring(d, "oy", "oyv", gy, free ? 620 : 260, free ? 38 : 19, dt);
      d.tiltv += Draw.clamp((pull - d.oxv) * 0.02 + (d.level - level) * 9 * (i % 2 ? 1 : -1), -2, 2);
      root.spring(d, "tilt", "tiltv", 0, 90, 3.6, dt);
      d.tilt = Draw.clamp(d.tilt, -1, 1);
      root.spring(d, "big", "bigv", mine ? 1 : Mixer.solo === d.key ? 0.7 : 0, 300, 20, dt);

      // Up at once with the sound, down more slowly.
      const beat = d.muted ? 0 : Math.min(1, Math.sqrt(loud[d.key] ?? 0) * 1.15);
      d.beat += (beat - d.beat) * (1 - Math.exp(-dt * (beat > d.beat ? 26 : 9)));
      d.pour(root.clock + i);

      if (!out && Math.abs(d.k) < 0.004 && Math.abs(d.kv) < 0.05)
        d.k = d.kv = d.level = d.levelv = d.ox = d.oxv = d.oy = d.oyv = d.tilt = d.tiltv = 0;
      else
        calm = false;

      if (d.k > 0.03) {
        const top = d.cy - d.radiusNow, gap = top - root.pillBottom;
        const waist = Math.max(root.tether, free ? 0 : Draw.clamp(d.big, 0, 1) * 0.6) * 15 * (1 - Draw.clamp(gap / 90, 0, 1));
        if (gap > -4 && waist > 0.8)
          path += Draw.neck(d.homeX, root.pillBottom - 2, d.cx, top + d.radiusNow * 0.32, Math.min(24, d.radiusNow * 0.6), waist);
      }
    }
    for (let j = 0; j < outs.count; j++) {
      const o = outs.itemAt(j);
      if (!o)
        continue;
      root.spring(o, "k", "kv", root.loose ? 1 : 0, root.loose ? 230 : 320, root.loose ? 17 : 34, dt);
      root.spring(o, "h", "hv", root.over === j ? 1 : 0, 320, 22, dt);
      if (o.k > 0.01)
        calm = false;
    }
    necks.path = path;
    root.still = calm && !root.open;
  }

  Shape {
    anchors.fill: parent
    visible: necks.path !== ""
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: -1
      fillColor: root.body
      PathSvg {
        id: necks
        path: ""
      }
    }
  }

  // ---------------------------------------------------------------- outputs
  Repeater {
    id: outs
    model: root.many

    delegate: Rectangle {
      id: outDrop
      required property int index
      readonly property var output: Mixer.outputs[index] ?? null
      property real k: 0
      property real kv: 0
      property real h: 0
      property real hv: 0

      width: 84
      height: 84
      x: Draw.mix(root.width / 2, root.outX(index), Math.max(0, k)) - width / 2
      y: Draw.mix(root.slotY(0) + 40, root.outY, Math.max(0, k)) - height / 2
      scale: (0.2 + 0.8 * Math.max(0, k)) * (1 + 0.16 * h)
      visible: k > 0.03
      radius: Theme.corner(width / 2)
      color: root.body
      border.width: 1
      border.color: root.rim

      Column {
        anchors.centerIn: parent
        spacing: 1
        opacity: Draw.clamp((outDrop.k - 0.4) * 2, 0, 1)

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          renderType: Theme.textRender
          font.family: Theme.iconFamily
          font.pixelSize: 23
          text: outDrop.output ? outDrop.output.glyph : ""
          color: outDrop.h > 0.4 ? root.hot : root.ink
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Math.min(implicitWidth, 72)
          renderType: Theme.textRender
          font.family: Theme.textFamily
          font.pixelSize: Theme.smallSize
          font.weight: Font.Medium
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: outDrop.output ? outDrop.output.label : ""
          color: outDrop.h > 0.4 ? root.hot : root.ink
        }
      }
    }
  }

  // ------------------------------------------------------------------- apps
  Repeater {
    id: drops
    model: ScriptModel {
      values: Mixer.keys
    }

    delegate: Item {
      id: drop

      required property int index
      required property string modelData
      readonly property string key: modelData
      readonly property var app: Mixer.app(key)
      readonly property string name: app ? app.name : key
      readonly property real volume: Mixer.volume(key)
      readonly property bool muted: Mixer.muted(key)
      readonly property var elsewhere: Mixer.elsewhere(key)

      // How far out, how full, how far pulled, how much the surface leans, how
      // swollen; each with its speed. And how loud it is right now.
      property real k: 0
      property real kv: 0
      property real level: 0
      property real levelv: 0
      property real ox: 0
      property real oxv: 0
      property real oy: 0
      property real oyv: 0
      property real tilt: 0
      property real tiltv: 0
      property real big: 0
      property real bigv: 0
      property real beat: 0

      readonly property bool free: root.loose && root.held === key
      readonly property real out: Math.max(0, k)
      readonly property real homeX: Draw.clamp(root.slotX(index), root.pillX - root.pillWidth / 2 + 32, root.pillX + root.pillWidth / 2 - 32)
      readonly property real cx: Draw.mix(homeX, root.slotX(index), k) + ox * out
      readonly property real cy: Draw.mix(root.pillBottom - 14, root.slotY(index), k) + oy * out
      property real hush: muted ? 1 : 0
      Behavior on hush {
        NumberAnimation {
          duration: 260
          easing.type: Easing.OutCubic
        }
      }
      readonly property real radiusNow: root.r * (0.22 + 0.78 * out) * (1 + 0.1 * big - 0.1 * hush) * (free ? 0.88 : 1)

      function pour(time) {
        const amp = drop.beat * 5.5 * Draw.clamp(drop.level * 3, 0, 1);
        const R = root.r - 1.5;
        back.path = Draw.liquid(root.r, R, drop.level + (drop.level > 0.02 ? 0.035 : 0), -drop.tilt, amp * 0.8, time * 3 + 2, Skin.neon);
        front.path = Draw.liquid(root.r, R, drop.level, drop.tilt, amp, time * 4.4, Skin.neon);
      }

      x: cx - root.r
      y: cy - root.r
      z: root.held === key ? 2 : 1
      width: root.r * 2
      height: width
      scale: radiusNow / root.r
      visible: k > 0.02

      Rectangle {
        anchors.fill: parent
        radius: Theme.corner(width / 2)
        color: root.body
        border.width: 1
        border.color: root.rim
      }

      Shape {
        anchors.fill: parent
        opacity: Draw.clamp((drop.k - 0.4) * 2, 0, 1)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeWidth: -1
          fillColor: Qt.rgba(root.hot.r, root.hot.g, root.hot.b, 0.3)
          PathSvg {
            id: back
            path: ""
          }
        }
        ShapePath {
          strokeWidth: -1
          fillColor: Qt.rgba(root.hot.r, root.hot.g, root.hot.b, 0.5)
          PathSvg {
            id: front
            path: ""
          }
        }
      }

      Column {
        anchors.centerIn: parent
        spacing: 4
        opacity: Draw.clamp((drop.k - 0.4) * 2, 0, 1) * (1 - drop.hush * 0.45)

        Item {
          anchors.horizontalCenter: parent.horizontalCenter
          width: 32
          height: 32

          Image {
            id: face
            anchors.fill: parent
            source: drop.app ? Icons.themeIconFor(drop.app.icon) || Icons.themeIconFor(drop.key) || Icons.themeIconFor(drop.name) : ""
            sourceSize.width: 64
            sourceSize.height: 64
            asynchronous: true
          }
          Text {
            anchors.centerIn: parent
            visible: face.status !== Image.Ready
            renderType: Theme.textRender
            font.family: Theme.iconFamily
            font.pixelSize: 28
            text: Icons.volHigh
            color: root.ink
          }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Math.min(implicitWidth, 70)
          renderType: Theme.textRender
          font.family: Theme.textFamily
          font.pixelSize: Theme.smallSize + 1
          font.weight: Font.Medium
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: drop.name
          color: root.ink
        }
      }

      // It plays somewhere else than the rest.
      Rectangle {
        x: parent.width - width + 1
        y: parent.height - height + 1
        width: 26
        height: 26
        radius: Theme.corner(13)
        color: root.ink
        scale: drop.elsewhere && !drop.free && drop.k > 0.7 ? 1 : 0
        visible: scale > 0.01
        Behavior on scale {
          NumberAnimation {
            duration: 380
            easing.type: Easing.OutBack
          }
        }
        Text {
          anchors.centerIn: parent
          renderType: Theme.textRender
          font.family: Theme.iconFamily
          font.pixelSize: 16
          text: drop.elsewhere ? drop.elsewhere.glyph : ""
          color: root.body
        }
      }
    }
  }
}
