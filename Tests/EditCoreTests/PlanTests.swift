import Foundation
import Testing
@testable import EditCore

/// Sound level by hand: loud inside the given ranges, quiet elsewhere.
func level(_ loud: [ClosedRange<Double>], length: Double) -> Envelope {
    Envelope((0..<Int(length * 100)).map { i in loud.contains { $0.contains((Double(i) + 0.5) / 100) } ? -20 : -70 })
}
func word(_ id: Int, _ text: String, _ a: Double, _ b: Double) -> Item { Item(id: id, kind: .word, text: text, start: a, end: b) }
func edit(_ items: [Item], length: Double) -> Edit { Edit(source: "x.mov", language: "tr-TR", duration: length, items: items) }

@Test func longSilenceIsShortenedShortOneStays() {
    let e = edit([word(1, "bir", 1, 1.4), word(2, "iki", 1.6, 2), word(3, "üç", 5, 5.5)], length: 7)
    let s = keepSpans(e, level([1...1.4, 1.6...2, 5...5.5], length: 7))
    #expect(s.count == 2)
    #expect(s[0].start < 1 && s[0].end > 2 && s[0].end < 2.3)
    #expect(s[1].start > 4.7 && s[1].start < 5)
    #expect(brokenWords(e, s).isEmpty)
}

@Test func cutWordLeavesAndNeighboursStayWhole() {
    var e = edit([word(1, "bir", 0.5, 1), word(2, "iki", 1.1, 1.5), word(3, "üç", 1.6, 2)], length: 3)
    e.cuts = [Cut(from: 2, to: 2)]
    let s = keepSpans(e, level([0.5...1, 1.1...1.5, 1.6...2], length: 3))
    #expect(outputTime(1.3, s) == nil)
    #expect(outputTime(0.7, s) != nil && outputTime(1.8, s) != nil)
    #expect(brokenWords(e, s).isEmpty)
}

@Test func spansAreOnWholeFramesAndNeverOverlap() {
    var generator = SystemRandomNumberGenerator()
    for _ in 0..<500 {
        var items: [Item] = [], at = 0.3, loud: [ClosedRange<Double>] = []
        for id in 1...Int.random(in: 1...30, using: &generator) {
            let a = at, b = a + .random(in: 0.05...0.9, using: &generator)
            items.append(word(id, "k", a, b)); loud.append(a...b)
            at = b + [0, 0.01, 0.1, 0.4, 2].randomElement(using: &generator)!
        }
        var e = edit(items, length: at + 0.5)
        for i in items where Int.random(in: 0..<4, using: &generator) == 0 { e.cuts.append(Cut(from: i.id, to: i.id)) }
        if items.allSatisfy(e.isCut) { continue }
        let s = keepSpans(e, level(loud, length: at + 0.5))
        for (i, x) in s.enumerated() {
            #expect(x.length > 0 && x.end <= e.duration + 1e-9 && x.start >= 0)
            #expect(abs(x.start * 30 - (x.start * 30).rounded()) < 1e-6 && abs(x.end * 30 - (x.end * 30).rounded()) < 1e-6)
            if i > 0 { #expect(x.start > s[i - 1].end) }
        }
        #expect(brokenWords(e, s).filter { $0.end - $0.start > 0.1 }.isEmpty)
        let lines = captions(e, s), total = s.reduce(0) { $0 + $1.length }
        for (i, l) in lines.enumerated() {
            #expect(l.words.count <= 4 && l.end > l.start && l.start < total)
            if i > 0 { #expect(l.start >= lines[i - 1].end - 1e-9) }
        }
    }
}

@Test func humBetweenWordsBecomesAnItem() {
    let env = level([1...1.5, 2...2.8, 3.5...4], length: 5)
    let r = refine([word(1, "çok", 1, 1.5), word(2, "güzel", 3.4, 4)], env)
    #expect(r.map(\.kind) == [.word, .sound, .word])
    #expect(r.map(\.id) == [1, 2, 3])
    #expect(abs(r[1].start - 2) < 0.02 && abs(r[1].end - 2.8) < 0.02)
}

@Test func wordGrowsToItsRealEnd() {
    let r = refine([word(1, "evet", 1, 1.4)], level([1...1.55], length: 3))
    #expect(r.count == 1 && r[0].end > 1.53)
}

@Test func toneHasTheLoudnessOfTheStandard() {
    // BS.1770: a 997 Hz sine at 0 dBFS in one channel reads -3.01 LUFS; at -20 dBFS in both, -20.0.
    let n = 48_000 * 3
    let one = Sound((0..<n).flatMap { [Float(sin(2 * .pi * 997 * Double($0) / 48_000)), 0] })
    #expect(abs(one.loudness()! + 3.01) < 0.05)
    var both = Sound((0..<n).flatMap { i -> [Float] in let v = Float(0.1 * sin(2 * .pi * 997 * Double(i) / 48_000)); return [v, v] })
    #expect(abs(both.loudness()! + 20) < 0.05)
    both.normalise(to: -14)
    #expect(abs(both.loudness()! + 14) < 0.1 && both.peak <= -2.4)
    #expect(Sound([Float](repeating: 0, count: 96_000)).loudness() == nil)
}

@Test func limiterHoldsPeaks() {
    var s = Sound((0..<48_000 * 2).flatMap { i -> [Float] in let v: Float = i % 9_600 == 0 ? 0.9 : 0.02 * Float(sin(Double(i) / 20)); return [v, v] })
    s.normalise(to: -14)
    #expect(s.peak <= -2.4)
}

@Test func turkishLettersCompareRight() {
    let (rate, wrong, lost) = wordErrors(expected: ["Işık", "ve", "İZMİR."], heard: ["ışık", "izmir"], language: "tr-TR")
    #expect(abs(rate - 1.0 / 3) < 1e-9 && wrong == ["-ve"] && lost == [1])
}

@Test func wrongEditsAreNamed() {
    var e = edit([word(1, "a", 0, 1), word(2, "b", 1, 2)], length: 2)
    e.cuts = [Cut(from: 2, to: 9)]; e.fixes = ["x": "b"]
    #expect(e.problems().count == 2)
    e.cuts = [Cut(from: 1, to: 2)]; e.fixes = [:]
    #expect(e.problems() == ["everything is cut, nothing is left to render"])
}

@Test func suffixPiecesJoin() {
    #expect(joinPieces("ajansı", "ı'na", language: "tr-TR") == "ajansı'na")
    #expect(joinPieces("katılımcı", "larımız", language: "tr-TR") == "katılımcılarımız")
    #expect(joinPieces("2", "0", language: "tr-TR") == "20" && joinPieces("1", "1", language: "tr-TR") == "11")
}

@Test func wordKeepsACushionInsideACutHum() {
    var e = edit([word(1, "ama", 0.5, 1), Item(id: 2, kind: .sound, text: "", start: 1, end: 1.6), word(3, "sonra", 1.6, 2)], length: 3)
    e.cuts = [Cut(from: 2, to: 2)]
    let s = keepSpans(e, level([0.5...2], length: 3))
    #expect(s.count == 2 && s[0].end >= 1.06 && s[0].end <= 1.12 && s[1].start <= 1.54 && s[1].start >= 1.48)
}

@Test(arguments: [24, 25, 30, 50, 60, 120]) func cutsBetweenTouchingWordsHoldAtAnyFrameRate(fps: Int) {
    for shift in 0..<40 {
        let t = 1 + Double(shift) * 0.0013
        var e = edit([word(1, "bir", 0.5, t), word(2, "iki", t, t + 0.4), word(3, "üç", t + 0.4, t + 0.9)], length: 3)
        e.settings.fps = fps; e.cuts = [Cut(from: 2, to: 2)]
        #expect(brokenWords(e, keepSpans(e, level([0.5...(t + 0.9)], length: 3))).isEmpty)
    }
}

@Test func soundALittleLongerThanThePictureIsFine() {
    let e = edit([word(1, "son", 4.8, 5.2)], length: 5.14)
    #expect(brokenWords(e, keepSpans(e, level([4.8...5.2], length: 5.2))).isEmpty)
    let far = edit([word(1, "son", 4.8, 5.6)], length: 5.14)
    #expect(brokenWords(far, keepSpans(far, level([4.8...5.6], length: 5.6))).count == 1)
}

@Test func silencesBecomeItemsOnlyAKeptOneStays() {
    let words = [word(1, "bir", 1.5, 2), word(2, "iki", 2.5, 3), word(3, "üç", 10, 10.5)]
    let all = withSilences(words, duration: 11)
    #expect(all.map(\.kind) == [.quiet, .word, .word, .quiet, .quiet, .word])
    #expect(all.map(\.id) == Array(1...6), "numbers run on")
    var e = edit(all, length: 11)
    let loud = level([1.5...2, 2.5...3, 10...10.5], length: 11)
    #expect(keepSpans(e, loud) == keepSpans(edit(words, length: 11), loud), "silences nobody kept change nothing")
    e.keeps = [Keep(from: 5, to: 5, why: "shows the cup")]
    let s = keepSpans(e, loud)
    #expect(s.contains { $0.start <= all[4].start && $0.end >= 10.5 }, "the kept half runs on into the next word")
    #expect(outputTime(all[3].start + 1, s) == nil, "the other half is gone")
    #expect(e.problems().isEmpty)
    e.cuts = [Cut(from: 4, to: 5)]
    #expect(e.isCut(all[4]), "a cut is stronger")
    e.keeps = [Keep(from: 2, to: 3)]
    #expect(e.problems().contains { $0.contains("names no silence") })
}
