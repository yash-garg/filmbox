<div align="center">

<img src="docs/assets/icon.png" alt="Filmbox" width="112">

# Filmbox

**Fast, offline macOS RAW/JPEG photo editor with Fujifilm-inspired 3D LUTs, spot healing, and non-destructive batch export.**

Built natively in Swift 6, SwiftUI, CoreImage (`CIRAWFilter`), and Metal (`MTKView`) for Apple Silicon.

<br>

<img src="docs/screenshots/editor.png" alt="Filmbox editor showing a Sony ARW RAW photo graded with Kodachrome 64" width="900">

</div>

---

## Why Filmbox

After a trip with a Sony camera, you come home with hundreds of `.ARW` and `.JPG` files. Filmbox lets you open a folder (or a single photo), flip through shots on a fast filmstrip, apply calibrated film simulations, tweak white balance, tone, crop, and sensor dust spots, and batch-export shareable JPEGs/HEIFs — without catalogs, subscriptions, or touching your originals.

## Tools & Workflow

| Tab | What it does |
|---|---|
| **Look** | 18 built-in 33³ 3D LUTs (12 Fujifilm simulations + 6 travel film recipes) with live thumbnail previews, **Strength** (`0–100%`), **Film Grain** (`Off` / `Fine` / `Medium` / `Heavy`), and custom `.cube` LUT import. |
| **Light** | **RAW profile** (`Standard` / `Flat RAW`), **Color space** (`Display P3` / `sRGB`), **White Balance** presets (`As Shot`, `Daylight`, `Cloudy`, `Shade`, `Tungsten`, `Fluorescent`), Temperature, Tint, Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance, Saturation, Clarity, Sharpness, and Vignette. Double-click any slider to reset. |
| **Crop** | Interactive corner handles with rule-of-thirds grid, aspect ratios (`Free`, `Source`, `3:2`, `4:5`, `1:1`, `16:9`), Straighten (`-45°` to `+45°`), Rotate, and Flip. |
| **Clean** | Click-to-heal sensor/lens dust spots on the GPU (feathered radial patch blend in uncropped sensor space), adjustable spot size, click-to-remove rings, and one-click **Apply spots to all** for recurring dust across a trip folder. |
| **Info** | Exposure strip (`Focal · Aperture · Shutter · ISO`), camera/lens EXIF, RAW decode status (`True RAW (CIRAW 16-bit)`), exact file size & dimensions, paired JPEG info, GPS + **Open in Maps**, and **Reveal original in Finder**. |

## Built-in Film Looks

| Fuji Simulations | Character | Travel Film Recipes | Character |
|---|---|---|---|
| **Classic Chrome** | Matte blacks, muted cyan-slate skies, warm paper highlights | **Portra 400** | Creamy lifted shadows, golden-peach skin, pastel greens |
| **Classic Neg** | Punchy contrast, teal-shifted greens, deep crimson reds | **Kodak Gold 200** | Sun-drenched golden warmth, terracotta reds |
| **Eterna Cinema** | Low-contrast log-like curve, lifted milky blacks | **CineStill 800T** | Electric blue-cyan shadows, glowing warm highlights |
| **Bleach Bypass** | High-contrast silver-retention, cold desaturated steel | **Kodachrome 64** | Deep archival reds, warm ochres, slate shadows |
| **Velvia 50** | Deep blacks, vivid greens, electric skies & sunsets | **Superia 400** | Cool-green shadows, punchy magenta-pink highlights |
| **Astia Soft** | Airy lifted shadows, flattering soft skin tones | **Pacific Blues** | Deep coastal aqua-teal blues, warm sandy highlights |
| **Provia / Reala Ace** | Clean neutral slide / crisp faithful highlight roll-off | **Custom `.cube`** | Import any 3D `.cube` LUT (up to 64³) |
| **Nostalgic Neg / Pro Neg Hi** | Warm 1970s amber highlights / crisp studio portrait | | |
| **Acros / Acros + Red** | High-acutance silver B&W / dramatic dark-sky red filter | | |

## Export & File Safety

| Behavior | Detail |
|---|---|
| **RAW + JPEG pairing** | Same-stem `.ARW` + `.JPG` pairs collapse into one `RAW` shot so you never edit a photo twice. |
| **Non-destructive edits** | Originals are read-only; edits persist in `<folder>/.filmbox/edits.json` (corrupt files are backed up, never overwritten). |
| **Live folder watching** | Copying new `.ARW`/`.JPG`/`.HEIC` files into the open folder updates the filmstrip automatically. |
| **Export formats** | **JPEG**, **HEIF**, and **PNG** with live size estimates, quality presets (`Best`, `Good`, `Small`), long-edge sizing (`1200`–`4000 px` or `Full`), collision-free naming (`-2`, `-3`), preserved camera/date EXIF, and optional **Remove location** (GPS strip). |

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌘O` | Open photo or folder |
| `←` / `→` | Previous / next photo |
| `Hold Space` | Compare original |
| `K` | Mark / unmark Kept |
| `⌘0` or double-click canvas | Zoom 100% (drag to pan) / Fit |
| `⌘Z` / `⇧⌘Z` | Undo / Redo (per photo) |
| `⌥⌘C` / `⌥⌘V` | Copy / Paste Look & Light |
| `⌘E` | Export sheet |

## Build & Install

Requires **macOS 15+** on Apple Silicon and Xcode Command Line Tools (Swift 6).

```sh
# Run unit tests
swift test

# Build release Filmbox.app bundle
bash scripts/bundle-app.sh
open build/Filmbox.app

# Package compressed DMG + SHA256SUMS.txt
bash scripts/package-dmg.sh 0.1.0
```

Formatting uses `swiftformat` (`.swiftformat`: tabs, width 2, Swift 6.0):

```sh
swiftformat Package.swift Sources Tests
```

## Architecture

| Module | Responsibilities |
|---|---|
| `Sources/FilmboxCore/` | Pure, testable core: edit/export models, `FolderScanner` (RAW+JPEG pairing, EXIF sorting), `SidecarStore`, `PhotoMetadata`, 33³ `FujifilmLUTs` + `CubeParser`, Metal `ImagePipeline` (`CIRAWFilter`, `CIColorCubeWithColorSpace`, spot heal, export), `ThumbnailCache`, and `PhotoSessionState` (per-photo undo/redo). |
| `Sources/FilmboxApp/` | SwiftUI + AppKit UI: `MetalCanvasView` (`MTKView`), `CropOverlayView`, `CleanOverlayView`, `FilmstripView`, `ReadoutBar`, `Look`/`Light`/`Crop`/`Clean`/`Info` inspectors, `ExportSheet`, `AppState` + live `FolderWatcher`, and bundled IBM Plex Sans / Mono theme tokens. |
| `Tests/FilmboxCoreTests/` | Swift Testing suite (13 tests) covering scanner pairing, corrupt sidecar recovery, 33³ LUT integrity, `.cube` parsing, EXIF/GPS export, spot healing, and undo/redo state. |
| `scripts/` | `bundle-app.sh` (`.app` bundle + `Info.plist` + `AppIcon.icns`) and `package-dmg.sh` (`.dmg` + SHA-256). |
