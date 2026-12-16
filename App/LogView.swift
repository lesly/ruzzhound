import RuzzhoundCore
import SwiftUI

struct LogView: View {
    @EnvironmentObject private var model: AppModel
    @State private var reporting: BlockedEvent?
    @State private var unblocking: BlockedEvent?

    var body: some View {
        Table(Array(model.events.reversed())) {
            TableColumn("Time") { Text($0.date, format: .dateTime.day().month().hour().minute().second()) }
                .width(min: 120, ideal: 130)
            TableColumn("Application") { event in
                AppCell(event: event)
            }
            .width(min: 160, ideal: 180)
            TableColumn("Tried to reach") { event in
                Text(event.destination).textSelection(.enabled).help(event.address)
            }
            .width(min: 130, ideal: 170)
            TableColumn("Country") { Text($0.countryLabel) }.width(min: 80, ideal: 110)
            TableColumn("Kind") { event in Text(event.purpose).help(event.protocolLabel) }.width(min: 110, ideal: 130)
            TableColumn("What happened") { event in
                Text(event.outcome + (event.count > 1 ? " (\(event.count) \(event.kind == .connection ? "tries" : "packets"))" : ""))
                    .foregroundStyle(event.carriedData == true ? Color.badText : Color.ink)
            }
            .width(min: 130, ideal: 245)
            TableColumn("") { event in
                HStack(spacing: 14) {
                    UnblockButton(model: model, event: event) { unblocking = event }
                    if AppReporter.wasReported(event) {
                        Text("Reported").font(.system(size: 12)).foregroundStyle(Color.inkMuted)
                    } else if AppReporter.canReport(event) {
                        Button("Report") { reporting = event }
                            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.link)
                            .help("Tell us that this app tries to reach \(event.country.name)")
                    }
                }
            }
            .width(150)
        }
        .overlay {
            if model.events.isEmpty {
                VStack(spacing: 6) {
                    Text("Nothing blocked yet").font(.system(size: 15, weight: .medium)).rise(0)
                    Text("Connections to the countries you selected will show up here.")
                        .font(.system(size: 13)).foregroundStyle(Color.inkMuted).rise(1)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Text("Click an app to find it in Finder. Unblock a site if you need it. This log stays on your Mac, for 7 days and up to 1,000 rows. Ruzzhound judges by address, name and size, and never reads the content.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(8).background(.bar)
        }
        .frame(minWidth: 1250, minHeight: 320)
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
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
    }
}

/// The way back when a list is wrong, or when someone needs the site anyway.
private struct UnblockButton: View {
    /// Handed over by the log. A table can draw a row before its environment is there, and an environment object that is
    /// missing ends the app: that happened in 1.0.2 to 1.0.4 when a block came in while the log was open.
    @ObservedObject var model: AppModel
    let event: BlockedEvent
    /// Asks first: it counts for every app, not only for the one in this row.
    let unblock: () -> Void

    var body: some View {
        let isUnblocked = model.isUnblocked(event)
        Button(isUnblocked ? "Block again" : "Unblock") {
            if isUnblocked { Task { await model.setUnblocked(event, false) } } else { unblock() }
        }
        .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(isUnblocked ? Color.badText : Color.link)
        .help(isUnblocked ? "Block \(event.destination) again" : "Let every app connect to \(event.destination)")
    }
}

/// Clicking an app shows it in Finder, so people can look at it, or delete it.
private struct AppCell: View {
    let event: BlockedEvent
    @State private var isHovered = false

    var body: some View {
        if let file = event.appFile {
            Button { NSWorkspace.shared.activateFileViewerSelecting([file]) } label: {
                HStack(spacing: 6) {
                    label
                    Image(systemName: "folder").font(.system(size: 11)).foregroundStyle(Color.inkMuted)
                        .opacity(isHovered ? 1 : 0.5)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .help("Show in Finder: \(file.path)")
            .accessibilityHint("Shows the app in Finder")
        } else {
            label.help(event.appPath.map { "No longer at \($0)" } ?? "")
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            BlockedAppIcon(event: event, size: 18)
            Text(event.appLabel ?? "Unknown").foregroundStyle(event.app == nil ? .secondary : .primary)
        }
    }
}
