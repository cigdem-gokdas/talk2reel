#!/bin/bash
# The recording and other people's files must survive every way of naming the result.
# Usage: tests-video/safety.sh VIDEO   (works on a copy)
set -u; export EDITLIKEME_STYLE=/nonexistent/style.json
tool="$(cd "$(dirname "$0")/.." && pwd)/bin/editlikeme"; box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
cp "$1" "$box/me.mov"; cd "$box" || exit 1
bad=0; say() { if [ "$2" = 0 ]; then echo "ok    $1"; else echo "WRONG $1"; bad=1; fi; }
before=$(shasum me.mov); left=$(ls "${TMPDIR:-/tmp}" | grep -c '^editlikeme-')
"$tool" transcribe me.mov >/dev/null 2>&1; say "transcribed" $?
grep -q '"source" : "me.mov"' me.edit.json; say "the edit holds the name, not the folder" $?
for name in me.mov ME.mov ./me.mov; do "$tool" render me.edit.json --out "$name" >/dev/null 2>&1; [ $? = 1 ] && [ "$(shasum me.mov)" = "$before" ]; say "--out $name is refused" $?; done
ln -s me.mov link.mov; ln me.mov hard.mov
for name in link.mov hard.mov; do "$tool" render me.edit.json --out "$name" >/dev/null 2>&1; [ $? = 1 ] && [ "$(shasum me.mov)" = "$before" ]; say "$name, the same recording, is refused" $?; done
echo mine > other.mp4; "$tool" render me.edit.json --out other.mp4 >/dev/null 2>&1; [ $? = 1 ] && [ "$(cat other.mp4)" = mine ]; say "a file that was there stays" $?
"$tool" render me.edit.json >/dev/null 2>&1 && "$tool" render me.edit.json >/dev/null 2>&1; say "its own result can be made again" $?
[ "$(shasum me.mov)" = "$before" ]; say "the recording is the same, byte for byte" $?
rm me.edit.json; "$tool" transcribe me.mov >/dev/null 2>&1 & sleep 1.2; pkill -TERM -P $! 2>/dev/null; kill -TERM $! 2>/dev/null; wait 2>/dev/null
[ "$(ls "${TMPDIR:-/tmp}" | grep -c '^editlikeme-')" = "$left" ]; say "stopped halfway, no copy of the voice is left" $?
exit $bad
