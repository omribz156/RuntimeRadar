import Foundation

public protocol HTTPClient: Sendable {
    func statusCode(for url: URL) async throws -> Int
}

public struct URLSessionHTTPClient: HTTPClient {
    public init() {}

    public func statusCode(for url: URL) async throws -> Int {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 0.8
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }
}

public struct HTTPProbeResult: Equatable, Sendable {
    public var status: ServiceStatus
    public var url: String?
}

public struct HTTPProber: Sendable {
    private let client: HTTPClient

    public init(client: HTTPClient = URLSessionHTTPClient()) {
        self.client = client
    }

    public func probe(host: String, port: Int) async throws -> HTTPProbeResult {
        let normalizedHost = Self.normalizedHost(from: host)

        var components = URLComponents()
        components.scheme = "http"
        components.host = normalizedHost
        components.port = port

        guard let url = components.url else {
            return HTTPProbeResult(status: .local, url: nil)
        }

        do {
            let code = try await client.statusCode(for: url)
            if (200..<500).contains(code) {
                return HTTPProbeResult(status: .live, url: url.absoluteString)
            }
            return HTTPProbeResult(status: .local, url: nil)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            return HTTPProbeResult(status: .local, url: nil)
        }
    }

    private static func normalizedHost(from host: String) -> String {
        guard host.contains(":"),
              !host.hasPrefix("["),
              !host.hasSuffix("]") else {
            return host
        }
        return "[\(host)]"
    }
}
