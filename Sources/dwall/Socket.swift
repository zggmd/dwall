import Foundation
import Darwin

enum IPC {
    // macOS per-user temporary directory. Keep the path within sun_path[104].
    static let directory = customHome?.appendingPathComponent(".dwall-ipc")
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("dwall")
    static let path = directory.appendingPathComponent("control").path
    static let queue = DispatchQueue(label: "dwall.control")
    static var listener: Int32 = -1

    static func address(_ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Int32 {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8) + [UInt8(0)]
        guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            throw Failure("Socket path too long")
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    static func openSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Failure(String(cString: strerror(errno))) }
        return fd
    }

    static func configure(_ fd: Int32, timeout: Int) {
        var t = timeval(tv_sec: timeout, tv_usec: 0)
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
            setsockopt(fd, SOL_SOCKET, opt, &t, socklen_t(MemoryLayout<timeval>.size))
        }
    }

    static func write<T: Encodable>(_ value: T, to fd: Int32) throws {
        let data = try JSONEncoder().encode(value)
        try data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let count = send(fd, raw.baseAddress!.advanced(by: offset), raw.count - offset, 0)
                guard count > 0 else { throw Failure("Socket write failed") }
                offset += count
            }
        }
        shutdown(fd, SHUT_WR)
    }

    static func read<T: Decodable>(_ type: T.Type, from fd: Int32) throws -> T {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count <= 65536 {
            let n = recv(fd, &buffer, buffer.count, 0)
            if n == 0 { return try JSONDecoder().decode(type, from: data) }
            guard n > 0 else { throw Failure("Socket read timed out") }
            data.append(contentsOf: buffer.prefix(n))
        }
        throw Failure("Oversized request")
    }

    static func request(_ req: Request) throws -> Reply? {
        let fd = try openSocket()
        defer { close(fd) }
        guard try address({ connect(fd, $0, $1) }) == 0 else {
            if errno == ENOENT || errno == ECONNREFUSED { return nil }
            throw Failure(String(cString: strerror(errno)))
        }
        configure(fd, timeout: 45)
        try write(req, to: fd)
        return try read(Reply.self, from: fd)
    }

    static func start(_ handler: @escaping @MainActor (Request) async -> Reply) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let lock = open(directory.appendingPathComponent("lock").path, O_CREAT | O_RDWR, 0o600)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw Failure("Already running") }
        // Keep lock open for the lifetime of the process, including socket cleanup.
        listener = try openSocket()
        unlink(path)
        guard try address({ bind(listener, $0, $1) }) == 0, listen(listener, 8) == 0 else {
            throw Failure(String(cString: strerror(errno)))
        }
        queue.async {
            while true {
                let fd = accept(listener, nil, nil)
                if fd < 0 {
                    if errno == EINTR { continue }
                    return
                }
                configure(fd, timeout: 3)
                guard let req = try? read(Request.self, from: fd) else { close(fd); continue }
                let done = DispatchSemaphore(value: 0)
                Task { @MainActor in
                    let reply = await handler(req)
                    if req.action == "stop" || reply.terminate { unlink(path) }
                    try? write(reply, to: fd)
                    close(fd)
                    done.signal()
                    if req.action == "stop" || reply.terminate { exit(0) }
                }
                done.wait()
            }
        }
    }
}
