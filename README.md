<p align="center">
  <img src="docs/images/app-icon.png" alt="PhotoBatchStamp Logo" width="128" height="128" />
</p>

<h1 align="center">PhotoBatchStamp</h1>

<p align="center">
  <strong>Analog-inspired Polaroid borders, burned-in optical EXIF stamps, a dedicated Darkroom editor with 19 film simulations, and batch export for macOS.</strong>
</p>

<p align="center">
  <a href="https://github.com/p4k9/PhotoBatchStamp/releases/latest">
    <img src="https://img.shields.io/github/v/release/p4k9/PhotoBatchStamp?label=Download&color=F59E0B&style=flat-square" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-black?style=flat-square&logo=apple" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
</p>

---

## Studio Workspace (`v1.1.0`)

A futuristic, fluid macOS interface designed to make both quick batch stamping and deep darkroom color grading effortless—for newcomers and seasoned photographers alike.

<p align="center">
  <img src="docs/images/ui-darkroom-mode.jpg" alt="PhotoBatchStamp Darkroom Mode" width="100%" />
  <br />
  <em><strong>Darkroom Mode (⌘D)</strong> — Obsidian studio canvas, floating glass action dock, Live Scope RGB histogram, 1-click Quick Refine Looks, and Visual Film Simulation Swatch Rack.</em>
</p>

| Stamp Mode Workspace | Welcome Splash Screen |
| :---: | :---: |
| ![Stamp Mode Workspace](docs/images/ui-stamp-mode.jpg) | ![Welcome Splash Screen](docs/images/ui-welcome-splash.jpg) |
| *Streamlined Stamp inspector with glowing Darkroom portal, floating dock, and live Polaroid/EXIF preview.* | *Optical-prism logo, interactive quick-start overview, and one-click Import & Launch.* |

---

## Sample Outputs

Created directly with **PhotoBatchStamp** using real Fujifilm X100S photos:

| Polaroid Border (`.borderFrame`) | Burned-In Optical (`.burnedIn`) |
| :---: | :---: |
| ![Polaroid Border Sample](docs/images/sample-polaroid-border.jpg) | ![Burned-In Optical Sample](docs/images/sample-burned-in-optical.jpg) |
| *Thin top/side margins + thicker chin with extended EXIF (`FUJIFILM X100S · 23mm · ISO 800 · f/11 · 1/800`)* | *Full-bleed luminance-aware `.auto` optical multiply stamp (`ISO 800 · f/11 · 1/480s`)* |

---

## Download

Grab the ready-to-run macOS app from [**GitHub Releases**](https://github.com/p4k9/PhotoBatchStamp/releases/latest):

1. Download **`PhotoBatchStamp-v1.1.0.zip`** and unzip it.
2. Drag **`PhotoBatchStamp.app`** into `/Applications`.
3. On first launch, right-click `PhotoBatchStamp.app` → **Open** (release builds are ad-hoc signed).

---

## Features

- **Futuristic, Approachable Studio UI**
  - **Fluid Mode Switchers & Floating Action Dock**: Smooth spring-animated `Stamp ↔ Darkroom` and `Polaroid ↔ Burned-In` pill switches paired with a floating bottom glass dock (`Compare`, `Crop`, `AI Crop`, `WB`, `Auto`, `90° Rotate`, `Reset`).
  - **Beginner-Friendly Tool Guide (`?`)**: Toggle plain-English inline hints on sliders and controls, double-click any slider title to reset it, and start fast with **1-Click Quick Refine Looks** (`Auto Balance`, `Warm Film`, `Crisp Street`, `Moody B&W`, `Night Glow`).
- **Dedicated Darkroom Mode (`⌘D`) & 19 Film Simulations**
  - Switch into an obsidian, distraction-free **Darkroom Mode** with warm safe-light accents, optional filmstrip collapse, live 64-bin **Live Scope** RGB/luminance histogram, **Before / After** split comparison (`\` or hold `Space`), Undo/Redo (`⌘Z` / `⇧⌘Z`), Copy/Paste edits (`⌥⌘C` / `⌥⌘V`), and **Reset to Original** (`⌥⌘R`).
  - **Visual Film Simulation Swatch Rack** (with `Fuji`, `Kodak`, `Cult`, and `All` category tabs, adjustable strength, and independent film grain):
    - **Fujifilm-Inspired (10):** Classic Chrome, Classic Neg., Velvia, Provia, Astia, PRO Neg. Hi, ETERNA, ACROS, Nostalgic Neg., REALA ACE
    - **Kodak-Inspired (6):** Gold 200, UltraMax 400, Portra 400, Portra 800, Tri-X 400, Ektachrome E100
    - **Cult & Experimental (3):** CineStill 800T (with red-orange halation), Ilford HP5 Plus 400, **Caffenol** (coffee-developed sepia monochrome)
  - **Full Darkroom Toolkit:** One-click **Auto Enhance** (`⌥⌘E`), click-to-sample **White Balance Eyedropper** (`⌥⌘W`), Warmth & Green↔Magenta Tint, Vibrance, Blacks & Whites points, Snapseed-style **Structure / Clarity** & **Sharpening**, **Halation / Bloom**, **Lens Vignette**, **Split Toning** (Highlights & Shadows), Flip H/V, interactive manual crop, single & batch **Vision AI Auto-Crop**, and inscribed auto-trim straighten.
- **Two Stamping Placements (Shared Bottom-Center Anchor)**
  - **Polaroid Border (`.borderFrame`)**: Thin top/side margins with a thicker bottom chin and customizable border & ink colors (defaults to pure black `#000000` on white `#FFFFFF`).
  - **Burned-In Optical (`.burnedIn`)**: Full-bleed stamps with `CIScreenBlendMode`, `CIAdditionCompositing`, `CIMultiplyCompositing`, luminance-aware `.auto` mode, and subtle optical glow.
- **Single-Line Caption, EXIF Date & Extended Camera Data**
  - Reads ISO, aperture, shutter speed, capture date, camera model, lens model, and focal length via `ImageIO` with safe APEX/TIFF fallbacks.
  - Defaults to `Menlo-Regular` with uppercase `ISO`; supports `YYYY-MM-DD`, `MM/DD/YYYY`, `Dec 19, 2026`, `YYYY/MM/DD`, `DD.MM.YYYY`, and custom per-photo date overrides.
  - Caption aligns **left**, optional EXIF/custom date centers in the **middle**, and camera/exposure data pushes **right** on a single horizontal line.
- **Saved Presets, Curation & Social/Print Export**
  - Save, load, delete, and import/export custom JSON presets.
  - Pick flags (`⌥⌘P`), 5-star ratings (`⌘1`–`⌘5`), filmstrip filtering (`All` / `Picked` / `Rated`), and **Export Picked Only**.
  - Single-photo (`⌘E`) and concurrent batch export (`⇧⌘E`) to JPEG, PNG, or HEIF with social/print sizing presets (`Original`, `Instagram 4:5`, `Square 1:1`, `Story 9:16`, `Web 2048px`, `4K / Print 3840px`) and EXIF metadata preservation.

---

## Keyboard Shortcuts

| Action | Shortcut |
| :--- | :--- |
| Import Photos or Folders | `⌘O` |
| Export Current Photo | `⌘E` |
| Export Batch | `⇧⌘E` |
| Undo / Redo | `⌘Z` / `⇧⌘Z` |
| Toggle Darkroom Editor | `⌘D` |
| Auto Enhance / WB Eyedropper | `⌥⌘E` / `⌥⌘W` |
| Before / After Split Compare | `\` *(or hold `Space` to peek Original)* |
| Toggle Crop Mode | `⌘K` |
| AI Auto-Crop | `⇧⌘A` |
| Rotate Left / Right 90° | `⌘[` / `⌘]` |
| Reset Photo to Original | `⌥⌘R` |
| Copy / Paste Edits | `⌥⌘C` / `⌥⌘V` |
| Pick Flag / Star Rating | `⌥⌘P` / `⌘1`–`⌘5` (`⌘0` clears) |
| Previous / Next Photo | `⌘←` / `⌘→` |

---

## Build, Test & Package from Source

**Requirements:** macOS 14.0+, Xcode 16+ / Swift 6 toolchain.

```bash
# Run the PhotoBatchCore XCTest suite (34 tests)
swift test

# Run the macOS app in debug mode
swift run PhotoBatchStamp

# Build a release double-clickable macOS .app bundle at dist/PhotoBatchStamp.app
./scripts/build-app.sh
```
