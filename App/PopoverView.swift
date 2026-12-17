import RuzzhoundCore
import SwiftUI

struct PopoverView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var updater = AppUpdater.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            header
            if let version = updater.available { update(version) }
            protection
            if let message = model.errorMessage {
                Text(message)
                    .font(.system(size: 12)).foregroundStyle(Color.badText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            countries
            facts
            latest
        }
        .padding(12)
        .frame(width: 320)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .animation(.easeOut(duration: 0.2), value: model.errorMessage)
        .onAppear { model.viewAppeared() }
        .onDisappear { model.viewDisappeared() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 26, height: 26).accessibilityHidden(true)
            Text("Ruzzhound").font(.system(size: 14, weight: .semibold))
            Spacer()
            IconButton(title: "Connection log", symbol: "list.bullet") { WindowPresenter.shared.show(.log, model: model) }
            IconButton(title: "Settings", symbol: "gearshape") { WindowPresenter.shared.show(.settings, model: model) }
            IconButton(title: "Quit. Protection keeps running.", symbol: "power") { NSApp.terminate(nil) }
        }
    }

    // MARK: Update

    private func update(_ version: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 22)).symbolRenderingMode(.palette).foregroundStyle(.white, Color.brand).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Version \(version) is here").font(.system(size: 13, weight: .medium))
                Text(updater.isDownloaded ? "Downloaded and ready" : updater.canCheck ? "See what is new" : "Getting it ready")
                    .font(.system(size: 11)).foregroundStyle(Color.inkMuted)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if updater.isDownloaded || updater.canCheck {
                Button(updater.isDownloaded ? "Restart" : "Update") { updater.update() }
                    .buttonStyle(PillButtonStyle(isPrimary: true))
                    .help(updater.isDownloaded ? "Installs the update and opens Ruzzhound again." : "Shows what is new, then installs it if you want.")
            } else {
                ProgressView().controlSize(.small).padding(.trailing, 8).accessibilityLabel("Getting the update ready")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 54)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.brand.opacity(0.08)))
        .card()
    }

    // MARK: Protection

    private var protection: some View {
        HStack(spacing: 14) {
            ShieldEmblem(protection: model.protection, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.protection.title).font(.system(size: 15, weight: .semibold))
                Text(model.protection.detail)
                    .font(.system(size: 12)).foregroundStyle(Color.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(model.protection.title)
            .transition(.opacity)
            Spacer(minLength: 0)
            if model.protection == .permissionRequired {
                Button("Set up") { WindowPresenter.shared.show(.setup, model: model) }
                    .buttonStyle(PillButtonStyle(isPrimary: true))
            } else {
                Toggle("Protection", isOn: Binding(
                    get: { model.isSwitchOn }, set: { on in Task { await model.setProtection(on) } }))
                    .toggleStyle(SpringSwitchStyle(isLarge: true, tint: .good))
            }
        }
        .padding(14)
        .frame(minHeight: 84)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(model.protection.color.opacity(0.09)))
        .card()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.protection)
    }

    // MARK: Countries

    private var countries: some View {
        VStack(spacing: 0) {
            ForEach(Country.allCases) { country in
                CountryRow(country: country, isBlocked: Binding(
                    get: { (model.status?.policy ?? Policy()).countries.contains(country) },
                    set: { on in Task { await model.setCountry(country, blocked: on) } }))
                if country != Country.allCases.last {
                    Rectangle().fill(Color.hairline).frame(height: 1).padding(.leading, 54)
                }
            }
        }
        .card()
        .disabled(model.needsSetup)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Blocked countries")
    }

    // MARK: Facts

    private var facts: some View {
        HStack(spacing: 10) {
            fact("Blocked today") {
                RollingNumber(value: model.status?.blockedConnectionsToday ?? 0)
            }
            .help("\(model.status?.blockedPacketsToday ?? 0) single packets were also blocked today, from connections that were already open or from other protocols.")
            fact("Lists updated") {
                if let updated = model.status?.databaseUpdated {
                    Text(updated, format: .relative(presentation: .named, unitsStyle: .abbreviated)).help(updated.formatted())
                } else {
                    Text("Not yet")
                }
            }
        }
    }

    private func fact(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            value().font(.system(size: 20, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7).frame(height: 24)
            Text(title).font(.system(size: 12)).foregroundStyle(Color.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .card()
        .accessibilityElement(children: .combine)
    }

    // MARK: Latest

    private var latest: some View {
        Button { WindowPresenter.shared.show(.log, model: model) } label: {
            HStack(spacing: 10) {
                if let event = model.events.last {
                    LatestEvent(event: event)
                        .id(event.id)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                } else {
                    Text("Nothing blocked yet").font(.system(size: 12)).foregroundStyle(Color.inkMuted)
                    Spacer()
                }
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.inkMuted)
            }
            .padding(.horizontal, 12)
            .frame(height: model.events.isEmpty ? 52 : 68)
            .clipped()
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .animation(Motion.smooth, value: model.events.last?.id)
        .accessibilityHint("Opens the connection log")
    }
}

private struct CountryRow: View {
    let country: Country
    @Binding var isBlocked: Bool
    @State private var isHovered = false

    var body: some View {
        Toggle(isOn: $isBlocked) {
            HStack(spacing: 10) {
                Text(country.rawValue)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isBlocked ? Color.white : Color.inkMuted)
                    .frame(width: 30, height: 20)
                    .background(Capsule().fill(isBlocked ? Color.brand : Color.fill))
                    .accessibilityHidden(true)
                Text(country.name).font(.system(size: 13))
            }
            .animation(.easeOut(duration: 0.2), value: isBlocked)
        }
        .toggleStyle(SpringSwitchStyle())
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(Color.fill.opacity(isHovered ? 0.5 : 0))
        .onHover { hovering in withAnimation(.easeOut(duration: 0.15)) { isHovered = hovering } }
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct LatestEvent: View {
    let event: BlockedEvent

    var body: some View {
        HStack(spacing: 10) {
            BlockedAppIcon(event: event, size: 30, showsBadge: true)
            VStack(alignment: .leading, spacing: 1) {
                Text((event.country?.name ?? event.network).map { "\(event.app ?? "Packet") to \($0)" } ?? "\(event.app ?? "App"), blocked by you").font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(event.destination).font(.system(size: 11).monospacedDigit()).foregroundStyle(Color.inkMuted)
                    .lineLimit(1).truncationMode(.middle)
                Text(event.outcome).font(.system(size: 11)).foregroundStyle(Color.inkMuted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(event.date, format: .dateTime.hour().minute()).font(.system(size: 11).monospacedDigit()).foregroundStyle(Color.inkMuted)
        }
    }
}
