import Foundation
import RuzzhoundCore
import os

/// Everything the extension knows: the lists, the user's choice and the log. Both providers and the XPC service share it.
final class FilterEngine: @unchecked Sendable {
    static let shared = FilterEngine()
    static let logger = Logger(subsystem: Identity.filterID, category: "filter")

    private struct State {
        var database: CountryDatabase?
        /// The second list. Protection works without it.
        var extra: CountryDatabase?
        /// Sites whose ending does not give away the country. Protection works without them too.
        var sites: SiteNames?
        /// Only used when the user blocks propaganda sites.
        var propaganda: PropagandaSites?
        var policy = Policy()
        /// Who made the apps that connected lately, by path. Reading a signature for every connection would be slow.
        var appKeys: [String: (key: String, date: Date)] = [:]
        var matcher: Matcher?
        /// Addresses of unblocked sites. The packet filter sees no names, so the connection filter tells it.
        var passes: [IPAddress: String] = [:]
        var log = BlockLog()
        var logNeedsSaving = false
        /// Uninstalling: nothing may be written to disk any more.
        var isErased = false
        var connectionFilterRunning = false
        var packetFilterRunning = false
        var selfTestPassed: Date?
        var connectionSeen: Date?
        var isUpdating = false
        var updateError: String?
        var extraFailed = false
        var lastUpdateAttempt = Date.distantPast

        mutating func rebuildMatcher() {
            matcher = database.map { Matcher(database: $0, extra: extra, enabled: policy.countries) }
        }
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let queue = DispatchQueue(label: "com.leslygarreau.ruzzhound.filter.housekeeping", qos: .utility)
    private var timer: DispatchSourceTimer?

    private let folder = Identity.dataFolder
    private var databaseFile: URL { folder.appendingPathComponent("lists.db") }
    private var extraFile: URL { folder.appendingPathComponent("db-ip.db") }
    private var sitesFile: URL { folder.appendingPathComponent("sites.txt") }
    private var propagandaFile: URL { folder.appendingPathComponent("propaganda.txt") }
    private var policyFile: URL { folder.appendingPathComponent("policy.json") }
    private var logFile: URL { folder.appendingPathComponent("log.json") }

    private init() {
        prepareFolder()

        let database = Self.newest(
            \.updated, saved: { try CountryDatabase(contentsOf: self.databaseFile) }, builtIn: BuiltInLists.load)
        let extra = Self.newest(
            \.updated, saved: { try CountryDatabase(contentsOf: self.extraFile, mayLackCountries: true) },
            builtIn: BuiltInLists.loadExtra)
        let sites = Self.newest(
            \.updated, saved: { try SiteNames(text: String(contentsOf: self.sitesFile, encoding: .utf8)) },
            builtIn: BuiltInLists.loadSites)
        let propaganda = Self.newest(
            \.updated, saved: { try PropagandaSites(text: String(contentsOf: self.propagandaFile, encoding: .utf8)) },
            builtIn: BuiltInLists.loadPropaganda)
        let policy = (try? Policy(contentsOf: policyFile)) ?? Policy()
        let log = (try? JSONDecoder().decode(BlockLog.self, from: Data(contentsOf: logFile))) ?? BlockLog()
        state.withLock {
            $0.database = database
            $0.extra = extra
            $0.sites = sites
            $0.propaganda = propaganda
            $0.policy = policy
            $0.log = log
            $0.logNeedsSaving = $0.log.trim()
            $0.rebuildMatcher()
        }
        startHousekeeping()
    }

    /// Root owns the folder and only root can read it: the log says which addresses apps tried to reach.
    private func prepareFolder() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.setAttributes(
                [.ownerAccountID: 0, .groupOwnerAccountID: 0, .posixPermissions: 0o700], ofItemAtPath: folder.path)
        } catch {
            Self.logger.error("Cannot prepare the data folder: \(error, privacy: .public)")
        }
    }

    /// The saved lists, or the built-in ones when nothing valid is saved or the app shipped newer ones.
    private static func newest<List>(
        _ updated: KeyPath<List, Date>, saved load: () throws -> List, builtIn loadBuiltIn: () throws -> List
    ) -> List? {
        var saved: List?
        do {
            saved = try load()
        } catch CocoaError.fileReadNoSuchFile {
            logger.info("No saved lists yet")
        } catch {
            logger.error("Saved lists refused: \(String(describing: error), privacy: .public)")
        }
        do {
            let builtIn = try loadBuiltIn()
            return saved.map { $0[keyPath: updated] >= builtIn[keyPath: updated] ? $0 : builtIn } ?? builtIn
        } catch {
            logger.fault("Built-in lists refused: \(String(describing: error), privacy: .public)")
            return saved
        }
    }

    // MARK: Filtering

    /// For a packet, which has no name.
    func country(of address: IPAddress) -> Country? {
        guard let country = state.withLock({ $0.matcher })?.country(of: address) else { return nil }
        return state.withLock { $0.passes[address] != nil || $0.policy.isUnblocked(address.description) } ? nil : country
    }

    /// Why a connection is blocked: a country, or a propaganda network when the country is no reason.
    struct Reason {
        var country: Country?
        var network: String?
        /// The address alone would have been fine.
        var isByName: Bool
    }

    /// For a connection.
    func reason(toBlock address: IPAddress?, site: String?) -> Reason? {
        let (matcher, policy, sites, propaganda) = state.withLock { ($0.matcher, $0.policy, $0.sites, $0.propaganda) }
        let byAddress = address.flatMap { matcher?.country(of: $0) }
        let country = byAddress ?? site.flatMap { policy.country(ofSite: $0, in: sites) }
        let network = country == nil ? site.flatMap { policy.network(ofSite: $0, in: propaganda) } : nil
        guard country != nil || network != nil else { return nil }
        if let site, let entry = policy.unblockedEntry(for: site) {
            if let address {
                state.withLock {
                    if $0.passes.count >= 1000 { $0.passes.removeAll() }
                    // The user's own entry, not the name that was visited: that one is forgotten here.
                    $0.passes[address] = entry
                }
            }
            return nil
        }
        if let address, policy.isUnblocked(address.description) { return nil }
        return Reason(country: country, network: network, isByName: byAddress == nil)
    }

    /// A site name can matter, so the filter has to look for it.
    var needsNames: Bool {
        state.withLock { $0.policy.blocksPropaganda || ($0.policy.usesSiteNames && !$0.policy.countries.isEmpty) }
    }
    var hasBlockedApps: Bool { state.withLock { !$0.policy.blockedApps.isEmpty } }

    /// Looks the app's signature up again after ten minutes, in case another app took its place.
    func isBlocked(appAt path: String) -> Bool {
        let known = state.withLock { $0.appKeys[path] }
        let key: String
        if let known, abs(known.date.timeIntervalSinceNow) < 600 {
            key = known.key
        } else {
            key = BlockedApp.key(forPath: path)
            state.withLock {
                if $0.appKeys.count >= 1000 { $0.appKeys.removeAll() }
                $0.appKeys[path] = (key, Date())
            }
        }
        return state.withLock { $0.policy.blocks(appWithKey: key) }
    }

    func record(_ event: BlockedEvent) {
        state.withLock {
            $0.log.record(event)
            $0.logNeedsSaving = true
        }
    }

    func connectionSeen() { state.withLock { $0.connectionSeen = Date() } }
    func selfTestCaught() { state.withLock { $0.selfTestPassed = Date() } }

    func setConnectionFilter(running: Bool) {
        state.withLock {
            $0.connectionFilterRunning = running
            $0.selfTestPassed = nil
            $0.connectionSeen = nil
        }
    }

    func setPacketFilter(running: Bool) { state.withLock { $0.packetFilterRunning = running } }

    // MARK: Requests from the interface

    var status: FilterStatus {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return state.withLock {
            let today = $0.log.today()
            return FilterStatus(
                version: version, connectionFilterRunning: $0.connectionFilterRunning,
                packetFilterRunning: $0.packetFilterRunning, selfTestPassed: $0.selfTestPassed,
                connectionSeen: $0.connectionSeen, policy: $0.policy,
                databaseUpdated: $0.database?.updated,
                isUpdating: $0.isUpdating, updateError: $0.updateError, blockedConnectionsToday: today.connections,
                blockedPacketsToday: today.packets)
        }
    }

    func events(for account: UInt32) -> [BlockedEvent] { state.withLock { $0.log.events(for: account) } }

    func set(_ policy: Policy) throws {
        queue.sync { restoreIfErased() }
        try policy.write(to: policyFile)
        state.withLock {
            $0.policy = policy
            $0.passes = $0.passes.filter { policy.isUnblocked($0.value) }
            $0.rebuildMatcher()
        }
    }

    func clearLog(for account: UInt32) {
        state.withLock {
            $0.log.clear(for: account)
            $0.logNeedsSaving = true
        }
        queue.sync { saveLog() }
    }

    /// Deletes the folder and writes nothing more. The memory goes when macOS removes the extension. If the user cancels
    /// that, the next change of the policy puts everything back.
    func eraseData() {
        queue.sync {
            state.withLock { $0.isErased = true }
            try? FileManager.default.removeItem(at: folder)
        }
    }

    private func restoreIfErased() {
        let lists = state.withLock { state -> (database: CountryDatabase?, extra: CountryDatabase?)? in
            guard state.isErased else { return nil }
            state.isErased = false
            state.logNeedsSaving = true
            return (state.database, state.extra)
        }
        guard let lists else { return }
        prepareFolder()
        try? lists.database?.write(to: databaseFile)
        try? lists.extra?.write(to: extraFile)
        // The site names and the propaganda sites come back with the next update. Until then the ones in memory stay in use.
        saveLog()
    }

    private func save(_ write: () throws -> Void) throws {
        try queue.sync { if !state.withLock({ $0.isErased }) { try write() } }
    }

    // MARK: Updates and saving

    /// Returns nil on success or the reason it failed. The current lists stay in use until the new ones are saved.
    func updateDatabase(onlyExtra: Bool = false) async -> String? {
        let start = state.withLock { state -> State? in
            if state.isUpdating { return nil }
            state.isUpdating = true
            state.lastUpdateAttempt = Date()
            return state
        }
        guard let start else { return "An update is already running." }

        // One source can fail without holding back the others.
        let mainProblem = onlyExtra ? nil : await attempt("IPdeny") {
            let new = try await DatabaseUpdater().update(from: start.database, needed: start.policy.countries)
            try self.save { try new.database.write(to: self.databaseFile) }
            self.state.withLock { $0.database = new.database }
            if let problem = new.problem { throw DatabaseUpdater.Failure(problem) }
        }
        let extraProblem = await attempt("DB-IP") {
            let new = try await DatabaseUpdater().updateExtra(from: start.extra)
            try self.save { try new.write(to: self.extraFile) }
            self.state.withLock { $0.extra = new }
        }
        let sitesProblem = await attempt("Site names") {
            let new = try await DatabaseUpdater().updateSites(from: start.sites)
            try self.save { try Data(new.text.utf8).write(to: self.sitesFile, options: .atomic) }
            self.state.withLock { $0.sites = new.names }
        }
        let propagandaProblem = await attempt("Propaganda sites") {
            let new = try await DatabaseUpdater().updatePropaganda(from: start.propaganda)
            try self.save { try Data(new.text.utf8).write(to: self.propagandaFile, options: .atomic) }
            self.state.withLock { $0.propaganda = new.sites }
        }
        let problems = [mainProblem, extraProblem, sitesProblem, propagandaProblem].compactMap { $0 }
        let reason = problems.isEmpty ? nil : problems.joined(separator: ", ")
        state.withLock {
            $0.rebuildMatcher()
            $0.isUpdating = false
            $0.updateError = reason
            $0.extraFailed = extraProblem != nil || sitesProblem != nil || propagandaProblem != nil
        }
        return reason
    }

    private func attempt(_ source: String, _ update: () async throws -> Void) async -> String? {
        do {
            try await update()
            Self.logger.info("\(source, privacy: .public) list updated")
            return nil
        } catch {
            let reason = (error as? DatabaseUpdater.Failure)?.description ?? error.localizedDescription
            Self.logger.error("\(source, privacy: .public) list not updated: \(reason, privacy: .public)")
            return "\(source): \(reason)"
        }
    }

    /// Local checks only: the network is used once a day, or once an hour while updates keep failing.
    private func startHousekeeping() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(wallDeadline: .now() + 15, repeating: 60, leeway: .seconds(20))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            saveLog()
            let due = state.withLock { state -> (all: Bool, extra: Bool) in
                guard state.connectionFilterRunning, abs(Date().timeIntervalSince(state.lastUpdateAttempt)) >= 3600 else {
                    return (false, false)
                }
                let age = abs(Date().timeIntervalSince(state.database?.updated ?? .distantPast))
                return (age >= DatabaseUpdater.refreshInterval, state.extraFailed)
            }
            if due.all || due.extra { Task { await self.updateDatabase(onlyExtra: !due.all) } }
        }
        timer.resume()
        self.timer = timer
    }

    func saveNow() { queue.sync { saveLog() } }

    private func saveLog() {
        let log = state.withLock { state -> BlockLog? in
            // Old rows also go when nothing new is blocked.
            let removedOldRows = state.log.trim()
            guard state.logNeedsSaving || removedOldRows, !state.isErased else { return nil }
            state.logNeedsSaving = false
            return state.log
        }
        guard let log else { return }
        do {
            try JSONEncoder().encode(log).write(to: logFile, options: .atomic)
        } catch {
            state.withLock { $0.logNeedsSaving = true }
            Self.logger.error("Log not saved: \(error, privacy: .public)")
        }
    }
}
