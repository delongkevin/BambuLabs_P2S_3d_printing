# P2S conversion log

## 2026-11-28

### Software

- Found Bambu Studio 2.9.2.62 installed but failing to launch with Windows exit code `-1073741515` (`STATUS_DLL_NOT_FOUND`).
- Confirmed that the Windows Installer `msiserver` service registration was missing; the installer reported `0x80070424`.
- Restored the standard demand-start Windows Installer service using `C:\Windows\System32\msiexec.exe /V`.
- Installed Microsoft Visual C++ 2015-2022 Redistributable (x64), 14.52.37029.0.
- Installed Microsoft Edge WebView2 Runtime 158.0.4370.33.
- Bambu Studio now starts and remains running.

### Printer profiles

Bambu Studio includes:

- Machine: `Bambu Lab P2S 0.4 nozzle`
- Process: `0.20mm Standard @BBL P2S`
- Filament: `Bambu PLA Basic @BBL P2S`

### Inventory

Reusable geometry was found in:

- `Articulated-Names`
- `Halloween`
- `Kevin-Brittany`
- `Projector-Pole-Mount`
- Model-bearing 3MF projects in `FamilyPumpkins`, `Flex-toys`, and `me,brittany_brynlee`

No existing `.gcode` is treated as a conversion source.

All reusable STL and SCAD sources were copied into `Sources\` with their original project structure. Selected source 3MF projects from `FamilyPumpkins`, `Flex-toys`, and `me,brittany_brynlee` were also copied. Ender-, K2-, and G-code-specific outputs were not staged as source geometry.

### First completed conversion

`Kevin_Brittany_Ring_Holder_EndTable_180mm.stl` was sliced and exported with:

- P2S 0.4 mm nozzle
- 0.20 mm standard process
- Bambu PLA Basic
- Textured PEI plate
- 15% grid infill
- Sliced size: 180 x 128 x 50 mm
- Bambu Studio estimate: 89 minutes and 85.09 g

Outputs:

- `Converted\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_P2S_0.4_PLA.3mf`
- `Converted\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_P2S_0.4_PLA.gcode.3mf`
- `Converted\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_P2S_0.4_PLA.gcode`

### Generated G-code verification

The exported plate G-code was inspected after generation:

- Printer model: `Bambu Lab P2S`
- Printer settings: `Bambu Lab P2S 0.4 nozzle`
- Nozzle diameter: 0.4 mm
- Nozzle temperatures: 220 C, with a 190-240 C configured range
- Bed temperature: 55 C
- P2S startup, filament-change, layer-change, and end G-code are present
- Generated movement bounds: X 38.21-217.79 mm, Y 65.21-190.79 mm, Z 0.2-40 mm, all within 256 x 256 x 256 mm
- Shutdown turns off hotend, bed, part-cooling, auxiliary, and chamber fans
- No `M302 S0` cold-extrusion-disable command was found

The output is marked **converted and metadata-verified**, not physically print-tested.

### Elegant ring-holder revision

The 180 mm ring holder was redesigned to reduce the visually heavy cone:

- Base collar reduced from 26 mm diameter to a 20 x 16 mm oval.
- Main peg width reduced from 20 mm at the base to 13 mm.
- Straight conical taper replaced with a three-stage curved hull.
- Tip rounded to remove the abrupt pointed finish.
- Maximum printed Z height remains 50 mm, preserving the overall design silhouette and useful ring clearance.

The source SCAD was updated in both the original `Kevin-Brittany` project and the Bambu Labs source workspace. A new STL was generated with OpenSCAD.

Outputs:

- `Sources\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_Elegant.stl`
- `Converted\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_Elegant_P2S_0.4_PLA.3mf`
- `Converted\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_Elegant_P2S_0.4_PLA.gcode.3mf`
- `Converted\Kevin-Brittany\Kevin_Brittany_Ring_Holder_EndTable_180mm_Elegant_P2S_0.4_PLA.gcode`

Bambu Studio slice estimate:

- Overall object size: 180 x 128 x 50 mm
- Filament: 49.36 g
- Model printing time: 1 h 21 min 54 sec
- Total estimated time: 1 h 28 min 56 sec
- 15% grid infill
- P2S 0.4 mm nozzle, Bambu PLA Basic, textured PEI plate

The old conversion remains available for comparison. Generated G-code for the elegant revision was rechecked for P2S identity, 0.4 mm nozzle, PLA at 220 C/55 C, movement bounds within the 256 mm P2S envelope, normal hotend/bed/fan shutdown, and no cold-extrusion-disable command.

## Projector pole mount P2S conversion

### Source audit

The `Sources\` directory was audited. STL/SCAD files are printer-neutral, but source 3MF files are not automatically P2S-ready:

- Five Flex-toys 3MF files carry Creality K2 Plus profiles.
- `Me_Brittany_Brynlee.3mf` carries a Creality K2 Plus profile.
- Five FamilyPumpkins 3MF files carry Creality Ender-5 Max profiles.

These files remain source geometry only and are not in the P2S print queue.

### Split for the 256 mm bed

The projector's original rail was 63.05 x 343.52 x 16 mm and could not fit the P2S bed even diagonally. The CAD source was updated to export:

- Upper rails: 63.05 x 206.52 x 16 mm
- Lower rails: 18 x 137 x 16 mm
- Four 30 x 70 x 6 mm splice plates

Each rail uses a double-sided splice plate pair, with four M4 clearance holes per joint. The split is a modeled, unrated prototype and has no physical load-test result.

### P2S outputs

Five separate `.3mf`, sliced `.gcode.3mf`, and extracted `.gcode` jobs are stored in `Converted\Projector-Pole-Mount`:

- Fit test
- Two upper rails
- Two lower rails plus four splice plates
- Tray
- Two height pins

Every generated G-code was checked for Bambu Lab P2S identity, 0.4 mm nozzle, 220 C/55 C PLA temperatures, normal end shutdown, no `M302 S0`, and movement within 256 x 256 x 256 mm.

Committed process settings:

| Job | Walls | Infill | Model time | Filament |
| --- | ---: | --- | ---: | ---: |
| Fit test | 2 | 15% grid | 23m 59s | 12.94 g |
| Upper rails | 5 | 35% gyroid | 3h 22m 26s | 101.11 g |
| Lower rails + splice plates | 5 | 35% gyroid | 3h 27m 27s | 99.59 g |
| Tray | 4 | 30% gyroid | 2h 50m 25s | 94.82 g |
| Pins | 5 | 100% rectilinear/zig-zag | 6m 38s | 2.83 g |

`PRINT-FIRST.txt` contains hardware, fit sequence, limitations, and safety warnings. No projector was printed or load-tested.

## Five flex toys P2S conversion

The five existing flex-toy geometries—dog, snake, panda, dolphin, and
cat—were converted from the combined Ender/K2-era project into a single
Bambu Lab P2S job.

The existing 90% project was used because the original models contain sampled
flex gaps around 0.29-0.31 mm. Smaller scales reduce those clearances further
and were not selected for a one-plate 0.4 mm-nozzle print.

Outputs are in `Converted\Flex-toys`:

- `Five_Flexi_Animals_90pct_P2S_0.4_PLA.3mf`
- `Five_Flexi_Animals_90pct_P2S_0.4_PLA.gcode.3mf`
- `Five_Flexi_Animals_90pct_P2S_0.4_PLA.gcode`
- `PRINT-FIRST.txt`

All five animals were automatically arranged on one plate. The model scale
is 90%; approximate lengths are dog 140 mm, snake 194 mm, panda 113 mm,
dolphin 123 mm, and cat 90 mm.

Final G-code:

- Bambu Lab P2S 0.4 mm nozzle
- Bambu PLA Basic
- 0.20 mm layers, two walls, 15% grid infill
- Tree supports enabled
- One model plate with five distinct object label IDs
- Five object toolpath groups verified
- Toolpaths: X 7.78-246.42 mm, Y 56.31-199.69 mm, Z 0.2-43.8 mm
- Model time 5h 55m 24s; total 6h 2m 26s
- 174.83 g
- No cold-extrusion-disable command

No physical flex-movement test was performed.
