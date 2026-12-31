// ToolActions.qml — the apps & tools launchers, without a look: the grid in
// ToolsPopup.qml and the Dynamic island's strip (ControlStrip.qml) both show
// `entries` and call `run`.
//
// The owner folds itself away on `dismiss` and opens a panel on `panelRequested`.
import QtQuick
import qs

Item {
  id: root

  visible: false

  signal dismiss
  signal panelRequested(string name)

  readonly property var entries: [
    {
      id: "ai",
      label: "AI",
      glyph: Icons.ai,
      lit: AiChat.open || AiAssistant.shown
    },
    {
      id: "dashboard",
      label: "Dashboard",
      glyph: Icons.dashboard,
      lit: Dashboard.open
    },
    {
      id: "tones",
      label: "Tones",
      glyph: Icons.sineWave,
      lit: Tones.active || Tones.timing
    },
    {
      id: "windows",
      label: "Windows",
      glyph: Icons.windows
    },
    {
      id: "screenshot",
      label: "Screenshot",
      glyph: Icons.crop
    },
    {
      id: "record",
      label: Recorder.recording ? "Stop" : "Record",
      glyph: Icons.record,
      lit: Recorder.recording
    },
    {
      id: "sounds",
      label: "Sounds",
      glyph: Sounds.enabled ? Icons.volHigh : Icons.volMute,
      lit: Sounds.enabled
    },
    {
      id: "clipboard",
      label: "Clipboard",
      glyph: Icons.clipboard
    },
    {
      id: "updates",
      label: "Updates",
      glyph: Icons.updates,
      lit: Updates.installing,
      badge: Updates.count
    },
    {
      id: "shortcuts",
      label: "Shortcuts",
      glyph: Icons.keyboard
    },
    {
      id: "drives",
      label: "Drives",
      glyph: Icons.usbDrive,
      hidden: !Drives.hasDrives
    }
  ].filter(e => !e.hidden)

  function run(id, button) {
    const right = button === Qt.RightButton;
    switch (id) {
    case "ai":
      // Left click is the web app, right click the native chat.
      root.dismiss();
      if (right) {
        Dashboard.close();
        AiChat.toggle();
      } else {
        AiChat.close();
        AiAssistant.toggle();
      }
      break;
    case "screenshot":
      // Right click takes the whole screen.
      root.dismiss();
      shotDelay.whole = right;
      shotDelay.restart();
      break;
    case "record":
      // Left click records the screen, right click picks a region.
      root.dismiss();
      recordDelay.region = right;
      recordDelay.restart();
      break;
    case "sounds":
      Sounds.toggle();
      break;
    case "updates":
      // Left click installs (progress shows in the island); right click opens
      // the list of what's pending.
      if (right) {
        root.panelRequested("updates");
      } else {
        root.dismiss();
        Updates.install();
      }
      break;
    default:
      root.panelRequested(id);
    }
  }

  Timer {
    id: recordDelay
    property bool region: false
    interval: 320
    onTriggered: Recorder.toggle(region)
  }

  // Let the card get out of the frame before the capture starts.
  Timer {
    id: shotDelay
    property bool whole: false
    interval: 320
    onTriggered: whole ? Screenshot.fullScreen() : Screenshot.region()
  }
}
