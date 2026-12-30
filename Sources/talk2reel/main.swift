import AVFoundation
import EditCore
import Speech

let help = """
talk2reel - cuts a talking video on this Mac

  talk2reel transcribe <video> [--language tr-TR] [--out video.edit.json]
  talk2reel show <video.edit.json>
  talk2reel render <video.edit.json> [--out video.reel.mp4]
  talk2reel check <video.edit.json> <result.mp4>
  talk2reel spans <video.edit.json>      the parts that stay, in seconds
  talk2reel languages
  talk2reel learn <video.edit.json>      what you changed since the first render becomes your style
  talk2reel style                        what it has learned; the file is ~/.talk2reel/style.json
"""

/// The person's style. It stays on this Mac.
let styleFile = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TALK2REEL_STYLE"] ?? NSHomeDirectory() + "/.talk2reel/style.json")
func loadStyle() throws -> Style {
    guard FileManager.default.fileExists(atPath: styleFile.path) else { return Style() }
    do { return try JSONDecoder().decode(Style.self, from: Data(contentsOf: styleFile)) }
    catch { throw Failure("\(styleFile.path) is damaged. Move it away to start again.") }
}
func save(_ value: some Encodable, _ url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try encoder.encode(value).write(to: url, options: .atomic)
}
/// me.edit.json -> me.proposal.json
func proposal(of path: String) -> URL {
    URL(fileURLWithPath: (path.hasSuffix(".edit.json") ? String(path.dropLast(10)) : path) + ".proposal.json")
}

func load(_ path: String) throws -> Edit {
    do {
        var edit = try JSONDecoder().decode(Edit.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        // A name without a folder means: beside the edit.
        edit.source = URL(fileURLWithPath: edit.source, relativeTo: URL(fileURLWithPath: path).deletingLastPathComponent()).standardizedFileURL.path
        return edit
    }
    catch let e as DecodingError { throw Failure("\(path) is not a valid edit: \(e)") }
}

func show(_ edit: Edit) {
    print("\(edit.source)  \(String(format: "%.1f", edit.duration)) s  \(edit.language)")
    print("[id] word, x = cut, (sound 0.4s) = a noise the recogniser could not name, | 0.8s | = silence\n")
    var line = "", last: Item?
    for item in edit.items {
        if let l = last, item.start - l.end > edit.settings.maxPause {
            line += String(format: " | %.1fs |", item.start - l.end)
            print(line); line = ""
        }
        if line.isEmpty { line = String(format: "%6.1f ", item.start) }
        let name = item.kind == .word ? edit.text(item) : String(format: "(sound %.1fs)", item.end - item.start)
        line += " [\(item.id)]\(edit.isCut(item) ? "x" : "")\(name)"
        last = item
    }
    print(line)
    let bad = edit.problems()
    if !bad.isEmpty { print("\nMistakes:\n- " + bad.joined(separator: "\n- ")) }
}

func check(_ edit: Edit, _ result: URL) async throws -> Bool {
    let source = try await readSound(AVURLAsset(url: URL(fileURLWithPath: edit.source), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]))
    let spans = keepSpans(edit, source.envelope())
    let asset = AVURLAsset(url: result, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    let sound = try await readSound(asset)
    var good = true
    func line(_ ok: Bool, _ text: String) { print((ok ? "ok    " : "WRONG ") + text); good = good && ok }
    let wanted = spans.reduce(0) { $0 + $1.length }
    guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw Failure("the result has no picture") }
    let real = try await video.load(.timeRange).duration.seconds
    line(abs(real - wanted) < 0.04, String(format: "length %.2f s, planned %.2f s", real, wanted))
    let broken = brokenWords(edit, spans)
    line(broken.isEmpty, "\(broken.count) words cut in half by the plan")
    let level = sound.loudness() ?? -99
    line(abs(level - edit.settings.loudness) <= 1.5, String(format: "loudness %.1f LUFS, asked %.1f", level, edit.settings.loudness))
    line(sound.peak <= -0.5, String(format: "highest peak %.1f dBFS", sound.peak))
    let art = CaptionArt(edit.settings)
    let small = captions(edit, spans).filter { art.fit($0.words.map(\.text)).size < 0.6 * edit.settings.captionSize * Double(edit.settings.width) / 1080 }
    line(small.isEmpty, "\(small.count) captions too long for the picture")
    // Listen to the result again: the recogniser should hear what the edit kept.
    let heard = try await recognise(sound, language: edit.language).map(\.text)
    let kept = edit.items.filter { $0.kind == .word && !edit.isCut($0) }
    let (rate, wrong, lost) = wordErrors(expected: kept.map(\.text), heard: heard, language: edit.language)
    // The recogniser never hears a talk twice the same way. Damage would show up beside the cuts.
    var beside: Set<Int> = []
    for s in spans {
        if let i = kept.firstIndex(where: { $0.end > s.start + 0.02 }) { beside.insert(i) }
        if let i = kept.lastIndex(where: { $0.start < s.end - 0.02 }) { beside.insert(i) }
    }
    line(rate <= 0.2, String(format: "heard again: %.1f%% of the words differ. Beside cuts %d of %d, elsewhere %d of %d",
                              rate * 100, beside.intersection(lost).count, beside.count, lost.subtracting(beside).count, kept.count - beside.count))
    if !wrong.isEmpty { print("      " + wrong.prefix(20).joined(separator: "  ")) }
    return good
}

var words = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = words.firstIndex(of: name), i + 1 < words.count else { return nil }
    let v = words[i + 1]; words.removeSubrange(i...(i + 1)); return v
}
func path(_ i: Int) throws -> String {
    guard words.count > i else { throw Failure(help) }
    return words[i]
}
do {
    let language = option("--language") ?? "tr-TR", out = option("--out")
    switch words.first {
    case "transcribe":
        let url = URL(fileURLWithPath: try path(1)).standardizedFileURL
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure("cannot find \(url.path)") }
        let target = out ?? url.deletingPathExtension().path + ".edit.json"
        if FileManager.default.fileExists(atPath: target) { throw Failure("\(target) exists already. Rename it or choose another name with --out") }
        let style = try loadStyle()
        var edit = try await transcribe(url, language: language)
        style.apply(to: &edit)
        if !style.lessons.isEmpty { note("Starts from your style, learned from \(style.lessons.count) videos.") }
        var saved = edit
        // Beside the recording its name is enough, so the file does not tell where your folders are.
        if URL(fileURLWithPath: target).deletingLastPathComponent().standardizedFileURL == url.deletingLastPathComponent() { saved.source = url.lastPathComponent }
        try save(saved, URL(fileURLWithPath: target))
        note("Wrote \(target)"); show(edit)
    case "show": show(try load(try path(1)))
    case "render":
        let p = try path(1), edit = try load(p)
        try await render(edit, to: URL(fileURLWithPath: out ?? URL(fileURLWithPath: edit.source).deletingPathExtension().path + ".reel.mp4"), replace: out == nil)
        // The first render is the proposal. What the person changes afterwards is what can be learned.
        if !FileManager.default.fileExists(atPath: proposal(of: p).path) { try save(edit, proposal(of: p)) }
    case "learn":
        let p = try path(1), first = proposal(of: p)
        guard FileManager.default.fileExists(atPath: first.path) else { throw Failure("there is no \(first.lastPathComponent): it is written by the first render") }
        var style = try loadStyle()
        do { style.learn(try Lesson(proposal: try load(first.path), final: try load(p))) }
        catch is Lesson.NotTheSame { throw Failure("\(first.lastPathComponent) belongs to another transcript of this video") }
        try FileManager.default.createDirectory(at: styleFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try save(style, styleFile)
        print(style.summary())
    case "style": print(try loadStyle().summary())
    case "check":
        if !(try await check(try load(try path(1)), URL(fileURLWithPath: try path(2)))) { exit(1) }
    case "spans":
        let edit = try load(try path(1))
        let sound = try await readSound(AVURLAsset(url: URL(fileURLWithPath: edit.source), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]))
        for s in keepSpans(edit, sound.envelope()) { print(String(format: "%.4f %.4f", s.start, s.end)) }
    case "languages":
        print(await DictationTranscriber.supportedLocales.map { $0.identifier(.bcp47) }.sorted().joined(separator: "\n"))
    default: print(help)
    }
} catch { note("talk2reel: \(error)"); exit(1) }
