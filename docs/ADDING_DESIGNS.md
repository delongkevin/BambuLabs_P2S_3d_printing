# Adding & Organizing 3D Print Designs

This repository organizes prints by **category** under `designs/<category>/<design_folder>/`, keeping every design self-contained and easy to browse directly on GitHub.

---

## Folder Structure Convention

```text
designs/
├── _template/                     # Copy this folder to start a new design
├── christmas/                     # Category folder (lowercase, snake_case)
│   ├── README.md                  # Auto-generated category gallery & table
│   ├── manifest.json              # Optional collection metadata (for scripted batches)
│   └── 01_My_Design_Name/         # Individual design folder
│       ├── README.md              # Print card (auto-generated or hand-edited)
│       ├── design.json            # Optional per-design metadata (for standalone designs)
│       ├── my_design_name.3mf     # Primary Bambu Studio multi-part 3MF
│       ├── my_design_name.gcode   # Optional reference G-code
│       └── preview.png            # Preview render or photo for GitHub catalog
└── functional/                    # Add new categories as needed (e.g., printer_mods, decor, gifts)
```

---

## Option A: Adding a Standalone Design (Bambu Studio / CAD / STL / 3MF)

1. Pick or create a category folder under `designs/` (e.g., `designs/printer_mods/`, `designs/household/`, `designs/gifts/`).
2. Copy `designs/_template/` into that category and rename it (e.g., `designs/printer_mods/01_Purge_Chute/`).
3. Place your `.3mf` (and optional `.stl`, `.step`, `.gcode`, and `preview.png`) in the folder.
4. Fill in `design.json` with the title, dimensions, filament estimate, colors, and support notes.
5. Refresh all catalog tables and design cards automatically:

```bash
python3 scripts/build_catalog.py
```

---

## Option B: Adding a Scripted / Parametric Design Collection

1. Use `scripts/cad_engine.py` (or write a new script under `scripts/generate_<category>.py`).
2. Output each design folder and a `manifest.json` into `designs/<category>/`.
3. Run the generator and rebuild the catalog:

```bash
python3 scripts/generate_christmas_prints.py
python3 scripts/build_catalog.py
```

---

## File Size & Git Tips

- Prefer `.3mf` over raw uncompressed `.stl` — `.3mf` is ZIP-compressed, smaller in Git, and preserves multi-color AMS part assignments and print settings.
- Keep individual files under **50 MB** (GitHub's soft warning limit; 100 MB is the hard limit). If you ever store very large `.gcode` or high-poly `.stl` files, consider omitting `.gcode` and keeping only the `.3mf` source project.
