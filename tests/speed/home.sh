#!/bin/bash
# Compares Home and the statistics page of builds, with three years of reading. home.sh NEW_OUT_DIR ROUNDS NAME=APP_DIR ...
mkdir "$1" || exit 1; O=$(realpath "$1"); R=$2; shift 2; H=$(cd "$(dirname "$0")" && pwd)
export SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=1272 EMULATE_READER_H=1696
for r in $(seq "$R"); do for b in "$@"; do # one after the other, so that they do not slow each other down
    D=$O/${b%%=*}-$r; mkdir -p "$D/patches" "$D/files"; cp "$H/home.lua" "$D/patches/2-home.lua"
    python3 "$H/../library/make_library.py" "$D" /none 100
    python3 - "$D/settings/statistics.sqlite3" <<'P'
import sqlite3, sys, time
db, now = sqlite3.connect(sys.argv[1]), int(time.time())
midnight = int(time.mktime(time.localtime(now)[:3] + (0, 0, 0, 0, 0, -1)))
db.executemany("INSERT INTO page_stat_data VALUES (?, ?, ?, 60, 320)",
    [(ago // 9 % 12 + 1, (ago * 40 + p) % 320 + 1, midnight - ago * 86400 + 43200 + p * 60) for ago in range(6, 1095) for p in range(40)])
db.commit()
P
    (cd "${b#*=}" && KO_HOME=$D XDG_DOCUMENTS_DIR=$D/files LOOK_OUT=$D/out timeout 60 ./luajit reader.lua "$D/files" >"$D/log" 2>&1); sed "s/^/${b%%=*} /" "$D/out" >"$D/named"
done; done
cat "$O"/*/named >"$O/results"; python3 "$H/compare.py" "$O/results"; grep -h -A4 'attempt to' "$O"/*/log | head
