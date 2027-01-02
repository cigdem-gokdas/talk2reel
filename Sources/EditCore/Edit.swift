import Foundation

/// A word the recogniser heard, a sound it could not name (an "ııı", a cough), or a piece of a silence in which something may be seen.
public struct Item: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case word, sound, quiet }
    public var id: Int
    public var kind: Kind
    public var text: String
    public var start: Double
    public var end: Double
    public init(id: Int, kind: Kind, text: String, start: Double, end: Double) {
        self.id = id; self.kind = kind; self.text = text; self.start = start; self.end = end
    }
}

/// Items `from` to `to` (both included) leave the video.
public struct Cut: Codable, Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var why: String
    public init(from: Int, to: Int, why: String = "") { self.from = from; self.to = to; self.why = why }
}

/// Silent moments that stay because of what is seen in them.
public struct Keep: Codable, Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var why: String
    public init(from: Int, to: Int, why: String = "") { self.from = from; self.to = to; self.why = why }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["from", "to", "why"])
        from = try c.decode(Int.self, forKey: Name("from")); to = try c.get("to", from); why = try c.get("why", "")
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var width = 1080
    public var height = 1920
    public var fps = 30
    /// Longer silences are shortened to this many seconds.
    public var maxPause = 0.35
    /// Size change between neighbouring shots, so a cut looks meant. 1 turns it off.
    public var zoom = 1.06
    /// Integrated loudness of the result, in LUFS.
    public var loudness = -14.0
    public var captions = true
    public var captionWords = 4
    /// For a picture whose short side is 1080.
    public var captionSize = 82.0
    /// Height of the caption, 0 is the top edge and 1 the bottom.
    public var captionY = 0.70
    public var captionColor = "#FFFFFF"
    public var captionActive = "#FFE08A"
    /// A font on this Mac. Empty is the rounded system font.
    public var captionFont = ""
    public var captionUpper = false
    /// Colour of a plate behind the caption. Empty is an outline instead.
    public var captionBox = ""
    /// Colours of the recording: none, warm, cool, vivid, soft, mono.
    public var look = "none"
    /// Colours of the drawn graphics.
    public var paper = "#FFF8EC"
    public var ink = "#2F2A26"
    public var accent = "#FFD27A"
    /// Roundness of plates in percent of their width, 0 is a sharp corner.
    public var corner = 1.0
    /// true: cards stand on a plate. false: the words stand on the picture itself.
    public var plate = false
    public init() {}

    /// One setting by its name, so style rules, habits and files all go through the same list.
    public struct Field: @unchecked Sendable {
        public let name: String
        public let get: (Settings) -> String
        let set: (inout Settings, String) -> Bool
        let read: (inout Settings, KeyedDecodingContainer<Name>) throws -> Void
        init<V: LosslessStringConvertible & Codable>(_ name: String, _ key: WritableKeyPath<Settings, V>) {
            self.name = name
            get = { String($0[keyPath: key]) }
            set = { s, text in guard let v = V(text) else { return false }; s[keyPath: key] = v; return true }
            read = { s, c in if let v = try c.decodeIfPresent(V.self, forKey: Name(name)) { s[keyPath: key] = v } }
        }
    }
    public static let fields: [Field] = [
        Field("width", \.width), Field("height", \.height), Field("fps", \.fps), Field("maxPause", \.maxPause), Field("zoom", \.zoom),
        Field("loudness", \.loudness), Field("captions", \.captions), Field("captionWords", \.captionWords), Field("captionSize", \.captionSize),
        Field("captionY", \.captionY), Field("captionColor", \.captionColor), Field("captionActive", \.captionActive), Field("captionFont", \.captionFont),
        Field("captionUpper", \.captionUpper), Field("captionBox", \.captionBox), Field("look", \.look), Field("paper", \.paper), Field("ink", \.ink), Field("accent", \.accent),
        Field("corner", \.corner), Field("plate", \.plate),
    ]
    public subscript(name: String) -> String? { Settings.fields.first { $0.name == name }?.get(self) }
    /// False when there is no such setting or the value does not fit it.
    @discardableResult public mutating func set(_ name: String, _ value: String) -> Bool {
        Settings.fields.first { $0.name == name }?.set(&self, value) ?? false
    }
    /// What is left out keeps its default, so older files still open. A misspelled name is an error, not a silent nothing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(Settings.fields.map(\.name))
        for f in Settings.fields { try f.read(&self, c) }
    }

    func problems() -> [String] {
        var out: [String] = []
        if width < 16 || height < 16 || width % 2 != 0 || height % 2 != 0 { out.append("width and height must be even and at least 16") }
        if !(1...120).contains(fps) { out.append("fps must be between 1 and 120") }
        if maxPause < 0.05 { out.append("maxPause must be at least 0.05") }
        if !(1...2).contains(zoom) { out.append("zoom must be between 1 and 2") }
        if captionWords < 1 { out.append("captionWords must be at least 1") }
        if captionSize <= 0 { out.append("captionSize must be above 0") }
        if !(0...10).contains(corner) { out.append("corner must be between 0 and 10") }
        if !Settings.looks.contains(look) { out.append("look must be one of " + Settings.looks.joined(separator: ", ")) }
        for (name, c) in [("captionColor", captionColor), ("captionActive", captionActive), ("captionBox", captionBox), ("paper", paper), ("ink", ink), ("accent", accent)]
        where !(c.isEmpty && name == "captionBox") && c.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) == nil { out.append("\(name) must look like #FFE08A") }
        return out
    }
    public static let looks = ["none", "warm", "cool", "vivid", "soft", "mono"]
}

public struct Name: CodingKey {
    public var stringValue: String
    public var intValue: Int? { nil }
    public init(_ s: String) { stringValue = s }
    public init?(stringValue: String) { self.stringValue = stringValue }
    public init?(intValue: Int) { nil }
}
extension Decoder {
    func only(_ known: [String]) throws -> KeyedDecodingContainer<Name> {
        let c = try container(keyedBy: Name.self)
        if let odd = c.allKeys.first(where: { !known.contains($0.stringValue) }) {
            throw DecodingError.dataCorrupted(.init(codingPath: codingPath, debugDescription: "\"\(odd.stringValue)\" is not known here. Known: \(known.joined(separator: ", "))"))
        }
        return c
    }
}
extension KeyedDecodingContainer where Key == Name {
    func get<V: Decodable>(_ name: String, _ normal: V) throws -> V { try decodeIfPresent(V.self, forKey: Name(name)) ?? normal }
}

/// The whole edit. This file is the only thing Claude or a person changes.
public struct Edit: Codable, Sendable {
    public var source: String
    public var language: String
    public var duration: Double
    public var items: [Item]
    public var cuts: [Cut] = []
    public var keeps: [Keep] = []
    /// Item id to corrected spelling, only for the captions.
    public var fixes: [String: String] = [:]
    public var shots: [Shot] = []
    public var transitions: [Transition] = []
    public var zooms: [Zoom] = []
    public var music: [Music] = []
    public var chapters: [Chapter] = []
    /// Several recordings in one edit. Empty: only `source`.
    public var clips: [Recording] = []
    /// Pieces chosen by the picture, in the order of the result. Empty: everything that was not cut.
    public var takes: [Take] = []
    public var settings = Settings()

    public init(source: String, language: String, duration: Double, items: [Item]) {
        self.source = source; self.language = language; self.duration = duration; self.items = items
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["source", "language", "duration", "items", "cuts", "keeps", "fixes", "shots", "transitions", "zooms", "music", "chapters", "clips", "takes", "settings"])
        source = try c.decode(String.self, forKey: Name("source")); clips = try c.get("clips", []); takes = try c.get("takes", []); language = try c.decode(String.self, forKey: Name("language"))
        duration = try c.decode(Double.self, forKey: Name("duration")); items = try c.decode([Item].self, forKey: Name("items"))
        cuts = try c.get("cuts", []); keeps = try c.get("keeps", []); fixes = try c.get("fixes", [:])
        shots = try c.get("shots", []); transitions = try c.get("transitions", []); zooms = try c.get("zooms", []); music = try c.get("music", []); chapters = try c.get("chapters", [])
        settings = try c.get("settings", Settings())
    }

    /// A silence leaves by itself, unless `keeps` names it. A cut is stronger than a keep.
    public func isCut(_ item: Item) -> Bool {
        cuts.contains { $0.from <= item.id && item.id <= $0.to } || (item.kind == .quiet && !keeps.contains { $0.from <= item.id && item.id <= $0.to })
    }
    public func text(_ item: Item) -> String { fixes[String(item.id)] ?? item.text }

    /// Mistakes in a hand-written edit, in words a person can act on.
    public func problems() -> [String] {
        var out: [String] = []
        let ids = Set(items.map(\.id))
        for c in cuts {
            if c.from > c.to { out.append("cut \(c.from)-\(c.to) runs backwards") }
            if !ids.contains(c.from) || !ids.contains(c.to) { out.append("cut \(c.from)-\(c.to) names an item that does not exist") }
        }
        for k in keeps where !items.contains(where: { $0.kind == .quiet && k.from <= $0.id && $0.id <= k.to }) { out.append("keep \(k.from)-\(k.to) names no silence. Words stay without it") }
        for k in fixes.keys where Int(k).map(ids.contains) != true { out.append("fix \"\(k)\" names an item that does not exist") }
        if takes.isEmpty, items.allSatisfy(isCut) { out.append("everything is cut, nothing is left to render") }
        return out + takeProblems() + extraProblems() + settings.problems()
    }
}
