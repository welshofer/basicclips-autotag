// BasicClips Auto-Tagger menu bar app.
// Shows status from `autotag status --json` and runs the tagger on demand.
import AppKit

struct LastRun: Decodable {
    let running: Bool?
    let result: String?
    let trigger: String?
    let started: String?
    let finished: String?
}

struct Proposal: Decodable { let tag: String; let count: Int }

struct Status: Decodable {
    let db_ok: Bool
    let unsorted: Int?
    let app_tags: Int?
    let missing_tags: [String]
    let missing_folders: [String]
    let cached: Int
    let proposals: [Proposal]
    let api_key: Bool
    let shortcut_exists: Bool?
    let db_error: String?
    let last_run: LastRun?
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let dir: String = Bundle.main.object(forInfoDictionaryKey: "AutotagDir") as? String
        ?? (NSHomeDirectory() + "/Developer/basicclips-autotag")
    let logPath = NSHomeDirectory() + "/Library/Logs/basicclips-autotag.log"
    let loginAgentPath = NSHomeDirectory() + "/Library/LaunchAgents/local.basicclips-autotag.menubar.plist"

    var item: NSStatusItem!
    let menu = NSMenu()
    var status: Status?
    var statusError: String?
    var busy: String?          // "Running…" / "Prewarming…" while a job launched from here runs
    var refreshing = false
    var timer: Timer?
    let dbPath = NSHomeDirectory() + "/Library/Group Containers/group.BasicAppleGuy.BasicClips/BasicClips/BasicClips.sqlite"
    let defaults = UserDefaults.standard
    var scheduleOn: Bool {
        get { defaults.object(forKey: "scheduleOn") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "scheduleOn") }
    }
    var lastAutoRun: Date? {
        get { defaults.object(forKey: "lastAutoRun") as? Date }
        set { defaults.set(newValue, forKey: "lastAutoRun") }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.delegate = self
        item.menu = menu
        // First launch: start at login by default (this app runs the hourly schedule).
        if defaults.object(forKey: "didSetup") == nil {
            defaults.set(true, forKey: "didSetup")
            if !FileManager.default.fileExists(atPath: loginAgentPath) { toggleLogin() }
        }
        // Touch the BasicClips database ourselves so macOS asks *this app* for permission to
        // read another app's data; the autotag helper we launch then inherits the grant.
        _ = FileHandle(forReadingAtPath: dbPath)?.readData(ofLength: 16)
        rebuildMenu()
        refresh()
        timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func tick() {
        refresh()
        guard scheduleOn, busy == nil, !(status?.last_run?.running ?? false) else { return }
        if let last = lastAutoRun, Date().timeIntervalSince(last) < 3600 { return }
        if lastAutoRun == nil { lastAutoRun = Date(); return }   // first hour after launch: wait
        lastAutoRun = Date()
        launchJob(label: "Running (hourly)…", exe: dir + "/run-shortcut.sh", args: ["schedule"])
    }

    // MARK: status

    var isRunning: Bool { busy != nil || (status?.last_run?.running ?? false) }

    func refresh() {
        if refreshing { return }
        refreshing = true
        let autotag = dir + "/autotag"
        DispatchQueue.global(qos: .utility).async {
            let (rc, out, err) = AppDelegate.run(autotag, ["status", "--json"])
            var st: Status? = nil
            var e: String? = nil
            if rc == 0, let data = out.data(using: .utf8) {
                do { st = try JSONDecoder().decode(Status.self, from: data) }
                catch { e = "Couldn't read status: \(error.localizedDescription)" }
            } else {
                e = "autotag status failed: \(err.isEmpty ? "exit \(rc)" : String(err.prefix(120)))"
            }
            DispatchQueue.main.async {
                self.refreshing = false
                if let st = st { self.status = st; self.statusError = nil } else { self.statusError = e }
                self.rebuildMenu()
                // keep polling quickly while a run is in progress (e.g. the hourly one)
                if self.isRunning {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.refresh() }
                }
            }
        }
    }

    func menuWillOpen(_ menu: NSMenu) { refresh() }

    // MARK: menu

    func updateIcon() {
        guard let button = item.button else { return }
        var symbol = "tag"
        if isRunning { symbol = "arrow.triangle.2.circlepath" }
        else if needsAttention { symbol = "exclamationmark.triangle" }
        else if let u = status?.unsorted, u > 0 { symbol = "tag.fill" }
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "BasicClips Auto-Tagger")
        img?.isTemplate = true
        button.image = img
        if let u = status?.unsorted, u > 0, !isRunning {
            button.title = " \(u)"
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
        }
        button.toolTip = "BasicClips Auto-Tagger"
    }

    var needsAttention: Bool {
        guard let s = status else { return statusError != nil }
        return !s.api_key || s.shortcut_exists == false || !s.db_ok
            || (s.last_run?.result?.hasPrefix("failed") ?? false)
    }

    func info(_ title: String, symbol: String? = nil) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        mi.isEnabled = false
        if let symbol = symbol { mi.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return mi
    }

    func action(_ title: String, _ sel: Selector, key: String = "", symbol: String? = nil) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        mi.target = self
        if let symbol = symbol { mi.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return mi
    }

    func rebuildMenu() {
        updateIcon()
        menu.removeAllItems()
        let header = info("BasicClips Auto-Tagger")
        header.attributedTitle = NSAttributedString(string: "BasicClips Auto-Tagger",
            attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
        menu.addItem(header)
        menu.addItem(.separator())

        if let e = statusError { menu.addItem(info(e, symbol: "exclamationmark.triangle")) }

        if let s = status {
            if let u = s.unsorted {
                menu.addItem(info(u == 0 ? "All clips are filed" : "\(u) unsorted clip\(u == 1 ? "" : "s") waiting",
                                  symbol: u == 0 ? "checkmark.circle" : "tray.full"))
            } else if !s.db_ok {
                menu.addItem(info("Can't read the BasicClips library", symbol: "exclamationmark.triangle"))
            }
            if let b = busy {
                menu.addItem(info(b, symbol: "arrow.triangle.2.circlepath"))
            } else if let lr = s.last_run {
                if lr.running == true {
                    menu.addItem(info("Running now (started \(shortTime(lr.started)))…", symbol: "arrow.triangle.2.circlepath"))
                } else {
                    let when = shortTime(lr.finished ?? lr.started)
                    menu.addItem(info("Last run \(when): \(lr.result ?? "?")", symbol: "clock"))
                }
            } else {
                menu.addItem(info("Not run yet", symbol: "clock"))
            }
            if scheduleOn {
                let next = (lastAutoRun ?? Date()).addingTimeInterval(3600)
                let f = DateFormatter(); f.dateFormat = "HH:mm"
                menu.addItem(info("Next automatic run ~\(f.string(from: max(next, Date())))", symbol: "calendar.badge.clock"))
            } else {
                menu.addItem(info("Hourly schedule is off", symbol: "pause.circle"))
            }
            menu.addItem(info("\(s.cached) classifications cached", symbol: "internaldrive"))

            // problems
            var problems: [NSMenuItem] = []
            if let e = s.db_error, e.contains("authorization denied") {
                problems.append(action("Needs permission to read BasicClips data: open Settings", #selector(openPrivacy), symbol: "lock"))
            }
            if !s.api_key {
                problems.append(action("API key missing: click to set it", #selector(setKey), symbol: "key"))
            }
            if s.shortcut_exists == false {
                problems.append(action("Shortcut “Auto-Tag Clips” not built: open guide", #selector(openGuide), symbol: "exclamationmark.triangle"))
            }
            if s.db_ok && (!s.missing_tags.isEmpty || !s.missing_folders.isEmpty) {
                let mi = NSMenuItem(title: "Create in BasicClips: \(s.missing_tags.count) tags, \(s.missing_folders.count) folders",
                                    action: nil, keyEquivalent: "")
                mi.image = NSImage(systemSymbolName: "tag.slash", accessibilityDescription: nil)
                let sub = NSMenu()
                sub.addItem(info("Click a name to copy it"))
                if !s.missing_folders.isEmpty {
                    sub.addItem(.separator()); sub.addItem(info("Folders"))
                    for f in s.missing_folders { sub.addItem(copyItem(f)) }
                }
                if !s.missing_tags.isEmpty {
                    sub.addItem(.separator()); sub.addItem(info("Tags"))
                    for t in s.missing_tags { sub.addItem(copyItem(t)) }
                }
                mi.submenu = sub
                problems.append(mi)
            }
            if !problems.isEmpty {
                menu.addItem(.separator())
                problems.forEach { menu.addItem($0) }
            }
        } else if statusError == nil {
            menu.addItem(info("Loading status…"))
        }

        menu.addItem(.separator())
        let run = action("Run Now", #selector(runNow), key: "r", symbol: "play.fill")
        run.isEnabled = !isRunning
        menu.addItem(run)
        let pre = action("Prewarm (classify all unsorted now)", #selector(prewarm), symbol: "bolt")
        pre.isEnabled = !isRunning
        menu.addItem(pre)
        let sched = action("Run Every Hour", #selector(toggleSchedule), symbol: nil)
        sched.state = scheduleOn ? .on : .off
        menu.addItem(sched)

        if let props = status?.proposals, !props.isEmpty {
            let mi = NSMenuItem(title: "Tags the classifier wished it had", action: nil, keyEquivalent: "")
            mi.image = NSImage(systemSymbolName: "lightbulb", accessibilityDescription: nil)
            let sub = NSMenu()
            for p in props { sub.addItem(copyItem(p.tag, label: "\(p.tag)  (\(p.count))")) }
            mi.submenu = sub
            menu.addItem(mi)
        }

        menu.addItem(.separator())
        menu.addItem(action("Open BasicClips", #selector(openBasicClips), symbol: "square.stack"))
        menu.addItem(action("Open Log", #selector(openLog), key: "l", symbol: "doc.text"))
        menu.addItem(action("Edit Tag List…", #selector(openTaxonomy), symbol: "list.bullet"))
        menu.addItem(action("Open Project Folder", #selector(openFolder), symbol: "folder"))
        menu.addItem(.separator())
        let login = action("Start at Login", #selector(toggleLogin))
        login.state = FileManager.default.fileExists(atPath: loginAgentPath) ? .on : .off
        menu.addItem(login)
        menu.addItem(action("Quit", #selector(quit), key: "q"))
    }

    func copyItem(_ value: String, label: String? = nil) -> NSMenuItem {
        let mi = NSMenuItem(title: label ?? value, action: #selector(copyName(_:)), keyEquivalent: "")
        mi.target = self
        mi.representedObject = value
        return mi
    }

    func shortTime(_ s: String?) -> String {
        guard let s = s, s.count >= 16 else { return s ?? "?" }
        let today = DateFormatter()
        today.dateFormat = "yyyy-MM-dd"
        let day = String(s.prefix(10)), time = String(s.dropFirst(11).prefix(5))
        return day == today.string(from: Date()) ? time : "\(day) \(time)"
    }

    // MARK: actions

    @objc func runNow() {
        lastAutoRun = Date()
        launchJob(label: "Running…", exe: dir + "/run-shortcut.sh", args: ["manual"])
    }
    @objc func prewarm() { launchJob(label: "Prewarming classifications…", exe: dir + "/autotag", args: ["prewarm"]) }

    func launchJob(label: String, exe: String, args: [String]) {
        guard busy == nil else { return }
        busy = label
        rebuildMenu()
        DispatchQueue.global(qos: .userInitiated).async {
            let (rc, _, err) = AppDelegate.run(exe, args)
            DispatchQueue.main.async {
                self.busy = nil
                if rc != 0 { self.statusError = "\(label.replacingOccurrences(of: "…", with: "")) failed: \(String(err.suffix(120)))" }
                self.refresh()
            }
        }
    }

    @objc func toggleSchedule() {
        scheduleOn.toggle()
        if scheduleOn { lastAutoRun = Date() }
        rebuildMenu()
    }

    @objc func openPrivacy() {
        // Full Disk Access pane; add "BasicClips Autotag" there if no prompt appeared.
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    @objc func toggleLogin() {
        let fm = FileManager.default
        if fm.fileExists(atPath: loginAgentPath) {
            try? fm.removeItem(atPath: loginAgentPath)
        } else {
            let exe = Bundle.main.executablePath ?? ""
            let plist: [String: Any] = ["Label": "local.basicclips-autotag.menubar",
                                        "ProgramArguments": [exe], "RunAtLoad": true,
                                        "ProcessType": "Interactive"]
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? fm.createDirectory(atPath: (loginAgentPath as NSString).deletingLastPathComponent,
                                        withIntermediateDirectories: true)
                fm.createFile(atPath: loginAgentPath, contents: data)
            }
        }
        rebuildMenu()
    }

    @objc func setKey() {
        // `security` prompts on a TTY, so do it in Terminal.
        let cmd = "cd \(shellQuote(dir)) && ./autotag set-key"
        let script = "tell application \"Terminal\" to do script \"\(cmd.replacingOccurrences(of: "\"", with: "\\\""))\"\ntell application \"Terminal\" to activate"
        NSAppleScript(source: script)?.executeAndReturnError(nil)
    }

    @objc func copyName(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(v, forType: .string)
    }

    @objc func openBasicClips() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "BasicAppleGuy.BasicClips") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
    @objc func openLog() {
        if !FileManager.default.fileExists(atPath: logPath) { FileManager.default.createFile(atPath: logPath, contents: nil) }
        NSWorkspace.shared.open(URL(fileURLWithPath: logPath))
    }
    @objc func openTaxonomy() { NSWorkspace.shared.open(URL(fileURLWithPath: dir + "/taxonomy.json")) }
    @objc func openGuide() { NSWorkspace.shared.open(URL(fileURLWithPath: dir + "/SHORTCUT.md")) }
    @objc func openFolder() { NSWorkspace.shared.open(URL(fileURLWithPath: dir)) }
    @objc func quit() { NSApp.terminate(nil) }

    // MARK: helpers

    func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    static func run(_ exe: String, _ args: [String]) -> (Int32, String, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return (-1, "", error.localizedDescription) }
        // drain both pipes concurrently so neither can fill up and block the child
        var e = Data()
        let g = DispatchGroup()
        g.enter()
        DispatchQueue.global().async { e = err.fileHandleForReading.readDataToEndOfFile(); g.leave() }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        g.wait()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: o, as: UTF8.self), String(decoding: e, as: UTF8.self))
    }
}

// Single instance.
let me = Bundle.main.bundleIdentifier ?? ""
if NSRunningApplication.runningApplications(withBundleIdentifier: me).count > 1 { exit(0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
