// "Fix a Game" window: search Discord's games and tie one to a Windows program.
import AppKit

struct Game { let id: String; let name: String; let search: String }

final class GamePicker: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    enum Choice { case game(Game), hide, automatic, cancel }

    static func normalize(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil).filter { $0.isLetter || $0.isNumber }
    }

    static func loadGames() -> [Game] {
        let rows = GameList.local().names  // [search name, app id, title]
        var titles: [String: (String, String)] = [:]
        for r in rows where r.count == 3 {
            titles[r[1]] = (r[2], (titles[r[1]]?.1 ?? normalize(r[2])) + " " + r[0])  // aliases are searchable too
        }
        return titles.map { Game(id: $0.key, name: $0.value.0, search: $0.value.1) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func filter(_ games: [Game], _ text: String) -> [Game] {
        let q = normalize(text)
        if q.isEmpty { return games }
        return games.filter { $0.search.contains(q) }.enumerated().sorted {
            let a = $0.element.search.hasPrefix(q), b = $1.element.search.hasPrefix(q)
            return a != b ? a : $0.offset < $1.offset
        }.map(\.element)
    }

    private let all = GamePicker.loadGames()
    private var shown: [Game] = []
    private let table = NSTableView()
    private let search = NSSearchField()

    func run(program: String, hasChoice: Bool) -> Choice {
        let alert = NSAlert()
        alert.messageText = "Which game is \(program.split(separator: "/").last ?? "this")?"
        alert.informativeText = all.isEmpty
            ? "The game list couldn't be loaded. Check your internet connection and try again."
            : "Pick the game Discord should show. CrossPresence remembers it."
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: 270))
        search.frame = NSRect(x: 0, y: 242, width: 380, height: 26)
        search.placeholderString = "Search games"
        search.delegate = self
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 380, height: 234))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let column = NSTableColumn(identifier: .init("name"))
        column.width = 350
        column.isEditable = false
        table.addTableColumn(column)
        table.headerView = nil
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        box.addSubview(search); box.addSubview(scroll)
        alert.accessoryView = box
        shown = all
        table.reloadData()
        alert.addButton(withTitle: "Use This Game")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Never Show This Program")
        if hasChoice { alert.addButton(withTitle: "Back to Automatic") }
        alert.window.initialFirstResponder = search
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            return shown.indices.contains(table.selectedRow) ? .game(shown[table.selectedRow]) : .cancel
        case .alertThirdButtonReturn: return .hide
        case NSApplication.ModalResponse(rawValue: 1003): return .automatic
        default: return .cancel
        }
    }

    func controlTextDidChange(_ note: Notification) {
        shown = GamePicker.filter(all, search.stringValue)
        table.reloadData()
        if !shown.isEmpty && !search.stringValue.isEmpty { table.selectRowIndexes([0], byExtendingSelection: false) }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }
    func tableView(_ t: NSTableView, objectValueFor c: NSTableColumn?, row: Int) -> Any? { shown[row].name }
}

/// {program key: [app id, name]}, or null for programs that should never show. Read by the detector.
enum Overrides {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/CrossPresence/overrides.json")

    static func load() -> [String: Any] {
        guard let d = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
    }
    static func save(_ all: [String: Any]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
    }
}
