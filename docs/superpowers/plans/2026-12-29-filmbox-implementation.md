# Filmbox Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build **Filmbox**, a fast, offline native macOS 15+ photo editor for Sony `.ARW` + JPEG trip folders with 8 calibrated Fujifilm-inspired 33³ 3D LUTs, live CoreImage/Metal editing, and `android-toolbox` styling blended with native macOS UI ergonomics.

**Architecture:** A two-target SwiftPM package at `/Users/yash/Projects/personal/filmbox`: `FilmboxCore` (pure, testable models, folder scanner, sidecar JSON store, 33³ 3D LUT generator & `.cube` parser, and Metal-backed CoreImage `CIRAWFilter` + `CIColorCubeWithColorSpace` pipeline) and `FilmboxApp` (SwiftUI + `MTKView` Metal canvas + native macOS menus/toolbar/sheets styled with `android-toolbox` tokens), packaged into a standalone `Filmbox.app` via `scripts/bundle-app.sh`.

**Tech Stack:** Swift 6, SwiftPM, macOS 15+, SwiftUI, AppKit, CoreImage (`CIRAWFilter`, `CIColorCubeWithColorSpace`), Metal (`MTKView`), ImageIO (`CGImageSource` / `CGImageDestination`), Swift Testing (`Testing` framework).

**Spec:** `/Users/yash/Projects/personal/filmbox/docs/superpowers/specs/2026-12-29-filmbox-design.md`

## Global Constraints

- Platform: macOS 15+ on Apple Silicon, Swift 6 (`swift-tools-version: 6.0`), unsandboxed local `.app` build.
- Zero external runtime dependencies: all RAW decoding, LUT processing, and export use system frameworks (CoreImage, Metal, ImageIO, AppKit, SwiftUI).
- Originals are strictly read-only: edits persist in `<trip-folder>/.filmbox/edits.json`; exports write to `<trip-folder>/Exports/` by default and never overwrite existing files.
- Design tokens (`android-toolbox`): `bg #0F0E0C`, `surface #171613`, `raised #24221E`, `line #2B2924`, `text`/`paper #EFE9DD`, `dim #8F897D`, `faint #5C574E`, `accent #FF5B23` (strictly for primary Export/Save button, active crop handles, active filmstrip ring), `ink #0F0E0C`. Zero borders on controls; 1 px `line` hairlines only for structure. Archivo font with tabular digits (`monospacedDigit`); SF Symbols for icons; native macOS toolbar, menus, `NSOpenPanel`, and Finder reveal.
- Plain human labels everywhere (no jargon or abbreviations).

## Review Focus

1. **Corrupt or missing `.filmbox/edits.json`:** Opening a folder with malformed JSON must not crash; `SidecarStore.load` returns an empty dictionary while leaving the corrupt file intact or recoverable. *(Pinned in Task 1)*
2. **Case-insensitive RAW+JPEG pairing & ignoring `Exports/` / `.filmbox/`:** `DSC001.arw` + `DSC001.JPG` must pair into a single `RAW` shot using `.arw` as source, and subfolders (`Exports/`, `.filmbox/`) must never be scanned as source shots. *(Pinned in Task 2)*
3. **Malformed or non-standard `.cube` LUT files:** Invalid headers, mismatched entry count, or non-finite values must throw `CubeParserError` instead of crashing `CIColorCubeWithColorSpace`. *(Pinned in Task 3)*
4. **Export filename collisions & EXIF/GPS sanitization:** Re-exporting to a folder with an existing file must auto-suffix `-2`, `-3`; exported JPEGs/HEIFs must preserve camera/date EXIF, bake orientation to `1`, encode in sRGB, and strip `{GPS}` when `removeLocation == true`. *(Pinned in Task 4)*
5. **Per-photo Undo/Redo isolation & Copy/Paste Look scope:** Undoing on photo B must not mutate photo A, and pasting a look must copy Look + Light while leaving the target photo's Crop untouched. *(Pinned in Task 6)*

---

### Task 1: SwiftPM Scaffold, Core Models & SidecarStore

**Files:**
- Create: `Package.swift`
- Create: `.gitignore`
- Create: `Sources/FilmboxCore/Models/EditState.swift`
- Create: `Sources/FilmboxCore/Models/ExportSettings.swift`
- Create: `Sources/FilmboxCore/Models/PhotoItem.swift`
- Create: `Sources/FilmboxCore/Storage/SidecarStore.swift`
- Create: `Tests/FilmboxCoreTests/SidecarStoreTests.swift`

**Interfaces:**
- Produces:
  - `enum BuiltInLook: String, Codable, CaseIterable, Sendable` (`.original`, `.classicChrome`, `.classicNeg`, `.provia`, `.velvia`, `.astia`, `.realaAce`, `.nostalgicNeg`, `.acros`) with `var displayName: String`
  - `enum LookID: Hashable, Codable, Sendable` (`.builtIn(BuiltInLook)`, `.custom(name: String, fileName: String)`)
  - `enum GrainLevel: String, Codable, CaseIterable, Sendable` (`.off`, `.fine`, `.medium`, `.heavy`)
  - `enum AspectRatioPreset: String, Codable, CaseIterable, Sendable` (`.free`, `.source`, `.r3x2`, `.r4x5`, `.r1x1`, `.r16x9`)
  - `struct LightSettings: Equatable, Codable, Sendable` (`exposure: Double`, `contrast: Double`, `highlights: Double`, `shadows: Double`, `warmth: Double`, `tint: Double`, `vibrance: Double`, static `.identity`, `var isIdentity: Bool`)
  - `struct NormalizedRect: Equatable, Codable, Sendable` (`x: Double`, `y: Double`, `width: Double`, `height: Double`, static `.full`, `func clamped() -> NormalizedRect`)
  - `struct CropSettings: Equatable, Codable, Sendable` (`rect: NormalizedRect`, `aspect: AspectRatioPreset`, `straightenDegrees: Double`, `quarterTurnsCCW: Int`, `flippedHorizontal: Bool`, static `.identity`, `var isIdentity: Bool`)
  - `struct PhotoEdit: Equatable, Codable, Sendable` (`look: LookID`, `lookStrength: Double`, `grain: GrainLevel`, `light: LightSettings`, `crop: CropSettings`, `kept: Bool`, static `.default`, `var hasEdits: Bool`)
  - `struct ExportSettings: Equatable, Codable, Sendable` (`scope: ExportScope`, `format: ExportFormat`, `quality: ExportQuality`, `maxLongEdge: Int?`, `removeLocation: Bool`)
  - `struct PhotoItem: Identifiable, Equatable, Hashable, Sendable` (`id: String`, `stem: String`, `sourceURL: URL`, `pairedJPEGURL: URL?`, `isRAW: Bool`, `captureDate: Date?`, `pixelWidth: Int`, `pixelHeight: Int`)
  - `struct SidecarStore: Sendable`: `static func sidecarURL(for folderURL: URL) -> URL`, `static func load(from folderURL: URL) -> [String: PhotoEdit]`, `static func save(_ edits: [String: PhotoEdit], to folderURL: URL) throws`

- [ ] **Step 1: Initialize git repo, `.gitignore`, and `Package.swift`**

Run in `/Users/yash/Projects/personal/filmbox`:
```bash
git init
```
Create `.gitignore` (`.build/`, `.swiftpm/`, `.DS_Store`, `build/`, `*.app/`) and `Package.swift` (`swift-tools-version: 6.0`, platform `.macOS(.v15)`, library target `FilmboxCore`, executable target `FilmboxApp` depending on `FilmboxCore` with `.process("Resources")`, test target `FilmboxCoreTests` depending on `FilmboxCore`).

- [ ] **Step 2: Write the failing test in `Tests/FilmboxCoreTests/SidecarStoreTests.swift`**

```swift
import Foundation
import Testing
@testable import FilmboxCore

@Test func sidecarRoundTripPreservesEdits() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    var edit = PhotoEdit.default
    edit.look = .builtIn(.classicChrome)
    edit.lookStrength = 0.85
    edit.grain = .fine
    edit.light.exposure = 0.6
    edit.light.warmth = 18
    edit.crop.straightenDegrees = -1.5
    edit.kept = true

    try SidecarStore.save(["DSC01234": edit], to: dir)
    let loaded = SidecarStore.load(from: dir)
    #expect(loaded["DSC01234"] == edit)
}

@Test func sidecarLoadReturnsEmptyOnCorruptJSON() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let sidecarDir = dir.appendingPathComponent(".filmbox")
    try FileManager.default.createDirectory(at: sidecarDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    try Data("{ not valid json".utf8).write(to: SidecarStore.sidecarURL(for: dir))
    let loaded = SidecarStore.load(from: dir)
    #expect(loaded.isEmpty)
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `swift test --filter SidecarStoreTests`
Expected: FAIL (missing `FilmboxCore` types).

- [ ] **Step 4: Implement `EditState.swift`, `ExportSettings.swift`, `PhotoItem.swift`, and `SidecarStore.swift`**

- `EditState.swift`: define `BuiltInLook`, `LookID`, `GrainLevel`, `AspectRatioPreset`, `LightSettings` (all 7 sliders defaulting to `0`), `NormalizedRect` (`.full` = `0,0,1,1`), `CropSettings`, and `PhotoEdit` (`look: .builtIn(.original)`, `lookStrength: 1.0`, `grain: .off`, `kept: false`). `hasEdits` is true when look != `.builtIn(.original)` || grain != `.off` || !light.isIdentity || !crop.isIdentity.
- `ExportSettings.swift`: define `ExportScope` (`.current`, `.kept`, `.allEdited`), `ExportFormat` (`.jpeg`, `.heif`, `.png`, with `displayName`, `subtitle`, `fileExtension`, `utType`), `ExportQuality` (`.best` = 0.95, `.good` = 0.85, `.small` = 0.72), `ExportSizePreset` (`[1200, 2048, 3000, 4000, nil]`), and `ExportSettings` (defaults: `.current`, `.jpeg`, `.best`, `maxLongEdge: nil`, `removeLocation: true`).
- `PhotoItem.swift`: define `PhotoItem` with `id == stem`, `badgeLabel` (`"RAW"` or `"JPG"`), `dimensionsLabel` (`"6000 × 4000"`).
- `SidecarStore.swift`: `sidecarURL` = `<folder>/.filmbox/edits.json`; `save` writes atomically (`options: .atomic`) creating `.filmbox/` if needed, omitting default unkept entries so the file stays tidy; `load` decodes safely and returns `[:]` if missing or corrupt.

- [ ] **Step 5: Run tests to verify they pass**

Run: `swift test --filter SidecarStoreTests`
Expected: PASS (2 tests passed).

- [ ] **Step 6: Commit**

```bash
git add Package.swift .gitignore Sources/FilmboxCore Tests/FilmboxCoreTests/SidecarStoreTests.swift
git commit -m "feat(core): scaffold SwiftPM package, edit models, and SidecarStore"
```

---

### Task 2: FolderScanner (RAW+JPEG Pairing, Sorting, File-Drop Resolution)

**Files:**
- Create: `Sources/FilmboxCore/Storage/FolderScanner.swift`
- Create: `Tests/FilmboxCoreTests/FolderScannerTests.swift`

**Interfaces:**
- Consumes: `PhotoItem` (Task 1)
- Produces:
  - `struct FolderScanResult: Sendable` (`folderURL: URL`, `items: [PhotoItem]`, `initialSelectionID: String?`)
  - `enum FolderScanner`:
    - `static let supportedRAWExtensions: Set<String>` (`["arw"]`)
    - `static let supportedRasterExtensions: Set<String>` (`["jpg", "jpeg", "heic"]`)
    - `static func resolveDropTarget(urls: [URL]) -> (folderURL: URL, targetStem: String?)?`
    - `static func scan(folderURL: URL, initialSelectionStem: String? = nil) throws -> FolderScanResult`

- [ ] **Step 1: Write the failing tests in `Tests/FilmboxCoreTests/FolderScannerTests.swift`**

```swift
import Foundation
import Testing
@testable import FilmboxCore

@Test func scannerPairsSameStemRAWAndJPEGCaseInsensitively() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    try Data().write(to: dir.appendingPathComponent("DSC0001.arw"))
    try Data().write(to: dir.appendingPathComponent("DSC0001.JPG"))
    try Data().write(to: dir.appendingPathComponent("DSC0002.jpeg"))
    try Data().write(to: dir.appendingPathComponent("notes.txt"))

    let exports = dir.appendingPathComponent("Exports")
    try FileManager.default.createDirectory(at: exports, withIntermediateDirectories: true)
    try Data().write(to: exports.appendingPathComponent("DSC0001.jpg"))

    let result = try FolderScanner.scan(folderURL: dir)
    #expect(result.items.count == 2)
    #expect(result.items[0].stem == "DSC0001")
    #expect(result.items[0].isRAW == true)
    #expect(result.items[0].pairedJPEGURL?.lastPathComponent == "DSC0001.JPG")
    #expect(result.items[1].stem == "DSC0002")
    #expect(result.items[1].isRAW == false)
}

@Test func resolveDropTargetOpensParentFolderForImageFile() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let file = dir.appendingPathComponent("DSC0042.ARW")
    try Data().write(to: file)

    let target = FolderScanner.resolveDropTarget(urls: [file])
    #expect(target?.folderURL.standardizedFileURL == dir.standardizedFileURL)
    #expect(target?.targetStem == "DSC0042")
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter FolderScannerTests`
Expected: FAIL (`FolderScanner` not found).

- [ ] **Step 3: Implement `FolderScanner.swift`**

- Non-recursive `contentsOfDirectory(at:includingPropertiesForKeys:[.isRegularFileKey, .creationDateKey], options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants])`.
- Group files by case-preserving stem keyed by `stem.lowercased()`. If a RAW file exists in the group, `sourceURL` is the RAW file, `isRAW = true`, and `pairedJPEGURL` is the JPEG if present; otherwise `sourceURL` is the raster image and `isRAW = false`.
- Read lightweight image header metadata via `CGImageSourceCreateWithURL` + `CGImageSourceCopyPropertiesAtIndex` (pixel width/height respecting EXIF orientation 5–8 swap, and EXIF `DateTimeOriginal` parsed to `Date`).
- Sort ascending by `captureDate` (nil dates after dated items, tie-broken by `stem.localizedStandardCompare`).
- `resolveDropTarget(urls:)`: if first URL is a directory, return `(url, nil)`; if it's a supported image file, return `(url.deletingLastPathComponent(), url.deletingPathExtension().lastPathComponent)`; otherwise `nil`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter FolderScannerTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/FilmboxCore/Storage/FolderScanner.swift Tests/FilmboxCoreTests/FolderScannerTests.swift
git commit -m "feat(core): add FolderScanner with RAW+JPEG pairing and EXIF sorting"
```

---

### Task 3: 33³ Fujifilm-Inspired 3D LUT Generator & `.cube` Parser

**Files:**
- Create: `Sources/FilmboxCore/LUT/ColorCube.swift`
- Create: `Sources/FilmboxCore/LUT/CubeParser.swift`
- Create: `Sources/FilmboxCore/LUT/FujifilmLUTs.swift`
- Create: `Tests/FilmboxCoreTests/LUTTests.swift`

**Interfaces:**
- Consumes: `BuiltInLook`, `LookID` (Task 1)
- Produces:
  - `struct ColorCube: Sendable` (`dimension: Int`, `rgbaFloatData: Data`, `title: String`)
  - `enum CubeParserError: Error, Equatable, Sendable` (`.missingSize`, `.unsupportedSize(Int)`, `.invalidDataCount(expected: Int, actual: Int)`, `.malformedLine(Int)`)
  - `enum CubeParser`: `static func parse(_ text: String, fallbackTitle: String) throws -> ColorCube`
  - `enum FujifilmLUTs`: `static func cube(for look: BuiltInLook) -> ColorCube?` (returns `nil` for `.original`, cached 33³ `ColorCube` for the 8 film simulations)
  - `struct CustomLUTStore: Sendable`: `static var directoryURL: URL`, `static func listCustomLooks() -> [LookID]`, `static func importCube(from sourceURL: URL) throws -> LookID`, `static func loadCube(fileName: String) throws -> ColorCube`

- [ ] **Step 1: Write the failing tests in `Tests/FilmboxCoreTests/LUTTests.swift`**

```swift
import Foundation
import Testing
@testable import FilmboxCore

@Test func allBuiltInFujifilmLUTsProduceValidDistinct33Cubes() {
    #expect(FujifilmLUTs.cube(for: .original) == nil)
    var signatures: Set<Data> = []
    for look in BuiltInLook.allCases where look != .original {
        let cube = FujifilmLUTs.cube(for: look)
        #expect(cube != nil)
        guard let cube else { continue }
        #expect(cube.dimension == 33)
        #expect(cube.rgbaFloatData.count == 33 * 33 * 33 * 4 * MemoryLayout<Float>.size)
        let floats = cube.rgbaFloatData.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        #expect(floats.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 })
        signatures.insert(cube.rgbaFloatData)
    }
    #expect(signatures.count == 8)
}

@Test func cubeParserParsesValid2x2x2AndRejectsMalformed() throws {
    let valid = """
    # Comment line
    TITLE "Test LUT"
    LUT_3D_SIZE 2
    0.0 0.0 0.0
    1.0 0.0 0.0
    0.0 1.0 0.0
    1.0 1.0 0.0
    0.0 0.0 1.0
    1.0 0.0 1.0
    0.0 1.0 1.0
    1.0 1.0 1.0
    """
    let cube = try CubeParser.parse(valid, fallbackTitle: "Fallback")
    #expect(cube.dimension == 2)
    #expect(cube.title == "Test LUT")
    #expect(cube.rgbaFloatData.count == 8 * 4 * MemoryLayout<Float>.size)

    #expect(throws: CubeParserError.self) {
        _ = try CubeParser.parse("LUT_3D_SIZE 2\n0 0 0\n", fallbackTitle: "Bad")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter LUTTests`
Expected: FAIL (`FujifilmLUTs` / `CubeParser` not found).

- [ ] **Step 3: Implement `ColorCube.swift`, `CubeParser.swift`, and `FujifilmLUTs.swift`**

- `ColorCube.swift`: stores `dimension`, `title`, and `rgbaFloatData` in CoreImage `CIColorCubeWithColorSpace` order (`b` slowest, `g` middle, `r` fastest, 4 `Float`s `(r, g, b, 1.0)` per texel).
- `CubeParser.swift`: parses Adobe `.cube` format (`TITLE`, `LUT_3D_SIZE` between 2 and 65, optional `DOMAIN_MIN`/`DOMAIN_MAX`, comments `#`), validates exact `N³` finite RGB triples, packs into `rgbaFloatData`, and implements `CustomLUTStore` under `~/Library/Application Support/Filmbox/LUTs/`.
- `FujifilmLUTs.swift`: builds and caches 33³ calibrated color-science transforms for each of the 8 Fujifilm-inspired simulations using smooth S-curves, 3×3 chromatic matrices, split-toning in shadows/highlights, and selective hue/saturation curves:
  - `.classicChrome`: muted overall saturation, cool cyan-slate shadows, desaturated warm-cream highlights, gentle documentary S-curve.
  - `.classicNeg`: punchy S-curve contrast, teal-shifted greens & skies, warm amber highlights, deeper crimson reds.
  - `.provia`: balanced neutral standard slide with crisp midtone clarity and slight blue-sky richness.
  - `.velvia`: high-saturation vivid greens/magentas/blues, rich deep blacks, bright highlights.
  - `.astia`: lifted soft shadows, gentle pastel saturation, flattering warm-peachy skin midtones.
  - `.realaAce`: neutral faithful hues, crisp tonal separation, smooth highlight shoulder roll-off.
  - `.nostalgicNeg`: warm golden-amber highlight tint, deep warm-teal shadows, rich editorial print contrast.
  - `.acros`: red-weighted luminance B&W (`0.38 R + 0.50 G + 0.12 B`) with smooth highlight roll-off and rich shadow density.

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter LUTTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/FilmboxCore/LUT Tests/FilmboxCoreTests/LUTTests.swift
git commit -m "feat(core): add 33x33x33 Fujifilm LUT generator and .cube parser"
```

---

### Task 4: CoreImage GPU Pipeline, Export & ThumbnailCache

**Files:**
- Create: `Sources/FilmboxCore/Pipeline/ImagePipeline.swift`
- Create: `Sources/FilmboxCore/Pipeline/ThumbnailCache.swift`
- Create: `Tests/FilmboxCoreTests/ImagePipelineTests.swift`

**Interfaces:**
- Consumes: `PhotoItem`, `PhotoEdit`, `ExportSettings`, `ColorCube`, `FujifilmLUTs`, `CustomLUTStore` (Tasks 1–3)
- Produces:
  - `final class ImagePipeline: @unchecked Sendable`:
    - `let context: CIContext` (Metal-backed, 16-bit half-float working space)
    - `func loadBaseImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int?) -> CIImage?` (uses `CIRAWFilter` for `.isRAW` with `scaleFactor`, `exposure`, `neutralTemperature`, `neutralTint`; `CIImage` with `.applyOrientationProperty: true` for raster)
    - `func render(baseImage: CIImage, isRAW: Bool, edit: PhotoEdit, applyCrop: Bool) -> CIImage`
    - `func renderPreview(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int, applyCrop: Bool) -> CIImage?`
    - `func estimateExportBytes(for item: PhotoItem, edit: PhotoEdit, settings: ExportSettings) -> Int?`
    - `func export(item: PhotoItem, edit: PhotoEdit, settings: ExportSettings, toDirectory: URL) throws -> URL`
    - `static func uniqueDestinationURL(directory: URL, stem: String, ext: String) -> URL`
  - `actor ThumbnailCache`:
    - `func filmstripThumbnail(for item: PhotoItem, maxPixelSize: Int) async -> CGImage?` (fast `CGImageSourceCreateThumbnailAtIndex`)
    - `func workingImage(for item: PhotoItem, edit: PhotoEdit, maxLongEdge: Int) async -> CIImage?` (bounded LRU cache, invalidated when RAW exposure/WB changes for RAW items)
    - `func clear()`

- [ ] **Step 1: Write the failing tests in `Tests/FilmboxCoreTests/ImagePipelineTests.swift`**

```swift
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import FilmboxCore

private func writeSyntheticJPEG(to url: URL, width: Int = 120, height: Int = 80, includeGPS: Bool = true) throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(red: 0.7, green: 0.4, blue: 0.25, alpha: 1.0)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let cgImage = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    var props: [CFString: Any] = [
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:25 14:30:00"],
        kCGImagePropertyOrientation: 6
    ]
    if includeGPS {
        props[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 35.6762, kCGImagePropertyGPSLongitude: 139.6503]
    }
    CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
    CGImageDestinationFinalize(dest)
}

@Test func exportPreservesEXIFStripsGPSBakesOrientationAndAvoidsOverwrite() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let outDir = dir.appendingPathComponent("Exports")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let srcURL = dir.appendingPathComponent("TRIP01.jpg")
    try writeSyntheticJPEG(to: srcURL)
    let item = PhotoItem(id: "TRIP01", stem: "TRIP01", sourceURL: srcURL, pairedJPEGURL: nil, isRAW: false, captureDate: nil, pixelWidth: 80, pixelHeight: 120)

    var edit = PhotoEdit.default
    edit.look = .builtIn(.classicChrome)
    edit.light.contrast = 15

    let pipeline = ImagePipeline()
    let settings = ExportSettings(scope: .current, format: .jpeg, quality: .best, maxLongEdge: nil, removeLocation: true)
    let firstOut = try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: outDir)
    let secondOut = try pipeline.export(item: item, edit: edit, settings: settings, toDirectory: outDir)

    #expect(firstOut.lastPathComponent == "TRIP01.jpg")
    #expect(secondOut.lastPathComponent == "TRIP01-2.jpg")

    let source = CGImageSourceCreateWithURL(firstOut as CFURL, nil)!
    let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
    let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
    #expect(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:12:25 14:30:00")
    #expect(props[kCGImagePropertyGPSDictionary] == nil)
    #expect((props[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ImagePipelineTests`
Expected: FAIL (`ImagePipeline` not found).

- [ ] **Step 3: Implement `ImagePipeline.swift` and `ThumbnailCache.swift`**

- `ImagePipeline`:
  - Shared `CIContext` created from `MTLCreateSystemDefaultDevice()` with `workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)` and `workingFormat: .RGBAh`.
  - `loadBaseImage`: for `.isRAW`, configure `CIRAWFilter(imageURL:)` with `scaleFactor` (computed from `maxLongEdge / max(w, h)` clamped to `<= 1.0`), `exposure = Float(edit.light.exposure)`, `neutralTemperature` offset from default neutral + `edit.light.warmth * 25`, `neutralTint` offset + `edit.light.tint * 1.2`; for raster, `CIImage(contentsOf:options:[.applyOrientationProperty: true])` downscaled with `CILanczosScaleTransform` if `maxLongEdge` is set.
  - `render`: apply non-RAW exposure (`CIExposureAdjust`) & temperature/tint (`CITemperatureAndTint`), then `CIHighlightShadowAdjust` (`inputHighlightAmount`, `inputShadowAmount`), `CIColorControls` (contrast), `CIVibrance`, then `CIColorCubeWithColorSpace` (sRGB) blended with pre-LUT image by `edit.lookStrength` via `CIDissolveTransition`, then procedural film grain (`CIRandomGenerator` → monochrome → soft-light blend scaled to `GrainLevel`), then geometry (rotate `quarterTurnsCCW * 90°`, flip horizontal, straighten angle, normalized crop rect when `applyCrop == true`).
  - `export`: render full-res (or `maxLongEdge`-scaled) `CGImage` in `CGColorSpace.sRGB`, read source metadata with `CGImageSourceCopyPropertiesAtIndex`, strip `kCGImagePropertyGPSDictionary` if `settings.removeLocation`, set `kCGImagePropertyOrientation = 1` (and update TIFF orientation if present), write via `CGImageDestination` with `kCGImageDestinationLossyCompressionQuality` to a temporary file then move atomically to `uniqueDestinationURL`.
  - `estimateExportBytes`: render a fast scaled sample or encode in-memory `CFMutableData` for the current image and scale by pixel-area ratio if preview-sized.
- `ThumbnailCache`: actor wrapping `CGImageSourceCreateThumbnailAtIndex` (`kCGImageSourceCreateThumbnailFromImageIfAbsent: true`, `kCGImageSourceCreateThumbnailWithTransform: true`) with an in-memory dictionary bounded to 400 thumbnails + 6 working `CIImage` entries.

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter ImagePipelineTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/FilmboxCore/Pipeline Tests/FilmboxCoreTests/ImagePipelineTests.swift
git commit -m "feat(core): add CoreImage CIRAWFilter GPU pipeline, export, and ThumbnailCache"
```

---

### Task 5: Toolbox Design Tokens, Bundled Archivo Font & Reusable Controls

**Files:**
- Create: `Sources/FilmboxApp/Resources/Fonts/` (Archivo Regular/Medium/SemiBold/Bold/ExtraBold TTFs)
- Create: `Sources/FilmboxApp/Theme/Tokens.swift`
- Create: `Sources/FilmboxApp/Theme/Components.swift`

**Interfaces:**
- Produces:
  - `enum ToolboxTheme`:
    - Colors: `bg` (`#0F0E0C`), `surface` (`#171613`), `raised` (`#24221E`), `line` (`#2B2924`), `text` / `paper` (`#EFE9DD`), `dim` (`#8F897D`), `faint` (`#5C574E`), `accent` (`#FF5B23`), `ink` (`#0F0E0C`)
    - Spacing: `s1 = 4`, `s2 = 8`, `s3 = 12`, `s4 = 16`, `s5 = 24`, `s6 = 32`
    - Radii: `rS = 6`, `rM = 10`, `rL = 20`
    - Typography: `display`, `title`, `body`, `small`, `label` (all Archivo with `.monospacedDigit()`, falling back cleanly to system font if registration fails)
    - `static func registerFonts()` (calls `CTFontManagerRegisterFontsForURL` for bundled Archivo TTFs)
  - `struct ToolboxButton: View` (styles `.primary` accent fill + ink text, `.secondary` raised fill + text, `.ghost` transparent; leading SF Symbol + label; `rM` 10 px; zero borders)
  - `struct ToolboxSegmented<T: Hashable>: View` (`surface` track `rM` 10 px, 4 px inset, selected item `paper` fill + `ink` text `rS` 6 px)
  - `struct ToolboxSlider: View` (2 px track, `paper` active fill, 16–20 px knob, center tick for bipolar sliders, tabular numeric readout, double-click resets to default value, `onEditingChanged` / `onCommit` callback for undo coalescing)
  - `struct SectionLabel: View` (11 pt uppercase `+0.08em` tracking, `dim` color)

- [ ] **Step 1: Fetch Archivo font files into `Sources/FilmboxApp/Resources/Fonts/`**

Download open-source Archivo static weights (`Archivo-Medium.ttf`, `Archivo-SemiBold.ttf`, `Archivo-Bold.ttf`, `Archivo-ExtraBold.ttf` — or `Archivo[wdth,wght].ttf` variable font) from Google Fonts GitHub (`google/fonts/ofl/archivo`) into `Sources/FilmboxApp/Resources/Fonts/`.

- [ ] **Step 2: Implement `Tokens.swift` and `Components.swift`**

Follow `android-toolbox/design/DESIGN.md` tokens verbatim, paired with native macOS hover highlights, tooltips (`.help(...)`), and keyboard focusability.

- [ ] **Step 3: Verify `FilmboxApp` target compiles**

Create a minimal placeholder `Sources/FilmboxApp/FilmboxApp.swift` if needed and run:
Run: `swift build`
Expected: `Build complete!` with zero errors.

- [ ] **Step 4: Commit**

```bash
git add Sources/FilmboxApp/Resources Sources/FilmboxApp/Theme Sources/FilmboxApp/FilmboxApp.swift
git commit -m "feat(ui): add android-toolbox theme tokens, Archivo font, and core controls"
```

---

### Task 6: AppState (Folder Lifecycle, Per-Photo Undo/Redo, Copy/Paste Look, Export)

**Files:**
- Create: `Sources/FilmboxCore/State/PhotoSessionState.swift`
- Create: `Sources/FilmboxApp/State/AppState.swift`
- Create: `Tests/FilmboxCoreTests/PhotoSessionStateTests.swift`

**Interfaces:**
- Consumes: `PhotoItem`, `PhotoEdit`, `ExportSettings`, `SidecarStore`, `FolderScanner`, `ImagePipeline`, `ThumbnailCache`, `CustomLUTStore` (Tasks 1–4)
- Produces:
  - `struct PhotoSessionState: Sendable` (pure testable state engine inside `FilmboxCore`):
    - `var items: [PhotoItem]`, `var edits: [String: PhotoEdit]`, `var selectedID: String?`, `var filterKeptOnly: Bool`, `var copiedLook: (look: LookID, strength: Double, grain: GrainLevel, light: LightSettings)?`
    - `var visibleItems: [PhotoItem]`
    - `mutating func updateEdit(for id: String, recordUndo: Bool, _ mutate: (inout PhotoEdit) -> Void)`
    - `mutating func commitUndoSnapshot(for id: String, previous: PhotoEdit)`
    - `mutating func undo() -> Bool`, `mutating func redo() -> Bool`
    - `var canUndo: Bool`, `var canRedo: Bool`
    - `mutating func copyLookFromSelected()`, `mutating func pasteLookToSelected()`
    - `mutating func selectNext()`, `mutating func selectPrevious()`
  - `@MainActor @Observable final class AppState`: wraps `PhotoSessionState`, `ImagePipeline`, `ThumbnailCache`, `activeTab: InspectorTab` (`.look`, `.light`, `.crop`), `showOriginal: Bool`, `zoomToActualPixels: Bool`, `recentFolders: [URL]` (`UserDefaults`), `estimatedExportBytes: Int?`, `exportState: ExportProgressState`, debounced sidecar save, and cancellable batch export `Task`.

- [ ] **Step 1: Write the failing tests in `Tests/FilmboxCoreTests/PhotoSessionStateTests.swift`**

```swift
import Foundation
import Testing
@testable import FilmboxCore

private func makeItem(_ stem: String) -> PhotoItem {
    PhotoItem(id: stem, stem: stem, sourceURL: URL(fileURLWithPath: "/tmp/\(stem).arw"), pairedJPEGURL: nil, isRAW: true, captureDate: nil, pixelWidth: 6000, pixelHeight: 4000)
}

@Test func undoRedoIsPerPhotoAndCopyPasteExcludesCrop() {
    var session = PhotoSessionState(items: [makeItem("A"), makeItem("B")], edits: [:], selectedID: "A")

    session.updateEdit(for: "A", recordUndo: true) {
        $0.look = .builtIn(.classicNeg)
        $0.light.exposure = 0.8
        $0.crop.straightenDegrees = 3.5
    }
    session.copyLookFromSelected()

    session.selectedID = "B"
    session.updateEdit(for: "B", recordUndo: true) { $0.crop.straightenDegrees = -2.0 }
    session.pasteLookToSelected()

    #expect(session.edit(for: "B").look == .builtIn(.classicNeg))
    #expect(session.edit(for: "B").light.exposure == 0.8)
    #expect(session.edit(for: "B").crop.straightenDegrees == -2.0)

    #expect(session.undo() == true)
    #expect(session.edit(for: "B").look == .builtIn(.original))
    #expect(session.edit(for: "A").look == .builtIn(.classicNeg))
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter PhotoSessionStateTests`
Expected: FAIL (`PhotoSessionState` not found).

- [ ] **Step 3: Implement `PhotoSessionState.swift` and `AppState.swift`**

- `PhotoSessionState.swift`: per-photo undo/redo stacks (`[String: [PhotoEdit]]`), capped at 50 snapshots per photo; `copyLookFromSelected` copies `look`, `lookStrength`, `grain`, `light` (never `crop` or `kept`); `pasteLookToSelected` records undo and applies only those fields.
- `AppState.swift`: manages folder open (via `NSOpenPanel` or drop), debounced autosave (300 ms) to `SidecarStore`, background prefetch of ±2 neighbor working images, live export byte estimation for the selected photo, and cancellable batch export with progress reporting (`completed`, `total`, `currentFileName`, `totalBytesWritten`).

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter PhotoSessionStateTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/FilmboxCore/State/PhotoSessionState.swift Sources/FilmboxApp/State/AppState.swift Tests/FilmboxCoreTests/PhotoSessionStateTests.swift
git commit -m "feat(app): add PhotoSessionState with per-photo undo/redo and AppState coordinator"
```

---

### Task 7: Main Workspace UI (Native macOS Window/Menus/Toolbar, Metal Canvas, CropOverlay, ReadoutBar, Filmstrip)

**Files:**
- Modify: `Sources/FilmboxApp/FilmboxApp.swift`
- Create: `Sources/FilmboxApp/Views/MainView.swift`
- Create: `Sources/FilmboxApp/Views/EmptyStateView.swift`
- Create: `Sources/FilmboxApp/Views/MetalCanvasView.swift`
- Create: `Sources/FilmboxApp/Views/CropOverlayView.swift`
- Create: `Sources/FilmboxApp/Views/ReadoutBar.swift`
- Create: `Sources/FilmboxApp/Views/FilmstripView.swift`

**Interfaces:**
- Consumes: `AppState`, `ToolboxTheme`, `ToolboxButton`, `ToolboxSegmented` (Tasks 5–6)
- Produces: Complete native macOS main window with File/Edit/View menu commands (`⌘O`, `⌘Z`, `⇧⌘Z`, `⌘C`, `⌘V`, `⌘E`, `K`, `←`/`→`), unified dark macOS toolbar (Open, folder title + counter, Before/After toggle, Keep toggle, Copy/Paste look, signal-orange Export), Metal-backed `MTKView` (`MetalCanvasView`) rendering `CIImage` at 60–120 fps, interactive `CropOverlayView` with orange `#FF5B23` corner handles + dark grip marks + rule-of-thirds grid, `ReadoutBar`, and horizontally scrollable `FilmstripView` with `All`/`Kept` filter.

- [ ] **Step 1: Implement `MetalCanvasView.swift` and `CropOverlayView.swift`**

- `MetalCanvasView`: `NSViewRepresentable` wrapping `MTKView` (`enableSetNeedsDisplay = true`, `isPaused = true`, `framebufferOnly = false`, dark `#0F0E0C` clear color) that renders `CIImage` via `pipeline.context.render(_:to:commandBuffer:bounds:colorSpace:)` scaled to fit (or 100% actual pixels when zoomed).
- `CropOverlayView`: draws dimmed exterior mask, active crop rectangle, rule-of-thirds lines while dragging, and 4 orange `#FF5B23` corner handles with dark `#0F0E0C` grip marks; enforces selected `AspectRatioPreset` during drag and commits undo snapshot on drag end.

- [ ] **Step 2: Implement `EmptyStateView.swift`, `ReadoutBar.swift`, `FilmstripView.swift`, `MainView.swift`, and `FilmboxApp.swift`**

- `FilmboxApp.swift`: registers Archivo fonts on launch, configures dark appearance (`preferredColorScheme(.dark)`), native macOS `WindowGroup` with `.windowToolbarStyle(.unified)` and native `Commands` (`File > Open Folder… ⌘O`, `File > Export… ⌘E`, `Edit > Undo ⌘Z`, `Edit > Redo ⇧⌘Z`, `Edit > Copy Look ⌥⌘C`, `Edit > Paste Look ⌥⌘V`, `View > Show Original`, `View > Toggle Keep K`, `View > Previous/Next Photo ←/→`).
- `EmptyStateView`: centered dark canvas with **Open folder** primary button, drag-and-drop handler (`.onDrop(of: [.fileURL], ...)` calling `FolderScanner.resolveDropTarget`), and clickable recent folders list.
- `ReadoutBar`: 40 px bar with hairline top/bottom (`#2B2924`), showing `<W> × <H> · RAW/JPG · <Look>` on the left and clickable `<FORMAT> ≈ <SIZE> ›` on the right.
- `FilmstripView`: 96 px strip with `All` / `Kept` segmented filter on the left and `LazyHStack` of async-loaded thumbnails (`rS` 6 px, 2 px `#FF5B23` ring on active item, warm-paper dot on kept items, dim dot on edited items).

- [ ] **Step 3: Build and verify zero warnings/errors**

Run: `swift build`
Expected: `Build complete!`

- [ ] **Step 4: Commit**

```bash
git add Sources/FilmboxApp/FilmboxApp.swift Sources/FilmboxApp/Views/MainView.swift Sources/FilmboxApp/Views/EmptyStateView.swift Sources/FilmboxApp/Views/MetalCanvasView.swift Sources/FilmboxApp/Views/CropOverlayView.swift Sources/FilmboxApp/Views/ReadoutBar.swift Sources/FilmboxApp/Views/FilmstripView.swift
git commit -m "feat(ui): add Metal canvas, crop overlay, filmstrip, readout bar, and native macOS window"
```

---

### Task 8: Inspectors (Look, Light, Crop), Export Sheet & `.app` Bundle Script

**Files:**
- Create: `Sources/FilmboxApp/Views/LookInspector.swift`
- Create: `Sources/FilmboxApp/Views/LightInspector.swift`
- Create: `Sources/FilmboxApp/Views/CropInspector.swift`
- Create: `Sources/FilmboxApp/Views/ExportSheet.swift`
- Modify: `Sources/FilmboxApp/Views/MainView.swift` (wire right 320 px inspector tabs + Export sheet)
- Create: `scripts/bundle-app.sh`

**Interfaces:**
- Consumes: `AppState`, `ToolboxTheme`, `ToolboxSegmented`, `ToolboxSlider`, `ToolboxButton`, `SectionLabel`, `BuiltInLook`, `CustomLUTStore` (Tasks 1–7)
- Produces: Complete 3-tab right inspector (`Look`, `Light`, `Crop`), modal `ExportSheet` with live format size estimates, progress/cancel, and Reveal in Finder (`NSWorkspace.shared.activateFileViewerSelecting`), plus executable `scripts/bundle-app.sh` producing `build/Filmbox.app`.

- [ ] **Step 1: Implement `LookInspector.swift`, `LightInspector.swift`, and `CropInspector.swift`**

- `LookInspector`: 2-column grid of `Original` + 8 Fujifilm simulations + imported custom `.cube` LUTs. Each card renders a small live thumbnail of the currently selected photo graded with that LUT (computed asynchronously on a background task from a ~240 px thumbnail of the current photo), with warm-paper (`#EFE9DD`) active selection bar. Below the grid: **Import `.cube`…** secondary button (`NSOpenPanel` filtered to `.cube`), **Strength** `ToolboxSlider` (`0%`–`100%`), and **Grain** `ToolboxSegmented` (`Off`, `Fine`, `Medium`, `Heavy`).
- `LightInspector`: 7 `ToolboxSlider` controls (`Exposure` `-3.0...3.0`, `Contrast`, `Highlights`, `Shadows`, `Warmth`, `Tint`, `Vibrance` `-100...100`), each coalescing undo on drag end and resetting to `0` on double-click, plus **Reset light** secondary button.
- `CropInspector`: **Aspect ratio** selector (`Free`, `Source`, `3:2`, `4:5`, `1:1`, `16:9`), **Straighten** slider (`-45°...45°`), **Rotate 90°** and **Flip** secondary buttons, and **Reset crop** secondary button.

- [ ] **Step 2: Implement `ExportSheet.swift` and wire into `MainView.swift`**

- Native macOS `.sheet` styled with `surface` (`#171613`), `rL` 20 px aesthetics:
  - **Photos** segmented choice (`This photo`, `Kept (N)`, `All edited (N)`).
  - **Format** stacked cards (`JPEG`, `HEIF`, `PNG`) with plain descriptions and live estimated sizes; selected card uses warm-paper (`#EFE9DD`) fill + ink text.
  - **Quality** segmented choice (`Best`, `Good`, `Small`, shown for JPEG/HEIF).
  - **Size** stepped slider (`1200 px`, `2048 px`, `3000 px`, `4000 px`, `Full`).
  - **Remove location** native macOS toggle row (on by default).
  - **Save to** destination row showing `<folder>/Exports` + **Change…** button (`NSOpenPanel`).
  - Single signal-orange primary button: **Save JPEG · ≈ 4.2 MB** (or **Save N JPEGs**).
  - Progress state (Archivo Display `%`, filename, **Cancel** button) and Done state (`N photos saved · X MB` + **Reveal in Finder** + **Done**).

- [ ] **Step 3: Create `scripts/bundle-app.sh`**

Builds `swift build -c release`, creates `build/Filmbox.app/Contents/{MacOS,Resources}`, copies the binary and SwiftPM resource bundle, writes `Info.plist` (`CFBundleIdentifier: com.yash.filmbox`, `CFBundleName: Filmbox`, `LSMinimumSystemVersion: 15.0`, `NSHighResolutionCapable: true`, document types for folders & ARW/JPG/HEIC), and ad-hoc signs with `codesign --force --deep --sign -`.

- [ ] **Step 4: Run full test suite and build `Filmbox.app`**

Run:
```bash
swift test
bash scripts/bundle-app.sh
```
Expected: All tests pass (`0 failures`), `build/Filmbox.app` is created cleanly with valid `Info.plist` and executable binary.

- [ ] **Step 5: Commit**

```bash
git add Sources/FilmboxApp/Views scripts/bundle-app.sh
git commit -m "feat(app): add Look/Light/Crop inspectors, Export sheet, and .app bundler"
```
