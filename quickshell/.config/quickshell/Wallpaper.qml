// Wallpaper.qml — a thin wrapper around waypaper.
//
// waypaper stays the source of truth: it owns the backend (hyprpaper here) and
// its post_command runs `wal -i`, which rewrites ~/.cache/wal/colors.json and
// therefore re-themes this whole bar. So setting a wallpaper from here recolours
// everything for free — see Theme.qml.
//
// The wallpapers themselves are 4-megapixel PNGs several megabytes each, and
// decoding twenty of those on demand takes seconds. So a scan pass shells out to
// ImageMagick once to build a cache of 720px JPEGs, and the UI only ever loads
// those. The cache persists, so it is only paid for once per image.
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower
import QtQuick

Singleton {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string configPath: home + "/.config/waypaper/config.ini"
  readonly property string cacheDir: home + "/.cache/quickshell/wallpaper-thumbs"

  property string folder: home + "/Nuketown/Wallpapers"
  // First frames of the video wallpapers: what hyprpaper, pywal and the reveal
  // animation see, since none of them can read a video.
  readonly property string framesDir: home + "/.cache/quickshell/video-frames"

  property var files: []           // absolute source paths, sorted by name

  // ------------------------------------------------------- skin categories
  // Wallpapers that suit the Neon skin live in a `neon` folder inside the
  // wallpaper folder. Glass shows every wallpaper, that folder's included;
  // Neon shows only that folder (or everything, while it is still empty).
  // The picker's N key moves the selected wallpaper in or out of it.
  readonly property string neonFolder: folder + "/neon"
  readonly property var neonFiles: files.filter(f => root.isNeon(f))
  // What the picker deals out for the current skin.
  readonly property var deck: Skin.neon && neonFiles.length > 0 ? neonFiles : files

  function isNeon(path) {
    return path.startsWith(root.neonFolder + "/");
  }

  // Into the neon folder, or back out of it. Never overwrites: a name that is
  // already taken at the other end is left where it is. If it is the
  // wallpaper on screen, waypaper's config (and the live video, if it is one)
  // follow it to the new path.
  function toggleNeon(path) {
    if (path.length === 0 || mover.running)
      return;
    const dest = root.isNeon(path) ? root.folder : root.neonFolder;
    mover.command = ["sh", "-c", root.moveScript, "sh", path, dest, root.configPath, root.home];
    mover.moved = dest + "/" + root.baseName(path);
    mover.from = path;
    mover.running = true;
  }

  readonly property string moveScript: [
    'SRC="$1"; DEST="$2"; CONF="$3"; HOME_DIR="$4"',
    'mkdir -p "$DEST" || exit 1',
    'NEW="$DEST/$(basename "$SRC")"',
    '[ -e "$NEW" ] && exit 2',
    'mv -n "$SRC" "$NEW" || exit 1',
    // waypaper writes the path with ~ for home; match either form.
    'TILDE_SRC="~${SRC#$HOME_DIR}"; TILDE_NEW="~${NEW#$HOME_DIR}"',
    'if [ -f "$CONF" ]; then',
    '  python3 - "$CONF" "$SRC" "$TILDE_SRC" "$NEW" "$TILDE_NEW" <<"PY"',
    'import sys, re',
    'conf, src, tsrc, new, tnew = sys.argv[1:]',
    'text = open(conf).read()',
    'out = re.sub(r"^(\\s*wallpaper\\s*=\\s*)(.+?)\\s*$", lambda m: m.group(1) + (tnew if m.group(2) == tsrc else new if m.group(2) == src else m.group(2)), text, count=1, flags=re.M)',
    'if out != text: open(conf, "w").write(out)',
    'PY',
    'fi'
  ].join("\n")

  Process {
    id: mover
    property string moved: ""
    property string from: ""
    onExited: code => {
      if (code === 0 && root.liveVideo === mover.from)
        root.setLive(mover.moved);
      root.rescan();
    }
  }
  property var thumbs: ({})        // source path -> path to load for display
  property var palettes: ({})      // source path -> [hex, ...] dark to light
  property string current: ""      // the one waypaper currently has applied
  property bool applying: false
  property bool scanning: false

  // ------------------------------------------------------------- parallax
  // The wallpaper slides a little with the workspace (ParallaxWallpaper.qml):
  // one step per workspace, at most `parallaxSteps` steps, so it never runs out
  // of picture. On by default; the switch is on the control center's
  // wallpaper card, and the choice is remembered.
  property bool parallax: true
  readonly property real parallaxStep: 36
  readonly property int parallaxSteps: 4

  FileView {
    id: parallaxFile
    path: Quickshell.cachePath("parallax.json")

    onLoaded: {
      try {
        root.parallax = JSON.parse(text()).enabled !== false;
      } catch (e) {
        root.parallax = true;
      }
    }
    onLoadFailed: Qt.callLater(() => parallaxFile.setText(JSON.stringify({
          enabled: true
        })))
  }

  function setParallax(on) {
    root.parallax = on;
    parallaxFile.setText(JSON.stringify({
      enabled: on
    }));
  }

  // How much wider than the screen the wallpaper is drawn.
  function parallaxTravel(screenWidth) {
    return root.parallax ? root.parallaxStep * root.parallaxSteps : 0;
  }

  // How far left it is shifted on this screen right now: by the number of
  // the workspace it's showing, 1 at the far left, one step per number. By
  // number rather than by place in the list, because an empty workspace
  // vanishes as you leave it and would shift every place after it.
  function parallaxOffset(screen, screenWidth) {
    if (!root.parallax || !screen)
      return 0;
    const monitor = Hyprland.monitorFor(screen);
    const id = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 1;
    return Math.max(0, Math.min(id - 1, root.parallaxSteps)) * root.parallaxStep;
  }

  // ------------------------------------------------------------ live video
  // A video wallpaper is a still (its first frame) applied exactly like any
  // other wallpaper, with the video played over it by ParallaxWallpaper. So the
  // theme, the reveal and the fallback all keep working, and a video is live
  // only while its own still is the wallpaper: pick anything else, from here or
  // from waypaper, and it stops by itself.
  property string liveVideo: ""
  property string liveStill: ""
  readonly property bool liveActive: liveVideo !== "" && liveStill === current
  // The video is decoded by the graphics chip and only plays while the desktop
  // is uncovered. Measured on the Arch laptop (Core Ultra, 1920x1200): about
  // +1.3 W at 1080p/30 fps and +0.85 W at 720p/24 fps, with the CPU nowhere
  // near warm. So it plays on battery too, from the lighter copy, and only
  // stops once the battery is down to 20%.
  readonly property real batteryLevel: {
    const raw = UPower.displayDevice ? UPower.displayDevice.percentage : 1;
    return raw <= 1 ? raw * 100 : raw;
  }
  readonly property bool batteryLow: UPower.onBattery && batteryLevel > 0 && batteryLevel <= 20
  readonly property bool liveRunning: liveActive && !batteryLow
  // What the picker should call "current": the video, not its still.
  readonly property string currentSource: liveActive ? liveVideo : current

  function isVideo(path) {
    return /\.(mp4|webm|mkv|mov)$/i.test(path);
  }

  function stillFor(path) {
    return root.framesDir + "/" + root.baseName(path) + ".png";
  }

  FileView {
    id: liveFile
    path: Quickshell.cachePath("live-wallpaper.json")

    onLoaded: {
      try {
        const saved = JSON.parse(text());
        root.liveVideo = saved.video ?? "";
        root.liveStill = saved.still ?? "";
      } catch (e) {
        root.liveVideo = "";
        root.liveStill = "";
      }
    }
    onLoadFailed: Qt.callLater(() => liveFile.setText("{}"))
  }

  // What actually plays: copies made when the video was scanned. Plugged in, a
  // 1080p 30 fps one (half the frames of a 60 fps original, which on a
  // wallpaper nobody can tell apart); on battery, a 720p 24 fps one.
  function liveFileFor(video) {
    return root.framesDir + "/" + root.baseName(video) + (UPower.onBattery ? ".battery.mp4" : ".live.mp4");
  }

  // Which screens have a window on the workspace they are showing, by name.
  // The wallpaper is hidden behind those, so the video pauses there: it only
  // decodes while it can actually be seen. Read from Hyprland, and only when
  // something moved, never on a timer.
  property var coveredScreens: ({})

  function checkCovered() {
    if (root.liveRunning && !coverProbe.running)
      coverProbe.running = true;
  }

  Process {
    id: coverProbe
    command: ["sh", "-c", "hyprctl monitors -j; printf '\\n=====\\n'; hyprctl clients -j"]

    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const parts = text.split("\n=====\n");
          const monitors = JSON.parse(parts[0]);
          const clients = JSON.parse(parts[1]);
          const next = {};
          for (const m of monitors) {
            const id = m.activeWorkspace ? m.activeWorkspace.id : -1;
            next[m.name] = clients.some(c => c.mapped && !c.hidden && c.workspace && c.workspace.id === id);
          }
          if (JSON.stringify(next) !== JSON.stringify(root.coveredScreens))
            root.coveredScreens = next;
        } catch (e) {
          // Keep what we knew: better to play than to freeze on a bad read.
        }
      }
    }
  }

  Timer {
    id: coverSettle
    interval: 250
    onTriggered: root.checkCovered()
  }

  Connections {
    target: Hyprland

    function onRawEvent(event) {
      if (root.liveRunning)
        coverSettle.restart();
    }
  }

  onLiveRunningChanged: {
    if (liveRunning)
      root.checkCovered();
  }

  function setLive(video) {
    root.liveVideo = video;
    root.liveStill = video.length > 0 ? root.stillFor(video) : "";
    liveFile.setText(JSON.stringify({
      video: root.liveVideo,
      still: root.liveStill
    }));
  }

  readonly property int currentIndex: files.indexOf(currentSource)
  readonly property int count: files.length

  function baseName(path) {
    return path.substring(path.lastIndexOf("/") + 1);
  }

  // Falls back to the full-size original if the thumbnail isn't built yet.
  function thumbFor(path) {
    return root.thumbs[path] ?? path;
  }

  function paletteFor(path) {
    return root.palettes[path] ?? [];
  }

  // The colour this wallpaper would most likely become the shell's accent:
  // the same "liveliest swatch, forced bright" rule Theme applies to pywal's
  // output, run on our own quantised palette so it is known before applying.
  function accentFor(path) {
    let best = Theme.accent;
    let bestScore = -1;
    for (const hex of root.paletteFor(path)) {
      const c = Qt.color(hex);
      const score = c.hsvSaturation * (0.4 + c.hsvValue);
      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }
    if (bestScore < 0)
      return best;
    return Qt.hsva(Math.max(0, best.hsvHue), Math.min(1.0, best.hsvSaturation * 1.15), Math.max(0.78, best.hsvValue), 1.0);
  }

  // --------------------------------------------------------------- scanning
  // Emits "<source>\t<image to display>" per wallpaper, generating any missing
  // thumbnail on the way. Nice'd because this is entirely background work.
  property var pending: []

  // The script is passed $1 = cache dir, $2 = wallpaper folder, so neither path
  // ever has to survive being spliced into shell quoting.
  //
  // Each line out is "<source>\t<thumbnail>\t<palette>", the palette being up to
  // five hex colours ImageMagick quantises the thumbnail down to. Both caches
  // persist, so this is slow only the first time an image is seen.
  readonly property string scanScript: [
    'CACHE="$1"; DIR="$2"; FRAMES="$3"; mkdir -p "$CACHE" "$FRAMES"',
    "find \"$DIR\" \"$DIR/neon\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.bmp' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \\) 2>/dev/null | sort | while IFS= read -r f; do",
    // A video is shown by its first frame, pulled out once.
    '  case "$f" in',
    '    *.[mM][pP]4|*.[wW][eE][bB][mM]|*.[mM][kK][vV]|*.[mM][oO][vV])',
    '      src="$FRAMES/$(basename "$f").png"',
    '      if [ ! -s "$src" ] || [ "$f" -nt "$src" ]; then nice -n 19 ffmpeg -y -loglevel error -i "$f" -frames:v 1 "$src" </dev/null; fi',
    '      [ -s "$src" ] || continue',
    '      live="$FRAMES/$(basename "$f").live.mp4"',
    '      if [ ! -s "$live" ] || [ "$f" -nt "$live" ]; then',
    '        nice -n 19 ffmpeg -y -loglevel error -i "$f" -an -vf "fps=30,scale=-2:min(1080\\,ih)" -c:v libx264 -preset veryfast -crf 24 -pix_fmt yuv420p -movflags +faststart "$live.part.mp4" </dev/null && mv -f "$live.part.mp4" "$live" || { rm -f "$live.part.mp4"; ln -sf "$f" "$live"; }',
    '      fi',
    '      lite="$FRAMES/$(basename "$f").battery.mp4"',
    '      if [ ! -s "$lite" ] || [ "$f" -nt "$lite" ]; then',
    '        nice -n 19 ffmpeg -y -loglevel error -i "$f" -an -vf "fps=24,scale=-2:min(720\\,ih)" -c:v libx264 -preset veryfast -crf 26 -pix_fmt yuv420p -movflags +faststart "$lite.part.mp4" </dev/null && mv -f "$lite.part.mp4" "$lite" || { rm -f "$lite.part.mp4"; ln -sf "$live" "$lite"; }',
    '      fi;;',
    '    *) src="$f";;',
    '  esac',
    '  out="$CACHE/$(basename "$f").jpg"; pal="$CACHE/$(basename "$f").pal"',
    '  if [ ! -f "$out" ] || [ "$src" -nt "$out" ]; then nice -n 19 magick "$src" -resize 720x -quality 82 "$out" >/dev/null 2>&1; fi',
    '  [ -f "$out" ] && show="$out" || show="$src"',
    '  if [ ! -s "$pal" ] || [ "$show" -nt "$pal" ]; then nice -n 19 magick "$show" -resize 64x -colors 5 -unique-colors txt:- 2>/dev/null | grep -o "#[0-9A-Fa-f]\\{6\\}" | tr "\\n" " " > "$pal"; fi',
    '  printf "%s\\t%s\\t%s\\n" "$f" "$show" "$(cat "$pal" 2>/dev/null)"',
    'done'
  ].join("\n")

  Process {
    id: scanner

    command: ["sh", "-c", root.scanScript, "sh", root.cacheDir, root.folder, root.framesDir]

    stdout: SplitParser {
      splitMarker: "\n"
      onRead: line => root.collect(line)
    }

    onExited: root.commit()
  }

  function rescan() {
    if (scanner.running)
      return;
    root.pending = [];
    root.scanning = true;
    scanner.running = true;
  }

  function collect(line) {
    const parts = line.split("\t");
    if (parts.length < 2)
      return;
    const source = parts[0].trim();
    const display = parts[1].trim();
    if (source.length === 0)
      return;
    const palette = (parts[2] ?? "").trim().split(/\s+/).filter(c => c.length === 7).sort((a, b) => Qt.color(a).hslLightness - Qt.color(b).hslLightness);
    const next = root.pending.slice();
    next.push({
      source: source,
      display: display,
      palette: palette
    });
    root.pending = next;
  }

  // Only publish at the end, and only if something actually changed: the popup
  // rescans every time it opens, and reassigning the model would rebuild every
  // delegate and restart the carousel animation for no reason.
  function commit() {
    root.scanning = false;

    const sources = root.pending.map(e => e.source);
    const map = {};
    const pals = {};
    for (const e of root.pending) {
      map[e.source] = e.display;
      pals[e.source] = e.palette;
    }

    if (JSON.stringify(sources) !== JSON.stringify(root.files))
      root.files = sources;
    if (JSON.stringify(map) !== JSON.stringify(root.thumbs))
      root.thumbs = map;
    if (JSON.stringify(pals) !== JSON.stringify(root.palettes))
      root.palettes = pals;
  }

  // Build the cache shortly after startup so the panel is instant when it is
  // first opened, rather than making the user wait then.
  Timer {
    running: true
    interval: 2000
    onTriggered: root.rescan()
  }

  // ------------------------------------------------------------ current state
  // Read waypaper's own config rather than shelling out to `waypaper --list`:
  // watching the file means we also notice wallpapers set from waypaper's GUI
  // or from the CLI, not just the ones set from here.
  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true

    onFileChanged: reload()
    onLoaded: root.parseConfig(text())
  }

  function parseConfig(contents) {
    for (const line of contents.split("\n")) {
      const m = line.match(/^\s*wallpaper\s*=\s*(.+?)\s*$/);
      if (m) {
        let path = m[1];
        if (path.startsWith("~"))
          path = root.home + path.substring(1);
        root.current = path;
        return;
      }
    }
  }

  // ------------------------------------------------------------------ setting
  Process {
    id: setter
    onExited: {
      root.applying = false;
      // The watch below can miss the last of several quick writes.
      configFile.reload();
    }
  }

  // ------------------------------------------------------------------ picker
  // Each bar's WallpaperButton owns the picker for its own screen and opens it
  // when this names that screen. Reachable without the mouse:
  //   qs ipc call wallpaper picker
  // or bound to a key via the `quickshell:wallpaperPicker` global shortcut.
  signal pickerToggleRequested(string screenName)

  function togglePicker() {
    root.pickerToggleRequested(Hyprland.focusedMonitor?.name ?? "");
  }

  // Which picker opens: the colour wheel (WallpaperPicker.qml) or the older
  // deck of cards (WallpaperDeck.qml). Switched from a button in either one,
  // and remembered like the skin.
  readonly property var pickerStyles: ["wheel", "deck"]
  property string pickerStyle: "wheel"

  function setPickerStyle(id) {
    if (root.pickerStyles.indexOf(id) < 0 || id === root.pickerStyle)
      return;
    root.pickerStyle = id;
    pickerStyleFile.setText(id);
  }

  // Set while one picker turns into the other; another switch waits for it.
  property bool pickerMorphing: false

  function cyclePickerStyle() {
    if (root.pickerMorphing)
      return;
    const i = root.pickerStyles.indexOf(root.pickerStyle);
    root.setPickerStyle(root.pickerStyles[(i + 1) % root.pickerStyles.length]);
  }

  FileView {
    id: pickerStyleFile
    path: Quickshell.cachePath("wallpaper-picker-style")

    onLoaded: {
      const saved = text().trim();
      if (root.pickerStyles.indexOf(saved) >= 0)
        root.pickerStyle = saved;
    }
    onLoadFailed: Qt.callLater(() => pickerStyleFile.setText(root.pickerStyle))
  }

  IpcHandler {
    target: "wallpaper"

    function picker(): void {
      root.togglePicker();
    }

    // The picker's look: `style wheel`, `style deck`, or `style next`.
    function style(id: string): string {
      id === "next" ? root.cyclePickerStyle() : root.setPickerStyle(id);
      return root.pickerStyle;
    }

    // Sets a wallpaper by path, with the same reveal as picking it.
    function set(path: string): void {
      root.apply(path);
    }
  }

  GlobalShortcut {
    appid: "quickshell"
    name: "wallpaperPicker"
    description: "Open the wallpaper picker"
    onPressed: root.togglePicker()
  }

  // ------------------------------------------------------------------ reveal
  // WallpaperReveal.qml listens for this and brings the new image in from the
  // middle of each screen, on a layer just above hyprpaper. waypaper must
  // NOT run until that circle covers every screen: hyprpaper swaps instantly, so
  // starting it alongside the animation shows the new wallpaper behind the
  // growing circle instead of the old one. Each reveal surface reports in via
  // revealCovered(); the last one starts waypaper. The fallback timer covers a
  // surface that never reports (image failed to load, no screens).
  signal revealRequested(string path)

  // The picker's disc turns into the reveal: on the screen it was open on, the
  // reveal starts at the disc's size, and says when it has, so the picker can
  // let go of the disc. A radius of 0 means nothing to take over from.
  signal revealBegan
  property string launchScreen: ""
  property real launchRadius: 0

  property string queuedPath: ""
  property string queuedVideo: ""
  property int coveredCount: 0

  function revealCovered() {
    if (root.queuedPath.length === 0)
      return;
    root.coveredCount += 1;
    if (root.coveredCount >= Quickshell.screens.length)
      root.launchQueued();
  }

  function launchQueued() {
    coverFallback.stop();
    const path = root.queuedPath;
    const video = root.queuedVideo;
    root.queuedPath = "";
    root.queuedVideo = "";
    root.coveredCount = 0;
    root.launchRadius = 0;
    if (path.length === 0)
      return;
    // Remembered before waypaper writes its config, so the video is ready to
    // start the moment its still becomes the current wallpaper.
    root.setLive(video);
    setter.command = ["waypaper", "--wallpaper", path];
    setter.running = true;
  }

  Timer {
    id: coverFallback
    interval: 4000
    onTriggered: root.launchQueued()
  }

  function apply(path) {
    if (setter.running || root.queuedPath.length > 0 || path.length === 0)
      return;
    const video = root.isVideo(path);
    // A video that hasn't had its first frame pulled out yet can't be applied.
    if (video && root.thumbs[path] === undefined)
      return;
    root.applying = true;
    root.queuedVideo = video ? path : "";
    root.queuedPath = video ? root.stillFor(path) : path;
    root.coveredCount = 0;
    coverFallback.restart();
    root.revealRequested(root.queuedPath);
  }

  function random() {
    if (setter.running)
      return;
    root.applying = true;
    setter.command = ["waypaper", "--random"];
    setter.running = true;
  }
}
