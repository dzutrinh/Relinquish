import SwiftUI

// MARK: - Look

extension Tier {
    var color: Color {
        switch self {
        case .safe: return Color(red: 0.11, green: 0.69, blue: 0.48)
        case .review: return Color(red: 0.92, green: 0.41, blue: 0.20)
        case .blocked: return Color.secondary
        }
    }

    var symbol: String {
        switch self {
        case .safe: return "checkmark.circle.fill"
        case .review: return "eye.circle.fill"
        case .blocked: return "lock.circle.fill"
        }
    }
}

extension ScanArea {
    var symbol: String {
        switch self {
        case .appCaches: return "shippingbox.fill"
        case .systemCaches: return "gearshape.2.fill"
        case .appLogs: return "doc.text.fill"
        case .systemLogs: return "exclamationmark.bubble.fill"
        case .oldVersions: return "clock.arrow.circlepath"
        case .leftoverSettings: return "slider.horizontal.3"
        case .leftoverData: return "folder.fill.badge.questionmark"
        case .leftoverWeb: return "globe"
        case .launchAgents: return "power"
        case .developer: return "hammer.fill"
        case .firmware: return "iphone"
        case .partialDownloads: return "arrow.down.circle.fill"
        case .largeFiles: return "scalemass.fill"
        case .metalCaches: return "cpu.fill"
        case .systemLeftovers: return "lock.shield.fill"
        case .appRemoval: return "xmark.app.fill"
        }
    }

    var color: Color {
        switch self {
        case .appCaches: return .blue
        case .systemCaches: return .indigo
        case .appLogs: return .teal
        case .systemLogs: return .pink
        case .oldVersions: return .purple
        case .leftoverSettings: return .orange
        case .leftoverData: return .brown
        case .leftoverWeb: return .cyan
        case .launchAgents: return .red
        case .developer: return .gray
        case .firmware: return .green
        case .partialDownloads: return .yellow
        case .largeFiles: return Color(red: 0.45, green: 0.35, blue: 0.95)
        case .metalCaches: return Color(red: 0.25, green: 0.55, blue: 0.75)
        case .systemLeftovers: return .mint
        case .appRemoval: return .red
        }
    }
}

/// Square checkbox drawn from symbols so groups can show a mixed state.
struct CheckBox: View {
    let state: CheckState
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: state == .on ? "checkmark.square.fill" : state == .mixed ? "minus.square.fill" : "square")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(disabled ? Color.secondary.opacity(0.4) : state == .off ? .secondary : .accentColor)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// Small rounded tile with an SF Symbol, used for areas.
struct SymbolTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(color.gradient))
    }
}

// MARK: - Window

struct ContentView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 240, ideal: 264, max: 320)
        } detail: {
            Detail(model: model)
        }
        .navigationTitle("Relinquish")
        .navigationSubtitle(model.subtitle)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.restore() } label: { Label("Restore", systemImage: "arrow.uturn.backward.circle") }
                    .labelStyle(.titleAndIcon)
                    .help("Put back the items of the last cleanup")
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(model.busy || !model.canRestore)
                Button { model.scan() } label: { Label("Scan", systemImage: "magnifyingglass") }
                    .labelStyle(.titleAndIcon)
                    .help("Scan the ticked areas (⌘R)")
                    .keyboardShortcut("r")
                    .disabled(model.busy)
            }
        }
        .searchable(text: $model.filter, placement: .toolbar, prompt: "Filter results")
        .sheet(isPresented: $model.confirmClean) { ConfirmView(model: model) }
        .sheet(isPresented: $model.confirmUninstall) { ConfirmView(model: model, uninstall: true) }
        .sheet(item: $model.report) { r in ReportView(report: r) { model.report = nil } }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        // stacked, not inset: the scan areas must not scroll behind the Trash box
        VStack(spacing: 0) {
            List(selection: Binding(get: { model.showUninstall ? "uninstall" : model.showPermissions ? "permissions" : model.showRecovered ? "recovered" : model.focusArea?.rawValue ?? "all" },
                                    set: { tag in
                                        model.showRecovered = tag == "recovered"
                                        model.showUninstall = tag == "uninstall"
                                        model.showPermissions = tag == "permissions"
                                        if model.showUninstall && model.apps.isEmpty { model.loadApps() }
                                        model.focusArea = tag.flatMap(ScanArea.init(rawValue:))
                                    })) {
                Section("Results") {
                    HStack(spacing: 8) {
                        SymbolTile(symbol: "square.grid.2x2.fill", color: .accentColor)
                        Text("All Results")
                        Spacer()
                        if model.scanned { Text(Fmt.bytes(model.totalBytes)).foregroundColor(.secondary).monospacedDigit() }
                    }
                    .tag("all")
                }
                Section("Tools") {
                    HStack(spacing: 8) {
                        SymbolTile(symbol: "xmark.app.fill", color: .red)
                        Text("Uninstall Apps")
                    }
                    .tag("uninstall")
                    HStack(spacing: 8) {
                        SymbolTile(symbol: "hand.raised.fill", color: .blue)
                        Text("Permissions")
                    }
                    .tag("permissions")
                }
                Section("History") {
                    HStack(spacing: 8) {
                        SymbolTile(symbol: "chart.bar.fill", color: Tier.safe.color)
                        Text("Space Recovered")
                        Spacer()
                        if model.stats.recovered > 0 {
                            Text(Fmt.bytes(model.stats.recovered)).foregroundColor(.secondary).monospacedDigit()
                        }
                    }
                    .tag("recovered")
                }
                Section {
                    ForEach(ScanArea.scannable) { a in AreaRow(model: model, area: a).tag(a.rawValue) }
                } header: {
                    HStack {
                        Text("Scan")
                        Spacer()
                        Menu {
                            Button("Tick All") { ScanArea.scannable.forEach { model.toggleArea($0, true) } }
                            Button("Recommended") { model.areas = ScanArea.defaults }
                            Divider()
                            LargeSizeMenu(model: model)
                        } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }
            .listStyle(.sidebar)
            .modifier(SolidForShots())
            TrashCard(model: model).padding(10)
        }
    }
}

struct AreaRow: View {
    @ObservedObject var model: AppModel
    let area: ScanArea

    static func sizeLabel(_ mb: Int) -> String { mb >= 1000 ? "\(mb / 1000) GB" : "\(mb) MB" }

    var body: some View {
        HStack(spacing: 8) {
            CheckBox(state: model.areas.contains(area) ? .on : .off, disabled: model.busy) {
                model.toggleArea(area, !model.areas.contains(area))
            }
            .help(model.areas.contains(area) ? "Included in the next scan" : "Not scanned")
            SymbolTile(symbol: area.symbol, color: model.areas.contains(area) ? area.color : .gray)
            Text(area.title)
                .lineLimit(1)
                .foregroundColor(model.areas.contains(area) ? .primary : .secondary)
            Spacer(minLength: 4)
            let b = model.areaBytes(area)
            if model.scanned && b > 0 { Text(Fmt.bytes(b)).font(.callout).foregroundColor(.secondary).monospacedDigit() }
        }
        .help(area == .largeFiles ? area.detail + " Lists files of \(Self.sizeLabel(model.largeFileMB)) or more (change it in the … menu or by right-clicking)." : area.detail)
        .contextMenu { if area == .largeFiles { LargeSizeMenu(model: model) } }
    }
}

/// Choice of the smallest size the Large files area lists.
struct LargeSizeMenu: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Picker("Large files: at least", selection: $model.largeFileMB) {
            ForEach(HomeAreas.largeChoicesMB, id: \.self) { Text(AreaRow.sizeLabel($0)).tag($0) }
        }
        .disabled(model.busy)
    }
}

struct TrashCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: model.trashCount == 0 ? "trash" : "trash.fill")
                .font(.system(size: 20))
                .foregroundColor(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text("Trash").fontWeight(.semibold)
                Text(trashLine).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Button("Empty…") { model.confirmEmpty = true }
                .controlSize(.small)
                .disabled(model.busy || model.trashCount == 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
        .alert("Empty the Trash?", isPresented: $model.confirmEmpty) {
            Button("Empty Trash", role: .destructive) { model.emptyTrash() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes \(trashLine.lowercased()). It cannot be undone, and Restore Last Cleanup stops working.")
        }
    }

    private var trashLine: String {
        switch (model.trashCount, model.trashSize) {
        case let (n?, s?): return n == 0 ? "Empty" : "\(n) items, \(Fmt.bytes(s))"
        case let (n?, nil): return n == 0 ? "Empty" : "\(n) items"
        default: return "Everything in the Trash"
        }
    }
}

// MARK: - Detail

struct Detail: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.scanning && model.scanned { GradientProgress(value: model.progress, height: 4).padding(.horizontal, 2) }
            if let b = model.banner { Banner(model: model, report: b) }
            if model.showUninstall {
                UninstallView(model: model)
            } else if model.showPermissions {
                PermissionsView(model: model)
                    .onAppear { model.refreshPermissions() }
            } else if model.showRecovered {
                RecoveredView(model: model)
                    .onAppear { model.refreshStats(); model.refreshTrash() }
            } else if !model.scanned {
                if model.busy { Working(model: model) } else { Welcome(model: model) }
            } else if model.candidates.isEmpty {
                AllClean(model: model)
                SystemFooter(model: model)
            } else {
                Summary(model: model)
                Divider()
                Results(model: model)
                SystemFooter(model: model)
            }
        }
        .frame(minWidth: 600)
    }
}

struct Welcome: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "sparkles")
                .font(.system(size: 54, weight: .medium))
                .foregroundStyle(LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
            VStack(spacing: 8) {
                Text("Let go of what your Mac no longer needs").font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Tick what to scan on the left. Nothing changes until you pick items and move them to the Trash.")
                    .foregroundColor(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            }
            VStack(alignment: .leading, spacing: 12) {
                Promise(symbol: "checkmark.shield.fill", color: .green, text: "Never offers macOS, Mail, Keychains or iCloud data")
                Promise(symbol: "lock.fill", color: .orange, text: "Leaves alone anything a running app is using")
                Promise(symbol: "arrow.uturn.backward.circle.fill", color: .blue, text: "Moves to the Trash, so every cleanup can be undone")
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.05)))
            Button { model.scan() } label: {
                Label("Scan \(model.areas.count) Areas", systemImage: "magnifyingglass").frame(minWidth: 180)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.areas.isEmpty)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Promise: View {
    let symbol: String
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundColor(color).font(.system(size: 17)).frame(width: 22)
            Text(text)
        }
    }
}

struct Working: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            Text("Scanning your Mac").font(.system(size: 22, weight: .bold, design: .rounded))
            GradientProgress(value: model.progress, height: 14).frame(maxWidth: 460)
            HStack {
                Text(model.status).foregroundColor(.secondary)
                Spacer()
                Text("\(Int(model.progress * 100))%").monospacedDigit().foregroundColor(.secondary)
            }
            .frame(maxWidth: 460)
            .font(.callout)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Vibrant moving gradient that fills with the scan's progress.
struct GradientProgress: View {
    let value: Double
    var height: CGFloat = 10

    static let colors: [Color] = [
        Color(red: 1.00, green: 0.25, blue: 0.55), Color(red: 1.00, green: 0.55, blue: 0.15),
        Color(red: 1.00, green: 0.85, blue: 0.20), Color(red: 0.25, green: 0.85, blue: 0.45),
        Color(red: 0.15, green: 0.75, blue: 0.95), Color(red: 0.45, green: 0.40, blue: 1.00),
        Color(red: 1.00, green: 0.25, blue: 0.55),
    ]

    var body: some View {
        TimelineView(.animation) { t in
            let phase = CGFloat(t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.5) / 2.5)
            GeometryReader { g in
                let w = max(height, g.size.width * CGFloat(min(1, max(0, value))))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: GradientProgress.colors,
                                             startPoint: UnitPoint(x: -phase, y: 0.5), endPoint: UnitPoint(x: 2 - phase, y: 0.5)))
                        .frame(width: w)
                        .overlay(
                            Capsule().fill(LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))
                                .padding(.horizontal, 2).padding(.top, 1).frame(height: height / 2), alignment: .top)
                        .shadow(color: Color(red: 1, green: 0.3, blue: 0.6).opacity(0.45), radius: height * 0.6)
                        .animation(.easeOut(duration: 0.25), value: value)
                }
            }
        }
        .frame(height: height)
    }
}

struct AllClean: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 50)).foregroundColor(Tier.safe.color)
            Text("Nothing to clean").font(.title2).fontWeight(.semibold)
            Text("The ticked areas hold nothing left over. Tick more areas and scan again.").foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Banner: View {
    @ObservedObject var model: AppModel
    let report: CleanReport

    private var color: Color { report.failed ? .red : report.skipped.isEmpty ? Tier.safe.color : Tier.review.color }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: report.failed ? "xmark.octagon.fill" : report.skipped.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 18))
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(report.headline).fontWeight(.semibold)
                if report.failed, let why = report.skipped.first?.why {
                    Text(why.prefix(1).uppercased() + why.dropFirst()).font(.caption).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !report.skipped.isEmpty {
                    Text("\(report.skipped.count) items were left alone.").font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
            if !report.skipped.isEmpty || !report.done.isEmpty { Button("Details") { model.report = report } }
            if (report.kind == .clean || report.kind == .uninstall) && !report.done.isEmpty && model.canRestore {
                Button("Undo") { model.restore() }
            }
            Button { model.banner = nil } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
        }
        .controlSize(.small)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(color.opacity(0.12))
    }
}

struct Summary: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.focusArea?.title ?? "Your selection")
                        .font(.headline).foregroundColor(.secondary)
                    if model.selectedItems.isEmpty {
                        Text("Pick what to clean")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                        Text("Nothing is selected for you. Tick items below, or use Select All on a group.")
                            .font(.callout).foregroundColor(.secondary)
                    } else {
                        Text(Fmt.bytes(model.selectedBytes))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(model.selectionLine).font(.callout).foregroundColor(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    if model.busy {
                        HStack(spacing: 6) { ProgressView().controlSize(.small); Text(model.status).font(.caption) }
                            .foregroundColor(.secondary)
                    }
                    Button { model.confirmClean = true } label: {
                        Label(model.selectedItems.isEmpty ? "Move to Trash…" : "Move \(model.selectedItems.count) to Trash…",
                              systemImage: "trash").frame(minWidth: 170)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.busy || model.selectedItems.isEmpty)
                    Text("You review the list before anything moves").font(.caption).foregroundColor(.secondary)
                }
            }
            TierBar(model: model)
            HStack(spacing: 18) {
                ForEach(Tier.allCases) { t in
                    HStack(spacing: 6) {
                        Circle().fill(t.color).frame(width: 8, height: 8)
                        Text(t.title).fontWeight(.medium)
                        Text("\(model.items(t).count) · \(Fmt.bytes(model.bytes(t)))").foregroundColor(.secondary)
                    }
                    .font(.callout)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
    }
}

/// One bar split by tier size, like a storage bar.
struct TierBar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        GeometryReader { g in
            let total = max(1, Tier.allCases.reduce(Int64(0)) { $0 + model.bytes($1) })
            HStack(spacing: 2) {
                ForEach(Tier.allCases) { t in
                    let w = CGFloat(Double(model.bytes(t)) / Double(total)) * (g.size.width - 4)
                    if w > 0.5 {
                        Rectangle().fill(t == .blocked ? Color.secondary.opacity(0.35) : t.color).frame(width: max(3, w))
                    }
                }
            }
        }
        .frame(height: 10)
        .clipShape(Capsule())
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

struct Results: View {
    @ObservedObject var model: AppModel

    var body: some View {
        List {
            ForEach(Tier.allCases) { tier in
                let groups = model.groups(tier)
                if !groups.isEmpty {
                    Section {
                        ForEach(groups) { g in AreaGroup(model: model, group: g) }
                    } header: {
                        TierHeader(model: model, tier: tier)
                    }
                }
            }
        }
        .listStyle(.inset)
    }
}

struct TierHeader: View {
    @ObservedObject var model: AppModel
    let tier: Tier

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: tier.symbol).foregroundColor(tier.color).font(.system(size: 15))
            Text(tier.title).font(.system(size: 14, weight: .semibold))
            Text(tier.note).font(.caption).foregroundColor(.secondary).lineLimit(1)
            Spacer()
            if tier != .blocked {
                Button("Select All") { model.setAll(tier, true) }.buttonStyle(.link)
                Button("None") { model.setAll(tier, false) }.buttonStyle(.link)
            }
        }
        .padding(.vertical, 6)
    }
}

struct AreaGroup: View {
    @ObservedObject var model: AppModel
    let group: ResultGroup

    var body: some View {
        DisclosureGroup(isExpanded: Binding(get: { model.expanded.contains(group.id) || !model.filter.isEmpty },
                                            set: { model.setExpanded(group.id, $0) })) {
            ForEach(group.items) { c in ItemRow(model: model, c: c) }
        } label: {
            HStack(spacing: 10) {
                CheckBox(state: model.state(of: group.items), disabled: group.tier == .blocked || model.busy) {
                    model.toggle(group.items)
                }
                SymbolTile(symbol: group.area.symbol, color: group.area.color, size: 24)
                Text(group.area.title).fontWeight(.medium)
                Text("\(group.items.count)")
                    .font(.caption).foregroundColor(.secondary)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                Spacer()
                Text(Fmt.bytes(group.bytes)).monospacedDigit().foregroundColor(.secondary)
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .onTapGesture { model.setExpanded(group.id, !model.expanded.contains(group.id)) }
        }
    }
}

struct ItemRow: View {
    @ObservedObject var model: AppModel
    let c: Candidate

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CheckBox(state: model.isSelected(c) ? .on : .off, disabled: c.tier == .blocked || model.busy) {
                model.set(c, !model.isSelected(c))
            }
            .padding(.top, 2)
            if let icon = model.icon(for: c) {
                Image(nsImage: icon).resizable().frame(width: 26, height: 26)
            } else {
                Image(systemName: FS.isDirectory(c.url) ? "folder" : "doc")
                    .font(.system(size: 17)).foregroundColor(.secondary).frame(width: 26, height: 26)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(c.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if c.admin { PasswordBadge() }
                }
                Text(c.reason).font(.callout).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(c.displayPath).font(.caption).foregroundColor(.secondary.opacity(0.8))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                Text(Fmt.bytes(c.size)).monospacedDigit()
                SizeBar(fraction: model.sizeFraction(c), color: c.tier.color)
            }
        }
        .padding(.vertical, 4)
        .opacity(c.tier == .blocked ? 0.65 : 1)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(c.url.path, forType: .string)
            }
            if c.tier != .blocked {
                Divider()
                Button(model.isSelected(c) ? "Deselect" : "Select") { model.set(c, !model.isSelected(c)) }
            }
        }
    }
}

/// Lock on items owned by the system; the tooltip says why.
struct PasswordBadge: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.mint)
            .help("Requires admin privileges. macOS asks for your password once when you move these.")
            .accessibilityLabel("Requires admin privileges")
    }
}

struct SizeBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.primary.opacity(0.08))
            Capsule().fill(color.opacity(0.8)).frame(width: max(2, 60 * fraction))
        }
        .frame(width: 60, height: 4)
    }
}

struct ReportView: View {
    let report: CleanReport
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(report.title).font(.title2).fontWeight(.semibold)
            if !report.done.isEmpty {
                Text("\(report.done.count) items, \(Fmt.bytes(report.bytes))").foregroundColor(.secondary)
            }
            List {
                if !report.skipped.isEmpty {
                    Section(header: Text("Left alone")) {
                        ForEach(report.skipped.indices, id: \.self) { i in
                            VStack(alignment: .leading) {
                                Text(report.skipped[i].path).lineLimit(1).truncationMode(.middle)
                                Text(report.skipped[i].why.prefix(1).uppercased() + report.skipped[i].why.dropFirst())
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }
                if !report.done.isEmpty {
                    Section(header: Text("Done")) {
                        ForEach(report.done.indices, id: \.self) { i in
                            HStack {
                                Text(report.done[i].path).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(Fmt.bytes(report.done[i].size)).monospacedDigit().foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .frame(minHeight: 220)
            HStack { Spacer(); Button("OK", action: close).keyboardShortcut(.defaultAction) }
        }
        .padding(18)
        .frame(width: 560, height: 420)
    }
}

/// Lists every selected item before anything is moved; nothing moves without this explicit click.
struct ConfirmView: View {
    @ObservedObject var model: AppModel
    var uninstall = false

    var body: some View {
        let items = (uninstall ? model.appSelectedItems : model.selectedItems).sorted { $0.size > $1.size }
        let bytes = items.reduce(Int64(0)) { $0 + $1.size }
        let admin = items.filter(\.admin).count
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: uninstall ? "xmark.app.fill" : "trash.circle.fill")
                    .font(.system(size: 34)).foregroundColor(uninstall ? .red : .accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(uninstall ? "Uninstall \(model.chosenApp?.name ?? "this app")? Move \(items.count) items to the Trash."
                                   : "Move \(items.count) items to the Trash?")
                        .font(.title3).fontWeight(.semibold)
                    Text("\(Fmt.bytes(bytes)). Check the list; untick anything you want to keep.")
                        .foregroundColor(.secondary)
                }
            }
            List {
                ForEach(items) { c in
                    HStack(spacing: 10) {
                        CheckBox(state: .on) {
                            if uninstall { model.appSelection.remove(c.id) } else { model.set(c, false) }
                        }
                        Image(systemName: c.tier.symbol).foregroundColor(c.tier.color)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) { Text(c.name).lineLimit(1).truncationMode(.middle); if c.admin { PasswordBadge() } }
                            Text(c.displayPath).font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(Fmt.bytes(c.size)).monospacedDigit().foregroundColor(.secondary)
                    }
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            if admin > 0 {
                Label("\(admin) system-wide items need administrator rights. macOS will ask for your password once; Relinquish never sees it.",
                      systemImage: "lock.shield.fill")
                    .font(.callout).foregroundColor(.mint)
            }
            Text("Each item is checked again first; anything that came into use is skipped. Restore puts everything back until the Trash is emptied.")
                .font(.caption).foregroundColor(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { if uninstall { model.confirmUninstall = false } else { model.confirmClean = false } }
                    .keyboardShortcut(.cancelAction)
                Button(uninstall ? "Uninstall" : "Move \(items.count) Items to Trash") {
                    if uninstall { model.confirmUninstall = false; model.uninstall() } else { model.confirmClean = false; model.clean() }
                }
                .disabled(items.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 620, height: 520)
    }
}

/// Screenshots cannot capture the translucent sidebar; LC_SHOT renders it solid.
struct SolidForShots: ViewModifier {
    func body(content: Content) -> some View {
        if ProcessInfo.processInfo.environment["LC_SHOT"] != nil {
            content.scrollContentBackground(.hidden).background(Color(nsColor: .underPageBackgroundColor))
        } else {
            content
        }
    }
}

// MARK: - Space Recovered

struct RecoveredView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let s = model.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if s.sessions.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "chart.bar").font(.system(size: 40)).foregroundColor(.secondary)
                        Text("Nothing recovered yet").font(.title3).fontWeight(.semibold)
                        Text("Space you clean shows up here once the Trash is emptied.").foregroundColor(.secondary)
                        if model.countFrom != nil {
                            Button("Count Every Cleanup Again") { model.countEverything() }.padding(.top, 6)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 80)
                } else {
                    RecoveredHero(model: model, s: s)
                    HStack {
                        Text("Caches come back after cleaning. Space Recovered counts each place once, at its largest; Cleaned in total counts every cleanup.")
                            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 16)
                        if model.countFrom != nil {
                            Button("Count Every Cleanup") { model.countEverything() }
                        }
                        Button("Reset Counter…") { model.confirmReset = true }
                    }
                    .controlSize(.small)
                    let cats = s.categories.filter { $0.recovered > 0 }
                    if !cats.isEmpty {
                        Card(title: "By category") {
                            let top = max(1, cats.map(\.recovered).max() ?? 1)
                            ForEach(cats) { c in CategoryRow(c: c, top: top, total: s.recovered) }
                        }
                    }
                    Card(title: "Cleanups") {
                        ForEach(Array(s.sessions.enumerated()), id: \.element.id) { i, x in
                            if i > 0 { Divider() }
                            SessionRow(x: x)
                        }
                    }
                    if s.inTrash > 0 {
                        Label("\(Fmt.bytes(s.inTrash)) still in the Trash counts once you empty it.", systemImage: "trash")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    if s.restored > 0 {
                        Label("\(Fmt.bytes(s.restored)) you put back with Restore is not counted.", systemImage: "arrow.uturn.backward")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .alert("Start counting again from now?", isPresented: $model.confirmReset) {
            Button("Reset Counter") { model.resetCounter() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Earlier cleanups are no longer counted. Their logs are kept, so Restore still works and you can count them again later.")
        }
    }
}

/// The headline: space recovered, with a few figures beside it.
struct RecoveredHero: View {
    @ObservedObject var model: AppModel
    let s: RecoveredStats

    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Space Recovered").font(.headline).foregroundColor(.secondary)
                Text(Fmt.bytes(s.recovered))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(RecoveredGradient.track)
                Text(model.countFrom.map { "since you reset the counter on \($0.formatted(date: .long, time: .omitted))" }
                     ?? model.firstRun.map { "since you first ran Relinquish on \($0.formatted(date: .long, time: .omitted))" }
                     ?? "since you first ran Relinquish")
                    .font(.callout).foregroundColor(.secondary)
            }
            Spacer(minLength: 16)
            HStack(spacing: 0) {
                Figure(value: Fmt.bytes(s.freed), label: "cleaned in total")
                Divider().frame(height: 44)
                Figure(value: "\(s.sessions.count)", label: s.sessions.count == 1 ? "cleanup" : "cleanups")
                if let top = s.categories.first, top.recovered > 0 {
                    Divider().frame(height: 44)
                    Figure(value: sharePercent(top.recovered, of: s.recovered), label: top.area.title)
                }
            }
        }
        .padding(22)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.05))
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: RecoveredGradient.colors.map { $0.opacity(0.10) }, startPoint: .leading, endPoint: .trailing))
            }
        )
    }
}

struct Figure: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).fixedSize()
            Text(label).font(.caption).foregroundColor(.secondary).lineLimit(1)
        }
        .frame(minWidth: 96)
        .padding(.horizontal, 6)
    }
}

/// "45%", or "<1%" for a share too small to round to a whole percent.
func sharePercent(_ part: Int64, of total: Int64) -> String {
    let p = Double(part) / Double(max(1, total)) * 100
    return part > 0 && p < 0.5 ? "<1%" : "\(Int(p.rounded()))%"
}

/// "1 item", "3 items".
func itemsText(_ n: Int) -> String { n == 1 ? "1 item" : "\(n) items" }

struct Card<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.05)))
    }
}

enum RecoveredGradient {
    static let colors: [Color] = [
        Color(red: 0.11, green: 0.69, blue: 0.48), Color(red: 0.12, green: 0.74, blue: 0.80),
        Color(red: 0.28, green: 0.52, blue: 1.00), Color(red: 0.62, green: 0.38, blue: 1.00),
    ]
    static var track: LinearGradient { LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing) }
}

/// One category: a thin gradient bar scaled to the largest category, its size and share of the total.
struct CategoryRow: View {
    let c: RecoveredStats.Category
    let top: Int64
    let total: Int64

    var body: some View {
        HStack(spacing: 10) {
            SymbolTile(symbol: c.area.symbol, color: c.area.color, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(c.area.title).lineLimit(1)
                Text(itemsText(c.items)).font(.caption).foregroundColor(.secondary)
            }
            .frame(width: 170, alignment: .leading)
            GeometryReader { g in
                let w = max(4, CGFloat(Double(c.recovered) / Double(top)) * g.size.width)
                RecoveredGradient.track
                    .frame(width: g.size.width)
                    .mask(HStack { RoundedRectangle(cornerRadius: 4).frame(width: w); Spacer(minLength: 0) })
            }
            .frame(height: 10)
            Text(Fmt.bytes(c.recovered)).monospacedDigit().frame(width: 80, alignment: .trailing)
            Text(sharePercent(c.recovered, of: total))
                .font(.callout).monospacedDigit().foregroundColor(.secondary).frame(width: 44, alignment: .trailing)
        }
        .contentShape(Rectangle())
        .help("\(c.area.title): \(Fmt.bytes(c.recovered)) in \(itemsText(c.items)), \(Fmt.bytes(c.freed)) cleaned in total")
    }
}

struct SessionRow: View {
    let x: RecoveredStats.Session

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: restored ? "arrow.uturn.backward.circle.fill" : x.inTrash > 0 ? "trash.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 18))
                .foregroundColor(restored || x.inTrash > 0 ? .secondary : Tier.safe.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(x.date.formatted(date: .abbreviated, time: .shortened))
                Text(detail).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if restored {
                Text(x.state == .restored ? "Restored" : "Partly restored")
                    .font(.caption.weight(.semibold)).foregroundColor(.secondary)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.14)))
            }
            Text(Fmt.bytes(x.freed + x.inTrash)).monospacedDigit()
                .foregroundColor(x.inTrash > 0 ? .secondary : .primary).frame(width: 80, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    private var restored: Bool { x.state == .restored || x.state == .partlyRestored }

    private var detail: String {
        if x.state == .restored { return "\(itemsText(x.restoredItems)) put back with Restore" }
        var s = itemsText(x.items)
        if x.admin > 0 { s += " · \(x.admin) system-wide" }
        if x.inTrash > 0 { s += " · \(x.freed > 0 ? Fmt.bytes(x.inTrash) + " " : "")still in the Trash" }
        if x.restoredItems > 0 { s += " · \(x.restoredItems) put back" }
        return s
    }
}

// MARK: - Uninstall Apps

struct UninstallView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            AppListColumn(model: model).frame(width: 340)
            Divider()
            if let app = model.chosenApp {
                AppDetail(model: model, app: app)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "xmark.app").font(.system(size: 46)).foregroundColor(.secondary)
                    Text("Choose an app to uninstall").font(.title3).fontWeight(.semibold)
                    Text("Or drop an app here. Relinquish lists the app and everything it left on your Mac; you pick what goes.")
                        .foregroundColor(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let p = providers.first else { return false }
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url = url { DispatchQueue.main.async { model.choose(url: url) } }
            }
            return true
        }
    }
}

struct AppListColumn: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Uninstall Apps").font(.system(size: 20, weight: .bold, design: .rounded))
            TextField("Search apps", text: $model.appFilter).textFieldStyle(.roundedBorder)
            if model.appsLoading && model.apps.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: Binding(get: { model.chosenApp?.id },
                                        set: { id in if let a = model.apps.first(where: { $0.id == id }) { model.choose(a) } })) {
                    ForEach(model.visibleApps) { a in
                        HStack(spacing: 10) {
                            Image(nsImage: model.appIcon(a)).resizable().frame(width: 30, height: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.name).lineLimit(1)
                                Text(usedText(a)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if let s = a.size { Text(Fmt.bytes(s)).font(.callout).foregroundColor(.secondary).monospacedDigit() }
                        }
                        .padding(.vertical, 2)
                        .tag(a.id)
                    }
                }
                .listStyle(.inset)
            }
            Label("Drop an app anywhere here to pick it", systemImage: "arrow.down.app")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(14)
    }

    private func usedText(_ a: InstalledApp) -> String {
        let v = a.version.isEmpty ? "" : "\(a.version) · "
        guard let d = a.lastUsed else { return v + "Not used recently" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return v + "Used " + f.localizedString(for: d, relativeTo: Date())
    }
}

struct AppDetail: View {
    @ObservedObject var model: AppModel
    let app: InstalledApp

    private var groups: [(title: String, note: String, items: [Candidate])] {
        let home = FS.home.path + "/"
        let bundle = model.appItems.filter { $0.url == app.url }
        let rest = model.appItems.filter { $0.url != app.url }
        let system = rest.filter { $0.url.path.hasPrefix("/Library/") }
        let dev = rest.filter { $0.url.path.hasPrefix(home) && !$0.url.path.hasPrefix(home + "Library/") }
        let user = rest.filter { !system.contains($0) && !dev.contains($0) }
        return [("The app", "", bundle),
                ("Your data", "Settings, caches, logs and saved state in your Library.", user),
                ("System-wide", "Shared by all users; moving them asks for your password.", system),
                ("Developer files", "", dev)].filter { !$0.items.isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                Image(nsImage: model.appIcon(app)).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name).font(.system(size: 24, weight: .bold, design: .rounded))
                    Text([app.version.isEmpty ? nil : "Version \(app.version)", app.bundleID].compactMap { $0 }.joined(separator: " · "))
                        .font(.callout).foregroundColor(.secondary)
                    if !model.findingFiles {
                        Text("\(model.appItems.count) items found · \(Fmt.bytes(model.appItemsBytes))").font(.callout).foregroundColor(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Button { model.confirmUninstall = true } label: {
                        Label(model.appSelectedItems.isEmpty ? "Uninstall…" : "Uninstall \(model.appSelectedItems.count) Items…",
                              systemImage: "xmark.app").frame(minWidth: 170)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.large)
                    .disabled(model.busy || model.appSelectedItems.isEmpty)
                    Text(model.appSelectedItems.isEmpty ? "Nothing is selected for you" : "Selected: \(Fmt.bytes(model.appSelectedItems.reduce(0) { $0 + $1.size }))")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            .padding(20)
            if model.appRunning {
                Notice(symbol: "exclamationmark.triangle.fill", color: .orange,
                       text: "\(app.name) is running. Quit it before uninstalling; its files are left alone until then.",
                       button: "Quit \(app.name)") { model.quitChosenApp() }
            }
            if let u = model.appUninstaller {
                Notice(symbol: "info.circle.fill", color: .blue,
                       text: "\(app.name) comes with its own uninstaller (\(u.deletingPathExtension().lastPathComponent)). It can also remove drivers and system parts that are not in these folders.",
                       button: "Open It") { model.openUninstaller() }
            }
            Divider()
            if model.findingFiles {
                VStack(spacing: 10) { ProgressView(); Text("Finding everything \(app.name) left…").foregroundColor(.secondary) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(groups, id: \.title) { g in
                        Section {
                            ForEach(g.items) { c in AppItemRow(model: model, c: c) }
                        } header: {
                            HStack(spacing: 8) {
                                CheckBox(state: model.appState(g.items), disabled: model.busy) { model.toggleApp(g.items) }
                                Text(g.title).font(.system(size: 14, weight: .semibold))
                                Text(Fmt.bytes(g.items.reduce(0) { $0 + $1.size })).foregroundColor(.secondary)
                                if !g.note.isEmpty { Text(g.note).font(.caption).foregroundColor(.secondary).lineLimit(1) }
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}

struct Notice: View {
    let symbol: String
    let color: Color
    let text: String
    let button: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundColor(color)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(button, action: action).controlSize(.small)
        }
        .padding(.horizontal, 20).padding(.vertical, 9)
        .background(color.opacity(0.12))
    }
}

struct AppItemRow: View {
    @ObservedObject var model: AppModel
    let c: Candidate

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CheckBox(state: model.appSelection.contains(c.id) ? .on : .off, disabled: c.tier == .blocked || model.busy) {
                if model.appSelection.contains(c.id) { model.appSelection.remove(c.id) } else { model.appSelection.insert(c.id) }
            }
            .padding(.top, 2)
            Image(systemName: c.tier.symbol).foregroundColor(c.tier.color).padding(.top, 1)
                .help(c.tier == .safe ? "Belongs to this app" : c.tier == .review ? "Matched by name; check it" : "Left alone")
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(c.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if c.admin { PasswordBadge() }
                }
                Text(c.reason).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(c.displayPath).font(.caption).foregroundColor(.secondary.opacity(0.8)).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Text(Fmt.bytes(c.size)).monospacedDigit()
        }
        .padding(.vertical, 3)
        .opacity(c.tier == .blocked ? 0.65 : 1)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(c.url.path, forType: .string)
            }
        }
    }
}
