import AppKit
import RuzzhoundCore
import ServiceManagement

/// What the interface shows and does. `protection` always comes from what macOS and the extension report.
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var protection = Protection.starting
    @Published private(set) var status: FilterStatus?
    @Published private(set) var events: [BlockedEvent] = []
    @Published private(set) var isUpdatingLists = false
    @Published private(set) var isLaunchedAtLogin = SMAppService.mainApp.status == .enabled
    @Published var errorMessage: String?

    /// Where macOS is waiting for the user during setup.
    enum SetupStage { case notStarted, preparing, systemSettings, allowFilter, checking }
    @Published private(set) var setupStage = SetupStage.notStarted

    /// Apps that probably stopped the self test before it reached our filter. Empty when the test passed.
    @Published private(set) var testBlockers: [OtherFilter] = []

    /// What the user just asked for, shown until macOS has answered.
    @Published private var requestedProtection: Bool?

    private var installation = ExtensionInstaller.State()
    private var isEnabled = false
    private var isInstalling = false
    private var startingUntil = Date.distantPast
    private var isUninstalling = false
    private var visibleViews = 0
    private var refreshLoop: Task<Void, Never>?
    private let notifier = Notifier()

    var isInApplicationsFolder: Bool { Bundle.main.bundlePath.hasPrefix("/Applications/") }
    var needsSetup: Bool { !installation.isInstalled }
    var hasOldLists: Bool { protection == .problem(Protection.oldLists) }
    /// Follows the filter's configuration, so the switch never claims more than macOS accepted.
    var isProtectionOn: Bool { isEnabled && installation.isInstalled }

    init() {}

    #if DEBUG
    /// Made-up data for DebugSnapshots. Never refreshes, and never reaches the real filter.
    private var isSample = false

    init(sample protection: Protection, blockers: [OtherFilter] = []) {
        isSample = true
        isUninstalling = true
        testBlockers = blockers
        self.protection = protection
        isEnabled = protection != .paused
        installation.isInstalled = protection != .permissionRequired
        status = FilterStatus(
            version: "1", connectionFilterRunning: true, packetFilterRunning: true, selfTestPassed: Date(),
            policy: Policy(
                unblocked: ["updates.example.ru"], blockedApps: [BlockedApp(key: "ABCDE12345 com.example.box", name: "Wallpaper Box")]),
            databaseUpdated: Date() - 3 * 3600, blockedConnectionsToday: 12, blockedPacketsToday: 3)
        events = DebugSnapshots.sampleEvents
    }
    #endif

    #if DEBUG
    /// For DebugCommands: new blocks while the log is open.
    func pretend(_ events: [BlockedEvent]) { self.events = events }

    /// For DebugCommands: shows a setup step without touching the filter.
    func pretend(_ stage: SetupStage) {
        isUninstalling = true
        setupStage = stage
    }
    #endif

    /// Moves at once on a click, then follows what macOS reports.
    var isSwitchOn: Bool { requestedProtection ?? isProtectionOn }

    func start() async {
        // After a login the filter may need a moment. Only what is still wrong after that is a problem.
        startingUntil = Date() + 30
        await refresh()
        await updateExtensionIfNeeded()
        startRefreshLoop()
    }

    // MARK: Refresh

    func viewAppeared() {
        guard !isUninstalling else { return }
        visibleViews += 1
        startRefreshLoop()
    }

    func viewDisappeared() { visibleViews = max(0, visibleViews - 1) }

    /// Every 2 seconds while a window is open, otherwise once a minute to keep the icon honest. Local calls only.
    /// With notifications on, it also looks at the log every 10 seconds, so they do not come late.
    private func startRefreshLoop() {
        refreshLoop?.cancel()
        refreshLoop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await refresh()
                let isBusy = visibleViews > 0 || protection == .starting || protection == .permissionRequired
                if !isBusy, Notifier.tellsAboutBlocks {
                    for _ in 0..<6 where !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(10), tolerance: .seconds(2))
                        await refreshEvents()
                    }
                } else {
                    try? await Task.sleep(for: .seconds(isBusy ? 2 : 60), tolerance: .seconds(isBusy ? 0.5 : 15))
                }
            }
        }
    }

    private func refreshEvents() async {
        guard !isUninstalling, installation.isInstalled, let latest = try? await FilterClient.events(), latest != events else { return }
        events = latest
        notifier.announceNew(latest)
    }

    func refresh() async {
        guard !isUninstalling else { return }
        if let state = try? await ExtensionInstaller.state() { installation = state }
        if let enabled = try? await FilterConfiguration.isEnabled() { isEnabled = enabled }

        var fresh: FilterStatus?
        if installation.isInstalled {
            // Also answers while paused, so the country choice and the log stay visible.
            fresh = try? await FilterClient.status()
            let passed = fresh?.selfTestPassed ?? .distantPast
            if fresh?.connectionFilterRunning == true, abs(passed.timeIntervalSinceNow) > 5 * 60 {
                await SelfTest.run()
                fresh = try? await FilterClient.status()
                let blockers = fresh?.selfTestPassed == nil ? OtherFilter.running() : []
                if blockers != testBlockers { testBlockers = blockers }
            }
            if let latest = try? await FilterClient.events(), latest != events { events = latest }
        }
        if let fresh { status = fresh }
        protection = Protection(
            isInstalled: installation.isInstalled, needsApproval: installation.needsApproval, isEnabled: isEnabled,
            isStarting: Date() < startingUntil, status: fresh)
        notifier.update(protection: protection, events: events)
    }

    // MARK: Protection

    func setProtection(_ on: Bool) async {
        // A second click while macOS waits for an answer must not start a second request.
        guard !isInstalling, setupStage != .allowFilter else { return }
        requestedProtection = on
        defer {
            requestedProtection = nil
            setupStage = .notStarted
        }
        await perform {
            if on {
                self.setupStage = self.installation.isInstalled ? .checking : .preparing
                if !self.installation.isInstalled { try await self.install() }
                let isAllowed = try await FilterConfiguration.exists()
                self.setupStage = isAllowed ? .checking : .allowFilter
                try await FilterConfiguration.setEnabled(true)
                self.setupStage = .checking
                self.startingUntil = Date() + 12
                await self.waitUntilStarted()
                try await self.refreshOldLists()
            } else {
                try await FilterConfiguration.setEnabled(false)
            }
        }
    }

    /// Gives the filter up to 15 seconds to start and pass its self test.
    private func waitUntilStarted() async {
        for _ in 0..<15 {
            await refresh()
            if protection != .starting { return }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// The lists inside the app get old after a release. Setup fetches new ones before it judges the protection.
    private func refreshOldLists() async throws {
        // The filter may have started an update by itself.
        for _ in 0..<60 where hasOldLists && status?.isUpdating == true {
            try? await Task.sleep(for: .seconds(1))
            await refresh()
        }
        guard hasOldLists else { return }
        do {
            try await FilterClient.updateDatabase()
        } catch {
            // One of the two lists can fail while the main one is fresh.
            await refresh()
            if hasOldLists { throw error }
        }
    }

    private func install() async throws {
        guard !isInstalling else { return }
        isInstalling = true
        defer { isInstalling = false }
        try await ExtensionInstaller.install { [weak self] in
            guard let self else { return }
            installation.needsApproval = true
            setupStage = .systemSettings
            protection = .permissionRequired
        }
        installation = try await ExtensionInstaller.state()
    }

    /// A newer app brings a newer extension. macOS swaps it without asking again.
    private func updateExtensionIfNeeded() async {
        let bundled = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        guard isInApplicationsFolder, installation.isInstalled, installation.version != bundled else { return }
        startingUntil = max(startingUntil, Date() + 20)
        await perform { try await self.install() }
    }

    func setCountry(_ country: Country, blocked: Bool) async {
        await change { if blocked { $0.countries.insert(country) } else { $0.countries.remove(country) } }
    }

    func setSiteNames(_ on: Bool) async { await change { $0.usesSiteNames = on } }
    func setPropaganda(_ on: Bool) async { await change { $0.blocksPropaganda = on } }

    func isUnblocked(_ event: BlockedEvent) -> Bool { status?.policy.isUnblocked(event) == true }
    func setUnblocked(_ event: BlockedEvent, _ on: Bool) async { await change { $0.setUnblocked(event, on) } }
    func setUnblocked(_ destination: String, _ on: Bool) async { await change { $0.setUnblocked(destination, on) } }

    // MARK: Blocked apps

    static let blockAppNote = "It cannot connect to anything outside your Mac then, whatever the country. Quit the app and open it again, because a connection that is already open can finish. You can allow it again here or in Settings."

    /// Who made an app, by path. The log asks for every row it draws.
    private var knownApps: [String: BlockedApp?] = [:]

    /// Nil for parts of macOS and for Ruzzhound, which cannot be blocked.
    private func blockableApp(at path: String) -> BlockedApp? {
        if let known = knownApps[path] { return known }
        let app = BlockedApp(path: path)
        knownApps[path] = .some(app)
        return app
    }

    func canBlock(_ event: BlockedEvent) -> Bool {
        guard event.kind == .connection, let path = event.appPath, event.appFile != nil else { return false }
        return blockableApp(at: path) != nil
    }

    func isBlocked(appAt path: String) -> Bool {
        guard let policy = status?.policy, !policy.blockedApps.isEmpty, let app = blockableApp(at: path) else { return false }
        return policy.blocks(appWithKey: app.key)
    }

    func setBlocked(appAt path: String, _ on: Bool) async {
        guard let app = blockableApp(at: path) else { return }
        await setBlocked(app, on)
    }

    func setBlocked(_ app: BlockedApp, _ on: Bool) async { await change { $0.setBlocked(app, on) } }

    private func change(_ edit: (inout Policy) -> Void) async {
        // Without an answer from the filter the current choice is unknown, and a guess would overwrite it.
        guard var policy = status?.policy else { return }
        edit(&policy)
        // The switch moves at once. The refresh in perform() puts the real value back if the change failed.
        status?.policy = policy
        await perform { try await FilterClient.set(policy) }
    }

    // MARK: Lists and log

    func updateLists() async {
        isUpdatingLists = true
        await perform { try await FilterClient.updateDatabase() }
        isUpdatingLists = false
    }

    func clearLog() async {
        await perform {
            try await FilterClient.clearLog()
            self.events = []
        }
    }

    // MARK: Settings

    func setLaunchAtLogin(_ on: Bool) async {
        await perform {
            if on { try SMAppService.mainApp.register() } else { try await SMAppService.mainApp.unregister() }
        }
        isLaunchedAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Removes the filter, its data and the extension, then moves the app to the Trash. Other apps' filters are untouched.
    func uninstall() async {
        isUninstalling = true
        var erased: Policy?
        do {
            // The filter goes first, so macOS does not start the extension again while its data is being deleted.
            try await FilterConfiguration.remove()
            if installation.isInstalled {
                erased = (try? await FilterClient.status().policy) ?? status?.policy
                try? await FilterClient.eraseData()
                try await ExtensionInstaller.uninstall()
            } else if installation.isPresent {
                // Switched off in System Settings. If macOS cannot remove it now, it goes with the app.
                do { try await ExtensionInstaller.uninstall() } catch where ExtensionInstaller.isCancellation(error) { throw error } catch {}
            }
        } catch is ExtensionInstaller.NeedsRestart {
            // The extension is already off. macOS deletes it at the next restart.
        } catch {
            isUninstalling = false
            // For example the password question was cancelled. This puts the choices and the history back.
            if let erased { try? await FilterClient.set(erased) }
            await refresh()
            errorMessage = "Ruzzhound was not removed\(isProtectionOn ? "" : ", but protection is off now"). \(error.localizedDescription)"
            return
        }
        try? await SMAppService.mainApp.unregister()
        UserDefaults.standard.removePersistentDomain(forName: Identity.appID)
        _ = try? await NSWorkspace.shared.recycle([Bundle.main.bundleURL])
        NSApp.terminate(nil)
    }

    private func perform(_ action: @escaping () async throws -> Void) async {
        #if DEBUG
        if isSample { return }
        #endif
        errorMessage = nil
        do { try await action() } catch { errorMessage = describe(error) }
        await refresh()
    }

    private func describe(_ error: Error) -> String {
        if let failure = error as? DatabaseUpdater.Failure { return failure.description }
        let error = error as NSError
        if error.domain == "OSSystemExtensionErrorDomain", error.code == 3 {
            return "Move Ruzzhound to your Applications folder, then open it again."
        }
        if error.domain == "NEFilterErrorDomain", error.code == 5 {
            return "Your Mac did not get permission to use the filter. Click Try again, then choose Allow."
        }
        return error.localizedDescription
    }
}
