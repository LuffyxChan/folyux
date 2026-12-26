#!/bin/bash
# Compares the shared screens of builds. look.sh NEW_OUT_DIR ROUNDS NAME=APP_DIR NAME=APP_DIR ...
mkdir "$1" || exit 1; O=$(realpath "$1"); R=$2; shift 2; H=$(cd "$(dirname "$0")" && pwd)
export SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=1272 EMULATE_READER_H=1696
for r in $(seq "$R"); do
    for b in "$@"; do
        D=$O/${b%%=*}-$r; mkdir -p "$D/patches" "$D/files"; cp "$H/look.lua" "$D/patches/2-look.lua"
        (cd "${b#*=}" && KO_HOME=$D LOOK_OUT=$D/out timeout 70 ./luajit reader.lua "$D/files" >"$D/log" 2>&1; sed "s/^/${b%%=*} /" "$D/out" >"$D/named") &
    done; wait
done
cat "$O"/*/named >"$O/results"; python3 "$H/compare.py" "$O/results"; grep -h -A4 'attempt to' "$O"/*/log | head
