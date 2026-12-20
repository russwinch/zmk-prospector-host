import Foundation

#if canImport(Glibc)
import Glibc
#endif

/// Where the lines go: the dongle's USB serial port, or for tests a file.
public protocol FeedSink: AnyObject, Sendable {
    /// What it is connected to ("shared_dongle"), or nil when it isn't.
    var connected: String? { get }
    /// Looks for the dongle if not connected. Slow (up to a second and a
    /// half a port): not on the main thread.
    func connect()
    /// Sends the lines; on failure it lets go, and `connect` looks again.
    func send(_ lines: [String])
    func disconnect()
}

/// The dongle's USB serial port, the one the Keyboard Writer module adds to
/// every build: opened, it greets with "keyboard-writer <shield>"; ours is
/// a shield ending in "_dongle". Halves on USB have the port too: they are
/// asked and let go.
public final class DongleLink: FeedSink, @unchecked Sendable {  // its state behind `lock`
    static let greeting = "keyboard-writer"

    private let lock = NSLock()
    private var port: Int32 = -1
    private var name: String?

    public init() {}

    public var connected: String? {
        lock.lock()
        defer { lock.unlock() }
        return name
    }

    /// "keyboard-writer shared_dongle" -> "shared_dongle"; nil for anything
    /// that isn't a dongle's greeting.
    public static func dongle(inGreeting line: String) -> String? {
        let words = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count == 2, words[0] == greeting, words[1].hasSuffix("_dongle") else { return nil }
        return words[1]
    }

    public static func paths() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? [])
            .filter { $0.hasPrefix("cu.usbmodem") }
            .map { "/dev/" + $0 }
            .sorted()
    }

    public func connect() {
        guard connected == nil else { return }
        for path in Self.paths() {
            let fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
            guard fd >= 0 else { continue }
            var settings = termios()
            if tcgetattr(fd, &settings) == 0 {
                cfmakeraw(&settings)
                cfsetspeed(&settings, speed_t(B115200))
                tcsetattr(fd, TCSANOW, &settings)
            }
            if let dongle = Self.dongle(inGreeting: Self.readLine(fd, seconds: 1.5)) {
                lock.lock()
                port = fd
                name = dongle
                lock.unlock()
                return
            }
            close(fd)
        }
    }

    public func send(_ lines: [String]) {
        lock.lock()
        defer { lock.unlock() }
        guard port >= 0 else { return }
        let bytes = Array((lines.joined(separator: "\n") + "\n").utf8)
        let wrote = bytes.withUnsafeBytes { write(port, $0.baseAddress, $0.count) }
        // a full buffer (EAGAIN) loses this second's lines, not the port
        if wrote < 0 && errno != EAGAIN {
            closeLocked()
        }
    }

    public func disconnect() {
        lock.lock()
        defer { lock.unlock() }
        closeLocked()
    }

    private func closeLocked() {
        if port >= 0 { close(port) }
        port = -1
        name = nil
    }

    static func readLine(_ fd: Int32, seconds: TimeInterval) -> String {
        var bytes: [UInt8] = []
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline, !bytes.contains(UInt8(ascii: "\n")), bytes.count < 256 {
            var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&waiting, 1, 100) > 0 else { continue }
            var chunk = [UInt8](repeating: 0, count: 64)
            let count = read(fd, &chunk, chunk.count)
            if count > 0 { bytes += chunk[..<count] }
        }
        let line = bytes.prefix { $0 != UInt8(ascii: "\n") }
        return String(decoding: line, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// For tests and the smoke run: the lines appended to a file, never a port.
public final class FileSink: FeedSink, @unchecked Sendable {  // its state behind `lock`
    private let url: URL
    private let lock = NSLock()
    private var open = false

    public init(_ url: URL) { self.url = url }

    public var connected: String? {
        lock.lock()
        defer { lock.unlock() }
        return open ? "pretend_dongle" : nil
    }

    public func connect() {
        lock.lock()
        defer { lock.unlock() }
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        open = true
    }

    public func send(_ lines: [String]) {
        lock.lock()
        defer { lock.unlock() }
        guard open, let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        handle.seekToEndOfFile()
        handle.write(Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    public func disconnect() {
        lock.lock()
        defer { lock.unlock() }
        open = false
    }
}
