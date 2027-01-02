import Foundation
import Testing
@testable import EditCore

private func trip() -> Edit {
    var e = Edit(source: "a.mov", language: "tr-TR", duration: 34, items: [word(1, "merhaba", 1, 1.6), word(2, "deniz", 1.8, 2.3), word(3, "burada", 12.0, 12.5)])
    e.clips = [Recording(file: "a.mov", start: 0, length: 10), Recording(file: "b.mov", start: 11, length: 8.2), Recording(file: "c.mov", start: 20, length: 14)]
    return e
}
private let still = Envelope([Double](repeating: -90, count: 3400))

@Test func takesComeInTheirOwnOrderAndSpeed() throws {
    var e = trip()
    var slow = Take(clip: 3, from: 2, to: 4); slow.speed = 0.5
    e.takes = [Take(clip: 2, from: 3, to: 5), slow, Take(clip: 1, from: 1.3, to: 2.4)]
    let (p, s) = try e.planned(still)
    #expect(s.count == 3 && s.map(\.take) == [1, 2, 3])
    #expect(s[0].start == 14 && abs(s[0].out - 2) < 1e-9 && abs(s[1].out - 4) < 1e-9 && abs(s[1].length - 2) < 1e-9)
    #expect(s[2].start < 1 && s[2].start > 0.9, "a border inside a word moves before it")
    #expect(!p.isCut(p.items[0]) && !p.isCut(p.items[1]) && p.isCut(p.items[2]))
    #expect(p.window(take: 2, s).map { abs($0.start - 2) < 1e-9 && abs($0.end - 6) < 1e-9 } == true)
    let lines = captions(p, s)
    #expect(lines.count == 1 && lines[0].start > 6 && lines[0].start < 6.1)
}

@Test func takesEndOnBeats() throws {
    var e = trip(); e.music = [Music(file: "song.m4a")]; e.music[0].start = 10
    let beats = (0..<60).map { 0.25 + 0.5 * Double($0) }
    e.takes = [Take(clip: 1, from: 0, beats: 4), Take(clip: 2, from: 0, beats: 2), Take(clip: 3, from: 0, beats: 1)]
    for i in e.takes.indices { e.takes[i].volume = 0 }
    let s = try e.planned(still, beats: beats).spans
    var at = 0.0
    for (x, wanted) in zip(s, [1.75, 2.75, 3.25]) { at += x.out; #expect(abs(at - wanted) < 0.5 / 30 + 1e-9, "ends at \(at)") }
    #expect(Edit.beat(3, after: 29.9, beats).map { abs($0 - 31.25) < 0.02 } == true, "the step goes on behind the last beat")
}

@Test func aDanceRunsAlongWithItsSong() throws {
    var e = trip(); e.music = [Music(file: "song.m4a")]; e.music[0].start = 5
    e.clips[0].offset = 4; e.clips[1].offset = 6; e.clips[2].offset = 0
    e.takes = [Take(clip: 1, seconds: 2), Take(clip: 2, seconds: 3), Take(clip: 3, seconds: 1)]
    let s = try e.planned(still).spans
    // Second 5 of the song is second 1 of the first clip, second 7 is second 1 of the next.
    #expect(s.map(\.start) == [1, 12, 30])
    e.takes = [Take(clip: 2, seconds: 2)]
    #expect(throws: Mistakes.self) { try e.planned(still) }
}

@Test func badTakesAreNamed() {
    var e = trip()
    e.takes = [Take(clip: 9, from: 0, to: 1), Take(clip: 1, from: 20, to: 22), Take(clip: 1, from: 3), Take(clip: 1, from: 3, beats: 2), Take(clip: 1, seconds: 2)]
    let p = e.problems()
    for t in ["no clip 9", "outside clip 1", "take 3: needs its length", "beats need music", "take 5: needs from"] { #expect(p.contains { $0.contains(t) }, "\(t) in \(p)") }
}

@Test func speechInSeveralRecordingsStaysInsideEach() throws {
    var e = trip(); e.items = [word(1, "bir", 9.6, 9.95), word(2, "iki", 11.02, 11.5)]
    let s = try e.planned(still).spans
    #expect(s.count == 2 && s[0].end <= 10 && s[1].start >= 11)
}

/// A drum on every beat, a deeper one on every fourth, and a little noise.
private func drums(tempo: Double, from: Double, seconds: Double, noise: Float = 0.01) -> Sound {
    var s = [Float](repeating: 0, count: 2 * Int(seconds * 48_000)), r = SystemRandomNumberGenerator(), t = from, n = 0
    while t < seconds - 0.2 {
        let i = Int(t * 48_000), deep = n % 4 == 0
        for k in 0..<7200 { let x = Double(k) / 48_000, v = Float(sin(2 * .pi * (deep ? 60 : 300) * x) * exp(-x * 25) * (deep ? 0.8 : 0.3)); s[2 * (i + k)] += v; s[2 * (i + k) + 1] += v }
        t += 60 / tempo; n += 1
    }
    for i in s.indices { s[i] += .random(in: -noise...noise, using: &r) }
    return Sound(s)
}

@Test(arguments: [88.0, 123.5, 140.0]) func beatsAreFound(tempo: Double) {
    let b = drums(tempo: tempo, from: 0.7, seconds: 16).beats()
    #expect(abs(b.tempo - tempo) < 0.6, "\(b.tempo)")
    let off = b.times.map { t in let k = ((t - 0.7) * tempo / 60).rounded(); return abs(t - 0.7 - k * 60 / tempo) }
    #expect(off.max()! < 0.02, "worst \(off.max()!)")
    #expect(b.first == 0 && abs(b.times.count - Int(15.1 * tempo / 60)) <= 2, "first \(b.first), \(b.times.count) beats, \(b.times.prefix(3))")
}

@Test func aRecordingFindsItsPlaceInTheSong() throws {
    // Not even drums, so that only one place fits.
    var song = drums(tempo: 117, from: 0.3, seconds: 30), r = SystemRandomNumberGenerator()
    for _ in 0..<60 { let i = Int.random(in: 0..<(29 * 48_000), using: &r); for k in 0..<4800 { song.samples[2 * (i + k)] += Float(0.4 * sin(Double(k) * 0.11) * exp(-Double(k) / 900)) } }
    var room = Sound(Array(song.samples[(2 * 48_000 * 12 + 2 * 6000)..<(2 * 48_000 * 24)]))   // from 12.125 s
    for i in room.samples.indices { room.samples[i] = 0.2 * room.samples[i] + .random(in: -0.02...0.02, using: &r) }
    let p = try #require(room.place(in: song))
    #expect(abs(p.offset - 12.125) < 0.01, "\(p.offset)"); #expect(p.sure > 0.3, "\(p.sure)")
}

@Test func aLineLeavesWithItsTake() throws {
    var e = trip(); e.items = [word(1, "bir", 1, 1.4), word(2, "iki", 1.5, 1.95)]
    e.takes = [Take(clip: 1, from: 0.9, to: 2), Take(clip: 2, from: 0, to: 2)]
    let p = try e.planned(still), c = captions(p.edit, p.spans)
    #expect(c.count == 1 && c[0].end <= p.spans[0].out + 0.001, "\(c)")
}
