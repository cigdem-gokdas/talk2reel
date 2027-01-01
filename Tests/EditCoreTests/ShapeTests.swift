import Foundation
import Testing
@testable import EditCore

/// Forty long words, one every ten seconds.
private func talk() -> Edit {
    var e = Edit(source: "/tmp/me.mov", language: "tr-TR", duration: 400, items: (0..<40).map { Item(id: $0 + 1, kind: .word, text: "k\($0 + 1)", start: Double($0) * 10 + 1, end: Double($0) * 10 + 9.9) })
    e.settings = Settings(.wide)
    return e
}
private let quiet = Envelope([Double](repeating: -90, count: 40_000))

@Test func eachShapeLearnsItsOwnCaptions() throws {
    var s = Style()
    s.learn(Example(name: "yt.mp4", set: ["width": "1920", "height": "1080", "captions": "false", "maxPause": "0.50"], facts: []))
    #expect(!s.start(.wide).captions && s.start(.vertical).captions, "no captions on YouTube says nothing about reels")
    #expect(s.start(.vertical).maxPause == 0.5, "the pace is the person's, until a reel of theirs is known")
    s.learn(Example(name: "reel.mp4", set: ["width": "1080", "height": "1920", "maxPause": "0.20"], facts: []))
    #expect(s.start(.vertical).maxPause == 0.2 && s.start(.wide).maxPause == 0.5)
    try s.learn(Rule("big captions in reels", set: ["captionSize": "100"], shape: .vertical))
    #expect(s.start(.vertical).captionSize == 100 && s.start(.wide).captionSize == 54)
    #expect(s.start(.wide).width == 1920 && s.start(.vertical).height == 1920)
    #expect(s.summary().contains("only vertical videos") && s.summary().contains("a new wide video starts with"))
    let again = try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(s))
    #expect(again == s)
}

@Test func habitsOfOneShapeStayThere() throws {
    var s = Style()
    for n in ["a", "b"] {
        var first = talk(); first.source = "/tmp/\(n).mov"; var last = first; last.settings.captionWords = 5; last.settings.maxPause = 0.6
        s.learn(try Lesson(proposal: first, final: last))
    }
    #expect(s.start(.wide).captionWords == 5 && s.start(.vertical).captionWords == 4)
    #expect(s.start(.vertical).maxPause == 0.6)
}

@Test func theShapeIsChosenWithoutAsking() throws {
    var s = Style()
    #expect(s.shape(width: 1920, height: 1080, seconds: 1200).shape == .wide)
    #expect(s.shape(width: 1920, height: 1080, seconds: 50).shape == .vertical)
    #expect(s.shape(width: 1080, height: 1920, seconds: 1200).shape == .vertical, "an upright recording stays upright")
    s.learn(Example(name: "yt", set: ["width": "1920", "height": "1080"], facts: []))
    #expect(s.shape(width: 1920, height: 1080, seconds: 50).shape == .wide)
    s.learn(Example(name: "reel", set: ["width": "1080", "height": "1920"], facts: []))
    #expect(s.shape == nil, "they make both")
    try s.learn(Rule("always square", set: ["width": "1080", "height": "1080"]))
    #expect(s.shape == .square)
}

@Test func aReelComesOutOfALongVideo() throws {
    var e = talk()
    e.cuts = [Cut(from: 3, to: 12, why: "off topic"), Cut(from: 15, to: 15, why: "um"), Cut(from: 30, to: 31, why: "um")]
    e.fixes = ["14": "Wikimedya"]; e.settings.maxPause = 0.6; e.settings.look = "warm"; e.settings.captions = false
    e.shots = [Shot(from: 13, to: 14, file: "number", place: "card"), Shot(from: 25, to: 26, file: "a.jpg")]
    e.transitions = [Transition(before: 11, kind: "whip"), Transition(before: 16, kind: "dip")]
    e.chapters = [Chapter(before: 1, title: "x")]
    let r = e.version(.vertical, from: 11, to: 20, style: Style())
    #expect(r.problems() == [])
    #expect(r.items.filter { !r.isCut($0) }.map(\.id) == [13, 14, 16, 17, 18, 19, 20])
    #expect(r.cuts.map(\.why) == ["moment", "off topic", "um", "moment"])
    #expect(r.shots.map(\.from) == [13] && r.transitions.map(\.before) == [16] && r.fixes == e.fixes && r.chapters.isEmpty)
    #expect(r.settings.shape == .vertical && r.settings.captionSize == 82 && r.settings.captions, "the captions of a reel")
    #expect(r.settings.maxPause == 0.6 && r.settings.look == "warm", "what was chosen for this recording goes along")
    let whole = e.version(.vertical, from: nil, to: nil, style: Style())
    #expect(whole.cuts == e.cuts && whole.shots == e.shots)
    // Two reels of one recording are two lessons.
    #expect(try Lesson(proposal: r, final: r, name: "me.1").id != Lesson(proposal: r, final: r, name: "me.2").id)
}

@Test func chaptersHaveTheTimesOfTheResult() {
    var e = talk()
    e.cuts = [Cut(from: 11, to: 14, why: "off topic")]
    e.chapters = [Chapter(before: 1, title: "Giriş"), Chapter(before: 11, title: "Neden"), Chapter(before: 25, title: "Son")]
    let spans = keepSpans(e, quiet)
    // Every word is 8.9 s long and keeps 0.35 s of silence: ten words are 92.5 s, twenty 185 s.
    let list = e.chapterList(spans)
    #expect(list.count == 3 && list[0] == "0:00 Giriş" && list[1].hasPrefix("1:32") && list[2].hasPrefix("3:0"), "\(list)")
    #expect(e.chapterProblems(spans) == [])
    e.items[0] = Item(id: 1, kind: .sound, text: "", start: 1, end: 9.9); e.chapters[0].before = 2
    #expect(e.chapterList(spans)[0] == "0:00 Giriş", "a noise before the first word")
    e.chapters[2].before = 16
    #expect(e.chapterProblems(spans).count == 1)
    e.chapters = [Chapter(before: 99, title: "x")]
    #expect(e.problems().contains { $0.contains("chapter") })
}

@Test func musicUnderMusicIsMeasuredAgainstTheVoice() {
    func tone(_ f: Double, _ a: Float, _ s: Int) -> Sound { Sound((0..<(s * Sound.rate)).flatMap { i -> [Float] in let v = a * Float(sin(2 * .pi * f * Double(i) / Double(Sound.rate))); return [v, v] }) }
    let voice = tone(300, 0.2, 6), tune = tone(900, 0.3, 3)
    var one = voice, two = voice
    let level = voice.loudness()
    one.add(tune, Music(file: "x"), in: Span(0, 6), speech: [Span(0, 6)])
    two.add(tune, Music(file: "x"), in: Span(0, 6), speech: [Span(0, 6)], voice: level)
    #expect(one.samples == two.samples)
}

@Test func captionsAreTheirChoiceAndAreLearned() throws {
    func corrected(_ name: String, _ shape: Shape, _ on: Bool, _ s: inout Style) throws {
        var first = talk(); first.source = "/tmp/\(name).mov"; first.settings = s.start(shape); var last = first; last.settings.captions = on
        s.learn(try Lesson(proposal: first, final: last))
    }
    var s = Style()
    #expect(s.start(.vertical).captions && s.start(.wide).captions, "nothing is known yet")
    try corrected("a", .wide, false, &s)
    #expect(s.start(.wide).captions, "once is a mood")
    try corrected("b", .wide, false, &s)
    #expect(!s.start(.wide).captions && s.start(.vertical).captions, "twice is a habit, on YouTube only")
    // And back again, when their taste changes.
    try corrected("c", .wide, true, &s); try corrected("d", .wide, true, &s)
    #expect(s.start(.wide).captions)
    try s.learn(Rule("hiç altyazı istemem", set: ["captions": "false"]))
    #expect(!s.start(.wide).captions && !s.start(.vertical).captions, "said: at once and everywhere")
}

@Test func coloursOfTheRoomAreNoHabit() throws {
    var s = Style()
    for n in ["a", "b"] { var e = talk(); e.source = "/tmp/\(n).mov"; e.settings.accent = "#55B2E7"; s.learn(try Lesson(proposal: e, final: e)) }
    #expect(s.decided(.wide).isEmpty, "nobody chose them")
    for n in ["c", "d"] { var e = talk(); e.source = "/tmp/\(n).mov"; var f = e; f.settings.accent = "#CC2222"; e.settings.accent = "#55B2E7"; s.learn(try Lesson(proposal: e, final: f)) }
    #expect(s.decided(.wide).map(\.name) == ["accent"] && s.start(.vertical).accent == "#CC2222")
}
