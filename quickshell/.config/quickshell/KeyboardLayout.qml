// KeyboardLayout.qml — which keyboard layout is on, and switching it.
//
// The layouts are whatever Hyprland's input:kb_layout / kb_variant list, read
// off the main keyboard; with only one there's nothing to show, and the island
// hides its chip. Hyprland says when the layout changes (`activelayout`),
// whether from Mod+Space, the island's chip or anything else.
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

Singleton {
  id: root

  // [{ layout, variant, code, name }], in Hyprland's order.
  property var layouts: []
  property int index: 0
  readonly property bool many: layouts.length > 1
  readonly property var current: layouts[index] ?? ({
      code: "",
      name: ""
    })

  // Short and long names. Serbian Cyrillic is written in Cyrillic, so the
  // chip itself tells the two Serbian layouts apart at a glance.
  function describe(layout, variant) {
    if (layout === "us")
      return {
        code: "EN",
        name: "English"
      };
    if (layout === "rs")
      return variant === "latin" ? {
        code: "SR",
        name: "Srpski · latinica"
      } : {
        code: "СР",
        name: "Српски · ћирилица"
      };
    return {
      code: layout.toUpperCase().slice(0, 3),
      name: layout + (variant ? " (" + variant + ")" : "")
    };
  }

  function next() {
    root.switchTo("next");
  }

  function switchTo(which) {
    switcher.command = ["hyprctl", "switchxkblayout", "all", String(which)];
    switcher.running = true;
  }

  function refresh() {
    reader.running = true;
  }

  Process {
    id: switcher
  }

  Process {
    id: reader
    command: ["hyprctl", "devices", "-j"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        let main = null;
        try {
          const kbs = JSON.parse(text).keyboards ?? [];
          main = kbs.find(k => k.main) ?? kbs[0] ?? null;
        } catch (e) {
          return;
        }
        if (!main)
          return;
        const names = String(main.layout ?? "").split(",");
        const variants = String(main.variant ?? "").split(",");
        root.layouts = names.map((l, i) => Object.assign({
            layout: l.trim(),
            variant: (variants[i] ?? "").trim()
          }, root.describe(l.trim(), (variants[i] ?? "").trim())));
        root.index = Math.max(0, Math.min(root.layouts.length - 1, main.active_layout_index ?? 0));
      }
    }
  }

  Connections {
    target: Hyprland

    function onRawEvent(event) {
      if (event.name === "activelayout" || event.name === "configreloaded")
        root.refresh();
    }
  }
}
