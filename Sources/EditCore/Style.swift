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

    public init(proposal: Edit, final: Edit) throws {
        guard proposal.items == final.items else { throw NotTheSame() }
        id = "\(URL(fileURLWithPath: final.source).lastPathComponent)-\(final.items.count)-\(String(format: "%.2f", final.duration))"
        settings = final.settings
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

/// Everything learned so far. A thing counts once it happened in two videos: one time is a mood, two are a habit.
public struct Style: Codable, Equatable, Sendable {
    public var lessons: [Lesson] = []
    public init() {}

    /// A video that is learned again replaces its old lesson.
    public mutating func learn(_ l: Lesson) {
        lessons.removeAll { $0.id == l.id }
        lessons.append(l)
        lessons = Array(lessons.suffix(30))
    }

    /// Settings a new video starts with. The size and frame rate belong to the platform, not to the person.
    public func start() -> Settings {
        var s = Settings()
        func take<V: Equatable>(_ key: WritableKeyPath<Settings, V>) {
            for (a, b) in zip(lessons, lessons.dropFirst()) where a.settings[keyPath: key] == b.settings[keyPath: key] { s[keyPath: key] = b.settings[keyPath: key] }
        }
        take(\.maxPause); take(\.zoom); take(\.captions); take(\.captionWords); take(\.captionSize); take(\.captionY); take(\.captionColor); take(\.captionActive)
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

    /// Gives a new edit its start.
    public func apply(to edit: inout Edit) {
        edit.settings = start()
        let known = spellings()
        for i in edit.items where i.kind == .word {
            if let right = known[plain(i.text)] {
                let end = i.text.reversed().prefix { ".,?!…".contains($0) }.reversed()
                edit.fixes[String(i.id)] = right.last.map { ".,?!…".contains($0) } == true ? right : right + String(end)
            }
        }
    }

    public func summary() -> String {
        if lessons.isEmpty { return "Nothing learned yet. After a video is right: talk2reel learn VIDEO.edit.json" }
        var out = ["Learned from \(lessons.count) video\(lessons.count == 1 ? "" : "s"). A habit counts from the second time."]
        let s = start(), d = Settings()
        var set: [String] = []
        if s.maxPause != d.maxPause { set.append("maxPause \(s.maxPause)") }
        if s.zoom != d.zoom { set.append("zoom \(s.zoom)") }
        if s.captions != d.captions { set.append("captions \(s.captions)") }
        if s.captionWords != d.captionWords { set.append("captionWords \(s.captionWords)") }
        if s.captionSize != d.captionSize { set.append("captionSize \(s.captionSize)") }
        if s.captionY != d.captionY { set.append("captionY \(s.captionY)") }
        if s.captionColor != d.captionColor { set.append("captionColor \(s.captionColor)") }
        if s.captionActive != d.captionActive { set.append("captionActive \(s.captionActive)") }
        out.append("Settings a new video starts with: " + (set.isEmpty ? "the defaults" : set.joined(separator: ", ")))
        for r in reasons() {
            let ask = r.proposed >= 4 && 2 * r.stayed < r.proposed ? "  <- mostly put back, stop proposing it" : ""
            out.append("Cuts for \"\(r.why)\": \(r.stayed) of \(r.proposed) stayed\(ask)")
        }
        let words = spellings().sorted { $0.key < $1.key }.map { "\($0.key) → \($0.value)" }
        if !words.isEmpty { out.append("Spellings: " + words.joined(separator: ", ")) }
        let back = lessons.flatMap(\.restored).suffix(8), gone = lessons.flatMap(\.removed).suffix(8)
        if !back.isEmpty { out.append("Put back by the person:\n" + back.map { "  + \($0)" }.joined(separator: "\n")) }
        if !gone.isEmpty { out.append("Taken out by the person:\n" + gone.map { "  - \($0)" }.joined(separator: "\n")) }
        return out.joined(separator: "\n")
    }
}
