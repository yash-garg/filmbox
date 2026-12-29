# Filmbox — Native macOS Quick Photo Editor Design

## Intent & Why

After a trip with a Sony camera, you come home with hundreds of `.ARW` (RAW) and `.JPG` photos. Opening a heavy catalog tool like Lightroom for quick color grading and culling is slow and bloated, while basic viewers can't apply film looks or recover RAW highlights.

**Filmbox** is a fast, local-first native macOS app for moving through a trip folder quickly: browse shots on a filmstrip, apply Fujifilm-inspired 3D LUT film simulations, make fast non-destructive light and crop tweaks, and batch-export shareable JPEGs/HEIFs — all wrapped in the calm, tactile visual language of `android-toolbox`.

## Goals, Non-Goals, and Anti-Goals

### Goals
- **Fast on real Sony `.ARW` batches:** Open a folder of 100–500+ `.ARW`/`.JPG` files with smooth filmstrip scrolling and real-time GPU editing via Apple's `CIRAWFilter` + Metal-backed `CIContext`.
- **Great Fujifilm-inspired looks out of the box:** 8 carefully calibrated 33×33×33 3D LUTs inspired by iconic Fujifilm simulations (plus Strength and Film Grain), with live thumbnail previews on the active photo.
- **Quick, reversible edits:** Essential Light controls (Exposure, Contrast, Highlights, Shadows, Warmth, Tint, Vibrance), Crop/Straighten/Rotate/Flip, Copy/Paste look across shots, Keep flags, and non-destructive sidecar persistence.
- **Faithful `android-toolbox` design vibe:** Warm obsidian charcoal surfaces, warm paper active states, signal orange reserved strictly for output/export and active frame/crop handles, zero borders on controls, Archivo typography with tabular numerals, plain everyday labels, and live export size estimates.
- **Zero friction:** Standalone `.app` bundle built with SwiftPM (no Xcode GUI project required), 100% offline, never modifies original photos.

### Non-Goals
- Full DAM/catalog database, facial recognition, cloud sync, or album management across folders.
- Local masking/brushes, healing/clone tools, HDR/panorama stitching, or tone-curve/HSL editors.
- Editing video files or non-macOS platforms.

### Anti-Goals
- **Sluggish UI on RAWs:** Blocking the main thread while decoding 24–60 MP `.ARW` files.
- **Overwriting originals:** Originals must remain untouched; exports go to a dedicated folder (default `<trip-folder>/Exports/`).
- **Visual clutter / Lightroom-itis:** Dense collapsible accordions, bordered buttons, jargon ("Chromaticity", "Illuminant"), or orange used for everything.

## Constraints

- **Platform:** macOS 15+ on Apple Silicon (Swift 6, SwiftPM, Metal / CoreImage / AppKit / SwiftUI).
- **Distribution *(our call)*:** Unsandboxed local personal `.app` build (no App Sandbox / security-scoped bookmarks), allowing direct read/write access to trip folders, `.filmbox/edits.json`, and `Exports/`.
- **Offline & zero external runtime deps:** No `dcraw`, `ffmpeg`, or local web servers; all RAW decoding and GPU rendering use system CoreImage (`CIRAWFilter`, `CIColorCubeWithColorSpace`, `CIContext` on `MTLDevice`).
- **Non-destructive:** Edits are stored in `<trip-folder>/.filmbox/edits.json`; originals are read-only.

## Approaches Considered

| Approach | Summary | Trade-offs |
|---|---|---|
| **1. Native macOS (SwiftUI + CoreImage `CIRAWFilter` / Metal)** *(Picked)* | SwiftPM app using Apple's native GPU `CIRAWFilter` for 16-bit linear `.ARW` decoding, `CIColorCubeWithColorSpace` for 3D LUTs, and Metal-backed `MTKView` for live previews. | macOS-only; custom Toolbox-styled controls take slightly more code than CSS. Wins decisively on `.ARW` speed, real 16-bit RAW highlight/WB recovery, zero dev server, and native `.app` feel. |
| **2. Local Web App (Vite + React + TS + WebGL2 + Node/`sips`)** | Browser UI with WebGL2 3D LUT shaders and a tiny local Node server decoding `.ARW` via macOS `sips` to disk cache. | Fastest CSS polish, but requires running a local dev server and pre-developing `.ARW`s to disk (losing true linear RAW highlight recovery). |
| **3. Pure Browser SPA (WASM LibRaw + WebGL2)** | Zero backend; decodes `.ARW` in a Web Worker via WASM LibRaw. | Slow per 24–60 MP `.ARW`, high browser RAM usage, and limited folder write support outside Chromium. |

**Decision:** Picked **Approach 1 (Native macOS)** for real Apple Silicon `.ARW` performance, true 16-bit RAW recovery, and zero-friction launching.

## User Experience & Flows

### 1. Opening a Trip Folder
- **Empty state:** Clean dark window with a single primary button (**Open folder**) and drag-and-drop target for a folder or image file(s), plus a compact list of recent folders (if any).
- **Dropping individual image files *(our call)*:** Filmbox stays strictly folder-scoped. If you drop one or more image files instead of a folder, Filmbox opens the parent folder of the first dropped file and jumps straight to that photo (so `.filmbox/edits.json`, `Exports/`, and recent folders behave identically).
- **File discovery & RAW+JPEG pairing *(our call)*:** Scans the selected folder (top-level, non-recursive by default) for `.ARW`, `.JPG`, `.JPEG`, `.HEIC` (case-insensitive). When a `.ARW` and `.JPG` share the same filename stem (e.g. `DSC01234.ARW` + `DSC01234.JPG`), Filmbox pairs them into a single shot using the `.ARW` as the editing source (badged `RAW`) so you don't edit every photo twice. Standalone JPEGs appear normally (badged `JPG`).
- **Sorting:** Chronological by EXIF capture date (falling back to filename).

### 2. Main Editor Layout
Adapted from `android-toolbox` for desktop landscape proportions:

- **Top Bar (52 px, hairline bottom divider `#2B2924`):**
  - Left: **Open** icon/button + current folder name + photo counter (`12 / 148`, tabular numerals).
  - Center/Right:
    - **Before / After** toggle button (also hold `Space` as a shortcut — visible control first, shortcut second).
    - **Keep** toggle button (shortcut `K`; marks shots for batch export).
    - **Copy look** / **Paste look** secondary buttons (copies Look + Light settings, not Crop).
    - **Export** primary button (signal orange `#FF5B23`, the only primary button on screen).
- **Center Stage (flexible width, `#0F0E0C` background):**
  - Metal-backed GPU canvas showing the active photo with live LUT, Light, Grain, and Crop preview.
  - Subtle overlay tag (top-left, `bg` 72%, 24 px tall, `r-s` 6 px) showing `ORIGINAL` while comparing before/after, or `LOADING RAW` if a heavy RAW is decoding.
  - Click zoom toggle (`Fit` / `100%`) or double-click canvas to inspect sharpness.
- **Readout Bar (40 px, directly under the canvas, hairline top/bottom `#2B2924`):**
  - Left: `6000 × 4000 · RAW · Classic Chrome` (updates live when cropped or LUT changes).
  - Right: clickable `JPEG ≈ 4.2 MB ›` (live estimate for current photo with current export settings; clicking opens the Export sheet).
- **Bottom Filmstrip (96 px):**
  - Left compact filter segmented control: **All** / **Kept**.
  - Horizontally scrollable strip of cached thumbnails (aspect-filled `r-s` 6 px).
  - Active photo has a 2 px signal-orange ring (`#FF5B23`) — meaning "this is the active output".
  - Kept photos show a small warm-paper dot in the top-right corner of the thumbnail; edited photos show a subtle dim indicator dot.
  - Keyboard navigation: `←` / `→` moves between photos; `K` toggles Keep; `Space` holds original preview; `⌘Z` / `⇧⌘Z` undoes/redoes edits on the active photo *(our call: lightweight per-photo snapshot stack, coalesced on slider/crop drag end and button actions, autosaved to `.filmbox/edits.json`)*.
- **Right Inspector Panel (320 px fixed width, hairline left divider `#2B2924`):**
  - Top 3-way segmented control: **Look** · **Light** · **Crop**.
  - **Look tab:**
    - 2-column grid of Fujifilm-inspired simulation cards, each showing a live thumbnail of the current photo graded with that LUT + plain name below. Selected card uses warm-paper (`#EFE9DD`) label bar / selection frame (never orange).
    - **Built-in 8 + None simulations:**
      1. **Original** (identity / no LUT)
      2. **Classic Chrome** — muted saturation, cool cyan-slate shadows, soft highlight roll-off, documentary contrast
      3. **Classic Neg** — punchy contrast, cyan-shifted greens/skies, warm amber highlights, vintage consumer negative
      4. **Provia** — balanced, clean neutral slide film with gentle micro-contrast
      5. **Velvia** — vivid greens and magentas, deep blacks, rich landscape slide
      6. **Astia** — soft contrast, flattering warm-neutral skin tones, airy pastels
      7. **Reala Ace** — neutral faithful color, crisp tonal separation, smooth highlight compression
      8. **Nostalgic Neg** — warm amber highlights, deep rich shadows, editorial print feel
      9. **Acros** — high-acutance black & white with rich shadows, bright skin luminance, and fine tonal roll-off
    - **Import `.cube`…** secondary button at the bottom of the LUT grid so users can load custom 3D `.cube` LUTs (persisted in `~/Library/Application Support/Filmbox/LUTs/`).
    - **Strength** slider (`0%` – `100%`, default `100%`).
    - **Grain** segmented choice (`Off` / `Fine` / `Medium` / `Heavy`).
  - **Light tab:**
    - 7 sliders with tabular numeric readouts (double-click slider or tap value to reset that slider to `0`):
      - **Exposure** (`-3.0` to `+3.0` EV)
      - **Contrast** (`-100` to `+100`)
      - **Highlights** (`-100` to `+100`)
      - **Shadows** (`-100` to `+100`)
      - **Warmth** (`-100` to `+100`)
      - **Tint** (`-100` to `+100`)
      - **Vibrance** (`-100` to `+100`)
    - **Reset light** secondary button (reverts all 7 sliders to `0`).
  - **Crop tab:**
    - Interactive crop overlay on the canvas with **orange corner handles** (`#FF5B23`) and dark grip marks, shaded area outside the crop, rule-of-thirds grid while dragging.
    - **Aspect ratio** segmented/grid choice: `Free`, `Source`, `3:2`, `4:5`, `1:1`, `16:9`.
    - **Straighten** slider (`-45°` to `+45°`).
    - **Rotate** (`90°` CCW) and **Flip** (horizontal) secondary buttons.
    - **Reset crop** secondary button.

### 3. Export Sheet
Modal sheet (`surface` `#171613`, `r-l` 20 px corners, 62% black scrim; Escape or click outside closes):
- **Photos to export** segmented choice: **This photo** · **Kept (N)** · **All edited (N)**.
- **Format** stacked choice cards (warm paper fill when selected), each showing a plain description and live estimated size (single photo or estimated batch total):
  - **JPEG** *(default)* — "Plays everywhere. Great balance of size and quality."
  - **HEIF** — "Smaller files, native on Apple devices."
  - **PNG** — "Lossless, largest files."
- **Quality** segmented choice (for JPEG/HEIF): **Best** (`0.95`) · **Good** (`0.85`) · **Small** (`0.72`).
- **Size** stepped slider (long edge): `1200 px` · `2048 px` · `3000 px` · `4000 px` · `Full`.
- **Metadata & color space *(our call)*:** Preserves camera & capture-date EXIF (so exported trip photos sort chronologically in Apple/Google Photos), bakes orientation into pixels (orientation tag = `1`), encodes in **sRGB** (matching the sRGB 3D LUT space), and includes a **Remove location** switch (on by default to strip `{GPS}` metadata before sharing).
- **Save to** row: defaults to `<trip-folder>/Exports/` with a **Change…** button. Never overwrites existing files (auto-suffixes `-2`, `-3` if a collision occurs).
- Primary signal-orange button: **Save JPEG · ≈ 4.2 MB** (or **Save 24 JPEGs**).
- While exporting: sheet transitions to a clean progress view (large tabular `%` in Archivo Display, current filename, **Cancel** button that stops cleanly and deletes any incomplete temp file).
- Done state: summary (`24 photos saved · 86.4 MB`) + **Reveal in Finder** and **Done** buttons.

## Design System (`android-toolbox` Tokens)

Strictly follows `android-toolbox/design/DESIGN.md`:

- **Colors:**
  - `bg`: `#0F0E0C` (window & canvas background)
  - `surface`: `#171613` (segmented tracks, sheets, filmstrip well)
  - `raised`: `#24221E` (secondary buttons, hover states, unselected cards)
  - `line`: `#2B2924` (1 px structural hairlines only — never button borders)
  - `text` / `paper`: `#EFE9DD` (primary text, selected segmented fill, slider active fill)
  - `dim`: `#8F897D` (secondary labels, readouts)
  - `faint`: `#5C574E` (tertiary hints, inactive ticks)
  - `accent`: `#FF5B23` (strictly: primary Export/Save button, active crop box handles, active filmstrip frame ring)
  - `ink`: `#0F0E0C` (text drawn on `paper` or `accent` fills)
- **Spacing:** 4-pt scale (`4, 8, 12, 16, 24, 32`). 16 px gutter on every panel and sheet.
- **Radii:** `r-s` 6 px (thumbnails, overlay tags, inner selected segmented pill), `r-m` 10 px (buttons, segmented tracks, cards), `r-l` 20 px (export sheet), `r-full` (slider knobs, status dots). Concentric nesting (`outer - inset = inner`).
- **Typography:** **Archivo** bundled in app resources, tabular figures (`monospacedDigit`) everywhere:
  - Display: 40 pt / 800 (export progress `%`, done summary)
  - Title: 20 pt / 800 (sheet title, key readouts)
  - Body: 14–15 pt / 600 (buttons, options, slider labels)
  - Small: 12–13 pt / 500 (readout bar, meta, hints)
  - Label: 11 pt / 600 uppercase `+0.08em` tracking (section headers, overlay tags)
- **Icons *(our call)*:** macOS native **SF Symbols** (regular/medium weight, 16–20 pt) — follows Toolbox's principle ("Platform icons are recognised without thinking") without bundling a web icon font.
- **Native macOS UI integration:** Blend the `android-toolbox` palette, typography, and borderless control discipline with native macOS ergonomics — unified dark window titlebar/toolbar, standard macOS menu bar (`File`, `Edit`, `View` with real shortcuts), native `NSOpenPanel` for folder/LUT selection, native sheets/popovers/tooltips, native focus rings and scroll physics, and `NSWorkspace.shared.activateFileViewerSelecting` for Reveal in Finder.

## Image Processing Pipeline

All image processing runs on the GPU through a shared Metal-backed `CIContext` (16-bit half-float working space, linear extended sRGB where supported):

1. **Decode:**
   - `.ARW`: `CIRAWFilter(imageURL:)` with `scaleFactor` set to preview scale (~2048 px long edge) for interactive editing, and `1.0` (full resolution) for export. RAW `exposure` and `neutralTemperature` / `neutralTint` are driven directly from the Light sliders for genuine 16-bit RAW highlight recovery and white balance.
   - `.JPG` / `.HEIC`: `CIImage(contentsOf:options:[.applyOrientationProperty: true])`, downscaled to working preview size for interactive editing and full-res for export.
2. **Light adjustments:**
   - Exposure (if non-RAW), Temperature & Tint (if non-RAW), Highlights & Shadows (`CIHighlightShadowAdjust`), Contrast (`CIColorControls`), Vibrance (`CIVibrance`).
3. **3D LUT (Look):**
   - `CIColorCubeWithColorSpace` (33×33×33 float RGBA cube in sRGB color space).
   - **Strength** blends between the pre-LUT image and the LUT-graded image using `CIDissolveTransition` (or `CISourceOverCompositing` with alpha = strength) so `0%` is exact bypass and `100%` is full simulation.
4. **Film Grain:**
   - Procedural luminance-weighted organic grain (`CIRandomGenerator` + slight blur + monochrome + `CISoftLightBlendMode` with opacity scaled by `Fine` / `Medium` / `Heavy`) applied at resolution-consistent scale so preview and export match.
5. **Geometry (Crop / Straighten / Rotate / Flip):**
   - Applied as affine transforms + `cropped(to:)`. During Crop tab editing, the full uncropped image is shown dimmed behind the orange crop box; in Look/Light tabs and Export, the cropped result fills the stage.
6. **Caching & Performance:**
   - Fast embedded EXIF/QuickLook thumbnail extraction (`CGImageSourceCreateThumbnailAtIndex`) for instant filmstrip population even on a 500-RAW folder.
   - Working-resolution (~2048 px) decoded base image cached in a small bounded in-memory LRU cache (e.g. current + ±2 neighbor photos prefetched in the background) so arrow-keying through shots feels instant.
   - Export runs off the main thread in a cancellable `Task`, decoding full-res one photo at a time to keep peak RAM bounded.

## Project Structure

Located at `/Users/yash/Projects/personal/filmbox`:

```text
filmbox/
├── Package.swift
├── scripts/
│   └── bundle-app.sh              # Builds release binary & assembles Filmbox.app
├── Resources/
│   └── Fonts/                     # Bundled Archivo font files
├── Sources/
│   ├── FilmboxCore/               # Pure, testable core (no SwiftUI)
│   │   ├── Models/
│   │   │   ├── EditState.swift    # PhotoEdit, LightSettings, CropSettings, LookId
│   │   │   ├── ExportSettings.swift
│   │   │   └── PhotoItem.swift    # Paired RAW+JPG item metadata
│   │   ├── Storage/
│   │   │   ├── FolderScanner.swift
│   │   │   └── SidecarStore.swift # .filmbox/edits.json persistence
│   │   ├── LUT/
│   │   │   ├── CubeParser.swift   # Standard .cube 3D LUT parser
│   │   │   └── FujifilmLUTs.swift # Calibrated 33³ procedural LUT generators
│   │   └── Pipeline/
│   │       ├── ImagePipeline.swift # CIRAWFilter + Light + LUT + Grain + Crop + Export
│   │       └── ThumbnailCache.swift
│   └── FilmboxApp/                # SwiftUI + Metal UI
│       ├── FilmboxApp.swift       # App entrypoint, font registration, window setup
│       ├── State/
│       │   └── AppState.swift     # @Observable coordinator
│       ├── Theme/
│       │   ├── Tokens.swift       # Colors, spacing, radii, Archivo typography
│       │   └── Components.swift   # ToolboxSegmented, ToolboxSlider, ToolboxButton
│       └── Views/
│           ├── MainView.swift
│           ├── TopBar.swift
│           ├── CanvasStage.swift  # Metal MTKView + CropOverlay + Before/After tag
│           ├── ReadoutBar.swift
│           ├── FilmstripView.swift
│           ├── LookInspector.swift
│           ├── LightInspector.swift
│           ├── CropInspector.swift
│           ├── ExportSheet.swift
│           └── EmptyStateView.swift
└── Tests/
    └── FilmboxCoreTests/
        ├── FolderScannerTests.swift
        ├── SidecarStoreTests.swift
        ├── CubeParserTests.swift
        └── ImagePipelineTests.swift
```

## Decisions Left to the Builder

- Exact mathematical color-science tuning parameters for each of the 8 Fujifilm-inspired 33³ LUTs (as long as each is visually distinct, artifact-free, and true to the character of the named film simulation).
- Exact LRU cache capacities and background prefetch concurrency count (target: smooth 60 fps scrubbing under 1 GB RAM).
- Minor AppKit window chrome polish (hidden titlebar / dark appearance, app icon, `Info.plist` keys, drag-and-drop UTType handling).
- Additional keyboard shortcuts beyond `←`/`→`, `K`, `Space`, `⌘C`/`⌘V` (copy/paste look), `⌘E` (export), `⌘O` (open folder).
