// Finds running Windows programs and shows the matched games on Discord.
import Foundation

struct WindowsProgram {
    let path: String  // lowercase, with forward slashes
    let args: String
    let started: Date
    var base: String { Matcher.base(path) }
    /// Folder and file name, so manual choices survive moving the library.
    var key: String { path.split(separator: "/", omittingEmptySubsequences: false).suffix(2).joined(separator: "/") }
}

enum Programs {
    // Wine processes carry their Windows command line, e.g. "C:\Program Files\Game\game.exe -arg".
    private static let full = Regex1(#"^([a-z]:\\.*?\.exe)\b(.*)$"#, ignoreCase: true)
    // Started by a launcher, the path can be relative: "game.exe -arg", "./game.exe" or "bin\game.exe".
    private static let relative = Regex1(#"^(?!/)([^:]+?\.exe)\b(.*)$"#, ignoreCase: true)

    /// Running Windows programs, without Wine's own. Store clients such as Steam are left out unless asked for.
    static func running(includingStores: Bool = false) -> [WindowsProgram] {
        var argMax: Int32 = 0, size = MemoryLayout<Int32>.size
        var mib = [CTL_KERN, KERN_ARGMAX]
        guard sysctl(&mib, 2, &argMax, &size, nil, 0) == 0 else { return [] }
        var buffer = [UInt8](repeating: 0, count: Int(argMax))
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(Int(max(count, 0))).compactMap { pid in
            guard pid > 0, let line = commandLine(pid, &buffer) else { return nil }
            var path: String, args: String
            if let m = full.first(line) {
                (path, args) = (m[1], m[2])
            } else if let m = relative.first(line), let resolved = resolve(pid, m[1]) {
                (path, args) = (resolved, m[2])
            } else { return nil }
            path = path.lowercased().replacingOccurrences(of: "\\", with: "/")
            if Rules.ignoredDirs.contains(where: path.hasPrefix) || path.contains("/drive_c/windows/")
                || (!includingStores && Rules.ignoredExes.contains(Matcher.base(path))) { return nil }
            return WindowsProgram(path: path, args: args.lowercased(), started: startTime(pid))
        }
    }

    private static func startTime(_ pid: pid_t) -> Date {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_start_tvsec > 0 else { return Date() }
        return Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec))
    }

    /// The process's arguments joined by spaces, or nil unless ".exe" appears in them.
    private static func commandLine(_ pid: pid_t, _ buffer: inout [UInt8]) -> String? {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid], size = buffer.count
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > 4 else { return nil }
        // Layout: argc, executable path, NUL padding, then argc NUL-terminated arguments.
        var left = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var i = 4
        while i < size && buffer[i] != 0 { i += 1 }
        while i < size && buffer[i] == 0 { i += 1 }
        var parts: [String] = []
        while left > 0 && i < size {
            let end = buffer[i..<size].firstIndex(of: 0) ?? size
            parts.append(String(decoding: buffer[i..<end], as: UTF8.self))
            i = end + 1; left -= 1
        }
        let line = parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return line.range(of: ".exe", options: .caseInsensitive) == nil ? nil : line
    }

    /// Full Mac path of a Wine process that only shows a relative one, using its working folder.
    private static func resolve(_ pid: pid_t, _ exe: String) -> String? {
        let exe = exe.replacingOccurrences(of: "\\", with: "/")
        var name = [CChar](repeating: 0, count: 256)
        proc_name(pid, &name, 256)
        // Wine names the process after its exe. This skips e.g. a Mac tool that was handed an .exe.
        let command = String(cString: name).lowercased()
        guard !command.isEmpty, Matcher.base(exe).lowercased().hasPrefix(command.prefix(15)) else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let cwd = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        return cwd.isEmpty ? nil : ((cwd + "/" + exe) as NSString).standardizingPath
    }
}

/// One connection to the Discord app, showing one game.
final class DiscordConnection {
    private var fd: Int32 = -1

    static func socketFolder() -> String {
        if let t = ProcessInfo.processInfo.environment["TMPDIR"], !t.isEmpty { return t }
        return NSTemporaryDirectory()
    }

    /// Connects as the game and shows it. False if Discord isn't reachable or refuses.
    func show(_ game: GameRef, since start: Date) -> Bool {
        for i in 0..<10 {
            guard open(Self.socketFolder() + "/discord-ipc-\(i)") else { continue }
            if send(0, ["v": 1, "client_id": game.id]), receive()?["evt"] as? String == "READY",
               send(1, ["cmd": "SET_ACTIVITY", "nonce": UUID().uuidString,
                        "args": ["pid": Int(getpid()),
                                 "activity": ["timestamps": ["start": Int(start.timeIntervalSince1970) * 1000]]]]),
               let reply = receive(), reply["evt"] as? String != "ERROR" { return true }
            close()
        }
        return false
    }

    var isAlive: Bool {
        var byte: UInt8 = 0
        let n = recv(fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT)
        return n > 0 || (n < 0 && (errno == EAGAIN || errno == EINTR))
    }

    /// Discord clears the status when the connection closes.
    func close() {
        guard fd >= 0 else { return }
        _ = send(2, [:])
        Darwin.close(fd)
        fd = -1
    }

    private func open(_ path: String) -> Bool {
        var addr = sockaddr_un()
        let bytes = Array(path.utf8), room = MemoryLayout.size(ofValue: addr.sun_path)
        guard bytes.count < room else { return false }
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0 else { return false }
        var time = timeval(tv_sec: 5, tv_usec: 0), on: Int32 = 1
        setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &time, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0 }
        }
        if ok { fd = s } else { Darwin.close(s) }
        return ok
    }

    /// Frames are: opcode and length (32-bit little endian), then JSON.
    private func send(_ op: UInt32, _ payload: [String: Any]) -> Bool {
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return false }
        var frame = Data()
        for v in [op, UInt32(body.count)] { withUnsafeBytes(of: v.littleEndian) { frame.append(contentsOf: $0) } }
        frame.append(body)
        let bytes = [UInt8](frame)
        var sent = 0
        while sent < bytes.count {
            let n = bytes[sent...].withUnsafeBytes { Darwin.send(fd, $0.baseAddress, $0.count, 0) }
            if n <= 0 { return false }
            sent += n
        }
        return true
    }

    private func receive() -> [String: Any]? {
        guard let head = read(8) else { return nil }
        let length = head[4...7].reversed().reduce(0) { $0 << 8 | Int($1) }
        guard length < 1 << 20, let body = read(length) else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(body))) as? [String: Any]
    }

    private func read(_ count: Int) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: count), got = 0
        while got < count {
            let n = out[got...].withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
            if n <= 0 { return nil }
            got += n
        }
        return out
    }
}

/// Background loop: every few seconds, match running programs and update Discord.
final class Detector {
    struct State: Equatable {
        var playing: [String] = []             // titles shown on Discord
        var programs: [String: String?] = [:]  // program key -> matched title
    }
    private static let interval: TimeInterval = 10, day: TimeInterval = 24 * 60 * 60, retry: TimeInterval = 10 * 60

    private let onState: (State) -> Void, onLog: (String) -> Void
    private let wake = NSCondition()
    private var stopped = false
    private let finished = DispatchSemaphore(value: 0)

    /// Callbacks arrive on the main queue.
    init(onState: @escaping (State) -> Void, onLog: @escaping (String) -> Void) {
        self.onState = onState
        self.onLog = onLog
        Thread.detachNewThread { [self] in loop(); finished.signal() }
    }

    func stop(wait: Bool = false) {
        wake.lock(); stopped = true; wake.signal(); wake.unlock()
        if wait { _ = finished.wait(timeout: .now() + 2) }
    }

    private func say(_ s: String) { DispatchQueue.main.async { [onLog] in onLog(s) } }

    /// Returns false once stopped.
    private func pause() -> Bool {
        wake.lock(); defer { wake.unlock() }
        let end = Date().addingTimeInterval(Self.interval)
        while !stopped && wake.wait(until: end) {}
        return !stopped
    }

    private func download() -> GameList? {
        var result: GameList?
        let done = DispatchSemaphore(value: 0)
        var request = URLRequest(url: GameList.url, timeoutInterval: 30)
        request.setValue("CrossPresence", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            if (response as? HTTPURLResponse)?.statusCode == 200, let data { result = GameList(discord: data) }
            done.signal()
        }.resume()
        done.wait()
        return result
    }

    private func loop() {
        var matcher = Matcher(GameList.local())
        var nextDownload = Date().addingTimeInterval(max(0, Self.day - GameList.cacheAge()))
        var active: [String: (link: DiscordConnection, title: String)] = [:]
        var reported = State()
        say("watching for Windows games")

        repeat {
            autoreleasepool {
                var found: [(game: GameRef, started: Date)] = [], state = State()
                let choices = Overrides.load()
                for p in Programs.running() {
                    var game: GameRef?
                    if let choice = choices[p.key] {
                        if let c = choice as? [String], c.count == 2 { game = GameRef(id: c[0], name: c[1]) }
                    } else {
                        game = matcher.match(p.path, p.args)
                        if game == nil && Rules.isHelper(p.base) { continue }
                    }
                    state.programs.updateValue(game?.name, forKey: p.key)
                    if let game, !found.contains(where: { $0.game.id == game.id }) { found.append((game, p.started)) }
                }

                for (id, a) in active {
                    if !found.contains(where: { $0.game.id == id }) {
                        say("stopped: \(a.title)")
                    } else if !a.link.isAlive {
                        say("lost Discord connection for \(a.title), reconnecting")
                    } else { continue }
                    a.link.close()
                    active[id] = nil
                }
                for (game, started) in found where active[game.id] == nil {
                    let link = DiscordConnection()
                    if link.show(game, since: started) {
                        active[game.id] = (link, game.name)
                        say("playing: \(game.name)")
                    }
                }
                state.playing = active.values.map(\.title).sorted()
                if state != reported {
                    reported = state
                    DispatchQueue.main.async { [onState] in onState(state) }
                }

                if Date() >= nextDownload {
                    if let games = download() {
                        do { try games.save() } catch { say("couldn't save game list: \(error.localizedDescription)") }
                        matcher = Matcher(games)
                        nextDownload = Date().addingTimeInterval(Self.day)
                        say("downloaded Discord's game list (\(games.names.count) names)")
                    } else {
                        nextDownload = Date().addingTimeInterval(Self.retry)
                        say("couldn't download Discord's game list, using the saved one")
                    }
                }
            }
        } while pause()
        active.values.forEach { $0.link.close() }
    }
}
