import Foundation

var failureCount = 0

func expect<Value: Equatable>(_ actual: Value, _ expected: Value, _ behavior: String) {
    if actual == expected {
        print("ok    \(behavior)")
        return
    }

    failureCount += 1
    print("FAIL  \(behavior): expected \(expected), got \(actual)")
}

func isRejected(host: String, port: String) -> Bool {
    (try? ProxyEndpoint.parse(protocolName: "HTTP", isSelected: true, hostText: host, portText: port)) == nil
}

let bothProtocols = ProxySettings(
    networkService: nil,
    http: ProxyEndpoint(isSelected: true, host: "a.example", port: 80),
    https: ProxyEndpoint(isSelected: true, host: "b.example", port: 8080)
)
var httpOnly = bothProtocols
httpOnly.https.isSelected = false

func state(_ http: String, _ https: String, _ settings: ProxySettings) -> ProxyState {
    ProxyStatus(scriptOutput: "Network: Wi-Fi\nHTTP: \(http)\nHTTPS: \(https)\n").state(for: settings)
}

expect(state("No", "No", bothProtocols), .off, "off when nothing is enabled")
expect(state("Yes a.example:80", "Yes b.example:8080", bothProtocols), .on, "on when both match")
expect(state("Yes a.example:80", "No", httpOnly), .on, "on when only the selected protocol is enabled")
expect(state("Yes x.example:1", "Yes b.example:8080", bothProtocols), .differentProxy(addresses: "HTTP x.example:1, HTTPS b.example:8080"), "different when a host does not match")
expect(state("Yes a.example:80", "No", bothProtocols), .differentProxy(addresses: "HTTP a.example:80"), "different when one of two is missing")
expect(ProxyStatus(scriptOutput: "Network: USB 10/100 LAN\n").networkService, "USB 10/100 LAN", "reads a network name with spaces")

expect(ProxySettings.unconfigured.isConfigured, false, "new install is not configured")
expect(bothProtocols.isConfigured, true, "saved hosts count as configured")
for (host, port) in [("http://a.example", "80"), ("a.example:80", "80"), ("-a", "80"), ("", "80"), ("a.example", "0"), ("a.example", "65536"), ("a.example", "abc")] {
    expect(isRejected(host: host, port: port), true, "rejects host \"\(host)\" port \"\(port)\"")
}
expect(isRejected(host: " a.example ", port: " 65535 "), false, "accepts surrounding spaces")

let settingsFromVersion16 = #"{"http":{"isSelected":true,"host":"a.example","port":80},"https":{"isSelected":true,"host":"b.example","port":8080}}"#
expect(try? JSONDecoder().decode(ProxySettings.self, from: Data(settingsFromVersion16.utf8)), bothProtocols, "keeps settings saved by version 1.6")

exit(failureCount == 0 ? 0 : 1)
