#!/bin/bash
# Runs the add-on in untouched KOReader without a window. Usage: test_addon.sh APP_DIR NEW_OUT_DIR [MANGA_APP_DIR]
# APP_DIR comes from "build.py plain", MANGA_APP_DIR from "build.py plain --with-manga".
# Everything it writes goes into NEW_OUT_DIR, which must not exist yet.
A=$(realpath "$1"); mkdir "$2" || exit 1; O=$(realpath "$2"); H=$(cd "$(dirname "$0")" && pwd)
M=; [ -n "$3" ] && M=$(realpath "$3")
box=()  # what KOReader is started in
# The plugin folder as it is on GitHub, without the file that the package adds.
G="$O/app-github"; cp -al "$A" "$G" 2>/dev/null || { rm -rf "$G"; cp -a "$A" "$G"; }  # links only work on one drive
rm -rf "$G/plugins/folyux.koplugin"; cp -r "$H/../plugins/folyux.koplugin" "$G/plugins/"
own=plugins/folyux.koplugin
version() { sed -n 's/.*version = "\(.*\)",/\1/p' "$1/folyux_info.lua" 2>/dev/null; }
V=$(version "$A/$own")
new_home() {
  mkdir -p "$1/patches" "$1/files/Manga"; python3 "$H/make_samples.py" "$1/files"; cp "$1/files/sample.cbz" "$1/files/Manga/"  # a comic of the owner's
  cp "$H/addon_driver.lua" "$1/patches/2-driver.lua"
}
# Starts KOReader once: go SCENARIO HOME APP_DIR BOOK EXIT_CODE [NAME=VALUE for the driver ...]
go() {
  local s=$1 h=$2 app=$3 book=$4 code=$5; shift 5
  # A Kobo Aura SE's screen.
  (cd "$app" && env KO_HOME="$h" XDG_DOCUMENTS_DIR="$h/files" SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=758 EMULATE_READER_H=1024 EMULATE_READER_DPI=212 FOLYUX_TESTS="$H" FOLYUX_SCENARIO="$s" FOLYUX_OUT="$O" \
    FOLYUX_VERSION="$V" FOLYUX_PLUGIN=$own "$@" timeout 120 "${box[@]}" ./luajit reader.lua "$h/files${book:+/$book}" >"$O/$s.log" 2>&1; echo "exit $?" >>"$O/$s.log") 2>/dev/null
  [ "$code" = 137 ] || [ "$code" = 1 ] || grep -q "^DONE" "$O/$s.txt" 2>/dev/null || echo "FAIL $s: did not finish" >>"$O/$s.txt"
  tail -1 "$O/$s.log" | grep -qx "exit $code" && echo "PASS $s: closes cleanly" >>"$O/$s.txt" || echo "FAIL $s: $(tail -1 "$O/$s.log"), not $code" >>"$O/$s.txt"
  # Nothing may keep running after the app has ended. When it was killed or crashed, a scan of the books may still finish.
  if [ "$code" = 1 ] || [ "$code" = 137 ]; then for _ in 1 2 3 4 5; do grep -lzqx "KO_HOME=$h" /proc/[0-9]*/environ 2>/dev/null || break; sleep 1; done; fi
  if grep -lzqx "KO_HOME=$h" /proc/[0-9]*/environ 2>/dev/null; then echo "FAIL $s: something is still running"; else echo "PASS $s: nothing left running"; fi >>"$O/$s.txt"
}
one() {
  local s=$1 h="$O/home-$1" app=$A github=
  [[ "$s" = github* ]] && app=$G github=1
  [ "$s" = stats ] && python3 "$H/library/make_library.py" "$h" /none  # first, as it makes its folders itself
  new_home "$h"
  go "$s" "$h" "$app" "$2" 0 FOLYUX_GITHUB=$github
  if [ -n "$2" ]; then
    if find "$h/files" -name 'metadata.*.lua' | grep -q .; then echo "PASS $s: position saved beside the book"; else echo "FAIL $s: nothing saved beside the book"; fi >>"$O/$s.txt"
  fi
}
# Beside the original plugins. Rakuyomi's engine listens at one fixed place in /tmp, so each run has a /tmp of its
# own. It has no network either: nothing can be fetched from a manga source.
beside() {
  local s=$1 h="$O/home-$1" app=$M
  [[ "$s" = alone_* ]] && app="$O/app-alone"
  new_home "$h"
  box=(bwrap --dev-bind / / --unshare-net --tmpfs /tmp --bind "$O" "$O" --bind "$app" "$app" --ro-bind "$H/.." "$H/..")
  go "$s" "$h" "$app" "" 0
}
# What is in a folder, with dates and contents.
contents() { (cd "$1" && find . -printf '%p %y %m %T@\n' | sort; find . -type f -exec sha256sum {} + | sort); }
# An update changes KOReader's folder, so each of these has a copy of its own, and is started more than once.
update() {
  local s=$1 h="$O/home-$1" app="$O/app-$1" next=9.10.0 kind=good waits=() shm is theirs
  # Which version is there, and what lies beside it.
  state() {
    case $(version "$app/$own") in "$V") echo -n old;; "$next") echo -n new;; *) echo -n none;; esac
    [ -d "$app/$own.before-update" ] && echo -n " +before"; [ -e "$app/$own.before-update/folyux_trial" ] && echo -n " +trial"
    [ -d "$h/cache/folyux-update/folyux.koplugin" ] && echo -n " +unpacked"; [ -e "$h/cache/folyux-update/ready" ] && echo -n " +ready"
  }
  new_home "$h"; cp -al "$A" "$app" 2>/dev/null || { rm -rf "$app"; cp -a "$A" "$app"; }
  case $s in *fails*) kind=zipfails;; *nothing) kind=zipnothing;; *crash*|update_init|update_soon|update_opens) kind=zip${s#*_}; kind=${kind%_*};; update_paint|update_pin) kind=zippaint;; *older) next=$V;; esac
  if [[ "$s" != update && "$s" != update_kindle ]]; then  # those two download it with the button
    python3 "$H/fake_github.py" zip $kind "$next" "$A/$own" "$h/next.zip"; waits=(FOLYUX_ZIP="$h/next.zip" FOLYUX_ZIP_VERSION="$next")
  fi
  # A folder that the owner made. Nothing may ever happen to it.
  theirs="$app/$own.old"; [ "$s" = update_extra ] && theirs="$h/$own.old"
  mkdir -p "$theirs/more"; cp "$A/$own/main.lua" "$theirs/"; echo mine >"$theirs/more/mine.txt"; touch -d '2024-02-03 04:05' "$theirs/more/mine.txt" "$theirs/more" "$theirs"; contents "$theirs" >"$h/theirs"
  case $s in
  update) go $s "$h" "$app" "" 85; go update_after "$h" "$app" "" 0;;  # 85 asks for a restart
  update_kindle) go $s "$h" "$app" "" 0; go update_kindle_after "$h" "$app" "" 0;;
  update_book) go $s "$h" "$app" sample.epub 0 "${waits[@]}";;
  update_fails) go $s "$h" "$app" "" 0 "${waits[@]}"; go update_fails_after "$h" "$app" "" 0;;
  update_crash|update_init|update_paint|update_soon|update_pin|update_opens)  # it loads, and fails later
    go $s "$h" "$app" "$3" "$2" "${waits[@]}"; go ${s}_after "$h" "$app" "" 0;;
  update_quick*)  # KOReader is left the normal way, right after the first screen was drawn
    go $s "$h" "$app" "$3" "$2" "${waits[@]}"
    is=$(state); [ "$is" = "new +before" ] && echo "PASS $s: no longer on trial" >>"$O/$s.txt" || echo "FAIL $s: leaves behind: $is" >>"$O/$s.txt"
    go ${s}_after "$h" "$app" "" 0;;
  update_nothing|update_older) go $s "$h" "$app" "" 0 "${waits[@]}";;
  update_drives)  # KOReader's cache is on another drive than its plugins
    shm=$(mktemp -d /dev/shm/folyux-XXXXXX); ln -s "$shm" "$h/cache"
    if [ "$(stat -c %d "$shm")" = "$(stat -c %d "$app")" ]; then echo "INFO $s: not tested, there is only one drive" >"$O/$s.txt"; else go $s "$h" "$app" "" 0 "${waits[@]}"; fi
    rm -rf "$shm";;
  update_extra)  # the folder is in one of the extra_plugin_paths, and one from an earlier change was left beside it
    mkdir -p "$h/$own.before-update/more"; echo x >"$h/$own.before-update/more/x"; mv "$app/$own" "$h/plugins/"
    go $s "$h" "$app" "" 0 "${waits[@]}" FOLYUX_PLUGIN="$h/$own";;
  update_github)  # the folder as it is on GitHub, and one of the owner's beside it
    rm -rf "${app:?}/$own"; cp -r "$H/../$own" "$app/plugins/"; mkdir "$app/$own.before-update"; echo x >"$app/$own.before-update/mine.txt"
    go $s "$h" "$app" "" 0 "${waits[@]}" FOLYUX_GITHUB=1;;
  stop_*)  # stop_[fails_|crash_]STEP: killed right after that step, then started again. crash: while the old one is put back at the second start
    if [[ "$s" = stop_crash_* ]]; then mkdir "$O/$s-1"; (O="$O/$s-1"; go update_crash "$h" "$app" "" 1 "${waits[@]}"); waits=(); fi
    go $s "$h" "$app" "" 137 "${waits[@]}" FOLYUX_STOP="${s##*_}"
    is=$(state)
    [ "$is" = "$2" ] && echo "PASS $s: leaves behind: $is" >>"$O/$s.txt" || echo "FAIL $s: leaves behind: $is, not: $2" >>"$O/$s.txt"
    again() { mkdir "$O/$s-$1"; (O="$O/$s-$1"; go "$1" "$h" "$app" "" 0); mv "$O/$s-$1/$1.log" "$O/$s-$1.log"; sed "s/ $1:/ $s, $2:/" "$O/$s-$1/$1.txt" >>"$O/$s.txt"; }
    again "stop_${3:-${is%% *}}" "started again"  # what runs then, when it is not what is there
    if [ "${is%% *}" = none ]; then cp -r "$A/$own" "$app/plugins/"; again stop_old "with the folder copied again"; fi;;
  esac
  contents "$theirs" | cmp -s - "$h/theirs" && echo "PASS $s: the owner's own .old folder is as it was" >>"$O/$s.txt" || echo "FAIL $s: the owner's own .old folder was changed" >>"$O/$s.txt"
  rm -rf "$app"
}
start() { [ -z "$ONLY" ] || [[ " $ONLY " == *" $1 "* ]] || return
  while [ "$(jobs -rp | wc -l)" -ge "${FOLYUX_JOBS:-6}" ]; do wait -n; done  # more at once would slow each other down
  case $1 in update*|stop_*) update "$@";; beside_*|alone_*) beside "$@";; *) one "$@";; esac & }  # ONLY="home pdf" runs just those
for s in home settings more search about lock stats phone leftover; do start $s ""; done
start epub sample.epub; start pdf sample.pdf; start cbz sample.cbz; start search_book sample.epub
start github ""; start github_about ""; start github_settings ""; start github_book sample.pdf
for s in home settings more book; do start exit_$s ""; done
for s in update update_kindle update_book update_fails update_nothing "update_crash 1" "update_init 0" "update_paint 1" "update_soon 1" "update_pin 1" "update_opens 1 sample.epub" "update_quick 0" "update_quick_book 85 sample.epub" "update_quick_pin 0" update_older update_drives update_extra update_github; do start $s; done
# KOReader is killed after each step of the change. The steps: the marker goes, this version is moved aside, the new one comes in its place and
# is loaded, its folder in the cache goes, then the version from before, file by file. Or the new one does not load, is moved out, and the other one back.
start stop_remove1 "old +unpacked"; start stop_rename1 "none +before +unpacked"; start stop_rename2 "new +before"; start stop_remove2 "new +before +trial" back; start stop_remove20 "new +before"
start stop_crash_rename1 "none +before +trial +unpacked"; start stop_crash_rename2 "old +unpacked"
start stop_fails_rename3 "none +before +trial +unpacked"; start stop_fails_rename4 "old +unpacked"; start stop_fails_remove20 "old +unpacked"
if [ -z "$M" ]; then echo "INFO manga: not tested beside the original plugins, no app with them was given (build.py plain --with-manga)" >"$O/manga.txt"
elif ! bwrap --dev-bind / / --unshare-net --tmpfs /tmp true 2>/dev/null; then echo "INFO manga: not tested beside the original plugins, bwrap can't shut off the network here" >"$O/manga.txt"
else
  cp -a "$M" "$O/app-alone"; rm -rf "$O/app-alone/plugins/comicreader.koplugin" "$O/app-alone/plugins/leadingmangazoom.koplugin"
  for s in home library menus cbz rotate series continue; do start beside_$s; done
  start alone_home; start alone_cbz
fi; wait
rm -rf "$G" "$O/app-alone"
grep -hE '^(PASS|FAIL|INFO)' "$O"/*.txt
grep -HiE 'error|attempt to|traceback' "$O"/*.log | grep -v 'made to fail' | cut -c1-240 | head -20
! grep -qh '^FAIL' "$O"/*.txt
