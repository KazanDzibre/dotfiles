// DynamicIsland.qml — the black pill in the middle of the bar.
//
// It is its own layer-shell window, not part of the bar, because it has to grow
// well past the bar's 34px: the media player it opens into is ~150px tall. The
// window is generous and transparent; only the island itself takes input (see
// `mask`).
//
// What it shows is one "mode" at a time, picked in priority order:
//   1. a moment from Moments.qml (volume, a toggle, a notification, a screenshot…)
//   2. the expanded media player, if you opened it
//   3. the AI answering, updates installing
//   4. music playing (compact), the focus timer
//   5. the clock
// Every mode is a Layer with its own size; the island springs to that size and
// the layers cross-fade (old one shrinks away, new one grows in a beat later).
//
// In the Dynamic island skin (Skin.island) there is no bar: a pill of its own
// (`home`, near the end) holds the workspaces, clock and status, hanging from
// the top edge of the screen; whatever is live sits beside them on the
// same tab. This island rests behind it. A card, a panel or a workspace's preview
// is the tab itself grown down and wider around it: one piece, the workspaces and
// the status moving out to its new ends.
//
// Alongside it: a round bubble for the focus timer when music already has the
// island, and a breathing dot while keep awake is on.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import qs

PanelWindow {
  id: root

  // ----------------------------------------------------------------- window
  anchors.top: true
  // Wide enough for the biggest card plus the bubbles beside it: the island
  // stays centred and the bubbles only ever extend to its right.
  implicitWidth: Skin.island ? Math.min(1500, screen ? screen.width : 1500) : 840
  // Tall enough for the biggest card; only the island itself takes input.
  implicitHeight: Skin.island ? 800 : 480
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"

  WlrLayershell.namespace: "quickshell:island"
  WlrLayershell.layer: WlrLayer.Top
  // Keyboard only while the search box, the answer or the snippets are open.
  WlrLayershell.keyboardFocus: mode === "search" || mode === "ask" || mode === "snippets" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  focusable: mode === "search" || mode === "ask" || mode === "snippets"

  // Bound field by field: a Region given just `item` didn't follow the island
  // as it resized, which left it unclickable.
  mask: Region {
    x: hit.x
    y: hit.y
    width: root.termAside ? 0 : hit.width
    height: hit.height

    // Dynamic island: the card below the pill, and the pill as wide as it.
    Region {
      x: Math.round((root.width - root.grownTarget) / 2) - 4
      y: 0
      width: root.grownTarget > 0 && !root.termAside ? root.grownTarget + 8 : 0
      height: root.dropped ? Theme.growTop + root.size[1] + 4 : Theme.creamTab
    }

    // Everywhere the drops are, while a file is held over the island.
    Region {
      x: Math.round((root.width - dropTool.zoneWidth) / 2)
      y: 0
      width: root.dragOver ? Math.round(dropTool.zoneWidth) : 0
      height: root.dragOver ? Math.round(dropTool.zoneHeight) : 0
    }

    // And everywhere the sound drops can be pulled to.
    Region {
      x: Math.round((root.width - soundTool.zoneWidth) / 2)
      y: 0
      width: soundTool.open ? Math.round(soundTool.zoneWidth) : 0
      height: soundTool.open ? Math.round(soundTool.zoneHeight) : 0
    }
  }

  // ---------------------------------------------------- dynamic island skin
  // Set by Bar.qml: a panel is out of the status end of the pill.
  property bool statusOut: false
  signal statusTapped
  signal skinsTapped
  signal titleTapped

  // A card is out: the pill has grown round it. The slim messages (volume,
  // a toggle) are the pill itself, and the parked window and the quick actions
  // need the island where it always is. The terminal hangs under it like a card.
  readonly property bool dropped: Skin.island && !slim && !["park", "quick"].includes(mode)
  // The pill shows its own face, not one of the island's slim messages.
  readonly property bool homeShown: Skin.island && (mode === "clock" || dropped)
  // Pointing at the clock opens it up: window title, date, tray, skins. Once
  // open it stays while the pointer is anywhere on the pill, so the tray can be
  // reached. The workspaces and the status don't open it: there it would slide
  // the dots out from under the pointer, and their workspace previews with them.
  property bool homeWide: false
  readonly property bool homeWideWanted: homeShown && !dropped && !statusOut && (clockHover.hovered || (homeWide && homeHover.hovered))
  onHomeWideWantedChanged: homeWideTimer.restart()
  Timer {
    id: homeWideTimer
    interval: root.homeWideWanted ? 140 : root.homeShown && !root.dropped ? 320 : 0
    onTriggered: root.homeWide = root.homeWideWanted
  }

  // What else has grown out of the pill here: a panel, or a workspace's preview
  // (Skin.grown). They draw their contents, this draws what those sit on.
  readonly property var guest: Skin.island ? Skin.grown[screenName()] ?? null : null
  readonly property bool guestOpen: guest !== null && guest.opened
  // One thing at a time: a panel sends a card of ours away, and the other way
  // round. A preview only covers it for as long as it is looked at.
  onGuestOpenChanged: {
    if (guestOpen && termAside)
      IslandTerm.close();
    if (guestOpen && !guest.passing)
      view = "";
  }
  // How big it has grown, this very frame, and where that is heading (0: as wide
  // as it always is).
  readonly property real grownWidth: Skin.island ? Math.max(shape.width, guest ? guest.shapeWidth : 0) : 0
  readonly property real grownBottom: Math.max(shape.y + shape.height, guest && guest.shapeHeight > 0.5 ? Theme.growTop + guest.shapeHeight : 0)
  readonly property real grownTarget: !Skin.island ? 0 : guestOpen ? guest.openWidth : dropped ? targetIslandWidth : 0
  // 0 the pill, 1 something out.
  readonly property real grownShare: Skin.island ? Math.max(0, Math.min(1, (grownBottom - 34) / 60)) : 0
  // At rest: from Claude on the left to the last dot on the right.
  readonly property real tabCalm: Math.round(home.calmWidth + leftReach + rightBubbles + dotsTarget)
  onTabCalmChanged: Skin.setHomeWidth(screenName(), tabCalm)
  Component.onCompleted: Skin.setHomeWidth(screenName(), tabCalm)

  // The width of what is live beside the pill.
  function dropWidth(key) {
    if (!Skin.island)
      return compactH;
    return {
      music: 56,
      claudeWide: 150,
      timer: 76,
      record: 72,
      notes: 50,
      shelf: 50
    }[key] ?? compactH;
  }
  readonly property int bubbleGap: Skin.island ? 2 : 6
  readonly property real leftReach: bubbleKeys.includes("claudeWide") ? dropWidth("claudeWide") + bubbleGap : 0
  readonly property real rightBubbles: bubbleKeys.reduce((sum, k) => k === "claudeWide" ? sum : sum + dropWidth(k) + bubbleGap, 0)

  // The island has turned into the island terminal (IslandTerm.qml): the
  // terminal window sits exactly where the island is, so the island steps
  // aside, all of it at once, bubbles included, and takes no clicks. The
  // Dynamic island keeps its top row and only opens up below it (`hollow`).
  readonly property bool termAside: IslandTerm.shown && IslandTerm.screenName === screenName()
  Binding {
    target: root.contentItem
    property: "opacity"
    value: root.termAside && !Skin.island ? 0 : 1
  }

  // ------------------------------------------------------------------ look
  // The island stays black in light mode too, so it carries its own inks
  // rather than Theme.fg (which is dark in light mode).
  // In the Cream skin it is paper like the rest of the bar, with dark inks,
  // except where it shows something dark of its own: the parked window, the
  // terminal's shape and the weather's sky.
  // (The Dynamic island's pill stays paper above a dark weather card or the
  // terminal.)
  readonly property bool paper: Skin.creamy && mode !== "park" && (!["term", "weather"].includes(mode) || Skin.island)
  readonly property color ink: paper ? Theme.fg : "#f4efe2"
  readonly property color inkDim: paper ? Theme.fgDim : Qt.rgba(0.96, 0.94, 0.89, 0.55)
  // The weather card is a sky, always dark, whatever the island is made of.
  readonly property color skyInk: "#f4efe2"
  readonly property color skyDim: Qt.rgba(0.96, 0.94, 0.89, 0.55)
  readonly property color skyHot: Skin.neon ? Theme.neonLive : Qt.hsva(Theme.accentHue, Math.min(1.0, Theme.accentRaw.hsvSaturation * 1.15), Math.max(0.8, Theme.accentRaw.hsvValue), 1.0)
  // Lettering on a block of the accent.
  readonly property color hotInk: paper ? Theme.cream : "#140f08"
  readonly property color amber: paper ? Theme.warn : "#f0c674"
  readonly property color rose: paper ? Theme.crit : "#f0808f"

  // A faint raised surface on the island: light on black, ink on paper.
  function veil(a) {
    return root.paper ? Qt.rgba(root.ink.r, root.ink.g, root.ink.b, a * 0.75) : Qt.rgba(1, 1, 1, a);
  }
  readonly property color hot: Skin.neon ? Theme.neonLive : paper ? Theme.accent : Qt.hsva(Theme.accentHue, Math.min(1.0, Theme.accentRaw.hsvSaturation * 1.15), Math.max(0.8, Theme.accentRaw.hsvValue), 1.0)
  readonly property color good: paper ? Theme.good : "#8ad79a"
  readonly property int compactH: Theme.pillHeight
  // The resting island's width, the same for the clock (every skin) and for
  // music. The widest face, Plain with its text date, fits inside it.
  readonly property int compactW: 150

  // The mockup's curves, verbatim: CSS cubic-bezier(.34,1.32,.5,1) over 620ms
  // for the island's shape, (.34,1.4,.5,1) for content arriving.
  readonly property var shapeCurve: [0.34, 1.32, 0.5, 1, 1, 1]
  readonly property var popCurve: [0.34, 1.4, 0.5, 1, 1, 1]
  readonly property int morphMs: 620

  // ------------------------------------------------------------------ state
  // Which big card is open, if any: "player", "today", "inbox" or "search".
  property string view: ""

  // Cover colour when the track has one, otherwise the theme's accent.
  // On paper a pale cover's colour is deepened until it reads.
  property color tint: !Media.hasCoverTint ? hot : paper ? Qt.hsla(Math.max(0, Media.coverTint.hslHue), Media.coverTint.hslSaturation, Math.min(Skin.frosted ? 0.24 : 0.38, Media.coverTint.hslLightness), 1) : Media.coverTint
  Behavior on tint {
    ColorAnimation {
      duration: 700
    }
  }

  // True once the island has finished morphing into the current mode. Typing
  // in the search resizes the island on every key; those need to be quick, not
  // a full spring each time.
  property bool settled: false
  Timer {
    id: settleTimer
    interval: root.morphMs + 40
    onTriggered: root.settled = true
  }

  // A file held over the island: its drops are out (DropActions.qml).
  readonly property bool dragOver: dropTool.open
  // A file on its way out of the island, from the shelf or a finished job. It
  // brings no drops out until it has left and come back.
  property bool shelfDragging: false
  property bool dragLeft: false
  onShelfDraggingChanged: dragLeft = false

  // How long the current Claude turn has been going.
  property int claudeElapsed: 0
  Timer {
    running: ClaudeCode.current !== null
    repeat: true
    triggeredOnStart: true
    interval: 1000
    onTriggered: root.claudeElapsed = ClaudeCode.current ? Math.round((Date.now() - ClaudeCode.current.since) / 1000) : 0
  }

  // -------------------------------------------------------------------- ask
  // "?" in the search asks the AI; the answer streams in right here.
  property string question: ""
  readonly property string answer: {
    if (AiChat.error)
      return AiChat.error;
    if (AiChat.partial)
      return AiChat.partial;
    if (AiChat.streaming)
      return "";
    const last = AiChat.messages[AiChat.messages.length - 1];
    return last && last.role === "assistant" ? last.content : "";
  }

  // Typing and streaming resize the island constantly; those need to be quick,
  // not a full spring every time.
  readonly property bool quickResize: (mode === "search" || mode === "ask" || mode === "snippets") && settled

  // ----------------------------------------------------------------- search
  property string query: ""
  onQueryChanged: Spotlight.ask(root.view === "search" ? query : "")
  property int selected: 0
  readonly property var results: view === "search" ? Spotlight.search(query) : []
  onResultsChanged: selected = 0

  function openSearch() {
    Moments.dismiss();
    root.query = "";
    root.lastPointer = Qt.point(-1, -1);
    searchField.text = "";
    root.view = "search";
    focusRetry.target = searchField;
    focusRetry.attempts = 0;
    focusRetry.restart();
  }

  property point lastPointer: Qt.point(-1, -1)

  function pointerMoved(x, y) {
    const first = root.lastPointer.x < 0;
    const moved = x !== root.lastPointer.x || y !== root.lastPointer.y;
    root.lastPointer = Qt.point(x, y);
    return !first && moved;
  }

  function runSelected() {
    const item = root.results[root.selected];
    if (!item)
      return;
    if (item.kind === "ask") {
      if (!item.question || !AiChat.configured)
        return;
      root.question = item.question;
      root.view = "ask";
      focusRetry.target = askKeys;
      focusRetry.attempts = 0;
      focusRetry.restart();
      AiChat.send(item.question);
      return;
    }
    // An example fills the search in, ready to finish typing.
    if (item.kind === "hint") {
      searchField.text = item.example;
      searchField.cursorPosition = searchField.text.length;
      return;
    }
    if (item.kind === "note") {
      if (!item.text)
        return;
      root.view = "";
      Notes.add(item.text);
      return;
    }
    if (item.kind === "command" && item.action === "notes") {
      root.view = "";
      Notes.edit();
      return;
    }
    // The list, to tick things off; with nothing in it, the file instead.
    if (item.kind === "command" && item.action === "list") {
      if (Notes.items.length > 0) {
        root.view = "memos";
      } else {
        root.view = "";
        Notes.edit();
      }
      return;
    }
    // The QR code that joins the network you are on, drawn on this island.
    if (item.kind === "command" && item.action === "wifiqr") {
      WifiShare.start();
      root.view = "wifiqr";
      return;
    }
    // A stopwatch with laps, drawn on this island.
    if (item.kind === "command" && item.action === "stopwatch") {
      root.view = "stopwatch";
      return;
    }
    root.view = "";
    if (item.kind === "command" && item.action === "panel") {
      Moments.popupRequested("shortcuts", root.screenName());
      return;
    }
    Spotlight.run(item);
  }

  // The surface only gets the keyboard once mapped with focus; keep asking.
  Timer {
    id: focusRetry
    property int attempts: 0
    property Item target: null
    interval: 40
    repeat: true
    onTriggered: {
      if ((root.view !== "search" && root.view !== "ask" && root.view !== "snippets") || !target || target.activeFocus || attempts > 25) {
        stop();
        return;
      }
      attempts++;
      target.forceActiveFocus();
    }
  }

  Connections {
    target: Spotlight
    function onToggleRequested(screenName) {
      if (screenName !== root.screenName())
        return;
      if (root.view === "search")
        root.view = "";
      else
        root.openSearch();
    }
  }

  // --------------------------------------------------------------- snippets
  // SUPER+C: saved commands (Snippets.qml). The field filters them, and what is
  // typed can itself be saved from the last row.
  readonly property int snippetsShown: 7
  property string snippetQuery: ""
  property int snippetSelected: 0
  // The snippet Delete was pressed on once; a second press removes it.
  property string snippetDoomed: ""
  readonly property var snippetRows: view === "snippets" ? Snippets.search(snippetQuery) : []
  onSnippetRowsChanged: snippetSelected = Math.max(0, Math.min(snippetSelected, snippetRows.length - 1))
  onSnippetQueryChanged: {
    snippetSelected = 0;
    snippetDoomed = "";
  }
  onSnippetSelectedChanged: snippetDoomed = ""

  function openSnippets() {
    Moments.dismiss();
    root.lastPointer = Qt.point(-1, -1);
    snippetField.text = "";
    root.snippetSelected = 0;
    root.snippetDoomed = "";
    root.view = "snippets";
    focusRetry.target = snippetField;
    focusRetry.attempts = 0;
    focusRetry.restart();
  }

  function runSnippet(row) {
    if (!row)
      return;
    if (row.add) {
      if (Snippets.add(row.text)) {
        snippetField.text = "";
        root.snippetSelected = 0;
      }
      return;
    }
    // Folded first, so the "copied" message has the island to itself.
    root.view = "";
    Clipboard.copy(row.text);
  }

  function deleteSnippet(row) {
    if (!row || row.add)
      return;
    if (root.snippetDoomed !== row.text) {
      root.snippetDoomed = row.text;
      return;
    }
    root.snippetDoomed = "";
    Snippets.remove(row.text);
  }

  Connections {
    target: Snippets
    function onToggleRequested(screenName) {
      if (screenName !== root.screenName())
        return;
      if (root.view === "snippets")
        root.view = "";
      else
        root.openSnippets();
    }
  }

  // --------------------------------------------------------------- gestures
  property real swipeTotal: 0
  property real dayTotal: 0
  property bool swipeLocked: false
  property int dayOffset: 0
  property bool volumeShown: false
  property real nudge: 0

  property string previousView: ""

  onViewChanged: {
    if (view !== "" && guestOpen)
      guest.close();
    root.cancelPeek();
    if (view !== "" && previousView === "")
      Sounds.play("open");
    else if (view === "" && previousView !== "")
      Sounds.play("close");
    previousView = view;
    if (view !== "wifiqr")
      WifiShare.clear();
    if (view !== "today") {
      dayOffset = 0;
      monthOffset = 0;
    } else if (Dashboard.stocks.length === 0) {
      Dashboard.refreshStocks();
    }
    if (view !== "inbox")
      openGroup = "";
  }

  Timer {
    id: gestureIdle
    interval: 280
    onTriggered: {
      root.swipeTotal = 0;
      root.dayTotal = 0;
      root.swipeLocked = false;
    }
  }

  Timer {
    id: volumeHide
    // Longer than the volume moment lasts, so a peek never flips to it at the end.
    interval: 1600
    onTriggered: root.volumeShown = false
  }

  // A small shove in the direction of the skip.
  SequentialAnimation {
    id: nudgeAnim
    property real amount: 8
    NumberAnimation {
      target: root
      property: "nudge"
      to: nudgeAnim.amount
      duration: 110
      easing.type: Easing.OutQuad
    }
    NumberAnimation {
      target: root
      property: "nudge"
      to: 0
      duration: 460
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.popCurve
    }
  }

  // Up and down is volume on the slim island and the player, whatever it's
  // showing; on the Today card it walks through the days. Sideways skips on
  // anything showing music. Trackpads send many tiny events and wheels a few
  // big ones, so skips and days add up to a threshold.
  function scrolled(wheel) {
    const dx = wheel.angleDelta.x;
    const dy = wheel.angleDelta.y;
    gestureIdle.restart();
    // Scrolling means you came to do something, not to look: no peek starts now.
    peekDelay.stop();

    if (Math.abs(dx) > Math.abs(dy)) {
      const onMusic = root.mode === "player" || root.mode === "music" || (root.mode === "level" && root.musicOn);
      if (!onMusic || !Media.active)
        return;
      root.swipeTotal += dx;
      if (!root.swipeLocked && Math.abs(root.swipeTotal) >= 240) {
        root.swipeLocked = true;
        const next = root.swipeTotal < 0;
        nudgeAnim.amount = next ? -8 : 8;
        nudgeAnim.restart();
        if (next && Media.active.canGoNext)
          Media.active.next();
        else if (!next && Media.active.canGoPrevious)
          Media.active.previous();
      }
      return;
    }

    if (root.mode === "today") {
      root.dayTotal += dy;
      if (Math.abs(root.dayTotal) >= 120) {
        root.dayOffset += root.dayTotal > 0 ? -1 : 1;
        root.dayTotal = 0;
      }
      return;
    }

    if ((root.slim || root.mode === "player") && Moments.sink && Moments.sink.audio) {
      const audio = Moments.sink.audio;
      // Already at the end and still pushing: the island gives a little,
      // less the further it goes, and springs back when you stop.
      if ((dy > 0 && audio.volume >= 0.999) || (dy < 0 && audio.volume <= 0.001)) {
        root.stretch = Math.min(root.stretchMax, root.stretch + (root.stretchMax - root.stretch) * 0.35 + 1);
        stretchRelease.restart();
      }
      Volume.nudge(Moments.sink, dy / 120 * 0.03);
      root.volumeShown = true;
      volumeHide.restart();
    }
  }

  // ---------------------------------------------------------- rubber band
  // How far the island is being pulled past a limit, in px; applied as a
  // slight horizontal scale (both sides alike, so the centre never moves).
  property real stretch: 0
  readonly property real stretchMax: 24

  Behavior on stretch {
    SpringAnimation {
      spring: 5
      damping: 0.22
      epsilon: 0.05
    }
  }

  Timer {
    id: stretchRelease
    interval: 130
    onTriggered: root.stretch = 0
  }
  // Clicking the island while it's open clears the grab *and* lands as a tap;
  // without this the tap would open it straight back up.
  property real grabClearedAt: 0
  readonly property var moment: Moments.moment

  // What kind of copy the clipboard layer last showed (see Moments.qml).
  property string clipType: ""
  onMomentChanged: {
    if (moment && moment.kind === "clip")
      clipType = moment.type;
  }
  readonly property bool musicOn: Media.hasPlayer && Media.playing
  // A song is playing: it lives in the island. Otherwise (paused) it is a bubble.
  // In the Dynamic island skin it is always a drop.
  readonly property bool musicMerged: Media.hasPlayer && Media.playing && !Skin.island

  readonly property string mode: {
    // The island terminal arriving or leaving (IslandTerm.qml): the island
    // covers its spot, over everything else.
    if (IslandTerm.covering && IslandTerm.screenName === screenName())
      return "term";
    // Files over the island: every card makes way for the drops, and the pill
    // says what the one under the pointer does.
    if (dragOver)
      return dropTool.say !== "" ? "drop" : "clock";
    if (soundTool.open)
      return soundTool.say !== "" ? "drop" : "clock";
    // A panel is out of the pill: only what fits on the pill itself.
    if (guestOpen)
      return moment && ownSize(moment.kind)[1] === compactH ? moment.kind : "clock";
    if (view === "search")
      return "search";
    if (view === "ask")
      return "ask";
    if (view === "snippets")
      return "snippets";
    if (view === "alert" && alertShown)
      return "alertCard";
    // Scrolling the volume while peeking stays in the peek: dropping to the slim
    // volume bar would shrink the island out from under the pointer.
    const peekKeepsVolume = moment && moment.kind === "level" && peekWanted && volumeShown && view === "";
    // A volume change or toggle shouldn't fold away a card you have open.
    if (moment && !peekKeepsVolume && !(view !== "" && (moment.kind === "level" || moment.kind === "toast" || moment.kind === "answer" || moment.kind === "headphones" || moment.kind === "downloaded")))
      return moment.kind;
    if (view === "player" && Media.hasPlayer)
      return "player";
    if (view === "inbox" && Notifications.count > 0)
      return "inbox";
    if (view === "shelf" && Shelf.count > 0)
      return "shelf";
    if (view === "memos" && Notes.items.length > 0)
      return "memos";
    if (view === "wifiqr")
      return "wifiqr";
    if (view === "stopwatch")
      return "stopwatch";
    if (view === "weather" && Weather.ready)
      return "weather";
    if (view.endsWith("Card") && cardLive(view))
      return view;
    if (view === "quick")
      return "quick";
    if (view === "today" || view === "player")
      return "today";
    if (dropTool.say !== "")
      return "drop";
    if (ClaudeCode.waiting)
      return "claudeWaiting";
    // A window parked in the island (IslandPark.qml, SUPER+I): the island is
    // its live screen until it's sent back.
    if (IslandPark.shown)
      return "park";
    // Everything that runs for a while (Claude working, the AI answering,
    // updates, a download, the focus timer, a tone, a meeting coming up) sits
    // beside the island as a bubble instead, so the island stays yours.
    // Music is the one thing that merges into the island: while a song plays the
    // island wears it (cover, clock, visualiser, the glow). Paused, it steps out
    // as a bubble and only comes back in while you hover that bubble.
    if (Media.hasPlayer && (musicMerged || musicPeekHeld))
      return "music";
    return "clock";
  }

  // ------------------------------------------------------------ music bubble
  // A song that is playing is part of the island: the cover, the clock, the
  // visualiser and the glow. Paused (or any time the island is busy with
  // something else), the player waits beside it as a bubble. Rest the pointer on
  // that bubble and it melts into the island, which shows the music, until the
  // pointer leaves.
  //
  // Clicking the island while it wears the music opens the player. Paused, the
  // island is free again (notifications, then the calendar) and the bubble is
  // the way to the player.
  //
  // The bubble keeps its slot while it is melted in (it just fades toward the
  // island), so the pointer stays over something and nothing around it moves.
  // The peek is kept while the pointer is on that slot OR on the island, and
  // let go of only a moment after both are left.
  property bool musicPeekHeld: false
  readonly property bool musicHoverNow: !Skin.island && Media.hasPlayer && (musicBubble.hovered || (mode === "music" && islandHover.hovered))

  onMusicHoverNowChanged: {
    if (musicHoverNow) {
      musicRelease.stop();
      musicPeekHeld = true;
    } else {
      musicRelease.restart();
    }
  }

  Timer {
    id: musicRelease
    interval: 450
    onTriggered: {
      if (!root.musicHoverNow)
        root.musicPeekHeld = false;
    }
  }

  // ---------------------------------------------------------- quick actions
  // Press and hold the island: it opens into a row of round toggles. Keep
  // holding and slide onto one, let go, and it happens (and the island folds
  // away, showing the usual message). Let go first and the row stays open
  // for clicking; click elsewhere to fold it.
  property int quickHover: -1
  property bool quickDragging: false

  readonly property var quickActions: [
    {
      id: "wifi",
      name: "Wi-Fi",
      glyph: Networking.wifiEnabled ? Icons.wifiRamp[4] : Icons.wifiOff,
      on: Networking.wifiEnabled
    },
    {
      id: "bt",
      name: "Bluetooth",
      glyph: Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled ? Icons.bluetooth : Icons.bluetoothOff,
      on: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
    },
    {
      id: "dnd",
      name: "Do not disturb",
      glyph: Notifications.doNotDisturb ? Icons.bellOff : Icons.bell,
      on: Notifications.doNotDisturb
    },
    {
      id: "awake",
      name: "Keep awake",
      glyph: IdleInhibit.enabled ? Icons.coffee : Icons.coffeeOff,
      on: IdleInhibit.enabled
    },
    {
      id: "shot",
      name: "Screenshot",
      glyph: Icons.crop,
      on: false
    },
    {
      id: "sound",
      name: "Island sounds",
      glyph: Sounds.enabled ? Icons.volHigh : Icons.volMute,
      on: Sounds.enabled
    }
  ]

  function quickRun(id, foldAfter) {
    switch (id) {
    case "wifi":
      Networking.wifiEnabled = !Networking.wifiEnabled;
      break;
    case "bt":
      if (Bluetooth.defaultAdapter)
        Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled;
      break;
    case "dnd":
      Notifications.doNotDisturb = !Notifications.doNotDisturb;
      break;
    case "awake":
      IdleInhibit.toggle();
      break;
    case "sound":
      Sounds.toggle();
      break;
    case "shot":
      // Fold away first, so the island isn't in the picture.
      root.view = "";
      quickShot.restart();
      return;
    }
    if (foldAfter)
      root.view = "";
  }

  Timer {
    id: quickShot
    interval: 320
    onTriggered: Screenshot.region()
  }

  // Which button the pointer is over while still holding, from the tap
  // area's own coordinates (it keeps the pointer for the whole hold).
  function quickIndexAt(x) {
    const rowLeft = (shape.width - root.sizeFor("quick")[0]) / 2 + 9;
    const i = Math.floor((x - rowLeft + 4) / 40);
    return i >= 0 && i < root.quickActions.length && x >= rowLeft - 4 ? i : -1;
  }

  // The weather card's lower strip: the next hours, or the week.
  property bool weatherWeekly: false

  // After sunset or before sunrise, from the "HH:MM" times wttr.in gives; the
  // minute clock re-evaluates it.
  readonly property bool weatherNight: {
    const t = Time.now;
    const mins = t.getHours() * 60 + t.getMinutes();
    const at = s => {
      const m = /^(\d{1,2}):(\d{2})$/.exec(s ?? "");
      return m ? Number(m[1]) * 60 + Number(m[2]) : -1;
    };
    const up = at(Weather.sunrise), down = at(Weather.sunset);
    return up < 0 || down < 0 ? false : mins < up || mins >= down;
  }

  // A bubble's card (opened from the bubble, shown in the island like every
  // other card) only while the thing it's about is still going.
  function cardLive(v) {
    switch (v) {
    case "claudeCard":
      return ClaudeCode.working !== null;
    case "updatesCard":
      return Updates.installing;
    case "downloadCard":
      return Downloads.downloading;
    case "timerCard":
      return Tones.timing;
    case "meetingCard":
      return Calendar.soon !== null;
    case "driveCard":
      return Drives.hasDrives;
    }
    return false;
  }

  // From a bubble: it flies into the island while the island opens its card.
  function openCard(key, bubble) {
    const p = bubble.mapToItem(null, 6, 0);
    flyer.fly(p.x, p.y);
    Moments.dismiss();
    root.view = key + "Card";
  }

  // The bubbles beside the island, left to right, for whatever is running.
  // Only beside the slim island: a big card has the screen's attention.
  readonly property var bubbleKeys: {
    // (Dynamic island: beside its pill whatever hangs below. Asked of the mode
    // alone, so opening a card never blinks them off and on.)
    if (Skin.island ? ["park", "quick"].includes(mode) : !slim)
      return [];
    const keys = [];
    // Nearest the island. Only while the song is not playing: playing, it is
    // inside the island instead.
    if (Media.hasPlayer && !musicMerged && !(Skin.island && view === "player"))
      keys.push("music");
    if (ClaudeCode.working)
      keys.push(Skin.island ? "claudeWide" : "claude");
    if (AiChat.streaming && !AiChat.open)
      keys.push("thinking");
    if (Updates.installing)
      keys.push("updates");
    if (Downloads.downloading)
      keys.push("download");
    if (FileActions.running && FileActions.busyText !== "" && !dropTool.workShown)
      keys.push("file");
    if (Tones.timing)
      keys.push("timer");
    if (Tones.active)
      keys.push("tone");
    if (Calendar.soon)
      keys.push("meeting");
    if (Stopwatch.active)
      keys.push("stopwatch");
    // A USB drive stays as a bubble for as long as it is plugged in.
    if (Drives.hasDrives)
      keys.push("drive");
    if (Phone.low)
      keys.push("phone");
    // On the other skins these are part of the island or of the bar.
    if (Skin.island) {
      if (Recorder.recording)
        keys.push("record");
      if (Notifications.count > 0 && !Notifications.doNotDisturb)
        keys.push("notes");
      if (Shelf.count > 0)
        keys.push("shelf");
    }
    return keys;
  }

  // Where the last bubble ends, for the dots that sit after them.
  readonly property real bubblesRight: bubbleRow.x + bubbleRow.width

  // ------------------------------------------------------------- hover peek
  // Rest the pointer on the slim island and it grows a little to say more. The
  // mode underneath doesn't change, so clicks and gestures still act on it, and
  // a scroll that begins before the peek does keeps it from starting at all.
  property bool peekWanted: false
  readonly property bool peeking: peekWanted && view === "" && canPeek(mode)
  readonly property string activeKey: peeking ? "peek" : mode

  function canPeek(m) {
    return !Skin.island && ["clock", "music"].includes(m);
  }

  function cancelPeek() {
    peekDelay.stop();
    root.peekWanted = false;
  }

  Timer {
    id: peekDelay
    interval: 450
    onTriggered: {
      if (root.view === "" && root.canPeek(root.mode) && islandHover.overContent)
        root.peekWanted = true;
    }
  }

  readonly property string peekTitle: {
    switch (mode) {
    case "clock":
      return Qt.formatDateTime(Time.now, "dddd, d MMMM");
    case "music":
      return Media.title;
    }
    return "";
  }

  readonly property string peekSub: {
    switch (mode) {
    case "clock":
      return Weather.ready ? Weather.tempC + "° · " + Weather.description : Notifications.count > 0 ? Notifications.count + " waiting" : "Nothing waiting";
    case "music":
      return Media.artist;
    }
    return "";
  }

  readonly property string peekRight: {
    switch (mode) {
    case "clock":
      return Time.time;
    }
    return "";
  }

  onModeChanged: {
    // The thing a bubble card was about has finished: fold away.
    if (view.endsWith("Card") && mode !== view && !cardLive(view))
      view = "";
    root.settled = false;
    settleTimer.restart();
    if (mode === "shot" && !moment.title)
      shutter.restart();
  }

  // At login the island drops in with the bar's pills (Welcome.qml).
  SequentialAnimation {
    running: Welcome.entrance
    PauseAnimation {
      duration: 350 + 160
    }
    NumberAnimation {
      target: islandDrop
      property: "y"
      to: 0
      duration: 700
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.shapeCurve
    }
  }

  // Close the player if the music goes away under it.
  Connections {
    target: Media
    function onHasPlayerChanged() {
      if (!Media.hasPlayer && root.view === "player")
        root.view = "";
    }
  }

  // The inbox folds itself away once the last notification is gone.
  Connections {
    target: Notifications
    function onCountChanged() {
      if (Notifications.count === 0 && root.view === "inbox")
        root.view = "";
    }
  }

  // ------------------------------------------------------------------ inbox
  // Notifications stack by app, newest app first. A stack opens to show every
  // one in it; only one stack is open at a time.
  property string openGroup: ""

  // The alert that was clicked open.
  property var alertShown: null
  readonly property var alertData: moment && moment.kind === "alert" ? moment : alertShown
  readonly property color alertColor: alertData && !alertData.crit ? root.amber : root.rose

  readonly property var inboxGroups: {
    const groups = [];
    for (const n of Notifications.history) {
      const app = n.appName || "Other";
      let g = groups.find(x => x.app === app);
      if (!g) {
        g = {
          app: app,
          items: []
        };
        groups.push(g);
      }
      g.items.push(n);
    }
    return groups;
  }

  readonly property var inboxItems: {
    const out = [];
    for (const g of inboxGroups) {
      if (g.app === openGroup) {
        g.items.forEach((n, i) => out.push({
              n: n,
              app: g.app,
              more: 0,
              collapsible: i === 0 && g.items.length > 1
            }));
      } else {
        out.push({
          n: g.items[0],
          app: g.app,
          more: g.items.length - 1,
          collapsible: false
        });
      }
    }
    return out.slice(0, 4);
  }

  // Lives out here because invoking usually removes the notification, which
  // destroys the row that was clicked while its handler is still running.
  function openNotification(n, action) {
    root.view = "";
    if (action)
      action.invoke();
    if (Notifications.history.includes(n))
      Notifications.dismiss(n);
  }

  function noteActions(n) {
    return Array.from(n.actions).filter(a => a.identifier !== "default");
  }

  function noteHeight(item) {
    return 50 + (noteActions(item.n).length > 0 ? 32 : 0) + (item.more > 0 ? 5 : 0);
  }

  readonly property int inboxHidden: Notifications.count - inboxItems.reduce((sum, i) => sum + 1 + i.more, 0)
  readonly property real inboxHeight: 12 + 24 + inboxItems.reduce((sum, i) => sum + 8 + noteHeight(i), 0) + (inboxHidden > 0 ? 8 + 16 : 0) + 14

  // Progress only needs polling while the player is open.
  Binding {
    target: Media
    property: "trackPosition"
    value: true
    when: root.mode === "player"
  }

  readonly property var size: sizeFor(activeKey)

  // Whether the current mode is one of the slim ones, even while it's peeking.
  readonly property bool slim: sizeFor(mode)[1] === compactH

  // In the Dynamic island skin a card fills the whole width of the tab it is in.
  function sizeFor(m) {
    const s = root.ownSize(m);
    if (!Skin.island || s[1] === compactH || ["term", "park", "quick"].includes(m))
      return s;
    return [Math.max(s[0], Math.min(root.tabCalm, 460)), s[1]];
  }

  function ownSize(m) {
    switch (m) {
    case "clock":
      // Behind the Dynamic island's pill, exactly its size.
      if (Skin.island)
        return [home.restWidth, compactH];
      // The same width as the music island whatever the skin, so switching
      // skins (or starting a song) never resizes it; the content is centred.
      // It only grows if something (a long date, the do-not-disturb bell)
      // would not fit.
      return [Math.max(clockRow.implicitWidth + 34, root.compactW), compactH];
    case "music":
      return [root.compactW, compactH];
    case "term":
      // Exactly the terminal's rectangle: the island becomes it. Under the
      // Dynamic island's row it starts where every card does, a little higher.
      return [IslandTerm.width, IslandTerm.height + (Skin.island ? IslandTerm.top - Theme.growTop : 0)];
    case "park":
      // The parked window's size plus a black frame around it.
      return [IslandPark.width + 2 * IslandPark.frame, IslandPark.height + 2 * IslandPark.frame];
    case "player":
      return [400, 154 + (Lyrics.available ? 76 : 0)];
    case "claudeWaiting":
      return [400, compactH];
    case "meeting":
      return [430, 68];
    case "quick":
      return [6 * 32 + 5 * 8 + 18, 46];
    case "claudeCard":
      return [330, 122 + Math.min(3, (ClaudeCode.working && ClaudeCode.working.steps ? ClaudeCode.working.steps.length - 1 : 0)) * 19];
    case "updatesCard":
      return [330, 98 + Math.min(4, Updates.repo.concat(Updates.aur).length) * 19];
    case "downloadCard":
      return [360, 136];
    case "timerCard":
      return [320, 136];
    case "meetingCard":
      return [330, 128];
    case "driveCard": {
      // Header, then a block per drive (taller with an error line under it).
      let h = 16 + 26;
      for (const d of Drives.drives)
        h += 58 + ((Drives.errors[d.path] ?? "") !== "" ? 20 : 0);
      return [400, h + 10];
    }
    case "welcome":
      return [Math.max(300, welcomeText.implicitWidth + 80), 56];
    case "peek":
      return [350, 56];
    case "headphones":
      return [340, 76];
    case "downloaded":
      return [420, 64];
    case "drop":
      return [Math.max(190, dropSay.implicitWidth + 44), compactH];
    case "fileDone":
      return [350, 88];
    case "shelf":
      return [420, 12 + 24 + Math.min(Shelf.count, 5) * 52 + 14];
    case "weather":
      return Skin.island ? [460, 364] : [420, 316];
    case "wifiqr":
      return [300, 12 + 26 + 8 + 192 + 10 + 18 + 16];
    case "stopwatch":
      return Skin.island ? [460, 194] : [340, 12 + 26 + 60 + 12 + 32 + 16 + Math.min(Stopwatch.laps.length, 3) * 24 + (Stopwatch.laps.length > 3 ? 20 : 0)];
    case "memos":
      return [400, 12 + 26 + Math.min(Notes.items.length, 6) * 40 + (Notes.items.length > 6 ? 22 : 0) + 14];
    case "reminder":
      return [reminderRow.implicitWidth + 30, compactH];
    case "ask":
      return [480, Math.min(440, 14 + 26 + 10 + Math.max(22, askBody.implicitHeight) + 18)];
    case "today":
      // From where the content actually ends rather than a sum of guesses: a
      // six-row month, the market ticker and the events list each add height,
      // and the focus row sits under all of them.
      return [420, Math.ceil(Math.max(300, todayBody.needed))];
    case "inbox":
      return [400, inboxHeight];
    case "alert":
      return [320, compactH];
    case "alertCard":
      return [390, 116];
    case "search":
      return [480, 60 + (results.length > 0 ? results.length * 46 + 8 : 0)];
    case "snippets":
      return [480, 60 + Math.max(1, Math.min(snippetRows.length, snippetsShown)) * 42 + 34];
    case "level":
      return [280, compactH];
    case "toast":
      return [toastRow.implicitWidth + 30, compactH];
    case "palette":
      return [paletteRow.implicitWidth + 36, compactH];
    case "charging":
      return [250, compactH];
    case "shot":
      return [330, 64];
    case "notification":
    case "answer":
      return [390, 68];
    case "clip":
      // By the type the layer last showed, so one that is leaving keeps its
      // own size instead of stretching to fit whatever replaces it.
      switch (clipType) {
      case "color":
        return [490, 86];
      case "link":
        return [450, 86];
      case "file":
        return [410, 86];
      case "unit":
        return [390, 78];
      case "secret":
        return [370, 46];
      }
      return [430, 68];
    }
    return [200, compactH];
  }

  // A title with the letters of `query` in the accent colour, as the styled
  // text Text understands. The query is found as one run if it appears in the
  // title ("fir" in "Firefox"), else letter by letter in order ("ffx").
  // Everything else is escaped, so a title with "&" or "<" shows as typed.
  function matchMarkup(title, query) {
    const esc = c => c === "&" ? "&amp;" : c === "<" ? "&lt;" : c === ">" ? "&gt;" : c;
    const q = (query ?? "").trim().toLowerCase();
    if (q.length === 0)
      return Array.from(title, esc).join("");
    const lower = title.toLowerCase();
    const marked = new Array(title.length).fill(false);
    const at = lower.indexOf(q);
    if (at >= 0) {
      for (let i = at; i < at + q.length; i++)
        marked[i] = true;
    } else {
      let j = 0;
      for (let i = 0; i < title.length && j < q.length; i++) {
        if (lower[i] === q[j]) {
          marked[i] = true;
          j++;
        }
      }
      // Not all of it matched in order (the app was found by its comment or
      // generic name): mark nothing rather than half a word.
      if (j < q.length)
        return Array.from(title, esc).join("");
    }
    const open = "<font color=\"" + root.hot + "\">";
    let out = "", on = false;
    for (let i = 0; i < title.length; i++) {
      if (marked[i] !== on) {
        out += on ? "</font>" : open;
        on = marked[i];
      }
      out += esc(title[i]);
    }
    return on ? out + "</font>" : out;
  }

  // A path as a URL, whatever is in its name.
  function fileUrl(path) {
    return "file://" + path.split("/").map(encodeURIComponent).join("/");
  }

  function screenName() {
    return root.screen ? root.screen.name : "";
  }

  function tap(button) {
    if (button === Qt.RightButton) {
      if (Media.hasPlayer && Media.active.canTogglePlaying)
        Media.active.togglePlaying();
      return;
    }
    switch (mode) {
    case "clip":
      Moments.dismiss();
      return;
    case "notification":
      Moments.dismiss();
      root.view = "inbox";
      return;
    case "alert":
      root.alertShown = root.moment;
      Moments.dismiss();
      root.view = "alert";
      return;
    case "alertCard":
      root.view = "";
      return;
    case "headphones":
      Moments.dismiss();
      Moments.popupRequested("bluetooth", root.screenName());
      return;
    case "downloaded":
      Shelf.open(root.moment.path);
      Moments.dismiss();
      return;
    case "fileDone":
      Shelf.open(root.moment.paths[0]);
      Moments.dismiss();
      return;
    case "shot":
      if (root.moment.open || root.moment.image)
        Quickshell.execDetached(["xdg-open", root.moment.open ?? root.moment.image]);
      Moments.dismiss();
      return;
    // Claude waiting on you: a click takes you to it. Merely working, it
    // doesn't hold the island hostage: the click opens the cards as on the
    // clock, and the sparkle itself jumps to the terminal.
    case "claudeWaiting":
      if (ClaudeCode.current)
        ClaudeCode.focus(ClaudeCode.current.window);
      return;
    case "welcome":
      Moments.dismiss();
      if (root.moment && root.moment.inbox)
        root.view = "inbox";
      return;
    case "ask":
    case "snippets":
    case "drop":
      return;
    case "shelf":
    case "memos":
    case "weather":
      root.view = "today";
      return;
    case "wifiqr":
    case "stopwatch":
    case "quick":
    case "claudeCard":
    case "updatesCard":
    case "downloadCard":
    case "timerCard":
    case "meetingCard":
    case "driveCard":
      root.view = "";
      return;
    case "reminder": {
      // "Done?" — yes: tick it off.
      const i = Notes.items.findIndex(n => !n.done && n.text === root.moment.text);
      if (i >= 0)
        Notes.toggle(i);
      Moments.dismiss();
      return;
    }
    case "answer":
      Moments.dismiss();
      if (!AiChat.open)
        AiChat.toggle();
      return;
    case "player":
    case "today":
    case "inbox":
      root.view = "";
      return;
    case "meeting":
      Calendar.join(root.moment.event);
      Moments.dismiss();
      return;
    case "park":
      // Clicking the picture plays or pauses it; the return button (or SUPER+I)
      // sends the window back.
      if (IslandPark.player)
        IslandPark.player.togglePlaying();
      else
        IslandPark.unpark();
      return;
    case "music":
    case "clock":
      if (Date.now() - root.grabClearedAt < 400)
        return;
      // While a song plays it lives in the island, so clicking the island opens
      // the player. Paused, the player is the bubble's (and the island it melts
      // into on hover, which is the same click), and the island goes back to
      // notifications first, then the calendar.
      if (mode === "music")
        root.view = "player";
      else if (Notifications.count > 0)
        root.view = "inbox";
      else
        root.view = "today";
      return;
    }
    if (root.moment && root.moment.window)
      ClaudeCode.focus(root.moment.window);
    Moments.dismiss();
  }

  // Clicking anywhere else folds the island back up.
  HyprlandFocusGrab {
    windows: [root]
    active: root.mode === "player" || root.mode === "today" || root.mode === "inbox" || root.mode === "search" || root.mode === "alertCard" || root.mode === "ask" || root.mode === "snippets" || root.mode === "shelf" || root.mode === "memos" || root.mode === "wifiqr" || root.mode === "stopwatch" || root.mode === "weather" || root.mode === "quick" || root.mode.endsWith("Card")
    onCleared: {
      // Dragging a file out of the shelf hands the pointer to the drag.
      if (root.shelfDragging)
        return;
      root.grabClearedAt = Date.now();
      root.view = "";
    }
  }

  // The day the Today card is on: today, unless you've scrolled away.
  readonly property date shownDay: {
    const now = Time.now;
    return new Date(now.getFullYear(), now.getMonth(), now.getDate() + dayOffset);
  }

  // Each calendar's colour: the first is the accent; the rest come from a fixed
  // set, the ones furthest in hue from the accent first, so they never blend in.
  readonly property var calPalette: (Skin.creamy ? ["#1f6fb5", "#2e7d32", "#7b3fb0", "#a35c00", "#c2334d"] : ["#7ab8f5", "#8ad79a", "#c79af0", "#f0c674", "#f0808f"]).map(h => Qt.color(h)).sort((a, b) => root.hueGap(b) - root.hueGap(a))

  function hueGap(c) {
    const d = Math.abs(c.hsvHue - root.hot.hsvHue);
    return Math.min(d, 1 - d);
  }

  function calColor(i) {
    return i === 0 ? root.hot : root.calPalette[(i - 1) % root.calPalette.length];
  }

  // The Today card's events: those of the day it's showing, at most four.
  readonly property var dayEvents: Calendar.forDay(shownDay).slice(0, 4)

  readonly property string shownDayLabel: Qt.formatDateTime(shownDay, "dddd, d MMMM") + (dayOffset === 0 ? "" : " · " + shownDayAway.toLowerCase())
  readonly property string shownDayAway: {
    const n = Math.abs(dayOffset);
    if (n === 0)
      return "Today";
    if (n === 1)
      return dayOffset > 0 ? "Tomorrow" : "Yesterday";
    return dayOffset > 0 ? "In " + n + " days" : n + " days ago";
  }

  // The month grid: six Monday-first weeks. Arrows flip it; scrolling or
  // clicking a day moves the picked day, and the month follows.
  property int monthOffset: 0

  onDayOffsetChanged: {
    const now = Time.now;
    monthOffset = (shownDay.getFullYear() - now.getFullYear()) * 12 + shownDay.getMonth() - now.getMonth();
  }

  // Which way the month last moved (1 forward, -1 back), for the grid's slide.
  signal monthSlide
  property int monthStep: 0
  property int lastMonthOffset: 0
  onMonthOffsetChanged: {
    monthStep = monthOffset > lastMonthOffset ? 1 : -1;
    lastMonthOffset = monthOffset;
    monthSlide();
  }

  readonly property date shownMonth: {
    const now = Time.now;
    return new Date(now.getFullYear(), now.getMonth() + monthOffset, 1);
  }

  readonly property var monthDays: {
    const now = Time.now;
    const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const first = shownMonth;
    const out = [];
    for (let i = 0; i < 42; i++) {
      const d = new Date(first.getFullYear(), first.getMonth(), 1 - (first.getDay() + 6) % 7 + i);
      out.push({
        day: d.getDate(),
        inMonth: d.getMonth() === first.getMonth(),
        today: d.toDateString() === now.toDateString(),
        picked: root.dayOffset !== 0 && d.toDateString() === shownDay.toDateString(),
        cals: Calendar.busyDays[Calendar.dayKey(d)] ?? [],
        offset: Math.round((d.getTime() - midnight) / 86400000)
      });
    }
    return out;
  }

  // --------------------------------------------------------- layer anatomy
  // One mode's content. Hidden layers shrink away quickly; the incoming one
  // waits a beat for the island to start moving, then grows in with a little
  // overshoot.
  component Layer: Item {
    id: lyr

    required property string key
    readonly property bool shown: root.activeKey === key

    x: (parent.width - root.tailNow - width) / 2
    y: 0
    // Each layer keeps its own size, so one that is leaving doesn't stretch
    // to fit whatever is arriving.
    width: root.sizeFor(key)[0]
    height: root.sizeFor(key)[1]
    opacity: 0
    scale: 0.88
    visible: opacity > 0.01

    // The island's motion when it changes what it shows:
    //   swallow  what is leaving blurs as it shrinks and fades, as if the
    //            island takes it in;
    //   cascade  a card arrives top to bottom, its rows showing one after
    //            another behind a soft edge that runs down it.
    // The effect is only switched on while one of those runs; a layer at rest
    // is drawn as it always was.
    property real haze: 0      // 0..1, while leaving
    property real reveal: 1    // 0..1, while a card arrives
    readonly property bool tall: height > root.compactH + 12
    readonly property int revealEdge: 56

    layer.enabled: lyr.haze > 0 || lyr.reveal < 1
    layer.effect: MultiEffect {
      blurEnabled: lyr.haze > 0
      blurMax: 24
      blur: lyr.haze * 0.55
      maskEnabled: lyr.reveal < 1
      maskSource: revealMask
      // Shown where the mask is above half, with the edge softened across
      // the whole ramp.
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1
    }

    // White down to the reveal line, fading out over revealEdge below it.
    Item {
      id: revealMask
      width: lyr.width
      height: lyr.height
      visible: false
      layer.enabled: lyr.reveal < 1

      Rectangle {
        width: parent.width
        height: parent.height + lyr.revealEdge
        y: (lyr.reveal - 1) * height
        gradient: Gradient {
          GradientStop {
            position: 0
            color: "white"
          }
          GradientStop {
            position: revealMask.height / Math.max(1, revealMask.height + lyr.revealEdge)
            color: "white"
          }
          GradientStop {
            position: 1
            color: "transparent"
          }
        }
      }
    }

    states: State {
      name: "on"
      when: lyr.shown
      PropertyChanges {
        lyr.opacity: 1
        lyr.scale: 1
      }
    }

    transitions: [
      Transition {
        to: "on"
        ParallelAnimation {
          PropertyAction {
            target: lyr
            property: "haze"
            value: 0
          }
          SequentialAnimation {
            PauseAnimation {
              duration: 140
            }
            NumberAnimation {
              property: "opacity"
              duration: 360
              easing.type: Easing.OutQuad
            }
          }
          SequentialAnimation {
            PauseAnimation {
              duration: 80
            }
            NumberAnimation {
              property: "scale"
              duration: root.morphMs
              easing.type: Easing.BezierSpline
              easing.bezierCurve: root.popCurve
            }
          }
          // Cards only; the compact faces just cross over.
          SequentialAnimation {
            PropertyAction {
              target: lyr
              property: "reveal"
              value: lyr.tall ? 0 : 1
            }
            PauseAnimation {
              duration: 120
            }
            NumberAnimation {
              target: lyr
              property: "reveal"
              to: 1
              duration: lyr.tall ? 520 : 0
              easing.type: Easing.OutCubic
            }
          }
        }
      },
      Transition {
        from: "on"
        ParallelAnimation {
          // A card empties from the bottom up, quicker than it filled.
          SequentialAnimation {
            NumberAnimation {
              target: lyr
              property: "reveal"
              from: 1
              to: lyr.tall ? 0.25 : 1
              duration: lyr.tall ? 220 : 0
              easing.type: Easing.InCubic
            }
            PropertyAction {
              target: lyr
              property: "reveal"
              value: 1
            }
          }
          NumberAnimation {
            property: "opacity"
            duration: 200
            easing.type: Easing.OutQuad
          }
          NumberAnimation {
            property: "scale"
            duration: 380
            easing.type: Easing.InOutQuad
          }
          SequentialAnimation {
            NumberAnimation {
              target: lyr
              property: "haze"
              from: 0
              to: 1
              duration: 200
              easing.type: Easing.OutQuad
            }
            PropertyAction {
              target: lyr
              property: "haze"
              value: 0
            }
          }
        }
      }
    ]
  }

  component Art: ClippingRectangle {
    id: art

    property real corner: Theme.corner(6)

    radius: corner
    color: root.hot

    // Shown when the player offers no cover art.
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop {
          position: 0
          color: root.hot
        }
        GradientStop {
          position: 1
          color: Qt.darker(root.hot, 2.4)
        }
      }
    }

    Image {
      anchors.fill: parent
      source: Media.artUrl
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      sourceSize.width: art.width * 3
      sourceSize.height: art.height * 3
      smooth: true
      mipmap: true
      visible: status === Image.Ready
    }
  }

  // A thin ring that fills as the focus session goes on.
  component Ring: Shape {
    id: ring

    property real progress: Tones.timerProgress
    property real thickness: 2.5
    property color tone: root.hot

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeColor: root.veil(0.16)
      strokeWidth: ring.thickness
      fillColor: "transparent"
      PathAngleArc {
        centerX: ring.width / 2
        centerY: ring.height / 2
        radiusX: ring.width / 2 - ring.thickness
        radiusY: ring.height / 2 - ring.thickness
        startAngle: 0
        sweepAngle: 360
      }
    }

    ShapePath {
      strokeColor: ring.tone
      strokeWidth: ring.thickness
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: ring.width / 2
        centerY: ring.height / 2
        radiusX: ring.width / 2 - ring.thickness
        radiusY: ring.height / 2 - ring.thickness
        startAngle: -90
        sweepAngle: Math.max(1, 360 * (1 - ring.progress))
      }
    }
  }

  // A download: fills as it goes, or circles until the size is known.
  component DownloadRing: Ring {
    id: dlRing

    property real spin: 0
    readonly property bool unknown: Downloads.progress < 0

    progress: unknown ? 0.72 : 1 - Downloads.progress
    rotation: unknown ? spin : 0

    NumberAnimation on spin {
      running: Downloads.downloading && dlRing.unknown
      loops: Animation.Infinite
      from: 0
      to: 360
      duration: 1300
    }
  }

  // A small rounded button inside a card.
  component Chip: Rectangle {
    id: chip

    property string label
    property bool strong: false
    signal pressed

    anchors.verticalCenter: parent.verticalCenter
    width: chipLabel.implicitWidth + 22
    height: 26
    radius: Theme.corner(13)
    // Neon: a strong chip is a dark button outlined and lettered in the
    // signal colour, like the control center's tiles, not a solid block.
    readonly property bool neonStrong: Skin.neon && strong
    color: neonStrong ? Qt.rgba(root.hot.r, root.hot.g, root.hot.b, chipArea.containsMouse ? 0.26 : 0.14) : strong ? (chipArea.containsMouse ? Qt.lighter(root.hot, 1.1) : root.hot) : chipArea.containsMouse ? root.veil(0.2) : root.veil(0.11)
    border.width: neonStrong ? 1 : 0
    border.color: root.hot

    Behavior on color {
      ColorAnimation {
        duration: 140
      }
    }

    Ink {
      id: chipLabel
      anchors.centerIn: parent
      text: chip.label
      font.pixelSize: Theme.smallSize + 1
      font.bold: true
      color: chip.neonStrong ? root.hot : chip.strong ? root.hotInk : root.ink
    }

    MouseArea {
      id: chipArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.pressed()
    }
  }

  component Ink: Text {
    renderType: Theme.textRender
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: Theme.fontSize
    color: root.ink
    elide: Text.ElideRight
  }
  component SkyInk: Ink {
    color: root.skyInk
  }

  // A small button on a card: a copy format, "Open", and so on.
  component ClipPill: Rectangle {
    id: pill

    property string label: ""
    property bool main: false
    signal activated

    implicitWidth: pillText.implicitWidth + 22
    height: 24
    radius: Theme.corner(12)
    readonly property bool neonMain: Skin.neon && main
    color: neonMain ? Qt.rgba(root.hot.r, root.hot.g, root.hot.b, pillMouse.containsMouse ? 0.26 : 0.14) : main ? root.hot : pillMouse.containsMouse ? root.veil(0.18) : root.veil(0.09)
    border.width: neonMain ? 1 : 0
    border.color: root.hot

    Behavior on color {
      ColorAnimation {
        duration: 120
      }
    }

    Ink {
      id: pillText
      anchors.centerIn: parent
      text: pill.label
      font.pixelSize: Theme.smallSize + 1
      color: pill.neonMain ? root.hot : pill.main ? root.hotInk : root.ink
    }

    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.activated()
    }
  }

  // ------------------------------------------------------------- the island
  // The island is always centred on its own; bubbles and dots (timer, Claude,
  // download, keep awake, mic, camera) line up to its right and never push it
  // aside. Its own count sections (notifications, shelf, notes) are part of it.
  readonly property real targetIslandWidth: size[0] + tailTarget
  // Where the slim island sits, and in the Dynamic island skin always the pill.
  readonly property int homeY: Theme.pillTop

  // Dynamic island: the tab is centred as a whole, so the pill gives way to what
  // sits either side of it. Not for the shapes that have to be dead centre: the
  // cards, the terminal, the parked window and the quick actions.
  readonly property real dotsTarget: {
    const w = (IdleInhibit.enabled ? 13 : 0) + (Privacy.micInUse ? 14 : 0) + (Privacy.camInUse ? 14 : 0);
    return Skin.island && w > 0 ? w + 10 : w;
  }
  property real dotsNow: dotsTarget
  Behavior on dotsNow {
    NumberAnimation {
      duration: root.morphMs
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.shapeCurve
    }
  }
  readonly property real barShift: Skin.island ? (claudeWide.width - bubbleRow.width - dotsNow) / 2 : 0
  readonly property bool deadCentre: dropped || ["term", "park", "quick"].includes(mode)
  property real shiftShare: deadCentre ? 0 : 1
  Behavior on shiftShare {
    NumberAnimation {
      duration: root.morphMs
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.shapeCurve
    }
  }

  // How far the island and its bubbles reach right of the screen's centre; the
  // bar leaves that much free for clicks (Bar.qml).
  readonly property real rightReach: Math.max(targetGroupWidth - targetIslandWidth / 2, grownTarget / 2)

  // What takes input: the island and its satellites. Sized from where the
  // island is *going*, so the input region changes once per mode rather than
  // on every animation frame.
  readonly property real targetGroupWidth: (dropped ? home.restWidth : size[0]) + rightBubbles + tailTarget + dotsTarget

  // Unread notifications: the island grows a section on its right with the
  // bell and a count. They never pop open on arrival; the bell just hops.
  // Only on the slim island — the big cards have their own layout.
  readonly property bool noteShown: Notifications.count > 0 && !Notifications.doNotDisturb && slim && !Skin.island
  readonly property bool shelfShown: Shelf.count > 0 && slim && !Skin.island
  readonly property real shelfTailTarget: shelfShown ? shelfRow.implicitWidth + 24 : 0
  readonly property real tailTarget: (noteShown ? noteRow.implicitWidth + 24 : 0) + shelfTailTarget
  property real shelfTailNow: shelfTailTarget
  Behavior on shelfTailNow {
    NumberAnimation {
      duration: root.morphMs
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.shapeCurve
    }
  }

  // The same value, animated in step with the island's width, so the main
  // content can stay centred in whatever isn't the tail.
  property real tailNow: tailTarget
  Behavior on tailNow {
    NumberAnimation {
      duration: root.morphMs
      easing.type: Easing.BezierSpline
      easing.bezierCurve: root.shapeCurve
    }
  }

  Item {
    id: hit
    x: (Skin.island && (root.dropped || !root.deadCentre) ? (root.width - root.targetGroupWidth - root.leftReach) / 2 : (root.width - root.targetIslandWidth) / 2 - root.leftReach) - 4
    y: 0
    width: root.targetGroupWidth + root.leftReach + 8
    height: root.homeY + (root.dropped ? root.compactH : Math.max(root.size[1], root.compactH)) + 6
  }

  // While a song plays on the slim island, a halo in the cover's colour that
  // breathes with the low end (the two lowest bars of the visualiser, from
  // the music view or its hover peek). Still, though tinted, under Do not
  // disturb; off while paused or while a card is open.
  readonly property bool musicGlowing: mode === "music" && Media.playing && settled
  readonly property real beat: {
    const v = activeKey === "peek" ? peekSpectrum.values : musicSpectrum.values;
    if (!v || v.length === 0)
      return 0;
    return Math.max(v[0] ?? 0, v[1] ?? 0);
  }
  readonly property real musicGlow: Notifications.doNotDisturb ? 0.34 : 0.26 + 0.46 * Math.min(1, beat)

  // Soft coloured light under the island while charging or thinking.
  Rectangle {
    id: glowSource
    x: Skin.island ? homeTab.x : shape.x
    y: Skin.island ? 0 : shape.y
    width: Skin.island ? homeTab.width : shape.width
    height: Skin.island ? homeTab.height : shape.height
    radius: Skin.island ? homeTab.radius : shape.radius
    visible: false
    // Only rendered while it can be seen; otherwise it would redraw on every
    // frame of every morph for nothing.
    layer.enabled: glow.visible
    color: root.mode === "charging" ? root.good : root.mode === "player" || root.mode === "music" ? root.tint : root.mode === "alert" || root.mode === "alertCard" ? root.alertColor : root.mode === "claudeWaiting" ? root.amber : root.hot
  }

  MultiEffect {
    id: glow
    z: Skin.island ? -52 : 0
    visible: opacity > 0.01
    anchors.fill: glowSource
    source: glowSource
    blurEnabled: true
    blur: 1.0
    blurMax: 32
    autoPaddingEnabled: true
    // The player's glow waits for the morph to finish; blurring a resizing
    // shape every frame is what made this stutter before.
    // Not under frosted cream, where it would show through and muddy it.
    opacity: Skin.frosted ? 0 : root.mode === "charging" || (root.mode === "claudeWaiting" && root.settled) ? 0.7 : root.mode === "player" && root.settled && Media.hasCoverTint ? 0.42 : root.musicGlowing ? root.musicGlow : 0

    // Quick while it follows the beat, slow for everything else.
    Behavior on opacity {
      NumberAnimation {
        duration: root.musicGlowing ? 110 : Theme.motionAmbient
        easing.type: Easing.OutQuad
      }
    }
  }

  // A thin light rim and, outside it, a few ever fainter outlines that read as
  // a soft halo, so the island keeps its shape on a black wallpaper too. Plain
  // outlines rather than a blur: they follow every resize for free, where
  // blurring a moving shape is what used to make the island stutter.
  readonly property color rim: Skin.creamy ? Qt.rgba(ink.r, ink.g, ink.b, 0.12) : Qt.rgba(1, 1, 1, 0.2)

  // What the island and its bubbles are made of: solid black, except in the
  // Mist skin, where the same shape is a dark smoked glass, tinted by the
  // wallpaper, that lets a little of what's behind it through. Not while it's
  // the terminal's or the TV's shape, which are solid themselves.
  readonly property color body: paper ? Theme.cream : Skin.cream ? Theme.creamInk : Skin.mist ? Qt.rgba(Theme.base.r * 0.55, Theme.base.g * 0.55, Theme.base.b * 0.55, 0.78) : "#050403"

  // Neon skin (Skin.qml): the island keeps its black but trades the rounded
  // pill for cut corners, a neon underline and a glow in the colour of what
  // it is saying. Not while it's the terminal's or the TV's shape, which keep
  // their own corners so the hand-off has no seam.
  readonly property bool neonCut: Skin.neon && mode !== "term" && mode !== "park"
  readonly property real neonCutSize: shape.height > 60 ? 16 : 10
  readonly property color neonEdge: {
    if (mode === "music" || mode === "player" || mode === "peek")
      return Theme.neonLive;
    if (mode === "charging")
      return Theme.good;
    if (mode === "claudeWaiting")
      return Theme.neonHazard;
    if (mode === "alert" || mode === "alertCard")
      return alertColor;
    return Theme.neonInfo;
  }

  // Glass: three soft white rings. Neon: one-pixel rings in the edge colour,
  // fading out evenly (na), the same glow as the bar's pills.
  readonly property var glassRings: [
    {
      d: 1.5,
      a: 0.09
    },
    {
      d: 3,
      a: 0.045
    },
    {
      d: 5,
      a: 0.02
    }
  ]
  readonly property var neonRings: [[1, 0.22], [2, 0.13], [3, 0.08], [4, 0.05], [5, 0.03], [6, 0.015]].map(r => ({
        d: r[0],
        a: 0,
        na: r[1]
      }))

  Repeater {
    model: root.neonCut ? root.neonRings : Skin.creamy ? [] : root.glassRings

    delegate: Rectangle {
      required property var modelData

      x: shape.x - modelData.d
      y: shape.y - modelData.d
      width: shape.width + modelData.d * 2
      height: shape.height + modelData.d * 2
      radius: shape.radius + modelData.d
      scale: shape.scale
      color: "transparent"
      border.width: root.neonCut ? 0 : 1.5
      border.color: Qt.rgba(1, 1, 1, modelData.a)

      CutShape {
        visible: root.neonCut
        cut: root.neonCutSize + modelData.d * 0.42
        stroke: Qt.rgba(root.neonEdge.r, root.neonEdge.g, root.neonEdge.b, modelData.na ?? modelData.a * 3.2)
      }
      // Gone while the island is the terminal's shape, which has no halo, and
      // while it is part of what hangs from the Dynamic island's line.
      opacity: root.mode === "term" || Skin.island ? 0 : 1
      Behavior on opacity {
        NumberAnimation {
          duration: 200
        }
      }
      transform: [
        Translate {
          x: root.nudge
          y: islandDrop.y
        },
        Scale {
          origin.x: width / 2
          origin.y: height / 2
          xScale: 1 + root.stretch / Math.max(1, width)
          yScale: 1 - root.stretch * 0.006
        }
      ]
    }
  }

  // Cream: the island hangs from the line on a tab of its own, which grows with
  // it into every card, and the bubbles and dots beside it share a second one
  // that starts underneath it.
  Item {
    anchors.fill: parent
    visible: Skin.cream
    layer.enabled: Skin.frosted
    // Thicker behind an open card, which has paragraphs to read.
    opacity: shape.height > 60 ? Theme.creamPanel : Theme.creamBar
    Behavior on opacity {
      NumberAnimation {
        duration: Theme.motionBase
      }
    }

    CreamTab {
      readonly property real end: Math.max(root.bubblesRight, IdleInhibit.enabled ? dot.x + dot.width : 0, Privacy.micInUse ? micDot.x + micDot.width : 0, Privacy.camInUse ? camDot.x + camDot.width : 0)
      visible: Skin.cream && end > shape.x + shape.width + 4
      x: shape.x + shape.width / 2
      width: end + 8 - x
      height: Theme.creamLine + (Theme.creamTab - Theme.creamLine) * Skin.drop
    }
    CreamTab {
      x: shape.x + root.nudge
      width: shape.width
      height: Math.max(Theme.creamLine, Theme.creamLine + (shape.y + shape.height + 1 - Theme.creamLine) * Skin.drop + islandDrop.y)
      radius: shape.radius
    }
  }

  // Dynamic island: one tab under everything, from Claude on the left to the last
  // of the dots on the right, grown round whatever is out of it (grownWidth,
  // grownBottom). The slim messages, the quick actions, the terminal and the
  // parked window hang on it too.
  HomeTab {
    id: homeTab
    readonly property real end: root.bubblesRight + root.dotsNow
    z: -50
    follow: true
    hollow: root.termAside ? IslandTerm.top + IslandTerm.radius : 0
    edge: Qt.rgba(1, 1, 1, Skin.creamy || Skin.islandBorder ? 0 : 0.14 * root.grownShare)
    readonly property real middle: root.width / 2 + root.nudge
    x: Math.min(pillX, claudeWide.x, root.dropped || root.guest ? middle - root.grownWidth / 2 : pillX)
    width: Math.max(pillX + pillWidth, end, root.dropped || root.guest ? middle + root.grownWidth / 2 : 0) - x
  }

  // A thin accent line that the pill hangs on: in along the screen's top edge out
  // of nothing, down one side, round the bottom, up the other and out again.
  // Black only; cream has PaperRim.
  component TabRim: Shape {
    id: rim
    property real r: 14
    property real thick: 2
    property real trail: 110
    // The rounded joints with the screen's edge, as on cream.
    readonly property real f: Math.max(0, Math.min(13, height - r - thick))
    preferredRendererType: Shape.CurveRenderer

    // The pill's black, out into the joints. Its edge runs under the middle of
    // the line, or it shows as a dark fringe outside it.
    ShapePath {
      fillColor: Theme.islandBody
      strokeWidth: -1

      PathSvg {
        path: {
          const w = rim.width, y = rim.thick + rim.f, f = rim.f, m = rim.thick / 2, g = (f + m) * 0.5523;
          const joint = (x, s) => `M ${x + s * 3} 0 L ${x - s * f} 0 L ${x - s * f} ${m} C ${x - s * (f - g)} ${m} ${x + s * m} ${y - g} ${x + s * m} ${y} L ${x + s * 3} ${y} Z`;
          return joint(0, 1) + " " + joint(w, -1);
        }
      }
    }

    ShapePath {
      fillColor: Theme.accent
      strokeWidth: -1

      PathSvg {
        path: {
          // One side of the line: the pill's outline, `d` further in.
          const w = rim.width, h = rim.height, f = rim.f, y = rim.thick + f;
          const at = d => {
            const q = Math.max(0, rim.r - d);
            return {
              l: d,
              r: w - d,
              b: h - d,
              t: rim.thick - d,
              g: (f + d) * 0.5523,
              q: q,
              k: q * 0.4477
            };
          };
          const o = at(0), i = at(rim.thick);
          return `M ${-f} ${o.t} C ${-f + o.g} ${o.t} ${o.l} ${y - o.g} ${o.l} ${y} L ${o.l} ${o.b - o.q} C ${o.l} ${o.b - o.k} ${o.l + o.k} ${o.b} ${o.l + o.q} ${o.b}` //
          + ` L ${o.r - o.q} ${o.b} C ${o.r - o.k} ${o.b} ${o.r} ${o.b - o.k} ${o.r} ${o.b - o.q}` //
          + ` L ${o.r} ${y} C ${o.r} ${y - o.g} ${w + f - o.g} ${o.t} ${w + f} ${o.t}` //
          + ` L ${w + f} ${i.t} C ${w + f - i.g} ${i.t} ${i.r} ${y - i.g} ${i.r} ${y} L ${i.r} ${i.b - i.q} C ${i.r} ${i.b - i.k} ${i.r - i.k} ${i.b} ${i.r - i.q} ${i.b}` //
          + ` L ${i.l + i.q} ${i.b} C ${i.l + i.k} ${i.b} ${i.l} ${i.b - i.k} ${i.l} ${i.b - i.q}` //
          + ` L ${i.l} ${y} C ${i.l} ${y - i.g} ${-f + i.g} ${i.t} ${-f} ${i.t} Z`;
        }
      }
    }

    RimTrail {
      // A pixel under the joint, so rounding never opens a gap.
      x: 1 - rim.f - width
      width: rim.trail
      height: rim.thick
      toLeft: true
    }
    RimTrail {
      x: rim.width + rim.f - 1
      width: rim.trail
      height: rim.thick
    }
  }

  component RimTrail: Rectangle {
    id: tr
    property bool toLeft: false
    readonly property color ink: Theme.accent
    readonly property color clear: Qt.rgba(ink.r, ink.g, ink.b, 0)
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop {
        position: 0
        color: tr.toLeft ? tr.clear : tr.ink
      }
      GradientStop {
        position: 1
        color: tr.toLeft ? tr.ink : tr.clear
      }
    }
  }

  // The same on cream, where a hard accent line reads as a second box. The paper
  // itself sweeps out along the screen's edge, tapering to nothing, and flows
  // down into the pill's sides; the accent is a hairline just inside the
  // paper's edge (on the edge it smears into the wallpaper), full along the
  // bottom and melting away up the sides.
  component PaperRim: Shape {
    id: paperRim
    property real r: 14
    property real thick: 1
    property real inset: 2
    property real trail: 150
    readonly property color clear: Qt.rgba(Theme.islandBody.r, Theme.islandBody.g, Theme.islandBody.b, 0)
    // Where along the whole width the tips have faded in.
    readonly property real tip: trail * 0.55 / (width + trail * 2)
    // How thick the paper is where the sweep turns down, and that turn's radius.
    readonly property real lip: Math.min(2.5, height / 8)
    readonly property real f: Math.max(0, Math.min(13, height - r - lip))
    preferredRendererType: Shape.CurveRenderer

    // The two sweeps, a pixel under the pill so rounding never opens a gap.
    ShapePath {
      strokeWidth: -1
      fillGradient: LinearGradient {
        x1: -paperRim.trail
        y1: 0
        x2: paperRim.width + paperRim.trail
        y2: 0
        GradientStop {
          position: 0
          color: paperRim.clear
        }
        GradientStop {
          position: paperRim.tip
          color: Theme.islandBody
        }
        GradientStop {
          position: 1 - paperRim.tip
          color: Theme.islandBody
        }
        GradientStop {
          position: 1
          color: paperRim.clear
        }
      }

      PathSvg {
        path: {
          const w = paperRim.width, t = paperRim.trail, l = paperRim.lip, f = paperRim.f, k = f * 0.4477;
          const side = (x, s) => `M ${x + s} 0 L ${x - s * t} 0 C ${x - s * t * 0.6} 0 ${x - s * (f + t * 0.25)} ${l} ${x - s * f} ${l}` //
          + ` C ${x - s * k} ${l} ${x} ${l + k} ${x} ${l + f} L ${x + s} ${l + f} Z`;
          return side(0, 1) + " " + side(w, -1);
        }
      }
    }

    ShapePath {
      strokeWidth: -1
      fillGradient: LinearGradient {
        x1: 0
        y1: paperRim.lip
        x2: 0
        y2: Math.max(paperRim.lip + 1, paperRim.height - paperRim.inset - paperRim.thick)
        GradientStop {
          position: 0
          color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0)
        }
        GradientStop {
          position: 0.55
          color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
        }
        GradientStop {
          position: 1
          color: Theme.accent
        }
      }

      PathSvg {
        path: {
          const w = paperRim.width, h = paperRim.height, l = paperRim.lip, f = paperRim.f;
          // The paper's edge, `d` further in: down the left, and back up the right.
          const at = d => {
            const q = Math.max(0, paperRim.r - d), g = f + d;
            return {
              a: d,
              z: w - d,
              t: l - d,
              b: h - d,
              q: q,
              k: q * 0.4477,
              g: g * 0.5523
            };
          };
          const o = at(paperRim.inset), i = at(paperRim.inset + paperRim.thick), y = l + f;
          return `M ${-f} ${o.t} C ${-f + o.g} ${o.t} ${o.a} ${y - o.g} ${o.a} ${y}` //
          + ` L ${o.a} ${o.b - o.q} C ${o.a} ${o.b - o.k} ${o.a + o.k} ${o.b} ${o.a + o.q} ${o.b}` //
          + ` L ${o.z - o.q} ${o.b} C ${o.z - o.k} ${o.b} ${o.z} ${o.b - o.k} ${o.z} ${o.b - o.q}` //
          + ` L ${o.z} ${y} C ${o.z} ${y - o.g} ${w + f - o.g} ${o.t} ${w + f} ${o.t}` //
          + ` L ${w + f} ${i.t} C ${w + f - i.g} ${i.t} ${i.z} ${y - i.g} ${i.z} ${y}` //
          + ` L ${i.z} ${i.b - i.q} C ${i.z} ${i.b - i.k} ${i.z - i.k} ${i.b} ${i.z - i.q} ${i.b}` //
          + ` L ${i.a + i.q} ${i.b} C ${i.a + i.k} ${i.b} ${i.a} ${i.b - i.k} ${i.a} ${i.b - i.q}` //
          + ` L ${i.a} ${y} C ${i.a} ${y - i.g} ${-f + i.g} ${i.t} ${-f} ${i.t} Z`;
        }
      }
    }
  }

  // How far down it hangs, from the screen's edge.
  readonly property real tabHeight: Math.max(Theme.creamLine, Theme.creamLine + (Theme.creamTab - Theme.creamLine) * Skin.drop + islandDrop.y)

  // The pill's part of it, leaning and stretching with the pill.
  component HomeTab: CreamTab {
    property bool follow: false
    visible: Skin.island && opacity > 0.01
    readonly property real pillX: home.x + root.nudge - root.stretch / 2
    readonly property real pillWidth: home.width + root.stretch
    x: pillX
    width: pillWidth
    height: follow ? Math.max(root.tabHeight, root.grownBottom + 1 + islandDrop.y) : root.tabHeight
    radius: follow && ["term", "park", "quick"].includes(root.mode) ? shape.radius : 14 + 8 * (follow ? root.grownShare : 0)
  }

  // On cream the terminal's black starts under a strip of the paper, as it does
  // once the terminal itself is there.
  Rectangle {
    visible: Skin.island && Skin.creamy && root.mode === "term" && shape.height > 60
    z: 1
    x: shape.x + shape.width / 2 - width / 2
    y: Theme.growTop - 2
    width: shape.width
    height: IslandTerm.top + IslandTerm.radius - y
    color: Theme.islandBody
  }

  Rectangle {
    id: shape

    x: (root.width - width) / 2 + root.barShift * root.shiftShare
    y: root.dropped ? Theme.growTop : root.mode === "term" ? IslandTerm.top : root.homeY
    width: root.size[0] + root.tailTarget
    height: root.size[1]
    // The terminal's corners while covering it, so the hand-off has no seam.
    radius: root.neonCut ? 0 : Math.min(height / 2, root.mode === "term" ? IslandTerm.radius : root.mode === "park" ? IslandPark.radius + IslandPark.frame : Skin.island ? 22 : 30)
    color: root.neonCut || root.termAside ? "transparent" : root.mode === "term" || root.mode === "park" || (Skin.creamy && Skin.island && root.mode === "weather") ? "#050403" : root.paper || Skin.island ? "transparent" : root.body
    border.width: root.neonCut ? 0 : 1
    // No rim while it's the terminal's shape, so the hand-over has no seam.
    border.color: root.mode === "term" || Skin.cream || Skin.island ? "transparent" : root.rim
    clip: true
    scale: tapArea.pressed ? 0.96 : 1
    transform: [
      Translate {
        id: islandDrop
        x: root.nudge
        y: Welcome.entrance ? -60 : 0
      },
      Scale {
        origin.x: shape.width / 2
        origin.y: shape.height / 2
        xScale: 1 + root.stretch / Math.max(1, shape.width)
        yScale: 1 - root.stretch * 0.006
      }
    ]

    // The Neon slab and its underline, under everything the island shows.
    CutShape {
      visible: root.neonCut
      cut: root.neonCutSize
      fill: "#000000"
      stroke: Qt.rgba(root.neonEdge.r, root.neonEdge.g, root.neonEdge.b, 0.55)
    }
    // Open as a card: a neon line along the top as well.
    Rectangle {
      visible: root.neonCut
      x: root.neonCutSize
      y: 0
      width: shape.width - root.neonCutSize
      height: 2
      color: root.neonEdge
      opacity: shape.height > 60 ? 1 : 0
      Behavior on opacity {
        NumberAnimation {
          duration: Theme.motionBase
        }
      }
    }
    Rectangle {
      visible: root.neonCut
      x: 0
      y: shape.height - 2
      width: shape.width - root.neonCutSize
      height: 2
      color: root.neonEdge
      Behavior on color {
        ColorAnimation {
          duration: Theme.motionBase
        }
      }
    }

    Behavior on y {
      enabled: Skin.island
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }
    Behavior on width {
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }
    Behavior on height {
      NumberAnimation {
        duration: root.quickResize ? 200 : root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.quickResize ? [0.2, 0.8, 0.2, 1, 1, 1] : root.shapeCurve
      }
    }
    Behavior on scale {
      NumberAnimation {
        duration: 380
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
      }
    }

    // Only the main content peeks. Resting on the bell, shelf or note count
    // must not, or the island would widen and carry the count away from the
    // pointer just as you click it.
    HoverHandler {
      id: islandHover

      readonly property bool overContent: hovered && point.position.x < shape.width - root.tailNow

      onOverContentChanged: {
        if (overContent)
          peekDelay.restart();
        else if (!root.peekWanted)
          peekDelay.stop();
      }
      onHoveredChanged: {
        if (!hovered)
          root.cancelPeek();
      }
    }

    // ------------------------------------------------------------- edge light
    // When the island opens into a card or closes back to its pill, a short
    // white light runs once round the outline and fades. Nothing else lights
    // it: hovering doesn't. It never takes a click.
    Item {
      id: pointerLight

      // How far round the edge the light is (0..1; -1 when not running).
      property real sweepT: -1
      readonly property bool sweeping: sweepT >= 0
      readonly property bool on: sweeping
      readonly property point lap: perimeterAt(sweepT, width, height)
      readonly property real px: lap.x
      readonly property real py: lap.y

      // The island's height when it last settled: a big change is an open or
      // a close; a small one (clock to music) gets no light.
      property real lastHeight: root.compactH

      // A point on the outline, from the top centre clockwise.
      function perimeterAt(t, w, h) {
        let d = Math.max(0, t) * 2 * (w + h);
        const steps = [[w / 2, 1, 0], [h, 0, 1], [w, -1, 0], [h, 0, -1], [w / 2, 1, 0]];
        let x = w / 2, y = 0;
        for (const [len, dx, dy] of steps) {
          const run = Math.min(d, len);
          x += dx * run;
          y += dy * run;
          d -= run;
          if (d <= 0)
            break;
        }
        return Qt.point(x, y);
      }

      SequentialAnimation {
        id: landSweep
        NumberAnimation {
          target: pointerLight
          property: "sweepT"
          from: 0
          to: 1
          duration: 950
          easing.type: Easing.InOutCubic
        }
        PropertyAction {
          target: pointerLight
          property: "sweepT"
          value: -1
        }
      }

      Connections {
        target: root
        function onSettledChanged() {
          if (!root.settled)
            return;
          // Not while covering the terminal: the light runs once the island
          // is back on its pill.
          // Nor in Cream or the Dynamic island, where the card has no top edge to
          // run along.
          if (root.mode !== "term" && !Skin.hanging && Math.abs(root.size[1] - pointerLight.lastHeight) > 12)
            landSweep.restart();
          pointerLight.lastHeight = root.size[1];
        }
      }

      anchors.fill: parent
      z: 20
      opacity: on ? 1 : 0
      visible: opacity > 0.01
      enabled: false

      Behavior on opacity {
        NumberAnimation {
          duration: 260
          easing.type: Easing.OutCubic
        }
      }

      // Where the light is: a point riding round the outline. Moved directly
      // every frame; no easing on top, which would restart each frame.
      Item {
        id: pool
        x: pointerLight.px - 130
        y: pointerLight.py - 130
        width: 260
        height: 260
      }

      // The outline, lit only near the light: the rim is masked by a soft
      // round spot.
      Rectangle {
        id: rimSource
        anchors.fill: parent
        radius: shape.radius
        color: "transparent"
        border.width: root.neonCut ? 0 : 1.5
        border.color: Qt.rgba(1, 1, 1, 0.85)
        visible: false
        layer.enabled: true

        // Neon: the light follows the cut outline and runs in the palette's
        // two neon colours, starting in the info one and arriving in the
        // live one as it goes round.
        CutShape {
          visible: root.neonCut
          cut: root.neonCutSize
          strokeWidth: 2
          readonly property real t: Math.max(0, pointerLight.sweepT)
          stroke: Qt.rgba(Theme.neonInfo.r + (Theme.neonLive.r - Theme.neonInfo.r) * t, Theme.neonInfo.g + (Theme.neonLive.g - Theme.neonInfo.g) * t, Theme.neonInfo.b + (Theme.neonLive.b - Theme.neonInfo.b) * t, 1)
        }
      }

      Item {
        id: rimMask
        anchors.fill: parent
        visible: false
        layer.enabled: true

        // Drawn with the plain renderer: the curve renderer redid the
        // gradient's geometry every frame of the sweep.
        Shape {
          x: pool.x
          y: pool.y
          width: 260
          height: 260

          ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
              centerX: 130
              centerY: 130
              centerRadius: 90
              focalX: 130
              focalY: 130
              GradientStop {
                position: 0
                color: "white"
              }
              GradientStop {
                position: 1
                color: "transparent"
              }
            }
            startX: 0
            startY: 0
            PathLine {
              x: 260
              y: 0
            }
            PathLine {
              x: 260
              y: 260
            }
            PathLine {
              x: 0
              y: 260
            }
            PathLine {
              x: 0
              y: 0
            }
          }
        }
      }

      MultiEffect {
        anchors.fill: parent
        source: rimSource
        maskEnabled: true
        maskSource: rimMask
        opacity: 0.9
      }
    }

    MouseArea {
      id: tapArea
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      pressAndHoldInterval: 450
      onClicked: event => root.tap(event.button)
      onWheel: wheel => root.scrolled(wheel)

      // Held, on the slim island: the quick actions. (Handling this also
      // keeps the release from counting as a click.)
      onPressAndHold: event => {
        if (event.button !== Qt.LeftButton || !root.slim || root.view !== "")
          return;
        Moments.dismiss();
        root.cancelPeek();
        root.quickHover = -1;
        root.quickDragging = true;
        root.view = "quick";
      }
      onPositionChanged: event => {
        if (root.quickDragging)
          root.quickHover = root.quickIndexAt(event.x);
      }
      onReleased: {
        if (!root.quickDragging)
          return;
        root.quickDragging = false;
        const i = root.quickHover;
        root.quickHover = -1;
        if (i >= 0)
          root.quickRun(root.quickActions[i].id, true);
      }
    }

    // ------------------------------------------------- notification tail
    Item {
      id: tail

      anchors.right: parent.right
      anchors.rightMargin: root.shelfTailNow
      y: 0
      width: root.tailNow - root.shelfTailNow
      height: parent.height
      opacity: root.noteShown ? 1 : 0
      visible: width > 0.5

      Behavior on opacity {
        NumberAnimation {
          duration: 260
        }
      }

      // A hairline between the island's content and the count.
      Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 14
        color: root.veil(0.14)
      }

      Row {
        id: noteRow
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: 1
        spacing: 5

        property real bump: 1
        property int lastCount: Notifications.count
        scale: bump

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.bellBadge
          color: root.hot
        }
        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: Notifications.count
          font.bold: true
        }

        // A little hop when another one lands.
        SequentialAnimation {
          id: hop
          NumberAnimation {
            target: noteRow
            property: "bump"
            to: 1.25
            duration: 150
            easing.type: Easing.OutQuad
          }
          NumberAnimation {
            target: noteRow
            property: "bump"
            to: 1
            duration: 520
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.popCurve
          }
        }

        Connections {
          target: Notifications
          function onCountChanged() {
            if (Notifications.count > noteRow.lastCount)
              hop.restart();
            noteRow.lastCount = Notifications.count;
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          Moments.dismiss();
          root.view = "inbox";
        }
      }
    }

    // A camera-shutter flash when a screenshot lands.
    Rectangle {
      id: flash
      anchors.fill: parent
      radius: parent.radius
      color: "white"
      opacity: 0
      z: 10

      NumberAnimation on opacity {
        id: shutter
        running: false
        from: 0.85
        to: 0
        duration: 520
        easing.type: Easing.OutCubic
      }
    }

    // ------------------------------------------------------------- clock
    Layer {
      key: "clock"

      Row {
        id: clockRow
        // The pill in front shows the time in the Dynamic island skin.
        visible: !Skin.island
        anchors.centerIn: parent
        spacing: 8

        ClockFace {
          anchors.verticalCenter: parent.verticalCenter
          text: Time.time
          accent: root.hot
          ink: root.ink
        }
        // The date matches the clock's skin: the LED skins get a stacked
        // label panel in the clock's colour, Plain keeps a line of text.
        DateFace {
          visible: ClockStyle.retro
          anchors.verticalCenter: parent.verticalCenter
          date: Time.now
          accent: ClockStyle.tint(root.hot)
          skin: ClockStyle.skin
          ink: root.ink
        }
        Ink {
          visible: !ClockStyle.retro
          anchors.verticalCenter: parent.verticalCenter
          text: Time.date
          color: root.inkDim
        }

        // Do not disturb: a quiet reminder, since the bar has no bell now.
        Ink {
          font.family: Theme.iconFamily
          visible: Notifications.doNotDisturb
          text: Icons.bellOff
          color: root.inkDim
        }

      }
    }

    // ------------------------------------------------------------- music
    Layer {
      key: "music"

      // Barely rounded, so the cover reads as a cover rather than a blob.
      Art {
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 20
        height: 20
        corner: Theme.corner(4)
      }

      ClockFace {
        anchors.centerIn: parent
        text: Time.time
        accent: root.hot
        ink: root.ink
      }

      Spectrum {
        id: musicSpectrum
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        bars: 4
        maxHeight: 14
        color: root.tint
        active: Media.playing && root.activeKey === "music"
      }
    }

    // ---------------------------------------------------------- hover peek
    Layer {
      key: "peek"

      Item {
        id: peekSlot
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        height: 34

        Art {
          anchors.fill: parent
          visible: root.mode === "music"
          corner: Theme.corner(8)
        }

        Ink {
          font.family: Theme.iconFamily
          anchors.centerIn: parent
          visible: root.mode === "clock"
          text: Weather.ready ? Weather.glyph : Icons.calendar
          font.pixelSize: Theme.iconSize + 8
          color: root.hot
        }
      }

      Column {
        anchors.left: peekSlot.right
        anchors.leftMargin: 11
        anchors.right: peekEnd.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Ink {
          width: parent.width
          text: root.peekTitle
          font.bold: true
          textFormat: Text.PlainText
        }
        Item {
          width: parent.width
          height: peekSubText.implicitHeight

          readonly property bool showVolume: root.volumeShown && Moments.sink !== null

          Ink {
            id: peekSubText
            width: parent.width
            text: root.peekSub
            color: root.inkDim
            font.pixelSize: Theme.smallSize + 1
            textFormat: Text.PlainText
            opacity: parent.showVolume ? 0 : 1

            Behavior on opacity {
              NumberAnimation {
                duration: 140
              }
            }
          }

          // Takes the artist's place while you scroll the volume.
          Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            opacity: parent.showVolume ? 1 : 0

            Behavior on opacity {
              NumberAnimation {
                duration: 140
              }
            }

            Ink {
              font.family: Theme.iconFamily
              anchors.verticalCenter: parent.verticalCenter
              text: Icons.volHigh
              font.pixelSize: Theme.iconSize - 1
              color: root.hot
            }

            Rectangle {
              id: peekVolumeTrack
              anchors.verticalCenter: parent.verticalCenter
              width: 130
              height: 4
              radius: Theme.corner(2)
              color: root.veil(0.16)

              Rectangle {
                height: parent.height
                radius: Theme.corner(2)
                color: root.hot
                width: parent.width * Math.min(1, Moments.sink && Moments.sink.audio ? Moments.sink.audio.volume : 0)

                Behavior on width {
                  NumberAnimation {
                    duration: 120
                  }
                }
              }
            }

            Ink {
              anchors.verticalCenter: parent.verticalCenter
              text: Math.round((Moments.sink && Moments.sink.audio ? Moments.sink.audio.volume : 0) * 100)
              color: root.inkDim
              font.pixelSize: Theme.smallSize + 1
            }
          }
        }
      }

      Item {
        id: peekEnd
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: root.mode === "music" ? peekSpectrum.width : peekRightText.implicitWidth
        height: parent.height

        Spectrum {
          id: peekSpectrum
          anchors.centerIn: parent
          visible: root.mode === "music"
          bars: 4
          maxHeight: 18
          color: root.tint
          active: Media.playing && root.activeKey === "peek" && root.mode === "music"
        }

        Ink {
          id: peekRightText
          anchors.centerIn: parent
          text: root.peekRight
          font.bold: true
          color: root.mode === "clock" ? root.ink : root.hot
        }
      }
    }

    // -------------------------------------------------------- download done
    Layer {
      key: "downloaded"

      readonly property var m: root.moment && root.moment.kind === "downloaded" ? root.moment : null

      Rectangle {
        id: doneBadge
        anchors.left: parent.left
        anchors.leftMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        width: 38
        height: 38
        radius: Theme.corner(12)
        color: root.hot

        Ink {
          font.family: Theme.iconFamily
          anchors.centerIn: parent
          text: Icons.download
          font.pixelSize: Theme.iconSize + 5
          color: root.hotInk
        }
      }

      Column {
        anchors.left: doneBadge.right
        anchors.leftMargin: 12
        anchors.right: doneButtons.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Ink {
          width: parent.width
          text: parent.parent.m ? parent.parent.m.name : ""
          font.bold: true
          textFormat: Text.PlainText
          elide: Text.ElideMiddle
        }
        Ink {
          text: "Download finished"
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }
      }

      Row {
        id: doneButtons
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        spacing: 6

        Chip {
          label: "Open"
          strong: true
          onPressed: {
            Shelf.open(root.moment.path);
            Moments.dismiss();
          }
        }
        Chip {
          label: "Add to shelf"
          onPressed: {
            Shelf.addPaths([root.moment.path]);
            Moments.dismiss();
          }
        }
      }
    }

    // ---------------------------------------------------------- headphones
    Layer {
      id: headphonesLayer
      key: "headphones"

      // Held onto so the card doesn't blank while it shrinks away.
      property var device: null
      readonly property var live: root.moment && root.moment.kind === "headphones" ? root.moment.device : null
      onLiveChanged: if (live)
        device = live

      readonly property bool hasBattery: device ? device.batteryAvailable === true : false
      readonly property real battery: hasBattery ? device.battery : 0

      Ring {
        id: phonesRing
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 52
        height: 52
        thickness: 3
        tone: headphonesLayer.battery < 0.2 ? root.rose : root.good
        progress: 1 - headphonesLayer.battery
        scale: headphonesLayer.shown ? 1 : 0.6

        Behavior on scale {
          NumberAnimation {
            duration: 700
            easing.type: Easing.OutBack
            easing.overshoot: 1.8
          }
        }

        Ink {
          font.family: Theme.iconFamily
          anchors.centerIn: parent
          text: Icons.forBluetoothDevice(headphonesLayer.device ? headphonesLayer.device.icon : "audio-headset")
          font.pixelSize: 24
        }
      }

      Column {
        anchors.left: phonesRing.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Ink {
          width: parent.width
          text: headphonesLayer.device ? (headphonesLayer.device.name || headphonesLayer.device.deviceName || "Headphones") : ""
          font.bold: true
          textFormat: Text.PlainText
        }
        Ink {
          width: parent.width
          text: headphonesLayer.hasBattery ? "Connected · " + Math.round(headphonesLayer.battery * 100) + "%" : "Connected"
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }
      }
    }

    // ------------------------------------------------------ bubble cards
    // A bubble's card opens in the island, like every other card. Each fills
    // the island with a header, a line or two, and its buttons along the bottom.
    component CardHeader: Item {
      id: hdr
      property string glyph: ""
      property bool spin: false
      property color tone: root.hot
      property string title: ""
      property string end: ""
      property color endColor: root.inkDim
      width: parent.width
      height: 22

      Ink {
        font.family: Theme.iconFamily
        id: hdrGlyph
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: hdr.glyph
        color: hdr.tone
        font.pixelSize: Theme.iconSize + 2

        RotationAnimation on rotation {
          running: hdr.spin && hdr.visible
          loops: Animation.Infinite
          from: 0
          to: 360
          duration: 2400
        }
      }
      Ink {
        anchors.left: hdrGlyph.right
        anchors.leftMargin: 10
        anchors.right: hdrEnd.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: hdr.title
        font.bold: true
        textFormat: Text.PlainText
      }
      Ink {
        id: hdrEnd
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: hdr.end
        color: hdr.endColor
        font.pixelSize: Theme.smallSize + 1
        font.bold: hdr.endColor !== root.inkDim
      }
    }

    Layer {
      key: "claudeCard"

      readonly property var s: ClaudeCode.working

      Column {
        anchors.fill: parent
        anchors.margins: 16
        anchors.topMargin: 13
        spacing: 7

        CardHeader {
          glyph: Icons.sparkle
          spin: true
          title: parent.parent.s ? parent.parent.s.project || "Claude" : "Claude"
          end: ClaudeCode.formatElapsed(root.claudeElapsed)
        }
        Ink {
          width: parent.width
          text: parent.parent.s ? parent.parent.s.detail || "Working…" : ""
          textFormat: Text.PlainText
        }
        Repeater {
          // The steps before the current one, oldest first.
          model: parent.parent.s && parent.parent.s.steps ? parent.parent.s.steps.slice(0, -1).slice(-3) : []
          delegate: Ink {
            required property var modelData
            width: parent.width
            text: "✓  " + modelData
            color: root.inkDim
            font.pixelSize: Theme.smallSize + 1
            textFormat: Text.PlainText
          }
        }
        Item {
          width: parent.width
          height: 32

          Chip {
            anchors.horizontalCenter: parent.horizontalCenter
            label: "Go to terminal"
            strong: true
            onPressed: {
              const s = ClaudeCode.working;
              root.view = "";
              if (s)
                ClaudeCode.focus(s.window);
            }
          }
        }
      }
    }

    Layer {
      key: "updatesCard"

      Column {
        anchors.fill: parent
        anchors.margins: 16
        anchors.topMargin: 13
        spacing: 7

        CardHeader {
          glyph: Icons.updates
          spin: true
          title: Updates.count > 0 ? "Installing " + Updates.count + " update" + (Updates.count === 1 ? "" : "s") : "Installing updates"
        }
        Ink {
          width: parent.width
          text: "In the terminal window it opened"
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }
        Repeater {
          model: Updates.repo.concat(Updates.aur).slice(0, 4)
          delegate: Ink {
            required property var modelData
            width: parent.width
            text: modelData.name + (modelData.to ? "  " + modelData.to : "")
            font.pixelSize: Theme.smallSize + 1
            textFormat: Text.PlainText
          }
        }
        Ink {
          visible: Updates.count > 4
          text: "+" + (Updates.count - 4) + " more"
          color: root.inkDim
          font.pixelSize: Theme.smallSize
        }
      }
    }

    Layer {
      key: "downloadCard"

      Row {
        id: dlCardTop
        x: 16
        y: 16
        width: parent.width - 32
        spacing: 14

        Item {
          width: 60
          height: 60

          DownloadRing {
            anchors.fill: parent
            thickness: 4
          }
          Ink {
            anchors.centerIn: parent
            text: Downloads.percent
            font.bold: true
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - 74
          spacing: 4

          Ink {
            width: parent.width
            text: Downloads.label
            font.bold: true
            elide: Text.ElideMiddle
            textFormat: Text.PlainText
          }
          Ink {
            width: parent.width
            text: Downloads.status
            color: root.inkDim
            font.pixelSize: Theme.smallSize + 1
          }
        }
      }

      Item {
        x: 16
        y: dlCardTop.y + 60 + 12
        width: parent.width - 32
        height: 32

        Chip {
          anchors.horizontalCenter: parent.horizontalCenter
          label: "Show in folder"
          onPressed: {
            root.view = "";
            Downloads.openFolder();
          }
        }
      }
    }

    // ----------------------------------------------------------- usb drives
    // From the drive bubble: every plugged-in drive, with the safe eject.
    Layer {
      key: "driveCard"

      Column {
        x: 16
        y: 14
        width: parent.width - 32
        spacing: 0

        Item {
          width: parent.width
          height: 26

          Ink {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "USB · " + Drives.drives.length
            font.pixelSize: Theme.smallSize
            font.bold: true
            font.letterSpacing: 1
            color: root.inkDim
          }
        }

        Repeater {
          model: Drives.drives

          delegate: Column {
            id: driveBlock

            required property var modelData
            readonly property bool busy: Drives.ejecting === modelData.path
            readonly property string error: Drives.errors[modelData.path] ?? ""

            width: parent.width

            Item {
              width: parent.width
              height: 58

              Ink {
                font.family: Theme.iconFamily
                id: driveGlyph
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.usbDrive
                font.pixelSize: 26
                color: driveBlock.modelData.mounted ? root.hot : root.inkDim
                opacity: driveBlock.busy ? 0.5 : 1
              }

              Column {
                anchors.left: driveGlyph.right
                anchors.leftMargin: 12
                anchors.right: driveButtons.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Ink {
                  width: parent.width
                  text: driveBlock.modelData.name
                  font.bold: true
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }
                Ink {
                  width: parent.width
                  text: driveBlock.busy ? "Ejecting…" : driveBlock.modelData.size + " · " + (driveBlock.modelData.mounted ? "Mounted" : "Not mounted")
                  color: root.inkDim
                  font.pixelSize: Theme.smallSize + 1
                  elide: Text.ElideRight
                }
              }

              Row {
                id: driveButtons
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 26
                spacing: 6

                Chip {
                  visible: driveBlock.modelData.mounted && !driveBlock.busy
                  label: "Open"
                  onPressed: {
                    const mp = driveBlock.modelData.partitions.find(p => p.mountpoints.length > 0);
                    if (mp)
                      Quickshell.execDetached(["xdg-open", mp.mountpoints[0]]);
                    root.view = "";
                  }
                }

                Chip {
                  visible: !driveBlock.modelData.mounted && !driveBlock.busy
                  label: "Mount"
                  onPressed: Drives.mount(driveBlock.modelData)
                }

                Chip {
                  strong: true
                  label: driveBlock.busy ? "Ejecting…" : "Eject"
                  opacity: Drives.ejecting === "" || driveBlock.busy ? 1 : 0.5
                  onPressed: Drives.eject(driveBlock.modelData)
                }
              }
            }

            Ink {
              width: parent.width
              visible: driveBlock.error !== ""
              height: visible ? 20 : 0
              text: driveBlock.error
              color: Theme.crit
              elide: Text.ElideRight
              font.pixelSize: Theme.smallSize
            }
          }
        }
      }
    }

    Layer {
      key: "timerCard"

      Row {
        id: tmCardTop
        x: 16
        y: 16
        spacing: 14

        Ring {
          width: 60
          height: 60
          thickness: 4
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 2

          Ink {
            text: Tones.formatLeft(Tones.timerLeft)
            font.bold: true
            font.pixelSize: 26
          }
          Ink {
            text: Tones.timerPaused ? "Focus · paused" : "Focus · ends at " + Qt.formatDateTime(new Date(Time.now.getTime() + Tones.timerLeft * 1000), "HH:mm")
            color: root.inkDim
            font.pixelSize: Theme.smallSize + 1
          }
        }
      }

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: tmCardTop.y + 60 + 12
        height: 32
        spacing: 6

        Chip {
          label: "+5 min"
          onPressed: Tones.addToTimer(5)
        }
        Chip {
          label: Tones.timerPaused ? "Resume" : "Pause"
          onPressed: Tones.pauseTimer(!Tones.timerPaused)
        }
        Chip {
          label: "Stop"
          onPressed: {
            root.view = "";
            Tones.stopTimer();
          }
        }
      }
    }

    Layer {
      key: "meetingCard"

      readonly property var e: Calendar.soon

      Column {
        anchors.fill: parent
        anchors.margins: 16
        anchors.topMargin: 13
        spacing: 6

        CardHeader {
          glyph: Icons.calendar
          tone: root.calColor(parent.parent.e ? parent.parent.e.cal ?? 0 : 0)
          title: parent.parent.e ? parent.parent.e.title : ""
          end: parent.parent.e ? Calendar.countdown(parent.parent.e) : ""
          endColor: root.calColor(parent.parent.e ? parent.parent.e.cal ?? 0 : 0)
        }
        Ink {
          width: parent.width
          text: parent.parent.e ? [Calendar.range(parent.parent.e), parent.parent.e.where].filter(s => s).join(" · ") : ""
          textFormat: Text.PlainText
        }
        Item {
          width: parent.width
          height: 4
        }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          height: 32
          spacing: 6

          Chip {
            visible: Calendar.soon !== null && Calendar.soon.link !== ""
            label: "Join now"
            strong: true
            onPressed: {
              const e = Calendar.soon;
              root.view = "";
              Calendar.join(e);
            }
          }
          Chip {
            visible: Calendar.soon !== null && Calendar.soon.link !== ""
            label: "Copy link"
            onPressed: {
              Clipboard.copy(Calendar.soon.link);
              root.view = "";
            }
          }
          Chip {
            visible: Calendar.soon === null || Calendar.soon.link === ""
            label: "Open Today"
            onPressed: root.view = "today"
          }
        }
      }
    }

    // ------------------------------------------------------- quick actions
    Layer {
      id: quickLayer
      key: "quick"

      Row {
        x: 9
        y: 7
        spacing: 8

        Repeater {
          model: root.quickActions

          delegate: Rectangle {
            id: quickButton

            required property var modelData
            required property int index
            readonly property bool hot: root.quickHover === index || quickArea.containsMouse

            width: 32
            height: 32
            radius: Theme.corner(16)
            color: modelData.on ? root.hot : hot ? root.veil(0.2) : root.veil(0.09)
            scale: quickLayer.shown ? (root.quickHover === index ? 1.18 : 1) : 0.4

            Behavior on color {
              ColorAnimation {
                duration: 160
              }
            }
            Behavior on scale {
              NumberAnimation {
                duration: root.quickHover === quickButton.index ? 260 : 520
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.popCurve
              }
            }

            Ink {
              // Solid when the toggle is on, outlined when off.
              property real fill: quickButton.modelData.on ? 1 : 0
              Behavior on fill {
                NumberAnimation {
                  duration: Theme.motionBase
                  easing.type: Easing.OutCubic
                }
              }
              font.family: Theme.iconFamily
              font.variableAxes: ({ "FILL": fill })
              renderType: Text.NativeRendering
              anchors.centerIn: parent
              text: quickButton.modelData.glyph
              font.pixelSize: Theme.iconSize
              color: quickButton.modelData.on ? root.hotInk : root.ink
            }

            MouseArea {
              id: quickArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.quickRun(quickButton.modelData.id, false)
            }
          }
        }
      }
    }

    // ------------------------------------------------------------ welcome
    Layer {
      id: welcomeLayer
      key: "welcome"

      readonly property var m: root.moment && root.moment.kind === "welcome" ? root.moment : null

      Ink {
        font.family: Theme.iconFamily
        id: welcomeGlyph
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        text: welcomeLayer.m ? welcomeLayer.m.glyph : ""
        font.pixelSize: Theme.iconSize + 8
        color: root.hot
        scale: welcomeLayer.shown ? 1 : 0.4
        rotation: welcomeLayer.shown ? 0 : -40

        Behavior on scale {
          NumberAnimation {
            duration: 760
            easing.type: Easing.OutBack
            easing.overshoot: 2
          }
        }
        Behavior on rotation {
          NumberAnimation {
            duration: 760
            easing.type: Easing.OutBack
          }
        }
      }

      Column {
        id: welcomeText
        anchors.left: welcomeGlyph.right
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Ink {
          text: welcomeLayer.m ? welcomeLayer.m.title : ""
          font.bold: true
          textFormat: Text.PlainText
        }
        Ink {
          text: welcomeLayer.m ? welcomeLayer.m.sub : ""
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
          textFormat: Text.PlainText
        }
      }
    }

    // ------------------------------------------------- parked window
    // A live picture of the window parked in the island (IslandPark.qml).
    Layer {
      id: parkLayer
      key: "park"

      ClippingRectangle {
        id: tvScreen
        anchors.fill: parent
        anchors.margins: IslandPark.frame
        radius: IslandPark.radius
        color: "black"

        ScreencopyView {
          id: parkCapture
          anchors.fill: parent
          live: parkLayer.shown
          captureSource: parkLayer.shown && IslandPark.ready ? IslandPark.toplevel : null
          opacity: hasContent && IslandPark.ready ? 1 : 0
          Behavior on opacity {
            NumberAnimation {
              duration: Theme.motionBase
            }
          }
          // Starting a capture needs a first frame asked for explicitly.
          onCaptureSourceChanged: if (captureSource)
            captureFrame()
        }

        // The controls, over the picture while the island is hovered big.
        Item {
          id: tvControls
          anchors.fill: parent
          opacity: IslandPark.expanded ? 1 : 0
          visible: opacity > 0.01
          Behavior on opacity {
            NumberAnimation {
              duration: Theme.motionBase
              easing.type: Easing.OutCubic
            }
          }

          readonly property var player: IslandPark.player
          readonly property bool playing: player !== null && player.isPlaying
          readonly property real length: player && player.lengthSupported ? player.length : 0
          readonly property real position: player && player.positionSupported ? player.position : 0

          // Shade top and bottom so the controls read over any picture.
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 76
            gradient: Gradient {
              GradientStop {
                position: 0
                color: "transparent"
              }
              GradientStop {
                position: 1
                color: Qt.rgba(0, 0, 0, 0.82)
              }
            }
          }
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 52
            gradient: Gradient {
              GradientStop {
                position: 0
                color: Qt.rgba(0, 0, 0, 0.6)
              }
              GradientStop {
                position: 1
                color: "transparent"
              }
            }
          }

          Ink {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.right: tvReturn.left
            anchors.rightMargin: 10
            anchors.verticalCenter: tvReturn.verticalCenter
            text: tvControls.player && tvControls.player.trackTitle ? tvControls.player.trackTitle : IslandPark.title
            font.pixelSize: Theme.smallSize + 1
            font.features: ({})
            font.weight: Font.DemiBold
          }

          // Send the window back to where it was.
          Rectangle {
            id: tvReturn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            width: 28
            height: 28
            radius: Theme.corner(14)
            color: tvReturnArea.containsMouse ? root.veil(0.22) : root.veil(0.1)

            Ink {
              anchors.centerIn: parent
              font.family: Theme.iconFamily
              font.pixelSize: Theme.iconSize + 1
              text: Icons.unpark
            }
            MouseArea {
              id: tvReturnArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: IslandPark.unpark()
            }
          }

          Row {
            id: tvButtons
            visible: tvControls.player !== null
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            spacing: 2

            Repeater {
              model: [
                {
                  glyph: Icons.replay10,
                  act: "back"
                },
                {
                  glyph: tvControls.playing ? Icons.pause : Icons.play,
                  act: "play"
                },
                {
                  glyph: Icons.forward10,
                  act: "fwd"
                }
              ]

              Rectangle {
                required property var modelData
                width: 30
                height: 30
                radius: Theme.corner(15)
                color: tvBtnArea.containsMouse ? root.veil(0.18) : "transparent"

                Ink {
                  anchors.centerIn: parent
                  font.family: Theme.iconFamily
                  font.pixelSize: modelData.act === "play" ? Theme.iconSize + 6 : Theme.iconSize + 2
                  text: modelData.glyph
                }
                MouseArea {
                  id: tvBtnArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    const p = tvControls.player;
                    if (!p)
                      return;
                    if (modelData.act === "play")
                      p.togglePlaying();
                    else if (p.canSeek)
                      p.seek(modelData.act === "fwd" ? 10 : -10);
                  }
                }
              }
            }
          }

          Ink {
            id: tvTime
            visible: tvControls.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: tvButtons.verticalCenter
            text: Media.formatTime(tvControls.position) + " / " + Media.formatTime(tvControls.length)
            font.pixelSize: Theme.smallSize
            color: root.inkDim
          }

          // The seek bar: click or drag along it.
          Item {
            visible: tvControls.length > 0
            anchors.left: tvButtons.right
            anchors.leftMargin: 10
            anchors.right: tvTime.left
            anchors.rightMargin: 12
            anchors.verticalCenter: tvButtons.verticalCenter
            height: 16

            Rectangle {
              id: tvTrack
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              height: tvSeekArea.containsMouse ? 5 : 3
              radius: Theme.corner(height / 2)
              color: root.veil(0.25)
              Behavior on height {
                NumberAnimation {
                  duration: Theme.motionQuick
                }
              }

              Rectangle {
                width: tvControls.length > 0 ? parent.width * Math.min(1, tvControls.position / tvControls.length) : 0
                height: parent.height
                radius: parent.radius
                color: root.hot
              }
            }
            MouseArea {
              id: tvSeekArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              function seekTo(x) {
                const p = tvControls.player;
                if (p && p.canSeek && tvControls.length > 0)
                  p.position = tvControls.length * Math.max(0, Math.min(1, x / width));
              }
              onPressed: mouse => seekTo(mouse.x)
              onPositionChanged: mouse => {
                if (pressed)
                  seekTo(mouse.x);
              }
            }
          }
        }
      }

      // Hovered, the island grows into the big screen; leaving shrinks it back
      // after a moment, so brushing past doesn't make it jump.
      Binding {
        target: IslandPark
        property: "expanded"
        value: true
        when: root.mode === "park" && islandHover.hovered
        restoreMode: Binding.RestoreNone
      }
      Timer {
        running: root.mode === "park" && !islandHover.hovered && IslandPark.expanded
        interval: 700
        onTriggered: IslandPark.expanded = false
      }
    }

    // ------------------------------------------------- meeting starting
    Layer {
      id: meetingLayer
      key: "meeting"

      // Held, so the card doesn't blank while it shrinks away.
      property var event: null
      readonly property var live: root.moment && root.moment.kind === "meeting" ? root.moment.event : null
      onLiveChanged: if (live)
        event = live

      Rectangle {
        id: meetingBadge
        anchors.left: parent.left
        anchors.leftMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        height: 40
        radius: Theme.corner(12)
        color: root.hot

        Column {
          anchors.centerIn: parent

          Ink {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "NOW"
            font.pixelSize: 8
            font.bold: true
            font.letterSpacing: 0.5
            color: root.hotInk
          }
          Ink {
            anchors.horizontalCenter: parent.horizontalCenter
            text: meetingLayer.event ? Calendar.clock(meetingLayer.event.start) : ""
            font.pixelSize: Theme.smallSize + 1
            font.bold: true
            color: root.hotInk
          }
        }
      }

      Column {
        anchors.left: meetingBadge.right
        anchors.leftMargin: 12
        anchors.right: meetingButtons.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Ink {
          width: parent.width
          text: meetingLayer.event ? meetingLayer.event.title + " is starting" : ""
          textFormat: Text.PlainText
          font.bold: true
        }
        Ink {
          width: parent.width
          text: meetingLayer.event ? [meetingLayer.event.where, Calendar.length(meetingLayer.event)].filter(s => s).join(" · ") : ""
          textFormat: Text.PlainText
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }
      }

      Row {
        id: meetingButtons
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        spacing: 6

        Chip {
          visible: meetingLayer.event !== null && meetingLayer.event.link !== ""
          label: "Join"
          strong: true
          onPressed: {
            Calendar.join(meetingLayer.event);
            Moments.dismiss();
          }
        }
        Chip {
          label: meetingLayer.event !== null && meetingLayer.event.link !== "" ? "Later" : "OK"
          onPressed: Moments.dismiss()
        }
      }
    }

    // ------------------------------------------------------------- search
    Layer {
      key: "search"

      Ink {
        font.family: Theme.iconFamily
        id: searchGlyph
        x: 20
        y: 12 + (36 - height) / 2
        text: Icons.search
        font.pixelSize: Theme.iconSize + 3
        color: root.tint
      }

      TextInput {
        renderType: Theme.textRender
        id: searchField

        anchors.left: searchGlyph.right
        anchors.leftMargin: 13
        anchors.right: parent.right
        anchors.rightMargin: 20
        y: 12 + (36 - height) / 2
        color: root.ink
        selectionColor: root.hot
        selectedTextColor: root.hotInk
        font.family: Theme.textFamily
        font.features: Theme.tabular
        font.pixelSize: Theme.fontSize + 4
        clip: true

        onTextChanged: root.query = text

        Keys.onPressed: event => {
          const count = root.results.length;
          const ctrl = event.modifiers & Qt.ControlModifier;
          if (event.key === Qt.Key_Escape) {
            root.view = "";
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.runSelected();
          } else if (count > 0 && (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_N))) {
            root.selected = (root.selected + 1) % count;
          } else if (count > 0 && (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_P))) {
            root.selected = (root.selected - 1 + count) % count;
          } else {
            return;
          }
          event.accepted = true;
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          visible: searchField.text.length === 0
          text: "Search apps, windows, clipboard, or do a sum"
          color: root.inkDim
          font.pixelSize: Theme.fontSize + 2
        }
      }

      Item {
        id: resultList
        x: 10
        y: 60
        width: parent.width - 20
        height: root.results.length * 46

        // One highlight that glides between rows.
        Rectangle {
          visible: root.results.length > 0
          y: root.selected * 46
          width: parent.width
          height: 46
          radius: Theme.corner(15)
          color: root.veil(0.11)

          Behavior on y {
            NumberAnimation {
              duration: 170
              easing.type: Easing.OutCubic
            }
          }
        }

        Repeater {
          model: root.results

          delegate: Item {
            id: resultRow

            required property var modelData
            required property int index

            y: index * 46
            width: resultList.width
            height: 46

            Rectangle {
              id: resultIconBox
              anchors.left: parent.left
              anchors.leftMargin: 9
              anchors.verticalCenter: parent.verticalCenter
              width: 30
              height: 30
              radius: Theme.corner(9)
              color: resultRow.modelData.icon ? "transparent" : root.veil(0.1)

              IconImage {
                anchors.fill: parent
                visible: resultRow.modelData.icon.length > 0
                source: resultRow.modelData.icon
              }

              Ink {
                font.family: Theme.iconFamily
                anchors.centerIn: parent
                visible: resultRow.modelData.icon.length === 0 && !resultRow.modelData.emoji && !resultRow.modelData.thumb
                text: resultRow.modelData.glyph
                font.pixelSize: Theme.iconSize + 1
              }

              // GIF results show a still of the first frame.
              Image {
                anchors.fill: parent
                visible: !!resultRow.modelData.thumb
                source: resultRow.modelData.thumb ?? ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
              }

              // Emoji results show the emoji itself where an app icon would be.
              Text {
                anchors.centerIn: parent
                visible: !!resultRow.modelData.emoji
                text: resultRow.modelData.emoji ?? ""
                font.pixelSize: 20
                renderType: Text.NativeRendering
              }
            }

            Column {
              anchors.left: resultIconBox.right
              anchors.leftMargin: 12
              anchors.right: resultKind.left
              anchors.rightMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              spacing: 1

              Ink {
                width: parent.width
                // Apps: the letters you typed in the accent. Everything else
                // is shown exactly as it is.
                text: resultRow.modelData.kind === "app" ? root.matchMarkup(resultRow.modelData.title, root.query) : resultRow.modelData.title
                textFormat: resultRow.modelData.kind === "app" ? Text.StyledText : Text.PlainText
                font.bold: true
              }
              Ink {
                width: parent.width
                visible: text.length > 0
                text: resultRow.modelData.sub
                textFormat: Text.PlainText
                color: root.inkDim
                font.pixelSize: Theme.smallSize + 1
              }
            }

            Ink {
              id: resultKind
              anchors.right: parent.right
              anchors.rightMargin: 13
              anchors.verticalCenter: parent.verticalCenter
              text: resultRow.modelData.label
              color: root.inkDim
              font.pixelSize: Theme.smallSize
            }

            // Follows real movement only: new rows report a position the
            // moment they appear under a resting pointer, and that must not
            // steal the selection from the keyboard.
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: mouse => {
                const at = mapToItem(null, mouse.x, mouse.y);
                if (root.pointerMoved(at.x, at.y))
                  root.selected = resultRow.index;
              }
              onClicked: {
                root.selected = resultRow.index;
                root.runSelected();
              }
            }
          }
        }
      }
    }

    // ---------------------------------------------------------- snippets
    // SUPER+C: saved commands. Enter copies, Delete twice removes, and typing
    // something new offers to save it.
    Layer {
      key: "snippets"

      Ink {
        id: snippetGlyph
        font.family: Theme.iconFamily
        x: 20
        y: 12 + (36 - height) / 2
        text: Icons.clipboard
        font.pixelSize: Theme.iconSize + 3
        color: root.tint
      }

      TextInput {
        id: snippetField
        renderType: Theme.textRender

        anchors.left: snippetGlyph.right
        anchors.leftMargin: 13
        anchors.right: parent.right
        anchors.rightMargin: 20
        y: 12 + (36 - height) / 2
        color: root.ink
        selectionColor: root.hot
        selectedTextColor: root.hotInk
        font.family: Theme.monoFamily
        font.pixelSize: Theme.fontSize + 3
        clip: true

        onTextChanged: root.snippetQuery = text

        Keys.onPressed: event => {
          const count = root.snippetRows.length;
          const row = root.snippetRows[root.snippetSelected];
          if (event.key === Qt.Key_Escape) {
            root.view = "";
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.runSnippet(row);
          } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
            if (count > 0)
              root.snippetSelected = (root.snippetSelected + 1) % count;
          } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
            if (count > 0)
              root.snippetSelected = (root.snippetSelected - 1 + count) % count;
          } else if (event.key === Qt.Key_Delete && cursorPosition === length && selectedText.length === 0) {
            // Only at the end of the text, where Delete has nothing to erase.
            if (!event.isAutoRepeat)
              root.deleteSnippet(row);
          } else if (event.matches(StandardKey.Paste)) {
            // Through wl-paste: Qt's own clipboard isn't dependable here (see
            // Clipboard.qml).
            snippetPaste.running = true;
          } else {
            return;
          }
          event.accepted = true;
        }

        Process {
          id: snippetPaste
          command: ["wl-paste", "--no-newline", "--type", "text"]
          stdout: StdioCollector {
            onStreamFinished: {
              if (root.view !== "snippets" || text.length === 0)
                return;
              snippetField.remove(snippetField.selectionStart, snippetField.selectionEnd);
              snippetField.insert(snippetField.cursorPosition, text);
            }
          }
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          visible: snippetField.text.length === 0
          text: "Find a command, or type a new one to save"
          color: root.inkDim
          font.pixelSize: Theme.fontSize + 2
        }
      }

      Ink {
        visible: root.snippetRows.length === 0
        x: 20
        y: 60 + (42 - height) / 2
        text: Snippets.usable ? "Nothing saved yet" : "snippets.json can't be read, fix it by hand"
        color: root.inkDim
      }

      Flickable {
        id: snippetList
        x: 10
        y: 60
        width: parent.width - 20
        height: Math.min(root.snippetRows.length, root.snippetsShown) * 42
        contentHeight: root.snippetRows.length * 42
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // Keep the picked row in sight.
        function follow() {
          const top = root.snippetSelected * 42;
          contentY = Math.max(0, Math.min(Math.max(top + 42 - height, Math.min(contentY, top)), contentHeight - height));
        }
        onHeightChanged: follow()
        onContentHeightChanged: follow()
        Connections {
          target: root
          function onSnippetSelectedChanged() {
            snippetList.follow();
          }
        }

        Rectangle {
          visible: root.snippetRows.length > 0
          y: root.snippetSelected * 42
          width: snippetList.width
          height: 42
          radius: Theme.corner(15)
          color: root.veil(0.11)

          Behavior on y {
            NumberAnimation {
              duration: 170
              easing.type: Easing.OutCubic
            }
          }
        }

        Repeater {
          model: root.snippetRows

          delegate: Item {
            id: snippetRow

            required property var modelData
            required property int index
            readonly property bool picked: root.snippetSelected === index
            readonly property bool doomed: !modelData.add && root.snippetDoomed === modelData.text

            y: index * 42
            width: snippetList.width
            height: 42

            // Real movement only, as in the search results.
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: mouse => {
                const at = mapToItem(null, mouse.x, mouse.y);
                if (root.pointerMoved(at.x, at.y))
                  root.snippetSelected = snippetRow.index;
              }
              onClicked: root.runSnippet(snippetRow.modelData)
            }

            Ink {
              id: snippetAdd
              visible: snippetRow.modelData.add
              x: 12
              anchors.verticalCenter: parent.verticalCenter
              font.family: Theme.iconFamily
              font.pixelSize: Theme.iconSize + 1
              text: Icons.plus
              color: root.tint
            }

            Ink {
              anchors.left: parent.left
              anchors.leftMargin: snippetRow.modelData.add ? 38 : 14
              anchors.right: snippetSide.left
              anchors.rightMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              text: Clipboard.preview(snippetRow.modelData.text)
              textFormat: Text.PlainText
              font.family: Theme.monoFamily
              font.pixelSize: Theme.fontSize + 1
              color: snippetRow.doomed ? root.rose : root.ink
            }

            Row {
              id: snippetSide
              anchors.right: parent.right
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              spacing: 6

              Ink {
                anchors.verticalCenter: parent.verticalCenter
                visible: text.length > 0
                text: snippetRow.modelData.add ? "Save" : snippetRow.doomed ? "Again to delete" : ""
                font.pixelSize: Theme.smallSize
                color: snippetRow.doomed ? root.rose : root.inkDim
              }

              Rectangle {
                visible: snippetRow.picked && !snippetRow.modelData.add
                width: 24
                height: 24
                radius: Theme.corner(12)
                color: snippetRemove.containsMouse ? root.veil(0.2) : "transparent"

                Ink {
                  anchors.centerIn: parent
                  font.family: Theme.iconFamily
                  text: Icons.close
                  font.pixelSize: Theme.smallSize + 1
                  color: snippetRow.doomed ? root.rose : root.inkDim
                }

                MouseArea {
                  id: snippetRemove
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.deleteSnippet(snippetRow.modelData)
                }
              }
            }
          }
        }
      }

      Ink {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 11
        text: "↑↓ move   ·   Enter copy   ·   Del delete   ·   Esc close"
        font.pixelSize: Theme.smallSize
        color: root.inkDim
      }
    }

    // ------------------------------------------------------------- inbox
    // Stacked by app. Click a stack to open it, click a single notification to
    // open its app; × dismisses (a whole stack, if it's closed); the app's own
    // buttons sit underneath.
    Layer {
      key: "inbox"

      Column {
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        spacing: 8

        Item {
          width: parent.width
          height: 24

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Ink {
              text: "Notifications"
              font.bold: true
            }
            Ink {
              text: Notifications.count
              color: root.inkDim
            }
          }

          Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: clearText.implicitWidth + 18
            height: 22
            radius: Theme.corner(11)
            color: clearArea.containsMouse ? root.veil(0.2) : root.veil(0.1)

            Ink {
              id: clearText
              anchors.centerIn: parent
              text: "Clear all"
              font.pixelSize: Theme.smallSize + 1
            }

            MouseArea {
              id: clearArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: Notifications.clearAll()
            }
          }
        }

        Repeater {
          model: root.inboxItems

          delegate: Item {
            id: note

            required property var modelData
            readonly property var n: modelData.n
            readonly property int more: modelData.more
            readonly property var actions: root.noteActions(n)
            readonly property string icon: Notifications.iconFor(n)

            width: parent.width
            height: root.noteHeight(modelData)

            // The edge of the next card, peeking out under a closed stack.
            Rectangle {
              visible: note.more > 0
              anchors.bottom: parent.bottom
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width - 18
              height: 14
              radius: Theme.corner(7)
              color: root.veil(0.05)
            }

            Rectangle {
              id: noteCard
              width: parent.width
              height: parent.height - (note.more > 0 ? 5 : 0)
              radius: Theme.corner(14)
              color: noteArea.containsMouse ? (root.paper ? "#e6dbc5" : Qt.rgba(0.17, 0.17, 0.17, 1)) : root.paper ? "#eee5d2" : Qt.rgba(0.09, 0.09, 0.09, 1)

              Behavior on color {
                ColorAnimation {
                  duration: 140
                }
              }

              MouseArea {
                id: noteArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (note.more > 0) {
                    root.openGroup = note.modelData.app;
                    return;
                  }
                  root.openNotification(note.n, Array.from(note.n.actions).find(a => a.identifier === "default"));
                }
              }

              Rectangle {
                id: noteIconBox
                x: 9
                y: 9
                width: 32
                height: 32
                radius: Theme.corner(10)
                color: inboxIcon.status === Image.Ready ? "transparent" : root.hot

                IconImage {
                  id: inboxIcon
                  anchors.fill: parent
                  source: note.icon.length === 0 ? "" : note.icon.startsWith("/") ? "file://" + note.icon : note.icon
                  visible: status === Image.Ready
                }

                Ink {
                  font.family: Theme.iconFamily
                  anchors.centerIn: parent
                  visible: inboxIcon.status !== Image.Ready
                  text: Icons.bell
                  color: root.hotInk
                }
              }

              Column {
                anchors.left: noteIconBox.right
                anchors.leftMargin: 10
                anchors.right: dismissBox.left
                anchors.rightMargin: 6
                y: 8
                spacing: 2

                Item {
                  width: parent.width
                  height: summaryText.implicitHeight

                  Ink {
                    id: summaryText
                    anchors.left: parent.left
                    anchors.right: noteMeta.left
                    anchors.rightMargin: 6
                    text: note.n.summary || note.n.appName
                    textFormat: Text.PlainText
                    font.bold: true
                  }

                  Row {
                    id: noteMeta
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    // "+2" on a closed stack; a chevron to fold an open one.
                    Rectangle {
                      visible: note.more > 0 || note.modelData.collapsible
                      anchors.verticalCenter: parent.verticalCenter
                      width: stackLabel.implicitWidth + 12
                      height: 16
                      radius: Theme.corner(8)
                      color: root.veil(0.14)

                      Ink {
                        font.family: note.more > 0 ? Theme.textFamily : Theme.iconFamily
                        id: stackLabel
                        anchors.centerIn: parent
                        text: note.more > 0 ? "+" + note.more : Icons.chevronUp
                        font.pixelSize: Theme.smallSize
                        font.bold: true
                      }

                      MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openGroup = note.more > 0 ? note.modelData.app : ""
                      }
                    }

                    Ink {
                      anchors.verticalCenter: parent.verticalCenter
                      text: Notifications.ageText(note.n)
                      color: root.inkDim
                      font.pixelSize: Theme.smallSize
                    }
                  }
                }

                Ink {
                  width: parent.width
                  text: String(note.n.body).replace(/<[^>]*>/g, "").replace(/\s+/g, " ")
                  textFormat: Text.PlainText
                  color: root.inkDim
                  font.pixelSize: Theme.smallSize + 1
                }
              }

              Rectangle {
                id: dismissBox
                anchors.right: parent.right
                anchors.rightMargin: 8
                y: 14
                width: 22
                height: 22
                radius: Theme.corner(11)
                color: dismissArea.containsMouse ? root.veil(0.18) : "transparent"

                Ink {
                  font.family: Theme.iconFamily
                  anchors.centerIn: parent
                  text: Icons.close
                  font.pixelSize: Theme.smallSize + 1
                  color: dismissArea.containsMouse ? root.ink : root.inkDim
                }

                MouseArea {
                  id: dismissArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (note.more > 0) {
                      const group = root.inboxGroups.find(g => g.app === note.modelData.app);
                      for (const item of group.items.slice())
                        Notifications.dismiss(item);
                    } else {
                      Notifications.dismiss(note.n);
                    }
                  }
                }
              }

              // The app's own buttons ("Reply", "Mark as read"…).
              Row {
                visible: note.actions.length > 0
                x: 51
                y: 50
                spacing: 6

                Repeater {
                  model: note.actions

                  delegate: Rectangle {
                    id: actionChip

                    required property var modelData

                    width: Math.min(130, actionText.implicitWidth + 20)
                    height: 24
                    radius: Theme.corner(12)
                    color: actionArea.containsMouse ? root.hot : root.veil(0.12)

                    Behavior on color {
                      ColorAnimation {
                        duration: 140
                      }
                    }

                    Ink {
                      id: actionText
                      anchors.centerIn: parent
                      width: Math.min(implicitWidth, 110)
                      text: actionChip.modelData.text
                      textFormat: Text.PlainText
                      font.pixelSize: Theme.smallSize + 1
                      color: actionArea.containsMouse ? root.hotInk : root.ink
                    }

                    MouseArea {
                      id: actionArea
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        root.openNotification(note.n, actionChip.modelData);
                      }
                    }
                  }
                }
              }
            }
          }
        }

        Ink {
          visible: root.inboxHidden > 0
          anchors.horizontalCenter: parent.horizontalCenter
          text: "+" + root.inboxHidden + " more · open all"
          color: moreArea.containsMouse ? root.hot : root.inkDim
          font.pixelSize: Theme.smallSize + 1

          MouseArea {
            id: moreArea
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.view = "";
              Moments.popupRequested("notifications", root.screenName());
            }
          }
        }
      }
    }

    Layer {
      key: "claudeWaiting"

      Ink {
        font.family: Theme.iconFamily
        id: waitSpark
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: Icons.sparkle
        font.pixelSize: Theme.iconSize + 1
        color: root.amber
      }

      Ink {
        anchors.left: waitSpark.right
        anchors.leftMargin: 9
        anchors.right: waitProject.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: ClaudeCode.waiting ? "Claude · " + ClaudeCode.waiting.detail : ""
        textFormat: Text.PlainText
        font.bold: true
      }

      Ink {
        id: waitProject
        anchors.right: parent.right
        anchors.rightMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 110)
        text: ClaudeCode.waiting ? ClaudeCode.waiting.project : ""
        color: root.inkDim
        font.pixelSize: Theme.smallSize + 1
      }
    }

    // ------------------------------------------------------------ drop
    Layer {
      key: "drop"

      Ink {
        id: dropSay
        anchors.centerIn: parent
        // Held on to, so it doesn't blank while it fades.
        property string held: ""
        readonly property string live: dropTool.say || soundTool.say
        onLiveChanged: if (live !== "")
          held = live
        text: held
        font.bold: true
      }
    }

    // ------------------------------------------------- what a drop has made
    Layer {
      id: madeLayer
      key: "fileDone"

      property var m: null
      readonly property var live: root.moment && root.moment.kind === "fileDone" ? root.moment : null
      onLiveChanged: if (live)
        m = live

      // The card waits while the pointer is on it.
      HoverHandler {
        onHoveredChanged: {
          if (!root.shelfDragging)
            Moments.hold(hovered);
        }
      }

      // Drag it out onto anything that takes files.
      Item {
        id: madeToken
        width: 1
        height: 1
        Drag.active: madeArea.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.imageSource: madeLayer.m && madeLayer.m.thumb ? root.fileUrl(madeLayer.m.thumb) : ""
        Drag.imageSourceSize: Qt.size(72, 72)
        Drag.mimeData: ({
            "text/uri-list": (madeLayer.m ? madeLayer.m.paths : []).map(p => root.fileUrl(p) + "\r\n").join("")
          })
      }

      MouseArea {
        id: madeArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        drag.target: madeToken
        onClicked: root.tap(Qt.LeftButton)
        drag.onActiveChanged: {
          root.shelfDragging = drag.active;
          Moments.hold(drag.active);
        }
      }

      ClippingRectangle {
        id: madeThumb
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 60
        height: 60
        radius: Theme.corner(13)
        color: root.veil(0.1)

        Image {
          id: madeImage
          anchors.fill: parent
          source: madeLayer.m && madeLayer.m.thumb ? root.fileUrl(madeLayer.m.thumb) : ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 180
        }
        Ink {
          anchors.centerIn: parent
          visible: madeImage.status !== Image.Ready
          font.family: Theme.iconFamily
          font.pixelSize: 28
          text: madeLayer.m && /\.zip$/.test(madeLayer.m.paths[0]) ? Icons.zip : Icons.file
          color: root.hot
        }
      }

      Column {
        anchors.left: madeThumb.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Ink {
          width: parent.width
          text: madeLayer.m ? madeLayer.m.name : ""
          textFormat: Text.PlainText
          elide: Text.ElideMiddle
          font.bold: true
          font.pixelSize: Theme.fontSize + 1
        }
        Ink {
          width: parent.width
          text: madeLayer.m ? madeLayer.m.note : ""
          color: root.inkDim
        }
      }
    }

    // ----------------------------------------------------------- shelf
    Layer {
      key: "shelf"

      Column {
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        spacing: 6

        Item {
          width: parent.width
          height: 24

          Ink {
            anchors.verticalCenter: parent.verticalCenter
            text: "Shelf"
            font.bold: true
          }

          Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: shelfClearText.implicitWidth + 18
            height: 22
            radius: Theme.corner(11)
            color: shelfClearArea.containsMouse ? root.veil(0.2) : root.veil(0.1)

            Ink {
              id: shelfClearText
              anchors.centerIn: parent
              text: "Clear"
              font.pixelSize: Theme.smallSize + 1
            }

            MouseArea {
              id: shelfClearArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: Shelf.clear()
            }
          }
        }

        Repeater {
          model: Shelf.items.slice(0, 5)

          delegate: Rectangle {
            id: shelfRowItem

            required property var modelData

            width: parent.width
            height: 46
            radius: Theme.corner(13)
            color: shelfArea.containsMouse ? root.veil(0.11) : root.veil(0.06)

            // Drag this row out onto anything that takes files.
            Item {
              id: dragToken
              width: 1
              height: 1
              Drag.active: shelfArea.drag.active
              Drag.dragType: Drag.Automatic
              Drag.supportedActions: Qt.CopyAction
              Drag.mimeData: ({
                  "text/uri-list": "file://" + shelfRowItem.modelData.path + "\r\n"
                })
            }

            MouseArea {
              id: shelfArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              drag.target: dragToken
              onClicked: Shelf.open(shelfRowItem.modelData.path)
              drag.onActiveChanged: root.shelfDragging = drag.active
            }

            ClippingRectangle {
              id: shelfThumb
              x: 8
              anchors.verticalCenter: parent.verticalCenter
              width: 32
              height: 32
              radius: Theme.corner(8)
              color: root.veil(0.1)

              Image {
                anchors.fill: parent
                visible: shelfRowItem.modelData.image
                source: shelfRowItem.modelData.image ? "file://" + shelfRowItem.modelData.path : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 96
              }

              Ink {
                font.family: Theme.iconFamily
                anchors.centerIn: parent
                visible: !shelfRowItem.modelData.image
                text: Icons.appFiles
                font.pixelSize: Theme.iconSize + 2
              }
            }

            Ink {
              anchors.left: shelfThumb.right
              anchors.leftMargin: 11
              anchors.right: shelfPhone.left
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              text: shelfRowItem.modelData.name
              textFormat: Text.PlainText
            }

            // Send it to the phone, while one is connected.
            Rectangle {
              id: shelfPhone
              anchors.right: shelfCopy.left
              anchors.rightMargin: 4
              anchors.verticalCenter: parent.verticalCenter
              width: Phone.connected ? 26 : 0
              height: 26
              radius: Theme.corner(13)
              visible: Phone.connected
              color: shelfPhoneArea.containsMouse ? root.veil(0.18) : "transparent"

              Ink {
                font.family: Theme.iconFamily
                anchors.centerIn: parent
                text: Icons.phone
                font.pixelSize: Theme.iconSize - 1
              }

              MouseArea {
                id: shelfPhoneArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Phone.send([shelfRowItem.modelData.path])
              }
            }

            Rectangle {
              id: shelfCopy
              anchors.right: shelfRemove.left
              anchors.rightMargin: 4
              anchors.verticalCenter: parent.verticalCenter
              width: 26
              height: 26
              radius: Theme.corner(13)
              color: shelfCopyArea.containsMouse ? root.veil(0.18) : "transparent"

              Ink {
                font.family: Theme.iconFamily
                anchors.centerIn: parent
                text: Icons.copy
                font.pixelSize: Theme.iconSize - 1
              }

              MouseArea {
                id: shelfCopyArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Shelf.copy(shelfRowItem.modelData.path)
              }
            }

            Rectangle {
              id: shelfRemove
              anchors.right: parent.right
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              width: 26
              height: 26
              radius: Theme.corner(13)
              color: shelfRemoveArea.containsMouse ? root.veil(0.18) : "transparent"

              Ink {
                font.family: Theme.iconFamily
                anchors.centerIn: parent
                text: Icons.close
                font.pixelSize: Theme.smallSize + 1
                color: root.inkDim
              }

              MouseArea {
                id: shelfRemoveArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Shelf.remove(shelfRowItem.modelData.path)
              }
            }
          }
        }
      }
    }

    // ------------------------------------------------------------- ask
    Layer {
      key: "ask"

      Item {
        id: askKeys
        anchors.fill: parent
        Keys.onEscapePressed: root.view = ""
      }

      Ink {
        font.family: Theme.iconFamily
        id: askSpark
        x: 18
        y: 15
        text: Icons.sparkle
        font.pixelSize: Theme.iconSize + 1
        color: root.tint
      }

      Ink {
        anchors.left: askSpark.right
        anchors.leftMargin: 10
        anchors.right: askButtons.left
        anchors.rightMargin: 10
        y: 15
        text: root.question
        textFormat: Text.PlainText
        font.bold: true
      }

      Row {
        id: askButtons
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: 11
        spacing: 6

        Repeater {
          model: ["Copy", "Open chat"]

          delegate: Rectangle {
            id: askBtn

            required property string modelData

            width: askBtnText.implicitWidth + 18
            height: 24
            radius: Theme.corner(12)
            color: askBtnArea.containsMouse ? root.veil(0.2) : root.veil(0.1)

            Ink {
              id: askBtnText
              anchors.centerIn: parent
              text: askBtn.modelData
              font.pixelSize: Theme.smallSize + 1
            }

            MouseArea {
              id: askBtnArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (askBtn.modelData === "Copy") {
                  Clipboard.copy(root.answer);
                } else {
                  root.view = "";
                  if (!AiChat.open)
                    AiChat.toggle();
                }
              }
            }
          }
        }
      }

      Flickable {
        x: 18
        y: 48
        width: parent.width - 36
        height: parent.height - 48 - 16
        contentHeight: askBody.implicitHeight
        contentY: Math.max(0, contentHeight - height)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Text {
          renderType: Theme.textRender
          id: askBody
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.MarkdownText
          text: root.answer.length > 0 ? root.answer : "Thinking…"
          font.family: Theme.textFamily
          font.features: Theme.tabular
          font.pixelSize: Theme.fontSize
          color: AiChat.error ? root.rose : root.answer.length > 0 ? root.ink : root.inkDim
        }
      }
    }

    // ------------------------------------------------------- shelf tail
    Item {
      id: shelfTail

      anchors.right: parent.right
      y: 0
      width: root.shelfTailNow
      height: parent.height
      opacity: root.shelfShown ? 1 : 0
      visible: width > 0.5

      Behavior on opacity {
        NumberAnimation {
          duration: 260
        }
      }

      Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 14
        color: root.veil(0.14)
      }

      Row {
        id: shelfRow
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: 1
        spacing: 5

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.shelf
          color: root.hot
        }
        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: Shelf.count
          font.bold: true
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          Moments.dismiss();
          root.view = "shelf";
        }
      }
    }

    // ----------------------------------------------------------- weather
    // Opened by clicking the weather on the Today card: how it feels, wind,
    // sun, and the next few hours. Clicking the card goes back to Today.
    Layer {
      key: "weather"

      // The sky outside, behind the details. In Neon it is cut to the island's
      // shape, 2px in, so the corners stay cut and the outline and neon lines
      // still show round it.
      Item {
        id: wxCut

        anchors.fill: parent
        visible: false
        layer.enabled: root.neonCut

        CutShape {
          cut: root.neonCutSize
          grow: -2
          fill: "white"
        }
      }

      // The Dynamic island's own: the day as a ruler.
      Loader {
        anchors.fill: parent
        active: Skin.island
        sourceComponent: WeatherDay {
          out: root.mode === "weather"
          night: root.weatherNight
          radius: shape.radius
          hot: root.skyHot
        }
      }

      WeatherBackdrop {
        visible: !Skin.island
        anchors.fill: parent
        radius: shape.radius
        code: Weather.code
        night: root.weatherNight
        layer.enabled: root.neonCut
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: wxCut
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1
        }
      }

      Item {
        visible: !Skin.island
        anchors.fill: parent
        anchors.margins: 16
        anchors.leftMargin: 18
        anchors.rightMargin: 18

        Row {
          id: wxHead
          anchors.left: parent.left
          anchors.top: parent.top
          spacing: 14

          SkyInk {
            font.family: Theme.iconFamily
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.glyph
            font.pixelSize: 44
            color: root.skyHot
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter

            RollingText {
              text: Weather.tempC + "°"
              bold: true
              pixelSize: 34
              color: root.skyInk
            }
          }
        }

        Column {
          anchors.right: parent.right
          anchors.verticalCenter: wxHead.verticalCenter
          spacing: 2

          SkyInk {
            anchors.right: parent.right
            text: Weather.description
            font.bold: true
          }
          SkyInk {
            anchors.right: parent.right
            text: "Feels like " + Weather.feelsC + "° · " + Weather.place
            color: root.skyDim
            font.pixelSize: Theme.smallSize + 1
          }
          SkyInk {
            anchors.right: parent.right
            text: "High " + Weather.highC + "° · Low " + Weather.lowC + "°"
            color: root.skyDim
            font.pixelSize: Theme.smallSize + 1
          }
        }

        // Humidity, wind, UV, pressure and the sun, two rows of three.
        Grid {
          id: wxStats
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: wxHead.bottom
          anchors.topMargin: 14
          columns: 3
          rowSpacing: 8

          Repeater {
            model: [
              {
                k: "HUMIDITY",
                v: Weather.humidity + "%"
              },
              {
                k: "WIND",
                v: Weather.windKmh + " km/h " + Weather.windDir
              },
              {
                k: "UV INDEX",
                v: String(Weather.uv)
              },
              {
                k: "PRESSURE",
                v: Weather.pressure + " hPa"
              },
              {
                k: "SUNRISE",
                v: Weather.sunrise
              },
              {
                k: "SUNSET",
                v: Weather.sunset
              }
            ]

            delegate: Column {
              required property var modelData
              width: wxStats.width / 3
              spacing: 1

              SkyInk {
                text: parent.modelData.k
                color: root.skyDim
                font.pixelSize: Theme.smallSize - 1
                font.letterSpacing: 1
              }
              SkyInk {
                text: parent.modelData.v
                font.bold: true
              }
            }
          }
        }

        // Air quality: a pill tinted with its band's colour (dot, then the
        // number), and the band's name and PM2.5 beside it.
        Row {
          anchors.left: parent.left
          anchors.top: wxStats.bottom
          anchors.topMargin: 10
          spacing: 8
          visible: Weather.aqi >= 0
          height: 22

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: aqiRow.implicitWidth + 18
            height: 22
            radius: Theme.corner(11)
            color: Qt.alpha(Weather.aqiBand.color, 0.2)

            Row {
              id: aqiRow
              anchors.centerIn: parent
              spacing: 6

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: Theme.corner(4)
                color: Weather.aqiBand.color
              }
              SkyInk {
                anchors.verticalCenter: parent.verticalCenter
                text: "AQI " + Weather.aqi
                font.bold: true
                color: Weather.aqiBand.color
              }
            }
          }

          SkyInk {
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.aqiBand.label + " · PM2.5 " + Weather.pm25.toFixed(1)
            color: root.skyDim
            font.pixelSize: Theme.smallSize + 1
          }
        }

        // Hourly / Weekly switch.
        Rectangle {
          id: wxToggle
          anchors.right: parent.right
          anchors.verticalCenter: wxStats.bottom
          anchors.verticalCenterOffset: 20
          width: wxToggleText.implicitWidth + 22
          height: 24
          radius: Theme.corner(12)
          visible: Weather.days.length > 0
          color: wxToggleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.12)
          scale: wxToggleArea.pressed ? 0.92 : 1

          Behavior on scale {
            NumberAnimation {
              duration: 260
              easing.type: Easing.BezierSpline
              easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
            }
          }

          SkyInk {
            id: wxToggleText
            anchors.centerIn: parent
            text: root.weatherWeekly ? "Weekly" : "Hourly"
            font.pixelSize: Theme.smallSize + 1
            font.bold: true
          }

          MouseArea {
            id: wxToggleArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.weatherWeekly = !root.weatherWeekly
          }
        }

        // The week: a day per column.
        Row {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          visible: root.weatherWeekly

          Repeater {
            model: Weather.days

            delegate: Column {
              required property var modelData
              required property int index
              width: parent.width / Math.max(1, Weather.days.length)
              spacing: 3

              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.modelData.label
                color: root.skyDim
                font.pixelSize: Theme.smallSize
              }
              SkyInk {
                font.family: Theme.iconFamily
                anchors.horizontalCenter: parent.horizontalCenter
                text: Weather.glyphForWmo(parent.modelData.code)
                font.pixelSize: 20
                color: index === 0 ? root.skyHot : root.skyInk
              }
              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.modelData.hiC + "°"
                font.bold: true
              }
              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.modelData.loC + "°"
                color: root.skyDim
                font.pixelSize: Theme.smallSize
              }
              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.modelData.rain + "%"
                color: parent.modelData.rain >= 40 ? root.skyHot : root.skyDim
                font.pixelSize: Theme.smallSize - 1
              }
            }
          }
        }

        // The next few three-hour slots.
        Row {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          visible: !root.weatherWeekly

          Repeater {
            model: Weather.hours

            delegate: Column {
              required property var modelData
              required property int index
              width: (parent.width) / Math.max(1, Weather.hours.length)
              spacing: 3

              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: index === 0 ? "Now" : parent.modelData.label
                color: root.skyDim
                font.pixelSize: Theme.smallSize
              }
              SkyInk {
                font.family: Theme.iconFamily
                anchors.horizontalCenter: parent.horizontalCenter
                text: Weather.glyphFor(parent.modelData.code)
                font.pixelSize: 20
                color: index === 0 ? root.skyHot : root.skyInk
              }
              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.modelData.tempC + "°"
                font.bold: true
              }
              SkyInk {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.modelData.rain + "%"
                color: parent.modelData.rain >= 40 ? root.skyHot : root.skyDim
                font.pixelSize: Theme.smallSize - 1
              }
            }
          }
        }
      }
    }

    // ------------------------------------------------------------ wifi QR
    // Typed `wifiqr`: a code a phone camera scans to join the network this
    // machine is on.
    Layer {
      key: "wifiqr"

      Column {
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        spacing: 8

        Item {
          width: parent.width
          height: 26

          Ink {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: "WI-FI" + (WifiShare.ssid ? " · " + WifiShare.ssid : "")
            elide: Text.ElideRight
            font.pixelSize: Theme.smallSize
            font.bold: true
            font.letterSpacing: 1
            color: root.inkDim
          }
        }

        // White card: scanners want dark modules on a light background.
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          width: 192
          height: 192
          radius: Theme.corner(12)
          color: WifiShare.path.length > 0 ? "white" : root.veil(0.08)

          Image {
            anchors.fill: parent
            anchors.margins: 4
            source: WifiShare.path.length > 0 ? "file://" + WifiShare.path : ""
            cache: false
            smooth: false
            fillMode: Image.PreserveAspectFit

            // The code holds the password, so the file goes the moment it is read.
            onStatusChanged: {
              if (status === Image.Ready || status === Image.Error)
                WifiShare.shred();
            }
          }

          Ink {
            anchors.centerIn: parent
            visible: WifiShare.path.length === 0
            text: WifiShare.busy ? "Making the code…" : ""
            color: root.inkDim
          }
        }

        Ink {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          text: WifiShare.error.length > 0 ? WifiShare.error : "Point a phone camera here to join"
          color: WifiShare.error.length > 0 ? Theme.crit : root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }
      }
    }

    // ------------------------------------------------------------ stopwatch
    // Typed `timer`: start, pause, lap and reset. Keeps running when closed, as
    // a bubble beside the island.
    Layer {
      key: "stopwatch"

      Loader {
        anchors.fill: parent
        active: Skin.island
        sourceComponent: StopwatchDial {}
      }

      Column {
        visible: !Skin.island
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        spacing: 0

        Item {
          width: parent.width
          height: 26

          Ink {
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: "STOPWATCH"
            font.pixelSize: Theme.smallSize
            font.bold: true
            font.letterSpacing: 1
            color: root.inkDim
          }
        }

        Item {
          width: parent.width
          height: 60

          RollingText {
            anchors.centerIn: parent
            text: Stopwatch.format(Stopwatch.elapsed, true)
            pixelSize: 44
            bold: true
            instantTail: 2
            duration: 240
            color: Stopwatch.running ? root.hot : root.ink
          }
        }

        Item {
          width: 1
          height: 12
        }

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          height: 32
          spacing: 10

          Repeater {
            model: [
              {
                id: "toggle",
                text: Stopwatch.running ? "Pause" : (Stopwatch.elapsed > 0 ? "Resume" : "Start")
              },
              {
                id: "lap",
                text: "Lap"
              },
              {
                id: "reset",
                text: "Reset"
              }
            ]

            delegate: Rectangle {
              id: swChip

              required property var modelData
              readonly property bool off: (modelData.id === "lap" && !Stopwatch.running) || (modelData.id === "reset" && Stopwatch.elapsed === 0)

              width: 88
              height: 32
              radius: Theme.corner(16)
              opacity: off ? 0.4 : 1
              color: swArea.containsMouse && !off ? root.veil(0.2) : root.veil(modelData.id === "toggle" ? 0.16 : 0.1)
              scale: swArea.pressed && !off ? 0.92 : 1

              Behavior on scale {
                NumberAnimation {
                  duration: 260
                  easing.type: Easing.BezierSpline
                  easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
                }
              }

              Ink {
                anchors.centerIn: parent
                text: swChip.modelData.text
                font.bold: swChip.modelData.id === "toggle"
              }

              MouseArea {
                id: swArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: swChip.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                  if (swChip.off)
                    return;
                  if (swChip.modelData.id === "toggle")
                    Stopwatch.toggle();
                  else if (swChip.modelData.id === "lap")
                    Stopwatch.lap();
                  else
                    Stopwatch.reset();
                }
              }
            }
          }
        }

        Item {
          width: 1
          height: 16
        }

        Repeater {
          model: Stopwatch.laps.slice(0, 3)

          delegate: Item {
            id: lapRow

            required property var modelData

            width: parent.width
            height: 24

            Ink {
              anchors.left: parent.left
              anchors.leftMargin: 6
              anchors.verticalCenter: parent.verticalCenter
              text: "Lap " + lapRow.modelData.n
              color: root.inkDim
              font.pixelSize: Theme.smallSize + 1
            }
            Ink {
              anchors.centerIn: parent
              text: "+" + Stopwatch.format(lapRow.modelData.split, true)
              font.pixelSize: Theme.smallSize + 1
            }
            Ink {
              anchors.right: parent.right
              anchors.rightMargin: 6
              anchors.verticalCenter: parent.verticalCenter
              text: Stopwatch.format(lapRow.modelData.total, true)
              color: root.inkDim
              font.pixelSize: Theme.smallSize + 1
            }
          }
        }

        Ink {
          visible: Stopwatch.laps.length > 3
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: "+ " + (Stopwatch.laps.length - 3) + " earlier"
          color: root.inkDim
          font.pixelSize: Theme.smallSize
        }
      }
    }

    // ------------------------------------------------------------ notes
    // Typed `noted` in the search: the notes as a list, to tick off quickly.
    Layer {
      key: "memos"

      Column {
        anchors.fill: parent
        anchors.margins: 14
        anchors.topMargin: 12
        spacing: 2

        Item {
          width: parent.width
          height: 26

          Ink {
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: "NOTES · " + Notes.open
            font.pixelSize: Theme.smallSize
            font.bold: true
            font.letterSpacing: 1
            color: root.inkDim
          }

          Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            spacing: 6

            Chip {
              visible: Notes.items.some(n => n.done)
              label: "Clear done"
              onPressed: Notes.clearDone()
            }

            Chip {
              label: "Edit"
              onPressed: {
                root.view = "";
                Notes.edit();
              }
            }
          }
        }

        Repeater {
          model: Notes.items.slice(0, 6)

          delegate: Rectangle {
            id: memoItem

            required property var modelData
            required property int index

            width: parent.width
            height: 38
            radius: Theme.corner(13)
            color: memoArea.containsMouse ? root.veil(0.09) : "transparent"
            opacity: modelData.done ? 0.45 : 1

            // The row settles to its faded state once the line has crossed.
            Behavior on opacity {
              SequentialAnimation {
                PauseAnimation {
                  duration: memoItem.modelData.done ? 180 : 0
                }
                NumberAnimation {
                  duration: 220
                }
              }
            }

            MouseArea {
              id: memoArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: Notes.toggle(memoItem.index)
            }

            Item {
              id: memoCheck
              anchors.left: parent.left
              anchors.leftMargin: 9
              anchors.verticalCenter: parent.verticalCenter
              width: 15
              height: 15

              // The empty ring, which the fill covers.
              Rectangle {
                anchors.fill: parent
                radius: Theme.corner(7.5)
                color: "transparent"
                border.width: 1.5
                border.color: root.inkDim
                opacity: memoItem.modelData.done ? 0 : 1

                Behavior on opacity {
                  NumberAnimation {
                    duration: 160
                  }
                }
              }

              // The fill grows from the centre with a little overshoot.
              Rectangle {
                anchors.fill: parent
                radius: Theme.corner(7.5)
                color: root.hot
                scale: memoItem.modelData.done ? 1 : 0

                Behavior on scale {
                  NumberAnimation {
                    duration: memoItem.modelData.done ? 260 : 140
                    easing.type: memoItem.modelData.done ? Easing.OutBack : Easing.InQuad
                    easing.overshoot: 1.8
                  }
                }
              }

              // The tick pops in just after the fill.
              Ink {
                anchors.centerIn: parent
                text: "✓"
                font.pixelSize: 10
                font.bold: true
                color: root.hotInk
                opacity: memoItem.modelData.done ? 1 : 0
                scale: memoItem.modelData.done ? 1 : 0.3

                Behavior on opacity {
                  SequentialAnimation {
                    PauseAnimation {
                      duration: memoItem.modelData.done ? 90 : 0
                    }
                    NumberAnimation {
                      duration: 120
                    }
                  }
                }
                Behavior on scale {
                  SequentialAnimation {
                    PauseAnimation {
                      duration: memoItem.modelData.done ? 90 : 0
                    }
                    NumberAnimation {
                      duration: 200
                      easing.type: Easing.OutBack
                      easing.overshoot: 2
                    }
                  }
                }
              }
            }

            Ink {
              id: memoText
              anchors.left: memoCheck.right
              anchors.leftMargin: 11
              anchors.right: memoEnd.left
              anchors.rightMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              text: memoItem.modelData.text
              textFormat: Text.PlainText

              // The strikethrough sweeps across the text instead of switching on.
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: 1.5
                radius: Theme.corner(0.75)
                color: memoText.color
                width: memoItem.modelData.done ? Math.min(memoText.contentWidth, memoText.width) : 0

                Behavior on width {
                  NumberAnimation {
                    duration: memoItem.modelData.done ? 200 : 120
                    easing.type: Easing.OutCubic
                  }
                }
              }
            }

            Item {
              id: memoEnd
              anchors.right: parent.right
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(memoWhen.implicitWidth, 22)
              height: 22

              Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                visible: memoItem.modelData.at > 0 && !memoArea.containsMouse && !memoRemove.containsMouse

                Ink {
                  font.family: Theme.iconFamily
                  anchors.verticalCenter: parent.verticalCenter
                  text: Icons.bell
                  font.pixelSize: Theme.smallSize
                  color: root.hot
                }
                Ink {
                  id: memoWhen
                  anchors.verticalCenter: parent.verticalCenter
                  text: Notes.timeLabel(memoItem.modelData.at)
                  font.pixelSize: Theme.smallSize
                  font.bold: true
                  color: root.hot
                }
              }

              // Remove, only while hovering the row.
              Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 22
                radius: Theme.corner(11)
                visible: memoArea.containsMouse || memoRemove.containsMouse
                color: memoRemove.containsMouse ? root.veil(0.18) : "transparent"

                Ink {
                  anchors.centerIn: parent
                  text: "✕"
                  font.pixelSize: Theme.smallSize
                  color: root.inkDim
                }

                MouseArea {
                  id: memoRemove
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: Notes.remove(memoItem.index)
                }
              }
            }
          }
        }

        Ink {
          visible: Notes.items.length > 6
          leftPadding: 6
          topPadding: 4
          text: "+" + (Notes.items.length - 6) + " more · Edit shows them all"
          font.pixelSize: Theme.smallSize
          color: root.inkDim
        }
      }
    }

    // ---------------------------------------------------------- reminder
    Layer {
      id: reminderLayer
      key: "reminder"

      readonly property var m: root.moment && root.moment.kind === "reminder" ? root.moment : null

      Row {
        id: reminderRow
        anchors.centerIn: parent
        spacing: 10

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.bell
          font.pixelSize: Theme.iconSize
          color: root.hot
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, 300)
          text: reminderLayer.m ? reminderLayer.m.text : ""
          textFormat: Text.PlainText
          font.bold: true
        }

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: reminderChip.implicitWidth + 14
          height: 18
          radius: Theme.corner(9)
          color: root.hot

          Ink {
            id: reminderChip
            anchors.centerIn: parent
            text: "DONE?"
            font.pixelSize: Theme.smallSize
            font.bold: true
            color: root.hotInk
          }
        }
      }
    }

    // ------------------------------------------------------------- alert
    Layer {
      key: "alert"

      Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 12
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: root.alertData ? root.alertData.glyph : ""
          font.pixelSize: Theme.iconSize
          color: root.alertColor
        }
        Ink {
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - 80
          text: root.alertData ? root.alertData.label : ""
          font.bold: true
        }
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: alertValue.implicitWidth + 16
          height: 18
          radius: Theme.corner(9)
          color: root.alertColor

          Ink {
            id: alertValue
            anchors.centerIn: parent
            text: root.alertData ? root.alertData.value : ""
            font.pixelSize: Theme.smallSize
            font.bold: true
            color: root.hotInk
          }
        }
      }
    }

    Layer {
      key: "alertCard"

      Column {
        anchors.fill: parent
        anchors.margins: 16
        anchors.topMargin: 14
        spacing: 9

        Row {
          width: parent.width
          spacing: 10

          Ink {
            font.family: Theme.iconFamily
            anchors.verticalCenter: parent.verticalCenter
            text: root.alertData ? root.alertData.glyph : ""
            font.pixelSize: Theme.iconSize + 3
            color: root.alertColor
          }
          Ink {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 90
            text: root.alertData ? root.alertData.label : ""
            font.bold: true
            font.pixelSize: Theme.fontSize + 1
          }
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: cardValue.implicitWidth + 16
            height: 18
            radius: Theme.corner(9)
            color: root.alertColor

            Ink {
              id: cardValue
              anchors.centerIn: parent
              text: root.alertData ? root.alertData.value : ""
              font.pixelSize: Theme.smallSize
              font.bold: true
              color: root.hotInk
            }
          }
        }

        Ink {
          width: parent.width
          text: root.alertData && root.alertData.detail ? root.alertData.detail : " "
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }

        Row {
          spacing: 6

          Repeater {
            model: root.alertData && root.alertData.action ? ["Open System", "Dismiss"] : ["Dismiss"]

            delegate: Rectangle {
              id: alertBtn

              required property string modelData

              width: alertBtnText.implicitWidth + 24
              height: 26
              radius: Theme.corner(13)
              color: alertBtnArea.containsMouse ? root.veil(0.2) : root.veil(0.1)

              Ink {
                id: alertBtnText
                anchors.centerIn: parent
                text: alertBtn.modelData
                font.pixelSize: Theme.smallSize + 1
              }

              MouseArea {
                id: alertBtnArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  const action = alertBtn.modelData === "Dismiss" ? "" : root.alertData.action;
                  root.view = "";
                  if (action)
                    Moments.popupRequested(action, root.screenName());
                }
              }
            }
          }
        }
      }
    }

    // ------------------------------------------------------------- today
    // The time, weather, a month you can flip through, your market symbols,
    // and the focus timer. Scroll to walk through days, or click one.
    Layer {
      id: todayLayer
      key: "today"

      Item {
        id: todayBody
        anchors.fill: parent
        anchors.margins: 16
        anchors.leftMargin: 18
        anchors.rightMargin: 18

        // The height the card needs: its top margin, everything down to the
        // last block above the focus row, a gap, the focus row, bottom margin.
        readonly property real contentBottom: eventsList.visible ? eventsList.y + eventsList.height : ticker.visible ? ticker.y + ticker.height : monthGrid.y + monthGrid.height
        readonly property real needed: 16 + contentBottom + (Skin.island ? 6 + focusRuler.height + 10 : 14 + focusRow.height + 16)

        Column {
          id: todayTime
          anchors.left: parent.left
          anchors.top: parent.top
          spacing: 2

          // (The Dynamic island has the time right above.)
          Ink {
            visible: !Skin.island
            text: Time.time
            font.bold: true
            font.pixelSize: 30
          }
          Ink {
            visible: Skin.island
            text: Qt.formatDateTime(root.shownDay, "dddd d MMMM")
            font.bold: true
            font.pixelSize: 18
          }
          Ink {
            text: Skin.island ? root.shownDayAway : root.shownDayLabel
            color: root.inkDim
          }
        }

        Row {
          id: weatherChip
          visible: Weather.ready
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.topMargin: 4
          spacing: 10
          opacity: weatherHover.containsMouse ? 1 : 0.85

          Ink {
            font.family: Theme.iconFamily
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.glyph
            font.pixelSize: 26
            color: root.hot
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter

            Ink {
              anchors.right: parent.right
              text: Weather.tempC + "°"
              font.bold: true
              font.pixelSize: 18
            }
            Ink {
              anchors.right: parent.right
              text: Weather.place
              color: root.inkDim
              font.pixelSize: Theme.smallSize
            }
          }
        }

        // Click the weather for today's details.
        MouseArea {
          id: weatherHover
          visible: Weather.ready
          anchors.fill: weatherChip
          anchors.margins: -6
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            Weather.refresh();
            root.view = "weather";
          }
        }

        // Month title and arrows.
        Item {
          id: monthBar
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: todayTime.bottom
          anchors.topMargin: 10
          height: 26

          RollingText {
            anchors.centerIn: parent
            text: Qt.formatDateTime(root.shownMonth, "MMMM yyyy")
            bold: true
            color: root.ink
            pixelSize: Theme.fontSize
          }

          Repeater {
            model: [
              {
                glyph: Icons.chevronLeft,
                step: -1
              },
              {
                glyph: Icons.chevronRight,
                step: 1
              }
            ]

            delegate: Rectangle {
              id: monthArrow

              required property var modelData

              x: modelData.step < 0 ? 0 : monthBar.width - width
              width: 26
              height: 26
              radius: Theme.corner(13)
              color: monthArrowArea.containsMouse ? root.veil(0.14) : "transparent"

              Ink {
                font.family: Theme.iconFamily
                anchors.centerIn: parent
                text: monthArrow.modelData.glyph
                font.pixelSize: Theme.iconSize
              }

              MouseArea {
                id: monthArrowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.monthOffset += monthArrow.modelData.step
              }
            }
          }
        }

        Grid {
          id: monthGrid
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: monthBar.bottom
          anchors.topMargin: 4
          columns: 7

          readonly property real cellWidth: width / 7

          // A month change slides the grid in from the side it came from.
          transform: Translate {
            id: gridSlide
          }

          ParallelAnimation {
            id: monthSlideAnim

            NumberAnimation {
              target: gridSlide
              property: "x"
              from: root.monthStep * 26
              to: 0
              duration: Theme.motionBase
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: monthGrid
              property: "opacity"
              from: 0.15
              to: 1
              duration: Theme.motionBase
            }
          }

          Connections {
            target: root

            function onMonthSlide() {
              monthSlideAnim.restart();
            }
          }

          Repeater {
            model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

            delegate: Item {
              required property string modelData

              width: monthGrid.cellWidth
              height: 18

              Ink {
                anchors.centerIn: parent
                text: parent.modelData
                color: root.inkDim
                font.pixelSize: Theme.smallSize
              }
            }
          }

          Repeater {
            model: root.monthDays

            delegate: Item {
              id: dateCell

              required property var modelData

              width: monthGrid.cellWidth
              height: Skin.island ? 33 : 29

              Rectangle {
                anchors.centerIn: parent
                width: 27
                height: 27
                radius: Theme.corner(13.5)
                color: dateCell.modelData.today && !Skin.island ? root.hot : dateArea.containsMouse ? root.veil(0.14) : "transparent"
                border.width: dateCell.modelData.picked && !dateCell.modelData.today && !Skin.island ? 1.5 : 0
                border.color: root.hot

                // Dynamic island: today is ringed with ticks, the picked day
                // underlined.
                Loader {
                  anchors.centerIn: parent
                  active: Skin.island && dateCell.modelData.today
                  sourceComponent: TickRing {
                    ticks: 28
                    radius: 17
                    length: 3.5
                    thick: 1.4
                    tint: root.hot
                  }
                }
                Rectangle {
                  visible: Skin.island && dateCell.modelData.picked && !dateCell.modelData.today
                  anchors.horizontalCenter: parent.horizontalCenter
                  y: parent.height - (dateCell.modelData.cals.length > 0 ? 9 : 5)
                  width: 16
                  height: 1.6
                  color: root.hot
                }

                Ink {
                  anchors.centerIn: parent
                  anchors.verticalCenterOffset: dateCell.modelData.cals.length > 0 ? -2 : 0
                  text: dateCell.modelData.day
                  font.bold: dateCell.modelData.today
                  color: dateCell.modelData.today ? (Skin.island ? root.hot : root.hotInk) : dateCell.modelData.inMonth ? root.ink : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.28)
                }

                // Something on this day: one dot per calendar, in its colour.
                Row {
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: 3
                  spacing: 2
                  opacity: dateCell.modelData.inMonth ? 1 : 0.4

                  Repeater {
                    model: dateCell.modelData.cals.slice(0, 3)

                    delegate: Rectangle {
                      required property var modelData
                      width: Skin.island ? 2 : 4
                      height: 4
                      radius: Skin.island ? 0 : Theme.corner(2)
                      color: dateCell.modelData.today && modelData === 0 && !Skin.island ? root.hotInk : root.calColor(modelData)
                    }
                  }
                }
              }

              MouseArea {
                id: dateArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dayOffset = dateCell.modelData.offset
              }
            }
          }
        }

        // Market symbols from the Dashboard, drifting past.
        Rectangle {
          id: ticker
          visible: Dashboard.stocks.length > 0
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: monthGrid.bottom
          anchors.topMargin: 10
          height: 28
          radius: Theme.corner(14)
          color: Skin.island ? "transparent" : root.veil(0.07)
          clip: true

          component TickerRow: Row {
            spacing: 26
            y: (28 - height) / 2

            Repeater {
              model: Dashboard.stocks.filter(q => q.price !== undefined && q.previous)

              delegate: Row {
                id: quote

                required property var modelData
                readonly property real change: Dashboard.changePercent(modelData)

                spacing: 6

                Ink {
                  text: quote.modelData.symbol
                  font.pixelSize: Theme.smallSize + 1
                }
                Ink {
                  text: (quote.change >= 0 ? "+" : "") + quote.change.toFixed(1) + "%"
                  font.pixelSize: Theme.smallSize + 1
                  color: quote.change >= 0 ? root.good : root.rose
                }
              }
            }
          }

          Item {
            id: tape
            height: parent.height
            property real span: firstRow.implicitWidth + 26

            NumberAnimation on x {
              running: root.mode === "today" && tape.span > 30
              loops: Animation.Infinite
              from: 14
              to: 14 - tape.span
              duration: Math.max(4000, tape.span * 42)
            }

            TickerRow {
              id: firstRow
            }
            TickerRow {
              x: tape.span
            }
            TickerRow {
              x: tape.span * 2
            }
          }
        }

        // That day's calendar events.
        Column {
          id: eventsList
          visible: root.dayEvents.length > 0 || Skin.island
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: ticker.visible ? ticker.bottom : monthGrid.bottom
          anchors.topMargin: 12
          spacing: 2

          Ink {
            leftPadding: 2
            bottomPadding: 4
            visible: !Skin.island || root.dayEvents.length === 0
            text: Skin.island ? "Nothing planned" : root.dayOffset === 0 ? "TODAY" : Qt.formatDateTime(root.shownDay, "dddd").toUpperCase()
            font.pixelSize: Skin.island ? Theme.fontSize : Theme.smallSize
            font.bold: !Skin.island
            font.letterSpacing: Skin.island ? 0 : 1
            color: root.inkDim
          }

          Repeater {
            model: root.dayEvents

            delegate: Rectangle {
              id: eventRow

              required property var modelData
              readonly property bool isNext: Calendar.next !== null && Calendar.next.id === modelData.id
              readonly property bool isPast: !modelData.allDay && modelData.end <= Calendar.now

              width: parent.width
              height: 26
              radius: Theme.corner(9)
              color: isNext ? root.veil(0.07) : eventArea.containsMouse && modelData.link ? root.veil(0.05) : "transparent"
              opacity: isPast ? 0.45 : 1

              Rectangle {
                id: eventDot
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: Theme.corner(3)
                color: root.calColor(eventRow.modelData.cal ?? 0)
              }

              Ink {
                id: eventTime
                anchors.left: eventDot.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                text: eventRow.modelData.allDay ? "All day" : Calendar.clock(eventRow.modelData.start)
                font.bold: true
                font.pixelSize: Theme.smallSize + 1
                color: eventRow.isNext ? root.hot : root.ink
              }

              Ink {
                anchors.left: eventTime.right
                anchors.leftMargin: 6
                anchors.right: eventWhere.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: eventRow.modelData.title
                textFormat: Text.PlainText
              }

              Ink {
                id: eventWhere
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 120)
                text: eventRow.modelData.link ? "Join" : eventRow.modelData.allDay ? "" : Calendar.length(eventRow.modelData)
                font.pixelSize: Theme.smallSize
                font.bold: eventRow.modelData.link !== ""
                color: eventRow.modelData.link ? root.hot : root.inkDim
              }

              MouseArea {
                id: eventArea
                anchors.fill: parent
                enabled: eventRow.modelData.link !== ""
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.view = "";
                  Calendar.join(eventRow.modelData);
                }
              }
            }
          }
        }

        FocusRuler {
          id: focusRuler
          visible: Skin.island
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.bottomMargin: -6
          onStarted: root.view = ""
        }

        // The focus timer: presets, or the time left and a stop.
        Row {
          id: focusRow
          visible: !Skin.island
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          spacing: 8

          Ink {
            font.family: Theme.iconFamily
            anchors.verticalCenter: parent.verticalCenter
            text: Icons.timer
            color: Tones.timing ? root.hot : root.inkDim
            font.pixelSize: Theme.iconSize
          }

          Ink {
            anchors.verticalCenter: parent.verticalCenter
            text: Tones.timing ? Tones.formatLeft(Tones.timerLeft) + " left" : "Focus"
            font.bold: Tones.timing
            color: Tones.timing ? root.hot : root.ink
          }

          Item {
            width: 4
            height: 1
          }

          Repeater {
            model: Tones.timing ? ["stop"] : Tones.timerPresets

            delegate: Rectangle {
              id: focusChip

              required property var modelData
              readonly property bool isStop: modelData === "stop"

              anchors.verticalCenter: parent.verticalCenter
              width: focusText.implicitWidth + 18
              height: 24
              radius: Theme.corner(12)
              color: focusArea.containsMouse ? root.veil(0.2) : root.veil(0.1)
              scale: focusArea.pressed ? 0.9 : 1

              Behavior on scale {
                NumberAnimation {
                  duration: 260
                  easing.type: Easing.BezierSpline
                  easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
                }
              }

              Ink {
                id: focusText
                anchors.centerIn: parent
                text: focusChip.isStop ? "Stop" : focusChip.modelData + " min"
                font.pixelSize: Theme.smallSize + 1
              }

              MouseArea {
                id: focusArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (focusChip.isStop) {
                    Tones.stopTimer();
                  } else {
                    Tones.startTimer(focusChip.modelData);
                    root.view = "";
                  }
                }
              }
            }
          }
        }
      }
    }

    // ------------------------------------------------------------ player
    Layer {
      key: "player"

      // A wash of the cover's colour from the left.
      Rectangle {
        anchors.fill: parent
        radius: shape.radius
        visible: Media.hasCoverTint
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop {
            position: 0
            color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.3)
          }
          GradientStop {
            position: 0.75
            color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0)
          }
        }
      }

      // Appears while you scroll to change the volume here.
      Row {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 11
        anchors.rightMargin: 18
        spacing: 4
        opacity: root.volumeShown ? 1 : 0

        Behavior on opacity {
          NumberAnimation {
            duration: 180
          }
        }

        Ink {
          font.family: Theme.iconFamily
          text: Icons.volHigh
          font.pixelSize: Theme.smallSize + 1
          color: root.tint
        }
        Ink {
          text: Moments.sink && Moments.sink.audio ? Math.round(Moments.sink.audio.volume * 100) : ""
          font.pixelSize: Theme.smallSize + 1
          font.bold: true
        }
      }

      Column {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        Row {
          width: parent.width
          spacing: 14

          Art {
            width: 56
            height: 56
            corner: Theme.corner(14)
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 56 - 14 - 40 - 14
            spacing: 3

            Ink {
              width: parent.width
              text: Media.title || "Nothing playing"
              font.bold: true
              font.pixelSize: Theme.fontSize + 2
            }
            Ink {
              width: parent.width
              text: Media.artist
              color: root.inkDim
            }
          }

          Spectrum {
            anchors.verticalCenter: parent.verticalCenter
            bars: 5
            barWidth: 4
            barSpacing: 3
            minHeight: 4
            maxHeight: 24
            color: root.tint
            active: Media.playing && root.mode === "player"
          }
        }

        Row {
          width: parent.width
          spacing: 10

          Ink {
            anchors.verticalCenter: parent.verticalCenter
            text: Media.formatTime(Media.position)
            color: root.inkDim
            font.pixelSize: Theme.smallSize
          }

          Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 90
            height: 4
            radius: Theme.corner(2)
            color: root.veil(0.14)

            Rectangle {
              width: Media.length > 0 ? parent.width * Math.min(1, Media.position / Media.length) : 0
              height: parent.height
              radius: Theme.corner(2)
              color: root.tint

              Behavior on width {
                NumberAnimation {
                  duration: 900
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              anchors.margins: -6
              enabled: Media.seekable
              cursorShape: Qt.PointingHandCursor
              onClicked: mouse => Media.active.position = Media.length * Math.max(0, Math.min(1, mouse.x / track.width))
            }
          }

          Ink {
            anchors.verticalCenter: parent.verticalCenter
            text: Media.formatTime(Media.length)
            color: root.inkDim
            font.pixelSize: Theme.smallSize
          }
        }

        // Three lines at a time; the song's position scrolls them.
        Item {
          visible: Lyrics.available
          width: parent.width
          height: 64
          clip: true

          Column {
            width: parent.width
            y: 21 - Math.max(0, Lyrics.currentIndex) * 22

            Behavior on y {
              NumberAnimation {
                duration: 420
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1]
              }
            }

            Repeater {
              model: root.mode === "player" ? Lyrics.lines : []

              delegate: Item {
                id: lyric

                required property var modelData
                required property int index
                readonly property bool current: index === Lyrics.currentIndex

                width: parent.width
                height: 22

                Ink {
                  anchors.centerIn: parent
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  text: lyric.modelData.text
                  textFormat: Text.PlainText
                  font.bold: lyric.current
                  color: lyric.current ? root.tint : root.inkDim
                  opacity: Math.abs(lyric.index - Lyrics.currentIndex) > 1 ? 0 : 1

                  Behavior on color {
                    ColorAnimation {
                      duration: 300
                    }
                  }
                  Behavior on opacity {
                    NumberAnimation {
                      duration: 300
                    }
                  }
                }
              }
            }
          }
        }

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 22

          Repeater {
            model: [
              {
                glyph: Icons.prev,
                act: "prev"
              },
              {
                glyph: Media.playing ? Icons.pause : Icons.play,
                act: "toggle"
              },
              {
                glyph: Icons.next,
                act: "next"
              }
            ]

            delegate: Rectangle {
              id: ctl

              required property var modelData
              readonly property bool main: modelData.act === "toggle"

              width: main ? 40 : 32
              height: width
              radius: Theme.corner(width / 2)
              color: ctlArea.containsMouse ? root.veil(0.14) : main ? root.veil(0.08) : "transparent"
              scale: ctlArea.pressed ? 0.84 : 1

              Behavior on scale {
                SpringAnimation {
                  spring: 6
                  damping: 0.3
                  epsilon: 0.002
                }
              }

              GlyphSwap {
                anchors.centerIn: parent
                text: ctl.modelData.glyph
                color: root.ink
                font.pixelSize: ctl.main ? Theme.iconSize + 4 : Theme.iconSize + 1
              }

              MouseArea {
                id: ctlArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  const p = Media.active;
                  if (!p)
                    return;
                  if (ctl.modelData.act === "prev" && p.canGoPrevious)
                    p.previous();
                  else if (ctl.modelData.act === "next" && p.canGoNext)
                    p.next();
                  else if (ctl.modelData.act === "toggle" && p.canTogglePlaying)
                    p.togglePlaying();
                }
              }
            }
          }
        }
      }
    }

    // ------------------------------------------------------------- level
    Layer {
      id: levelLayer
      key: "level"

      readonly property string which: root.moment && root.moment.kind === "level" ? root.moment.which : "volume"
      readonly property real value: root.moment && root.moment.kind === "level" ? root.moment.value : 0

      Row {
        anchors.centerIn: parent
        spacing: 12

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          width: 16
          horizontalAlignment: Text.AlignHCenter
          font.pixelSize: Theme.iconSize
          color: levelLayer.which === "mute" ? root.inkDim : root.hot
          text: {
            switch (levelLayer.which) {
            case "mute":
              return Icons.volMute;
            case "brightness":
              return Icons.brightness;
            case "warmth":
              return Icons.warmth;
            }
            return Icons.volHigh;
          }
        }

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: 160
          height: 6
          radius: Theme.corner(3)
          color: root.veil(0.14)

          Rectangle {
            width: Math.max(height, parent.width * levelLayer.value)
            height: parent.height
            radius: Theme.corner(3)
            color: levelLayer.which === "mute" ? root.inkDim : root.hot

            Behavior on width {
              NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
              }
            }
          }
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          width: 28
          horizontalAlignment: Text.AlignRight
          text: levelLayer.which === "mute" ? "off" : Math.round(levelLayer.value * 100)
          font.bold: true
        }
      }
    }

    // ------------------------------------------------------------- toast
    Layer {
      id: toastLayer
      key: "toast"

      readonly property var m: root.moment && root.moment.kind === "toast" ? root.moment : ({
          glyph: "",
          label: "",
          state: "",
          on: true
        })

      Row {
        id: toastRow
        anchors.centerIn: parent
        spacing: 10

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: toastLayer.m.glyph
          font.pixelSize: Theme.iconSize
          color: toastLayer.m.on ? root.hot : root.inkDim
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: toastLayer.m.label
          font.bold: true
        }

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: chipText.implicitWidth + 14
          height: 18
          radius: Theme.corner(9)
          color: toastLayer.m.on ? root.hot : root.veil(0.14)

          Ink {
            id: chipText
            anchors.centerIn: parent
            text: toastLayer.m.state
            font.pixelSize: Theme.smallSize
            font.bold: true
            color: toastLayer.m.on ? root.hotInk : root.ink
          }
        }
      }
    }

    // ----------------------------------------------------------- palette
    Layer {
      id: paletteLayer
      key: "palette"

      readonly property var colors: root.moment && root.moment.kind === "palette" ? root.moment.colors : []

      Row {
        id: paletteRow
        anchors.centerIn: parent
        spacing: 7

        Repeater {
          model: paletteLayer.colors

          delegate: Rectangle {
            id: swatch

            required property var modelData
            required property int index

            property bool popped: false

            anchors.verticalCenter: parent.verticalCenter
            width: 12
            height: 12
            radius: Theme.corner(6)
            color: modelData
            border.width: 1
            border.color: root.veil(0.2)
            scale: popped ? 1 : 0

            Behavior on scale {
              NumberAnimation {
                duration: 420
                easing.type: Easing.OutBack
                easing.overshoot: 2
              }
            }

            // One after another, once the island has opened up.
            Timer {
              running: paletteLayer.shown
              interval: 180 + swatch.index * 70
              onTriggered: swatch.popped = true
            }
            Connections {
              target: paletteLayer
              function onShownChanged() {
                if (!paletteLayer.shown)
                  swatch.popped = false;
              }
            }
          }
        }

        Item {
          width: 4
          height: 1
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: "Theme updated"
          font.bold: true
        }
      }
    }

    // ---------------------------------------------------------- charging
    Layer {
      key: "charging"

      Row {
        anchors.centerIn: parent
        spacing: 10

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.batteryCharging
          color: root.good
          font.pixelSize: Theme.iconSize + 2
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: "Charging"
          font.bold: true
        }

        Ink {
          font.family: Theme.iconFamily
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.bolt
          color: root.good

          SequentialAnimation on opacity {
            running: root.mode === "charging"
            loops: Animation.Infinite
            NumberAnimation {
              to: 0.35
              duration: 600
            }
            NumberAnimation {
              to: 1
              duration: 600
            }
          }
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: Moments.batteryPercent + "%"
          font.bold: true
          color: root.good
        }
      }
    }

    // ------------------------------------------------------------ screenshot
    Layer {
      id: shotLayer
      key: "shot"

      readonly property string image: root.moment && root.moment.kind === "shot" ? String(root.moment.image) : ""

      Row {
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        ClippingRectangle {
          id: thumb
          anchors.verticalCenter: parent.verticalCenter
          width: 76
          height: 46
          radius: Theme.corner(9)
          color: root.veil(0.1)
          border.width: 1
          border.color: root.veil(0.2)
          rotation: shotLayer.shown ? 0 : -6
          scale: shotLayer.shown ? 1 : 0.6

          Behavior on rotation {
            NumberAnimation {
              duration: 700
              easing.type: Easing.OutBack
            }
          }
          Behavior on scale {
            NumberAnimation {
              duration: 700
              easing.type: Easing.OutBack
              easing.overshoot: 1.8
            }
          }

          Image {
            anchors.fill: parent
            source: shotLayer.image.length === 0 ? "" : shotLayer.image.startsWith("/") ? "file://" + shotLayer.image : shotLayer.image
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 160
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 3

          Ink {
            text: root.moment && root.moment.title ? root.moment.title : "Screenshot saved"
            font.bold: true
          }
          Ink {
            text: root.moment && root.moment.sub ? root.moment.sub : "Copied · click to open"
            color: root.inkDim
            font.pixelSize: Theme.smallSize + 1
          }
        }
      }
    }

    // ------------------------------------------------------------- clipboard
    // What was just copied. Everything it shows is built in Moments.qml.
    Layer {
      id: clipLayer
      key: "clip"

      readonly property var m: root.moment && root.moment.kind === "clip" ? root.moment : null
      // Kept so the text does not vanish while the card is folding away.
      property var held: null
      onMChanged: {
        if (m)
          held = m;
      }
      readonly property var d: m ?? held

      // The card waits while the pointer is on it.
      HoverHandler {
        onHoveredChanged: Moments.hold(hovered)
      }

      Item {
        id: clipHead
        x: 16
        y: clipLayer.d && clipLayer.d.pills.length === 0 && !clipLayer.d.note ? (parent.height - height) / 2 : 12
        width: parent.width - 32
        height: 26

        Rectangle {
          id: clipMark
          visible: clipLayer.d ? (clipLayer.d.swatch !== undefined || clipLayer.d.badge !== undefined) : false
          width: visible ? 26 : 0
          height: 26
          radius: Theme.corner(8)
          color: !clipLayer.d ? "transparent" : clipLayer.d.swatch ? clipLayer.d.swatch : clipLayer.d.tone === "good" ? root.good : clipLayer.d.tone === "dim" ? root.veil(0.12) : root.hot
          border.width: 1
          border.color: root.veil(0.18)

          Ink {
            anchors.centerIn: parent
            visible: clipLayer.d && !clipLayer.d.swatch
            text: clipLayer.d && clipLayer.d.badge ? clipLayer.d.badge : ""
            font.bold: true
            color: clipLayer.d && clipLayer.d.tone === "dim" ? root.inkDim : root.hotInk
          }
        }

        Ink {
          id: clipTitle
          anchors.left: clipMark.right
          anchors.leftMargin: clipMark.visible ? 12 : 0
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, clipHead.width - clipMark.width - (clipMark.visible ? 12 : 0) - clipSide.implicitWidth - 20 - clipDim.implicitWidth)
          text: clipLayer.d ? clipLayer.d.title : ""
          textFormat: Text.PlainText
          font.bold: true
          font.pixelSize: clipLayer.d && clipLayer.d.type === "unit" ? Theme.fontSize + 5 : Theme.fontSize + 1
        }

        Ink {
          id: clipDim
          anchors.left: clipTitle.right
          anchors.leftMargin: 5
          anchors.verticalCenter: parent.verticalCenter
          visible: text.length > 0
          text: clipLayer.d && clipLayer.d.titleDim ? clipLayer.d.titleDim : ""
          textFormat: Text.PlainText
          color: root.inkDim
          width: Math.min(implicitWidth, Math.max(0, clipHead.width - clipMark.width - clipTitle.width - clipSide.implicitWidth - 40))
        }

        Ink {
          id: clipSide
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: clipLayer.d && clipLayer.d.side ? clipLayer.d.side : ""
          color: root.inkDim
          font.pixelSize: Theme.smallSize
        }
      }

      Row {
        x: 16
        y: 12 + 26 + 8
        spacing: 8
        visible: clipLayer.d ? clipLayer.d.pills.length > 0 : false

        Repeater {
          model: clipLayer.d ? clipLayer.d.pills : []

          delegate: ClipPill {
            required property var modelData

            label: modelData.label
            main: modelData.main === true
            onActivated: {
              if (modelData.copy !== undefined) {
                Clipboard.copy(modelData.copy);
              } else if (modelData.open !== undefined) {
                Quickshell.execDetached(["xdg-open", modelData.open]);
                Moments.dismiss();
              }
            }
          }
        }

        Ink {
          anchors.verticalCenter: parent.verticalCenter
          visible: clipLayer.d && clipLayer.d.note ? clipLayer.d.note.length > 0 : false
          text: clipLayer.d && clipLayer.d.note ? clipLayer.d.note : ""
          color: root.inkDim
          font.pixelSize: Theme.smallSize + 1
        }
      }

      // Text and secret copies have no buttons; the note sits under the title.
      Ink {
        x: 16
        y: 12 + 26 + 6
        width: parent.width - 32
        visible: clipLayer.d ? clipLayer.d.pills.length === 0 && !!clipLayer.d.note : false
        text: clipLayer.d && clipLayer.d.note ? clipLayer.d.note : ""
        color: root.inkDim
        font.pixelSize: Theme.smallSize + 1
      }
    }

    // ------------------------------------------------- notification / answer
    Layer {
      id: noteLayer
      key: "notification"

      readonly property var m: root.moment && root.moment.kind === "notification" ? root.moment : null

      Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: 40
          height: 40
          radius: Theme.corner(12)
          color: noteIcon.status === Image.Ready ? "transparent" : root.hot

          IconImage {
            id: noteIcon
            anchors.fill: parent
            source: noteLayer.m && noteLayer.m.icon ? (noteLayer.m.icon.startsWith("/") ? "file://" + noteLayer.m.icon : noteLayer.m.icon) : ""
            visible: status === Image.Ready
          }

          Ink {
            font.family: Theme.iconFamily
            anchors.centerIn: parent
            visible: noteIcon.status !== Image.Ready
            text: Icons.bell
            font.pixelSize: Theme.iconSize + 4
            color: root.hotInk
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: 300
          spacing: 3

          Ink {
            width: parent.width
            text: noteLayer.m ? (noteLayer.m.summary || noteLayer.m.appName) : ""
            font.bold: true
          }
          Ink {
            width: parent.width
            text: noteLayer.m ? String(noteLayer.m.body).replace(/<[^>]*>/g, "").replace(/\s+/g, " ") : ""
            color: root.inkDim
            textFormat: Text.PlainText
          }
        }
      }
    }

    Layer {
      id: answerLayer
      key: "answer"

      Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: 40
          height: 40
          radius: Theme.corner(12)
          color: root.hot

          Ink {
            font.family: Theme.iconFamily
            anchors.centerIn: parent
            text: Icons.ai
            font.pixelSize: Theme.iconSize + 4
            color: root.hotInk
          }
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: 300
          spacing: 3

          Ink {
            text: "AI assistant · answer ready"
            font.bold: true
          }
          Ink {
            width: parent.width
            text: root.moment && root.moment.kind === "answer" ? root.moment.text : ""
            color: root.inkDim
            textFormat: Text.PlainText
          }
        }
      }
    }
  }

  // ------------------------------------------------------------ satellites
  // The quick action under the pointer, named just below the island.
  Rectangle {
    readonly property var action: {
      if (root.mode !== "quick")
        return null;
      let i = root.quickHover;
      return i >= 0 ? root.quickActions[i] : null;
    }

    x: (root.width - width) / 2
    y: shape.y + shape.height + 8
    width: quickName.implicitWidth + 22
    height: 24
    radius: Theme.corner(12)
    color: root.body
    border.width: 1
    border.color: root.rim
    opacity: action ? 1 : 0
    visible: opacity > 0.01

    Behavior on opacity {
      NumberAnimation {
        duration: 140
      }
    }

    Ink {
      id: quickName
      anchors.centerIn: parent
      text: parent.action ? parent.action.name + (parent.action.id === "shot" ? "" : parent.action.on ? " · on" : " · off") : ""
      font.pixelSize: Theme.smallSize + 1
    }
  }

  // A bubble on its way into the island when its card opens.
  Rectangle {
    id: flyer

    width: root.compactH
    height: root.compactH
    radius: Theme.corner(height / 2)
    color: root.body
    border.width: 1
    border.color: root.veil(0.1)
    opacity: 0
    visible: opacity > 0.01
    z: 30

    function fly(fromX, fromY) {
      // The Dynamic island's drops melt back in by themselves.
      if (Skin.island)
        return;
      flyAnim.stop();
      flyer.x = fromX;
      flyer.y = fromY;
      flyer.scale = 1;
      flyer.opacity = 1;
      flyAnim.toX = (root.width - flyer.width) / 2;
      flyAnim.start();
    }

    ParallelAnimation {
      id: flyAnim
      property real toX: 0

      NumberAnimation {
        target: flyer
        property: "x"
        to: flyAnim.toX
        duration: 380
        easing.type: Easing.InCubic
      }
      NumberAnimation {
        target: flyer
        property: "scale"
        to: 0.6
        duration: 380
        easing.type: Easing.InCubic
      }
      SequentialAnimation {
        PauseAnimation {
          duration: 200
        }
        NumberAnimation {
          target: flyer
          property: "opacity"
          to: 0
          duration: 180
        }
      }
    }
  }

  // One bubble beside the island for something that runs a while. Width
  // animates between 0 and its slot, so bubbles slide apart and together as
  // others come and go; the island itself never moves. Hover for what it is.
  component Bubble: Item {
    id: bub

    required property string key
    property string label: ""
    property string detail: ""
    signal activated

    default property alias content: face.data
    readonly property bool on: root.bubbleKeys.includes(key)
    readonly property bool hovered: bubArea.containsMouse
    // Melted into the island: the face fades toward it, the slot stays.
    property bool absorbed: false
    // The music bubble shows its track in the island itself, so it needs no tip.
    property bool showTip: true

    // Dynamic island: as wide as what it says, sliding out from under the pill
    // (or the one before it) as their tab grows to make room.
    property bool leftSide: false
    readonly property real faceWidth: root.dropWidth(key)
    z: Skin.island ? -root.dropOrder.indexOf(key) : 0
    width: on ? faceWidth + root.bubbleGap : 0
    height: root.compactH
    visible: width > 0.5

    Behavior on width {
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }

    Rectangle {
      id: face
      x: Skin.island ? (bub.leftSide ? 0 : bub.width - bub.faceWidth) : bub.absorbed ? -6 : 6
      width: bub.faceWidth
      height: root.compactH
      radius: Skin.neon ? 0 : height / 2
      color: Skin.neon || (root.paper && !Skin.island) ? "transparent" : root.body
      border.width: Skin.neon || Skin.island ? 0 : 1
      border.color: root.rim
      opacity: Skin.island ? Math.min(1, bub.width / 12) : bub.on && !bub.absorbed ? 1 : 0

      // Neon: a small cut-corner slab with a faint glow, like the island.
      CutShape {
        visible: Skin.neon
        cut: 7
        grow: 2
        stroke: Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, bub.hovered ? 0.45 : 0.2)
        strokeWidth: 1.5
      }
      CutShape {
        visible: Skin.neon
        cut: 7
        fill: "#000000"
        stroke: Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.5)
      }
      scale: Skin.island ? (bubArea.pressed ? 0.94 : 1) : bub.on && !bub.absorbed ? (bubArea.pressed ? 0.88 : 1) : 0.3

      Behavior on x {
        // The drop rides on its slot's width, which is animated already.
        enabled: !Skin.island
        NumberAnimation {
          duration: 380
          easing.type: Easing.OutCubic
        }
      }

      Behavior on opacity {
        enabled: !Skin.island
        NumberAnimation {
          duration: 220
        }
      }
      Behavior on scale {
        NumberAnimation {
          duration: root.morphMs
          easing.type: Easing.BezierSpline
          easing.bezierCurve: root.popCurve
        }
      }
    }

    MouseArea {
      id: bubArea
      // The slot, not the face: the face slides away while melted in, and the
      // pointer must still count as over the bubble.
      x: Skin.island ? face.x : 6
      width: bub.faceWidth
      height: root.compactH
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: bub.activated()
    }

    // What it is, under the bubble while hovered.
    Rectangle {
      x: face.x + face.width / 2 - width / 2
      y: root.compactH + 6
      width: tipColumn.implicitWidth + 22
      height: tipColumn.implicitHeight + 12
      radius: Theme.corner(11)
      color: root.body
      border.width: 1
      border.color: root.veil(0.08)
      opacity: bubArea.containsMouse && bub.on && bub.showTip ? 1 : 0
      visible: opacity > 0.01

      Behavior on opacity {
        NumberAnimation {
          duration: 140
        }
      }

      Column {
        id: tipColumn
        anchors.centerIn: parent
        spacing: 1

        Ink {
          anchors.horizontalCenter: parent.horizontalCenter
          text: bub.label
          font.bold: true
          font.pixelSize: Theme.smallSize + 1
          textFormat: Text.PlainText
        }
        Ink {
          anchors.horizontalCenter: parent.horizontalCenter
          visible: bub.detail.length > 0
          width: Math.min(implicitWidth, 300)
          text: bub.detail
          color: root.inkDim
          font.pixelSize: Theme.smallSize
          textFormat: Text.PlainText
        }
      }
    }
  }

  // A glyph that keeps turning while its bubble is out.
  component Spinner: Ink {
    id: spinner
    font.family: Theme.iconFamily
    property bool running: true
    anchors.centerIn: parent
    font.pixelSize: Theme.iconSize + 1
    color: root.hot

    // Turns in steps, not smoothly: a smooth turn redraws every monitor at 60 fps.
    Timer {
      running: spinner.running
      repeat: true
      interval: 300
      onTriggered: spinner.rotation = (spinner.rotation + 45) % 360
    }
  }

  // A glyph that breathes while its bubble is out.
  component Breather: Ink {
    id: breather
    font.family: Theme.iconFamily
    property bool running: true
    anchors.centerIn: parent
    font.pixelSize: Theme.iconSize
    color: root.hot
    opacity: breather.running ? Breath.fade(0.35) : 1
  }

  Row {
    id: bubbleRow

    x: Skin.island ? home.x + home.width : shape.x + shape.width
    y: root.homeY
    // Dynamic island: they come out from under the pill, but a card on its way
    // passes behind them.
    z: Skin.island ? 0.5 : 0
    height: root.compactH
    spacing: 0

    Bubble {
      id: musicBubble
      key: "music"
      showTip: Skin.island
      absorbed: root.musicPeekHeld
      label: Media.title
      detail: Media.artist
      onActivated: {
        const p = musicBubble.mapToItem(null, 6, 0);
        flyer.fly(p.x, p.y);
        Moments.dismiss();
        root.view = "player";
      }

      // The cover, round like the bubble (square in Neon); dimmed while paused.
      Art {
        x: Skin.island ? 5 : (parent.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        width: root.compactH - (Skin.island ? 10 : 6)
        height: width
        corner: Skin.neon ? 2 : width / 2
        opacity: Media.playing ? 1 : 0.5
      }
      Spectrum {
        visible: Skin.island
        x: 31
        anchors.verticalCenter: parent.verticalCenter
        bars: 4
        maxHeight: 13
        color: root.tint
        active: Skin.island && Media.playing && musicBubble.on
      }
    }

    Bubble {
      id: claudeBubble
      key: "claude"
      label: ClaudeCode.working ? ClaudeCode.working.project || "Claude" : "Claude"
      detail: ClaudeCode.working ? (ClaudeCode.working.detail ? ClaudeCode.working.detail + " · " : "") + ClaudeCode.formatElapsed(root.claudeElapsed) : ""
      onActivated: root.openCard("claude", claudeBubble)

      Spinner {
        text: Icons.sparkle
        running: claudeBubble.on
      }
    }

    Bubble {
      id: thinkingBubble
      key: "thinking"
      label: "AI is answering"
      detail: "Click to open the chat"
      onActivated: {
        if (!AiChat.open)
          AiChat.toggle();
      }

      Breather {
        text: Icons.ai
        running: thinkingBubble.on
      }
    }

    Bubble {
      id: updatesBubble
      key: "updates"
      label: Updates.count > 0 ? "Installing " + Updates.count + " update" + (Updates.count === 1 ? "" : "s") : "Installing updates"
      detail: "Click for details"
      onActivated: root.openCard("updates", updatesBubble)

      Spinner {
        text: Icons.updates
        running: updatesBubble.on
      }
    }

    Bubble {
      id: downloadBubble
      key: "download"
      label: Downloads.label
      detail: Downloads.status
      onActivated: root.openCard("download", downloadBubble)

      DownloadRing {
        anchors.centerIn: parent
        width: 18
        height: 18
      }
    }

    // A long job from a drop, once it has let go of the island.
    Bubble {
      key: "file"
      label: FileActions.job ? FileActions.job.name : ""
      detail: FileActions.busyText + (FileActions.queue.length > 0 ? " · " + FileActions.queue.length + " more" : "") + " · click to stop"
      onActivated: FileActions.cancel()

      Ring {
        anchors.centerIn: parent
        width: 18
        height: 18
        progress: 1 - FileActions.progress
      }
    }

    Bubble {
      id: timerBubble
      key: "timer"
      label: "Focus"
      detail: Tones.formatLeft(Tones.timerLeft) + (Tones.timerPaused ? " · paused" : " left")
      onActivated: root.openCard("timer", timerBubble)

      Ring {
        x: Skin.island ? 7 : (parent.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
      }
      Ink {
        visible: Skin.island
        x: 31
        anchors.verticalCenter: parent.verticalCenter
        text: Tones.formatLeft(Tones.timerLeft)
        font.features: Theme.tabular
        color: Tones.timerPaused ? root.inkDim : root.ink
      }
    }

    Bubble {
      id: toneBubble
      key: "tone"
      label: Tones.active ? Tones.nameFor(Tones.playing) : ""
      detail: Tones.active ? Tones.playing + " Hz" : ""
      onActivated: Moments.popupRequested("tones", root.screenName())

      Breather {
        text: Icons.sineWave
        running: toneBubble.on
      }
    }

    Bubble {
      id: stopwatchBubble
      key: "stopwatch"
      label: "Stopwatch"
      detail: Stopwatch.format(Stopwatch.elapsed, false) + (Stopwatch.running ? "" : " · paused")
      onActivated: {
        const p = stopwatchBubble.mapToItem(null, 6, 0);
        flyer.fly(p.x, p.y);
        Moments.dismiss();
        root.view = "stopwatch";
      }

      Ink {
        font.family: Theme.iconFamily
        anchors.centerIn: parent
        text: Icons.timer
        color: Stopwatch.running ? root.hot : root.inkDim
        font.pixelSize: Theme.iconSize
      }
    }

    Bubble {
      id: driveBubble
      key: "drive"
      label: Drives.drives.length > 1 ? Drives.drives.length + " USB drives" : Drives.drives.length === 1 ? Drives.drives[0].name : ""
      detail: Drives.ejecting !== "" ? "Ejecting…" : "Click to eject safely"
      onActivated: root.openCard("drive", driveBubble)

      Breather {
        text: Icons.usbDrive
        running: Drives.ejecting !== ""
      }
    }

    Bubble {
      key: "phone"
      label: Phone.name + " · " + Phone.battery + "%"
      detail: "Battery low · click to ping it"
      onActivated: Phone.ping()

      Ink {
        anchors.centerIn: parent
        text: Phone.battery >= 0 ? Phone.battery : ""
        font.pixelSize: Theme.smallSize
        font.bold: true
        color: root.rose
      }
    }

    Bubble {
      id: meetingBubble
      key: "meeting"
      label: Calendar.soon ? Calendar.soon.title : ""
      detail: Calendar.soon ? Calendar.countdown(Calendar.soon) + " · " + Calendar.range(Calendar.soon) : ""
      onActivated: root.openCard("meeting", meetingBubble)

      Ink {
        anchors.centerIn: parent
        text: Calendar.soon ? Math.max(0, Calendar.minutesToNext) : ""
        font.pixelSize: Theme.smallSize
        font.bold: true
        color: root.calColor(Calendar.soon ? Calendar.soon.cal ?? 0 : 0)
      }
    }

    // The Dynamic island's own drops: what the other skins keep on the bar or
    // in the island's tail.
    Bubble {
      key: "record"
      label: "Recording the screen"
      detail: "Click to stop"
      onActivated: Recorder.stop()

      Row {
        anchors.centerIn: parent
        spacing: 7
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: 9
          height: 9
          radius: 4.5
          color: Theme.crit
        }
        Ink {
          anchors.verticalCenter: parent.verticalCenter
          text: Recorder.formatTime(Recorder.seconds)
          font.features: Theme.tabular
          color: Theme.crit
        }
      }
    }

    Bubble {
      key: "notes"
      label: Notifications.count + (Notifications.count === 1 ? " notification" : " notifications")
      onActivated: {
        Moments.dismiss();
        root.view = root.view === "inbox" ? "" : "inbox";
      }

      CountFace {
        glyph: Icons.bellBadge
        count: Notifications.count
      }
    }

    Bubble {
      key: "shelf"
      label: "Shelf"
      detail: Shelf.count + (Shelf.count === 1 ? " file" : " files")
      onActivated: {
        Moments.dismiss();
        root.view = root.view === "shelf" ? "" : "shelf";
      }

      CountFace {
        glyph: Icons.shelf
        count: Shelf.count
      }
    }
  }

  component CountFace: Row {
    property string glyph: ""
    property int count: 0
    anchors.centerIn: parent
    spacing: 5

    Ink {
      anchors.verticalCenter: parent.verticalCenter
      font.family: Theme.iconFamily
      text: parent.glyph
      color: root.hot
    }
    Ink {
      anchors.verticalCenter: parent.verticalCenter
      text: parent.count
      font.bold: true
    }
  }

  // Nearest the pill first: each drop comes out from under the one before it.
  readonly property var dropOrder: ["claudeWide", "music", "claude", "thinking", "updates", "download", "file", "timer", "tone", "stopwatch", "drive", "phone", "meeting", "record", "notes", "shelf"]

  // Claude working: the one drop on the left, with room to say what it's doing.
  Bubble {
    id: claudeWide
    key: "claudeWide"
    leftSide: true
    x: home.x - width
    y: root.homeY
    z: 0.5
    label: ClaudeCode.working ? ClaudeCode.working.project || "Claude" : "Claude"
    detail: ClaudeCode.formatElapsed(root.claudeElapsed)
    onActivated: root.openCard("claude", claudeWide)

    Item {
      x: 8
      width: 16
      height: parent.height
      Spinner {
        text: Icons.sparkle
        running: claudeWide.on
      }
    }
    Ink {
      x: 30
      width: parent.width - 42
      anchors.verticalCenter: parent.verticalCenter
      text: ClaudeCode.working ? ClaudeCode.working.detail || ClaudeCode.working.project || "Working" : ""
      textFormat: Text.PlainText
      elide: Text.ElideRight
    }
  }

  // ------------------------------------------------------- files dropped on it
  DropActions {
    id: dropTool

    anchors.fill: parent
    // Behind the pill they drip from and the tab it hangs on (homeTab).
    z: -60
    pillX: Skin.island ? home.x + home.width / 2 : shape.x + shape.width / 2
    pillWidth: Skin.island ? home.width : shape.width
    pillBottom: Skin.island ? root.tabHeight : root.homeY + root.compactH
    cardTop: Skin.island ? Theme.dropTop : root.homeY
    body: Qt.rgba(root.body.r, root.body.g, root.body.b, 1)
    ink: root.ink
    hot: root.hot
    warm: root.rose
    rim: root.rim
    roomy: root.mode === "drop" || root.mode === "fileDone"
  }

  // ------------------------------------------------------- every app's volume
  SoundDrops {
    id: soundTool

    anchors.fill: parent
    z: -60
    screenName: root.screenName()
    pillX: dropTool.pillX
    pillWidth: dropTool.pillWidth
    pillBottom: dropTool.pillBottom
    cardTop: dropTool.cardTop
    body: dropTool.body
    ink: root.ink
    hot: root.hot
    rim: root.rim
    onOpenChanged: {
      if (open) {
        Moments.dismiss();
        root.view = "";
      }
    }
  }

  // Tapped open, they go away when you click anywhere else.
  HyprlandFocusGrab {
    windows: [root]
    active: soundTool.open && Mixer.sticky
    onCleared: Mixer.hide()
  }

  // As big as the window, but only what `mask` lets through ever reaches it:
  // the island itself, and once a file is over that, the drops too.
  DropArea {
    anchors.fill: parent
    keys: ["text/uri-list"]
    onEntered: drag => {
      if (root.shelfDragging && !root.dragLeft)
        return;
      if (dropTool.enter(drag.urls, drag.x, drag.y)) {
        Mixer.hide();
        Moments.dismiss();
        root.view = "";
      }
    }
    onExited: {
      root.dragLeft = true;
      dropTool.leave();
    }
    onPositionChanged: drag => {
      if (dropTool.open)
        dropTool.moveTo(drag.x, drag.y);
    }
    onDropped: drop => {
      if (dropTool.open && dropTool.drop(drop.x, drop.y))
        drop.accept(Qt.CopyAction);
    }
  }

  // ------------------------------------------------- dynamic island: the pill
  // Over the island, so a card's contents come out from behind it.
  HomeTab {
    z: 1
    opacity: home.opacity
  }

  // Along the whole tab, over the pill and the bubbles that sit on it.
  TabRim {
    z: 3
    property real shown: Skin.islandBorder ? 1 : 0
    visible: !Skin.creamy && homeTab.visible && opacity > 0.01
    opacity: home.opacity * shown
    Behavior on shown {
      NumberAnimation {
        duration: Theme.motionBase
      }
    }
    x: homeTab.x
    width: homeTab.width
    height: homeTab.height
    r: homeTab.r
  }
  PaperRim {
    id: paperEdge
    z: 3
    property real shown: Skin.islandBorder ? 1 : 0
    visible: Skin.creamy && homeTab.visible && opacity > 0.01
    opacity: home.opacity * shown
    Behavior on shown {
      NumberAnimation {
        duration: Theme.motionBase
      }
    }
    // On whole pixels, or the fine line blurs down the sides.
    x: Math.round(homeTab.x)
    width: Math.round(homeTab.width)
    height: homeTab.height
    r: homeTab.r
  }
  // Its shadow: ever wider, fainter shapes behind the tab, which follow every
  // resize for free. They start above the screen, so only the pill casts one.
  Repeater {
    model: [[1, 0.09], [2, 0.07], [3.5, 0.05], [5, 0.035], [7, 0.02], [9, 0.012]]

    delegate: Rectangle {
      required property var modelData
      readonly property real d: modelData[0]
      z: -51
      // (Filled, so they would darken the terminal, which is under this window.)
      visible: opacity > 0.01 && homeTab.hollow === 0
      opacity: homeTab.visible ? home.opacity * Math.max(paperEdge.visible ? paperEdge.opacity : 0, root.grownShare) : 0
      x: homeTab.x - d
      y: -20
      width: homeTab.width + d * 2
      height: homeTab.height + 20 + d + 1
      bottomLeftRadius: homeTab.r + d
      bottomRightRadius: homeTab.r + d
      color: Skin.creamy ? Qt.rgba(Theme.creamInk.r, Theme.creamInk.g, Theme.creamInk.b, modelData[1]) : Qt.rgba(0, 0, 0, modelData[1] * 1.6)
    }
  }

  Item {
    id: home

    // Where it is heading, without the hover: what the panels line up with.
    readonly property real calmWidth: 26 + homeSpaces.implicitWidth + 14 + homeClock.implicitWidth + 14 + (homeLayout.visible ? homeLayout.width : 0) + homeStatus.implicitWidth
    readonly property real restWidth: Math.round(calmWidth + homeTitle.target + homeDate.target + homeTools.target)
    // Its own width, and what it has been pulled wider by. The slack goes either
    // side of the clock, so the workspaces and the status ride on the ends.
    property real ownWidth: root.homeShown ? restWidth : shape.width
    readonly property real slack: root.homeShown && (root.dropped || root.guest || root.grownShare > 0) ? Math.max(0, root.grownWidth - ownWidth - claudeWide.width - bubbleRow.width - root.dotsNow) : 0

    visible: Skin.island && opacity > 0.01
    enabled: root.homeShown
    opacity: root.homeShown ? 1 : 0
    z: 2
    x: root.homeShown ? (root.width - width) / 2 + root.barShift : shape.x
    y: root.homeY
    // A slim message is the island behind, in this same spot: keep to its size
    // so one can fade into the other.
    width: ownWidth + slack
    height: root.compactH
    scale: root.dropped ? 1 : shape.scale
    transform: [
      Translate {
        x: root.nudge
        y: islandDrop.y
      },
      Scale {
        origin.x: home.width / 2
        origin.y: home.height / 2
        xScale: 1 + root.stretch / Math.max(1, home.width)
        yScale: 1 - root.stretch * 0.006
      }
    ]

    Behavior on opacity {
      NumberAnimation {
        duration: 180
      }
    }
    Behavior on ownWidth {
      enabled: root.homeShown
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }

    HoverHandler {
      id: homeHover
    }

    // At rest a click falls through to the island behind, as on every skin.
    // With a card out, it calls the card back in.
    MouseArea {
      anchors.fill: parent
      visible: root.dropped
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        Moments.dismiss();
        root.view = "";
      }
      onWheel: wheel => root.scrolled(wheel)
    }

    Item {
      anchors.fill: parent
      clip: true

      Row {
        x: 13
        height: parent.height

        Workspaces {
          id: homeSpaces
          cardOut: root.dropped
          anchors.verticalCenter: parent.verticalCenter
          barScreen: root.screen
          windowLeft: root.screen ? (root.screen.width - root.width) / 2 : 0

          // The pill leans the way you went.
          onActiveSlotChanged: {
            if (!ready || !Skin.island || !root.homeShown)
              return;
            nudgeAnim.amount = movingRight ? 7 : -7;
            nudgeAnim.restart();
            root.stretch = 12;
            stretchRelease.restart();
          }
        }

        Reveal {
          id: homeTitle
          shown: root.homeWide && homeTitleText.present
          lead: 14

          WindowTitle {
            id: homeTitleText
            anchors.verticalCenter: parent.verticalCenter
            // What the screen leaves, with the drops either side: a portrait
            // monitor is only 1080 wide.
            maxWidth: Math.max(40, Math.min(170, root.width - root.leftReach - root.rightBubbles - home.calmWidth - homeDate.target - homeTools.target - 60))

            TapHandler {
              onTapped: root.titleTapped()
            }
          }
        }

        Item {
          width: 14 + home.slack / 2
          height: 1
        }

        Row {
          id: homeClock
          anchors.verticalCenter: parent.verticalCenter
          spacing: 8

          HoverHandler {
            id: clockHover
          }

          ClockFace {
            anchors.verticalCenter: parent.verticalCenter
            text: Time.time
            accent: root.hot
            ink: root.ink
          }
          Ink {
            anchors.verticalCenter: parent.verticalCenter
            visible: Notifications.doNotDisturb
            font.family: Theme.iconFamily
            text: Icons.bellOff
            color: root.inkDim
          }
        }

        Reveal {
          id: homeDate
          shown: root.homeWide
          lead: 8

          Ink {
            anchors.verticalCenter: parent.verticalCenter
            text: Time.date
            color: root.inkDim
          }
        }

        Reveal {
          id: homeTools
          shown: root.homeWide
          lead: 14

          TrayIsland {
            anchors.verticalCenter: parent.verticalCenter
            hostWindow: root
          }
          Ink {
            anchors.verticalCenter: parent.verticalCenter
            font.family: Theme.iconFamily
            font.pixelSize: Theme.iconSize + 2
            text: Icons.palette
            color: paletteArea.containsMouse ? root.hot : root.inkDim

            MouseArea {
              id: paletteArea
              anchors.fill: parent
              anchors.margins: -5
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.skinsTapped()
            }
          }
        }

        Item {
          width: 14 + home.slack / 2
          height: 1
        }

        // The keyboard layout, when there's more than one: EN, SR or СР. A
        // click, or Mod+Space, goes to the next (KeyboardLayout.qml).
        Item {
          id: homeLayout
          visible: KeyboardLayout.many
          width: layoutChip.width + 10
          height: parent.height

          Rectangle {
            id: layoutChip
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(28, layoutCode.implicitWidth + 12)
            height: 18
            radius: Theme.corner(9)
            // Lit while away from the first (default) layout, so typing in
            // Serbian by mistake is hard to miss.
            readonly property bool away: KeyboardLayout.index > 0
            color: away ? root.hot : root.veil(layoutArea.containsMouse ? 0.2 : 0.1)

            Behavior on color {
              ColorAnimation {
                duration: 220
              }
            }
            Behavior on width {
              NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
              }
            }

            Ink {
              id: layoutCode
              anchors.centerIn: parent
              text: KeyboardLayout.current.code
              font.pixelSize: Theme.smallSize
              font.bold: true
              font.letterSpacing: 0.6
              color: layoutChip.away ? root.hotInk : root.inkDim

              // A small drop into place on every switch.
              onTextChanged: layoutPop.restart()
              transform: Translate {
                id: layoutShift
              }
              SequentialAnimation {
                id: layoutPop
                PropertyAction {
                  target: layoutShift
                  property: "y"
                  value: -5
                }
                NumberAnimation {
                  target: layoutShift
                  property: "y"
                  to: 0
                  duration: 340
                  easing.type: Easing.OutBack
                  easing.overshoot: 2.2
                }
              }
            }

            MouseArea {
              id: layoutArea
              anchors.fill: parent
              anchors.margins: -5
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: KeyboardLayout.next()
            }
          }
        }

        StatusFace {
          id: homeStatus
          anchors.verticalCenter: parent.verticalCenter
          lit: homeStatusArea.containsMouse || root.statusOut

          MouseArea {
            id: homeStatusArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
              if (event.button === Qt.RightButton) {
                if (homeStatus.audio)
                  Volume.toggleMute(homeStatus.sink);
                return;
              }
              root.view = "";
              root.statusTapped();
            }
            onWheel: wheel => root.scrolled(wheel)
          }
        }
      }
    }
  }

  // A green dot while something records the mic, orange for the camera. Hover
  // to see which app.
  component PrivacyDot: Rectangle {
    id: pdot

    property bool on: false
    property string label: ""

    y: root.homeY + (root.compactH - height) / 2
    width: 8
    height: 8
    radius: Theme.corner(4)
    scale: on ? 1 : 0
    visible: scale > 0.01

    Behavior on scale {
      NumberAnimation {
        duration: 500
        easing.type: Easing.OutBack
        easing.overshoot: 2
      }
    }

    MouseArea {
      id: pdotArea
      anchors.fill: parent
      anchors.margins: -5
      hoverEnabled: true
    }

    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      y: 18
      width: pdotLabel.implicitWidth + 20
      height: 24
      radius: Theme.corner(10)
      color: root.body
      opacity: pdotArea.containsMouse ? 1 : 0

      Behavior on opacity {
        NumberAnimation {
          duration: 140
        }
      }

      Ink {
        id: pdotLabel
        anchors.centerIn: parent
        text: pdot.label
        font.pixelSize: Theme.smallSize + 1
      }
    }
  }

  PrivacyDot {
    id: micDot
    x: (IdleInhibit.enabled ? dot.x + dot.width : root.bubblesRight) + 6
    color: root.good
    on: Privacy.micInUse
    label: "Microphone · " + Privacy.micApps.join(", ")
  }

  PrivacyDot {
    id: camDot
    x: micDot.x + (Privacy.micInUse ? micDot.width + 6 : 0)
    color: "#F59A6E"
    on: Privacy.camInUse
    label: "Camera · " + Privacy.camApps.join(", ")
  }

  // Keep awake: a small breathing dot beside the island, like a privacy light.
  Rectangle {
    id: dot

    x: root.bubblesRight + 6
    y: root.homeY + (root.compactH - height) / 2
    width: 7
    height: 7
    radius: Theme.corner(3.5)
    color: root.hot
    scale: IdleInhibit.enabled ? 1 : 0
    visible: scale > 0.01

    Behavior on scale {
      NumberAnimation {
        duration: 450
        easing.type: Easing.OutBack
        easing.overshoot: 2
      }
    }
    opacity: IdleInhibit.enabled ? Breath.fade(0.45) : 1

    MouseArea {
      anchors.fill: parent
      anchors.margins: -5
      cursorShape: Qt.PointingHandCursor
      onClicked: IdleInhibit.enabled = false
    }
  }
}
