# First Dance — Delong Wedding Keepsake Sculpture (01/01/2027)

A custom romantic wedding keepsake sculpture capturing **Kevin Douglas Delong** and **Brittany Anne Delong** holding each other closely during their **first dance**, mounted on the same sculpted architectural pedestal and museum-grade commemorative plaque (`01/01/2027`), engineered for the **Bambu Lab P2S (with 4-slot AMS)**.

*(Your original abstract twin-ribbon sculpture remains untouched in `../Delong_Wedding_Keepsake_2027/`.)*

![Hero Preview](Hero_Preview.png)

## Design Highlights

- **Intimate First Dance Embrace**: Stylized Willow Tree / gallery porcelain aesthetic with serene sculpted faces leaning tenderly cheek-to-cheek, Kevin's right arm wrapped warmly around Brittany's waist, and their inner hands clasped together at heart level as they sway.
- **Personalized Details**:
  - **Kevin (Groom)**: Taller silhouette (`~166 mm` above pedestal, `200.3 mm` total height), tailored charcoal/black tuxedo with crisp white dress shirt V-front, raised lapels, sculpted bowtie, and **short sculpted brown hair**.
  - **Brittany (Bride)**: Graceful slightly shorter stance leaning lovingly into Kevin, sweeping pleated sweetheart-neckline bridal gown swirling gently down to the plinth, and **shoulder-length wavy blonde hair** cascading naturally onto her shoulders and upper back.
- **Same Architectural Pedestal & Flat-Printed Nameplate**: Smooth tapered stadium-oval plinth (`196 × 103 × 34.5 mm`) with a 360° gold shadow-line accent band and a `29.1°` recessed pocket. The commemorative plaque (`Kevin Douglas Delong & Brittany Anne Delong — 01/01/2027`) prints **dead flat** on the plate for razor-sharp serif lettering and drops cleanly into the recessed pocket (`0.25 mm` per-side clearance).

## Simple 4-Color Bambu AMS Palette (Fits a Single 4-Slot AMS!)

| AMS Slot | Filament Color | Assigned Parts |
| --- | --- | --- |
| **Slot 1** | **Pearl Ivory / Matte White PLA** | `Pedestal_Base`, `Bride_Wedding_Gown_And_Shirt`, `Couple_Skin_Heads_And_Arms` *(porcelain figurine aesthetic!)* |
| **Slot 2** | **Warm Blonde / Champagne Gold PLA** | `Bride_Shoulder_Length_Blonde_Hair`, `Pedestal_Accent_Band`, `Commemorative_Plaque_Text_And_Frame` |
| **Slot 3** | **Matte Charcoal / Black PLA** | `Groom_Suit_Tuxedo`, `Commemorative_Plaque_Back` |
| **Slot 4** | **Warm Chestnut / Walnut Brown PLA** | `Groom_Short_Brown_Hair` |

*(Optional 5-Color Upgrade: `Couple_Skin_Heads_And_Arms` is already separated as its own clean sub-part in the `.3mf`! If you have a 5th spool or want to swap a slot, you can assign it a soft Warm Beige / Peach PLA in one click inside Bambu Studio.)*

## Included Files

- `Delong_First_Dance_P2S_AMS_PrintPlate.3mf` — **Recommended primary print file.** Both the upright couple sculpture and the flat commemorative plaque are pre-positioned on the `256 × 256 mm` Bambu Lab P2S build plate with the 4-color AMS palette pre-assigned.
- `Delong_First_Dance_Assembled_Preview.3mf` — Fully assembled 3D preview showing the finished keepsake with the nameplate seated in the pedestal.
- `Hero_Preview.png` & `Previews/` — High-resolution studio views (front-right hero, straight front, front-left, upper-body close-up, rear 3/4, and P2S build plate layout).
- `STL/` — Individual watertight binary STL parts plus unified single-color options:
  - `01_Pedestal_Base.stl`
  - `02_Pedestal_Accent_Band.stl`
  - `03_Groom_Suit.stl`
  - `04_Groom_Short_Brown_Hair.stl`
  - `05_Bride_Wedding_Gown_And_Shirt.stl`
  - `06_Bride_Shoulder_Length_Blonde_Hair.stl`
  - `07_Couple_Skin_Heads_And_Arms.stl`
  - `08_First_Dance_Sculpture_With_Pedestal_Unified.stl` (single-color heirloom print)
  - `09_Commemorative_Plaque_Back_Flat.stl`
  - `10_Commemorative_Plaque_Text_And_Frame_Flat.stl`
  - `11_Commemorative_Plaque_Combined_Flat.stl` (single STL for height-based color swap at `Z = 2.0 mm`)
- `Sources/` — Reproducible parametric generator (`generate_delong_first_dance.mm`) and 3MF packager (`package_first_dance_3mf.py`).

## Recommended Bambu Lab P2S Settings

- **Machine Profile**: `Bambu Lab P2S 0.4 nozzle` (overall size `196.0 × 103.0 × 200.3 mm`, well inside `256 × 256 × 256 mm`)
- **Layer Height**: `0.16 mm Optimal @BBL P2S` (recommended for smooth porcelain-like faces, hair waves, and gown folds) or `0.20 mm Standard @BBL P2S`
- **Wall Generator**: `Arachne` (for crisp raised plaque lettering)
- **Walls**: `3` walls | **Infill**: `15% Gyroid`
- **Supports**: **Tree (auto) — On build plate only / Critical regions only** (`Threshold angle: 30°`, `Top Z distance: 0.20 mm`). Over `99.2%` of the couple is self-supporting (`< 0.75%` surface area exceeds `55°`), so light tree supports will only touch tiny spots under the chins/outer elbows and snap away cleanly.
- **Assembly**: After printing, dry-fit the flat-printed Commemorative Plaque into the recessed front pocket on the pedestal and secure with 3–4 tiny dots of CA gel super glue.

## Verified Geometry & Printability Audit

| Component | Triangles | Watertight / Manifold | Dimensions (mm) |
| --- | ---: | --- | --- |
| `01_Pedestal_Base` | 6,542 | 0 boundary / 0 non-manifold | `196.0 × 103.0 × 34.5` |
| `02_Pedestal_Accent_Band` | 1,632 | 0 boundary / 0 non-manifold | `195.3 × 102.3 × 2.4` |
| `03_Groom_Suit` | 93,684 | 0 boundary / 0 non-manifold | `60.7 × 35.8 × 130.5` |
| `04_Groom_Short_Brown_Hair` | 19,576 | 0 boundary / 0 non-manifold | `22.2 × 23.5 × 23.0` |
| `05_Bride_Wedding_Gown_And_Shirt` | 146,868 | 0 boundary / 0 non-manifold | `77.8 × 67.9 × 131.3` |
| `06_Bride_Shoulder_Length_Blonde_Hair` | 47,656 | 0 boundary / 0 non-manifold | `33.0 × 29.4 × 42.9` |
| `07_Couple_Skin_Heads_And_Arms` | 52,348 | 0 boundary / 0 non-manifold | `47.2 × 28.4 × 73.5` |
| `09_Commemorative_Plaque_Back` | 480 | 0 boundary / 0 non-manifold | `136.0 × 46.0 × 2.0` |
| `10_Commemorative_Plaque_Text_And_Frame` | 52,480 | 0 boundary / 0 non-manifold | `132.4 × 42.4 × 1.0` |

- **Unified Couple Overhangs**: Only `1.33%` of surface area `> 45°` and `0.74% > 55°`.
- **Combined Assembled Center of Gravity**: `(+0.20, +5.61, 40.84) mm` — virtually dead-center over the `196 × 103 mm` pedestal footprint for rock-solid tabletop stability.
