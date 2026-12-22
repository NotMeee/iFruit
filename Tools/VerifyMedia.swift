import AVFoundation
import Foundation
import ImageIO

// Release PNGs can contain Apple's CgBI chunks. Check the files with Apple's decoders.
let bundle = URL(fileURLWithPath: CommandLine.arguments[1])
let list = try FileManager.default.contentsOfDirectory(at: bundle, includingPropertiesForKeys: nil)
let pictures = list.filter { ["jpg", "png"].contains($0.pathExtension) }
let sounds = list.filter { $0.pathExtension == "wav" }
let videos = list.filter { $0.pathExtension == "mp4" }

for file in pictures {
    try autoreleasepool {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let bitmap = CGImageSourceCreateImageAtIndex(source, 0, options),
              min(bitmap.width, bitmap.height) > 40,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: file])
        }
    }
}
for file in sounds {
    let audio = try AVAudioFile(forReading: file)
    precondition(audio.length > 0, file.lastPathComponent)
}
for file in videos {
    let media = AVURLAsset(url: file)
    let tracks = try await media.loadTracks(withMediaType: .video)
    precondition(!tracks.isEmpty, file.lastPathComponent)
    let duration = try await media.load(.duration)
    let decoder = AVAssetImageGenerator(asset: media)
    let frame = try await decoder.image(at: CMTimeMultiplyByFloat64(duration, multiplier: 0.5))
    precondition(frame.image.width > 100 && frame.image.height > 100, file.lastPathComponent)
}
precondition(sounds.count == 10 && videos.count == 3)
print("Verified \(pictures.count) images, \(sounds.count) sounds and \(videos.count) videos")
