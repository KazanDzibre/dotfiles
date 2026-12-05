// WallpaperReveal.qml — the new wallpaper growing out from the middle.
//
// hyprpaper can only swap an image, not animate it, so the animation is ours:
// one layer-shell surface per screen on the Bottom layer — above hyprpaper's
// Background surface, below every window and the bar. When Wallpaper.apply()
// fires, each draws the new image masked by a circle that grows from the centre
// until it covers the screen. Only then does Wallpaper start waypaper, so the
// old wallpaper stays visible around the circle for the whole animation; once
// waypaper is done too, the surface unmaps and what's left is the real
// wallpaper, pixel for pixel the same.
//
// In the Neon skin it arrives in blocks instead: a grid of squares sweeping in
// from a random corner, slightly out of order, each flashing a neon outline as
// it lands.
import QtQuick
import QtQuick.Effects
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
      property real radius: 0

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

      // Half the diagonal reaches the corners; the extra covers the soft edge.
      readonly property real fullRadius: Math.sqrt(width * width + height * height) / 2 + 80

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
          win.radius = 0;
          win.progress = 0;
          win.shuffleBlocks();
          image.source = "file://" + path;
          win.active = true;
          win.tryStart();
        }

        function onApplyingChanged() {
          win.tryFinish();
        }
      }

      // The full-size image decodes asynchronously; start once it's in.
      function tryStart() {
        if (!win.active || grow.running || win.grown)
          return;
        if (image.status === Image.Ready)
          grow.start();
        else if (image.status === Image.Error || image.status === Image.Null) {
          win.active = false;
          Wallpaper.revealCovered();
        }
      }

      function tryFinish() {
        if (win.active && win.grown && !Wallpaper.applying)
          finish.restart();
      }

      // Give hyprpaper a moment to actually put the new frame up before we
      // stop covering it.
      Timer {
        id: finish
        interval: 450
        onTriggered: {
          win.active = false;
          win.grown = false;
          win.radius = 0;
          win.progress = 0;
        }
      }

      ParallelAnimation {
        id: grow

        NumberAnimation {
          target: win
          property: "radius"
          from: 0
          to: Skin.neon ? 0 : win.fullRadius
          duration: Skin.neon ? 0 : 1400
          easing.type: Easing.InOutCubic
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
        NumberAnimation {
          target: revealed
          property: "scale"
          from: Skin.neon ? 1 : 1.1
          to: 1
          duration: 1400
          easing.type: Easing.InOutCubic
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

      Item {
        id: circle
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Rectangle {
          visible: !Skin.neon
          anchors.centerIn: parent
          width: win.radius * 2
          height: width
          radius: width / 2
          color: "white"
        }
      }

      MultiEffect {
        id: revealed
        visible: !Skin.neon
        x: image.x
        y: image.y
        width: image.width
        height: image.height
        source: image
        maskEnabled: true
        maskSource: circle
        maskThresholdMin: 0.5
        maskSpreadAtMin: Skin.neon ? 0 : 0.25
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
