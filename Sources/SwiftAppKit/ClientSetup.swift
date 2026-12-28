import AppLogin
import Foundation
import OpenAPIRuntime

/// What an app's generated `Client` takes, set up as every app sends: RFC 3339 dates with any fraction, each refusal
/// read for the API's reason, and each request signed by the sign-in.
///
/// The generated `Client` type is the app's own, so the app passes these four values to its initializer:
///
/// ```swift
/// extension Client {
///     init(_ setup: ClientSetup) {
///         self.init(
///             serverURL: setup.serverURL, configuration: setup.configuration, transport: setup.transport,
///             middlewares: setup.middlewares)
///     }
/// }
/// ```
public struct ClientSetup: Sendable {
    public let serverURL: URL
    public let configuration: Configuration
    public let transport: any ClientTransport
    public let middlewares: [any ClientMiddleware]

    /// - Parameters:
    ///   - serverURL: The API's address. A generated operation's path is relative to it.
    ///   - transport: How each request is sent: `URLSessionTransport` in the app, a stand-in in a test.
    ///   - login: The sign-in whose token each request carries, or nil for a client that sends none, as a test of the
    ///     client's refusals does.
    public init(serverURL: URL, transport: any ClientTransport, signedInBy login: Login?) {
        self.serverURL = serverURL
        self.configuration = Configuration(dateTranscoder: RFC3339DateTranscoder())
        self.transport = transport
        // The refusal middleware runs first, so it reads the answer after the bearer middleware has handled it.
        self.middlewares = [RefusalMiddleware()] + (login.map { [BearerMiddleware(login: $0)] } ?? [])
    }
}
