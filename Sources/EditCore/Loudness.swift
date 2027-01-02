import Foundation

/// Sound as interleaved stereo at 48 kHz.
public struct Sound: Sendable {
    public static let rate = 48_000
    public var samples: [Float]
    public init(_ samples: [Float]) { self.samples = samples }
    public var frames: Int { samples.count / 2 }

    /// Level in dB for every 10 ms.
    public func envelope() -> Envelope {
        let hop = Sound.rate / 100
        var db: [Double] = []
        db.reserveCapacity(frames / hop + 1)
        var at = 0
        while at < frames {
            let end = min(at + hop, frames)
            var sum = 0.0
            for i in (2 * at)..<(2 * end) { sum += Double(samples[i]) * Double(samples[i]) }
            db.append(10 * log10(sum / Double(2 * (end - at)) + 1e-10))
            at = end
        }
        return Envelope(db)
    }

    /// Integrated loudness in LUFS (ITU-R BS.1770-4, with both gates). Nil for silence.
    public func loudness() -> Double? {
        // Power of every tenth of a second. A block is four of them, so a long recording needs no list of all its samples.
        let hop = Sound.rate / 10, whole = frames / hop
        guard whole >= 4 else { return nil }
        var power = [Double](repeating: 0, count: whole)
        for channel in 0..<2 {
            var shelf = Biquad(1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585)
            var high = Biquad(1, -2, 1, -1.99004745483398, 0.99007225036621)
            for h in 0..<whole { for i in (h * hop)..<((h + 1) * hop) {
                let y = high.step(shelf.step(Double(samples[2 * i + channel])))
                power[h] += y * y
            } }
        }
        let blocks = (0...(whole - 4)).map { power[$0..<($0 + 4)].reduce(0, +) / Double(4 * hop) }
        func lufs(_ p: Double) -> Double { -0.691 + 10 * log10(p) }
        func mean(_ x: [Double]) -> Double { x.reduce(0, +) / Double(x.count) }
        let loud = blocks.filter { $0 > 0 && lufs($0) > -70 }
        guard !loud.isEmpty else { return nil }
        let gate = lufs(mean(loud)) - 10
        return lufs(mean(loud.filter { lufs($0) > gate }))
    }

    /// Brings the loudness to `target` and holds the peaks under -2.5 dBFS, room for what AAC adds.
    public mutating func normalise(to target: Double, atMost most: Double = 30) {
        guard let now = loudness() else { return }
        amplify(min(target - now, most))
    }

    /// Louder by so many dB, with the peaks held.
    public mutating func amplify(_ dB: Double) {
        let gain = Float(pow(10, dB / 20))
        let ceiling = Float(pow(10, -2.5 / 20))
        for i in samples.indices { samples[i] *= gain }
        // Look-ahead limiter: 5 ms down, 80 ms back up.
        let ahead = Sound.rate / 200
        let release = Float(1.0 / (0.08 * Double(Sound.rate)))
        var need = [Float](repeating: 1, count: frames)
        for i in 0..<frames {
            let peak = max(abs(samples[2 * i]), abs(samples[2 * i + 1]))
            if peak > ceiling { need[i] = ceiling / peak }
        }
        for i in stride(from: frames - 2, through: 0, by: -1) { need[i] = min(need[i], need[i + 1] + 1 / Float(ahead)) }
        var g: Float = 1
        for i in 0..<frames {
            g = min(need[i], g + release)
            samples[2 * i] *= g; samples[2 * i + 1] *= g
        }
    }

    public var peak: Double { 20 * log10(Double(samples.reduce(0) { max($0, abs($1)) }) + 1e-9) }
}

struct Biquad {
    let b0, b1, b2, a1, a2: Double
    var z1 = 0.0, z2 = 0.0
    init(_ b0: Double, _ b1: Double, _ b2: Double, _ a1: Double, _ a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }
    mutating func step(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

public struct Envelope: Sendable {
    public static let hop = 0.01
    public let db: [Double]
    /// Above this level something is being said.
    public let threshold: Double

    public init(_ db: [Double]) {
        self.db = db
        let sorted = db.sorted()
        func at(_ q: Double) -> Double { sorted.isEmpty ? -100 : sorted[Int(q * Double(sorted.count - 1))] }
        let floor = max(at(0.05), -75), loud = at(0.95)
        threshold = min(floor + 0.35 * max(loud - floor, 0), loud - 6)
    }

    public func isLoud(_ time: Double) -> Bool {
        let i = Int((time / Envelope.hop).rounded(.down))
        return db.indices.contains(i) && db[i] > threshold
    }

    /// The quietest moment between two times.
    public func quietest(_ from: Double, _ to: Double) -> Double {
        let a = max(0, Int(from / Envelope.hop)), b = min(db.count - 1, Int(to / Envelope.hop))
        guard a <= b, let i = (a...b).min(by: { db[$0] < db[$1] }) else { return (from + to) / 2 }
        return min(max((Double(i) + 0.5) * Envelope.hop, from), to)
    }

    /// Stretches of sound, bridging holes shorter than `bridge` seconds.
    public func loudRuns(bridge: Double = 0.06) -> [ClosedRange<Double>] {
        var runs: [ClosedRange<Double>] = []
        for (i, v) in db.enumerated() where v > threshold {
            let a = Double(i) * Envelope.hop, b = a + Envelope.hop
            if let last = runs.last, a - last.upperBound <= bridge { runs[runs.count - 1] = last.lowerBound...b } else { runs.append(a...b) }
        }
        return runs
    }
}
