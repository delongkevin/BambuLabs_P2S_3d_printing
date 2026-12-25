#!/usr/bin/env python3
"""
Catalog builder & validator for the Bambu Lab P2S 3D Printing repository.

Scans every category under designs/<category>/ (ignoring _template), discovers
every design folder automatically (combining category manifest.json, per-design
design.json, existing custom README.md headings, and file inspection), and
regenerates:
  - designs/<category>/<design>/README.md   (only if missing or auto-generated; preserves custom READMEs)
  - designs/<category>/README.md            (category gallery & table)
  - README.md                               (root catalog between marker comments)

Zero external dependencies — standard Python 3 only.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from urllib.parse import quote

REPO_ROOT = Path(__file__).resolve().parent.parent
DESIGNS_DIR = REPO_ROOT / "designs"

CATALOG_START = "<!-- CATALOG:START -->"
CATALOG_END = "<!-- CATALOG:END -->"
AUTO_CARD_MARKER = "<!-- AUTO-GENERATED:DESIGN-CARD -->"

CATEGORY_META = {
    "printer_upgrades": (
        "Printer Upgrades & Calibration",
        "Bambu Lab P2S & AMS 2 Pro accessories, spool adapters, and tolerance test prints.",
    ),
    "functional": (
        "Functional & Hardware Mounts",
        "Practical household mounts, brackets, and structural multi-part assemblies.",
    ),
    "family_and_gifts": (
        "Family Sculptures, Weddings & Gifts",
        "Personalized family block-letter sculptures, wedding keepsakes, 3D portraits, ring holders, and name bracelets.",
    ),
    "toys_and_fidgets": (
        "Toys & Fidgets",
        "Articulated flexi animals and tactile multi-control fidget spinners.",
    ),
    "christmas": (
        "Christmas Collection",
        "Original multi-color holiday plaques, figurines, ornaments, and standees engineered for the P2S.",
    ),
    "halloween": (
        "Halloween Collection",
        "Seasonal sculpted pumpkins, haunted house, and ghost models (source geometry ready to slice for P2S).",
    ),
}

CATEGORY_ORDER = [
    "printer_upgrades",
    "functional",
    "family_and_gifts",
    "toys_and_fidgets",
    "christmas",
    "halloween",
]

# Notes for auto-generated design cards (used when a folder does not have a custom README)
DESIGN_NOTES = {
    "Pin_Fit_Check_4p6mm": (
        "Tolerance calibration gauge for checking 4.6 mm pin fit before printing larger multi-part assemblies."
    ),
    "Projector_Pole_Mount": (
        "Split-rail projector pole mount adapted to fit the 256 × 256 mm Bambu Lab P2S build plate "
        "(upper rails, lower rails, double-sided M4 splice plates, tray, pins, and retainers). "
        "See `P2S_Ready/PRINT-FIRST.txt` and `docs/SOURCE-AUDIT.md` before printing."
    ),
    "Family_Portraits": (
        "Multi-color 3D family portrait `.3mf` models (including a 4-color P2S-ready plate). "
        "Personal reference photography is intentionally excluded from this public repository."
    ),
    "Kevin_Brittany_Ring_Holder": (
        "180 mm end-table ring holder (standard and curved-taper Elegant revision) plus 300 mm heart ring-holder CAD sources. "
        "Verified P2S `.3mf` projects are in `P2S_Ready/`; editable OpenSCAD + STL files are in `Sources/`."
    ),
    "Articulated_Names_Bracelets": (
        "OpenSCAD and STL files for articulated name plates, wrist-link name bracelets, and joint clearance tests. "
        "Import into Bambu Studio and slice with your P2S profile."
    ),
    "Me_Brittany_Brynlee": (
        "Source `.3mf` geometry (originally saved with a Creality K2 Plus profile). "
        "Import geometry into Bambu Studio and re-slice with the Bambu Lab P2S 0.4 mm nozzle profile before printing."
    ),
    "Flexi_Animals": (
        "Articulated flexi animal collection (Cat, Dog, Dolphin, Panda, Snake) with 0.4 mm clearance tuning. "
        "Includes key P2S master `.3mf` plates (single-color 90%, 4-color 5-animal, 20-animal 50% batch, and full-size stable PETG batch) "
        "in `P2S_Ready/` plus all individual animal source `.3mf` models and `Build-Stable-Full-Size-Animals.ps1` in `Sources/` "
        "to regenerate any individual or material variant on demand."
    ),
    "Family_Pumpkins": (
        "Five family pumpkin `.3mf` variants (with base, tree supports, and reduced-support revisions). "
        "Originally saved with Ender-5 Max profiles — import geometry and re-slice for the Bambu Lab P2S before printing."
    ),
    "01_Sculpted_Pumpkin": (
        "High-detail sculpted Halloween pumpkin STL. Import into Bambu Studio and slice for your Bambu Lab P2S."
    ),
    "02_Haunted_House": (
        "High-detail sculpted Halloween haunted house STL (~55 MB). Import into Bambu Studio and slice for your Bambu Lab P2S."
    ),
    "03_Moonlight_Ghost": (
        "High-detail sculpted Halloween moonlight ghost STL. Import into Bambu Studio and slice for your Bambu Lab P2S."
    ),
}


def url_path(rel: str) -> str:
    return quote(rel, safe="/-_.~")


def fmt_color(name: str) -> str:
    return name.replace("_", " ")


def fmt_bytes(size: int) -> str:
    if size >= 1024 * 1024:
        return f"{size / (1024 * 1024):.2f} MB"
    if size >= 1024:
        return f"{size / 1024:.1f} KB"
    return f"{size} B"


def fmt_category_title(slug: str) -> str:
    if slug in CATEGORY_META:
        return CATEGORY_META[slug][0]
    return slug.replace("_", " ").replace("-", " ").title()


def fmt_category_desc(slug: str) -> str:
    if slug in CATEGORY_META:
        return CATEGORY_META[slug][1]
    return ""


def read_readme_heading(readme_path: Path) -> str | None:
    if not readme_path.is_file():
        return None
    for line in readme_path.read_text(encoding="utf-8", errors="ignore").splitlines():
        s = line.strip()
        if s.startswith("# "):
            return s[2:].strip()
    return None


def is_auto_generated_readme(readme_path: Path, in_manifest: bool) -> bool:
    if not readme_path.is_file():
        return True
    text = readme_path.read_text(encoding="utf-8", errors="ignore")
    if text.startswith(AUTO_CARD_MARKER):
        return True
    # Also recognize previously auto-generated Christmas cards
    if in_manifest and "[← Back to Christmas Collection](../README.md)" in text:
        return True
    return False


def find_best_preview(design_dir: Path) -> Path | None:
    # 1. Exact priority names at design root
    for name in ("Hero_Preview.png", "preview.png"):
        cand = design_dir / name
        if cand.is_file():
            return cand
    # 2. Any *_Preview.png at design root
    root_previews = sorted(design_dir.glob("*Preview*.png"))
    if root_previews:
        return root_previews[0]
    # 3. Previews/01_*.png or first png in Previews/
    prev_dir = design_dir / "Previews"
    if prev_dir.is_dir():
        prev_pngs = sorted(prev_dir.glob("*.png"))
        if prev_pngs:
            return prev_pngs[0]
    # 4. First Hero_Preview.png in any subfolder (e.g. Delong_Family_Block_Letters/01_.../Hero_Preview.png)
    sub_heroes = sorted(design_dir.rglob("Hero_Preview.png"))
    if sub_heroes:
        return sub_heroes[0]
    # 5. Any png inside design_dir
    all_pngs = sorted(design_dir.rglob("*.png"))
    return all_pngs[0] if all_pngs else None


def inspect_design_dir(design_dir: Path, meta: dict | None, in_manifest: bool) -> dict:
    all_files = sorted(
        p for p in design_dir.rglob("*")
        if p.is_file() and p.name != ".DS_Store"
    )
    f_3mf = [p for p in all_files if p.suffix.lower() == ".3mf"]
    f_stl = [p for p in all_files if p.suffix.lower() == ".stl"]
    f_gcode = [p for p in all_files if p.suffix.lower() == ".gcode"]
    f_cad = [p for p in all_files if p.suffix.lower() in {".scad", ".mm", ".py", ".ps1", ".step", ".stp"}]
    f_txt = [p for p in all_files if p.suffix.lower() == ".txt"]
    total_size = sum(p.stat().st_size for p in all_files)

    preview = find_best_preview(design_dir)
    readme_path = design_dir / "README.md"
    custom_readme = readme_path.is_file() and not is_auto_generated_readme(readme_path, in_manifest)

    title = None
    if meta and meta.get("title"):
        title = meta["title"]
    elif custom_readme:
        title = read_readme_heading(readme_path)
    if not title:
        title = design_dir.name.replace("_", " ").replace("-", " ")

    # Determine P2S readiness status
    has_p2s_dir = (design_dir / "P2S_Ready").is_dir()
    has_p2s_3mf = any("p2s" in p.name.lower() for p in f_3mf)
    if in_manifest or has_p2s_dir or has_p2s_3mf or design_dir.name == "Fidget_Spinners":
        status = "P2S Ready"
    else:
        status = "Source Geometry (Slice for P2S)"

    # Pick primary 3MF (prefer shallowest P2S-named or P2S_Ready 3MF first)
    primary_3mf = None
    p2s_3mfs = sorted(
        (p for p in f_3mf if "p2s" in str(p.relative_to(design_dir)).lower()),
        key=lambda p: (len(p.relative_to(design_dir).parts), p.name.lower()),
    )
    if p2s_3mfs:
        primary_3mf = p2s_3mfs[0]
    elif f_3mf:
        primary_3mf = sorted(f_3mf, key=lambda p: (len(p.relative_to(design_dir).parts), p.name.lower()))[0]

    return {
        "folder": design_dir.name,
        "path": design_dir,
        "title": title,
        "meta": meta or {},
        "in_manifest": in_manifest,
        "custom_readme": custom_readme,
        "status": status,
        "preview": preview,
        "files_3mf": f_3mf,
        "files_stl": f_stl,
        "files_gcode": f_gcode,
        "files_cad": f_cad,
        "files_txt": f_txt,
        "primary_3mf": primary_3mf,
        "total_files": len(all_files),
        "total_size": total_size,
    }


def load_category_designs(category_dir: Path) -> list[dict]:
    manifest_map: dict[str, dict] = {}
    ordered_names: list[str] = []

    manifest_path = category_dir / "manifest.json"
    if manifest_path.is_file():
        with manifest_path.open("r", encoding="utf-8") as f:
            for item in json.load(f):
                manifest_map[item["folder"]] = dict(item)
                ordered_names.append(item["folder"])

    for child in sorted(category_dir.iterdir()):
        if not child.is_dir() or child.name.startswith(".") or child.name.startswith("_"):
            continue
        if child.name not in manifest_map:
            ordered_names.append(child.name)

    results = []
    for name in ordered_names:
        design_dir = category_dir / name
        if not design_dir.is_dir():
            continue
        meta = manifest_map.get(name)
        in_manifest = name in manifest_map
        design_json = design_dir / "design.json"
        if not meta and design_json.is_file():
            with design_json.open("r", encoding="utf-8") as f:
                meta = json.load(f)
        results.append(inspect_design_dir(design_dir, meta, in_manifest))
    return results


def render_design_card(category_slug: str, info: dict) -> str:
    meta = info["meta"]
    title = info["title"]
    design_dir: Path = info["path"]
    cat_title = fmt_category_title(category_slug)

    lines = [
        AUTO_CARD_MARKER,
        f"# {title}",
        "",
        f"[← Back to {cat_title}](../README.md) · [Repository Home](../../../README.md)",
        "",
    ]

    if info["preview"]:
        rel_prev = info["preview"].relative_to(design_dir).as_posix()
        lines += [f"![{title} Preview]({url_path(rel_prev)})", ""]

    note = meta.get("notes") or DESIGN_NOTES.get(info["folder"])
    if note:
        lines += [note, ""]

    lines += [
        "## Overview",
        "",
        "| Property | Value |",
        "|---|---|",
        f"| **Status** | {info['status']} |",
    ]

    if meta.get("size_mm"):
        sx, sy, sz = meta["size_mm"]
        lines.append(f"| **Dimensions (W × D × H)** | `{sx:.1f} × {sy:.1f} × {sz:.1f} mm` |")
    if meta.get("layers") is not None:
        lines.append(f"| **Layers (`0.20 mm`)** | `{meta['layers']}` |")
    if meta.get("filament_g") is not None:
        lines.append(f"| **Est. Filament** | `~{meta['filament_g']:.1f} g` ({meta.get('material', 'PLA')}) |")
    if meta.get("est_min") is not None:
        lines.append(f"| **Est. Print Time** | `~{meta['est_min']} min` |")
    if meta.get("colors"):
        colors = [fmt_color(c) for c in meta["colors"]]
        lines.append(f"| **AMS Filament Colors ({len(colors)})** | {', '.join(colors)} |")
    if meta.get("supports"):
        lines.append(f"| **Supports** | {meta['supports']} |")
    if meta.get("vertices") is not None and meta.get("triangles") is not None:
        lines.append(f"| **Mesh Geometry** | `{meta['vertices']:,}` vertices / `{meta['triangles']:,}` triangles (watertight) |")

    lines.append(
        f"| **Files Included** | {len(info['files_3mf'])} `.3mf` · {len(info['files_stl'])} `.stl` · "
        f"{len(info['files_cad'])} CAD/script · {fmt_bytes(info['total_size'])} total |"
    )

    def add_file_section(heading: str, paths: list[Path]):
        if not paths:
            return
        lines.extend(["", f"### {heading}", ""])
        for p in paths:
            rel = p.relative_to(design_dir).as_posix()
            lines.append(f"- [`{rel}`]({url_path(rel)}) ({fmt_bytes(p.stat().st_size)})")

    lines.extend(["", "## Files"])
    add_file_section("3MF Projects (Bambu Studio)", info["files_3mf"])
    add_file_section("STL Meshes", info["files_stl"])
    add_file_section("CAD Sources & Scripts", info["files_cad"])
    add_file_section("Reference G-code", info["files_gcode"])
    add_file_section("Print Notes", info["files_txt"])

    lines += [
        "",
        "## Printing on Bambu Lab P2S",
        "",
        "1. Open the `.3mf` (or import `.stl`) in **Bambu Studio**.",
        "2. Select **Bambu Lab P2S 0.4 nozzle** and **Textured PEI Plate**.",
        "3. Verify filament/AMS assignments under the **Objects** tab, slice, and send to printer (see [Bambu Lab P2S Guide](../../../docs/BAMBU_P2S_GUIDE.md)).",
        "",
    ]
    return "\n".join(lines)


def fmt_file_summary(info: dict) -> str:
    parts = []
    if info["files_3mf"]:
        parts.append(f"{len(info['files_3mf'])} 3MF")
    if info["files_stl"]:
        parts.append(f"{len(info['files_stl'])} STL")
    if info["files_cad"]:
        parts.append(f"{len(info['files_cad'])} CAD")
    if info["files_gcode"]:
        parts.append(f"{len(info['files_gcode'])} G-code")
    return " · ".join(parts) or f"{info['total_files']} files"


def render_category_readme(slug: str, items: list[dict]) -> str:
    cat_title = fmt_category_title(slug)
    cat_desc = fmt_category_desc(slug)
    total_size = sum(i["total_size"] for i in items)
    total_3mf = sum(len(i["files_3mf"]) for i in items)
    total_stl = sum(len(i["files_stl"]) for i in items)

    lines = [
        f"# {cat_title} — Bambu Lab P2S",
        "",
        "[← Back to Repository Home](../../README.md) · [Bambu Lab P2S Guide](../../docs/BAMBU_P2S_GUIDE.md)",
        "",
    ]
    if cat_desc:
        lines += [cat_desc, ""]

    lines += [
        f"**{len(items)} design(s)** · {total_3mf} `.3mf` · {total_stl} `.stl` · `{fmt_bytes(total_size)}` total",
        "",
        "## Designs",
        "",
        "| Preview | Design | Status | Files | Size | Quick Links |",
        "|---|---|---|---|---|---|",
    ]

    for info in items:
        folder = info["folder"]
        title = info["title"]
        if info["preview"]:
            rel_prev = info["preview"].relative_to(info["path"].parent).as_posix()
            thumb = f'<a href="{url_path(folder + "/README.md")}"><img src="{url_path(rel_prev)}" width="140" alt="{title}"></a>'
        else:
            thumb = "*(no preview)*"

        links = [f"[README]({url_path(folder + '/README.md')})"]
        if info["primary_3mf"]:
            rel_3mf = info["primary_3mf"].relative_to(info["path"].parent).as_posix()
            links.append(f"[3MF]({url_path(rel_3mf)})")
        elif info["files_stl"]:
            rel_stl = info["files_stl"][0].relative_to(info["path"].parent).as_posix()
            links.append(f"[STL]({url_path(rel_stl)})")

        lines.append(
            f"| {thumb} | [**{title}**]({url_path(folder + '/README.md')})<br>`{folder}` "
            f"| {info['status']} | {fmt_file_summary(info)} | `{fmt_bytes(info['total_size'])}` | {' · '.join(links)} |"
        )

    lines.append("")
    return "\n".join(lines)


def render_root_catalog_section(categories: list[tuple[str, list[dict]]]) -> str:
    total_designs = sum(len(items) for _, items in categories)
    total_3mf = sum(len(i["files_3mf"]) for _, items in categories for i in items)
    total_stl = sum(len(i["files_stl"]) for _, items in categories for i in items)
    total_size = sum(i["total_size"] for _, items in categories for i in items)

    lines = [
        f"Tracking **{total_designs} designs** across **{len(categories)} collections** "
        f"({total_3mf} `.3mf` projects · {total_stl} `.stl` meshes · `{fmt_bytes(total_size)}` total).",
        "",
        "### Collections Jump List",
        "",
        "| Collection | Designs | Contents | Size |",
        "|---|---|---|---|",
    ]

    for slug, items in categories:
        cat_title = fmt_category_title(slug)
        c_size = sum(i["total_size"] for i in items)
        c_3mf = sum(len(i["files_3mf"]) for i in items)
        c_stl = sum(len(i["files_stl"]) for i in items)
        anchor = "".join(ch if (ch.isalnum() or ch in " -") else "" for ch in cat_title.lower()).replace(" ", "-")
        lines.append(
            f"| [**{cat_title}**](designs/{slug}/README.md) ([jump](#{anchor})) "
            f"| {len(items)} | {c_3mf} `.3mf` · {c_stl} `.stl` | `{fmt_bytes(c_size)}` |"
        )

    lines.append("")

    for slug, items in categories:
        cat_title = fmt_category_title(slug)
        cat_desc = fmt_category_desc(slug)
        lines.extend([
            f"### {cat_title}",
            "",
        ])
        if cat_desc:
            lines.extend([f"{cat_desc} — [Open Collection Folder](designs/{slug}/README.md)", ""])

        lines.extend([
            "| Preview | Design | Status | Files | Size | Quick Links |",
            "|---|---|---|---|---|---|",
        ])

        for info in items:
            folder = info["folder"]
            rel_base = f"designs/{slug}/{folder}"
            title = info["title"]
            if info["preview"]:
                rel_prev = info["preview"].relative_to(REPO_ROOT).as_posix()
                thumb = f'<a href="{url_path(rel_base + "/README.md")}"><img src="{url_path(rel_prev)}" width="125" alt="{title}"></a>'
            else:
                thumb = "—"

            links = [f"[Details]({url_path(rel_base + '/README.md')})"]
            if info["primary_3mf"]:
                rel_3mf = info["primary_3mf"].relative_to(REPO_ROOT).as_posix()
                links.append(f"[3MF]({url_path(rel_3mf)})")
            elif info["files_stl"]:
                rel_stl = info["files_stl"][0].relative_to(REPO_ROOT).as_posix()
                links.append(f"[STL]({url_path(rel_stl)})")

            lines.append(
                f"| {thumb} | [**{title}**]({url_path(rel_base + '/README.md')}) "
                f"| {info['status']} | {fmt_file_summary(info)} | `{fmt_bytes(info['total_size'])}` | {' · '.join(links)} |"
            )
        lines.append("")

    return "\n".join(lines).rstrip()


def main() -> int:
    if not DESIGNS_DIR.is_dir():
        print(f"ERROR: Missing designs directory: {DESIGNS_DIR}", file=sys.stderr)
        return 1

    all_cat_dirs = [
        p for p in sorted(DESIGNS_DIR.iterdir())
        if p.is_dir() and not p.name.startswith(".") and not p.name.startswith("_")
    ]
    order_rank = {name: idx for idx, name in enumerate(CATEGORY_ORDER)}
    all_cat_dirs.sort(key=lambda p: (order_rank.get(p.name, 999), p.name))

    categories: list[tuple[str, list[dict]]] = []
    auto_written = 0
    custom_kept = 0

    for cat_dir in all_cat_dirs:
        items = load_category_designs(cat_dir)
        if not items:
            continue

        for info in items:
            readme_path = info["path"] / "README.md"
            if info["custom_readme"]:
                custom_kept += 1
            else:
                card_md = render_design_card(cat_dir.name, info)
                readme_path.write_text(card_md, encoding="utf-8")
                auto_written += 1

        cat_readme = render_category_readme(cat_dir.name, items)
        (cat_dir / "README.md").write_text(cat_readme, encoding="utf-8")
        categories.append((cat_dir.name, items))

    root_readme_path = REPO_ROOT / "README.md"
    if root_readme_path.is_file():
        content = root_readme_path.read_text(encoding="utf-8")
        if CATALOG_START in content and CATALOG_END in content:
            before, rest = content.split(CATALOG_START, 1)
            _, after = rest.split(CATALOG_END, 1)
            catalog_md = render_root_catalog_section(categories)
            updated = f"{before}{CATALOG_START}\n{catalog_md}\n{CATALOG_END}{after}"
            root_readme_path.write_text(updated, encoding="utf-8")
        else:
            print("WARNING: Root README.md missing CATALOG markers.", file=sys.stderr)

    print(
        f"Catalog updated: {len(categories)} collections, "
        f"{sum(len(i) for _, i in categories)} designs "
        f"({custom_kept} custom READMEs preserved, {auto_written} auto-generated cards written)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
