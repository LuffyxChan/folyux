#!/bin/bash
# Pictures for the README, with free classics and a comic drawn by comic.lua. pictures.sh APP_DIR NEW_OUT_DIR
A=$(realpath "$1"); mkdir "$2" || exit 1; O=$(realpath "$2"); H=$(cd "$(dirname "$0")" && pwd); D=$O/data
export SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=954 EMULATE_READER_H=1272
mkdir -p "$O/covers/comic" "$O/draw/patches" "$O/draw2/patches" "$D/patches"
cp "$H/covers.lua" "$O/draw/patches/2-covers.lua"; cp "$H/comic.lua" "$O/draw2/patches/2-comic.lua"; cp "$H/pictures.lua" "$D/patches/2-pictures.lua"
(cd "$A" && KO_HOME=$O/draw COVERS_LIST=$H/books.txt COVERS_OUT=$O/covers timeout 40 ./luajit reader.lua "$O/draw" >"$O/covers.log" 2>&1) &
(cd "$A" && KO_HOME=$O/draw2 COMIC_OUT=$O/covers/comic timeout 40 ./luajit reader.lua "$O/draw2" >"$O/comic.log" 2>&1) & wait
python3 "$H/make_library.py" "$D" "$O/covers"
printf 'return {\n["folyux"] = { ["goal"] = 4, ["daily_goal"] = 20 },\n}\n' >"$D/settings.reader.lua"
(cd "$A" && KO_HOME=$D PICTURES_OUT=$O COMIC=$O/covers/comic XDG_DOCUMENTS_DIR=$D/files timeout 75 ./luajit reader.lua "$D/files" >"$O/pictures.log" 2>&1)
[ -f "$O/finished" ] && echo "pictures in $O" || echo "did not finish"
grep -hE 'STEP|attempt to' "$O"/*.log | cut -c1-240 | head
