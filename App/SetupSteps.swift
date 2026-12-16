import SwiftUI

/// The numbered steps of the setup guide: done steps get a check mark, the current one is large and blue.
struct SetupSteps: View {
    enum Outcome { case running, failed, finished }

    let current: Int
    var outcome = Outcome.running
    /// For the small card: only the name of the current step.
    var isCompact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let count = 4

    /// The last step says Protected only once that is proven.
    private func name(_ index: Int) -> String {
        ["Hello", "Switch on", "Allow", outcome == .finished ? "Protected" : "Check"][index - 1]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(1...Self.count, id: \.self) { index in
                VStack(spacing: 4) {
                    circle(index)
                    Text(name(index))
                        .font(.system(size: isCompact ? 11 : 12, weight: index == current ? .semibold : .regular))
                        .foregroundStyle(index <= current ? Color.ink : Color.inkMuted)
                        .opacity(isCompact && index != current ? 0 : 1)
                        .fixedSize()
                }
                .frame(width: isCompact ? 38 : 72)
                if index < Self.count { line(isDone: index < current) }
            }
        }
        .animation(reduceMotion ? nil : Motion.smooth, value: current)
        .accessibilityElement()
        .accessibilityLabel("Step \(current) of \(Self.count): \(name(current))\(outcome == .failed ? ", not finished" : "")")
    }

    private func circle(_ index: Int) -> some View {
        let isDone = index < current || outcome == .finished
        let isCurrent = index == current && !isDone
        let failed = isCurrent && outcome == .failed
        let color = failed ? Color.bad : isDone ? Color.good : isCurrent ? Color.brand : Color.surface
        return ZStack {
            Circle().fill(color.opacity(0.18)).frame(width: 36, height: 36).scaleEffect(isCurrent ? 1 : 0.6)
            Circle().fill(color).frame(width: 28, height: 28)
                .overlay(Circle().strokeBorder(Color.track, lineWidth: isDone || isCurrent ? 0 : 1.5))
            if isDone || failed {
                Image(systemName: failed ? "exclamationmark" : "checkmark")
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Text("\(index)").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isCurrent ? Color.white : Color.inkMuted)
            }
        }
        .frame(width: 36, height: 36)
    }

    private func line(isDone: Bool) -> some View {
        let length: CGFloat = isCompact ? 26 : 44
        return Capsule().fill(Color.track)
            .overlay(alignment: .leading) { Capsule().fill(Color.good).frame(width: isDone ? length : 0) }
            .frame(width: length, height: 3)
            .padding(.top, 16.5)
            .padding(.horizontal, isCompact ? 1 : -8)
    }
}
