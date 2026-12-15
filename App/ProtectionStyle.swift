import RuzzhoundCore
import SwiftUI

extension Protection {
    var title: String {
        switch self {
        case .active: "Protection active"
        case .paused: "Protection paused"
        case .permissionRequired: "Permission required"
        case .starting: "Starting"
        case .problem: "Needs attention"
        }
    }

    var detail: String {
        switch self {
        case .active: "Selected countries are blocked."
        case .paused: "Nothing is blocked right now."
        case .permissionRequired: "macOS has to allow the Ruzzhound network filter."
        case .starting: "Checking the network filter."
        case .problem(let reason): reason
        }
    }

    var symbol: String {
        switch self {
        case .active: "checkmark.shield.fill"
        case .paused: "shield.slash"
        case .permissionRequired: "lock.shield"
        case .starting: "shield"
        case .problem: "exclamationmark.shield.fill"
        }
    }

    var color: Color {
        switch self {
        case .active: .good
        case .paused, .starting: Color(nsColor: .systemGray)
        case .permissionRequired: .warn
        case .problem: .bad
        }
    }
}
