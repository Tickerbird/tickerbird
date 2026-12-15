#!/bin/zsh
# Erzeugt Resources/AppIcon.icns aus Resources/icon.swift (nur nach Änderung am Icon nötig)
set -e
cd "$(dirname "$0")"
T=$(mktemp -d); swift icon.swift $T/1024.png
mkdir $T/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s $T/1024.png --out $T/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) $T/1024.png --out $T/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $T/AppIcon.iconset -o AppIcon.icns
rm -rf $T; echo "Resources/AppIcon.icns erstellt"
