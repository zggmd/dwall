import Foundation
import ImageIO

// Match dwall's ImageIO frame count before a dynamic image request can alter
// the underlying system wallpaper. This helper never changes desktop settings.
guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("Expected one image path\n".utf8))
    exit(2)
}
let file = URL(fileURLWithPath: (CommandLine.arguments[1] as NSString).expandingTildeInPath)
guard let image = CGImageSourceCreateWithURL(file as CFURL, nil),
      CGImageSourceGetCount(image) > 1 else {
    FileHandle.standardError.write(Data("No animation detected. Wallpaper left unchanged.\n".utf8))
    exit(1)
}
print("ImageIO: \(CGImageSourceGetCount(image)) frames")
