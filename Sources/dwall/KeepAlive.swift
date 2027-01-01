import CryptoKit
import Foundation

// Register only in this GUI session. The plist lives outside LaunchAgents so
// enabling recovery does not also turn on login startup.
enum KeepAlive {
    static let domain = "gui/\(getuid())"
    static let label: String = {
        let base = "local.dwall.renderer"
        guard let home = customHome else { return base }
        let digest = SHA256.hash(data: Data(home.path.utf8))
        return base + "." + digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }()
    static let service = "\(domain)/\(label)"
    static let url = Config.url.deletingLastPathComponent().appendingPathComponent("renderer.plist")
    static var enabled: Bool { FileManager.default.fileExists(atPath: url.path) }

    static func definition(binary: URL) -> [String: Any] {
        var job: [String: Any] = [
            "Label": label, "ProgramArguments": [binary.path, "_managed"],
            "LimitLoadToSessionType": "Aqua", "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false], "ThrottleInterval": 10
        ]
        if let home = customHome { job["EnvironmentVariables"] = ["DWALL_HOME": home.path] }
        return job
    }

    static func save() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: definition(binary: CLI.binary), format: .xml, options: 0)
            .write(to: url, options: .atomic)
    }

    private static func launchctl(_ args: [String]) throws -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = args
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    static func unload() throws {
        if try launchctl(["print", service]), try !launchctl(["bootout", service]) {
            throw Failure("Could not unload \(service)")
        }
    }

    static func start() throws {
        // Drop a dormant job left by a clean exit, e.g. setting a still image.
        try unload()
        try save()
        guard try launchctl(["bootstrap", domain, url.path]) else {
            throw Failure("Could not load \(service). Check the GUI session and background item permissions.")
        }
    }

    static func configure(_ args: [String]) throws {
        guard args.count == 2, ["on", "off", "status"].contains(args[1]) else { throw Failure(help) }
        let on = args[1] == "on"
        if args[1] != "status", enabled != on {
            let running = try IPC.request(Request(action: "status")) != nil
            if on { try save() }
            do {
                if running { _ = try IPC.request(Request(action: "stop")) }
                if !on {
                    try unload()
                    try FileManager.default.removeItem(at: url)
                }
                if running { try CLI.send(Request(action: "restore")) }
            } catch {
                if on {
                    try? unload()
                    try? FileManager.default.removeItem(at: url)
                    if running { try? CLI.send(Request(action: "restore")) }
                }
                throw error
            }
        }
        let loaded = enabled && ((try? launchctl(["print", service])) == true)
        print("Keepalive \(enabled ? "on" : "off")\(loaded ? " (registered)" : "")")
    }
}
