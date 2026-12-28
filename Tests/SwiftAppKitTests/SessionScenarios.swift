import AppLogin
import Foundation
import SwiftAppKit
import Testing

/// The sign-in a screen shows and what the app keeps between launches, each read from a store of its own.
@MainActor
struct SessionScenarios {
    let directory = FileManager.default.temporaryDirectory.appending(path: "swiftappkit-\(UUID().uuidString)")
    let deployment = Deployment(api: URL(string: "https://api.example.com")!, product: "shopping")

    @Test func aPhoneSignedInMonthsAgoOpensSignedInAndSigningOutForgetsEveryKeptList() async throws {
        let store = FileTokenStore(directory: directory.appending(path: "tokens"))
        let issuer = URL(string: "https://auth.example.com")!
        try store.save(
            TokenSet(issuer: issuer, accessToken: "access", refreshToken: "refresh", expiresAt: .distantPast),
            for: deployment.clientID)
        let lastReads = LastReads(directory: directory.appending(path: "last-reads"))
        lastReads.save(["bar oil", "umbrellas"], as: "shopping", at: Date())

        // The check reads the store and sends nothing, so a session with no network reaches signed in.
        let session = SessionModel(login: Login(deployment: deployment, store: store, refreshLock: nil), lastReads: lastReads)
        let forgotten = Count()
        session.onKeptListsCleared = { forgotten.value += 1 }
        await session.check()
        #expect(session.state == .signedIn(issuer: issuer))
        #expect(lastReads.load("shopping", as: [String].self)?.value == ["bar oil", "umbrellas"])

        await session.signOut()
        #expect(session.state == .signedOut(reason: nil))
        #expect(try store.load(for: deployment.clientID) == nil)
        #expect(lastReads.load("shopping", as: [String].self) == nil)
        #expect(forgotten.value == 1)
    }

    @Test func anUndoOnOfferTakesBackItsWriteOnceAndLapsesAfterItsWindow() async throws {
        let undo = UndoSlot(window: .milliseconds(50))
        let takenBack = Count()
        undo.offer("Checked off bar oil") { takenBack.value += 1 }
        #expect(undo.offer?.text == "Checked off bar oil")
        await undo.take()
        await undo.take()
        #expect(takenBack.value == 1)
        #expect(undo.offer == nil)

        undo.offer("Checked off umbrellas") { takenBack.value += 1 }
        try await Task.sleep(for: .milliseconds(300))
        #expect(undo.offer == nil)
        await undo.take()
        #expect(takenBack.value == 1)
    }
}

@MainActor
final class Count {
    var value = 0
}
