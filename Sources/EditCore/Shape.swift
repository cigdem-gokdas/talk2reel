import Foundation

/// The form of the result. Each has its own habits: what suits a phone held upright is not what suits YouTube.
public enum Shape: String, CaseIterable, Codable, Sendable {
    case vertical, square, wide
    public init(_ width: Double, _ height: Double) { self = width > 1.2 * height ? .wide : height > 1.2 * width ? .vertical : .square }
    public var size: (width: Int, height: Int) { self == .wide ? (1920, 1080) : self == .square ? (1080, 1080) : (1080, 1920) }
}

extension Settings {
    public var shape: Shape { Shape(Double(width), Double(height)) }
    /// What is learned for one shape says nothing about another.
    static let ofShape = ["captions", "captionWords", "captionSize", "captionY"]
    /// Taken from each recording. Two videos in one room have the same colours, that is not yet a wish.
    static let fromRecording = ["paper", "ink", "accent", "captionActive"]
    /// The defaults of a shape.
    public init(_ shape: Shape) {
        self.init()
        (width, height) = shape.size
        // A wide picture is watched sitting back: one quiet line near the bottom, like subtitles.
        if shape == .wide { captionWords = 8; captionSize = 54; captionY = 0.89 }
    }
    /// Pixels for one unit of `captionSize`, which is meant for a picture whose short side is 1080.
    public var unit: Double { Double(min(width, height)) / 1080 }
}

extension Rule {
    func counts(for s: Shape) -> Bool { shape == nil || shape == s }
    /// The shape they asked for, if the rule is about that.
    var wanted: Shape? {
        guard let w = set["width"].flatMap(Double.init), let h = set["height"].flatMap(Double.init) else { return nil }
        return Shape(w, h)
    }
}
extension Example {
    var shape: Shape { Shape(Double(set["width"] ?? "") ?? 1080, Double(set["height"] ?? "") ?? 1920) }
}

extension Style {
    /// The shape this person always wants, if that is known.
    public var shape: Shape? {
        if let said = rules.compactMap(\.wanted).last { return said }
        let shown = Set(examples.map(\.shape))
        return shown.count == 1 ? shown.first : nil
    }

    /// The shape of a new video when nobody named one. A long wide recording is a video for YouTube, a short one becomes a reel.
    public func shape(width: Double, height: Double, seconds: Double) -> (shape: Shape, why: String) {
        if let s = shape { return (s, "their videos are") }
        if Shape(width, height) != .vertical, seconds >= 180 { return (.wide, "the recording is not upright and longer than 3 minutes") }
        return (.vertical, "nothing else was said")
    }
}

extension Edit {
    /// The same recording as another video: a moment of it, another shape, or both. Words that were corrected stay corrected.
    public func version(_ shape: Shape, from: Int?, to: Int?, style: Style) -> Edit {
        var new = self
        new.settings = style.start(shape)
        // What was chosen for this recording goes along. Only the size and the captions belong to the shape.
        for f in Settings.fields where !(Settings.ofShape + ["width", "height"]).contains(f.name) { new.settings.set(f.name, f.get(settings)) }
        new.chapters = []
        guard from != nil || to != nil, let first = items.first?.id, let last = items.last?.id else { return new }
        let a = from ?? first, b = to ?? last
        func inside(_ x: Int, _ y: Int) -> Bool { x >= a && y <= b }
        new.cuts = cuts.filter { $0.to >= a && $0.from <= b }.map { Cut(from: max(a, $0.from), to: min(b, $0.to), why: $0.why) }
        if a > first { new.cuts.insert(Cut(from: first, to: a - 1, why: "moment"), at: 0) }
        if b < last { new.cuts.append(Cut(from: b + 1, to: last, why: "moment")) }
        new.keeps = keeps.filter { $0.to >= a && $0.from <= b }.map { Keep(from: max(a, $0.from), to: min(b, $0.to), why: $0.why) }
        new.shots = shots.filter { inside($0.from, $0.to) }
        // At the first word there is no cut any more.
        new.transitions = transitions.filter { $0.before > a && $0.before <= b }
        new.zooms = zooms.filter { inside($0.from, $0.to) }
        new.music = music.filter { m in m.from.flatMap { x in m.to.map { inside(x, $0) } } ?? true }
        return new
    }

    /// "1:05 Title" for the description on YouTube, in the time of the result.
    public func chapterList(_ spans: [Span]) -> [String] {
        func clock(_ t: Double) -> String {
            let s = Int(t), h = s / 3600
            return h > 0 ? String(format: "%d:%02d:%02d", h, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
        }
        return chapterTimes(spans).map { "\(clock($0.time)) \($0.title)" }
    }
    func chapterTimes(_ spans: [Span]) -> [(time: Double, title: String)] {
        let all = chapters.sorted { $0.before < $1.before }.compactMap { c -> (Double, String)? in
            // When its first word was cut, the chapter begins at the next one that stayed.
            guard let i = items.first(where: { $0.id >= c.before && $0.kind == .word && !isCut($0) }), let w = window(i.id, i.id, spans) else { return nil }
            return (w.start, c.title)
        }
        // What is seen before the first word belongs to the first chapter.
        let first = items.first { $0.kind == .word && !isCut($0) }.flatMap { window($0.id, $0.id, spans)?.start } ?? 0
        return all.map { ($0.0 <= first + 1e-6 ? 0 : $0.0, $0.1) }
    }
    /// What YouTube does not accept: then it shows no chapters at all.
    public func chapterProblems(_ spans: [Span]) -> [String] {
        let t = chapterTimes(spans), end = spans.reduce(0) { $0 + $1.length }
        if t.isEmpty { return [] }
        var out: [String] = []
        if t.count < 3 { out.append("YouTube wants at least three chapters") }
        if t[0].time > 0 { out.append("the first chapter must begin at the first word") }
        for (a, b) in zip(t, t.dropFirst().map(\.time) + [end]) where b - a.time < 10 { out.append("the chapter \"\(a.title)\" is shorter than 10 s") }
        return out
    }
}

/// A part of a long video, for the list under it.
public struct Chapter: Codable, Equatable, Sendable {
    public var before: Int
    public var title: String
    public init(before: Int, title: String) { self.before = before; self.title = title }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["before", "title"])
        before = try c.decode(Int.self, forKey: Name("before")); title = try c.decode(String.self, forKey: Name("title"))
    }
}
