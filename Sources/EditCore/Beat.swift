import Accelerate
import Foundation

/// The beats of a piece of music, and how strong each bar is.
public struct Beats: Sendable {
    public var times: [Double] = []
    public var tempo = 0.0
    /// 0 to 3: which of the first four beats begins a bar. A guess from the low notes.
    public var first = 0
    public struct Bar: Sendable { public var start: Double; public var level: Double }
    public var bars: [Bar] = []
}

/// How much new sound begins, a hundred times a second. The beginning of a note is a peak.
func onsets(_ sound: Sound, low: Bool = false) -> [Float] {
    let n = 2048, hop = Sound.rate / 100, count = sound.frames / hop
    guard count > 50, let setup = vDSP_create_fftsetup(11, FFTRadix(kFFTRadix2)) else { return [] }
    defer { vDSP_destroy_fftsetup(setup) }
    var window = [Float](repeating: 0, count: n); vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))
    // Bands that grow like hearing does, 30 Hz to 15 kHz.
    let edges = (0...40).map { Int(30 * pow(500, Double($0) / 40) / Double(Sound.rate) * Double(n)) }
    var bands: [(Int, Int)] = []
    for (a, b) in zip(edges, edges.dropFirst()) { let x = max(1, a, bands.last?.1 ?? 1), y = max(x + 1, b); bands.append((x, y)) }
    if low { bands = bands.filter { $0.0 < 8 } }
    var out = [Float](repeating: 0, count: count), old = [Float](repeating: 0, count: bands.count)
    var re = [Float](repeating: 0, count: n / 2), im = re, power = re, part = [Float](repeating: 0, count: n)
    for i in 0..<count {
        let begin = i * hop - n / 2
        for k in 0..<n { let p = begin + k; part[k] = p >= 0 && p < sound.frames ? (sound.samples[2 * p] + sound.samples[2 * p + 1]) * window[k] : 0 }
        re.withUnsafeMutableBufferPointer { r in im.withUnsafeMutableBufferPointer { m in
            var split = DSPSplitComplex(realp: r.baseAddress!, imagp: m.baseAddress!)
            part.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(n / 2)) }
            vDSP_fft_zrip(setup, &split, 1, 11, FFTDirection(FFT_FORWARD))
            vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(n / 2))
        } }
        var sum: Float = 0
        for (b, e) in bands.enumerated() {
            var v: Float = 0
            for k in e.0..<e.1 { v += power[k] }
            let now = log1p(10 * v.squareRoot())
            if i > 0 { sum += max(0, now - old[b]) }
            old[b] = now
        }
        out[i] = sum
    }
    // Only what stands out from its surroundings counts.
    var total = [Float](repeating: 0, count: count + 1)
    for i in 0..<count { total[i + 1] = total[i] + out[i] }
    var flat = (0..<count).map { i -> Float in let a = max(0, i - 40), b = min(count, i + 41); return max(0, out[i] - (total[b] - total[a]) / Float(b - a)) }
    let size = (flat.reduce(0) { $0 + $1 * $1 } / Float(count)).squareRoot()
    if size > 0 { for i in flat.indices { flat[i] /= size } }
    return flat
}

extension Sound {
    /// Tempo from how well the music resembles itself a beat later, then the best line of beats through the whole piece (Ellis 2007).
    public func beats() -> Beats {
        let o = onsets(self)
        guard o.count > 400 else { return Beats() }
        var best = (lag: 50.0, score: -1.0), marks = [Double](repeating: 0, count: 130)
        for lag in 28..<130 {
            var v: Float = 0
            o.withUnsafeBufferPointer { vDSP_dotpr($0.baseAddress!, 1, $0.baseAddress! + lag, 1, &v, vDSP_Length(o.count - lag)) }
            marks[lag] = Double(v) / Double(o.count - lag)
        }
        for lag in 30..<121 {   // 50 to 200 beats a minute, most likely around 120
            let twice = 2 * lag < 130 ? marks[2 * lag] : marks[lag]
            let score = (marks[lag] + 0.5 * twice) * exp(-0.5 * pow(log2(Double(lag) / 50) / 0.8, 2))
            if score > best.score { best = (Double(lag), score) }
        }
        let k = Int(best.lag), bend = marks[k - 1] - 2 * marks[k] + marks[k + 1]
        let lag = best.lag + (bend < 0 ? max(-0.5, min(0.5, 0.5 * (marks[k - 1] - marks[k + 1]) / bend)) : 0)
        // A peak may lie 10 ms beside its beat.
        let soft: [Double] = o.indices.map { i -> Double in
            let left: Float = i > 0 ? o[i - 1] : 0, right: Float = i + 1 < o.count ? o[i + 1] : 0
            return Double(o[i]) + 0.5 * Double(left + right)
        }
        var score = soft, from = [Int](repeating: -1, count: o.count)
        let near = Int(lag / 2), far = Int(2 * lag)
        // Measured on six pieces: with 60 up to a quarter of the steps were uneven, with 1000 nearly none.
        let cost = (0...far).map { d in d < near ? 0 : -1000 * pow(log(Double(d) / lag), 2) }
        for i in near..<o.count {
            var top = (-Double.infinity, -1)
            for d in near...far where i - d >= 0 { let v = score[i - d] + cost[d]; if v > top.0 { top = (v, i - d) } }
            if top.0 > 0 { score[i] += top.0; from[i] = top.1 }
        }
        var at = (max(0, o.count - far)..<o.count).max { score[$0] < score[$1] } ?? o.count - 1, line: [Int] = []
        while at >= 0 { line.append(at); at = from[at] }
        line.reverse()
        // Silence at the beginning and the end has no beats.
        let env = envelope(), usual = line.map { soft[$0] }.reduce(0, +) / Double(max(1, line.count)), loud = env.db.sorted()[env.db.count * 9 / 10]
        func empty(_ i: Int) -> Bool { soft[i] < 0.15 * usual || (env.db[min(i, env.db.count - 1)..<min(i + 12, env.db.count)].max() ?? -100) < loud - 22 }
        while let f = line.first, empty(f) { line.removeFirst() }
        while let l = line.last, empty(l) { line.removeLast() }
        guard line.count > 4 else { return Beats() }
        // Between the two hundredths where the peak really lies.
        func fine(_ i: Int) -> Double {
            guard let p = (max(1, i - 2)...min(o.count - 2, max(1, i + 2))).max(by: { o[$0] < o[$1] }), o[p] > 0.5 else { return Double(i) }
            let a = Double(o[p - 1]), b = Double(o[p]), c = Double(o[p + 1]), d = a - 2 * b + c
            return Double(p) + (d < 0 ? 0.5 * (a - c) / d : 0)
        }
        var out = Beats()
        out.times = line.map { max(0, fine($0) / 100 + 0.012) }
        out.tempo = 60 * Double(out.times.count - 1) / (out.times.last! - out.times.first!)
        let deep = onsets(self, low: true)
        func weight(_ p: Int) -> Double {
            var sum = 0.0, n = 0
            for i in stride(from: p, to: line.count, by: 4) {
                let a: Int = max(0, line[i] - 2), b: Int = min(deep.count - 1, line[i] + 2)
                if a <= b { sum += Double(deep[a...b].max() ?? 0) }
                n += 1
            }
            return n == 0 ? 0 : sum / Double(n)
        }
        out.first = (0..<4).max { weight($0) < weight($1) } ?? 0
        for i in stride(from: out.first, to: out.times.count, by: 4) {
            let next: Double = i + 4 < out.times.count ? out.times[i + 4] : out.times[i] + 4 * lag / 100
            let a = Int(out.times[i] * 100), b = min(env.db.count, Int(next * 100))
            guard b > a else { break }
            var power = 0.0
            for d in env.db[a..<b] { power += pow(10, d / 10) }
            out.bars.append(.init(start: out.times[i], level: 10 * log10(power / Double(b - a))))
        }
        return out
    }

    /// Where this recording lies in a song that plays in the room: the second of the song at which it begins, and how sure that is, 0 to 1.
    public func place(in song: Sound) -> (offset: Double, sure: Double)? {
        let a = onsets(self), b = onsets(song)
        guard a.count > 300, b.count > 300 else { return nil }
        let least = min(a.count, b.count, max(400, Int(0.5 * Double(min(a.count, b.count)))))
        func sums(_ v: [Float]) -> [Double] { var s = [0.0]; s.reserveCapacity(v.count + 1); for x in v { s.append(s.last! + Double(x * x)) }; return s }
        let sa = sums(a), sb = sums(b)
        var found: [Double] = []
        let low = least - a.count, high = b.count - least
        guard high > low else { return nil }
        for lag in low...high {   // a[i] is heard with b[i + lag]
            let i = max(0, -lag), j = i + lag, n = min(a.count - i, b.count - j)
            var v: Float = 0
            a.withUnsafeBufferPointer { x in b.withUnsafeBufferPointer { y in vDSP_dotpr(x.baseAddress! + i, 1, y.baseAddress! + j, 1, &v, vDSP_Length(n)) } }
            let size = ((sa[i + n] - sa[i]) * (sb[j + n] - sb[j])).squareRoot()
            found.append(size > 0 ? Double(v) / size : 0)
        }
        let k = found.indices.max { found[$0] < found[$1] }!, top = found[k]
        var fine = 0.0
        if k > 0, k + 1 < found.count { let d = found[k - 1] - 2 * top + found[k + 1]; if d < 0 { fine = 0.5 * (found[k - 1] - found[k + 1]) / d } }
        // Any two pieces of music resemble each other a little. What counts is how far the best place stands out.
        let usual = found.sorted()[found.count / 2]
        return ((Double(k + low) + fine) / 100, max(0, (top - usual) / max(0.01, 1 - usual)))
    }
}
