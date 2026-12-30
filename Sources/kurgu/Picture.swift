import AppKit
import AVFoundation
import CoreImage
import KurguCore
import Vision

/// Follows the largest face, or the middle of the picture when there is none.
struct FaceTrack {
    var points: [(time: Double, x: Double, y: Double)] = []

    init(_ asset: AVAsset, _ spans: [Span]) async throws {
        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.maximumSize = CGSize(width: 960, height: 960)
        maker.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 10)
        maker.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 10)
        let times = spans.flatMap { s in stride(from: s.start + 0.05, to: s.end, by: 0.3).map { CMTime(seconds: $0, preferredTimescale: 600) } }
        for await result in maker.images(for: times) {
            guard case .success(_, let image, let real) = result else { continue }
            let request = VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage: image).perform([request])
            if let face = request.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height }) {
                points.append((real.seconds, face.boundingBox.midX, face.boundingBox.midY))
            }
        }
        points.sort { $0.time < $1.time }
    }

    /// Still while the face stays put, a slow pan when it moves.
    func centre(_ time: Double, in span: Span) -> (x: Double, y: Double)? {
        var used = points.filter { $0.time >= span.start - 0.1 && $0.time <= span.end + 0.1 }
        if used.isEmpty, let near = points.min(by: { abs($0.time - time) < abs($1.time - time) }) { used = [near] }
        guard !used.isEmpty else { return nil }
        func middle(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
        let xs = used.map(\.x), x = middle(xs), y = middle(used.map(\.y))
        if xs.max()! - xs.min()! < 0.06 { return (x, y) }
        var sum = 0.0, weight = 0.0
        for p in used { let w = exp(-pow((p.time - time) / 0.6, 2)); sum += w * p.x; weight += w }
        if weight > 1e-6 { return (sum / weight, y) }
        return (used.min { abs($0.time - time) < abs($1.time - time) }!.x, y)
    }
}

/// Draws a caption line once per highlighted word and keeps the picture.
final class CaptionArt {
    let settings: Settings
    private var ready: [String: CIImage] = [:]
    init(_ s: Settings) { settings = s }

    static func colour(_ hex: String) -> NSColor {
        let v = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xFFFFFF
        return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    private func text(_ words: [String], active: Int, size: Double, outline: Bool) -> NSAttributedString {
        let base = NSFont.systemFont(ofSize: size, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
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
        let room = Double(settings.width) * 0.84
        var size = settings.captionSize * Double(settings.width) / 1080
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
        for outline in [true, false] {
            text(words, active: active, size: size, outline: outline).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        NSGraphicsContext.restoreGraphicsState()
        let image = CIImage(cgImage: ctx.makeImage()!)
        ready[key] = image
        return image
    }
}
