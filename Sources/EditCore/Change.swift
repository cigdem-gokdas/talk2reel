import Foundation

/// A change to an edit in one short line, so that nobody has to read or write the long file:
/// `cut 12-15 repeated`, `uncut 12-15`, `keep 33 holds up the cup`, `unkeep 33`, `fix 37 Vikimedya`, `set captions=false`,
/// `add shots {…}`, `replace takes 3 {…}`, `remove zooms 1`, `takes […]`.
extension Edit {
    public struct Unclear: Error, CustomStringConvertible { public let description: String; init(_ d: String) { description = d } }
    public static let lists = ["shots", "transitions", "zooms", "music", "chapters", "takes"]

    /// All lines or none: an edit is never left half changed.
    public func changed(_ lines: [String]) throws -> Edit {
        var new = self, wrong: [String] = []
        for l in lines.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !l.isEmpty && !l.hasPrefix("#") {
            do { try new.change(l) } catch { wrong.append("\(l.prefix(80)): \(Self.reason(error))") }
        }
        // What was wrong before is not the fault of these lines.
        let before = Set(problems())
        if wrong.isEmpty { wrong = new.problems().filter { !before.contains($0) } }
        if !wrong.isEmpty { throw Mistakes(list: wrong) }
        return new
    }

    private static func reason(_ e: Error) -> String {
        guard let d = e as? DecodingError else { return "\(e)" }
        switch d {
        case .dataCorrupted(let c): return c.debugDescription
        case .keyNotFound(let k, _): return "\"\(k.stringValue)\" is missing"
        case .typeMismatch(_, let c), .valueNotFound(_, let c): return (c.codingPath.last.map { "\($0.stringValue): " } ?? "") + c.debugDescription
        @unknown default: return "\(e)"
        }
    }

    private mutating func change(_ line: String) throws {
        let parts = line.split(maxSplits: 2, whereSeparator: \.isWhitespace).map(String.init), verb = parts[0]
        let rest = line.dropFirst(verb.count).trimmingCharacters(in: .whitespaces), second = parts.count > 1 ? parts[1] : "", third = parts.count > 2 ? parts[2] : ""
        switch verb {
        case "cut" where third.first?.isNumber == true, "keep" where third.first?.isNumber == true: throw Unclear("write the numbers without spaces: 9,14,22-23")
        case "cut":
            for r in try ranges(second) { cuts.removeAll { $0.from == r.lowerBound && $0.to == r.upperBound }; cuts.append(Cut(from: r.lowerBound, to: r.upperBound, why: third)) }
            cuts.sort { $0.from < $1.from }
        case "uncut":
            for r in try ranges(second) { uncut(r) }
        case "keep":
            for r in try ranges(second) {
                uncut(r); keeps.removeAll { $0.from == r.lowerBound && $0.to == r.upperBound }
                keeps.append(Keep(from: r.lowerBound, to: r.upperBound, why: third))
            }
            keeps.sort { $0.from < $1.from }
        case "unkeep":
            for r in try ranges(second) { keeps = keeps.flatMap { k in Self.without(r, k.from, k.to).map { Keep(from: $0.0, to: $0.1, why: k.why) } } }
        case "fix":
            guard let n = Int(second) else { throw Unclear("fix needs the number of one word and its right spelling") }
            fixes[String(n)] = third.isEmpty ? nil : third
        case "set":
            // A value may hold spaces, such as the name of a font: it goes on until the next name=.
            var pairs: [(String, String)] = []
            for w in rest.split(separator: " ").map(String.init) {
                if let i = w.firstIndex(of: "="), settings[String(w[..<i])] != nil { pairs.append((String(w[..<i]), String(w[w.index(after: i)...]))) }
                else if w.contains("=") || pairs.isEmpty { throw Unclear("\"\(w)\" is not setting=value. Known: " + Settings.fields.map(\.name).joined(separator: ", ")) }
                else { pairs[pairs.count - 1].1 += " " + w }
            }
            for (k, v) in pairs where !settings.set(k, v) { throw Unclear("\"\(v)\" does not fit \(k)") }
        case "add", "replace", "remove":
            guard Self.lists.contains(second) else { throw Unclear("\(verb) what? One of " + Self.lists.joined(separator: ", ")) }
            if verb == "add" { try list(second, at: nil, third); return }
            let p = third.split(maxSplits: 1, whereSeparator: \.isWhitespace).map(String.init)
            guard let n = p.first.flatMap(Int.init), n >= 1, n <= count(second) else { throw Unclear("\(second) has \(count(second)) entries, counted from 1") }
            if verb == "replace", p.count < 2 { throw Unclear("the new entry is missing") }
            try list(second, at: n - 1, verb == "remove" ? nil : p[1])
        case _ where Self.lists.contains(verb): try whole(verb, rest)
        default: throw Unclear("not known. Use cut, uncut, keep, unkeep, fix, set, add, replace, remove, or a whole list: " + Self.lists.joined(separator: ", "))
        }
    }

    /// "9", "12-15", "9,14,22-23"
    private func ranges(_ s: String) throws -> [ClosedRange<Int>] {
        let out = s.split(separator: ",").compactMap { p -> ClosedRange<Int>? in
            let n = p.split(separator: "-").compactMap { Int($0) }
            return n.count == 1 && !p.contains("-") ? n[0]...n[0] : n.count == 2 && n[0] <= n[1] ? n[0]...n[1] : nil
        }
        if out.isEmpty || out.count != s.split(separator: ",").count { throw Unclear("\"\(s)\" is no number. Write 9 or 12-15 or 9,14,22-23") }
        return out
    }
    private static func without(_ r: ClosedRange<Int>, _ a: Int, _ b: Int) -> [(Int, Int)] {
        if b < r.lowerBound || a > r.upperBound { return [(a, b)] }
        return [(a, r.lowerBound - 1), (r.upperBound + 1, b)].filter { $0.0 <= $0.1 }
    }
    private mutating func uncut(_ r: ClosedRange<Int>) { cuts = cuts.flatMap { c in Self.without(r, c.from, c.to).map { Cut(from: $0.0, to: $0.1, why: c.why) } } }

    private func count(_ name: String) -> Int {
        switch name { case "shots": shots.count; case "transitions": transitions.count; case "zooms": zooms.count; case "music": music.count; case "chapters": chapters.count; default: takes.count }
    }
    private mutating func list(_ name: String, at i: Int?, _ json: String?) throws {
        func put<T: Decodable>(_ key: WritableKeyPath<Edit, [T]>) throws {
            let new = try json.map { try JSONDecoder().decode(T.self, from: Data($0.utf8)) }
            if let i, let new { self[keyPath: key][i] = new } else if let i { self[keyPath: key].remove(at: i) } else if let new { self[keyPath: key].append(new) }
        }
        switch name { case "shots": try put(\.shots); case "transitions": try put(\.transitions); case "zooms": try put(\.zooms); case "music": try put(\.music); case "chapters": try put(\.chapters); default: try put(\.takes) }
    }
    private mutating func whole(_ name: String, _ json: String) throws {
        func put<T: Decodable>(_ key: WritableKeyPath<Edit, [T]>) throws { self[keyPath: key] = try JSONDecoder().decode([T].self, from: Data(json.utf8)) }
        switch name { case "shots": try put(\.shots); case "transitions": try put(\.transitions); case "zooms": try put(\.zooms); case "music": try put(\.music); case "chapters": try put(\.chapters); default: try put(\.takes) }
    }

    /// Everything that was decided, without the words: lines as `change` takes them.
    public func decisions() -> [String] {
        func span(_ a: Int, _ b: Int) -> String { a == b ? "\(a)" : "\(a)-\(b)" }
        var out = cuts.map { "cut \(span($0.from, $0.to)) \($0.why)" } + keeps.map { "keep \(span($0.from, $0.to)) \($0.why)" }
        out += fixes.sorted { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }.map { "fix \($0.key) \($0.value)" }
        func list<T: Encodable>(_ name: String, _ v: [T]) { for (i, x) in v.enumerated() { out.append("\(name) \(i + 1) " + Self.brief(x)) } }
        list("shots", shots); list("transitions", transitions); list("zooms", zooms); list("music", music); list("chapters", chapters); list("takes", takes)
        let usual = Settings(settings.shape), other = Settings.fields.filter { $0.get(settings) != $0.get(usual) }
        out.append("set " + (["width", "height"] + other.map(\.name).filter { !["width", "height"].contains($0) }).map { "\($0)=\(settings[$0] ?? "")" }.joined(separator: " "))
        return out.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// One entry as JSON, without what stands there by itself.
    static func brief<T: Encodable>(_ x: T) -> String {
        guard let d = try? JSONEncoder().encode(x), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return "" }
        let first = ["clip", "from", "to", "before", "take", "after", "beats", "seconds", "file", "kind", "title"]
        func text(_ v: Any) -> String {
            if let n = v as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() ? (n.boolValue ? "true" : "false") : n.doubleValue == n.doubleValue.rounded() ? "\(n.intValue)" : "\(n.doubleValue)" }
            if let a = v as? [Any] { return "[" + a.map(text).joined(separator: ", ") + "]" }
            if let m = v as? [String: Any] { return "{" + m.sorted { $0.key < $1.key }.map { text($0.key) + ": " + text($0.value) }.joined(separator: ", ") + "}" }
            let s = (try? JSONEncoder().encode("\(v)")).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
            return s.replacingOccurrences(of: "\\/", with: "/")
        }
        let none: [String: Double] = ["speed": 1, "volume": 1, "push": 1, "after": 0, "start": 0]
        let kept = o.filter { k, v in
            if let s = v as? String { return !s.isEmpty }
            if let a = v as? [Any] { return !a.isEmpty }
            if let m = v as? [String: Any] { return !m.isEmpty }
            if k == "talk" { return (v as? Bool) == true }
            if k == "seconds" { return (v as? Double) != 0 }
            if T.self == Shot.self, k == "from" || k == "to", o["take"] != nil { return false }
            return none[k].map { (v as? Double) != $0 } ?? true
        }
        let keys = kept.keys.sorted { a, b in (first.firstIndex(of: a) ?? 99, a) < (first.firstIndex(of: b) ?? 99, b) }
        return "{" + keys.map { "\"\($0)\": " + text(kept[$0]!) }.joined(separator: ", ") + "}"
    }
}

/// One line of the transcript: a sentence, or a silence.
public struct Line: Equatable, Sendable {
    public var from: Int, to: Int
    public var start: Double, end: Double
    public var text: String
}

extension Edit {
    /// Sentences with the numbers of their first and last item. What is cut stands in brackets with its own numbers, a noise too, so both can be named without opening the words.
    public func lines() -> [Line] {
        var groups: [[Item]] = []
        for i in items {
            // The recogniser sometimes writes no full stop for a minute. Then a long line ends where the speaker breathes.
            let long = groups.last?.count ?? 0, breath = groups.last?.last.map { $0.kind == .sound || i.start - $0.end > 0.2 } ?? false
            if long < 30, !(long >= 10 && breath && i.kind == .word), let l = groups.last?.last, i.kind != .quiet, l.kind != .quiet, clipOf(l) == clipOf(i), i.start - l.end <= 0.7, !(l.kind == .word && ".?!…".contains(l.text.last ?? " ")) { groups[groups.count - 1].append(i) } else { groups.append([i]) }
        }
        return groups.map { g in
            var text: [String] = [], k = 0
            while k < g.count {
                let i = g[k]
                if i.kind == .quiet { text.append((isCut(i) ? "x " : "") + String(format: "(silence %.1fs%@)", i.end - i.start, i.text.isEmpty ? "" : ", the picture " + i.text)); k += 1; continue }
                if isCut(i) {
                    var e = k; while e + 1 < g.count, isCut(g[e + 1]) { e += 1 }
                    text.append("[x \(i.id == g[e].id ? "\(i.id)" : "\(i.id)-\(g[e].id)"): " + g[k...e].map { $0.kind == .word ? self.text($0) : "sound" }.joined(separator: " ") + "]")
                    k = e + 1; continue
                }
                text.append(i.kind == .word ? self.text(i) : String(format: "(%d: %@ %.1fs)", i.id, i.text.isEmpty ? "sound" : i.text, i.end - i.start)); k += 1
            }
            return Line(from: g[0].id, to: g.last!.id, start: g[0].start, end: g.last!.end, text: text.joined(separator: " "))
        }
    }
    private func clipOf(_ i: Item) -> Int { clips.lastIndex { $0.start <= i.start + 1e-6 } ?? 0 }

    /// What is heard in the result, as somebody would read it. `spans`: for takes, which may have another order.
    public func reading(_ spans: [Span] = []) -> [String] {
        var said = items.filter { $0.kind == .word && !isCut($0) }
        if !spans.isEmpty { said = said.compactMap { i in outputTime((i.start + i.end) / 2, spans).map { ($0, i) } }.sorted { $0.0 < $1.0 }.map(\.1) }
        var out: [[String]] = [], last: Item?
        for i in said {
            let new = last.map { ".?!…".contains(text($0).last ?? " ") || clipOf($0) != clipOf(i) || i.start < $0.start || i.start - $0.end > 0.7 && i.id == $0.id + 1 } ?? true
            if new { out.append([text(i)]) } else { out[out.count - 1].append(text(i)) }
            last = i
        }
        return out.map { $0.joined(separator: " ") }
    }
}
