import RuzzhoundCore
import SwiftUI

struct LogView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Table(Array(model.events.reversed())) {
            TableColumn("Time") { Text($0.date, format: .dateTime.day().month().hour().minute().second()) }
                .width(min: 120, ideal: 130)
            TableColumn("Application") { event in
                HStack(spacing: 6) {
                    BlockedAppIcon(event: event, size: 18)
                    Text(event.appLabel ?? "Unknown").help(event.appPath ?? "").foregroundStyle(event.app == nil ? .secondary : .primary)
                }
            }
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
            .width(min: 130, ideal: 235)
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
            Text("Kept on this Mac only, for 7 days and up to 1,000 rows. Ruzzhound judges by address and size, and never reads the content.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(8).background(.bar)
        }
        .frame(minWidth: 1100, minHeight: 320)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
    }
}
