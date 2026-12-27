import Foundation

/// Made-up results for README screenshots (LC_DEMO_DATA=1). No real paths or projects.
enum DemoData {
    static var enabled: Bool { ProcessInfo.processInfo.environment["LC_DEMO_DATA"] != nil }

    private static let mb: Int64 = 1_000_000

    private static func item(_ path: String, _ area: ScanArea, _ tier: Tier, _ reason: String, _ size: Int64,
                             label: String? = nil, app: String? = nil, admin: Bool = false) -> Candidate {
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : FS.home.appendingPathComponent(path)
        var c = Candidate(url: url, area: area, tier: tier, reason: reason, admin: admin, label: label, app: app)
        c.size = size
        return c
    }

    static let permissions: [Permission: Permission.State] =
        [.administrator: .allowed, .fullDisk: .notAllowed, .appManagement: .unknown, .finder: .notAsked]

    /// withSystem false: the result of a scan without System-wide leftovers, for the footer.
    static func scan(withSystem: Bool = true) -> ScanResult {
        var r = ScanResult()
        r.candidates = [
            item("Library/Caches/com.spotify.client", .appCaches, .safe, "Cache; the app rebuilds it when needed.", 812 * mb),
            item("Library/Caches/com.tinyspeck.slackmacgap", .appCaches, .safe, "Cache; the app rebuilds it when needed.", 344 * mb),
            item("Library/Application Support/Code/CachedExtensionVSIXs", .appCaches, .safe,
                 "Cache folder of Code; rebuilt when needed.", 286 * mb, app: "Visual Studio Code"),
            item("Library/Caches/com.example.PhotoTool", .appCaches, .safe, "Cache of an app that is no longer installed.", 96 * mb),
            item("Library/Logs/com.example.SyncHelper", .appLogs, .safe, "Logs of an app that is no longer installed.", 18 * mb),
            item("Library/Application Support/Zoom/updates/6.1.0", .oldVersions, .safe,
                 "Old program version left behind by an updater; 6.3.2 is the current one.", 210 * mb),
            item("Library/Preferences/com.example.PhotoTool.plist", .leftoverSettings, .safe,
                 "Settings of an app that is no longer installed.", 8_192),
            item("Library/Saved Application State/com.example.PhotoTool.savedState", .leftoverWeb, .safe,
                 "Saved window state of an app that is no longer installed.", 120_000),
            item("Library/Application Support/Code/User/workspaceStorage/4f1c9e27b3", .developer, .safe,
                 "Visual Studio Code state for ~/Projects/old-website, a project folder that no longer exists.", 42 * mb,
                 label: "old-website — workspace state", app: "Visual Studio Code"),
            item("Library/Caches/JetBrains/PyCharm2024.1", .developer, .safe,
                 "Caches of an older PyCharm version; PyCharm2025.2 is current.", 1_240 * mb),
            item(".npm/_cacache", .developer, .safe, "npm download cache; filled again on the next install.", 640 * mb),
            item("Library/Developer/Xcode/DerivedData", .developer, .safe, "Xcode build products; rebuilt on the next build.", 2_310 * mb),
            item("Library/Caches/Homebrew", .developer, .safe,
                 "Homebrew downloads (brew --cache); fetched again when needed. Same as brew cleanup --prune=all.", 1_180 * mb),
            item("/private/var/folders/xx/demo/C/org.example.render3d/com.apple.gpuarchiver", .metalCaches, .safe,
                 "GPU binary archive; macOS compiles it again the next time the app draws (first launch may be a little slower).",
                 3_840 * mb, label: "org.example.render3d — gpu binary archive", app: "org.example.render3d"),
            item("Library/iTunes/iPhone Software Updates/iPhone17,1_26.1_23B85_Restore.ipsw", .firmware, .safe,
                 "iPhone or iPad software that was downloaded for an update or restore; downloaded again when needed.", 9_420 * mb),
            item("Downloads/ubuntu-24.04-desktop-arm64.iso.crdownload", .partialDownloads, .safe,
                 "Unfinished Chrome, Edge or Brave download, untouched for 12 days. Download it again if you still need it.", 1_870 * mb),
            item("Movies/Screen Recording 2025-03-14.mov", .largeFiles, .review,
                 "Last opened 14 Mar 2025; last changed 14 Mar 2025. Check you no longer need it.", 3_260 * mb),
            item("Downloads/Xcode_16.4.xip", .largeFiles, .review,
                 "Last opened 2 Jun 2025; last changed 30 May 2025. Check you no longer need it.", 4_950 * mb),
            item("Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw", .developer, .blocked,
                 DevTools.dockerReason, 18_400 * mb, label: "Docker disk image"),
            item("Library/Application Support/Old Game Studio", .leftoverData, .review,
                 "No installed app matches this folder. Check it holds nothing you need (saves, documents, licences).", 380 * mb),
            item(".cache/huggingface", .developer, .review, "Downloaded AI models (huggingface); downloading them again can be slow.", 2_100 * mb),
            item("Library/Application Support/JetBrains/PyCharm2024.1", .developer, .review,
                 "Settings and plug-ins of an older PyCharm version; PyCharm2025.2 is current.", 160 * mb),
            item("Library/Logs/DiagnosticReports", .systemLogs, .review, "Crash reports; keep them while you are tracking down a crash.", 6 * mb),
            item("/Library/LaunchDaemons/com.example.vpn.helper.plist", .systemLeftovers, .review,
                 "Background service that starts /Applications/ExampleVPN.app/Contents/MacOS/helper, which no longer exists.",
                 4_096, admin: true),
            item("Library/LaunchAgents/com.example.updater.plist", .launchAgents, .review,
                 "Starts ~/Applications/Example Updater.app/Contents/MacOS/updater, which no longer exists.", 4_096),
            item("Library/Caches/com.google.Chrome", .appCaches, .blocked,
                 "Google Chrome is running. Quit it and scan again to clean this.", 1_420 * mb),
            item("Library/Application Support/Code/Cache", .appCaches, .blocked,
                 "Code is running. Quit it and scan again to clean this.", 90 * mb, app: "Visual Studio Code"),
        ]
        r.protectedCount = 640
        if !withSystem {
            r.candidates.removeAll { $0.area == .systemLeftovers }
            r.systemItems = 7
        }
        return r
    }

    static let firstRun = Date(timeIntervalSinceNow: -86_400 * 74)

    static func stats() -> RecoveredStats {
        func session(_ days: Double, _ items: Int, freed: Int64, inTrash: Int64 = 0, restored: Int64 = 0, back: Int = 0, admin: Int = 0)
            -> RecoveredStats.Session {
            RecoveredStats.Session(id: "demo-\(days)", date: Date(timeIntervalSinceNow: -86_400 * days), items: items,
                                   freed: freed, inTrash: inTrash, restored: restored, restoredItems: back, admin: admin)
        }
        var s = RecoveredStats()
        s.sessions = [
            session(2, 14, freed: 0, inTrash: 1_270 * mb),
            session(19, 6, freed: 0, restored: 40 * mb, back: 6),
            session(33, 41, freed: 3_870 * mb, admin: 3),
            session(74, 128, freed: 5_240 * mb),
        ]
        let cats: [(ScanArea, Int64, Int64, Int)] = [
            (.developer, 4_020, 640, 22), (.appCaches, 3_230, 410, 71), (.oldVersions, 820, 0, 6),
            (.systemCaches, 610, 120, 38), (.appLogs, 180, 60, 29), (.leftoverData, 160, 0, 4),
            (.leftoverWeb, 90, 40, 13), (.systemLeftovers, 1, 0, 3), (.leftoverSettings, 1, 0, 3),
        ]
        s.categories = cats.map { RecoveredStats.Category(area: $0.0, freed: $0.1 * mb, inTrash: $0.2 * mb,
                                                              recovered: ($0.0 == .developer || $0.0 == .appCaches ? $0.1 * 7 / 10 : $0.1) * mb, items: $0.3) }
        s.recovered = s.categories.reduce(0) { $0 + $1.recovered }
        s.freed = s.categories.reduce(0) { $0 + $1.freed }
        s.inTrash = s.categories.reduce(0) { $0 + $1.inTrash }
        s.restored = 40 * mb
        s.items = s.categories.reduce(0) { $0 + $1.items }
        return s
    }

    // MARK: - Uninstall panel

    static func apps() -> [InstalledApp] {
        // real app bundles give real icons; names in the list come from them
        let pick = ["Visual Studio Code", "VLC", "Zotero", "Blender", "draw.io", "Transmission", "Keka", "Discord"]
        var out: [InstalledApp] = []
        for (i, n) in pick.enumerated() {
            if var a = InstalledApp(url: URL(fileURLWithPath: "/Applications/\(n).app")) {
                a.size = [612, 104, 287, 1_480, 214, 38, 44, 395][i] * mb
                a.lastUsed = Date(timeIntervalSinceNow: -86_400 * [0.1, 2, 9, 40, 3, 120, 15, 6][i])
                out.append(a)
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func appItems(_ app: InstalledApp) -> [Candidate] {
        let id = app.bundleID
        func c(_ path: String, _ tier: Tier, _ reason: String, _ size: Int64, admin: Bool = false, label: String? = nil) -> Candidate {
            var x = item(path, .appRemoval, tier, reason, size, label: label, app: app.name, admin: admin)
            x.owner = id
            return x
        }
        return [
            c(app.url.path, .safe, "The app itself.", app.size ?? 300 * mb, admin: true, label: app.name),
            c("Library/Application Support/\(app.names.first ?? app.name)", .review,
              "Application Support folder named like \(app.name); check it holds nothing you want to keep.", 182 * mb),
            c("Library/Caches/\(id)", .safe, "Caches of \(app.name).", 96 * mb),
            c("Library/Caches/\(id).ShipIt", .safe, "Caches of \(app.name).", 24 * mb),
            c("Library/Preferences/\(id).plist", .safe, "Preferences of \(app.name).", 12_288),
            c("Library/Saved Application State/\(id).savedState", .safe, "Saved Application State of \(app.name).", 64_000),
            c("Library/HTTPStorages/\(id)", .safe, "HTTPStorages of \(app.name).", 410_000),
            c("Library/Logs/\(id)", .safe, "Logs of \(app.name).", 3 * mb),
            c("/Library/LaunchDaemons/\(id).helper.plist", .safe, "Background service of \(app.name); stops after a restart.", 4_096, admin: true),
            c("/Library/PrivilegedHelperTools/\(id).helper", .safe, "Privileged helper of \(app.name).", 1_800_000, admin: true),
        ]
    }
}
