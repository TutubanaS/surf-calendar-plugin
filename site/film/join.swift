// swift join.swift <folder of numbered .jpg> <frames a second> <out.mp4> [sound]: H.264, 1080 x 1920, with the sound laid under it.
import AVFoundation
import ImageIO

let args = CommandLine.arguments, folder = URL(fileURLWithPath: args[1]), fps = Int32(args[2])!, out = URL(fileURLWithPath: args[3])
let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
func picture(_ url: URL) -> CGImage { CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL, nil)!, 0, nil)! }
let first = picture(files[0]), w = first.width, h = first.height
let silent = args.count > 4 ? out.deletingPathExtension().appendingPathExtension("silent.mp4") : out
try? FileManager.default.removeItem(at: silent)
let writer = try AVAssetWriter(outputURL: silent, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
    AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 18_000_000, AVVideoMaxKeyFrameIntervalKey: Int(fps) * 2, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
])
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
writer.add(input); writer.startWriting(); writer.startSession(atSourceTime: .zero)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
for (i, file) in files.enumerated() {
    autoreleasepool {
        while !input.isReadyForMoreMediaData { usleep(2000) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        CVPixelBufferLockBaseAddress(buffer!, [])
        let g = CGContext(data: CVPixelBufferGetBaseAddress(buffer!), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        g.draw(picture(file), in: CGRect(x: 0, y: 0, width: w, height: h))
        CVPixelBufferUnlockBaseAddress(buffer!, [])
        if !adaptor.append(buffer!, withPresentationTime: CMTime(value: Int64(i), timescale: fps)) { fatalError("\(writer.error!)") }
    }
}
input.markAsFinished()
await writer.finishWriting()
if let error = writer.error { fatalError("\(error)") }
if args.count > 4 {
    let all = AVMutableComposition(), film = AVURLAsset(url: silent), sound = AVURLAsset(url: URL(fileURLWithPath: args[4]))
    let long = try await film.load(.duration)
    let v = all.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!, a = all.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try v.insertTimeRange(CMTimeRange(start: .zero, duration: long), of: try await film.loadTracks(withMediaType: .video)[0], at: .zero)
    try a.insertTimeRange(CMTimeRange(start: .zero, duration: min(long, try await sound.load(.duration))), of: try await sound.loadTracks(withMediaType: .audio)[0], at: .zero)
    try? FileManager.default.removeItem(at: out)
    let export = AVAssetExportSession(asset: all, presetName: AVAssetExportPresetHighestQuality)!
    try await export.export(to: out, as: .mp4)
    try? FileManager.default.removeItem(at: silent)
}
print("\(out.path): \(files.count) frames, \(w) x \(h)")
