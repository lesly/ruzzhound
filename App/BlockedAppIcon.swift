import AppKit
import RuzzhoundCore
import SwiftUI

extension BlockedEvent {
    /// Where the app is, when it is still there.
    var appFile: URL? {
        guard let appPath, FileManager.default.fileExists(atPath: appPath) else { return nil }
        return URL(fileURLWithPath: appPath)
    }

    /// The blocked app's own icon, as Finder shows it. Nil when the app is unknown or no longer there.
    var appIcon: NSImage? {
        appFile.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
}

struct BlockedAppIcon: View {
    let event: BlockedEvent
    let size: CGFloat
    /// Adds a small "no entry" sign in the corner.
    var showsBadge = false

    var body: some View {
        Group {
            if let icon = event.appIcon {
                Image(nsImage: icon).resizable()
                    .overlay(alignment: .bottomTrailing) {
                        if showsBadge { badge.offset(x: 3, y: 2) }
                    }
            } else {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: size * 0.4)).foregroundStyle(Color.bad)
                    .frame(width: size, height: size)
                    .background(Circle().fill(Color.bad.opacity(0.12)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var badge: some View {
        Circle().fill(Color.bad)
            .overlay(Capsule().fill(.white).frame(width: size * 0.22, height: size * 0.07))
            .overlay(Circle().strokeBorder(Color.surface, lineWidth: 1.5))
            .frame(width: size * 0.46, height: size * 0.46)
    }
}
