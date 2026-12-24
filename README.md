# dotfiles

Each top-level directory is a [GNU Stow](https://www.gnu.org/software/stow/)
package laid out relative to `$HOME`, so `hypr/.config/hypr/hyprland.conf` ends
up at `~/.config/hypr/hyprland.conf`.

## On a new machine

```sh
git clone <this repo> ~/Nuketown/dotfiles
cd ~/Nuketown/dotfiles
stow -t ~ hypr quickshell screensaver nvim zed wireplumber alacritty fontconfig mpv terminal
```

The island's Claude bubble needs hooks in `~/.claude/settings.json`, which is
outside this repo: run `bootstrap/install-claude-hooks.sh` once (safe to re-run;
`install.sh claude` does the same on Ubuntu). Open a new Claude Code session after.

mpv's player UI (uosc, with seek bar previews) is downloaded, not stored here:
run `bootstrap/install-mpv-ui.sh` once after stowing `mpv`.

The bar's icons are Material Symbols Rounded, also downloaded rather than stored
here: run `bootstrap/install-icon-font.sh` once, then restart Quickshell.

The bar has skins: the palette button at its right end opens a picker for Glass
(the original), Neon (cyberpunk), Mist (no pills or borders: the bar's text
sits on the wallpaper and panels are soft fog) and Cream (a cream line along the
top edge that the bar, the island and the panels grow out of; the rest of the
desktop stays as in Glass; solid or frosted, chosen in the picker), and remembers the choice
(`qs ipc call skin set neon` does the same from a shell). A fifth, Dynamic
island, has no bar at all: one pill, hanging from a line along the top edge as in
Cream, holds the workspaces, clock and status, opens up under the pointer (window
title, date, tray, skins), and grows to take in whatever is live. It is
black or cream, chosen in the picker. The rest of the
desktop follows it through `theme-sync skin`: the terminal (colours, font,
opacity), the starship prompt, the window borders and corners, btop, and
Zed (a generated "Neon" theme; the switch flips the `"dark"` line in
`zed/.config/zed/settings.json`, so that line shows as changed while Neon is
on).
Neon's and Mist's fonts are
downloaded too: run `bootstrap/install-skin-fonts.sh` once, then restart
Quickshell.

`UBUNTU.md` is the handover for the Claude agent on the Ubuntu laptop: what to
deploy there after a pull, and what to check.

Stow refuses to overwrite files that already exist. If a package reports a
conflict, move the existing file out of the way and run it again, or use
`stow --adopt` to pull the existing file into the repo (then check `git diff`,
because adopting replaces the repo's version with the one on disk).

`eww` and `reference` are old/archived and don't need stowing.

## Packages

| package       | what it is                                                          |
|---------------|---------------------------------------------------------------------|
| `hypr`        | Hyprland (Lua config), hyprlock, hypridle (screen off at 10 min idle), plus `.local/bin` helpers — `SUPER+W`/`SUPER+E` are the sway-style tabbed workspace, `SUPER+/` lists every bind |
| `quickshell`  | the bar                                                             |
| `screensaver` | fullscreen terminal screensaver, started from the bar's power menu  |
| `nvim`        | Neovim                                                              |
| `mpv`         | mpv: settings, keys and the uosc player UI's options (`bootstrap/install-mpv-ui.sh` installs uosc itself) |
| `terminal`    | terminal tools for fish on both laptops: zoxide, fzf, atuin, yazi, direnv, plus delta for git diffs. Run `atuin import fish` once to bring in your old history |
| `zed`         | Zed, with the Neovim keys; `Space H` opens its cheatsheet. Stow it before Zed's first launch, or `~/.config/zed` exists and conflicts |
| `rofi`, `wal`, `waypaper` | launcher, pywal templates, wallpaper picker             |

## Things stow can't install

```sh
sudo pacman -S hyprland hypridle hyprlock hyprpaper quickshell alacritty \
               stow udisks2 libnotify cmatrix asciiquarium jq
paru -S waypaper cbonsai pipes.sh unimatrix-git

# TerminalTextEffects for the screensaver, kept out of the system Python
python3 -m venv ~/.local/share/screensaver/venv
~/.local/share/screensaver/venv/bin/pip install terminaltexteffects
ln -s ~/.local/share/screensaver/venv/bin/tte ~/.local/bin/tte
```

Machine-specific bits to check in `hyprland.conf`: the `monitor=` line and the
`$HOME/Nuketown/rustystore/rustystore.sh` binding.
