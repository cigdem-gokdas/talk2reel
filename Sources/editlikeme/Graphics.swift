import AppKit
import AVFoundation
import CoreImage
import EditCore
import WebKit

/// Gives the picture that belongs to a moment of a shot.
/// It opens its file when the first picture is asked for, and `close` lets go of it: a long video has many shots.
protocol Pictures: AnyObject { func frame(_ t: Double) -> CIImage?; func close() }

final class Still: Pictures {
    private let url: URL, longest: Int
    private var image: CIImage?
    init(_ url: URL, longest: Int) throws { self.url = url; self.longest = longest; image = try Still.load(url, longest); image = nil }
    func close() { image = nil }
    func frame(_ t: Double) -> CIImage? {
        if image == nil { image = try? Still.load(url, longest) }
        return image
    }

    private static func load(_ url: URL, _ longest: Int) throws -> CIImage {
        if url.pathExtension.lowercased() == "svg" {
            guard let svg = NSImage(contentsOf: url), svg.size.width > 0 else { throw Failure("cannot read \(url.lastPathComponent)") }
            let k = Double(longest) / max(svg.size.width, svg.size.height)
            var box = CGRect(x: 0, y: 0, width: svg.size.width * k, height: svg.size.height * k)
            let ctx = CGContext(data: nil, width: Int(box.width), height: Int(box.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            guard let cg = svg.cgImage(forProposedRect: &box, context: NSGraphicsContext(cgContext: ctx, flipped: false), hints: nil) else { throw Failure("cannot draw \(url.lastPathComponent)") }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
            return CIImage(cgImage: ctx.makeImage()!)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                        kCGImageSourceThumbnailMaxPixelSize: longest] as CFDictionary) else { throw Failure("cannot read the picture \(url.lastPathComponent)") }
        return CIImage(cgImage: small)
    }
}

/// A clip, read from front to back. After its end the last frame stays.
final class Clip: Pictures {
    private let asset: AVAsset, track: AVAssetTrack, upright: AVVideoComposition?, start: Double, name: String
    private var reader: AVAssetReader?, output: AVAssetReaderOutput?
    private var now: CIImage?, next: (time: Double, image: CIImage)?
    init(_ url: URL, start: Double, alpha: Bool) async throws {
        asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]); name = url.lastPathComponent; self.start = start
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure("\(name) has no picture") }
        self.track = track
        let length = try await asset.load(.duration).seconds
        guard start < length else { throw Failure("\(name) is only \(String(format: "%.1f", length)) s long") }
        if alpha { upright = nil } else {
            let u = try await AVMutableVideoComposition.videoComposition(withPropertiesOf: asset)
            u.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2; u.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2; u.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
            upright = u
        }
        // A file that cannot be read is named now, not after half the video.
        try open(); close()
    }
    private func open() throws {
        let look = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA], r = try AVAssetReader(asset: asset), o: AVAssetReaderOutput
        if let upright { let v = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: look); v.videoComposition = upright; o = v }
        else { o = AVAssetReaderTrackOutput(track: track, outputSettings: look) }
        r.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 6000), end: .positiveInfinity)
        r.add(o)
        guard r.startReading() else { throw r.error ?? Failure("cannot read \(name)") }
        reader = r; output = o; next = read(); now = next?.image
    }
    func close() { reader?.cancelReading(); reader = nil; output = nil; now = nil; next = nil }
    private func read() -> (Double, CIImage)? {
        while let b = output?.copyNextSampleBuffer() { if let p = CMSampleBufferGetImageBuffer(b) { return (CMSampleBufferGetPresentationTimeStamp(b).seconds - start, CIImage(cvPixelBuffer: p)) } }
        return nil
    }
    func frame(_ t: Double) -> CIImage? {
        if reader == nil { try? open() }
        while let n = next, n.time <= t + 1e-3 { now = n.image; next = read() }
        return now
    }
}

/// The graphics that come along lie in `graphics`, beside the tool or some folders above it.
func graphicsFolder() -> URL? {
    var at = URL(fileURLWithPath: Bundle.main.executablePath ?? CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
    for _ in 0..<6 {
        let g = at.appendingPathComponent("graphics")
        if FileManager.default.fileExists(atPath: g.appendingPathComponent("title.html").path) { return g }
        at.deleteLastPathComponent()
    }
    return nil
}

/// `free` is the part of an over page that covers neither head nor captions.
/// Pages this person liked. They come before the ones that everybody has.
let ownGraphics = styleFile.deletingLastPathComponent().appendingPathComponent("graphics")
func graphic(_ name: String) -> URL? {
    [ownGraphics, graphicsFolder()].compactMap { $0?.appendingPathComponent(name + ".html") }.first { FileManager.default.fileExists(atPath: $0.path) }
}

/// Draws a page frame by frame. The page has no clock and no network: it gets `draw(t, d)` with the seconds since it appeared and its whole length.
@MainActor final class Page: NSObject, WKNavigationDelegate {
    private let view: WKWebView, size: CGSize
    private var waiting: CheckedContinuation<Void, Error>?

    init(size: CGSize, settings: Settings, shot: Shot, free: CGRect) async throws {
        self.size = size
        let set = WKWebViewConfiguration()
        set.websiteDataStore = .nonPersistent()
        let rules = #"[{"trigger":{"url-filter":"^https?://"},"action":{"type":"block"}},{"trigger":{"url-filter":"^wss?://"},"action":{"type":"block"}}]"#
        if let list = try await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "editlikeme-offline", encodedContentRuleList: rules) { set.userContentController.add(list) }
        func json(_ v: Any) -> String { String(data: try! JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]), encoding: .utf8)! }
        let font = settings.captionFont.isEmpty ? "ui-rounded, system-ui" : "'\(settings.captionFont.replacingOccurrences(of: "'", with: ""))', ui-rounded, system-ui"
        let start = "window.data = \(json(shot.data)); window.place = \(json(shot.place)); window.at = \(json(shot.at)); window.wide = \(json(settings.shape == .wide)); window.corner = \(json(settings.corner)); window.bare = \(json(!settings.plate)); window.free = \(json([free.minX, size.height - free.maxY, free.width, free.height].map { Double($0) })); { const s = document.documentElement.style; " + [("paper", settings.paper), ("ink", settings.ink), ("accent", settings.accent), ("font", font)]
            .map { "s.setProperty('--\($0.0)', \(json($0.1)));" }.joined() + " }"
        set.userContentController.addUserScript(WKUserScript(source: start, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view = WKWebView(frame: CGRect(origin: .zero, size: size), configuration: set)
        super.init()
        view.navigationDelegate = self
        view.setValue(false, forKey: "drawsBackground")
    }
    func webView(_ v: WKWebView, didFinish n: WKNavigation!) { waiting?.resume(); waiting = nil }
    func webView(_ v: WKWebView, didFail n: WKNavigation!, withError e: Error) { waiting?.resume(throwing: e); waiting = nil }
    func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { waiting?.resume(throwing: e); waiting = nil }

    func open(_ url: URL) async throws {
        try await withCheckedThrowingContinuation { waiting = $0; view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent()) }
        let ok = try await view.callAsyncJavaScript("await document.fonts.ready; return typeof draw === 'function'", arguments: [:], contentWorld: .page) as? Bool
        if ok != true { throw Failure("\(url.lastPathComponent) has no function draw(t, d)") }
    }

    func picture(_ t: Double, of d: Double, scale: Double) async throws -> CGImage {
        do { _ = try await view.callAsyncJavaScript("draw(t, d)", arguments: ["t": t, "d": d], contentWorld: .page) }
        catch { throw Failure("the graphic stopped at \(String(format: "%.2f", t)) s: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error.localizedDescription)") }
        let s = WKSnapshotConfiguration()
        s.rect = view.bounds
        s.snapshotWidth = NSNumber(value: Double(size.width) * scale / (NSScreen.main?.backingScaleFactor ?? 1))
        guard let cg = try await view.takeSnapshot(configuration: s).cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw Failure("cannot draw the graphic") }
        return cg
    }
}

/// Draws the whole graphic into a see-through film, which is then read like any clip.
@MainActor func film(_ page: URL, _ shot: Shot, seconds: Double, size: CGSize, free: CGRect, scale: Double, settings: Settings, to out: URL) async throws {
    let w = Int(size.width * scale) / 2 * 2, h = Int(size.height * scale) / 2 * 2, fps = settings.fps
    let view = try await Page(size: size, settings: settings, shot: shot, free: free)
    try await view.open(page)
    let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevcWithAlpha, AVVideoWidthKey: w, AVVideoHeightKey: h,
                                                                      AVVideoCompressionPropertiesKey: [AVVideoQualityKey: 0.9]])
    let buffers = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? Failure("cannot write the graphic") }
    writer.startSession(atSourceTime: .zero)
    let box = CGRect(x: 0, y: 0, width: w, height: h)
    for i in 0..<max(1, Int((seconds * Double(fps)).rounded(.up))) {
        let cg = try await view.picture(Double(i) / Double(fps), of: seconds, scale: scale)
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, buffers.pixelBufferPool!, &buffer)
        guard let b = buffer else { throw Failure("no memory for the graphic") }
        CVPixelBufferLockBaseAddress(b, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpace(name: CGColorSpace.itur_709)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.clear(box); ctx.interpolationQuality = .high; ctx.draw(cg, in: box)
        CVPixelBufferUnlockBaseAddress(b, [])
        while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
        if !buffers.append(b, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps))) { throw writer.error ?? Failure("cannot write the graphic") }
    }
    input.markAsFinished()
    await writer.finishWriting()
    if writer.status != .completed { throw writer.error ?? Failure("cannot finish the graphic") }
}
