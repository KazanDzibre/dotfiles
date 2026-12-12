#!/usr/bin/env bash
# The fonts the shell's skins wear (quickshell/.config/quickshell/Skin.qml).
# Arch and Ubuntu.
#
#   bootstrap/install-skin-fonts.sh          install them
#   bootstrap/install-skin-fonts.sh check    report what's installed, change nothing
#
# Vector (the sci-fi skin): Chakra Petch for words, Share Tech Mono for numbers
# and code, Material Symbols Sharp for icons (same codepoints as the Rounded
# set in Icons.qml, square ends). Mist: Outfit for words. All from pinned commits, checked against
# their checksums, into ~/.local/share/fonts; no sudo. A skin whose fonts are
# missing still works, it just falls back to Inter. Safe to re-run.
set -uo pipefail

GF=4662aa00aa3cbe69de11428b65ead922c2ab9683          # google/fonts
MI=10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7          # google/material-design-icons
GFRAW=https://raw.githubusercontent.com/google/fonts/$GF/ofl
MIRAW=https://raw.githubusercontent.com/google/material-design-icons/$MI/variablefont

# file name | sha256 | url
FONTS=(
  "ChakraPetch-Regular.ttf|98fcd638baa5c81ff0316b7538ce330ee3b23b1302726de3526d5933a8ecf986|$GFRAW/chakrapetch/ChakraPetch-Regular.ttf"
  "ChakraPetch-Medium.ttf|d480f4f97405fac3600652e2e14fd0b14339031c0af4da11582994878f04d919|$GFRAW/chakrapetch/ChakraPetch-Medium.ttf"
  "ChakraPetch-SemiBold.ttf|45264de3204ddbd5fb3e14a2402acd5c630d16650ae5fc221d2c52da46a6734b|$GFRAW/chakrapetch/ChakraPetch-SemiBold.ttf"
  "ChakraPetch-Bold.ttf|65fbf76d95651697275e19db4d717c0e95a789ddd3476478b05292104db278a0|$GFRAW/chakrapetch/ChakraPetch-Bold.ttf"
  "ShareTechMono-Regular.ttf|9ceab1f87414829af259c0f537573ae03ef7dd3147c0b27a36a1a0beb6732677|$GFRAW/sharetechmono/ShareTechMono-Regular.ttf"
  "Outfit.ttf|fc7287273e66929776e2ba54f144fe699080bec29f61bf649d70d871468aeade|$GFRAW/outfit/Outfit%5Bwght%5D.ttf"
  "MaterialSymbolsSharp.ttf|1fd72f99ec1f44ec461c74f99341c1dcfa8c140d7087a2902e747d4ee01e379b|$MIRAW/MaterialSymbolsSharp%5BFILL,GRAD,opsz,wght%5D.ttf"
)
FAMILIES=("Chakra Petch" "Share Tech Mono" "Material Symbols Sharp" "Outfit")

dest=$HOME/.local/share/fonts/Skins

say() { printf '\033[1m%s\033[0m\n' "$*"; }
row() { printf '  %-8s %s\n' "$1" "$2"; }

check() {
  say "Skin fonts:"
  for family in "${FAMILIES[@]}"; do
    if fc-list "$family" family | tr , '\n' | grep -qx "$family"; then row ok "$family"
    else row missing "$family: bootstrap/install-skin-fonts.sh"; fi
  done
}

install_fonts() {
  local tmp entry name sum url changed=0
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' RETURN
  mkdir -p "$dest"
  for entry in "${FONTS[@]}"; do
    IFS='|' read -r name sum url <<<"$entry"
    if [[ -e $dest/$name ]] && echo "$sum  $dest/$name" | sha256sum -c --quiet - 2>/dev/null; then
      continue
    fi
    say "Downloading $name..."
    curl -fsSL -o "$tmp/$name" "$url" || { echo "Download failed: $url" >&2; return 1; }
    echo "$sum  $tmp/$name" | sha256sum -c --quiet - \
      || { echo "Checksum mismatch for $name, not installing." >&2; return 1; }
    mv -f "$tmp/$name" "$dest/$name"
    changed=1
  done
  if ((changed)); then fc-cache -f "$dest" >/dev/null
  else say "Skin fonts already installed."; fi
}

case ${1:-} in
  check) check ;;
  "")
    install_fonts || exit 1
    echo
    check
    echo
    echo "Restart Quickshell to pick them up: qs kill, then start quickshell again."
    ;;
  *) echo "usage: $0 [check]" >&2; exit 2 ;;
esac
