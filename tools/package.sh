#!/bin/sh
# Packs the skill with the finished tool, unpacks it elsewhere and tries it there. Writes dist/editlikeme-mac-skill.tar.gz.
set -e
cd "$(dirname "$0")/.."
swift build -c release
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
skill="$work/pack/editlikeme-mac"
mkdir -p "$skill/bin" "$skill/libexec" "$work/try" dist
cp SKILL.md FOOTAGE.md README.md README.tr.md LICENSE NOTICE "$skill/"
cp -R graphics "$skill/"
cp bin/editlikeme "$skill/bin/"
cp .build/release/editlikeme "$skill/libexec/"
strip -x "$skill/libexec/editlikeme"
codesign --force --sign - "$skill/libexec/editlikeme"
COPYFILE_DISABLE=1 tar -czf dist/editlikeme-mac-skill.tar.gz -C "$work/pack" editlikeme-mac
tar -xzf dist/editlikeme-mac-skill.tar.gz -C "$work/try"
"$work/try/editlikeme-mac/bin/editlikeme" style >/dev/null
"$work/try/editlikeme-mac/bin/editlikeme" graphics | grep -q "number:"
test -e "$work/try/editlikeme-mac/FOOTAGE.md"
test ! -e "$work/try/editlikeme-mac/.build"
# What was learned under the earlier name comes along.
mkdir -p "$work/home/.talk2reel"
CFFIXED_USER_HOME="$work/home" EDITLIKEME_STYLE="$work/home/.talk2reel/style.json" "$work/try/editlikeme-mac/bin/editlikeme" say "no captions" captions=false >/dev/null
CFFIXED_USER_HOME="$work/home" "$work/try/editlikeme-mac/bin/editlikeme" style | grep -q "no captions"
test -e "$work/home/.editlikeme/style.json"
(cd dist && shasum -a 256 editlikeme-mac-skill.tar.gz > SHA256SUMS.txt && cat SHA256SUMS.txt)
