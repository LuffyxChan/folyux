#!/bin/bash
# Rehearses the Kindle install in a throwaway folder. Usage: test_install.sh DIST_DIR
D=$(realpath "$1"); T=$(mktemp -d); trap 'rm -rf "${T:?}"' EXIT
[ -s "$D/folyux-install.tar" ] && [ -s "$D/FolyuxReader.sh" ] || { echo "no build in $D"; exit 1; }
p=0; f=0; ok() { if eval "$2"; then p=$((p+1)); echo "PASS $1"; else f=$((f+1)); echo "FAIL $1"; fi; }
fresh() { rm -rf "${T:?}/us" "${T:?}/tmp"; mkdir -p "$T/us/documents" "$T/us/koreader/ota" "$T/us/koreader/plugins" "$T/us/Books" "$T/tmp"
  echo book >"$T/us/Books/a.epub"; echo mine >"$T/us/koreader/settings.reader.lua"; echo koreader/reader.lua >"$T/us/koreader/ota/package.index"
  echo x >"$T/us/koreader/reader.lua"; cp "$D/FolyuxReader.sh" "$T/us/documents/"; }
snap() { (cd "$T/us" && find . -path ./folyux -prune -o -type f ! -name 'folyux-install*' -print0 | sort -z | xargs -0 sha256sum); }
# Real launcher under dash; the last step (starting the app) is replaced by a marker.
run() { sed 's|^exec sh ./koreader.sh --asap$|echo started >"$WORK/started"; pwd >>"$WORK/started"|; s/sleep 5/true/' "$T/us/documents/FolyuxReader.sh" >"$T/run.sh"
  rm -f "$T/tmp/started"; FOLYUX_BASE="$T/us" FOLYUX_WORK="$T/tmp" dash "$T/run.sh" >/dev/null 2>&1; }

fresh; before=$(snap); cp "$D/folyux-install.tar" "$T/us/"; run
ok "first start installs and launches" '[ "$(head -1 "$T/tmp/started")" = started ] && [ "$(tail -1 "$T/tmp/started")" = "$T/us/folyux" ]'
ok "KOReader, books and launcher unchanged" '[ "$before" = "$(snap)" ]'
ok "install file removed, no leftovers" '[ ! -e "$T/us/folyux-install.tar" ] && [ "$(ls "$T/tmp")" = started ]'
ok "Books and Manga folders are there" '[ -f "$T/us/Books/a.epub" ] && [ -d "$T/us/Manga" ] && [ -z "$(ls -A "$T/us/Manga")" ]'
ok "every listed file is there" '(cd "$T/us" && while read -r x; do [ -f "$x" ] || exit 1; done <folyux/ota/package.index)'
if tar -tf "$D/folyux-install.tar" | grep -q first-run-data; then ok "settings carried over once" '[ -s "$T/us/folyux/settings.reader.lua" ] && [ ! -e "$T/us/folyux/first-run-data" ]'; fi

echo changed >"$T/us/folyux/settings.reader.lua"; mkdir -p "$T/us/folyux/rakuyomi/downloads"; echo ch >"$T/us/folyux/rakuyomi/downloads/1.cbz"
echo old >"$T/us/folyux/frontend/gone.lua"; echo folyux/frontend/gone.lua >>"$T/us/folyux/ota/package.index"
printf 'koreader/reader.lua\nfolyux/../Books/a.epub\n' >>"$T/us/folyux/ota/package.index"
cp "$D/folyux-install.tar" "$T/us/"; run
ok "update keeps settings and downloads" '[ "$(cat "$T/us/folyux/settings.reader.lua")" = changed ] && [ -f "$T/us/folyux/rakuyomi/downloads/1.cbz" ]'
ok "update removes dropped program file" '[ ! -e "$T/us/folyux/frontend/gone.lua" ]'
ok "clean-up cannot leave our folder" '[ "$before" = "$(snap)" ]'
run; ok "normal start without install file" '[ -f "$T/tmp/started" ]'

fresh; rm -r "$T/us/Books"; cp "$D/folyux-install.tar" "$T/us/"; run
ok "both folders are made when missing" '[ -d "$T/us/Books" ] && [ -d "$T/us/Manga" ]'

# Like the Kindle: the bundled tar fails when asked to restore owners.
fresh; printf '#!/bin/bash\ncase "$*" in *-xf*) case "$*" in *--no-same-owner*) ;; *) exit 2;; esac;; esac\nexec tar "$@"\n' >"$T/us/koreader/tar"; cp "$D/folyux-install.tar" "$T/us/"; run
ok "installs with KOReader's tar on storage without owners" '[ -f "$T/tmp/started" ] && [ -f "$T/us/folyux/install-complete" ]'

# A small update: a made-up older version, updated with only the differences, has to end up exactly like a whole install.
H=$(cd "$(dirname "$0")" && pwd); tree() { (cd "$T/us/folyux" && find . -type f -print0 | sort -z | xargs -0 sha256sum); }
fresh; cp "$D/folyux-install.tar" "$T/us/"; run; whole=$(tree)
rm -rf "${T:?}/old"; mkdir "$T/old"; tar -xf "$D/folyux-install.tar" -C "$T/old"
echo 0.0.1 >"$T/old/folyux/install-complete"; echo old >"$T/old/folyux/plugins/folyux.koplugin/main.lua"; rm "$T/old/folyux/plugins/folyux.koplugin/folyux_update.lua"
echo gone >"$T/old/folyux/frontend/gone.lua"; echo folyux/frontend/gone.lua >>"$T/old/folyux/ota/package.index"; grep -v 'folyux_update.lua$' "$T/old/folyux/ota/package.index" >"$T/i"; mv "$T/i" "$T/old/folyux/ota/package.index"
tar -cf "$T/old.tar" -C "$T/old" folyux; python3 "$H/../build.py" small --old "$T/old.tar" --new "$D/folyux-install.tar" --out "$T/small" >/dev/null; s="$T/small/folyux-update-0.0.1.tar"
ok "small update holds only what changed" '[ "$(tar -tf "$s" | sort | tr "\n" " ")" = "folyux/install-complete folyux/ota/package.index folyux/plugins/folyux.koplugin/folyux_update.lua folyux/plugins/folyux.koplugin/main.lua " ] && [ "$(tar -tf "$s" | tail -1)" = folyux/install-complete ]'
fresh; cp "$T/old.tar" "$T/us/folyux-install.tar"; run; echo mine >"$T/us/folyux/settings.reader.lua"; before=$(snap); old=$(tree); cp "$s" "$T/us/folyux-install.tar"; run
kept=$(cat "$T/us/folyux/settings.reader.lua"); rm "$T/us/folyux/settings.reader.lua"
ok "small update installs, settings stay" '[ -f "$T/tmp/started" ] && [ "$kept" = mine ] && [ "$before" = "$(snap)" ] && [ ! -e "$T/us/folyux-install.tar" ]'
ok "small update ends up like a whole install" '[ "$old" != "$whole" ] && [ "$(tree)" = "$whole" ]'

fresh; before=$(snap); head -c 60000000 "$D/folyux-install.tar" >"$T/us/folyux-install.tar"; run
ok "half-copied file is refused, nothing unpacked" '[ ! -e "$T/tmp/started" ] && [ ! -e "$T/us/folyux" ] && [ "$before" = "$(snap)" ]'
fresh; before=$(snap); mkdir -p "$T/x/koreader" "$T/x/folyux"; echo evil >"$T/x/koreader/reader.lua"; echo 1 >"$T/x/folyux/install-complete"
tar -cf "$T/us/folyux-install.tar" -C "$T/x" folyux/install-complete koreader/reader.lua; run
ok "file with foreign paths is refused" '[ ! -e "$T/tmp/started" ] && [ "$before" = "$(snap)" ]'
fresh; run; ok "launcher without the app does not start" '[ ! -e "$T/tmp/started" ]'
echo "$p passed, $f failed"; [ $f = 0 ]
