#!/usr/bin/env python3
"""
Catalog builder & validator for the Bambu Lab P2S 3D Printing repository.

Scans every category under designs/<category>/ (ignoring _template), reads
either a category-level manifest.json or per-design design.json files, validates
that referenced assets exist, and regenerates:
  - designs/<category>/<design>/README.md   (per-design print cards)
  - designs/<category>/README.md            (category gallery & table)
  - README.md                               (root catalog between marker comments)

Zero external dependencies — standard Python 3 only.
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DESIGNS_DIR = REPO_ROOT / "designs"

CATALOG_START = "<!-- CATALOG:START -->"
CATALOG_END = "<!-- CATALOG:END -->"


def fmt_color(name: str) -> str:
    return name.replace("_", " ")


def fmt_size_bytes(path: Path) -> str:
    size = path.stat().st_size
    if size >= 1024 * 1024:
        return f"{size / (1024 * 1024):.2f} MB"
    if size >= 1024:
        return f"{size / 1024:.1f} KB"
    return f"{size} B"


def fmt_category_title(slug: str) -> str:
    return slug.replace("_", " ").replace("-", " ").title()


def load_category_designs(category_dir: Path) -> list[dict]:
    """Load designs from category manifest.json plus any standalone design.json folders."""
    entries_by_folder: dict[str, dict] = {}
    ordered_folders: list[str] = []

    manifest_path = category_dir / "manifest.json"
    if manifest_path.is_file():
        with manifest_path.open("r", encoding="utf-8") as f:
            manifest = json.load(f)
        for item in manifest:
            folder = item["folder"]
            entries_by_folder[folder] = dict(item)
            ordered_folders.append(folder)

    for child in sorted(category_dir.iterdir()):
        if not child.is_dir() or child.name.startswith(".") or child.name.startswith("_"):
            continue
        design_json = child / "design.json"
        if design_json.is_file() and child.name not in entries_by_folder:
            with design_json.open("r", encoding="utf-8") as f:
                item = json.load(f)
            item.setdefault("folder", child.name)
            entries_by_folder[child.name] = item
            ordered_folders.append(child.name)

    return [entries_by_folder[f] for f in ordered_folders]


def find_design_files(design_dir: Path, stem: str | None) -> dict[str, Path | None]:
    def pick(ext: str) -> Path | None:
        if stem:
            candidate = design_dir / f"{stem}{ext}"
            if candidate.is_file():
                return candidate
        matches = sorted(design_dir.glob(f"*{ext}"))
        return matches[0] if matches else None

    preview = design_dir / "preview.png"
    if not preview.is_file():
        imgs = sorted(
            p for p in design_dir.iterdir()
            if p.is_file() and p.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}
        )
        preview = imgs[0] if imgs else None

    return {
        "3mf": pick(".3mf"),
        "gcode": pick(".gcode"),
        "stl": pick(".stl"),
        "step": pick(".step") or pick(".stp"),
        "preview": preview,
    }


def render_design_readme(category_slug: str, item: dict, files: dict[str, Path | None]) -> str:
    title = item.get("title", item["folder"].replace("_", " "))
    size_mm = item.get("size_mm")
    dim_str = f"`{size_mm[0]:.1f} × {size_mm[1]:.1f} × {size_mm[2]:.1f} mm`" if size_mm else "TBD"
    layers = item.get("layers")
    filament_g = item.get("filament_g")
    est_min = item.get("est_min")
    colors = [fmt_color(c) for c in item.get("colors", [])]
    supports = item.get("supports", "None")
    material = item.get("material", "PLA")
    nozzle = item.get("nozzle_mm", 0.4)
    layer_h = item.get("layer_height_mm", 0.20)
    verts = item.get("vertices")
    tris = item.get("triangles")
    notes = item.get("notes")

    lines = [
        f"# {title}",
        "",
        f"[← Back to {fmt_category_title(category_slug)} Collection](../README.md) · [Repository Home](../../../README.md)",
        "",
    ]
    if files["preview"]:
        lines += [f"![{title} Preview]({files['preview'].name})", ""]

    lines += [
        "## Print Specifications",
        "",
        "| Property | Value |",
        "|---|---|",
        f"| **Dimensions (W × D × H)** | {dim_str} |",
        f"| **Target Printer** | Bambu Lab P2S (`{nozzle:.1f} mm` nozzle, `{layer_h:.2f} mm` layer height) |",
        f"| **Material** | {material} |",
    ]
    if layers is not None:
        lines.append(f"| **Layers** | `{layers}` |")
    if filament_g is not None:
        lines.append(f"| **Est. Filament** | `~{filament_g:.1f} g` |")
    if est_min is not None:
        lines.append(f"| **Est. Print Time** | `~{est_min} min` |")
    if colors:
        lines.append(f"| **AMS Filament Colors ({len(colors)})** | {', '.join(colors)} |")
    lines.append(f"| **Supports** | {supports} |")
    if verts is not None and tris is not None:
        lines.append(f"| **Mesh Geometry** | `{verts:,}` vertices / `{tris:,}` triangles (watertight manifold) |")

    lines += ["", "## Files", ""]
    if files["3mf"]:
        lines.append(f"- [`{files['3mf'].name}`]({files['3mf'].name}) ({fmt_size_bytes(files['3mf'])}) — Multi-part / multi-color 3MF project for Bambu Studio")
    if files["gcode"]:
        lines.append(f"- [`{files['gcode'].name}`]({files['gcode'].name}) ({fmt_size_bytes(files['gcode'])}) — Reference pre-sliced Bambu Lab P2S G-code")
    if files["stl"]:
        lines.append(f"- [`{files['stl'].name}`]({files['stl'].name}) ({fmt_size_bytes(files['stl'])}) — STL mesh")
    if files["step"]:
        lines.append(f"- [`{files['step'].name}`]({files['step'].name}) ({fmt_size_bytes(files['step'])}) — STEP CAD source")
    if files["preview"]:
        lines.append(f"- [`{files['preview'].name}`]({files['preview'].name}) ({fmt_size_bytes(files['preview'])}) — 3D color & build-plate preview")

    lines += [
        "",
        "## Quick Print Notes",
        "",
        "1. Open the `.3mf` file in **Bambu Studio** (choose **Yes** if asked to load as a single multi-part object).",
        "2. Select **Bambu Lab P2S 0.4 nozzle** and **Textured PEI Plate**.",
        "3. Map your AMS slots under the **Objects** tab and slice before sending to the printer (see the [Bambu Lab P2S Guide](../../../docs/BAMBU_P2S_GUIDE.md)).",
    ]
    if notes:
        lines += ["", f"> **Note:** {notes}"]

    lines.append("")
    return "\n".join(lines)


def render_category_readme(category_slug: str, rows: list[tuple[dict, dict[str, Path | None]]]) -> str:
    cat_title = fmt_category_title(category_slug)
    total_g = sum(item.get("filament_g", 0.0) for item, _ in rows)
    total_min = sum(item.get("est_min", 0) for item, _ in rows)

    lines = [
        f"# {cat_title} Collection — Bambu Lab P2S",
        "",
        "[← Back to Repository Home](../../README.md) · [Bambu Lab P2S Guide](../../docs/BAMBU_P2S_GUIDE.md)",
        "",
        f"**{len(rows)} designs** · Total estimated filament: `~{total_g:.1f} g` PLA · Total estimated print time: `~{total_min} min` ({total_min / 60:.1f} hr)",
        "",
        "## Designs Overview",
        "",
        "| Preview | Design | Dimensions (mm) | Est. PLA | Est. Time | AMS Colors | Supports | Files |",
        "|---|---|---|---|---|---|---|---|",
    ]

    for item, files in rows:
        folder = item["folder"]
        title = item.get("title", folder.replace("_", " "))
        size_mm = item.get("size_mm")
        dim_str = f"`{size_mm[0]:.1f} × {size_mm[1]:.1f} × {size_mm[2]:.1f}`" if size_mm else "—"
        fil_str = f"~{item['filament_g']:.1f} g" if "filament_g" in item else "—"
        time_str = f"~{item['est_min']} min" if "est_min" in item else "—"
        colors = ", ".join(fmt_color(c) for c in item.get("colors", [])) or "—"
        supports = item.get("supports", "None")

        thumb = (
            f'<a href="{folder}/README.md"><img src="{folder}/{files["preview"].name}" width="140" alt="{title}"></a>'
            if files["preview"]
            else "—"
        )
        file_links = []
        if files["3mf"]:
            file_links.append(f"[3MF]({folder}/{files['3mf'].name})")
        if files["gcode"]:
            file_links.append(f"[G-code]({folder}/{files['gcode'].name})")
        if files["stl"]:
            file_links.append(f"[STL]({folder}/{files['stl'].name})")
        file_links.append(f"[Card]({folder}/README.md)")

        lines.append(
            f"| {thumb} | [**{title}**]({folder}/README.md)<br>`{folder}` | {dim_str} | {fil_str} | {time_str} | {colors} | {supports} | {' · '.join(file_links)} |"
        )

    lines.append("")
    return "\n".join(lines)


def render_root_catalog_section(categories: list[tuple[str, list[tuple[dict, dict[str, Path | None]]]]]) -> str:
    total_designs = sum(len(rows) for _, rows in categories)
    total_g = sum(item.get("filament_g", 0.0) for _, rows in categories for item, _ in rows)
    total_min = sum(item.get("est_min", 0) for _, rows in categories for item, _ in rows)

    lines = [
        f"Currently tracking **{total_designs} print-ready designs** across **{len(categories)} collection(s)** (`~{total_g:.1f} g` total PLA, `~{total_min / 60:.1f} hr` combined print time).",
        "",
    ]

    for slug, rows in categories:
        cat_title = fmt_category_title(slug)
        lines += [
            f"### {cat_title} ([View Collection](designs/{slug}/README.md))",
            "",
            "| Preview | Design | Size (mm) | Est. PLA | Time | Colors | Quick Links |",
            "|---|---|---|---|---|---|---|",
        ]
        for item, files in rows:
            folder = item["folder"]
            rel_base = f"designs/{slug}/{folder}"
            title = item.get("title", folder.replace("_", " "))
            size_mm = item.get("size_mm")
            dim_str = f"`{size_mm[0]:.1f} × {size_mm[1]:.1f} × {size_mm[2]:.1f}`" if size_mm else "—"
            fil_str = f"~{item['filament_g']:.1f} g" if "filament_g" in item else "—"
            time_str = f"~{item['est_min']} min" if "est_min" in item else "—"
            colors = item.get("colors", [])
            color_str = f"{len(colors)} colors: " + ", ".join(fmt_color(c) for c in colors) if colors else "—"

            thumb = (
                f'<a href="{rel_base}/README.md"><img src="{rel_base}/{files["preview"].name}" width="130" alt="{title}"></a>'
                if files["preview"]
                else "—"
            )
            links = [f"[Details]({rel_base}/README.md)"]
            if files["3mf"]:
                links.append(f"[3MF]({rel_base}/{files['3mf'].name})")
            if files["gcode"]:
                links.append(f"[G-code]({rel_base}/{files['gcode'].name})")

            lines.append(
                f"| {thumb} | [**{title}**]({rel_base}/README.md) | {dim_str} | {fil_str} | {time_str} | {color_str} | {' · '.join(links)} |"
            )
        lines.append("")

    return "\n".join(lines).rstrip()


def main() -> int:
    if not DESIGNS_DIR.is_dir():
        print(f"ERROR: Missing designs directory: {DESIGNS_DIR}", file=sys.stderr)
        return 1

    categories: list[tuple[str, list[tuple[dict, dict[str, Path | None]]]]] = []
    warnings: list[str] = []

    for cat_dir in sorted(DESIGNS_DIR.iterdir()):
        if not cat_dir.is_dir() or cat_dir.name.startswith(".") or cat_dir.name.startswith("_"):
            continue

        designs = load_category_designs(cat_dir)
        rows: list[tuple[dict, dict[str, Path | None]]] = []

        for item in designs:
            design_dir = cat_dir / item["folder"]
            if not design_dir.is_dir():
                warnings.append(f"Missing folder listed in metadata: {design_dir.relative_to(REPO_ROOT)}")
                continue
            files = find_design_files(design_dir, item.get("stem"))
            if not files["3mf"] and not files["stl"]:
                warnings.append(f"No .3mf or .stl found in {design_dir.relative_to(REPO_ROOT)}")

            design_readme = render_design_readme(cat_dir.name, item, files)
            (design_dir / "README.md").write_text(design_readme, encoding="utf-8")
            rows.append((item, files))

        if rows:
            cat_readme = render_category_readme(cat_dir.name, rows)
            (cat_dir / "README.md").write_text(cat_readme, encoding="utf-8")
            categories.append((cat_dir.name, rows))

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
            warnings.append("Root README.md does not contain CATALOG:START / CATALOG:END markers.")

    for w in warnings:
        print(f"WARNING: {w}", file=sys.stderr)

    print(
        f"Catalog updated: {len(categories)} collection(s), "
        f"{sum(len(r) for _, r in categories)} design(s)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
