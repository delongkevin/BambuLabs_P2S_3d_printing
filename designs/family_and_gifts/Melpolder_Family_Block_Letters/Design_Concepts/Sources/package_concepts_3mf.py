#!/usr/bin/env python3
"""Package all 3 Melpolder Family Design Concepts into ready-to-slice Bambu Lab P2S 3MF files."""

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


def write_3mf(out_path, title, description, materials, objects, asm_name, thumb_path=None):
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

    all_ys = []
    cids = []
    for obj in objects:
        verts, tris = read_binary_stl(obj["stl_path"])
        all_ys.extend(v[1] for v in verts)
        cids.append(obj["id"])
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
    for cid in cids:
        lines.append(f'      <component objectid="{cid}" />')
    lines.append('    </components></object>')
    lines.append('  </resources>')

    ty_plate = 128.0 - 0.5 * (min(all_ys) + max(all_ys))
    lines.append('  <build>')
    lines.append(f'    <item objectid="100" transform="1 0 0 0 1 0 0 0 1 128.0000 {ty_plate:.4f} 0.0000" />')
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
        zf.writestr("[Content_Types].xml", content_types)
        zf.writestr("_rels/.rels", ("\n".join(rels) + "\n").encode("utf-8"))
        zf.writestr("3D/3dmodel.model", model_xml)
        if thumb_path and os.path.exists(thumb_path):
            zf.write(thumb_path, "Metadata/thumbnail.png")

    with zipfile.ZipFile(out_path, "r") as zf:
        ET.fromstring(zf.read("3D/3dmodel.model"))
    print(f"Created & verified 3MF: {out_path} ({os.path.getsize(out_path) / (1024*1024):.2f} MB)")


def main():
    root = sys.argv[1]
    materials = [
        ("Matte Charcoal / Slate Black PLA", "#22262E"),   # 0
        ("Pearl Ivory / Matte White PLA", "#F2EFE8"),      # 1
        ("Silk Champagne Gold / Bronze PLA", "#DFB964"),   # 2
        ("Deep Slate Navy PLA", "#2B3D57"),                # 3
    ]

    # Concept 01: Interlocking Puzzle Pieces
    c1 = os.path.join(root, "01_Interlocking_Puzzle_Pieces")
    s1 = os.path.join(c1, "STL")
    write_3mf(
        os.path.join(c1, "Melpolder_Concept01_Puzzle_P2S_AMS.3mf"),
        "Melpolder Family — Concept 01: 4-Piece Interlocking Puzzle [P2S Print Plate]",
        "4-piece classic jigsaw puzzle sculpture for the Melpolder Family (Brad, Paras, Banoo, Hank) standing on a MELPOLDER FAMILY plinth. Prints flat with zero supports on Bambu Lab P2S.",
        materials,
        [
            {"id": 10, "name": "Melpolder_Base_Plinth",         "stl_path": os.path.join(s1, "01_Melpolder_Base_Plinth.stl"),         "mat_idx": 0},
            {"id": 11, "name": "Puzzle_Shadow_Backer",          "stl_path": os.path.join(s1, "02_Puzzle_Shadow_Backer.stl"),          "mat_idx": 0},
            {"id": 12, "name": "Puzzle_Piece_Brad",             "stl_path": os.path.join(s1, "05_Puzzle_Piece_Brad.stl"),             "mat_idx": 3},
            {"id": 13, "name": "Puzzle_Piece_Paras",            "stl_path": os.path.join(s1, "06_Puzzle_Piece_Paras.stl"),            "mat_idx": 2},
            {"id": 14, "name": "Puzzle_Piece_Banoo",            "stl_path": os.path.join(s1, "07_Puzzle_Piece_Banoo.stl"),            "mat_idx": 1},
            {"id": 15, "name": "Puzzle_Piece_Hank",             "stl_path": os.path.join(s1, "08_Puzzle_Piece_Hank.stl"),             "mat_idx": 0},
            {"id": 16, "name": "Plinth_Accent_Trim_And_Family", "stl_path": os.path.join(s1, "03_Plinth_Accent_Trim_And_Family.stl"), "mat_idx": 2},
            {"id": 17, "name": "Title_Melpolder_Block_Letters", "stl_path": os.path.join(s1, "04_Title_Melpolder_Block_Letters.stl"), "mat_idx": 2},
            {"id": 18, "name": "Letters_Brad",                  "stl_path": os.path.join(s1, "09_Letters_Brad.stl"),                  "mat_idx": 1},
            {"id": 19, "name": "Letters_Paras",                 "stl_path": os.path.join(s1, "10_Letters_Paras.stl"),                 "mat_idx": 0},
            {"id": 20, "name": "Letters_Banoo",                 "stl_path": os.path.join(s1, "11_Letters_Banoo.stl"),                 "mat_idx": 3},
            {"id": 21, "name": "Letters_Hank",                  "stl_path": os.path.join(s1, "12_Letters_Hank.stl"),                  "mat_idx": 2},
        ],
        "Melpolder Family — Interlocking Puzzle",
        thumb_path=os.path.join(c1, "Hero_Preview.png"),
    )

    # Concept 02: Abstract Interlocking Hexagon Cluster
    c2 = os.path.join(root, "02_Abstract_Hexagon_Cluster")
    s2 = os.path.join(c2, "STL")
    write_3mf(
        os.path.join(c2, "Melpolder_Concept02_Hexagons_P2S_AMS.3mf"),
        "Melpolder Family — Concept 02: Abstract Hexagon Cluster [P2S Print Plate]",
        "Asymmetrical stepped interlocking hexagon honeycomb sculpture for the Melpolder Family (Brad, Paras, Banoo, Hank) with metallic gold bezels and hollow accent cells. Prints flat with zero supports.",
        materials,
        [
            {"id": 10, "name": "Melpolder_Base_Plinth",         "stl_path": os.path.join(s2, "01_Melpolder_Base_Plinth.stl"),         "mat_idx": 0},
            {"id": 11, "name": "Hex_Bridges_And_AccentCells",   "stl_path": os.path.join(s2, "02_Hex_Bridges_And_AccentCells.stl"),   "mat_idx": 3},
            {"id": 12, "name": "Hex_Pod_Brad",                  "stl_path": os.path.join(s2, "05_Hex_Pod_Brad.stl"),                  "mat_idx": 0},
            {"id": 13, "name": "Hex_Pod_Hank",                  "stl_path": os.path.join(s2, "06_Hex_Pod_Hank.stl"),                  "mat_idx": 3},
            {"id": 14, "name": "Hex_Pod_Paras",                 "stl_path": os.path.join(s2, "07_Hex_Pod_Paras.stl"),                 "mat_idx": 3},
            {"id": 15, "name": "Hex_Pod_Banoo",                 "stl_path": os.path.join(s2, "08_Hex_Pod_Banoo.stl"),                 "mat_idx": 0},
            {"id": 16, "name": "Plinth_Accent_Trim_And_Family", "stl_path": os.path.join(s2, "03_Plinth_Accent_Trim_And_Family.stl"), "mat_idx": 2},
            {"id": 17, "name": "Title_Melpolder_Block_Letters", "stl_path": os.path.join(s2, "04_Title_Melpolder_Block_Letters.stl"), "mat_idx": 2},
            {"id": 18, "name": "Hex_Gold_Bezel_Frames",         "stl_path": os.path.join(s2, "09_Hex_Gold_Bezel_Frames.stl"),         "mat_idx": 2},
            {"id": 19, "name": "Letters_Brad",                  "stl_path": os.path.join(s2, "10_Letters_Brad.stl"),                  "mat_idx": 1},
            {"id": 20, "name": "Letters_Hank",                  "stl_path": os.path.join(s2, "11_Letters_Hank.stl"),                  "mat_idx": 1},
            {"id": 21, "name": "Letters_Paras",                 "stl_path": os.path.join(s2, "12_Letters_Paras.stl"),                 "mat_idx": 1},
            {"id": 22, "name": "Letters_Banoo",                 "stl_path": os.path.join(s2, "13_Letters_Banoo.stl"),                 "mat_idx": 1},
        ],
        "Melpolder Family — Abstract Hexagon Cluster",
        thumb_path=os.path.join(c2, "Hero_Preview.png"),
    )

    # Concept 03: Abstract Twin-Wave & Staggered Cantilever Bars
    c3 = os.path.join(root, "03_Abstract_Wave_Cantilever_Bars")
    s3 = os.path.join(c3, "STL")
    write_3mf(
        os.path.join(c3, "Melpolder_Concept03_WaveBars_P2S_AMS.3mf"),
        "Melpolder Family — Concept 03: Abstract Twin-Wave & Staggered Bars [P2S Print Plate]",
        "Modern abstract twin-wave ribbon sculpture with four staggered horizontal block-letter name bars (Hank, Brad, Paras, Banoo) locked across intertwined waves above a MELPOLDER FAMILY plinth. Prints flat with zero supports.",
        materials,
        [
            {"id": 10, "name": "Melpolder_Base_Plinth",         "stl_path": os.path.join(s3, "01_Melpolder_Base_Plinth.stl"),         "mat_idx": 0},
            {"id": 11, "name": "Abstract_Twin_Waves",           "stl_path": os.path.join(s3, "02_Abstract_Twin_Waves.stl"),           "mat_idx": 3},
            {"id": 12, "name": "Name_Bar_Hank",                 "stl_path": os.path.join(s3, "06_Name_Bar_Hank.stl"),                 "mat_idx": 0},
            {"id": 13, "name": "Name_Bar_Brad",                 "stl_path": os.path.join(s3, "07_Name_Bar_Brad.stl"),                 "mat_idx": 0},
            {"id": 14, "name": "Name_Bar_Paras",                "stl_path": os.path.join(s3, "08_Name_Bar_Paras.stl"),                "mat_idx": 0},
            {"id": 15, "name": "Name_Bar_Banoo",                "stl_path": os.path.join(s3, "09_Name_Bar_Banoo.stl"),                "mat_idx": 0},
            {"id": 16, "name": "Wave_And_Endcap_Gold_Accents",  "stl_path": os.path.join(s3, "03_Wave_And_Endcap_Gold_Accents.stl"),  "mat_idx": 2},
            {"id": 17, "name": "Plinth_Accent_Trim_And_Family", "stl_path": os.path.join(s3, "04_Plinth_Accent_Trim_And_Family.stl"), "mat_idx": 2},
            {"id": 18, "name": "Title_Melpolder_Block_Letters", "stl_path": os.path.join(s3, "05_Title_Melpolder_Block_Letters.stl"), "mat_idx": 2},
            {"id": 19, "name": "Letters_Hank",                  "stl_path": os.path.join(s3, "10_Letters_Hank.stl"),                  "mat_idx": 1},
            {"id": 20, "name": "Letters_Brad",                  "stl_path": os.path.join(s3, "11_Letters_Brad.stl"),                  "mat_idx": 1},
            {"id": 21, "name": "Letters_Paras",                 "stl_path": os.path.join(s3, "12_Letters_Paras.stl"),                 "mat_idx": 1},
            {"id": 22, "name": "Letters_Banoo",                 "stl_path": os.path.join(s3, "13_Letters_Banoo.stl"),                 "mat_idx": 1},
        ],
        "Melpolder Family — Abstract Wave & Name Bars",
        thumb_path=os.path.join(c3, "Hero_Preview.png"),
    )


if __name__ == "__main__":
    main()
