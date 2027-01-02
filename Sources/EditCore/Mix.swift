import Foundation

extension Sound {
    /// Lays music under the voice: quieter while someone talks, looped when it is short, faded at both ends.
    /// `hard`: it starts at once, so the first beat is heard.
    /// `voice` is the loudness of the voice alone, when other music lies there already.
    public mutating func add(_ music: Sound, _ m: Music, in window: Span, speech: [Span], voice: Double? = nil, hard: Bool = false) {
        let first = Int(m.start * Double(Sound.rate)), a = max(0, Int(window.start * Double(Sound.rate))), b = min(frames, Int(window.end * Double(Sound.rate)))
        guard b > a, music.frames - first > Sound.rate / 2 else { return }
        let piece = Sound(Array(music.samples[(2 * max(0, first))...]))
        let used = Sound(Array(piece.samples.prefix(2 * (b - a))))
        guard let loud = used.loudness() ?? piece.loudness() else { return }
        let base = (voice ?? loudness() ?? -20) - m.under - loud
        // 1 where someone talks. Short holes stay quiet, so the music does not pump between words.
        var talk = [Bool](repeating: false, count: (b - a) / 480 + 1)
        var joined: [Span] = []
        for s in speech.sorted(by: { $0.start < $1.start }) {
            if let l = joined.last, s.start - l.end < 0.6 { joined[joined.count - 1].end = max(l.end, s.end) } else { joined.append(s) }
        }
        for s in joined {
            let i = Int((s.start - 0.2 - window.start) * 100), j = Int((s.end + 0.1 - window.start) * 100)
            for k in max(0, i)..<max(max(0, i), min(talk.count, j)) { talk[k] = true }
        }
        let cross = min(Sound.rate / 2, piece.frames / 4), turn = piece.frames - cross
        var lift = talk[0] ? 0.0 : m.lift
        for k in 0..<(b - a) {
            let wanted = talk[k / 480] ? 0 : m.lift
            lift += max(-40 / Double(Sound.rate), min((hard ? 30 : 12) / Double(Sound.rate), wanted - lift))   // down fast, up slowly
            let edge = min(1, Double(k) / ((hard ? 0.01 : 0.4) * Double(Sound.rate)), Double(b - a - k) / (1.5 * Double(Sound.rate)))
            let gain = Float(pow(10, (base + lift) / 20) * edge)
            let p = k % turn, over = k >= turn && p < cross
            let w = over ? Float(p) / Float(cross) : 1
            for c in 0..<2 {
                var v = piece.samples[2 * p + c] * w
                if over { v += piece.samples[2 * (turn + p) + c] * (1 - w) }
                samples[2 * (a + k) + c] += v * gain
            }
        }
    }

    /// Small sounds, made here so nobody owns them. `time` is the loudest moment.
    public mutating func add(effect name: String, at time: Double, level: Double = -20) {
        let rate = Double(Sound.rate)
        var seed: UInt64 = 7
        func noise() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 30) - 1 }
        let length = name == "whoosh" ? 0.5 : name == "pop" ? 0.12 : 0.05, before = name == "whoosh" ? 0.25 : 0.0
        var low = 0.0, lower = 0.0, turn = 0.0, made: [Double] = []
        for i in 0..<Int(length * rate) {
            let t = Double(i) / rate, x = t / length
            switch name {
            case "whoosh":
                let hill = pow(sin(.pi * x), 2), f = 300 + 2600 * hill, k = 1 - exp(-2 * .pi * f / rate), n = noise()
                low += k * (n - low); lower += k / 4 * (low - lower); made.append((low - lower) * hill)
            case "pop": turn += 2 * .pi * (240 + 700 * exp(-t * 60)) / rate; made.append(sin(turn) * exp(-t * 38) * min(1, t * 900))
            default: turn += 2 * .pi * 2100 / rate; made.append(sin(turn) * exp(-t * 140))
            }
        }
        let peak = made.map(abs).max() ?? 1, gain = pow(10, level / 20) / max(peak, 1e-6)
        let at = Int((time - before) * rate)
        for (i, v) in made.enumerated() where at + i >= 0 && at + i < frames { for c in 0..<2 { samples[2 * (at + i) + c] += Float(v * gain) } }
    }
}
