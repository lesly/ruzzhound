import SwiftUI

/// The numbered steps at the top of the setup guide: done steps get a check mark, the current one is large and blue.
struct SetupSteps: View {
    let current: Int
    var hasFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let names = ["Hello", "Switch on", "Allow", "Protected"]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(1...Self.names.count, id: \.self) { index in
                VStack(spacing: 6) {
                    circle(index)
                    Text(Self.names[index - 1])
                        .font(.system(size: 12, weight: index == current ? .semibold : .regular))
                        .foregroundStyle(index <= current ? Color.ink : Color.inkMuted)
                }
                .frame(width: 72)
                if index < Self.names.count { line(isDone: index < current) }
            }
        }
        .animation(reduceMotion ? nil : Motion.smooth, value: current)
        .accessibilityElement()
        .accessibilityLabel("Step \(current) of \(Self.names.count): \(Self.names[current - 1])")
    }

    private var isFinished: Bool { current == Self.names.count && !hasFailed }

    private func circle(_ index: Int) -> some View {
        let isDone = index < current || isFinished
        let isCurrent = index == current && !isFinished
        let failed = isCurrent && hasFailed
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
        Capsule().fill(Color.track)
            .overlay(alignment: .leading) { Capsule().fill(Color.good).frame(width: isDone ? 44 : 0) }
            .frame(width: 44, height: 3)
            .padding(.top, 16.5)
            .padding(.horizontal, -8)
    }
}
