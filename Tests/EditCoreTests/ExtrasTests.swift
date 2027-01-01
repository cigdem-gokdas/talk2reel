import Foundation
import Testing
@testable import EditCore

private func talk() -> Edit {   // six words, 0.5 s each, with a long silence after the third
    var e = edit([0.5, 1, 1.5, 4, 4.5, 5].enumerated().map { word($0.offset + 1, "w\($0.offset + 1)", $0.element, $0.element + 0.5) }, length: 6)
    e.cuts = [Cut(from: 2, to: 2)]
    return e
}
private func flat() -> Envelope { level([0.5...2, 4...5.5], length: 6) }

@Test func olderEditsStillOpenAndMisspellingsDoNot() throws {
    let old = #"{"source":"a.mov","language":"tr-TR","duration":2,"items":[{"id":1,"kind":"word","text":"a","start":0,"end":1}],"settings":{"zoom":1.2}}"#
    let e = try JSONDecoder().decode(Edit.self, from: Data(old.utf8))
    #expect(e.settings.zoom == 1.2 && e.settings.captionWords == 4 && e.shots.isEmpty)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(Edit.self, from: Data(old.replacingOccurrences(of: "zoom", with: "zooom").utf8)) }
    var all = talk(); all.shots = [Shot(from: 1, to: 3, file: "title", place: "card")]; all.transitions = [Transition(before: 4, kind: "whip")]; all.zooms = [Zoom(from: 5, to: 6)]; all.music = [Music(file: "m.mp3")]
    let back = try JSONDecoder().decode(Edit.self, from: JSONEncoder().encode(all))
    #expect(back.shots == all.shots && back.transitions == all.transitions && back.zooms == all.zooms && back.music == all.music && back.settings == all.settings)
}

@Test func shotsFollowTheWordsWhenSomethingIsCut() {
    let e = talk(), s = keepSpans(e, flat())
    let w = e.window(Shot(from: 2, to: 3, file: "a.jpg"), s)!   // 2 is cut, so it starts with 3
    #expect(abs(w.start - outputTime(1.5, s)!) < 0.03 && abs(w.length - 0.65) < 0.05)
    #expect(e.window(2, 2, s) == nil)
    var long = Shot(from: 5, to: 5, file: "a.jpg"); long.seconds = 60
    #expect(abs(e.window(long, s)!.end - s.reduce(0) { $0 + $1.length }) < 1e-9, "never longer than the video")
}

@Test func transitionsSitOnRealCuts() {
    let e = talk(), s = keepSpans(e, flat())
    #expect(e.seam(Transition(before: 3, kind: "whip"), s) != nil && e.seam(Transition(before: 4, kind: "whip"), s) != nil)
    #expect(e.seam(Transition(before: 5, kind: "whip"), s) == nil, "the picture runs on there")
    #expect(e.seam(Transition(before: 1, kind: "whip"), s) == nil && e.seam(Transition(before: 2, kind: "whip"), s) == nil)
    let at = e.seam(Transition(before: 4, kind: "whip"), s)!
    #expect(abs(at - s.dropLast().reduce(0) { $0 + $1.length }) < 1e-9)
}

@Test func wrongExtrasAreNamed() {
    var e = talk()
    e.shots = [Shot(from: 2, to: 2, file: "a.jpg"), Shot(from: 1, to: 1, file: "https://x.y/a.jpg", place: "moon")]
    e.transitions = [Transition(before: 99, kind: "star")]; e.zooms = [Zoom(from: 1, to: 1, scale: 9)]
    var m = Music(file: "a.mp3"); m.from = 1; e.music = [m]
    #expect(e.problems().count == 7, "\(e.problems())")
}

@Test func musicStaysUnderTheVoiceAndRisesInSilence() {
    func tone(_ f: Double, _ level: Float, _ seconds: Double) -> Sound { Sound((0..<Int(48_000 * seconds)).flatMap { i -> [Float] in let v = level * Float(sin(2 * .pi * f * Double(i) / 48_000)); return [v, v] }) }
    var voice = tone(1_000, 0.2, 12)
    for i in (2 * 48_000 * 5)..<(2 * 48_000 * 9) { voice.samples[i] = 0 }
    var both = voice
    both.add(tone(440, 0.9, 3), Music(file: ""), in: Span(0, 12), speech: [Span(0, 5), Span(9, 12)])   // shorter than the video: it is looped
    let only = Sound(zip(both.samples, voice.samples).map { $0 - $1 })
    func level(_ a: Double, _ b: Double) -> Double { Sound(Array(only.samples[(2 * Int(a * 48_000))..<(2 * Int(b * 48_000))])).loudness()! }
    #expect(abs(voice.loudness()! - level(1, 4) - 18) < 1, "18 LU under the voice")
    #expect(abs(level(7, 8.5) - level(1, 4) - 6) < 1, "6 dB more where nobody talks")
    #expect(level(11.4, 11.9) < level(9.5, 10.3) - 4, "fades at the end")
}

@Test func effectsAreHeardWhereTheyBelong() {
    for name in soundNames {
        var s = Sound([Float](repeating: 0, count: 2 * 96_000)); s.add(effect: name, at: 1)
        let loud = s.samples.indices.max { abs(s.samples[$0]) < abs(s.samples[$1]) }! / 2
        #expect(abs(s.peak + 20) < 0.1 && abs(Double(loud) / 48_000 - 1) < 0.13, "\(name) \(s.peak) \(loud)")
    }
}

@Test func louderSentencesStandOut() {
    let e = edit([word(1, "bir.", 0, 1), word(2, "iki.", 1.2, 2.2), word(3, "üç!", 2.4, 3.4)], length: 4)
    let env = Envelope((0..<400).map { i in i >= 240 && i < 340 ? -14 : i % 120 < 100 && i < 240 ? -22 : -70 })
    let s = sentences(e, env)
    #expect(s.count == 3 && s.map(\.text) == ["bir.", "iki.", "üç!"] && s[2].level > 6 && abs(s[0].level) < 1)
}
