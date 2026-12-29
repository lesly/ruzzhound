import AppKit
import RuzzhoundCore
import SwiftUI

/// Which rows the log shows. The tabs and the search field sit in the window's toolbar, outside the view itself.
@MainActor
final class LogFilter: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        /// Blocked leaves out what the user has unblocked since.
        case all = "All", blocked = "Blocked", reported = "Reported"
        var id: Self { self }
    }

    @Published var tab = Tab.blocked
    @Published var search = ""
}

struct LogView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var filter: LogFilter
    @State private var reporting: BlockedEvent?
    @State private var unblocking: BlockedEvent?
    @State private var blocking: BlockedEvent?

    var body: some View {
        let sources = model.events.likelySources()
        let rows = rows(sources: sources)
        VStack(alignment: .leading, spacing: 14) {
            summary
            VStack(spacing: 0) {
                LogHeader()
                Rectangle().fill(Color.hairline).frame(height: 1)
                if rows.isEmpty {
                    empty
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, event in
                                LogRow(
                                    model: model, event: event, source: sources[event.id], isShaded: index % 2 == 1, report: { reporting = event },
                                    unblock: { unblocking = event }, block: { blocking = event })
                            }
                        }
                    }
                }
            }
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
            footer
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .frame(minWidth: 1080, idealWidth: 1250, maxWidth: .infinity, minHeight: 340, idealHeight: 620, maxHeight: .infinity)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .sheet(item: $reporting) { event in ReportView(event: event) }
        .alert(
            "Unblock \(unblocking?.destination ?? "")?",
            isPresented: Binding(get: { unblocking != nil }, set: { if !$0 { unblocking = nil } }), presenting: unblocking
        ) { event in
            Button("Unblock") { Task { await model.setUnblocked(event, true) } }
            Button("Cancel", role: .cancel) {}
        } message: { event in
            Text("Every app on this Mac can then connect to \(event.host == nil ? "this address" : "this site and to all names that end in .\(event.destination)"). You can block it again here or in Settings.")
        }
        .alert(
            "Block \(blocking?.app ?? "this app")?",
            isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), presenting: blocking
        ) { event in
            Button("Block app") { Task { if let path = event.appPath { await model.setBlocked(appAt: path, true) } } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text(AppModel.blockAppNote) }
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
    }

    /// Newest first.
    private func rows(sources: [Int: BlockedEvent]) -> [BlockedEvent] {
        let search = filter.search.trimmingCharacters(in: .whitespaces)
        var isReported: [String: Bool] = [:]
        return model.events.reversed().filter { event in
            switch filter.tab {
            case .all: break
            case .blocked:
                // When the app itself was blocked, the row counts if it still is.
                let isLetThrough = event.isAppBlock
                    ? event.appPath.map { !model.isBlocked(appAt: $0) } ?? false : model.isUnblocked(event)
                if isLetThrough { return false }
            case .reported:
                guard let path = event.appPath else { return false }
                let known = isReported[path] ?? AppReporter.wasReported(event)
                isReported[path] = known
                if !known { return false }
            }
            return search.isEmpty || [event.app, sources[event.id]?.app, event.destination, event.address, event.country?.name, event.network, event.purpose]
                .contains { $0?.localizedCaseInsensitiveContains(search) == true }
        }
    }

    // MARK: Summary

    private var summary: some View {
        let today = model.events.filter { Calendar.current.isDateInToday($0.date) }
        let apps = Set(today.compactMap(\.app)).count
        let cut = today.filter { $0.kind == .packet }
        let sending = cut.filter { $0.carriedData == true }.count
        return HStack(spacing: 10) {
            chip("shield", "\((model.status?.blockedConnectionsToday ?? 0).formatted()) blocked today")
            chip("square.on.square", apps == 1 ? "1 app" : "\(apps) apps")
            // Ruzzhound does not count bytes. A connection that was cut off was open before, and may have sent something then.
            if cut.isEmpty {
                chip("arrow.up.arrow.down", "No data was sent")
            } else {
                chip(
                    "arrow.up.arrow.down", sending > 0 ? "\(sending) cut off while sending" : "\(cut.count) cut off",
                    color: sending > 0 ? .badText : nil)
                    .help("These connections were already open, so they may have sent something before.")
            }
        }
    }

    private func chip(_ symbol: String, _ text: String, color: Color? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(color ?? Color.link)
                .accessibilityHidden(true)
            Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(color ?? Color.ink)
        }
        .padding(.horizontal, 14).frame(height: 34)
        .background(Capsule().fill(Color.surface))
        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Text(model.events.isEmpty ? "Nothing blocked yet" : "Nothing found").font(.system(size: 15, weight: .medium))
            Text(emptyDetail).font(.system(size: 13)).foregroundStyle(Color.inkMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyDetail: String {
        if model.events.isEmpty { return "Connections to the countries you selected will show up here." }
        if !filter.search.isEmpty { return "No connection matches your search." }
        return filter.tab == .reported ? "Apps that you report will show up here." : "You unblocked everything in this log."
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").font(.system(size: 13)).accessibilityHidden(true)
            Text("This log stays on your Mac for 7 days and up to 1,000 rows. Ruzzhound judges by address, site name and size, and keeps nothing of what an app sends.")
                .font(.system(size: 12))
        }
        .foregroundStyle(Color.inkMuted)
    }
}

/// The same widths for the titles and the rows. The destination takes what is left.
private enum LogColumn {
    static let time: CGFloat = 142, app: CGFloat = 180, country: CGFloat = 112, type: CGFloat = 150, status: CGFloat = 176
    static let actions: CGFloat = 188
}

private struct LogHeader: View {
    var body: some View {
        HStack(spacing: 0) {
            title("Time").frame(width: LogColumn.time, alignment: .leading)
            title("App").frame(width: LogColumn.app, alignment: .leading)
            title("Destination").frame(maxWidth: .infinity, alignment: .leading)
            title("Reason").frame(width: LogColumn.country, alignment: .leading)
            title("Type").frame(width: LogColumn.type, alignment: .leading)
            title("Status").frame(width: LogColumn.status, alignment: .leading)
            title("Actions").frame(width: LogColumn.actions, alignment: .leading)
        }
        .padding(.horizontal, 16).frame(height: 36).background(Color.side)
        .accessibilityHidden(true)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.inkMuted)
    }
}

private struct LogRow: View {
    @ObservedObject var model: AppModel
    let event: BlockedEvent
    /// For a row of packets: the blocked connection it most likely belongs to.
    let source: BlockedEvent?
    let isShaded: Bool
    let report: () -> Void
    let unblock: () -> Void
    let block: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Text(event.date, format: .dateTime.day().month().hour().minute().second()).monospacedDigit()
                .frame(width: LogColumn.time, alignment: .leading)
            app.frame(width: LogColumn.app, alignment: .leading)
            Text(event.destination).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(event.address)
                .padding(.trailing, 14).frame(maxWidth: .infinity, alignment: .leading)
            country.frame(width: LogColumn.country, alignment: .leading)
            Text(event.purpose).lineLimit(1).help(event.protocolLabel).frame(width: LogColumn.type, alignment: .leading)
            status.frame(width: LogColumn.status, alignment: .leading)
            actions.frame(width: LogColumn.actions, alignment: .leading)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16).frame(height: 46)
        .background(isHovered ? Color.hover : isShaded ? Color.side : Color.clear)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }

    /// Clicking an app shows it in Finder, so people can look at it, or delete it.
    @ViewBuilder private var app: some View {
        let label = HStack(spacing: 9) {
            BlockedAppIcon(event: source ?? event, size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.appLabel ?? source?.appLabel ?? "Unknown").fontWeight(.medium).lineLimit(1)
                    .foregroundStyle(event.app == nil && source == nil ? Color.inkMuted : Color.ink)
                if source != nil { Text("probably").font(.system(size: 11)).foregroundStyle(Color.inkMuted) }
            }
        }
        .padding(.trailing, 10)
        if let file = event.appFile {
            Button { NSWorkspace.shared.activateFileViewerSelecting([file]) } label: { label.contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Show in Finder: \(file.path)").accessibilityHint("Shows the app in Finder")
        } else {
            label.help(source == nil
                ? event.appPath.map { "No longer at \($0)" } ?? "Packets carry no app name."
                : "Packets carry no app name. This app tried to reach the same address at about the same time.")
        }
    }

    private var country: some View {
        HStack(spacing: 8) {
            if let country = event.country { Text(country.flag).font(.system(size: 17)).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 0) {
                Text(event.country?.name ?? event.network ?? "Any").lineLimit(event.network == nil ? 1 : 2).help(event.network ?? "")
                if event.isByName == true, event.network == nil { Text("by name").font(.system(size: 11)).foregroundStyle(Color.inkMuted) }
            }
        }
    }

    private var status: some View {
        HStack(spacing: 10) {
            Image(systemName: "shield").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.bad).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.system(size: 11.5)).foregroundStyle(event.carriedData == true ? Color.badText : Color.inkMuted)
            }
            .lineLimit(1)
        }
    }

    private var title: String {
        let times = event.count > 1 ? " \(event.count) times" : ""
        if event.kind == .packet { return "Cut off" }
        return (event.isAppBlock ? "App blocked" : "Blocked") + times
    }

    private var detail: String {
        guard event.kind == .packet else { return "No data was sent" }
        let packets = event.count == 1 ? "1 packet" : "\(event.count) packets"
        return event.carriedData == true ? "While sending, \(packets)" : packets
    }

    // MARK: Actions

    private var isAppBlocked: Bool { event.appPath.map(model.isBlocked(appAt:)) ?? false }

    private var actions: some View {
        HStack(spacing: 8) {
            if isAppBlocked, let path = event.appPath {
                Button("Allow app") { Task { await model.setBlocked(appAt: path, false) } }
                    .buttonStyle(SmallButtonStyle(isTinted: true)).help("Let \(event.app ?? "this app") connect again")
            } else if !event.isAppBlock {
                if model.isUnblocked(event) {
                    Button("Block again") { Task { await model.setUnblocked(event, false) } }
                        .buttonStyle(SmallButtonStyle(isDanger: true)).help("Block \(event.destination) again")
                } else {
                    // Asks first: it counts for every app, not only for the one in this row.
                    Button("Unblock", action: unblock).buttonStyle(SmallButtonStyle(isTinted: true))
                        .help("Let every app connect to \(event.destination)")
                }
            }
            if AppReporter.wasReported(event) {
                Text("Reported").font(.system(size: 12)).foregroundStyle(Color.inkMuted)
            } else if let country = event.country, AppReporter.canReport(event) {
                Button("Report", action: report).buttonStyle(SmallButtonStyle(ink: .selectedInk))
                    .help("Tell us that this app tries to reach \(country.name)")
            }
            if let file = event.appFile {
                Menu {
                    if !isAppBlocked, model.canBlock(event) { Button("Block app…", action: block) }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 24)
                .help("More for \(event.app ?? "this app")").accessibilityLabel("More")
            }
        }
    }
}

private extension Country {
    var flag: String { rawValue.unicodeScalars.map { String(UnicodeScalar(127_397 + $0.value)!) }.joined() }
}

// MARK: Toolbar

private struct LogTabs: View {
    @ObservedObject var filter: LogFilter

    var body: some View {
        HStack(spacing: 2) {
            ForEach(LogFilter.Tab.allCases) { tab in
                let isSelected = filter.tab == tab
                Button { filter.tab = tab } label: {
                    Text(tab.rawValue).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isSelected ? Color.white : Color.ink)
                        .frame(width: 88, height: 24)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isSelected ? Color.brand : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.track.opacity(0.45)))
        .fixedSize()
        .accessibilityElement(children: .contain).accessibilityLabel("Show")
    }
}

/// The tabs in the middle and the search field at the right of the log's title bar.
@MainActor
final class LogToolbar: NSObject, NSToolbarDelegate, NSSearchFieldDelegate {
    let filter = LogFilter()
    private static let tabs = NSToolbarItem.Identifier("tabs"), search = NSToolbarItem.Identifier("search")

    func attach(to window: NSWindow) {
        let toolbar = NSToolbar(identifier: "log")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = [Self.tabs]
        window.toolbar = toolbar
        window.toolbarStyle = .unified
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.tabs, .flexibleSpace, Self.search]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool
    ) -> NSToolbarItem? {
        switch identifier {
        case Self.tabs:
            let item = NSToolbarItem(itemIdentifier: identifier)
            item.view = NSHostingView(rootView: LogTabs(filter: filter))
            item.label = "Show"
            item.isBordered = false
            return item
        case Self.search:
            let item = NSSearchToolbarItem(itemIdentifier: identifier)
            item.searchField.placeholderString = "Search connections"
            item.searchField.delegate = self
            item.preferredWidthForSearchField = 260
            return item
        default: return nil
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        if let field = notification.object as? NSSearchField { filter.search = field.stringValue }
    }
}
