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

- **Native RAW & HDR:** GPU 16-bit `CIRAWFilter` decode for Sony `.ARW` (auto-paired with `.JPG`), **Standard / Flat RAW**, **Display P3 / sRGB**, and **HDR (XDR)** live preview + ISO gain-map export.
- **35 built-in 3D LUTs:** 5 Cinematic Grades, 12 spectral `.cube` cinema & analog stocks (Kodak Vision3, Double-X, Fuji Pro 400H, Ektar, Tri-X), 12 Fuji simulations, and 6 travel recipes, plus Strength, Grain, 35mm Halation, and **Import / Export `.cube`**.
- **On-device Auto-Grade & Subject Lift:** Apple Vision scene & face detection that grades a single shot or an entire unedited folder, plus foreground Subject / Background exposure masking.
- **Collapsible Light & Crop:** Organized Tone, White Balance (with eyedropper), Color & Detail, Subject, and RAW/Output cards, live RGB/Luma histogram, aspect ratios, and Vision **Auto Straighten**.
- **Lens Dust Heal (`Clean`):** Click-to-heal GPU spot removal with one-click **Apply spots to all** for recurring sensor dust.
- **Multi-Select, Filter & History (`⌘Y`):** `⌘`-click, `⇧`-click, and `⌘A` multi-select in the sidebar, filter popover (`All`, `Kept`, `Not kept`, `Edited`, `Unedited`, `RAW only`), persisted edit timeline with named versions, and per-photo undo/redo.
- **Fast Sharing & Export:** **Copy Photo (`⌘C`)** straight to clipboard, or batch export selected, kept, or edited photos to **PNG / JPEG / HEIF** (`1080p`, `2K`, `4K`, `Full`) with optional **EXIF Strip** (`White`, `Paper`, `Dark`), live size estimates, and optional GPS stripping.
- **Automatic Updates:** Built-in **Sparkle 2** updater with EdDSA-signed daily checks for the latest nightly build (`Filmbox → Check for Updates…`).

## Shortcuts

| Key | Action | Key | Action |
|---|---|---|---|
| `⌘O` | Open photo or folder | `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `↑` / `↓` | Previous / next photo | `⌘Y` | Edit history & versions |
| `⌘`-click / `⇧`-click / `⌘A` | Multi-select photos | `⌘C` | Copy edited photo |
| `Hold Space` | Compare original | `⌥⌘C` / `⌥⌘V` | Copy / Paste look |
| `K` | Mark / unmark Kept | `⇧⌘A` | Auto-grade photo |
| `⌘+` / `⌘-` / `⌘0` | Zoom in / out / Fit | `⇧⌘R` / `⌘E` | Reset photo / Export |
| `G` / `⌘\` | Grid / Toggle sidebar | | |

## Install

Download the latest **`.dmg`** from the badge above and drag **Filmbox** into **Applications**.

Because builds are ad-hoc signed (no Apple Developer ID), macOS Gatekeeper may block the first launch. Clear the quarantine flag once:

```sh
xattr -cr /Applications/Filmbox.app
```

After the first install, updates are delivered automatically in-app via Sparkle (**Filmbox → Check for Updates…**).

## Build

Requires **macOS 15+** (Apple Silicon) and Xcode Command Line Tools (Swift 6).

```sh
swift test                       # run unit tests
bash scripts/bundle-app.sh       # build build/Filmbox.app
bash scripts/package-dmg.sh      # package .dmg + SHA256SUMS.txt
```

Edits and history live non-destructively in `<folder>/.filmbox/edits.json`; exports write to `<folder>/Exports/` without touching originals.
