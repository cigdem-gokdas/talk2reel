import AppKit
import AVFoundation
import CoreImage
import EditCore
import Vision

/// Follows the largest face. Where there is none: the person, then what catches the eye, then the middle.
struct FaceTrack {
    var points: [(time: Double, x: Double, y: Double, high: Double)] = []
    /// Bodies and things, where no face is seen.
    var others: [(time: Double, x: Double, y: Double, high: Double)] = []

    init(_ footage: Footage, _ spans: [Span]) async throws {
        let times = spans.flatMap { s in Array(stride(from: s.start + 0.05, to: s.end, by: 0.3)) }
        for part in stride(from: 0, to: times.count, by: 200) {
            for (time, image) in await footage.pictures(Array(times[part..<min(times.count, part + 200)]), longest: 960, near: 0.1) {
                let request = VNDetectFaceRectanglesRequest()
                try? VNImageRequestHandler(cgImage: image).perform([request])
                if let face = request.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height }) {
                    points.append((time, face.boundingBox.midX, face.boundingBox.midY, face.boundingBox.height)); continue
                }
                let body = VNDetectHumanRectanglesRequest(), eye = VNGenerateAttentionBasedSaliencyImageRequest()
                body.upperBodyOnly = false
                try? VNImageRequestHandler(cgImage: image).perform([body])
                if let b = body.results?.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }), b.boundingBox.height > 0.15 {
                    others.append((time, b.boundingBox.midX, b.boundingBox.midY, b.boundingBox.height)); continue
                }
                try? VNImageRequestHandler(cgImage: image).perform([eye])
                if let b = eye.results?.first?.salientObjects?.max(by: { $0.confidence < $1.confidence })?.boundingBox { others.append((time, b.midX, b.midY, b.height)) }
            }
        }
        points.sort { $0.time < $1.time }; others.sort { $0.time < $1.time }
    }

    /// Still while the face stays put, a slow pan when it moves.
    func centre(_ time: Double, in span: Span) -> (x: Double, y: Double, face: Bool)? {
        var used = points.filter { $0.time >= span.start - 0.1 && $0.time <= span.end + 0.1 }
        let thing = others.filter { $0.time >= span.start - 0.1 && $0.time <= span.end + 0.1 }
        // A face in a few pictures only is a passer-by, or the back of a dancer who turns.
        let face = used.count * 3 >= thing.count && !used.isEmpty
        if !face, !thing.isEmpty { used = thing }
        else if used.isEmpty, span.take == nil, let near = points.min(by: { abs($0.time - time) < abs($1.time - time) }) { used = [near] }
        guard !used.isEmpty else { return nil }
        func middle(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
        let xs = used.map(\.x), x = middle(xs), y = middle(used.map(\.y))
        if xs.max()! - xs.min()! < 0.06 { return (x, y, face) }
        var sum = 0.0, weight = 0.0
        for p in used { let w = exp(-pow((p.time - time) / 0.6, 2)); sum += w * p.x; weight += w }
        if weight > 1e-6 { return (sum / weight, y, face) }
        return (used.min { abs($0.time - time) < abs($1.time - time) }!.x, y, face)
    }
}

/// Which part of the recording is seen, so that the face is where it should be.
struct Framing: @unchecked Sendable {
    let faces: FaceTrack, spans: [Span], starts: [Double], sizes: [CGSize], focus: [CGPoint?], step: Double
    func span(_ t: Double) -> Int { max(0, (starts.firstIndex { $0 > t + 1e-6 } ?? starts.count) - 1) }

    /// How much the recording is enlarged for a box of this size, and the corner that is cut out.
    func cut(_ t: Double, _ box: CGSize, zoom: Double) -> (scale: Double, x: Double, y: Double) {
        let i = span(t), w = sizes[i].width, h = sizes[i].height
        let scale = max(box.width / w, box.height / h) * (i % 2 == 1 ? step : 1) * zoom
        let found = focus[i].map { (x: $0.x, y: $0.y, face: false) } ?? faces.centre(spans[i].start + (t - starts[i]) * spans[i].speed, in: spans[i]) ?? (0.5, 0.5, false)
        let face = (x: found.x, y: found.y), high = found.face ? 0.58 : 0.5
        // The face sits a little above the middle.
        return (scale, min(max(face.x * w * scale - box.width / 2, 0), w * scale - box.width), min(max(face.y * h * scale - box.height * high, 0), h * scale - box.height))
    }

    /// Where the head is in the result between two moments. Nil when no face was found there.
    func head(_ from: Double, _ to: Double, _ box: CGSize, zoom: (Double) -> Double) -> CGRect? {
        var all: CGRect?
        for t in stride(from: from, to: to, by: 0.25) {
            let i = span(t), now = spans[i].start + (t - starts[i]) * spans[i].speed, size = sizes[i]
            guard let f = faces.points.min(by: { abs($0.time - now) < abs($1.time - now) }), abs(f.time - now) < 1.5 else { continue }
            let c = cut(t, box, zoom: zoom(t)), high = f.high * size.height * c.scale, x = f.x * size.width * c.scale - c.x, y = f.y * size.height * c.scale - c.y
            // Vision marks brow to chin. The hair needs room too.
            let r = CGRect(x: x - 0.6 * high, y: y - 0.65 * high, width: 1.2 * high, height: 1.65 * high)
            all = all.map { $0.union(r) } ?? r
        }
        return all
    }
}

/// Draws a caption line once per highlighted word and keeps the picture.
final class CaptionArt {
    let settings: Settings
    private var ready: [String: CIImage] = [:]
    private let language: String, share: Double
    /// `share` is the part of the width that a line may take.
    init(_ s: Settings, language: String, share: Double = 0.84) { settings = s; self.language = language; self.share = share }

    /// The name of a family means its bold cut, "AvenirNext-Medium" means exactly that one.
    static func named(_ name: String, _ size: Double) -> NSFont? {
        NSFontManager.shared.font(withFamily: name, traits: .boldFontMask, weight: 9, size: size) ?? NSFont(name: name, size: size)
    }

    static func colour(_ hex: String) -> NSColor {
        let v = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xFFFFFF
        return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    private func text(_ given: [String], active: Int, size: Double, outline: Bool) -> NSAttributedString {
        let words = settings.captionUpper ? given.map { $0.uppercased(with: Locale(identifier: language)) } : given
        let base = NSFont.systemFont(ofSize: size, weight: .heavy)
        let font = settings.captionFont.isEmpty ? base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
            : Self.named(settings.captionFont, size) ?? base
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        centred.lineBreakMode = .byWordWrapping
        let out = NSMutableAttributedString()
        for (i, w) in words.enumerated() {
            var look: [NSAttributedString.Key: Any] = [
                .font: font, .paragraphStyle: centred,
                .foregroundColor: Self.colour(i == active ? settings.captionActive : settings.captionColor),
            ]
            if outline { look[.strokeWidth] = 14; look[.strokeColor] = NSColor(white: 0, alpha: 0.85) }
            out.append(NSAttributedString(string: i == 0 ? w : " " + w, attributes: look))
        }
        return out
    }

    /// Size that fits two lines inside the safe area.
    func fit(_ words: [String]) -> (size: Double, box: CGSize) {
        let room = Double(settings.width) * share
        var size = settings.captionSize * settings.unit
        while true {
            let t = text(words, active: -1, size: size, outline: false)
            let longest = words.map { text([$0], active: -1, size: size, outline: false).size().width }.max() ?? 0
            let box = t.boundingRect(with: CGSize(width: room, height: 1e5), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
            if (longest <= room && box.height <= size * 2.7) || size < 12 { return (size, CGSize(width: room, height: ceil(box.height))) }
            size *= 0.94
        }
    }

    func image(_ words: [String], active: Int) -> CIImage {
        let key = "\(active)|" + words.joined(separator: " ")
        if let done = ready[key] { return done }
        let (size, box) = fit(words)
        let margin = ceil(size * 0.3)
        let w = Int(box.width + 2 * margin), h = Int(box.height + 2 * margin)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let rect = CGRect(x: margin, y: margin, width: box.width, height: box.height)
        ctx.setLineJoin(.round)
        if !settings.captionBox.isEmpty {
            let wide = text(words, active: -1, size: size, outline: false).boundingRect(with: CGSize(width: box.width, height: 1e5), options: [.usesLineFragmentOrigin, .usesFontLeading]).width
            let plate = CGRect(x: rect.midX - wide / 2, y: rect.minY, width: wide, height: rect.height).insetBy(dx: -margin * 0.9, dy: -margin * 0.5)
            ctx.setFillColor(Self.colour(settings.captionBox).cgColor)
            ctx.addPath(CGPath(roundedRect: plate, cornerWidth: size * 0.25, cornerHeight: size * 0.25, transform: nil)); ctx.fillPath()
        }
        for outline in settings.captionBox.isEmpty ? [true, false] : [false] {
            text(words, active: active, size: size, outline: outline).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        NSGraphicsContext.restoreGraphicsState()
        let image = CIImage(cgImage: ctx.makeImage()!)
        // A long video has thousands of these, and each is needed for a moment only.
        if ready.count > 24 { ready.removeAll() }
        ready[key] = image
        return image
    }
}
