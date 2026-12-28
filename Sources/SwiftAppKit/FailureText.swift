import AppLogin
import Foundation
import OpenAPIRuntime

/// The sentence a screen shows for a failed request.
public enum FailureText {
    public static func of(_ error: any Error) -> String {
        if let refusal = APIRefusal.of(error) {
            return refusal.message
        }
        if let login = error as? AppLoginError {
            return login.localizedDescription
        }
        if let client = error as? ClientError {
            return of(client.underlyingError)
        }
        if let unreached = error as? URLError {
            switch unreached.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "The phone is offline, so the API was not reached."
            case .timedOut:
                return "The API did not answer in time."
            default:
                return unreached.localizedDescription
            }
        }
        // An answer the client cannot decode, such as one from an API whose shape moved ahead of the app.
        if error is DecodingError {
            return "The API's answer could not be read."
        }
        if let described = error as? LocalizedError, let text = described.errorDescription {
            return text
        }
        return "The request failed."
    }

    /// The sentence, after `signInEnded` runs where the failure says the sign-in is gone. A view model calls this
    /// for each failure, so a request that finds the sign-in ended shows the sign-in again.
    @MainActor
    public static func of(_ error: any Error, signInEnded: @MainActor () -> Void) -> String {
        if AppLoginError.requiresSignIn(error) {
            signInEnded()
        }
        return of(error)
    }
}
