import Foundation

/// What one finished video taught: the first proposal against what the person made of it.
public struct Lesson: Codable, Equatable, Sendable {
    public var id: String
    public var settings: Settings
    /// Reason of a cut -> how many were proposed and how many of them stayed.
    public var reasons: [String: [Int]]
    /// Words the person put back, and words they took out themselves.
    public var restored: [String]
    public var removed: [String]
    /// Heard word -> spelling the person gave it.
    public var spellings: [String: String]
    /// Things added to the recording, by kind -> how many were shown to the person and how many the finished video has.
    public var made: [String: [Int]] = [:]
    public var minutes = 0.0
    public var date = Date.distantPast
    /// Settings the person gave another value than they were shown.
    public var changed: [String] = []
    /// In a video made of takes: how long one without speech usually is, in seconds and, if it was given so, in beats.
    public var seconds: Double?
    public var beats: Double?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Name.self)
        id = try c.decode(String.self, forKey: Name("id")); settings = try c.get("settings", Settings()); reasons = try c.get("reasons", [:])
        restored = try c.get("restored", []); removed = try c.get("removed", []); spellings = try c.get("spellings", [:])
        made = try c.get("made", [:]); minutes = try c.get("minutes", 0); date = try c.get("date", .distantPast); changed = try c.get("changed", []); seconds = try c.get("seconds", nil); beats = try c.get("beats", nil)
    }

    /// `name` tells apart several videos made out of one recording.
    public init(proposal: Edit, final: Edit, name: String? = nil, date: Date = Date()) throws {
        guard proposal.items == final.items else { throw NotTheSame() }
        id = "\(name ?? URL(fileURLWithPath: final.source).lastPathComponent)-\(final.items.count)-\(String(format: "%.2f", final.duration))"
        settings = final.settings; self.date = date
        changed = Settings.fields.filter { $0.get(proposal.settings) != $0.get(final.settings) }.map(\.name)
        let words = final.items.filter { !final.isCut($0) }
        // Without its music at hand a beat counts as half a second.
        func long(_ t: Take) -> Double {
            if t.talk { let all = final.recordings[max(0, min(final.recordings.count, t.clip) - 1)].length; return (t.to ?? all) - (t.from ?? 0) }
            return t.seconds ?? t.beats.map { Double($0) / 2 } ?? ((t.to ?? 0) - (t.from ?? 0)) / max(0.1, t.speed)
        }
        func middle(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.sorted()[v.count / 2] }
        let seen = final.takes.filter { !$0.talk }
        seconds = middle(seen.filter { $0.beats == nil }.map(long)); beats = middle(seen.compactMap(\.beats).map(Double.init))
        minutes = (final.takes.isEmpty ? words.reduce(0) { $0 + $1.end - $1.start } : final.takes.reduce(0) { $0 + long($1) }) / 60
        let first = proposal.made(), last = final.made()
        for k in Set(first.keys).union(last.keys) { made[k] = [first[k] ?? 0, last[k] ?? 0] }
        reasons = [:]
        for c in proposal.cuts {
            let inside = proposal.items.filter { c.from <= $0.id && $0.id <= c.to }
            let stayed = 2 * inside.filter(final.isCut).count >= max(1, inside.count)
            let old = reasons[c.why, default: [0, 0]]
            reasons[c.why] = [old[0] + 1, old[1] + (stayed ? 1 : 0)]
        }
        func runs(_ a: Edit, _ b: Edit) -> [String] {   // cut in a, kept in b
            var out: [[String]] = [], last = -9
            for i in a.items where i.kind == .word && a.isCut(i) && !b.isCut(i) {
                if i.id == last + 1 { out[out.count - 1].append(i.text) } else { out.append([i.text]) }
                last = i.id
            }
            return out.map { $0.prefix(12).joined(separator: " ") }
        }
        restored = runs(proposal, final); removed = runs(final, proposal)
        // A take is the same when it shows about the same moment.
        func only(_ a: Edit, _ b: Edit) -> [String] {
            a.takes.filter { t in !t.why.isEmpty && !b.takes.contains { $0.clip == t.clip && ($0.why == t.why || abs(($0.from ?? 0) - (t.from ?? 0)) < 1) } }.map { "(picture) " + $0.why }
        }
        removed += only(proposal, final); restored += only(final, proposal)
        spellings = [:]
        for i in final.items {
            let k = String(i.id)
            if let right = final.fixes[k], right != proposal.fixes[k], right != i.text { spellings[plain(i.text)] = right }
        }
    }
    public struct NotTheSame: Error {}
}

/// A word without case and the marks around it.
func plain(_ w: String) -> String { w.trimmingCharacters(in: .punctuationCharacters).lowercased(with: Locale(identifier: "tr-TR")) }

/// Something the person said about all their videos, in their own words, with the settings it means.
public struct Rule: Codable, Equatable, Sendable {
    public var text: String
    public var set: [String: String]
    public var date: Date
    /// Only for videos of this shape. Nil: for all.
    public var shape: Shape?
    public init(_ text: String, set: [String: String] = [:], shape: Shape? = nil, date: Date = Date()) { self.text = text; self.set = set; self.shape = shape; self.date = date }
}

/// A finished video of theirs: what could be measured in it.
public struct Example: Codable, Equatable, Sendable {
    public var name: String
    public var set: [String: String]
    /// What was seen and heard, one line each.
    public var facts: [String]
    public var date: Date
    public init(name: String, set: [String: String], facts: [String], date: Date = Date()) { self.name = name; self.set = set; self.facts = facts; self.date = date }
}

/// Everything learned so far, from three places: what they said, videos they finished elsewhere, and corrections.
/// Words and examples count at once. A correction counts once it happened in two videos: one time is a mood, two are a habit.
public struct Style: Codable, Equatable, Sendable {
    public var lessons: [Lesson] = []
    public var rules: [Rule] = []
    public var examples: [Example] = []
    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Name.self)
        lessons = try c.get("lessons", []); rules = try c.get("rules", []); examples = try c.get("examples", [])
    }
    public var isEmpty: Bool { lessons.isEmpty && rules.isEmpty && examples.isEmpty }

    /// A video that is learned again replaces its old lesson.
    public mutating func learn(_ l: Lesson) {
        lessons.removeAll { $0.id == l.id }
        lessons.append(l)
        lessons = Array(lessons.suffix(30))
    }

    public mutating func learn(_ r: Rule) throws {
        var s = Settings()
        for (k, v) in r.set {
            guard s[k] != nil else { throw Wrong("there is no setting \"\(k)\". Known: \(Settings.fields.map(\.name).joined(separator: ", "))") }
            if !s.set(k, v) { throw Wrong("\"\(v)\" does not fit the setting \(k)") }
        }
        if let bad = s.problems().first { throw Wrong(bad) }
        rules.removeAll { $0.text == r.text }
        rules.append(r)
    }

    public mutating func learn(_ e: Example) {
        examples.removeAll { $0.name == e.name }
        examples.append(e)
        examples = Array(examples.suffix(10))
    }
    public struct Wrong: Error, CustomStringConvertible { public let description: String; init(_ d: String) { description = d } }

    /// Settings a new video starts with, and where each one comes from.
    public func decided(_ shape: Shape = .vertical) -> [(name: String, value: String, from: String)] {
        var out: [(String, String, String)] = []
        let plain = Settings(shape)
        let said = rules.filter { $0.counts(for: shape) }, alike = examples.filter { $0.shape == shape }
        for f in Settings.fields where !["width", "height"].contains(f.name) {
            let own = Settings.ofShape.contains(f.name)
            var value = f.get(plain), from = "", since = Date.distantPast
            // Said beats shown. Within each, the latest counts.
            if let r = said.last(where: { $0.set[f.name] != nil }) { value = r.set[f.name]!; from = "said"; since = r.date }
            else if let e = (alike.last { $0.set[f.name] != nil } ?? (own ? nil : examples.last { $0.set[f.name] != nil })) { value = e.set[f.name]!; from = "like \(e.name)"; since = e.date }
            // The frame rate belongs to the camera, it is never a habit.
            if f.name != "fps" {
                let later = lessons.filter { $0.date >= since && (!own || $0.settings.shape == shape) && (!Settings.fromRecording.contains(f.name) || $0.changed.contains(f.name)) }.map { f.get($0.settings) }
                for (a, b) in zip(later, later.dropFirst()) where a == b && a != value { value = b; from = "habit" }
            }
            if !from.isEmpty && (from != "habit" || value != f.get(plain)) { out.append((f.name, value, from)) }
        }
        return out
    }
    public func start(_ shape: Shape = .vertical) -> Settings {
        var s = Settings(shape)
        for d in decided(shape) { s.set(d.name, d.value) }
        return s
    }

    /// Spellings given the same way in two videos and never another way.
    public func spellings() -> [String: String] {
        var all: [String: [String]] = [:]
        for l in lessons { for (heard, right) in l.spellings { all[heard, default: []].append(right) } }
        return all.filter { $0.value.count >= 2 && Set($0.value).count == 1 }.mapValues { $0[0] }
    }

    /// Reason -> (proposed, stayed) over all videos.
    public func reasons() -> [(why: String, proposed: Int, stayed: Int)] {
        var sum: [String: [Int]] = [:]
        for l in lessons { for (w, n) in l.reasons { let o = sum[w, default: [0, 0]]; sum[w] = [o[0] + n[0], o[1] + n[1]] } }
        return sum.map { ($0.key, $0.value[0], $0.value[1]) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
    }

    public struct Taste: Equatable, Sendable {
        public var kind: String
        public var shown = 0, stayed = 0, added = 0, videos = 0
        /// How often it is in a finished minute, over the last five videos.
        public var perMinute = 0.0
        public var verdict: String {
            if shown >= 3 && 2 * stayed < shown { return "they take it out: stop using it" }
            if added >= 2 { return "they ask for it: use it without being told" }
            if videos >= 2 && stayed >= 2 && 4 * stayed >= 3 * shown { return "they keep it: part of their style" }
            return "not clear yet"
        }
    }
    /// What the person thinks of each kind of thing that can be added.
    public func taste() -> [Taste] {
        var all: [String: Taste] = [:]
        for l in lessons { for (k, n) in l.made where n.count == 2 {
            var t = all[k] ?? Taste(kind: k)
            t.shown += n[0]; t.stayed += min(n[0], n[1]); t.added += max(0, n[1] - n[0]); t.videos += n[1] > 0 ? 1 : 0
            all[k] = t
        } }
        let recent = lessons.suffix(5).filter { $0.minutes > 0 }, minutes = recent.reduce(0) { $0 + $1.minutes }
        for k in all.keys where minutes > 0 { all[k]!.perMinute = Double(recent.reduce(0) { $0 + ($1.made[k]?.last ?? 0) }) / minutes }
        return all.values.sorted { ($1.stayed + $1.added, $0.kind) < ($0.stayed + $0.added, $1.kind) }
    }

    /// Gives a new edit its start.
    public func apply(to edit: inout Edit, _ shape: Shape = .vertical) {
        edit.settings = start(shape)
        let known = spellings()
        for i in edit.items where i.kind == .word {
            if let right = known[plain(i.text)] {
                let end = i.text.reversed().prefix { ".,?!…".contains($0) }.reversed()
                edit.fixes[String(i.id)] = right.last.map { ".,?!…".contains($0) } == true ? right : right + String(end)
            }
        }
    }

    public func summary() -> String {
        if isEmpty { return "Nothing learned yet. Make the first video with the defaults and what the person said; do not question them first." }
        func count(_ n: Int, _ w: String) -> String { "\(n) \(w)\(n == 1 ? "" : "s")" }
        var out = ["Learned from \(count(rules.count, "thing")) they said, \(count(examples.count, "finished video")) they showed and \(count(lessons.count, "video")) they corrected."]
        if !rules.isEmpty { out.append("\nThey said (these win over everything):\n" + rules.enumerated().map { "  \($0.offset + 1). \($0.element.text)\($0.element.shape.map { " (only \($0.rawValue) videos)" } ?? "")" }.joined(separator: "\n")) }
        if let s = shape { out.append("\nTheir videos are \(s.rawValue).") }
        func list(_ s: Shape) -> String { let d = decided(s); return d.isEmpty ? "the defaults" : d.map { "\($0.name) \($0.value.isEmpty ? "none" : $0.value) (\($0.from))" }.joined(separator: ", ") }
        let (tall, wide) = (list(.vertical), list(.wide))
        if tall == wide { out.append("\nSettings a new video starts with: " + tall) } else { out.append("\nSettings a new vertical video starts with: \(tall)\nSettings a new wide video starts with: \(wide)") }
        for e in examples { out.append("\nTheir video \(e.name):\n" + e.facts.map { "  - \($0)" }.joined(separator: "\n")) }
        let t = taste()
        if !t.isEmpty {
            out.append("\nWhat they think of things you add:")
            for k in t { out.append(String(format: "  %@: shown %d, kept %d, asked for %d more, %.1f a minute. %@", k.kind, k.shown, k.stayed, k.added, k.perMinute, k.verdict)) }
        }
        func pace(_ v: [Double], _ unit: String) { if let m = v.isEmpty ? nil : v.sorted()[v.count / 2] { out.append(String(format: "\nA take without speech usually stays %.1f %@ (%@)", m, unit, count(v.count, "video"))) } }
        pace(lessons.suffix(8).compactMap(\.beats), "beats"); pace(lessons.suffix(8).compactMap(\.seconds), "seconds")
        let r = reasons()
        if !r.isEmpty { out.append("\nCuts:") }
        for r in r {
            let ask = r.proposed >= 4 && 2 * r.stayed < r.proposed ? "  <- mostly put back, stop proposing it" : ""
            out.append("  \"\(r.why)\": \(r.stayed) of \(r.proposed) stayed\(ask)")
        }
        let words = spellings().sorted { $0.key < $1.key }.map { "\($0.key) → \($0.value)" }
        if !words.isEmpty { out.append("\nSpellings: " + words.joined(separator: ", ")) }
        let back = lessons.flatMap(\.restored).suffix(8), gone = lessons.flatMap(\.removed).suffix(8)
        if !back.isEmpty { out.append("\nPut back by the person:\n" + back.map { "  + \($0)" }.joined(separator: "\n")) }
        if !gone.isEmpty { out.append("\nTaken out by the person:\n" + gone.map { "  - \($0)" }.joined(separator: "\n")) }
        return out.joined(separator: "\n")
    }
}
