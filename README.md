# PhotoBatchStamp

A native macOS SwiftUI app and Swift library (`PhotoBatchCore`) for batch-editing and stamping photos with Polaroid-style EXIF borders or full-bleed optical burned-in metadata stamps.

## Features

- **Two Stamping Placements (Shared Bottom-Center Anchor)**
  - **Polaroid Border (`.borderFrame`)**: Thin top/side margins with a thicker bottom chin and customizable border & ink colors (defaults to pure black `#000000` on white `#FFFFFF`).
  - **Burned-In Optical (`.burnedIn`)**: Full-bleed stamps with `CIScreenBlendMode`, `CIAdditionCompositing`, `CIMultiplyCompositing`, luminance-aware `.auto` mode, and subtle optical glow.
- **Single-Line Caption, EXIF Date & Exposure Data**
  - Reads ISO, aperture, shutter speed, and capture date via `ImageIO` with safe APEX/TIFF fallbacks.
  - Defaults to `Menlo-Regular` with uppercase `ISO`.
  - Caption aligns **left**, optional EXIF capture date centers in the **middle**, and exposure data pushes **right** on a single horizontal line.
- **Photo Editing, Cropping & Film Style Filters**
  - Interactive manual crop overlay with aspect ratio presets (`Original`, `Free`, `1:1`, `4:3`, `3:2`, `4:5`, `16:9`).
  - On-device **AI Auto-Crop** powered by Apple Vision saliency & face detection.
  - Rotation deltas (`90°` turns + fine straighten), tonal sliders (exposure, contrast, saturation, warmth, highlights, shadows), and one-click **Reset to Original**.
  - 6 Kodak-inspired analog film style filters with adjustable strength: **Kodak Gold 200**, **UltraMax 400**, **Portra 400**, **Portra 800**, **Tri-X 400**, and **Ektachrome E100**.
- **Concurrent Batch Export**
  - Exports JPEG, PNG, or HEIF with quality control, filename suffixes, collision handling, live progress, cancellation, and EXIF metadata preservation.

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
