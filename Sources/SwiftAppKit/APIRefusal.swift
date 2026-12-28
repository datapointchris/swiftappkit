import Foundation
import HTTPTypes
import OpenAPIRuntime

/// An answer from the API other than the one the screen asked for, with the reason the API gave.
///
/// It reads a refusal body shaped `{"error": <status phrase>, "message": <reason>, "code": <reason id>}`, where
/// `message` and `code` may be absent.
public struct APIRefusal: Error, Sendable, Equatable {
    public let status: Int
    /// The API's `message`, which says why it refused, or the status alone where it sent none.
    public let message: String
    /// The API's `code`, where it names the reason for a client to branch on.
    public let code: String?

    public init(status: Int, message: String, code: String? = nil) {
        self.status = status
        self.message = message
        self.code = code
    }

    /// A refusal whose body was never read, so its status is all it can say.
    public init(status: Int) {
        self.init(status: status, message: Self.statusOnly(status))
    }

    /// A refusal read from the body the API sent with it.
    public init(status: Int, body: HTTPBody?) async {
        var fields: Fields?
        if let body, let text = try? await String(collecting: body, upTo: 64 * 1024) {
            fields = try? JSONDecoder().decode(Fields.self, from: Data(text.utf8))
        }
        self.init(status: status, message: fields?.message ?? Self.statusOnly(status), code: fields?.code)
    }

    /// The refusal inside an error the client threw. The client wraps a middleware's error in a `ClientError`.
    public static func of(_ error: any Error) -> APIRefusal? {
        if let refusal = error as? APIRefusal {
            return refusal
        }
        if let client = error as? ClientError {
            return of(client.underlyingError)
        }
        return nil
    }

    private static func statusOnly(_ status: Int) -> String {
        "The API answered \(status)."
    }

    private struct Fields: Decodable {
        var message: String?
        var code: String?

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            message = try? values.decodeIfPresent(String.self, forKey: .message)
            code = try? values.decodeIfPresent(String.self, forKey: .code)
        }

        enum CodingKeys: String, CodingKey {
            case message
            case code
        }
    }
}

/// Throws every answer outside 2xx as an ``APIRefusal`` before the generated client decodes it.
///
/// A document often declares a framework's default error shape, such as FastAPI's 422, while the API answers its
/// own. Reading every refusal here gives each screen the API's reason, whatever the document declared.
public struct RefusalMiddleware: ClientMiddleware {
    public init() {}

    public func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let (response, responseBody) = try await next(request, body, baseURL)
        guard response.status.kind == .successful else {
            throw await APIRefusal(status: response.status.code, body: responseBody)
        }
        return (response, responseBody)
    }
}
