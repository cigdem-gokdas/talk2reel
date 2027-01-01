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
