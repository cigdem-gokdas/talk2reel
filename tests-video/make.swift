// Makes a test video whose cut points are known: make <kind> <out.mov>  (kinds: landscape vertical rotated hdr vfr shown)
// Speech comes from the Mac's own voice. The true times go to <out>.truth.json.
import AVFoundation
import AppKit

let kind = CommandLine.arguments[1], out = URL(fileURLWithPath: CommandLine.arguments[2])
let rate = 48_000.0
let script: [(text: String, pause: Double)] = [
    ("Merhaba arkadaşlar, bugün size ilk seramik denememi anlatacağım.", 1.4), ("ııı", 0.5),
    ("Çamuru yoğurmak düşündüğümden çok daha zordu.", 2.1), ("Çamuru yoğurmak sandığımdan daha zordu.", 0.9), ("ııı", 1.2),
    ("Sonunda küçük bir bardak yaptım ve çok mutlu oldum.", 0.6), ("Haftaya görüşmek üzere, kendinize iyi bakın.", 1.0),
]
func speak(_ t: String) throws -> [Float] {
    if t == "ııı" { // a hummed vowel, 0.7 s: the recogniser has no word for it
        return (0..<Int(0.7 * rate)).map { i in
            let s = Double(i) / rate
            let v = (1...12).reduce(0.0) { $0 + sin(2 * .pi * 190 * Double($1) * s) / Double($1) }
            return Float(0.10 * v * min(1, s / 0.05, (0.7 - s) / 0.05))
        }
    }
    let url = URL(fileURLWithPath: NSTemporaryDirectory() + UUID().uuidString + ".wav")
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    p.arguments = ["-v", "Yelda", "--data-format=LEF32@48000", "-o", url.path, t]
    try p.run(); p.waitUntilExit()
    let f = try AVAudioFile(forReading: url)
    let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length))!
    try f.read(into: b); try FileManager.default.removeItem(at: url)
    let s = Array(UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength)))
    let a = s.firstIndex { abs($0) > 0.01 } ?? 0, z = s.lastIndex { abs($0) > 0.01 } ?? s.count - 1
    return Array(s[a...z])
}
var sound = [Float](repeating: 0, count: Int(0.8 * rate)), truth: [[String: Any]] = [], marks: [Double] = []
for (t, pause) in script {
    let s = try speak(t), start = Double(sound.count) / rate
    sound += s
    truth.append(["text": t, "start": start, "end": Double(sound.count) / rate])
    if t != "ııı" { marks.append((((start + 0.8) * 30).rounded()) / 30) }
    sound += [Float](repeating: 0, count: Int(pause * rate))
}
for i in sound.indices { sound[i] += Float.random(in: -0.0008...0.0008) }   // room noise
// Sync marks: a white picture and a 15 kHz tone, together, for 0.1 s inside each sentence.
for m in marks { for i in 0..<4800 { sound[Int(m * rate) + i] += Float(0.12 * sin(2 * .pi * 15_000 * Double(i) / rate)) } }
let length = Double(sound.count) / rate

let hdr = kind == "hdr", rotated = kind == "rotated"
let (w, h) = kind == "vertical" ? (1080, 1920) : (1920, 1080)
try? FileManager.default.removeItem(at: out)
let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
var look: [String: Any] = [AVVideoCodecKey: hdr ? AVVideoCodecType.hevc : .h264, AVVideoWidthKey: w, AVVideoHeightKey: h]
if hdr {
    look[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020]
    look[AVVideoCompressionPropertiesKey] = [AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String]
}
let pic = AVAssetWriterInput(mediaType: .video, outputSettings: look)
if rotated { pic.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(h), ty: 0) }
let format = hdr ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: pic, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: format, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
let voice = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 160000])
writer.add(pic); writer.add(voice); writer.startWriting(); writer.startSession(atSourceTime: .zero)
let ci = CIContext()
let group = DispatchGroup(); group.enter(); group.enter()
var times: [Double] = [], t = 0.0, k = 0
while t < length { times.append(t); k += 1; t += kind == "vfr" ? [1.0 / 60, 1.0 / 24, 1.0 / 30, 1.0 / 20][k % 4] : 1.0 / 30 }
if kind == "vfr" { times = Set((times + marks + marks.map { $0 + 0.1 }).map { ($0 * 6000).rounded() }).sorted().map { $0 / 6000 } }
var f = 0
pic.requestMediaDataWhenReady(on: DispatchQueue(label: "p")) {
    while pic.isReadyForMoreMediaData {
        guard f < times.count else { pic.markAsFinished(); group.leave(); return }
        let now = times[f]; f += 1
        let on = marks.contains { now >= $0 - 1e-4 && now < $0 + 0.1 - 1e-4 }
        let slide = CGFloat(now.truncatingRemainder(dividingBy: 4) / 4)
        var img = CIImage(color: on ? .white : CIColor(red: 0.16, green: 0.22, blue: 0.24)).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
        if !on { img = CIImage(color: CIColor(red: 0.35, green: 0.45, blue: 0.42)).cropped(to: CGRect(x: slide * CGFloat(w), y: 0, width: 40, height: CGFloat(h))).composited(over: img) }
        // shown: in the silence after the third sentence a cup is held up, without a word.
        if kind == "shown", let end = truth[2]["end"] as? Double, now > end + 0.4, now < end + 1.8 {
            let up = CGFloat(min(1, (now - end - 0.4) / 0.4)) * 500
            img = CIImage(color: CIColor(red: 0.9, green: 0.55, blue: 0.3)).cropped(to: CGRect(x: CGFloat(w) / 2 - 300, y: up - 200, width: 600, height: 620)).composited(over: img)
        }
        var buf: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buf)
        ci.render(img, to: buf!, bounds: img.extent, colorSpace: CGColorSpace(name: hdr ? CGColorSpace.itur_2100_HLG : CGColorSpace.sRGB))
        adaptor.append(buf!, withPresentationTime: CMTime(seconds: now, preferredTimescale: 6000))
    }
}
var asbd = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
var fd: CMAudioFormatDescription?; CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &fd)
var at = 0
voice.requestMediaDataWhenReady(on: DispatchQueue(label: "v")) {
    while voice.isReadyForMoreMediaData {
        guard at < sound.count else { voice.markAsFinished(); group.leave(); return }
        let n = min(4800, sound.count - at)
        var bb: CMBlockBuffer?; CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: 4 * n, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: 4 * n, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &bb)
        sound.withUnsafeBufferPointer { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress! + at, blockBuffer: bb!, offsetIntoDestination: 0, dataLength: 4 * n) }
        var sb: CMSampleBuffer?; CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: bb!, formatDescription: fd!, sampleCount: n, presentationTimeStamp: CMTime(value: CMTimeValue(at), timescale: 48000), packetDescriptions: nil, sampleBufferOut: &sb)
        voice.append(sb!); at += n
    }
}
group.wait()
let done = DispatchSemaphore(value: 0); writer.finishWriting { done.signal() }; done.wait()
guard writer.status == .completed else { print("failed: \(String(describing: writer.error))"); exit(1) }
try JSONSerialization.data(withJSONObject: ["marks": marks, "said": truth], options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: out.path + ".truth.json"))
print("\(kind): \(String(format: "%.1f", length)) s")
