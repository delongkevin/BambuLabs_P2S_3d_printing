# Bambu Lab AMS 2 Pro — Universal Fixed-Track Small Spool Adapter (200g / 250g / 500g)

A 100% 3D-printable, zero-hardware, **fixed-track carrier adapter** engineered specifically to let smaller filament spools (`200g`, `250g`, and `500g`) feed, retract/reload, and **auto-rotate dry (up to 65°C)** reliably inside the **Bambu Lab AMS 2 Pro**.

![Assembled Preview](Hero_Preview.png)

## Why a Fixed-Track Carrier Design?

The **Bambu Lab AMS 2 Pro** requires spools to stay strictly within its official envelope:
- **Outer Rolling Diameter**: `197.0 – 202.0 mm` *(this adapter is exact **`Ø 200.0 mm`**)*
- **Outer Track Width**: `50.0 – 68.0 mm` *(this adapter locks at exact **`64.0 mm`** regardless of how narrow the mini spool inside is!)*

Simple two-piece screw-together spool adapters fail on narrow `32–42 mm` mini spools because tightening them pulls the outer wheels closer than `50 mm`, causing them to drop off or wobble on the AMS 2 Pro drive rollers—or allowing the mini spool to slip during fast retraction/reloading.

### How This Adapter Solves Every AMS 2 Pro Challenge
1. **Always-Fixed `Ø 200.0 × 64.0 mm` Rolling Track**: `02_Outer_Wheel_B` seats against a solid axial hard-stop shoulder (`Z = 56.0 mm`) and locks onto an integral **hexagonal anti-rotation key** (`11.6 mm` AF) with a recessed flush `M12 × 2.4` thumb lock-nut (`0.4 mm` below the outer wheel face). Both `Ø 200 mm` wheels ALWAYS stay locked at exact `64.0 mm` width and spin together as one rigid unit.
2. **Positive Non-Slip Roller Traction**: Both `Ø 200.0 mm` rims feature `96` subtle `0.22 mm` micro-traction flutes (`Ø 199.56 – 200.0 mm`) with `1.0 mm` side chamfers for clean AMS 2 Pro roller grip without rubbing the slot walls.
3. **Universal Dual-Cone Bore Clamping (`Ø 20 – 58 mm` Center Holes!)**: Two interchangeable quick-swap pairs of `M18 × 3.6` coarse-threaded (`42.8°` printable flanks, `0.35 mm` radial clearance) ridged grip cones clamp your mini spool **dead-concentric** and **rotationally locked** onto the central spindle so it NEVER slips during AMS retraction/reloading:
   - **Small-Bore Cones (`Ø 20 – 38 mm` bore, `8.5 mm` tall)**: Fits **Amolen 200g / 250g** mini bundles and narrow proprietary cores (`20 – 38 mm` center hole, `26 – 44 mm` wide).
   - **Standard-Bore Cones (`Ø 36 – 58 mm` bore, `11.5 mm` tall)**: Fits **Sunlu 250g** (both older `42 mm` and newer `52 mm` cores), **eSun / Overture / Bambu-core 250g–500g** spools (`36 – 58 mm` center hole, `30 – 51 mm` wide).
4. **Fits Mini Spools up to `Ø 184 mm` OD**: Open 5-spoke wheels (`Ø 185 mm` inner rim clearance) leave full visibility and unobstructed filament unwinding straight into the AMS 2 Pro feeder funnel.

![Exploded Assembly](Previews/03_Exploded_Assembly_Order.png)

## Included Files

- `Plate_1_MainWheel_SmallCones_LockNut_P2S.3mf` — **Print Plate 1 of 2**: `01_Main_Wheel_And_Spindle`, `2×` Small-Bore Cones (`20–38 mm`), and `05_Flush_End_Lock_Nut` (all clear of the front P2S purge line).
- `Plate_2_OuterWheel_StdCones_P2S.3mf` — **Print Plate 2 of 2**: `02_Outer_Wheel_B` and `2×` Standard-Bore Cones (`36–58 mm`).
- `STL/` — Individual watertight binary STLs (`01` through `05`) if you want to reprint extra cones or individual parts.
- `Previews/` — High-resolution assembled, side-track, exploded assembly, and both P2S build plate layout views.
- `Sources/` — Parametric C++ generator (`generate_ams2pro_adapter.mm`) and 3MF packager (`package_ams2pro_3mf.py`).

## Recommended Bambu Lab P2S Print Settings

- **Filament Material (IMPORTANT for AMS 2 Pro Active Drying!)**:
  - **PETG, ABS, or ASA (Strongly Recommended)**: The AMS 2 Pro heats up to **65°C** during active drying—PETG/ABS/ASA will stay rock-solid and never warp or soften during drying cycles.
  - **PLA**: Works fine ONLY if you do **not** run AMS 2 Pro active drying above `45°C` with the adapter inside. *(Avoid Silk/Matte PLA—their weaker layer adhesion is not ideal for threaded shafts.)*
- **Layer Height**: `0.16 mm Optimal @BBL P2S` (recommended for silky-smooth threads!) or `0.20 mm Standard @BBL P2S`
- **Walls (Perimeters)**: **`4` walls** (critical for strong spindle and thread shear strength!)
- **Infill**: **`25% Gyroid`** (gives sturdy rigidity + ~175 g carrier mass for smooth non-bouncing roller traction!)
- **Supports**: **OFF** (100% support-free; `42.8° / 42.1°` coarse trapezoidal thread flanks and outward-stepping counterbore)
- **Seam Position**: `Aligned` or `Random` (avoid putting seams directly across thread flanks if possible; Bambu's `Aligned` works cleanly).

## 10-Second Loading & Assembly Order

1. **Choose your cone pair** (`Small-Bore 20–38 mm` for Amolen/mini cores, or `Standard-Bore 36–58 mm` for Sunlu/eSun/500g cores).
2. **Thread Cone A** (flat scalloped flange toward Wheel A) onto `01_Main_Wheel_And_Spindle`—position it so your mini spool will sit roughly centered between the two wheels (near the hub for wide `45–51 mm` spools, or ~8–10 mm up the spindle for narrow `32–38 mm` spools).
3. **Slide your small spool** onto Cone A.
4. **Thread Cone B** (tapered tip pointing into the spool bore) down until both cones snugly wedge and lock the small spool onto the spindle. *(Test by twisting the small spool—it should turn Wheel A with zero slip!)*
5. **Drop `02_Outer_Wheel_B`** onto the hexagonal key at the top of the spindle until it seats flush on the hard-stop shoulder (`64.0 mm` fixed outer width).
6. **Spin on `05_Flush_End_Lock_Nut`** inside the recessed counterbore until finger-tight.
7. Drop the loaded `Ø 200 × 64 mm` carrier into any **AMS 2 Pro** slot and feed your filament into the funnel!

## Verified Geometry & Printability Audit

| Part | Triangles | Watertight / Manifold | Dimensions (mm) | Notes |
| --- | ---: | --- | --- | --- |
| `01_Main_Wheel_And_Spindle` | 47,908 | 0 boundary / 0 non-manifold | `Ø 200.0 × 63.6` | `M18×3.6` (`42.8°` flanks) + `11.6 mm` Hex + `M12×2.4` |
| `02_Outer_Wheel_B` | 13,636 | 0 boundary / 0 non-manifold | `Ø 200.0 × 8.0` | `12.04 mm` Hex socket + `Ø 29.6 mm` flush counterbore |
| `03_SmallBore_Clamp_Cone_20_38mm` | 24,480 | 0 boundary / 0 non-manifold | `Ø 42.4 × 8.5` | Fits `Ø 20–38 mm` bores, `0.35 mm` thread clearance |
| `04_StdBore_Clamp_Cone_36_58mm` | 24,480 | 0 boundary / 0 non-manifold | `Ø 61.4 × 11.5` | Fits `Ø 36–58 mm` bores, `0.35 mm` thread clearance |
| `05_Flush_End_Lock_Nut` | 14,112 | 0 boundary / 0 non-manifold | `Ø 27.6 × 4.4` | Knurled `M12×2.4` nut, sits `0.4 mm` flush below `64 mm` |
