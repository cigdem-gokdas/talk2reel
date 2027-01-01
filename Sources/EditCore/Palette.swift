import Foundation

/// Colours for captions and graphics, taken from the recording, so they look as if they belong to that room and that person.
public struct Palette: Equatable, Sendable {
    public var paper: String, ink: String, accent: String, active: String

    /// `pixels` are red, green, blue from 0 to 1, from all over the recording.
    public init?(_ pixels: [(Double, Double, Double)]) {
        guard pixels.count >= 50 else { return nil }
        // What a designer would pick: not the colour of the wall, but the small vivid thing in the room, a mug or a scarf.
        // Skin and wood are in every video, so they say little about this one.
        var area = [Double](repeating: 0, count: 24), vivid = [Double](repeating: 0, count: 24), tint = [Double](repeating: 0, count: 24), light = 0.0
        for (r, g, b) in pixels {
            let (h, s, l) = Palette.hsl(r, g, b), chroma = max(r, g, b) - min(r, g, b)
            light += 0.2126 * r + 0.7152 * g + 0.0722 * b
            guard chroma > 0.2, !(h > 8 && h < 42 && (s < 0.75 || l < 0.35)) else { continue }
            let k = min(23, Int(h / 15))
            area[k] += 1 / Double(pixels.count); vivid[k] += chroma; tint[k] += chroma * h
        }
        light /= Double(pixels.count)
        // Neighbouring hues are one colour. A few stray pixels are none, and what fills the room would vanish in it.
        func around(_ v: [Double], _ k: Int) -> Double { v[k] + v[(k + 1) % 24] + v[(k + 23) % 24] }
        func strength(_ k: Int) -> Double { area[k] == 0 ? 0 : vivid[k] / (area[k] * Double(pixels.count)) * min(1, around(area, k) / 0.01) }
        let real = (0..<24).filter { area[$0] > 0.0015 }, small = real.filter { around(area, $0) < 0.12 }
        let best = (small.isEmpty ? real : small).max { strength($0) < strength($1) }
        let hue = best.map { tint[$0] / vivid[$0] } ?? 0, s = best == nil ? 0.0 : 1.0
        // A dark video gets dark pages: a bright one would hit the eye like a lamp.
        let dark = light < 0.42
        paper = Palette.hex(hue, 0.12 * s, dark ? 0.10 : 0.95)
        ink = Palette.hex(hue, 0.10 * s, dark ? 0.95 : 0.11)
        accent = Palette.hex(hue, 0.75 * s, dark ? 0.48 : 0.62)
        // Captions stand on a dark outline, whatever the video is.
        active = best != nil ? Palette.hex(hue, 0.90, 0.78) : "#FFFFFF"
    }

    static func hsl(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let top = max(r, g, b), low = min(r, g, b), d = top - low, l = (top + low) / 2
        if d < 1e-6 { return (0, 0, l) }
        let h = top == r ? (g - b) / d : top == g ? (b - r) / d + 2 : (r - g) / d + 4
        return ((h * 60 + 360).truncatingRemainder(dividingBy: 360), d / (1 - abs(2 * l - 1)), l)
    }
    static func hex(_ h: Double, _ s: Double, _ l: Double) -> String {
        func part(_ n: Double) -> Int {
            let k = (n + h / 30).truncatingRemainder(dividingBy: 12)
            return Int((255 * (l - s * min(l, 1 - l) * max(-1, min(k - 3, 9 - k, 1)))).rounded())
        }
        return String(format: "#%02X%02X%02X", part(0), part(8), part(4))
    }
}

extension Style {
    /// Colours the person has not decided follow the recording.
    public func colour(_ s: inout Settings, from p: Palette) {
        let theirs = Set(decided().map(\.name))
        for (name, value) in [("paper", p.paper), ("ink", p.ink), ("accent", p.accent), ("captionActive", p.active)] where !theirs.contains(name) { s.set(name, value) }
    }
}
