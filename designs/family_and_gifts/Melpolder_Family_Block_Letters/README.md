# Melpolder Family — Interlocking Abstract Block-Letter Sculpture

A custom freestanding, support-free 3D-printed architectural keepsake sculpture featuring the **Melpolder Family** (**Brad**, **Paras**, **Banoo**, and **Hank**) in bold interlocking block letters contained cleanly inside a single pure half-circle gallery arch, engineered for the **Bambu Lab P2S (with 4-slot AMS)**.

![Hero Preview](Hero_Preview.png)

## Design Highlights

- **Single Pure Half-Circle Arch Containment**: All four interlocking names sit **100% inside** one clean, unbroken semicircular arch (`R = 112 mm`) trimmed with a continuous metallic Champagne Gold outer halo — zero extra inner arcs, maximum open negative-space elegance.
- **True Interlocking Family Matrix**: All four names lock physically and visually together in an `8 × 5` layout with zero unintended letter collisions:
  ```
        [B]  A   N   O   O
    H    ·   R
  P [A]  R  [A]  S
    N    ·   D
    K
  ```
  - **BRAD** (vertical) locks into **BANOO** (horizontal) at **`B`** and into **PARAS** (horizontal) at the right **`A`**.
  - **HANK** (vertical) locks into **PARAS** (horizontal) at the left **`A`**.
  - **4 Perimeter Anchor Points**: **`K`** locks straight into the **MELPOLDER FAMILY** plinth, while **`P`**, **`H`**, and the outer **`O`** of **BANOO** lock directly into the inner wall of the pure half-circle arch (never poking past the outer gold rim).
- **Highlighted "Locking Keystone" Blocks**: The three shared intersection letters (**`B`**, **`A`**, **`A`**) step `+2.5 mm` proud with framed metallic gold interlocking borders.
- **100% Support-Free & Freestanding**:
  - **Print-time self-supported (`0.00°` overhangs on every part)**: Shares a dead-flat back plane (`Z = 0.0 mm`) and prints **flat on its back** on the Bambu Lab P2S with **zero supports**.
  - **Display-time self-supported**: Stands upright stably on its flat `228 × 28 mm` **MELPOLDER FAMILY** plinth foot (`CoG: X = -10.5 mm`, depth `12.39 mm` inside `[0, 28] mm`, low height `57.0 mm`).

## 4-Slot Bambu AMS Palette (Customizable per Person!)

| AMS Slot | Filament Color | Assigned Parts |
| --- | --- | --- |
| **Slot 1** | **Matte Charcoal / Slate Black PLA** | `Melpolder_Base_Plinth`, `Letter_Block_Tiles` |
| **Slot 2** | **Pearl Ivory / Matte White PLA** | `Name_Letters_Brad`, `Name_Letters_Paras`, `Name_Letters_Banoo`, `Name_Letters_Hank` |
| **Slot 3** | **Silk Champagne Gold / Bronze PLA** | `Keystone_Lock_Letters_B_A_A`, `Title_Melpolder_Block_Letters`, `Plinth_Accent_Trim_And_Family`, `Abstract_Ribbon_Accent` |
| **Slot 4** | **Deep Slate Navy PLA** | `Abstract_Interlocking_Frame` |

*(Per-Person Custom Colors: `Name_Letters_Brad`, `Name_Letters_Paras`, `Name_Letters_Banoo`, and `Name_Letters_Hank` are separate named sub-parts inside the `.3mf` so you can recolor any person's name in one click inside Bambu Studio's **Objects** panel.)*

## Included Files

- `Melpolder_Family_P2S_AMS_PrintPlate.3mf` — **Recommended primary print file.** Clean single half-circle arch design centered flat on the `256 × 256 mm` Bambu Lab P2S bed (`228.0 × 150.0 × 31.8 mm`, `0.00°` overhangs, zero supports).
- `Melpolder_Family_Upright_Display_Preview.3mf` — Upright shelf-display 3D preview. *(Use `PrintPlate.3mf` for printing.)*
- `Variant_With_Inner_Ribbons/` — Earlier twin inner-ribbon variant saved for side-by-side comparison (`Melpolder_Family_With_Inner_Ribbons_P2S_AMS.3mf` + previews).
- `Hero_Preview.png` & `Previews/` — High-resolution studio renders (front-right hero, straight front elevation, left 3/4, side depth profile, flat rear view, and P2S build plate layout).
- `STL/` — All 11 individual watertight binary STL parts plus `12_Melpolder_Family_Unified_SingleColor.stl`.
- `Sources/` — Full reproducible parametric generator (`generate_melpolder_family.mm`) and 3MF packager (`package_melpolder_3mf.py`).

## Recommended Bambu Lab P2S Settings

- **Machine Profile**: `Bambu Lab P2S 0.4 nozzle` (footprint `228.0 × 150.0 × 31.8 mm`)
- **Layer Height**: `0.16 mm Optimal @BBL P2S` or `0.20 mm Standard @BBL P2S`
- **Wall Generator**: `Arachne` | **Walls**: `3` | **Infill**: `15% Gyroid`
- **Supports**: **None required** (`0.00°` overhang on all 11 parts)
- **Top Surface Ironing (Optional)**: Enable `Top surfaces` ironing for satin-smooth front block-letter faces.

## Verified Geometry & Printability Audit

| Component | Triangles | Watertight / Manifold | Dimensions (mm) | Max Overhang |
| --- | ---: | --- | --- | ---: |
| `01_Melpolder_Base_Plinth` | 32 | 0 boundary / 0 non-manifold | `228.0 × 38.0 × 28.0` | `0.00°` |
| `02_Plinth_Accent_Trim_And_Family` | 620 | 0 boundary / 0 non-manifold | `210.8 × 4.8 × 3.0` | `0.00°` |
| `03_Title_Melpolder_Block_Letters` | 3,168 | 0 boundary / 0 non-manifold | `161.0 × 16.3 × 4.4` | `0.00°` |
| `04_Abstract_Interlocking_Frame` | 1,304 | 0 boundary / 0 non-manifold | `224.0 × 124.3 × 18.0` | `0.00°` |
| `05_Abstract_Ribbon_Accent` | 1,304 | 0 boundary / 0 non-manifold | `220.9 × 122.6 × 2.8` | `0.00°` |
| `06_Letter_Block_Tiles` | 4,000 | 0 boundary / 0 non-manifold | `149.7 × 101.7 × 24.5` | `0.00°` |
| `07_Keystone_Lock_Letters_B_A_A` | 2,148 | 0 boundary / 0 non-manifold | `54.8 × 54.8 × 5.0` | `0.00°` |
| `08_Name_Letters_Brad` | 1,108 | 0 boundary / 0 non-manifold | `9.5 × 47.6 × 4.8` | `0.00°` |
| `09_Name_Letters_Paras` | 2,640 | 0 boundary / 0 non-manifold | `83.9 × 10.3 × 4.8` | `0.00°` |
| `10_Name_Letters_Banoo` | 2,648 | 0 boundary / 0 non-manifold | `67.7 × 10.3 × 4.8` | `0.00°` |
| `11_Name_Letters_Hank` | 136 | 0 boundary / 0 non-manifold | `9.9 × 66.5 × 4.8` | `0.00°` |
