// WallpaperPicker.qml — the wallpaper wheel.
//
// A fullscreen overlay on one screen. Every wallpaper is a thin slice of a big
// ring, ordered round the colour wheel by the accent it would give the shell,
// so finding one is pointing at its colour. The picked slice opens wide and
// its neighbours a little; the picture itself fills the disc in the middle and
// glows, blurred, behind everything.
//
// - point anywhere on the ring to pick; scroll or ←/→ for the one next to it
// - click, or press Enter, to apply: the slices spin off outward and the disc
//   becomes the new wallpaper (WallpaperReveal.qml takes over from it)
// - N moves the picked one in or out of the Neon skin's set
// - Tab, or the button in the top-right corner, switches to the deck
//   (WallpaperDeck.qml), the picker from before the wheel
// - Esc or a click outside the ring closes
//
// Movement is one number: `focus`, the place on the ring that is open right
// now, gliding toward the picked slice. All slices are laid out from it each
// frame, and only while it is moving. The ring is turned so that the open
// slice is always the one under the pointer.
//
// The drawing is in shaders/ (wheelslice, wheeldisc, softbackdrop).
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

PanelWindow {
  id: root

  // --------------------------------------------------------------- geometry
  // Laid out for 1440x900 and scaled to the screen.
  readonly property real u: Math.min(width / 1440, height / 900)
  readonly property real ringOuter: 412 * u
  readonly property real ringInner: 268 * u
  readonly property real discRadius: 253 * u
  // How much wider the open slice and its neighbours are, in degrees, and how
  // far they stand out, by distance from the open one.
  readonly property var widen: [17, 7, 4.5, 2.5, 1, 0]
  readonly property var raise: [26, 12, 6, 0, 0, 0]

  // ------------------------------------------------------------------ state
  property bool opened: false
  property bool launching: false   // applied: flying apart, waiting for the reveal
  property string selectedPath: ""

  // Nothing decodes until the first open, so a picker nobody uses costs nothing.
  property bool primed: false

  // The wallpapers for the current skin, round the wheel by hue.
  readonly property var ring: {
    const all = Wallpaper.deck.map(path => {
      const accent = Wallpaper.accentFor(path);
      return {
        path: path,
        accent: accent,
        hue: accent.hsvHue,
        light: accent.hslLightness
      };
    });
    all.sort((a, b) => a.hue - b.hue || a.light - b.light || (a.path < b.path ? -1 : 1));
    return all;
  }
  readonly property int count: ring.length
  readonly property int selected: ring.findIndex(e => e.path === selectedPath)
  // Where the picked one was, for when it leaves the ring (N in Neon).
  property int lastPlace: 0

  onSelectedChanged: if (selected >= 0)
    lastPlace = selected
  onRingChanged: {
    if (count > 0 && ring.findIndex(e => e.path === selectedPath) < 0)
      root.selectedPath = ring[Math.min(lastPlace, count - 1)].path;
    root.focusAt = Math.max(0, root.selected);
    root.layOut();
  }

  readonly property var selPalette: Wallpaper.paletteFor(selectedPath)
  readonly property var selPair: Theme.neonPair(selPalette)

  // Tints the disc's ring and glow as you browse.
  property color selAccent: Skin.neon ? selPair[0] : Wallpaper.accentFor(selectedPath)
  property color selHalo: Skin.neon ? selPair[1] : Wallpaper.accentFor(selectedPath)
  Behavior on selAccent {
    ColorAnimation {
      duration: 350
    }
  }
  Behavior on selHalo {
    ColorAnimation {
      duration: 350
    }
  }

  // The file's name, without extension, resolution or download number. A
  // Wallhaven code says nothing, so those are just numbered.
  readonly property string selName: {
    const base = Wallpaper.baseName(selectedPath).replace(/\.[^.]+$/, "");
    if (/^wallhaven/i.test(base) || base.length === 0)
      return "Wallpaper " + (Wallpaper.files.indexOf(selectedPath) + 1);
    const name = base.replace(/[-_. ]*\d{3,5}x\d{3,5}([-_]\d+)?/i, "").replace(/[-_.]+/g, " ").trim();
    return name.charAt(0).toUpperCase() + name.slice(1);
  }

  function toggle() {
    opened ? close() : open();
  }

  function open() {
    root.openAt("", false);
  }

  // Opens on `path` (the wallpaper on the desktop if empty). `settled` skips
  // the fan-in, for when the deck's pictures have just flown into place
  // (PickerMorph.qml).
  function openAt(path, settled) {
    if (root.launching)
      return;
    root.primed = true;
    Wallpaper.rescan();
    const want = path || Wallpaper.currentSource;
    if (root.ring.some(e => e.path === want))
      root.selectedPath = want;
    else if (root.selected < 0 && root.count > 0)
      root.selectedPath = root.ring[0].path;
    root.focusAt = Math.max(0, root.selected);
    root.layOut();
    pointer.armed = false;
    pointer.scrolled = 0;
    leave.stop();
    fade.stop();
    root.burst = 0;
    root.presence = 1;
    root.discPresence = 1;
    root.opened = true;
    enter.restart();
    if (settled) {
      enter.stop();
      root.entry = 1;
    }
  }

  // ------------------------------------------------------------------ morph
  // Switching to the deck: the pictures fly from here to there, drawn by
  // PickerMorph.qml while this hides its own drawing.
  property bool morphing: false

  function morphTo(from, to, arrive) {
    root.morphing = true;
    morph.start(from, to, arrive, () => root.vanish());
  }

  // Gone at once, with no fade: the morph has already faded over it.
  function vanish() {
    enter.stop();
    leave.stop();
    root.opened = false;
    root.presence = 0;
    root.discPresence = 0;
    root.entry = 0;
    root.morphing = false;
  }

  // Where every picture sits with `path` picked and settled, in screen
  // coordinates, for PickerMorph.qml. The same sums as layOut(), from the
  // screen rather than the window, so it works while this is closed.
  function tilesFor(path) {
    const W = root.screen ? root.screen.width : root.width;
    const H = root.screen ? root.screen.height : root.height;
    const u = Math.min(W / 1440, H / 900);
    const n = root.count, f = Math.max(0, root.ring.findIndex(e => e.path === path));
    const extra = [], up = [];
    let sum = 0;
    for (let k = 0; k < n; k++) {
      let d = Math.abs(k - f);
      d = Math.min(d, n - d);
      extra.push(root.along(root.widen, d));
      up.push(root.along(root.raise, d) * u);
      sum += extra[k];
    }
    const share = Math.max(0, 360 - sum) / n;
    const mids = [], halves = [];
    let at = 0;
    for (let k = 0; k < n; k++) {
      const w = extra[k] + share;
      mids.push(at + w / 2);
      halves.push(w / 2);
      at += w;
    }
    const turn = (f + 0.5) / n * 360 - mids[f];
    const inner = 268 * u, disc = 253 * u;
    const tiles = [];
    for (let k = 0; k < n; k++) {
      const outer = 412 * u + up[k], r = (inner + outer) / 2;
      const mid = mids[k] + turn, a = mid * Math.PI / 180;
      const w = Math.max(2, 2 * r * Math.sin(halves[k] * Math.PI / 180) - 2 * u), h = outer - inner;
      let d = Math.abs(k - f);
      d = Math.min(d, n - d);
      tiles.push({
        path: root.ring[k].path,
        accent: root.ring[k].accent,
        x: W / 2 + r * Math.sin(a),
        y: H / 2 - r * Math.cos(a),
        w: w,
        h: h,
        rot: mid,
        skew: 0,
        scale: 1,
        op: 1,
        z: k === f ? 3 : 2,
        round: Math.min(1, 4 * u / (Math.min(w, h) / 2)),
        dist: d
      });
    }
    return {
      kind: "wheel",
      tiles: tiles,
      disc: {
        path: path,
        x: W / 2,
        y: H / 2,
        w: disc * 2,
        h: disc * 2,
        rot: 0,
        skew: 0,
        scale: 1,
        op: 1,
        z: 40,
        round: 1
      }
    };
  }

  function close() {
    if (!root.opened || root.launching)
      return;
    root.opened = false;
    enter.stop();
    leave.restart();
  }

  function step(delta) {
    if (count === 0 || launching)
      return;
    const from = Math.max(0, selected);
    root.selectedPath = root.ring[((from + delta) % count + count) % count].path;
  }

  function applySelected() {
    if (selectedPath.length === 0 || Wallpaper.applying || launching)
      return;
    if (selectedPath === Wallpaper.currentSource) {
      root.close();
      return;
    }
    Wallpaper.launchScreen = root.screen ? root.screen.name : "";
    Wallpaper.launchRadius = root.discRadius;
    Wallpaper.apply(selectedPath);
    if (!Wallpaper.applying) {
      // It refused (a video whose first frame isn't ready yet).
      Wallpaper.launchRadius = 0;
      return;
    }
    enter.stop();
    root.entry = 1;
    root.launching = true;
    root.opened = false;
    fly.restart();
    giveUp.restart();
  }

  // The reveal has started from exactly where the disc is; let go of it.
  Connections {
    target: Wallpaper
    function onRevealBegan() {
      if (root.launching)
        fade.restart();
    }
  }
  Timer {
    id: giveUp
    interval: 3500
    onTriggered: if (root.launching)
      fade.restart()
  }

  // ------------------------------------------------------------- animations
  property real entry: 0         // 0 → 1 as the ring fans in
  property real burst: 0         // 0 → 1 as it flies apart
  property real presence: 0      // everything but the disc
  property real discPresence: 0

  NumberAnimation {
    id: enter
    target: root
    property: "entry"
    from: 0
    to: 1
    duration: 900
  }
  ParallelAnimation {
    id: leave
    NumberAnimation {
      target: root
      properties: "presence,discPresence"
      to: 0
      duration: 220
      easing.type: Easing.OutCubic
    }
    NumberAnimation {
      target: root
      property: "entry"
      to: 0.55
      duration: 220
      easing.type: Easing.InCubic
    }
  }
  ParallelAnimation {
    id: fly
    NumberAnimation {
      target: root
      property: "burst"
      from: 0
      to: 1
      duration: 620
    }
    NumberAnimation {
      target: root
      property: "presence"
      to: 0
      duration: 520
      easing.type: Easing.InOutQuad
    }
  }
  SequentialAnimation {
    id: fade
    NumberAnimation {
      target: root
      property: "discPresence"
      to: 0
      duration: 160
    }
    ScriptAction {
      script: {
        giveUp.stop();
        root.presence = 0;
        root.launching = false;
      }
    }
  }

  // ----------------------------------------------------------------- layout
  property real focusAt: 0
  // Per slice: middle and half width in degrees, and how far it stands out.
  property var mids: []
  property var halves: []
  property var raised: []

  function along(table, d) {
    if (d >= table.length - 1)
      return 0;
    const i = Math.floor(d);
    return table[i] + (table[i + 1] - table[i]) * (d - i);
  }

  function layOut() {
    const n = root.count;
    if (n === 0) {
      root.mids = [];
      return;
    }
    const f = root.focusAt, extra = [], up = [];
    let sum = 0;
    for (let k = 0; k < n; k++) {
      let d = Math.abs(k - f);
      d = Math.min(d, n - d);
      extra.push(root.along(root.widen, d));
      up.push(root.along(root.raise, d) * root.u);
      sum += extra[k];
    }
    const share = Math.max(0, 360 - sum) / n;
    const mids = [], halves = [];
    let at = 0;
    for (let k = 0; k < n; k++) {
      const w = extra[k] + share;
      mids.push(at + w / 2);
      halves.push(w / 2);
      at += w;
    }
    // Turn the ring so the open place sits where an evenly divided ring would
    // have it: that keeps it under the pointer.
    const i = Math.floor(f), t = f - i;
    const next = i + 1 < n ? mids[i + 1] : mids[0] + 360;
    const turn = (f + 0.5) / n * 360 - (mids[Math.min(i, n - 1)] + (next - mids[Math.min(i, n - 1)]) * t);
    root.halves = halves;
    root.raised = up;
    root.mids = mids.map(m => m + turn);
  }

  onUChanged: layOut()

  FrameAnimation {
    running: root.visible && root.selected >= 0 && root.focusAt !== root.selected
    onTriggered: {
      const n = root.count;
      let gap = root.selected - root.focusAt;
      // The short way round.
      if (gap > n / 2)
        gap -= n;
      else if (gap < -n / 2)
        gap += n;
      if (Math.abs(gap) < 0.004) {
        root.focusAt = root.selected;
      } else {
        const f = root.focusAt + gap * (1 - Math.exp(-Math.min(0.05, frameTime) * 13));
        root.focusAt = ((f % n) + n) % n;
      }
      root.layOut();
    }
  }

  // ----------------------------------------------------------------- window
  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  focusable: true
  // While it flies apart, clicks already belong to the desktop.
  mask: Region {
    width: root.opened ? root.width : 0
    height: root.opened ? root.height : 0
  }

  WlrLayershell.namespace: "quickshell:wallpaper-picker"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

  visible: opened || launching || presence > 0.001 || discPresence > 0.001

  // --------------------------------------------------------------- pictures
  // Two images taking turns, so a new picture only shows once it has loaded.
  component Pair: Item {
    id: pair
    property string path: ""
    property size decode: Qt.size(720, 0)
    property int fadeTime: 260
    property bool secondOnTop: false
    property real blend: secondOnTop ? 1 : 0
    property alias first: imageA
    property alias second: imageB
    visible: false

    Behavior on blend {
      NumberAnimation {
        duration: pair.fadeTime
        easing.type: Easing.OutCubic
      }
    }

    function aspect(img) {
      return img.implicitHeight > 0 ? img.implicitWidth / img.implicitHeight : 1.6;
    }
    // Shows the picked picture if either image has it, else loads it into the
    // one underneath. Only the picked one may ever come out on top: both can
    // reload on their own (when the window comes back, say), in any order.
    function load() {
      if (pair.path.length === 0)
        return;
      const url = "file://" + pair.path;
      const under = pair.secondOnTop ? imageA : imageB;
      if (imageA.shown !== url && imageB.shown !== url) {
        under.shown = url;
        under.source = url;
      }
      pair.ready(imageA);
      pair.ready(imageB);
    }
    function ready(img) {
      if (img.status === Image.Ready && img.shown === "file://" + pair.path)
        pair.secondOnTop = img === imageB;
    }
    onPathChanged: load()

    Image {
      id: imageA
      property string shown: ""
      visible: false
      asynchronous: true
      sourceSize: pair.decode
      onStatusChanged: pair.ready(imageA)
    }
    Image {
      id: imageB
      property string shown: ""
      visible: false
      asynchronous: true
      sourceSize: pair.decode
      onStatusChanged: pair.ready(imageB)
    }
  }

  readonly property string selThumb: primed && selectedPath ? Wallpaper.thumbFor(selectedPath) : ""

  Pair {
    id: discPictures
    decode: Qt.size(720, 0)
    path: root.selThumb
  }
  // Once you stop on one, the disc sharpens from the thumbnail to the original.
  Pair {
    id: sharpPictures
    decode: Qt.size(0, Math.round(root.discRadius * 2))
    fadeTime: 0
  }
  Timer {
    id: settle
    interval: 280
    running: root.opened && root.focusAt === root.selected && root.selectedPath !== ""
    onTriggered: sharpPictures.path = Wallpaper.isVideo(root.selectedPath) ? Wallpaper.stillFor(root.selectedPath) : root.selectedPath
  }
  readonly property string sharpWanted: selectedPath === "" ? "" : "file://" + (Wallpaper.isVideo(selectedPath) ? Wallpaper.stillFor(selectedPath) : selectedPath)
  readonly property Image sharpTop: sharpPictures.secondOnTop ? sharpPictures.second : sharpPictures.first
  readonly property bool sharp: sharpWanted !== "" && sharpTop.shown === sharpWanted && sharpTop.status === Image.Ready

  Pair {
    id: glowPictures
    decode: Qt.size(48, 30)
    fadeTime: 500
    path: root.selThumb
  }

  // ------------------------------------------------------------------ stage
  Item {
    id: stage
    anchors.fill: parent
    focus: true
    visible: !root.morphing

    Keys.onPressed: event => {
      if (root.morphing) {
        event.accepted = true;
        return;
      }
      switch (event.key) {
      case Qt.Key_Left:
      case Qt.Key_H:
        root.step(-1);
        break;
      case Qt.Key_Right:
      case Qt.Key_L:
        root.step(1);
        break;
      case Qt.Key_Return:
      case Qt.Key_Enter:
      case Qt.Key_Space:
        root.applySelected();
        break;
      case Qt.Key_Escape:
        root.close();
        break;
      case Qt.Key_N:
        Wallpaper.toggleNeon(root.selectedPath);
        break;
      case Qt.Key_Tab:
        Wallpaper.cyclePickerStyle();
        break;
      default:
        return;
      }
      event.accepted = true;
    }

    ShaderEffect {
      anchors.fill: parent
      opacity: root.presence * Math.min(1, root.entry * 3)
      property var first: glowPictures.first
      property var second: glowPictures.second
      property vector2d texels: Qt.vector2d(48, 30)
      property real blend: glowPictures.blend
      property real light: Skin.neon ? 0.3 : 0.42
      fragmentShader: Qt.resolvedUrl("shaders/softbackdrop.frag.qsb")
    }

    // Neon: scanlines and a faint grid. Painted once per size, so it costs
    // nothing while the wheel moves.
    Canvas {
      anchors.fill: parent
      visible: Skin.neon && root.visible
      enabled: false
      opacity: root.presence
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      onVisibleChanged: if (visible)
        requestPaint()
      onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        ctx.fillStyle = "rgba(0, 0, 0, 0.28)";
        for (let y = 0; y < height; y += 3)
          ctx.fillRect(0, y, width, 1);
        ctx.fillStyle = "rgba(255, 255, 255, 0.03)";
        for (let x = 0; x < width; x += 48)
          ctx.fillRect(x, 0, 1, height);
        for (let y = 0; y < height; y += 48)
          ctx.fillRect(0, y, width, 1);
      }
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: root.opened && reach(mouseX, mouseY) < root.ringOuter + 34 * root.u ? Qt.PointingHandCursor : Qt.ArrowCursor

      // The pointer may already be on the ring when the wheel opens; it only
      // counts once it has really moved.
      property bool armed: false
      property bool placed: false
      property real startX: 0
      property real startY: 0
      property real scrolled: 0

      function reach(x, y) {
        return Math.hypot(x - width / 2, y - height / 2);
      }
      onEntered: placed = false
      onPositionChanged: mouse => {
        if (!root.opened || root.count === 0)
          return;
        if (!armed) {
          if (!placed) {
            placed = true;
            startX = mouse.x;
            startY = mouse.y;
          }
          if (Math.hypot(mouse.x - startX, mouse.y - startY) < 6)
            return;
          armed = true;
        }
        const r = reach(mouse.x, mouse.y);
        if (r < root.discRadius + 6 * root.u || r > root.ringOuter + 60 * root.u)
          return;
        const turn = (Math.atan2(mouse.x - width / 2, height / 2 - mouse.y) / (2 * Math.PI) + 1) % 1;
        root.selectedPath = root.ring[Math.min(root.count - 1, Math.floor(turn * root.count))].path;
      }
      onClicked: mouse => reach(mouse.x, mouse.y) < root.ringOuter + 34 * root.u ? root.applySelected() : root.close()
      onWheel: wheel => {
        // A mouse notch is 120; a touchpad sends many small steps.
        scrolled += wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
        while (Math.abs(scrolled) >= 120) {
          root.step(scrolled > 0 ? -1 : 1);
          scrolled -= Math.sign(scrolled) * 120;
        }
      }
    }

    // ---------------------------------------------------------------- ring
    Item {
      id: wheel
      anchors.centerIn: parent

      Repeater {
        model: root.ring

        delegate: Item {
          id: slice

          required property var modelData
          required property int index

          // How far round it is from the picked one, 0 to 1: the ring fans in
          // and flies apart starting there.
          readonly property real far: {
            const d = Math.abs(index - Math.max(0, root.selected));
            return Math.min(d, root.count - d) / Math.max(1, root.count / 2);
          }
          readonly property real come: {
            const t = Math.max(0, Math.min(1, root.entry * 1.8 - far * 0.8));
            return 1 - Math.pow(1 - t, 4);
          }
          readonly property real go: {
            const t = Math.max(0, Math.min(1, root.burst * 1.45 - far * 0.45));
            return t * t * t;
          }

          readonly property real mid: root.mids[index] ?? 0
          readonly property real half: root.halves[index] ?? 1
          readonly property real outer: root.ringOuter + (root.raised[index] ?? 0)
          readonly property bool wide: half > 85
          readonly property real sweep: half * Math.PI / 180
          readonly property bool isCurrent: modelData.path === Wallpaper.currentSource

          rotation: mid - (1 - come) * 70 + go * 55
          opacity: root.presence * Math.min(1, come * 1.6)
          visible: opacity > 0.002
          z: index === root.selected ? 1 : 0

          Image {
            id: thumb
            visible: false
            asynchronous: true
            mipmap: true
            source: root.primed ? "file://" + Wallpaper.thumbFor(slice.modelData.path) : ""
            sourceSize.height: 240
          }

          ShaderEffect {
            // The box around this piece of ring, with a pixel to spare.
            width: 2 * slice.outer * (slice.wide ? 1 : Math.sin(slice.sweep)) + 2
            height: slice.wide ? slice.outer * 2 : slice.outer - root.ringInner * Math.cos(slice.sweep)
            x: -width / 2
            y: -slice.outer + (1 - slice.come) * 120 * root.u - slice.go * 620 * root.u

            property var source: thumb
            property vector2d size: Qt.vector2d(width, height)
            readonly property real aspect: thumb.implicitHeight > 0 ? thumb.implicitWidth / thumb.implicitHeight : 1.6
            readonly property real pictureW: Math.max(height * aspect, width)
            property vector2d picture: Qt.vector2d(pictureW, pictureW / aspect)
            property real outer: slice.outer
            property real inner: root.ringInner
            property real halfAngle: slice.sweep
            property real gap: root.count > 1 ? 2 * root.u : 0
            property real strip: 9 * root.u
            property real light: 0.74 + 0.34 * Math.min(1, (root.raised[slice.index] ?? 0) / (26 * root.u))
            property real loaded: thumb.status === Image.Ready ? 1 : 0
            property color accent: slice.modelData.accent
            Behavior on loaded {
              NumberAnimation {
                duration: 300
              }
            }
            fragmentShader: Qt.resolvedUrl("shaders/wheelslice.frag.qsb")
          }

          // The one on the desktop now.
          Rectangle {
            visible: slice.isCurrent
            width: 7 * root.u
            height: width
            radius: Skin.neon ? 0 : width / 2
            rotation: Skin.neon ? 45 : 0
            x: -width / 2
            y: -slice.outer - 12 * root.u
            color: "white"
            opacity: 1 - root.burst
          }
        }
      }
    }

    // ---------------------------------------------------------------- disc
    ShaderEffect {
      id: disc
      anchors.centerIn: parent
      width: (root.discRadius + 110 * root.u) * 2
      height: width
      visible: root.count > 0
      opacity: root.discPresence * Math.min(1, root.entry * 4)
      scale: 0.8 + 0.2 * (1 - Math.pow(1 - Math.min(1, root.entry * 1.5), 4))

      property var first: root.sharp ? root.sharpTop : discPictures.first
      property var second: root.sharp ? root.sharpTop : discPictures.second
      property real side: width
      property real radius: root.discRadius
      property real blend: discPictures.blend
      property real aspect0: discPictures.aspect(root.sharp ? root.sharpTop : discPictures.first)
      property real aspect1: discPictures.aspect(root.sharp ? root.sharpTop : discPictures.second)
      property real glow: 1 - Math.min(1, root.burst * 1.5)
      property color ring: root.selAccent
      property color halo: root.selHalo
      fragmentShader: Qt.resolvedUrl("shaders/wheeldisc.frag.qsb")
    }

    // ------------------------------------------------------------- readout
    Column {
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      anchors.margins: 44 * root.u
      spacing: 14
      visible: root.count > 0
      opacity: root.presence * Math.max(0, root.entry * 2 - 1)

      Text {
        renderType: Theme.textRender
        visible: Skin.neon
        text: (Wallpaper.neonFiles.length === 0 ? "NEON SET EMPTY // SHOWING ALL" : "NEON SET") + " // " + String(root.selected + 1).padStart(2, "0") + " / " + String(root.count).padStart(2, "0")
        color: Theme.neonHazard
        font.family: Theme.monoFamily
        font.pixelSize: 12
        font.letterSpacing: 2
      }

      Text {
        renderType: Theme.textRender
        width: Math.min(implicitWidth, 270 * root.u)
        wrapMode: Text.WordWrap
        text: Skin.neon ? root.selName.toUpperCase() : root.selName
        color: "#f1f4f8"
        font.family: Theme.textFamily
        font.pixelSize: 24
        font.weight: Skin.neon ? Font.Bold : Font.DemiBold
        font.letterSpacing: Skin.neon ? 2 : 0
      }

      Row {
        spacing: 9

        Repeater {
          model: 5
          delegate: Rectangle {
            required property int index
            width: 18
            height: Skin.neon ? 10 : 18
            radius: Skin.neon ? 0 : 9
            color: root.selPalette[index] ?? "transparent"
            visible: index < root.selPalette.length
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.32)
            Behavior on color {
              ColorAnimation {
                duration: 300
              }
            }
          }
        }

        Rectangle {
          visible: Wallpaper.isVideo(root.selectedPath)
          width: liveText.implicitWidth + 16
          height: 18
          radius: Skin.neon ? 0 : 5
          color: "#f1f4f8"
          Text {
            id: liveText
            renderType: Theme.textRender
            anchors.centerIn: parent
            text: Skin.neon ? "LIVE" : "Live"
            color: "#10141b"
            font.family: Theme.textFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
          }
        }
      }
    }

    Text {
      renderType: Theme.textRender
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.margins: 44 * root.u
      visible: root.count > 0
      opacity: root.presence * Math.max(0, root.entry * 2 - 1)
      horizontalAlignment: Text.AlignRight
      lineHeight: 1.45
      readonly property string neonLine: Wallpaper.isNeon(root.selectedPath) ? "N removes it from the Neon set" : "N adds it to the Neon set"
      text: Skin.neon ? ("Point at a colour\nScroll for the next\nClick to set\n" + neonLine).toUpperCase() : "Point at a colour\nScroll for the next one\nClick to set it\n" + neonLine
      color: "#d5dce6"
      font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
      font.pixelSize: Skin.neon ? 12 : 14
      font.letterSpacing: Skin.neon ? 1.5 : 0
    }

    PickerStyleButton {
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Theme.barHeight + 18
      anchors.rightMargin: 24
      opacity: root.presence * Math.max(0, root.entry * 2 - 1)
      enabled: !root.launching
    }

    // Shown only until the first scan lands.
    Text {
      renderType: Theme.textRender
      anchors.centerIn: parent
      visible: root.count === 0 && root.opened
      text: Wallpaper.scanning ? "Preparing previews…" : "No images in " + Wallpaper.folder
      font.family: Theme.textFamily
      font.pixelSize: Theme.fontSize
      color: "white"
    }
  }

  PickerMorph {
    id: morph
    anchors.fill: parent
  }
}
