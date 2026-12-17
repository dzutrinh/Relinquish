import Foundation

/// Rules for the areas outside ~/Library's cleanable folders: device firmware, unfinished downloads
/// and large files. Shared by the scanner (where to look) and the cleaner (what it may move).
enum HomeAreas {
    static let areas: Set<ScanArea> = [.firmware, .partialDownloads, .largeFiles]

    // MARK: Firmware

    /// Folders (from home) where Finder, iTunes and Apple Configurator keep downloaded .ipsw files.
    static let firmwareRoots = [
        "Library/iTunes/iPhone Software Updates", "Library/iTunes/iPad Software Updates", "Library/iTunes/iPod Software Updates",
        "Library/Group Containers/K36BKF7T3D.group.com.apple.configurator/Library/Caches/Firmware",
    ]

    // MARK: Unfinished downloads

    /// Extension -> browsers that leave it.
    static let partialExts: [String: String] = [
        "crdownload": "Chrome, Edge or Brave", "download": "Safari", "part": "Firefox", "opdownload": "Opera",
    ]
    /// Unchanged for this long before an unfinished download counts as abandoned.
    static let partialAge: TimeInterval = 86_400

    static func isPartial(_ url: URL) -> Bool { partialExts[url.pathExtension.lowercased()] != nil }

    /// Download folders: ~/Downloads (any depth), ~/Desktop (top level), and the folders browsers are set to
    /// save into, when they lie in the home folder outside ~/Library. (folder, deep)
    static func downloadDirs(home: URL) -> [(url: URL, deep: Bool)] {
        let lib = home.appendingPathComponent("Library")
        var out: [(URL, Bool)] = [(home.appendingPathComponent("Downloads"), true), (home.appendingPathComponent("Desktop"), false)]
        let fm = FileManager.default
        var configured: [String] = []
        // Chromium browsers: <profile>/Preferences is JSON with download.default_directory
        for b in ["Google/Chrome", "Microsoft Edge", "BraveSoftware/Brave-Browser", "Vivaldi", "com.operasoftware.Opera"] {
            let dir = lib.appendingPathComponent("Application Support/\(b)")
            let profiles = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0 == "Default" || $0.hasPrefix("Profile ") }
            for p in profiles + [""] {
                let f = p.isEmpty ? dir.appendingPathComponent("Preferences") : dir.appendingPathComponent("\(p)/Preferences")
                guard let d = try? Data(contentsOf: f), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let dl = j["download"] as? [String: Any], let path = dl["default_directory"] as? String else { continue }
                configured.append(path)
            }
        }
        // Firefox: user_pref("browser.download.dir", "/path");
        let ff = lib.appendingPathComponent("Application Support/Firefox/Profiles")
        for p in (try? fm.contentsOfDirectory(atPath: ff.path)) ?? [] {
            guard let s = try? String(contentsOf: ff.appendingPathComponent("\(p)/prefs.js"), encoding: .utf8) else { continue }
            for line in s.split(separator: "\n") where line.contains("\"browser.download.dir\"") {
                let parts = line.split(separator: "\"")
                if parts.count >= 4 { configured.append(String(parts[3])) }
            }
        }
        for path in configured {
            let u = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
            let comps = u.pathComponents, hc = home.standardizedFileURL.pathComponents
            guard comps.count > hc.count, comps.starts(with: hc), !comps.starts(with: lib.standardizedFileURL.pathComponents),
                  !comps.dropFirst(hc.count).contains(where: { $0.hasPrefix(".") }),
                  !out.contains(where: { $0.0.standardizedFileURL.pathComponents == comps }) else { continue }
            out.append((u, false))
        }
        return out
    }

    /// Newest change to the item or anything inside it (Safari's .download is a folder).
    static func lastChange(_ url: URL) -> Date {
        let key: Set<URLResourceKey> = [.contentModificationDateKey]
        var newest = (try? url.resourceValues(forKeys: key))?.contentModificationDate ?? .distantPast
        if FS.isDirectory(url), let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(key)) {
            for case let f as URL in e {
                if let d = (try? f.resourceValues(forKeys: key))?.contentModificationDate, d > newest { newest = d }
            }
        }
        return newest
    }

    // MARK: Large files

    static let defaultLargeMB = 500
    static let largeChoicesMB = [100, 250, 500, 1000, 2000, 5000]

    /// Home subfolders never searched for large files: settings and app data, apps, media libraries, VMs.
    static let largeSkip: [String] = ["Library", "Applications", "Music/Music", "Music/iTunes", "Movies/TV",
                                      "Parallels", "Virtual Machines.localized", "Virtual Machines", "VirtualBox VMs"]
    /// Virtual machine disks: moving one breaks its VM.
    static let vmExts: Set<String> = ["vmdk", "vdi", "vhd", "vhdx", "qcow2", "qcow", "hdd", "hds", "vmem", "nvram", "utm", "pvm", "vmwarevm"]
    /// Bundles never entered or offered (apps and media/photo libraries).
    static let libraryExts: Set<String> = ["app", "photoslibrary", "musiclibrary", "tvlibrary", "photolibrary", "aplibrary",
                                           "fcpbundle", "logicx", "imovielibrary", "sparsebundle", "dmgpart"]

    /// True when a path (relative to home) is somewhere large files are never taken from.
    static func largeExcluded(_ rel: [String]) -> Bool {
        if rel.contains(where: { $0.hasPrefix(".") }) { return true }
        if largeSkip.contains(where: { rel.starts(with: $0.split(separator: "/").map(String.init)) }) { return true }
        return rel.contains { c in
            let ext = (c as NSString).pathExtension.lowercased()
            return libraryExts.contains(ext) || vmExts.contains(ext)
        }
    }

    /// iCloud/cloud placeholder whose data is not on this Mac.
    static func isDataless(_ path: String) -> Bool {
        var st = stat()
        guard lstat(path, &st) == 0 else { return false }
        return st.st_flags & 0x40000000 != 0   // SF_DATALESS
    }

    static func isRegularFile(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFREG
    }

    // MARK: Metal shader caches

    /// Cache folder names macOS's Metal compiler writes in the user cache folder (/private/var/folders/…/C).
    static let metalNames: Set<String> = ["com.apple.metal", "com.apple.metalfe", "com.apple.gpuarchiver"]
    /// Smaller per-app folders are not listed (hundreds of them, a few hundred KB each).
    static let metalMinBytes: Int64 = 5_000_000

    /// Why a Metal cache item may not be moved, or nil: only <root>/X, <root>/<app>/X or <root>/<app>/<sub>/X.
    static func metalRefusal(_ url: URL, root: URL?) -> String? {
        guard let root = root?.standardizedFileURL else { return "this Mac's cache folder is unknown" }
        let comps = url.pathComponents, rc = root.pathComponents
        guard comps.count > rc.count, comps.starts(with: rc) else { return "it is outside the folders this app cleans" }
        let rel = Array(comps.dropFirst(rc.count))
        guard (1...3).contains(rel.count), metalNames.contains(rel.last!) else { return "it is not a Metal shader cache" }
        if rel.dropLast().contains(where: { $0.hasPrefix(".") || metalNames.contains($0) }) { return "it is not a Metal shader cache" }
        var st = stat()
        guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return "it is not a cache folder" }
        if realParent(url).map({ $0 == real(root) || $0.hasPrefix(real(root) + "/") }) != true { return "the path passes through a link" }
        return nil
    }

    // MARK: Cleaner allowlist

    /// Why an item of these areas may not be moved, or nil when it is in scope (common checks follow).
    static func refusal(_ c: Candidate, url: URL, home: URL, now: Date = Date()) -> String? {
        let comps = url.pathComponents, hc = home.standardizedFileURL.pathComponents
        guard comps.count > hc.count, comps.starts(with: hc) else { return "it is outside the folders this app cleans" }
        let rel = Array(comps.dropFirst(hc.count))
        func inside(_ root: URL) -> Bool { realParent(url).map { $0 == real(root) } ?? false }
        switch c.area {
        case .firmware:
            guard let root = firmwareRoots.map({ home.appendingPathComponent($0).standardizedFileURL })
                    .first(where: { Array(comps.dropLast()) == $0.pathComponents }) else { return "it is outside the folders this app cleans" }
            guard url.pathExtension.lowercased() == "ipsw", isRegularFile(url.path) else { return "it is not a firmware file" }
            if !inside(root) { return "the path passes through a link" }
        case .partialDownloads:
            guard isPartial(url) else { return "it is not an unfinished download" }
            let dirs = downloadDirs(home: home)
            guard let dir = dirs.first(where: { d in
                let dc = d.url.standardizedFileURL.pathComponents
                return comps.starts(with: dc) && (d.deep ? comps.count > dc.count : comps.count == dc.count + 1)
            }) else { return "it is outside the download folders" }
            let dc = dir.url.standardizedFileURL.pathComponents
            if comps.dropFirst(dc.count).dropLast().contains(where: { $0.hasPrefix(".") }) { return "it is in a hidden folder" }
            if let p = realParent(url), !(p == real(dir.url) || p.hasPrefix(real(dir.url) + "/")) { return "the path passes through a link" }
            var st = stat()
            if lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFLNK { return "it is a link" }
            if now.timeIntervalSince(lastChange(url)) < partialAge { return "it changed in the last day; the download may still be running" }
        case .largeFiles:
            if largeExcluded(rel) { return "it is in a folder this app never takes large files from" }
            guard isRegularFile(url.path) else { return "it is not a plain file" }
            if isDataless(url.path) { return "it is not downloaded to this Mac" }
            if let p = realParent(url), !(p == real(home) || p.hasPrefix(real(home) + "/")) { return "the path passes through a link" }
        default:
            return "it is outside the folders this app cleans"
        }
        return nil
    }

    private static func real(_ u: URL) -> String { (u.path as NSString).resolvingSymlinksInPath }
    private static func realParent(_ u: URL) -> String? { (u.deletingLastPathComponent().path as NSString).resolvingSymlinksInPath }
}
