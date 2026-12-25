# Control Fidget Spinners

Four three-lobe spinner bodies with tactile controls:

- **Combo**: rotary knob, rocker switch, and push button.
- **Knob**: three ridged rotary knobs.
- **Switch**: three snap-in rocking toggles.
- **Button**: three low-travel push controls.

## Files

- `Sources\Control_Fidget_Spinners.scad`: editable parametric source.
- `STL\*_Body.stl`: spinner bodies.
- `STL\*_Parts.stl`: matching moving controls and retainers.
- `STL\Hub_Grip.stl`: optional printed center grip for an M8 axle; print two.

## Hardware

Each body uses one standard **608 bearing, 22 x 8 x 7 mm** in the center pocket. Fit can vary by filament; adjust `center_bearing_d` in the SCAD source if needed. The bearing is optional during visual review, but should be installed before final use. Add an **M8 x 30 mm bolt with a low-profile nut** if using the optional center grips.

The controls are hardware-free. Install push-button and knob stems from the top, then press their retainers onto the stem from below. Rocker axles flex into the opposing support slots. The push-button leaf arms act as its return spring; PETG is recommended.

## Recommended print settings

- P2S 0.4 mm nozzle
- 0.20 mm layer height
- 4 walls
- 20-30% infill
- PETG recommended for snaps and repeated flexing
- PLA+ is suitable for a firmer tactile feel
- Print bodies and parts flat, with the broad faces on the plate
- Supports: none for bodies; enable supports under the rocker axles only if your preview indicates sagging

## Assembly

1. Press the 608 bearing into the center pocket. Do not hammer directly on the races.
2. Install a control into each matching lobe from the top.
3. Push the matching split retainer over the knob/button stem from below.
4. Snap rocker axles into the side sockets.
5. Optional: place one `Hub_Grip` on each side of the bearing and secure them with the M8 bolt and nut.

These are dry-fit prototypes. Test one retainer and one rocker before printing the complete set; tune `clearance` by 0.05-0.10 mm if a control is too loose or tight.
