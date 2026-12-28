#if canImport(SwiftUI)
    import Foundation
    import SwiftUI

    /// An app's root: the sign-in until the person signs in, then the app's screens, read again each time the app
    /// comes to the front and when the day turns.
    ///
    /// The app draws all three views, so the gate carries no look. It reads the stored sign-in once, which sends no
    /// request, so an app signed in months ago opens straight onto its screens.
    public struct SignInGate<Checking: View, SignIn: View, SignedIn: View>: View {
        @Environment(\.scenePhase) private var scenePhase
        private let session: SessionModel
        private let refresh: @MainActor @Sendable () async -> Void
        private let checking: Checking
        private let signIn: SignIn
        private let signedIn: SignedIn

        /// - Parameters:
        ///   - refresh: Reads every screen's lists. It runs once the person is signed in, each time the app returns to
        ///     the front, and when the day turns.
        ///   - checking: Shown while the stored sign-in is read.
        ///   - signIn: Shown while signed out, and while a code waits for approval.
        ///   - signedIn: The app's screens, such as its tabs.
        public init(
            session: SessionModel,
            refresh: @escaping @MainActor @Sendable () async -> Void,
            @ViewBuilder checking: () -> Checking,
            @ViewBuilder signIn: () -> SignIn,
            @ViewBuilder signedIn: () -> SignedIn
        ) {
            self.session = session
            self.refresh = refresh
            self.checking = checking()
            self.signIn = signIn()
            self.signedIn = signedIn()
        }

        public var body: some View {
            Group {
                switch session.state {
                case .checking:
                    checking
                case .signedOut, .waitingForApproval:
                    signIn
                case .signedIn:
                    signedIn
                }
            }
            .task { [session] in await session.check() }
            .task(id: session.state) { [session, refresh] in
                if session.isSignedIn {
                    await refresh()
                }
            }
            .onChange(of: scenePhase) { [session, refresh] _, phase in
                if phase == .active, session.isSignedIn {
                    Task { await refresh() }
                }
            }
            // A screen showing one day's lists, left open past midnight, reads the new day's.
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { [session, refresh] _ in
                if session.isSignedIn {
                    Task { await refresh() }
                }
            }
        }
    }
#endif
