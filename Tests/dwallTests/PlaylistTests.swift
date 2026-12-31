import Foundation
import Testing
@testable import dwall

struct PlaylistTests {
    @Test func testFileArgumentsAndOldConfig() throws {
        let old = try JSONDecoder().decode(Selection.self, from: Data(#"{"path":"/old.mov","fit":"cover"}"#.utf8))
        #expect(old == Selection(path: "/old.mov"))
        let other = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("CoreTests.swift").path
        let request = try parseRequest(["set", other, #filePath, "--fit", "stretch", "--display", "all"])
        let selection = try #require(request.selection)
        #expect(request.action == "playlist")
        #expect(selection.fit == .stretch)
        #expect(selection.order == .sequential)
        #expect(request.display == "all")
        #expect(try selection.paths().map { URL(fileURLWithPath: $0).lastPathComponent } ==
                ["CoreTests.swift", "PlaylistTests.swift"])
        #expect(try JSONDecoder().decode(Selection.self, from: JSONEncoder().encode(selection)) == selection)
        #expect(try parseRequest(["set", #filePath]).action == "set")
        for args in [["--order"], ["--order", "other"], ["--order", "random", "--order", "random"], ["/dev/null"]] {
            #expect(throws: (any Error).self) { try parseRequest(["set", #filePath] + args) }
        }
    }

    @Test func testDirectory() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir.appendingPathComponent("nested.mov"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let request = try parseRequest(["set", dir.path, "--order", "random"])
        let selection = try #require(request.selection)
        #expect(selection.order == .random)
        #expect(try selection.paths().isEmpty)
        #expect(throws: (any Error).self) { try parseRequest(["set", #filePath, dir.path]) }
        for file in ["10 蓝.MP4", "2.mov", ".hidden.gif", "notes.txt", "3.webp", "nested.mov/a.mov"] {
            try Data().write(to: dir.appendingPathComponent(file))
        }
        #expect(try selection.paths().map { URL(fileURLWithPath: $0).lastPathComponent } ==
                ["2.mov", "3.webp", "10 蓝.MP4"])
    }

    @Test func testSequentialAndDiscard() throws {
        #expect(throws: Failure.self) { try Playlist(paths: [], order: .sequential) }
        var list = try Playlist(paths: ["a", "bad", "b", "bad"], order: .sequential)
        #expect(list.path == "a")
        list.advance()
        try list.discard()
        #expect(list.path == "b")
        list.advance()
        try list.discard()
        #expect(list.path == "a")
        list.advance()
        #expect(list.path == "b")
        list.advance()
        #expect(list.path == "a")
        try list.discard()
        list.advance()
        #expect(list.path == "b")
        #expect(throws: Failure.self) { try list.discard() }
    }

    @Test func testRandomRounds() throws {
        let files = ["a", "b", "c", "d"]
        var list = try Playlist(paths: files, order: .random)
        for _ in 0..<100 {
            var seen = Set<String>()
            for _ in files {
                let current = list.path
                seen.insert(current)
                list.advance()
                #expect(list.path != current)
            }
            #expect(seen == Set(files))
        }
    }

    @Test @MainActor func testAnimationAdvancesOnlyAfterLastFrame() async throws {
        // Two one-pixel frames, each with a 50 ms delay.
        let data = try #require(Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAAFAAAALAAAAAABAAEAAAICRAEAIfkEAAUAAAAsAAAAAAEAAQAAAgJMAQA7"))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gif")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let frames = try #require(Frames(file))
        #expect(frames.count == 2)
        var ended = 0
        let playback = ImagePlayback(frames, fit: .cover) { ended += 1 }
        playback.play()
        playback.pause()
        try await Task.sleep(for: .milliseconds(150))
        #expect(ended == 0)
        playback.play()
        for _ in 0..<100 where ended == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(playback.index == 1)
        #expect(ended == 1)
    }

    @Test @MainActor func testRejectStaticPlaylist() async throws {
        let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try png.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(Frames(file)?.count == 1)
        let group = try PlaybackGroup(id: "all", selection: Selection(path: file.path, order: .random))
        await #expect(throws: Failure.self) { try await group.load() }
    }
}
