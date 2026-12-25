#!/usr/bin/env python3
"""Package watertight STLs of the Melpolder Family Interlocking Block-Letter Sculpture into Bambu Studio 3MF files."""

import os
import struct
import sys
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape as xml_escape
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
            key = (
                round(vals[3 + k * 3], 4),
                round(vals[4 + k * 3], 4),
                round(vals[5 + k * 3], 4),
            )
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
        f'  <metadata name="Title">{xml_escape(title)}</metadata>',
        '  <metadata name="Designer">Antigravity CAD for Bambu Lab P2S</metadata>',
        f'  <metadata name="Description">{xml_escape(description)}</metadata>',
        '  <resources>',
        '    <basematerials id="1">',
    ]
    for m_name, m_hex in materials:
        lines.append(f'      <base name="{xml_escape(m_name)}" displaycolor="{m_hex}" />')
    lines.append('    </basematerials>')

    for obj in objects:
        verts, tris = read_binary_stl(obj["stl_path"])
        mat_idx = obj["mat_idx"]
        lines.append(
            f'    <object id="{obj["id"]}" name="{xml_escape(obj["name"])}" type="model" pid="1" pindex="{mat_idx}">'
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
        lines.append(f'    <object id="{asm["id"]}" name="{xml_escape(asm["name"])}" type="model">')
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

    # 4-Slot Bambu AMS Gallery Palette (every family member's letters are separate objects so
    # you can also assign custom individual colors in one click inside Bambu Studio!)
    materials = [
        ("Matte Charcoal / Slate Black PLA", "#22262E"),   # 0: Plinth & Letter Block Tiles
        ("Pearl Ivory / Matte White PLA", "#F2EFE8"),      # 1: Family Name Block Letters
        ("Silk Champagne Gold / Bronze PLA", "#DFB964"),   # 2: Locking Keystones (B, A, A), MELPOLDER, Accents
        ("Deep Slate Navy PLA", "#2B3D57"),                # 3: Sweeping Abstract Interlocking Ribbons
    ]

    # Order structural parts first, then raised letters & keystones so overlapping bond zones
    # cleanly prioritize the crisp front lettering in Bambu Studio!
    objects = [
        {"id": 10, "name": "Melpolder_Base_Plinth",          "stl_path": os.path.join(stl_dir, "01_Melpolder_Base_Plinth.stl"),          "mat_idx": 0},
        {"id": 11, "name": "Abstract_Interlocking_Frame",    "stl_path": os.path.join(stl_dir, "04_Abstract_Interlocking_Frame.stl"),    "mat_idx": 3},
        {"id": 12, "name": "Letter_Block_Tiles",             "stl_path": os.path.join(stl_dir, "06_Letter_Block_Tiles.stl"),             "mat_idx": 0},
        {"id": 13, "name": "Abstract_Ribbon_Accent",         "stl_path": os.path.join(stl_dir, "05_Abstract_Ribbon_Accent.stl"),         "mat_idx": 2},
        {"id": 14, "name": "Plinth_Accent_Trim_And_Family",  "stl_path": os.path.join(stl_dir, "02_Plinth_Accent_Trim_And_Family.stl"),  "mat_idx": 2},
        {"id": 15, "name": "Title_Melpolder_Block_Letters",  "stl_path": os.path.join(stl_dir, "03_Title_Melpolder_Block_Letters.stl"),  "mat_idx": 2},
        {"id": 16, "name": "Name_Letters_Brad",              "stl_path": os.path.join(stl_dir, "08_Name_Letters_Brad.stl"),              "mat_idx": 1},
        {"id": 17, "name": "Name_Letters_Paras",             "stl_path": os.path.join(stl_dir, "09_Name_Letters_Paras.stl"),             "mat_idx": 1},
        {"id": 18, "name": "Name_Letters_Banoo",             "stl_path": os.path.join(stl_dir, "10_Name_Letters_Banoo.stl"),             "mat_idx": 1},
        {"id": 19, "name": "Name_Letters_Hank",              "stl_path": os.path.join(stl_dir, "11_Name_Letters_Hank.stl"),              "mat_idx": 1},
        {"id": 20, "name": "Keystone_Lock_Letters_B_A_A",    "stl_path": os.path.join(stl_dir, "07_Keystone_Lock_Letters_B_A_A.stl"),    "mat_idx": 2},
    ]

    assemblies = [
        {
            "id": 100,
            "name": "Melpolder Family Interlocking Block Letters",
            "children": [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20],
        },
    ]

    # Measure Y span to center dead-center on the 256 x 256 mm Bambu Lab P2S bed!
    all_ys = []
    for obj in objects:
        verts, _ = read_binary_stl(obj["stl_path"])
        all_ys.extend(v[1] for v in verts)
    y_mid = 0.5 * (min(all_ys) + max(all_ys))
    ty_plate = 128.0 - y_mid

    # 1. Print-Flat 3MF (0.0 deg overhang, zero supports, centered on 256x256 P2S bed)
    write_3mf(
        os.path.join(project_dir, "Melpolder_Family_P2S_AMS_PrintPlate.3mf"),
        "Melpolder Family — Interlocking Block Letters [P2S Print Plate]",
        "Self-supported abstract interlocking block-letter sculpture for the Melpolder Family (Brad, Paras, Banoo, and Hank). Prints dead flat on its back with zero supports on the Bambu Lab P2S and stands upright freely on its monumental MELPOLDER FAMILY plinth.",
        materials,
        objects,
        assemblies,
        [{"objectid": 100, "transform": f"1 0 0 0 1 0 0 0 1 128.0000 {ty_plate:.4f} 0.0000"}],
        thumb_path=thumb,
    )

    # 2. Upright Display Preview 3MF (rotated +90 deg around X so it stands upright on Z=0 for 3D inspection)
    # Transform: (x, y, z) -> (x + 128, -z + 128 + 15, y)
    write_3mf(
        os.path.join(project_dir, "Melpolder_Family_Upright_Display_Preview.3mf"),
        "Melpolder Family — Interlocking Block Letters [Upright Display Preview]",
        "Upright shelf-display preview of the Melpolder Family abstract interlocking block-letter sculpture (Brad, Paras, Banoo, and Hank). Use the PrintPlate 3MF to print flat with zero supports.",
        materials,
        objects,
        assemblies,
        [{"objectid": 100, "transform": "1 0 0 0 0 1 0 -1 0 128.0000 143.0000 0.0000"}],
        thumb_path=thumb,
    )


if __name__ == "__main__":
    main()
