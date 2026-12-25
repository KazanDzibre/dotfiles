#!/bin/sh
# Rebuilds the compiled shaders (.qsb) after editing a .frag file here. The
# compiled files are committed, so only whoever edits a shader needs qsb
# (Arch: qt6-shadertools; Ubuntu: qt6-shader-baker).
# --qsbversion 64 keeps them readable by any Qt from 6.4 on.
cd "$(dirname "$0")" || exit 1
QSB=$(command -v qsb || command -v qsb6 || echo /usr/lib/qt6/bin/qsb)
for f in *.frag; do
  "$QSB" --glsl "300 es,330" --qsbversion 64 -o "$f.qsb" "$f" || exit 1
done
