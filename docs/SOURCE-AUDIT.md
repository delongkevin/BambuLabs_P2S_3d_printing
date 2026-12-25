# Bambu Labs P2S source audit

Audit date: 2026-11-28

## Source status

`Sources\` is not a folder of P2S-ready jobs.

| Source type | Status |
| --- | --- |
| STL | Printer-neutral geometry; must be imported and sliced for the P2S |
| SCAD | Editable source geometry; must be rendered and sliced for the P2S |
| Flex-toys 3MF | Geometry source only; embedded profile is Creality K2 Plus |
| `Me_Brittany_Brynlee` 3MF | Geometry source only; embedded profile is Creality K2 Plus |
| FamilyPumpkins 3MF | Geometry source only; embedded profile is Creality Ender-5 Max |
| `Converted\` 3MF/G-code | Candidate P2S output; only verified jobs in the conversion log are print-ready |

Do not print or directly transfer any file from `Sources\` until its generated P2S G-code has been checked.

## Projector pole project

The original monolithic rail is 63.05 x 343.52 x 16 mm and does not fit the P2S 256 x 256 x 256 mm bed, including diagonal placement.

The P2S conversion uses:

- Two upper rail segments, 63.05 x 206.52 x 16 mm each
- Two lower rail segments, 18 x 137 x 16 mm each
- Four 30 x 70 x 6 mm double-sided splice plates

The split is a modeled prototype only. The original mount is untested and unrated, and the new splice has not been mechanically load-tested.

## Flex-toy conversion

The five source animal 3MF files contain geometry plus K2 Plus profiles. A new
single-color P2S project was built from the existing combined 90% geometry:

- `Converted\Flex-toys\Five_Flexi_Animals_90pct_P2S_0.4_PLA.3mf`

The 90% version is the smallest retained five-animal design selected for the
P2S plate. It was not scaled below 90% because the original sampled flex gaps
were already approximately 0.29-0.31 mm.

The final sliced package contains one plate and five object labels. It is
P2S-ready at the file-validation level but still requires physical support
removal and articulation testing.
