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
                    Text(event.app ?? "Unknown").foregroundStyle(event.app == nil ? .secondary : .primary)
                }
            }
            TableColumn("Destination") { Text($0.address).monospaced().textSelection(.enabled) }
                .width(min: 120, ideal: 150)
            TableColumn("Country") { Text($0.country.name) }.width(min: 70, ideal: 90)
            TableColumn("Protocol") { Text($0.transportName) }.width(60)
            TableColumn("Port") { Text($0.port.map(String.init) ?? "") }.width(50)
            TableColumn("Blocked") { event in
                Text((event.kind == .connection ? "Connection" : "Packet") + (event.count > 1 ? " x\(event.count)" : ""))
            }
            .width(min: 90, ideal: 110)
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
            Text("Kept on this Mac only, for 7 days and up to 1,000 rows.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(8).background(.bar)
        }
        .frame(minWidth: 820, minHeight: 320)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
    }
}
