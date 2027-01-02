import Foundation

/// One of several recordings in an edit. They lie one after another on one long line of time, where all items have their places.
public struct Recording: Codable, Equatable, Sendable {
    public var file: String
    /// Where it begins on that line.
    public var start: Double
    public var length: Double
    /// When the same song is heard in it: the second of the song at which this recording begins.
    public var offset: Double?
    public init(file: String, start: Double, length: Double, offset: Double? = nil) { self.file = file; self.start = start; self.length = length; self.offset = offset }
    public var photo: Bool { Self.isPhoto(file) }
    public static func isPhoto(_ name: String) -> Bool { ["jpg", "jpeg", "png", "heic", "webp", "tif", "tiff"].contains((name as NSString).pathExtension.lowercased()) }
}

/// A piece of a recording, chosen by what is seen. Takes follow each other in the order of the list.
public struct Take: Codable, Equatable, Sendable {
    /// Number of the recording, from 1.
    public var clip: Int
    /// Seconds of the recording itself. Without `from` a recording that knows its place in the song runs along with the music.
    public var from: Double?
    public var to: Double?
    /// Length in the result: in beats of the music, or in seconds.
    public var beats: Int?
    public var seconds: Double?
    /// 0.5 is slow motion, 2 is twice as fast.
    public var speed = 1.0
    /// How loud its own sound is, 0 to 1.
    public var volume = 1.0
    /// true: cut like speech, so silences and `cuts` leave it.
    public var talk = false
    /// The picture comes closer until the end of the take. Below 1 it goes away.
    public var push = 1.0
    /// The point that stays in the frame: from the left and from the top, 0 to 1. Empty: what the tool finds.
    public var focus: [Double] = []
    /// How it begins: one of the transitions, or nothing for a plain cut.
    public var enter = ""
    public var sound = ""
    public var why = ""
    public init(clip: Int, from: Double? = nil, to: Double? = nil, beats: Int? = nil, seconds: Double? = nil) { self.clip = clip; self.from = from; self.to = to; self.beats = beats; self.seconds = seconds }
    public init(from decoder: Decoder) throws {
        let c = try decoder.only(["clip", "from", "to", "beats", "seconds", "speed", "volume", "talk", "push", "focus", "enter", "sound", "why"])
        clip = try c.get("clip", 1); from = try c.get("from", nil); to = try c.get("to", nil); beats = try c.get("beats", nil); seconds = try c.get("seconds", nil)
        speed = try c.get("speed", 1); volume = try c.get("volume", 1); talk = try c.get("talk", false); push = try c.get("push", 1); focus = try c.get("focus", [])
        enter = try c.get("enter", ""); sound = try c.get("sound", ""); why = try c.get("why", "")
    }
}

public struct Mistakes: Error, CustomStringConvertible {
    public let list: [String]
    public var description: String { "the edit has mistakes:\n- " + list.joined(separator: "\n- ") }
}

extension Edit {
    /// The recordings, also when there is only one.
    public var recordings: [Recording] { clips.isEmpty ? [Recording(file: source, start: 0, length: duration)] : clips }

    func takeProblems() -> [String] {
        var out: [String] = []
        for (i, t) in takes.enumerated() {
            let n = "take \(i + 1)"
            guard recordings.indices.contains(t.clip - 1) else { out.append("\(n): there is no clip \(t.clip)"); continue }
            let r = recordings[t.clip - 1]
            if !(0.1...16).contains(t.speed) { out.append("\(n): speed must be between 0.1 and 16") }
            if !(0...1).contains(t.volume) { out.append("\(n): volume must be between 0 and 1") }
            if !(0.5...2.5).contains(t.push) { out.append("\(n): push must be between 0.5 and 2.5") }
            if !t.focus.isEmpty, t.focus.count != 2 || !t.focus.allSatisfy((0...1).contains) { out.append("\(n): focus is two numbers between 0 and 1, from the left and from the top") }
            if !t.enter.isEmpty, !(Transition.around + Transition.after).contains(t.enter) { out.append("\(n): enter \"\(t.enter)\" is not one of " + (Transition.around + Transition.after).joined(separator: ", ")) }
            if !t.sound.isEmpty, !soundNames.contains(t.sound) { out.append("\(n): sound \"\(t.sound)\" is not one of " + soundNames.joined(separator: ", ")) }
            if let a = t.from, a < 0 || a >= r.length { out.append("\(n): from \(a) lies outside clip \(t.clip), which is \(String(format: "%.1f", r.length)) s long") }
            if let a = t.from, let b = t.to, b <= a { out.append("\(n): to must be later than from") }
            if let b = t.beats, b < 1 { out.append("\(n): beats must be at least 1") }
            if t.talk, t.speed != 1 { out.append("\(n): speech keeps its speed, take away talk or speed") }
            if !t.talk, [t.to != nil && t.from != nil, t.beats != nil, t.seconds != nil].filter({ $0 }).count != 1 { out.append("\(n): needs its length in exactly one way: from and to, or beats, or seconds") }
            if t.beats != nil, music.isEmpty { out.append("\(n): beats need music") }
            if t.from == nil, !t.talk, r.offset == nil, !r.photo { out.append("\(n): needs from, because clip \(t.clip) has no place in the music") }
        }
        return out
    }

    /// The parts that stay, in the order of the result, and the edit in which every item knows whether it is heard.
    /// `beats` are the beats of the music in its own seconds.
    public func planned(_ env: Envelope, beats: [Double] = []) throws -> (edit: Edit, spans: [Span]) {
        let wrong = problems()
        if !wrong.isEmpty { throw Mistakes(list: wrong) }
        if takes.isEmpty { return (self, inside(keepSpans(self, env))) }
        let fps = Double(settings.fps), frame = 1 / fps
        var spoken = self; spoken.takes = []
        let speech = takes.contains(where: \.talk) ? inside(keepSpans(spoken, env)) : []
        let first = music.first?.start ?? 0, grid = beats.map { $0 - first }
        var spans: [Span] = [], at = 0, bad: [String] = []
        for (n, t) in takes.enumerated() {
            let r = recordings[t.clip - 1], now = Double(at) / fps
            if t.talk {
                let a = r.start + (t.from ?? 0), b = r.start + min(r.length, t.to ?? r.length)
                let part = speech.compactMap { s -> Span? in
                    var p = s; p.start = (max(s.start, a) * fps).rounded() / fps; p.end = (min(s.end, b) * fps).rounded() / fps; p.take = n + 1; p.volume = t.volume
                    return p.end - p.start > 1.5 * frame ? p : nil
                }
                if part.isEmpty { bad.append("take \(n + 1): nothing is said there") }
                spans += part; at += part.reduce(0) { $0 + Int(($1.length * fps).rounded()) }
                continue
            }
            var long: Int   // in frames of the result
            if let b = t.beats {
                guard let to = Edit.beat(b, after: now, grid) else { bad.append("take \(n + 1): no beat was found in the music"); continue }
                long = Int((to * fps).rounded()) - at
            } else if let s = t.seconds { long = Int((s * fps).rounded()) } else { long = Int(((t.to! - t.from!) / t.speed * fps).rounded()) }
            long = max(1, long)
            let need = Double(long) / fps * t.speed
            var a = t.from ?? (r.photo ? 0 : now + first - (r.offset ?? 0))
            if t.from == nil, !r.photo, a < -frame || a + need > r.length + frame {
                bad.append(String(format: "take %d: clip %d does not show %.1f to %.1f s of the song, only %.1f to %.1f", n + 1, t.clip, now + first, now + first + need, r.offset ?? 0, (r.offset ?? 0) + r.length)); continue
            }
            if need > r.length + 2 * frame { bad.append(String(format: "take %d: needs %.1f s, clip %d is only %.1f s long", n + 1, need, t.clip, r.length)); continue }
            a = max(0, min(a, r.length - need))
            if t.to != nil, t.from != nil, t.speed == 1, t.volume > 0 {
                // Chosen by eye, a border may fall into a word. The word is finished, if it is not far.
                var b = a + need
                for w in items where w.kind == .word && w.start >= r.start && w.end <= r.start + r.length + 0.05 {
                    let x = w.start - r.start, y = w.end - r.start
                    if x < a - frame, y > a + 0.04 { a = a - x < 0.6 ? max(0, x - 0.04) : a }
                    if x < b - 0.04, y > b + frame { b = y - b < 0.6 ? min(r.length, y + 0.06) : b }
                }
                long = max(1, Int(((b - a) * fps).rounded()))
            }
            a = (( r.start + a) * fps).rounded() / fps
            var s = Span(a, a + Double(long) / fps * t.speed)
            s.speed = t.speed; s.volume = t.volume; s.take = n + 1
            spans.append(s); at += long
        }
        if !bad.isEmpty { throw Mistakes(list: bad) }
        // From here on an item counts as cut when no take shows it whole and at its own speed. Under music only a take with `talk` is there to be understood.
        var out = self
        let gone = items.filter { i in !spans.contains { (music.isEmpty || takes[$0.take! - 1].talk) && $0.speed == 1 && $0.volume > 0 && $0.start <= i.start + frame && $0.end >= i.end - frame - 1e-9 } }.map(\.id)
        out.cuts = []; out.keeps = (items.first?.id).map { [Keep(from: $0, to: items.last!.id)] } ?? []
        for g in gone { if let l = out.cuts.last, l.to == g - 1 { out.cuts[out.cuts.count - 1].to = g } else { out.cuts.append(Cut(from: g, to: g)) } }
        return (out, spans)
    }

    /// The n-th beat after a moment. Behind the last beat the music is thought to go on in the same step.
    static func beat(_ n: Int, after now: Double, _ grid: [Double]) -> Double? {
        guard grid.count > 1 else { return nil }
        let ahead = grid.filter { $0 > now + 0.1 }
        if n <= ahead.count { return ahead[n - 1] }
        let step = (grid.last! - grid.first!) / Double(grid.count - 1)
        var t = ahead.last ?? grid.last!, left = n - ahead.count
        while t <= now + 0.1 { t += step; if ahead.isEmpty, t > now + 0.1 { left -= 1 } }
        return t + Double(left) * step
    }

    /// Nothing reaches over the border of a recording.
    func inside(_ spans: [Span]) -> [Span] {
        if clips.isEmpty { return spans }
        let fps = Double(settings.fps)
        return spans.flatMap { s in clips.compactMap { c -> Span? in
            var p = s; p.start = max(s.start, c.start); p.end = min(s.end, ((c.start + c.length) * fps).rounded(.down) / fps)
            return p.end - p.start > 1.5 / fps ? p : nil
        } }
    }

    /// Moments of the recordings that are shown more than once. Sometimes meant, often overlooked.
    public func twice(_ spans: [Span]) -> [String] {
        var out: [String] = []
        for (i, a) in spans.enumerated() { for b in spans[(i + 1)...] where a.take != b.take && min(a.end, b.end) - max(a.start, b.start) > 0.3 {
            if let x = a.take, let y = b.take { out.append("takes \(x) and \(y) show the same moment") }
        } }
        return out
    }

    /// When a take is on screen. Nil when there is none with this number.
    public func window(take n: Int, _ spans: [Span]) -> Span? {
        var at = 0.0, out: Span?
        for s in spans {
            if s.take == n { out = Span(out?.start ?? at, at + s.out) }
            at += s.out
        }
        return out
    }
}
