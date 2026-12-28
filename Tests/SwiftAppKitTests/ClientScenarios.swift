import Foundation
import HTTPTypes
import OpenAPIRuntime
import SwiftAppKit
import Testing

/// Answers each request as a deployed API would, so the scenarios run the generated client's own decoding and the
/// setup's middlewares.
struct AnsweringTransport: ClientTransport {
    let answer: @Sendable (HTTPRequest) throws -> (HTTPResponse, HTTPBody?)

    func send(_ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String) async throws -> (HTTPResponse, HTTPBody?) {
        try answer(request)
    }
}

extension Client {
    init(_ setup: ClientSetup) {
        self.init(
            serverURL: setup.serverURL, configuration: setup.configuration, transport: setup.transport,
            middlewares: setup.middlewares)
    }
}

/// The client the plugin generates from the document beside these scenarios, set up as an app sets up its own.
struct ClientScenarios {
    static let api = URL(string: "https://api.example.com")!

    func client(_ answer: @escaping @Sendable (HTTPRequest) throws -> (HTTPResponse, HTTPBody?)) -> Client {
        Client(ClientSetup(serverURL: Self.api, transport: AnsweringTransport(answer: answer), signedInBy: nil))
    }

    func item(_ api: Client, _ id: String) async throws -> Components.Schemas.Item {
        switch try await api.readItemItemsIdGet(path: .init(id: id)) {
        case .ok(let ok): try ok.body.json
        case .unprocessableContent: throw APIRefusal(status: 422)
        case .undocumented(let status, let payload): throw await APIRefusal(status: status, body: payload.body)
        }
    }

    @Test func aFieldTheAPIWritesAsNullableReachesTheScreenAsAnOptional() async throws {
        // FastAPI writes `note: str | None` as a required union with null, and Go writes nanoseconds.
        let api = client { request in
            let body =
                switch request.path {
                case "/items/null": #"{"name": "bar oil", "note": null, "bought_at": "2026-12-27T10:00:00.123456789Z"}"#
                case "/items/absent": #"{"name": "clothes hamper"}"#
                default: #"{"name": "bark remover", "note": "see https://example.com/bark", "bought_at": null}"#
                }
            return (HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]), HTTPBody(body))
        }

        let null = try await item(api, "null")
        #expect(null.note == nil)
        let bought = try #require(null.boughtAt)
        #expect(abs(bought.timeIntervalSince1970 - 1_798_365_600.123456789) < 0.000_001)

        let absent = try await item(api, "absent")
        #expect(absent.name == "clothes hamper")
        #expect(absent.note == nil)

        #expect(try await item(api, "noted").note == "see https://example.com/bark")
    }

    @Test func eachRefusalShowsTheReasonTheAPIGave() async throws {
        // The document declares FastAPI's default 422, and the API answers its own body for that status too.
        let api = client { request in
            switch request.path {
            case "/items/gone":
                let body = #"{"error": "Conflict", "message": "'i-umbrellas' is not on the list.", "code": "not_needed"}"#
                return (HTTPResponse(status: .conflict), HTTPBody(body))
            case "/items/invalid":
                let body = #"{"error": "Unprocessable Content", "message": "name: Field required"}"#
                return (HTTPResponse(status: .unprocessableContent), HTTPBody(body))
            default:
                return (HTTPResponse(status: .badGateway), HTTPBody("<html>bad gateway</html>"))
            }
        }

        let gone = await #expect(throws: (any Error).self) { try await item(api, "gone") }
        let refusal = APIRefusal(status: 409, message: "'i-umbrellas' is not on the list.", code: "not_needed")
        #expect(APIRefusal.of(try #require(gone)) == refusal)
        #expect(FailureText.of(try #require(gone)) == "'i-umbrellas' is not on the list.")

        let invalid = await #expect(throws: (any Error).self) { try await item(api, "invalid") }
        #expect(FailureText.of(try #require(invalid)) == "name: Field required")

        let unread = await #expect(throws: (any Error).self) { try await item(api, "proxy") }
        #expect(APIRefusal.of(try #require(unread)) == APIRefusal(status: 502))
    }

    @Test func aCallThatNeverReachedTheAPIReadsAsTheTransportsFailure() async throws {
        let api = client { _ in throw URLError(.notConnectedToInternet) }
        let offline = await #expect(throws: (any Error).self) { try await item(api, "any") }
        #expect(FailureText.of(try #require(offline)) == FailureText.of(URLError(.notConnectedToInternet)))
    }

    @Test(arguments: [
        ("2026-12-27T10:00:00Z", 0.0),
        ("2026-12-27T10:00:00.123456+00:00", 0.123456),
        ("2026-12-27T10:00:00.123456789Z", 0.123456789),
        ("2026-12-27T05:00:00.5-05:00", 0.5),
    ])
    func eachAPIsSpellingOfAnInstantReadsAsTheSameMoment(text: String, fraction: Double) throws {
        let date = try RFC3339DateTranscoder().decode(text)
        #expect(abs(date.timeIntervalSince1970 - (1_798_365_600 + fraction)) < 0.000_001)
    }

    @Test func aReadingWithNoOffsetGivesBackItsWallClock() throws {
        let reading = try RFC3339DateTranscoder().decode("2026-12-27T19:30:00")
        let clock = RFC3339DateTranscoder.wallClock(of: reading)
        #expect([clock.year, clock.month, clock.day, clock.hour, clock.minute] == [2026, 12, 27, 19, 30])
    }
}
