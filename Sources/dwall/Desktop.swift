import AppKit
import IOKit.ps

extension NSScreen {
    var key: String {
        let id = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
        if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, uuid) as String
        }
        return String(id)
    }
}

@MainActor
final class Desktop {
    let window: NSWindow
    let group: PlaybackGroup
    let onEnd: () -> Void
    var player: Playback?
    var reason: String? = "starting"
    var releaseTask: Task<Void, Never>?
    var error: String?

    init(_ screen: NSScreen, _ group: PlaybackGroup, _ media: Media, onEnd: @escaping () -> Void) {
        self.group = group
        self.onEnd = onEnd
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                          backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.backgroundColor = .black
        window.contentView?.wantsLayer = true
        window.animationBehavior = .none
        install(media)
        window.orderFrontRegardless()
    }

    func install(_ media: Media) {
        let end = group.list.paths.count > 1 ? onEnd : nil
        switch media {
        case .video(let video): player = MoviePlayback(video, fit: group.selection.fit, onEnd: end)
        case .image(let frames): player = ImagePlayback(frames, fit: group.selection.fit, onEnd: end)
        }
        guard let parent = window.contentView?.layer, let layer = player?.layer else { return }
        layer.frame = parent.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        parent.addSublayer(layer)
        error = nil
    }

    func replace(_ media: Media) {
        releaseTask?.cancel()
        unload()
        // A covered screen follows the shared cursor without decoding.
        if let reason, ["sleep", "inactive session", "occluded"].contains(reason) { return }
        install(media)
        if reason == nil { player?.play() }
    }

    func update(reason new: String?) {
        guard reason != new else { return }
        reason = new
        releaseTask?.cancel()
        releaseTask = nil
        if new != nil { player?.pause() }
        if let new, ["sleep", "inactive session", "occluded"].contains(new) {
            guard player != nil else { return }
            releaseTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                self?.unload()
            }
        } else if let player {
            if new == nil { player.play() }
        } else {
            let path = group.list.path
            releaseTask = Task { [weak self] in
                do {
                    let media = try await Media.open(localURL(path))
                    guard !Task.isCancelled else { return }
                    self?.install(media)
                    if self?.reason == nil { self?.player?.play() }
                } catch {
                    if !Task.isCancelled { self?.error = error.localizedDescription }
                }
            }
        }
    }

    func unload() {
        player?.pause()
        player?.layer.removeFromSuperlayer()
        player = nil
    }

    func close() {
        releaseTask?.cancel()
        unload()
        window.orderOut(nil)
        window.close()
    }
}

@MainActor
final class Manager {
    var desktops = [String: Desktop]()
    var config: Config
    var conditions = Conditions()
    var observations = [NSObjectProtocol]()
    private var generation = 0
    private var displayTask: Task<Void, Never>?
    private var startupErrors = [String: String]()

    init() throws {
        config = try Config.read()
        observe()
    }

    func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        let center = NotificationCenter.default
        let distributed = DistributedNotificationCenter.default()
        func watch(_ bus: NotificationCenter, _ event: Notification.Name, _ action: @escaping () -> Void) {
            observations.append(bus.addObserver(forName: event, object: nil, queue: .main) { _ in
                DispatchQueue.main.async { action() }
            })
        }
        watch(workspace, NSWorkspace.screensDidSleepNotification) { self.conditions.asleep = true; self.refresh() }
        watch(workspace, NSWorkspace.screensDidWakeNotification) { self.conditions.asleep = false; self.refresh() }
        watch(workspace, NSWorkspace.willSleepNotification) { self.sleeping = true; self.refresh() }
        watch(workspace, NSWorkspace.didWakeNotification) { self.sleeping = false; self.refresh() }
        watch(workspace, NSWorkspace.sessionDidResignActiveNotification) { self.conditions.inactive = true; self.refresh() }
        watch(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { self.conditions.inactive = false; self.refresh() }
        // These two distributed notifications are best effort; keep sleep and session separate.
        watch(distributed, .init("com.apple.screenIsLocked")) { self.locked = true; self.refresh() }
        watch(distributed, .init("com.apple.screenIsUnlocked")) { self.locked = false; self.refresh() }
        watch(center, .NSProcessInfoPowerStateDidChange) { self.refresh() }
        watch(center, ProcessInfo.thermalStateDidChangeNotification) { self.refresh() }
        watch(center, NSWindow.didChangeOcclusionStateNotification) { self.refresh() }
        watch(workspace, NSWorkspace.activeSpaceDidChangeNotification) { self.refresh() }
        watch(center, NSApplication.didChangeScreenParametersNotification) {
            self.displayTask?.cancel()
            self.displayTask = Task {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                await self.reconcile()
            }
        }
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let manager = Unmanaged<Manager>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { manager.refresh() }
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, Unmanaged.passUnretained(self).toOpaque()) {
            CFRunLoopAddSource(CFRunLoopGetMain(), source.takeRetainedValue(), .commonModes)
        }
    }

    var locked = false
    var sleeping = false
    func refresh() {
        let process = ProcessInfo.processInfo
        conditions.lowPower = process.isLowPowerModeEnabled
        conditions.hot = [.serious, .critical].contains(process.thermalState)
        if let data = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() {
            conditions.battery = (IOPSGetProvidingPowerSourceType(data)?.takeUnretainedValue() as String?) == kIOPSBatteryPowerValue
        }
        for desktop in desktops.values {
            var state = conditions
            state.asleep = state.asleep || sleeping
            state.inactive = state.inactive || locked
            state.covered = !desktop.window.occlusionState.contains(.visible)
            desktop.update(reason: state.reason(config.power, paused: config.paused))
        }
    }

    func advance(_ group: PlaybackGroup) {
        group.advance { [weak self] result in
            guard let self else { return }
            var first = true
            for desktop in desktops.values where desktop.group === group {
                do {
                    var media = try result.get()
                    // ImageIO decoding happens on separate queues per screen.
                    if !first, case .image = media {
                        guard let frames = Frames(URL(fileURLWithPath: group.list.path)) else {
                            throw Failure("Cannot reload image")
                        }
                        media = .image(frames)
                    }
                    desktop.replace(media)
                    first = false
                } catch { desktop.error = error.localizedDescription }
            }
        }
    }

    func reconcile(prepared: (PlaybackGroup, Media)? = nil) async {
        generation += 1
        let current = generation
        let screens = NSScreen.screens
        for (id, entry) in desktops where !screens.contains(where: { $0.key == id }) {
            desktops.removeValue(forKey: id)
            entry.close()
        }
        startupErrors.removeAll()
        var groups = [String: PlaybackGroup]()
        for desktop in desktops.values { groups[desktop.group.id] = desktop.group }
        if let (group, _) = prepared { groups[group.id] = group }
        var remaining = prepared
        for screen in screens {
            let id = screen.key
            let key = config.screens[id] == nil ? "all" : id
            guard let selection = config.screens[id] ?? config.fallback else {
                desktops.removeValue(forKey: id)?.close()
                continue
            }
            do {
                let group: PlaybackGroup
                var media: Media
                if let existing = groups[key], existing.selection == selection {
                    group = existing
                    if let desktop = desktops[id], desktop.group === group {
                        desktop.window.setFrame(screen.frame, display: true)
                        continue
                    }
                    if let ready = remaining, ready.0 === group {
                        media = ready.1
                        remaining = nil
                    } else {
                        // The shared cursor can move while a new screen is joining.
                        var path: String
                        repeat {
                            path = group.list.path
                            media = try await Media.open(localURL(path))
                        } while path != group.list.path
                    }
                } else {
                    group = try PlaybackGroup(id: key, selection: selection)
                    media = try await group.load()
                    groups[key] = group
                }
                guard current == generation else { return }
                let new = Desktop(screen, group, media) { [weak self, weak group] in
                    if let group { self?.advance(group) }
                }
                desktops.updateValue(new, forKey: id)?.close()
            } catch {
                guard current == generation else { return }
                startupErrors[id] = error.localizedDescription
            }
        }
        refresh()
    }

    func handle(_ req: Request) async -> Reply {
        do {
            switch req.action {
            case "stop":
                for desktop in desktops.values { desktop.close() }
                return Reply(message: "Stopped")
            case "set", "playlist":
                guard let selection = req.selection else { throw Failure("Missing file") }
                let screens = NSScreen.screens
                let all = req.display == "all"
                let n = Int(req.display) ?? 1
                guard n > 0, n <= screens.count else { throw Failure("Unknown display: \(req.display)") }
                let group = try PlaybackGroup(id: all ? "all" : screens[n - 1].key, selection: selection)
                let media = try await group.load()
                var next = config
                if case .image(let frames) = media, frames.count == 1 {
                    let url = try localURL(selection.path)
                    let scaling: NSImageScaling = selection.fit == .stretch ? .scaleAxesIndependently : .scaleProportionallyUpOrDown
                    let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
                        .imageScaling: scaling.rawValue, .allowClipping: selection.fit == .cover
                    ]
                    if let fallback = next.fallback {
                        for screen in screens where next.screens[screen.key] == nil { next.screens[screen.key] = fallback }
                        next.fallback = nil
                    }
                    for screen in all ? screens : [screens[n - 1]] {
                        try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
                        next.screens.removeValue(forKey: screen.key)
                    }
                    if all { next.screens.removeAll() }
                } else {
                    next.set(selection, for: group.id)
                }
                try next.save()
                config = next
                await reconcile(prepared: (group, media))
                // Let AppKit report the initial occlusion state before replying to the CLI.
                try await Task.sleep(for: .milliseconds(120))
                refresh()
                if let error = startupErrors[screens[n - 1].key] { throw Failure(error) }
            case "restore": await reconcile()
            case "pause", "resume", "power":
                var next = config
                if let power = req.power { next.power = power }
                else { next.paused = req.action == "pause" }
                try next.save()
                config = next
                refresh()
            case "status": break
            default: throw Failure("Unknown command")
            }
            return Reply(message: status)
        } catch {
            return Reply(message: error.localizedDescription, failed: true)
        }
    }

    var status: String {
        var lines = ["PID \(getpid()) | Power \(config.power.rawValue) | \(conditions.battery ? "Battery" : "AC")"]
        for (index, screen) in NSScreen.screens.enumerated() {
            if let d = desktops[screen.key] {
                let state = d.reason.map { "Paused (\($0))" } ?? "Playing"
                lines.append("[\(index + 1)] \(screen.localizedName) | \(state) | \(d.group.selection.fit.rawValue)")
                let list = d.group.list
                lines.append(list.path)
                if let order = d.group.selection.order {
                    lines.append("Playlist \(order.rawValue) \(list.index + 1)/\(list.paths.count)")
                }
                lines.append(d.error ?? d.player?.detail ?? "Released")
            }
        }
        lines.append(contentsOf: startupErrors.values)
        if desktops.isEmpty { lines.append("No active wallpaper") }
        return lines.joined(separator: "\n")
    }
}
