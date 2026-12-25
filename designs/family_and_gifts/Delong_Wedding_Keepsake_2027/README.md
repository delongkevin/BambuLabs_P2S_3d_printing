# Eternal Embrace — Delong Wedding Keepsake Sculpture (01/01/2027)

A custom romantic abstract 3D-printed keepsake sculpture designed in remembrance of the marriage of **Kevin Douglas Delong** and **Brittany Ann Delong** on **01/01/2027**, engineered specifically for the **Bambu Lab P2S (with AMS)**.

![Hero Preview](Hero_Preview.png)

## Artistic Concept

- **Twin Intertwined Ribbons ("Eternal Embrace")**: Two fluid, organically twisted lenticular ribbons rise together from the plinth, weave across one another at the lower infinity waist, open into a graceful high-shouldered abstract heart silhouette, and intertwine skyward as twin ascending flames—symbolizing two lives joined in harmony.
- **Architectural Pedestal Plinth**: Smoothly tapered stadium-oval base (`196 × 101 × 34.5 mm`) featuring an elephant-foot bottom relief chamfer, a 360° recessed shadow-line groove with a matching metallic accent band, and a 29.1° angled museum presentation lectern.
- **Museum-Grade Commemorative Nameplate**: Prints **dead flat on the build plate** so every serif of `Kevin Douglas Delong`, `&`, `Brittany Ann Delong`, and `01/01/2027` renders with razor-sharp `0.4 mm` nozzle clarity (zero stair-stepping), then drops cleanly into the recessed angled pedestal bezel (`0.25 mm` per-side clearance).

## Included Files

- `Delong_Wedding_Sculpture_P2S_AMS_PrintPlate.3mf` — **Recommended primary print file.** Open in Bambu Studio with the `Bambu Lab P2S 0.4 nozzle` profile. Both the upright sculpture and the flat commemorative plaque are pre-positioned on the `256 × 256 mm` plate with multi-part AMS color groups.
- `Delong_Wedding_Sculpture_Assembled_Preview.3mf` — Fully assembled 3D preview showing the finished keepsake with the nameplate seated in the pedestal.
- `Hero_Preview.png` & `Previews/` — High-resolution multi-angle studio renders (3/4 hero, front elevation, side profile, rear 3/4, typography macro close-up, and P2S build plate layout).
- `STL/` — Individual watertight binary STL parts plus unified single-color options:
  - `01_Pedestal_Base.stl`
  - `02_Pedestal_Accent_Band.stl`
  - `03_Ribbon_Left_Kevin.stl`
  - `04_Ribbon_Right_Brittany.stl`
  - `05_Sculpture_With_Pedestal_Unified.stl` (single-color sculpture + pedestal)
  - `06_Commemorative_Plaque_Back_Flat.stl`
  - `07_Commemorative_Plaque_Text_And_Frame_Flat.stl`
  - `08_Commemorative_Plaque_Combined_Flat.stl` (single STL for height-based color swap at `Z = 2.0 mm`)
  - `09_Delong_Complete_Assembled_Preview.stl`
- `Sources/` — Full reproducible parametric source code (`generate_delong_keepsake.mm` and `package_p2s_3mf.py`).

## Recommended Bambu Lab P2S Settings

- **Machine Profile**: `Bambu Lab P2S 0.4 nozzle` (fits comfortably inside `256 × 256 × 256 mm`; assembled footprint `196.0 × 101.0 × 234.3 mm`)
- **Layer Height**: `0.16 mm Optimal @BBL P2S` (recommended for ultra-smooth curved ribbon sheen) or `0.20 mm Standard @BBL P2S`
- **Wall Generator**: `Arachne` (default in Bambu Studio — ideal for crisp serif lettering)
- **Walls**: `3` walls (4 walls on pedestal if extra heft is desired)
- **Infill**: `15% Gyroid` (gives a solid, balanced low center of gravity)
- **Supports**: **None required** (100% support-free geometry; pedestal overhangs `≤ 45.4°`, ribbons `99%+ ≤ 50°` with monotonically rising `Z` and zero floating tips)
- **Brim**: Optional outer brim (`3–5 mm`) only if using Silk PLA on a smooth plate; Textured PEI usually needs no brim.
- **Ironing (Optional)**: Enable `Top surfaces` ironing on the Commemorative Plaque object only for a satin gallery finish.

## AMS Color Palette Recommendations

### 3-Color Luxury Gallery Palette (Default in `.3mf`)
1. **AMS Slot 1 — Pearl Ivory / Matte White / Marble PLA**: `Pedestal_Base`, `Ribbon_Left_Kevin`
2. **AMS Slot 2 — Silk Champagne Gold / Rose Gold PLA**: `Ribbon_Right_Brittany`, `Pedestal_Accent_Band`, `Commemorative_Plaque_Text_And_Frame`
3. **AMS Slot 3 — Matte Charcoal / Deep Navy / Espresso PLA**: `Commemorative_Plaque_Back`

### 2-Color Classic Palette (Minimal Filament Swaps)
- Print `Pedestal_Base` + `Ribbon_Left_Kevin` + `Commemorative_Plaque_Back` in **Matte Charcoal** (or **Pearl White**), and `Ribbon_Right_Brittany` + `Pedestal_Accent_Band` + `Commemorative_Plaque_Text_And_Frame` in **Silk Gold** (or **Rose Gold**).

### Single-Color Heirloom Option
- Print `05_Sculpture_With_Pedestal_Unified.stl` and `08_Commemorative_Plaque_Combined_Flat.stl` in **Carrara Marble PLA**, **Silk Bronze**, or **Silk Champagne Gold** (optional pause/filament swap at `Z = 2.0 mm` on the flat plaque to highlight the names and date!).

## Assembly (30 Seconds)

1. Remove both parts from the build plate once cool.
2. Dry-fit the flat-printed **Commemorative Plaque** into the recessed `29.1°` front pocket on the pedestal (`0.25 mm` clearance per side).
3. Apply 3–4 tiny dots of clear CA super glue (gel) to the recessed pocket floor and press the plaque firmly flush until set.

## Verified Geometry & Printability Audit

| Component | Triangles | Watertight / Manifold | Dimensions (mm) | Max Overhang |
| --- | ---: | --- | --- | ---: |
| `01_Pedestal_Base` | 6,542 | 0 boundary / 0 non-manifold | `196.0 × 101.0 × 34.5` | `45.4°` |
| `02_Pedestal_Accent_Band` | 1,632 | 0 boundary / 0 non-manifold | `195.3 × 100.3 × 2.4` | `0.0°` |
| `03_Ribbon_Left_Kevin` | 25,536 | 0 boundary / 0 non-manifold | `100.0 × 29.0 × 199.8` | `52.0°` (`99.8% ≤ 50°`) |
| `04_Ribbon_Right_Brittany` | 25,536 | 0 boundary / 0 non-manifold | `95.4 × 30.8 × 187.5` | `55.4°` (`99.2% ≤ 50°`) |
| `06_Commemorative_Plaque_Back` | 480 | 0 boundary / 0 non-manifold | `136.0 × 46.0 × 2.0` | `0.0°` |
| `07_Commemorative_Plaque_Text_And_Frame` | 51,424 | 0 boundary / 0 non-manifold | `132.4 × 42.4 × 1.0` | `0.0°` |

- **3D Ribbon Separation Clearance**: `4.32 mm` (clean light gap at both weaves, zero mesh collision)
- **Measured Typography Stroke Widths**: `Kevin Douglas Delong` (`0.65–1.45 mm`), `Brittany Ann Delong` (`0.50–1.43 mm`), `01/01/2027` (`0.65–1.03 mm`) — all safely above the `0.40 mm` nozzle width.
- **Combined Assembled Center of Gravity**: `(-0.38, +1.32, 29.19) mm` — dead-center over the `196 × 101 mm` base footprint for rock-solid tabletop stability.
