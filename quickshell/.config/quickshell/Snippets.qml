pragma Singleton

// Snippets.qml — commands and bits of text worth keeping, a key away.
//
// SUPER+C opens them in the island (the "snippets" layer in DynamicIsland.qml):
// type to filter, arrows to move, Enter to copy. Unlike the clipboard history
// (Clipboard.qml) these are saved, and only ever what you put here yourself.
//
// They live outside the dotfiles as a JSON list of strings, so they can also be
// edited by hand; changes made there show up here straight away.

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

Singleton {
  id: root

  readonly property string path: Quickshell.env("HOME") + "/.local/share/quickshell/snippets.json"

  property var items: []
  // False while the file can't be read as a list (a typo made by hand, say):
  // nothing is written then, so what is in it is never lost.
  property bool usable: false

  // Each screen's island opens its own; this names the focused one.
  signal toggleRequested(string screenName)

  function toggle() {
    root.toggleRequested(Hyprland.focusedMonitor?.name ?? "");
  }

  GlobalShortcut {
    appid: "quickshell"
    name: "snippets"
    description: "Saved commands in the island, Enter copies one"
    onPressed: root.toggle()
  }

  IpcHandler {
    target: "snippets"

    function toggle(): void {
      root.toggle();
    }
    function add(text: string): void {
      root.add(text);
    }
    function list(): string {
      return JSON.stringify(root.items);
    }
  }

  // The folder may not exist yet on a fresh machine, and a file in a missing
  // folder can't be watched: the file is only opened once this is done.
  property bool folderReady: false
  Process {
    running: true
    onExited: root.folderReady = true
    command: ["mkdir", "-p", Quickshell.env("HOME") + "/.local/share/quickshell"]
  }

  FileView {
    id: file
    path: root.folderReady ? root.path : ""
    watchChanges: true

    onLoaded: {
      try {
        const list = JSON.parse(text());
        if (!Array.isArray(list))
          throw new Error("not a list");
        root.items = list.filter(s => typeof s === "string" && s.trim().length > 0);
        root.usable = true;
      } catch (e) {
        root.usable = false;
        console.warn("snippets.json:", e.message);
      }
    }
    onFileChanged: reload()
    // First run: create it. Deferred, as in Notes.qml: a write from inside the
    // failed read gets dropped. Only when it is missing, never when it merely
    // could not be read.
    onLoadFailed: error => {
      root.usable = false;
      if (error === FileViewError.FileNotFound)
        Qt.callLater(() => root.write([]));
    }
  }

  function write(list) {
    root.items = list;
    root.usable = true;
    file.setText(JSON.stringify(list, null, 2) + "\n");
  }

  // Trimmed: a trailing newline would run the command the moment it is pasted
  // into a terminal. Returns whether it was saved.
  function add(raw) {
    const text = raw.trim();
    if (!root.usable || text.length === 0)
      return false;
    root.write([text].concat(root.items.filter(s => s !== text)));
    return true;
  }

  function remove(text) {
    if (root.usable)
      root.write(root.items.filter(s => s !== text));
  }

  // The rows to show for what is typed: every snippet containing all its words,
  // then a row that saves the text itself, unless it is already there.
  function search(query) {
    const q = query.trim();
    const words = q.toLowerCase().split(/\s+/);
    const rows = root.items.filter(s => {
      const t = s.toLowerCase();
      return words.every(w => t.includes(w));
    }).map(s => ({
          text: s,
          add: false
        }));
    if (root.usable && q.length > 0 && !root.items.includes(q))
      rows.push({
        text: q,
        add: true
      });
    return rows;
  }
}
