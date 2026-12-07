#!/usr/bin/env bash
# Downloads the Arabic font of the app (Tajawal) into assets/fonts.
set -e
mkdir -p assets/fonts
for w in Regular Medium Bold ExtraBold; do
  [ -s "assets/fonts/Tajawal-$w.ttf" ] || curl -fsSL -o "assets/fonts/Tajawal-$w.ttf" "https://github.com/google/fonts/raw/main/ofl/tajawal/Tajawal-$w.ttf"
done
ls -la assets/fonts
