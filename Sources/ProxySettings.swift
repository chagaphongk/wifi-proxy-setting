import Foundation

enum ProxySettingsError: LocalizedError {
    case noProtocolSelected
    case invalidHost(protocolName: String)
    case invalidPort(protocolName: String)

    var errorDescription: String? {
        switch self {
        case .noProtocolSelected:
            return "Select HTTP, HTTPS or both."

        case .invalidHost(let protocolName):
            return "Enter the \(protocolName) host name only, for example proxy.example.com, without http:// or a port."

        case .invalidPort(let protocolName):
            return "Enter a port from 1 to 65535 for \(protocolName)."
        }
    }
}

struct ProxyEndpoint: Codable, Equatable {
    var isSelected: Bool
    var host: String
    var port: Int

    var address: String { "\(host):\(port)" }

    static func parse(protocolName: String, isSelected: Bool, hostText: String, portText: String) throws -> ProxyEndpoint {
        let host = hostText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isHostNameOnly = host.range(of: "^[A-Za-z0-9][A-Za-z0-9.-]*$", options: .regularExpression) != nil
        guard isHostNameOnly else {
            throw ProxySettingsError.invalidHost(protocolName: protocolName)
        }

        let trimmedPortText = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = Int(trimmedPortText), (1...65535).contains(port) else {
            throw ProxySettingsError.invalidPort(protocolName: protocolName)
        }

        return ProxyEndpoint(isSelected: isSelected, host: host, port: port)
    }
}

struct ProxySettings: Codable, Equatable {
    var http: ProxyEndpoint
    var https: ProxyEndpoint

    static let exampleDefaults = ProxySettings(
        http: ProxyEndpoint(isSelected: true, host: "proxy.example.com", port: 8080),
        https: ProxyEndpoint(isSelected: true, host: "proxy.example.com", port: 8080)
    )

    var summary: String {
        var selectedAddresses: [String] = []
        if http.isSelected {
            selectedAddresses.append("HTTP \(http.address)")
        }

        if https.isSelected {
            selectedAddresses.append("HTTPS \(https.address)")
        }

        return selectedAddresses.joined(separator: ", ")
    }

    var scriptEnvironment: [String: String] {
        [
            "WIFI_PROXY_HTTP_SELECTED": http.isSelected ? "yes" : "no",
            "WIFI_PROXY_HTTP_HOST": http.host,
            "WIFI_PROXY_HTTP_PORT": String(http.port),
            "WIFI_PROXY_HTTPS_SELECTED": https.isSelected ? "yes" : "no",
            "WIFI_PROXY_HTTPS_HOST": https.host,
            "WIFI_PROXY_HTTPS_PORT": String(https.port),
        ]
    }

    func isActive(inStatus status: String) -> Bool {
        let isHttpReady = !http.isSelected || status.contains("HTTP : Yes")
        let isHttpsReady = !https.isSelected || status.contains("HTTPS: Yes")
        return isHttpReady && isHttpsReady
    }
}

enum ProxySettingsStore {
    private static let settingsKey = "proxySettings"

    static func load() -> ProxySettings {
        guard
            let savedData = UserDefaults.standard.data(forKey: settingsKey),
            let savedSettings = try? JSONDecoder().decode(ProxySettings.self, from: savedData)
        else {
            return .exampleDefaults
        }

        return savedSettings
    }

    static func save(_ settings: ProxySettings) throws {
        let encodedSettings = try JSONEncoder().encode(settings)
        UserDefaults.standard.set(encodedSettings, forKey: settingsKey)
    }
}
