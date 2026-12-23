// CrossPresence: menu bar app that shows Windows games on Discord, active only while it is needed.
import AppKit

enum Mode: String, CaseIterable {
    case auto, on, off
    var title: String {
        switch self {
        case .auto: return "Automatic (with CrossOver)"
        case .on: return "Always On"
        case .off: return "Off"
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let defaults = UserDefaults.standard
    // Overridable from the command line for testing: -triggerPrefix com.apple.Chess -graceSeconds 5
    // CrossOver and its game shortcuts, plus Whisky. Other Wine apps can use Always On.
    lazy var triggers = defaults.string(forKey: "triggerPrefix").map { [$0] } ?? ["com.codeweavers.", "com.isaacmarovitz.whisky"]
    lazy var grace = defaults.object(forKey: "graceSeconds") == nil ? 60 : defaults.double(forKey: "graceSeconds")

    var item: NSStatusItem!
    var detector: Detector?
    var sleepTimer: Timer?
    var state = Detector.State()
    let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/CrossPresence.log")

    var mode: Mode {
        get { Mode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: "mode") }
    }

    // MARK: lifecycle

    func applicationDidFinishLaunching(_ note: Notification) {
        if let size = try? FileManager.default.attributesOfItem(atPath: logURL.path)[.size] as? Int, size > 1_000_000 {
            try? FileManager.default.removeItem(at: logURL)
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(self, selector: #selector(appsChanged), name: name, object: nil)
        }
        log("CrossPresence started, mode: \(mode.rawValue)")
        update()
    }

    func applicationWillTerminate(_ note: Notification) { stopDetector(wait: true) }

    @objc func appsChanged(_ note: Notification) { update() }

    // MARK: deciding when to run

    func crossOverIsOpen() -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            guard !$0.isTerminated, let id = $0.bundleIdentifier?.lowercased() else { return false }
            return triggers.contains { id.hasPrefix($0.lowercased()) }
        }
    }

    func update() {
        switch mode {
        case .off:
            cancelSleep(); stopDetector()
        case .on:
            cancelSleep(); startDetector()
        case .auto:
            if crossOverIsOpen() {
                cancelSleep(); startDetector()
            } else if detector != nil && sleepTimer == nil {
                // Games can outlive the CrossOver window, so wait and check before stopping.
                sleepTimer = Timer.scheduledTimer(withTimeInterval: grace, repeats: true) { [weak self] _ in
                    guard let self, Programs.running(includingStores: true).isEmpty else { return }
                    self.log("CrossOver closed, going to sleep")
                    self.cancelSleep(); self.stopDetector()
                }
            }
        }
        refreshIcon()
    }

    func cancelSleep() { sleepTimer?.invalidate(); sleepTimer = nil }

    // MARK: detector

    func startDetector() {
        guard detector == nil else { return }
        log("detection on")
        var current: Detector?
        let new = Detector(onState: { [weak self] state in
            guard let self, self.detector === current else { return }
            self.state = state
            self.refreshIcon()
        }, onLog: { [weak self] in self?.log($0) })
        current = new
        detector = new
    }

    func stopDetector(wait: Bool = false) {
        guard let d = detector else { return }
        detector = nil
        state = .init()
        d.stop(wait: wait)
        log("detection off")
    }

    // MARK: log

    func log(_ msg: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = "\(f.string(from: Date())) \(msg)"
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        guard let h = try? FileHandle(forWritingTo: logURL) else { return }
        h.seekToEndOfFile(); h.write(Data((line + "\n").utf8)); try? h.close()
    }

    // MARK: menu

    var statusText: String {
        if let game = state.playing.first { return "Playing \(game)" }
        if state.programs.contains(where: { $0.value == nil && Overrides.load()[$0.key] == nil }) { return "Game not recognised, use Fix a Game" }
        if detector != nil { return "On, waiting for a game" }
        return mode == .auto ? "Asleep until CrossOver opens" : "Off"
    }

    func refreshIcon() {
        let name = state.playing.isEmpty ? "gamecontroller" : "gamecontroller.fill"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "CrossPresence")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.appearsDisabled = detector == nil
        item.button?.toolTip = "CrossPresence: \(statusText)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, checked: Bool = false, key: String = "", value: String? = nil) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            i.isEnabled = action != nil
            i.state = checked ? .on : .off
            i.representedObject = value
            menu.addItem(i)
        }
        add(statusText, nil)
        if detector != nil && !NSWorkspace.shared.runningApplications.contains(where: { ($0.bundleIdentifier ?? "").hasPrefix("com.hnc.Discord") }) {
            add("Discord isn't open", nil)
        }
        if !state.programs.isEmpty {
            let fix = NSMenuItem(title: "Fix a Game", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for (key, game) in state.programs.sorted(by: { $0.key < $1.key }) {
                let i = NSMenuItem(title: "\(key.split(separator: "/").last ?? "")  →  \(game ?? "not shown")…",
                                   action: #selector(fixGame), keyEquivalent: "")
                i.target = self
                i.representedObject = key
                sub.addItem(i)
            }
            fix.submenu = sub
            menu.addItem(fix)
        }
        menu.addItem(.separator())
        for m in Mode.allCases { add(m.title, #selector(pickMode), checked: mode == m, value: m.rawValue) }
        menu.addItem(.separator())
        add("Show Log", #selector(showLog))
        menu.addItem(.separator())
        add("Quit CrossPresence", #selector(quit), key: "q")
    }

    @objc func fixGame(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        var all = Overrides.load()
        switch GamePicker().run(program: key, hasChoice: all[key] != nil) {
        case .game(let g): all[key] = [g.id, g.name]
        case .hide: all[key] = NSNull()
        case .automatic: all[key] = nil
        case .cancel: return
        }
        do { try Overrides.save(all) } catch { log("couldn't save choice: \(error.localizedDescription)") }
    }

    @objc func pickMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let m = Mode(rawValue: raw) else { return }
        mode = m
        log("mode: \(raw)")
        update()
    }

    @objc func showLog() { NSWorkspace.shared.open(logURL) }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
