import AppLogin
import Foundation
import Observation

/// Whether the app is signed in, the device code while a sign-in waits for approval, and what a settings screen shows
/// about the sign-in.
///
/// Every sign-out and every new sign-in clears the lists ``LastReads`` kept, then runs ``onKeptListsCleared``. So the
/// next person sees none of the last one's, on disk or in a view model.
@MainActor
@Observable
public final class SessionModel {
    public enum State: Sendable, Equatable {
        case checking
        case signedOut(reason: String?)
        case waitingForApproval(DevicePrompt)
        case signedIn(issuer: URL)
    }

    public private(set) var state: State = .checking

    /// Runs each time the kept lists are cleared. Each view model that holds a list in memory drops it here.
    @ObservationIgnored public var onKeptListsCleared: @MainActor () -> Void = {}

    @ObservationIgnored private let login: Login
    @ObservationIgnored private let lastReads: LastReads
    @ObservationIgnored private var signingIn: Task<Void, Never>?

    public init(login: Login, lastReads: LastReads) {
        self.login = login
        self.lastReads = lastReads
    }

    public var api: URL { login.deployment.api }
    public var clientID: String { login.deployment.clientID }

    public var issuer: URL? {
        if case .signedIn(let issuer) = state { issuer } else { nil }
    }

    public var isSignedIn: Bool { issuer != nil }

    /// Reads the store and sends nothing, so an app signed in months ago opens with no request.
    public func check() async {
        do {
            state = Self.text(try await login.state())
        } catch {
            state = .signedOut(reason: FailureText.of(error))
        }
    }

    /// Starts the device grant. `open` gets the approval page, and the code shows until the person approves.
    public func signIn(open: @escaping @MainActor @Sendable (URL) -> Void) {
        signingIn?.cancel()
        signingIn = Task { [login] in
            do {
                let signedIn = try await login.signIn { prompt in
                    await self.show(prompt, open: open)
                }
                // A read that answered after the last sign-out, or a sign-in that ended by refusal, leaves the last
                // person's lists behind.
                self.clearKeptLists()
                self.state = Self.text(signedIn)
            } catch is CancellationError {
                return
            } catch {
                self.state = .signedOut(reason: FailureText.of(error))
            }
        }
    }

    /// Removes the stored tokens and the kept lists. The lists go even where the tokens could not be removed.
    public func signOut() async {
        signingIn?.cancel()
        do {
            try await login.signOut()
            state = .signedOut(reason: nil)
        } catch {
            state = .signedOut(reason: FailureText.of(error))
        }
        clearKeptLists()
    }

    /// A request found the sign-in ended, so the sign-in shows again.
    public func signInEnded() {
        if case .signedIn = state {
            state = .signedOut(reason: "The sign-in ended. Sign in again to carry on.")
        }
    }

    private func clearKeptLists() {
        lastReads.clear()
        onKeptListsCleared()
    }

    private func show(_ prompt: DevicePrompt, open: @MainActor @Sendable (URL) -> Void) {
        state = .waitingForApproval(prompt)
        open(prompt.browserURL)
    }

    private static func text(_ state: SignInState) -> State {
        switch state {
        case .signedOut: .signedOut(reason: nil)
        case .signedIn(let issuer): .signedIn(issuer: issuer)
        }
    }
}
