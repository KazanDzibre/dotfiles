// DropActions.qml — drag a file onto the island and it drips: a drop for each
// thing it can do with that file. Hold the file over one and it swells towards
// it; let go and it swallows the file, fills up as it works, and opens into a
// card with the result (the "fileDone" layer in DynamicIsland.qml).
//
// Lies over the whole island window. FileActions.qml knows the actions and does
// the work. Everything moves on springs stepped once a frame, and only while
// there is something to move. Plain circles and thin shapes for the necks, no
// blur: a blurred version of this once made the island stutter.
import QtQuick
import QtQuick.Shapes
import qs

Item {
  id: root

  // The pill they drip from: its middle, its width and its lower edge.
  property real pillX: width / 2
  property real pillWidth: 150
  property real pillBottom: 36
  // Where a card's top edge will be. The working drop waits there, clear of the
  // pill, so the card opens out over it.
  property real cardTop: 39
  readonly property real waitTop: Math.max(cardTop + 6, pillBottom + 12)
  property color body: "#050403"
  property color ink: "#f4efe2"
  property color hot: "white"
  property color warm: "#f0808f"
  property color rim: Qt.rgba(1, 1, 1, 0.2)
  // The island has room for the working drop; else it is a bubble beside it.
  property bool roomy: true

  // ------------------------------------------------------------------ state
  property var paths: []
  property var keys: []
  property bool open: false
  property int hover: -1
  // The drop that took the file, until it is done with it.
  property int pick: -1
  property bool working: false
  property real workFor: 0
  property real px: 0
  property real py: 0

  // What the island should say instead of the time.
  readonly property string say: {
    if (open)
      return hover >= 0 ? FileActions.actions[keys[hover]].say : "";
    return workShown ? FileActions.busyText : "";
  }
  // A long job lets go of the island after a while and goes on as a bubble.
  readonly property bool workShown: working && FileActions.running && FileActions.busyText !== "" && workFor < 6

  readonly property real r: 37
  readonly property real step: 90
  // What takes the drag while the drops are out.
  readonly property real zoneWidth: (keys.length - 1) * step + 2 * r + 90
  readonly property real zoneHeight: cardTop + 84 + r + 60

  function spotX(i) {
    return width / 2 + (i - (keys.length - 1) / 2) * step;
  }
  function spotY(i) {
    return cardTop + 84 - Math.abs(i - (keys.length - 1) / 2) * 8;
  }

  // ------------------------------------------------------------------- drag
  // False if there is nothing here the island can use.
  function enter(urls, x, y) {
    const found = FileActions.localPaths(urls);
    if (found.length === 0)
      return false;
    // The one still working steps aside for the new file.
    root.working = false;
    root.pick = -1;
    root.paths = found;
    root.keys = FileActions.actionsFor(found);
    root.hover = -1;
    for (let i = 0; i < drops.count; i++)
      drops.itemAt(i).reset();
    root.px = x;
    root.py = y;
    root.since = 0;
    root.tetherFrom = 1;
    root.open = true;
    return true;
  }

  function moveTo(x, y) {
    root.px = x;
    root.py = y;
    let over = -1;
    // Not before they are out, or the first one would grab it on its way.
    if (root.since > 0.18) {
      for (let i = 0; i < root.keys.length; i++) {
        if (Math.hypot(x - root.spotX(i), y - root.spotY(i)) < root.r + 9)
          over = i;
      }
    }
    root.hover = over;
  }

  function leave() {
    if (!root.open)
      return;
    root.open = false;
    root.hover = -1;
    root.since = 0;
    root.tetherFrom = 0.7;
  }

  // True if a drop, or the island itself (the shelf), took the files.
  function drop(x, y) {
    root.moveTo(x, y);
    const at = root.hover;
    const key = at >= 0 ? root.keys[at] : y < root.pillBottom + 8 ? "shelf" : "";
    const files = root.paths;
    root.leave();
    if (key === "")
      return false;
    if (at >= 0) {
      root.pick = at;
      morsel.eat(x, y);
    }
    if (FileActions.actions[key].busy) {
      // Behind another job it only waits its turn, as part of the bubble.
      root.working = !FileActions.running;
      root.workFor = 0;
      if (root.working)
        root.tetherFrom = 1;
    } else {
      root.working = false;
    }
    FileActions.start(key, files);
    return true;
  }

  Connections {
    target: FileActions
    function onJobChanged() {
      if (!FileActions.job)
        root.working = false;
    }
    // Stay a moment, so the card can open over it.
    function onFinished() {
      if (root.pick >= 0 && drops.count > root.pick && drops.itemAt(root.pick).k > 0.5)
        handOver.restart();
    }
  }
  Timer {
    id: handOver
    interval: 240
  }

  // ----------------------------------------------------------------- motion
  property real clock: 0
  property real since: 9          // since the drops came out or went in
  property real tetherFrom: 0
  readonly property real tether: tetherFrom * Math.max(0, 1 - Math.pow(since / 0.85, 2))
  property bool still: true

  FrameAnimation {
    running: root.open || root.workShown || morsel.busy || handOver.running || !root.still
    onTriggered: root.advance(Math.min(0.033, frameTime))
  }
  onOpenChanged: still = false
  onWorkingChanged: still = false

  function advance(dt) {
    root.clock += dt;
    root.since += dt;
    if (root.working)
      root.workFor += dt;
    let calm = true;
    const n = root.keys.length;
    for (let i = 0; i < drops.count; i++) {
      const d = drops.itemAt(i);
      const late = root.since > Math.abs(i - (n - 1) / 2) * 0.055;
      const mine = i === root.pick && !root.open;
      const held = mine && (morsel.busy || (root.workShown && root.roomy) || handOver.running);
      const out = (root.open && late && i < n) || held;
      d.kv += ((out ? 1 : 0) - d.k) * (out ? 230 : 300) * dt - d.kv * (out ? 17 : 32) * dt;
      d.k += d.kv * dt;
      const on = root.hover === i ? 1 : 0;
      d.hv += (on - d.h) * 320 * dt - d.hv * 22 * dt;
      d.h += d.hv * dt;
      // To the middle, once it has something to chew on.
      const mid = mine && !morsel.busy && (root.workShown || handOver.running || d.c > 0) ? 1 : 0;
      d.cv += (mid - d.c) * 150 * dt - d.cv * 20 * dt;
      d.c += d.cv * dt;
      if (!out && Math.abs(d.k) < 0.004 && Math.abs(d.kv) < 0.05)
        d.reset();
      else
        calm = false;
    }
    root.still = calm;
    necks.path = root.neckPath();
  }

  // ------------------------------------------------------------------ necks
  function mix(a, b, t) {
    return a + (b - a) * t;
  }

  // From the pill's straight edge down to each drop: wide at both ends, drawn
  // in at the waist, gone once they have parted. The one the file is over hooks
  // back on.
  function neckPath() {
    let out = "";
    for (let i = 0; i < drops.count; i++) {
      const d = drops.itemAt(i);
      if (d.k < 0.03)
        continue;
      const rad = d.radiusNow;
      const top = d.cy - rad;
      const gap = top - root.pillBottom;
      const waist = Math.max(root.tether, Math.max(0, Math.min(1, d.h)) * 0.55) * 14 * (1 - Math.max(0, Math.min(0.8, gap / 80)));
      if (gap < -4 || waist < 0.8)
        continue;
      const half = Math.min(22, rad * 0.65);
      const x0 = d.fromX, x1 = d.cx, xm = (x0 + x1) / 2;
      const y0 = root.pillBottom - 2, y1 = top + rad * 0.32, ym = (y0 + y1) / 2;
      const f = v => v.toFixed(1);
      const q = (x, side, y) => `${f(mix(x, xm, 0.6) + side * waist)} ${f(mix(y, ym, 0.55))}`;
      // The second half of each side mirrors its control through the waist, so
      // the curve runs smoothly through it.
      const m = side => `${f(xm + side * waist)} ${f(ym)}`;
      const back = (x, side, y) => `${f(2 * (xm + side * waist) - mix(x, xm, 0.6) - side * waist)} ${f(2 * ym - mix(y, ym, 0.55))}`;
      out += `M ${f(x0 - half)} ${f(y0)} L ${f(x0 + half)} ${f(y0)}`;
      out += ` Q ${q(x0, 1, y0)} ${m(1)} Q ${back(x0, 1, y0)} ${f(x1 + half)} ${f(y1)}`;
      out += ` L ${f(x1 - half)} ${f(y1)} Q ${q(x1, -1, y1)} ${m(-1)} Q ${back(x1, -1, y1)} ${f(x0 - half)} ${f(y0)} Z `;
    }
    return out;
  }

  // ------------------------------------------------------------------ drops
  Repeater {
    id: drops
    model: 5

    delegate: Item {
      id: drop

      required property int index
      readonly property string key: root.keys[index] ?? ""
      readonly property var act: FileActions.actions[key] ?? null

      // How far out, how much the file is over it, how far to the middle; each
      // with its speed.
      property real k: 0
      property real kv: 0
      property real h: 0
      property real hv: 0
      property real c: 0
      property real cv: 0
      function reset() {
        k = kv = h = hv = c = cv = 0;
      }

      readonly property bool eating: index === root.pick && !root.open
      readonly property real homeX: Math.max(root.pillX - root.pillWidth / 2 + 32, Math.min(root.pillX + root.pillWidth / 2 - 32, root.spotX(index)))
      readonly property real fromX: root.mix(homeX, root.pillX, c)
      readonly property real toX: root.mix(root.spotX(index), root.width / 2, c)
      readonly property real toY: root.mix(root.spotY(index), root.waitTop + root.r, c)
      readonly property real pull: root.open ? Math.max(0, h) * 0.2 : 0
      readonly property real cx: root.mix(fromX, toX, k) + (root.px - toX) * pull
      readonly property real cy: root.mix(root.pillBottom - 14, toY, k) + (root.py - toY) * pull
      readonly property real radiusNow: root.r * (0.25 + 0.75 * Math.max(0, k)) * (1 + 0.18 * h)

      x: cx - root.r
      y: cy - root.r
      width: root.r * 2
      height: width
      scale: radiusNow / root.r
      visible: k > 0.02 && act !== null

      Rectangle {
        id: blob
        anchors.fill: parent
        radius: Theme.corner(width / 2)
        color: root.body
        border.width: 1
        border.color: root.rim
      }

      // The liquid it fills with, inside the round of the drop: each side of the
      // surface ends on the circle, so nothing needs clipping.
      Shape {
        anchors.fill: parent
        visible: drop.eating && root.workShown && !Skin.neon
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeWidth: -1
          fillColor: Qt.rgba(root.hot.r, root.hot.g, root.hot.b, 0.62)
          PathSvg {
            path: {
              if (!drop.eating || !root.workShown)
                return "";
              const R = root.r - 2, C = root.r;
              const level = R - 2 * R * Math.max(0.04, Math.min(0.97, root.fill));
              const half = Math.sqrt(Math.max(0, R * R - level * level));
              const wave = Math.min(5, half * 0.16) * Math.sin(root.clock * 4.2);
              const big = level < 0 ? 1 : 0;
              return `M ${C - half} ${C + level} C ${C - half * 0.35} ${C + level - wave * 2} ${C + half * 0.35} ${C + level + wave * 2} ${C + half} ${C + level} A ${R} ${R} 0 ${big} 1 ${C - half} ${C + level} Z`;
            }
          }
        }
      }
      // Neon's drops are square.
      Rectangle {
        visible: drop.eating && root.workShown && Skin.neon
        x: 2
        width: parent.width - 4
        height: (parent.height - 4) * root.fill
        y: parent.height - 2 - height
        color: Qt.rgba(root.hot.r, root.hot.g, root.hot.b, 0.62)
      }

      Column {
        anchors.centerIn: parent
        spacing: 1
        opacity: Math.max(0, Math.min(1, (drop.k - 0.45) * 2.2))
        readonly property color tone: drop.h > 0.4 ? (drop.key === "trash" ? root.warm : root.hot) : root.ink

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          renderType: Theme.textRender
          font.family: Theme.iconFamily
          font.pixelSize: 23
          text: drop.act ? drop.act.glyph : ""
          color: parent.tone
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          renderType: Theme.textRender
          font.family: Theme.textFamily
          font.pixelSize: Theme.smallSize + 1
          font.weight: Font.Medium
          text: drop.act ? drop.act.label : ""
          color: parent.tone
        }
      }
    }
  }

  // The progress comes in jumps; the liquid rises smoothly between them.
  property real fill: 0
  readonly property real fillTo: workShown ? FileActions.progress : 0
  onFillToChanged: {
    if (fillTo === 0) {
      fillAnim.stop();
      fill = 0;
    } else {
      fillAnim.to = fillTo;
      fillAnim.restart();
    }
  }
  NumberAnimation {
    id: fillAnim
    target: root
    property: "fill"
    duration: 320
    easing.type: Easing.OutQuad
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

  // The file going in. The real drag picture is gone the moment you let go.
  Rectangle {
    id: morsel

    property bool busy: false
    property real t: 0
    property real fromX: 0
    property real fromY: 0

    function eat(x, y) {
      fromX = x;
      fromY = y;
      busy = true;
      swallow.restart();
    }

    readonly property real go: t * t
    width: 48
    height: 48
    radius: Theme.corner(9)
    x: root.mix(fromX, root.pick >= 0 ? root.spotX(root.pick) : fromX, go) - width / 2
    y: root.mix(fromY, root.pick >= 0 ? root.spotY(root.pick) : fromY, go) - height / 2
    scale: 1 - go
    visible: busy
    color: "transparent"
    clip: true

    NumberAnimation {
      id: swallow
      target: morsel
      property: "t"
      from: 0
      to: 1
      duration: 230
      onFinished: morsel.busy = false
    }

    Text {
      anchors.centerIn: parent
      visible: picture.status !== Image.Ready
      renderType: Theme.textRender
      font.family: Theme.iconFamily
      font.pixelSize: 28
      text: Icons.file
      color: root.hot
    }
    // Loaded as the file arrives over the island, so it is there in time.
    Image {
      id: picture
      anchors.fill: parent
      source: root.paths.length > 0 && FileActions.isPicture(root.paths[0]) ? "file://" + root.paths[0].split("/").map(encodeURIComponent).join("/") : ""
      sourceSize.width: 96
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
    }
  }
}
