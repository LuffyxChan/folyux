#!/bin/bash
# Pictures for the README, with free classics and public-domain art, at the size of a 300 dpi reader. pictures.sh APP_DIR NEW_OUT_DIR
# DOWNLOADS: where the art is kept (art.txt), by default downloads/ of this project. The finished pictures are in NEW_OUT_DIR/framed.
A=$(realpath "$1"); mkdir "$2" || exit 1; O=$(realpath "$2"); H=$(cd "$(dirname "$0")" && pwd); D=$O/data
DOWNLOADS=$(realpath -m "${DOWNLOADS:-$H/../../downloads}"); python3 "$H/fetch_art.py" --downloads "$DOWNLOADS" || exit 1
export SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=1264 EMULATE_READER_H=1680 EMULATE_READER_DPI=300
export ART_LUA=$H/art.lua ART_DIR=$DOWNLOADS/art LIBRARY_NOW=$(date -d 'today 19:26' +%s) LIBRARY_HISTORY=1
mkdir -p "$O/covers/comic" "$O/raw" "$O/framed" "$O/draw/patches" "$O/draw2/patches" "$O/draw3/patches" "$D/patches"
cp "$H/art_covers.lua" "$O/draw/patches/2-covers.lua"; cp "$H/comic.lua" "$O/draw2/patches/2-comic.lua"; cp "$H/pictures.lua" "$D/patches/2-pictures.lua"; cp "$H/frame.lua" "$O/draw3/patches/2-frame.lua"
(cd "$A" && KO_HOME=$O/draw COVERS_LIST=$H/books.txt COVERS_OUT=$O/covers timeout 300 ./luajit reader.lua "$O/draw" >"$O/covers.log" 2>&1) &
(cd "$A" && KO_HOME=$O/draw2 COMIC_OUT=$O/covers/comic timeout 300 ./luajit reader.lua "$O/draw2" >"$O/comic.log" 2>&1) & wait
python3 "$H/make_library.py" "$D" "$O/covers"
printf 'return {\n["folyux"] = { ["goal"] = 4, ["daily_goal"] = 20 },\n}\n' >"$D/settings.reader.lua"
(cd "$A" && KO_HOME=$D PICTURES_OUT=$O/raw COMIC=$O/covers/comic XDG_DOCUMENTS_DIR=$D/files timeout 360 ./luajit reader.lua "$D/files" >"$O/pictures.log" 2>&1)
(cd "$A" && KO_HOME=$O/draw3 RAW=$O/raw FRAMED=$O/framed timeout 300 ./luajit reader.lua "$O/draw3" >"$O/frame.log" 2>&1)
[ -f "$O/raw/finished" ] && echo "pictures in $O/framed" || echo "did not finish"
grep -hE 'STEP|attempt to' "$O"/*.log | cut -c1-240 | head
