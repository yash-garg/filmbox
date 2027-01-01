<div align="center">

<img src="docs/assets/icon.png" alt="Filmbox" width="104">

# Filmbox

[![CI & Release](https://github.com/yash-garg/filmbox/actions/workflows/ci.yml/badge.svg)](https://github.com/yash-garg/filmbox/actions/workflows/ci.yml)
[![Download Latest DMG](https://img.shields.io/badge/Download-Latest%20macOS%20DMG-FF5B23?style=flat&logo=apple&logoColor=white)](https://github.com/yash-garg/filmbox/releases/download/nightly/Filmbox-nightly-macos-arm64.dmg)

**Fast, offline macOS RAW/JPEG photo editor with cinema & Fujifilm 3D LUTs, spot healing, and non-destructive batch export.**

Native Swift 6 · SwiftUI · CoreImage · Metal · Apple Vision

<br>

<img src="docs/screenshots/editor.png" alt="Filmbox editor" width="880">

</div>

---

## Features

- **Native RAW & HDR** — GPU 16-bit `CIRAWFilter` decode for Sony `.ARW` (auto-paired with `.JPG`), **Standard / Flat RAW**, **Display P3 / sRGB**, and **HDR (XDR)** live preview + ISO gain-map export.
- **35 built-in 3D LUTs** — 5 Cinematic Grades, 12 real spectral `.cube` cinema & analog stocks (Kodak Vision3, Double-X, Fuji Pro 400H, Ektar, Tri-X), 12 Fuji simulations, and 6 travel recipes — plus Strength, Grain, and **Import / Export `.cube`**.
- **On-device Auto-Grade** — Apple Vision scene & face detection that grades a single shot or an entire unedited trip folder automatically.
- **Full Light & Crop** — White balance presets, Tone & Color sliders, live RGB/Luma histogram, aspect ratios, and Vision **Auto Straighten**.
- **Lens Dust Heal (`Clean`)** — Click-to-heal GPU spot removal with one-click **Apply spots to all** for recurring sensor dust.
- **Filter, History & Versions (`⌘Y`)** — Filter sidebar (`All`, `Kept`, `Not kept`, `Edited`, `Unedited`, `RAW only`), persisted Git-style edit timeline with named snapshots, per-photo undo/redo, and folder-wide reset.
- **Fast Sharing & Export** — **Copy Photo (`⌘C`)** straight to clipboard, or batch export **PNG / JPEG / HEIF** (`1080p`, `2K`, `4K`, `Full`) with live size estimates, preserved EXIF, and optional GPS stripping.

## Shortcuts

| Key | Action | Key | Action |
|---|---|---|---|
| `⌘O` | Open photo or folder | `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `↑` / `↓` | Previous / next photo | `⌘Y` | Edit history & versions |
| `Hold Space` | Compare original | `⌘C` | Copy edited photo |
| `K` | Mark / unmark Kept | `⌥⌘C` / `⌥⌘V` | Copy / Paste look |
| `⌘+` / `⌘-` / `⌘0` | Zoom in / out / Fit | `⇧⌘A` | Auto-grade photo |
| `G` / `⌘\` | Grid / Toggle sidebar | `⇧⌘R` / `⌘E` | Reset photo / Export |

## Install

Download the latest **`.dmg`** from the badge above and drag **Filmbox** into **Applications**.

Because builds are ad-hoc signed (no Apple Developer ID), macOS Gatekeeper may block the first launch — clear the quarantine flag once:

```sh
xattr -cr /Applications/Filmbox.app
```

## Build

Requires **macOS 15+** (Apple Silicon) and Xcode Command Line Tools (Swift 6).

```sh
swift test                       # run unit tests
bash scripts/bundle-app.sh       # build build/Filmbox.app
bash scripts/package-dmg.sh      # package .dmg + SHA256SUMS.txt
```

Edits and history live non-destructively in `<folder>/.filmbox/edits.json`; exports write to `<folder>/Exports/` without touching originals.
