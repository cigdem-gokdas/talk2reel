import Foundation

/// A word the recogniser heard, or a sound it could not name (an "ııı", a cough).
public struct Item: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case word, sound }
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
    public var captionSize = 82.0
    /// Height of the caption, 0 is the top edge and 1 the bottom.
    public var captionY = 0.70
    public var captionColor = "#FFFFFF"
    public var captionActive = "#FFE08A"
    public init() {}
}

/// The whole edit. This file is the only thing Claude or a person changes.
public struct Edit: Codable, Sendable {
    public var source: String
    public var language: String
    public var duration: Double
    public var items: [Item]
    public var cuts: [Cut] = []
    /// Item id to corrected spelling, only for the captions.
    public var fixes: [String: String] = [:]
    public var settings = Settings()

    public init(source: String, language: String, duration: Double, items: [Item]) {
        self.source = source; self.language = language; self.duration = duration; self.items = items
    }

    public func isCut(_ item: Item) -> Bool { cuts.contains { $0.from <= item.id && item.id <= $0.to } }
    public func text(_ item: Item) -> String { fixes[String(item.id)] ?? item.text }

    /// Mistakes in a hand-written edit, in words a person can act on.
    public func problems() -> [String] {
        var out: [String] = []
        let ids = Set(items.map(\.id))
        for c in cuts {
            if c.from > c.to { out.append("cut \(c.from)-\(c.to) runs backwards") }
            if !ids.contains(c.from) || !ids.contains(c.to) { out.append("cut \(c.from)-\(c.to) names an item that does not exist") }
        }
        for k in fixes.keys where Int(k).map(ids.contains) != true { out.append("fix \"\(k)\" names an item that does not exist") }
        if items.allSatisfy(isCut) { out.append("everything is cut, nothing is left to render") }
        let s = settings
        if s.width < 16 || s.height < 16 || s.width % 2 != 0 || s.height % 2 != 0 { out.append("width and height must be even and at least 16") }
        if !(1...120).contains(s.fps) { out.append("fps must be between 1 and 120") }
        if s.maxPause < 0.05 { out.append("maxPause must be at least 0.05") }
        if !(1...2).contains(s.zoom) { out.append("zoom must be between 1 and 2") }
        if s.captionWords < 1 { out.append("captionWords must be at least 1") }
        return out
    }
}
