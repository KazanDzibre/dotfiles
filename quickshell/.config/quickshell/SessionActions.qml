pragma Singleton

// SessionActions.qml — what the control centers' session buttons do: the
// screensaver, lock, sleep, and the three that end your session, which have to be
// held for `holdMs` (`confirm`). ControlCenter.qml and ControlStrip.qml show them.

import Quickshell
import QtQuick

Singleton {
  id: root

  readonly property int holdMs: 700

  readonly property var actions: [
    {
      id: "screensaver",
      label: "Screensaver",
      glyph: Icons.screensaver,
      confirm: false
    },
    {
      id: "lock",
      label: "Lock",
      glyph: Icons.lock,
      confirm: false,
      cmd: ["sh", "-c", "if [ -x ~/.local/bin/lockscreen ]; then ~/.local/bin/lockscreen; else hyprlock; fi"]
    },
    {
      id: "suspend",
      label: "Sleep",
      glyph: Icons.sleep,
      confirm: false,
      cmd: ["systemctl", "suspend"]
    },
    {
      id: "logout",
      label: "Log out",
      glyph: Icons.logout,
      confirm: true,
      cmd: ["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()' >/dev/null 2>&1 || hyprctl dispatch exit"]
    },
    {
      id: "reboot",
      label: "Restart",
      glyph: Icons.restart,
      confirm: true,
      cmd: ["systemctl", "reboot"]
    },
    {
      id: "poweroff",
      label: "Shut down",
      glyph: Icons.power,
      confirm: true,
      cmd: ["systemctl", "poweroff"]
    }
  ]

  function run(action) {
    if (action.id === "screensaver")
      Screensaver.start();
    else if (action.confirm)
      Moments.runSession(action.label, action.cmd);
    else
      Quickshell.execDetached(action.cmd);
  }
}
