// Encodes the store gameplay video with macOS AVFoundation (no ffmpeg needed):
// PNG frames (30 fps) -> H.264, plus the movie writer's WAV trimmed to line up -> AAC, in an mp4.
//   swift tools/encode_video.swift <frames dir> <audio.wav> <audio offset seconds> <out.mp4>
// The offset is how far into the WAV the first frame happens (frames the movie writer recorded
// before tools/store_capture.gd started capturing, divided by 30).
import AVFoundation
import CoreImage
import Foundation

let args = CommandLine.arguments
guard args.count == 5, let offset = Double(args[3]) else {
    print("usage: encode_video.swift <frames dir> <audio.wav> <audio offset seconds> <out.mp4>")
    exit(2)
}
let framesDir = URL(fileURLWithPath: args[1])
let wavURL = URL(fileURLWithPath: args[2])
let outURL = URL(fileURLWithPath: args[4])
let fps: Int32 = 30

let frames = try FileManager.default.contentsOfDirectory(at: framesDir, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "png" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
guard let first = CIImage(contentsOf: frames[0]) else { print("cannot read \(frames[0])"); exit(1) }
let width = Int(first.extent.width), height = Int(first.extent.height)

// 1) video only
let silentURL = outURL.deletingLastPathComponent().appendingPathComponent("video_only.mp4")
try? FileManager.default.removeItem(at: silentURL)
let writer = try AVAssetWriter(outputURL: silentURL, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: width, AVVideoHeightKey: height,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 5_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
let ctx = CIContext()
for (i, url) in frames.enumerated() {
    while !input.isReadyForMoreMediaData { usleep(1000) }
    guard let img = CIImage(contentsOf: url), let pool = adaptor.pixelBufferPool else { continue }
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
    guard let buffer = pb else { continue }
    ctx.render(img, to: buffer)
    adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
guard writer.status == .completed else { print("video failed: \(String(describing: writer.error))"); exit(1) }

// 2) add the audio, trimmed to start with the first frame
let duration = CMTime(value: CMTimeValue(frames.count), timescale: fps)
let video = AVURLAsset(url: silentURL)
let audio = AVURLAsset(url: wavURL)
let comp = AVMutableComposition()
let vTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
try vTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: video.tracks(withMediaType: .video)[0], at: .zero)
if let a = audio.tracks(withMediaType: .audio).first {
    let aTrack = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    let start = CMTime(seconds: offset, preferredTimescale: 48000)
    try aTrack.insertTimeRange(CMTimeRange(start: start, duration: duration), of: a, at: .zero)
}
try? FileManager.default.removeItem(at: outURL)
guard let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else { exit(1) }
export.outputURL = outURL
export.outputFileType = .mp4
let exported = DispatchSemaphore(value: 0)
export.exportAsynchronously { exported.signal() }
exported.wait()
try? FileManager.default.removeItem(at: silentURL)
if export.status == .completed {
    print("wrote \(outURL.path): \(frames.count) frames, \(width)x\(height), \(Double(frames.count) / Double(fps)) s")
} else {
    print("export failed: \(String(describing: export.error))")
    exit(1)
}
