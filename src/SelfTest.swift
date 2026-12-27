import Foundation

/// Builds a fake Library in a temp folder and checks the scanner's tiers and every cleaner safeguard.
/// Uses a fake Trash folder; never touches the real Library or Trash.
enum SelfTest {
    private struct DirTrasher: Trasher {
        let dir: URL
        func trash(_ url: URL) throws -> URL? {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try FileManager.default.moveItem(at: url, to: dest)
            return dest
        }
    }

    /// Runs the root script as the current user: same script, no privileges.
    private struct ShellRunner: AdminRunner {
        var calls = 0
        func run(_ script: String, prompt: String) -> (output: String?, error: String?) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", script]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return (nil, "sh failed") }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (String(decoding: data, as: UTF8.self), nil)
        }
    }

    private struct CancelRunner: AdminRunner {
        func run(_ script: String, prompt: String) -> (output: String?, error: String?) { (nil, "you cancelled the password prompt") }
    }

    static func run() -> Int32 {
        var fails = 0
        func check(_ ok: Bool, _ what: String) {
            print(ok ? "ok    " : "FAIL  ", what)
            if !ok { fails += 1 }
        }
        let fm = FileManager.default
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("relinquish-selftest-\(getpid())")
        let lib = base.appendingPathComponent("Library")
        let sysCaches = base.appendingPathComponent("SysCaches")
        let sysLogs = base.appendingPathComponent("SysLogs")
        let trash = base.appendingPathComponent("Trash")
        defer { try? fm.removeItem(at: base) }

        @discardableResult
        func mk(_ rel: String, under root: URL? = nil, data: Data = Data(repeating: 7, count: 4096)) -> URL {
            let u = (root ?? lib).appendingPathComponent(rel)
            try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            fm.createFile(atPath: u.path, contents: data)
            return u
        }
        func exists(_ rel: String, under root: URL? = nil) -> Bool {
            (try? fm.attributesOfItem(atPath: (root ?? lib).appendingPathComponent(rel).path)) != nil
        }

        // --- pure helpers
        check(Version.pure("2.1.295") == [2, 1, 295], "version: plain")
        check(Version.pure("46.3.1.34493_390bb864-0b34") == [46, 3, 1, 34493], "version: with build tag")
        check(Version.pure("Cache") == nil && Version.pure("2024") == nil && Version.pure("1.2 copy") == nil, "version: rejects non-versions")
        check(Version.splitSuffix("copilot-desktop-gh-2.96.0")?.base == "copilot-desktop-gh", "version: name-version split")
        check(Version.splitSuffix("github-copilot-git-2.53.0-4")?.base == "github-copilot-git", "version: split with build suffix")
        check(Version.less([2, 96, 0], [2, 101, 0]), "version: numeric compare")
        let empty = AppIndex()
        check(empty.isApple("com.apple.Safari.plist") && empty.isApple("familycircled") && empty.isApple("MobileSync"),
              "apple: prefixes, daemons and known names")
        check(!empty.isApple("Garmin") && !empty.isApple("com.mojang.minecraftlauncher.plist"), "apple: third-party names")

        // --- fixtures
        mk("Caches/com.gone.app/blob")
        mk("Caches/com.running.app/blob")
        mk("Caches/com.later.app/blob")
        mk("Caches/com.apple.harmless/blob")
        mk("Caches/com.apple.bird/blob")
        mk("Caches/tool-1.2.0/x"); mk("Caches/tool-1.10.0/x")
        mk("Application Support/Gone Vendor/save.dat")
        mk("Application Support/Installed App/Cache/c")
        let macho = Data([0xcf, 0xfa, 0xed, 0xfe]) + Data(repeating: 0, count: 64)
        for v in ["1.0.0", "2.0.0"] {
            let p = mk("Application Support/Installed App/versions/\(v)/bin/prog", data: macho)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: p.path)
        }
        mk("Application Support/Installed App/configs/4.1/prefs.txt")
        mk("Application Support/Installed App/configs/4.2/prefs.txt")
        let busy = mk("Application Support/Busy App/Cache/open.db")
        mk("Preferences/com.gone.app.plist")
        mk("Preferences/com.installed.app.plist")
        mk("Preferences/com.installedvendor.other.plist")
        mk("Preferences/loginwindow.plist")
        mk("Preferences/Zebrafish.plist")
        mk("Preferences/ByHost/com.gone.app.0A1B2C3D-0000-1111-2222-333344445555.plist")
        mk("Saved Application State/com.gone.app.savedState/data.data")
        mk("Logs/GoneLogs/a.log")
        mk("Logs/DiagnosticReports/x.ips")
        mk("Keychains/login.keychain-db")
        let agent = lib.appendingPathComponent("LaunchAgents/com.gone.agent.plist")
        try? fm.createDirectory(at: agent.deletingLastPathComponent(), withIntermediateDirectories: true)
        (["Label": "com.gone.agent", "Program": "/nonexistent/prog"] as NSDictionary).write(to: agent, atomically: true)
        mk("Outside/precious.txt", under: base)
        try? fm.createSymbolicLink(at: lib.appendingPathComponent("Caches/evil"),
                                   withDestinationURL: base.appendingPathComponent("Outside"))
        mk("com.vendor.cache/x", under: sysCaches)
        try? fm.createDirectory(at: sysLogs, withIntermediateDirectories: true)

        let idx = AppIndex()
        idx.addApp(id: "com.installed.app", names: ["Installed App"], system: false)
        idx.addApp(id: "com.installedvendor.main", names: ["Main Thing"], system: false)
        idx.addApp(id: "com.busy.app", names: ["Busy App"], system: false)
        idx.addApp(id: "com.running.app", names: ["Running"], system: false)
        idx.addApp(id: "com.later.app", names: ["Later"], system: false)
        idx.addRunning(id: "com.running.app", names: ["Running"], system: false)
        let dlInUse = base.appendingPathComponent("Downloads/sub/d.opdownload")
        let metal = base.appendingPathComponent(".MetalC")   // hidden: kept out of the large-file walk
        let open = PathSet([busy.path, dlInUse.path, metal.appendingPathComponent("com.apple.metal/blob").path])

        // fake /Library with leftovers of a removed app
        let sysLib = base.appendingPathComponent("SysLibrary")
        mk("Application Support/GoneSysVendor/plugin.bin", under: sysLib)
        mk("Application Support/Apple/keep.bin", under: sysLib)
        mk("Preferences/com.gone.sysapp.plist", under: sysLib)
        mk("Preferences/com.apple.loginwindow.plist", under: sysLib)
        mk("PrivilegedHelperTools/com.gone.helper", under: sysLib)
        mk("PrivilegedHelperTools/com.started.helper", under: sysLib)
        let daemon = sysLib.appendingPathComponent("LaunchDaemons/com.gone.daemon.plist")
        try? fm.createDirectory(at: daemon.deletingLastPathComponent(), withIntermediateDirectories: true)
        (["Label": "com.gone.daemon", "Program": "/nonexistent/daemon"] as NSDictionary).write(to: daemon, atomically: true)
        (["Label": "com.started", "Program": sysLib.appendingPathComponent("PrivilegedHelperTools/com.started.helper").path] as NSDictionary)
            .write(to: sysLib.appendingPathComponent("LaunchDaemons/com.started.plist"), atomically: true)

        // developer tools: editors, IDE versions, build caches (home = base)
        let vsx = base.appendingPathComponent(".vscode/extensions")
        for n in ["pub.ext-1.0.0", "pub.ext-2.0.0", "pub.old-0.1.0"] { mk("\(n)/package.json", under: vsx) }
        fm.createFile(atPath: vsx.appendingPathComponent("extensions.json").path,
                      contents: Data(#"[{"relativeLocation":"pub.ext-2.0.0"}]"#.utf8))
        fm.createFile(atPath: vsx.appendingPathComponent(".obsolete").path, contents: Data(#"{"pub.old-0.1.0":true}"#.utf8))
        mk("x-1.0.0/package.json", under: base.appendingPathComponent(".cursor/extensions"))
        let ws = lib.appendingPathComponent("Application Support/Code/User/workspaceStorage")
        mk("Live/main.c", under: base)
        mk("aaa/state.vscdb", under: ws); mk("bbb/state.vscdb", under: ws); mk("ccc/state.vscdb", under: ws)
        fm.createFile(atPath: ws.appendingPathComponent("ccc/workspace.json").path,
                      contents: Data("{\"folder\":\"\(base.appendingPathComponent("Live/gone-subproject").absoluteString)\"}".utf8))
        fm.createFile(atPath: ws.appendingPathComponent("aaa/workspace.json").path, contents: Data(#"{"folder":"file:///nonexistent/gone-project"}"#.utf8))
        fm.createFile(atPath: ws.appendingPathComponent("bbb/workspace.json").path,
                      contents: Data("{\"folder\":\"\(base.appendingPathComponent("Live").absoluteString)\"}".utf8))
        mk("Application Support/Code/CachedData/oldbuild/x")
        mk("Application Support/Code/CachedData/newbuild/x")
        try? fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400 * 30)],
                              ofItemAtPath: lib.appendingPathComponent("Application Support/Code/CachedData/oldbuild").path)
        for v in ["2023.1", "2024.2"] {
            mk("Caches/JetBrains/PyCharm\(v)/index.bin")
            mk("Application Support/JetBrains/PyCharm\(v)/options.xml")
        }
        mk("Logs/JetBrains/PyCharm2023.1/idea.log")
        mk(".npm/_cacache/blob", under: base)
        mk(".gradle/wrapper/dists/gradle-7.6-bin/x", under: base)
        mk(".gradle/wrapper/dists/gradle-8.7-bin/x", under: base)
        mk(".cache/huggingface/model.bin", under: base)
        mk(".ssh/id_ed25519", under: base)
        let coresDir = base.appendingPathComponent("cores")
        mk("core.4242", under: coresDir)
        idx.addApp(id: "com.microsoft.VSCode", names: ["Visual Studio Code", "Code"], system: false)
        idx.addApp(id: "com.jetbrains.pycharm", names: ["PyCharm"], system: false)

        // tool caches in ~/Library/Caches, Docker's disk, firmware, unfinished downloads, large files (home = base)
        mk("Caches/pip/http/blob"); mk("Caches/Homebrew/downloads/blob"); mk("Caches/com.apple.dt.Xcode/blob")
        mk("Containers/com.docker.docker/Data/vms/0/data/Docker.raw")
        mk("iTunes/iPhone Software Updates/iPhone_old.ipsw"); mk("iTunes/iPhone Software Updates/notes.txt")
        mk("Group Containers/K36BKF7T3D.group.com.apple.configurator/Library/Caches/Firmware/iPad_old.ipsw")
        func aged(_ u: URL) -> URL {
            try? fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86_400 * 3)], ofItemAtPath: u.path); return u
        }
        let dl = base.appendingPathComponent("Downloads"), desk = base.appendingPathComponent("Desktop")
        let dl2 = base.appendingPathComponent("Dl2")
        let big = Data(repeating: 1, count: 2_000_000)
        _ = aged(mk("a.iso.crdownload", under: dl))
        mk("b.zip.part", under: dl)                                   // changed just now
        let sb = aged(mk("c.dmg.download/c.dmg", under: dl)); _ = aged(sb.deletingLastPathComponent())
        _ = aged(mk("sub/d.opdownload", under: dl))                   // open in a program
        _ = aged(mk("bigpart.mov.crdownload", under: dl, data: big))
        _ = aged(mk("e.crdownload", under: desk))
        _ = aged(mk("Deep/f.crdownload", under: desk))                // Desktop: top level only
        _ = aged(mk("Documents/g.part", under: base))                 // not a download folder
        _ = aged(mk("h.crdownload", under: dl2))                      // Chrome saves here
        mk("Application Support/Google/Chrome/Default/Preferences",
           data: Data("{\"download\":{\"default_directory\":\"\(dl2.path)\"}}".utf8))
        mk("Movies/big.mov", under: base, data: big)
        mk("Movies/small.mov", under: base)
        mk("Music/Music/Media/song.m4a", under: base, data: big)
        mk("VMs/disk.vmdk", under: base, data: big)
        mk(".hidden/big.bin", under: base, data: big)
        mk("Applications/Big.app/Contents/big.bin", under: base, data: big)
        mk("Pictures/Photos Library.photoslibrary/originals/big.heic", under: base, data: big)
        mk("Big.bin", data: big)                                      // in Library
        let outsideHome = URL(fileURLWithPath: base.path + "-outside")
        defer { try? fm.removeItem(at: outsideHome) }
        mk("huge.bin", under: outsideHome, data: big)
        try? fm.createSymbolicLink(at: base.appendingPathComponent("LinkDir"), withDestinationURL: outsideHome)

        // Metal shader caches in a fake user cache folder
        let six = Data(repeating: 2, count: 6_000_000)
        mk("com.gone.app/com.apple.metal/blob", under: metal, data: six)
        mk("com.gone.app/state.db", under: metal, data: six)
        mk("com.running.app/com.apple.gpuarchiver/blob", under: metal, data: six)
        mk("com.apple.WebKit.GPU+com.gone.web/com.apple.WebKit.GPU/com.apple.metalfe/blob", under: metal, data: six)
        mk("com.apple.metal/blob", under: metal, data: six)            // shared, open in a program
        mk("com.apple.gpuarchiver/blob", under: metal, data: six)      // shared, not open
        mk("com.tiny.app/com.apple.metal/blob", under: metal)           // too small to list

        var steps: [Double] = []
        let r = Scanner(index: idx, open: open, areas: Set(ScanArea.allCases), library: lib,
                        systemCaches: sysCaches, systemLogs: sysLogs, systemLibrary: sysLib, cores: coresDir,
                        largeFileMin: 1_000_000, metalRoot: metal).scan { _, f in steps.append(f) }
        check(!steps.isEmpty && steps.last == 1 && zip(steps, steps.dropFirst()).allSatisfy { $0.0 <= $0.1 + 0.0001 },
              "progress rises to 100% (\(steps.count) updates)")
        func cand(_ rel: String, under root: URL? = nil) -> Candidate? {
            let p = (root ?? lib).appendingPathComponent(rel).path
            return r.candidates.first { $0.url.path == p }
        }
        func tier(_ rel: String, under root: URL? = nil) -> Tier? { cand(rel, under: root)?.tier }

        // --- scanner tiers
        check(tier("Caches/com.gone.app") == .safe, "cache of a removed app is safe")
        check(tier("Caches/com.running.app") == .blocked, "cache of a running app is left alone")
        check(tier("Caches/com.apple.harmless") == .safe, "regenerable macOS cache is offered")
        check(tier("Caches/com.apple.bird") == nil, "iCloud/sync macOS cache is never offered")
        check(cand("Caches/tool-1.2.0")?.reason.hasPrefix("Older cached version") == true, "older cached version detected")
        check(tier("Application Support/Gone Vendor") == .review, "orphan app data needs review")
        check(tier("Application Support/Installed App") == nil, "installed app data is not offered")
        check(tier("Application Support/Installed App/Cache") == .safe, "cache folder inside app data is safe")
        check(tier("Application Support/Installed App/versions/1.0.0") == .safe, "old program version is safe")
        check(tier("Application Support/Installed App/versions/2.0.0") == nil, "newest program version is kept")
        check(tier("Application Support/Installed App/configs/4.1") == .review, "old settings version needs review")
        check(tier("Application Support/Busy App/Cache") == .blocked, "folder with an open file is left alone")
        check(tier("Preferences/com.gone.app.plist") == .safe, "settings of a removed app are safe")
        check(tier("Preferences/com.installed.app.plist") == nil, "settings of an installed app are not offered")
        check(tier("Preferences/com.installedvendor.other.plist") == .review, "same-vendor settings need review")
        check(tier("Preferences/loginwindow.plist") == nil, "macOS settings are never offered")
        check(tier("Preferences/Zebrafish.plist") == .review, "plain-name settings need review")
        check(tier("Preferences/ByHost/com.gone.app.0A1B2C3D-0000-1111-2222-333344445555.plist") == .safe, "ByHost leftover found")
        check(tier("Saved Application State/com.gone.app.savedState") == .safe, "leftover window state is safe")
        check(tier("Logs/GoneLogs") == .safe, "app logs are safe")
        check(tier("Logs/DiagnosticReports") == .review, "crash reports need review")
        check(tier("LaunchAgents/com.gone.agent.plist") == .review, "broken login item found")
        check(!r.candidates.contains { $0.url.path.contains("/Keychains/") }, "keychains are never scanned")
        check(tier("Caches/evil") == .safe && cand("Caches/evil")?.size == 0, "symlink is measured as a link, not followed")
        check(tier("com.vendor.cache", under: sysCaches) == .safe, "movable system-wide cache offered")
        check(tier("Application Support/GoneSysVendor", under: sysLib) == .review, "system-wide orphan data needs review")
        check(tier("Application Support/Apple", under: sysLib) == nil, "macOS system data never offered")
        check(tier("Preferences/com.gone.sysapp.plist", under: sysLib) == .safe, "system-wide orphan settings found")
        check(tier("Preferences/com.apple.loginwindow.plist", under: sysLib) == nil, "macOS system settings never offered")
        check(tier("LaunchDaemons/com.gone.daemon.plist", under: sysLib) == .review, "broken background service found")
        check(tier("PrivilegedHelperTools/com.gone.helper", under: sysLib) == .review, "unused privileged helper found")
        check(tier("PrivilegedHelperTools/com.started.helper", under: sysLib) == nil, "helper still started by a service is kept")
        check(tier("pub.ext-1.0.0", under: vsx) == .safe && tier("pub.old-0.1.0", under: vsx) == .safe, "dev: unused extension versions found")
        check(tier("pub.ext-2.0.0", under: vsx) == nil, "dev: the extension version in use is kept")
        check(tier(".cursor/extensions", under: base) == .review, "dev: extensions of an uninstalled editor need review")
        check(tier("ccc", under: ws) == .safe && tier("bbb", under: ws) == nil, "dev: state of a deleted project is safe, live one kept")
        check(tier("aaa", under: ws) == .review, "dev: project whose parent is gone too needs review (offline drive?)")
        check(tier("Application Support/Code/CachedData") == .safe || tier("Application Support/Code/CachedData/oldbuild") == .safe,
              "dev: old compiled-code cache offered")
        check(tier("Application Support/Code/CachedData/newbuild") == nil, "dev: current build cache not offered alone")
        check(tier("Caches/JetBrains/PyCharm2023.1") == .safe, "dev: old IDE caches safe (\(String(describing: cand("Caches/JetBrains/PyCharm2023.1")?.reason)))")
        check(tier("Logs/JetBrains/PyCharm2023.1") == .safe, "dev: old IDE logs safe (\(String(describing: cand("Logs/JetBrains/PyCharm2023.1")?.reason)))")
        check(tier("Application Support/JetBrains/PyCharm2023.1") == .review, "dev: old IDE settings need review")
        check(tier("Application Support/JetBrains/PyCharm2024.2") == nil, "dev: current IDE settings kept")
        check(tier("Caches/JetBrains/PyCharm2024.2") == .review, "dev: current IDE caches need review (re-indexing)")
        check(tier(".npm/_cacache", under: base) == .safe, "dev: npm cache found")
        check(tier(".gradle/wrapper/dists/gradle-7.6-bin", under: base) == .safe && tier(".gradle/wrapper/dists/gradle-8.7-bin", under: base) == nil,
              "dev: only older Gradle versions offered")
        check(tier(".cache/huggingface", under: base) == .review, "dev: model caches need review")
        check(tier("core.4242", under: coresDir) == .review, "dev: core dumps found")
        check(!r.candidates.contains { $0.url.path.contains("/.ssh") }, "dev: ssh keys never scanned")
        check(cand("Caches/pip")?.area == .developer && tier("Caches/pip") == .safe && tier("Caches/Homebrew") == .safe
              && tier("Caches/com.apple.dt.Xcode") == .safe, "dev: pip, Homebrew and Xcode caches offered as developer caches")
        check(tier("Containers/com.docker.docker/Data/vms/0/data/Docker.raw") == .blocked
              && cand("Containers/com.docker.docker/Data/vms/0/data/Docker.raw")?.reason.contains("prune") == true,
              "dev: Docker disk is shown but left alone, pointing to Docker's own cleanup")
        check(tier("iTunes/iPhone Software Updates/iPhone_old.ipsw") == .safe
              && tier("Group Containers/K36BKF7T3D.group.com.apple.configurator/Library/Caches/Firmware/iPad_old.ipsw") == .safe,
              "firmware: Finder and Configurator .ipsw files are safe")
        check(tier("iTunes/iPhone Software Updates/notes.txt") == nil, "firmware: only .ipsw files")
        check(tier("a.iso.crdownload", under: dl) == .safe && tier("c.dmg.download", under: dl) == .safe
              && tier("e.crdownload", under: desk) == .safe && tier("h.crdownload", under: dl2) == .safe,
              "downloads: old unfinished downloads are safe (Downloads, Safari bundle, Desktop, browser folder)")
        check(tier("b.zip.part", under: dl) == .blocked, "downloads: a recently changed download is left alone")
        check(tier("sub/d.opdownload", under: dl) == .blocked, "downloads: an open download is left alone")
        check(tier("Deep/f.crdownload", under: desk) == nil && tier("Documents/g.part", under: base) == nil,
              "downloads: only download folders are searched")
        check(cand("Movies/big.mov", under: base)?.tier == .review && cand("Movies/big.mov", under: base)?.reason.contains("Last opened") == true,
              "large: big file needs review and shows when it was last opened")
        check(tier("com.gone.app/com.apple.metal", under: metal) == .safe
              && tier("com.apple.WebKit.GPU+com.gone.web/com.apple.WebKit.GPU/com.apple.metalfe", under: metal) == .safe,
              "metal: shader caches of apps not running are safe (app folder and WebKit GPU folder)")
        check(tier("com.running.app/com.apple.gpuarchiver", under: metal) == .blocked, "metal: cache of a running app is left alone")
        check(tier("com.apple.metal", under: metal) == .blocked, "metal: a cache with open files is left alone")
        check(tier("com.apple.gpuarchiver", under: metal) == .review, "metal: shared macOS caches need review")
        check(tier("com.tiny.app/com.apple.metal", under: metal) == nil && tier("com.gone.app/state.db", under: metal) == nil
              && tier("com.gone.app", under: metal) == nil, "metal: only Metal folders of 5 MB or more are listed")
        check(tier("Movies/small.mov", under: base) == nil, "large: files under the size setting are not listed")
        check(tier("bigpart.mov.crdownload", under: dl) == .safe && !r.candidates.contains { $0.area == .largeFiles && $0.url.lastPathComponent == "bigpart.mov.crdownload" },
              "large: unfinished downloads are listed once, as downloads")
        let largeSkipped = ["Music/Music/Media/song.m4a", "VMs/disk.vmdk", ".hidden/big.bin", "Applications/Big.app/Contents/big.bin",
                            "Pictures/Photos Library.photoslibrary/originals/big.heic", "Library/Big.bin", "LinkDir/huge.bin"]
        check(largeSkipped.allSatisfy { tier($0, under: base) == nil }, "large: skips Library, apps, media libraries, VMs, hidden folders, links")

        // --- cleaner safeguards
        let adminRoots = ["Caches", "Logs", "Application Support", "Preferences", "LaunchAgents", "LaunchDaemons",
                          "PrivilegedHelperTools"].map { sysLib.appendingPathComponent($0) }
        let cleaner = Cleaner(library: lib, systemRoots: [sysCaches, sysLogs, coresDir], trasher: DirTrasher(dir: trash),
                              historyDir: base.appendingPathComponent("History"), adminRoots: adminRoots,
                              adminRunner: ShellRunner(), trashDir: trash, metalRoot: metal)
        let forged = [
            Candidate(url: base.appendingPathComponent("Outside/precious.txt"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("Keychains/login.keychain-db"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("Preferences/loginwindow.plist"), area: .leftoverSettings, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("Caches"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("Caches/../Keychains"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("Caches/evil/precious.txt"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: base.appendingPathComponent(".ssh/id_ed25519"), area: .developer, tier: .safe, reason: ""),
            Candidate(url: base.appendingPathComponent(".npm"), area: .developer, tier: .safe, reason: ""),
            Candidate(url: vsx.appendingPathComponent("pub.ext-2.0.0"), area: .appCaches, tier: .safe, reason: ""),
            // new areas: only their exact locations
            Candidate(url: metal.appendingPathComponent("com.gone.app"), area: .metalCaches, tier: .safe, reason: ""),
            Candidate(url: metal.appendingPathComponent("com.gone.app/state.db"), area: .metalCaches, tier: .safe, reason: ""),
            Candidate(url: metal, area: .metalCaches, tier: .safe, reason: ""),
            Candidate(url: metal.appendingPathComponent("com.running.app/com.apple.gpuarchiver"), area: .metalCaches, tier: .safe, reason: "",
                      owner: "com.running.app"),
            Candidate(url: metal.appendingPathComponent("com.apple.metal"), area: .metalCaches, tier: .safe, reason: ""),
            Candidate(url: metal.appendingPathComponent("com.tiny.app/com.apple.metal"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: base.appendingPathComponent("Movies/com.apple.metal"), area: .metalCaches, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("Containers/com.docker.docker/Data/vms/0/data/Docker.raw"), area: .developer, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("iTunes/iPhone Software Updates/notes.txt"), area: .firmware, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("iTunes/iPhone Software Updates"), area: .firmware, tier: .safe, reason: ""),
            Candidate(url: lib.appendingPathComponent("iTunes/iPhone Software Updates/iPhone_old.ipsw"), area: .appCaches, tier: .safe, reason: ""),
            Candidate(url: dl.appendingPathComponent("b.zip.part"), area: .partialDownloads, tier: .safe, reason: ""),
            Candidate(url: dl.appendingPathComponent("sub/d.opdownload"), area: .partialDownloads, tier: .safe, reason: ""),
            Candidate(url: base.appendingPathComponent("Documents/g.part"), area: .partialDownloads, tier: .safe, reason: ""),
            Candidate(url: desk.appendingPathComponent("Deep/f.crdownload"), area: .partialDownloads, tier: .safe, reason: ""),
            Candidate(url: base.appendingPathComponent("Movies/small.mov"), area: .partialDownloads, tier: .safe, reason: ""),
            Candidate(url: base.appendingPathComponent("Music/Music/Media/song.m4a"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: base.appendingPathComponent("VMs/disk.vmdk"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: base.appendingPathComponent(".hidden/big.bin"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: base.appendingPathComponent("Applications/Big.app/Contents/big.bin"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: lib.appendingPathComponent("Big.bin"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: base.appendingPathComponent("LinkDir/huge.bin"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: base.appendingPathComponent("Movies"), area: .largeFiles, tier: .review, reason: ""),
            Candidate(url: base.appendingPathComponent("Movies/small.mov"), area: .appCaches, tier: .safe, reason: ""),
        ]
        idx.addRunning(id: "com.later.app", names: ["Later"], system: false)   // started after the scan
        // treat the fake system leftovers as root-owned so they take the administrator path
        let asAdmin = r.candidates.map { c -> Candidate in
            var c = c
            if c.url.path.hasPrefix(sysLib.path + "/") { c.admin = true }
            return c
        }
        let forgedAdmin = [
            Candidate(url: sysLib.appendingPathComponent("Application Support/Apple"), area: .systemLeftovers, tier: .safe, reason: "", admin: true),
            Candidate(url: base.appendingPathComponent("Outside/precious.txt"), area: .systemLeftovers, tier: .safe, reason: "", admin: true),
        ]
        let rep = cleaner.clean(asAdmin + forged + forgedAdmin, index: idx, open: open)
        check(!exists("Application Support/GoneSysVendor", under: sysLib) && !exists("Preferences/com.gone.sysapp.plist", under: sysLib),
              "administrator path moves system-wide leftovers")
        check(exists("Application Support/Apple/keep.bin", under: sysLib), "administrator path refuses macOS system data")
        check(exists("Outside/precious.txt", under: base), "administrator path refuses paths outside /Library")
        check(exists("PrivilegedHelperTools/com.started.helper", under: sysLib), "administrator path leaves unlisted items")
        check(exists("Outside/precious.txt", under: base), "refuses a path outside the Library")
        check(exists("Keychains/login.keychain-db"), "refuses folders outside the cleanable areas")
        check(exists("Preferences/loginwindow.plist"), "refuses macOS settings even if asked")
        check(exists("Caches"), "refuses a whole area folder")
        check(exists("Caches/com.running.app"), "never moves a blocked item")
        check(exists("Application Support/Busy App/Cache/open.db"), "never moves an item with open files")
        check(exists("Caches/com.later.app"), "re-checks running apps at clean time")
        check(rep.skipped.contains { $0.why.contains("running now") }, "reports the app that started since the scan")
        check(!exists("Caches/com.gone.app"), "moves a safe item")
        check(!exists("Caches/evil") && exists("Outside/precious.txt", under: base), "moves the link itself, not its target")
        check(!exists("Application Support/Installed App/versions/1.0.0") && exists("Application Support/Installed App/versions/2.0.0"),
              "moves only the old version")
        check(cleaner.canRestore, "keeps a restore log")
        check(!exists(".npm/_cacache", under: base) && !exists("pub.ext-1.0.0", under: vsx) && !exists("ccc", under: ws),
              "dev: developer leftovers move")
        check(exists(".ssh/id_ed25519", under: base), "dev: refuses folders outside the developer allowlist")
        check(exists(".npm", under: base), "dev: refuses a whole tool folder")
        check(exists("pub.ext-2.0.0", under: vsx), "dev: refuses developer folders for other areas")
        check(!exists("core.4242", under: coresDir), "dev: core dump moves")
        check(!exists("Caches/pip") && !exists("Caches/Homebrew") && !exists("Caches/com.apple.dt.Xcode"), "dev: pip, Homebrew and Xcode caches move")
        check(exists("Containers/com.docker.docker/Data/vms/0/data/Docker.raw"), "dev: never moves Docker's disk, even if asked")
        check(!exists("iTunes/iPhone Software Updates/iPhone_old.ipsw")
              && !exists("Group Containers/K36BKF7T3D.group.com.apple.configurator/Library/Caches/Firmware/iPad_old.ipsw"), "firmware: .ipsw files move")
        check(exists("iTunes/iPhone Software Updates/notes.txt"),
              "firmware: refuses other files in the firmware folders")
        check(exists("iTunes/iPhone Software Updates") && rep.skipped.contains { $0.path.hasSuffix("iPhone Software Updates") },
              "firmware: refuses the folder itself")
        check(!exists("a.iso.crdownload", under: dl) && !exists("c.dmg.download", under: dl) && !exists("e.crdownload", under: desk)
              && !exists("h.crdownload", under: dl2), "downloads: old unfinished downloads move")
        check(exists("b.zip.part", under: dl) && exists("sub/d.opdownload", under: dl), "downloads: refuses recent or open downloads even if asked")
        check(exists("Documents/g.part", under: base) && exists("Deep/f.crdownload", under: desk) && exists("Movies/small.mov", under: base),
              "downloads: refuses files outside the download folders or not unfinished downloads")
        check(largeSkipped.allSatisfy { exists($0, under: base) } && rep.skipped.contains { $0.path.hasSuffix("LinkDir/huge.bin") && $0.why.contains("link") },
              "large: refuses skipped folders, VMs, hidden folders and links even if asked")
        check(exists("Movies", under: base), "large: refuses a folder")
        check(!exists("Movies/big.mov", under: base), "large: moves a ticked large file")
        check(!exists("com.gone.app/com.apple.metal", under: metal)
              && !exists("com.apple.WebKit.GPU+com.gone.web/com.apple.WebKit.GPU/com.apple.metalfe", under: metal), "metal: shader caches move")
        check(exists("com.gone.app/state.db", under: metal) && exists("com.gone.app", under: metal) && exists("com.tiny.app/com.apple.metal", under: metal),
              "metal: refuses app folders, other files and other areas in the cache folder")
        check(exists("com.running.app/com.apple.gpuarchiver", under: metal) && exists("com.apple.metal/blob", under: metal),
              "metal: refuses running or open caches even if asked")

        // --- space recovered: right after the clean everything waits in the (fake) Trash
        let hist = base.appendingPathComponent("History")
        let st1 = RecoveredStats.load(from: hist)
        check(st1.inTrash == rep.bytes && st1.freed == 0 && st1.items == rep.done.count, "recovered: cleaned space counts as in the Trash")
        check(st1.categories.contains { $0.area == .appCaches } && st1.categories.contains { $0.area == .systemLeftovers },
              "recovered: grouped by category")
        check(st1.recovered == 0, "recovered: nothing counts while it is still in the Trash")
        check(RecoveredStats.load(from: base.appendingPathComponent("NoHistory")).recovered == 0, "recovered: a first run starts at zero")

        // --- Trash states outside the app: Finder's Put Back, emptying, a cache the app rebuilt
        do {
            let pbTrash = base.appendingPathComponent("PBTrash"), pbHist = base.appendingPathComponent("PBHistory")
            let pc = Cleaner(library: lib, systemRoots: [], trasher: DirTrasher(dir: pbTrash), historyDir: pbHist)
            let files = ["putback", "emptied", "rebuilt"].map { mk("Caches/pb-\($0)/blob", data: Data(repeating: 3, count: 8192)).deletingLastPathComponent() }
            let cands = files.map { Candidate(url: $0, area: .appCaches, tier: .safe, reason: "", size: 10_000) }
            _ = pc.clean(cands, index: AppIndex(), open: PathSet([]))
            let s0 = RecoveredStats.load(from: pbHist)
            check(s0.inTrash == 30_000 && s0.freed == 0, "trash states: just cleaned, all waiting in the Trash")
            let landed = (try? fm.contentsOfDirectory(atPath: pbTrash.path)) ?? []
            func inTrash(_ key: String) -> URL? { landed.first { $0.hasSuffix(key) }.map { pbTrash.appendingPathComponent($0) } }
            if let a = inTrash("pb-putback") { try? fm.moveItem(at: a, to: files[0]) }                 // Finder's Put Back
            if let b = inTrash("pb-emptied") { try? fm.removeItem(at: b) }                             // emptied
            if let c = inTrash("pb-rebuilt") { try? fm.removeItem(at: c); mk("Caches/pb-rebuilt/blob") } // emptied, then rebuilt
            let s1 = RecoveredStats.load(from: pbHist)
            check(s1.restored == 10_000 && s1.freed == 20_000 && s1.inTrash == 0,
                  "trash states: Put Back counts as restored, emptied and rebuilt count as freed (\(s1.restored)/\(s1.freed)/\(s1.inTrash))")
        }

        // --- restore
        let res = cleaner.restoreLast()
        check(res.done.count == rep.done.count && res.skipped.isEmpty, "restores every moved item (\(res.done.count))")
        check(exists("Caches/com.gone.app") && exists("Application Support/Installed App/versions/1.0.0"), "items are back in place")
        check(!cleaner.canRestore, "a restored log is not reused")
        let st2 = RecoveredStats.load(from: hist)
        check(st2.recovered == 0 && st2.freed == 0 && st2.restored == rep.bytes && st2.sessions.first?.state == .restored,
              "recovered: restored items are not counted")

        // --- logs written before categories were kept, then emptied
        let legacy = HistorySession(date: Date(timeIntervalSince1970: 1_800_000_000), items: [
            HistoryItem(original: FS.library.path + "/Caches/com.gone.legacy", trashed: "/nonexistent/a", size: 1000),
            HistoryItem(original: FS.library.path + "/Caches/com.apple.legacy", trashed: "/nonexistent/b", size: 300),
            HistoryItem(original: FS.library.path + "/Application Support/Some App/Cache", trashed: "/nonexistent/c", size: 50),
            HistoryItem(original: FS.library.path + "/Application Support/Some App/versions/1.0.0", trashed: "/nonexistent/d", size: 20),
            HistoryItem(original: FS.library.path + "/Preferences/com.gone.legacy.plist", trashed: "/nonexistent/e", size: 4),
            HistoryItem(original: "/Library/LaunchDaemons/com.gone.legacy.plist", trashed: "/nonexistent/f", size: 4, admin: true),
        ])
        if let data = try? Cleaner.encoder.encode(legacy) {
            try? data.write(to: hist.appendingPathComponent("2027-01-15T08-00-00.emptied.json"))
        }
        let st3 = RecoveredStats.load(from: hist)
        func cat(_ a: ScanArea) -> Int64 { st3.categories.first { $0.area == a }?.freed ?? -1 }
        check(st3.freed == 1378 && st3.inTrash == 0, "recovered: an emptied cleanup counts as freed")
        check(cat(.appCaches) == 1050 && cat(.systemCaches) == 300 && cat(.oldVersions) == 20
              && cat(.leftoverSettings) == 4 && cat(.systemLeftovers) == 4, "recovered: categories inferred for old logs")
        check(st3.categories.reduce(Int64(0)) { $0 + $1.recovered } == st3.recovered && st3.recovered == 1378,
              "recovered: categories add up to the headline")
        // the same cache cleaned three times: counted once at its largest, but every time in the total
        let again = base.appendingPathComponent("AgainHistory")
        try? fm.createDirectory(at: again, withIntermediateDirectories: true)
        for (i, size) in [700, 900, 400].enumerated() {
            let one = HistorySession(date: Date(timeIntervalSince1970: 1_800_000_000 + Double(i) * 86_400), items: [
                HistoryItem(original: FS.library.path + "/Caches/com.gone.legacy", trashed: "/nonexistent/x\(i)", size: Int64(size), area: "appCaches")])
            if let data = try? Cleaner.encoder.encode(one) { try? data.write(to: again.appendingPathComponent("s\(i).json")) }
        }
        let rep3 = RecoveredStats.load(from: again)
        check(rep3.recovered == 900 && rep3.freed == 2000 && rep3.categories.first?.items == 1, "recovered: a rebuilt cache counts once, at its largest")
        let reset = RecoveredStats.load(from: again, since: Date(timeIntervalSince1970: 1_800_000_000 + 86_400))
        check(reset.recovered == 400 && reset.freed == 400 && reset.sessions.count == 1, "recovered: Reset Counter leaves out earlier cleanups")
        check((try? fm.contentsOfDirectory(atPath: again.path))?.count == 3, "recovered: Reset Counter keeps the logs")
        check(st3.sessions.first?.state == .freed && st3.sessions.first?.admin == 1, "recovered: newest cleanup first, system-wide counted")

        check(exists("Application Support/GoneSysVendor", under: sysLib) && exists("Preferences/com.gone.sysapp.plist", under: sysLib),
              "administrator items are put back too")

        // --- root script quoting: hostile names survive the shell
        let weird = ["it's a \"test\" $HOME `id`", "semi;colon & pipe|", "back\\slash *glob?", "  spaces  "]
        let qdir = base.appendingPathComponent("Quote")
        var pairs: [(from: String, to: String)] = []
        for (i, n) in weird.enumerated() {
            let src = mk(n, under: qdir)
            pairs.append((from: src.path, to: qdir.appendingPathComponent("moved-\(i)/" + n).path))
        }
        mk("taken", under: qdir); mk("moved-x/taken", under: qdir)
        pairs.append((from: qdir.appendingPathComponent("taken").path, to: qdir.appendingPathComponent("moved-x/taken").path))
        pairs.append((from: qdir.appendingPathComponent("missing").path, to: qdir.appendingPathComponent("moved-y/missing").path))
        let out = ShellRunner().run(AdminScript.move(pairs), prompt: "")
        let st = AdminScript.parse(out.output ?? "")
        check(weird.indices.allSatisfy { st[pairs[$0].from] == "ok" && fm.fileExists(atPath: pairs[$0].to) }, "hostile file names move intact")
        check(st[pairs[weird.count].from] == "exists" && exists("taken", under: qdir), "never overwrites an existing destination")
        check(st[pairs[weird.count + 1].from] == "gone", "reports items that vanished")
        check(!fm.fileExists(atPath: NSHomeDirectory() + "/id") , "no command injection")

        // --- cancelled password prompt moves nothing
        let victim = mk("Preferences/com.gone.cancel.plist", under: sysLib)
        let cancelCleaner = Cleaner(library: lib, systemRoots: [], trasher: DirTrasher(dir: trash),
                                    historyDir: base.appendingPathComponent("History2"), adminRoots: adminRoots,
                                    adminRunner: CancelRunner(), trashDir: trash)
        let cr = cancelCleaner.clean([Candidate(url: victim, area: .systemLeftovers, tier: .safe, reason: "", admin: true)], index: idx, open: open)
        check(fm.fileExists(atPath: victim.path) && cr.skipped.first?.why.contains("cancelled") == true, "cancelled prompt moves nothing")

        // --- Uninstall panel: apps, related files, safeguards
        do {
            let apps = base.appendingPathComponent("Applications")
            func makeApp(_ rel: String, id: String, name: String) -> URL {
                let u = apps.appendingPathComponent(rel)
                try? fm.createDirectory(at: u.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
                (["CFBundleIdentifier": id, "CFBundleName": name, "CFBundleExecutable": name, "CFBundleShortVersionString": "1.0"] as NSDictionary)
                    .write(to: u.appendingPathComponent("Contents/Info.plist"), atomically: true)
                fm.createFile(atPath: u.appendingPathComponent("Contents/MacOS/\(name)").path, contents: Data(repeating: 1, count: 2048))
                return u
            }
            let testApp = makeApp("TestApp.app", id: "com.test.app", name: "TestApp")
            _ = makeApp("Vendor Suite/Suite.app", id: "com.vendor.suite", name: "Suite")
            _ = makeApp("Vendor Suite/Uninstall Suite.app", id: "com.vendor.suite.uninstaller", name: "Uninstall Suite")
            _ = makeApp("Fake Apple.app", id: "com.apple.fake", name: "Fake Apple")
            for p in ["Caches/com.test.app/c", "Caches/com.test.app.helper/c", "Preferences/com.test.app.plist",
                      "Preferences/ByHost/com.test.app.0A1B2C3D-0000-1111-2222-333344445555.plist", "Containers/com.test.app/Data/x",
                      "Containers/com.other.app/Data/x", "Group Containers/ABCDE12345.com.test.app/x",
                      "Application Support/TestApp/data.db", "Saved Application State/com.test.app.savedState/w"] { mk(p) }
            let agent = lib.appendingPathComponent("LaunchAgents/com.vendor.updater.plist")
            (["Label": "com.vendor.updater", "ProgramArguments": [testApp.appendingPathComponent("Contents/MacOS/TestApp").path, "--update"]] as NSDictionary)
                .write(to: agent, atomically: true)
            mk("PrivilegedHelperTools/com.test.app.helper", under: sysLib)
            (["Label": "com.test.app.helper", "Program": sysLib.appendingPathComponent("PrivilegedHelperTools/com.test.app.helper").path] as NSDictionary)
                .write(to: sysLib.appendingPathComponent("LaunchDaemons/com.test.app.helper.plist"), atomically: true)
            mk("Preferences/com.test.app.plist", under: sysLib)

            let finder = AppFinder(home: base, systemLibrary: sysLib, appRoots: [apps])
            let listed = finder.installedApps()
            check(listed.contains { $0.bundleID == "com.test.app" } && listed.contains { $0.bundleID == "com.vendor.suite" },
                  "uninstall: apps listed, vendor folders included")
            check(!listed.contains { $0.bundleID == "com.apple.fake" }, "uninstall: Apple's apps are never listed")
            if let suite = listed.first(where: { $0.bundleID == "com.vendor.suite" }) {
                check(finder.ownUninstaller(for: suite)?.lastPathComponent == "Uninstall Suite.app", "uninstall: vendor's own uninstaller found")
            }
            guard let app = InstalledApp(url: testApp) else { throw NSError(domain: "selftest", code: 1) }
            let others = AppIndex()
            let items = finder.related(to: app, others: others, running: false)
            func t(_ u: URL) -> Tier? { items.first { $0.url.path == u.path }?.tier }
            check(t(testApp) == .safe, "uninstall: the app bundle is listed")
            check(t(lib.appendingPathComponent("Caches/com.test.app")) == .safe && t(lib.appendingPathComponent("Caches/com.test.app.helper")) == .safe,
                  "uninstall: caches matched by app id, helpers included")
            check(t(lib.appendingPathComponent("Containers/com.test.app")) == .safe, "uninstall: sandbox container found")
            check(t(lib.appendingPathComponent("Containers/com.other.app")) == nil, "uninstall: other apps' containers untouched")
            check(t(lib.appendingPathComponent("Preferences/ByHost/com.test.app.0A1B2C3D-0000-1111-2222-333344445555.plist")) == .safe,
                  "uninstall: per-Mac settings found")
            check(t(lib.appendingPathComponent("Group Containers/ABCDE12345.com.test.app")) == .review, "uninstall: shared group container needs review")
            check(t(lib.appendingPathComponent("Application Support/TestApp")) == .review, "uninstall: name match needs review")
            check(t(agent) == .safe, "uninstall: login item running a program inside the app found")
            check(t(sysLib.appendingPathComponent("LaunchDaemons/com.test.app.helper.plist")) == .safe
                  && t(sysLib.appendingPathComponent("PrivilegedHelperTools/com.test.app.helper")) == .safe, "uninstall: service and its helper found")
            let shared = AppIndex()
            shared.addApp(id: "com.test.pro", names: ["TestApp"], system: false)
            check(!finder.related(to: app, others: shared, running: false).contains { $0.url.lastPathComponent == "TestApp" && $0.url.path.contains("Application Support") },
                  "uninstall: folder another installed app uses is left out")
            check(finder.related(to: app, others: others, running: true).allSatisfy { $0.tier == .blocked }, "uninstall: everything left alone while the app runs")

            let uc = Cleaner(library: lib, systemRoots: [], trasher: DirTrasher(dir: trash), historyDir: base.appendingPathComponent("History3"),
                             adminRoots: ["Caches", "Logs", "Application Support", "Preferences", "LaunchAgents", "LaunchDaemons",
                                          "PrivilegedHelperTools"].map { sysLib.appendingPathComponent($0) },
                             adminRunner: ShellRunner(), trashDir: trash, appRoots: [apps])
            let forgedApp = [
                Candidate(url: lib.appendingPathComponent("Containers/com.other.app"), area: .appRemoval, tier: .safe, reason: "", owner: "com.test.app"),
                Candidate(url: apps.appendingPathComponent("Fake Apple.app"), area: .appRemoval, tier: .safe, reason: "", owner: "com.apple.fake"),
                Candidate(url: base.appendingPathComponent(".ssh"), area: .appRemoval, tier: .safe, reason: "", owner: "com.test.app"),
                Candidate(url: lib.appendingPathComponent("Keychains/login.keychain-db"), area: .appRemoval, tier: .safe, reason: "", owner: "com.test.app"),
            ]
            let busyIdx = AppIndex()
            busyIdx.addRunning(id: "com.test.app", names: ["TestApp"], system: false)
            _ = uc.clean(items, index: busyIdx, open: PathSet([]))
            check(fm.fileExists(atPath: testApp.path) && exists("Caches/com.test.app"), "uninstall: nothing moves while the app runs")
            let ur = uc.clean(items + forgedApp, index: AppIndex(), open: PathSet([]))
            check(!fm.fileExists(atPath: testApp.path) && !exists("Containers/com.test.app") && !exists("Caches/com.test.app"),
                  "uninstall: app and its data move to the Trash")
            check(exists("Containers/com.other.app") && fm.fileExists(atPath: apps.appendingPathComponent("Fake Apple.app").path)
                  && exists(".ssh", under: base) && exists("Keychains/login.keychain-db"), "uninstall: refuses other apps' data, Apple apps, keys")
            check(ur.skipped.count >= forgedApp.count, "uninstall: refusals reported")
            let back = uc.restoreLast()
            check(fm.fileExists(atPath: testApp.path) && exists("Containers/com.test.app") && back.skipped.isEmpty, "uninstall: Restore brings the app back")

            // a running app from the same vendor must not block (Google Drive vs Gemini)
            let vendorIdx = AppIndex()
            vendorIdx.addRunning(id: "com.test.drive", names: ["Test Drive"], system: false)
            check(vendorIdx.isRunning("com.test.app") && !vendorIdx.isRunningApp("com.test.app"),
                  "uninstall: running check is exact (a same-vendor app is not this app)")
            let fresh = finder.related(to: app, others: AppIndex(), running: false)
            let vr = uc.clean(fresh, index: vendorIdx, open: PathSet([]), appFirst: testApp, subject: "TestApp")
            check(!fm.fileExists(atPath: testApp.path) && vr.headline.hasPrefix("Uninstalled TestApp"),
                  "uninstall: proceeds while another app of the same vendor runs")
            _ = uc.restoreLast()
            check(fm.fileExists(atPath: testApp.path), "uninstall: restored again")

            // the app bundle cannot move: nothing else may move either
            let histBefore = ((try? fm.contentsOfDirectory(atPath: base.appendingPathComponent("History3").path)) ?? []).count
            let blocked = Candidate(url: apps.appendingPathComponent("Fake Apple.app"), area: .appRemoval, tier: .safe, reason: "", owner: "com.apple.fake")
            let data = fresh.filter { $0.url != testApp }
            let fr = uc.clean([blocked] + data, index: AppIndex(), open: PathSet([]), appFirst: blocked.url, subject: "Fake Apple")
            check(fr.failed && fr.headline == "Fake Apple was not uninstalled", "uninstall: failure is reported as a failure")
            check(exists("Caches/com.test.app") && exists("Containers/com.test.app"), "uninstall: nothing moves when the app itself cannot")
            check(fr.skipped.count == data.count + 1 && fr.skipped.dropFirst().allSatisfy { $0.why.contains("app itself could not be removed") },
                  "uninstall: every item says why it stayed")
            check(((try? fm.contentsOfDirectory(atPath: base.appendingPathComponent("History3").path)) ?? []).count == histBefore,
                  "uninstall: a failed uninstall writes no cleanup log")
            let denied = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError)
            check(Cleaner.explain(denied, Candidate(url: testApp, area: .appRemoval, tier: .safe, reason: "")).contains("App Management"),
                  "uninstall: macOS refusals point to App Management")
        } catch {
            check(false, "uninstall: fixture app readable")
        }

        // --- system items footer: the number offered is the number the next scan lists
        do {
            let fl = base.appendingPathComponent("FooterLibrary")
            mk("Caches/com.gone.cache/x", under: fl); mk("Caches/com.apple.thing/x", under: fl)
            mk("Caches/com.installed.app/x", under: fl); mk("Caches/PlainName/x", under: fl)
            mk("Application Support/GoneFooter/x", under: fl); mk("Application Support/Apple/x", under: fl)
            mk("Application Support/BusyFooter/open.db", under: fl)
            mk("Preferences/com.gone.footer.plist", under: fl); mk("Preferences/com.installed.app.plist", under: fl)
            let dirs = ["Caches", "Application Support", "Preferences"].map { fl.appendingPathComponent($0).path }
            func mode(_ m: Int) { for d in dirs { try? fm.setAttributes([.posixPermissions: m], ofItemAtPath: d) } }
            mode(0o555)   // not writable, like the root-owned folders in /Library
            defer { mode(0o755) }
            let fOpen = PathSet([fl.appendingPathComponent("Application Support/BusyFooter/open.db").path])
            func scan(_ a: Set<ScanArea>) -> ScanResult {
                Scanner(index: idx, open: fOpen, areas: a, library: lib, systemCaches: fl.appendingPathComponent("Caches"), systemLogs: nil,
                        systemLibrary: fl, cores: nil, metalRoot: nil).scan()
            }
            func listed(_ r: ScanResult) -> [Candidate] { r.candidates.filter { $0.area == .systemLeftovers && $0.tier != .blocked } }
            let off = scan([.appLogs]), on = scan([.appLogs, .systemLeftovers])
            check(off.systemItems == 3 && listed(on).count == 3 && listed(on).allSatisfy(\.admin),
                  "footer: counts only removed apps' items, not Apple's, installed apps' or open ones (\(off.systemItems))")
            check(listed(off).isEmpty && on.systemItems == 0, "footer: not listed before, nothing left to offer after")
            let off2 = scan([.systemCaches]), on2 = scan([.systemCaches, .systemLeftovers])
            check(off2.systemItems == listed(on2).count && off2.systemItems == 4 && off2.needsAdmin > 0,
                  "footer: count matches the next scan with System caches ticked too (\(off2.systemItems))")
            check(AppModel.offered(3, scanned: true, areas: [.appCaches]) == 3 && AppModel.offered(3, scanned: false, areas: [.appCaches]) == 0
                  && AppModel.offered(3, scanned: true, areas: [.systemLeftovers]) == 0 && AppModel.offered(0, scanned: true, areas: []) == 0,
                  "footer: shown only after a scan, with the area off and something to include")
        }

        // --- permissions: states from fixed inputs, never from this Mac
        check(Permission.administratorState(groups: [20, 80]) == .allowed && Permission.administratorState(groups: [20]) == .notAllowed
              && Permission.administratorState(groups: nil) == .unknown, "permissions: administrator account from the admin group")
        check(Permission.fullDiskState(openError: 0) == .allowed && Permission.fullDiskState(openError: EPERM) == .notAllowed
              && Permission.fullDiskState(openError: ENOENT) == .unknown && Permission.fullDiskState(openError: EACCES) == .unknown,
              "permissions: Full Disk Access; other errors are not read as a refusal")
        check(Permission.finderState(0) == .allowed && Permission.finderState(-1743) == .notAllowed && Permission.finderState(-1744) == .notAsked
              && Permission.finderState(-600) == .unknown, "permissions: Finder control, including not asked yet and Finder not running")
        check(Permission.openError(mk("probe.txt", under: base).path) == 0 && Permission.openError(base.path + "/missing") == ENOENT,
              "permissions: the disk check only opens a file")
        check(Permission.administrator.advice(.notAllowed)?.contains("name and password") == true
              && Permission.appManagement.label(.unknown) == "Can't be checked", "permissions: wording for other accounts and App Management")
        check(Permission.allCases.filter { $0.settings == nil } == [.administrator], "permissions: each privacy row has a settings pane")

        // --- migration from the old name
        do {
            let nd = MemoryPrefs(), od = MemoryPrefs(["scanAreas": ["appCaches", "developer"]])
            let oldHist = base.appendingPathComponent("Old/LibraryCleaner/History")
            let newHist = base.appendingPathComponent("New/Relinquish/History")
            mk("2026-01-01T00-00-00.json", under: oldHist, data: Data("{}".utf8))
            mk("clash.json", under: oldHist, data: Data("old".utf8))
            mk("clash.json", under: newHist, data: Data("new".utf8))
            Migration.run(defaults: nd, old: od, oldHistory: oldHist, newHistory: newHist)
            check(nd.object(forKey: "scanAreas") as? [String] == ["appCaches", "developer"], "migration: saved areas carried over")
            check(fm.fileExists(atPath: newHist.appendingPathComponent("2026-01-01T00-00-00.json").path), "migration: cleanup logs moved")
            check((try? String(contentsOf: newHist.appendingPathComponent("clash.json"))) == "new"
                  && fm.fileExists(atPath: oldHist.appendingPathComponent("clash.json").path), "migration: never overwrites, keeps the old file")
            nd.set(["oldVersions"], forKey: "scanAreas")
            Migration.run(defaults: nd, old: od, oldHistory: oldHist, newHistory: newHist)
            check(nd.object(forKey: "scanAreas") as? [String] == ["oldVersions"], "migration: runs only once")
        }

        // --- empty trash (fake folder, direct mode)
        mk("leftover.bin", under: trash)
        let bin = TrashBin(dir: trash, useFinder: false)
        check(bin.itemCount() ?? 0 > 0, "fake Trash has items")
        check(bin.empty() == nil && bin.itemCount() == 0, "empties the Trash")

        print(fails == 0 ? "\nall checks passed" : "\n\(fails) checks FAILED")
        return fails == 0 ? 0 : 1
    }
}
