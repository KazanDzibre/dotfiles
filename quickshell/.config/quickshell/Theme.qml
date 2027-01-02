// Theme.qml — every colour and measurement the bar uses, in one place.
//
// Colours are driven live by pywal: when the wallpaper changes, pywal rewrites
// ~/.cache/wal/colors.json, the FileView below notices, and the whole bar
// recolours itself without a restart.
//
// There are two modes, and *both* are derived from that same pywal palette
// rather than from a hardcoded light scheme. pywal only ever produces a dark
// palette, so light mode reuses its hues and rebuilds the lightness: the
// wallpaper's foreground becomes a near-white ground, its background becomes
// the ink, and the accent is darkened until it reads on a pale surface.
// Everything else in the file is expressed relative to base/fg/accent, so the
// two modes fall out of four definitions.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
  id: root

  // ------------------------------------------------------------------- mode
  property string mode: "dark"
  // The Neon skin is always dark: its glow means nothing on a pale ground.
  // So is Mist: pale fog over pale snow would leave nothing to read against.
  // Cream is paper, so it is always light. The Dynamic island goes by its colour.
  readonly property bool isLight: Skin.creamy || (mode === "light" && !Skin.neon && !Skin.mist && !Skin.island)

  function toggleMode() {
    if (Skin.cream || Skin.island)
      return;
    root.mode = root.isLight ? "dark" : "light";
    modeFile.setText(root.mode);
  }

  // Remembered across restarts.
  FileView {
    id: modeFile
    path: Quickshell.cachePath("theme-mode")

    onLoaded: {
      const saved = text().trim();
      if (saved === "light" || saved === "dark")
        root.mode = saved;
    }
    // First run: create it with the default, so this doesn't warn every start.
    // Deferred, because writing from inside the failed read's own handler makes
    // FileView complain about a dropped operation.
    onLoadFailed: Qt.callLater(() => modeFile.setText(root.mode))
  }

  // ------------------------------------------------------------- pywal feed
  property var wal: null
  readonly property bool hasWal: wal !== null && wal.colors !== undefined

  FileView {
    path: Quickshell.env("HOME") + "/.cache/wal/colors.json"
    watchChanges: true

    onFileChanged: reload()
    onLoaded: {
      try {
        root.wal = JSON.parse(text());
      } catch (e) {
        root.wal = null;
      }
    }
    onLoadFailed: root.wal = null
  }

  function walColor(key, fallback) {
    return root.hasWal && root.wal.colors[key] ? root.wal.colors[key] : fallback;
  }

  // ------------------------------------------------------- raw wallpaper tones
  // Fallbacks are Catppuccin Mocha, so the bar still looks deliberate if pywal
  // has never run.
  property color walBg: hasWal && wal.special ? wal.special.background : "#11111b"
  property color walFg: hasWal && wal.special ? wal.special.foreground : "#cdd6f4"
  property color walDim: walColor("color8", "#6c7086")

  property color c1: walColor("color1", "#f38ba8")
  property color c2: walColor("color2", "#a6e3a1")
  property color c3: walColor("color3", "#f9e2af")
  property color c4: walColor("color4", "#89b4fa")
  property color c5: walColor("color5", "#cba6f7")
  property color c6: walColor("color6", "#94e2d5")

  // A new wallpaper changes these; everything the shell derives from them
  // (accent, text, glass, highlights) follows, so the palette glides to the
  // new colours instead of snapping.
  Behavior on walBg {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on walFg {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on walDim {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on c1 {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on c2 {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on c3 {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on c4 {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on c5 {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }
  Behavior on c6 {
    ColorAnimation {
      duration: root.paletteMs
      easing.type: Easing.InOutQuad
    }
  }

  readonly property int paletteMs: motionAmbient

  // Pick the liveliest colour in the palette. pywal often produces six muddy
  // near-greys, so we score on saturation weighted by brightness.
  readonly property color accentRaw: {
    const ramp = [c1, c2, c3, c4, c5, c6];
    let best = c4;
    let bestScore = -1;
    for (const c of ramp) {
      const score = c.hsvSaturation * (0.4 + c.hsvValue);
      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }
    return best;
  }

  // A fully desaturated colour reports hue -1, which would break Qt.hsva.
  readonly property real accentHue: Math.max(0, accentRaw.hsvHue)
  readonly property real bgHue: Math.max(0, walBg.hslHue)
  readonly property real fgHue: Math.max(0, walFg.hslHue)

  // ------------------------------------------------------------ neon skin
  // The Neon skin (Skin.qml) has two signal colours, taken from the wallpaper
  // and pushed to full neon: `neonInfo` (its most vivid colour) for anything
  // informational, `neonLive` (the next vivid colour of a clearly different
  // hue, else the opposite hue) for what is live or now. The hazard yellow is
  // fixed, so "act on this" always reads the same. A grey wallpaper gets the
  // original cyan and magenta. theme-sync runs the same rule for the terminal,
  // prompt, window borders and btop.
  readonly property var neonPairNow: neonPair([c1, c2, c3, c4, c5, c6])
  readonly property color neonInfo: neonPairNow[0]
  readonly property color neonLive: neonPairNow[1]
  readonly property color neonHazard: "#f7e94a"
  readonly property color neonInk: "#05060d"

  // [info, live] for a list of colours (hex strings or colors).
  function neonPair(list) {
    const cs = (list ?? []).map(x => Qt.color(x)).filter(c => c.hsvSaturation >= 0.22 && c.hsvValue >= 0.18);
    if (cs.length === 0)
      return [Qt.color("#3ef2ff"), Qt.color("#ff2bd6")];
    const score = c => c.hsvSaturation * (0.4 + c.hsvValue);
    cs.sort((a, b) => score(b) - score(a));
    const h1 = Math.max(0, cs[0].hsvHue);
    const apart = c => {
      const d = Math.abs(Math.max(0, c.hsvHue) - h1);
      return Math.min(d, 1 - d) >= 0.15;
    };
    const second = cs.find(apart);
    const h2 = second ? Math.max(0, second.hsvHue) : (h1 + 0.5) % 1;
    return [root.neonize(h1), root.neonize(h2)];
  }

  // A hue at neon strength. Blues and violets are lifted a little in
  // saturation's place, or they sink into the black.
  function neonize(h) {
    const deep = h > 0.55 && h < 0.8;
    return Qt.hsva(h, deep ? 0.72 : 0.82, 1.0, 1.0);
  }

  // ------------------------------------------------------------ mist skin
  // The Mist skin takes the wallpaper's own dark for its fog, held deep enough
  // for light text whatever pywal found, and one quiet accent: the warmest
  // colour in the palette if it has one (alpenglow on a blue mountain), else
  // the liveliest, softened. theme-sync runs the same rule (mist_accent).
  readonly property color mistDeep: Qt.hsla(bgHue, Math.min(0.5, walBg.hslSaturation), Math.max(0.055, Math.min(0.1, walBg.hslLightness)), 1.0)
  readonly property color mistAccent: {
    const warm = [c1, c2, c3, c4, c5, c6].filter(c => c.hsvSaturation >= 0.18 && c.hsvValue >= 0.25 && (c.hsvHue <= 0.14 || c.hsvHue >= 0.95));
    const score = c => c.hsvSaturation * (0.4 + c.hsvValue);
    const pick = warm.length > 0 ? warm.reduce((a, b) => score(b) > score(a) ? b : a) : accentRaw;
    return Qt.hsva(Math.max(0, pick.hsvHue), Math.max(0.22, Math.min(0.42, pick.hsvSaturation)), 0.95, 1.0);
  }
  readonly property color fog: Qt.rgba(mistDeep.r, mistDeep.g, mistDeep.b, 0.9)

  // ----------------------------------------------------------- cream skin
  // Paper and warm ink, the same on every wallpaper; only the accent follows
  // it (light mode's, dark enough to read here). creamLine is the thickness of
  // the line along the top of the screen, creamTab how far down the bar's tabs
  // hang from it (CreamTab.qml).
  readonly property color cream: "#f7f0e1"
  readonly property color creamInk: "#2a231a"
  // A whole number of pixels at the laptop's 1.2 scale when frosted, where the
  // line and what hangs from it meet edge to edge instead of overlapping.
  // The Dynamic island has it only with its border off: with the border on, the
  // pill hangs from the screen edge itself.
  readonly property int creamLine: Skin.island && Skin.islandBorder ? 0 : Skin.frosted ? 5 : 4
  // Frosted: how much of the cream is left, on the bar and (more, for reading)
  // on panels and cards. Above 0.5, where the island's blur starts. The inks
  // and accent below are deeper too, as a dark wallpaper greys the cream.
  readonly property real creamBar: Skin.frosted ? 0.62 : 1
  readonly property real creamPanel: Skin.frosted ? 0.8 : 1
  readonly property int creamTab: 32

  // --------------------------------------------------- dynamic island skin
  // The island's own black, or cream, for everything: the panels are part of it.
  readonly property color islandBody: Skin.creamy ? cream : "#050403"
  // How far under the screen's top edge something hangs that is apart from it.
  readonly property int dropTop: 39
  // Where the contents start when the island itself grows round them, just
  // inside the pill's bottom edge.
  readonly property int growTop: 30
  // The centre island: how tall it is at rest, and where its top edge sits.
  // In the Dynamic island skin it is centred in what shows of the tab, which
  // runs from the screen edge to its border (2px, TabRim); elsewhere in the bar.
  readonly property int pillHeight: 28
  readonly property int pillTop: Math.round(((Skin.island ? creamTab - (Skin.islandBorder ? 2 : 0) : barHeight) - pillHeight) / 2)

  // ----------------------------------------------------------- the four roots
  readonly property color base: Skin.creamy ? cream : Skin.island ? islandBody : Skin.neon ? neonInk : Skin.mist ? mistDeep : isLight ? Qt.hsla(fgHue, Math.min(0.30, walFg.hslSaturation), 0.955, 1.0) : walBg

  readonly property color fg: Skin.creamy ? creamInk : Skin.island ? "#f4efe2" : Skin.neon ? Qt.tint("#eef2f5", Qt.rgba(neonInfo.r, neonInfo.g, neonInfo.b, 0.14)) : Skin.mist ? Qt.tint(walFg, Qt.rgba(1, 1, 1, 0.72)) : isLight ? Qt.hsla(bgHue, Math.min(0.45, walBg.hslSaturation + 0.12), 0.12, 1.0) : Qt.tint(walFg, Qt.rgba(1, 1, 1, 0.45))

  readonly property color fgDim: Skin.frosted ? "#463d31" : Skin.creamy ? "#6f6454" : Skin.island ? "#a8a297" : Skin.neon ? Qt.tint("#8a99a3", Qt.rgba(neonInfo.r, neonInfo.g, neonInfo.b, 0.22)) : Skin.mist ? Qt.tint(fg, Qt.rgba(mistDeep.r, mistDeep.g, mistDeep.b, 0.34)) : isLight ? Qt.hsla(bgHue, Math.min(0.22, walBg.hslSaturation), 0.36, 1.0) : Qt.tint(walFg, Qt.rgba(1, 1, 1, 0.35))

  // Dark mode forces the accent bright enough to read on near-black; light mode
  // forces it dark enough to read on near-white. Same hue either way.
  readonly property color accent: Skin.frosted ? Qt.hsva(accentHue, Math.max(0.45, Math.min(1.0, accentRaw.hsvSaturation * 1.25)), 0.42, 1.0) : Skin.neon ? neonInfo : Skin.mist ? mistAccent : isLight ? Qt.hsva(accentHue, Math.max(0.45, Math.min(1.0, accentRaw.hsvSaturation * 1.25)), Math.min(0.60, Math.max(0.34, accentRaw.hsvValue)), 1.0) : Qt.hsva(accentHue, Math.min(1.0, accentRaw.hsvSaturation * 1.15), Math.max(0.78, accentRaw.hsvValue), 1.0)

  // ---------------------------------------------------------- derived tones
  // All relative to the four above, so they follow the mode automatically.
  // The pills and panels are liquid glass: a thin tint of the base over
  // Hyprland's blur of the wallpaper, with GlassSheen's light on top. (The
  // Dynamic Island doesn't use this; it stays solid black.)
  // Light glass is a thin frost, not milk: the wallpaper's colour has to come
  // through or it reads as plastic. Panels carry paragraphs of dark text, so
  // they frost a little more than the bar's pills (glassPanel).
  readonly property color island: Skin.island ? islandBody : Skin.neon ? Qt.rgba(0.02, 0.024, 0.05, 0.86) : Qt.rgba(base.r, base.g, base.b, isLight ? 0.26 : 0.36)
  readonly property color glassPanel: Skin.island ? islandBody : Skin.cream ? Qt.rgba(cream.r, cream.g, cream.b, creamPanel) : Skin.neon ? island : Skin.mist ? fog : Qt.rgba(base.r, base.g, base.b, isLight ? 0.2 : 0.36)
  // Light mode: tiles and hovers are brighter panes of glass on the frost
  // (white), not grey ink, which turned a panel full of tiles into a solid slab.
  readonly property color raised: Skin.creamy ? Qt.rgba(fg.r, fg.g, fg.b, 0.07) : isLight ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(fg.r, fg.g, fg.b, Skin.mist ? 0.08 : 0.13)
  readonly property color hover: Skin.creamy ? Qt.rgba(fg.r, fg.g, fg.b, 0.12) : isLight ? Qt.rgba(1, 1, 1, 0.52) : Qt.rgba(fg.r, fg.g, fg.b, 0.16)
  // In a panel: a tile, a row under the pointer, the row in use, and the line
  // between two parts. The Dynamic island does without boxes: colour and ticks.
  readonly property color tile: Skin.island ? "transparent" : raised
  readonly property color rowHover: Skin.island ? Qt.rgba(fg.r, fg.g, fg.b, 0.07) : hover
  readonly property color picked: Skin.island ? "transparent" : accentSoft
  readonly property color rule: Skin.island ? "transparent" : border
  readonly property color border: Qt.rgba(fg.r, fg.g, fg.b, isLight ? 0.13 : 0.09)
  readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, isLight ? 0.16 : 0.20)

  // Status colours are fixed per mode — a low battery has to read as "low"
  // whatever the wallpaper is doing — but the pastels that work on black are
  // invisible on white, so each has a darker twin.
  readonly property color good: Skin.frosted ? "#17501b" : Skin.neon ? "#7dffb2" : isLight ? "#2e7d32" : "#a6e3a1"
  readonly property color warn: Skin.frosted ? "#6e3e00" : Skin.neon ? neonHazard : isLight ? "#a35c00" : "#f9e2af"
  readonly property color crit: Skin.frosted ? "#961a1a" : Skin.neon ? "#ff3d5a" : isLight ? "#c62828" : "#f38ba8"

  // ------------------------------------------------------------- dimensions
  // The display is 1920x1200 at scale 1.5, so only 1280x800 logical pixels.
  // Everything here is deliberately compact.
  readonly property int barHeight: 34
  readonly property int islandHeight: 26
  readonly property int gap: 6          // between islands
  readonly property int margin: 4       // island -> screen edge
  readonly property int padding: 10     // island edge -> content
  readonly property int spacing: 8      // between items inside an island

  // Words are Inter, like the rest of the desktop (fontconfig package);
  // icons are Material Symbols Rounded (Icons.qml, installed by
  // bootstrap/install-icon-font.sh); the clock skins and code keep the
  // monospace. Numbers in Inter use tabular digits
  // (`font.features: Theme.tabular`) so counters and percentages don't jiggle.
  // Mist wears Outfit. The Neon skin swaps all three
  // (bootstrap/install-skin-fonts.sh); Sharp
  // has the same codepoints as Rounded, so Icons.qml serves both.
  readonly property string textFamily: Skin.neon ? "Chakra Petch" : Skin.mist ? "Outfit" : "Inter"
  readonly property string iconFamily: Skin.neon ? "Material Symbols Sharp" : "Material Symbols Rounded"
  readonly property string monoFamily: Skin.neon ? "Share Tech Mono" : Skin.mist ? "JetBrainsMono Nerd Font Mono" : "FantasqueSansM Nerd Font"
  readonly property var tabular: ({ "tnum": 1 })
  // How text is drawn, set on every Text in the shell. Neon wants hard,
  // hinted glyphs snapped to the pixel grid (the font's own hinting, through
  // fontconfig); Glass keeps Qt's smooth scalable text, which glides when a
  // pill or the island scales.
  readonly property int textRender: Skin.neon ? Text.NativeRendering : Text.QtRendering
  // Older name, kept for anything that still asks for it: the icon font.
  readonly property string fontFamily: iconFamily
  readonly property int fontSize: 13
  readonly property int iconSize: 14
  readonly property int smallSize: 11

  // A corner radius for the current skin: as given in Glass, nearly square in
  // Neon. Surfaces with their own Neon shape (Island, MorphPanel,
  // NeonSurface) don't need it; tiles, buttons and bars inside them do.
  function corner(r) {
    return Skin.neon ? Math.min(r, 2) : r;
  }

  readonly property int animFast: 140
  // The motion scale: the speeds the shell's animations are measured in.
  readonly property int motionTap: 90
  readonly property int motionQuick: 160
  readonly property int motionBase: 280
  readonly property int motionMorph: 520
  // Glows, backdrops and the palette: slow enough to never draw the eye.
  readonly property int motionAmbient: 900
  readonly property int animSlow: 260
}
