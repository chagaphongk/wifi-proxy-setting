import Foundation
import Network

final class EndpointProbe {
    private let connection: NWConnection
    private var completion: ((Bool) -> Void)?

    init(endpoint: ProxyEndpoint, completion: @escaping (Bool) -> Void) {
        let directConnection = NWParameters.tcp
        directConnection.preferNoProxies = true
        connection = NWConnection(
            host: NWEndpoint.Host(endpoint.host),
            port: NWEndpoint.Port(rawValue: UInt16(endpoint.port))!,
            using: directConnection
        )
        self.completion = completion
    }

    func start(timeoutInSeconds: TimeInterval) {
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                self.finish(isReachable: true)

            case .waiting, .failed:
                self.finish(isReachable: false)

            default:
                break
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeoutInSeconds) {
            self.finish(isReachable: false)
        }
    }

    private func finish(isReachable: Bool) {
        guard let completion = completion else {
            return
        }

        self.completion = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        completion(isReachable)
    }
}

final class ReachabilityMonitor {
    private let recheckIntervalInSeconds: TimeInterval = 30
    private let retryDelayInSeconds: TimeInterval = 1
    private let probeTimeoutInSeconds: TimeInterval = 3
    private let onResult: (Bool) -> Void
    private var endpoints: [ProxyEndpoint] = []
    private var pathMonitor: NWPathMonitor?
    private var recheckTimer: Timer?
    private var latestCheckNumber = 0

    init(onResult: @escaping (Bool) -> Void) {
        self.onResult = onResult
    }

    func start(endpoints: [ProxyEndpoint]) {
        stop()
        self.endpoints = endpoints
        let pathMonitor = NWPathMonitor()
        pathMonitor.pathUpdateHandler = { [weak self] _ in self?.check() }
        pathMonitor.start(queue: .main)
        self.pathMonitor = pathMonitor
        recheckTimer = Timer.scheduledTimer(withTimeInterval: recheckIntervalInSeconds, repeats: true) { [weak self] _ in
            self?.check()
        }
    }

    func stop() {
        latestCheckNumber += 1
        pathMonitor?.cancel()
        pathMonitor = nil
        recheckTimer?.invalidate()
        recheckTimer = nil
    }

    private func check() {
        latestCheckNumber += 1
        let checkNumber = latestCheckNumber

        probeAllEndpoints { [weak self] isReachable in
            guard let self = self, checkNumber == self.latestCheckNumber else {
                return
            }

            if isReachable {
                self.onResult(true)
                return
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + self.retryDelayInSeconds) { [weak self] in
                self?.confirmUnreachable(checkNumber: checkNumber)
            }
        }
    }

    private func confirmUnreachable(checkNumber: Int) {
        guard checkNumber == latestCheckNumber else {
            return
        }

        probeAllEndpoints { [weak self] isReachable in
            guard let self = self, checkNumber == self.latestCheckNumber else {
                return
            }

            self.onResult(isReachable)
        }
    }

    private func probeAllEndpoints(completion: @escaping (Bool) -> Void) {
        let pendingProbes = DispatchGroup()
        var areAllReachable = true

        for endpoint in endpoints {
            pendingProbes.enter()
            EndpointProbe(endpoint: endpoint) { isReachable in
                areAllReachable = areAllReachable && isReachable
                pendingProbes.leave()
            }.start(timeoutInSeconds: probeTimeoutInSeconds)
        }

        pendingProbes.notify(queue: .main) {
            completion(areAllReachable)
        }
    }
}
