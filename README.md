# swiftappkit

The structure that iPhone apps over one web API each share, as a Swift package. It holds what sits between an app's
screens and its generated OpenAPI client:

- a build plugin that generates the client and keeps each nullable field
- the client's setup: RFC 3339 dates with any fraction, every refusal read for the API's reason, and the sign-in's
  token on each request
- the sentence a screen shows for a failed call
- the sign-in a screen shows, from [swiftapplogin]
- the last list each screen read, kept for a read that fails
- the undo bar's window
- the root view that shows the sign-in until the person signs in, then the app's screens

It carries no color, font or layout. Each app keeps the look of the product it fronts.

## Install

Add the package at its newest tag. While its version is 0.x, a breaking change cuts a minor release, so pin up to the
next minor. In Xcode, that is the "Up to Next Minor Version" rule.

```swift
dependencies: [
    .package(url: "https://github.com/datapointchris/swiftappkit", .upToNextMinor(from: "<newest tag>")),
    // the generated client imports OpenAPIRuntime, so the app's own manifest names it
    .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.13.4"),
],
targets: [
    // the target that holds the generated client
    .target(
        name: "MyAPI",
        dependencies: [.product(name: "OpenAPIRuntime", package: "swift-openapi-runtime")],
        plugins: [.plugin(name: "GenerateClientFromOpenAPI", package: "swiftappkit")]
    ),
    // the target holding the view models
    .target(name: "MyApp", dependencies: ["MyAPI", .product(name: "SwiftAppKit", package: "swiftappkit")]),
]
```

It needs iOS 18 or macOS 15. Everything but `SignInGate` and `APIConnection.onThisPhone` builds and tests on Linux
too, so a desk without Xcode tests an app's view models. A test on Linux builds its connection with
`APIConnection(api:product:store:refreshLock:)` and a `FileTokenStore`.

## Starting from scratch

The target that holds the client keeps two files among its sources:

- `openapi.json`, often a link to the document the API writes and commits
- `openapi-generator-config.yaml`, swift-openapi-generator's config, which generates `types` and `client` and filters
  the operations to the ones the app calls

The app then builds one connection, and passes its client to each view model:

```swift
import MyAPI
import SwiftAppKit

extension Client {
    init(_ setup: ClientSetup) {
        self.init(
            serverURL: setup.serverURL, configuration: setup.configuration, transport: setup.transport,
            middlewares: setup.middlewares)
    }
}

let connection = APIConnection.onThisPhone(api: apiURL, product: "myapp") // signs in as myapp-cli-iphone
let api: any APIProtocol = Client(connection.client)
let lastReads = LastReads.inApplicationSupport()
let session = SessionModel(login: connection.login, lastReads: lastReads)
```

A view model reads through `api`, keeps what it read, and words each failure:

```swift
@MainActor @Observable final class ListModel {
    private(set) var list: ShownList<[Item]>
    @ObservationIgnored var onSignInEnded: @MainActor () -> Void = {}
    @ObservationIgnored private let api: any APIProtocol
    @ObservationIgnored private let lastReads: LastReads

    init(api: any APIProtocol, lastReads: LastReads) {
        self.api = api
        self.lastReads = lastReads
        list = ShownList(last: lastReads.load("items"))
    }

    func read() async {
        do {
            let fresh = LastRead(value: try await api.items(), readAt: Date())
            list.last = fresh
            list.failure = nil
            lastReads.save(fresh.value, as: "items", at: fresh.readAt)
        } catch {
            list.failure = FailureText.of(error, signInEnded: onSignInEnded)
        }
        list.isLoading = false
    }

    func forgetList() {
        list = ShownList()
    }
}
```

The session clears the kept lists at each sign-out and each new sign-in. When a model outlives one sign-in, it drops
the list it holds at the same moment:

```swift
let listModel = ListModel(api: api, lastReads: lastReads)
session.onKeptListsCleared = { [listModel] in listModel.forgetList() }
```

The app's root is a `SignInGate`. It shows the sign-in until the person signs in, then the screens, and reads them
again whenever the app comes to the front or the day turns:

```swift
SignInGate(session: session, refresh: { await screens.refresh() }) {
    ProgressView()
} signIn: {
    MySignInView(session: session)
} signedIn: {
    MyTabs(screens: screens)
}
```

## Which type answers which question

| Question | Type |
| --- | --- |
| How does the generated client send? | `ClientSetup` |
| How is the app signed in, and with what client? | `APIConnection` |
| Why did the API refuse? | `APIRefusal`, read by `RefusalMiddleware` |
| What does the screen say about a failed call? | `FailureText` |
| Is the person signed in, or waiting on a code? | `SessionModel` |
| What did this screen read last, and when? | `LastReads`, `LastRead`, `ShownList` |
| Can the last write still be taken back? | `UndoSlot` |
| Which view shows now? | `SignInGate` |

## A nullable field stays in the generated client

FastAPI writes `note: str | None` as `anyOf: [{"type": "string"}, {"type": "null"}]`, and a Go reflector that marks a
nullable field writes the same union. swift-openapi-generator supports no null schema, so its own plugin drops each
such field from the type it generates. `GenerateClientFromOpenAPI` first rewrites each such union as the optional of
its other members, and leaves the field out of `required`. The generator then declares the field optional, which
decodes a null and an absent field alike. The API's document is unchanged.

## Every refusal reads as the API's reason

`RefusalMiddleware` throws each answer outside 2xx as an `APIRefusal` before the client decodes it. It reads a body
shaped `{"error": <status phrase>, "message": <reason>, "code": <reason id>}`, where `message` and `code` may be
absent. A document often declares a framework's default error shape, such as FastAPI's 422, while the API answers its
own. Reading every refusal in one place gives each screen the API's words, whatever the document declares. A body it
cannot read leaves the status alone: "The API answered 502."

## What it deliberately does not do

- **No look.** No color, font, size or layout lives here, so no two apps look alike by accident.
- **No queue of failed writes.** A screen that writes puts its row back where a write fails, and says why. An app
  that must deliver every write, such as one that records while offline, keeps its own outbox under its own rules.
- **No screens.** The app draws the sign-in, the tabs and every list.

[swiftapplogin]: https://github.com/datapointchris/swiftapplogin
