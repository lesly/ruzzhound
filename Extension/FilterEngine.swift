import Foundation
import RuzzhoundCore
import os

/// Everything the extension knows: the lists, the user's choice and the log. Both providers and the XPC service share it.
final class FilterEngine: @unchecked Sendable {
    static let shared = FilterEngine()
    static let logger = Logger(subsystem: Identity.filterID, category: "filter")

    private struct State {
        var database: CountryDatabase?
        var policy = Policy()
        var matcher: Matcher?
        var log = BlockLog()
        var logNeedsSaving = false
        var connectionFilterRunning = false
        var packetFilterRunning = false
        var selfTestPassed: Date?
        var connectionSeen: Date?
        var isUpdating = false
        var updateError: String?
        var lastUpdateAttempt = Date.distantPast

        mutating func rebuildMatcher() {
            matcher = database.map { Matcher(database: $0, enabled: policy.countries) }
        }
    }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let queue = DispatchQueue(label: "com.leslygarreau.ruzzhound.filter.housekeeping", qos: .utility)
    private var timer: DispatchSourceTimer?

    private let folder = Identity.dataFolder
    private var databaseFile: URL { folder.appendingPathComponent("lists.db") }
    private var policyFile: URL { folder.appendingPathComponent("policy.json") }
    private var logFile: URL { folder.appendingPathComponent("log.json") }

    private init() {
        // Root owns the folder and only root can read it: the log says which addresses apps tried to reach.
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.setAttributes(
                [.ownerAccountID: 0, .groupOwnerAccountID: 0, .posixPermissions: 0o700], ofItemAtPath: folder.path)
        } catch {
            Self.logger.error("Cannot prepare the data folder: \(error, privacy: .public)")
        }

        let database = Self.loadDatabase(from: databaseFile)
        let policy = (try? Policy(contentsOf: policyFile)) ?? Policy()
        let log = (try? JSONDecoder().decode(BlockLog.self, from: Data(contentsOf: logFile))) ?? BlockLog()
        state.withLock {
            $0.database = database
            $0.policy = policy
            $0.log = log
            $0.log.trim()
            $0.rebuildMatcher()
        }
        startHousekeeping()
    }

    /// The saved lists, or the built-in ones when nothing valid is saved or the app shipped newer ones.
    private static func loadDatabase(from file: URL) -> CountryDatabase? {
        var saved: CountryDatabase?
        do {
            saved = try CountryDatabase(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            logger.info("No saved lists yet")
        } catch {
            logger.error("Saved lists refused: \(String(describing: error), privacy: .public)")
        }
        do {
            let builtIn = try BuiltInLists.load()
            return saved.map { $0.updated >= builtIn.updated ? $0 : builtIn } ?? builtIn
        } catch {
            logger.fault("Built-in lists refused: \(String(describing: error), privacy: .public)")
            return saved
        }
    }

    // MARK: Filtering

    func country(of address: IPAddress) -> Country? {
        state.withLock { $0.matcher }?.country(of: address)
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

    var events: [BlockedEvent] { state.withLock { $0.log.events } }

    func set(_ policy: Policy) throws {
        try policy.write(to: policyFile)
        state.withLock {
            $0.policy = policy
            $0.rebuildMatcher()
        }
    }

    func clearLog() {
        state.withLock {
            $0.log.clear()
            $0.logNeedsSaving = true
        }
        queue.sync { saveLog() }
    }

    /// Deletes the folder, then quits: a fresh start is the only clean state after this.
    func eraseDataAndQuit() {
        queue.async { [folder] in
            try? FileManager.default.removeItem(at: folder)
            exit(0)
        }
    }

    // MARK: Updates and saving

    /// Returns nil on success or the reason it failed. The current lists stay in use until the new ones are saved.
    func updateDatabase() async -> String? {
        let start = state.withLock { state -> (allowed: Bool, database: CountryDatabase?) in
            if state.isUpdating { return (false, nil) }
            state.isUpdating = true
            state.lastUpdateAttempt = Date()
            return (true, state.database)
        }
        guard start.allowed else { return "An update is already running." }

        do {
            let database = try await DatabaseUpdater().update(from: start.database)
            try database.write(to: databaseFile)
            state.withLock {
                $0.database = database
                $0.rebuildMatcher()
                $0.isUpdating = false
                $0.updateError = nil
            }
            Self.logger.info("Country lists updated")
            return nil
        } catch {
            let reason = (error as? DatabaseUpdater.Failure)?.description ?? error.localizedDescription
            Self.logger.error("Country lists not updated: \(reason, privacy: .public)")
            state.withLock {
                $0.isUpdating = false
                $0.updateError = reason
            }
            return reason
        }
    }

    /// Local checks only: the network is used once a day, or once an hour while updates keep failing.
    private func startHousekeeping() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(wallDeadline: .now() + 15, repeating: 60, leeway: .seconds(20))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            saveLog()
            let isDue = state.withLock {
                $0.connectionFilterRunning
                    && abs(Date().timeIntervalSince($0.database?.updated ?? .distantPast)) >= DatabaseUpdater.refreshInterval
                    && abs(Date().timeIntervalSince($0.lastUpdateAttempt)) >= 3600
            }
            if isDue { Task { await self.updateDatabase() } }
        }
        timer.resume()
        self.timer = timer
    }

    func saveNow() { queue.sync { saveLog() } }

    private func saveLog() {
        let log = state.withLock { state -> BlockLog? in
            guard state.logNeedsSaving else { return nil }
            state.logNeedsSaving = false
            state.log.trim()
            return state.log
        }
        guard let log else { return }
        do {
            try JSONEncoder().encode(log).write(to: logFile, options: .atomic)
        } catch {
            Self.logger.error("Log not saved: \(error, privacy: .public)")
        }
    }
}
