<div align="center">

<img src="docs/assets/icon.png" alt="Filmbox" width="104">

# Filmbox

[![CI & Release](https://github.com/yash-garg/filmbox/actions/workflows/ci.yml/badge.svg)](https://github.com/yash-garg/filmbox/actions/workflows/ci.yml)
[![Download Latest DMG](https://img.shields.io/badge/Download-Latest%20macOS%20DMG-FF5B23?style=flat&logo=apple&logoColor=white)](https://github.com/yash-garg/filmbox/releases/download/nightly/Filmbox-nightly-macos-arm64.dmg)
[![Releases](https://img.shields.io/github/v/release/yash-garg/filmbox?label=Release&color=24221E)](https://github.com/yash-garg/filmbox/releases)

**Fast, offline macOS RAW/JPEG photo editor with cinema & Fujifilm 3D LUTs, spot healing, and non-destructive batch export.**

Native Swift 6 · SwiftUI · CoreImage (`CIRAWFilter`) · Metal · Apple Vision

<br>

<img src="docs/screenshots/editor.png" alt="Filmbox editor" width="880">

</div>

---

## Features

| Area | Highlights |
|---|---|
| **RAW & Color** | GPU `CIRAWFilter` 16-bit linear decode for Sony `.ARW` (auto-pairs `.ARW` + `.JPG`), **Standard / Flat RAW** profile, **Display P3 / sRGB** output, live RGB/Luma histogram. |
| **30 Film Looks** | **12 real spectral `.cube` LUTs** (Kodak Vision3 50D/250D/500T/2393, Double-X 5222, Fuji Pro 400H, Natura 1600, C200, Ektar 100, Ektachrome 100D, Portra 800, Tri-X 400), **12 Fuji simulations**, **6 travel recipes**, Strength, Grain, plus **Import / Export `.cube`**. |
| **Auto-Grade** | On-device Apple Vision scene & face detection (`VNClassifyImageRequest` + `VNDetectFaceRectanglesRequest`) for single photos or unedited folders. |
| **Light & Crop** | White balance presets + Temp/Tint, Exposure, Contrast, Highlights, Shadows, Whites, Blacks, Vibrance, Saturation, Clarity, Sharpness, Vignette; Crop ratios, Rotate, Flip, and **Auto Straighten** (`VNDetectHorizonRequest`). |
| **Clean (Dust Heal)** | Non-destructive GPU spot healing for lens/sensor dust, plus one-click **Apply spots to all** across a trip folder. |
| **History & Export** | Persisted Git-style **Edit Timeline & Named Versions** (`⌘Y`), live folder watching, **Copy Photo (`⌘C`)**, and batch **JPEG / HEIF / PNG** export with live size estimates, preserved EXIF, and GPS stripping. |

## Shortcuts

| Key | Action | Key | Action |
|---|---|---|---|
| `⌘O` | Open photo or folder | `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `←` / `→` | Previous / next photo | `⌘Y` | Edit history & versions |
| `Hold Space` | Compare original | `⌘C` | Copy edited photo |
| `K` | Mark / unmark Kept | `⌥⌘C` / `⌥⌘V` | Copy / Paste look |
| `⌘+` / `⌘-` / `⌘0` | Zoom in / out / Fit | `⇧⌘A` | Auto-grade photo |
| `G` / `⌘\` | Grid / Toggle sidebar | `⇧⌘R` / `⌘E` | Reset all / Export |

## Build

Requires **macOS 15+** (Apple Silicon) and Xcode Command Line Tools (Swift 6).

```sh
swift test                       # run 17 unit tests
bash scripts/bundle-app.sh       # build build/Filmbox.app
bash scripts/package-dmg.sh      # package .dmg + SHA256SUMS.txt
```

Edits and history live non-destructively in `<folder>/.filmbox/edits.json`; exports write to `<folder>/Exports/` without touching originals.
