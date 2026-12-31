pragma Singleton

// Mixer.qml — every app making sound, for the island's sound drops
// (widgets/SoundDrops.qml): its volume, how loud it is right now, which output
// it plays on, and hearing only one of them.
//
// Mod+A: hold it and the drops are out until you let go; a quick tap leaves them
// out until you tap again or click elsewhere. While it is held Hyprland is in
// the `sound` submap (hyprland.lua / hyprland.conf), or Mod + left mouse would
// move the window underneath instead of reaching a drop.

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import QtQuick

Singleton {
  id: root

  // ------------------------------------------------------------ in and out
  property bool open: false
  property string screenName: ""
  // Out until dismissed, instead of until the key is let go.
  property bool sticky: false
  // A drop is in the hand; letting go of the key waits for that.
  property bool busy: false
  property bool leaving: false
  property real pressedAt: 0
  // Still on screen while it slips back in; set by the widget.
  property bool folding: false
  // The sound panel is open (widgets/SoundStrip.qml).
  property bool watched: false
  readonly property bool active: open || folding || watched || solo !== ""

  function show(stay) {
    root.sticky = stay;
    root.leaving = false;
    root.screenName = Hyprland.focusedMonitor?.name ?? "";
    root.open = true;
    root.lookUp();
  }

  function hide() {
    // The key's release normally leaves the `sound` submap; this covers a lost
    // release (or `hyprctl dispatch global`, which only presses), so the
    // shortcuts never stay off once the drops are gone.
    root.submap("reset");
    root.open = false;
    root.sticky = false;
    root.leaving = false;
    root.busy = false;
  }

  onBusyChanged: {
    if (!busy && leaving)
      root.hide();
  }

  function submap(name) {
    HyprCompat.dispatch("submap " + name, "hl.dsp.submap('" + name + "')");
  }

  GlobalShortcut {
    appid: "quickshell"
    name: "soundDrops"
    description: "Sound drops: every app's volume (hold, or tap to keep them out)"
    onPressed: {
      root.pressedAt = Date.now();
      if (root.open) {
        root.pressedAt = 0;
        root.hide();
        return;
      }
      root.submap("sound");
      root.show(false);
    }
    onReleased: {
      root.submap("reset");
      if (!root.open)
        return;
      if (Date.now() - root.pressedAt < 280)
        root.sticky = true;
      else if (root.busy)
        root.leaving = true;
      else
        root.hide();
    }
  }

  // Never leave the shortcuts off, if the shell went down with the key held.
  Component.onCompleted: root.submap("reset")

  IpcHandler {
    target: "mixer"

    function toggle(): void {
      if (root.open)
        root.hide();
      else
        root.show(true);
    }
  }

  // ------------------------------------------------------------------ apps
  readonly property int most: 6
  // PipeWire only tells what a node is once it is tracked, so everything that
  // could be one is.
  readonly property var candidates: active && Pipewire.ready ? Array.from(Pipewire.nodes.values).filter(n => n.isStream) : []
  readonly property var streams: candidates.filter(n => n.properties["media.class"] === "Stream/Output/Audio")

  // One entry per app, however many sounds it plays: { key, name, nodes }.
  readonly property var apps: {
    const out = [];
    for (const n of streams.slice().sort((a, b) => a.id - b.id)) {
      const p = n.properties;
      const name = p["application.name"] || n.nickname || n.description || n.name || "Unknown";
      const key = p["application.process.binary"] || name;
      const known = out.find(a => a.key === key);
      if (known)
        known.nodes.push(n);
      else
        out.push({
          key: key,
          name: name,
          icon: p["application.icon-name"] ?? "",
          nodes: [n]
        });
    }
    return out.slice(0, root.most);
  }
  readonly property var keys: apps.map(a => a.key)

  PwObjectTracker {
    objects: root.candidates.concat(root.sinks)
  }

  function app(key) {
    return root.apps.find(a => a.key === key) ?? null;
  }

  function volume(key) {
    const a = root.app(key);
    return a && a.nodes[0].audio ? Math.min(1, a.nodes[0].audio.volume) : 0;
  }

  function muted(key) {
    const a = root.app(key);
    return a ? a.nodes.every(n => n.audio && n.audio.muted) : false;
  }

  // Followed at once here, and sent on a few times a second: each send is a
  // program started (see Volume.qml).
  property var unsent: ({})
  function setVolume(key, value) {
    const a = root.app(key);
    if (!a)
      return;
    for (const n of a.nodes) {
      if (n.audio)
        n.audio.volume = value;
    }
    root.unsent[key] = value;
    if (!sender.running)
      sender.start();
  }
  Timer {
    id: sender
    interval: 60
    onTriggered: {
      const todo = root.unsent;
      root.unsent = {};
      for (const key in todo) {
        for (const n of root.app(key)?.nodes ?? [])
          Volume.set(n, todo[key]);
      }
    }
  }

  function setMuted(key, on) {
    for (const n of root.app(key)?.nodes ?? [])
      Volume.setMuted(n, on);
  }

  // ---------------------------------------------------------- only this one
  // Kept in a file: the apps stay muted if the shell restarts meanwhile.
  readonly property alias solo: kept.solo
  // What going solo muted, and so what coming back unmutes: not an app you had
  // muted yourself.
  readonly property alias hushed: kept.hushed

  FileView {
    path: Quickshell.cachePath("solo.json")
    printErrors: false
    blockLoading: true
    onAdapterUpdated: writeAdapter()

    JsonAdapter {
      id: kept
      property string solo: ""
      property list<string> hushed: []
    }
  }

  function hearOnly(key) {
    root.hearAll();
    root.setMuted(key, false);
    const others = root.keys.filter(k => k !== key && !root.muted(k));
    others.forEach(k => root.setMuted(k, true));
    kept.hushed = others;
    kept.solo = key;
  }

  function hearAll() {
    root.hushed.forEach(k => root.setMuted(k, false));
    kept.hushed = [];
    kept.solo = "";
  }

  // The one you were listening to has gone: the others may speak again.
  Timer {
    id: soloGone
    interval: 2500
    running: root.solo !== "" && Pipewire.ready && !root.keys.includes(root.solo)
    onTriggered: {
      if (root.solo !== "" && !root.keys.includes(root.solo))
        root.hearAll();
    }
  }

  // --------------------------------------------------------------- loudness
  Instantiator {
    id: ears
    model: ScriptModel {
      values: root.open || root.watched ? root.streams : []
    }
    delegate: PwNodePeakMonitor {
      required property var modelData
      property real good: 0
      onPeakChanged: {
        if (peak >= 0 && peak <= 1.5)
          good = Math.min(1, peak);
      }
      node: modelData
      enabled: true
    }
  }

  // How loud each app is right now, 0..1, by key. Now and then the monitor hands
  // over a number that was never a sound (NaN, 1e37): the last good one stands.
  function levels() {
    const out = {};
    for (let i = 0; i < ears.count; i++) {
      const ear = ears.objectAt(i);
      if (!ear || !ear.modelData)
        continue;
      const a = root.apps.find(x => x.nodes.includes(ear.modelData));
      if (a)
        out[a.key] = Math.max(out[a.key] ?? 0, ear.good);
    }
    return out;
  }

  // ---------------------------------------------------------------- outputs
  readonly property var sinks: active && Pipewire.ready ? Array.from(Pipewire.nodes.values).filter(n => n.isSink && !n.isStream) : []
  // Names of the outputs something is plugged into, and the output each stream
  // plays on, by its number. From pactl, which knows both.
  property var plugged: []
  property var playsOn: ({})
  readonly property var outputs: sinks.filter(n => plugged.includes(n.name)).slice(0, 4).map(n => ({
        name: n.name,
        label: root.outputLabel(n),
        glyph: root.outputGlyph(n)
      }))

  function outputLabel(n) {
    return n.name.startsWith("bluez") ? n.description || n.nickname : n.nickname || n.description || n.name;
  }

  function outputGlyph(n) {
    const about = (n.name + " " + n.description + " " + n.nickname).toLowerCase();
    if (/head(phone|set)|ear|buds|bluez/.test(about))
      return Icons.forBluetoothDevice("headphones");
    if (/hdmi|displayport/.test(about))
      return Icons.tv;
    return Icons.volHigh;
  }

  // The output an app plays on when that isn't the usual one, else null.
  function elsewhere(key) {
    const n = root.app(key)?.nodes[0];
    const name = n ? root.playsOn[n.properties["object.serial"]] : undefined;
    if (!name || name === Pipewire.defaultAudioSink?.name)
      return null;
    return root.outputs.find(o => o.name === name) ?? null;
  }

  function send(key, output) {
    const moved = Object.assign({}, root.playsOn);
    for (const n of root.app(key)?.nodes ?? []) {
      const serial = n.properties["object.serial"];
      if (!serial)
        continue;
      moved[serial] = output.name;
      Quickshell.execDetached(["pactl", "move-sink-input", String(serial), output.name]);
    }
    root.playsOn = moved;
  }

  function lookUp() {
    looker.running = true;
  }

  Process {
    id: looker
    command: ["sh", "-c", "pactl -f json list sinks; echo; pactl -f json list sink-inputs"]
    stdout: StdioCollector {
      onStreamFinished: {
        const lines = text.split("\n").filter(l => l.startsWith("["));
        try {
          const sinks = JSON.parse(lines[0]);
          root.plugged = sinks.filter(s => s.ports.length === 0 || s.ports.some(p => p.availability !== "not available")).map(s => s.name);
          const on = {};
          for (const i of JSON.parse(lines[1]))
            on[i.index] = sinks.find(s => s.index === i.sink)?.name ?? "";
          root.playsOn = on;
        } catch (e) {
          root.plugged = [];
        }
      }
    }
  }
}
