import Foundation
import Testing
@testable import EditCore

private func video(_ n: Int, _ texts: [String]) -> Edit {
    edit(texts.enumerated().map { word($0.offset + 1, $0.element, Double($0.offset), Double($0.offset) + 0.8) }, length: Double(texts.count + n))
}
private func lesson(_ n: Int, _ change: (inout Edit) -> Void) throws -> Lesson {
    var p = video(n, ["merhaba", "vikimedya,", "bugün", "şey", "yani", "çay"])
    p.cuts = [Cut(from: 4, to: 5, why: "filler")]
    var f = p; change(&f)
    return try Lesson(proposal: p, final: f)
}

@Test func onceIsAMoodTwiceIsAHabit() throws {
    var s = Style()
    s.learn(try lesson(1) { $0.settings.captionWords = 2; $0.settings.fps = 60 })
    #expect(s.start() == Settings())
    s.learn(try lesson(2) { $0.settings.captionWords = 2; $0.settings.fps = 60 })
    #expect(s.start().captionWords == 2 && s.start().fps == 30)
    s.learn(try lesson(3) { $0.settings.captionWords = 6 })   // one exception does not undo the habit
    #expect(s.start().captionWords == 2)
    s.learn(try lesson(4) { $0.settings.captionWords = 6 })
    #expect(s.start().captionWords == 6)
}

@Test func cutsThatArePutBackAreCounted() throws {
    let l = try lesson(1) { $0.cuts = [Cut(from: 1, to: 1, why: "mine")] }
    #expect(l.reasons == ["filler": [1, 0]] && l.restored == ["şey yani"] && l.removed == ["merhaba"])
    let k = try lesson(1) { _ in }
    #expect(k.reasons == ["filler": [1, 1]] && k.restored.isEmpty && k.removed.isEmpty)
}

@Test func spellingsComeBackWithTheirPunctuation() throws {
    var s = Style()
    for n in 1...2 { s.learn(try lesson(n) { $0.fixes["2"] = "Wikimedia" }) }
    var e = video(9, ["Vikimedya.", "çay"])
    s.apply(to: &e)
    #expect(e.fixes == ["1": "Wikimedia."])
    s.learn(try lesson(3) { $0.fixes["2"] = "Vikimedya" })
    #expect(s.spellings().isEmpty, "two spellings for one word: no rule")
}

@Test func theSameVideoTeachesOnce() throws {
    var s = Style()
    for _ in 1...3 { s.learn(try lesson(1) { $0.settings.zoom = 1.2 }) }
    #expect(s.lessons.count == 1 && s.start().zoom == 1.06)
    var other = video(1, ["a"]); other.settings.zoom = 1
    #expect(throws: Lesson.NotTheSame.self) { try Lesson(proposal: video(1, ["b"]), final: other) }
}

private func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: n * 86_400) }

@Test func wordsCountAtOnceAndBeatAnExample() throws {
    var s = Style()
    s.learn(Example(name: "old.mp4", set: ["captions": "true", "maxPause": "0.20"], facts: [], date: day(5)))
    #expect(s.start().maxPause == 0.2 && s.start().captions)
    try s.learn(Rule("no captions please", set: ["captions": "false"], date: day(1)))
    #expect(!s.start().captions && s.start().maxPause == 0.2, "said beats shown, whatever came first")
    #expect(throws: Style.Wrong.self) { try s.learn(Rule("x", set: ["captoins": "false"])) }
    #expect(throws: Style.Wrong.self) { try s.learn(Rule("x", set: ["zoom": "big"])) }
    #expect(throws: Style.Wrong.self) { try s.learn(Rule("x", set: ["zoom": "40"])) }
    #expect(s.rules.count == 1)
}

@Test func laterCorrectionsChangeARuleEarlierOnesDoNot() throws {
    func lesson(_ n: Int, _ words: Int) throws -> Lesson {
        let p = video(n, ["a", "b", "c"]); var f = p; f.settings.captionWords = words
        return try Lesson(proposal: p, final: f, date: day(Double(n)))
    }
    var s = Style()
    s.learn(try lesson(1, 2)); s.learn(try lesson(2, 2))
    try s.learn(Rule("six words", set: ["captionWords": "6"], date: day(3)))
    #expect(s.start().captionWords == 6)
    s.learn(try lesson(4, 3)); #expect(s.start().captionWords == 6)
    s.learn(try lesson(5, 3)); #expect(s.start().captionWords == 3)
}

@Test func tasteForThingsThatAreAdded() throws {
    var s = Style()
    for n in 1...2 {
        var p = video(n, ["a", "b", "c", "d"]), f = p
        p.transitions = [2, 3].map { Transition(before: $0, kind: "flash") }; p.shots = [Shot(from: 1, to: 2, file: "number", place: "card")]
        f.shots = p.shots; f.music = [Music(file: "m.mp3")]
        s.learn(try Lesson(proposal: p, final: f))
    }
    let t = Dictionary(uniqueKeysWithValues: s.taste().map { ($0.kind, $0) })
    #expect(t["transition flash"]!.verdict.contains("stop") && t["music"]!.verdict.contains("without being told") && t["graphic number, card"]!.verdict.contains("keep"))
    let back = try JSONDecoder().decode(Style.self, from: JSONEncoder().encode(s))
    #expect(back == s)
}

@Test func stylesOfTheFirstVersionStillOpen() throws {
    let old = #"{"lessons":[{"id":"a","reasons":{"um":[2,2]},"removed":[],"restored":[],"spellings":{},"settings":{"captionWords":2}},{"id":"b","reasons":{},"removed":[],"restored":[],"spellings":{},"settings":{"captionWords":2}}]}"#
    #expect(try JSONDecoder().decode(Style.self, from: Data(old.utf8)).start().captionWords == 2)
}

@Test func coloursComeFromTheRecordingUntilThePersonDecides() throws {
    func bright(_ hex: String) -> Double {
        let v = Int(hex.dropFirst(), radix: 16)!, c = [v >> 16 & 255, v >> 8 & 255, v & 255].map { x -> Double in let s = Double(x) / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }
    func contrast(_ a: String, _ b: String) -> Double { (max(bright(a), bright(b)) + 0.05) / (min(bright(a), bright(b)) + 0.05) }
    let wall = (0.85, 0.85, 0.83), skin = (0.80, 0.58, 0.45), green = (0.20, 0.55, 0.35), night = (0.05, 0.05, 0.07), blue = (0.15, 0.30, 0.75)
    func room(_ parts: [((Double, Double, Double), Int)]) -> Palette { Palette(parts.flatMap { Array(repeating: $0.0, count: $0.1) })! }
    let day = room([(wall, 600), (skin, 300), (green, 60)]), dark = room([(night, 700), (skin, 200), (blue, 60)]), grey = room([(wall, 900)])
    for p in [day, dark, grey] { #expect(contrast(p.paper, p.ink) > 9 && contrast(p.active, "#000000") > 9, "\(p)") }
    #expect(bright(day.paper) > 0.7 && bright(dark.paper) < 0.05, "a dark video gets dark pages")
    func hue(_ h: String) -> Double { let v = Int(h.dropFirst(), radix: 16)!; return Palette.hsl(Double(v >> 16 & 255) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255).0 }
    #expect(abs(hue(day.accent) - 146) < 12 && abs(hue(dark.accent) - 225) < 12, "the shirt, not the skin")
    let stage = room([(wall, 300), ((0.55, 0.45, 0.90), 300), (skin, 300), ((0.92, 0.84, 0.05), 20)])
    #expect(abs(hue(stage.accent) - 54) < 12, "the yellow microphone, not the violet screen behind it")
    #expect(grey.active == "#FFFFFF", "no colour in the room, none is invented")
    var s = Style()
    try s.learn(Rule("my red", set: ["accent": "#CC2222"]))
    var e = s.start(); s.colour(&e, from: day)
    #expect(e.accent == "#CC2222" && e.paper == day.paper && e.captionActive == day.active)
}

@Test func aMontageTeachesItsPace() throws {
    var first = Edit(source: "/t/a.mov", language: "tr-TR", duration: 30, items: [])
    first.clips = [Recording(file: "/t/a.mov", start: 0, length: 20), Recording(file: "/t/b.jpg", start: 21, length: 8)]
    func take(_ clip: Int, _ from: Double, _ beats: Int, _ why: String) -> Take { var t = Take(clip: clip, from: from, beats: beats); t.why = why; return t }
    first.takes = [take(1, 0, 4, "sea"), take(1, 5, 4, "feet"), take(2, 0, 4, "ticket")]
    var last = first; last.takes = [take(1, 0, 2, "sea"), take(2, 0, 2, "ticket"), take(1, 9, 2, "dog")]; last.takes[0].push = 1.1
    let l = try Lesson(proposal: first, final: last)
    #expect(l.beats == 2 && l.seconds == nil && l.removed == ["(picture) feet"] && l.restored == ["(picture) dog"])
    #expect(l.made["camera push"] == [0, 1] && l.made["photo"] == [1, 1] && abs(l.minutes - 3.0 / 60) < 0.001)
    var s = Style(); s.learn(l); #expect(s.summary().contains("usually stays 2.0 beats"))
}
