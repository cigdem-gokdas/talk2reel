import AppKit
import AVFoundation
import EditCore
import SoundAnalysis
import Vision

/// Small pictures with their times on one page, so the one who edits can see what the words do not say.
func contactSheet(_ footage: Footage, times: [(time: Double, name: String)], to out: URL, columns: Int? = nil) async throws {
    let seen = await footage.pictures(times.map(\.time), longest: 320)
    // In the order that was asked for.
    let cells = times.compactMap { t in seen.min { abs($0.time - t.time) < abs($1.time - t.time) }.map { ($0.image, t.name) } }
    if cells.isEmpty { throw Failure("no picture can be read from \(footage.parts[0].name)") }
    try writeSheet(cells, to: out, columns: columns)
}

func writeSheet(_ cells: [(CGImage, String)], to out: URL, columns: Int? = nil) throws {
    let wide = cells.map(\.0.width).max()!, high = cells.map(\.0.height).max()!
    let columns = min(cells.count, columns ?? (wide >= high ? 4 : 8)), rows = (cells.count + columns - 1) / columns, w = wide + 8, h = high + 26
    let ctx = CGContext(data: nil, width: columns * w, height: rows * h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(.white); ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    for (i, c) in cells.enumerated() {
        let x = i % columns * w + 4, y = ctx.height - (i / columns + 1) * h
        ctx.draw(c.0, in: CGRect(x: x, y: y + 2 + high - c.0.height, width: c.0.width, height: c.0.height))
        (c.1 as NSString).draw(at: CGPoint(x: x + 2, y: y + high + 4), withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.restoreGraphicsState()
    guard let data = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { throw Failure("cannot write the page") }
    try data.write(to: out)
}

/// Tiny grey pictures, five a second. Of heavy recordings (4K with many pictures a second) only the middle is read, which says as much.
func tiny(_ footage: Footage, _ from: Double, _ till: Double) throws -> [(time: Double, grey: [Double])] {
    let part = footage.parts[footage.index((from + till) / 2)], heavy = part.size.width * part.size.height * part.rate / (3840 * 2160 * 30)
    let room = heavy > 1.1 ? max(0.5, min(till - from, 2 / heavy)) : till - from, a = (from + till - min(room, till - from)) / 2, b = a + min(room, till - from), n = 48, reader = try AVAssetReader(asset: part.asset)
    reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, a - part.start), preferredTimescale: 6000), end: CMTime(seconds: min(b - part.start, part.length), preferredTimescale: 6000))
    let output = AVAssetReaderTrackOutput(track: part.video, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey as String: n, kCVPixelBufferHeightKey as String: n])
    reader.add(output); reader.startReading()
    var out: [(Double, [Double])] = []
    while let s = output.copyNextSampleBuffer() {
        let t = CMSampleBufferGetPresentationTimeStamp(s).seconds + part.start
        guard let p = CMSampleBufferGetImageBuffer(s), t - (out.last?.0 ?? -1) >= 0.19 else { continue }
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        let y = CVPixelBufferGetBaseAddressOfPlane(p, 0)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRowOfPlane(p, 0)
        let g = (0..<n * n).map { Double(y[$0 / n * row + $0 % n]) }, mean = g.reduce(0, +) / Double(g.count)
        out.append((t, g.map { $0 - mean }))   // light that changes everywhere at once is the camera, not an event
    }
    return out
}
/// The share of the picture that is not the same.
func differs(_ a: [Double], _ b: [Double]) -> Double { Double(zip(a, b).filter { abs($0 - $1) > 12 }.count) / Double(a.count) }
func moving(_ p: [(time: Double, grey: [Double])]) -> Double { p.count < 2 ? 0 : zip(p, p.dropFirst()).map { differs($0.grey, $1.grey) }.reduce(0, +) / Double(p.count - 1) }

/// What the picture does while nobody talks. Where it moves clearly more than during speech, or shows something else, the moment stays until somebody decides.
func seeSilences(_ edit: inout Edit, _ footage: Footage) async throws {
    func pictures(_ a: Double, _ b: Double) throws -> [(time: Double, grey: [Double])] { try tiny(footage, a, b) }
    let quiet = edit.items.indices.filter { edit.items[$0].kind == .quiet }, spoken = edit.items.filter { $0.kind == .word }
    if quiet.isEmpty || spoken.isEmpty { return }
    var talking: [Double] = []
    for k in 0..<min(12, spoken.count) { let m = spoken[k * spoken.count / min(12, spoken.count)].start; talking.append(moving(try pictures(m, m + 1.2))) }
    let usual = talking.sorted()[talking.count / 2]
    for i in quiet {
        let q = edit.items[i], near = { (x: Item) in x.kind != .quiet && footage.index(x.start) == footage.index(q.start) }, before = edit.items[..<i].last(where: near), after = edit.items[i...].first(where: near)
        let p = try pictures(q.start, q.end), m = moving(p)
        let around = try [before.map { max($0.start, $0.end - 0.3) }, after.map(\.start)].compactMap { $0 }.compactMap { try pictures($0, $0 + 0.3).first?.grey }
        var other = 0.0
        for x in p { other += around.map { differs(x.grey, $0) }.min() ?? 0 }
        other /= Double(max(1, p.count))
        edit.items[i].text = m > 2 * usual + 0.02 ? "moves" : other > 0.2 ? "looks different" : ""
        if ProcessInfo.processInfo.environment["EDITLIKEME_MEASURE"] != nil { note(String(format: "%d %.1f-%.1f moves %.3f usual %.3f other %.3f", q.id, q.start, q.end, m, usual, other)) }
        // Before the first and after the last word somebody usually walks to the camera.
        if !edit.items[i].text.isEmpty, before != nil, after != nil { edit.keeps.append(Keep(from: q.id, to: q.id, why: edit.items[i].text)) }
    }
}

/// The colours of a video, from twelve moments of it.
func palette(_ footage: Footage) async -> Palette? {
    var pixels: [(Double, Double, Double)] = []
    for (_, i) in await footage.pictures((0..<12).map { footage.length * (Double($0) + 0.5) / 12 }, longest: 64, near: 0.5) {
        var raw = [UInt8](repeating: 0, count: 4 * i.width * i.height)
        raw.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 4 * i.width, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
                .draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
        }
        for q in stride(from: 0, to: raw.count, by: 4) { pixels.append((Double(raw[q]) / 255, Double(raw[q + 1]) / 255, Double(raw[q + 2]) / 255)) }
    }
    return Palette(pixels)
}

/// What kind of sound is heard when, from the classifier that belongs to macOS: speech, music, laughter, applause...
final class Listener: NSObject, SNResultsObserving {
    private(set) var heard: [(time: Double, seconds: Double, name: String, sure: Double, music: Double)] = []
    func request(_ r: SNRequest, didProduce result: SNResult) {
        guard let r = result as? SNClassificationResult, let best = r.classifications.first(where: { Self.hasName($0.identifier) }) else { return }
        heard.append((r.timeRange.start.seconds, r.timeRange.duration.seconds, best.identifier, best.confidence, r.classification(forIdentifier: "music")?.confidence ?? 0))
    }
    static func listen(_ sound: Sound) throws -> Listener {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("editlikeme-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeWav(sound, url)
        let file = try SNAudioFileAnalyzer(url: url), ear = Listener()
        try file.add(try SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: ear)
        file.analyze()
        return ear
    }
    /// A name for a sound without a word, when the classifier is sure. Only what helps to decide: for an "ııı" it likes to guess an instrument.
    private static let telling = ["laugh", "chuckle", "giggl", "applause", "clapping", "cheering", "crowd", "singing", "cough", "sneeze", "sigh", "crying", "breathing"]
    private static func hasName(_ n: String) -> Bool { telling.contains { n.contains($0) } }
    func name(_ a: Double, _ b: Double) -> String? {
        let m = (a + b) / 2
        let near = heard.filter { $0.time <= m && m <= $0.time + $0.seconds && $0.sure > 0.5 && Self.hasName($0.name) }.max { $0.sure < $1.sure }
        return near.map { $0.name.replacingOccurrences(of: "_", with: " ") }
    }
}

/// Measures a finished video of the person: what can be counted becomes settings, the rest is told in words.
func study(_ url: URL, language: String) async throws -> Example {
    let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure("this file has no picture") }
    let (natural, turn, length) = (try await track.load(.naturalSize), try await track.load(.preferredTransform), try await asset.load(.duration).seconds)
    let size = natural.applying(turn), W = abs(size.width), H = abs(size.height)
    var set: [String: String] = [:], facts: [String] = []
    let shape = Shape(W, H)
    set["width"] = String(shape.size.width); set["height"] = String(shape.size.height)
    facts.append(String(format: "%@, %.0f s long", shape.rawValue, length))

    // Cuts: a frame that differs far more from the one before than its neighbours do.
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
    reader.add(output); reader.startReading()
    var old: [Int] = [], change: [(time: Double, by: Double)] = []
    while let b = output.copyNextSampleBuffer() {
        guard let p = CMSampleBufferGetImageBuffer(b) else { continue }
        CVPixelBufferLockBaseAddress(p, .readOnly)
        let y = CVPixelBufferGetBaseAddressOfPlane(p, 0)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRowOfPlane(p, 0), w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p)
        var now: [Int] = []
        for j in 0..<36 { for i in 0..<36 { now.append(Int(y[(h * (2 * j + 1) / 72) * row + w * (2 * i + 1) / 72])) } }
        CVPixelBufferUnlockBaseAddress(p, .readOnly)
        if !old.isEmpty { change.append((CMSampleBufferGetPresentationTimeStamp(b).seconds, zip(now, old).reduce(0.0) { $0 + Double(abs($1.0 - $1.1)) } / Double(now.count))) }
        old = now
    }
    var cuts: [Double] = []
    for (i, c) in change.enumerated() {
        let near = change[max(0, i - 12)..<min(change.count, i + 13)].map(\.by).sorted(), usual = near[near.count / 2]
        if c.by > 3, c.by > 4 * usual + 1, c.by >= near.last! - 1e-9, c.time - (cuts.last ?? -1) > 0.2 { cuts.append(c.time) }
    }
    facts.append(String(format: "the picture changes %d times, %.0f a minute: one stays about %.1f s", cuts.count, Double(cuts.count) / length * 60, length / Double(cuts.count + 1)))

    // Faces and written words, once a second, at most 60 times.
    let maker = AVAssetImageGenerator(asset: asset)
    maker.appliesPreferredTrackTransform = true; maker.maximumSize = CGSize(width: 960, height: 960)
    var looked = 0, faces = 0, lines: [[(text: String, box: CGRect)]] = []
    for t in stride(from: 0.5, to: length, by: max(1, length / 60)) {
        guard let image = try? await maker.image(at: CMTime(seconds: t, preferredTimescale: 600)).image else { continue }
        let face = VNDetectFaceRectanglesRequest(), read = VNRecognizeTextRequest()
        read.recognitionLanguages = [language, "en-US"]; read.usesLanguageCorrection = false; read.minimumTextHeight = 0.015
        try? VNImageRequestHandler(cgImage: image).perform([face, read])
        looked += 1
        if face.results?.isEmpty == false { faces += 1 }
        lines.append((read.results ?? []).compactMap { r in r.topCandidates(1).first.map { ($0.string, r.boundingBox) } })
    }
    let away = looked - faces
    facts.append(String(format: "nobody's face is seen in %.0f%% of it%@", 100 * Double(away) / Double(max(1, looked)), away * 10 > looked ? ": pictures, clips or graphics" : ""))
    // A caption changes its words but not its height. Words that never change are a logo or the room.
    var often: [String: Int] = [:]
    for l in lines { for t in Set(l.map(\.text)) { often[t, default: 0] += 1 } }
    let changing = lines.map { $0.filter { often[$0.text]! <= max(1, lines.count / 5) && abs($0.box.midX - 0.5) < 0.12 } }
    var best: (height: Double, hits: Int) = (0, 0)
    for h in stride(from: 0.05, through: 0.95, by: 0.02) {
        let hits = changing.filter { $0.contains { abs(1 - $0.box.midY - h) < 0.06 } }.count
        if hits > best.hits { best = (h, hits) }
    }
    if Double(best.hits) >= 0.35 * Double(max(1, looked)) {
        let all = changing.map { $0.filter { abs(1 - $0.box.midY - best.height) < 0.09 } }.filter { !$0.isEmpty }
        func middle<V: Comparable>(_ v: [V]) -> V { v.sorted()[v.count / 2] }
        let y = middle(all.map { l in l.map { 1 - $0.box.midY }.reduce(0, +) / Double(l.count) }), words = middle(all.map { $0.reduce(0) { $0 + $1.text.split(separator: " ").count } })
        let upper = all.filter { l in let s = l.map(\.text).joined(); return s.count > 2 && s == s.uppercased(with: Locale(identifier: language)) }.count
        // The box that is found around a line is about 1.09 times the font size, measured on captions of a known size.
        let high = middle(all.flatMap { $0.map(\.box.height) }) * H / min(W, H) * 1080
        set["captions"] = "true"; set["captionY"] = String(format: "%.2f", y); set["captionWords"] = String(min(12, max(1, words)))
        set["captionSize"] = String(format: "%.0f", min(160, max(30, high / 1.09))); set["captionUpper"] = String(2 * upper > all.count)
        facts.append(String(format: "captions at %.0f%% of the height, about %d words at once%@", y * 100, words, 2 * upper > all.count ? ", in capitals" : ""))
    } else { set["captions"] = "false"; facts.append("no captions") }

    // Sound: music, and how long the silences are that were left in.
    if let sound = try? await readSound(asset) {
        let ear = try Listener.listen(sound), sure = ear.heard.map(\.music).reduce(0, +) / Double(max(1, ear.heard.count))
        // Measured: speech alone gives about 0.1, with quiet music under it about 0.24.
        facts.append(sure > 0.4 ? "music" : sure > 0.17 ? "perhaps quiet music under the voice, this is not certain" : "no music heard")
        if sure > 0.4, cuts.count >= 6, case let b = sound.beats().times, b.count > 8 {
            let step = (b.last! - b[0]) / Double(b.count - 1), on = cuts.filter { c in b.contains { abs($0 - c) < 0.07 } }.count
            let share = Double(on) / Double(cuts.count), gaps = zip(cuts, cuts.dropFirst()).map { ($1 - $0) / step }.sorted()
            // By chance a cut lies near a beat too, the more often the faster the music is.
            facts.append(share > max(0.6, 0.14 / step + 0.25) ? String(format: "cuts lie on the beat (%.0f%%), usually %.0f beats apart", share * 100, max(1, gaps[gaps.count / 2])) : "cuts do not follow the beat")
        }
        if let level = sound.loudness() { facts.append(String(format: "loudness %.0f LUFS", level)) }
        if let words = try? await recognise(sound, language: language), words.count > 20 {
            let fitted = refine(words, sound.envelope())
            let gaps = zip(fitted, fitted.dropFirst()).map { $1.start - $0.end }.filter { $0 > 0.12 }.sorted()
            let pause = gaps.count > 4 ? gaps[gaps.count * 3 / 4] : 0.15
            set["maxPause"] = String(format: "%.2f", min(0.6, max(0.15, pause)))
            facts.append(String(format: "silences are usually no longer than %.2f s, %.1f words a second", pause, Double(words.count) / length))
        }
    }
    return Example(name: url.lastPathComponent, set: set, facts: facts)
}
