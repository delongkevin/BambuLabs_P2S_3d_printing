#!/usr/bin/env python3
"""Package all 3 Delong Family (10-Member) Showstopper Concepts into Bambu Lab P2S 3MF files."""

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


def write_3mf_pair(concept_dir, prefix, title_base, desc, materials, objects, asm_name):
    thumb = os.path.join(concept_dir, "Hero_Preview.png")
    mesh_cache = []
    all_ys = []
    for obj in objects:
        verts, tris = read_binary_stl(obj["stl_path"])
        all_ys.extend(v[1] for v in verts)
        mesh_cache.append((obj, verts, tris))
    ty_plate = 128.0 - 0.5 * (min(all_ys) + max(all_ys))

    def emit(out_path, title, tf):
        lines = [
            '<?xml version="1.0" encoding="UTF-8"?>',
            '<model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">',
            f'  <metadata name="Title">{xml_escape(title)}</metadata>',
            '  <metadata name="Designer">Antigravity CAD for Bambu Lab P2S</metadata>',
            f'  <metadata name="Description">{xml_escape(desc)}</metadata>',
            '  <resources>',
            '    <basematerials id="1">',
        ]
        for m_name, m_hex in materials:
            lines.append(f'      <base name="{xml_escape(m_name)}" displaycolor="{m_hex}" />')
        lines.append('    </basematerials>')
        for obj, verts, tris in mesh_cache:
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
        lines.append(f'    <object id="100" name="{xml_escape(asm_name)}" type="model"><components>')
        for obj, _, _ in mesh_cache:
            lines.append(f'      <component objectid="{obj["id"]}" />')
        lines.append('    </components></object>')
        lines.append('  </resources>')
        lines.append('  <build>')
        lines.append(f'    <item objectid="100" transform="{tf}" />')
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
        if os.path.exists(thumb):
            rels.append(
                '  <Relationship Target="/Metadata/thumbnail.png" Id="rel1" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/thumbnail" />'
            )
        rels.append('</Relationships>')

        with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            zf.writestr("[Content_Types].xml", ct)
            zf.writestr("_rels/.rels", ("\n".join(rels) + "\n").encode("utf-8"))
            zf.writestr("3D/3dmodel.model", model_xml)
            if os.path.exists(thumb):
                zf.write(thumb, "Metadata/thumbnail.png")
        with zipfile.ZipFile(out_path, "r") as zf:
            ET.fromstring(zf.read("3D/3dmodel.model"))
        print(f"Created & verified 3MF: {out_path} ({os.path.getsize(out_path)/(1024*1024):.2f} MB)")

    emit(
        os.path.join(concept_dir, f"{prefix}_P2S_AMS_PrintPlate.3mf"),
        f"{title_base} [P2S Print Plate]",
        f"1 0 0 0 1 0 0 0 1 128.0000 {ty_plate:.4f} 0.0000",
    )
    emit(
        os.path.join(concept_dir, f"{prefix}_Upright_Preview.3mf"),
        f"{title_base} [Upright Display Preview]",
        "1 0 0 0 0 1 0 -1 0 128.0000 143.0000 0.0000",
    )


def main():
    root = sys.argv[1]

    # Concept 01: Tree of Life Family Medallion
    c1 = os.path.join(root, "01_Tree_Of_Life_Medallion")
    s1 = os.path.join(c1, "STL")
    mats_tree = [
        ("Matte Charcoal / Slate Black PLA", "#22262E"),   # 0
        ("Pearl Ivory / Matte White PLA", "#F2EFE8"),      # 1
        ("Silk Champagne Gold / Bronze PLA", "#DFB964"),   # 2
        ("Deep Forest Sage Green PLA", "#294D40"),         # 3
    ]
    write_3mf_pair(
        c1, "Delong_01_TreeOfLife",
        "Delong Family — Tree of Life Medallion (10 Members)",
        "Sculpted Tree of Life medallion for the Delong Family: Kevin (36), Brittany (38), Hannah (11), Juliet (6), Brynlee (2), Clover (cat), Bonnie (cat), Freedom (dog), Clover (bunny), and Ruby (Pomeranian) with custom sculpted animal icons.",
        mats_tree,
        [
            {"id": 10, "name": "Delong_Base_Plinth",           "stl_path": os.path.join(s1, "01_Delong_Base_Plinth.stl"),           "mat_idx": 0},
            {"id": 11, "name": "Tree_Frame_And_Branches",      "stl_path": os.path.join(s1, "02_Tree_Frame_And_Branches.stl"),      "mat_idx": 3},
            {"id": 12, "name": "Parent_Pods_Kevin_Brittany",   "stl_path": os.path.join(s1, "03_Parent_Pods_Kevin_Brittany.stl"),   "mat_idx": 0},
            {"id": 13, "name": "Kid_Pods_Hannah_Juliet_Brynlee","stl_path": os.path.join(s1, "04_Kid_Pods_Hannah_Juliet_Brynlee.stl"),"mat_idx": 3},
            {"id": 14, "name": "Pet_Pods_Five_Pets",           "stl_path": os.path.join(s1, "05_Pet_Pods_Five_Pets.stl"),           "mat_idx": 0},
            {"id": 15, "name": "Plinth_Accent_And_Family",     "stl_path": os.path.join(s1, "06_Plinth_Accent_And_Family.stl"),     "mat_idx": 2},
            {"id": 16, "name": "Title_Delong_Block_Letters",   "stl_path": os.path.join(s1, "07_Title_Delong_Block_Letters.stl"),   "mat_idx": 2},
            {"id": 17, "name": "Gold_Halo_Heart_Leaves_Trim",  "stl_path": os.path.join(s1, "08_Gold_Halo_Heart_Leaves_Trim.stl"),  "mat_idx": 2},
            {"id": 18, "name": "Letters_Parents",              "stl_path": os.path.join(s1, "09_Letters_Parents.stl"),              "mat_idx": 1},
            {"id": 19, "name": "Letters_Kids",                 "stl_path": os.path.join(s1, "10_Letters_Kids.stl"),                 "mat_idx": 1},
            {"id": 20, "name": "Letters_And_Icons_Pets",       "stl_path": os.path.join(s1, "11_Letters_And_Icons_Pets.stl"),       "mat_idx": 1},
        ],
        "Delong Family — Tree of Life Medallion",
    )

    # Concept 02: 10-Piece Interlocking Family Puzzle Mosaic
    c2 = os.path.join(root, "02_Heart_Interlocking_Puzzle_Mosaic")
    s2 = os.path.join(c2, "STL")
    mats_navy = [
        ("Matte Charcoal / Slate Black PLA", "#22262E"),   # 0
        ("Pearl Ivory / Matte White PLA", "#F2EFE8"),      # 1
        ("Silk Champagne Gold / Bronze PLA", "#DFB964"),   # 2
        ("Deep Slate Navy PLA", "#2B3D57"),                # 3
    ]
    write_3mf_pair(
        c2, "Delong_02_Puzzle10",
        "Delong Family — 10-Piece Interlocking Family Puzzle",
        "10-piece interlocking jigsaw puzzle sculpture for the Delong Family (Kevin, Brittany, Hannah, Juliet, Brynlee, Clover cat, Bonnie cat, Freedom dog, Clover bunny, Ruby Pomeranian) with golden crown heart and custom pet icons.",
        mats_navy,
        [
            {"id": 10, "name": "Delong_Base_Plinth",         "stl_path": os.path.join(s2, "01_Delong_Base_Plinth.stl"),        "mat_idx": 0},
            {"id": 11, "name": "Puzzle_Shadow_Backer",       "stl_path": os.path.join(s2, "02_Puzzle_Shadow_Backer.stl"),      "mat_idx": 0},
            {"id": 12, "name": "Puzzle_Pieces_Charcoal",     "stl_path": os.path.join(s2, "05_Puzzle_Pieces_Charcoal.stl"),    "mat_idx": 0},
            {"id": 13, "name": "Puzzle_Pieces_Ivory",        "stl_path": os.path.join(s2, "06_Puzzle_Pieces_Ivory.stl"),       "mat_idx": 1},
            {"id": 14, "name": "Puzzle_Pieces_Gold",         "stl_path": os.path.join(s2, "07_Puzzle_Pieces_Gold.stl"),        "mat_idx": 2},
            {"id": 15, "name": "Puzzle_Pieces_Navy",         "stl_path": os.path.join(s2, "08_Puzzle_Pieces_Navy.stl"),        "mat_idx": 3},
            {"id": 16, "name": "Plinth_Accent_And_Family",   "stl_path": os.path.join(s2, "03_Plinth_Accent_And_Family.stl"),  "mat_idx": 2},
            {"id": 17, "name": "Title_Delong_Block_Letters", "stl_path": os.path.join(s2, "04_Title_Delong_Block_Letters.stl"),"mat_idx": 2},
            {"id": 18, "name": "Gold_Crown_Heart_Badge",     "stl_path": os.path.join(s2, "09_Gold_Crown_Heart_Badge.stl"),    "mat_idx": 2},
            {"id": 19, "name": "Letters_Icons_Charcoal",     "stl_path": os.path.join(s2, "10_Letters_Icons_Charcoal.stl"),    "mat_idx": 0},
            {"id": 20, "name": "Letters_Icons_Ivory",        "stl_path": os.path.join(s2, "11_Letters_Icons_Ivory.stl"),       "mat_idx": 1},
            {"id": 21, "name": "Letters_Icons_Gold",         "stl_path": os.path.join(s2, "12_Letters_Icons_Gold.stl"),        "mat_idx": 2},
            {"id": 22, "name": "Letters_Icons_Navy",         "stl_path": os.path.join(s2, "13_Letters_Icons_Navy.stl"),        "mat_idx": 3},
        ],
        "Delong Family — 10-Piece Interlocking Puzzle",
    )

    # Concept 03: "Under One Roof" House & Stepped Honeycomb
    c3 = os.path.join(root, "03_Under_One_Roof_Honeycomb")
    s3 = os.path.join(c3, "STL")
    write_3mf_pair(
        c3, "Delong_03_UnderOneRoof",
        "Delong Family — Under One Roof Honeycomb",
        "Architectural house-gable sculpture with 10 stepped interlocking hexagonal pods for the Delong Family (Kevin, Brittany, Hannah, Juliet, Brynlee, Clover cat, Bonnie cat, Freedom dog, Clover bunny, Ruby Pomeranian) and custom pet icons.",
        mats_navy,
        [
            {"id": 10, "name": "Delong_Base_Plinth",         "stl_path": os.path.join(s3, "01_Delong_Base_Plinth.stl"),        "mat_idx": 0},
            {"id": 11, "name": "House_Frame_And_Webs",       "stl_path": os.path.join(s3, "02_House_Frame_And_Webs.stl"),      "mat_idx": 3},
            {"id": 12, "name": "Hex_Pods_Charcoal",          "stl_path": os.path.join(s3, "05_Hex_Pods_Charcoal.stl"),         "mat_idx": 0},
            {"id": 13, "name": "Hex_Pods_Navy",              "stl_path": os.path.join(s3, "06_Hex_Pods_Navy.stl"),             "mat_idx": 3},
            {"id": 14, "name": "Plinth_Accent_And_Family",   "stl_path": os.path.join(s3, "03_Plinth_Accent_And_Family.stl"),  "mat_idx": 2},
            {"id": 15, "name": "Title_Delong_Block_Letters", "stl_path": os.path.join(s3, "04_Title_Delong_Block_Letters.stl"),"mat_idx": 2},
            {"id": 16, "name": "Gold_Roof_Heart_And_Bezels", "stl_path": os.path.join(s3, "07_Gold_Roof_Heart_And_Bezels.stl"),"mat_idx": 2},
            {"id": 17, "name": "Letters_And_Pet_Icons",      "stl_path": os.path.join(s3, "08_Letters_And_Pet_Icons.stl"),     "mat_idx": 1},
        ],
        "Delong Family — Under One Roof Honeycomb",
    )


if __name__ == "__main__":
    main()
