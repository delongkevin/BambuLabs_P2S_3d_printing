#!/usr/bin/env python3
"""Package verified watertight STLs of the First Dance Wedding Keepsake into Bambu Studio 3MF files."""

import math
import os
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile


def read_binary_stl(path):
    with open(path, "rb") as f:
        f.read(80)
        count = struct.unpack("<I", f.read(4))[0]
        raw = f.read(count * 50)

    verts = []
    vmap = {}
    tris = []
    offset = 0
    for _ in range(count):
        vals = struct.unpack_from("<12fH", raw, offset)
        offset += 50
        tri_idx = []
        for k in range(3):
            key = (round(vals[3 + k * 3], 4), round(vals[4 + k * 3], 4), round(vals[5 + k * 3], 4))
            idx = vmap.get(key)
            if idx is None:
                idx = len(verts)
                vmap[key] = idx
                verts.append(key)
            tri_idx.append(idx)
        if tri_idx[0] != tri_idx[1] and tri_idx[1] != tri_idx[2] and tri_idx[2] != tri_idx[0]:
            tris.append(tuple(tri_idx))
    return verts, tris


def write_3mf(out_path, title, description, materials, objects, assemblies, build_items, thumb_path=None):
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">',
        f'  <metadata name="Title">{title}</metadata>',
        '  <metadata name="Designer">Antigravity CAD for Bambu Lab P2S</metadata>',
        f'  <metadata name="Description">{description}</metadata>',
        '  <resources>',
        '    <basematerials id="1">',
    ]
    for m_name, m_hex in materials:
        lines.append(f'      <base name="{m_name}" displaycolor="{m_hex}" />')
    lines.append('    </basematerials>')

    for obj in objects:
        verts, tris = read_binary_stl(obj["stl_path"])
        mat_idx = obj["mat_idx"]
        lines.append(
            f'    <object id="{obj["id"]}" name="{obj["name"]}" type="model" pid="1" pindex="{mat_idx}">'
        )
        lines.append('      <mesh>')
        lines.append('        <vertices>')
        for x, y, z in verts:
            lines.append(f'          <vertex x="{x:.4f}" y="{y:.4f}" z="{z:.4f}" />')
        lines.append('        </vertices>')
        lines.append('        <triangles>')
        for a, b, c in tris:
            lines.append(f'          <triangle v1="{a}" v2="{b}" v3="{c}" />')
        lines.append('        </triangles>')
        lines.append('      </mesh>')
        lines.append('    </object>')

    for asm in assemblies:
        lines.append(f'    <object id="{asm["id"]}" name="{asm["name"]}" type="model">')
        lines.append('      <components>')
        for cid in asm["children"]:
            lines.append(f'        <component objectid="{cid}" />')
        lines.append('      </components>')
        lines.append('    </object>')

    lines.append('  </resources>')
    lines.append('  <build>')
    for item in build_items:
        tf = item.get("transform", "1 0 0 0 1 0 0 0 1 0 0 0")
        lines.append(f'    <item objectid="{item["objectid"]}" transform="{tf}" />')
    lines.append('  </build>')
    lines.append('</model>')
    model_xml = "\n".join(lines).encode("utf-8")

    content_types = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
        '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml" />\n'
        '  <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml" />\n'
        '  <Default Extension="png" ContentType="image/png" />\n'
        '</Types>\n'
    ).encode("utf-8")

    rels_lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
        '  <Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel" />',
    ]
    if thumb_path and os.path.exists(thumb_path):
        rels_lines.append(
            '  <Relationship Target="/Metadata/thumbnail.png" Id="rel1" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/thumbnail" />'
        )
    rels_lines.append('</Relationships>')
    rels_xml = ("\n".join(rels_lines) + "\n").encode("utf-8")

    with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.writestr("[Content_Types].xml", content_types)
        zf.writestr("_rels/.rels", rels_xml)
        zf.writestr("3D/3dmodel.model", model_xml)
        if thumb_path and os.path.exists(thumb_path):
            zf.write(thumb_path, "Metadata/thumbnail.png")

    with zipfile.ZipFile(out_path, "r") as zf:
        ET.fromstring(zf.read("3D/3dmodel.model"))
    print(f"Created & verified 3MF: {out_path} ({os.path.getsize(out_path) / (1024*1024):.2f} MB)")


def main():
    project_dir = sys.argv[1]
    stl_dir = os.path.join(project_dir, "STL")
    thumb = os.path.join(project_dir, "Previews", "01_Hero_ThreeQuarter.png")

    # Simple 4-Slot Bambu AMS Color Palette (Skin is a separate part so it defaults to Pearl Ivory/Porcelain
    # for effortless 4-slot AMS printing, or can be mapped to a 5th peach/beige spool in 1 click!)
    materials = [
        ("Pearl Ivory / Bridal White PLA", "#F2EFE8"),       # 0: Pedestal, Gown, Groom Shirt, Porcelain Skin
        ("Warm Golden Blonde / Gold PLA", "#E2BD6B"),        # 1: Bride's Blonde Hair, Accent Band, Plaque Text
        ("Matte Charcoal / Tuxedo Black PLA", "#22252C"),    # 2: Groom's Tuxedo, Plaque Backing
        ("Warm Chestnut Brown PLA", "#5C3A21"),              # 3: Groom's Short Brown Hair
    ]

    # Order parts so Skin sits cleanly inside Clothing & Hair priority when sliced in Bambu Studio!
    plate_objects = [
        {"id": 10, "name": "Pedestal_Base", "stl_path": os.path.join(stl_dir, "01_Pedestal_Base.stl"), "mat_idx": 0},
        {"id": 11, "name": "Pedestal_Accent_Band", "stl_path": os.path.join(stl_dir, "02_Pedestal_Accent_Band.stl"), "mat_idx": 1},
        {"id": 12, "name": "Couple_Skin_Heads_And_Arms", "stl_path": os.path.join(stl_dir, "07_Couple_Skin_Heads_And_Arms.stl"), "mat_idx": 0},
        {"id": 13, "name": "Bride_Wedding_Gown_And_Shirt", "stl_path": os.path.join(stl_dir, "05_Bride_Wedding_Gown_And_Shirt.stl"), "mat_idx": 0},
        {"id": 14, "name": "Groom_Suit_Tuxedo", "stl_path": os.path.join(stl_dir, "03_Groom_Suit.stl"), "mat_idx": 2},
        {"id": 15, "name": "Groom_Short_Brown_Hair", "stl_path": os.path.join(stl_dir, "04_Groom_Short_Brown_Hair.stl"), "mat_idx": 3},
        {"id": 16, "name": "Bride_Shoulder_Length_Blonde_Hair", "stl_path": os.path.join(stl_dir, "06_Bride_Shoulder_Length_Blonde_Hair.stl"), "mat_idx": 1},
        {"id": 20, "name": "Commemorative_Plaque_Back", "stl_path": os.path.join(stl_dir, "09_Commemorative_Plaque_Back_Flat.stl"), "mat_idx": 2},
        {"id": 21, "name": "Commemorative_Plaque_Text_And_Frame", "stl_path": os.path.join(stl_dir, "10_Commemorative_Plaque_Text_And_Frame_Flat.stl"), "mat_idx": 1},
    ]

    plate_assemblies = [
        {"id": 100, "name": "First Dance Couple Sculpture", "children": [10, 11, 12, 13, 14, 15, 16]},
        {"id": 200, "name": "Commemorative Plaque (Flat Print)", "children": [20, 21]},
    ]

    # 1. Print-Plate 3MF (Sculpture centered at Y=152, Plaque flat at Y=56 inside 256x256 P2S bed)
    write_3mf(
        os.path.join(project_dir, "Delong_First_Dance_P2S_AMS_PrintPlate.3mf"),
        "First Dance — Delong Wedding Keepsake (01/01/2027) [P2S Print Plate]",
        "Wedding First Dance keepsake sculpture of Kevin Douglas Delong (short brown hair, tuxedo) and Brittany Anne Delong (shoulder-length wavy blonde hair, bridal gown) holding each other closely on the sculpted pedestal with flat-printed commemorative plaque (01/01/2027). Simple 4-color Bambu Lab P2S AMS layout.",
        materials,
        plate_objects,
        plate_assemblies,
        [
            {"objectid": 100, "transform": "1 0 0 0 1 0 0 0 1 128 152 0"},
            {"objectid": 200, "transform": "1 0 0 0 1 0 0 0 1 128 56 0"},
        ],
        thumb_path=thumb,
    )

    # 2. Assembled Preview 3MF (Plaque seated cleanly inside the 29.12-deg pedestal bezel)
    z_bot, z_top, lect_len = 9.0, 34.5, 52.4
    dz = z_top - z_bot
    dy = math.sqrt(lect_len * lect_len - dz * dz)
    y_deck_front = -6.0
    y_lect_front = y_deck_front - dy
    oy = 0.5 * (y_lect_front + y_deck_front)
    oz = 0.5 * (z_bot + z_top)
    ay_y, ay_z = dy / lect_len, dz / lect_len
    az_y, az_z = -dz / lect_len, dy / lect_len
    pocket_d = 2.15
    plaque_tf = (
        f"1 0 0 "
        f"0 {ay_y:.6f} {ay_z:.6f} "
        f"0 {az_y:.6f} {az_z:.6f} "
        f"128.0000 {128.0 + oy - pocket_d * az_y:.4f} {oz - pocket_d * az_z:.4f}"
    )

    write_3mf(
        os.path.join(project_dir, "Delong_First_Dance_Assembled_Preview.3mf"),
        "First Dance — Delong Wedding Keepsake (01/01/2027) [Assembled]",
        "Assembled 3D view of the First Dance wedding keepsake sculpture for Kevin Douglas Delong and Brittany Anne Delong (01/01/2027).",
        materials,
        plate_objects,
        plate_assemblies,
        [
            {"objectid": 100, "transform": "1 0 0 0 1 0 0 0 1 128 128 0"},
            {"objectid": 200, "transform": plaque_tf},
        ],
        thumb_path=thumb,
    )


if __name__ == "__main__":
    main()
