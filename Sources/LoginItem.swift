import Foundation
import ServiceManagement

enum LoginItemError: LocalizedError {
    case needsApproval

    var errorDescription: String? {
        "Allow wifi-proxy-setting in System Settings > General > Login Items, then save again."
    }
}

enum LoginItem {
    static var isSupported: Bool {
        if #available(macOS 13.0, *) {
            return true
        }

        return false
    }

    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }

        return false
    }

    static func setEnabled(_ shouldBeEnabled: Bool) throws {
        guard #available(macOS 13.0, *), shouldBeEnabled != isEnabled else {
            return
        }

        if !shouldBeEnabled {
            try SMAppService.mainApp.unregister()
            return
        }

        if SMAppService.mainApp.status != .requiresApproval {
            try SMAppService.mainApp.register()
        }

        if SMAppService.mainApp.status == .requiresApproval {
            throw LoginItemError.needsApproval
        }
    }
}
