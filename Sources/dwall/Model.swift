import Foundation

enum Fit: String, Codable { case cover, contain, stretch }
enum Power: String, Codable { case performance, balanced, eco }

struct Failure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Selection: Codable, Equatable {
    var path: String
    var fit: Fit = .cover
}

struct Config: Codable {
    var power = Power.balanced
    var screens = [String: Selection]()
    var fallback: Selection?
    var paused = false

    static var url: URL {
        stateRoot
            .appendingPathComponent("Library/Application Support/dwall/config.json")
    }

    static func read() throws -> Config {
        guard FileManager.default.fileExists(atPath: url.path) else { return Config() }
        return try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }

    mutating func set(_ selection: Selection, for id: String) {
        if id == "all" {
            screens.removeAll()
            fallback = selection
        } else {
            screens[id] = selection
        }
        paused = false
    }
}

struct Request: Codable {
    var action: String
    var selection: Selection?
    var display = "1"
    var power: Power?
}

struct Reply: Codable {
    let message: String
    var failed = false
    var terminate = false
}

struct Conditions {
    var asleep = false
    var inactive = false
    var hot = false
    var lowPower = false
    var battery = false
    var covered = false
    func reason(_ power: Power, paused: Bool) -> String? {
        if paused { return "manual" }
        if asleep { return "sleep" }
        if inactive { return "inactive session" }
        if covered { return "occluded" }
        if hot { return "thermal" }
        if power != .performance && lowPower { return "low power mode" }
        if power == .eco && battery { return "battery" }
        return nil
    }
}

let help = """
dwall set FILE [--display N|all] [--fit cover|contain|stretch]
dwall pause | resume | stop | status | displays
dwall power balanced|eco|performance
dwall autostart on|off
dwall optimize FILE [--resolution 1080p] [--fps 24]
dwall cache info|clear
"""

func parseOptions(_ args: [String], allowed: [String]) throws -> [String: String] {
    var values = [String: String]()
    var iter = args.makeIterator()
    while let key = iter.next() {
        guard allowed.contains(key), values[key] == nil, let value = iter.next() else {
            throw Failure("Invalid or incomplete option: \(key)")
        }
        values[key] = value
    }
    return values
}

func localURL(_ path: String) throws -> URL {
    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
    guard FileManager.default.isReadableFile(atPath: url.path),
          try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
        throw Failure("Cannot read file: \(url.path)")
    }
    return url
}

func parseRequest(_ args: [String]) throws -> Request {
    guard let action = args.first else { throw Failure(help) }
    var req = Request(action: action)
    switch action {
    case "set" where args.count >= 2:
        let opts = try parseOptions(Array(args.dropFirst(2)), allowed: ["--fit", "--display"])
        req.display = opts["--display"] ?? "1"
        guard req.display == "all" || (Int(req.display) ?? 0) > 0,
              let fit = Fit(rawValue: opts["--fit"] ?? "cover") else { throw Failure(help) }
        req.selection = Selection(path: try localURL(args[1]).path, fit: fit)
    case "power" where args.count == 2:
        guard let policy = Power(rawValue: args[1]) else { throw Failure(help) }
        req.power = policy
    case "pause", "resume", "stop", "status":
        guard args.count == 1 else { throw Failure(help) }
    default: throw Failure(help)
    }
    return req
}

let stateRoot = ProcessInfo.processInfo.environment["DWALL_HOME"].map { URL(fileURLWithPath: $0) }
    ?? FileManager.default.homeDirectoryForCurrentUser
