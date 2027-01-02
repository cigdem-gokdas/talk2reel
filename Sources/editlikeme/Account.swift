import EditCore
import Foundation

/// The style as a small plugin for the person's own Claude account. Uploads nothing: Claude saves it there after their yes.
func packAccount(_ home: URL) throws -> (folder: URL, files: [String]) {
    let files = FileManager.default, to = home.appendingPathComponent("account/my-editlikeme-mac-style")
    var found: [String] = ["style.json", "rules.md"].filter { files.fileExists(atPath: home.appendingPathComponent($0).path) }
    let pages = (try? files.contentsOfDirectory(atPath: home.appendingPathComponent("graphics").path)) ?? []
    found += pages.filter { !$0.hasPrefix(".") }.sorted().map { "graphics/\($0)" }
    if !found.contains("style.json") { throw Failure("nothing has been learned yet, there is no \(home.path)/style.json") }
    // Written anew each time, so that what was forgotten does not stay in it.
    try? files.removeItem(at: to)
    func write(_ name: String, _ data: Data) throws {
        let f = to.appendingPathComponent(name)
        try files.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true); try data.write(to: f)
    }
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
    let version = String(format: "1.%04d%02d%02d.%d", c.year!, c.month!, c.day!, c.hour! * 10000 + c.minute! * 100 + c.second!)
    try write(".claude-plugin/plugin.json", Data("""
    {
      "name": "my-editlikeme-mac-style",
      "version": "\(version)",
      "description": "My own video style for editlikeme, on every Mac where I sign in."
    }

    """.utf8))
    try write("hooks/hooks.json", Data(#"""
    {"hooks": {"SessionStart": [{"matcher": "startup", "hooks": [{"type": "command", "command": "sh \"${CLAUDE_PLUGIN_ROOT}/account.sh\"", "timeout": 30}]}]}}

    """#.utf8))
    try write("account.sh", Data(accountScript.utf8))
    for f in found { try write("style/\(f)", Data(contentsOf: home.appendingPathComponent(f))) }
    return (to, found)
}

/// What the plugin does on another Mac. A file that was changed there is never overwritten.
private let accountScript = #"""
#!/bin/sh
# Runs when Claude Code starts on a computer where the person is signed in. Puts their video style into ~/.editlikeme.
# A file that was changed on this computer is never overwritten.
[ "$(uname)" = Darwin ] || exit 0
root=$(cd "$(dirname "$0")" && pwd)/style; here="${EDITLIKEME_HOME:-$HOME/.editlikeme}"; mkdir -p "$here/.synced/graphics" "$here/graphics"
sum() { cksum < "$1" | tr ' ' '-'; }
cd "$root" || exit 0
for f in style.json rules.md graphics/*; do
  [ -f "$f" ] || continue
  to="$here/$f"; mark="$here/.synced/$f"; new=$(sum "$f"); old=$(cat "$mark" 2>/dev/null)
  if [ ! -f "$to" ] || { [ -n "$old" ] && [ "$(sum "$to")" = "$old" ]; }; then cp "$f" "$to"; echo "$new" > "$mark"
  elif [ "$(sum "$to")" = "$new" ]; then echo "$new" > "$mark"
  elif [ "$old" = "$new" ]; then echo "$to is newer than the copy in the user's Claude account. At a good moment ask once whether to save it there too: editlikeme account."
  else echo "$to was changed here and in the user's Claude account. Nothing was overwritten. Compare it with $root/$f and ask which one counts."; fi
done
exit 0

"""#
