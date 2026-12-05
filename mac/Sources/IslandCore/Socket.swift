import Foundation

/// The local socket scripts use to drive the island: one line of JSON (the arguments) in, one line of text out.
public enum LocalSocket {
    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        return addr
    }

    static func with<T>(_ addr: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var a = addr
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }

    static func prepare(_ fd: Int32, seconds: Int) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: seconds, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    }

    static func readLine(_ fd: Int32, limit: Int = 1 << 20) -> String {
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while data.count < limit {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
            if buf[..<n].contains(10) { break }
        }
        let text = String(decoding: data, as: UTF8.self)
        return text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
    }

    static func writeAll(_ fd: Int32, _ text: String) {
        let bytes = Array((text + "\n").utf8)
        var sent = 0
        while sent < bytes.count {
            let n = bytes[sent...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            if n <= 0 { break }
            sent += n
        }
    }

    /// Sends the arguments and returns the reply, or nil when nothing is listening.
    public static func send(_ args: [String], to path: String = Paths.socket, timeout: Int = 15) -> String? {
        guard let addr = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        prepare(fd, seconds: timeout)
        guard with(addr, { connect(fd, $0, $1) }) == 0 else { return nil }
        guard let json = try? JSONSerialization.data(withJSONObject: args) else { return nil }
        writeAll(fd, String(decoding: json, as: UTF8.self))
        return readLine(fd)
    }

    /// Listens on `path`. Each request's arguments go to `handler` (called on a background queue); what it returns is the reply.
    public final class Server {
        private var fd: Int32 = -1
        private var source: DispatchSourceRead?
        private let queue = DispatchQueue(label: "cornerstone.island.socket")
        private let path: String

        public init(path: String = Paths.socket) { self.path = path }

        /// False when the socket could not be opened.
        public func start(handler: @escaping ([String]) -> String) -> Bool {
            guard let addr = LocalSocket.address(path) else { return false }
            unlink(path)
            fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { return false }
            guard LocalSocket.with(addr, { bind(self.fd, $0, $1) }) == 0, listen(fd, 8) == 0 else { close(fd); fd = -1; return false }
            chmod(path, 0o600)
            let listening = fd
            let src = DispatchSource.makeReadSource(fileDescriptor: listening, queue: queue)
            src.setEventHandler {
                let client = accept(listening, nil, nil)
                guard client >= 0 else { return }
                LocalSocket.prepare(client, seconds: 5)
                let line = LocalSocket.readLine(client)
                let args = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String]
                LocalSocket.writeAll(client, args.map(handler) ?? "error: bad request")
                close(client)
            }
            src.resume()
            source = src
            return true
        }

        public func stop() {
            source?.cancel(); source = nil
            if fd >= 0 { close(fd); fd = -1; unlink(path) }
        }
    }
}
