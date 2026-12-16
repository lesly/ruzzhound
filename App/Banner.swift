import AppKit
import RuzzhoundCore
import SwiftUI

/// Ruzzhound's own notifications, at the top right of the screen. Drawn by us, because macOS fixes the look of its own
/// ones, and because this way nobody has to answer one more permission question during setup.
@MainActor
final class BannerPresenter {
    struct Banner: Equatable {
        var icon: NSImage?
        var title: String
        var message: String
        /// Warnings about the protection itself stay until they are closed.
        var staysOpen = false
    }

    static let shared = BannerPresenter()
    static let size = CGSize(width: 344, height: 84)

    /// Set at launch. Runs when a banner is clicked.
    var onClick: (Banner) -> Void = { _ in }

    private var waiting: [Banner] = []
    private var panel: NSPanel?
    private var timer: Task<Void, Never>?

    func show(_ banner: Banner) {
        guard panel == nil else {
            waiting.append(banner)
            return
        }
        guard let area = NSScreen.main?.visibleFrame else { return }
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false  // the view draws its own, and macOS would add a jagged outline around it
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let view = BannerView(
            banner: banner,
            onHover: { [weak self] isInside in
                if isInside { self?.timer?.cancel() } else { self?.startTimer(banner) }
            },
            onClick: { [weak self] in
                self?.dismiss()
                self?.onClick(banner)
            },
            onClose: { [weak self] in self?.dismiss() })
        let host = NSHostingView(rootView: view)
        panel.contentView = host
        // Room around the banner for its shadow.
        let frame = CGRect(
            x: area.maxX - Self.size.width - 32, y: area.maxY - Self.size.height - 28, width: Self.size.width + 32,
            height: Self.size.height + 32)
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(isStill ? frame : frame.offsetBy(dx: 60, dy: 0), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        animate(0.45) { panel.animator().setFrame(frame, display: true); panel.animator().alphaValue = 1 }
        self.panel = panel
        startTimer(banner)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: "\(banner.title). \(banner.message)", .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    private func startTimer(_ banner: Banner) {
        timer?.cancel()
        guard !banner.staysOpen else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(7))
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    private func dismiss() {
        timer?.cancel()
        guard let closing = panel else { return }
        panel = nil
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        animate(0.25) {
            if !isStill { closing.animator().setFrame(closing.frame.offsetBy(dx: 40, dy: 0), display: true) }
            closing.animator().alphaValue = 0
        } then: { [weak self] in
            closing.orderOut(nil)
            guard let self, !waiting.isEmpty else { return }
            show(waiting.removeFirst())
        }
    }

    private func animate(_ duration: Double, _ changes: @escaping () -> Void, then: @escaping () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
            changes()
        } completionHandler: {
            MainActor.assumeIsolated { then() }
        }
    }
}

struct BannerView: View {
    let banner: BannerPresenter.Banner
    var onHover: (Bool) -> Void = { _ in }
    var onClick: () -> Void = {}
    var onClose: () -> Void = {}
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                // Shortened in the middle, so "was blocked" stays readable after a long name.
                Text(banner.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Text(banner.message).font(.system(size: 11)).foregroundStyle(Color.inkMuted).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let icon = banner.icon {
                Image(nsImage: icon).resizable().interpolation(.high).frame(width: 38, height: 38)
            }
        }
        .padding(.leading, 100)
        .padding(.trailing, 14)
        .frame(width: BannerPresenter.size.width, height: BannerPresenter.size.height)
        .background(alignment: .topLeading) {
            // Larger than the banner, so the dog looks out of its edge.
            Image("Bite").resizable().interpolation(.high).frame(width: 98, height: 98).offset(x: -3, y: 4)
        }
        .background(Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        .foregroundStyle(Color.ink)
        .contentShape(Rectangle())
        .onTapGesture(perform: onClick)
        // Top left like the ones of macOS, since the app icon is on the right.
        .overlay(alignment: .topLeading) {
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Color.inkMuted)
                    .frame(width: 18, height: 18).background(Circle().fill(Color.fill))
            }
            .buttonStyle(PressStyle()).padding(6).opacity(isHovered || banner.staysOpen ? 1 : 0).accessibilityLabel("Close")
        }
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.15)) { isHovered = inside }
            onHover(inside)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onClick)
        .accessibilityAction(named: "Close", onClose)
    }
}
