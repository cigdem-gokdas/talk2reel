import AVFoundation
import EditCore
import Speech

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ d: String) { description = d }
}

func note(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

/// The first audio track as 48 kHz stereo, placed at its real start time.
func readSound(_ asset: AVAsset) async throws -> Sound {
    guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw Failure("this file has no sound") }
    let length = try await asset.load(.duration).seconds
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Sound.rate, AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ])
    reader.add(output)
    guard reader.startReading() else { throw reader.error ?? Failure("cannot read the sound") }
    var samples = [Float](repeating: 0, count: 2 * Int((length * Double(Sound.rate)).rounded(.up)))
    while let buffer = output.copyNextSampleBuffer() {
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
        let bytes = CMBlockBufferGetDataLength(block)
        var part = [Float](repeating: 0, count: bytes / 4)
        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes, destination: &part)
        let at = 2 * Int((CMSampleBufferGetPresentationTimeStamp(buffer).seconds * Double(Sound.rate)).rounded())
        let from = max(0, -at), to = min(part.count, samples.count - at)
        if from < to { samples.replaceSubrange((at + from)..<(at + to), with: part[from..<to]) }
    }
    if reader.status == .failed { throw reader.error ?? Failure("the sound broke off") }
    return Sound(samples)
}

func writeWav(_ sound: Sound, _ url: URL) throws {
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(Sound.rate), channels: 1, interleaved: false)!
    let file = try AVAudioFile(forWriting: url, settings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Sound.rate, AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
    ])
    var at = 0
    while at < sound.frames {
        let n = min(Sound.rate, sound.frames - at)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n))!
        buffer.frameLength = AVAudioFrameCount(n)
        for i in 0..<n { buffer.floatChannelData![0][i] = (sound.samples[2 * (at + i)] + sound.samples[2 * (at + i) + 1]) / 2 }
        try file.write(from: buffer)
        at += n
    }
}

/// Words with times, from the speech model that belongs to macOS. The sound stays on the Mac.
func recognise(_ sound: Sound, language: String) async throws -> [Item] {
    let wanted = Locale(identifier: language)
    guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: wanted) else {
        let all = await DictationTranscriber.supportedLocales.map { $0.identifier(.bcp47) }.sorted()
        throw Failure("macOS cannot transcribe \(language). It knows: \(all.joined(separator: ", "))")
    }
    let module = DictationTranscriber(locale: locale, preset: .timeIndexedLongDictation)
    switch await AssetInventory.status(forModules: [module]) {
    case .installed: break
    case .unsupported: throw Failure("this Mac cannot run the speech model for \(language)")
    default:
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            note("Fetching Apple's speech model for \(language), once per language...")
            try await request.downloadAndInstall()
        }
    }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("editlikeme-\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: url) }
    try writeWav(sound, url)
    let analyzer = SpeechAnalyzer(modules: [module])
    let collect = Task { () throws -> [Item] in
        var words: [Item] = []
        for try await result in module.results where result.isFinal {
            var open = false   // the last piece ended without a space, so the word goes on
            for run in result.text.runs {
                let raw = String(result.text[run.range].characters)
                guard let time = run.audioTimeRange else { if raw.contains(where: \.isWhitespace) { open = false }; continue }
                let parts = raw.split(whereSeparator: \.isWhitespace).map(String.init)
                if parts.isEmpty { open = false; continue }
                // Several words can share one time range: split it by length.
                let letters = Double(parts.reduce(0) { $0 + $1.count })
                var at = time.start.seconds
                for (i, p) in parts.enumerated() {
                    let end = at + time.duration.seconds * Double(p.count) / letters
                    if !p.contains(where: { $0.isLetter || $0.isNumber }), !words.isEmpty {
                        words[words.count - 1].text += p   // a full stop on its own belongs to the word before
                    } else if i == 0, open, !raw.first!.isWhitespace, let last = words.last, at - last.end < 0.3 {
                        words[words.count - 1].text = joinPieces(last.text, p, language: language); words[words.count - 1].end = end
                    } else { words.append(Item(id: 0, kind: .word, text: p, start: at, end: end)) }
                    at = end
                }
                open = !raw.last!.isWhitespace
            }
        }
        return words
    }
    // Once open, the file needs no name: no copy of the voice stays behind, even if this is stopped halfway.
    let voice = try AVAudioFile(forReading: url)
    try? FileManager.default.removeItem(at: url)
    if let last = try await analyzer.analyzeSequence(from: voice) {
        try await analyzer.finalizeAndFinish(through: last)
    } else { await analyzer.cancelAndFinishNow() }
    return try await collect.value
}

/// Everything that is heard in one recording: words with times, sounds without a word, and what kind of sound it is.
func heard(_ sound: Sound, language: String) async throws -> [Item] {
    let env = sound.envelope()
    guard (env.db.max() ?? -100) > -55 else { return [] }
    var words = try await recognise(sound, language: language)
    // The recogniser sometimes skips a sentence. Play it every long unnamed sound once more, alone. Without any word it is music or noise.
    let missed = words.isEmpty ? [] : refine(words, env).filter { $0.kind == .sound && $0.end - $0.start >= 0.9 }
    for m in missed {
        let from = max(0, m.start - 0.15), to = min(Double(sound.frames) / Double(Sound.rate), m.end + 0.15)
        let a = Int(from * Double(Sound.rate)), b = Int(to * Double(Sound.rate))
        let quiet = [Float](repeating: 0, count: Sound.rate)   // half a second of silence on both sides
        let again = try await recognise(Sound(quiet + sound.samples[(2 * a)..<(2 * b)] + quiet), language: language)
        for var w in again {
            w.start = max(w.start - 0.5 + from, m.start); w.end = min(w.end - 0.5 + from, m.end)
            if w.end - w.start > 0.04 { words.append(w) }
        }
    }
    if words.isEmpty { return [] }
    var items = refine(words, env)
    // Laughter or applause says more about a moment than "a sound".
    if let ear = try? Listener.listen(sound) {
        for i in items.indices where items[i].kind == .sound && items[i].end - items[i].start >= 0.5 { items[i].text = ear.name(items[i].start, items[i].end) ?? "" }
    }
    return items
}

/// `clips` is empty for a single recording of somebody who talks. `listen` is false when only music is heard.
func transcribe(_ footage: Footage, source: String, clips: [Recording] = [], listen: Bool = true, language: String) async throws -> Edit {
    var items: [Item] = [], length = footage.length
    // Each on its own: a quiet phone must not be measured against a loud stage.
    if listen { for p in footage.parts where p.heard {
        let sound = try await readSound(p.asset)
        if clips.isEmpty { length = min(length, Double(sound.frames) / Double(Sound.rate)) }
        items += try await heard(sound, language: language).map { var i = $0; i.start += p.start; i.end = min(i.end + p.start, p.start + max(p.length, 0.1) + 0.15); return i }.filter { $0.end > $0.start }
    } }
    if items.isEmpty, clips.isEmpty { throw Failure("no \(language) speech found. For a video without words: editlikeme gather") }
    var edit = Edit(source: source, language: language, duration: length, items: clips.isEmpty ? withSilences(items, duration: length) : withSilences(items, in: clips))
    edit.clips = clips
    if !items.isEmpty { try await seeSilences(&edit, footage) }
    return edit
}
