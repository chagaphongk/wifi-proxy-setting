import CFNetwork
import Foundation

final class ProxyTester {
    private let httpTestURL: URL
    private let httpsTestURL: URL
    private let timeoutInSeconds: TimeInterval = 8

    init(
        httpTestURL: URL = URL(string: "http://captive.apple.com/hotspot-detect.html")!,
        httpsTestURL: URL = URL(string: "https://www.apple.com/")!
    ) {
        self.httpTestURL = httpTestURL
        self.httpsTestURL = httpsTestURL
    }

    func test(_ settings: ProxySettings, completion: @escaping ([String]) -> Void) {
        let pendingTests = DispatchGroup()
        var httpResult: String?
        var httpsResult: String?

        if settings.http.isSelected {
            pendingTests.enter()
            request(httpTestURL, through: settings.http) { result in
                httpResult = "HTTP: \(result)"
                pendingTests.leave()
            }
        }

        if settings.https.isSelected {
            pendingTests.enter()
            request(httpsTestURL, through: settings.https) { result in
                httpsResult = "HTTPS: \(result)"
                pendingTests.leave()
            }
        }

        pendingTests.notify(queue: .main) {
            completion([httpResult, httpsResult].compactMap { $0 })
        }
    }

    private func request(_ url: URL, through endpoint: ProxyEndpoint, completion: @escaping (String) -> Void) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeoutInSeconds
        configuration.timeoutIntervalForResource = timeoutInSeconds
        configuration.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable: 1,
            kCFNetworkProxiesHTTPProxy: endpoint.host,
            kCFNetworkProxiesHTTPPort: endpoint.port,
            kCFNetworkProxiesHTTPSEnable: 1,
            kCFNetworkProxiesHTTPSProxy: endpoint.host,
            kCFNetworkProxiesHTTPSPort: endpoint.port,
        ]
        let session = URLSession(configuration: configuration, delegate: nil, delegateQueue: .main)
        session.dataTask(with: url) { _, response, error in
            completion(self.describe(response: response, error: error, endpoint: endpoint))
        }.resume()
        session.finishTasksAndInvalidate()
    }

    private func describe(response: URLResponse?, error: Error?, endpoint: ProxyEndpoint) -> String {
        let isProxyConnectionFailure = (error as NSError?).map(isProxyConnectionFailure) ?? false
        if isProxyConnectionFailure {
            return "failed. Could not connect through \(endpoint.address). The proxy may be unreachable or need a password."
        }

        if let error = error {
            return "failed. \(error.localizedDescription)"
        }

        guard let statusCode = (response as? HTTPURLResponse)?.statusCode else {
            return "failed. No answer."
        }

        if statusCode == 407 {
            return "the proxy asks for a password, which this app does not support."
        }

        let isSuccess = (200..<400).contains(statusCode)
        return isSuccess ? "works" : "failed. The answer was \(statusCode)."
    }

    private func isProxyConnectionFailure(_ error: NSError) -> Bool {
        let proxyConnectionFailures = [
            CFNetworkErrors.cfErrorHTTPProxyConnectionFailure,
            CFNetworkErrors.cfErrorHTTPSProxyConnectionFailure,
        ].map { Int($0.rawValue) }
        return error.domain == kCFErrorDomainCFNetwork as String && proxyConnectionFailures.contains(error.code)
    }
}
