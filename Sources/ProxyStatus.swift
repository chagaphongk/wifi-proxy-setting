import Foundation

enum ProxyState: Equatable {
    case off
    case on
    case differentProxy(addresses: String)
}

struct ProxyStatus: Equatable {
    let networkService: String
    let isNetworkConnected: Bool
    let httpAddress: String?
    let httpsAddress: String?

    init(scriptOutput: String) {
        let outputLines = scriptOutput.components(separatedBy: .newlines)

        func value(after prefix: String) -> String? {
            outputLines.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        }

        networkService = value(after: "Network: ") ?? "Unknown"
        isNetworkConnected = value(after: "Connected: ").map { $0 != "none" } ?? false
        httpAddress = value(after: "HTTP: Yes ")
        httpsAddress = value(after: "HTTPS: Yes ")
    }

    func state(for settings: ProxySettings) -> ProxyState {
        let enabledAddresses = [
            httpAddress.map { "HTTP \($0)" },
            httpsAddress.map { "HTTPS \($0)" },
        ].compactMap { $0 }
        if enabledAddresses.isEmpty {
            return .off
        }

        let isHttpAsConfigured = httpAddress == settings.http.selectedAddress
        let isHttpsAsConfigured = httpsAddress == settings.https.selectedAddress
        if isHttpAsConfigured && isHttpsAsConfigured {
            return .on
        }

        return .differentProxy(addresses: enabledAddresses.joined(separator: ", "))
    }
}
