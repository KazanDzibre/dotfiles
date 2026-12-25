// WallpaperDeck.qml — the centred wallpaper deck, the picker from before the
// wheel (WallpaperPicker.qml). Which one opens is Wallpaper.pickerStyle; the
// button in the top-right corner, or Tab, switches between them.
//
// A fullscreen overlay on one screen: the desktop stays visible behind a light
// scrim (Hyprland blurs it, see the `wallpaper-picker` layer rule), and the
// wallpapers sit in the middle as a fanned deck of slanted cards. The selected
// one is in front at full size; up to three more fan out behind it on each side,
// each step smaller and dimmer, so only a slice of each shows.
//
// - click a side card, scroll, or ←/→ to move along the deck
// - rest the mouse on the front card and it tilts toward the cursor; after half
//   a second the desktop behind faintly previews it
// - click the front card or press Enter to apply; WallpaperReveal.qml then grows
//   it out from the middle of the screen
// - Esc or a click anywhere else closes
//
// The slanted shape is one parallelogram used three ways: the border (a Shape),
// the image mask (a shared, hidden Shape the MultiEffects sample) and the
// highlights drawn over the image.
//
// In the Neon skin (Skin.qml) the same deck wears the bar's look: the cards'
// top-left and bottom-right corners are cut, the rim runs cyan into magenta,
// the backdrop is dark with scanlines, corner brackets lock onto the front
// card, and a readout names it, counts the deck and lists its palette in hex.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs

PanelWindow {
  id: root

  // --------------------------------------------------------------- geometry
  readonly property int cardW: 440
  readonly property int cardH: 268
  readonly property real slant: cardW * 0.14   // how far the top edge leans right
  readonly property int rimWidth: 2

  // The deck, by distance from the front card: horizontal offset, scale and
  // opacity. Index 4 is "waiting behind the stack", invisible.
  readonly property var deckX: [0, 225, 300, 360, 400]
  readonly property var deckScale: [1, 0.8, 0.64, 0.5, 0.4]
  readonly property var deckOpacity: [1, 1, 0.8, 0.5, 0]

  // ------------------------------------------------------------------ state
  property bool opened: false
  property int selected: 0

  // Nothing decodes until the first open, so a picker nobody uses costs nothing.
  property bool primed: false

  // Pointer over the front card, normalised to -1..1 on each axis.
  property bool hovering: false
  property real tx: 0
  property real ty: 0
  property bool peeking: false

  // The deck for the current skin: every wallpaper in Glass, the neon folder's
  // in Neon (Wallpaper.qml).
  readonly property var deckFiles: Wallpaper.deck
  readonly property int count: deckFiles.length
  readonly property string selectedPath: count > 0 ? deckFiles[Math.max(0, Math.min(count - 1, selected))] : ""

  // Neon: the selected wallpaper's own pair of neon colours, so browsing
  // previews the scheme it would give the desktop.
  readonly property var selPair: Theme.neonPair(selPalette)
  property color selInfo: selPair[0]
  property color selLive: selPair[1]
  Behavior on selInfo {
    ColorAnimation {
      duration: 500
    }
  }
  Behavior on selLive {
    ColorAnimation {
      duration: 500
    }
  }
  function alpha(c, a) {
    return Qt.rgba(c.r, c.g, c.b, a);
  }

  // Moving a wallpaper in or out of the neon folder changes the deck; stay on
  // the same picture if it is still in it, else on the same place.
  property string lastPath: ""
  onSelectedPathChanged: if (selectedPath.length > 0)
    lastPath = selectedPath
  onDeckFilesChanged: {
    const i = deckFiles.indexOf(lastPath);
    root.selected = i >= 0 ? i : Math.max(0, Math.min(root.selected, deckFiles.length - 1));
  }
  readonly property var selPalette: Wallpaper.paletteFor(selectedPath)

  // What the theme would turn into; tints the border and glow as you browse.
  property color selAccent: Wallpaper.accentFor(selectedPath)
  Behavior on selAccent {
    ColorAnimation {
      duration: 600
    }
  }

  function toggle() {
    opened ? close() : open();
  }

  function open() {
    root.openAt("", false);
  }

  // Opens on `path` (the wallpaper on the desktop if empty). `settled` skips
  // every entrance, for when the wheel's pictures have just flown into place
  // (PickerMorph.qml).
  function openAt(path, settled) {
    root.primed = true;
    Wallpaper.rescan();
    root.settling = settled;
    const i = root.deckFiles.indexOf(path || Wallpaper.currentSource);
    if (i >= 0)
      root.selected = i;
    root.endHover();
    root.opened = true;
    if (settled)
      Qt.callLater(() => root.settling = false);
  }

  // While true the cards jump instead of gliding.
  property bool settling: false

  // ------------------------------------------------------------------ morph
  // Switching to the wheel: the cards fly from here to there, drawn by
  // PickerMorph.qml while this hides its own drawing.
  property bool morphing: false

  function morphTo(from, to, arrive) {
    root.endHover();
    root.morphing = true;
    morph.start(from, to, arrive, () => root.vanish());
  }

  // Gone at once, with no fade: the morph has already faded over it.
  function vanish() {
    root.settling = true;
    root.opened = false;
    root.morphing = false;
    Qt.callLater(() => root.settling = false);
  }

  // Where every card sits with `path` in front, in screen coordinates, for
  // PickerMorph.qml. The card is a parallelogram: a box `slant` narrower,
  // sheared so its top edge leans right.
  function tilesFor(path) {
    const W = root.screen ? root.screen.width : root.width;
    const H = root.screen ? root.screen.height : root.height;
    const n = root.count, f = Math.max(0, root.deckFiles.indexOf(path));
    const cy = H / 2 - 12, shear = root.slant / root.cardH;
    const tiles = [];
    for (let k = 0; k < n; k++) {
      let d = k - f;
      if (d > n / 2)
        d -= n;
      if (d <= -n / 2)
        d += n;
      const a = Math.min(Math.abs(d), 4);
      tiles.push({
        path: root.deckFiles[k],
        accent: Wallpaper.accentFor(root.deckFiles[k]),
        x: W / 2 + Math.sign(d) * root.deckX[a],
        y: cy,
        w: root.cardW - root.slant,
        h: root.cardH,
        rot: 0,
        skew: shear,
        scale: root.deckScale[a],
        op: root.deckOpacity[a],
        z: 20 - Math.abs(d),
        round: 0,
        dist: Math.abs(d)
      });
    }
    return {
      kind: "deck",
      tiles: tiles,
      disc: {
        path: path,
        x: W / 2,
        y: cy,
        w: root.cardW - root.slant,
        h: root.cardH,
        rot: 0,
        skew: shear,
        scale: 1,
        op: 0,
        z: 40,
        round: 0
      }
    };
  }

  function close() {
    root.endHover();
    root.opened = false;
  }

  function step(delta) {
    if (count === 0)
      return;
    root.endHover();
    root.selected = ((root.selected + delta) % count + count) % count;
  }

  function applySelected() {
    if (selectedPath.length === 0 || Wallpaper.applying)
      return;
    if (selectedPath !== Wallpaper.currentSource)
      Wallpaper.apply(selectedPath);
    root.close();
  }

  function endHover() {
    peekTimer.stop();
    root.hovering = false;
    root.peeking = false;
    root.tx = 0;
    root.ty = 0;
  }

  // The four corners of the parallelogram, pulled in by `i` px on every side
  // (the slanted sides measured square to the edge, so the rim is even).
  function poly(i) {
    const w = cardW, h = cardH, s = slant;
    const dx = i / Math.cos(Math.atan(s / h));
    const p0 = Qt.point(s * (1 - i / h) + dx, i), p1 = Qt.point(w - s * i / h - dx, i);
    const p2 = Qt.point(w - s * (h - i) / h - dx, h - i), p3 = Qt.point(s * i / h + dx, h - i);
    if (!Skin.neon)
      return [p0, p1, p2, p3, p0];
    // Neon: cut the top-left and bottom-right corners, `c` along each edge.
    const c = neonCut - i * 0.4;
    function toward(a, b) {
      const len = Math.hypot(b.x - a.x, b.y - a.y);
      return Qt.point(a.x + (b.x - a.x) * c / len, a.y + (b.y - a.y) * c / len);
    }
    const a = toward(p0, p1), b = toward(p0, p3), d = toward(p2, p1), e = toward(p2, p3);
    return [a, p1, d, e, p3, b, a];
  }

  readonly property real neonCut: 30

  readonly property var outerPoly: poly(0)
  readonly property var innerPoly: poly(rimWidth)

  Timer {
    id: peekTimer
    interval: 500
    onTriggered: root.peeking = root.hovering && root.opened && root.selectedPath !== Wallpaper.currentSource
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

  WlrLayershell.namespace: "quickshell:wallpaper-picker"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

  // Held up for the length of the exit animation.
  visible: opened || stage.opacity > 0.001

  // ------------------------------------------------------- desktop preview
  // A soft stand-in for the real thing: the thumbnail, blurred, at 60%.
  Image {
    id: peekSource
    anchors.fill: parent
    visible: false
    source: root.primed && root.selectedPath ? "file://" + Wallpaper.thumbFor(root.selectedPath) : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
  }

  MultiEffect {
    anchors.fill: parent
    source: peekSource
    blurEnabled: true
    blur: 0.35
    blurMax: 32
    opacity: root.peeking && root.opened ? 0.6 : 0

    Behavior on opacity {
      NumberAnimation {
        duration: 700
        easing.type: Easing.InOutQuad
      }
    }
  }

  // The scrim. Light on purpose: you should still see your desktop, just
  // softened. Hyprland's blur is what does the softening.
  Rectangle {
    anchors.fill: parent
    visible: !root.morphing
    color: Skin.neon ? Qt.rgba(0.01, 0.012, 0.03, 0.62) : Qt.rgba(0.012, 0.02, 0.035, 0.22)

    MouseArea {
      anchors.fill: parent
      onClicked: root.close()
      onWheel: wheel => root.step(wheel.angleDelta.y > 0 ? -1 : 1)
    }
  }

  // Neon: scanlines and a faint grid over the scrim. Painted once per size,
  // so it costs nothing while the deck moves.
  Canvas {
    anchors.fill: parent
    visible: Skin.neon && root.visible && !root.morphing
    enabled: false
    opacity: stage.opacity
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

  // ------------------------------------------------------------ shared mask
  // Every card's image is masked by this one hidden layer.
  Item {
    id: innerMask
    width: root.cardW
    height: root.cardH
    visible: false
    layer.enabled: true

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        strokeColor: "transparent"
        fillColor: "white"
        PathPolyline {
          path: root.innerPoly
        }
      }
    }
  }

  // ------------------------------------------------------------------ stage
  Item {
    id: stage

    anchors.fill: parent
    focus: true
    visible: !root.morphing

    opacity: 0
    scale: 0.9
    property real lift: 40
    transform: Translate {
      y: stage.lift
    }

    states: State {
      name: "open"
      when: root.opened
      PropertyChanges {
        stage.opacity: 1
        stage.scale: 1
        stage.lift: 0
      }
    }

    transitions: [
      Transition {
        to: "open"
        enabled: !root.settling
        NumberAnimation {
          property: "opacity"
          duration: 500
          easing.type: Easing.OutCubic
        }
        NumberAnimation {
          properties: "scale,lift"
          duration: 900
          easing.type: Easing.OutExpo
        }
      },
      Transition {
        from: "open"
        enabled: !root.settling
        NumberAnimation {
          properties: "opacity,scale,lift"
          duration: 240
          easing.type: Easing.InCubic
        }
      }
    ]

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

    // ------------------------------------------------------------- the deck
    Item {
      id: deck

      width: root.cardW
      height: root.cardH
      anchors.centerIn: parent
      anchors.verticalCenterOffset: -12

      Repeater {
        model: root.deckFiles

        delegate: Item {
          id: card

          required property string modelData
          required property int index

          readonly property int d: {
            const n = root.count;
            let v = index - root.selected;
            if (v > n / 2)
              v -= n;
            if (v <= -n / 2)
              v += n;
            return v;
          }
          readonly property int k: Math.min(Math.abs(d), 4)
          readonly property bool isFront: d === 0
          readonly property bool isCurrent: modelData === Wallpaper.currentSource
          readonly property bool tilting: isFront && root.hovering
          // Neon: this wallpaper's own neon pair (the front card's animates).
          readonly property var pair: Skin.neon ? Theme.neonPair(Wallpaper.paletteFor(modelData)) : [Theme.neonInfo, Theme.neonLive]
          readonly property color info: isFront ? root.selInfo : pair[0]
          readonly property color live: isFront ? root.selLive : pair[1]

          // Once a card has been near the front its thumbnail stays loaded.
          property bool everNear: false
          readonly property bool near: Math.abs(d) <= 4
          onNearChanged: if (near)
            everNear = true
          Component.onCompleted: everNear = near

          width: root.cardW
          height: root.cardH
          z: 20 - Math.abs(d)

          x: Math.sign(d) * root.deckX[k]
          scale: root.deckScale[k]
          opacity: root.deckOpacity[k]
          visible: opacity > 0.001

          Behavior on x {
            enabled: !root.settling
            NumberAnimation {
              duration: 800
              easing.type: Easing.OutQuint
            }
          }
          Behavior on scale {
            enabled: !root.settling
            NumberAnimation {
              duration: 800
              easing.type: Easing.OutQuint
            }
          }
          Behavior on opacity {
            enabled: !root.settling
            NumberAnimation {
              duration: 550
              easing.type: Easing.OutCubic
            }
          }

          // The tilt. Quick while following the pointer, slow settling back.
          transform: [
            Rotation {
              origin.x: root.cardW / 2
              origin.y: root.cardH / 2
              axis {
                x: 1
                y: 0
                z: 0
              }
              angle: card.isFront ? -root.ty * 7 : 0
              Behavior on angle {
                NumberAnimation {
                  duration: root.hovering ? 160 : 800
                  easing.type: root.hovering ? Easing.OutCubic : Easing.OutQuint
                }
              }
            },
            Rotation {
              origin.x: root.cardW / 2
              origin.y: root.cardH / 2
              axis {
                x: 0
                y: 1
                z: 0
              }
              angle: card.isFront ? root.tx * 9 : 0
              Behavior on angle {
                NumberAnimation {
                  duration: root.hovering ? 160 : 800
                  easing.type: root.hovering ? Easing.OutCubic : Easing.OutQuint
                }
              }
            }
          ]

          // ---------------------------------------------------------- border
          // Front: white catching into the accent and back. Behind: a faint edge.
          Shape {
            id: rim
            anchors.fill: parent
            visible: false
            layer.enabled: true
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
              strokeColor: "transparent"
              fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: root.cardW
                y2: root.cardH
                GradientStop {
                  position: 0
                  color: Skin.neon ? (card.isFront ? card.info : root.alpha(card.info, 0.22)) : card.isFront ? Qt.rgba(1, 1, 1, 0.75) : Qt.rgba(1, 1, 1, 0.16)
                }
                GradientStop {
                  position: 0.4
                  color: Skin.neon ? root.alpha(card.info, card.isFront ? 0.55 : 0.14) : card.isFront ? Qt.rgba(root.selAccent.r, root.selAccent.g, root.selAccent.b, 0.85) : Qt.rgba(1, 1, 1, 0.16)
                }
                GradientStop {
                  position: 0.72
                  color: Skin.neon ? root.alpha(card.live, card.isFront ? 0.5 : 0.14) : Qt.rgba(1, 1, 1, card.isFront ? 0.12 : 0.16)
                }
                GradientStop {
                  position: 1
                  color: Skin.neon ? (card.isFront ? card.live : root.alpha(card.live, 0.22)) : card.isFront ? Qt.rgba(root.selAccent.r, root.selAccent.g, root.selAccent.b, 0.7) : Qt.rgba(1, 1, 1, 0.16)
                }
              }
              PathPolyline {
                path: root.outerPoly
              }
            }
          }

          // The border, plus the card's shadow — tinted with the accent on the
          // front card, so it glows the colour your theme would become.
          MultiEffect {
            anchors.fill: rim
            source: rim
            shadowEnabled: true
            blurMax: 64
            shadowBlur: 1.0
            shadowScale: card.isFront ? 1.0 : 0.94
            shadowVerticalOffset: Skin.neon ? 0 : card.isFront ? 22 : 8
            shadowColor: card.isFront ? (Skin.neon ? root.alpha(card.live, 0.55) : Qt.rgba(root.selAccent.r, root.selAccent.g, root.selAccent.b, 0.5)) : Qt.rgba(0, 0, 0, 0.35)
            autoPaddingEnabled: true
          }

          // A spot of light on the border that follows the pointer. Drawn under
          // the image, so it only shows through the rim.
          Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: card.tilting ? 1 : 0
            Behavior on opacity {
              NumberAnimation {
                duration: 400
              }
            }

            ShapePath {
              strokeColor: "transparent"
              fillGradient: RadialGradient {
                centerX: (root.tx + 1) / 2 * root.cardW
                centerY: (root.ty + 1) / 2 * root.cardH
                focalX: centerX
                focalY: centerY
                centerRadius: root.cardW * 0.42
                focalRadius: 0
                GradientStop {
                  position: 0
                  color: Qt.rgba(1, 1, 1, 0.95)
                }
                GradientStop {
                  position: 1
                  color: Qt.rgba(1, 1, 1, 0)
                }
              }
              PathPolyline {
                path: root.outerPoly
              }
            }
          }

          // ----------------------------------------------------------- image
          Item {
            id: picture
            anchors.fill: parent
            visible: false
            layer.enabled: true
            clip: true

            Image {
              // Slightly oversized so the parallax drift never shows an edge.
              width: parent.width * 1.1
              height: parent.height * 1.1
              x: (parent.width - width) / 2 - (card.tilting ? root.tx * 12 : 0)
              y: (parent.height - height) / 2 - (card.tilting ? root.ty * 8 : 0)
              scale: card.tilting ? 1.05 : 1

              source: root.primed && (card.near || card.everNear) ? "file://" + Wallpaper.thumbFor(card.modelData) : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              sourceSize.width: 720

              Behavior on x {
                NumberAnimation {
                  duration: card.tilting ? 220 : 900
                  easing.type: Easing.OutCubic
                }
              }
              Behavior on y {
                NumberAnimation {
                  duration: card.tilting ? 220 : 900
                  easing.type: Easing.OutCubic
                }
              }
              Behavior on scale {
                NumberAnimation {
                  duration: 900
                  easing.type: Easing.OutQuint
                }
              }
            }
          }

          MouseArea {
            id: sideHover
            anchors.fill: parent
            enabled: !card.isFront && card.k <= 3
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.endHover();
              root.selected = card.index;
            }
          }

          MultiEffect {
            anchors.fill: parent
            source: picture
            maskEnabled: true
            maskSource: innerMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0.6
            // Blur would otherwise pad the output past the card, stretching
            // the mask out of line with the picture.
            autoPaddingEnabled: false

            // Cards behind the front one are pushed back: darker, greyer, softer.
            brightness: card.isFront ? 0 : sideHover.containsMouse ? -0.22 : -0.45
            saturation: card.isFront ? 0.05 : sideHover.containsMouse ? -0.15 : -0.45
            blurEnabled: true
            blurMax: 16
            blur: card.isFront || sideHover.containsMouse ? 0 : 0.12

            Behavior on brightness {
              NumberAnimation {
                duration: 600
              }
            }
            Behavior on saturation {
              NumberAnimation {
                duration: 600
              }
            }
            Behavior on blur {
              NumberAnimation {
                duration: 600
              }
            }
          }

          // ------------------------------------------------------ highlights
          // A glassy diagonal sheen, always on, and a softer pool of light
          // under the pointer while tilting.
          Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
              strokeColor: "transparent"
              fillGradient: LinearGradient {
                x1: 0
                y1: 0
                x2: root.cardW
                y2: root.cardH * 0.6
                GradientStop {
                  position: 0
                  color: Qt.rgba(1, 1, 1, 0.2)
                }
                GradientStop {
                  position: 0.3
                  color: Qt.rgba(1, 1, 1, 0)
                }
                GradientStop {
                  position: 0.7
                  color: Qt.rgba(1, 1, 1, 0)
                }
                GradientStop {
                  position: 1
                  color: Qt.rgba(1, 1, 1, 0.07)
                }
              }
              PathPolyline {
                path: root.innerPoly
              }
            }
          }

          Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: card.tilting ? 1 : 0
            Behavior on opacity {
              NumberAnimation {
                duration: 400
              }
            }

            ShapePath {
              strokeColor: "transparent"
              fillGradient: RadialGradient {
                centerX: (root.tx + 1) / 2 * root.cardW
                centerY: (root.ty + 1) / 2 * root.cardH
                focalX: centerX
                focalY: centerY
                centerRadius: root.cardW * 0.5
                focalRadius: 0
                GradientStop {
                  position: 0
                  color: Qt.rgba(1, 1, 1, 0.2)
                }
                GradientStop {
                  position: 1
                  color: Qt.rgba(1, 1, 1, 0)
                }
              }
              PathPolyline {
                path: root.innerPoly
              }
            }
          }

          // Marks whichever wallpaper is actually on the desktop.
          Rectangle {
            visible: card.isCurrent && Skin.neon
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 70
            anchors.bottomMargin: 14
            width: liveText.implicitWidth + 14
            height: 18
            color: "#000000"
            border.width: 1
            border.color: card.live

            Text {
              renderType: Theme.textRender
              id: liveText
              anchors.centerIn: parent
              text: "● LIVE"
              color: card.live
              font.family: Theme.monoFamily
              font.pixelSize: 10
              font.letterSpacing: 1.5
            }
          }
          Rectangle {
            visible: card.isCurrent && !Skin.neon
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 76
            anchors.bottomMargin: 16
            width: 9
            height: 9
            radius: 4.5
            color: Theme.accent
            border.width: 2
            border.color: Qt.rgba(0, 0, 0, 0.4)
          }
        }
      }

      // The front card's own input: tilt, peek, and click to apply. Kept
      // outside the cards so the tilt can't feed back into the pointer maths.
      MouseArea {
        anchors.fill: parent
        z: 100
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onPositionChanged: mouse => {
          root.hovering = true;
          root.tx = Math.max(-1, Math.min(1, mouse.x / width * 2 - 1));
          root.ty = Math.max(-1, Math.min(1, mouse.y / height * 2 - 1));
          if (!root.peeking && !peekTimer.running)
            peekTimer.start();
        }
        onExited: root.endHover()
        onClicked: root.applySelected()
        onWheel: wheel => root.step(wheel.angleDelta.y > 0 ? -1 : 1)
      }
    }

    // ---------------------------------------------------------- the palette
    // Five dots that drop out from under the card, one after another, each
    // time the front card changes.
    Row {
      anchors.horizontalCenter: deck.horizontalCenter
      anchors.top: deck.bottom
      anchors.topMargin: Skin.neon ? 64 : 28
      spacing: Skin.neon ? 22 : 10

      Repeater {
        model: 5

        delegate: Rectangle {
          id: dot

          required property int index

          property real drop: -16
          property real grow: 0.4

          width: Skin.neon ? 22 : 14
          height: Skin.neon ? 12 : 14
          radius: Skin.neon ? 0 : 7
          opacity: 0
          border.width: Skin.neon ? 1 : 1.5
          border.color: Skin.neon ? root.alpha(root.selInfo, 0.35) : Qt.rgba(1, 1, 1, 0.22)

          // Neon: each swatch carries its hex code.
          Text {
            renderType: Theme.textRender
            visible: Skin.neon
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height + 6
            text: dot.color.toString().toUpperCase().slice(1)
            color: Theme.fgDim
            font.family: Theme.monoFamily
            font.pixelSize: 9
          }

          scale: grow * (dotHover.containsMouse ? 1.35 : 1)
          transform: Translate {
            y: dot.drop
          }

          Behavior on scale {
            NumberAnimation {
              duration: 220
              easing.type: Easing.OutBack
            }
          }

          SequentialAnimation {
            id: land

            NumberAnimation {
              target: dot
              property: "opacity"
              to: 0
              duration: 90
            }
            ScriptAction {
              script: {
                dot.color = root.selPalette[dot.index] ?? "transparent";
                dot.drop = -16;
                dot.grow = 0.4;
              }
            }
            PauseAnimation {
              duration: 120 + dot.index * 55
            }
            ParallelAnimation {
              NumberAnimation {
                target: dot
                property: "opacity"
                to: dot.index < root.selPalette.length ? 1 : 0
                duration: 400
              }
              NumberAnimation {
                target: dot
                property: "drop"
                to: 0
                duration: 650
                easing.type: Easing.OutBack
              }
              NumberAnimation {
                target: dot
                property: "grow"
                to: 1
                duration: 650
                easing.type: Easing.OutBack
              }
            }
          }

          Connections {
            target: root
            function onSelPaletteChanged() {
              land.restart();
            }
            function onOpenedChanged() {
              if (root.opened)
                land.restart();
            }
          }

          MouseArea {
            id: dotHover
            anchors.fill: parent
            hoverEnabled: true
          }
        }
      }
    }

    // Glass: whether the front card is in the Neon skin's set, and the key.
    Text {
      renderType: Theme.textRender
      visible: !Skin.neon && root.count > 0 && root.opened
      anchors.horizontalCenter: deck.horizontalCenter
      anchors.top: deck.bottom
      anchors.topMargin: 66
      text: Wallpaper.isNeon(root.selectedPath) ? "In the Neon set  ·  N removes it" : "N adds it to the Neon set"
      color: Wallpaper.isNeon(root.selectedPath) ? Theme.accent : Theme.fgDim
      font.family: Theme.textFamily
      font.pixelSize: Theme.smallSize
    }

    // ------------------------------------------------------------ neon HUD
    // Corner brackets that lock onto the front card each time it changes.
    Item {
      id: brackets
      visible: Skin.neon && root.count > 0
      anchors.centerIn: deck
      anchors.verticalCenterOffset: deck.anchors.verticalCenterOffset
      width: root.cardW + 56
      height: root.cardH + 40

      property real snap: 1
      scale: snap
      SequentialAnimation {
        id: lockOn
        NumberAnimation {
          target: brackets
          property: "snap"
          to: 1.08
          duration: 0
        }
        NumberAnimation {
          target: brackets
          property: "snap"
          to: 1
          duration: 420
          easing.type: Easing.OutExpo
        }
      }
      Connections {
        target: root
        function onSelectedChanged() {
          lockOn.restart();
        }
      }

      Repeater {
        model: [[0, 0, 1, 1], [1, 0, -1, 1], [0, 1, 1, -1], [1, 1, -1, -1]]
        delegate: Item {
          required property var modelData
          x: modelData[0] * (brackets.width - 22)
          y: modelData[1] * (brackets.height - 22)
          width: 22
          height: 22
          Rectangle {
            x: parent.modelData[2] > 0 ? 0 : 20
            width: 2
            height: 22
            color: root.selInfo
          }
          Rectangle {
            y: parent.modelData[3] > 0 ? 0 : 20
            width: 22
            height: 2
            color: root.selInfo
          }
        }
      }
    }

    // Above the deck: what this is and where you are in it.
    Row {
      visible: Skin.neon && root.count > 0
      anchors.horizontalCenter: deck.horizontalCenter
      anchors.bottom: deck.top
      anchors.bottomMargin: 46
      spacing: 14

      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        height: 10
        color: Theme.neonHazard
        // Hazard stripes: black bars across the yellow.
        Row {
          anchors.fill: parent
          spacing: 4
          clip: true
          Repeater {
            model: 6
            Rectangle {
              y: -4
              width: 3
              height: 18
              rotation: 35
              color: "#05060d"
            }
          }
        }
      }
      Text {
        renderType: Theme.textRender
        anchors.verticalCenter: parent.verticalCenter
        text: Wallpaper.neonFiles.length === 0 ? "NEON SET EMPTY // SHOWING ALL" : "WALLPAPER // NEON SET"
        color: Theme.neonHazard
        font.family: Theme.monoFamily
        font.pixelSize: 12
        font.letterSpacing: 3
      }
      Text {
        renderType: Theme.textRender
        anchors.verticalCenter: parent.verticalCenter
        text: String(root.selected + 1).padStart(2, "0") + " / " + String(root.count).padStart(2, "0")
        color: root.selInfo
        font.family: Theme.monoFamily
        font.pixelSize: 12
        font.letterSpacing: 2
      }
    }

    // Below the deck: the file's name, in the bar's glitch type.
    Item {
      visible: Skin.neon && root.count > 0
      anchors.horizontalCenter: deck.horizontalCenter
      anchors.top: deck.bottom
      anchors.topMargin: 26
      width: nameText.implicitWidth
      height: nameText.implicitHeight

      readonly property string name: {
        const base = root.selectedPath.split("/").pop() ?? "";
        // Drop the extension and any resolution tag ("-1920x1080").
        return base.replace(/\.[^.]+$/, "").replace(/[-_. ]*\d{3,5}x\d{3,5}/i, "").replace(/[-_.]+/g, " ").trim().toUpperCase();
      }

      Text {
        renderType: Theme.textRender
        x: -2
        text: parent.name
        color: root.selLive
        opacity: 0.8
        font: nameText.font
      }
      Text {
        renderType: Theme.textRender
        x: 2
        text: parent.name
        color: root.selInfo
        opacity: 0.8
        font: nameText.font
      }
      Text {
        renderType: Theme.textRender
        id: nameText
        text: parent.name
        color: Theme.fg
        font.family: Theme.textFamily
        font.pixelSize: 22
        font.weight: Font.Bold
        font.letterSpacing: 2
      }
    }

    // Keys, at the bottom of the screen.
    Text {
      renderType: Theme.textRender
      visible: Skin.neon && root.count > 0
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 48
      text: "←→ BROWSE  ·  ↵ APPLY  ·  N " + (Wallpaper.isNeon(root.selectedPath) ? "REMOVE FROM" : "ADD TO") + " NEON SET  ·  ESC CLOSE"
      color: Theme.fgDim
      font.family: Theme.monoFamily
      font.pixelSize: 11
      font.letterSpacing: 2
    }

    PickerStyleButton {
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Theme.barHeight + 18
      anchors.rightMargin: 24
    }

    // Shown only until the first scan lands.
    Text {
      renderType: Theme.textRender
      anchors.centerIn: deck
      visible: root.count === 0
      text: Wallpaper.scanning ? "Preparing previews…" : "No images in " + Wallpaper.folder
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      color: "white"
    }
  }

  PickerMorph {
    id: morph
    anchors.fill: parent
  }
}
