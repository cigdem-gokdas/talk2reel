#!/bin/sh
# Packs the skill with the finished tool, unpacks it elsewhere and tries it there. Writes dist/talk2reel-skill.tar.gz.
set -e
cd "$(dirname "$0")/.."
swift build -c release
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
skill="$work/pack/talk2reel"
mkdir -p "$skill/bin" "$skill/libexec" "$work/try" dist
cp SKILL.md FOOTAGE.md README.md README.tr.md LICENSE NOTICE "$skill/"
cp -R graphics "$skill/"
cp bin/talk2reel "$skill/bin/"
cp .build/release/talk2reel "$skill/libexec/"
strip -x "$skill/libexec/talk2reel"
codesign --force --sign - "$skill/libexec/talk2reel"
COPYFILE_DISABLE=1 tar -czf dist/talk2reel-skill.tar.gz -C "$work/pack" talk2reel
tar -xzf dist/talk2reel-skill.tar.gz -C "$work/try"
"$work/try/talk2reel/bin/talk2reel" style >/dev/null
"$work/try/talk2reel/bin/talk2reel" graphics | grep -q "number:"
test -e "$work/try/talk2reel/FOOTAGE.md"
test ! -e "$work/try/talk2reel/.build"
(cd dist && shasum -a 256 talk2reel-skill.tar.gz > SHA256SUMS.txt && cat SHA256SUMS.txt)
