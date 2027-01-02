import AVFoundation
import CoreImage
import EditCore

/// The same file on the disk, whatever the spelling: capitals, symbolic links and hard links included.
func sameFile(_ a: URL, _ b: URL) -> Bool {
    func id(_ u: URL) -> NSObjectProtocol? { try? u.resolvingSymlinksInPath().resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier }
    if let x = id(a), let y = id(b) { return x.isEqual(y) }
    return a.standardizedFileURL.path.lowercased() == b.standardizedFileURL.path.lowercased()
}

/// `replace` is only for the name this tool chose itself. A file that was there under a chosen name stays.
/// A draft is half the size: quick, for looking at before the person sees anything.
func render(_ whole: Edit, to out: URL, replace: Bool, folder: URL, draft: Bool = false, mute: Bool = false) async throws {
    var edit = whole
    if draft { edit.settings.width = whole.settings.width / 4 * 2; edit.settings.height = whole.settings.height / 4 * 2 }
    let problems = edit.problems()
    if !problems.isEmpty { throw Failure("the edit has mistakes:\n- " + problems.joined(separator: "\n- ")) }
    let sources = edit.recordings.map { URL(fileURLWithPath: $0.file) }
    func mayWrite() throws {
        if sources.contains(where: { sameFile(out, $0) }) { throw Failure("the result would replace your recording, choose another name") }
        if !replace, FileManager.default.fileExists(atPath: out.path) { throw Failure("\(out.path) exists already. Rename it or choose another name with --out") }
    }
    try mayWrite()
    let footage = try await Footage(edit)
    // One copy only: an hour of sound is more than a gigabyte.
    var mix = try await footage.sound()
    let sound = mix.envelope()
    // `mute`: the cuts still lie on the beats, but the song is added elsewhere.
    let pieces = try (mute ? [] : edit.music).map { (music: $0, file: try locate($0.file, folder)) }
    let spans: [Span]
    (edit, spans) = try edit.planned(sound, beats: try await musicBeats(edit, folder))
    let broken = brokenWords(edit, spans)
    if !broken.isEmpty { throw Failure("these words would be cut in half: " + broken.map { "\($0.id) \($0.text)" }.joined(separator: ", ")) }
    if let last = edit.items.last(where: { $0.kind == .word && !edit.isCut($0) }), last.end > edit.duration + 0.02 {
        note(String(format: "The sound is longer than the picture. The end of \"%@\" is lost by %.2f s: listen to the last word.", last.text, last.end - edit.duration))
    }
    let set = edit.settings, fps = set.fps

    // Picture: the kept spans one after another. All cuts are whole output frames.
    let film = AVMutableComposition()
    var tracks: [String: AVMutableCompositionTrack] = [:], orders: [(from: Int, to: Int, part: Int)] = []
    var starts: [Double] = []
    var at = 0
    func time(_ frame: Int) -> CMTime { CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)) }
    for s in spans {
        let i = footage.index(s.start), part = footage.parts[i], n = Int((s.out * Double(fps)).rounded()), a = s.start - part.start
        let track = tracks[part.kind] ?? film.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
        if tracks[part.kind] == nil { tracks[part.kind] = track; track.preferredTransform = part.turn }
        let whole = (a * Double(fps)).rounded(), from = abs(a * Double(fps) - whole) < 1e-3 ? time(Int(whole)) : CMTime(seconds: a, preferredTimescale: CMTimeScale(600 * fps))
        let long = s.speed == 1 ? time(n) : CMTime(seconds: Double(n) / Double(fps) * s.speed, preferredTimescale: CMTimeScale(600 * fps))
        try track.insertTimeRange(CMTimeRange(start: from, duration: long), of: part.video, at: time(at))
        if s.speed != 1 { track.scaleTimeRange(CMTimeRange(start: time(at), duration: long), toDuration: time(n)) }
        if s.speed < 1, part.rate * s.speed < 0.7 * Double(min(fps, 30)) { note(String(format: "Take %d is slowed to %.0f pictures a second and may look jerky: %@ was recorded with %.0f.", s.take ?? 0, part.rate * s.speed, part.name, part.rate)) }
        starts.append(Double(at) / Double(fps)); orders.append((at, at + n, i))
        at += n
    }
    let total = at

    // Written elsewhere and moved when complete, so nothing half done or left over lies beside the recording.
    let files = FileManager.default
    let desk = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: out, create: true)
    defer { try? files.removeItem(at: desk) }
    // Stopped halfway (Ctrl-C), the half video goes too.
    let stops = [SIGINT, SIGTERM].map { sig in
        signal(sig, SIG_IGN)
        let s = DispatchSource.makeSignalSource(signal: sig, queue: .global())
        s.setEventHandler { try? FileManager.default.removeItem(at: desk); _exit(130) }
        s.resume()
        return s
    }
    defer { stops.forEach { $0.cancel() } }
    let faces = try await FaceTrack(footage, spans)
    if faces.points.isEmpty { note("Nobody and nothing was found to follow, the crop stays in the middle.") }
    let framing = Framing(faces: faces, spans: spans, starts: starts, sizes: spans.map { footage.seen(footage.index($0.start)) }, focus: spans.map { s in s.take.flatMap { n in let f = edit.takes[n - 1].focus; return f.count == 2 ? CGPoint(x: f[0], y: 1 - f[1]) : nil } }, step: edit.takes.isEmpty ? set.zoom : 1)
    let stage = try await Stage(edit, spans, framing: framing, scale: Double(set.width) / Double(whole.settings.width), folder: folder, desk: desk)
    let lines = set.captions ? captions(edit, spans) : []
    if !set.captionFont.isEmpty, CaptionArt.named(set.captionFont, 20) == nil { note("There is no font called \"\(set.captionFont)\" on this Mac, the normal one is used.") }
    let art = CaptionArt(set, language: edit.language)
    // On a drawn page the outline of the captions would look dirty: there they stand on a plate.
    var onPage = set
    if set.captionBox.isEmpty { onPage.captionBox = set.ink; onPage.captionColor = set.paper; onPage.captionActive = set.accent }
    let pageArt = CaptionArt(onPage, language: edit.language)
    // Beside a picture that took half of a wide screen, the line stays with the speaker.
    let halfArt = CaptionArt(set, language: edit.language, share: 0.42)
    let W = Double(set.width), H = Double(set.height)

    func paint(_ source: CIImage, _ t: Double) -> CIImage {
        var image = source
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        let box = stage.speakerBox(t), c = framing.cut(t, box.size, zoom: stage.zoom(t))
        image = stage.graded(image.clampedToExtent().transformed(by: CGAffineTransform(scaleX: c.scale, y: c.scale).concatenating(.init(translationX: box.minX - c.x, y: -c.y)))).cropped(to: box)
        image = stage.draw(image, at: t)
        if let line = lines.last(where: { $0.start <= t + 1e-6 }), t < line.end {
            let active = line.words.lastIndex { $0.start <= t + 1e-6 } ?? 0
            let split = stage.split(t) > 0.5, beside = split && W > H
            let caption = (stage.page(t) ? pageArt : beside ? halfArt : art).image(line.words.map(\.text), active: active)
            // In a split the line sits on the border, where it covers neither face nor picture.
            let down = H > W && split ? 0.5 : set.captionY
            let cy = min(max(H * (1 - down) - caption.extent.height / 2, beside ? 0.03 * H : 0), H - caption.extent.height)
            image = caption.transformed(by: .init(translationX: (W * (beside ? 0.75 : 0.5) - caption.extent.width / 2).rounded(), y: cy.rounded())).composited(over: image)
        }
        return image.cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
    }
    let look: AVMutableVideoComposition
    if tracks.count == 1 {
        look = try await AVMutableVideoComposition.videoComposition(with: film) { request in request.finish(with: paint(request.sourceImage, request.compositionTime.seconds), context: nil) }
    } else {
        look = AVMutableVideoComposition(); look.customVideoCompositorClass = Painter.self
        look.instructions = orders.map { Painter.Order(CMTimeRange(start: time($0.from), end: time($0.to)), tracks[footage.parts[$0.part].kind]!.trackID, footage.parts[$0.part].turn, paint) }
    }
    look.renderSize = CGSize(width: W, height: H)
    look.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
    look.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
    // HDR recordings come out as ordinary Rec. 709.
    look.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
    look.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
    look.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2

    // Sound: the same spans, cut on the sample, 6 ms fade on each side.
    let fade = 288, there = mix.samples.count
    // The kept parts move forward inside the same memory. What is written never lies behind what is still to be read, unless takes change the order.
    let old = edit.takes.isEmpty ? nil : mix.samples
    if old != nil { mix.samples = [] ; mix.samples.reserveCapacity(2 * total * Sound.rate / fps) }
    var to = 0
    if let old { for s in spans {
        let n = Int((s.out * Double(fps)).rounded()) * Sound.rate / fps, a = Int((s.start * Double(Sound.rate)).rounded()), loud = s.speed == 1 ? Float(s.volume) : 0
        for k in 0..<n {
            let edge = loud * min(1, Float(min(k, n - 1 - k)) / Float(fade))
            for c in 0..<2 { let p = 2 * (a + k) + c; mix.samples.append(edge > 0 && p < there ? old[p] * edge : 0) }
        }
    }; to = mix.samples.count } else { for s in spans {
        let a = Int((s.start * Double(fps)).rounded()) * Sound.rate / fps, b = Int((s.end * Double(fps)).rounded()) * Sound.rate / fps
        let n = b - a
        for k in 0..<n {
            let edge = min(1, Float(min(k, n - 1 - k)) / Float(fade))
            for c in 0..<2 {
                let p = 2 * (a + k) + c, v = p < there ? mix.samples[p] * edge : 0
                if to < there { mix.samples[to] = v } else { mix.samples.append(v) }
                to += 1
            }
        }
    } }
    mix.samples.removeLast(mix.samples.count - to)
    let talk = edit.items.filter { $0.kind == .word && !edit.isCut($0) }.compactMap { edit.window($0.id, $0.id, spans) }
    let end = Double(total) / Double(fps)
    // Where somebody talks the voice leads. Without a word the music does, and what the camera heard lies under it.
    let spoken = talk.reduce(0) { $0 + $1.length } > 0.15 * end, led = !spoken && !pieces.isEmpty
    // Scenes with a voice between scenes with music: the voice is measured alone, and the music opens up as soon as it ends.
    let scenes = pieces.isEmpty || talk.isEmpty ? [] : edit.takes.indices.filter { edit.takes[$0].talk }.compactMap { edit.window(take: $0 + 1, spans) }
    var said: [Float] = []
    for s in scenes {
        let a = min(mix.samples.count, 2 * Int(s.start * Double(Sound.rate))), b = min(mix.samples.count, 2 * Int(s.end * Double(Sound.rate)))
        said += mix.samples[a..<b]
    }
    let level = scenes.isEmpty ? nil : Sound(said).loudness()
    if let level { mix.amplify(max(-30, min(30, set.loudness - level))) }
    else if led { mix.normalise(to: set.loudness - 14, atMost: 12) } else { mix.normalise(to: set.loudness, atMost: spoken ? 30 : 15) }
    let voiceAlone = level != nil ? set.loudness : pieces.isEmpty ? nil : led ? set.loudness : mix.loudness()   // music is measured against the voice, not against other music
    for p in pieces {
        let tune = try await readSound(AVURLAsset(url: p.file, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]))
        let w = p.music.from.flatMap { a in p.music.to.flatMap { edit.window(a, $0, spans) } } ?? Span(0, end)
        var m = p.music
        if level != nil { m.lift = max(m.lift, m.under - 2) } else if led { m.under = 0; m.lift = 0 }
        mix.add(tune, m, in: w, speech: level != nil ? scenes : talk, voice: voiceAlone, hard: !edit.takes.isEmpty)
    }
    for e in stage.effects { mix.add(effect: e.name, at: e.time) }
    if !pieces.isEmpty || !stage.effects.isEmpty { mix.normalise(to: set.loudness) }

    let half = desk.appendingPathComponent("draft." + (out.pathExtension.isEmpty ? "mp4" : out.pathExtension))
    let writer = try AVAssetWriter(outputURL: half, fileType: out.pathExtension.lowercased() == "mov" ? .mov : .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let picture = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: set.width, AVVideoHeightKey: set.height,
        AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Int(W * H * Double(fps) * 0.12), AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
    ])
    let voice = AVAssetWriterInput(mediaType: .audio, outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Sound.rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000])
    writer.add(picture); writer.add(voice)
    let reader = try AVAssetReader(asset: film)
    let frames = AVAssetReaderVideoCompositionOutput(videoTracks: Array(tracks.values), videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
    frames.videoComposition = look
    frames.alwaysCopiesSampleData = false
    reader.add(frames)
    guard reader.startReading() else { throw reader.error ?? Failure("cannot read the picture") }
    guard writer.startWriting() else { throw writer.error ?? Failure("cannot write \(out.path)") }
    writer.startSession(atSourceTime: .zero)

    let pictures = Supply(picture) { frames.copyNextSampleBuffer() }
    let finished = mix
    var sent = 0
    let voices = Supply(voice) {
        guard sent < finished.frames else { return nil }
        let n = min(4800, finished.frames - sent)
        defer { sent += n }
        return pcm(finished, from: sent, count: n)
    }
    async let pictureDone: Void = pictures.run()
    async let voiceDone: Void = voices.run()
    _ = await (pictureDone, voiceDone)
    if reader.status == .failed { writer.cancelWriting(); throw reader.error ?? Failure("the picture broke off") }
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? Failure("cannot finish \(out.path)") }
    try mayWrite()
    try? files.removeItem(at: out)
    try files.moveItem(at: half, to: out)
    if !edit.chapters.isEmpty {
        print("Chapters for the description:\n" + edit.chapterList(spans).joined(separator: "\n"))
        for p in edit.chapterProblems(spans) { note("YouTube will show no chapters: \(p).") }
    }
    note(String(format: "%@  %.1f s, was %.1f s, %d cuts", out.path, Double(total) / Double(fps), edit.duration, max(0, spans.count - 1)))
}

/// Hands buffers to the writer on one private queue, which is what makes it safe to send across.
private final class Supply: @unchecked Sendable {
    private let input: AVAssetWriterInput
    private let next: () -> CMSampleBuffer?
    private var over = false
    init(_ input: AVAssetWriterInput, _ next: @escaping () -> CMSampleBuffer?) { self.input = input; self.next = next }

    func run() async {
        await withCheckedContinuation { done in
            input.requestMediaDataWhenReady(on: DispatchQueue(label: "editlikeme.supply")) { [self] in
                while !over, input.isReadyForMoreMediaData {
                    if let buffer = next(), input.append(buffer) { continue }
                    over = true; input.markAsFinished(); done.resume()
                }
            }
        }
    }
}

private func pcm(_ sound: Sound, from: Int, count: Int) -> CMSampleBuffer? {
    var about = AudioStreamBasicDescription(mSampleRate: Double(Sound.rate), mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
        mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
    var format: CMAudioFormatDescription?
    CMAudioFormatDescriptionCreate(allocator: nil, asbd: &about, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
    var block: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: count * 8, blockAllocator: nil, customBlockSource: nil,
        offsetToData: 0, dataLength: count * 8, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    guard let block, let format else { return nil }
    sound.samples.withUnsafeBufferPointer { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress! + 2 * from, blockBuffer: block, offsetIntoDestination: 0, dataLength: count * 8) }
    var buffer: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count,
        presentationTimeStamp: CMTime(value: CMTimeValue(from), timescale: CMTimeScale(Sound.rate)), packetDescriptions: nil, sampleBufferOut: &buffer)
    return buffer
}
