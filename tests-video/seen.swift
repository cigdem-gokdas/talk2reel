// What is in every picture of a result: seen <video>. One line: time, colour of the ground, share of white, where the red mark is (from left, from top), and the loudness of that moment.
import AVFoundation
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1])), reader = try AVAssetReader(asset: asset), v = try await asset.loadTracks(withMediaType: .video)[0]
let out = AVAssetReaderTrackOutput(track: v, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 128, kCVPixelBufferHeightKey as String: 128])
reader.add(out); reader.startReading()
while let s = out.copyNextSampleBuffer() {
    guard let p = CMSampleBufferGetImageBuffer(s) else { continue }
    CVPixelBufferLockBaseAddress(p, .readOnly); let b = CVPixelBufferGetBaseAddress(p)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(p)
    var count: [Int: Int] = [:], white = 0, rx = 0.0, ry = 0.0, red = 0.0
    for y in 0..<128 { for x in 0..<128 {
        let q = y * row + 4 * x, B = Int(b[q]), G = Int(b[q + 1]), R = Int(b[q + 2])
        if min(R, G, B) > 130, max(R, G, B) - min(R, G, B) < 24 { white += 1 } else if R > 150, G < 75, B < 75 { red += 1; rx += Double(x); ry += Double(y) } else { count[(R / 8) << 16 | (G / 8) << 8 | (B / 8), default: 0] += 1 }
    } }
    let c = count.max { $0.value < $1.value }?.key ?? 0
    print(String(format: "%.4f %d %d %d %.4f %.2f %.2f", CMSampleBufferGetPresentationTimeStamp(s).seconds, (c >> 16) * 8, (c >> 8 & 255) * 8, (c & 255) * 8, Double(white) / 16384, red > 8 ? rx / red / 128 : -1, red > 8 ? ry / red / 128 : -1))
    CVPixelBufferUnlockBaseAddress(p, .readOnly)
}
