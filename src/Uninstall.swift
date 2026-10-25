import AppKit

/// An app the Uninstall panel can remove.
struct InstalledApp: Identifiable, Hashable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String
    let version: String
    let names: [String]          // bundle name, display name, executable, file name
    var size: Int64?
    var lastUsed: Date?

    static func == (a: InstalledApp, b: InstalledApp) -> Bool { a.url == b.url }
    func hash(into h: inout Hasher) { h.combine(url) }

    init?(url: URL) {
        guard url.pathExtension == "app",
              let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")) as? [String: Any],
              let id = info["CFBundleIdentifier"] as? String, !id.isEmpty else { return nil }
        self.url = url
        bundleID = id
        let file = url.deletingPathExtension().lastPathComponent
        name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? file
        version = (info["CFBundleShortVersionString"] as? String) ?? ""
        var ns = ["CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"].compactMap { info[$0] as? String }
        ns.append(file)
        names = Array(Set(ns.filter { !$0.isEmpty }))
    }

    /// Apple's own apps, and this app, are never offered.
    var isProtected: Bool {
        let l = bundleID.lowercased()
        return l.hasPrefix("com.apple.") || l.hasPrefix("app.relinquish") || l.hasPrefix("app.librarycleaner")
    }
}

/// Finds installed apps and everything one app left on the Mac.
struct AppFinder {
    let home: URL
    let systemLibrary: URL
    let appRoots: [URL]
    private let fm = FileManager.default

    static let live = AppFinder(home: FS.home, systemLibrary: FS.systemLibrary,
                                appRoots: [URL(fileURLWithPath: "/Applications"), FS.home.appendingPathComponent("Applications")])

    /// Apps in /Applications and ~/Applications (one folder deep, for vendor folders), Apple's own left out.
    func installedApps() -> [InstalledApp] {
        var out: [InstalledApp] = []
        for root in appRoots {
            for n in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] where !n.hasPrefix(".") {
                let u = root.appendingPathComponent(n)
                if n.hasSuffix(".app") {
                    if let a = InstalledApp(url: u), !a.isProtected { out.append(a) }
                } else if FS.isDirectory(u) {
                    for m in (try? fm.contentsOfDirectory(atPath: u.path)) ?? [] where m.hasSuffix(".app") {
                        if let a = InstalledApp(url: u.appendingPathComponent(m)), !a.isProtected { out.append(a) }
                    }
                }
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func lastUsed(_ url: URL) -> Date? {
        NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
    }

    /// An "Uninstall …" app shipped next to this one (vendor folders), if any.
    func ownUninstaller(for app: InstalledApp) -> URL? {
        let dir = app.url.deletingLastPathComponent()
        guard !appRoots.contains(where: { $0.standardizedFileURL == dir.standardizedFileURL }) else { return nil }
        return ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? [])
            .first { $0.lowercased().hasPrefix("uninstall") && $0.hasSuffix(".app") }
            .map { dir.appendingPathComponent($0) }
    }

    /// Everything that belongs to the app: its bundle, then its data. Nothing is selected.
    /// `others` knows every other installed app, so folders they share are left out.
    func related(to app: InstalledApp, others: AppIndex, running: Bool) -> [Candidate] {
        let id = app.bundleID.lowercased()
        let lib = home.appendingPathComponent("Library")
        var found: [String: Candidate] = [:]
        var order: [String] = []
        let blockReason = "\(app.name) is running. Quit it first."

        func add(_ u: URL, _ tier: Tier, _ reason: String, label: String? = nil) {
            guard found[u.path] == nil, (try? fm.attributesOfItem(atPath: u.path)) != nil else { return }
            // macOS privacy protection (app data of other apps) cannot be lifted by a password either
            let hidden = u.path.hasPrefix(home.path + "/") && FS.isDirectory(u)
                && (try? fm.contentsOfDirectory(atPath: u.path)) == nil
            var c = Candidate(url: u, area: .appRemoval, tier: running || hidden ? .blocked : tier,
                              reason: running ? blockReason
                                  : hidden ? "macOS privacy protection keeps Relinquish out of this folder. Allow Full Disk Access in System Settings to include it."
                                  : reason,
                              owner: app.bundleID, admin: !hidden && needsAdmin(u), label: label, app: app.name)
            if c.admin && c.tier == .safe && u.path.hasPrefix(systemLibrary.path + "/") { c.reason += " Owned by the system." }
            found[u.path] = c
            order.append(u.path)
        }
        /// App bundles: by owner only. macOS's App Management rule makes a bundle you own look read-only,
        /// but a password cannot lift that rule; moving it as you gives the right message instead.
        func needsAdmin(_ u: URL) -> Bool {
            guard u.pathExtension == "app" else { return !FS.canMove(u) }
            let owner = (try? fm.attributesOfItem(atPath: u.path))?[.ownerAccountID] as? NSNumber
            return owner?.uint32Value != getuid() || !fm.isWritableFile(atPath: u.deletingLastPathComponent().path)
        }
        func children(_ dir: URL) -> [String] {
            ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { !$0.hasPrefix(".") }
        }
        /// Exact id, or an id-prefixed helper ("com.vendor.app.helper"), once extensions are stripped.
        func isOwn(_ name: String) -> Bool {
            var l = AppIndex.stripExt(name).lowercased()
            if l.hasSuffix(".binarycookies") { l = String(l.dropLast(".binarycookies".count)) }
            return l == id || l.hasPrefix(id + ".")
        }
        /// A plain-name match is offered only when no other installed app or macOS uses that name.
        func nameMatch(_ name: String) -> Bool {
            let n = Tokens.normalize(AppIndex.stripExt(name))
            guard n.count >= 3, app.names.contains(where: { Tokens.normalize($0) == n }) else { return false }
            if others.isApple(name, daemonNames: false) { return false }
            // shared only when another app (or command) has exactly this name; a common word is not enough
            return others.owner(of: name) != .strong
        }

        add(app.url, .safe, "The app itself.", label: app.name)

        // ~/Library, by app id
        let byID = ["Caches", "Preferences", "Saved Application State", "HTTPStorages", "WebKit", "Cookies",
                    "Containers", "Application Scripts", "Logs", "Application Support", "LaunchAgents"]
        for dir in byID {
            let d = lib.appendingPathComponent(dir)
            var names = Set(children(d).filter { isOwn($0) })
            // privacy-protected folders (Containers) may refuse a listing but still answer for an exact path
            for ext in ["", ".plist", ".savedState", ".binarycookies"] { names.insert(app.bundleID + ext) }
            for n in names.sorted() { add(d.appendingPathComponent(n), .safe, "\(dir) of \(app.name).") }
        }
        for n in children(lib.appendingPathComponent("Preferences/ByHost")) {
            var base = AppIndex.stripExt(n)   // "<id>.<hardware UUID>.plist"
            if let dot = base.lastIndex(of: "."), base[base.index(after: dot)...].count >= 12 { base = String(base[..<dot]) }
            if isOwn(base) {
                add(lib.appendingPathComponent("Preferences/ByHost").appendingPathComponent(n), .safe, "Per-Mac settings of \(app.name).")
            }
        }
        // shared containers carry the id after a team prefix ("ABCDE12345.com.vendor.app")
        for n in children(lib.appendingPathComponent("Group Containers")) where n.lowercased().contains(id) {
            add(lib.appendingPathComponent("Group Containers").appendingPathComponent(n), .review,
                "Shared data of \(app.name); other apps from the same vendor may use it too.")
        }
        // ~/Library, by name
        for dir in ["Application Support", "Caches", "Logs"] {
            for n in children(lib.appendingPathComponent(dir)) where !isOwn(n) && nameMatch(n) {
                add(lib.appendingPathComponent(dir).appendingPathComponent(n), .review,
                    "\(dir) folder named like \(app.name); check it holds nothing you want to keep.")
            }
        }

        // login items, services and helpers that run a program inside the app
        var helpers = Set<String>()
        let jobDirs = [lib.appendingPathComponent("LaunchAgents"), systemLibrary.appendingPathComponent("LaunchAgents"),
                       systemLibrary.appendingPathComponent("LaunchDaemons")]
        let helperDir = systemLibrary.appendingPathComponent("PrivilegedHelperTools").path + "/"
        for dir in jobDirs {
            for n in children(dir) where n.hasSuffix(".plist") {
                let u = dir.appendingPathComponent(n)
                guard let job = NSDictionary(contentsOf: u) as? [String: Any] else { continue }
                let args = [(job["Program"] as? String)].compactMap { $0 } + ((job["ProgramArguments"] as? [String]) ?? [])
                guard isOwn(n) || args.contains(where: { $0.hasPrefix(app.url.path + "/") }) else { continue }
                add(u, .safe, dir.lastPathComponent == "LaunchDaemons"
                    ? "Background service of \(app.name); stops after a restart."
                    : "Login item of \(app.name); stops after a restart.")
                for a in args where a.hasPrefix(helperDir) {
                    helpers.insert(helperDir + a.dropFirst(helperDir.count).split(separator: "/").first.map(String.init)!)
                }
            }
        }
        for n in children(systemLibrary.appendingPathComponent("PrivilegedHelperTools")) {
            let u = systemLibrary.appendingPathComponent("PrivilegedHelperTools").appendingPathComponent(n)
            if isOwn(n) || helpers.contains(u.path) { add(u, .safe, "Privileged helper of \(app.name).") }
        }

        // /Library
        for dir in ["Application Support", "Caches", "Preferences", "Logs"] {
            for n in children(systemLibrary.appendingPathComponent(dir)) {
                let u = systemLibrary.appendingPathComponent(dir).appendingPathComponent(n)
                if isOwn(n) {
                    add(u, .safe, "System-wide \(dir.lowercased()) of \(app.name).")
                } else if dir != "Preferences" && nameMatch(n) {
                    add(u, .review, "System-wide folder named like \(app.name); check it holds nothing you want to keep.")
                }
            }
        }

        // editors keep extensions in the home folder
        if let e = DevTools.editors.first(where: { ed in app.names.contains { $0 == ed.name || $0 == ed.process } }) {
            add(home.appendingPathComponent(e.extDir), .review, "Extensions and settings of \(e.name).")
        }

        return order.compactMap { found[$0] }
    }
}
