// Decides which Discord game a running Windows program is.
// Partly ported from MIT-licensed code; see LICENSE for the copyright notices.
import Foundation

struct Regex1 {
    private let re: NSRegularExpression
    init(_ pattern: String, ignoreCase: Bool = false) {
        re = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }
    /// Capture groups of the first match (index 0 is the whole match), or nil.
    func first(_ s: String) -> [String]? {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)).map { Self.groups($0, s) }
    }
    func all(_ s: String) -> [[String]] {
        re.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { Self.groups($0, s) }
    }
    func matches(_ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    func removing(from s: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
    }
    private static func groups(_ m: NSTextCheckingResult, _ s: String) -> [String] {
        (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }
}

func normalizeName(_ s: String) -> String {
    var out = String.UnicodeScalarView()
    for u in s.lowercased().unicodeScalars where (u >= "a" && u <= "z") || (u >= "0" && u <= "9") { out.append(u) }
    return String(out)
}

struct GameRef: Equatable { let id: String; let name: String }

enum Rules {
    static let ignoredExes: Set<String> = [
        "agent.exe", "battle.net.exe", "crashpad_handler.exe", "crashreportclient.exe", "eadesktop.exe",
        "epicgameslauncher.exe", "epicwebhelper.exe", "galaxyclient.exe", "gameoverlayui.exe",
        "gameoverlayui64.exe", "origin.exe", "rockstarservice.exe", "socialclubhelper.exe", "steam.exe",
        "steamerrorreporter.exe", "steamservice.exe", "steamwebhelper.exe", "ubisoftconnect.exe",
        "unitycrashhandler32.exe", "unitycrashhandler64.exe", "upc.exe", "winewrapper.exe",
    ]
    static let ignoredFolders: Set<String> = [
        "steam controller configs", "steamworks shared",
    ]
    static let genericExes: Set<String> = [
        "application", "autorun", "bootstrap", "browser", "client", "default", "demo", "dosbox", "editor",
        "electron", "engine", "game", "gameclient", "gameguard", "java", "javaw", "loader", "love", "main",
        "nw", "play", "player", "program", "project", "python", "pythonw", "renpy", "retroarch", "rpgrt",
        "scummvm", "start", "steam", "window", "windows", "windowsplayer",
    ]
    static let genericFolders: Set<String> = [
        "app", "appdata", "applications", "apps", "bin", "bin32", "bin64", "binaries", "build", "client",
        "common", "commonfiles", "crossover", "data", "debug", "desktop", "dist", "documents", "downloads",
        "epicgames", "game", "games", "goggames", "launcher", "library", "local", "main", "private",
        "programfiles", "programfilesx86", "programs", "release", "retail", "roaming", "root", "software",
        "steam", "steamapps", "system", "system32", "temp", "tmp", "tools", "users", "volumes", "win32",
        "win64", "windows", "x64", "x86",
    ]
    static let ignoredDirs = [
        "c:/windows/",
        "c:/program files/microsoft office/",
        "c:/program files (x86)/microsoft office/",
        "c:/program files/mozilla firefox/",
        "c:/program files (x86)/mozilla firefox/",
        "c:/program files/everything/",
        "c:/program files (x86)/everything/",
    ]

    /// Store install folders.
    static let storeFolder = Regex1("/(?:steamapps/common|epic games|gog games|gog galaxy/games|ea games"
        + "|ubisoft game launcher/games|amazon games/library|xboxgames)/([^/]+)/")
    /// Installers and redistributables that live inside game folders.
    static let installerWords = Regex1("redist|setup|install|uninst|vcredist|dxsetup|crash|easyanticheat_setup")
    /// Helpers that sit beside a game's exe; they must not count as the game when matching by name.
    static let helperWords = Regex1("launcher|^crs-|handler|report|update|server|config|settings|helper|service")
    /// Build suffixes such as "-Win64-Shipping" that aren't part of a game's name.
    static let exeSuffix = Regex1("(?:[-_ .]*(?:win64|win32|wingdk|shipping|x64|x86|64bit|32bit|dx1[12]|d3d1[12]|vulkan|final|release))+$")
    /// "Game v1.2.3", "Game [Repack]", "Game (2020)" -> "Game"
    static let folderNoise = Regex1(#"\[[^\]]*\]|\([^)]*\)|[\s._-]v?\d+(?:\.\d+)+.*$"#)

    static func isHelper(_ base: String) -> Bool { installerWords.matches(base) || helperWords.matches(base) }
}

/// Discord's list of games, reduced to what matching needs.
struct GameList {
    var exes: [[String]] = []           // [exe path, required arguments, app id, title]
    var names: [[String]] = []          // [normalized name, app id, title]
    var skus: [String: [String]] = [:]  // "steam:123" -> [app id, title]

    static let url = URL(string: "https://discord.com/api/v9/applications/detectable")!
    static let cacheURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/CrossPresence/games.json")

    init() {}

    /// Discord's own format.
    init?(discord data: Data) {
        guard let apps = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]], !apps.isEmpty else { return nil }
        for app in apps {
            guard let id = app["id"] as? String, let title = app["name"] as? String else { continue }
            for name in [title] + (app["aliases"] as? [String] ?? []) {
                let norm = normalizeName(name)
                if !norm.isEmpty { names.append([norm, id, title]) }
            }
            for sku in app["third_party_skus"] as? [[String: Any]] ?? [] {
                guard let store = sku["distributor"] as? String, ["steam", "epic", "gog"].contains(store),
                      let key = sku["id"] as? String, !key.isEmpty else { continue }
                let full = "\(store):\(key.lowercased())"
                if skus[full] == nil { skus[full] = [id, title] }
            }
            for exe in app["executables"] as? [[String: Any]] ?? [] {
                guard exe["os"] as? String == "win32", exe["is_launcher"] as? Bool != true,
                      let name = exe["name"] as? String, !name.isEmpty else { continue }
                exes.append([name.lowercased().replacingOccurrences(of: "\\", with: "/"),
                             exe["arguments"] as? String ?? "", id, title])
            }
        }
    }

    /// Our reduced format, used for the cache and the copy bundled with the app.
    init?(saved url: URL) {
        guard let data = try? Data(contentsOf: url),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let e = root["exes"] as? [[String]], let n = root["names"] as? [[String]],
              let s = root["skus"] as? [String: [String]], !e.isEmpty else { return nil }
        exes = e; names = n; skus = s
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Self.cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["exes": exes, "names": names, "skus": skus])
            .write(to: Self.cacheURL, options: .atomic)
    }

    /// The last download, else the copy bundled with the app.
    static func local() -> GameList {
        GameList(saved: cacheURL)
            ?? Bundle.main.url(forResource: "games-seed", withExtension: "json").flatMap { GameList(saved: $0) }
            ?? GameList()
    }

    static func cacheAge() -> TimeInterval {
        let date = (try? FileManager.default.attributesOfItem(atPath: cacheURL.path))?[.modificationDate] as? Date
        return date.map { Date().timeIntervalSince($0) } ?? .infinity
    }
}

/// Install folders found in the stores' own files, across every bottle.
enum Manifests {
    static let bottleGlobs = [
        "~/Library/Application Support/CrossOver/Bottles/*",
        "~/Library/Containers/com.isaacmarovitz.Whisky/Bottles/*",
        "~/Applications/Sikarugir/*.app/Contents/SharedSupport/prefix",
        "/Applications/Sikarugir/*.app/Contents/SharedSupport/prefix",
        "~/Applications/Wineskin/*.app/Contents/SharedSupport/prefix",
        "/Applications/Wineskin/*.app/Contents/SharedSupport/prefix",
        "~/Applications/Kegworks/*.app/Contents/SharedSupport/prefix",
        "~/.wine",
    ]

    static func glob(_ pattern: String) -> [String] {
        var g = glob_t()
        defer { globfree(&g) }
        guard Darwin.glob((pattern as NSString).expandingTildeInPath, 0, nil, &g) == 0 else { return [] }
        return (0..<Int(g.gl_pathc)).compactMap { g.gl_pathv[$0].map { String(cString: $0) } }
    }
    static func escape(_ path: String) -> String {
        path.reduce(into: "") { if "*?[]\\".contains($1) { $0.append("\\") }; $0.append($1) }
    }
    static func text(_ path: String) -> String? {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Maps a path like D:\SteamLibrary inside a bottle to its Mac location.
    static func macPath(_ bottle: String, _ win: String) -> String? {
        guard let m = Regex1(#"^([a-zA-Z]):[\\/]*(.*)$"#).first(win) else { return nil }
        let drive = m[1].lowercased()
        var root = "\(bottle)/dosdevices/\(drive):"
        if !FileManager.default.fileExists(atPath: root) {
            guard drive == "c" else { return nil }
            root = "\(bottle)/drive_c"
        }
        return root + "/" + m[2].replacingOccurrences(of: "\\", with: "/")
    }

    /// {normalized install folder: [(store key, official name)]}
    static func scan() -> [String: [(key: String, name: String)]] {
        var found: [String: [(key: String, name: String)]] = [:]
        func add(_ folder: String, _ key: String, _ name: String) {
            let last = folder.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
            let norm = normalizeName(last)
            guard !norm.isEmpty, !(found[norm] ?? []).contains(where: { $0.key == key && $0.name == name }) else { return }
            found[norm, default: []].append((key, name))
        }
        func json(_ path: String) -> [String: Any]? {
            FileManager.default.contents(atPath: path).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        }
        let libraryPath = Regex1(#""path"\s+"([^"]+)""#), field = Regex1(#""(appid|name|installdir)"\s+"([^"]*)""#)

        for bottle in bottleGlobs.flatMap(glob) where FileManager.default.fileExists(atPath: bottle + "/drive_c") {
            let c = bottle + "/drive_c"
            var steam = ["Program Files (x86)", "Program Files"].map { "\(c)/\($0)/Steam/steamapps" }
            for lib in steam {
                for m in libraryPath.all(text(lib + "/libraryfolders.vdf") ?? "") {
                    if let mac = macPath(bottle, m[1].replacingOccurrences(of: "\\\\", with: "\\")) {
                        steam.append(mac + "/steamapps")
                    }
                }
            }
            for acf in Set(steam).flatMap({ glob(escape($0) + "/appmanifest_*.acf") }) {
                var f: [String: String] = [:]
                for m in field.all(text(acf) ?? "") { f[m[1]] = m[2] }
                if let id = f["appid"], !id.isEmpty, let dir = f["installdir"], !dir.isEmpty {
                    add(dir, "steam:\(id)", f["name"] ?? "")
                }
            }
            for item in glob(escape(c) + "/ProgramData/Epic/EpicGamesLauncher/Data/Manifests/*.item") {
                guard let d = json(item) else { continue }
                for k in ["CatalogItemId", "CatalogNamespace", "AppName"] {
                    if let v = d[k] as? String, !v.isEmpty {
                        add(d["InstallLocation"] as? String ?? "", "epic:\(v.lowercased())", d["DisplayName"] as? String ?? "")
                    }
                }
            }
            for info in glob(escape(c) + "/*/*/goggame-*.info") + glob(escape(c) + "/*/*/*/goggame-*.info") {
                guard let d = json(info) else { continue }
                let id = (d["gameId"] as? String) ?? (d["gameId"] as? NSNumber)?.stringValue ?? ""
                add((info as NSString).deletingLastPathComponent, "gog:\(id.lowercased())", d["name"] as? String ?? "")
            }
        }
        return found
    }
}

final class Matcher {
    private struct Exe { let name: String; let exact: Bool; let args: String; let game: GameRef }
    private var byBase: [String: [Exe]] = [:]
    private var byFolder: [String: GameRef] = [:]
    private var byName: [String: GameRef] = [:]
    private let skus: [String: [String]]
    private var manifests: [String: [(key: String, name: String)]] = [:]
    var scannedAt = Date.distantPast

    init(_ games: GameList) {
        skus = games.skus
        var folders: [String: [GameRef]] = [:]
        for row in games.exes where row.count == 4 {
            let game = GameRef(id: row[2], name: row[3])
            let exact = row[0].hasPrefix(">")
            let name = String(row[0].drop { $0 == ">" })
            byBase[Self.base(name), default: []].append(Exe(name: name, exact: exact, args: row[1].lowercased(), game: game))
            // Game folder -> game, from entries like "the last of us part ii/tlou-ii.exe".
            guard name.contains("/") else { continue }
            let folder = normalizeName(String(name.prefix { $0 != "/" })), title = normalizeName(game.name)
            let related = !title.isEmpty && (title.contains(folder) || folder.contains(title))  // drops e.g. "win64_bin"
            if folder.count >= 4, related, !Rules.genericFolders.contains(folder),
               !(folders[folder] ?? []).contains(where: { $0.id == game.id }) {
                folders[folder, default: []].append(game)
            }
        }
        // The most specific path wins; equal lengths keep Discord's order.
        byBase = byBase.mapValues { list in
            list.enumerated().sorted { a, b in
                let x = a.element.name.unicodeScalars.count, y = b.element.name.unicodeScalars.count
                return x != y ? x > y : a.offset < b.offset
            }.map(\.element)
        }
        // Folders shared by several games can't tell us which one it is.
        byFolder = folders.filter { $0.value.count == 1 }.mapValues { $0[0] }
        for row in games.names where row.count == 3 && byName[row[0]] == nil {
            byName[row[0]] = GameRef(id: row[1], name: row[2])
        }
    }

    static func base(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }

    private func storeEntries(_ folder: String) -> [(key: String, name: String)] {
        if manifests[folder] == nil, Date().timeIntervalSince(scannedAt) > 60 {
            manifests = Manifests.scan()
            scannedAt = Date()
        }
        return manifests[folder] ?? []
    }

    /// path: lowercase, with forward slashes. args: lowercase.
    func match(_ path: String, _ args: String) -> GameRef? {
        let base = Self.base(path)
        // 1. Discord's exe list.
        for e in byBase[base] ?? [] {
            let ok = e.exact ? e.name == base : (path == e.name || path.hasSuffix("/" + e.name))
            if ok && (e.args.isEmpty || args.contains(e.args)) { return e.game }
        }
        guard let folder = Rules.storeFolder.first(path)?[1] else { return matchLoose(path, base) }
        if Rules.ignoredFolders.contains(folder) || Rules.installerWords.matches(base) { return nil }
        // 2. Store IDs from the stores' install files.
        let entries = storeEntries(normalizeName(folder))
        for e in entries { if let s = skus[e.key] { return GameRef(id: s[0], name: s[1]) } }
        // 3. The official store name, then the folder name.
        for name in [entries.first { !$0.name.isEmpty }?.name ?? "", folder] {
            if let hit = byName[normalizeName(name)] { return hit }
        }
        return matchLoose(path, base)
    }

    /// Games Discord's exe list and the stores can't place: go by exe name and folder names.
    private func matchLoose(_ path: String, _ base: String) -> GameRef? {
        if Rules.isHelper(base) { return nil }
        let stem = String(base.dropLast(4))
        // The exe belongs to exactly one game on Discord's list, just in a different folder.
        if let list = byBase[base], Set(list.map(\.game.id)).count == 1, stem.unicodeScalars.count >= 4,
           !Rules.genericExes.contains(stem), list[0].args.isEmpty {
            return list[0].game
        }
        // A folder Discord lists for a game, or one named after a game. The closest folder wins.
        for part in path.split(separator: "/").dropLast().reversed().map(String.init) {
            for name in [part, Rules.folderNoise.removing(from: part)] {
                let norm = normalizeName(name)
                if let hit = byFolder[norm] { return hit }
                if norm.count >= 5, !Rules.genericFolders.contains(norm), let hit = byName[norm] { return hit }
            }
        }
        // The exe is named after a game.
        let norm = normalizeName(Rules.exeSuffix.removing(from: stem))
        return norm.count >= 5 && !Rules.genericExes.contains(norm) ? byName[norm] : nil
    }
}
