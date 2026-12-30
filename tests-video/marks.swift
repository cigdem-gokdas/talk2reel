// Prints when the picture turns white and when the 15 kHz tone starts: marks <video>
import AVFoundation
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
let video = try await asset.loadTracks(withMediaType: .video)[0], audio = try await asset.loadTracks(withMediaType: .audio)[0]
var picture: [Double] = [], tone: [Double] = []
do {
    let r = try AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: video, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
    r.add(o); r.startReading(); var was = true
    while let b = o.copyNextSampleBuffer() {
        guard let p = CMSampleBufferGetImageBuffer(b) else { continue }
        CVPixelBufferLockBaseAddress(p, .readOnly)
        let y = CVPixelBufferGetBaseAddressOfPlane(p, 0)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRowOfPlane(p, 0)
        var sum = 0, n = 0
        for j in stride(from: 0, to: CVPixelBufferGetHeight(p) / 2, by: 16) { for i in stride(from: 0, to: CVPixelBufferGetWidth(p), by: 16) { sum += Int(y[j * row + i]); n += 1 } }
        CVPixelBufferUnlockBaseAddress(p, .readOnly)
        let on = sum / n > 125
        if on && !was { picture.append(CMSampleBufferGetPresentationTimeStamp(b).seconds) }
        was = on
    }
}
do {
    let r = try AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: audio, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false])
    r.add(o); r.startReading(); var s: [Float] = [], first: Double?
    while let b = o.copyNextSampleBuffer() {
        if first == nil { first = CMSampleBufferGetPresentationTimeStamp(b).seconds }
        let d = CMSampleBufferGetDataBuffer(b)!; var part = [Float](repeating: 0, count: CMBlockBufferGetDataLength(d) / 4)
        CMBlockBufferCopyDataBytes(d, atOffset: 0, dataLength: 4 * part.count, destination: &part); s += part
    }
    var quiet = 1.0
    for k in 0..<(s.count / 96) {   // 2 ms windows
        var a = 0.0, c = 0.0
        for i in 0..<96 { let w = 2 * Double.pi * 15000 * Double(i) / 48000; a += Double(s[96 * k + i]) * cos(w); c += Double(s[96 * k + i]) * sin(w) }
        let level = (a * a + c * c).squareRoot() / 48, t = (first ?? 0) + Double(k) * 0.002
        if level > 0.03 { if quiet > 0.05 { tone.append(t) }; quiet = 0 } else { quiet += 0.002 }
    }
}
print(picture.map { String(format: "%.3f", $0) }.joined(separator: " "))
print(tone.map { String(format: "%.3f", $0) }.joined(separator: " "))
