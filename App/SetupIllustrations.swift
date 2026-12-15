import SwiftUI

// Small drawings of what macOS shows during setup, with a pointer that acts out the clicks. They repeat while they are
// on screen, because people look back and forth between the guide and System Settings.

/// System Settings > Login Items & Extensions > Network Extensions (macOS 15 and newer).
struct ExtensionListDemo: View {
    var body: some View {
        ClickDemo(stops: [CGPoint(x: 350, y: 66), CGPoint(x: 356, y: 166)]) { clicks in
            VStack(spacing: 0) {
                MockRow(isOurs: false, isOn: true)
                Divider().padding(.leading, 52)
                MockRow(isOurs: true, isOn: clicks >= 1)
                    .background(Color.brand.opacity(0.1))
                Divider().padding(.leading, 52)
                MockRow(isOurs: false, isOn: false)
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    Text("Done")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(height: 24)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.brand))
                        .opacity(clicks >= 1 ? 1 : 0.45)
                }
                .padding(12)
            }
        }
        .accessibilityLabel("Picture of the list in System Settings. The pointer turns on the switch next to Ruzzhound, then clicks Done.")
    }
}

/// System Settings > Privacy & Security (macOS 13 and 14).
struct PrivacyPaneDemo: View {
    var body: some View {
        ClickDemo(stops: [CGPoint(x: 338, y: 100)]) { clicks in
            VStack(alignment: .leading, spacing: 10) {
                Text("Security").font(.system(size: 12, weight: .semibold))
                HStack {
                    Text("System software from application \"Ruzzhound\" was blocked from loading.")
                        .font(.system(size: 12)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 20)
                    MockButton(title: "Allow", isPressed: clicks >= 1)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.brand.opacity(0.1)))
            }
            .padding(16)
            .frame(maxHeight: .infinity)
        }
        .accessibilityLabel("Picture of Privacy and Security. The pointer clicks Allow next to the message about Ruzzhound.")
    }
}

/// The message macOS shows when an app brings a network filter.
struct MessageDemo: View {
    var body: some View {
        ClickDemo(stops: [CGPoint(x: 140, y: 148)], size: CGSize(width: 250, height: 204)) { clicks in
            MockMessage(symbol: "lock.fill", symbolColor: .gray, title: "\"Ruzzhound\" would like to use a new network extension") {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach([210, 196, 120], id: \.self) { Capsule().fill(Color.fill).frame(width: $0, height: 6) }
                }
                .padding(.bottom, 4)
                MockButton(title: "OK", isProminent: true, isPressed: clicks >= 1, width: 222)
                MockButton(title: "Open System Settings", width: 222)
            }
        }
        .accessibilityLabel("Picture of the message. The pointer clicks OK.")
    }
}

/// The question macOS asks the first time a filter is switched on. Allow is the grey button, Don't Allow the blue one.
struct AllowFilterDemo: View {
    var body: some View {
        ClickDemo(stops: [CGPoint(x: 72, y: 142)], size: CGSize(width: 250, height: 166)) { clicks in
            MockMessage(symbol: "network", symbolColor: .brand, title: "\"Ruzzhound\" Would Like to Filter Network Content") {
                Text("All network activity on this Mac may be filtered or monitored.")
                    .font(.system(size: 11)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    MockButton(title: "Allow", isPressed: clicks >= 1, width: 107)
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.good, lineWidth: 2))
                    MockButton(title: "Don't Allow", isProminent: true, width: 107)
                }
            }
        }
        .accessibilityLabel("Picture of the question from macOS. The pointer clicks Allow, the grey button on the left.")
    }
}

/// The top right of the screen, with our icon among the others.
struct MenuBarDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    var body: some View {
        HStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.shield.fill")
                .foregroundStyle(Color.good)
                .padding(5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.good.opacity(0.18)))
                .scaleEffect(isShown || reduceMotion ? 1 : 0.4)
                .opacity(isShown ? 1 : 0)
            Image(systemName: "wifi")
            Image(systemName: "battery.75")
            Image(systemName: "magnifyingglass")
            Text(Date(), format: .dateTime.hour().minute()).font(.system(size: 12, weight: .medium))
        }
        .font(.system(size: 13))
        .foregroundStyle(Color.inkMuted)
        .padding(.horizontal, 14)
        .frame(width: 400, height: 38)
        .card()
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Motion.turnIn.delay(0.5)) { isShown = true }
        }
        .accessibilityElement()
        .accessibilityLabel("The Ruzzhound shield sits at the top right of your screen.")
    }
}

// MARK: Parts

/// Moves a pointer from stop to stop and clicks. `content` gets the number of clicks so far.
private struct ClickDemo<Content: View>: View {
    let stops: [CGPoint]
    var size = CGSize(width: 400, height: 190)
    @ViewBuilder let content: (Int) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moved: CGPoint?
    @State private var isPressed = false
    @State private var clicks = 0

    private var rest: CGPoint { CGPoint(x: size.width * 0.5, y: size.height * 0.5) }

    var body: some View {
        content(clicks)
            .frame(width: size.width, height: size.height)
            .card()
            .overlay(alignment: .topLeading) {
                ZStack {
                    Circle().stroke(Color.brand, lineWidth: 2).frame(width: 34, height: 34)
                        .scaleEffect(isPressed ? 1 : 0.3).opacity(isPressed ? 0.8 : 0)
                    Pointer().fill(.black)
                        .overlay(Pointer().stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)))
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .frame(width: 15, height: 22)
                        .scaleEffect(isPressed ? 0.85 : 1, anchor: .topLeading)
                        .offset(x: 7.5, y: 11)  // the tip, not the middle, is on the target
                }
                .position(moved ?? rest)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .task { await play() }
            .accessibilityElement()
    }

    private func play() async {
        if reduceMotion {
            moved = stops[0]
            return
        }
        do {
            while true {
                try await Task.sleep(for: .seconds(0.6))
                for stop in stops {
                    withAnimation(.easeInOut(duration: 0.7)) { moved = stop }
                    try await Task.sleep(for: .seconds(0.85))
                    withAnimation(Motion.snappy) { isPressed = true }
                    try await Task.sleep(for: .seconds(0.16))
                    withAnimation(Motion.snappy) {
                        isPressed = false
                        clicks += 1
                    }
                    try await Task.sleep(for: .seconds(0.7))
                }
                try await Task.sleep(for: .seconds(1.2))
                withAnimation(.easeInOut(duration: 0.5)) {
                    clicks = 0
                    moved = nil
                }
            }
        } catch {}  // the step changed, so this picture is gone
    }
}

/// The macOS arrow pointer, tip at the top left.
private struct Pointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([(0, 0), (0, 0.78), (0.28, 0.6), (0.47, 1), (0.66, 0.92), (0.48, 0.53), (0.88, 0.53)].map {
            CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height)
        })
        path.closeSubpath()
        return path
    }
}

private struct MockRow: View {
    let isOurs: Bool
    let isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isOurs {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ruzzhound.app").font(.system(size: 12, weight: .medium))
                    Text("Ruzzhound").font(.system(size: 11)).foregroundStyle(Color.inkMuted)
                }
            } else {
                RoundedRectangle(cornerRadius: 7).fill(Color.fill).frame(width: 28, height: 28).padding(1)
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(Color.fill).frame(width: 90, height: 7)
                    Capsule().fill(Color.fill).frame(width: 130, height: 6)
                }
            }
            Spacer()
            Capsule().fill(isOn ? Color.brand : Color.track).frame(width: 34, height: 18)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                }
                .opacity(isOurs ? 1 : 0.35)
                .padding(.trailing, 22)
        }
        .padding(.horizontal, 12)
        .frame(height: 43)
    }
}

/// A macOS message: symbol, title and text on the left, buttons below.
private struct MockMessage<Content: View>: View {
    let symbol: String
    let symbolColor: Color
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(symbolColor))
            Text(title).font(.system(size: 12, weight: .bold)).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MockButton: View {
    let title: String
    var isProminent = false
    var isPressed = false
    var width: CGFloat?

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isProminent ? .white : Color.ink)
            .padding(.horizontal, 14)
            .frame(width: width, height: 26)
            .background(RoundedRectangle(cornerRadius: 7).fill(isProminent ? Color.brand : Color.fill))
            .brightness(isPressed ? -0.1 : 0)
    }
}
