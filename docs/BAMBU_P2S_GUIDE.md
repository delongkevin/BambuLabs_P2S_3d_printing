# Bambu Lab P2S Printing & Bambu Studio Guide

Reference settings and workflow for printing designs from this repository on a **Bambu Lab P2S** (`256 × 256 × 256 mm` build volume, `0.4 mm` hardened steel nozzle, AMS / AMS 2 Pro compatible).

---

## Printer Baseline

| Parameter | Value |
|---|---|
| Printer | Bambu Lab P2S (`0.4 mm` nozzle) |
| Build Volume | `256 × 256 × 256 mm` |
| Recommended Build Plate | Textured PEI Plate (`55°C` for PLA) |
| Default Filament | PLA (`1.75 mm`, `220°C` nozzle) |
| Standard Layer Height | `0.20 mm` (or `0.16 mm` Optimal for figurines) |

---

## Opening & Slicing `.3mf` Files in Bambu Studio

1. **Import the `.3mf` file**
   - Use **File → Import → Import 3MF/STL...** or drag-and-drop the `.3mf` onto the build plate.
   - If Bambu Studio asks *"Load these files as a single object with multiple parts?"*, click **Yes** so every multi-color sub-part stays locked in exact alignment.

2. **Verify Printer & Plate**
   - Printer: **Bambu Lab P2S 0.4 nozzle**
   - Plate: **Textured PEI Plate**

3. **Assign AMS / AMS 2 Pro Filaments**
   - Switch from **Global** to the **Objects** tab to view named color parts (for example, `Plaque_Base`, `Pine_Foliage_Tiers`, `Reindeer_Gold_Antlers`).
   - Map each sub-part to a loaded filament slot.
   - **4-Slot AMS Tip**: For 5–6 color designs (such as Santa, Tree, Reindeer, or Snowman), merge closely related accents (e.g., map Brown/Black or Orange/Red to a shared slot), or print in a single silk/matte PLA and hand-paint highlights.

4. **Recommended Process Settings**
   - **Process Preset**: `0.20mm Standard @BBL P2S` (`0.16mm Optimal` for smoother curves on figurines)
   - **Wall Loops**: `2`–`3`
   - **Sparse Infill**: `15%` Gyroid or Cubic
   - **Flush Into Objects' Infill**: **Enabled** (reduces purge waste on multi-color prints)
   - **Supports**: Follow each design's `README.md` card (most models in this repo are designed to be support-free)

5. **Slice & Print**
   - Always slice the `.3mf` inside **Bambu Studio** before sending to your physical P2S so native machine start routines (auto bed leveling, vibration compensation, flow dynamics calibration, and AMS swaps) are included.
   - Companion `.gcode` files stored alongside `.3mf` files are pre-sliced reference toolpaths that can be inspected in Bambu Studio's G-code previewer.
