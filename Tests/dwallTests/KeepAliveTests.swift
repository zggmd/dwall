import Foundation
import Testing
@testable import dwall

struct KeepAliveTests {
    @Test func supervisesRendererWithoutLoginItem() throws {
        let executable = URL(fileURLWithPath: "/tmp/example folder/dwall")
        let job = KeepAlive.definition(binary: executable)
        #expect(job["ProgramArguments"] as? [String] == [executable.path, "_managed"])
        #expect(job["KeepAlive"] as? [String: Bool] == ["SuccessfulExit": false])
        #expect(job["RunAtLoad"] as? Bool == true)
        #expect(job["ThrottleInterval"] as? Int == 10)
        #expect(job["LimitLoadToSessionType"] as? String == "Aqua")
        #expect(KeepAlive.url.deletingLastPathComponent() == Config.url.deletingLastPathComponent())
        #expect(PropertyListSerialization.propertyList(job, isValidFor: .xml))
    }

    @Test func rejectsInvalidCommands() {
        for args in [["keepalive"], ["keepalive", "yes"], ["keepalive", "off", "now"]] {
            #expect(throws: Failure.self) { try KeepAlive.configure(args) }
        }
    }

    @Test func performanceStillRespectsOtherPauses() {
        var state = Conditions(lowPower: true, battery: true, covered: true)
        #expect(state.reason(.performance, paused: false) == "occluded")
        state.covered = false
        #expect(state.reason(.performance, paused: false) == nil)
        #expect(state.reason(.performance, paused: true) == "manual")
    }
}
