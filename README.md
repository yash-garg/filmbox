<div align="center">

<img src="docs/assets/icon.png" alt="Filmbox" width="104">

# Filmbox

[![CI & Release](https://github.com/yash-garg/filmbox/actions/workflows/ci.yml/badge.svg)](https://github.com/yash-garg/filmbox/actions/workflows/ci.yml)
[![Download Latest DMG](https://img.shields.io/badge/Download-Latest%20macOS%20DMG-FF5B23?style=flat&logo=apple&logoColor=white)](https://github.com/yash-garg/filmbox/releases/download/nightly/Filmbox-nightly-macos-arm64.dmg)

**Fast, offline macOS photo editor for Sony RAW and JPEG trip folders.**

Swift 6 · SwiftUI · CoreImage · Metal · Apple Vision

<br>

<img src="docs/screenshots/editor.png" alt="Filmbox editor" width="880">

</div>

---

## Features

### Color & Light
- **16-bit RAW & HDR:** GPU `CIRAWFilter` decode for Sony `.ARW` (paired with `.JPG`), Flat RAW, Display P3 / sRGB, and XDR HDR preview + gain-map export.
- **35 built-in 3D LUTs:** Cinematic grades, spectral `.cube` film stocks (Vision3, Double-X, Pro 400H, Ektar, Tri-X), Fuji simulations, and `.cube` import/export.
- **Film & Light controls:** Strength, grain, 35mm halation, live RGB/Luma histogram, white balance eyedropper, and collapsible Tone / Color / RAW cards.
- **On-device Apple Vision:** Auto-grade single shots or whole folders, auto-straighten horizons, and lift subjects against backgrounds.

### Workflow & Cleanup
- **Lens Dust Heal:** Click-to-heal GPU spot removal with one-click **Apply spots to all**.
- **Fast Culling & Multi-Select:** Filter sidebar (`All`, `Kept`, `Edited`, `RAW only`) with `⌘`-click, `⇧`-click, and `⌘A` selection.
- **History & Versions (`⌘Y`):** Non-destructive edit timeline with named snapshots and per-photo undo/redo.

### Export & Updates
- **Batch Export & Clipboard:** Copy straight to clipboard (`⌘C`) or export PNG / JPEG / HEIF (`1080p` to `Full`) with an optional bottom **EXIF Strip** (`White`, `Paper`, `Dark`) and GPS toggle.
- **Automatic Updates:** Built-in Sparkle 2 updater with EdDSA-signed nightly checks (**Filmbox → Check for Updates…**).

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

After the first install, updates arrive automatically in-app via Sparkle.

## Build

Requires **macOS 15+** (Apple Silicon) and Xcode Command Line Tools (Swift 6).

```sh
swift test                       # run unit tests
bash scripts/bundle-app.sh       # build build/Filmbox.app
bash scripts/package-dmg.sh      # package .dmg + SHA256SUMS.txt
```

Edits and history live non-destructively in `<folder>/.filmbox/edits.json`; exports write to `<folder>/Exports/` without touching originals.
