import Foundation
import Synchronization

/// Answers a test's requests without the network. Each session made by
/// ``StubURLProtocol/session(_:)`` gets its own handler, found through a
/// header the session adds to every request, because Swift Testing runs tests
/// in parallel within one process and a single shared handler would let one
/// test answer another's requests.
final class StubURLProtocol: URLProtocol {
    enum Reply: Sendable {
        case json(String, status: Int = 200)
        case failure(URLError.Code)
        /// Waits before answering, to stand in for a slow server.
        case delayed(Duration, then: String)
    }

    typealias Handler = @Sendable (URLRequest) -> Reply

    private static let headerName = "X-Stub-Session"
    private static let handlers = Mutex<[String: Handler]>([:])

    /// A session whose requests are all answered by `handler`.
    static func session(_ handler: @escaping Handler) -> URLSession {
        let identifier = UUID().uuidString
        self.handlers.withLock { $0[identifier] = handler }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [self.headerName: identifier]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with _: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private var answer: Task<Void, Never>?

    override func startLoading() {
        let request = self.request
        guard let identifier = request.value(forHTTPHeaderField: Self.headerName),
              let handler = Self.handlers.withLock({ $0[identifier] })
        else {
            self.client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }

        switch handler(request) {
        case let .json(body, status):
            self.respond(to: request, body: body, status: status)
        case let .failure(code):
            self.client?.urlProtocol(self, didFailWithError: URLError(code))
        case let .delayed(duration, body):
            nonisolated(unsafe) let this = self
            self.answer = Task {
                try? await Task.sleep(for: duration)
                guard !Task.isCancelled else { return }
                this.respond(to: request, body: body, status: 200)
            }
        }
    }

    override func stopLoading() {
        self.answer?.cancel()
    }

    private func respond(to request: URLRequest, body: String, status: Int) {
        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: status,
                  httpVersion: "HTTP/1.1",
                  headerFields: ["Content-Type": "application/json"]
              )
        else { return }
        self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        self.client?.urlProtocol(self, didLoad: Data(body.utf8))
        self.client?.urlProtocolDidFinishLoading(self)
    }
}
