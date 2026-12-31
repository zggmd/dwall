import AVFoundation
import CoreImage
import CryptoKit

enum Optimizer {
    static let directory = stateRoot.appendingPathComponent("Library/Caches/dwall")
    static let limit = 1024 * 1024 * 1024
    static let fm = FileManager.default

    static func files() throws -> [(url: URL, size: Int, date: Date)] {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        return try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])
            .filter { $0.pathExtension == "mov" && $0.deletingPathExtension().lastPathComponent.count == 64 }
            .map {
                let attrs = try $0.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                return ($0, attrs.fileSize ?? 0, attrs.contentModificationDate ?? .distantPast)
            }.sorted { $0.date < $1.date }
    }

    static func canonical(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    static func prune(to budget: Int) throws -> Int {
        let entries = try files()
        var total = entries.reduce(0) { $0 + $1.size }
        let cfg = try Config.read()
        let configured = Array(cfg.screens.values) + [cfg.fallback].compactMap { $0 }
        let pinned = Set(try configured.flatMap { try $0.paths() }.map { canonical(URL(fileURLWithPath: $0)) })
        for file in entries where total > budget && !pinned.contains(canonical(file.url)) {
            try fm.removeItem(at: file.url)
            total -= file.size
        }
        return total
    }

    static func cache(_ args: [String]) throws {
        guard args.count == 2, ["info", "clear"].contains(args[1]) else { throw Failure(help) }
        if args[1] == "clear" { _ = try prune(to: 0) }
        let entries = try files()
        print("\(entries.count) files, \(entries.reduce(0) { $0 + $1.size }) bytes (1 GiB max, configured files retained)")
        print(directory.path)
    }

    static func dimensions(_ size: CGSize, height: Int) throws -> CGSize {
        guard size.width > 0, size.height > 0 else { throw Failure("Invalid input size") }
        let factor = min(1, CGFloat(height) / size.height, 4096 / size.width)
        let w = (size.width * factor / 2).rounded(.down) * 2
        let h = (size.height * factor / 2).rounded(.down) * 2
        guard w >= 16, h >= 16 else { throw Failure("Image too small for HEVC") }
        return CGSize(width: w, height: h)
    }

    static func run(_ args: [String]) async throws -> URL {
        guard args.count >= 2 else { throw Failure(help) }
        let options = try parseOptions(Array(args.dropFirst(2)), allowed: ["--resolution", "--fps"])
        let res = options["--resolution"] ?? "1080p"
        guard res.hasSuffix("p"), let height = Int(res.dropLast()), (16...2160).contains(height),
              let fps = Int(options["--fps"] ?? "30"), (1...60).contains(fps) else {
            throw Failure("Expected 16p...2160p and 1...60 fps")
        }
        let url = try localURL(args[1])
        let attrs = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let key = "v1|\(url.path)|\(attrs.fileSize ?? 0)|\(attrs.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(height)|\(fps)"
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        let output = directory.appendingPathComponent(name + ".mov")
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if fm.fileExists(atPath: output.path) { return output }
        let temp = directory.appendingPathComponent(UUID().uuidString + ".partial")
        defer { try? fm.removeItem(at: temp) }
        let media = try await Media.open(url)
        let sourceSize: CGSize
        switch media {
        case .video(let v): sourceSize = v.size
        case .image(let f):
            guard f.count > 1 else { throw Failure("Expected an animation or video") }
            sourceSize = f.size
        }
        let size = try dimensions(sourceSize, height: height)
        let encoder = try Encoder(temp, size)
        try await encoder.encode(media, fps)
        let length = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard length > 0, length <= limit, try prune(to: limit - length) <= limit - length else {
            throw Failure("Cache full (1 GiB), reduce resolution or duration")
        }
        try fm.moveItem(at: temp, to: output)
        return output
    }
}

private final class Encoder {
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor
    let context = CIContext(options: [.cacheIntermediates: false])
    let size: CGSize

    init(_ url: URL, _ size: CGSize) throws {
        self.size = size
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height)
        ])
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(input) else { throw Failure("HEVC output unavailable") }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure("Cannot open video writer") }
        writer.startSession(atSourceTime: .zero)
    }

    func append(_ image: CIImage, _ seconds: Double) throws {
        guard let pool = adaptor.pixelBufferPool else { throw Failure("Missing video buffer pool") }
        var target: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &target)
        guard let target else { throw Failure("Cannot allocate video buffer") }
        let rect = image.extent
        let scaled = image.transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: CGAffineTransform(scaleX: size.width / rect.width, y: size.height / rect.height))
        context.render(scaled.composited(over: CIImage(color: .black)), to: target,
                       bounds: CGRect(origin: .zero, size: size), colorSpace: CGColorSpaceCreateDeviceRGB())
        guard adaptor.append(target, withPresentationTime: CMTime(seconds: seconds, preferredTimescale: 60000)) else {
            throw writer.error ?? Failure("Cannot write frame")
        }
    }

    func ready() async throws {
        let deadline = Date().addingTimeInterval(30)
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing, Date() < deadline else { throw writer.error ?? Failure("Encoder timeout") }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    func encode(_ media: Media, _ fps: Int) async throws {
        var next = 0.0
        var end = 0.0
        let period = 1 / Double(fps)
        switch media {
        case .image(let frames):
            for i in 0..<frames.count {
                let t = end
                end += frames.delay(i)
                if t + 0.00001 < next { continue }
                try await ready()
                try autoreleasepool {
                    guard let image = frames.frame(i) else { throw Failure("Invalid frame \(i)") }
                    try append(CIImage(cgImage: image), t)
                }
                next = (floor(t / period + 0.00001) + 1) * period
            }
        case .video(let video):
            let reader = try AVAssetReader(asset: video.asset)
            let source = AVAssetReaderTrackOutput(track: video.track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            source.alwaysCopiesSampleData = false
            guard reader.canAdd(source) else { throw Failure("Cannot read video track") }
            reader.add(source)
            guard reader.startReading() else { throw reader.error ?? Failure("Cannot start decoder") }
            var start: Double?
            // Track transforms use top-left coordinates; CIImage uses bottom-left.
            let flip = CGAffineTransform(scaleX: 1, y: -1)
            let transform = flip.concatenating(video.transform).concatenating(flip)
            let resample = video.fps > Float(fps)
            let sourceStep = video.fps > 0 ? 1 / Double(video.fps) : 0
            while let sample = source.copyNextSampleBuffer() {
                let pts = sample.presentationTimeStamp.seconds
                if start == nil { start = pts }
                let t = pts - (start ?? 0)
                if resample && t + sourceStep * 0.5 + 0.00001 < next { continue }
                let outputTime = resample ? max(next, (t / period).rounded(.down) * period) : t
                if outputTime >= video.duration.seconds { break }
                try await ready()
                try autoreleasepool {
                    guard let buffer = sample.imageBuffer else { throw Failure("Missing frame") }
                    let frame = CIImage(cvPixelBuffer: buffer).transformed(by: transform)
                    try append(frame, outputTime)
                }
                next = outputTime + period
            }
            guard start != nil, reader.status != .failed, reader.status != .cancelled else {
                throw reader.error ?? Failure("Incomplete video")
            }
            end = video.duration.seconds
        }
        writer.endSession(atSourceTime: CMTime(seconds: end, preferredTimescale: 60000))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure("Encoding failed") }
    }
}
