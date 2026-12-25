struct NetworkSituation: Equatable {
    let networkService: String
    let isProxyReachable: Bool
}

struct AutomaticSwitch {
    private var lastSituation: NetworkSituation?

    mutating func command(for situation: NetworkSituation, currentState: ProxyState) -> ProxyCommand? {
        if situation == lastSituation {
            return nil
        }

        lastSituation = situation

        if situation.isProxyReachable && currentState == .off {
            return .on
        }

        if !situation.isProxyReachable && currentState == .on {
            return .off
        }

        return nil
    }
}

struct NetworkMoveTracker {
    private var confirmedService: String?
    private var unconfirmedService: String?

    mutating func serviceLeftBehind(afterSeeing service: String) -> String? {
        if confirmedService == nil || service == confirmedService {
            confirmedService = service
            unconfirmedService = nil
            return nil
        }

        if service != unconfirmedService {
            unconfirmedService = service
            return nil
        }

        let serviceLeftBehind = confirmedService
        confirmedService = service
        unconfirmedService = nil
        return serviceLeftBehind
    }
}
