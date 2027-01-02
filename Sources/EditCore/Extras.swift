import Foundation

/// A picture, a clip or a drawn graphic that is seen while the items `from` to `to` are said.
public struct Shot: Codable, Equatable, Sendable {
    public var from: Int
    public var to: Int
    /// Instead of items: the number of a take it is shown with, and how many seconds after its beginning.
    public var take: Int?
    public var after = 0.0
    /// A picture, a clip, an .html page that draws itself, or the name of a graphic that comes along, such as "number".
    public var file: String
    /// full: over everything. split: shares the picture with the speaker. card: a small plate above the speaker. over: see-through, over the speaker.
    public var place = "full"
    /// Where a card stands in the free room beside the head: top, middle, bottom
    public var at = "middle"
    /// cut, fade, pop, slide
    public var enter = "fade"
    /// Slow movement of a still picture: in, out, left, right, none
    public var motion = "in"
    /// Seconds on screen. 0: until `to` has been said.
    public var seconds = 0.0
    /// Where a clip starts, in its own seconds.
    public var start = 0.0
    public var sound = ""
    /// The words and numbers of a graphic.
    public var data: [String: String] = [:]

    public init(from: Int, to: Int, file: String, place: String = "full") { self.from = from; self.to = to; self.file = file; self.place = place }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["from", "to", "take", "after", "file", "place", "at", "enter", "motion", "seconds", "start", "sound", "data"])
        take = try c.get("take", nil); after = try c.get("after", 0)
        from = take == nil ? try c.decode(Int.self, forKey: Name("from")) : 0; to = try c.get("to", from); file = try c.decode(String.self, forKey: Name("file"))
        place = try c.get("place", place); at = try c.get("at", at); enter = try c.get("enter", enter); motion = try c.get("motion", motion)
        seconds = try c.get("seconds", 0); start = try c.get("start", 0); sound = try c.get("sound", ""); data = try c.get("data", [:])
    }
    public enum Kind: String, Sendable { case picture, clip, graphic }
    public var kind: Kind {
        let end = (file as NSString).pathExtension.lowercased()
        if end.isEmpty || end == "html" { return .graphic }
        return ["mov", "mp4", "m4v"].contains(end) ? .clip : .picture
    }
    public static let places = ["full", "split", "card", "over"], heights = ["top", "middle", "bottom"], enters = ["cut", "fade", "pop", "slide"], motions = ["in", "out", "left", "right", "none"]
}

/// What the cut just before the item `before` looks like.
public struct Transition: Codable, Equatable, Sendable {
    public var before: Int
    public var kind: String
    public var seconds = 0.35
    public var sound = ""
    public init(before: Int, kind: String) { self.before = before; self.kind = kind }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["before", "kind", "seconds", "sound"])
        before = try c.decode(Int.self, forKey: Name("before")); kind = try c.decode(String.self, forKey: Name("kind"))
        seconds = try c.get("seconds", seconds); sound = try c.get("sound", "")
    }
    /// The first five happen around the cut, the others over the first moment after it.
    public static let around = ["whip", "zoom", "blur", "flash", "dip"], after = ["fade", "push", "wipe", "circle"]
    public var isAround: Bool { Transition.around.contains(kind) }
}

/// The picture comes closer while something important is said.
public struct Zoom: Codable, Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var scale = 1.25
    public init(from: Int, to: Int, scale: Double = 1.25) { self.from = from; self.to = to; self.scale = scale }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["from", "to", "scale"])
        from = try c.decode(Int.self, forKey: Name("from")); to = try c.get("to", from); scale = try c.get("scale", scale)
    }
}

/// Music under the voice. Without `from` and `to` it lasts the whole video.
public struct Music: Codable, Equatable, Sendable {
    public var file: String
    public var from: Int?
    public var to: Int?
    /// How many LU the music lies under the voice while someone talks.
    public var under = 18.0
    /// How many dB it rises where nobody talks.
    public var lift = 6.0
    /// Where the piece starts, in its own seconds.
    public var start = 0.0
    public init(file: String) { self.file = file }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["file", "from", "to", "under", "lift", "start"])
        file = try c.decode(String.self, forKey: Name("file")); from = try c.get("from", nil); to = try c.get("to", nil)
        under = try c.get("under", under); lift = try c.get("lift", lift); start = try c.get("start", 0)
    }
}

public let soundNames = ["whoosh", "pop", "tick"]

extension Edit {
    /// When the items `from` to `to` are heard in the result. Nil when all of them are cut.
    public func window(_ from: Int, _ to: Int, _ spans: [Span]) -> Span? {
        let kept = items.filter { from <= $0.id && $0.id <= to && !isCut($0) }.sorted { $0.start < $1.start }
        guard let first = kept.first, let last = kept.last else { return nil }
        func out(_ i: Item, _ t: Double) -> Double? { outputTime(t, spans) ?? outputTime((i.start + i.end) / 2, spans) }
        guard let a = out(first, first.start), let b = out(last, last.end), b > a else { return nil }
        return Span(a, b)
    }

    public func window(_ s: Shot, _ spans: [Span]) -> Span? {
        let end = spans.reduce(0) { $0 + $1.out }
        if let n = s.take {
            guard let w = window(take: n, spans), w.start + s.after < end else { return nil }
            return Span(w.start + s.after, min(end, s.seconds > 0 ? w.start + s.after + s.seconds : max(w.end, w.start + s.after + 0.2)))
        }
        guard let w = window(s.from, s.to, spans) else { return nil }
        return Span(w.start, min(end, s.seconds > 0 ? w.start + s.seconds : w.end + 0.15))
    }

    /// The cut a transition belongs to, in output seconds. Nil when the picture runs on there.
    public func seam(_ t: Transition, _ spans: [Span]) -> Double? {
        guard let item = items.first(where: { $0.id == t.before }), !isCut(item) else { return nil }
        let middle = (item.start + item.end) / 2
        var at = 0.0
        for (i, s) in spans.enumerated() {
            if middle >= s.start && middle <= s.end {
                // Only when no other kept word lies between the cut and this one.
                let between = items.contains { !isCut($0) && $0.id != item.id && $0.end > s.start + 0.02 && ($0.start + $0.end) / 2 > s.start && $0.start < item.start }
                return i > 0 && !between ? at : nil
            }
            at += s.out
        }
        return nil
    }

    func extraProblems() -> [String] {
        var out: [String] = []
        let ids = Set(items.map(\.id))
        func range(_ name: String, _ from: Int, _ to: Int) {
            if from > to { out.append("\(name) \(from)-\(to) runs backwards") }
            else if !ids.contains(from) || !ids.contains(to) { out.append("\(name) \(from)-\(to) names an item that does not exist") }
            else if items.filter({ from <= $0.id && $0.id <= to }).allSatisfy(isCut) { out.append("\(name) \(from)-\(to) lies on words that are cut") }
        }
        func one(_ name: String, _ value: String, _ of: [String]) { if !of.contains(value) { out.append("\(name) \"\(value)\" is not one of " + of.joined(separator: ", ")) } }
        for s in shots {
            if let n = s.take { if !takes.indices.contains(n - 1) { out.append("shot \"\(s.file)\": there is no take \(n)") } } else { range("shot", s.from, s.to) }
            one("place", s.place, Shot.places); one("at", s.at, Shot.heights); one("enter", s.enter, Shot.enters); one("motion", s.motion, Shot.motions)
            if !s.sound.isEmpty { one("sound", s.sound, soundNames) }
            if s.file.contains("://") { out.append("shot \(s.from)-\(s.to): fetch the picture first with editlikeme get, a link cannot be shown") }
        }
        for t in transitions {
            one("transition", t.kind, Transition.around + Transition.after)
            if !t.sound.isEmpty { one("sound", t.sound, soundNames) }
            if !ids.contains(t.before) { out.append("transition before \(t.before) names an item that does not exist") }
            if !(0.1...1.5).contains(t.seconds) { out.append("transition before \(t.before): seconds must be between 0.1 and 1.5") }
        }
        for c in chapters where !ids.contains(c.before) { out.append("chapter \"\(c.title)\" names an item that does not exist") }
        for z in zooms { range("zoom", z.from, z.to); if !(1...2.5).contains(z.scale) { out.append("zoom \(z.from)-\(z.to): scale must be between 1 and 2.5") } }
        for m in music { if let a = m.from, let b = m.to { range("music", a, b) } else if (m.from == nil) != (m.to == nil) { out.append("music needs both from and to, or neither") } }
        return out
    }

    /// Things added to the recording, by kind, so taste can be counted.
    public func made() -> [String: Int] {
        var n: [String: Int] = [:]
        for s in shots {
            let what = s.kind == .graphic ? "graphic " + ((s.file as NSString).pathExtension.isEmpty ? s.file : "of its own") : s.kind.rawValue
            n["\(what), \(s.place)", default: 0] += 1
        }
        if !keeps.isEmpty { n["silent moment"] = keeps.count }
        for k in transitions.map(\.kind) + takes.map(\.enter) where !k.isEmpty { n["transition \(k)", default: 0] += 1 }
        for s in shots.map(\.sound) + transitions.map(\.sound) + takes.map(\.sound) where !s.isEmpty { n["sound \(s)", default: 0] += 1 }
        if !zooms.isEmpty { n["zoom on a sentence"] = zooms.count }
        if !music.isEmpty { n["music"] = music.count }
        for t in takes {
            if recordings.indices.contains(t.clip - 1), recordings[t.clip - 1].photo { n["photo", default: 0] += 1 }
            if t.push != 1 { n["camera push", default: 0] += 1 }
            if t.speed < 1 { n["slow motion", default: 0] += 1 }
            if t.speed > 1 { n["sped up", default: 0] += 1 }
        }
        return n
    }
}

/// A sentence with how it was said: what stands out is a candidate for the important moment.
public struct Sentence: Equatable, Sendable {
    public var from: Int, to: Int
    public var start: Double, end: Double
    public var text: String
    /// dB above or below the speaker's usual level, and words in a second.
    public var level: Double, pace: Double
}

public func sentences(_ edit: Edit, _ env: Envelope) -> [Sentence] {
    var groups: [[Item]] = []
    for i in edit.items where i.kind == .word && !edit.isCut(i) {
        if let last = groups.last?.last, !(".?!…".contains(last.text.last ?? " ") || i.start - last.end > 0.7) { groups[groups.count - 1].append(i) } else { groups.append([i]) }
    }
    func level(_ g: [Item]) -> Double {
        var loud: [Double] = []
        for i in g {
            let a = min(env.db.count, Int(i.start / Envelope.hop)), b = min(env.db.count, max(a, Int(i.end / Envelope.hop)))
            loud += env.db[a..<b].filter { $0 > env.threshold }
        }
        return loud.isEmpty ? env.threshold : loud.reduce(0, +) / Double(loud.count)
    }
    let levels = groups.map(level), usual = levels.sorted().dropFirst(levels.count / 2).first ?? 0
    return zip(groups, levels).map { g, l in
        Sentence(from: g[0].id, to: g.last!.id, start: g[0].start, end: g.last!.end, text: g.map(edit.text).joined(separator: " "),
                 level: l - usual, pace: Double(g.count) / max(0.2, g.last!.end - g[0].start))
    }
}
