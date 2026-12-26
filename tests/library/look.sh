#!/bin/bash
# Pictures of the main screens with a made-up library. look.sh APP_DIR NEW_OUT_DIR [EXTRA_BOOKS]
A=$(realpath "$1"); mkdir "$2" || exit 1; O=$(realpath "$2"); H=$(cd "$(dirname "$0")" && pwd); D=$O/data
export SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=954 EMULATE_READER_H=1272
mkdir -p "$O/covers" "$O/draw/patches" "$D/patches"; cp "$H/covers.lua" "$O/draw/patches/2-covers.lua"
(cd "$A" && KO_HOME=$O/draw COVERS_LIST=$H/books.txt COVERS_OUT=$O/covers timeout 40 ./luajit reader.lua "$O/draw" >"$O/covers.log" 2>&1)
python3 "$H/make_library.py" "$D" "$O/covers" "${3:-0}"; cp "$H/look.lua" "$D/patches/2-look.lua"
[ -n "$GOAL" ] && printf 'return {\n["folyux"] = { ["goal"] = %s },\n}\n' "$GOAL" >"$D/settings.reader.lua"
(cd "$A" && KO_HOME=$D LOOK_OUT=$O XDG_DOCUMENTS_DIR=$D/files timeout 60 ./luajit reader.lua "$D/files" >"$O/look.log" 2>&1)
[ -f "$O/finished" ] && echo "pictures in $O" || echo "did not finish"
grep -iE 'error|attempt|traceback|job failed|\.lua:[0-9]+:' "$O"/*.log | cut -c1-260 | head -20
