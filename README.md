# Filmbox

A fast, offline native macOS photo editor for Sony `.ARW` (RAW) and JPEG/HEIC trip photos, with Fujifilm-inspired 3D LUT film simulations, lens-dust spot healing, and non-destructive batch export.

## Features

- **Native RAW pipeline:** Decodes Sony `.ARW` directly on the GPU via Apple's `CIRAWFilter` + Metal-backed `CIContext` (`MTKView`). Pairs same-stem `.ARW` + `.JPG` into a single `RAW` shot automatically.
- **18 built-in film looks + `.cube` import:**
  - **Fuji Simulations:** Classic Chrome, Classic Neg, Eterna Cinema, Bleach Bypass, Velvia 50, Astia Soft, Provia, Reala Ace, Nostalgic Neg, Pro Neg Hi, Acros, Acros + Red.
  - **Film Recipes:** Portra 400, Kodak Gold 200, CineStill 800T, Kodachrome 64, Superia 400, Pacific Blues.
  - Adjustable **Strength** (`0–100%`) and **Film Grain** (`Off` / `Fine` / `Medium` / `Heavy`), plus custom `.cube` 3D LUT import.
- **Light & White Balance:** WB presets (`As Shot`, `Daylight`, `Cloudy`, `Shade`, `Tungsten`, `Fluorescent`), Temperature, Tint, Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance, Saturation, Clarity, Sharpness, and Vignette. Double-click any slider to reset.
- **Crop & Straighten:** Interactive corner handles, aspect presets (`Free`, `Source`, `3:2`, `4:5`, `1:1`, `16:9`), straighten (`-45°` to `+45°`), rotate, and flip.
- **Clean (Lens Dust Heal):** Click any sensor/lens dust dot to heal it non-destructively on the GPU, with one-click **Apply spots to all** for recurring dust across a trip folder.
- **EXIF & File Info:** Exposure strip (`Focal · Aperture · Shutter · ISO`), camera/lens metadata, file size, dimensions, GPS + Open in Maps, and Reveal in Finder.
- **Safe, non-destructive workflow:** Originals are never modified. Edits persist in `<folder>/.filmbox/edits.json`; exports write collision-free sRGB JPEG/HEIF/PNGs to `<folder>/Exports/` with live size estimates, preserved camera/date EXIF, and optional GPS stripping.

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

## Build & Run

Requires macOS 15+ on Apple Silicon and Xcode Command Line Tools (Swift 6).

```sh
# Run unit tests
swift test

# Build release Filmbox.app bundle
bash scripts/bundle-app.sh
open build/Filmbox.app
```

Formatting uses `swiftformat` (`.swiftformat`: tabs, width 2, Swift 6.0):

```sh
swiftformat Package.swift Sources Tests
```

## Project Layout

- `Sources/FilmboxCore/` — Models, `FolderScanner`, `SidecarStore`, `PhotoMetadata`, 33³ `FujifilmLUTs` + `CubeParser`, Metal `ImagePipeline`, `ThumbnailCache`, and `PhotoSessionState`.
- `Sources/FilmboxApp/` — SwiftUI views, `MetalCanvasView`, `AppState`, and design tokens/controls.
- `Tests/FilmboxCoreTests/` — Swift Testing suite covering scanner pairing, sidecar persistence, LUT generation/parsing, EXIF/export pipeline, spot healing, and undo/redo state.
- `scripts/bundle-app.sh` — Builds the release binary and packages `build/Filmbox.app`.
