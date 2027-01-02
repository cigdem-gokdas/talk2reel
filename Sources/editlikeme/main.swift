import AVFoundation
import EditCore
import Speech

let help = """
editlikeme - edits videos on this Mac, in the person's own style

See and hear
  editlikeme transcribe <video> [--language tr-TR] [--shape vertical|wide|square] [--out video.edit.json]
  editlikeme gather <folder | clips and photos ...> [--music song.m4a] [--no-words] [--shape wide] [--out trip.edit.json]
                                          several recordings, or one without speech: what is in each, second by second
  editlikeme beats <song>                 tempo, and where the music opens up
  editlikeme show <video.edit.json> [--from 300 --to 600]   every sentence with the numbers of its first and last word
  editlikeme show <video.edit.json> --words 12-20           the numbers inside a sentence
  editlikeme text <video.edit.json>       only what stays, as plain text
  editlikeme sentences <video.edit.json>  how each sentence was said: louder, slower, faster
  editlikeme look <video.edit.json | video> [--from 0] [--to 60] [--every 2] [--out page.jpg]
                                          small pictures at even steps, on as many pages as it takes
  editlikeme look <video.edit.json> --silences       every silence of a second or more, three pictures each
  editlikeme look <trip.edit.json> [--clip 3]        pictures of all clips, or more of one. Then --from and --to are its seconds
Decide
  editlikeme change <video.edit.json>     what was decided so far, and the notes
  editlikeme change <video.edit.json> cut 12-15 repeated     one change. With - instead, one on each line of the input:
                                          cut, uncut, keep, unkeep 12-15 | fix 37 word | set captions=false
                                          add shots {…} | replace takes 3 {…} | remove zooms 1 | takes […]
  editlikeme note <video.edit.json> "<what was asked or decided>"     kept beside the video, for a later chat
Make
  editlikeme render <video.edit.json> [--out video.reel.mp4] [--draft] [--no-music]
                                          --no-music: the same cuts, but the song is left for the app where it is posted
  editlikeme version <video.edit.json> [--shape vertical|wide|square] [--from id] [--to id] [--out name.edit.json]
                                          another video from the same recording: a moment of it, another shape, or both
  editlikeme check <video.edit.json> <result.mp4>
  editlikeme graphics                     the graphics that come along, with their words
  editlikeme find picture|music <words>   free to use in a video, from Wikimedia Commons and Openverse
  editlikeme get <number> <video.edit.json>
Style
  editlikeme style                        what it knows about the person
  editlikeme study <finished video> [--language tr-TR]      learn from a video they edited elsewhere
  editlikeme say "<what they said>" [setting=value ...] [--shape wide]     a rule for all videos, or for one shape
  editlikeme learn <video.edit.json>      what they changed since the first render
  editlikeme forget <number of the rule | name of the video | all>
  editlikeme skill [--out folder]         writes the style as a skill of their own
  editlikeme account                      packs the style for the person's own Claude account, for their other Macs
Other
  editlikeme spans <video.edit.json>      the parts that stay, in seconds
  editlikeme languages

Made by Çiğdem Gökdaş, https://github.com/cigdem-gokdas/editlikeme-mac, Apache 2.0
"""

/// The person's style. It stays on this Mac.
let styleFile: URL = {
    if let asked = ProcessInfo.processInfo.environment["EDITLIKEME_STYLE"] { return URL(fileURLWithPath: asked) }
    // Until 0.3.0 the tool was called talk2reel. What it learned under that name comes along; the old folder stays as it is.
    let home = NSHomeDirectory() + "/.editlikeme", before = NSHomeDirectory() + "/.talk2reel"
    if !FileManager.default.fileExists(atPath: home), FileManager.default.fileExists(atPath: before + "/style.json") { try? FileManager.default.copyItem(atPath: before, toPath: home) }
    return URL(fileURLWithPath: home + "/style.json")
}()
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
/// Beside the recording its name is enough, so the file does not tell where your folders are.
func short(_ edit: Edit, beside target: String) -> Edit {
    let here = URL(fileURLWithPath: target).standardizedFileURL.deletingLastPathComponent()
    func name(_ f: String) -> String { let u = URL(fileURLWithPath: f).standardizedFileURL; return u.deletingLastPathComponent() == here ? u.lastPathComponent : f }
    var e = edit
    e.source = name(e.source)
    for i in e.clips.indices { e.clips[i].file = name(e.clips[i].file) }
    for i in e.music.indices { e.music[i].file = name(e.music[i].file) }
    return e
}
/// me.edit.json -> me
func stem(_ path: String) -> String {
    let n = URL(fileURLWithPath: path).lastPathComponent
    return n.hasSuffix(".edit.json") ? String(n.dropLast(10)) : (n as NSString).deletingPathExtension
}
/// me.edit.json -> me.proposal.json
func proposal(of path: String) -> URL {
    URL(fileURLWithPath: (path.hasSuffix(".edit.json") ? String(path.dropLast(10)) : path) + ".proposal.json")
}

func load(_ path: String) throws -> Edit {
    do {
        var edit = try JSONDecoder().decode(Edit.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        // A name without a folder means: beside the edit.
        func whole(_ f: String) -> String { URL(fileURLWithPath: f, relativeTo: URL(fileURLWithPath: path).deletingLastPathComponent()).standardizedFileURL.path }
        edit.source = whole(edit.source)
        for i in edit.clips.indices { edit.clips[i].file = whole(edit.clips[i].file) }
        return edit
    }
    catch let e as DecodingError { throw Failure("\(path) is not a valid edit: \(e)") }
}

/// Prints in parts that reach Claude whole. What does not fit is named, never dropped in silence.
func printed(_ lines: [(start: Double, text: String)], again: String) {
    var room = 20_000
    for (k, l) in lines.enumerated() {
        room -= l.text.count + 1
        if room < 0, k > 0 { print("\nNOT ALL: \(lines.count - k) lines follow. Read on with: \(again) --from " + String(format: "%.1f", l.start)); return }
        print(l.text)
    }
}
func show(_ edit: Edit, _ path: String, from: Double? = nil, to: Double? = nil) {
    print("\(edit.source)  \(String(format: "%.1f", edit.duration)) s  \(edit.language)")
    print("first-last item, second, sentence. [x 3-4: …] = cut, x = a silence that leaves, (9: sound 0.7s) = a noise without a word.\nA sentence can be cut by its numbers. For the numbers inside it: show … --words 12-20\n")
    printed(edit.lines().filter { $0.end >= from ?? 0 && $0.start <= to ?? .infinity }.map { ($0.start, ($0.from == $0.to ? "\($0.from)" : "\($0.from)-\($0.to)") + String(format: "  %.0fs  ", $0.start) + $0.text) }, again: "show \(path)")
    let bad = edit.problems()
    if !bad.isEmpty { print("\nMistakes:\n- " + bad.joined(separator: "\n- ")) }
}
/// Word by word, only for the place where something is cut.
func showWords(_ edit: Edit, _ range: String) throws {
    let n = range.split(separator: "-").compactMap { Int($0) }
    guard let a = n.first, let b = n.last, n.count <= 2, a <= b else { throw Failure("--words needs numbers such as 12-20") }
    for i in edit.items where a <= i.id && i.id <= b {
        print("\(i.id)\(edit.isCut(i) ? " x" : "")  \(String(format: "%.2f-%.2f", i.start, i.end))  " + (i.kind == .word ? edit.text(i) : i.kind == .quiet ? "(silence)" : "(sound\(i.text.isEmpty ? "" : " " + i.text))"))
    }
}
/// What was asked and decided, beside the video. Only for the person and for Claude in a later chat.
func notes(of path: String) -> URL { URL(fileURLWithPath: (path.hasSuffix(".edit.json") ? String(path.dropLast(10)) : path) + ".notes.md") }
func printNotes(_ path: String) { if let t = try? String(contentsOf: notes(of: path), encoding: .utf8) { print("NOTES\n" + t) } }
func addNote(_ text: String, _ path: String) throws {
    let f = notes(of: path), day = DateFormatter(); day.dateFormat = "yyyy-MM-dd HH:mm"; day.locale = Locale(identifier: "en_US_POSIX")
    let before = (try? String(contentsOf: f, encoding: .utf8)) ?? "# \(stem(path))\n\nWhat was asked and decided for this video. Stays on this Mac, never goes into a repository.\n\n"
    try (before + "- \(day.string(from: Date())) \(text.replacingOccurrences(of: "\n", with: " "))\n").write(to: f, atomically: true, encoding: .utf8)
    print("Wrote \(f.path)")
    var up = f.standardizedFileURL.deletingLastPathComponent()
    while up.path != "/" {
        if FileManager.default.fileExists(atPath: up.appendingPathComponent(".git").path) { print("This folder belongs to a git repository: never add \(f.lastPathComponent) to it."); break }
        up.deleteLastPathComponent()
    }
}

/// Pictures on as many pages as it takes. None is left out because it looks like another one, or dark, or blurred: that is for the one who looks.
func pages(_ footage: Footage, _ times: [(time: Double, name: String)], to base: String, out: String?, parts: [Int], keep source: URL? = nil) async throws {
    let flat = parts.map { footage.seen($0) }.map { $0.width >= $0.height }, mixed = Set(flat).count > 1
    let columns = mixed || flat[0] ? 6 : 10, many = mixed ? 30 : flat[0] ? 42 : 40, count = (times.count + many - 1) / many
    func name(_ n: Int) -> URL {
        let end = n == 0 ? "" : String(n + 1)
        guard let out else { return URL(fileURLWithPath: "\(base)\(end).jpg") }
        return n == 0 ? URL(fileURLWithPath: out) : URL(fileURLWithPath: (out as NSString).deletingPathExtension + end + "." + (out as NSString).pathExtension)
    }
    for n in 0..<count where (source.map { sameFile(name(n), $0) } ?? false) || (out != nil && FileManager.default.fileExists(atPath: name(n).path)) { throw Failure("\(name(n).path) exists already, choose another name with --out") }
    for n in 0..<count {
        try await contactSheet(footage, times: Array(times[(n * many)..<min(times.count, (n + 1) * many)]), to: name(n), columns: columns)
        print(name(n).path)
    }
    // Pages of an earlier, longer look would show what is no longer true.
    var old = count
    while out == nil, FileManager.default.fileExists(atPath: name(old).path) { try FileManager.default.removeItem(at: name(old)); old += 1 }
    print("\(times.count) pictures on \(count) page\(count == 1 ? "" : "s"). Look at every page")
}
/// Moments at even steps. Without a wish: at least half a page for a short clip, and never more than two seconds apart.
func moments(_ a: Double, _ b: Double, every: Double?, least: Double = 0.5) -> [Double] {
    let step = every ?? min(2, max(least, (b - a) / 40)), n = max(1, Int(((b - a) / step).rounded(.up)))
    return (0..<n).map { a + (b - a) * (Double($0) + 0.5) / Double(n) }
}

func check(_ whole: Edit, _ result: URL, folder: URL) async throws -> Bool {
    var whole = whole
    let (planned, spans) = try whole.planned(try await Footage(whole).sound().envelope(), beats: try await musicBeats(whole, folder))
    var edit = planned
    if result.lastPathComponent.contains(".no-music.") { edit.music = []; whole.music = [] }
    let asset = AVURLAsset(url: result, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    let sound = try await readSound(asset)
    var good = true
    func line(_ ok: Bool, _ text: String) { print((ok ? "ok    " : "WRONG ") + text); good = good && ok }
    let wanted = spans.reduce(0) { $0 + $1.out }
    guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw Failure("the result has no picture") }
    let real = try await video.load(.timeRange).duration.seconds
    line(abs(real - wanted) < 0.04, String(format: "length %.2f s, planned %.2f s", real, wanted))
    let broken = brokenWords(edit, spans)
    line(broken.isEmpty, "\(broken.count) words cut in half by the plan")
    let level = sound.loudness() ?? -99
    let kept = edit.items.filter { $0.kind == .word && !edit.isCut($0) }
    // Wind and steps alone are not pulled up to the loudness of a voice.
    line(abs(level - edit.settings.loudness) <= 1.5 || (kept.isEmpty && edit.music.isEmpty && level < edit.settings.loudness), String(format: "loudness %.1f LUFS, asked %.1f", level, edit.settings.loudness))
    line(sound.peak <= -0.5, String(format: "highest peak %.1f dBFS", sound.peak))
    let art = CaptionArt(edit.settings, language: edit.language)
    let small = captions(edit, spans).filter { art.fit($0.words.map(\.text)).size < 0.6 * edit.settings.captionSize * edit.settings.unit }
    line(small.isEmpty, "\(small.count) captions too long for the picture")
    for c in credits(edit, folder) { print("name   \(c)") }
    // Listen to the result again: the recogniser should hear what the edit kept.
    for t in whole.twice(spans) { print("note   \(t)") }
    if kept.isEmpty { return good }
    let heard = try await recognise(sound, language: edit.language).map(\.text)
    let (rate, wrong, lost) = wordErrors(expected: kept.map(\.text), heard: heard, language: edit.language)
    // The recogniser never hears a talk twice the same way. Damage would show up beside the cuts.
    var beside: Set<Int> = []
    for s in spans {
        if let i = kept.firstIndex(where: { $0.end > s.start + 0.02 }) { beside.insert(i) }
        if let i = kept.lastIndex(where: { $0.start < s.end - 0.02 }) { beside.insert(i) }
    }
    // In a reel of a few words, five heard another way are already a third. That alone is no damage.
    let allowed = min(0.5, max(0.2, 6 / Double(max(1, kept.count))))
    line(rate <= allowed, String(format: "heard again: %.1f%% of the words differ. Beside cuts %d of %d, elsewhere %d of %d",
                              rate * 100, beside.intersection(lost).count, beside.count, lost.subtracting(beside).count, kept.count - beside.count))
    if !wrong.isEmpty { print("      " + wrong.prefix(20).joined(separator: "  ")) }
    return good
}

func lasting(_ style: Style) throws {
    try FileManager.default.createDirectory(at: styleFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    try save(style, styleFile)
    // A skill written earlier keeps up by itself.
    if ProcessInfo.processInfo.environment["EDITLIKEME_STYLE"] == nil, FileManager.default.fileExists(atPath: ownSkill.path) { try writeSkill(style, ownSkill) }
}
let ownSkill = URL(fileURLWithPath: NSHomeDirectory() + "/.claude/skills/my-video-style")
/// Everything known about the person, with rules an older version kept in a file of its own.
func told(_ style: Style) -> String {
    let old = (try? String(contentsOf: styleFile.deletingLastPathComponent().appendingPathComponent("rules.md"), encoding: .utf8)) ?? ""
    return style.summary() + (old.isEmpty ? "" : "\n\nTheir rules from before:\n" + old)
}

/// The style as a skill of its own, which can be read, changed, moved to another Mac or given away.
func writeSkill(_ style: Style, _ folder: URL) throws {
    let page = folder.appendingPathComponent("SKILL.md"), mark = "<!-- written by editlikeme -->"
    if let there = try? String(contentsOf: page, encoding: .utf8), !there.contains(mark), !there.contains("<!-- written by talk2reel -->") { throw Failure("\(page.path) is not from editlikeme, choose another folder with --out") }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try """
    ---
    name: \(folder.lastPathComponent)
    description: The user's own video style, learned from their videos, words and corrections. Use together with editlikeme whenever a video of theirs is edited, cut, captioned or made into a Reel, Short or TikTok.
    ---
    \(mark)

    # How this person's videos look

    Edit with the editlikeme skill and follow this page. Where it says nothing, decide yourself. On another Mac, copy `style.json` from this folder to `~/.editlikeme/style.json` first, if there is none yet.

    ```
    \(told(style))
    ```
    """.write(to: page, atomically: true, encoding: .utf8)
    try save(style, folder.appendingPathComponent("style.json"))
}

let draft = CommandLine.arguments.contains("--draft"), silent = CommandLine.arguments.contains("--silences"), mute = CommandLine.arguments.contains("--no-words"), bare = CommandLine.arguments.contains("--no-music")
var words = CommandLine.arguments.dropFirst().filter { !["--draft", "--silences", "--no-words", "--no-music"].contains($0) }
func option(_ name: String) -> String? {
    guard let i = words.firstIndex(of: name), i + 1 < words.count else { return nil }
    let v = words[i + 1]; words.removeSubrange(i...(i + 1)); return v
}
func path(_ i: Int) throws -> String {
    guard words.count > i else { throw Failure(help) }
    return words[i]
}
do {
    let form = try option("--shape").map { n in
        guard let s = Shape(rawValue: n) else { throw Failure("\"\(n)\" is not one of " + Shape.allCases.map(\.rawValue).joined(separator: ", ")) }
        return s
    }
    let language = option("--language") ?? "tr-TR", out = option("--out"), begin = option("--from").flatMap(Double.init), stop = option("--to").flatMap(Double.init), tune = option("--music"), clip = option("--clip").flatMap(Int.init), every = option("--every").flatMap(Double.init), inside = option("--words")
    if let every, every <= 0 { throw Failure("--every needs seconds above 0") }
    func folder(_ p: String) -> URL { URL(fileURLWithPath: p).standardizedFileURL.deletingLastPathComponent() }
    func video(_ i: Int) throws -> URL {
        let url = URL(fileURLWithPath: try path(i)).standardizedFileURL
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure("cannot find \(url.path)") }
        return url
    }
    switch words.first {
    case "transcribe":
        let url = URL(fileURLWithPath: try path(1)).standardizedFileURL
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure("cannot find \(url.path)") }
        let target = out ?? url.deletingPathExtension().path + ".edit.json"
        if FileManager.default.fileExists(atPath: target) { throw Failure("\(target) exists already. To go on with it: change \(target). To begin again, rename it or choose another name with --out") }
        let style = try loadStyle()
        let footage = try await Footage(url)
        var edit = try await transcribe(footage, source: url.path, language: language)
        let size = footage.seen(0)
        let chosen = form.map { ($0, "asked for") } ?? style.shape(width: abs(size.width), height: abs(size.height), seconds: edit.duration)
        style.apply(to: &edit, chosen.0)
        if let p = await palette(footage) { style.colour(&edit.settings, from: p) }
        try save(short(edit, beside: target), URL(fileURLWithPath: target))
        note("Wrote \(target)"); print("SHAPE \(chosen.0.rawValue), because \(chosen.1)\n\nSTYLE OF THE PERSON\n" + told(style) + "\n\nTRANSCRIPT"); show(edit, target)
        let quiet = edit.items.filter { $0.kind == .quiet }
        if !quiet.isEmpty { print("\n\(quiet.count) silences, \(quiet.filter { !edit.isCut($0) }.count) of them stay for now because of the picture. See them all before you decide: look \(target) --silences") }
    case "gather":
        _ = try path(1)
        let files = try await recorded(Array(words.dropFirst())), home = files.first?.url.deletingLastPathComponent() ?? URL(fileURLWithPath: ".")
        let target = out ?? home.appendingPathComponent((files.count == 1 ? files[0].url.deletingPathExtension() : home).lastPathComponent + ".edit.json").path
        if FileManager.default.fileExists(atPath: target) { throw Failure("\(target) exists already. To go on with it: change \(target). To begin again, rename it or choose another name with --out") }
        let style = try loadStyle()
        var (edit, footage) = try await gather(files, listen: !mute, language: language)
        // What was mostly held upright was meant to be upright.
        let lying = footage.parts.filter { let s = $0.size.applying($0.turn); return abs(s.width) > abs(s.height) }.reduce(0) { $0 + $1.length }, flat = 2 * lying > footage.length
        let chosen = form.map { ($0, "asked for") } ?? style.shape(width: flat ? 16 : 9, height: flat ? 9 : 16, seconds: footage.length)
        style.apply(to: &edit, chosen.0)
        if let p = await palette(footage) { style.colour(&edit.settings, from: p) }
        var beats: Beats?
        if let tune {
            let url = URL(fileURLWithPath: (tune as NSString).expandingTildeInPath).standardizedFileURL, song = try await readMusic(url)
            edit.music = [Music(file: url.path)]; beats = song.beats()
            // Recorded while this song was playing? Then every clip knows its place in it.
            for i in edit.clips.indices where footage.parts[i].heard {
                if let p = try await readSound(footage.parts[i].asset).place(in: song), p.sure > 0.2 { edit.clips[i].offset = (p.offset * 1000).rounded() / 1000 }
            }
        }
        try save(short(edit, beside: target), URL(fileURLWithPath: target))
        note("Wrote \(target)"); print("SHAPE \(chosen.0.rawValue), because \(chosen.1)\n\nSTYLE OF THE PERSON\n" + told(style) + "\n")
        try await survey(edit, footage, files)
        if let beats { print(""); hear(beats) }
        print("\nSee them before you choose: look \(target). Then write `takes`.")
    case "beats": hear(try await readMusic(try video(1)).beats())
    case "show":
        let edit = try load(try path(1))
        if let inside { try showWords(edit, inside) } else { show(edit, try path(1), from: begin, to: stop) }
    case "text":
        let p = try path(1), whole = try load(p)
        if whole.takes.isEmpty { print(whole.reading().joined(separator: "\n")) } else {
            let (edit, spans) = try whole.planned(try await Footage(whole).sound().envelope(), beats: try await musicBeats(whole, folder(p)))
            print(edit.reading(spans).joined(separator: "\n"))
        }
    case "change":
        let p = try path(1)
        // Read as it stands in the file, so names without a folder stay so.
        let edit: Edit
        do { edit = try JSONDecoder().decode(Edit.self, from: Data(contentsOf: URL(fileURLWithPath: p))) } catch let e as DecodingError { throw Failure("\(p) is not a valid edit: \(e)") }
        if words.count == 2 { printNotes(p); print(edit.decisions().joined(separator: "\n")); break }
        var lines = [words.dropFirst(2).joined(separator: " ")]
        if lines == ["-"] { lines = []; while let l = readLine() { lines.append(l) } }
        let new = try edit.changed(lines)
        try save(new, URL(fileURLWithPath: p))
        let words = new.items.filter { $0.kind == .word }, left = words.filter { !new.isCut($0) }
        print("Changed. \(new.cuts.count) cuts, \(new.keeps.count) keeps, \(new.takes.count) takes, \(new.shots.count) shots, \(new.transitions.count) transitions, \(new.zooms.count) zooms, \(new.music.count) music" + (new.takes.isEmpty && !words.isEmpty ? ". \(left.count) of \(words.count) words stay" : ""))
    case "note": try addNote(words.dropFirst(2).joined(separator: " "), try path(1))
    case "account":
        let home = styleFile.deletingLastPathComponent(), (to, files) = try packAccount(home)
        print("Packed \(files.joined(separator: ", ")) in \(to.path)\nNothing was sent. It holds their rules, habits and some sentences they cut or put back. Save this folder to the person's own Claude account with the SavePlugin tool, or let them upload it at claude.ai/customize/plugins. Never put it into a repository.")
    case "render":
        let p = try path(1), edit = try load(p)
        // Beside the recording, called like the edit: several videos can come out of one recording.
        let name = folder(edit.source).appendingPathComponent(stem(p)).path + (draft ? ".draft.mp4" : (edit.settings.shape == .wide ? ".youtube" : ".reel") + (bare ? ".no-music.mp4" : ".mp4"))
        try await render(edit, to: URL(fileURLWithPath: out ?? name), replace: out == nil, folder: folder(p), draft: draft, mute: bare)
        for c in credits(edit, folder(p)) { print("Name in the post: \(c)") }
        // The first full render is what the person sees first. What changes afterwards is what can be learned.
        if !draft, !bare, !FileManager.default.fileExists(atPath: proposal(of: p).path) { try save(edit, proposal(of: p)) }
    case "learn":
        let p = try path(1), first = proposal(of: p)
        guard FileManager.default.fileExists(atPath: first.path) else { throw Failure("there is no \(first.lastPathComponent): it is written by the first render") }
        var style = try loadStyle()
        do { style.learn(try Lesson(proposal: try load(first.path), final: try load(p), name: stem(p))) }
        catch is Lesson.NotTheSame { throw Failure("\(first.lastPathComponent) belongs to another transcript of this video") }
        try lasting(style)
        // Pages that were written for this person and stayed in the video become theirs, for the next one.
        let final = try load(p)
        for s in final.shots where s.file.hasSuffix(".html") {
            guard let page = try? locate(s.file, folder(p)) else { continue }
            let kept = ownGraphics.appendingPathComponent(page.lastPathComponent)
            if sameFile(page, kept) { continue }
            try FileManager.default.createDirectory(at: ownGraphics, withIntermediateDirectories: true)
            if let kit = graphicsFolder()?.appendingPathComponent("kit.js"), !FileManager.default.fileExists(atPath: ownGraphics.appendingPathComponent("kit.js").path) { try FileManager.default.copyItem(at: kit, to: ownGraphics.appendingPathComponent("kit.js")) }
            try Data(contentsOf: page).write(to: kept, options: .atomic)
            note("Kept as one of their own graphics: \(page.deletingPathExtension().lastPathComponent)")
        }
        print(style.summary())
    case "version":
        let p = try path(1), edit = try load(p), style = try loadStyle(), part = begin != nil || stop != nil
        if part, !edit.takes.isEmpty { throw Failure("this edit is made of takes: copy it without --from and --to, then leave only the takes you want") }
        let ids = edit.items.map(\.id), a = begin.map(Int.init), b = stop.map(Int.init)
        for x in [a, b].compactMap({ $0 }) where !ids.contains(x) { throw Failure("there is no item \(x), --from and --to are numbers from the transcript") }
        if let a, let b, a > b { throw Failure("--from \(a) lies behind --to \(b)") }
        // A moment out of a video for YouTube is a reel, if nothing else is said.
        let to = form ?? (part ? .vertical : edit.settings.shape == .wide ? .vertical : .wide)
        let base = String(p.dropLast(p.hasSuffix(".edit.json") ? 10 : 5)), files = FileManager.default
        var target = out ?? base + ".\(to.rawValue).edit.json"
        if out == nil, part { target = (1...999).lazy.map { base + ".\($0).edit.json" }.first { !files.fileExists(atPath: $0) }! }
        if files.fileExists(atPath: target) { throw Failure("\(target) exists already. Rename it or choose another name with --out") }
        var new = edit.version(to, from: a, to: b, style: style)
        let bad = new.problems()
        if !bad.isEmpty { throw Failure("this does not make a video:\n- " + bad.joined(separator: "\n- ")) }
        new = short(new, beside: target)
        try save(new, URL(fileURLWithPath: target))
        print("Wrote \(target), \(to.rawValue)")
    case "say":
        var style = try loadStyle(), set: [String: String] = [:]
        for w in words.dropFirst(2) {
            guard let i = w.firstIndex(of: "=") else { throw Failure("\"\(w)\" must look like setting=value. Put the sentence in quotes") }
            set[String(w[..<i])] = String(w[w.index(after: i)...])
        }
        try style.learn(Rule(try path(1), set: set, shape: form)); try lasting(style)
        print(style.summary())
    case "study":
        let e = try await study(try video(1), language: language)
        var style = try loadStyle()
        style.learn(e); try lasting(style)
        print(style.summary())
    case "forget":
        var style = try loadStyle()
        let what = try path(1)
        if what == "all" { style = Style() }
        else if let n = Int(what), style.rules.indices.contains(n - 1) { style.rules.remove(at: n - 1) }
        else if style.examples.contains(where: { $0.name == what }) { style.examples.removeAll { $0.name == what } }
        else { throw Failure("nothing is called \(what). See: editlikeme style") }
        try lasting(style)
        print(style.summary())
    case "skill":
        let target = out.map { URL(fileURLWithPath: $0).standardizedFileURL } ?? ownSkill
        try writeSkill(try loadStyle(), target)
        print("Wrote \(target.path)")
    case "sentences":
        let edit = try load(try path(1))
        let sound = try await Footage(edit).sound()
        let all = sentences(edit, sound.envelope()), usual = all.map(\.pace).sorted().dropFirst(all.count / 2).first ?? 1
        print("items    time  long  dB    words/s")
        for s in all {
            let marks = [s.level > 2 ? "louder" : s.level < -3 ? "quieter" : "", s.pace > 1.3 * usual ? "faster" : s.pace < 0.7 * usual ? "slower" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
            print(String(format: "%d-%d  %.1f  %.1fs  %+.1f  %.1f  ", s.from, s.to, s.start, s.end - s.start, s.level, s.pace) + (marks.isEmpty ? "" : "<\(marks)> ") + s.text)
        }
    case "look":
        let p = try path(1)
        var times: [(time: Double, name: String)] = [], url = try video(1), base = url.deletingPathExtension().path
        let footage = p.hasSuffix(".json") ? try await Footage(try load(p)) : try await Footage(url)
        if p.hasSuffix(".json") {
            let edit = try load(p)
            url = URL(fileURLWithPath: edit.source); base = String(p.dropLast(p.hasSuffix(".edit.json") ? 10 : 5))
            if silent {
                let quiet = edit.items.filter { $0.kind == .quiet && $0.end >= begin ?? 0 && $0.start <= stop ?? .infinity }
                if quiet.isEmpty { print("no silence of a second or more"); break }
                // Every one is shown, on as many pages as it takes: a moment that is left out here would be lost unseen.
                var all: [(time: Double, name: String)] = []
                for q in quiet {
                    for x in [0.15, 0.5, 0.85] {
                        let t = q.start + x * (q.end - q.start)
                        all.append((t, "[\(q.id)]" + (edit.isCut(q) ? "x " : " ") + String(format: "%.1f", t)))
                    }
                }
                try await pages(footage, all, to: base + ".silences", out: out, parts: [0])
                break
            }
            if !edit.clips.isEmpty {
                var all: [(time: Double, name: String)] = [], used: [Int] = []
                for (i, r) in edit.clips.enumerated() where clip == nil || clip == i + 1 {
                    let a = clip == nil ? 0 : min(begin ?? 0, r.length), b = clip == nil ? r.length : min(stop ?? r.length, r.length)
                    used.append(i)
                    if r.photo { all.append((r.start + 5, "[\(i + 1)] photo")); continue }
                    for t in moments(a, b, every: every, least: clip == nil ? 1 : 0.25) { all.append((r.start + t, "[\(i + 1)] " + String(format: "%.1f", t))) }
                }
                if all.isEmpty { throw Failure("there is no clip \(clip ?? 0)") }
                try await pages(footage, all, to: base + ".clips", out: out, parts: used)
                break
            }
            let lines = edit.lines()
            times = moments(begin ?? 0, min(stop ?? footage.length, footage.length), every: every).map { t in (t, (lines.last { $0.start <= t }.map { "[\($0.from)] " } ?? "") + String(format: "%.1f", t)) }
        } else {
            times = moments(begin ?? 0, min(stop ?? footage.length, footage.length), every: every, least: 0.25).map { ($0, String(format: "%.1f", $0)) }
        }
        try await pages(footage, times, to: base + ".look", out: out, parts: [0], keep: url)
    case "graphics":
        guard let g = graphicsFolder() else { throw Failure("the folder graphics is missing beside the tool") }
        for (title, place) in [("THEIR OWN, use these first", ownGraphics), ("FOR EVERYBODY, only for a plain number or list", g)] {
            let pages = ((try? FileManager.default.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "html" }.sorted { $0.path < $1.path }
            if pages.isEmpty { continue }
            print(title)
            for f in pages {
                let first = (try? String(contentsOf: f, encoding: .utf8))?.split(separator: "\n").first.map(String.init) ?? ""
                let about = first.hasPrefix("<!--") ? first.replacingOccurrences(of: "<!-- ", with: "").replacingOccurrences(of: " -->", with: "") : ""
                print("  \(f.deletingPathExtension().lastPathComponent): \(about)")
            }
        }
        print("\nOne of your own: any .html page beside the edit. Copy from \(g.path)")
    case "find":
        let kind = try path(1), query = words.dropFirst(2).joined(separator: " ")
        guard ["picture", "music"].contains(kind), !query.isEmpty else { throw Failure("editlikeme find picture|music <words>") }
        try await find(query, music: kind == "music")
    case "get": try await get(try path(1), for: try path(2))
    case "style": print(told(try loadStyle()))
    case "check":
        if !(try await check(try load(try path(1)), URL(fileURLWithPath: try path(2)), folder: folder(try path(1)))) { exit(1) }
    case "spans":
        let edit = try load(try path(1))
        for s in try edit.planned(try await Footage(edit).sound().envelope(), beats: try await musicBeats(edit, folder(try path(1)))).spans {
            print(String(format: "%.4f %.4f", s.start, s.end) + (s.take.map { String(format: "  take %d, %.2f s in the result", $0, s.out) } ?? ""))
        }
    case "languages":
        print(await DictationTranscriber.supportedLocales.map { $0.identifier(.bcp47) }.sorted().joined(separator: "\n"))
    default: print(help)
    }
    try? FileManager.default.removeItem(at: Photos.desk)
} catch { try? FileManager.default.removeItem(at: Photos.desk); note("editlikeme: \(error)"); exit(1) }
