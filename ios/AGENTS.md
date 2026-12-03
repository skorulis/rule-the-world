# iOS account storage and verification

## Account-only SQL database

- Every table in `AppDatabase` must contain only current-account-linked data. The entire schema is erased and migrated again on logout, including unsynced visits and any future tables.
- Never put device/global settings, static catalogs, region geometry, credentials, or cleanup markers in SQL. Use separate appropriate storage. See `Architecture.md` for the account-boundary contract.
- Use the guarded `AppDatabase.read`/`write` APIs for account operations. Capture `AccountSession.id` before asynchronous work and validate that generation before database mutations, cache/UI publication, and optimistic rollback. Cancellation or matching token strings do not establish account isolation.
- Invalidate the session before logout cleanup. Do not restart capture, sync, or account login while cleanup is incomplete. Location streams, in-memory snapshots, queued notifications, unkeyed profile caches and temporary banner setup must not survive an account boundary.
- A normal relaunch of the same authenticated session must preserve local account data. Logout intentionally discards pending unsynced progress.

## Actor-isolated dependencies

- Do not construct `@MainActor` services in default-argument expressions, including in main-actor initializers and test helpers. Use an optional parameter defaulting to `nil` and construct the fallback inside the initializer body so evaluation stays on the main actor. Knit strips optional markers when generating resolver names, so an optional `AnalyticsService` parameter still receives the registered shared service through `@Resolvable`.

## Player-facing terminology

- Use **Territories** for the region-based collection (world, countries, states, and suburbs), and **rank/ranks** for positions such as King within each territory. Do not call the feature or ranks titles.

- Use **tile/tiles** for individual map units and **territory** for collectively controlled land. Follow the repository README's terminology convention, including accessibility labels, permission prompts, descriptions, and errors. Internal H3 identifiers and API/data keys may retain their existing names.

- Use **maneuver/maneuvers** for the collectible items (infiltrate/defend/explore/attack) and **troops** for the on-tile army strength shown instead of "score". API endpoints (`/api/powerup/*`), JSON keys (`powerups`, `score`, `rivalScore`), DB columns, analytics event names, and web code identifiers still use the old vocabulary — keep them unchanged.

## Verification

- Do not build or launch the app, open Xcode, boot/drive a simulator, or run any tests unless explicitly requested by the user. This includes `xcodebuild`, `swift test`, `xcrun simctl`, and individual test files.
- Write/update Swift Testing coverage as appropriate, but leave execution to the user.
- Verify types, signatures, DI wiring, call sites, task lifetimes and concurrency boundaries by inspection. `git diff --check` and SwiftLint on changed files are allowed.
- When a simulator build is explicitly requested, run from `ios/`: `xcodebuild -project RuleTheWorld.xcodeproj -scheme RuleTheWorld -configuration Debug -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO build`. Do not add `-sdk iphonesimulator`: it can incorrectly build host-side Knit macros against the simulator SDK and cause macro-loading failures.
