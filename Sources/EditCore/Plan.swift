import Foundation

public struct Span: Equatable, Sendable {
    public var start: Double
    public var end: Double
    public init(_ start: Double, _ end: Double) { self.start = start; self.end = end }
    public var length: Double { end - start }
    public var speed = 1.0
    public var volume = 1.0
    /// Number of the take it belongs to.
    public var take: Int?
    /// Seconds in the result.
    public var out: Double { length / speed }
}

/// Fits the recogniser's rough word times to the real sound, and adds the sounds it skipped.
public func refine(_ words: [Item], _ env: Envelope) -> [Item] {
    var out = words.sorted { $0.start < $1.start }
    let runs = env.loudRuns()
    for i in out.indices {
        let low = i > 0 ? out[i - 1].end : 0
        let high = i + 1 < out.count ? out[i + 1].start : Double(env.db.count) * Envelope.hop
        // Quiet edges are not part of the word, but at least half of it stays.
        let slack = (out[i].end - out[i].start) / 4
        var a = out[i].start, b = out[i].end
        while a < out[i].start + slack, !env.isLoud(a) { a += Envelope.hop }
        while b > out[i].end - slack, !env.isLoud(b - Envelope.hop / 2) { b -= Envelope.hop }
        // A word that is still sounding goes on for up to 0.2 s.
        for run in runs where run.upperBound > a && run.lowerBound < b {
            a = min(a, max(run.lowerBound, a - 0.2, low))
            b = max(b, min(run.upperBound, b + 0.2, high))
        }
        out[i].start = a; out[i].end = max(b, a + Envelope.hop)
    }
    var sounds: [Item] = []
    for run in runs {
        var free = [Span(run.lowerBound, run.upperBound)]
        for w in out {
            free = free.flatMap { f -> [Span] in
                if w.end <= f.start || w.start >= f.end { return [f] }
                return [Span(f.start, w.start), Span(w.end, f.end)].filter { $0.length > 0 }
            }
        }
        for f in free where f.length >= 0.2 { sounds.append(Item(id: 0, kind: .sound, text: "", start: f.start, end: f.end)) }
    }
    out = (out + sounds).sorted { $0.start < $1.start }
    for i in out.indices { out[i].id = i + 1 }
    return out
}

/// Silences of a second and more become items of about three seconds, so each can be looked at and kept or not.
public func withSilences(_ items: [Item], duration: Double) -> [Item] {
    var out = items, at = 0.0
    for next in items.map({ Span($0.start, $0.end) }) + [Span(duration, duration)] {
        let a = at == 0 ? 0 : at + 0.1, b = next.start == duration ? duration : next.start - 0.1
        if next.start - at >= 1 {
            let n = max(1, Int(((b - a) / 3).rounded())), step = (b - a) / Double(n)
            for k in 0..<n { out.append(Item(id: 0, kind: .quiet, text: "", start: a + Double(k) * step, end: a + Double(k + 1) * step)) }
        }
        at = max(at, next.end)
    }
    out.sort { $0.start < $1.start }
    for i in out.indices { out[i].id = i + 1 }
    return out
}

/// The same for several recordings. One in which nobody talks has no silences, it is chosen by eye.
public func withSilences(_ items: [Item], in recordings: [Recording]) -> [Item] {
    var out: [Item] = []
    for r in recordings {
        var mine = items.filter { ($0.start + $0.end) / 2 >= r.start && ($0.start + $0.end) / 2 < r.start + r.length }
        for i in mine.indices { mine[i].start = max(0, mine[i].start - r.start); mine[i].end = min(r.length, mine[i].end - r.start) }
        if mine.contains(where: { $0.kind == .word }) { mine = withSilences(mine, duration: r.length) }
        for i in mine.indices { mine[i].start += r.start; mine[i].end += r.start }
        out += mine
    }
    for i in out.indices { out[i].id = i + 1 }
    return out
}

/// The parts of the source that stay, on whole output frames.
public func keepSpans(_ edit: Edit, _ env: Envelope) -> [Span] {
    let half = edit.settings.maxPause / 2, pad = min(0.12, half)
    var spans: [Span] = []
    var previous: Item?            // last item, kept or not
    var open: Span?
    // A silence that nobody kept is only a pause.
    for item in edit.items.sorted(by: { $0.start < $1.start }) where !(item.kind == .quiet && edit.isCut(item)) {
        defer { previous = item }
        let cut = edit.isCut(item)
        guard let p = previous else {
            if !cut { open = Span(max(0, item.start - half), item.end) }
            continue
        }
        let gap = item.start - p.end
        // Between a kept and a cut item: near the kept one, or at the quietest point if they touch.
        func border(after: Bool) -> Double {
            if gap >= 2 * pad { return after ? p.end + pad : item.start - pad }
            // A hum that runs into a word has no clear border. A trace of the hum is better than a clipped syllable.
            let gone = after ? item : p
            if gone.kind == .sound {
                let into = max(0, min(0.08, (gone.end - gone.start) / 2))
                return after ? max(p.end + pad / 2, gone.start + into) : min(item.start - pad / 2, gone.end - into)
            }
            if gap > 0.02 { return p.end + gap / 2 }
            // This plus half a frame of rounding stays under one frame, at any frame rate.
            let reach = min(0.015, 0.45 / Double(edit.settings.fps))
            let touch = (p.end + item.start) / 2
            return env.quietest(touch - reach, touch + reach)
        }
        switch (open != nil, cut) {
        case (true, false):
            if gap > edit.settings.maxPause {
                open!.end = p.end + half; spans.append(open!)
                open = Span(item.start - half, item.end)
            } else { open!.end = max(open!.end, item.end) }
        case (true, true):
            open!.end = border(after: true); spans.append(open!); open = nil
        case (false, false):
            open = Span(border(after: false), item.end)
        case (false, true): break
        }
    }
    if var last = open { last.end = min(edit.duration, last.end + 0.25); spans.append(last) }

    let fps = Double(edit.settings.fps)
    let total = Int((edit.duration * fps).rounded(.down))
    var frames: [(Int, Int)] = []
    for s in spans {
        let a = max(0, Int((s.start * fps).rounded())), b = min(total, Int((s.end * fps).rounded()))
        guard b > a else { continue }
        if let l = frames.last, a <= l.1 { frames[frames.count - 1].1 = max(l.1, b) } else { frames.append((a, b)) }
    }
    return frames.map { Span(Double($0.0) / fps, Double($0.1) / fps) }
}

/// Where a moment of the source lands in the result, or nil if it was cut.
public func outputTime(_ t: Double, _ spans: [Span]) -> Double? {
    var before = 0.0
    for s in spans {
        if t >= s.start && t <= s.end { return before + (t - s.start) / s.speed }
        before += s.out
    }
    return nil
}

/// Kept words that lose more than one frame at a cut. Should always be empty.
/// Some cameras record sound a little longer than the picture: the end of a last word beyond it does not count.
public func brokenWords(_ edit: Edit, _ spans: [Span]) -> [Item] {
    let frame = 1 / Double(edit.settings.fps)
    return edit.items.filter { item in
        let end = item.end - edit.duration < 0.15 ? min(item.end, edit.duration) : item.end
        return item.kind == .word && !edit.isCut(item)
            && !spans.contains { $0.start <= item.start + frame && $0.end >= end - frame - 1e-9 }
    }
}

public struct Caption: Equatable, Sendable {
    public struct Word: Equatable, Sendable { public var text: String; public var start: Double; public var end: Double }
    public var words: [Word]
    public var start: Double { words[0].start }
    public var end: Double
}

/// Groups the kept words into short lines, in output time.
public func captions(_ edit: Edit, _ spans: [Span]) -> [Caption] {
    var out: [Caption] = []
    var line: [Caption.Word] = []
    func close() { if !line.isEmpty { out.append(Caption(words: line, end: line.last!.end)); line = [] } }
    let begin = spans.map(\.start).min() ?? 0
    var before = -1
    for (n, item) in edit.items.filter({ $0.kind != .quiet }).enumerated() where item.kind == .word && !edit.isCut(item) {
        guard let a = outputTime(min(max(item.start, begin), item.end), spans) ?? outputTime((item.start + item.end) / 2, spans) else { continue }
        let b = outputTime(item.end, spans) ?? a + (item.end - item.start)
        let text = edit.text(item).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { continue }
        let sentence = line.last.map { ".?!".contains($0.text.last!) } ?? false
        if line.count >= edit.settings.captionWords || sentence || (before >= 0 && n != before + 1) || (line.last.map { a - $0.end > 0.3 || a < $0.start } ?? false) { close() }
        line.append(.init(text: text, start: a, end: max(b, a + 0.05)))
        before = n
    }
    close()
    out.sort { $0.start < $1.start }   // takes may come in another order than they were said
    // Stay on screen until the next line, at most half a second longer.
    for i in out.indices { out[i].end = min(out[i].end + 0.5, i + 1 < out.count ? out[i + 1].start : .infinity) }
    // A line leaves together with the take in which it was said.
    var at = 0.0, scenes: [(take: Int, end: Double)] = []
    for s in spans { at += s.out; if let t = s.take { if scenes.last?.take == t { scenes[scenes.count - 1].end = at } else { scenes.append((t, at)) } } }
    for i in out.indices { if let s = scenes.first(where: { $0.end > out[i].start + 0.01 }) { out[i].end = min(out[i].end, s.end) } }
    return out
}

/// Two pieces of one word. In Turkish the recogniser may repeat the vowel where a suffix begins.
public func joinPieces(_ a: String, _ b: String, language: String) -> String {
    let vowels = "aeıioöuüAEIİOÖUÜ"
    if language.hasPrefix("tr"), let x = a.last, x == b.first, vowels.contains(x) { return a + b.dropFirst() }
    return a + b
}

/// Word error rate, the words that differ, and which expected words were lost. Case and punctuation do not count.
public func wordErrors(expected: [String], heard: [String], language: String) -> (rate: Double, wrong: [String], lost: Set<Int>) {
    let locale = Locale(identifier: language)
    func clean(_ w: String) -> String { String(w.lowercased(with: locale).filter { $0.isLetter || $0.isNumber }) }
    let a = expected.map(clean), b = heard.map(clean).filter { !$0.isEmpty }
    if a.isEmpty { return (b.isEmpty ? 0 : 1, b, []) }
    var d = [[Int32]](repeating: [Int32](repeating: 0, count: b.count + 1), count: a.count + 1)   // an hour has 8,000 words
    for i in 0...a.count { d[i][0] = Int32(i) }
    for j in 0...b.count { d[0][j] = Int32(j) }
    if !b.isEmpty { for i in 1...a.count { for j in 1...b.count {
        d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
    } } }
    var i = a.count, j = b.count, wrong: [String] = [], lost: Set<Int> = []
    while i > 0 || j > 0 {
        if i > 0, j > 0, d[i][j] == d[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1) {
            if a[i - 1] != b[j - 1] { wrong.append("\(a[i - 1])→\(b[j - 1])"); lost.insert(i - 1) }
            i -= 1; j -= 1
        } else if i > 0, d[i][j] == d[i - 1][j] + 1 { wrong.append("-\(a[i - 1])"); lost.insert(i - 1); i -= 1 } else { wrong.append("+\(b[j - 1])"); j -= 1 }
    }
    return (Double(d[a.count][b.count]) / Double(a.count), wrong.reversed(), lost)
}
