import Foundation
import Testing
@testable import dwall

struct CoreTests {
    @Test func testCachePaths() {
        #expect(Optimizer.canonical(URL(fileURLWithPath: "/tmp")) ==
                Optimizer.canonical(URL(fileURLWithPath: "/private/tmp")))
    }

    @Test func testCLI() throws {
        let req = try parseRequest(["set", #filePath, "--display", "all", "--fit", "contain"])
        #expect(req.selection?.fit == .contain)
        #expect(req.display == "all")
        let path = try #require(req.selection?.path)
        // A checkout under /tmp may be reported as /private/tmp by the compiler.
        #expect(URL(fileURLWithPath: path).resolvingSymlinksInPath() ==
                URL(fileURLWithPath: #filePath).resolvingSymlinksInPath())
        #expect(try parseRequest(["set", #filePath]).display == "1")
        #expect(try parseRequest(["set", #filePath]).selection?.fit == .cover)
        #expect(try parseRequest(["power", "eco"]).power == .eco)
    }

    @Test func testInvalidOptions() {
        for args in [["set"], ["set", #filePath, "--fit", "bad"],
                     ["set", #filePath, "--display", "0"], ["power", "bad"], ["stop", "--force"],
                     ["set", #filePath, "--fit"], ["set", #filePath, "--fit", "cover", "--fit", "stretch"],
                     ["set", #filePath, "--invalid", "1"], ["set", "/dev/null"]] {
            #expect(throws: (any Error).self) { try parseRequest(args) }
        }
    }

    @Test func testPower() {
        var state = Conditions()
        #expect(state.reason(.balanced, paused: false) == nil)
        state.battery = true
        #expect(state.reason(.balanced, paused: false) == nil)
        #expect(state.reason(.eco, paused: false) == "battery")
        state.lowPower = true
        #expect(state.reason(.balanced, paused: false) == "low power mode")
        #expect(state.reason(.performance, paused: false) == nil)
        state.hot = true
        #expect(state.reason(.performance, paused: false) == "thermal")
    }

    @Test func testOverlappingPauses() {
        var state = Conditions(asleep: true, inactive: true, covered: true)
        #expect(state.reason(.performance, paused: false) == "sleep")
        state.asleep = false
        #expect(state.reason(.performance, paused: false) == "inactive session")
        state.inactive = false
        #expect(state.reason(.performance, paused: false) == "occluded")
        state.covered = false
        #expect(state.reason(.performance, paused: true) == "manual")
    }

    @Test func testSettingsRoundtrip() throws {
        var cfg = Config()
        let first = Selection(path: "/a file.mp4")
        let second = Selection(path: "/b.gif", fit: .contain)
        cfg.set(second, for: "id1")
        cfg.set(first, for: "all")
        #expect(cfg.screens.isEmpty)
        cfg.set(second, for: "id2")
        let restored = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(cfg))
        #expect(restored.screens["id2"] == second)
        #expect(restored.fallback == first)
    }

    @Test func testScale() throws {
        #expect(try Optimizer.dimensions(.init(width: 3840, height: 2160), height: 1080) ==
                       CGSize(width: 1920, height: 1080))
        #expect(try Optimizer.dimensions(.init(width: 321, height: 241), height: 1080) ==
                       CGSize(width: 320, height: 240))
        #expect(throws: (any Error).self) { try Optimizer.dimensions(.zero, height: 1080) }
    }
}
