#!/bin/bash
# Times the pages of the main window. pages.sh APP_DIR NEW_OUT_DIR [EXTRA_BOOKS]
A=$(realpath "$1"); mkdir "$2" || exit 1; O=$(realpath "$2"); H=$(cd "$(dirname "$0")" && pwd); D=$O/data
export SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=1272 EMULATE_READER_H=1696
mkdir -p "$O/covers" "$O/draw/patches" "$D/patches"; cp "$H/../library/covers.lua" "$O/draw/patches/2-covers.lua"
(cd "$A" && KO_HOME=$O/draw COVERS_LIST=$H/../library/books.txt COVERS_OUT=$O/covers timeout 40 ./luajit reader.lua "$O/draw" >"$O/covers.log" 2>&1)
python3 "$H/../library/make_library.py" "$D" "$O/covers" "${3:-0}"; cp "$H/pages.lua" "$D/patches/2-pages.lua"
(cd "$A" && KO_HOME=$D PAGES_OUT=$O/times XDG_DOCUMENTS_DIR=$D/files timeout 60 ./luajit reader.lua "$D/files" >"$O/pages.log" 2>&1)
awk '$1 != "problem" { n[$1]++; s[$1] += $2; if (!($1 in o)) { o[$1] = ++c; k[c] = $1 } } $1 == "problem" { print } END { for (i = 1; i <= c; i++) printf "%-28s %6.1f ms\n", k[i], s[k[i]] / n[k[i]] }' "$O/times"
grep -iE 'attempt to|\.lua:[0-9]+:' "$O"/*.log | cut -c1-240 | head
