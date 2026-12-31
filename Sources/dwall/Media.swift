import AppKit
import AVFoundation
import ImageIO
import VideoToolbox

struct Frames {
    let source: CGImageSource
    let count: Int
    let size: CGSize

    init?(_ url: URL) {
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, opts),
              CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let w = props[kCGImagePropertyPixelWidth as String] as? Int,
              let h = props[kCGImagePropertyPixelHeight as String] as? Int else { return nil }
        self.source = source
        count = CGImageSourceGetCount(source)
        size = CGSize(width: w, height: h)
    }

    func delay(_ index: Int) -> Double {
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any]
        for (key, raw, normal) in [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime)
        ] {
            if let info = props?[key as String] as? [String: Any],
               let time = (info[raw as String] ?? info[normal as String]) as? Double, time > 0 {
                return max(1 / 60, time)
            }
        }
        return 0.1
    }

    func frame(_ index: Int) -> CGImage? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        let image = CGImageSourceCreateImageAtIndex(source, index, options)
        CGImageSourceRemoveCacheAtIndex(source, index)
        return image
    }
}

struct Video {
    let asset: AVURLAsset
    let track: AVAssetTrack
    let size: CGSize
    let transform: CGAffineTransform
    let fps: Float
    let codec: String
    let hardware: Bool
    let duration: CMTime

    init(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard try await asset.load(.isPlayable),
              let track = try await asset.loadTracks(withMediaType: .video).first,
              try await track.load(.isPlayable),
              let format = try await track.load(.formatDescriptions).first else {
            throw Failure("No playable video track: \(url.lastPathComponent)")
        }
        let duration = try await asset.load(.duration)
        guard duration.seconds.isFinite, duration.seconds > 0 else { throw Failure("Invalid duration") }
        self.duration = duration
        self.asset = asset
        self.track = track
        transform = try await track.load(.preferredTransform)
        let rect = try await track.load(.naturalSize).applying(transform)
        size = CGSize(width: abs(rect.width), height: abs(rect.height))
        fps = try await track.load(.nominalFrameRate)
        let type = CMFormatDescriptionGetMediaSubType(format)
        hardware = VTIsHardwareDecodeSupported(type)
        var big = type.bigEndian
        codec = withUnsafeBytes(of: &big) { String(decoding: $0, as: UTF8.self) }
    }
}

enum Media {
    case image(Frames)
    case video(Video)

    static func open(_ url: URL) async throws -> Media {
        if let frames = Frames(url) {
            guard frames.frame(0) != nil else { throw Failure("Cannot decode image") }
            return .image(frames)
        }
        return .video(try await Video(url))
    }
}

@MainActor
protocol Playback: AnyObject {
    var layer: CALayer { get }
    var detail: String { get }
    func play()
    func pause()
}

@MainActor
final class MoviePlayback: Playback {
    let player = AVQueuePlayer()
    let output = AVPlayerLayer()
    let loop: AVPlayerLooper
    let summary: String
    var layer: CALayer { output }
    var detail: String {
        let failure = loop.error ?? player.currentItem?.error ?? player.error
        if let failure { return "Error: \(failure.localizedDescription)" }
        return "\(summary) rate=\(player.rate) time=\(String(format: "%.2f", player.currentTime().seconds))s"
    }

    init(_ video: Video, fit: Fit) {
        summary = "\(Int(video.size.width))x\(Int(video.size.height)) \(video.codec) \(video.fps)fps hardware-capable=\(video.hardware)"
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        loop = AVPlayerLooper(player: player, templateItem: AVPlayerItem(asset: video.asset))
        output.player = player
        output.videoGravity = fit == .cover ? .resizeAspectFill : fit == .contain ? .resizeAspect : .resize
    }
    func play() { player.play() }
    func pause() { player.pause() }
    deinit {
        player.pause()
        loop.disableLooping()
        player.removeAllItems()
    }
}

@MainActor
final class ImagePlayback: Playback {
    let layer = CALayer()
    let frames: Frames
    let decoder = DispatchQueue(label: "dwall.frames", qos: .utility)
    var index = 0
    var running = false
    var generation = 0
    var detail: String { "Image \(Int(frames.size.width))x\(Int(frames.size.height)) frame=\(index + 1)/\(frames.count)" }

    init(_ frames: Frames, fit: Fit) {
        self.frames = frames
        layer.contentsGravity = fit == .cover ? .resizeAspectFill : fit == .contain ? .resizeAspect : .resize
        layer.masksToBounds = true
        layer.contents = frames.frame(0)
    }

    func play() {
        guard frames.count > 1, !running else { return }
        running = true
        schedule(index, at: .now(), token: generation)
    }

    // Decode just one frame ahead. Pausing invalidates both pending callbacks.
    func schedule(_ next: Int, at deadline: DispatchTime, token: Int) {
        decoder.async { [weak self, frames] in
            let (image, delay) = autoreleasepool { (frames.frame(next), frames.delay(next)) }
            DispatchQueue.main.asyncAfter(deadline: deadline) { [weak self] in
                guard let self, self.generation == token, self.running else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.layer.contents = image
                CATransaction.commit()
                self.index = next
                self.schedule((next + 1) % frames.count, at: .now() + delay, token: token)
            }
        }
    }

    func pause() { running = false; generation += 1 }
}
