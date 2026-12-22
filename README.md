# PhotoBatchStamp

A native macOS SwiftUI app and Swift library (`PhotoBatchCore`) for batch-editing and stamping photos with Polaroid-style EXIF borders or full-bleed optical burned-in metadata stamps.

## Features

- **Two Stamping Placements (Shared Bottom-Center Anchor)**
  - **Polaroid Border (`.borderFrame`)**: Thin top/side margins with a thicker bottom chin and customizable border & ink colors (defaults to pure black `#000000` on white `#FFFFFF`).
  - **Burned-In Optical (`.burnedIn`)**: Full-bleed stamps with `CIScreenBlendMode`, `CIAdditionCompositing`, `CIMultiplyCompositing`, luminance-aware `.auto` mode, and subtle optical glow.
- **Single-Line Caption, EXIF Date & Extended Camera Data**
  - Reads ISO, aperture, shutter speed, capture date, camera model, lens model, and focal length via `ImageIO` with safe APEX/TIFF fallbacks.
  - Defaults to `Menlo-Regular` with uppercase `ISO`; supports `YYYY-MM-DD`, `MM/DD/YYYY`, `Dec 19, 2026`, `YYYY/MM/DD`, `DD.MM.YYYY`, and custom per-photo date overrides.
  - Caption aligns **left**, optional EXIF/custom date centers in the **middle**, and camera/exposure data pushes **right** on a single horizontal line.
- **Photo Editing, Cropping, Histogram & Film Style Filters**
  - Interactive manual crop overlay (`Original`, `Free`, `1:1`, `4:3`, `3:2`, `4:5`, `16:9`) plus single & batch **AI Auto-Crop** powered by Apple Vision saliency & face detection.
  - Rotation deltas (`90°` turns + inscribed auto-trim straighten), tonal sliders with live 64-bin RGB/luminance histogram, **Before / After** split comparison (`\` or hold Spacebar), Undo/Redo (`⌘Z` / `⇧⌘Z`), Copy/Paste edits (`⌥⌘C` / `⌥⌘V`), and **Reset to Original**.
  - 6 Kodak-inspired analog film style filters with adjustable strength and independent film grain slider: **Kodak Gold 200**, **UltraMax 400**, **Portra 400**, **Portra 800**, **Tri-X 400**, and **Ektachrome E100**.
- **Saved Presets, Curation & Social/Print Export**
  - Save, load, delete, and import/export custom JSON presets.
  - Pick flags, 5-star ratings, filmstrip filtering (`All` / `Picked` / `Rated`), and **Export Picked Only**.
  - Single-photo (`⌘E`) and concurrent batch export (`⇧⌘E`) to JPEG, PNG, or HEIF with social/print sizing presets (`Original`, `Instagram 4:5`, `Square 1:1`, `Story 9:16`, `Web 2048px`, `4K / Print 3840px`) and EXIF metadata preservation.

## Requirements

- macOS 14.0+
- Xcode 16+ / Swift 6 toolchain

## Build, Test & Package

```bash
# Run XCTest suite
swift test

# Run the macOS app in debug mode
swift run PhotoBatchStamp

# Build a release double-clickable macOS .app bundle at dist/PhotoBatchStamp.app
./scripts/build-app.sh
```
