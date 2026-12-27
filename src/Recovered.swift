import Foundation

/// Space recovered since the first run, read back from the cleanup logs.
struct RecoveredStats {
    enum State { case freed, inTrash, restored, partlyRestored }

    struct Session: Identifiable {
        let id: String           // log file name
        let date: Date
        let items: Int
        let freed: Int64
        let inTrash: Int64
        let restored: Int64
        let restoredItems: Int
        let admin: Int
        var state: State {
            if freed + inTrash == 0 { return .restored }
            if restored > 0 { return .partlyRestored }
            return inTrash > 0 ? .inTrash : .freed
        }
    }

    struct Category: Identifiable {
        let area: ScanArea
        var freed: Int64 = 0
        var inTrash: Int64 = 0
        var recovered: Int64 = 0    // share of the headline: each place once, at its largest
        var items = 0               // places counted in it
        var id: String { area.rawValue }
    }

    var sessions: [Session] = []
    var categories: [Category] = []
    var freed: Int64 = 0        // cleaned in total: every cleanup, rebuilt caches again each time
    var recovered: Int64 = 0    // the headline: each place once, at its largest
    var inTrash: Int64 = 0      // not counted yet
    var restored: Int64 = 0
    var items = 0

    /// Freed = the Trash was emptied (by this app, or the item is no longer in the Trash).
    /// In Trash = still there, so the space comes back only when the Trash is emptied.
    /// Recovered counts a place cleaned again and again (a rebuilt cache) once, at its largest.
    /// `since`: leave out cleanups up to that moment (Reset Counter); their logs stay.
    static func load(from dir: URL, since: Date? = nil, fm: FileManager = .default) -> RecoveredStats {
        var out = RecoveredStats()
        var largest: [String: (size: Int64, area: ScanArea)] = [:]
        var cats: [ScanArea: Category] = [:]
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let files = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
        for f in files {
            guard let data = try? Data(contentsOf: f), let s = try? dec.decode(HistorySession.self, from: data) else { continue }
            if let since = since, s.date <= since { continue }
            let name = f.lastPathComponent
            let emptied = name.hasSuffix(".emptied.json")
            let legacyRestored = name.hasSuffix(".restored.json") && !s.items.contains { $0.restored != nil }
            var freed: Int64 = 0, inTrash: Int64 = 0, restored: Int64 = 0, n = 0, admin = 0, back = 0
            for item in s.items {
                if legacyRestored || item.restored == true { restored += item.size; back += 1; continue }
                let stillThere = !emptied && (item.trashed.map { fm.fileExists(atPath: $0) } ?? false)
                // put back with Finder: gone from the Trash, and the very same file is at its old place again
                if !stillThere, let id = item.fileID, fileID(item.original) == id {
                    restored += item.size; back += 1; continue
                }
                let area = item.area.flatMap(ScanArea.init(rawValue:)) ?? RecoveredStats.inferArea(item.original)
                var cat = cats[area] ?? Category(area: area)
                if stillThere { inTrash += item.size; cat.inTrash += item.size } else {
                    freed += item.size
                    cat.freed += item.size
                    if item.size >= largest[item.original]?.size ?? 0 { largest[item.original] = (item.size, area) }
                }
                cats[area] = cat
                n += 1
                if item.admin == true { admin += 1 }
            }
            out.sessions.append(Session(id: name, date: s.date, items: n, freed: freed, inTrash: inTrash, restored: restored, restoredItems: back, admin: admin))
            out.freed += freed
            out.inTrash += inTrash
            out.restored += restored
            out.items += n
        }
        out.sessions.sort { $0.date > $1.date }
        for place in largest.values {
            cats[place.area]?.recovered += place.size
            cats[place.area]?.items += 1
            out.recovered += place.size
        }
        out.categories = cats.values.sorted { $0.recovered > $1.recovered }
        return out
    }

    /// Category for logs written before categories were kept, from the item's original path.
    static func inferArea(_ path: String) -> ScanArea {
        if path.hasPrefix("/Library/") { return .systemLeftovers }
        let lib = FS.library.path + "/"
        guard path.hasPrefix(lib) else { return .leftoverData }
        let rel = path.dropFirst(lib.count).split(separator: "/").map(String.init)
        guard let top = rel.first else { return .leftoverData }
        let name = rel.count > 1 ? rel[1] : ""
        let apple = Rules.applePrefixes.contains { name.lowercased().hasPrefix($0) }
            || Rules.appleNames.contains(Tokens.normalize((name as NSString).deletingPathExtension))
        switch top {
        case "Caches": return apple ? .systemCaches : .appCaches
        case "Logs": return apple || name == "DiagnosticReports" ? .systemLogs : .appLogs
        case "Preferences": return .leftoverSettings
        case "Saved Application State", "HTTPStorages", "WebKit", "Cookies": return .leftoverWeb
        case "LaunchAgents": return .launchAgents
        case "Developer": return .developer
        case "Application Support":
            guard let last = rel.last, rel.count > 2 else { return .leftoverData }
            if Rules.cacheFolderNames.contains(last) { return .appCaches }
            if Rules.logFolderNames.contains(last) { return .appLogs }
            if Version.pure(last) != nil { return .oldVersions }
            return .leftoverData
        default: return .leftoverData
        }
    }
}
