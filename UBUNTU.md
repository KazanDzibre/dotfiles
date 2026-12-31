# For the Claude agent on the Ubuntu laptop

The repo is shared by two laptops. The newest work (the **Mist** skin and the
skin picker) was written on the Arch one and has **not been run on Ubuntu**.
Your job: get it deployed and working here, without breaking Arch.

| | Arch laptop | This one (Ubuntu) |
|---|---|---|
| Hyprland | 0.57, `hyprland.lua` | 0.53, `hyprland.conf` |
| Terminal | Alacritty | Ptyxis / GNOME Terminal |

These are what the Arch side believes; check the versions before relying on them.

## What changed

- `53a8c79` Mist: no pills, panels of soft fog, smoked-glass island, Outfit font.
- `f351024` The palette button opens a skin picker (`SkinPicker.qml`); Mist has
  a faint patch of mist behind the bar's two ends (`BarMist.qml`).
- `0ac638a` Zed's dark theme line is back to Gruvbox Dark Hard.

## Steps

1. **Look before pulling.** `git status`; if there are local changes, show the
   user and ask; don't stash or discard them. The `"dark"` line in
   `zed/.config/zed/settings.json` is the exception: the skin switch flips it.
   Then `git pull --ff-only`.

2. **Check Qt is 6.9 or newer, before restarting anything:**
   `grep -rl RectangularShadow /usr/lib/*/qt6/qml/QtQuick/Effects/`
   (adjust the path if Quickshell uses its own Qt). The fog uses
   `RectangularShadow`, new in 6.9. If it is missing, `FogSurface.qml` and
   `BarMist.qml` won't load, and that can take **the whole shell** down in every
   skin, not just Mist. Then write a fallback first, e.g. a `MultiEffect`-blurred
   rectangle with the same look (Qt 6.5+), and tell the user. It must still work
   on Arch.

3. **Check the links.** Everything should already be stowed, and new files
   appear by themselves where the folder is linked. Confirm with
   `readlink -f ~/.config/quickshell/shell.qml ~/.local/bin/theme-sync ~/.config/hypr/hyprland.conf`:
   each should land in this repo. If not, ask the user. Any `stow` needs `-t ~`.

4. **Fonts:** `bootstrap/install-skin-fonts.sh` (no sudo; adds Outfit).
   `bootstrap/install-skin-fonts.sh check` should say `ok` for all four.

5. **Restart Quickshell** so it sees the font; a running shell draws it hairline
   thin or falls back to Inter. Tell the user first, as the bar disappears for a
   second: `qs kill; sleep 1; hyprctl dispatch exec quickshell`

6. **Apply it:** `hyprctl reload`, then `hyprctl configerrors` (should be empty),
   then `qs ipc call skin set mist`. That runs `theme-sync skin`; check the end
   of `~/.cache/wal/theme-sync.log`, then `hyprctl configerrors` again.

## What to verify

Take screenshots with `grim` and look at them. Put back the skin, wallpaper and
workspace the user had.

- `qs log` has no new errors. A `propertyCache` warning about
  `ClippingRectangle` is normal.
- The palette button (or `qs ipc call panel open skins`) opens the picker, and
  all three skins apply from it.
- Mist's control center (`qs ipc call panel open center`) is a list with
  switches, its fog fades out with **no visible edge**, and it fits the screen.
- The bar's text is readable on a pale wallpaper.
- Glass and Neon look as they did before.

Most likely to need work here:

- **The layer rules in `hyprland.conf`.** `$fogAlpha` and `$islandBlur` get
  defaults just above the `source` of `~/.cache/wal/hypr-skin*.conf`, and Mist's
  generated file overrides them (0.885 and true). This is untested on 0.53. A
  hard rectangle in the fog means the override isn't reaching the rules.
  `fog_alpha` in `theme-sync` must stay just under the alpha of `Theme.fog` in
  `Theme.qml` (0.9): change them together.
- **Panel height.** The layout was made for a 1280x800 logical screen.
- **The terminal.** Mist asks for JetBrainsMono Nerd Font Mono at 74% opacity.

Not yet looked at on either laptop: Mist's notifications, AI panel and
workspace previews. Worth a check.

## Rules

- Commit fixes on `main` with a clear message. **The user pushes**, not you.
- Shared files (`quickshell/`, `wal/`) must keep working on Arch. Don't edit
  `hyprland.lua`; it can't be tested here. If it needs the same fix, say so.
- Never print or commit API keys or secrets, including `~/.config/hypr/secrets*.conf`.
- Never start `hyprlock` to test it: it locks the user out.
- Stop only processes you started, by exact PID, never with a `pkill` pattern.
  The Quickshell restart above is the exception.
- Don't use `sed -i` on, or delete, live config files: it can replace a link or
  trigger a half-written reload.
- For a new look, show a mockup and wait for a clear "build it". Fixes to what
  exists don't need that.

When done, tell the user what works, what you changed and what you couldn't
check. Update this file if something in it turned out wrong.

## Dropping files on the island

Dragging a file onto the island brings out drops (Shelf, Phone, Shrink, JPG or
GIF, Zip, Trash): `FileActions.qml`, `widgets/DropActions.qml` and
`scripts/file_action.py`. The script needs `ffmpeg`/`ffprobe` and ImageMagick
(`magick`, or the older `convert`). Check they are there; ask before installing.
On Ubuntu all are installed, and the script's shrink, jpg, gif and zip work
(run by hand on test files; trash not tried, it would use the real trash).

## Sound drops

Mod+A (hold, or tap): every app making sound as a drop of the island
(`Mixer.qml`, `widgets/SoundDrops.qml`). `hyprland.conf` has the key and the
`sound` submap it needs. On Ubuntu the config has no errors and `pactl` is
there. Don't test the key with `hyprctl dispatch global quickshell:soundDrops`:
it presses without letting go, which leaves Hyprland in the `sound` submap with
the Mod shortcuts off until the drops close (Mixer.hide resets it) or
`hyprctl dispatch submap reset`. A new QML file needs a touch of an existing one
before Quickshell sees it.
Moving an app to another output needs `pactl` (pulseaudio-utils).

## System drawer

Push the pointer into the top right corner: CPU, RAM, TEMP, FAN, DISK and NET as
dials (`widgets/SystemDrawer.qml`, placed in `Bar.qml`), in every skin. It took the
place of the System button in Apps & tools. Fan speeds come from
`scripts/temps.py`; with no fan sensor that dial is left out. Not tried on Ubuntu:
run `python3 scripts/temps.py` and look for `fans`.
