import AppLogin
import Foundation
import OpenAPIRuntime
import OpenAPIURLSession

/// An app's sign-in to its product's API, and the setup its generated client sends each request with.
public struct APIConnection: Sendable {
    public let login: Login
    public let client: ClientSetup

    /// - Parameters:
    ///   - api: The API's address, which serves its RFC 9728 metadata.
    ///   - product: The product name the sign-in derives its client id from, as `<product>-cli-iphone`.
    ///   - store: Where the tokens persist: the Keychain in the app, a file in a test.
    ///   - refreshLock: The lock the app shares with its extensions, or nil where the app alone uses the store.
    ///   - transport: How each request is sent. A test passes a stand-in.
    public init(
        api: URL, product: String, store: any TokenStore, refreshLock: RefreshLock?,
        transport: any ClientTransport = URLSessionTransport()
    ) {
        let login = Login(deployment: Deployment(api: api, product: product), store: store, refreshLock: refreshLock)
        self.login = login
        self.client = ClientSetup(serverURL: api, transport: transport, signedInBy: login)
    }
}

#if canImport(Security)
    extension APIConnection {
        /// The connection on a phone: its tokens in the Keychain, and its refresh lock in `lockDirectory`.
        ///
        /// - Parameters:
        ///   - keychainAccessGroup: The Keychain access group the app shares with its extensions, or nil for the
        ///     app's own.
        ///   - lockDirectory: Where the refresh lock lives. An app with an extension passes its App Group container,
        ///     so both processes take one lock. The lock creates the directory.
        public static func onThisPhone(
            api: URL, product: String, keychainAccessGroup: String? = nil,
            lockDirectory: URL = URL.applicationSupportDirectory.appending(path: "sign-in", directoryHint: .isDirectory)
        ) -> APIConnection {
            APIConnection(
                api: api, product: product, store: KeychainTokenStore(accessGroup: keychainAccessGroup),
                refreshLock: RefreshLock(directory: lockDirectory))
        }
    }
#endif
