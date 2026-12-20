import AppKit
import CoreServices

/// What macOS lets this app do. Every check is read-only and never makes macOS ask anything.
enum Permission: String, CaseIterable, Identifiable {
    case administrator, fullDisk, appManagement, finder
    var id: String { rawValue }

    enum State: Equatable { case allowed, notAllowed, notAsked, unknown }

    var title: String {
        switch self {
        case .administrator: return "Administrator account"
        case .fullDisk: return "Full Disk Access"
        case .appManagement: return "App Management"
        case .finder: return "Finder control"
        }
    }

    var symbol: String {
        switch self {
        case .administrator: return "person.badge.key.fill"
        case .fullDisk: return "internaldrive.fill"
        case .appManagement: return "square.stack.3d.up.fill"
        case .finder: return "trash.fill"
        }
    }

    var purpose: String {
        switch self {
        case .administrator: return "Needed to move system-wide items in /Library. macOS asks for the password each time you confirm such a move."
        case .fullDisk: return "Lets scans read the folders macOS keeps private, and shows how big the Trash is."
        case .appManagement: return "Needed to uninstall apps."
        case .finder: return "Needed for Empty Trash, which Finder does for Relinquish."
        }
    }

    func label(_ s: State) -> String {
        switch (self, s) {
        case (.administrator, .allowed): return "Yes"
        case (.administrator, .notAllowed): return "No"
        case (_, .allowed): return "Allowed"
        case (_, .notAllowed): return "Not allowed"
        case (_, .notAsked): return "Not asked yet"
        case (_, .unknown): return "Can't be checked"
        }
    }

    /// What the state means for the user, when there is something to add.
    func advice(_ s: State) -> String? {
        switch (self, s) {
        case (.administrator, .notAllowed): return "Your account is not an administrator: an administrator's name and password will be needed."
        case (.fullDisk, .notAllowed): return "Optional. After turning it on, quit and reopen Relinquish."
        case (.appManagement, .unknown): return "macOS has no way for an app to look this up. If uninstalling is blocked, turn Relinquish on there."
        case (.finder, .notAllowed): return "Turn on Finder under Relinquish, or empty the Trash from Finder."
        case (.finder, .notAsked): return "macOS asks the first time you empty the Trash."
        default: return nil
        }
    }

    /// The System Settings pane where the user changes it; none for the account type.
    var settings: URL? {
        let pane: String
        switch self {
        case .administrator: return nil
        case .fullDisk: pane = "Privacy_AllFiles"
        case .appManagement: pane = "Privacy_AppBundles"
        case .finder: pane = "Privacy_Automation"
        }
        return URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)")
    }

    // MARK: State logic (pure, covered by the self-test)

    /// Group 80 is macOS's admin group; nil when the groups could not be read.
    static func administratorState(groups: [Int32]?) -> State {
        guard let g = groups else { return .unknown }
        return g.contains(80) ? .allowed : .notAllowed
    }

    /// From opening a file only Full Disk Access unlocks: 0 = opened, else errno.
    static func fullDiskState(openError: Int32) -> State {
        switch openError {
        case 0: return .allowed
        case EPERM: return .notAllowed   // macOS privacy protection; EACCES would be plain file permissions
        default: return .unknown
        }
    }

    static func finderState(_ status: OSStatus) -> State {
        switch status {
        case noErr: return .allowed
        case OSStatus(errAEEventNotPermitted): return .notAllowed
        case -1744: return .notAsked     // errAEEventWouldRequireUserConsent
        default: return .unknown         // for example Finder is not running
        }
    }

    // MARK: Reading the states

    /// May wait on system services: call off the main thread.
    static func readAll() -> [Permission: State] {
        [.administrator: administratorState(groups: userGroups()),
         .fullDisk: fullDiskState(openError: openError("/Library/Application Support/com.apple.TCC/TCC.db")),
         .appManagement: .unknown,       // no public, side-effect-free way to read it
         .finder: finderState(finderStatus())]
    }

    private static func userGroups() -> [Int32]? {
        var n: Int32 = 256
        var g = [Int32](repeating: 0, count: Int(n))
        guard getgrouplist(NSUserName(), Int32(bitPattern: getgid()), &g, &n) >= 0 else { return nil }
        return Array(g.prefix(Int(n)))
    }

    /// Opens for reading and closes at once; nothing is read.
    static func openError(_ path: String) -> Int32 {
        let fd = open(path, O_RDONLY | O_CLOEXEC)
        if fd < 0 { return errno }
        close(fd)
        return 0
    }

    private static func finderStatus() -> OSStatus {
        var target = AEAddressDesc()
        let id = Array("com.apple.finder".utf8)
        let made = AECreateDesc(typeApplicationBundleID, id, id.count, &target)
        guard made == noErr else { return OSStatus(made) }
        defer { AEDisposeDesc(&target) }
        return AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false)   // false: never ask
    }
}
