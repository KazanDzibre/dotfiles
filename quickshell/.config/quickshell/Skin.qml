pragma Singleton

// Skin.qml — which whole look the shell wears. A skin is more than colours:
// fonts, the pills' shape, glow and accents all follow it (Theme.qml reads
// it, Island.qml and DynamicIsland.qml draw from it). Picked from the
// palette button at the right end of the bar (SkinPicker.qml), remembered across restarts.
//
//   glass  the original: liquid glass pills, Inter, colours from the wallpaper
//   neon   cyberpunk: cut corners, neon glow, Chakra Petch, hazard accents
//   mist   open air: no pills or borders, text on the wallpaper, panels of fog
//   cream  paper: a cream line along the top edge that everything hangs from
//   island Dynamic island: no bar, one pill hanging from the top edge
//          holding the workspaces, clock and status, and whatever is
//          live beside them. Black, or Cream's own cream
//
// Cream comes in two finishes, solid or frosted (see-through, blurred behind).
//
// From a shell: qs ipc call skin set neon | qs ipc call skin next
//               qs ipc call skin finish frosted | solid
//               qs ipc call skin islandColor black | cream
//               qs ipc call skin islandBorder on | off | toggle
// The fonts: bootstrap/install-skin-fonts.sh (missing ones fall back to Inter).
//
// The choice lives in ~/.cache/skin, outside Quickshell, so the rest of the
// desktop can follow it: on every switch `theme-sync skin` re-themes the
// terminals, the prompt, the window borders and btop.

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
  id: root

  readonly property var skins: [
    {
      id: "glass",
      name: "Glass",
      blurb: "Liquid glass pills, Inter, colours from the wallpaper"
    },
    {
      id: "neon",
      name: "Neon",
      blurb: "Cut corners, neon glow, Chakra Petch, hazard accents"
    },
    {
      id: "mist",
      name: "Mist",
      blurb: "No pills or borders: text on the wallpaper, panels of soft fog"
    },
    {
      id: "cream",
      name: "Cream",
      blurb: "A cream line along the top that the bar and its panels grow out of"
    },
    {
      id: "island",
      name: "Dynamic island",
      blurb: "One pill hanging from the top edge, with everything in it"
    }
  ]

  property string skin: "glass"
  readonly property bool neon: root.skin === "neon"
  readonly property bool mist: root.skin === "mist"
  readonly property bool cream: root.skin === "cream"
  readonly property bool island: root.skin === "island"
  // Everything that hangs from a line along the top edge (CreamTab.qml).
  readonly property bool hanging: root.cream || root.island
  // Cream paper and dark ink: Cream itself, or the Dynamic island wearing it.
  readonly property bool creamy: root.cream || (root.island && root.islandColor === "cream")

  // The Dynamic island's colour, remembered on its own like Cream's finish.
  property string islandColor: "black"

  function setIslandColor(id) {
    if ((id !== "black" && id !== "cream") || id === root.islandColor)
      return;
    root.islandColor = id;
    islandColorFile.setText(id);
  }

  FileView {
    id: islandColorFile
    path: Quickshell.cachePath("island-color")

    onLoaded: {
      const saved = text().trim();
      if (saved === "black" || saved === "cream")
        root.islandColor = saved;
    }
    onLoadFailed: Qt.callLater(() => islandColorFile.setText(root.islandColor))
  }

  // The Dynamic island's border: the fine line round the pill, with its trails
  // along the screen's edge (TabRim in DynamicIsland.qml). Off, the pill hangs
  // from a line along the top of the screen instead, as in Cream.
  property bool islandBorder: true

  function setIslandBorder(on) {
    if (on === root.islandBorder)
      return;
    root.islandBorder = on;
    islandBorderFile.setText(on ? "on" : "off");
  }

  FileView {
    id: islandBorderFile
    path: Quickshell.cachePath("island-border")

    onLoaded: {
      const saved = text().trim();
      if (saved === "on" || saved === "off")
        root.islandBorder = saved === "on";
    }
    onLoadFailed: Qt.callLater(() => islandBorderFile.setText(root.islandBorder ? "on" : "off"))
  }

  // Dynamic island: how wide the pill is at rest on each screen, by name. Set by
  // DynamicIsland.qml; with what sits beside it. What grows out of it is at least that wide.
  property var homeWidths: ({})

  function setHomeWidth(screenName, w) {
    if (root.homeWidths[screenName] === w)
      return;
    const all = Object.assign({}, root.homeWidths);
    all[screenName] = w;
    root.homeWidths = all;
  }

  // Dynamic island: what has grown out of the pill on each screen, by name: a
  // panel (MorphPanel.qml) or a workspace's preview (WorkspacePreview.qml). They
  // only hold the contents; the island itself grows round them, to their
  // shapeWidth and shapeHeight (DynamicIsland.qml).
  property var grown: ({})

  function setGrown(screenName, item) {
    if ((root.grown[screenName] ?? null) === item)
      return;
    const all = Object.assign({}, root.grown);
    all[screenName] = item;
    root.grown = all;
  }
  // Only if it is still the one: another may have taken over.
  function endGrown(screenName, item) {
    if (root.grown[screenName] === item)
      root.setGrown(screenName, null);
  }

  // Cream's finish, remembered on its own so it survives trying other skins.
  property string finish: "solid"
  readonly property bool frosted: root.cream && root.finish === "frosted"

  function setFinish(id) {
    if ((id !== "solid" && id !== "frosted") || id === root.finish)
      return;
    root.finish = id;
    finishFile.setText(id);
  }

  FileView {
    id: finishFile
    path: Quickshell.cachePath("cream-finish")

    onLoaded: {
      const saved = text().trim();
      if (saved === "solid" || saved === "frosted")
        root.finish = saved;
    }
    onLoadFailed: Qt.callLater(() => finishFile.setText(root.finish))
  }

  // How far the tabs have grown out of the line, 0 to 1 (CreamTab.qml).
  property real drop: root.hanging ? 1 : 0
  Behavior on drop {
    NumberAnimation {
      duration: 620
      easing.type: Easing.BezierSpline
      easing.bezierCurve: [0.34, 1.32, 0.5, 1, 1, 1]
    }
  }
  readonly property string name: (root.skins.find(s => s.id === root.skin) ?? root.skins[0]).name

  // True for a moment after a switch: the bar's pills glitch while it is.
  property bool glitching: false

  function set(id) {
    if (!root.skins.some(s => s.id === id) || id === root.skin)
      return;
    root.skin = id;
    file.setText(id);
    // A beat later, so the file is written before theme-sync reads it.
    Quickshell.execDetached(["sh", "-c", "sleep 0.3; exec \"$HOME/.local/bin/theme-sync\" skin"]);
    // Mist is the calm one: it just appears. Cream grows out of its line, and
    // the Dynamic island's pill out of the island.
    root.glitching = id !== "mist" && id !== "cream" && id !== "island";
    glitchEnd.restart();
  }

  function next() {
    const i = root.skins.findIndex(s => s.id === root.skin);
    root.set(root.skins[(i + 1) % root.skins.length].id);
  }

  Timer {
    id: glitchEnd
    interval: 420
    onTriggered: root.glitching = false
  }

  FileView {
    id: file
    path: Quickshell.env("HOME") + "/.cache/skin"

    onLoaded: {
      const saved = text().trim();
      if (root.skins.some(s => s.id === saved))
        root.skin = saved;
    }
    onLoadFailed: Qt.callLater(() => file.setText(root.skin))
  }

  IpcHandler {
    target: "skin"

    function set(id: string): void {
      root.set(id);
    }
    function next(): void {
      root.next();
    }
    function finish(id: string): void {
      root.setFinish(id);
    }
    function islandColor(id: string): void {
      root.setIslandColor(id);
    }
    function islandBorder(state: string): void {
      if (state === "toggle")
        root.setIslandBorder(!root.islandBorder);
      else if (state === "on" || state === "off")
        root.setIslandBorder(state === "on");
    }
    function get(): string {
      return root.skin;
    }
  }
}
