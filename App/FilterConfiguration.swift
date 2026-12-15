import NetworkExtension

/// Ruzzhound's own entry in System Settings > Network > Filters. Other apps' filters are never touched.
@MainActor
enum FilterConfiguration {
    static func isEnabled() async throws -> Bool {
        let manager = NEFilterManager.shared()
        try await manager.loadFromPreferences()
        return manager.providerConfiguration != nil && manager.isEnabled
    }

    /// False until the user has allowed the filter once.
    static func exists() async throws -> Bool {
        let manager = NEFilterManager.shared()
        try await manager.loadFromPreferences()
        return manager.providerConfiguration != nil
    }

    /// The first call makes macOS ask the user to allow Ruzzhound to filter network content.
    static func setEnabled(_ enabled: Bool) async throws {
        let manager = NEFilterManager.shared()
        try await manager.loadFromPreferences()
        if manager.providerConfiguration == nil {
            guard enabled else { return }
            manager.localizedDescription = "Ruzzhound"
        }
        let configuration = manager.providerConfiguration ?? NEFilterProviderConfiguration()
        configuration.filterSockets = true
        configuration.filterPackets = true
        manager.providerConfiguration = configuration
        manager.isEnabled = enabled
        try await manager.saveToPreferences()
    }

    static func remove() async throws {
        let manager = NEFilterManager.shared()
        try await manager.loadFromPreferences()
        if manager.providerConfiguration != nil { try await manager.removeFromPreferences() }
    }
}
