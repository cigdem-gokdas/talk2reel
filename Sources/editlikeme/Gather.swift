import AVFoundation
import EditCore

/// The beats of the music, when takes are measured in them.
func musicBeats(_ edit: Edit, _ folder: URL) async throws -> [Double] {
    guard edit.takes.contains(where: { $0.beats != nil }), let m = edit.music.first else { return [] }
    return try await readMusic(try locate(m.file, folder)).beats().times
}
func readMusic(_ url: URL) async throws -> Sound { try await readSound(AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])) }

/// What this tool made from the same folder is not a recording.
private func own(_ name: String) -> Bool {
    let ends = [".no-music.mp4", ".reel.mp4", ".youtube.mp4", ".draft.mp4", ".look.jpg", ".silences.jpg", ".clips.jpg"]
    return name == "found.jpg" || ends.contains { name.hasSuffix($0) } || name.range(of: #"\.(clips|silences|look)\d+\.jpg$"#, options: .regularExpression) != nil
}

private let films = ["mov", "mp4", "m4v"]
/// Files and folders, in the order they were recorded.
func recorded(_ paths: [String]) async throws -> [(url: URL, date: Date?)] {
    var all: [URL] = []
    for p in paths {
        let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isFolder) else { throw Failure("cannot find \(u.path)") }
        if !isFolder.boolValue { all.append(u); continue }
        let inside = try FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        let other = inside.filter { ["avi", "mkv", "webm", "mts", "m2ts", "wmv", "gif", "dng", "cr2", "arw"].contains($0.pathExtension.lowercased()) }
        if !other.isEmpty { note("Left out, this kind of file is not supported: " + other.map(\.lastPathComponent).joined(separator: ", ")) }
        all += inside.filter { (films.contains($0.pathExtension.lowercased()) || Footage.isPicture($0)) && !own($0.lastPathComponent) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
    var out: [(url: URL, date: Date?)] = []
    for u in all {
        var date: Date?
        if Footage.isPicture(u) {
            if let s = CGImageSourceCreateWithURL(u as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [String: Any], let e = p["{Exif}"] as? [String: Any], let d = e["DateTimeOriginal"] as? String {
                let f = DateFormatter(); f.dateFormat = "yyyy:MM:dd HH:mm:ss"; f.locale = Locale(identifier: "en_US_POSIX"); date = f.date(from: d)
            }
        } else if let c = try? await AVURLAsset(url: u).load(.creationDate) { date = try? await c.load(.dateValue) }
        out.append((u, date))
    }
    // Only when every one of them knows its time. A few without would end up in the wrong place.
    if out.count > 1, paths.count == 1, out.allSatisfy({ $0.date != nil }) { out.sort { $0.date! < $1.date! } }
    return out
}

/// How much happens in every second, 0 to 9.
func activity(_ footage: Footage, _ i: Int, every: Double) throws -> String {
    let p = footage.parts[i]
    return try stride(from: 0.0, to: max(0.5, p.length - 0.4), by: every).map { t in
        String(min(9, Int(12 * moving(try tiny(footage, p.start + t, p.start + min(p.length, t + 0.7))).squareRoot())))
    }.joined()
}

func gather(_ files: [(url: URL, date: Date?)], listen: Bool, language: String) async throws -> (edit: Edit, footage: Footage) {
    var clips: [Recording] = [], at = 0.0
    for f in files {
        let p = try await Footage.open(f.url, start: at, length: nil), long = Footage.isPicture(f.url) ? 10 : p.length
        if long < 0.2 { note("\(f.url.lastPathComponent) is too short and was left out."); continue }
        clips.append(Recording(file: f.url.path, start: at, length: long))
        // Whole seconds, so every recording begins on a whole picture of the result.
        at = (at + long + 0.5).rounded(.up)
    }
    guard let first = clips.first else { throw Failure("there is no video or photo") }
    var e = Edit(source: first.file, language: language, duration: 0, items: []); e.clips = clips
    let footage = try await Footage(e)
    if footage.length > 2700 { note("More than 45 minutes of recordings: this needs a lot of memory. Better in parts.") }
    return (try await transcribe(footage, source: first.file, clips: clips, listen: listen && footage.parts.contains(where: \.heard), language: language), footage)
}

/// What is there, in few lines: the one who edits chooses from this and from the pictures.
func survey(_ edit: Edit, _ footage: Footage, _ files: [(url: URL, date: Date?)]) async throws {
    let env = try await footage.sound().envelope(), moment = { (p: Footage.Part) -> Double in
        // A long or heavy clip is looked at less often, so a trip is surveyed in a minute or two.
        max(1, (footage.length / 400).rounded(.up), (p.length * p.size.width * p.size.height * p.rate / (3840 * 2160 * 30) / 120).rounded(.up))
    }
    let day = DateFormatter(); day.dateFormat = "yyyy-MM-dd HH:mm"
    print("CLIPS. moves and sound: one digit a second if nothing else is said, 0 nothing, 9 very much. Seconds are those of the clip")
    let said = sentences(edit, env)
    for (i, r) in edit.clips.enumerated() {
        let p = footage.parts[i], s = footage.seen(i), photo = Footage.isPicture(URL(fileURLWithPath: r.file)), date = files.first { $0.url.path == r.file }?.date
        var line = "[\(i + 1)] \(URL(fileURLWithPath: r.file).lastPathComponent)  \(Int(s.width))x\(Int(s.height))"
        line += photo ? "  photo" : String(format: "  %.1f s  %.0f fps", r.length, p.rate)
        if let date { line += "  " + day.string(from: date) }
        if let o = r.offset { line += String(format: "  shows %.2f to %.2f s of the song", o, o + r.length) }
        print(line)
        if photo { continue }
        let step = moment(p), levels = stride(from: 0.0, to: max(0.5, r.length - 0.4), by: step).map { t -> String in
            let a = min(env.db.count, Int((r.start + t) * 100)), b = min(env.db.count, a + Int(100 * step))
            return a < b ? String(min(9, max(0, Int((env.db[a..<b].max()! + 60) / 5.5)))) : "0"
        }.joined()
        print((step > 1 ? "    every \(Int(step)) s: " : "    ") + "moves \(try activity(footage, i, every: step))" + (p.heard ? "  sound \(levels)" : "  no sound"))
        for t in said where t.start >= r.start && t.start < r.start + r.length { print(String(format: "    %.1f-%.1f  [%d-%d] ", t.start - r.start, t.end - r.start, t.from, t.to) + "\"\(t.text)\"") }
    }
}

/// Tempo and the course of a piece of music.
func hear(_ b: Beats) {
    guard b.times.count > 4 else { print("No steady beat was found. Measure the takes in seconds."); return }
    let step = 60 / b.tempo
    print(String(format: "MUSIC %.1f beats a minute, one beat is %.2f s, first beat at %.2f s, last at %.2f s", b.tempo, step, b.times[0], b.times.last!))
    print("level of every four bars, from their first second:")
    let top = b.bars.map(\.level).max() ?? 0
    for i in stride(from: 0, to: b.bars.count, by: 4) {
        let four = b.bars[i..<min(b.bars.count, i + 4)], l = four.map(\.level).reduce(0, +) / Double(four.count)
        print(String(format: "  %6.1f  %+.0f dB  ", four.first!.start, l - top) + String(repeating: "#", count: max(1, Int(20 + l - top))))
    }
    // Where it opens up: the largest step between what was and what comes.
    func mean(_ r: Range<Int>) -> Double { b.bars[r].map(\.level).reduce(0, +) / Double(r.count) }
    if b.bars.count > 5, let k = (2..<(b.bars.count - 2)).max(by: { mean($0..<($0 + 2)) - mean(($0 - 2)..<$0) < mean($1..<($1 + 2)) - mean(($1 - 2)..<$1) }) {
        let rise = mean(k..<(k + 2)) - mean((k - 2)..<k)
        if rise > 2 { print(String(format: "opens up at %.2f s (%.0f dB louder). Put the best picture there", b.bars[k].start, rise)) }
    }
}
