# Architecture
This document records the architectural decisions behind this app.

---

## 1. Use SwiftUI for all UI presentation

Unless a feature can only be built using UIKit, all code should be pure SwiftUI. `HexMapViewRepresentable` is the one sanctioned exception: the hex grid is drawn by an `MKMapView` with a single custom tiled `MKOverlayRenderer`, because SwiftUI `Map` cannot batch-draw hundreds of polygons without stuttering while panning.

---

## 2. Coordinator-based navigation (ASKCoordinator)

- Navigation is driven by [ASKCoordinator](https://github.com/skorulis/ASKCoordinator). Screens are described by `CoordinatorPath` enums (`Scene/Coordinator/MainPath.swift`) and rendered by `CoordinatorPathRenderer` types (`Scene/Coordinator/MainPathRenderer.swift`). The root view is a `CoordinatorView`.
- Renderers are resolved from the DI container (`resolver.mainPathRenderer()`), so adding a path usually means touching `MainPath`, the renderer, and the assembly.

---

## 3. Dependency injection with Knit

- Dependencies are provided by [Knit](https://github.com/skorulis/ASKKnit) (Swinject-based, compile-time safe). There is one module assembly (`Service/App/*Assembly.swift`) which first assembles `ASKCoreAssembly` and then registers app services and view models. The `KnitBuildPlugin` generates type-safe resolver extensions from the assembly listed in `knitconfig.json`.
- View model initializers are marked `@Resolvable` so Knit can generate factory wiring; each view model is registered in `registerViewModels(container:)`.
- `knitconfig.json` must be part of the Xcode project (not just on disk) or the build plugin will not find it. A first successful build may be needed before generated symbols appear.
- Do not reach for singletons or global state; inject through the resolver instead.

---

## 4. Folder layout by responsibility

Sources are grouped by responsibility, not by feature screen:

| Folder | Contents |
|--------|----------|
| `Scene/` | SwiftUI views and their view models, grouped by feature (`Scene/App`, `Scene/Coordinator`, ...) |
| `Model/` | Plain data types and domain models |
| `Service/` | Business logic, API clients, and the Knit assembly (`Service/App`) |
| `Store/` | Persistence (UserDefaults, files, databases) |
| `DesignSystem/` | Reusable, presentational UI components |
| `Util/` | Small cross-cutting helpers |
| `Resource/` | Asset catalogs, fonts, and SwiftGen output |

---

## 5. View models own screen state; views are thin

- Each screen has a view model declared with `@Observable`, owned by the view via `@State`. Anything a view displays or binds is exposed as a `var` property (stored or computed). Methods are reserved for actions (user intents, navigation, async work).
- Views should not call functions just to *read* state (`func title() -> String` is a smell). Async work and navigation requests belong in the view model, not in `.task`/`.onAppear` closures that contain logic.

---

## 6. DesignSystem components are presentational

- Views in `DesignSystem/` take parameters and bindings only. They never own a view model, and every component ships with a `#Preview`.

---

## 7. Testing

- Tests should be created using Swift Testing instead of XCTest.
- Do not build, launch, or run tests unless the user explicitly requests it. Verify changes statically and hand test execution back to the user.

## Account boundaries and SQL storage

- **Every SQL table belongs exclusively to the current authenticated account.** SQLite is a disposable account cache, not storage for global/device preferences or shared resources. Logout erases the entire schema and reruns migrations, including for tables added in the future. Pending, unsynced visits are deliberately discarded.
- Keep static catalogs, bundled region geometry, device/debug preferences, credentials, and cleanup markers outside SQLite. User-keyed banner preferences can persist separately; temporary setup banners and unkeyed profile caches are cleared at logout.
- `AppDatabase.session` is the shared account generation, registered as `AccountSession` through Knit. Invalidate it before stopping capture/sync and erasing SQL. Account work stays disabled until cleanup succeeds and login hydration completes; normal relaunch with a stored continuing session preserves its SQL data.
- Use `AppDatabase.read`/`write` for account operations rather than bypassing the boundary with the raw GRDB writer. These validate the generation on the database queue and when returning results. Logout drains queued writes through GRDB's serialized erase and resets shared in-memory snapshots.
- Async producers must capture the originating session **before** fetching data and validate it before saving or publishing results. A cancellation check or token comparison alone is insufficient: delayed map/profile/upload results and optimistic rollbacks must never write into a later session, even when the token string is unchanged.
- Tracking is enabled only for an authenticated account. Logout stops location/heading updates, significant-change monitoring, walking geofences, stream consumption and sync scheduling. Restart with a fresh location stream; never replay signed-out samples.
- A cleanup-required marker outside SQLite protects interrupted/failed logout. Clear it only after erasure succeeds; block login and retry cleanup if it remains. Launching without credentials also clears orphaned SQL data.
---

## 8. Hex grid uses H3

- The territory grid is [Uber H3](https://h3geo.org) via the `SwiftyH3` Swift package (`HexGridService` is the only type that imports it). A cell's `UInt64` index is its stable identity (`Model/Hex/HexCell`); persistence stores those raw values so the model never depends on the library type.
- Base resolution is 10 (~0.015 km² per hex, ~66 m edge). Zoomed-out views switch to a coarser resolution chosen by `HexZoomPolicy` so the visible tile count stays within a ~400 tile budget; ownership is aggregated to coarser cells by majority vote (`HexOwnershipSnapshot.aggregated(at:)`). Visits are persisted in SQLite via GRDB (`AppDatabase` owns the `DatabaseWriter`; all migrations are registered in one place; records are plain `Model` structs with GRDB conformances in `Store/Database`).
- Visits are captured from real location by `LocationCaptureService`: `LocationService` keeps significant-location-change monitoring always on (it can relaunch a terminated app) and runs standard updates while the app is active or briefly after a walking-geofence exit wakes it in the background (no persistent background location session, so the OS suspends it again quickly); samples stream through an `AsyncStream`. Each fix is gated on accuracy (≤ 100 m), mapped to the res-10 cell, and scored by speed (< 20 km/h → 1, < 50 → 0.5, < 150 → 0.25, else 0; unknown speed → 1) via `VisitScorePolicy`, feeding the existing daily-cap rule in `HexVisit.recordingVisit`. Manual tap capture is kept for DEBUG builds only. Every accepted fix is also appended to the `hexVisitLog` table (time, hex, lat/lng, speed, sample score); a fix in the same hex as the previous row merges in place (max score, min speed, winner's time and position), so the table records one row per cell change and is the future source for syncing visit history.
