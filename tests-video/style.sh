#!/bin/bash
# Two videos corrected the same way must change how the third one starts.
# Usage: tests-video/style.sh VIDEO1 VIDEO2 VIDEO3   (works on copies, with a style file of its own)
set -u
tool="$(cd "$(dirname "$0")/.." && pwd)/bin/editlikeme"; box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
export EDITLIKEME_STYLE="$box/style.json"
bad=0; say() { if [ "$2" = 0 ]; then echo "ok    $1"; else echo "WRONG $1"; bad=1; fi; }
change() { python3 - "$1" <<'PY'
import json, sys
e = json.load(open(sys.argv[1])); e["settings"]["captionWords"] = 2; json.dump(e, open(sys.argv[1], "w"))
PY
}
one() { cp "$2" "$box/$1.mov"; "$tool" transcribe "$box/$1.mov" >/dev/null 2>&1; "$tool" render "$box/$1.edit.json" >/dev/null 2>&1; change "$box/$1.edit.json"; }
one a "$1" & one b "$2" & wait
"$tool" learn "$box/a.edit.json" | grep -q "the defaults"; say "one video changes nothing yet" $?
"$tool" learn "$box/b.edit.json" | grep -q "captionWords 2"; say "two videos make a habit" $?
cp "$3" "$box/c.mov"; "$tool" transcribe "$box/c.mov" >/dev/null 2>&1
grep -q '"captionWords" : 2' "$box/c.edit.json"; say "the third video starts with it" $?
# A page written for this person and kept by them is theirs from then on, and is found by its name.
echo '<!-- my page --><body style="background:#123456"><script>function draw(t, d) {}</script>' > "$box/mine.html"
shot() { python3 - "$1" "$2" <<'PY'
import json, sys
e = json.load(open(sys.argv[1])); w = [i["id"] for i in e["items"] if i["kind"] == "word"]; e["shots"] = [{"from": w[0], "to": w[3], "file": sys.argv[2]}]; json.dump(e, open(sys.argv[1], "w"))
PY
}
shot "$box/b.edit.json" mine.html; "$tool" learn "$box/b.edit.json" >/dev/null 2>&1; rm "$box/mine.html"
"$tool" graphics | grep -A1 "THEIR OWN" | grep -q "mine: my page"; say "a graphic they kept is theirs" $?
shot "$box/a.edit.json" mine; "$tool" render "$box/a.edit.json" --draft >/dev/null 2>&1; say "and the next video finds it by name" $?
"$tool" learn "$box/c.edit.json" >/dev/null 2>&1; [ $? = 1 ]; say "nothing to learn before a render, and it says so" $?
was=$(ls -d "${TMPDIR}"/TemporaryItems/NSIRD_editlikeme* "${TMPDIR}"/NSIRD_editlikeme* 2>/dev/null | wc -l)
"$(dirname "$tool")/../.build/release/editlikeme" render "$box/c.edit.json" >/dev/null 2>&1 & sleep 1.5; kill -TERM $!; wait $! 2>/dev/null
now=$(ls -d "${TMPDIR}"/TemporaryItems/NSIRD_editlikeme* "${TMPDIR}"/NSIRD_editlikeme* 2>/dev/null | wc -l)
[ "$was" = "$now" ] && [ ! -e "$box/c.reel.mp4" ]; say "a render stopped halfway leaves nothing" $?
exit $bad
