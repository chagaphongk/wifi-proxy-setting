import Foundation

enum ProxySettingsError: LocalizedError {
    case noProtocolSelected
    case invalidHost(protocolName: String)
    case invalidPort(protocolName: String)
    case invalidBypassEntry(String)

    var errorDescription: String? {
        switch self {
        case .noProtocolSelected:
            return "Select HTTP, HTTPS or both."

        case .invalidHost(let protocolName):
            return "Enter the \(protocolName) host name only, for example proxy.example.com, without http:// or a port."

        case .invalidPort(let protocolName):
            return "Enter a port from 1 to 65535 for \(protocolName)."

        case .invalidBypassEntry(let entry):
            return "\"\(entry)\" cannot be used in Bypass. Enter host names or addresses, for example localhost or *.example.com."
        }
    }
}

struct ProxyEndpoint: Codable, Equatable {
    var isSelected: Bool
    var host: String
    var port: Int

    var address: String { "\(host):\(port)" }
    var selectedAddress: String? { isSelected ? address : nil }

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
    var networkService: String?
    var switchesAutomatically = false
    var bypassEntries: [String]?
    var http: ProxyEndpoint
    var https: ProxyEndpoint

    static let unconfigured = ProxySettings(
        networkService: nil,
        http: ProxyEndpoint(isSelected: true, host: "", port: 8080),
        https: ProxyEndpoint(isSelected: true, host: "", port: 8080)
    )

    var selectedEndpoints: [ProxyEndpoint] {
        [http, https].filter(\.isSelected)
    }

    var isConfigured: Bool {
        !selectedEndpoints.isEmpty && selectedEndpoints.allSatisfy { !$0.host.isEmpty }
    }

    var summary: String {
        [
            http.selectedAddress.map { "HTTP \($0)" },
            https.selectedAddress.map { "HTTPS \($0)" },
        ].compactMap { $0 }.joined(separator: ", ")
    }

    var scriptEnvironment: [String: String] {
        var environment = [
            "WIFI_PROXY_SERVICE": networkService ?? "",
            "WIFI_PROXY_HTTP_SELECTED": http.isSelected ? "yes" : "no",
            "WIFI_PROXY_HTTP_HOST": http.host,
            "WIFI_PROXY_HTTP_PORT": String(http.port),
            "WIFI_PROXY_HTTPS_SELECTED": https.isSelected ? "yes" : "no",
            "WIFI_PROXY_HTTPS_HOST": https.host,
            "WIFI_PROXY_HTTPS_PORT": String(https.port),
        ]
        environment["WIFI_PROXY_BYPASS"] = bypassEntries?.joined(separator: " ")
        return environment
    }
}

extension ProxySettings {
    init(from decoder: Decoder) throws {
        let savedValues = try decoder.container(keyedBy: CodingKeys.self)
        networkService = try savedValues.decodeIfPresent(String.self, forKey: .networkService)
        switchesAutomatically = try savedValues.decodeIfPresent(Bool.self, forKey: .switchesAutomatically) ?? false
        bypassEntries = try savedValues.decodeIfPresent([String].self, forKey: .bypassEntries)
        http = try savedValues.decode(ProxyEndpoint.self, forKey: .http)
        https = try savedValues.decode(ProxyEndpoint.self, forKey: .https)
    }
}

enum ProxySettingsStore {
    private static let settingsKey = "proxySettings"

    static func load() -> ProxySettings {
        guard
            let savedData = UserDefaults.standard.data(forKey: settingsKey),
            let savedSettings = try? JSONDecoder().decode(ProxySettings.self, from: savedData)
        else {
            return .unconfigured
        }

        return savedSettings
    }

    static func save(_ settings: ProxySettings) throws {
        let encodedSettings = try JSONEncoder().encode(settings)
        UserDefaults.standard.set(encodedSettings, forKey: settingsKey)
    }
}
