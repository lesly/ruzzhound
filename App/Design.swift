import AppKit
import SwiftUI

// Colours, motion and controls. Switch, pill button, entrance and number motion are SwiftUI ports of the free (MIT)
// UI Stacks components. See NOTICES.md.

extension Color {
    static let canvas = dynamic(0xF7F7F8, 0x1A1A1A)
    static let surface = dynamic(0xFFFFFF, 0x292929)
    static let ink = dynamic(0x18181B, 0xEDEDED)
    static let inkMuted = dynamic(0x535358, 0xAAAAAF)
    static let inverseInk = dynamic(0xFFFFFF, 0x0A0A0A)
    static let track = dynamic(0xD4D4D8, 0x484848)
    static let fill = dynamic(0xF0F0F2, 0x363636)
    static let hairline = dynamic(0xE7E7EA, 0x363636)
    static let brand = dynamic(0x1E6AF1, 0x216EF4)
    static let good = dynamic(0x12A150, 0x2FBF71)
    static let warn = dynamic(0xC27803, 0xE0A020)
    static let bad = dynamic(0xE5484D, 0xF06464)

    /// Blue and red for text, which needs more contrast than shapes do: at least 4.5 to 1 on every background here.
    static let link = dynamic(0x1A5FDB, 0x7AABFF)
    static let badText = dynamic(0xC22F35, 0xFF8080)

    /// Settings and the log: the page, the quieter parts beside it, and what is selected or points somewhere.
    static let page = dynamic(0xFFFFFF, 0x232323)
    static let side = dynamic(0xF5F6F8, 0x1F1F1F)
    static let hover = dynamic(0xF0F5FF, 0x2C3340)
    static let selected = dynamic(0xE0E9FA, 0x293F65)
    static let selectedInk = dynamic(0x184CAA, 0xC0D8FF)
    static let dangerFill = dynamic(0xFFF1F1, 0x3D2A2C)
    static let clay = dynamic(0x795537, 0xE8C4A0)
    static let clayFill = dynamic(0xE8E0D4, 0x473A32)
    static let moss = dynamic(0x38694E, 0xA1D0B1)
    static let mossFill = dynamic(0xE0E9E3, 0x293E35)

    private static func dynamic(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

enum Motion {
    static let snappy = Animation.interpolatingSpring(stiffness: 520, damping: 34)
    static let smooth = Animation.interpolatingSpring(stiffness: 420, damping: 38)
    static let turnIn = Animation.interpolatingSpring(stiffness: 480, damping: 28)
    static func easeOut(_ duration: Double) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: duration) }
}

/// The thumb springs across and stretches a little while pressed.
struct SpringSwitchStyle: ToggleStyle {
    /// The large switch stands alone, so it only speaks its label.
    var isLarge = false
    var tint = Color.brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                if !isLarge {
                    configuration.label
                    Spacer(minLength: 0)
                }
                // The style below draws the track, because only a button style knows about the press.
                Color.clear.frame(width: width, height: height)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Track(isOn: configuration.isOn, width: width, height: height, tint: tint, reduceMotion: reduceMotion))
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }

    private var width: CGFloat { isLarge ? 46 : 32 }
    private var height: CGFloat { isLarge ? 26 : 18 }

    private struct Track: ButtonStyle {
        let isOn: Bool
        let width: CGFloat
        let height: CGFloat
        let tint: Color
        let reduceMotion: Bool

        func makeBody(configuration: Configuration) -> some View {
            let thumb = height - 4
            configuration.label.overlay(alignment: .trailing) {
                Capsule()
                    .fill(isOn ? tint : Color.track)
                    .frame(width: width, height: height)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Capsule()
                            .fill(.white)
                            .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                            .frame(width: thumb + (configuration.isPressed && !reduceMotion ? 4 : 0), height: thumb)
                            .padding(2)
                    }
                    .animation(reduceMotion ? nil : Motion.snappy, value: isOn)
                    .animation(reduceMotion ? nil : Motion.snappy, value: configuration.isPressed)
            }
        }
    }
}

struct PillButtonStyle: ButtonStyle {
    var isPrimary = false
    var isLarge = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: isLarge ? 15 : 13, weight: .medium))
            .foregroundStyle(isPrimary ? Color.inverseInk : Color.ink)
            .padding(.horizontal, isLarge ? 24 : 14)
            .frame(height: isLarge ? 42 : 32)
            .background(Capsule().fill(isPrimary ? Color.ink : Color.surface).shadow(color: .black.opacity(0.08), radius: 2, y: 1))
            .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: isPrimary ? 0 : 1))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

/// For rows in Settings and in the log.
struct SmallButtonStyle: ButtonStyle {
    /// The main action of a row.
    var isTinted = false
    var ink = Color.ink
    var isDanger = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let isPlain = !isTinted && !isDanger
        configuration.label
            .font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
            .foregroundStyle(isDanger ? Color.badText : isTinted ? Color.selectedInk : ink)
            .padding(.horizontal, 12).frame(height: 27)
            .background(shape.fill(isDanger ? Color.dangerFill : isTinted ? Color.selected : Color.surface))
            .overlay(shape.strokeBorder(Color.track.opacity(isPlain ? 0.7 : 0), lineWidth: 1))
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.85 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

/// A round icon button that fills in under the pointer.
struct IconButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isHovered ? Color.ink : Color.inkMuted)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.fill).opacity(isHovered ? 1 : 0))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { hovering in withAnimation(.easeOut(duration: 0.15)) { isHovered = hovering } }
        .help(title)
        .accessibilityLabel(title)
    }
}

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.snappy, value: configuration.isPressed)
    }
}

/// Counts to a new value in place, on figures of equal width.
struct RollingNumber: View {
    let value: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(value, format: .number)
            .monospacedDigit()
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .animation(Motion.easeOut(0.6), value: value)
    }
}

extension View {
    func card() -> some View {
        background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.surface)
                .shadow(color: .black.opacity(0.05), radius: 3, y: 1.5))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
    }

    /// Fades in while rising out of a slight blur. `order` staggers neighbours.
    func rise(_ order: Int) -> some View { modifier(Rise(order: order)) }
}

private struct Rise: ViewModifier {
    let order: Int
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moves = !isShown && !reduceMotion
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: moves ? 8 : 0)
            .blur(radius: moves ? 4 : 0)
            .onAppear {
                withAnimation(Motion.easeOut(reduceMotion ? 0.15 : 0.42).delay(reduceMotion ? 0 : Double(order) * 0.06)) {
                    isShown = true
                }
            }
    }
}
