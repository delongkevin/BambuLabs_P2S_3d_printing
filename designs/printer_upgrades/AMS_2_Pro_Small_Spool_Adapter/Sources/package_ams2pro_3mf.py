#!/usr/bin/env python3
"""Package Bambu Lab AMS 2 Pro Small Spool Adapter STLs into ready-to-slice P2S 3MF plates."""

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
    verts, vmap, tris = [], {}, []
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


def write_3mf(out_path, title, description, materials, objects, build_items, thumb_path=None):
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">',
        f'  <metadata name="Title">{xml_escape(title)}</metadata>',
        '  <metadata name="Designer">Antigravity CAD for Bambu Lab P2S / AMS 2 Pro</metadata>',
        f'  <metadata name="Description">{xml_escape(description)}</metadata>',
        '  <resources>',
        '    <basematerials id="1">',
    ]
    for m_name, m_hex in materials:
        lines.append(f'      <base name="{xml_escape(m_name)}" displaycolor="{m_hex}" />')
    lines.append('    </basematerials>')

    for obj in objects:
        verts, tris = read_binary_stl(obj["stl_path"])
        lines.append(
            f'    <object id="{obj["id"]}" name="{xml_escape(obj["name"])}" type="model" pid="1" pindex="{obj["mat_idx"]}">'
        )
        lines.append('      <mesh><vertices>')
        for x, y, z in verts:
            lines.append(f'        <vertex x="{x:.4f}" y="{y:.4f}" z="{z:.4f}" />')
        lines.append('      </vertices><triangles>')
        for a, b, c in tris:
            lines.append(f'        <triangle v1="{a}" v2="{b}" v3="{c}" />')
        lines.append('      </triangles></mesh>')
        lines.append('    </object>')

    lines.append('  </resources>')
    lines.append('  <build>')
    for it in build_items:
        lines.append(f'    <item objectid="{it["objectid"]}" transform="{it["transform"]}" />')
    lines.append('  </build>')
    lines.append('</model>')
    model_xml = "\n".join(lines).encode("utf-8")

    ct = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
        '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml" />\n'
        '  <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml" />\n'
        '  <Default Extension="png" ContentType="image/png" />\n'
        '</Types>\n'
    ).encode("utf-8")
    rels = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
        '  <Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel" />',
    ]
    if thumb_path and os.path.exists(thumb_path):
        rels.append(
            '  <Relationship Target="/Metadata/thumbnail.png" Id="rel1" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/thumbnail" />'
        )
    rels.append('</Relationships>')

    with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.writestr("[Content_Types].xml", ct)
        zf.writestr("_rels/.rels", ("\n".join(rels) + "\n").encode("utf-8"))
        zf.writestr("3D/3dmodel.model", model_xml)
        if thumb_path and os.path.exists(thumb_path):
            zf.write(thumb_path, "Metadata/thumbnail.png")
    with zipfile.ZipFile(out_path, "r") as zf:
        ET.fromstring(zf.read("3D/3dmodel.model"))
    print(f"Created & verified 3MF: {out_path} ({os.path.getsize(out_path)/(1024*1024):.2f} MB)")


def main():
    root = sys.argv[1]
    stl_dir = os.path.join(root, "STL")
    thumb = os.path.join(root, "Previews", "01_Hero_Assembled_With_250g_Spool.png")

    materials = [
        ("Matte Charcoal PETG / ABS (Carrier Wheels & Spindle)", "#262B33"),  # 0
        ("Bambu Orange PETG / ABS (Clamp Cones & End Lock-Nut)", "#EB6B24"),  # 1
    ]

    # Plate 1 (256x256 P2S bed): Main Wheel A + Spindle (center) + 2x Small-Bore Cones (20-38mm) + End Lock-Nut
    write_3mf(
        os.path.join(root, "Plate_1_MainWheel_SmallCones_LockNut_P2S.3mf"),
        "AMS 2 Pro Small Spool Adapter — Plate 1 (Main Wheel + Small-Bore Cones + End Nut)",
        "Plate 1 of 2 for the Bambu Lab AMS 2 Pro Universal Small Spool Adapter (OD 200.0 mm, Fixed Track 64.0 mm). Prints zero-support in PETG/ABS/ASA.",
        materials,
        [
            {"id": 10, "name": "01_Main_Wheel_And_Spindle",       "stl_path": os.path.join(stl_dir, "01_Main_Wheel_And_Spindle.stl"),       "mat_idx": 0},
            {"id": 11, "name": "03_SmallBore_Clamp_Cone_20_38mm", "stl_path": os.path.join(stl_dir, "03_SmallBore_Clamp_Cone_20_38mm.stl"), "mat_idx": 1},
            {"id": 12, "name": "05_Flush_End_Lock_Nut",           "stl_path": os.path.join(stl_dir, "05_Flush_End_Lock_Nut.stl"),           "mat_idx": 1},
        ],
        [
            {"objectid": 10, "transform": "1 0 0 0 1 0 0 0 1 128 128 0"},
            {"objectid": 11, "transform": "1 0 0 0 1 0 0 0 1 34 222 0"},
            {"objectid": 11, "transform": "1 0 0 0 1 0 0 0 1 222 222 0"},
            {"objectid": 12, "transform": "1 0 0 0 1 0 0 0 1 224 38 0"},
        ],
        thumb_path=thumb,
    )

    # Plate 2 (256x256 P2S bed): Outer Keyed Wheel B (center) + 2x Standard-Bore Cones (36-58mm)
    write_3mf(
        os.path.join(root, "Plate_2_OuterWheel_StdCones_P2S.3mf"),
        "AMS 2 Pro Small Spool Adapter — Plate 2 (Outer Keyed Wheel B + Standard-Bore Cones)",
        "Plate 2 of 2 for the Bambu Lab AMS 2 Pro Universal Small Spool Adapter (OD 200.0 mm, Fixed Track 64.0 mm). Prints zero-support in PETG/ABS/ASA.",
        materials,
        [
            {"id": 20, "name": "02_Outer_Wheel_B",              "stl_path": os.path.join(stl_dir, "02_Outer_Wheel_B.stl"),              "mat_idx": 0},
            {"id": 21, "name": "04_StdBore_Clamp_Cone_36_58mm", "stl_path": os.path.join(stl_dir, "04_StdBore_Clamp_Cone_36_58mm.stl"), "mat_idx": 1},
        ],
        [
            {"objectid": 20, "transform": "1 0 0 0 1 0 0 0 1 128 128 0"},
            {"objectid": 21, "transform": "1 0 0 0 1 0 0 0 1 36 220 0"},
            {"objectid": 21, "transform": "1 0 0 0 1 0 0 0 1 220 220 0"},
        ],
        thumb_path=thumb,
    )


if __name__ == "__main__":
    main()
