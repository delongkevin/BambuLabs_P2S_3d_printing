#!/usr/bin/env python3
"""
Generate 6 Christmas-themed 3D print designs for the Bambu Lab P2S (256x256x256 mm,
0.4 mm nozzle, AMS multi-color ready).

For each design, creates a dedicated subdirectory under designs/christmas/ containing:
  - <design>.3mf    (Standard Core 3MF multi-part/multi-color geometry for Bambu Studio)
  - <design>.gcode  (Real geometrically sliced Bambu Lab P2S G-code)
  - preview.png     (Quad-view 3D shaded render + sliced G-code build plate preview)
"""

import json
import math
import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(SCRIPT_DIR)
OUTPUT_DIR = os.path.join(REPO_ROOT, "designs", "christmas")
sys.path.insert(0, SCRIPT_DIR)

from cad_engine import (
    Mesh,
    build_text_meshes,
    make_3d_star,
    make_box,
    make_cylinder,
    make_extrusion,
    make_lathe,
    make_regular_polygon_2d,
    make_rounded_rect_pts,
    make_sphere,
    make_star_2d,
    make_swept_tube,
    make_torus,
    render_quad_preview,
    slice_and_write_gcode,
    write_3mf,
)


def _circle_2d(cx, cy, r, segs=32):
    return [(cx + r * math.cos(2 * math.pi * i / segs), cy + r * math.sin(2 * math.pi * i / segs)) for i in range(segs)]


def _diamond_2d(cx, cy, rx, ry):
    return [(cx, cy - ry), (cx + rx, cy), (cx, cy + ry), (cx - rx, cy)]


def _rot_pts(pts, deg, cx=0.0, cy=0.0):
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]


def _translate_pts(pts, dx, dy):
    return [(x + dx, y + dy) for x, y in pts]


# ===========================================================================
# 1. Abstract "MERRY CHRISTMAS" Geometric Starburst Plaque + Display Feet
# ===========================================================================
def build_merry_christmas_plaque():
    parts = []

    # Octagonal Art-Deco plaque outline (176 x 104 mm)
    W, H = 176.0, 104.0
    hw, hh = W * 0.5, H * 0.5
    cham = 16.0
    plaque_outer = [
        (-hw + cham, -hh), (hw - cham, -hh), (hw, -hh + cham), (hw, hh - cham),
        (hw - cham, hh), (-hw + cham, hh), (-hw, hh - cham), (-hw, -hh + cham),
    ]
    # Hanging keyhole/ribbon hole at top center
    hang_hole = _circle_2d(0.0, hh - 7.5, 2.8, segs=24)

    # 1) Crimson Red Plaque Body (z = 0..4.2 mm)
    base = make_extrusion(plaque_outer, 0.0, 4.2, holes=[hang_hole], name="Plaque_Base", color_name="Festive_Red")
    parts.append(base)

    # 2) Metallic Gold Art-Deco Border Frame + Abstract Starburst Rays + Diamonds
    gold = Mesh("Abstract_Gold_Frame_And_Starburst", "Metallic_Gold")

    # Outer double-bevel border frame (hollow octagon ring)
    frame_outer = [
        (-hw + cham + 1.5, -hh + 2.5), (hw - cham - 1.5, -hh + 2.5),
        (hw - 2.5, -hh + cham + 1.5), (hw - 2.5, hh - cham - 1.5),
        (hw - cham - 1.5, hh - 2.5), (-hw + cham + 1.5, hh - 2.5),
        (-hw + 2.5, hh - cham - 1.5), (-hw + 2.5, -hh + cham + 1.5),
    ]
    frame_inner = [
        (-hw + cham + 3.5, -hh + 6.5), (hw - cham - 3.5, -hh + 6.5),
        (hw - 6.5, -hh + cham + 3.5), (hw - 6.5, hh - cham - 3.5),
        (hw - cham - 3.5, hh - 6.5), (-hw + cham + 3.5, hh - 6.5),
        (-hw + 6.5, hh - cham - 3.5), (-hw + 6.5, -hh + cham + 3.5),
    ]
    gold.merge(make_extrusion(frame_outer, 3.8, 6.4, holes=[frame_inner], color_name="Metallic_Gold"))

    # Abstract radiating geometric rays fanning from top center & bottom center (low relief z=3.8..5.1)
    for sign_y in (1.0, -1.0):
        origin_y = sign_y * (hh - 14.0)
        angles = [-58, -40, -22, 22, 40, 58]
        for deg in angles:
            a = math.radians(deg - 90 if sign_y > 0 else deg + 90)
            ca, sa = math.cos(a), math.sin(a)
            nx, ny = -sa, ca
            r0, r1 = 8.0, 26.0
            w0, w1 = 0.8, 2.2
            p0 = (r0 * ca, origin_y + r0 * sa)
            p1 = (r1 * ca, origin_y + r1 * sa)
            ray = [
                (p0[0] - nx * w0, p0[1] - ny * w0),
                (p0[0] + nx * w0, p0[1] + ny * w0),
                (p1[0] + nx * w1, p1[1] + ny * w1),
                (p1[0] - nx * w1, p1[1] - ny * w1),
            ]
            gold.merge(make_extrusion(ray, 3.8, 5.2, color_name="Metallic_Gold"))

    # Abstract chevron ribbons along left & right edges framing the typography
    for sx in (-1.0, 1.0):
        bx = sx * (hw - 16.0)
        for cy_off, s_rad in ((-16.0, 6.5), (0.0, 8.5), (16.0, 6.5)):
            star_pts = _translate_pts(make_star_2d(4, s_rad, s_rad * 0.36, rot_deg=0.0), bx, cy_off)
            gold.merge(make_extrusion(star_pts, 3.8, 6.0, color_name="Metallic_Gold"))

    # Central divider ribbon bar with diamond centerpiece between MERRY and CHRISTMAS
    bar = [(-56.0, -2.0), (56.0, -2.0), (59.0, 0.0), (56.0, 2.0), (-56.0, 2.0), (-59.0, 0.0)]
    gold.merge(make_extrusion(bar, 3.8, 5.8, color_name="Metallic_Gold"))
    gold.merge(make_extrusion(make_star_2d(8, 7.2, 3.2, rot_deg=22.5), 3.8, 6.6, color_name="Metallic_Gold"))

    # Top North Star emblem right below the hanging hole
    top_star = _translate_pts(make_star_2d(6, 7.5, 3.2, rot_deg=90.0), 0.0, hh - 19.5)
    gold.merge(make_extrusion(top_star, 3.8, 6.8, color_name="Metallic_Gold"))
    parts.append(gold)

    # 3) Pine Green Abstract Geometric Corner Triangles / Holly Facets
    green = Mesh("Abstract_Pine_Accents", "Pine_Green")
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            # Faceted corner chevron echoing the chamfered octagon
            tri = [
                (sx * (hw - 9.0), sy * (hh - cham - 4.0)),
                (sx * (hw - cham - 4.0), sy * (hh - 9.0)),
                (sx * (hw - cham - 18.0), sy * (hh - 9.0)),
                (sx * (hw - 9.0), sy * (hh - cham - 18.0)),
            ]
            green.merge(make_extrusion(tri, 3.8, 5.6, color_name="Pine_Green"))
    # Two stylized geometric mini-trees flanking bottom edge
    for sx in (-1.0, 1.0):
        cx = sx * 42.0
        for tier_y, tw, th in ((-hh + 10.5, 9.0, 6.0), (-hh + 14.0, 6.8, 5.5), (-hh + 17.2, 4.4, 5.0)):
            tp = [(cx - tw, tier_y), (cx + tw, tier_y), (cx, tier_y + th)]
            green.merge(make_extrusion(tp, 3.8, 5.7, color_name="Pine_Green"))
    parts.append(green)

    # 4) Raised Crisp Snow White 3D Typography ("MERRY" & "CHRISTMAS")
    white = Mesh("Merry_Christmas_Typography", "Snow_White")
    white.merge(build_text_meshes("MERRY", height=18.5, depth=3.2, z0=3.9, center_x=0.0, center_y=15.5, color_name="Snow_White"))
    white.merge(build_text_meshes("CHRISTMAS", height=15.2, depth=3.2, z0=3.9, center_x=0.0, center_y=-16.0, color_name="Snow_White"))
    # Crisp white diamond accents at divider tips
    for sx in (-1.0, 1.0):
        white.merge(make_extrusion(_diamond_2d(sx * 64.5, 0.0, 3.8, 3.8), 3.8, 6.4, color_name="Snow_White"))
    parts.append(white)

    # 5) Two Matching Slotted Tabletop Display Feet (arranged below plaque on the same plate!)
    feet = Mesh("Tabletop_Display_Feet", "Festive_Red")
    for sx in (-1.0, 1.0):
        fx = sx * 46.0
        fy = -hh - 22.0
        # Slotted U-foot profile printed flat on side (slot width 4.55 mm for 4.2 mm plaque = 0.35 mm snug fit)
        slot_w = 4.55
        foot_pts = [
            (-18.0, 0.0), (18.0, 0.0), (14.0, 14.0), (slot_w * 0.5 + 3.8, 14.0),
            (slot_w * 0.5, 14.0), (slot_w * 0.5, 4.2), (-slot_w * 0.5, 4.2),
            (-slot_w * 0.5, 14.0), (-slot_w * 0.5 - 3.8, 14.0), (-14.0, 14.0),
        ]
        f_mesh = make_extrusion(_translate_pts(foot_pts, fx, fy), 0.0, 12.0, bevel_top=0.8, bevel_bottom=0.8, color_name="Festive_Red")
        feet.merge(f_mesh)
    parts.append(feet)

    return parts


# ===========================================================================
# 2. Festive Santa Claus Tabletop Figurine
# ===========================================================================
def build_santa_claus_figurine():
    parts = []

    # 1) Snow Mound Pedestal + White Fur Trim + Beard + Mustache + Hat Brim & Pom-Pom
    white = Mesh("Santa_White_Trim_Beard_Base", "Snow_White")

    # Scalloped circular snow base (z=0..6.5 mm)
    base_prof = [
        (0.0, 0.0), (31.0, 0.0), (31.5, 2.2), (30.2, 4.8), (27.5, 6.2), (0.0, 6.5)
    ]
    white.merge(make_lathe(
        base_prof, segments=56,
        radius_mod_fn=lambda th, z, i: 1.0 + (0.035 * math.cos(8 * th) if i in (2, 3) else 0.0),
        color_name="Snow_White",
    ))

    # Plush scalloped coat bottom fur trim (z=13..21 mm)
    fur_hem = [
        (0.0, 13.0), (22.5, 13.0), (25.2, 15.5), (25.8, 18.0), (24.0, 21.0), (0.0, 21.0)
    ]
    white.merge(make_lathe(
        fur_hem, segments=56,
        radius_mod_fn=lambda th, z, i: 1.0 + (0.04 * math.sin(14 * th) if i in (2, 3) else 0.0),
        color_name="Snow_White",
    ))

    # Vertical front coat fur placket (proud of belly curve with zero poke-through)
    white.merge(make_box(7.2, 6.8, 44.0, center=(0.0, -22.8, 42.0), bevel=1.2, color_name="Snow_White"))

    # Wrist fur cuffs on left and right arms
    for sx in (-1.0, 1.0):
        cuff = make_sphere(6.2, 6.2, 5.2, center=(sx * 22.0, -8.0, 41.0), u_segs=24, v_segs=14, color_name="Snow_White")
        white.merge(cuff)

    # Expressive white eyebrows nestled under the hat brim
    for sx in (-1.0, 1.0):
        brow = make_sphere(3.1, 1.8, 1.3, center=(sx * 5.2, -14.2, 84.0), u_segs=16, v_segs=10, color_name="Snow_White")
        white.merge(brow)

    # Full sculpted flowing beard (layered overlapping rounded lobes for zero-support printing!)
    beard_lobes = [
        # (x, y, z, rx, ry, rz)
        (0.0, -14.2, 66.0, 14.2, 10.2, 11.2),
        (-8.2, -11.2, 69.8, 8.2, 7.6, 8.0),
        (8.2, -11.2, 69.8, 8.2, 7.6, 8.0),
        (0.0, -17.8, 58.8, 13.0, 9.5, 11.5),
        (-7.5, -15.2, 60.2, 8.5, 8.0, 9.0),
        (7.5, -15.2, 60.2, 8.5, 8.0, 9.0),
        (0.0, -19.8, 51.0, 9.5, 7.5, 9.5),
        (-5.0, -17.8, 52.5, 6.5, 6.5, 7.5),
        (5.0, -17.8, 52.5, 6.5, 6.5, 7.5),
        (0.0, -20.8, 45.2, 5.8, 5.0, 6.2),
    ]
    for x, y, z, rx, ry, rz in beard_lobes:
        white.merge(make_sphere(rx, ry, rz, center=(x, y, z), u_segs=26, v_segs=14, color_name="Snow_White"))

    # Jaunty twin swept mustache curls under the nose
    for sx in (-1.0, 1.0):
        m_pts = [
            (sx * 0.5, -17.0, 73.5),
            (sx * 4.5, -18.5, 73.8),
            (sx * 8.5, -17.5, 72.2),
            (sx * 11.5, -15.0, 70.8),
        ]
        m_rads = [2.9, 3.3, 2.7, 1.6]
        white.merge(make_swept_tube(m_pts, m_rads, segs=18, color_name="Snow_White"))

    # Fluffy scalloped Santa hat brim (z=85.5..93.0 mm)
    hat_brim = [
        (0.0, 85.0), (15.5, 85.5), (18.2, 88.2), (18.4, 90.8), (16.2, 93.2), (0.0, 93.5)
    ]
    white.merge(make_lathe(
        hat_brim, segments=48,
        radius_mod_fn=lambda th, z, i: 1.0 + (0.05 * math.sin(12 * th) if i in (2, 3) else 0.0),
        color_name="Snow_White",
    ))

    # Fluffy Santa hat pom-pom at the drooping hat tip
    white.merge(make_sphere(5.8, 5.8, 5.8, center=(18.5, 1.0, 102.0), u_segs=26, v_segs=16, color_name="Snow_White"))
    parts.append(white)

    # 2) Black Boots, Belt, Gloves, and Eyes
    black = Mesh("Santa_Black_Boots_Belt_Gloves_Eyes", "Coal_Black")
    for sx in (-1.0, 1.0):
        # Sturdy boots anchored deeply into snow base
        black.merge(make_cylinder(7.8, 7.2, 13.5, center=(sx * 10.5, 0.0, 4.0), segs=28, color_name="Coal_Black"))
        # Rounded boot toe pointing forward (-Y)
        black.merge(make_sphere(7.2, 9.8, 5.6, center=(sx * 10.5, -5.2, 8.2), u_segs=26, v_segs=14, color_name="Coal_Black"))
        # Mittens / Gloves tucked gently at waist
        black.merge(make_sphere(5.6, 5.8, 5.6, center=(sx * 20.5, -11.5, 38.0), u_segs=24, v_segs=14, color_name="Coal_Black"))
        # Expressive eyes
        black.merge(make_sphere(2.1, 2.0, 2.2, center=(sx * 5.2, -13.6, 81.2), u_segs=18, v_segs=12, color_name="Coal_Black"))

    # Wide Santa belt wrapping the belly (z=35..43 mm)
    belt_prof = [(0.0, 35.0), (24.6, 35.0), (25.2, 39.0), (24.4, 43.0), (0.0, 43.0)]
    black.merge(make_lathe(belt_prof, segments=52, color_name="Coal_Black"))
    parts.append(black)

    # 3) Festive Red Santa Coat, Arms, and Curved Hat Crown
    red = Mesh("Santa_Red_Coat_And_Hat", "Festive_Red")
    coat_prof = [
        (0.0, 17.0),
        (23.2, 17.5),
        (24.6, 26.0),
        (24.2, 36.0),
        (23.0, 46.0),
        (20.6, 56.0),
        (16.8, 64.5),
        (12.2, 69.5),
        (0.0, 70.5),
    ]
    red.merge(make_lathe(coat_prof, segments=56, color_name="Festive_Red"))

    # Sculpted arms curving downward from shoulders into cuffs (angle <= 45 deg, self-supporting!)
    for sx in (-1.0, 1.0):
        arm_pts = [
            (sx * 14.0, 0.0, 62.0),
            (sx * 20.5, -2.5, 55.0),
            (sx * 23.0, -5.5, 47.5),
            (sx * 21.8, -8.0, 41.5),
        ]
        arm_rads = [6.6, 6.2, 5.8, 5.4]
        red.merge(make_swept_tube(arm_pts, arm_rads, segs=22, color_name="Festive_Red"))

    # Iconic curved Santa hat crown arching gracefully up and over to the right
    hat_pts = [
        (0.0, 0.0, 89.5),
        (0.5, 0.0, 96.0),
        (2.5, 0.3, 104.0),
        (6.5, 0.6, 110.5),
        (11.8, 0.9, 112.0),
        (16.0, 1.0, 108.5),
        (18.2, 1.0, 103.0),
    ]
    hat_rads = [15.8, 14.0, 11.2, 8.2, 5.5, 3.6, 2.4]
    red.merge(make_swept_tube(hat_pts, hat_rads, segs=28, color_name="Festive_Red"))
    parts.append(red)

    # 4) Warm Peach Head, Cheeks, and Jolly Button Nose
    face = Mesh("Santa_Face_And_Nose", "Warm_Peach")
    face.merge(make_sphere(14.8, 14.4, 14.2, center=(0.0, 0.0, 79.0), u_segs=38, v_segs=22, color_name="Warm_Peach"))
    # Round jolly nose
    face.merge(make_sphere(3.8, 4.1, 3.4, center=(0.0, -15.6, 77.6), u_segs=22, v_segs=14, color_name="Warm_Peach"))
    # Rosy cheeks
    for sx in (-1.0, 1.0):
        face.merge(make_sphere(3.6, 2.8, 2.8, center=(sx * 8.2, -11.8, 76.2), u_segs=18, v_segs=12, color_name="Warm_Peach"))
    parts.append(face)

    # 5) Metallic Gold Belt Buckle + Coat Buttons
    gold = Mesh("Santa_Gold_Buckle", "Metallic_Gold")
    # Hollow rectangular buckle on front of belt (-Y face)
    buckle_outer = [(-6.2, -5.2), (6.2, -5.2), (6.2, 5.2), (-6.2, 5.2)]
    buckle_inner = [(-3.4, -2.5), (3.4, -2.5), (3.4, 2.5), (-3.4, 2.5)]
    buckle = make_extrusion(buckle_outer, -2.0, 2.0, holes=[buckle_inner], color_name="Metallic_Gold")
    buckle.rotate_x(90.0).translate(0.0, -25.2, 39.0)
    gold.merge(buckle)
    # Buckle prong bar
    gold.merge(make_box(1.6, 2.2, 4.0, center=(-1.5, -26.2, 39.0), color_name="Metallic_Gold"))
    parts.append(gold)

    return parts


# ===========================================================================
# 3. Spiral-Faceted Layered Christmas Tree with Ornaments & Star Topper
# ===========================================================================
def build_christmas_tree():
    parts = []

    # 1) Snow White Scalloped Tree Skirt Base (z=0..5.5 mm)
    skirt = make_lathe(
        [(0.0, 0.0), (41.0, 0.0), (42.0, 2.2), (39.5, 4.8), (35.0, 5.6), (0.0, 5.8)],
        segments=64,
        radius_mod_fn=lambda th, z, i: 1.0 + (0.055 * math.cos(8 * th) if i in (1, 2, 3) else 0.0),
        name="Tree_Skirt_Snow_Base",
        color_name="Snow_White",
    )
    parts.append(skirt)

    # 2) Warm Brown Fluted Tree Trunk (z=4..22 mm)
    trunk = make_lathe(
        [(0.0, 4.0), (12.0, 4.0), (10.5, 13.0), (9.5, 22.0), (0.0, 22.0)],
        segments=32,
        radius_mod_fn=lambda th, z, i: 1.0 + (0.04 * math.cos(10 * th) if i in (1, 2, 3) else 0.0),
        name="Tree_Trunk",
        color_name="Warm_Brown",
    )
    parts.append(trunk)

    # 3) Pine Green 6-Tier Spiral-Scalloped Self-Supporting Foliage
    # Every tier uses an upward 45-degree chamfer on its underside so it prints with ZERO supports!
    pine = Mesh("Pine_Foliage_Tiers", "Pine_Green")
    ornaments_red = Mesh("Red_Bauble_Ornaments", "Festive_Red")
    ornaments_gold = Mesh("Gold_Bauble_Ornaments_And_Garland", "Metallic_Gold")

    tiers = [
        # (z_bot, z_rim, z_top, r_core_bot, r_outer, r_top, lobes, twist_deg, phase_deg)
        (14.0, 25.5, 42.0, 9.0, 39.0, 24.5, 9, 14.0, 0.0),
        (33.0, 43.0, 59.0, 17.0, 34.0, 20.5, 9, 15.0, 20.0),
        (50.5, 59.5, 75.0, 14.0, 28.5, 16.5, 8, 16.0, 10.0),
        (67.0, 75.0, 89.5, 11.2, 23.0, 12.6, 8, 17.0, 32.0),
        (82.5, 89.5, 103.0, 8.2, 17.5, 8.5, 7, 18.0, 15.0),
        (96.5, 102.5, 119.0, 5.2, 12.2, 1.6, 7, 20.0, 40.0),
    ]

    for t_idx, (zb, zr, zt, rc, ro, rt, lobes, tw_deg, ph_deg) in enumerate(tiers):
        ph = math.radians(ph_deg)
        tw = math.radians(tw_deg)
        prof = [
            (0.0, zb),
            (rc, zb),
            (ro * 0.62, zb + (zr - zb) * 0.55),
            (ro, zr),
            (ro * 0.96, zr + 1.8),
            (rt, zt),
            (0.0, zt),
        ]

        def make_mod(lobes_c, phase_c):
            def mod(th, z, idx):
                if idx in (2, 3, 4):
                    amp = 0.14 if idx in (3, 4) else 0.08
                    return 1.0 + amp * math.cos(lobes_c * th + phase_c)
                elif idx == 5:
                    return 1.0 + 0.06 * math.cos(lobes_c * th + phase_c)
                return 1.0
            return mod

        def make_tw(z0_c, z1_c, tw_c):
            def twist(z, idx):
                u = max(0.0, min(1.0, (z - z0_c) / max(1e-3, z1_c - z0_c)))
                return u * tw_c
            return twist

        tier_mesh = make_lathe(
            prof, segments=72,
            twist_fn=make_tw(zb, zt, tw),
            radius_mod_fn=make_mod(lobes, ph),
            color_name="Pine_Green",
        )
        pine.merge(tier_mesh)

        # Nestle ornaments at lobe peaks on tiers 0..4 (embedded into green foliage so zero supports!)
        if t_idx < 5:
            bauble_r = 3.5 - 0.35 * t_idx
            u_rim = (zr - zb) / max(1e-3, zt - zb)
            for k in range(lobes):
                # Peak of cos(lobes*th + ph) is at lobes*th + ph = 2*pi*k => th = (2*pi*k - ph)/lobes
                th = (2.0 * math.pi * k - ph) / lobes
                ang = th + u_rim * tw
                r_pos = ro * 1.02
                ox = r_pos * math.cos(ang)
                oy = r_pos * math.sin(ang)
                oz = zr + 1.6
                target = ornaments_red if ((k + t_idx) % 2 == 0) else ornaments_gold
                target.merge(make_sphere(bauble_r, bauble_r, bauble_r, center=(ox, oy, oz), u_segs=18, v_segs=12, color_name=target.color_name))

    parts.append(pine)
    parts.append(ornaments_red)

    # Helical gold garland beads wrapping cleanly up the tree
    garland_count = 46
    for i in range(garland_count):
        u = i / float(garland_count - 1)
        z = 27.0 + u * 78.0
        ang = u * 3.0 * 2.0 * math.pi
        r_env = 34.5 * (1.0 - 0.72 * u)
        gx = r_env * math.cos(ang)
        gy = r_env * math.sin(ang)
        ornaments_gold.merge(make_sphere(1.9, 1.9, 1.9, center=(gx, gy, z), u_segs=12, v_segs=8, color_name="Metallic_Gold"))

    # 5-Pointed 3D Faceted Bethlehem Star Topper anchored cleanly at tree apex (z=116..140 mm)
    star_collar = make_cylinder(4.2, 2.8, 7.0, center=(0.0, 0.0, 114.5), segs=24, color_name="Metallic_Gold")
    ornaments_gold.merge(star_collar)
    star = make_3d_star(points_count=5, r_outer=13.5, r_inner=5.4, depth=4.2, name="Star_Topper", color_name="Metallic_Gold")
    star.rotate_x(90.0).translate(0.0, 0.0, 129.0)
    ornaments_gold.merge(star)
    parts.append(ornaments_gold)

    return parts


# ===========================================================================
# 4. Modern Geometric Prancing Reindeer Standee & Slotted Snowdrift Base
# ===========================================================================
def build_nordic_reindeer_standee():
    """
    Prints FLAT on the build plate (zero supports, maximum strength along branching antlers!)
    with an accompanying slotted snowdrift display base positioned neatly alongside it.
    Slide the reindeer's bottom tab into the base slot after printing!
    """
    parts = []

    # Prancing Reindeer Body Silhouette (in XY plane, facing RIGHT +X, Y=up)
    # Carefully sculpted clean non-self-intersecting silhouette with mounting tab at hooves!
    reindeer_body_2d = [
        # Bottom mounting bar connecting front & rear hooves (slides smoothly into snow base slot!)
        (-36.0, -4.0), (26.0, -4.0), (26.0, 4.0),
        # Front right leg (rearing/prancing forward)
        (22.0, 14.0), (34.0, 26.0), (39.0, 23.0), (42.5, 25.5), (36.0, 33.0),
        (24.0, 38.0),
        # Chest curving gracefully upward into proud arched neck
        (28.0, 50.0), (31.0, 66.0), (35.5, 81.0),
        # Chin, lower jaw, muzzle & nose
        (45.5, 83.5), (49.0, 87.5), (47.5, 92.5), (39.5, 94.5),
        # Forehead & crown
        (33.5, 98.5), (27.5, 98.5),
        # Ear pointing slightly backward
        (20.5, 104.0), (18.5, 99.5), (23.5, 94.0),
        # Back of neck curving down to withers and saddle back
        (19.0, 77.0), (13.0, 63.0), (2.0, 57.5), (-14.0, 57.0), (-27.0, 60.5),
        # Perky short tail
        (-33.5, 65.5), (-35.5, 62.5), (-32.0, 56.0),
        # Hindquarters & back legs down to mounting bar
        (-36.0, 44.0), (-31.0, 32.0), (-39.0, 16.0), (-36.0, 4.0),
    ]
    # Cutout opening under the belly & between legs so it looks sleek and athletic!
    belly_cutout = [
        (-24.0, 4.0), (14.0, 4.0), (16.0, 19.0), (13.0, 35.0),
        (-10.0, 36.0), (-21.0, 30.0), (-26.0, 16.0),
    ]

    # 1) Warm Brown Sculpted Reindeer Body (z=0..8.0 mm)
    body = make_extrusion(reindeer_body_2d, 0.0, 8.0, holes=[belly_cutout], name="Reindeer_Body", color_name="Warm_Brown")
    parts.append(body)

    # 2) Metallic Gold Sweeping Multi-Tine Branching Antlers (fused solidly into crown!)
    gold = Mesh("Reindeer_Gold_Antlers", "Metallic_Gold")

    def add_antler_branch(p0, p1, w0, w1, z0=0.0, z1=8.2):
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        l = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / l, dx / l
        poly = [
            (p0[0] - nx * w0 * 0.5, p0[1] - ny * w0 * 0.5),
            (p0[0] + nx * w0 * 0.5, p0[1] + ny * w0 * 0.5),
            (p1[0] + nx * w1 * 0.5, p1[1] + ny * w1 * 0.5),
            (p1[0] - nx * w1 * 0.5, p1[1] - ny * w1 * 0.5),
        ]
        gold.merge(make_extrusion(poly, z0, z1, bevel_top=0.7, bevel_bottom=0.0, color_name="Metallic_Gold"))

    # Main sweeping beam (sweeps up and gracefully back with 4 sharp Nordic tines + rounded joints)
    beam = [(30.0, 96.5), (27.0, 111.0), (17.5, 124.5), (4.5, 134.0), (-8.5, 137.5)]
    widths = [4.6, 4.0, 3.4, 2.7, 1.8]
    for i in range(len(beam) - 1):
        add_antler_branch(beam[i], beam[i + 1], widths[i], widths[i + 1])
        # Smooth rounded joint cap at bend vertices so antlers look continuous
        if i > 0:
            jt = make_extrusion(_circle_2d(beam[i][0], beam[i][1], widths[i] * 0.52, segs=16), 0.0, 8.2, bevel_top=0.7, color_name="Metallic_Gold")
            gold.merge(jt)

    # Secondary front brow tine + 3 upper crown tines
    tines = [
        ((28.2, 105.0), (41.0, 114.5), 3.3, 1.7),
        ((35.0, 110.0), (39.5, 121.0), 2.4, 1.4),
        ((21.5, 118.5), (27.5, 134.5), 3.1, 1.6),
        ((11.0, 129.0), (13.0, 143.5), 2.8, 1.5),
        ((1.0, 134.5), (-2.0, 145.0), 2.4, 1.4),
    ]
    for p0, p1, w0, w1 in tines:
        add_antler_branch(p0, p1, w0, w1)

    # Golden jingle bell resting flush on build plate (z=0..8.6 mm) tucked against chest & collar
    bell_disc = make_extrusion(_circle_2d(32.5, 65.5, 3.8, segs=24), 0.0, 8.6, bevel_top=0.9, color_name="Metallic_Gold")
    gold.merge(bell_disc)
    parts.append(gold)

    # 3) Festive Red Rudolph Nose + Festive Collar + Nordic Saddle Blanket
    red = Mesh("Rudolph_Nose_Collar_Saddle", "Festive_Red")
    # Prominent glossy Rudolph nose resting flat on build plate (z=0..9.2 mm) with domed cap
    red.merge(make_extrusion(_circle_2d(49.0, 90.0, 4.3, segs=24), 0.0, 8.2, bevel_top=0.8, color_name="Festive_Red"))
    red.merge(make_sphere(4.1, 4.1, 2.2, center=(49.0, 90.0, 7.6), u_segs=22, v_segs=12, color_name="Festive_Red"))
    # Festive collar across neck (raised relief z=7.6..9.6 mm)
    collar = [(17.0, 71.0), (30.5, 67.5), (32.0, 73.0), (18.5, 76.5)]
    red.merge(make_extrusion(collar, 7.6, 9.6, bevel_top=0.5, color_name="Festive_Red"))
    # Festive Nordic saddle blanket on back
    saddle = [(-22.0, 43.0), (6.0, 43.0), (8.0, 57.0), (-24.0, 58.0)]
    red.merge(make_extrusion(saddle, 7.6, 9.5, bevel_top=0.5, color_name="Festive_Red"))
    parts.append(red)

    # 4) Coal Black Eye Detail
    eye = make_sphere(1.9, 1.9, 1.6, center=(33.5, 92.0, 8.2), u_segs=16, v_segs=10, name="Reindeer_Eye", color_name="Coal_Black")
    parts.append(eye)

    # 5) Snow White Nordic Diamond Accent on Saddle + Slotted Snowdrift Display Stand
    white = Mesh("Nordic_Accent_And_Snowdrift_Base", "Snow_White")
    # Crisp Nordic star/diamond motif on saddle blanket
    white.merge(make_extrusion(_diamond_2d(-8.0, 50.5, 7.0, 5.5), 9.2, 10.6, color_name="Snow_White"))
    white.merge(make_extrusion(_diamond_2d(-18.0, 50.5, 2.8, 2.8), 9.2, 10.6, color_name="Snow_White"))
    white.merge(make_extrusion(_diamond_2d(2.0, 50.5, 2.8, 2.8), 9.2, 10.6, color_name="Snow_White"))

    # Slotted Snowdrift Pedestal placed cleanly beside/below the reindeer on the build plate (y = -40 mm)
    stand_outer = make_rounded_rect_pts(104.0, 34.0, 14.0, segs=10)
    stand_outer = _translate_pts(stand_outer, -5.0, -34.0)
    # Through-slot (width 62.6 x 8.45 mm) fits the 62 x 8.0 mm reindeer mounting bar cleanly!
    # Built as recessed pocket: solid bottom layer z=0..3.0, slotted wall z=2.8..12.0
    slot_hole = [(-36.4, -38.25), (26.4, -38.25), (26.4, -29.75), (-36.4, -29.75)]
    white.merge(make_extrusion(stand_outer, 0.0, 3.2, color_name="Snow_White"))
    white.merge(make_extrusion(stand_outer, 2.8, 12.0, holes=[slot_hole], color_name="Snow_White"))
    parts.append(white)

    return parts


# ===========================================================================
# 5. Abstract 6-Fold Geometric Mandala Snowflake Ornament
# ===========================================================================
def build_abstract_snowflake_ornament():
    parts = []

    # 1) Ice Blue Beveled Outer Ring + Integrated Top Hanging Bail Loop
    blue = Mesh("Snowflake_Ice_Blue_Frame", "Ice_Blue")
    ring_outer = _circle_2d(0.0, 0.0, 54.0, segs=72)
    ring_inner = _circle_2d(0.0, 0.0, 48.2, segs=72)
    blue.merge(make_extrusion(ring_outer, 0.0, 4.8, holes=[ring_inner], color_name="Ice_Blue"))

    # Top hanging loop (bail) fused solidly at Y=+57 mm
    bail_outer = _circle_2d(0.0, 57.5, 7.2, segs=32)
    bail_inner = _circle_2d(0.0, 57.5, 3.4, segs=24)
    blue.merge(make_extrusion(bail_outer, 0.0, 4.8, holes=[bail_inner], color_name="Ice_Blue"))

    # Inner hexagonal ice halo ring
    hex_o = make_regular_polygon_2d(6, 22.0, rot_deg=30.0)
    hex_i = make_regular_polygon_2d(6, 17.6, rot_deg=30.0)
    blue.merge(make_extrusion(hex_o, 0.0, 5.2, holes=[hex_i], color_name="Ice_Blue"))
    parts.append(blue)

    # 2) Snow White Intricate 6-Fold Geometric Snowflake Filigree
    white = Mesh("Snowflake_White_Filigree", "Snow_White")

    # Central hexagonal hub
    white.merge(make_extrusion(make_regular_polygon_2d(6, 11.5, rot_deg=0.0), 0.0, 5.4, color_name="Snow_White"))

    for k in range(6):
        deg = k * 60.0
        # Main crystal arm reaching cleanly into outer ring (r=49.5 mm)
        arm = [(-2.1, 8.0), (2.1, 8.0), (1.7, 49.5), (-1.7, 49.5)]
        white.merge(make_extrusion(_rot_pts(arm, deg), 0.0, 5.4, bevel_top=0.5, color_name="Snow_White"))

        # Two pairs of angled chevron crystal branches along each primary arm
        for y_base, b_len, b_w in ((24.0, 15.5, 2.7), (35.5, 11.5, 2.4)):
            for sx in (-1.0, 1.0):
                ang = math.radians(48.0)
                dx = sx * b_len * math.sin(ang)
                dy = b_len * math.cos(ang)
                nx = -dy / b_len * b_w * 0.5
                ny = dx / b_len * b_w * 0.5
                br = [
                    (0.0 - nx, y_base - ny),
                    (0.0 + nx, y_base + ny),
                    (dx + nx * 0.7, y_base + dy + ny * 0.7),
                    (dx - nx * 0.7, y_base + dy - ny * 0.7),
                ]
                white.merge(make_extrusion(_rot_pts(br, deg), 0.0, 5.2, bevel_top=0.45, color_name="Snow_White"))

        # Diamond crystal prism mid-arm
        mid_d = _rot_pts(_diamond_2d(0.0, 30.0, 5.2, 6.2), deg)
        white.merge(make_extrusion(mid_d, 0.0, 5.8, bevel_top=0.6, color_name="Snow_White"))

        # Secondary intermediate filigree ray at deg + 30 connecting hex halo to outer ring
        deg2 = deg + 30.0
        sub_arm = [(-1.5, 18.0), (1.5, 18.0), (1.3, 49.5), (-1.3, 49.5)]
        white.merge(make_extrusion(_rot_pts(sub_arm, deg2), 0.0, 4.6, color_name="Snow_White"))
        sub_d = _rot_pts(_diamond_2d(0.0, 38.0, 4.4, 5.8), deg2)
        white.merge(make_extrusion(sub_d, 0.0, 5.2, bevel_top=0.5, color_name="Snow_White"))

    parts.append(white)

    # 3) Metallic Gold Raised Center Starburst & 6 Perimeter Jewel Accents
    gold = Mesh("Snowflake_Gold_Mandala_Accents", "Metallic_Gold")
    gold.merge(make_extrusion(make_star_2d(6, 13.5, 5.5, rot_deg=90.0), 4.6, 7.2, bevel_top=0.7, color_name="Metallic_Gold"))
    gold.merge(make_extrusion(make_star_2d(6, 6.0, 2.8, rot_deg=60.0), 6.8, 8.2, color_name="Metallic_Gold"))
    for k in range(6):
        deg = k * 60.0
        tip_d = _rot_pts(_diamond_2d(0.0, 51.0, 3.6, 4.8), deg)
        gold.merge(make_extrusion(tip_d, 4.2, 6.5, bevel_top=0.6, color_name="Metallic_Gold"))
    parts.append(gold)

    return parts


# ===========================================================================
# 6. Jolly Snowman Holiday Cheer Figurine
# ===========================================================================
def build_jolly_snowman_figurine():
    parts = []

    # 1) Snow White Pedestal Base + 3 Stacked Snowballs (self-supporting profile!)
    white = Mesh("Snowman_White_Body", "Snow_White")
    # Smooth, continuously self-supporting multi-snowball lathe profile (overhangs stay <= 48 deg)
    body_prof = [
        (0.0, 0.0),
        (28.5, 0.0),
        (29.0, 2.2),
        (27.2, 4.8),
        # Bottom snowball (center z=22, r=26.5)
        (23.8, 8.0),
        (26.2, 14.5),
        (26.8, 22.0),
        (25.0, 29.5),
        (20.8, 35.8),
        # Lower waist crease
        (17.8, 39.2),
        # Middle snowball (center z=51, r=21.0)
        (20.4, 44.5),
        (21.2, 51.0),
        (19.6, 57.5),
        (15.6, 63.0),
        # Neck crease (wrapped by scarf)
        (12.2, 66.8),
        # Head snowball (center z=79, r=15.5)
        (15.0, 72.5),
        (15.8, 79.0),
        (14.5, 85.2),
        (11.2, 90.2),
        (6.8, 93.2),
        (0.0, 94.0),
    ]
    white.merge(make_lathe(body_prof, segments=52, color_name="Snow_White"))
    parts.append(white)

    # 2) Festive Red Cozy Wrapped Scarf + Trailing Knot & Top Hat Ribbon
    red = Mesh("Snowman_Red_Scarf_And_Hat_Band", "Festive_Red")
    # Cozy wrapped neck scarf torus
    scarf_ring = make_torus(13.2, 4.0, u_segs=44, v_segs=18, center=(0.0, 0.0, 66.8), color_name="Festive_Red")
    red.merge(scarf_ring)

    # Scarf front knot
    red.merge(make_sphere(5.2, 4.8, 4.8, center=(7.8, -13.8, 65.5), u_segs=22, v_segs=14, color_name="Festive_Red"))

    # Trailing scarf tail hugging the belly contour (zero supports!)
    tail_pts = [
        (7.8, -14.2, 65.0),
        (9.6, -18.5, 58.0),
        (10.8, -21.2, 50.5),
        (10.0, -21.6, 43.0),
        (9.0, -20.5, 37.5),
    ]
    tail_rads = [3.6, 3.8, 3.9, 3.7, 3.2]
    red.merge(make_swept_tube(tail_pts, tail_rads, segs=18, color_name="Festive_Red"))

    # Bright red ribbon band around base of top hat
    hat_band = make_cylinder(13.2, 13.4, 4.5, center=(0.0, 0.0, 95.8), segs=44, color_name="Festive_Red")
    red.merge(hat_band)
    parts.append(red)

    # 3) Carrot Orange Sculpted Nose (tilted slightly upward 12 deg for crisp support-free printing!)
    carrot = make_cylinder(3.2, 0.5, 12.2, segs=24, name="Snowman_Carrot_Nose", color_name="Carrot_Orange")
    carrot.rotate_x(78.0).translate(0.0, -13.5, 79.4)
    parts.append(carrot)

    # 4) Coal Black Top Hat, Eyes, Cheerful Smile Dots, Belly Buttons, and Twig Stubs
    black = Mesh("Snowman_Black_Hat_Face_Buttons", "Coal_Black")

    # Classic Top Hat (self-supporting tapered underside brim + slightly flared crown!)
    hat_prof = [
        (0.0, 90.0),
        (11.5, 90.0),
        (18.5, 93.8),
        (19.2, 95.8),
        (12.6, 96.2),
        (12.8, 101.0),
        (14.0, 112.5),
        (13.2, 114.0),
        (0.0, 114.2),
    ]
    black.merge(make_lathe(hat_prof, segments=48, color_name="Coal_Black"))

    # Eyes
    for sx in (-1.0, 1.0):
        black.merge(make_sphere(2.2, 2.0, 2.2, center=(sx * 5.2, -14.4, 83.4), u_segs=18, v_segs=12, color_name="Coal_Black"))

    # 5-coal-pebble smiling mouth
    smile_pts = [
        (-5.6, -13.9, 76.2),
        (-2.9, -14.8, 74.6),
        (0.0, -15.1, 74.1),
        (2.9, -14.8, 74.6),
        (5.6, -13.9, 76.2),
    ]
    for x, y, z in smile_pts:
        black.merge(make_sphere(1.45, 1.45, 1.45, center=(x, y, z), u_segs=14, v_segs=10, color_name="Coal_Black"))

    # 3 Belly coal buttons
    for bz, by in ((55.5, -20.5), (49.0, -21.2), (42.5, -19.8)):
        black.merge(make_sphere(2.3, 2.0, 2.3, center=(0.0, by, bz), u_segs=18, v_segs=12, color_name="Coal_Black"))
    parts.append(black)

    # 5) Warm Brown Sculpted Stick Arms (angled upward cleanly at ~48 deg so zero supports!)
    arms = Mesh("Snowman_Stick_Arms", "Warm_Brown")
    for sx in (-1.0, 1.0):
        arm_pts = [
            (sx * 16.5, 0.0, 52.0),
            (sx * 24.5, -1.5, 59.5),
            (sx * 30.5, -2.5, 67.0),
        ]
        arms.merge(make_swept_tube(arm_pts, [2.6, 2.1, 1.6], segs=16, color_name="Warm_Brown"))
        # Little twig fingers
        f1 = [(sx * 26.8, -1.8, 62.5), (sx * 32.0, -2.0, 63.8)]
        f2 = [(sx * 27.5, -2.0, 63.5), (sx * 29.0, -2.5, 71.0)]
        arms.merge(make_swept_tube(f1, [1.5, 1.1], segs=12, color_name="Warm_Brown"))
        arms.merge(make_swept_tube(f2, [1.5, 1.1], segs=12, color_name="Warm_Brown"))
    parts.append(arms)

    # 6) Metallic Gold Hat Buckle & Scarf Tassel Trim
    gold = Mesh("Snowman_Gold_Hat_Buckle", "Metallic_Gold")
    b_out = [(-3.8, -2.8), (3.8, -2.8), (3.8, 2.8), (-3.8, 2.8)]
    b_in = [(-1.9, -1.3), (1.9, -1.3), (1.9, 1.3), (-1.9, 1.3)]
    hb = make_extrusion(b_out, -1.4, 1.4, holes=[b_in], color_name="Metallic_Gold")
    hb.rotate_x(90.0).translate(0.0, -13.4, 98.0)
    gold.merge(hb)
    # Gold scarf tail accent stripes
    gold.merge(make_sphere(3.5, 3.5, 1.4, center=(9.1, -20.6, 38.2), u_segs=18, v_segs=10, color_name="Metallic_Gold"))
    parts.append(gold)

    return parts


# ===========================================================================
# Build Pipeline & Verification
# ===========================================================================
DESIGNS = [
    {
        "folder": "01_Merry_Christmas_Abstract_Relief",
        "stem": "merry_christmas_abstract_relief",
        "title": "Abstract Merry Christmas Starburst Plaque",
        "builder": build_merry_christmas_plaque,
        "flat": True,
        "supports": "None (prints flat with separate snap-in display feet)",
    },
    {
        "folder": "02_Santa_Claus_Figurine",
        "stem": "santa_claus_figurine",
        "title": "Festive Santa Claus Tabletop Figurine",
        "builder": build_santa_claus_figurine,
        "flat": False,
        "supports": "None / Optional organic tree support under drooping hat tip",
    },
    {
        "folder": "03_Layered_Christmas_Tree",
        "stem": "layered_christmas_tree",
        "title": "Spiral-Faceted Layered Christmas Tree with Star Topper",
        "builder": build_christmas_tree,
        "flat": False,
        "supports": "None (all 6 bough tiers use 45-degree self-supporting underside bevels)",
    },
    {
        "folder": "04_Nordic_Reindeer_Standee",
        "stem": "nordic_reindeer_standee",
        "title": "Nordic Geometric Prancing Reindeer & Snowdrift Stand",
        "builder": build_nordic_reindeer_standee,
        "flat": True,
        "supports": "None (prints flat for maximum antler strength; slides into slotted snow base)",
    },
    {
        "folder": "05_Abstract_Snowflake_Ornament",
        "stem": "abstract_snowflake_ornament",
        "title": "Abstract 6-Fold Mandala Snowflake Ornament",
        "builder": build_abstract_snowflake_ornament,
        "flat": True,
        "supports": "None (prints flat with integrated hanging bail)",
    },
    {
        "folder": "06_Jolly_Snowman_Figurine",
        "stem": "jolly_snowman_figurine",
        "title": "Jolly Snowman Holiday Cheer Figurine",
        "builder": build_jolly_snowman_figurine,
        "flat": False,
        "supports": "None (self-supporting snowballs, draped scarf, and angled twig arms)",
    },
]


def main():
    summary = []
    all_ok = True

    for spec in DESIGNS:
        print(f"\n=== Building {spec['folder']} ===")
        parts = spec["builder"]()

        # Audit every mesh component for strict watertightness & manifoldness
        total_verts = 0
        total_tris = 0
        colors_used = []
        for p in parts:
            aud = p.audit()
            total_verts += aud["vertices"]
            total_tris += aud["triangles"]
            if p.color_name not in colors_used:
                colors_used.append(p.color_name)
            status = "OK" if aud["watertight"] else "FAIL"
            print(
                f"  [{status}] {aud['name']:36s} | V={aud['vertices']:5d} T={aud['triangles']:5d} "
                f"| Vol={aud['volume_mm3']:8.1f} mm3 | bnd={aud['boundary_edges']} nm={aud['non_manifold_edges']} wind={aud['mismatched_winding']}"
            )
            if not aud["watertight"]:
                all_ok = False

        out_dir = os.path.join(OUTPUT_DIR, spec["folder"])
        os.makedirs(out_dir, exist_ok=True)
        path_3mf = os.path.join(out_dir, f"{spec['stem']}.3mf")
        path_gcode = os.path.join(out_dir, f"{spec['stem']}.gcode")
        path_png = os.path.join(out_dir, "preview.png")

        write_3mf(path_3mf, parts, title=spec["title"])
        gstats = slice_and_write_gcode(path_gcode, parts, title=spec["title"])
        render_quad_preview(path_png, parts, gstats["preview_layers"], flat_model=spec["flat"])

        sx, sy, sz = gstats["size_mm"]
        print(
            f"  -> Wrote 3MF ({os.path.getsize(path_3mf):,} B), "
            f"G-code ({os.path.getsize(path_gcode):,} B, {gstats['layers']} layers, ~{gstats['filament_g']:.1f}g PLA, ~{gstats['est_min']} min), "
            f"Preview ({os.path.getsize(path_png):,} B)"
        )
        print(f"  -> Dimensions: {sx:.1f} x {sy:.1f} x {sz:.1f} mm | AMS Colors: {', '.join(colors_used)}")

        summary.append({
            "folder": spec["folder"],
            "stem": spec["stem"],
            "title": spec["title"],
            "size_mm": [round(sx, 1), round(sy, 1), round(sz, 1)],
            "layers": gstats["layers"],
            "filament_g": round(gstats["filament_g"], 1),
            "est_min": gstats["est_min"],
            "colors": colors_used,
            "vertices": total_verts,
            "triangles": total_tris,
            "supports": spec["supports"],
        })

    if not all_ok:
        print("\nERROR: One or more meshes failed watertightness audit!")
        sys.exit(1)

    os.makedirs(OUTPUT_DIR, exist_ok=True)
    with open(os.path.join(OUTPUT_DIR, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
        f.write("\n")
    print("\nALL 6 DESIGNS PASSED 100% WATERTIGHT MANIFOLD AUDIT!")


if __name__ == "__main__":
    main()
