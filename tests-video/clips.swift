// Makes recordings whose truth is known: clips <folder>
// A song of 112 beats a minute, three cameras that filmed the same dance (a white flash on every beat), a silent one, and a photo.
// Every camera has its own colour and a red mark at the top left, so a mixed-up or turned picture is seen.
import AppKit
import AVFoundation

let folder = URL(fileURLWithPath: CommandLine.arguments[1]), rate = 48_000.0, tempo = 112.0, first = 0.6, long = 40.0
try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
var song = [Float](repeating: 0, count: Int(long * rate)), t = first, n = 0, seed: UInt64 = 5
func chance() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
while t < long - 0.3 {
    let loud = t > 20 ? 1.0 : 0.4, deep = n % 4 == 0
    for k in 0..<9600 { let x = Double(k) / rate; song[Int(t * rate) + k] += Float(loud * (deep ? 0.6 : 0.25) * sin(2 * .pi * (deep ? 55 : 260) * x) * exp(-x * 22)) }
    t += 60 / tempo; n += 1
}
// A melody that never repeats, so only one place fits.
for _ in 0..<90 { let i = Int(chance() * (long - 1) * rate), f = 300 + 900 * chance(); for k in 0..<12_000 { let x = Double(k) / rate; song[i + k] += Float(0.12 * sin(2 * .pi * f * x) * exp(-x * 9)) } }
func write(_ s: [Float], _ url: URL) throws {
    try? FileManager.default.removeItem(at: url)
    let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 128_000])
    let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(s.count))!; b.frameLength = AVAudioFrameCount(s.count)
    for i in s.indices { b.floatChannelData![0][i] = s[i] }
    try file.write(from: b)
}
try write(song, folder.appendingPathComponent("song.m4a"))

struct Camera { let name: String, w: Int, h: Int, fps: Double, from: Double, seconds: Double, colour: CIColor, turned: Bool, hdr: Bool, heard: Bool }
let cameras = [
    Camera(name: "1-wide.mov", w: 1920, h: 1080, fps: 30, from: 2.37, seconds: 14, colour: CIColor(red: 0.1, green: 0.25, blue: 0.5), turned: false, hdr: false, heard: true),
    Camera(name: "2-phone.mov", w: 1920, h: 1080, fps: 60, from: 5.81, seconds: 14, colour: CIColor(red: 0.1, green: 0.4, blue: 0.15), turned: true, hdr: false, heard: true),
    Camera(name: "3-hdr.mov", w: 1280, h: 720, fps: 30, from: 1.2, seconds: 20, colour: CIColor(red: 0.45, green: 0.3, blue: 0.05), turned: false, hdr: true, heard: true),
    Camera(name: "4-silent.mov", w: 1280, h: 720, fps: 60, from: 0, seconds: 5, colour: CIColor(red: 0.35, green: 0.1, blue: 0.4), turned: false, hdr: false, heard: false),
]
let ci = CIContext()
for c in cameras {
    let url = folder.appendingPathComponent(c.name); try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    var look: [String: Any] = [AVVideoCodecKey: c.hdr ? AVVideoCodecType.hevc : .h264, AVVideoWidthKey: c.w, AVVideoHeightKey: c.h]
    if c.hdr {
        look[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020]
        look[AVVideoCompressionPropertiesKey] = [AVVideoProfileLevelKey: "HEVC_Main10_AutoLevel"]
    }
    let pic = AVAssetWriterInput(mediaType: .video, outputSettings: look)
    if c.turned { pic.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(c.h), ty: 0) }
    let buffers = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: pic, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: c.hdr ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: c.w, kCVPixelBufferHeightKey as String: c.h])
    writer.add(pic)
    let (W, H) = c.turned ? (Double(c.h), Double(c.w)) : (Double(c.w), Double(c.h))   // as a person sees it
    writer.startWriting(); writer.startSession(atSourceTime: .zero)
    for i in 0..<Int(c.seconds * c.fps) {
        let now = Double(i) / c.fps, at = now + c.from, beat = (at - first) / (60 / tempo), since = (beat - (beat + 1e-6).rounded(.down)) * 60 / tempo
        var img = CIImage(color: c.colour).cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
        img = CIImage(color: CIColor(red: 0.9, green: 0.05, blue: 0.05)).cropped(to: CGRect(x: 0.36 * W, y: 0.8 * H, width: 0.06 * W, height: 0.2 * H)).composited(over: img)
        if c.heard, beat >= 0, since < 0.1 { img = CIImage(color: .white).cropped(to: CGRect(x: 0.45 * W, y: 0.3 * H, width: 0.1 * W, height: 0.4 * H)).composited(over: img) }
        if !c.heard { img = CIImage(color: .white).cropped(to: CGRect(x: (0.4 + 0.2 * now / c.seconds) * W, y: 0, width: 8, height: H)).composited(over: img) }
        if c.turned { img = img.transformed(by: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(c.w), ty: 0)) }
        var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, buffers.pixelBufferPool!, &b)
        ci.render(img, to: b!, bounds: CGRect(x: 0, y: 0, width: c.w, height: c.h), colorSpace: CGColorSpace(name: c.hdr ? CGColorSpace.itur_2100_HLG : CGColorSpace.sRGB))
        while !pic.isReadyForMoreMediaData { usleep(500) }
        buffers.append(b!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(c.fps)))
    }
    pic.markAsFinished()
    let done = DispatchSemaphore(value: 0); writer.finishWriting { done.signal() }; done.wait()
    guard writer.status == .completed else { print("failed: \(c.name) \(String(describing: writer.error))"); exit(1) }
    if !c.heard { continue }
    // The room: quieter, with noise.
    let a = Int(c.from * rate), heard = song[a..<(a + Int(c.seconds * rate))].map { 0.3 * $0 + Float(0.01 * (chance() - 0.5)) }
    let voice = folder.appendingPathComponent("v.m4a"); try write(Array(heard), voice)
    let film = AVMutableComposition(), picture = AVURLAsset(url: url), sound = AVURLAsset(url: voice), range = CMTimeRange(start: .zero, duration: CMTime(seconds: c.seconds, preferredTimescale: 600))
    let v = film.addMutableTrack(withMediaType: .video, preferredTrackID: 1)!, pt = try await picture.loadTracks(withMediaType: .video)[0]
    try v.insertTimeRange(range, of: pt, at: .zero); v.preferredTransform = try await pt.load(.preferredTransform)
    try film.addMutableTrack(withMediaType: .audio, preferredTrackID: 2)!.insertTimeRange(range, of: try await sound.loadTracks(withMediaType: .audio)[0], at: .zero)
    let both = folder.appendingPathComponent("both.mov"); try? FileManager.default.removeItem(at: both)
    try await AVAssetExportSession(asset: film, presetName: AVAssetExportPresetPassthrough)!.export(to: both, as: .mov)
    _ = try FileManager.default.replaceItemAt(url, withItemAt: both); try FileManager.default.removeItem(at: voice)
}
let photo = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 1200, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: photo); NSColor(srgbRed: 0.85, green: 0.75, blue: 0.2, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 900, height: 1200).fill()
NSColor(srgbRed: 0.9, green: 0.05, blue: 0.05, alpha: 1).setFill(); NSRect(x: 324, y: 960, width: 54, height: 240).fill()
try photo.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("5-photo.png"))
print("made \(cameras.count) clips, a photo and a song")
