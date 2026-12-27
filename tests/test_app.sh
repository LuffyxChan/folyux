#!/bin/bash
# Runs the real app without a window. Usage: test_app.sh APP_DIR NEW_OUT_DIR [SETTINGS_DIR]
# Everything it writes goes into NEW_OUT_DIR, which must not exist yet.
A=$(realpath "$1"); mkdir "$2" || exit 1; O=$(realpath "$2"); H=$(cd "$(dirname "$0")" && pwd)
one() {
  local s=$1 h="$O/home-$1" target
  mkdir -p "$h/patches" "$h/files"; python3 "$H/make_samples.py" "$h/files"
  [[ "$s" = library || "$s" = lists || "$s" = stats ]] && python3 "$H/library/make_library.py" "$h" /none
  [ -n "$3" ] && cp -r "$3/." "$h/"
  cp "$H/app_driver.lua" "$h/patches/2-driver.lua"; target="$h/files${2:+/$2}"
  (cd "$A" && KO_HOME="$h" XDG_DOCUMENTS_DIR="$h/files" SDL_VIDEODRIVER=dummy SDL_VIDEO_DRIVER=dummy EMULATE_READER_W=954 EMULATE_READER_H=1272 FOLYUX_TESTS="$H" FOLYUX_SCENARIO=$s FOLYUX_OUT="$O" \
    timeout 90 ./luajit reader.lua "$target" >"$O/$s.log" 2>&1; echo "exit $?" >>"$O/$s.log")
  grep -q "^DONE" "$O/$s.txt" 2>/dev/null || echo "FAIL $s: did not finish" >>"$O/$s.txt"
  local code=0; [ "$s" = exit_restart ] && code=85  # asks the launcher to start it again
  tail -1 "$O/$s.log" | grep -qx "exit $code" && echo "PASS $s: closes cleanly" >>"$O/$s.txt" || echo "FAIL $s: $(tail -1 "$O/$s.log")" >>"$O/$s.txt"
  # Nothing may keep running after the app has ended.
  if grep -lzqx "KO_HOME=$h" /proc/[0-9]*/environ 2>/dev/null; then echo "FAIL $s: something is still running"; else echo "PASS $s: nothing left running"; fi >>"$O/$s.txt"
  if [ -n "$2" ]; then
    if find "$h/files" -name 'metadata.*.lua' | grep -q .; then echo "PASS $s: position saved beside the book"; else echo "FAIL $s: nothing saved beside the book"; fi >>"$O/$s.txt"
  fi
}
(cd "$A" && ./luajit "$H/test_spreads.lua" plugins/folyux.koplugin) >"$O/grouping.txt"
start() { [ -z "$ONLY" ] || [[ " $ONLY " == *" $1 "* ]] || return
  while [ "$(jobs -rp | wc -l)" -ge "${FOLYUX_JOBS:-32}" ]; do wait -n; done  # more at once would slow each other down
  one "$@" & }  # ONLY="pairs files" runs just those
start card sample.epub ""; start lock "" ""; start lock_start "" ""; start lock_book sample.epub ""; start lock_forgot "" ""; start manga sample.cbz "$3"; start epub sample.epub ""; start pdf sample.pdf ""; start files "" "$3"
start pairs series/ch1.cbz ""; start western western/ch1.cbz ""; start remember series/ch1.cbz "$3"
start panels series/panels.cbz ""; start spread series/spread.cbz ""; start home "" ""; start mangapage "" ""; start receive "" ""; start update "" ""; start update_home "" ""; start reading "" ""; start library "" ""; start lists "" ""; start stats "" ""; start notes "" ""; start labels "" ""; start screens "" ""; start style "" ""; start chapters "" ""; start back "" ""; for s in home library manga settings stats phone; do start turn_$s "" ""; done; start turn_book sample.epub ""; start turn_pdf sample.pdf ""; start turn_comic series/ch1.cbz ""; start turn_chapters "" ""; start recent "" ""; start chapters_sideways "" ""; start style_file "" ""; start settings "" ""; start light "" ""; start late sample.epub ""; start speed sample.cbz ""; [ -n "$ONLY" ] || wait
start topics_files "" ""; start topics_book sample.epub ""; start topics_pdf sample.pdf ""; start topics_comic series/ch1.cbz ""; start topics_side "" ""
start tasks_files "" ""; start tasks_book sample.epub ""; start text_scope sample.epub ""; start text_files "" ""; start plain_menu "" ""; [ -n "$ONLY" ] || wait
start options_files "" ""; start options_book sample.epub ""; start options_pdf sample.pdf ""; start options_comic series/ch1.cbz ""
for t in "" _side; do for s in dialogs typing lists full plugins manga manga2; do start tour_$s$t "" ""; done
  start tour_book$t sample.epub ""; start tour_panels_book$t sample.epub ""; start tour_panels_pdf$t sample.pdf ""; start tour_panels_comic$t series/ch1.cbz ""; done; [ -n "$ONLY" ] || wait
for s in lock home manga_page chapters receive files library settings full_menu book comic after_book restart; do start exit_$s "" "$3"; done; wait
if grep -q 'hasOTAUpdates = no' "$A/frontend/device/kindle/device.lua"; then echo "PASS build: KOReader updater is off"; else echo "FAIL build: KOReader updater is on"; fi >"$O/build.txt"
grep -hE '^(PASS|FAIL|INFO)' "$O"/*.txt
grep -HiE 'error|attempt to|traceback' "$O"/*.log | cut -c1-240 | head -20
! grep -qh '^FAIL' "$O"/*.txt
