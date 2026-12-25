// PickerMorph.qml — the flight between the two wallpaper pickers.
//
// Lives inside each picker (WallpaperPicker.qml, the wheel, and
// WallpaperDeck.qml) and only draws while switching between them. The picker
// that is open hides its own drawing and hands this two layouts of the same
// wallpapers, its own and the other picker's, each from that picker's
// tilesFor(): where every picture sits, how big, turned and slanted. Each one
// then flies from the first to the second, the ones nearest the picked
// wallpaper first, so the change ripples round the ring. The backdrop turns
// from one picker's into the other's as they go.
//
// On arrival the other picker opens already settled underneath, exactly where
// the pictures landed (StatusCluster.qml), and this fades out over it. The
// pictures are plain thumbnails cut to shape, not the pickers' own drawing,
// which is why the handover is a short fade and not a cut.
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs

Item {
  id: root

  // ------------------------------------------------------------------ timing
  readonly property int duration: 640
  readonly property int stagger: 16

  property bool running: false
  property var tiles: []
  property var discA: null
  property var discB: null
  property string discPath: ""
  property real clock: 0
  property real total: 1
  // 1 while flying, down to 0 once the other picker has taken over.
  property real fade: 1
  property real wheelFrom: 0
  property real wheelTo: 0
  property var arrive: null
  property var done: null

  visible: running

  // a and b are tilesFor() results: { kind, tiles: [...], disc }. arrive runs
  // as the pictures land, done once this has faded out.
  function start(a, b, arrive, done) {
    const byPath = {};
    for (const t of a.tiles)
      byPath[t.path] = {
        path: t.path,
        accent: t.accent,
        a: t,
        b: null
      };
    for (const t of b.tiles) {
      if (byPath[t.path])
        byPath[t.path].b = t;
      else
        byPath[t.path] = {
          path: t.path,
          accent: t.accent,
          a: Object.assign({}, t, {
            op: 0
          }),
          b: t
        };
    }
    // The ripple goes by distance round the wheel, whichever way this runs.
    const wheelSide = a.kind === "wheel" ? "a" : "b";
    let reach = 0;
    const list = Object.values(byPath).map(e => {
      if (!e.b)
        e.b = Object.assign({}, e.a, {
          op: 0
        });
      e.delay = Math.min(e[wheelSide].dist, 12) * root.stagger;
      reach = Math.max(reach, e.delay);
      return e;
    });
    root.tiles = list;
    root.discA = a.disc;
    root.discB = b.disc;
    root.discPath = a.disc.path;
    root.wheelFrom = a.kind === "wheel" ? 1 : 0;
    root.wheelTo = b.kind === "wheel" ? 1 : 0;
    root.total = root.duration + reach;
    root.arrive = arrive;
    root.done = done;
    root.clock = 0;
    root.fade = 1;
    root.running = true;
    flight.restart();
  }

  SequentialAnimation {
    id: flight
    NumberAnimation {
      target: root
      property: "clock"
      from: 0
      to: root.total
      duration: root.total
    }
    ScriptAction {
      script: if (root.arrive)
        root.arrive()
    }
    NumberAnimation {
      target: root
      property: "fade"
      to: 0
      duration: 200
      easing.type: Easing.InOutQuad
    }
    ScriptAction {
      script: {
        const done = root.done;
        root.running = false;
        root.tiles = [];
        root.arrive = null;
        root.done = null;
        if (done)
          done();
      }
    }
  }

  // ------------------------------------------------------------------ easing
  readonly property real t: Math.min(1, root.clock / Math.max(1, root.total))

  function lerp(a, b, p) {
    return a + (b - a) * p;
  }
  // The short way round, so a slice at the bottom of the ring straightens out
  // rather than spinning once more.
  function turn(a, b, p) {
    return a + ((((b - a) % 360) + 540) % 360 - 180) * p;
  }
  // Out-back: overshoots a touch and settles, for where things go.
  function spring(p) {
    const c1 = 1.15, c3 = c1 + 1, q = p - 1;
    return 1 + c3 * q * q * q + c1 * q * q;
  }
  // Out-cubic: for size and shape, which shouldn't overshoot.
  function smooth(p) {
    const q = 1 - p;
    return 1 - q * q * q;
  }

  readonly property real wheelness: lerp(wheelFrom, wheelTo, smooth(t))

  // ---------------------------------------------------------------- backdrop
  // The deck's light scrim (Hyprland blurs the desktop under it) under the
  // wheel's soft glow of the picture, one handing over to the other.
  Rectangle {
    anchors.fill: parent
    color: Skin.neon ? Qt.rgba(0.01, 0.012, 0.03, 0.62) : Qt.rgba(0.012, 0.02, 0.035, 0.22)
    opacity: root.fade * (1 - root.wheelness)
  }

  Image {
    id: glowSource
    visible: false
    source: root.running && root.discPath ? "file://" + Wallpaper.thumbFor(root.discPath) : ""
    sourceSize: Qt.size(48, 30)
    fillMode: Image.PreserveAspectCrop
  }

  ShaderEffect {
    anchors.fill: parent
    visible: glowSource.status === Image.Ready
    opacity: root.fade * root.wheelness
    property var first: glowSource
    property var second: glowSource
    property vector2d texels: Qt.vector2d(48, 30)
    property real blend: 0
    property real light: Skin.neon ? 0.3 : 0.42
    fragmentShader: Qt.resolvedUrl("shaders/softbackdrop.frag.qsb")
  }

  // ---------------------------------------------------------------- pictures
  // Shaped like a picker's picture: a box, turned, slanted (the deck's
  // parallelogram) and rounded.
  component Tile: Item {
    id: tile

    property var a
    property var b
    property real delay: 0
    property string path: ""
    property color accent: "#333"
    property int decode: 240

    readonly property real p: Math.max(0, Math.min(1, (root.clock - delay) / root.duration))
    readonly property real e: root.spring(p)
    readonly property real s: root.smooth(p)
    readonly property real cx: root.lerp(a.x, b.x, e)
    readonly property real cy: root.lerp(a.y, b.y, e)
    readonly property real shear: root.lerp(a.skew, b.skew, s)

    width: Math.max(1, root.lerp(a.w, b.w, s))
    height: Math.max(1, root.lerp(a.h, b.h, s))
    x: cx - width / 2
    y: cy - height / 2
    rotation: root.turn(a.rot, b.rot, e)
    scale: root.lerp(a.scale, b.scale, e)
    opacity: root.fade * Math.max(0, Math.min(1, root.lerp(a.op, b.op, s)))
    visible: opacity > 0.002
    z: p < 0.5 ? a.z : b.z

    // A shear about the middle: positive leans the top edge right.
    transform: Matrix4x4 {
      matrix: Qt.matrix4x4(1, -tile.shear, 0, tile.shear * tile.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    }

    ClippingRectangle {
      anchors.fill: parent
      radius: Math.min(width, height) / 2 * Math.min(1, root.lerp(tile.a.round, tile.b.round, tile.s))
      color: tile.accent

      Image {
        anchors.fill: parent
        source: tile.path ? "file://" + Wallpaper.thumbFor(tile.path) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        mipmap: true
        sourceSize.height: tile.decode
      }
    }
  }

  // Everything that flies, smeared a little at full speed.
  Item {
    id: flock
    anchors.fill: parent

    layer.enabled: root.running
    layer.effect: MultiEffect {
      blurEnabled: true
      blurMax: 16
      blur: 0.3 * Math.sin(Math.PI * Math.min(1, root.t * 1.15))
    }

    Repeater {
      model: root.tiles

      delegate: Tile {
        required property var modelData
        a: modelData.a
        b: modelData.b
        delay: modelData.delay
        path: modelData.path
        accent: modelData.accent
      }
    }

    // The picked one: the wheel's disc, or the deck's front card. It shows
    // where there is a disc and fades where there isn't, over the front card
    // flying in under it.
    Loader {
      active: root.running && root.discA !== null
      z: 40
      // No size of its own: a sized Loader would stretch the tile to it.
      sourceComponent: Tile {
        a: root.discA
        b: root.discB
        path: root.discPath
        accent: Wallpaper.accentFor(root.discPath)
        decode: 720
      }
    }
  }
}
