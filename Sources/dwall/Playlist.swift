import Foundation

struct Playlist {
    private(set) var paths: [String]
    private(set) var index = 0
    let order: PlayOrder

    init(paths: [String], order: PlayOrder) throws {
        guard !paths.isEmpty else { throw Failure("No supported media files in directory") }
        self.paths = paths
        self.order = order
        if order == .random { self.paths.shuffle() }
    }

    var path: String { paths[index] }

    mutating func advance() {
        let last = path
        index += 1
        guard index == paths.count else { return }
        index = 0
        if order == .random {
            paths.shuffle()
            if path == last, let other = paths.firstIndex(where: { $0 != last }) {
                paths.swapAt(0, other)
            }
        }
    }

    // Reject a bad entry for this session, retaining the remaining order.
    mutating func discard() throws {
        guard paths.count > 1 else { throw Failure("No playable dynamic media in playlist") }
        if index == paths.count - 1 {
            paths.removeLast()
            index -= 1
            advance()
        } else {
            paths.remove(at: index)
        }
    }
}

// All screens using the fallback selection share one cursor. Explicit screen
// selections have independent cursors, even when the paths are identical.
@MainActor
final class PlaybackGroup {
    let id: String
    let selection: Selection
    private(set) var list: Playlist
    private var loading = false

    init(id: String, selection: Selection) throws {
        self.id = id
        self.selection = selection
        list = try Playlist(paths: selection.paths(), order: selection.order ?? .sequential)
    }

    func load(next: Bool = false) async throws -> Media {
        var candidate = list
        if next { candidate.advance() }
        while true {
            do {
                let media = try await Media.open(localURL(candidate.path))
                if selection.order != nil, case .image(let frames) = media, frames.count == 1 {
                    throw Failure("Static image in playlist")
                }
                list = candidate
                return media
            } catch {
                if selection.order == nil { throw error }
                try candidate.discard()
            }
        }
    }

    func advance(apply: @escaping (Result<Media, Error>) -> Void) {
        guard !loading else { return }
        loading = true
        Task {
            defer { loading = false }
            do { apply(.success(try await load(next: true))) }
            catch { apply(.failure(error)) }
        }
    }
}
