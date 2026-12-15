import RuzzhoundCore
import SwiftUI

struct LogView: View {
    @EnvironmentObject private var model: AppModel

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
            TableColumn("Country") { Text($0.country.name) }.width(min: 70, ideal: 90)
            TableColumn("Kind") { Text($0.purpose) }.width(min: 110, ideal: 130)
            TableColumn("What happened") { event in
                Text(event.outcome + (event.count > 1 ? " (\(event.count) \(event.kind == .connection ? "tries" : "packets"))" : ""))
                    .foregroundStyle(event.carriedData == true ? Color.bad : Color.ink)
            }
            .width(min: 130, ideal: 245)
            TableColumn("Protocol") { event in
                Text(event.transportName + (event.port.map { " \($0)" } ?? "")).monospacedDigit()
            }
            .width(70)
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
            Text("Click an app to find it in Finder. Kept on this Mac only, for 7 days and up to 1,000 rows. Ruzzhound judges by address and size, and never reads the content.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(8).background(.bar)
        }
        .frame(minWidth: 1100, minHeight: 320)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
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
