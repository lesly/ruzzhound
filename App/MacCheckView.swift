import RuzzhoundCore
import SwiftUI

/// "Check my Mac": what the installed apps contain, before they connect anywhere.
struct MacCheckView: View {
    enum Stage { case ready, checking(String), done(MacCheck.Result) }

    @EnvironmentObject private var model: AppModel
    @State var stage = Stage.ready
    @State private var blocking: MacCheck.Finding?
    @State private var work: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
                text(subtitle)
            }
            if case .done(let result) = stage { results(result) }
            HStack {
                text("Everything happens on your Mac. Nothing is sent.")
                Spacer()
                button
            }
        }
        .padding(20)
        .frame(width: 500)
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .onAppear { model.viewAppeared() }
        .onDisappear {
            work?.cancel()
            model.viewDisappeared()
        }
        .alert(
            "Block \(blocking?.name ?? "")?",
            isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), presenting: blocking
        ) { finding in
            Button("Block app") { Task { await model.setBlocked(appAt: finding.file.path, true) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text(AppModel.blockAppNote) }
    }

    private var title: String {
        switch stage {
        case .ready: "Check my Mac"
        case .checking: "Checking your apps"
        case .done(let result):
            result.findings.isEmpty && result.certificates.isEmpty ? "Nothing found" : "Have a look at this"
        }
    }

    private var subtitle: String {
        switch stage {
        case .ready:
            "Looks in your apps for Russian makers and Russian tracking code, and for the certificate of the Russian state. This can take a minute or two."
        case .checking(let name): name
        case .done(let result):
            "\(result.checked) apps checked. This finds what Ruzzhound knows, so it cannot prove that an app has no ties to Russia."
        }
    }

    @ViewBuilder private var button: some View {
        switch stage {
        case .ready: Button("Check now", action: check).buttonStyle(PillButtonStyle(isPrimary: true))
        case .checking: ProgressView().controlSize(.small).frame(height: 32)
        case .done: Button("Check again", action: check).buttonStyle(PillButtonStyle())
        }
    }

    @ViewBuilder private func results(_ result: MacCheck.Result) -> some View {
        ForEach(result.certificates, id: \.self) { name in
            VStack(alignment: .leading, spacing: 4) {
                Text("Your Mac trusts \"\(name)\"").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.badText)
                text("With this certificate the Russian state can pose as any website. To remove it, open Keychain Access, search for this name and delete it.")
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12).card()
        }
        if !result.findings.isEmpty {
            ScrollView {
                VStack(spacing: 8) { ForEach(result.findings) { row($0) } }
            }
            .frame(height: min(CGFloat(result.findings.count) * 84, 340))
            text("An ad blocker can contain the address of a tracker because it blocks it.")
        }
        if let message = model.errorMessage { Text(message).font(.system(size: 12)).foregroundStyle(Color.badText) }
    }

    private func row(_ finding: MacCheck.Finding) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: finding.file.path)).resizable().frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.name).font(.system(size: 13, weight: .medium))
                ForEach(finding.reasons, id: \.self) { text($0) }
            }
            Spacer(minLength: 8)
            Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([finding.file]) }
                .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.link)
                .help("Show in Finder")
            if model.isBlocked(appAt: finding.file.path) {
                Button("Allow app") { Task { await model.setBlocked(appAt: finding.file.path, false) } }.buttonStyle(PillButtonStyle())
            } else {
                Button("Block app") { blocking = finding }.buttonStyle(PillButtonStyle()).disabled(model.needsSetup)
            }
        }
        .padding(12)
        .card()
    }

    private func text(_ message: String) -> some View {
        Text(message).font(.system(size: 12)).foregroundStyle(Color.inkMuted).fixedSize(horizontal: false, vertical: true)
    }

    private func check() {
        stage = .checking("")
        work = Task {
            let result = await MacCheck.run { name in await MainActor.run { stage = .checking(name) } }
            if !Task.isCancelled { stage = .done(result) }
        }
    }
}
