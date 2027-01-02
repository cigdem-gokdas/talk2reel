import AppKit
import AVFoundation
import CoreImage
import EditCore

/// All recordings of an edit on one line of time. With a single one it is that recording.
struct Footage: @unchecked Sendable {
    struct Part {
        let asset: AVURLAsset, name: String, start: Double, length: Double
        let video: AVAssetTrack, size: CGSize, turn: CGAffineTransform, rate: Double, heard: Bool
        /// Recordings that look alike to the decoder can share a track.
        var kind: String { "\(size) \(turn)" }
    }
    let parts: [Part]
    var length: Double { parts.last.map { $0.start + $0.length } ?? 0 }

    static func isPicture(_ u: URL) -> Bool { ["jpg", "jpeg", "png", "heic", "webp", "tif", "tiff"].contains(u.pathExtension.lowercased()) }

    init(_ edit: Edit) async throws {
        var all: [Part] = []
        for r in edit.recordings { all.append(try await Self.open(URL(fileURLWithPath: r.file), start: r.start, length: r.length)) }
        parts = all
    }
    init(_ url: URL) async throws { parts = [try await Self.open(url, start: 0, length: nil)] }

    static func open(_ url: URL, start: Double, length: Double?) async throws -> Part {
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure("cannot find \(url.path)") }
        let file = isPicture(url) ? try await Photos.shared.film(url) : url
        let asset = AVURLAsset(url: file, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let v = try await asset.loadTracks(withMediaType: .video).first else { throw Failure("\(url.lastPathComponent) has no picture") }
        let turn = try await v.load(.preferredTransform), size = try await v.load(.naturalSize), rate = try await v.load(.nominalFrameRate)
        let heard = try await !asset.loadTracks(withMediaType: .audio).isEmpty, end = try await v.load(.timeRange).end.seconds
        return Part(asset: asset, name: url.lastPathComponent, start: start, length: length ?? end, video: v, size: size, turn: turn, rate: Double(rate), heard: heard)
    }

    func index(_ t: Double) -> Int { max(0, (parts.firstIndex { $0.start > t + 1e-6 } ?? parts.count) - 1) }
    /// Width and height as a person sees it.
    func seen(_ i: Int) -> CGSize { let s = parts[i].size.applying(parts[i].turn); return CGSize(width: abs(s.width), height: abs(s.height)) }

    func sound() async throws -> Sound {
        if parts.count == 1, parts[0].start == 0 { return parts[0].heard ? try await readSound(parts[0].asset) : Sound([Float](repeating: 0, count: 2 * Int(parts[0].length * Double(Sound.rate)))) }
        var all = [Float](repeating: 0, count: 2 * Int((length * Double(Sound.rate)).rounded(.up)))
        for p in parts where p.heard {
            let s = try await readSound(p.asset), at = 2 * Int((p.start * Double(Sound.rate)).rounded()), n = min(s.samples.count, 2 * Int(p.length * Double(Sound.rate)), all.count - at)
            if n > 0 { all.replaceSubrange(at..<(at + n), with: s.samples[0..<n]) }
        }
        return Sound(all)
    }

    /// Small pictures at moments of the line, in their order.
    func pictures(_ times: [Double], longest: Double, near: Double = 0.034) async -> [(time: Double, image: CGImage)] {
        var out: [(Double, CGImage)] = []
        for (i, p) in parts.enumerated() {
            let mine = times.filter { index($0) == i }
            if mine.isEmpty { continue }
            let maker = AVAssetImageGenerator(asset: p.asset)
            maker.appliesPreferredTrackTransform = true; maker.maximumSize = CGSize(width: longest, height: longest)
            maker.requestedTimeToleranceBefore = CMTime(seconds: near, preferredTimescale: 600); maker.requestedTimeToleranceAfter = CMTime(seconds: near, preferredTimescale: 600)
            for await r in maker.images(for: mine.map { CMTime(seconds: max(0, min($0 - p.start, p.length - 0.04)), preferredTimescale: 6000) }) {
                if case .success(let asked, let image, _) = r { out.append((asked.seconds + p.start, image)) }
            }
        }
        return out.sorted { $0.0 < $1.0 }
    }
}

/// A photo becomes a film of ten seconds, so it can be used like a recording.
actor Photos {
    static let shared = Photos()
    private var made: [URL: URL] = [:]
    static let desk = FileManager.default.temporaryDirectory.appendingPathComponent("talk2reel-photos-\(ProcessInfo.processInfo.processIdentifier)")

    func film(_ url: URL) async throws -> URL {
        if let m = made[url] { return m }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 2880] as CFDictionary)
        else { throw Failure("cannot read the picture \(url.lastPathComponent)") }
        try FileManager.default.createDirectory(at: Self.desk, withIntermediateDirectories: true)
        let out = Self.desk.appendingPathComponent("\(made.count).mov"), w = image.width / 2 * 2, h = image.height / 2 * 2
        let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: w, AVVideoHeightKey: h, AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.95]])
        let buffers = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure("cannot write the photo") }
        writer.startSession(atSourceTime: .zero)
        for t in 0...40 {
            var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, buffers.pixelBufferPool!, &b)
            guard let b else { throw Failure("no memory for the photo") }
            CVPixelBufferLockBaseAddress(b, [])
            CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            CVPixelBufferUnlockBaseAddress(b, [])
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            buffers.append(b, withPresentationTime: CMTime(value: CMTimeValue(t), timescale: 4))
        }
        input.markAsFinished(); writer.endSession(atSourceTime: CMTime(value: 41, timescale: 4)); await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? Failure("cannot finish the photo") }
        made[url] = out
        return out
    }
}

/// Takes of recordings with different sizes lie on different tracks. This picks the one that is on and paints it.
final class Painter: NSObject, AVVideoCompositing {
    final class Order: NSObject, AVVideoCompositionInstructionProtocol {
        let timeRange: CMTimeRange, enablePostProcessing = false, containsTweening = true, passthroughTrackID = kCMPersistentTrackID_Invalid
        let requiredSourceTrackIDs: [NSValue]?, track: CMPersistentTrackID, turn: CGAffineTransform, paint: (CIImage, Double) -> CIImage
        init(_ range: CMTimeRange, _ track: CMPersistentTrackID, _ turn: CGAffineTransform, _ paint: @escaping (CIImage, Double) -> CIImage) {
            timeRange = range; self.track = track; self.turn = turn; self.paint = paint; requiredSourceTrackIDs = [NSNumber(value: track)]
        }
    }
    private let queue = DispatchQueue(label: "talk2reel.paint"), context = CIContext(options: [.cacheIntermediates: false])
    /// The Rec. 709 that AVFoundation means. The one of Core Graphics has another curve and would make every picture lighter.
    private static let space = CVImageBufferCreateColorSpaceFromAttachments([kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2, kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2,
                                                                             kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2] as CFDictionary)!.takeRetainedValue()
    // An iPhone records HDR. The pictures come as they are, so they get the same colours as a recording that is alone.
    let supportsHDRSourceFrames = true, supportsWideColorSourceFrames = true
    let sourcePixelBufferAttributes: [String: any Sendable]? = [kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange]]
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    func renderContextChanged(_ c: AVVideoCompositionRenderContext) {}
    func startRequest(_ r: AVAsynchronousVideoCompositionRequest) {
        queue.async { [self] in
            guard let o = r.videoCompositionInstruction as? Order, let out = r.renderContext.newPixelBuffer() else { r.finish(with: Failure("the picture could not be painted") as NSError); return }
            let size = r.renderContext.size, all = CGRect(origin: .zero, size: size)
            var image = CIImage(color: .black).cropped(to: all)
            if let b = r.sourceFrame(byTrackID: o.track) {
                // Transforms count from the top, pictures of Core Image from the bottom.
                let raw = CIImage(cvPixelBuffer: b), flip = CGAffineTransform(scaleX: 1, y: -1)
                image = o.paint(raw.transformed(by: flip.concatenating(o.turn).concatenating(flip)), r.compositionTime.seconds)
            }
            context.render(image, to: out, bounds: all, colorSpace: Self.space)
            r.finish(withComposedVideoFrame: out)
        }
    }
}
