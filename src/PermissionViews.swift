import SwiftUI

/// Shown after a scan that left out system-wide leftovers: ticks that area and scans again.
struct SystemFooter: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let n = model.systemItemsOffered
        if n > 0 {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "lock.fill").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(n == 1 ? "1 leftover of a removed app is in /Library" : "\(n) leftovers of removed apps are in /Library")
                        Text("Scans again and ticks nothing. The password is asked only when you confirm a move.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Include \(n) system item\(n == 1 ? "" : "s") (asks for your password)") { model.includeSystemItems() }
                        .disabled(model.busy)
                        .help("Ticks System-wide leftovers and scans again. Items you ticked so far are cleared, as with any scan.")
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
            }
            .background(Color.primary.opacity(0.04))
        }
    }
}

struct PermissionsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Permissions").font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("What macOS lets Relinquish do. Only you can change these, in System Settings.")
                        .font(.callout).foregroundColor(.secondary)
                }
                Card(title: "Moving system items") {
                    VStack(alignment: .leading, spacing: 9) {
                        StepRow(n: 1, text: "Tick **System-wide leftovers** in the sidebar and scan.")
                        StepRow(n: 2, text: "Items that need an administrator show a lock \(Image(systemName: "lock.fill")). Tick the ones you want gone.")
                        StepRow(n: 3, text: "Press **Move to Trash…**, check the list and confirm.")
                        StepRow(n: 4, text: "macOS asks for your password, once for the whole list. Cancel, and no system item moves.")
                    }
                    Text("There is nothing to unlock first: Relinquish never sees your password and keeps no administrator rights. If no locks appear after a scan, it found no system items to move.")
                        .font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Card(title: "On this Mac") {
                    ForEach(Array(Permission.allCases.enumerated()), id: \.element) { i, p in
                        if i > 0 { Divider() }
                        PermissionRow(permission: p, state: model.permissions[p])
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

/// One numbered step.
struct StepRow: View {
    let n: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.white)
                .frame(width: 20, height: 20).background(Circle().fill(Color.accentColor))
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PermissionRow: View {
    let permission: Permission
    let state: Permission.State?   // nil while it is being read

    private var color: Color {
        switch state {
        case .allowed: return Tier.safe.color
        case .notAllowed: return Tier.review.color
        default: return .secondary
        }
    }

    private var symbol: String {
        switch state {
        case .allowed: return "checkmark.circle.fill"
        case .notAllowed: return "minus.circle.fill"
        default: return "questionmark.circle"
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SymbolTile(symbol: permission.symbol, color: .accentColor, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(permission.title).fontWeight(.semibold)
                Text(permission.purpose).font(.callout).foregroundColor(.secondary)
                if let s = state, let a = permission.advice(s) { Text(a).font(.callout) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 6) {
                if let s = state {
                    Label(permission.label(s), systemImage: symbol).foregroundColor(color).font(.callout)
                } else {
                    Text("Checking…").font(.callout).foregroundColor(.secondary)
                }
                if let url = permission.settings {
                    Button("Open Settings…") { NSWorkspace.shared.open(url) }
                        .controlSize(.small)
                        .help("Opens \(permission == .finder ? "Automation" : permission.title) in System Settings → Privacy & Security")
                }
            }
            .fixedSize()
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }
}
