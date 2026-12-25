# Bambu Lab P2S — 3D Print Design Library

An organized, version-controlled library of 3D print designs tailored for the **Bambu Lab P2S** (`256 × 256 × 256 mm` build volume, `0.4 mm` hardened steel nozzle, AMS / AMS 2 Pro multi-color ready).

Every design lives in its own self-contained folder under `designs/<category>/<design>/` with its `.3mf` Bambu Studio project, optional pre-sliced `.gcode`, visual `preview.png`, and a dedicated print card (`README.md`).

---

## Design Catalog

<!-- CATALOG:START -->
Currently tracking **6 print-ready designs** across **1 collection(s)** (`~189.5 g` total PLA, `~3.8 hr` combined print time).

### Christmas ([View Collection](designs/christmas/README.md))

| Preview | Design | Size (mm) | Est. PLA | Time | Colors | Quick Links |
|---|---|---|---|---|---|---|
| <a href="designs/christmas/01_Merry_Christmas_Abstract_Relief/README.md"><img src="designs/christmas/01_Merry_Christmas_Abstract_Relief/preview.png" width="130" alt="Abstract Merry Christmas Starburst Plaque"></a> | [**Abstract Merry Christmas Starburst Plaque**](designs/christmas/01_Merry_Christmas_Abstract_Relief/README.md) | `176.0 × 126.0 × 12.0` | ~31.3 g | ~41 min | 4 colors: Festive Red, Metallic Gold, Pine Green, Snow White | [Details](designs/christmas/01_Merry_Christmas_Abstract_Relief/README.md) · [3MF](designs/christmas/01_Merry_Christmas_Abstract_Relief/merry_christmas_abstract_relief.3mf) · [G-code](designs/christmas/01_Merry_Christmas_Abstract_Relief/merry_christmas_abstract_relief.gcode) |
| <a href="designs/christmas/02_Santa_Claus_Figurine/README.md"><img src="designs/christmas/02_Santa_Claus_Figurine/preview.png" width="130" alt="Festive Santa Claus Tabletop Figurine"></a> | [**Festive Santa Claus Tabletop Figurine**](designs/christmas/02_Santa_Claus_Figurine/README.md) | `65.2 × 65.2 × 117.4` | ~37.6 g | ~44 min | 5 colors: Snow White, Coal Black, Festive Red, Warm Peach, Metallic Gold | [Details](designs/christmas/02_Santa_Claus_Figurine/README.md) · [3MF](designs/christmas/02_Santa_Claus_Figurine/santa_claus_figurine.3mf) · [G-code](designs/christmas/02_Santa_Claus_Figurine/santa_claus_figurine.gcode) |
| <a href="designs/christmas/03_Layered_Christmas_Tree/README.md"><img src="designs/christmas/03_Layered_Christmas_Tree/preview.png" width="130" alt="Spiral-Faceted Layered Christmas Tree with Star Topper"></a> | [**Spiral-Faceted Layered Christmas Tree with Star Topper**](designs/christmas/03_Layered_Christmas_Tree/README.md) | `88.6 × 88.6 × 142.5` | ~49.2 g | ~55 min | 5 colors: Snow White, Warm Brown, Pine Green, Festive Red, Metallic Gold | [Details](designs/christmas/03_Layered_Christmas_Tree/README.md) · [3MF](designs/christmas/03_Layered_Christmas_Tree/layered_christmas_tree.3mf) · [G-code](designs/christmas/03_Layered_Christmas_Tree/layered_christmas_tree.gcode) |
| <a href="designs/christmas/04_Nordic_Reindeer_Standee/README.md"><img src="designs/christmas/04_Nordic_Reindeer_Standee/preview.png" width="130" alt="Nordic Geometric Prancing Reindeer & Snowdrift Stand"></a> | [**Nordic Geometric Prancing Reindeer & Snowdrift Stand**](designs/christmas/04_Nordic_Reindeer_Standee/README.md) | `110.3 × 196.2 × 12.0` | ~21.9 g | ~28 min | 5 colors: Warm Brown, Metallic Gold, Festive Red, Coal Black, Snow White | [Details](designs/christmas/04_Nordic_Reindeer_Standee/README.md) · [3MF](designs/christmas/04_Nordic_Reindeer_Standee/nordic_reindeer_standee.3mf) · [G-code](designs/christmas/04_Nordic_Reindeer_Standee/nordic_reindeer_standee.gcode) |
| <a href="designs/christmas/05_Abstract_Snowflake_Ornament/README.md"><img src="designs/christmas/05_Abstract_Snowflake_Ornament/preview.png" width="130" alt="Abstract 6-Fold Mandala Snowflake Ornament"></a> | [**Abstract 6-Fold Mandala Snowflake Ornament**](designs/christmas/05_Abstract_Snowflake_Ornament/README.md) | `108.0 × 120.5 × 8.2` | ~12.9 g | ~20 min | 3 colors: Ice Blue, Snow White, Metallic Gold | [Details](designs/christmas/05_Abstract_Snowflake_Ornament/README.md) · [3MF](designs/christmas/05_Abstract_Snowflake_Ornament/abstract_snowflake_ornament.3mf) · [G-code](designs/christmas/05_Abstract_Snowflake_Ornament/abstract_snowflake_ornament.gcode) |
| <a href="designs/christmas/06_Jolly_Snowman_Figurine/README.md"><img src="designs/christmas/06_Jolly_Snowman_Figurine/preview.png" width="130" alt="Jolly Snowman Holiday Cheer Figurine"></a> | [**Jolly Snowman Holiday Cheer Figurine**](designs/christmas/06_Jolly_Snowman_Figurine/README.md) | `64.5 × 58.0 × 114.2` | ~36.6 g | ~40 min | 6 colors: Snow White, Festive Red, Carrot Orange, Coal Black, Warm Brown, Metallic Gold | [Details](designs/christmas/06_Jolly_Snowman_Figurine/README.md) · [3MF](designs/christmas/06_Jolly_Snowman_Figurine/jolly_snowman_figurine.3mf) · [G-code](designs/christmas/06_Jolly_Snowman_Figurine/jolly_snowman_figurine.gcode) |
<!-- CATALOG:END -->

---

## Repository Structure

```text
.
├── README.md                              # Main visual catalog & quick-start guide
├── docs/
│   ├── BAMBU_P2S_GUIDE.md                 # Bambu Studio workflow, AMS mapping & slicer presets
│   └── ADDING_DESIGNS.md                  # How to add standalone or scripted designs
├── designs/
│   ├── _template/                         # Copy-paste starter folder for new designs
│   └── christmas/                         # Seasonal Christmas collection (6 designs)
│       ├── README.md                      # Collection overview & specs
│       ├── manifest.json                  # Collection metadata
│       └── 01_.../ .. 06_.../             # Individual design folders (.3mf, .gcode, preview.png, README.md)
└── scripts/
    ├── cad_engine.py                      # Pure-Python 3MF, P2S G-code & preview engine
    ├── generate_christmas_prints.py       # Deterministic generator for the Christmas collection
    └── build_catalog.py                   # Validates designs & rebuilds all READMEs automatically
```

---

## Quick Start (Bambu Studio)

1. Browse the catalog above and download the `.3mf` file for the model you want to print.
2. Open it in **Bambu Studio** — select **Yes** if prompted to load as a single object with multiple parts.
3. Choose **Bambu Lab P2S 0.4 nozzle** and **Textured PEI Plate** (`55°C` for PLA).
4. Map your AMS slots under the **Objects** tab, slice, and print.

For detailed slicer presets and 4-slot AMS color consolidation tips, see [docs/BAMBU_P2S_GUIDE.md](docs/BAMBU_P2S_GUIDE.md).

---

## Managing & Regenerating Designs

All scripts use **zero external dependencies** (standard Python 3 only):

```bash
# Refresh all design cards, collection pages, and the catalog table above
python3 scripts/build_catalog.py

# Regenerate the Christmas collection (.3mf, .gcode, preview.png, manifest.json)
python3 scripts/generate_christmas_prints.py && python3 scripts/build_catalog.py
```

To add a new design or category (either from Bambu Studio / CAD or scripted), follow [docs/ADDING_DESIGNS.md](docs/ADDING_DESIGNS.md).
