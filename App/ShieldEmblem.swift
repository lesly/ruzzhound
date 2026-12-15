import RuzzhoundCore
import SwiftUI

/// The Ruzzhound shield in the colour of the current state. A new state turns in and draws its mark, like the UI Stacks
/// status icon (see NOTICES.md). Each state has its own mark, so it also reads without colour.
struct ShieldEmblem: View {
    let protection: Protection
    var size: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ripple = false

    var body: some View {
        ZStack {
            // One ring spreads out when protection becomes active. It does not repeat.
            Shield().stroke(protection.color, lineWidth: 2)
                .scaleEffect(ripple ? 1.5 : 1)
                .opacity(ripple ? 0 : 0.5)
            Shield()
                .fill(protection.color.gradient)
                .shadow(color: protection.color.opacity(0.3), radius: size / 9, y: size / 18)
            Mark(protection: protection, size: size)
                .id(protection.symbol)
                .transition(.asymmetric(
                    insertion: reduceMotion ? .opacity : .modifier(active: TurnedAway(amount: 1), identity: TurnedAway(amount: 0)),
                    removal: .opacity))
        }
        .frame(width: size * 0.86, height: size)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : Motion.turnIn, value: protection.symbol)
        .onAppear { ripple = true }
        .onChange(of: protection) { new in
            guard new == .active, !reduceMotion else { return }
            ripple = false
            withAnimation(Motion.easeOut(0.9)) { ripple = true }
        }
        .accessibilityHidden(true)
    }

    private struct TurnedAway: ViewModifier {
        let amount: Double
        func body(content: Content) -> some View {
            content.opacity(1 - amount).scaleEffect(1 - 0.45 * amount).rotationEffect(.degrees(-50 * amount))
        }
    }
}

private struct Mark: View {
    let protection: Protection
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDrawn = false

    var body: some View {
        Group {
            switch protection {
            case .active: line([[(0.3, 0.5), (0.44, 0.62), (0.7, 0.36)]])
            case .paused: line([[(0.4, 0.35), (0.4, 0.61)], [(0.6, 0.35), (0.6, 0.61)]])
            case .problem: line([[(0.5, 0.28), (0.5, 0.52)], [(0.5, 0.67), (0.5, 0.671)]])
            case .permissionRequired:
                Image(systemName: "lock.fill").font(.system(size: size * 0.34, weight: .semibold)).foregroundStyle(.white)
                    .offset(y: -size * 0.03)
            case .starting: Spinner().frame(width: size * 0.36, height: size * 0.36).offset(y: -size * 0.03)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.easeOut(0.3).delay(0.07)) { isDrawn = true }
        }
    }

    private func line(_ strokes: [[(CGFloat, CGFloat)]]) -> some View {
        Strokes(strokes: strokes)
            .trim(from: 0, to: isDrawn ? 1 : 0)
            .stroke(.white, style: StrokeStyle(lineWidth: size * 0.085, lineCap: .round, lineJoin: .round))
    }
}

private struct Strokes: Shape {
    let strokes: [[(CGFloat, CGFloat)]]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for stroke in strokes {
            path.addLines(stroke.map { CGPoint(x: rect.width * $0.0, y: rect.height * $0.1) })
        }
        return path
    }
}

/// The only looping animation in the app, shown while the filter starts.
private struct Spinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTurning = false

    var body: some View {
        Circle().trim(from: 0, to: 0.7)
            .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(isTurning ? 360 : 0))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { isTurning = true }
            }
    }
}

/// The same outline as the app icon (scripts/make-icon.swift).
struct Shield: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 284) / 456 * rect.width, y: rect.minY + (790 - y) / 556 * rect.height)
        }
        var path = Path()
        path.move(to: point(512, 790))
        path.addCurve(to: point(740, 706), control1: point(580, 738), control2: point(660, 710))
        path.addLine(to: point(740, 530))
        path.addCurve(to: point(512, 234), control1: point(740, 390), control2: point(640, 286))
        path.addCurve(to: point(284, 530), control1: point(384, 286), control2: point(284, 390))
        path.addLine(to: point(284, 706))
        path.addCurve(to: point(512, 790), control1: point(364, 710), control2: point(444, 738))
        return path
    }
}
