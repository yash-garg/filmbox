# Filmbox

Native macOS 15+ (Apple Silicon, Swift 6) offline photo editor for Sony `.ARW` and JPEG/HEIC trip folders.

For product intent and UX conventions, read `docs/superpowers/specs/2026-12-29-filmbox-design.md`.

## Build, Test & Release

Run before every commit:

```sh
swiftformat Package.swift Sources Tests   # .swiftformat: tabs, width 2, Swift 6.0
swift test                                # all FilmboxCoreTests must pass
bash scripts/bundle-app.sh                # release build -> build/Filmbox.app
```

Packaging & local install:

```sh
bash scripts/package-dmg.sh 0.1.0                                    # -> build/Filmbox-0.1.0-macos-arm64.dmg
ditto build/Filmbox.app /Applications/Filmbox.app                    # install without rm -rf or launching
```

Commit each logical change separately. Never launch `Filmbox.app` after building unless explicitly asked.

## Architecture Boundaries

- **`Sources/FilmboxCore/`** — pure Swift, zero SwiftUI/AppKit. Owns models, `PhotoSessionState` (value-type edits, filters, timeline history, named versions), `FolderScanner`, `SidecarStore`, `PhotoMetadata`, 3D LUTs, `ImagePipeline` (`+Loading`, `+FilterGraph`, `+Export`), `ThumbnailCache`, `ImageAnalyzer`, and `AutoGrader`. Every core bug fix or feature starts with a failing Swift Testing test in `Tests/FilmboxCoreTests/`.
- **`Sources/FilmboxApp/Platform/`** — isolates all AppKit/Darwin/OSLog glue (`WindowChrome`, `SystemPanels`, `FolderWatcher`, `Log`). Use `FilmboxLog` (`os.Logger`) instead of silent `try?` on I/O failures.
- **`Sources/FilmboxApp/State/`** — `@MainActor @Observable AppState` is the single UI coordinator, split by domain extension (`+Workspace`, `+Preview`, `+Export`, `+Vision`). Keep AppKit panels in `SystemPanels`, never inside state methods.
- **`Sources/FilmboxApp/Views/`** — pure SwiftUI views reading `AppState`. Keep window chrome and large sub-views separated (`TopBarView`, `CanvasStageView`, `CanvasHUDView`).

## Xcode 16.4 / Swift 6.1 CI Invariants

GitHub Actions (`macos-15`) compiles with Xcode 16.4 (macOS 15.5 SDK, Swift 6.1), which is stricter than local macOS 26/27 SDKs:

- Use `@preconcurrency import CoreImage` wherever `CIImage` crosses concurrency domains, and wrap `CIImage` passing across actors in `WorkingImageResult` (`@unchecked Sendable`).
- Keep `[weak self]` (`@MainActor AppState`) inside `@MainActor Task { ... }` and run only `Sendable` work inside `await Task.detached { ... }.value`. Never capture `self` in `Task.detached` or hop back with `MainActor.run`.
- Use `dismantleNSView(_:coordinator:)` for `NSViewRepresentable` cleanup; never use `isolated deinit` (Swift 6.2+ only).

## Pipeline & Data Invariants

- **Originals are read-only:** Edits and edit history persist in `<folder>/.filmbox/edits.json`. On corrupt JSON, back up to `edits.corrupt-<timestamp>.json` before returning empty edits. Exports write to `<folder>/Exports/` with collision-free `-2`/`-3` suffixes; default export format is **PNG**, default `removeLocation` is `false`.
- **No 1 px white export borders:** Always pass images through `scaleToFitLongEdge` or `ensureOpaqueIntegerExtent` (border-clamped, floored integer rect) before `CGImage`/JPEG/HEIF export.
- **CoreImage quirks:**
  - `CITemperatureAndTint` warms JPEGs by raising `neutral.x` while keeping `targetNeutral = (6500, 0)`.
  - `CIColorCubeWithColorSpace` supports dimensions `2...64` only (`CubeParser` rejects `> 64`).
  - `MetalCanvasView` bakes the `CIImage` graph once per edit into a private GPU `MTLTexture` (`rgba16Float` when `hdrEnabled`, `bgra8Unorm` otherwise) so zoom/pan stays at 120 fps.
  - When `hdrEnabled` is on, preserve `> 1.0` specular headroom across 3D LUTs and export JPEG/HEIF with `.hdrImage` gain maps.
- **Backward-compatible `PhotoEdit`:** Any new field on `PhotoEdit` or `LightSettings` must decode via `decodeIfPresent` with a default so existing `.filmbox/edits.json` files stay readable.

## Visual & UX Rules

- **Palette (`Tokens.swift`):** `bg #0F0E0C`, `surface #171613`, `raised #24221E`, `line #2B2924`, `text`/`paper #EFE9DD`, `dim #8F897D`, `faint #5C574E`, `accent #FF5B23`.
- **Color meaning:** Reserve `#FF5B23` strictly for the primary Export/Save button, active crop handles, active thumbnail ring, and edited top-right corner triangle. Use warm paper `#EFE9DD` for selected toggles, switches, and active segmented pills.
- **Controls:** Zero borders on buttons/cards (hierarchy comes from fill); 1 px `line` hairlines only for structural dividers. Use bundled **IBM Plex Sans** for labels and **IBM Plex Mono** with tabular digits for numeric readouts, counters, and EXIF. Plain everyday words everywhere.
- **Navigation:** `↑` / `↓` step through the vertical photo sidebar (clicking a thumbnail never auto-scrolls the list); `Hold Space` compares original; `K` toggles Kept; `⌘Y` toggles Edit History; `⌘C` copies the edited photo.
