import AppKit

@main
struct CLI {
    static let binary = Bundle.main.executableURL!.resolvingSymlinksInPath()

    @MainActor
    static func main() {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            switch args.first {
            case nil, "help", "-h", "--help": print(help)
            case "_serve": try serve()
            case "displays":
                _ = NSApplication.shared
                for (i, screen) in NSScreen.screens.enumerated() {
                    print("\(i + 1) \(screen.localizedName) \(Int(screen.frame.width))x\(Int(screen.frame.height)) @\(screen.backingScaleFactor)x")
                }
            case "autostart": try autostart(args)
            case "cache": try Optimizer.cache(args)
            case "optimize":
                Task.detached {
                    do {
                        print(try await Optimizer.run(args).path)
                        exit(0)
                    } catch { fail(error) }
                }
                dispatchMain()
            case "_restore":
                let config = try Config.read()
                if !config.screens.isEmpty || config.fallback != nil {
                    try send(Request(action: "restore"))
                }
            default: try send(parseRequest(args))
            }
        } catch { fail(error) }
    }

    static func fail(_ error: Error) -> Never {
        FileHandle.standardError.write(Data("dwall: \(error.localizedDescription)\n".utf8))
        exit(1)
    }

    @MainActor
    static func serve() throws {
        _ = setsid()
        umask(0o077)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let manager = try Manager()
        try IPC.start { req in
            var reply = await manager.handle(req)
            if manager.desktops.isEmpty && ["set", "playlist", "restore"].contains(req.action) {
                reply.terminate = true
            }
            return reply
        }
        app.run()
    }

    static func send(_ req: Request) throws {
        var result = try IPC.request(req)
        if result == nil {
            switch req.action {
            case "status", "stop": print("Stopped"); return
            case "power":
                var cfg = try Config.read()
                if let power = req.power { cfg.power = power }
                try cfg.save()
                print("Power \(cfg.power.rawValue)")
                return
            case "set", "playlist", "restore": break
            default: throw Failure("No running wallpaper")
            }
            let proc = Process()
            proc.executableURL = binary
            proc.arguments = ["_serve"]
            proc.currentDirectoryURL = URL(fileURLWithPath: "/")
            proc.standardInput = FileHandle.nullDevice
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try proc.run()
            for _ in 0..<150 {
                usleep(40_000)
                result = try IPC.request(req)
                if result != nil { break }
                if !proc.isRunning { break }
            }
        }
        guard let reply = result else {
            throw Failure("Could not start desktop renderer. Check the GUI login session and config.json.")
        }
        if reply.failed { throw Failure(reply.message) }
        print(reply.message)
    }

    static func autostart(_ args: [String]) throws {
        guard args.count == 2, ["on", "off"].contains(args[1]) else { throw Failure(help) }
        let dir = stateRoot.appendingPathComponent("Library/LaunchAgents")
        let label = "local.dwall.login"
        let url = dir.appendingPathComponent(label + ".plist")
        if args[1] == "off" {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        } else {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let plist: [String: Any] = ["Label": label, "ProgramArguments": [binary.path, "_restore"],
                                        "RunAtLoad": true, "LimitLoadToSessionType": "Aqua"]
            try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                .write(to: url, options: .atomic)
        }
        print("Autostart \(args[1]) (effective next login)")
    }
}
