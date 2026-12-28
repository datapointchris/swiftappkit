import Foundation
import Observation

/// What the undo bar says while a write can still be taken back.
public struct UndoOffer: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let text: String
}

/// The few seconds after a write in which a tap takes it back. A newer write's offer replaces the one before it, so
/// every screen sharing one slot shows one undo bar.
@MainActor
@Observable
public final class UndoSlot {
    public private(set) var offer: UndoOffer?
    @ObservationIgnored private var action: (@MainActor () async -> Void)?
    @ObservationIgnored private let window: Duration

    public init(window: Duration = .seconds(5)) {
        self.window = window
    }

    /// Offers to take back a write for the slot's window. `undo` runs at most once.
    public func offer(_ text: String, undo: @escaping @MainActor () async -> Void) {
        let offer = UndoOffer(id: UUID(), text: text)
        self.offer = offer
        action = undo
        let window = window
        Task { [weak self] in
            try? await Task.sleep(for: window)
            self?.expire(offer.id)
        }
    }

    /// Takes back the write on offer, once.
    public func take() async {
        guard let action else { return }
        self.action = nil
        offer = nil
        await action()
    }

    public func dismiss() {
        action = nil
        offer = nil
    }

    private func expire(_ id: UUID) {
        if offer?.id == id {
            dismiss()
        }
    }
}
