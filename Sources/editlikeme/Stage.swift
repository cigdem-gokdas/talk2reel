import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import EditCore

func ease(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t * t * (3 - 2 * t) }

extension CIImage {
    func faded(_ a: Double) -> CIImage { a >= 0.999 ? self : applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: a)]) }
    func moved(_ x: Double, _ y: Double) -> CIImage { transformed(by: .init(translationX: x, y: y)) }
    /// Fills the box, or fits inside it, around its middle.
    func placed(in box: CGRect, fill: Bool, zoom: Double = 1, shift: Double = 0) -> CIImage {
        let k = (fill ? max(box.width / extent.width, box.height / extent.height) : min(box.width / extent.width, box.height / extent.height)) * zoom
        return transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY).concatenating(.init(scaleX: k, y: k)).concatenating(.init(translationX: box.midX + shift, y: box.midY)))
    }
}

/// One shot with its pictures, in output time.
final class Placed {
    let shot: Shot, pictures: Pictures, box: CGRect, start: Double
    var end: Double, leaves = true, over = false
    init(_ shot: Shot, _ w: Span, _ p: Pictures, _ box: CGRect) { self.shot = shot; self.box = box; start = w.start; end = w.end; pictures = p }
    /// 0 hidden, 1 fully there.
    func presence(_ t: Double) -> Double {
        if t < start || t >= end { return 0 }
        if shot.enter == "cut" { return 1 }
        return min(ease((t - start) / 0.28), leaves ? ease((end - t) / 0.22) : 1)
    }
}

/// Everything that is seen apart from the recording and the captions.
final class Stage: @unchecked Sendable {
    let W: Double, H: Double, edit: Edit
    private(set) var shots: [Placed] = []
    private var seams: [(time: Double, t: Transition)] = []
    private var zooms: [(w: Span, scale: Double, sudden: Bool)] = []
    private var pushes: [(w: Span, to: Double)] = []
    private var held: [Int: CIImage] = [:]
    private let lock = NSLock()
    private let frame: Double
    private var wide: Bool { W > H }

    /// `folder` is where the edit lies: names of files start there. `desk` takes the drawn films.
    init(_ edit: Edit, _ spans: [Span], framing: Framing, scale: Double, folder: URL, desk: URL) async throws {
        W = Double(edit.settings.width); H = Double(edit.settings.height); self.edit = edit; frame = 1 / Double(edit.settings.fps)
        for t in edit.transitions.sorted(by: { $0.before < $1.before }) {
            if let at = edit.seam(t, spans) { seams.append((at, t)) } else { note("There is no cut just before item \(t.before), the \(t.kind) was left out.") }
        }
        for (n, t) in edit.takes.enumerated() {
            guard let w = edit.window(take: n + 1, spans) else { continue }
            if t.push != 1 { pushes.append((w, t.push)) }
            if n > 0, !t.enter.isEmpty || !t.sound.isEmpty { var k = Transition(before: 0, kind: t.enter); k.sound = t.sound; k.seconds = min(0.35, 0.8 * w.length); seams.append((w.start, k)) }
        }
        for z in edit.zooms { if let w = edit.window(z.from, z.to, spans) { zooms.append((w, z.scale, framing.starts.contains { abs($0 - w.start) < 0.25 })) } }
        for (n, s) in edit.shots.enumerated() {
            guard let w = edit.window(s, spans) else { continue }
            let pictures: Pictures, free = s.place == "card" || s.place == "over" ? room(w, framing, all: s.at != "middle") : .zero
            let box = s.place == "card" ? free : Stage.box(s.place, W, H)
            switch s.kind {
            case .picture: pictures = try Still(try locate(s.file, folder), longest: Int(1.3 * max(W, H)))
            case .clip: pictures = try await Clip(try locate(s.file, folder), start: s.start, alpha: false)
            case .graphic:
                let url: URL
                if (s.file as NSString).pathExtension.isEmpty {
                    guard let g = graphic(s.file) else { throw Failure("there is no graphic called \"\(s.file)\". See: editlikeme graphics") }
                    url = g
                } else { url = try locate(s.file, folder) }
                let out = desk.appendingPathComponent("graphic-\(n).mov")
                try await film(url, s, seconds: w.length + 0.35, size: CGSize(width: box.width / scale, height: box.height / scale), free: free.applying(.init(scaleX: 1 / scale, y: 1 / scale)), scale: scale, settings: edit.settings, to: out)
                pictures = try await Clip(out, start: 0, alpha: true)
            }
            shots.append(Placed(s, w, pictures, box))
        }
        shots.sort { $0.start < $1.start }
        // When the next one follows at once, the first stays under it, so the speaker does not flash up between them.
        for (a, b) in zip(shots, shots.dropFirst()) where a.shot.place == b.shot.place && b.start - a.end < 0.3 { a.end = b.start + 0.3; a.leaves = false }
    }

    static func box(_ place: String, _ W: Double, _ H: Double) -> CGRect {
        if place != "split" { return CGRect(x: 0, y: 0, width: W, height: H) }
        return W > H ? CGRect(x: 0, y: 0, width: W / 2, height: H) : CGRect(x: 0, y: H / 2, width: W, height: H / 2)
    }

    /// The largest place beside the head and above the captions, for a card. The edges stay free for the buttons of the apps.
    private func room(_ w: Span, _ framing: Framing, all whole: Bool) -> CGRect {
        let floor = H * (edit.settings.captions ? (wide ? 1.10 : 1.07) - edit.settings.captionY : 0.12), roof = H * (wide ? 0.93 : 0.91), side = wide ? 0.05 * W : 0.08 * W
        let all = CGRect(x: side, y: min(floor, 0.5 * H), width: W - 2 * side, height: roof - min(floor, 0.5 * H))
        guard let head = framing.head(w.start, w.end, CGSize(width: W, height: H), zoom: zoom) else { return wide ? all.insetBy(dx: 0.25 * W, dy: 0) : all.insetBy(dx: 0, dy: 0.2 * all.height) }
        if wide {
            let left = max(0, head.minX - all.minX), right = max(0, all.maxX - head.maxX), room = min(0.42 * W, max(left, right) * 0.94)
            let side = CGRect(x: left > right ? all.minX : all.maxX - room, y: all.minY, width: room, height: all.height)
            return whole ? side : side.insetBy(dx: 0, dy: 0.1 * all.height)
        }
        let above = all.maxY - max(all.minY, head.maxY), below = min(all.maxY, head.minY) - all.minY
        // Under the chin is where the eye already is. Above the head only when there is clearly more room.
        let use = above > 1.3 * below ? CGRect(x: all.minX, y: all.maxY - above, width: all.width, height: above) : CGRect(x: all.minX, y: all.minY, width: all.width, height: max(below, 0.16 * H))
        return whole ? use : use.insetBy(dx: 0, dy: max(0, (use.height - 0.34 * H) / 2))
    }

    /// True while a drawn page fills the picture.
    func page(_ t: Double) -> Bool { shots.contains { $0.shot.kind == .graphic && $0.shot.place == "full" && $0.presence(t) > 0.5 } }

    /// How much of the picture a split has taken, 0 to 1.
    func split(_ t: Double) -> Double { shots.filter { $0.shot.place == "split" }.map { $0.presence(t) }.max() ?? 0 }
    func speakerBox(_ t: Double) -> CGRect {
        let p = split(t)
        return wide ? CGRect(x: W / 2 * p, y: 0, width: W * (1 - p / 2), height: H) : CGRect(x: 0, y: 0, width: W, height: H * (1 - p / 2))
    }
    func zoom(_ t: Double) -> Double {
        // Half the room needs a closer look at the speaker.
        // Going away begins close, so the picture always fills the frame.
        let push = pushes.first { t >= $0.w.start - 1e-6 && t < $0.w.end - 1e-6 }.map { p in let x = (t - p.w.start) / p.w.length; return p.to >= 1 ? 1 + (p.to - 1) * x : 1 / p.to + (1 - 1 / p.to) * x } ?? 1
        return push * zooms.reduce(1 + 0.25 * split(t)) { now, z in
            guard t >= z.w.start - 1e-6, t < z.w.end + 0.3 else { return now }
            let p = min(z.sudden ? 1 : ease((t - z.w.start) / 0.35), ease((z.w.end + 0.3 - t) / 0.3))
            return max(now, 1 + (z.scale - 1) * p)
        }
    }

    /// The colours of the recording.
    func graded(_ i: CIImage) -> CIImage {
        func controls(_ i: CIImage, _ saturation: Double, _ contrast: Double, _ light: Double = 0) -> CIImage {
            i.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation, kCIInputContrastKey: contrast, kCIInputBrightnessKey: light])
        }
        func tint(_ i: CIImage, _ kelvin: Double) -> CIImage { i.applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: kelvin, y: 0)]) }
        switch edit.settings.look {
        case "warm": return controls(tint(i, 5400), 1.05, 1.02)
        case "cool": return controls(tint(i, 7900), 0.98, 1.02)
        case "vivid": return controls(i, 1.25, 1.07)
        case "soft": return controls(i, 0.9, 0.92, 0.02)
        case "mono": return controls(i, 0, 1.08)
        default: return i
        }
    }

    func draw(_ speaker: CIImage, at t: Double) -> CIImage {
        lock.lock(); defer { lock.unlock() }
        let all = CGRect(x: 0, y: 0, width: W, height: H)
        var image = speaker
        for p in shots where t >= p.end + 1 && !p.over { p.over = true; p.pictures.close() }
        for p in shots where t >= p.start && t < p.end {
            guard var top = p.pictures.frame(t - p.start) else { continue }
            let s = p.shot, here = p.presence(t), x = min(1, (t - p.start) / max(0.1, p.end - p.start))
            var box = p.box
            if s.kind == .graphic { top = top.placed(in: box, fill: false) } else if s.place == "over" { top = top.placed(in: box, fill: false) } else {
                if s.place == "card" {   // as large as its shape allows
                    let k = min(box.width / top.extent.width, box.height / top.extent.height), w = top.extent.width * k, h = top.extent.height * k
                    box = CGRect(x: box.midX - w / 2, y: s.at == "top" ? box.maxY - h : s.at == "bottom" ? box.minY : box.midY - h / 2, width: w, height: h)
                }
                let moves = s.kind == .picture && s.motion != "none", slide = s.motion == "left" ? 1 - 2 * x : s.motion == "right" ? 2 * x - 1 : 0
                let near = !moves ? 1 : s.motion == "in" ? 1 + 0.08 * x : s.motion == "out" ? 1.08 - 0.08 * x : 1.1
                top = top.placed(in: box, fill: true, zoom: near, shift: slide * 0.045 * box.width).cropped(to: box)
                if s.place == "card" {
                    let round = CIFilter.roundedRectangleGenerator(); round.extent = box; round.radius = Float(edit.settings.corner / 100 * box.width); round.color = .white
                    let shape = round.outputImage!
                    top = top.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: shape])
                    let dark = shape.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.35)])
                    top = top.composited(over: dark.applyingGaussianBlur(sigma: 0.012 * min(W, H)).moved(0, -0.008 * H))
                }
            }
            if s.place == "split" { top = wide ? top.moved(-W / 2 * (1 - here), 0) : top.moved(0, H / 2 * (1 - here)) }
            else {
                if s.enter == "pop" {
                    let u = min(1, (t - p.start) / 0.28), k = here < 1 && u >= 1 ? 1 : 1 - 0.25 * pow(1 - u, 2) + 0.06 * sin(.pi * u)
                    top = top.transformed(by: CGAffineTransform(translationX: -box.midX, y: -box.midY).concatenating(.init(scaleX: k, y: k)).concatenating(.init(translationX: box.midX, y: box.midY)))
                }
                if s.enter == "slide" { top = top.moved(0, -0.06 * H * (1 - here)) }
                top = top.faded(here)
            }
            image = top.composited(over: image)
        }
        image = image.cropped(to: all)
        let plain = image
        for (i, s) in seams.enumerated() where !s.t.kind.isEmpty {
            if s.t.isAround { if abs(t - s.time) < s.t.seconds / 2 { image = around(image, s.t.kind, (t - s.time) / (s.t.seconds / 2)) } }
            else if t >= s.time - 1e-6, t < s.time + s.t.seconds, let old = held[i] { image = after(image, old, s.t.kind, ease((t - s.time) / s.t.seconds)) }
            else if t >= s.time + s.t.seconds { held[i] = nil }
            // The last picture before the cut waits for its transition.
            if !s.t.isAround, t < s.time - 1e-6, t > s.time - 1.5 * frame { held[i] = plain }
        }
        return image.cropped(to: all)
    }

    /// x goes from -1 to 1, the cut is at 0.
    private func around(_ i: CIImage, _ kind: String, _ x: Double) -> CIImage {
        let k = 1 - abs(x), all = CGRect(x: 0, y: 0, width: W, height: H)
        switch kind {
        case "whip":
            // The picture goes on as its own mirror, so no edge shows while it flies past.
            
            let twin = i.transformed(by: .init(scaleX: -1, y: 1))
            let strip = i.composited(over: twin).composited(over: twin.moved(2 * W, 0))
            return strip.moved((x < 0 ? -1 : 1) * 0.9 * W * k * k * k, 0).clampedToExtent().applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: 0.09 * W * k * k, kCIInputAngleKey: 0])
        case "zoom":
            let s = 1 + 0.7 * k * k * k
            return i.transformed(by: CGAffineTransform(translationX: -W / 2, y: -H / 2).concatenating(.init(scaleX: s, y: s)).concatenating(.init(translationX: W / 2, y: H / 2))).clampedToExtent()
                .applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: CIVector(x: W / 2, y: H / 2), "inputAmount": 0.025 * W * k * k])
        case "blur": return i.clampedToExtent().applyingGaussianBlur(sigma: 0.035 * W * k * k)
        case "flash": return CIImage(color: .white).cropped(to: all).faded(0.9 * k * k).composited(over: i)
        default: return CIImage(color: .black).cropped(to: all).faded(ease(k * 1.15)).composited(over: i)
        }
    }

    private func after(_ new: CIImage, _ old: CIImage, _ kind: String, _ e: Double) -> CIImage {
        switch kind {
        case "push": return new.moved(W * (1 - e), 0).composited(over: old.moved(-W * e, 0))
        case "wipe": return old.cropped(to: CGRect(x: W * e, y: 0, width: W * (1 - e), height: H)).composited(over: new)
        case "circle":
            let far = 0.5 * hypot(W, H) * e, mask = CIFilter.radialGradient()
            mask.center = CGPoint(x: W / 2, y: 0.55 * H); mask.radius0 = Float(far * 1.15); mask.radius1 = Float(far * 1.15 + 3); mask.color0 = .white; mask.color1 = .black
            return new.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: old, kCIInputMaskImageKey: mask.outputImage!])
        default: return old.faded(1 - e).composited(over: new)
        }
    }

    /// Small sounds of transitions and shots, in output time.
    var effects: [(name: String, time: Double)] {
        seams.filter { !$0.t.sound.isEmpty }.map { ($0.t.sound, $0.time + ($0.t.isAround || $0.t.kind.isEmpty ? 0 : $0.t.seconds / 2)) } + shots.filter { !$0.shot.sound.isEmpty }.map { ($0.shot.sound, $0.start + 0.1) }
    }
}

func locate(_ name: String, _ folder: URL) throws -> URL {
    let url = URL(fileURLWithPath: (name as NSString).expandingTildeInPath, relativeTo: folder).standardizedFileURL
    guard FileManager.default.fileExists(atPath: url.path) else { throw Failure("cannot find \(url.path)") }
    return url
}
