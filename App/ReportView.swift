import RuzzhoundCore
import SwiftUI

/// Shows exactly what a report contains, before anything is sent.
struct ReportView: View {
    enum Stage: Equatable { case reading, ready(AppReport), sending(AppReport), sent, failed(String, AppReport?) }

    @Environment(\.dismiss) private var dismiss
    let event: BlockedEvent
    var onSent: () -> Void = {}
    @State var stage = Stage.reading

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                BlockedAppIcon(event: event, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stage == .sent ? "Thank you" : "Report \(event.app ?? "this app")?").font(.system(size: 16, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(stage == .sent ? "Your report was counted." : "Help others find out which apps try to reach \(event.country?.name ?? "a blocked country").")
                        .font(.system(size: 12)).foregroundStyle(Color.inkMuted)
                }
            }
            content
            HStack(spacing: 10) {
                Link("See the list", destination: AppReporter.listURL).font(.system(size: 12, weight: .medium))
                Spacer()
                buttons
            }
        }
        .padding(20)
        .frame(width: 440)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .task {
            guard stage == .reading else { return }
            do { stage = .ready(try await AppReporter.report(for: event)) } catch { stage = .failed(error.localizedDescription, nil) }
        }
    }

    @ViewBuilder private var content: some View {
        switch stage {
        case .reading:
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 80)
        case .ready(let report), .sending(let report):
            details(report)
        case .failed(let reason, let report):
            if let report { details(report) }
            Text(reason).font(.system(size: 12)).foregroundStyle(report == nil ? Color.ink : Color.badText)
                .fixedSize(horizontal: false, vertical: true)
        case .sent:
            text("We check an app ourselves before we name it on the website.")
        }
    }

    private func details(_ report: AppReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                row("App", report.app)
                row("Identifier", report.bundle)
                row("Developer", report.developer)
                row("Team", report.team)
                row("Blocked for", report.country.name, isLast: true)
            }
            .card()
            text("**This is all that is sent.** Not the site, not the time, and nothing about you or your Mac.")
            text("We only count reports. We check an app ourselves before we name it on the website.")
        }
    }

    private func row(_ title: String, _ value: String, isLast: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title).foregroundStyle(Color.inkMuted).frame(width: 84, alignment: .leading)
                Text(value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12)).padding(.horizontal, 12).padding(.vertical, 8)
            if !isLast { Rectangle().fill(Color.hairline).frame(height: 1).padding(.leading, 12) }
        }
    }

    private func text(_ message: String) -> some View {
        Text(.init(message)).font(.system(size: 12)).foregroundStyle(Color.inkMuted).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var buttons: some View {
        switch stage {
        case .ready(let report), .failed(_, .some(let report)):
            Button("Cancel") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
            Button("Send report") { send(report) }.buttonStyle(PillButtonStyle(isPrimary: true))
        case .sending:
            ProgressView().controlSize(.small).frame(height: 32)
        case .reading, .failed, .sent:
            Button("Close") { dismiss() }.buttonStyle(PillButtonStyle()).keyboardShortcut(.cancelAction)
        }
    }

    private func send(_ report: AppReport) {
        stage = .sending(report)
        Task {
            do {
                try await AppReporter.send(report)
                AppReporter.markReported(report)
                stage = .sent
                onSent()
            } catch {
                stage = .failed(error.localizedDescription, report)
            }
        }
    }
}
