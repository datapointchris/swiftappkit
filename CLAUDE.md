# swiftappkit — Claude Code instructions

A public Swift package, not an app. Its library product is `SwiftAppKit`, and its plugin product is
`GenerateClientFromOpenAPI`. It ships as git tags. Its consumers are iPhone apps, each the client of one web API.

Written to be used by strangers. Treat the public API, the README and the doc comments as the product. A
change that suits one consumer is not automatically right.

The module is `SwiftAppKit`, not `AppKit`, because Apple's macOS framework holds that name and the package builds
for macOS too.

## Layout

| Path | Holds |
| --- | --- |
| `Package.swift` | The package, its platforms, and its dependencies |
| `Plugins/GenerateClientFromOpenAPI/plugin.swift` | The build plugin: the null-union rewrite, then swift-openapi-generator's command line tool |
| `Sources/openapi-null-unions-to-optionals/main.swift` | The rewrite of each union with null as an optional |
| `Sources/SwiftAppKit/ClientSetup.swift` | What a generated `Client` takes: the dates, the transport and the middlewares |
| `Sources/SwiftAppKit/APIConnection.swift` | The sign-in and the client's setup together, and `onThisPhone` |
| `Sources/SwiftAppKit/RFC3339DateTranscoder.swift` | Every RFC 3339 instant with any fraction, and a reading with no offset |
| `Sources/SwiftAppKit/APIRefusal.swift` | `APIRefusal`, and `RefusalMiddleware`, which throws one for each answer outside 2xx |
| `Sources/SwiftAppKit/FailureText.swift` | The sentence a screen shows for a failed call |
| `Sources/SwiftAppKit/SessionModel.swift` | The sign-in state a screen shows |
| `Sources/SwiftAppKit/LastReads.swift` | The last list each screen read, and `ShownList` |
| `Sources/SwiftAppKit/UndoSlot.swift` | The undo bar's window |
| `Sources/SwiftAppKit/SignInGate.swift` | The root view, compiled only where SwiftUI exists |
| `Tests/SwiftAppKitTests/openapi.json` | The fixture document the scenarios' client generates from, written as FastAPI writes one |
| `Tests/SwiftAppKitTests/ClientScenarios.swift` | The generated client through the setup, on a stand-in transport |
| `Tests/SwiftAppKitTests/SessionScenarios.swift` | The stored sign-in, the kept lists and the undo window |

## Constraints that must not regress

- **No color, font or layout.** Each app takes its look from the product it fronts. `SignInGate` takes all three of
  its views from the app for this reason.
- **No product name and no host.** An app passes its API's address and its product name.
- **The core builds and tests on Linux.** SwiftUI sits behind `#if canImport(SwiftUI)`, and the Keychain behind
  `#if canImport(Security)`. Nothing else uses an Apple-only framework.
- **The refusal middleware sits first among the middlewares**, so it reads each answer after the bearer middleware
  has handled it.
- **A refusal body that cannot be read leaves the status alone.** The screen then says "The API answered 502." rather
  than showing a proxy's HTML.
- **The plugin's `generatedFiles` lists every file the generator writes, as its `OutputFileName` does.** The
  generator writes all ten, an empty one where the config leaves its mode out. A file missing from the list is never
  compiled. `Package.swift` pins the generator exactly, because release 1.13.1, a patch, changed that set. So a bump
  edits the pin and the list together.
- **Every sign-out and every new sign-in clears every kept list, and runs `onKeptListsCleared`.** A second person
  signing in on the phone then sees none of the first's. A sign-out clears them even where the token delete fails.
  The sign-in clears them too, because a read that answers after the sign-out writes its list back.
- **Every target builds in the Swift 6 language mode, with no `@unchecked Sendable` and no
  `nonisolated(unsafe)`.**

## The tests

The scenarios use Swift Testing. `ClientScenarios` generates a client from `openapi.json` through the plugin, as an
app's build does. A stand-in `ClientTransport` answers each request as a deployed API would, so the scenarios run the
generated decoding and the setup's middlewares. `SessionScenarios` reads a `FileTokenStore` and a `LastReads` in a
temporary directory of its own.

`swift test` runs them on Linux and macOS. `SignInGate` compiles only on Apple platforms, and the macOS CI job builds
it for the iOS Simulator. No test draws it.

## Dependencies

- **`swiftapplogin` gives `Login`**, which `APIConnection` builds and `SessionModel` drives.
- **`swift-openapi-runtime` gives `ClientMiddleware` and `Configuration`**, which `ClientSetup` fills.
- **`swift-openapi-urlsession` gives `URLSessionTransport`**, the transport an app sends with.
- **`swift-http-types` gives `HTTPRequest` and `HTTPResponse`**, the types a middleware speaks.
- **`swift-openapi-generator` is the plugin's tool**, and no app target links it.

## Releases

Each landing on `main` may cut a tag from its conventional commits. A `fix` cuts a patch and a `feat` cuts a
minor. While the major is 0, a breaking change cuts a minor too, because `release.yml` passes
`allow-initial-development-versions`. So the README tells consumers to pin `.upToNextMinor(from:)`, and a
breaking change reaches only an app that moves its pin.
