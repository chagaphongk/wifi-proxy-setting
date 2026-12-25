import Foundation
import Network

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

func commands(_ steps: [(service: String, isReachable: Bool, state: ProxyState)]) -> [ProxyCommand?] {
    var automaticSwitch = AutomaticSwitch()
    return steps.map { step in
        let situation = NetworkSituation(networkService: step.service, isProxyReachable: step.isReachable)
        return automaticSwitch.command(for: situation, currentState: step.state)
    }
}

expect(commands([("Wi-Fi", true, .off)]), [.on], "turns on when the proxy is reachable at start")
expect(commands([("Wi-Fi", true, .off), ("Wi-Fi", true, .on), ("Wi-Fi", false, .on)]), [.on, nil, .off], "turns off when the proxy becomes unreachable")
expect(commands([("Wi-Fi", true, .on), ("Wi-Fi", true, .off)]), [nil, nil], "keeps a manual switch off")
expect(commands([("Wi-Fi", false, .off), ("Wi-Fi", false, .on)]), [nil, nil], "keeps a manual switch on")
expect(commands([("Wi-Fi", true, .on), ("LAN", true, .off)]), [nil, .on], "turns on again on a new network")
expect(commands([("Wi-Fi", true, .differentProxy(addresses: "x")), ("Wi-Fi", false, .differentProxy(addresses: "x"))]), [nil, nil], "never touches a different proxy")

func servicesLeftBehind(_ services: [String]) -> [String?] {
    var tracker = NetworkMoveTracker()
    return services.map { tracker.serviceLeftBehind(afterSeeing: $0) }
}

expect(servicesLeftBehind(["LAN", "Wi-Fi", "Wi-Fi", "Wi-Fi"]), [nil, nil, "LAN", nil], "reports a move after seeing the new network twice")
expect(servicesLeftBehind(["LAN", "Wi-Fi", "LAN", "Wi-Fi", "LAN"]), [nil, nil, nil, nil, nil], "ignores a network that only flickers")

expect(BypassList.entries(in: " localhost,*.example.com\n10.0.0.0/8 , "), ["localhost", "*.example.com", "10.0.0.0/8"], "splits the bypass list")
expect((try? BypassList.validated(["localhost", "*.example.com", ".example.com", "169.254/16", "::1"]))?.count, 5, "accepts usual bypass entries")
for entry in ["-flag", "a;b", "a'b", "$(x)", "<local>", "http://a.example"] {
    let isAccepted = (try? BypassList.validated([entry])) != nil
    expect(isAccepted, false, "rejects bypass entry \(entry)")
}

expect(bothProtocols.terminalCommands(bypassEntries: ["localhost", "*.example.com"]), "export http_proxy=http://a.example:80\nexport https_proxy=http://b.example:8080\nexport no_proxy='localhost,.example.com'\n", "builds terminal commands")
expect(httpOnly.terminalCommands(bypassEntries: []), "export http_proxy=http://a.example:80\n", "leaves out what is not used")
expect(bothProtocols.scriptEnvironment["WIFI_PROXY_BYPASS"], nil, "does not pass an unchanged bypass list")

let office = ProxyProfile(name: "Office", settings: bothProtocols)
let client = ProxyProfile(name: "Client", settings: httpOnly)
var profiles = ProxyProfiles(first: office)
profiles.remove(office.id)
expect(profiles.all, [office], "keeps the last profile")
profiles.add(client)
expect(profiles.selected, office, "adding a profile does not switch to it")
profiles.select(UUID())
expect(profiles.selected, office, "ignores an unknown profile")
profiles.select(client.id)
expect(profiles.selected, client, "switches profile")
expect((try? profiles.validatedName(" office ", forProfile: client.id)) == nil, true, "rejects a name already used")
expect((try? profiles.validatedName("  ", forProfile: client.id)) == nil, true, "rejects an empty name")
expect(try? profiles.validatedName(" Client ", forProfile: client.id), "Client", "accepts its own name")
var separated = profiles
separated.keepSeparateBypassLists(systemEntries: ["*.local"])
expect(separated.all.map(\.settings.bypassEntries), [["*.local"], ["*.local"]], "gives each profile its own bypass list")
var single = ProxyProfiles(first: office)
single.keepSeparateBypassLists(systemEntries: ["*.local"])
expect(single.selected.settings.bypassEntries, nil, "leaves a single profile on the system list")

let testDefaultsName = "wifi-proxy-setting-tests-\(UUID().uuidString)"
let testDefaults = UserDefaults(suiteName: testDefaultsName)!
expect(ProxyProfileStore.load(from: testDefaults).selected.settings, .unconfigured, "starts unconfigured")
testDefaults.set(Data(settingsFromVersion16.utf8), forKey: "proxySettings")
expect(ProxyProfileStore.load(from: testDefaults).selected.settings, bothProtocols, "turns older settings into a profile")
try ProxyProfileStore.save(profiles, to: testDefaults)
expect(ProxyProfileStore.load(from: testDefaults), profiles, "remembers the profiles and the selection")
testDefaults.removePersistentDomain(forName: testDefaultsName)
profiles.remove(client.id)
expect(profiles.selected, office, "deleting the profile in use falls back to the first")

let loopbackOnly = NWParameters.tcp
loopbackOnly.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
let fakeProxy = try NWListener(using: loopbackOnly)
fakeProxy.newConnectionHandler = { $0.start(queue: .main) }

func probe(port: Int, completion: @escaping (Bool) -> Void) {
    EndpointProbe(endpoint: ProxyEndpoint(isSelected: true, host: "127.0.0.1", port: port), completion: completion)
        .start(timeoutInSeconds: 3)
}

fakeProxy.stateUpdateHandler = { state in
    guard state == .ready, let port = fakeProxy.port.map({ Int($0.rawValue) }) else {
        return
    }

    probe(port: port) { isReachable in
        expect(isReachable, true, "reaches a listening proxy")
        fakeProxy.stateUpdateHandler = nil
        fakeProxy.cancel()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            probe(port: port) { isReachable in
                expect(isReachable, false, "does not reach a closed port")
                let closedProxy = ProxyEndpoint(isSelected: true, host: "127.0.0.1", port: port)
                let failure = "failed. Could not connect through 127.0.0.1:\(port). The proxy may be unreachable or need a password."
                ProxyTester().test(ProxySettings(http: closedProxy, https: closedProxy)) { results in
                    expect(results.last, "HTTPS: \(failure)", "names the proxy that the test could not reach")
                    exit(failureCount == 0 ? 0 : 1)
                }
            }
        }
    }
}
fakeProxy.start(queue: .main)
DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
    print("FAIL  the reachability tests did not finish")
    exit(1)
}
dispatchMain()
