// WallpaperReveal.qml — the new wallpaper arriving as a drop of liquid glass.
//
// hyprpaper can only swap an image, not animate it, so the animation is ours:
// one layer-shell surface per screen on the Bottom layer — above hyprpaper's
// Background surface, below every window and the bar. When Wallpaper.apply()
// fires, each draws the new image inside a drop that swells from the middle: its
// rim wobbles and bends the picture like glass, and a ripple runs ahead of it
// through the old wallpaper (shaders/liquidreveal.frag). Coming from the picker
// the drop starts as the wheel's disc, same size and same framing, and the
// picture grows to full size with it. Only once the screen is covered does Wallpaper start waypaper, so the
// old wallpaper stays visible around the drop for the whole animation; once
// waypaper is done too, the surface unmaps and what's left is the real
// wallpaper, pixel for pixel the same.
//
// In the Neon skin it arrives in blocks instead: a grid of squares sweeping in
// from a random corner, slightly out of order, each flashing a neon outline as
// it lands.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

Scope {
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win

      required property var modelData
      screen: modelData

      property bool active: false
      property bool grown: false

      // The drop, driven by one number running 0 → 1.
      property real drop: 0
      property real startRadius: 0
      property bool held: false
      property color accent: "white"
      readonly property real rim: height * 0.16
      readonly property real wave: height * 0.34
      // Past the corners by the bent rim, so the last frame is the plain picture.
      readonly property real fullRadius: Math.sqrt(width * width + height * height) / 2 + rim * 1.25
      readonly property real radius: {
        const t = win.drop;
        const e = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
        return win.startRadius + (win.fullRadius - win.startRadius) * e;
      }
      // The picture's scale. From the picker it starts fitted to the disc and
      // always stays big enough to fill the drop; otherwise a slight zoom.
      readonly property real zoom: {
        if (win.startRadius <= 0)
          return 0.8 + 0.2 * (1 - Math.pow(1 - win.drop, 3));
        const from = win.startRadius * 2 / image.height, now = win.radius * 2 / image.height;
        if (from >= 1)
          return 1;
        const k = Math.max(0, Math.min(1, (now - from) / (1 - from)));
        return from + (1 - from) * (1 - (1 - k) * (1 - k));
      }

      // Neon: the block grid. progress runs 0 → 1; a block shows once it
      // passes that block's threshold.
      property real progress: 0
      readonly property int cols: 16
      readonly property int rows: Math.max(1, Math.round(cols * height / Math.max(1, width)))
      property var thresholds: []

      function shuffleBlocks() {
        const fromRight = Math.random() < 0.5, fromBottom = Math.random() < 0.5;
        const t = [];
        for (let r = 0; r < win.rows; r++)
          for (let c = 0; c < win.cols; c++) {
            const x = fromRight ? win.cols - 1 - c : c, y = fromBottom ? win.rows - 1 - r : r;
            const diag = (x + y) / Math.max(1, win.cols + win.rows - 2);
            t.push(Math.min(0.9, diag * 0.72 + Math.random() * 0.18));
          }
        win.thresholds = t;
      }

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      focusable: false
      visible: active

      // Purely visual — clicks go straight through to the desktop.
      mask: Region {}

      WlrLayershell.namespace: "quickshell:wallpaper-reveal"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Connections {
        target: Wallpaper

        function onRevealRequested(path) {
          grow.stop();
          finish.stop();
          win.grown = false;
          win.drop = 0;
          win.progress = 0;
          win.shuffleBlocks();
          win.startRadius = !Skin.neon && win.screen && win.screen.name === Wallpaper.launchScreen ? Wallpaper.launchRadius : 0;
          // The ripple only needs the old picture roughly: its thumbnail.
          previous.source = Skin.neon || !Wallpaper.current ? "" : "file://" + Wallpaper.thumbFor(Wallpaper.currentSource);
          // Give the wheel a moment to fly apart first.
          win.held = Wallpaper.launchRadius > 0;
          if (win.held)
            hold.restart();
          image.source = "file://" + path;
          win.accent = Wallpaper.accentFor(Wallpaper.queuedVideo || path);
          win.active = true;
          win.tryStart();
        }

        function onApplyingChanged() {
          win.tryFinish();
        }
      }

      // The full-size image decodes asynchronously; start once it's in.
      function tryStart() {
        if (!win.active || win.held || grow.running || win.grown)
          return;
        if (image.status === Image.Ready) {
          grow.start();
          Wallpaper.revealBegan();
        }
        else if (image.status === Image.Error || image.status === Image.Null) {
          win.active = false;
          Wallpaper.revealBegan();
          Wallpaper.revealCovered();
        }
      }

      function tryFinish() {
        if (win.active && win.grown && !Wallpaper.applying)
          finish.restart();
      }

      Timer {
        id: hold
        interval: 340
        onTriggered: {
          win.held = false;
          win.tryStart();
        }
      }

      // Give hyprpaper a moment to actually put the new frame up before we
      // stop covering it.
      Timer {
        id: finish
        interval: 450
        onTriggered: {
          win.active = false;
          win.grown = false;
          win.drop = 0;
          win.progress = 0;
          image.source = "";
          previous.source = "";
        }
      }

      ParallelAnimation {
        id: grow

        NumberAnimation {
          target: win
          property: "drop"
          from: 0
          to: Skin.neon ? 0 : 1
          duration: Skin.neon ? 0 : 1500
        }
        // Neon: the block sweep, then a beat for the last flashes to fade.
        NumberAnimation {
          target: win
          property: "progress"
          from: 0
          to: Skin.neon ? 1.1 : 0
          duration: Skin.neon ? 1300 : 0
          easing.type: Easing.Linear
        }

        onFinished: {
          win.grown = true;
          // Only now may waypaper swap the real wallpaper underneath.
          Wallpaper.revealCovered();
          win.tryFinish();
        }
      }

      // Sized and placed like the parallax wallpaper underneath, so when the
      // reveal finishes and unmaps, nothing jumps.
      Image {
        id: image
        width: win.width + Wallpaper.parallaxTravel(win.width)
        height: win.height * (win.width + Wallpaper.parallaxTravel(win.width)) / Math.max(1, win.width)
        y: (win.height - height) / 2
        x: -Wallpaper.parallaxOffset(win.screen, win.width)
        visible: false
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: win.width * 2
        sourceSize.height: win.height * 2

        onStatusChanged: win.tryStart()
      }

      Image {
        id: previous
        visible: false
        asynchronous: true
      }

      ShaderEffect {
        anchors.fill: parent
        visible: !Skin.neon && (grow.running || win.grown)

        property var fresh: image
        property var old: previous.status === Image.Ready ? previous : image
        property vector2d size: Qt.vector2d(width, height)
        property vector4d rect: Qt.vector4d(image.x, image.y, image.width, image.height)
        property real radius: win.radius
        property real zoom: win.zoom
        property real settle: win.startRadius > 0 ? 1 - Math.pow(1 - win.drop, 3) : 1
        // Nothing at the first frame, so the disc hands over unnoticed.
        property real force: Math.min(1, win.drop * 6) * (previous.status === Image.Ready ? 1 : 0.6)
        property real time: win.drop * 1.5
        property real rim: win.rim
        property real wave: win.wave
        property real aspectNew: image.implicitHeight > 0 ? image.implicitWidth / image.implicitHeight : 1.6
        property real aspectOld: previous.implicitHeight > 0 ? previous.implicitWidth / previous.implicitHeight : 1.6
        property color accent: win.accent
        fragmentShader: Qt.resolvedUrl("shaders/liquidreveal.frag.qsb")
      }

      // Neon: each block is its own piece of the new image (a mask whose
      // pieces switch on one by one doesn't redraw, so no mask here).
      Repeater {
        model: Skin.neon ? win.thresholds.length : 0

        delegate: ShaderEffectSource {
          required property int index
          x: (index % win.cols) * win.width / win.cols
          y: Math.floor(index / win.cols) * win.height / win.rows
          width: Math.ceil(win.width / win.cols) + 1
          height: Math.ceil(win.height / win.rows) + 1
          sourceItem: image
          sourceRect: Qt.rect(x - image.x, y - image.y, width, height)
          visible: win.progress >= win.thresholds[index]
        }
      }

      // Neon: each block flashes as it lands — a neon outline and a faint
      // tint that fade over a short moment. Colours alternate along the sweep.
      Repeater {
        model: Skin.neon ? win.thresholds.length : 0

        delegate: Rectangle {
          required property int index
          readonly property real age: win.progress - win.thresholds[index]
          x: (index % win.cols) * win.width / win.cols
          y: Math.floor(index / win.cols) * win.height / win.rows
          width: win.width / win.cols
          height: win.height / win.rows
          readonly property color neon: (index * 7) % 3 === 0 ? Theme.neonLive : Theme.neonInfo
          color: Qt.rgba(neon.r, neon.g, neon.b, 0.22 * opacity)
          border.width: 1.5
          border.color: neon
          opacity: age < 0 ? 0 : Math.max(0, 1 - age / 0.12)
          visible: opacity > 0
        }
      }
    }
  }
}
