#!/usr/bin/env python3
"""
Core 3D mesh, 3MF (Core 1.2.3 multi-part/multi-color), Bambu Lab P2S G-code slicer,
and software 3D preview renderer — 100% pure Python stdlib.
"""

import math
import os
import struct
import zipfile
import zlib
from collections import defaultdict
from xml.sax.saxutils import escape as xml_escape

# ---------------------------------------------------------------------------
# Bambu Lab P2S Machine Constants
# ---------------------------------------------------------------------------
P2S_BED_X = 256.0
P2S_BED_Y = 256.0
P2S_BED_Z = 256.0
P2S_NOZZLE_MM = 0.40
P2S_LAYER_HEIGHT = 0.20
P2S_LINE_WIDTH = 0.42
P2S_FILAMENT_DIA = 1.75
P2S_NOZZLE_TEMP = 220
P2S_BED_TEMP = 55

# Festive AMS Filament Palette (name -> #RRGGBB)
PALETTE = {
    "Festive_Red": "#C81E25",
    "Pine_Green": "#1D6F42",
    "Snow_White": "#F4F6F9",
    "Metallic_Gold": "#D4AF37",
    "Warm_Brown": "#7A4826",
    "Coal_Black": "#24272D",
    "Warm_Peach": "#F2C2A0",
    "Ice_Blue": "#5BA8D6",
    "Carrot_Orange": "#E86A17",
    "Silver_Frost": "#C4CCD4",
}


def hex_to_rgb(hex_color):
    h = hex_color.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


# ---------------------------------------------------------------------------
# Vector Math Helpers
# ---------------------------------------------------------------------------
def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_len(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def v_norm(a):
    l = v_len(a)
    if l < 1e-12:
        return (0.0, 0.0, 1.0)
    return (a[0] / l, a[1] / l, a[2] / l)


# ---------------------------------------------------------------------------
# Mesh Data Structure
# ---------------------------------------------------------------------------
class Mesh:
    """Watertight indexed triangle mesh in millimeters."""

    def __init__(self, name="part", color_name="Snow_White"):
        self.name = name
        self.color_name = color_name
        self.vertices = []   # list of (x, y, z)
        self.triangles = []  # list of (i0, i1, i2)

    def copy(self, name=None, color_name=None):
        m = Mesh(name or self.name, color_name or self.color_name)
        m.vertices = list(self.vertices)
        m.triangles = list(self.triangles)
        return m

    def add_vertex(self, x, y, z):
        idx = len(self.vertices)
        self.vertices.append((float(x), float(y), float(z)))
        return idx

    def add_tri(self, i0, i1, i2):
        if i0 != i1 and i1 != i2 and i2 != i0:
            self.triangles.append((i0, i1, i2))

    def merge(self, other):
        offset = len(self.vertices)
        self.vertices.extend(other.vertices)
        for a, b, c in other.triangles:
            self.triangles.append((a + offset, b + offset, c + offset))
        return self

    def translate(self, dx, dy, dz):
        self.vertices = [(x + dx, y + dy, z + dz) for x, y, z in self.vertices]
        return self

    def scale(self, sx, sy=None, sz=None):
        if sy is None:
            sy = sx
        if sz is None:
            sz = sx
        self.vertices = [(x * sx, y * sy, z * sz) for x, y, z in self.vertices]
        if sx * sy * sz < 0:
            self.flip_normals()
        return self

    def rotate_x(self, deg):
        r = math.radians(deg)
        c, s = math.cos(r), math.sin(r)
        self.vertices = [(x, y * c - z * s, y * s + z * c) for x, y, z in self.vertices]
        return self

    def rotate_y(self, deg):
        r = math.radians(deg)
        c, s = math.cos(r), math.sin(r)
        self.vertices = [(x * c + z * s, y, -x * s + z * c) for x, y, z in self.vertices]
        return self

    def rotate_z(self, deg):
        r = math.radians(deg)
        c, s = math.cos(r), math.sin(r)
        self.vertices = [(x * c - y * s, x * s + y * c, z) for x, y, z in self.vertices]
        return self

    def flip_normals(self):
        self.triangles = [(a, c, b) for a, b, c in self.triangles]
        return self

    def bbox(self):
        if not self.vertices:
            return (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        xs = [v[0] for v in self.vertices]
        ys = [v[1] for v in self.vertices]
        zs = [v[2] for v in self.vertices]
        return (min(xs), min(ys), min(zs), max(xs), max(ys), max(zs))

    def signed_volume(self):
        vol = 0.0
        verts = self.vertices
        for a, b, c in self.triangles:
            v0, v1, v2 = verts[a], verts[b], verts[c]
            vol += v_dot(v0, v_cross(v1, v2)) / 6.0
        return vol

    def ensure_outward(self):
        if self.signed_volume() < 0:
            self.flip_normals()
        return self

    def weld_vertices(self, tol=1e-5):
        inv = 1.0 / tol
        vmap = {}
        new_verts = []
        remap = []
        for x, y, z in self.vertices:
            key = (round(x * inv), round(y * inv), round(z * inv))
            idx = vmap.get(key)
            if idx is None:
                idx = len(new_verts)
                vmap[key] = idx
                new_verts.append((x, y, z))
            remap.append(idx)
        new_tris = []
        for a, b, c in self.triangles:
            na, nb, nc = remap[a], remap[b], remap[c]
            if na != nb and nb != nc and nc != na:
                new_tris.append((na, nb, nc))
        self.vertices = new_verts
        self.triangles = new_tris
        return self

    def audit(self):
        """Verify mesh integrity: watertightness, manifoldness, positive volume."""
        edge_counts = defaultdict(int)
        dir_edges = defaultdict(int)
        degenerate = 0
        nan_verts = 0
        for x, y, z in self.vertices:
            if not (math.isfinite(x) and math.isfinite(y) and math.isfinite(z)):
                nan_verts += 1
        verts = self.vertices
        for a, b, c in self.triangles:
            v0, v1, v2 = verts[a], verts[b], verts[c]
            area2 = v_len(v_cross(v_sub(v1, v0), v_sub(v2, v0)))
            if area2 < 1e-10:
                degenerate += 1
            for u, v in ((a, b), (b, c), (c, a)):
                key = (u, v) if u < v else (v, u)
                edge_counts[key] += 1
                dir_edges[(u, v)] += 1

        boundary_edges = sum(1 for cnt in edge_counts.values() if cnt == 1)
        non_manifold_edges = sum(1 for cnt in edge_counts.values() if cnt > 2)
        mismatched_winding = sum(
            1 for (u, v), cnt in dir_edges.items() if cnt > 1 or dir_edges.get((v, u), 0) != 1
        )
        vol = self.signed_volume()
        return {
            "name": self.name,
            "vertices": len(self.vertices),
            "triangles": len(self.triangles),
            "volume_mm3": vol,
            "boundary_edges": boundary_edges,
            "non_manifold_edges": non_manifold_edges,
            "mismatched_winding": mismatched_winding,
            "degenerate": degenerate,
            "nan_verts": nan_verts,
            "watertight": (
                boundary_edges == 0
                and non_manifold_edges == 0
                and mismatched_winding == 0
                and nan_verts == 0
                and vol > 0
            ),
        }


# ---------------------------------------------------------------------------
# 2D Polygon Triangulation (Ear-Clipping with Hole Support)
# ---------------------------------------------------------------------------
def poly_area_2d(pts):
    area = 0.0
    n = len(pts)
    for i in range(n):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % n]
        area += x1 * y2 - x2 * y1
    return 0.5 * area


def ensure_ccw(pts):
    return list(pts) if poly_area_2d(pts) >= 0 else list(reversed(pts))


def ensure_cw(pts):
    return list(pts) if poly_area_2d(pts) <= 0 else list(reversed(pts))


def _cross2(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def _point_in_tri(p, a, b, c):
    c1 = _cross2(a, b, p)
    c2 = _cross2(b, c, p)
    c3 = _cross2(c, a, p)
    return c1 >= -1e-9 and c2 >= -1e-9 and c3 >= -1e-9


def _merge_hole(outer, hole):
    """Bridge a CW hole polygon into a CCW outer polygon using a visible bridge."""
    # Find rightmost vertex of hole
    h_idx = max(range(len(hole)), key=lambda i: (hole[i][0], -hole[i][1]))
    M = hole[h_idx]

    # Ray cast +X from M against edges of outer
    best_x = float("inf")
    best_edge = -1
    n = len(outer)
    for i in range(n):
        a = outer[i]
        b = outer[(i + 1) % n]
        if (a[1] > M[1]) != (b[1] > M[1]):
            t = (M[1] - a[1]) / (b[1] - a[1])
            ix = a[0] + t * (b[0] - a[0])
            if ix >= M[0] - 1e-9 and ix < best_x:
                best_x = ix
                best_edge = i
        elif abs(a[1] - M[1]) < 1e-9 and a[0] >= M[0] - 1e-9 and a[0] < best_x:
            best_x = a[0]
            best_edge = i

    if best_edge == -1:
        # Fallback: nearest outer vertex
        v_idx = min(range(n), key=lambda i: (outer[i][0] - M[0]) ** 2 + (outer[i][1] - M[1]) ** 2)
    else:
        a = outer[best_edge]
        b = outer[(best_edge + 1) % n]
        cand_idx = best_edge if a[0] >= b[0] else (best_edge + 1) % n
        I = (best_x, M[1])
        P = outer[cand_idx]
        # Check reflex vertices inside triangle (M, I, P)
        v_idx = cand_idx
        best_angle = float("inf")
        for i in range(n):
            if i == cand_idx:
                continue
            R = outer[i]
            # Check if R is inside triangle (M, I, P)
            area_mip = _cross2(M, I, P)
            if abs(area_mip) > 1e-9:
                tri = (M, I, P) if area_mip > 0 else (M, P, I)
                if _point_in_tri(R, tri[0], tri[1], tri[2]):
                    ang = abs(math.atan2(R[1] - M[1], R[0] - M[0]))
                    dist = (R[0] - M[0]) ** 2 + (R[1] - M[1]) ** 2
                    if ang < best_angle - 1e-9 or (abs(ang - best_angle) < 1e-9 and dist < (outer[v_idx][0] - M[0]) ** 2 + (outer[v_idx][1] - M[1]) ** 2):
                        best_angle = ang
                        v_idx = i

    # Splice hole into outer
    hole_rot = hole[h_idx:] + hole[:h_idx]
    merged = outer[: v_idx + 1] + hole_rot + [hole_rot[0], outer[v_idx]] + outer[v_idx + 1 :]
    return merged


def triangulate_polygon(outer_pts, holes=None):
    """Triangulate a 2D polygon (with optional holes). Returns (verts_2d, tris)."""
    outer = ensure_ccw(outer_pts)
    if holes:
        cw_holes = [ensure_cw(h) for h in holes]
        # Sort holes by rightmost X descending so bridging doesn't cross earlier holes
        cw_holes.sort(key=lambda h: max(p[0] for p in h), reverse=True)
        for h in cw_holes:
            outer = _merge_hole(outer, h)

    pts = outer
    n = len(pts)
    indices = list(range(n))
    tris = []
    guard = 0
    max_iters = n * n * 2 + 200

    while len(indices) > 3 and guard < max_iters:
        guard += 1
        ear_found = False
        m = len(indices)
        for i in range(m):
            ia = indices[(i - 1) % m]
            ib = indices[i]
            ic = indices[(i + 1) % m]
            a, b, c = pts[ia], pts[ib], pts[ic]
            if _cross2(a, b, c) <= 1e-10:
                continue
            # Ensure no other polygon vertex lies strictly inside (a, b, c)
            inside = False
            for j in range(m):
                id_ = indices[j]
                if id_ in (ia, ib, ic):
                    continue
                p = pts[id_]
                if (p[0] == a[0] and p[1] == a[1]) or (p[0] == b[0] and p[1] == b[1]) or (p[0] == c[0] and p[1] == c[1]):
                    continue
                if _point_in_tri(p, a, b, c):
                    inside = True
                    break
            if not inside:
                tris.append((ia, ib, ic))
                del indices[i]
                ear_found = True
                break
        if not ear_found:
            # Remove collinear / zero-area vertex
            removed = False
            for i in range(m):
                ia = indices[(i - 1) % m]
                ib = indices[i]
                ic = indices[(i + 1) % m]
                if abs(_cross2(pts[ia], pts[ib], pts[ic])) <= 1e-8:
                    del indices[i]
                    removed = True
                    break
            if not removed:
                # Fallback: pick largest positive cross ear
                best_i = max(
                    range(m),
                    key=lambda i: _cross2(pts[indices[(i - 1) % m]], pts[indices[i]], pts[indices[(i + 1) % m]]),
                )
                tris.append((indices[(best_i - 1) % m], indices[best_i], indices[(best_i + 1) % m]))
                del indices[best_i]

    if len(indices) == 3:
        ia, ib, ic = indices
        if _cross2(pts[ia], pts[ib], pts[ic]) > 1e-10:
            tris.append((ia, ib, ic))
    return pts, tris


def offset_polygon_2d(pts, dist):
    """Simple miter offset of a CCW 2D polygon (negative = inset, positive = outset)."""
    n = len(pts)
    out = []
    for i in range(n):
        p_prev = pts[(i - 1) % n]
        p_curr = pts[i]
        p_next = pts[(i + 1) % n]
        e1 = (p_curr[0] - p_prev[0], p_curr[1] - p_prev[1])
        e2 = (p_next[0] - p_curr[0], p_next[1] - p_curr[1])
        l1 = math.hypot(e1[0], e1[1]) or 1.0
        l2 = math.hypot(e2[0], e2[1]) or 1.0
        # Outward normals for CCW polygon
        n1 = (e1[1] / l1, -e1[0] / l1)
        n2 = (e2[1] / l2, -e2[0] / l2)
        bx = n1[0] + n2[0]
        by = n1[1] + n2[1]
        bl = math.hypot(bx, by)
        if bl < 1e-6:
            out.append((p_curr[0] + n1[0] * dist, p_curr[1] + n1[1] * dist))
        else:
            bx /= bl
            by /= bl
            denom = bx * n1[0] + by * n1[1]
            scale = dist / max(denom, 0.35)
            out.append((p_curr[0] + bx * scale, p_curr[1] + by * scale))
    return out


# ---------------------------------------------------------------------------
# Watertight 3D Primitive Builders
# ---------------------------------------------------------------------------
def make_extrusion(outer_pts, z0, z1, holes=None, bevel_top=0.0, bevel_bottom=0.0, name="extrusion", color_name="Snow_White"):
    """Create a watertight extruded solid from a 2D polygon (with optional holes & bevels)."""
    m = Mesh(name, color_name)
    outer = ensure_ccw(outer_pts)
    cw_holes = [ensure_cw(h) for h in holes] if holes else []

    if (bevel_top > 0 or bevel_bottom > 0) and not cw_holes:
        # Multi-ring beveled extrusion (only for hole-free polygons for clean miter safety)
        rings = []
        if bevel_bottom > 0:
            rings.append((z0, offset_polygon_2d(outer, -bevel_bottom)))
            rings.append((z0 + bevel_bottom, outer))
        else:
            rings.append((z0, outer))
        if bevel_top > 0:
            rings.append((z1 - bevel_top, outer))
            rings.append((z1, offset_polygon_2d(outer, -bevel_top)))
        else:
            rings.append((z1, outer))

        n = len(outer)
        ring_v = []
        for z, rpts in rings:
            ring_v.append([m.add_vertex(x, y, z) for x, y in rpts])

        # Side quads
        for r in range(len(rings) - 1):
            r0 = ring_v[r]
            r1 = ring_v[r + 1]
            for i in range(n):
                j = (i + 1) % n
                m.add_tri(r0[i], r0[j], r1[j])
                m.add_tri(r0[i], r1[j], r1[i])

        # Bottom cap (reversed winding)
        _, b_tris = triangulate_polygon(rings[0][1])
        r0 = ring_v[0]
        for a, b, c in b_tris:
            m.add_tri(r0[a], r0[c], r0[b])

        # Top cap (CCW winding)
        _, t_tris = triangulate_polygon(rings[-1][1])
        rt = ring_v[-1]
        for a, b, c in t_tris:
            m.add_tri(rt[a], rt[b], rt[c])
        return m.ensure_outward()

    # Standard extrusion supporting arbitrary holes cleanly
    # Build vertices per contour loop to guarantee clean side walls, then map cap triangles by vertex coords
    cap_pts, cap_tris = triangulate_polygon(outer, cw_holes)
    # Deduplicate cap_pts to build exact bottom & top vertex indices shared with walls
    coord_to_bot = {}
    coord_to_top = {}

    def get_pair(pt):
        key = (round(pt[0], 6), round(pt[1], 6))
        if key not in coord_to_bot:
            coord_to_bot[key] = m.add_vertex(pt[0], pt[1], z0)
            coord_to_top[key] = m.add_vertex(pt[0], pt[1], z1)
        return coord_to_bot[key], coord_to_top[key]

    # Build side walls for outer (CCW -> outward) and holes (CW -> inward toward hole = outward from solid)
    for loop in [outer] + cw_holes:
        n = len(loop)
        pairs = [get_pair(pt) for pt in loop]
        for i in range(n):
            j = (i + 1) % n
            b0, t0 = pairs[i]
            b1, t1 = pairs[j]
            m.add_tri(b0, b1, t1)
            m.add_tri(b0, t1, t0)

    # Map cap vertices
    cap_pairs = [get_pair(pt) for pt in cap_pts]
    for a, b, c in cap_tris:
        ba, ta = cap_pairs[a]
        bb, tb = cap_pairs[b]
        bc, tc = cap_pairs[c]
        if ba != bb and bb != bc and bc != ba:
            m.add_tri(ba, bc, bb)  # bottom (normal -Z)
            m.add_tri(ta, tb, tc)  # top (normal +Z)
    return m.ensure_outward()


def make_box(sx, sy, sz, center=(0, 0, 0), bevel=0.0, name="box", color_name="Snow_White"):
    hx, hy = sx * 0.5, sy * 0.5
    pts = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)]
    m = make_extrusion(pts, -sz * 0.5, sz * 0.5, bevel_top=bevel, bevel_bottom=bevel, name=name, color_name=color_name)
    m.translate(*center)
    return m


def make_rounded_rect_pts(sx, sy, r, segs=8):
    hx, hy = sx * 0.5, sy * 0.5
    r = min(r, hx - 0.01, hy - 0.01)
    corners = [
        (hx - r, hy - r, 0.0, math.pi * 0.5),
        (-hx + r, hy - r, math.pi * 0.5, math.pi),
        (-hx + r, -hy + r, math.pi, math.pi * 1.5),
        (hx - r, -hy + r, math.pi * 1.5, math.pi * 2.0),
    ]
    pts = []
    for cx, cy, a0, a1 in corners:
        for i in range(segs + 1):
            a = a0 + (a1 - a0) * i / segs
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def make_lathe(profile, segments=48, twist_fn=None, radius_mod_fn=None, name="lathe", color_name="Snow_White"):
    """
    Create a strictly watertight surface of revolution around Z axis.
    profile: list of (r, z) from bottom to top. If first/last r == 0, uses a clean pole vertex.
    radius_mod_fn(theta, z, idx): optional multiplier on radius.
    twist_fn(z, idx): optional angle offset in radians.
    """
    m = Mesh(name, color_name)
    prof = list(profile)
    # Ensure bottom & top close cleanly to r=0
    if prof[0][0] > 1e-6:
        prof.insert(0, (0.0, prof[0][1]))
    if prof[-1][0] > 1e-6:
        prof.append((0.0, prof[-1][1]))

    rings = []
    for idx, (r, z) in enumerate(prof):
        if r <= 1e-6:
            rings.append([m.add_vertex(0.0, 0.0, z)])
        else:
            tw = twist_fn(z, idx) if twist_fn else 0.0
            ring = []
            for s in range(segments):
                th = (2.0 * math.pi * s) / segments
                rm = radius_mod_fn(th, z, idx) if radius_mod_fn else 1.0
                rr = max(1e-4, r * rm)
                ang = th + tw
                ring.append(m.add_vertex(rr * math.cos(ang), rr * math.sin(ang), z))
            rings.append(ring)

    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        if len(r0) == 1 and len(r1) == 1:
            continue
        elif len(r0) == 1:
            p = r0[0]
            for s in range(segments):
                sn = (s + 1) % segments
                m.add_tri(p, r1[sn], r1[s])
        elif len(r1) == 1:
            p = r1[0]
            for s in range(segments):
                sn = (s + 1) % segments
                m.add_tri(r0[s], r0[sn], p)
        else:
            for s in range(segments):
                sn = (s + 1) % segments
                m.add_tri(r0[s], r0[sn], r1[sn])
                m.add_tri(r0[s], r1[sn], r1[s])
    return m.ensure_outward()


def make_sphere(rx, ry=None, rz=None, center=(0, 0, 0), u_segs=32, v_segs=18, name="sphere", color_name="Snow_White"):
    if ry is None:
        ry = rx
    if rz is None:
        rz = rx
    profile = []
    for i in range(v_segs + 1):
        phi = -math.pi * 0.5 + math.pi * i / v_segs
        r = math.cos(phi)
        z = math.sin(phi)
        if i == 0 or i == v_segs:
            r = 0.0
        profile.append((r, z))
    m = make_lathe(profile, segments=u_segs, name=name, color_name=color_name)
    m.scale(rx, ry, rz)
    m.translate(*center)
    return m


def make_cylinder(r_bot, r_top, height, center=(0, 0, 0), segs=36, name="cyl", color_name="Snow_White"):
    prof = [(0.0, 0.0), (r_bot, 0.0), (r_top, height), (0.0, height)]
    if r_top <= 1e-6:
        prof = [(0.0, 0.0), (r_bot, 0.0), (0.0, height)]
    m = make_lathe(prof, segments=segs, name=name, color_name=color_name)
    m.translate(*center)
    return m


def make_torus(major_r, minor_r, u_segs=48, v_segs=20, center=(0, 0, 0), name="torus", color_name="Snow_White"):
    m = Mesh(name, color_name)
    rings = []
    for i in range(u_segs):
        u = 2.0 * math.pi * i / u_segs
        cu, su = math.cos(u), math.sin(u)
        ring = []
        for j in range(v_segs):
            v = 2.0 * math.pi * j / v_segs
            r = major_r + minor_r * math.cos(v)
            z = minor_r * math.sin(v)
            ring.append(m.add_vertex(r * cu, r * su, z))
        rings.append(ring)
    for i in range(u_segs):
        inext = (i + 1) % u_segs
        for j in range(v_segs):
            jnext = (j + 1) % v_segs
            m.add_tri(rings[i][j], rings[inext][j], rings[inext][jnext])
            m.add_tri(rings[i][j], rings[inext][jnext], rings[i][jnext])
    m.translate(*center)
    return m.ensure_outward()


def make_swept_tube(points, radii, segs=24, cap_start=True, cap_end=True, name="tube", color_name="Snow_White"):
    """
    Sweep a circular cross-section along a 3D polyline with parallel-transport frames.
    Radii can be a float or list of floats matching len(points).
    """
    m = Mesh(name, color_name)
    n = len(points)
    if isinstance(radii, (int, float)):
        radii = [float(radii)] * n

    # Compute tangents
    tangents = []
    for i in range(n):
        if i == 0:
            t = v_sub(points[1], points[0])
        elif i == n - 1:
            t = v_sub(points[-1], points[-2])
        else:
            t = v_sub(points[i + 1], points[i - 1])
        tangents.append(v_norm(t))

    # Initial frame
    t0 = tangents[0]
    ref = (0.0, 0.0, 1.0) if abs(t0[2]) < 0.9 else (1.0, 0.0, 0.0)
    n_vec = v_norm(v_cross(t0, ref))
    b_vec = v_norm(v_cross(t0, n_vec))
    frames = [(n_vec, b_vec)]

    for i in range(1, n):
        t_prev = tangents[i - 1]
        t_curr = tangents[i]
        axis = v_cross(t_prev, t_curr)
        al = v_len(axis)
        if al > 1e-8:
            axis = v_mul(axis, 1.0 / al)
            cos_a = max(-1.0, min(1.0, v_dot(t_prev, t_curr)))
            ang = math.acos(cos_a)
            # Rodrigues rotation
            def rot(v):
                return v_add(
                    v_add(v_mul(v, math.cos(ang)), v_mul(v_cross(axis, v), math.sin(ang))),
                    v_mul(axis, v_dot(axis, v) * (1.0 - math.cos(ang))),
                )
            n_vec = v_norm(rot(n_vec))
            b_vec = v_norm(v_cross(t_curr, n_vec))
        frames.append((n_vec, b_vec))

    rings = []
    for i in range(n):
        p = points[i]
        r = max(1e-4, radii[i])
        nv, bv = frames[i]
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            ca, sa = math.cos(a), math.sin(a)
            vx = p[0] + r * (ca * nv[0] + sa * bv[0])
            vy = p[1] + r * (ca * nv[1] + sa * bv[1])
            vz = p[2] + r * (ca * nv[2] + sa * bv[2])
            ring.append(m.add_vertex(vx, vy, vz))
        rings.append(ring)

    for i in range(n - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            m.add_tri(r0[s], r0[sn], r1[sn])
            m.add_tri(r0[s], r1[sn], r1[s])

    if cap_start:
        c0 = m.add_vertex(*points[0])
        r0 = rings[0]
        for s in range(segs):
            sn = (s + 1) % segs
            m.add_tri(c0, r0[sn], r0[s])
    if cap_end:
        c1 = m.add_vertex(*points[-1])
        r1 = rings[-1]
        for s in range(segs):
            sn = (s + 1) % segs
            m.add_tri(c1, r1[s], r1[sn])

    return m.ensure_outward()


def make_3d_star(points_count=5, r_outer=14.0, r_inner=5.8, depth=4.0, center=(0, 0, 0), name="star", color_name="Metallic_Gold"):
    """True 3D faceted double-sided star (stands in XZ plane or XY plane)."""
    m = Mesh(name, color_name)
    ring = []
    n = points_count * 2
    for i in range(n):
        ang = math.pi * 0.5 + (2.0 * math.pi * i) / n
        r = r_outer if i % 2 == 0 else r_inner
        ring.append(m.add_vertex(r * math.cos(ang), r * math.sin(ang), 0.0))
    front = m.add_vertex(0.0, 0.0, depth)
    back = m.add_vertex(0.0, 0.0, -depth)
    for i in range(n):
        j = (i + 1) % n
        m.add_tri(ring[i], ring[j], front)
        m.add_tri(ring[j], ring[i], back)
    m.translate(*center)
    return m.ensure_outward()


def make_regular_polygon_2d(sides, radius, rot_deg=0.0):
    pts = []
    r0 = math.radians(rot_deg)
    for i in range(sides):
        a = r0 + 2.0 * math.pi * i / sides
        pts.append((radius * math.cos(a), radius * math.sin(a)))
    return pts


def make_star_2d(points_count, r_outer, r_inner, rot_deg=90.0):
    pts = []
    r0 = math.radians(rot_deg)
    n = points_count * 2
    for i in range(n):
        a = r0 + 2.0 * math.pi * i / n
        r = r_outer if i % 2 == 0 else r_inner
        pts.append((r * math.cos(a), r * math.sin(a)))
    return pts


# ---------------------------------------------------------------------------
# Crisp 3D Block Vector Font (For "MERRY CHRISTMAS" & Holiday Text)
# Normalized in [0..1] x [0..1.4] bounding box per glyph.
# ---------------------------------------------------------------------------
def _rect_poly(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def _quad_stroke(p0, p1, w):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    l = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / l * w * 0.5, dx / l * w * 0.5
    return [
        (p0[0] + nx, p0[1] + ny),
        (p1[0] + nx, p1[1] + ny),
        (p1[0] - nx, p1[1] - ny),
        (p0[0] - nx, p0[1] - ny),
    ]


def build_text_meshes(text, height=14.0, depth=2.6, z0=0.0, center_x=0.0, center_y=0.0, color_name="Snow_White", name="text"):
    """
    Build clean watertight 3D block letter meshes for uppercase ASCII text.
    Uses exact polygon strokes with crisp geometry and zero self-intersections per stroke.
    """
    w = height * 0.68
    t = height * 0.17  # stroke thickness
    spacing = height * 0.16
    space_w = height * 0.45

    def glyph_polys(ch):
        """Return list of (outer_poly, holes) in local [0..w] x [0..height]."""
        H = height
        W = w
        T = t
        mid_y = H * 0.5
        if ch == "M":
            return [
                (_rect_poly(0, 0, T, H), []),
                (_rect_poly(W - T, 0, W, H), []),
                ([(0, H), (T, H), (W * 0.5, H * 0.36), (W * 0.5 - T * 0.55, H * 0.22)], []),
                ([(W - T, H), (W, H), (W * 0.5 + T * 0.55, H * 0.22), (W * 0.5, H * 0.36)], []),
                (_rect_poly(W * 0.5 - T * 0.55, H * 0.22, W * 0.5 + T * 0.55, H * 0.46), []),
            ]
        elif ch == "E":
            return [
                (_rect_poly(0, 0, T, H), []),
                (_rect_poly(0, H - T, W, H), []),
                (_rect_poly(0, mid_y - T * 0.5, W * 0.84, mid_y + T * 0.5), []),
                (_rect_poly(0, 0, W, T), []),
            ]
        elif ch == "R":
            outer = [
                (0, 0), (T, 0), (T, mid_y - T * 0.4), (W * 0.44, mid_y - T * 0.4),
                (W - T * 1.05, 0), (W, 0), (W * 0.64, mid_y - T * 0.35),
                (W * 0.90, mid_y + T * 0.35), (W, mid_y + T * 1.1),
                (W, H - T * 0.9), (W * 0.85, H), (0, H),
            ]
            hole = [
                (T, mid_y + T * 0.45), (W * 0.72, mid_y + T * 0.45),
                (W - T, mid_y + T * 0.95), (W - T, H - T * 1.05),
                (W * 0.72, H - T), (T, H - T),
            ]
            return [(outer, [hole])]
        elif ch == "Y":
            return [
                (_rect_poly(W * 0.5 - T * 0.5, 0, W * 0.5 + T * 0.5, H * 0.52), []),
                ([(0, H), (T * 1.15, H), (W * 0.5 + T * 0.35, H * 0.44), (W * 0.5 - T * 0.5, H * 0.44)], []),
                ([(W - T * 1.15, H), (W, H), (W * 0.5 + T * 0.5, H * 0.44), (W * 0.5 - T * 0.35, H * 0.44)], []),
            ]
        elif ch == "C":
            outer = [
                (W * 0.22, 0), (W, 0), (W, T), (W * 0.28, T),
                (T, T * 1.4), (T, H - T * 1.4), (W * 0.28, H - T),
                (W, H - T), (W, H), (W * 0.22, H),
                (0, H - T * 1.2), (0, T * 1.2),
            ]
            return [(outer, [])]
        elif ch == "H":
            return [
                (_rect_poly(0, 0, T, H), []),
                (_rect_poly(W - T, 0, W, H), []),
                (_rect_poly(0, mid_y - T * 0.5, W, mid_y + T * 0.5), []),
            ]
        elif ch == "I":
            return [
                (_rect_poly(W * 0.5 - T * 0.55, 0, W * 0.5 + T * 0.55, H), []),
                (_rect_poly(W * 0.14, 0, W * 0.86, T), []),
                (_rect_poly(W * 0.14, H - T, W * 0.86, H), []),
            ]
        elif ch == "S":
            outer = [
                (0, 0), (W * 0.85, 0), (W, T * 1.0), (W, mid_y - T * 0.2),
                (W * 0.85, mid_y + T * 0.45), (T, mid_y + T * 0.45),
                (T, H - T), (W, H - T), (W, H), (W * 0.15, H),
                (0, H - T * 1.0), (0, mid_y + T * 0.2), (W * 0.15, mid_y - T * 0.45),
                (W - T, mid_y - T * 0.45), (W - T, T), (0, T),
            ]
            return [(outer, [])]
        elif ch == "T":
            return [
                (_rect_poly(0, H - T, W, H), []),
                (_rect_poly(W * 0.5 - T * 0.55, 0, W * 0.5 + T * 0.55, H), []),
            ]
        elif ch == "A":
            outer = [
                (0, 0), (T * 1.15, 0), (W * 0.24, H * 0.28), (W * 0.76, H * 0.28),
                (W - T * 1.15, 0), (W, 0), (W * 0.60, H), (W * 0.40, H),
            ]
            hole = [
                (W * 0.30, H * 0.44), (W * 0.70, H * 0.44), (W * 0.50, H * 0.82),
            ]
            return [(outer, [hole])]
        elif ch == "O":
            outer = [
                (W * 0.2, 0), (W * 0.8, 0), (W, T * 1.2), (W, H - T * 1.2),
                (W * 0.8, H), (W * 0.2, H), (0, H - T * 1.2), (0, T * 1.2),
            ]
            hole = [
                (W * 0.28, T), (W * 0.72, T), (W - T, T * 1.5), (W - T, H - T * 1.5),
                (W * 0.72, H - T), (W * 0.28, H - T), (T, H - T * 1.5), (T, T * 1.5),
            ]
            return [(outer, [hole])]
        elif ch == "J":
            outer = [
                (0, T * 1.1), (W * 0.2, 0), (W * 0.8, 0), (W, T * 1.1),
                (W, H), (W - T, H), (W - T, T * 1.2), (W * 0.72, T),
                (W * 0.28, T), (T, T * 1.3), (T, H * 0.30), (0, H * 0.30),
            ]
            return [(outer, [])]
        else:
            return []

    # Calculate total width
    char_widths = [space_w if ch == " " else (w * 0.68 if ch == "I" else w) for ch in text]
    total_w = sum(char_widths) + spacing * max(0, len(text) - 1)
    cursor_x = center_x - total_w * 0.5
    base_y = center_y - height * 0.5

    combined = Mesh(name, color_name)
    for idx, ch in enumerate(text):
        cw = char_widths[idx]
        if ch != " ":
            x_off = cursor_x - (w - cw) * 0.5 if ch == "I" else cursor_x
            for outer, holes in glyph_polys(ch):
                shifted_outer = [(px + x_off, py + base_y) for px, py in outer]
                shifted_holes = [[(px + x_off, py + base_y) for px, py in h] for h in holes]
                combined.merge(make_extrusion(shifted_outer, z0, z0 + depth, holes=shifted_holes, color_name=color_name))
        cursor_x += cw + spacing
    return combined


# ---------------------------------------------------------------------------
# Standard 3MF Exporter (Core 1.2.3 Multi-Part & Multi-Color for Bambu Studio)
# ---------------------------------------------------------------------------
def write_3mf(filepath, parts, title="Christmas Design", designer="Bambu_Labs_P2S Christmas Collection"):
    """
    Write a strictly compliant 3MF Core 1.2.3 archive with <basematerials>,
    named per-color <object> meshes, and an assembled <components> root object
    centered on the Bambu Lab P2S 256x256mm build plate.
    """
    # Collect unique colors in stable order
    color_order = []
    for p in parts:
        if p.color_name not in color_order:
            color_order.append(p.color_name)
    color_to_idx = {c: i for i, c in enumerate(color_order)}

    # Compute overall bounding box to ensure flat on Z=0 and centered on plate
    all_min_x = min(p.bbox()[0] for p in parts)
    all_min_y = min(p.bbox()[1] for p in parts)
    all_min_z = min(p.bbox()[2] for p in parts)
    all_max_x = max(p.bbox()[3] for p in parts)
    all_max_y = max(p.bbox()[4] for p in parts)
    cx = 0.5 * (all_min_x + all_max_x)
    cy = 0.5 * (all_min_y + all_max_y)
    # Build transform places model center at P2S plate center (128, 128) and min Z at 0.0
    tx = P2S_BED_X * 0.5 - cx
    ty = P2S_BED_Y * 0.5 - cy
    tz = -all_min_z

    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">',
        f'  <metadata name="Title">{xml_escape(title)}</metadata>',
        f'  <metadata name="Designer">{xml_escape(designer)}</metadata>',
        '  <metadata name="Application">Bambu Lab P2S Christmas Generator</metadata>',
        '  <metadata name="Description">Multi-part multi-color 3MF designed for Bambu Lab P2S (256x256x256mm, 0.4mm nozzle). Open in Bambu Studio to assign AMS filaments and slice.</metadata>',
        '  <resources>',
        '    <basematerials id="1">',
    ]
    for cname in color_order:
        hex_c = PALETTE.get(cname, "#F4F6F9")
        lines.append(f'      <base name="{xml_escape(cname)}" displaycolor="{hex_c}FF" />')
    lines.append('    </basematerials>')

    comp_ids = []
    next_id = 2
    for p in parts:
        oid = next_id
        next_id += 1
        comp_ids.append(oid)
        cidx = color_to_idx[p.color_name]
        lines.append(f'    <object id="{oid}" name="{xml_escape(p.name)}" type="model" pid="1" pindex="{cidx}">')
        lines.append('      <mesh>')
        lines.append('        <vertices>')
        for x, y, z in p.vertices:
            lines.append(f'          <vertex x="{x:.4f}" y="{y:.4f}" z="{z:.4f}" />')
        lines.append('        </vertices>')
        lines.append('        <triangles>')
        for a, b, c in p.triangles:
            lines.append(f'          <triangle v1="{a}" v2="{b}" v3="{c}" />')
        lines.append('        </triangles>')
        lines.append('      </mesh>')
        lines.append('    </object>')

    assembly_id = next_id
    lines.append(f'    <object id="{assembly_id}" name="{xml_escape(title)}" type="model">')
    lines.append('      <components>')
    for oid in comp_ids:
        lines.append(f'        <component objectid="{oid}" />')
    lines.append('      </components>')
    lines.append('    </object>')
    lines.append('  </resources>')
    lines.append('  <build>')
    lines.append(f'    <item objectid="{assembly_id}" transform="1 0 0 0 1 0 0 0 1 {tx:.4f} {ty:.4f} {tz:.4f}" />')
    lines.append('  </build>')
    lines.append('</model>')
    model_xml = "\n".join(lines).encode("utf-8")

    content_types = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
        '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml" />\n'
        '  <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml" />\n'
        '</Types>\n'
    ).encode("utf-8")

    rels = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
        '  <Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel" />\n'
        '</Relationships>\n'
    ).encode("utf-8")

    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    with zipfile.ZipFile(filepath, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("[Content_Types].xml", content_types)
        zf.writestr("_rels/.rels", rels)
        zf.writestr("3D/3dmodel.model", model_xml)


# ---------------------------------------------------------------------------
# Real Geometric Layer-by-Layer Slicer for Bambu Lab P2S G-code
# ---------------------------------------------------------------------------
def _slice_triangles_at_z(all_tris, z):
    """Intersect triangles with plane z; return list of ((x0, y0), (x1, y1)) segments."""
    segs = []
    eps = 1e-7
    for v0, v1, v2 in all_tris:
        z0, z1, z2 = v0[2], v1[2], v2[2]
        if (z0 < z and z1 < z and z2 < z) or (z0 > z and z1 > z and z2 > z):
            continue
        pts = []
        for a, b in ((v0, v1), (v1, v2), (v2, v0)):
            za, zb = a[2], b[2]
            if abs(za - z) < eps and abs(zb - z) < eps:
                continue
            if (za < z and zb >= z) or (zb < z and za >= z):
                t = (z - za) / (zb - za)
                pts.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])))
        if len(pts) >= 2:
            p0, p1 = pts[0], pts[1]
            if (p0[0] - p1[0]) ** 2 + (p0[1] - p1[1]) ** 2 > 1e-8:
                segs.append((p0, p1))
    return segs


def _chain_segments(segs, snap=0.02):
    """Chain 2D intersection segments into polylines/closed loops."""
    if not segs:
        return []
    inv = 1.0 / snap
    adj = defaultdict(list)
    used = [False] * len(segs)

    def key(p):
        return (round(p[0] * inv), round(p[1] * inv))

    for idx, (a, b) in enumerate(segs):
        adj[key(a)].append((idx, 0))
        adj[key(b)].append((idx, 1))

    chains = []
    for start_idx in range(len(segs)):
        if used[start_idx]:
            continue
        used[start_idx] = True
        a, b = segs[start_idx]
        chain = [a, b]
        # Extend forward
        while True:
            cur_k = key(chain[-1])
            nxt = None
            for s_idx, end_i in adj[cur_k]:
                if not used[s_idx]:
                    used[s_idx] = True
                    sa, sb = segs[s_idx]
                    nxt = sb if end_i == 0 else sa
                    break
            if nxt is None:
                break
            chain.append(nxt)
            if key(nxt) == key(chain[0]):
                break
        if len(chain) >= 3:
            chains.append(chain)
    return chains


def _generate_infill_segments(segs, layer_idx, spacing=2.8):
    """Generate alternating 45/135-degree scanline infill clipped by layer contour segments."""
    if not segs:
        return []
    angle = math.pi * 0.25 if (layer_idx % 2 == 0) else math.pi * 0.75
    ca, sa = math.cos(angle), math.sin(angle)
    # Rotate segments into scanline frame (u = along line, v = perpendicular)
    rot_segs = []
    vmin, vmax = float("inf"), float("-inf")
    for (x0, y0), (x1, y1) in segs:
        u0, v0 = x0 * ca + y0 * sa, -x0 * sa + y0 * ca
        u1, v1 = x1 * ca + y1 * sa, -x1 * sa + y1 * ca
        rot_segs.append((u0, v0, u1, v1))
        if v0 < vmin:
            vmin = v0
        if v0 > vmax:
            vmax = v0
        if v1 < vmin:
            vmin = v1
        if v1 > vmax:
            vmax = v1

    infill = []
    v = math.ceil((vmin + 0.5) / spacing) * spacing
    toggle = False
    while v < vmax - 0.5:
        us = []
        for u0, v0, u1, v1 in rot_segs:
            if (v0 <= v < v1) or (v1 <= v < v0):
                t = (v - v0) / (v1 - v0)
                us.append(u0 + t * (u1 - u0))
        us.sort()
        row = []
        for i in range(0, len(us) - 1, 2):
            ua, ub = us[i] + 0.45, us[i + 1] - 0.45
            if ub - ua > 0.6:
                # Rotate back to XY
                pa = (ua * ca - v * sa, ua * sa + v * ca)
                pb = (ub * ca - v * sa, ub * sa + v * ca)
                row.append((pa, pb))
        if toggle:
            row = [(b, a) for a, b in reversed(row)]
        infill.extend(row)
        toggle = not toggle
        v += spacing
    return infill


def slice_and_write_gcode(filepath, parts, title="Christmas Design", layer_height=P2S_LAYER_HEIGHT):
    """
    Slice the combined 3D meshes into real Bambu Lab P2S G-code (0.4mm nozzle, PLA, 256x256mm bed).
    Returns summary stats + sampled toolpaths for preview rendering.
    """
    # Center meshes onto P2S bed (128, 128) with Z min = 0
    all_min_x = min(p.bbox()[0] for p in parts)
    all_min_y = min(p.bbox()[1] for p in parts)
    all_min_z = min(p.bbox()[2] for p in parts)
    all_max_x = max(p.bbox()[3] for p in parts)
    all_max_y = max(p.bbox()[4] for p in parts)
    all_max_z = max(p.bbox()[5] for p in parts)

    cx = 0.5 * (all_min_x + all_max_x)
    cy = 0.5 * (all_min_y + all_max_y)
    ox = P2S_BED_X * 0.5 - cx
    oy = P2S_BED_Y * 0.5 - cy
    oz = -all_min_z
    max_z = all_max_z - all_min_z

    # Precompute shifted triangles with Z-bounds for fast layer filtering
    all_tris = []
    for p in parts:
        verts = [(x + ox, y + oy, z + oz) for x, y, z in p.vertices]
        for a, b, c in p.triangles:
            v0, v1, v2 = verts[a], verts[b], verts[c]
            all_tris.append((min(v0[2], v1[2], v2[2]), max(v0[2], v1[2], v2[2]), v0, v1, v2))

    # Bucket triangles by layer range for O(N) slicing speed
    num_layers = max(1, int(math.ceil(max_z / layer_height)))
    layer_buckets = [[] for _ in range(num_layers)]
    for zmin, zmax, v0, v1, v2 in all_tris:
        l0 = max(0, int(math.floor((zmin - 1e-4) / layer_height)))
        l1 = min(num_layers - 1, int(math.ceil((zmax + 1e-4) / layer_height)))
        tri = (v0, v1, v2)
        for li in range(l0, l1 + 1):
            layer_buckets[li].append(tri)

    # Volumetric extrusion factor: mm of 1.75mm filament per mm of travel
    fil_area = math.pi * (P2S_FILAMENT_DIA * 0.5) ** 2
    e_per_mm = (layer_height * P2S_LINE_WIDTH) / fil_area

    body_lines = []
    total_e_mm = 0.0
    total_dist_mm = 0.0
    total_time_s = 120.0  # heat-up & bed-leveling baseline
    preview_layers = []

    for li in range(num_layers):
        z = (li + 0.5) * layer_height
        z_cmd = (li + 1) * layer_height
        if z > max_z - 1e-4:
            continue
        segs = _slice_triangles_at_z(layer_buckets[li], z)
        if not segs:
            continue
        chains = _chain_segments(segs)
        infill_spacing = 0.55 if (li < 2 or li >= num_layers - 2) else 2.6
        infill = _generate_infill_segments(segs, li, spacing=infill_spacing)

        feed_perim = 2400 if li == 0 else 7200   # 40 mm/s first layer, 120 mm/s normal
        feed_infill = 3000 if li == 0 else 10800  # 50 mm/s first layer, 180 mm/s normal
        feed_travel = 18000                       # 300 mm/s travel

        body_lines.append(f"; LAYER_CHANGE (Layer {li + 1}/{num_layers})")
        body_lines.append(f"; Z:{z_cmd:.2f}")
        if li == 1:
            body_lines.append("M106 P1 S180 ; Part cooling fan 70%")
        elif li == 3:
            body_lines.append("M106 P1 S255 ; Part cooling fan 100%")
        body_lines.append(f"G0 Z{z_cmd:.2f} F1800")

        # Outer & inner perimeters
        body_lines.append("; TYPE:Outer wall")
        for chain in chains:
            x0, y0 = chain[0]
            body_lines.append("G1 E-0.8000 F2400 ; Retract")
            body_lines.append(f"G0 X{x0:.3f} Y{y0:.3f} F{feed_travel}")
            body_lines.append("G1 E0.8000 F2400 ; Unretract")
            px, py = x0, y0
            for nx, ny in chain[1:]:
                d = math.hypot(nx - px, ny - py)
                if d < 0.01:
                    continue
                de = d * e_per_mm
                total_e_mm += de
                total_dist_mm += d
                total_time_s += d / (feed_perim / 60.0)
                body_lines.append(f"G1 X{nx:.3f} Y{ny:.3f} E{de:.5f} F{feed_perim}")
                px, py = nx, ny

        # Solid bottom/top or sparse infill
        body_lines.append("; TYPE:Solid infill" if (li < 2 or li >= num_layers - 2) else "; TYPE:Sparse infill")
        for (ax, ay), (bx, by) in infill:
            d = math.hypot(bx - ax, by - ay)
            if d < 0.05:
                continue
            de = d * e_per_mm
            total_e_mm += de
            total_dist_mm += d
            total_time_s += d / (feed_infill / 60.0)
            body_lines.append(f"G0 X{ax:.3f} Y{ay:.3f} F{feed_travel}")
            body_lines.append(f"G1 X{bx:.3f} Y{by:.3f} E{de:.5f} F{feed_infill}")

        # Keep a handful of representative layers for the G-code preview graphic
        if li in (0, num_layers // 4, num_layers // 2, (3 * num_layers) // 4, max(0, num_layers - 2)):
            preview_layers.append((z_cmd, chains, infill))

    filament_g = (total_e_mm * fil_area / 1000.0) * 1.24  # PLA density ~1.24 g/cm^3
    est_min = int(round(total_time_s / 60.0))

    header = [
        "; ============================================================================",
        f"; Design: {title}",
        "; Target Printer: Bambu Lab P2S (256 x 256 x 256 mm, 0.4 mm Hardened Steel)",
        "; Material Preset: Bambu PLA Basic (Nozzle 220 C, Textured PEI Plate 55 C)",
        f"; Layer Height: {layer_height:.2f} mm | Line Width: {P2S_LINE_WIDTH:.2f} mm",
        f"; Total Layers: {num_layers} | Model Size: {all_max_x - all_min_x:.1f} x {all_max_y - all_min_y:.1f} x {max_z:.1f} mm",
        f"; Estimated Filament: {total_e_mm / 1000.0:.2f} m (~{filament_g:.1f} g PLA)",
        f"; Estimated Print Time: ~{est_min} min",
        ";",
        "; IMPORTANT NOTE FOR BAMBU LAB P2S:",
        ";   This G-code contains real layer-by-layer sliced perimeters and infill",
        ";   geometry centered on the 256x256mm P2S build plate. Before printing on",
        ";   your physical Bambu Lab P2S, open the companion .3mf file in Bambu Studio",
        ";   to assign AMS filament slots and apply P2S auto bed leveling, vibration",
        ";   compensation, and flow dynamics calibration.",
        "; ============================================================================",
        "; HEADER_BLOCK_START",
        "; printer_model = Bambu Lab P2S",
        "; nozzle_diameter = 0.4",
        f"; layer_height = {layer_height:.2f}",
        "; bed_shape = 0x0,256x0,256x256,0x256",
        f"; filament used [mm] = {total_e_mm:.1f}",
        f"; filament used [g] = {filament_g:.2f}",
        f"; estimated printing time (normal mode) = {est_min}m",
        "; HEADER_BLOCK_END",
        "",
        "; --- P2S Standard Start Sequence (Generic Marlin/Bambu Compatible) ---",
        "G90 ; Use absolute positioning",
        "M83 ; Use relative extrusion distances",
        f"M140 S{P2S_BED_TEMP} ; Set bed temperature",
        f"M104 S{P2S_NOZZLE_TEMP} ; Set nozzle temperature",
        "G28 ; Home all axes",
        f"M190 S{P2S_BED_TEMP} ; Wait for bed temperature",
        f"M109 S{P2S_NOZZLE_TEMP} ; Wait for nozzle temperature",
        "G92 E0 ; Reset extruder",
        "G0 X18.0 Y18.0 Z0.28 F6000 ; Move to front purge line",
        "G1 X120.0 Y18.0 E8.5 F1800 ; Purge nozzle",
        "G1 X120.0 Y18.6 F6000",
        "G1 X18.0 Y18.6 E8.5 F1800 ; Return purge line",
        "G92 E0",
        "",
    ]

    footer = [
        "",
        "; --- P2S End Sequence ---",
        "G1 E-2.0 F2400 ; Retract filament",
        f"G0 Z{min(P2S_BED_Z - 5.0, max_z + 15.0):.2f} F1800 ; Lift nozzle clear of print",
        "G0 X128.0 Y240.0 F9000 ; Present completed print",
        "M106 P1 S0 ; Turn off part cooling fan",
        "M104 S0 ; Turn off nozzle heater",
        "M140 S0 ; Turn off bed heater",
        "M84 ; Disable steppers",
        "; END OF GCODE",
    ]

    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    with open(filepath, "w", encoding="utf-8") as f:
        f.write("\n".join(header + body_lines + footer) + "\n")

    return {
        "layers": num_layers,
        "size_mm": (all_max_x - all_min_x, all_max_y - all_min_y, max_z),
        "filament_m": total_e_mm / 1000.0,
        "filament_g": filament_g,
        "est_min": est_min,
        "preview_layers": preview_layers,
    }


# ---------------------------------------------------------------------------
# Pure-Python Software 3D Renderer (Multi-View + G-code Preview PNG)
# ---------------------------------------------------------------------------
def _write_png(filepath, width, height, rgb_bytes):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 3
    for y in range(height):
        raw.append(0)  # Filter type 0 (None)
        raw.extend(rgb_bytes[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    with open(filepath, "wb") as f:
        f.write(png)


def _render_view_into_buf(buf, full_w, x0, y0, vw, vh, parts, azim_deg, elev_deg, bg=(242, 245, 250)):
    """Orthographic software Z-buffer rasterizer with diffuse + rim shading."""
    # Clear viewport
    for py in range(y0, y0 + vh):
        row_off = py * full_w * 3
        for px in range(x0, x0 + vw):
            i = row_off + px * 3
            buf[i] = bg[0]
            buf[i + 1] = bg[1]
            buf[i + 2] = bg[2]

    # Compute center & bounds
    min_x = min(p.bbox()[0] for p in parts)
    min_y = min(p.bbox()[1] for p in parts)
    min_z = min(p.bbox()[2] for p in parts)
    max_x = max(p.bbox()[3] for p in parts)
    max_y = max(p.bbox()[4] for p in parts)
    max_z = max(p.bbox()[5] for p in parts)
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min_y + max_y)
    cz = 0.5 * (min_z + max_z)

    az = math.radians(azim_deg)
    el = math.radians(elev_deg)
    ca, sa = math.cos(az), math.sin(az)
    ce, se = math.cos(el), math.sin(el)

    # Camera basis: right (rx), up (ry), view_dir (rz)
    rx = (-sa, ca, 0.0)
    ry = (-se * ca, -se * sa, ce)
    rz = (ce * ca, ce * sa, se)

    # Project all vertices to find tight scale
    proj_parts = []
    umin, umax = float("inf"), float("-inf")
    vmin, vmax = float("inf"), float("-inf")
    for p in parts:
        pverts = []
        for vx, vy, vz in p.vertices:
            dx, dy, dz = vx - cx, vy - cy, vz - cz
            u = dx * rx[0] + dy * rx[1] + dz * rx[2]
            v = dx * ry[0] + dy * ry[1] + dz * ry[2]
            w = dx * rz[0] + dy * rz[1] + dz * rz[2]
            pverts.append((u, v, w))
            if u < umin:
                umin = u
            if u > umax:
                umax = u
            if v < vmin:
                vmin = v
            if v > vmax:
                vmax = v
        proj_parts.append((p, pverts))

    span_u = max(1e-3, umax - umin)
    span_v = max(1e-3, vmax - vmin)
    scale = min((vw * 0.84) / span_u, (vh * 0.84) / span_v)
    uc = 0.5 * (umin + umax)
    vc = 0.5 * (vmin + vmax)
    cx_px = x0 + vw * 0.5
    cy_px = y0 + vh * 0.5

    zbuf = [-1e18] * (vw * vh)
    light1 = v_norm((0.45, 0.35, 0.82))
    light2 = v_norm((-0.6, -0.4, 0.35))

    for p, pverts in proj_parts:
        base_r, base_g, base_b = hex_to_rgb(PALETTE.get(p.color_name, "#F4F6F9"))
        for a, b, c in p.triangles:
            ua, va, wa = pverts[a]
            ub, vb, wb = pverts[b]
            uc_, vc_, wc = pverts[c]

            # Screen coords
            sx0 = cx_px + (ua - uc) * scale
            sy0 = cy_px - (va - vc) * scale
            sx1 = cx_px + (ub - uc) * scale
            sy1 = cy_px - (vb - vc) * scale
            sx2 = cx_px + (uc_ - uc) * scale
            sy2 = cy_px - (vc_ - vc) * scale

            # Backface culling in screen space (Y is flipped, so CCW front has negative area)
            area = (sx1 - sx0) * (sy2 - sy0) - (sy1 - sy0) * (sx2 - sx0)
            if area >= -1e-6:
                continue
            inv_area = 1.0 / area

            # Normal in camera space
            n = v_norm(v_cross((ub - ua, vb - va, wb - wa), (uc_ - ua, vc_ - va, wc - wa)))
            d1 = max(0.0, v_dot(n, light1))
            d2 = max(0.0, v_dot(n, light2))
            # Specular highlight
            half_v = v_norm(v_add(light1, (0.0, 0.0, 1.0)))
            spec = (max(0.0, v_dot(n, half_v)) ** 18) * 32.0
            shade = 0.34 + 0.58 * d1 + 0.16 * d2
            cr = min(255, int(base_r * shade + spec))
            cg = min(255, int(base_g * shade + spec))
            cb = min(255, int(base_b * shade + spec))

            min_px = max(x0, int(math.floor(min(sx0, sx1, sx2))))
            max_px = min(x0 + vw - 1, int(math.ceil(max(sx0, sx1, sx2))))
            min_py = max(y0, int(math.floor(min(sy0, sy1, sy2))))
            max_py = min(y0 + vh - 1, int(math.ceil(max(sy0, sy1, sy2))))

            for py in range(min_py, max_py + 1):
                ly = (py - y0) * vw
                row_off = py * full_w * 3
                py_c = py + 0.5
                for px in range(min_px, max_px + 1):
                    px_c = px + 0.5
                    w0 = ((sx1 - px_c) * (sy2 - py_c) - (sy1 - py_c) * (sx2 - px_c)) * inv_area
                    if w0 < -1e-4:
                        continue
                    w1 = ((sx2 - px_c) * (sy0 - py_c) - (sy2 - py_c) * (sx0 - px_c)) * inv_area
                    if w1 < -1e-4:
                        continue
                    w2 = 1.0 - w0 - w1
                    if w2 < -1e-4:
                        continue
                    zval = w0 * wa + w1 * wb + w2 * wc
                    zi = ly + (px - x0)
                    if zval > zbuf[zi]:
                        zbuf[zi] = zval
                        idx = row_off + px * 3
                        buf[idx] = cr
                        buf[idx + 1] = cg
                        buf[idx + 2] = cb


def _draw_line(buf, full_w, full_h, x0, y0, x1, y1, color):
    ix0, iy0, ix1, iy1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    dx = abs(ix1 - ix0)
    dy = -abs(iy1 - iy0)
    sx = 1 if ix0 < ix1 else -1
    sy = 1 if iy0 < iy1 else -1
    err = dx + dy
    while True:
        if 0 <= ix0 < full_w and 0 <= iy0 < full_h:
            idx = (iy0 * full_w + ix0) * 3
            buf[idx] = color[0]
            buf[idx + 1] = color[1]
            buf[idx + 2] = color[2]
        if ix0 == ix1 and iy0 == iy1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            ix0 += sx
        if e2 <= dx:
            err += dx
            iy0 += sy


def _render_gcode_panel(buf, full_w, full_h, x0, y0, vw, vh, preview_layers):
    # Dark slate P2S build plate background
    bg = (28, 34, 44)
    for py in range(y0, y0 + vh):
        row_off = py * full_w * 3
        for px in range(x0, x0 + vw):
            i = row_off + px * 3
            buf[i], buf[i + 1], buf[i + 2] = bg

    pad = 22
    plate_size = min(vw - 2 * pad, vh - 2 * pad)
    px0 = x0 + (vw - plate_size) * 0.5
    py0 = y0 + (vh - plate_size) * 0.5
    scale = plate_size / P2S_BED_X

    # Draw 256x256mm build plate grid (every 32mm)
    grid_c = (48, 58, 74)
    border_c = (110, 130, 160)
    for g in range(0, 257, 32):
        gx = px0 + g * scale
        gy = py0 + (P2S_BED_Y - g) * scale
        col = border_c if g in (0, 256) else grid_c
        _draw_line(buf, full_w, full_h, gx, py0, gx, py0 + plate_size, col)
        _draw_line(buf, full_w, full_h, px0, gy, px0 + plate_size, gy, col)

    # Draw sliced layers (infill subtle teal, perimeters bright gold/orange by height)
    n_l = max(1, len(preview_layers))
    for idx, (z, chains, infill) in enumerate(preview_layers):
        t = idx / max(1, n_l - 1)
        perim_col = (int(80 + 175 * t), int(210 - 60 * t), int(120 + 120 * (1 - t)))
        infill_col = (60, 110, 135)
        for (ax, ay), (bx, by) in infill:
            _draw_line(
                buf, full_w, full_h,
                px0 + ax * scale, py0 + (P2S_BED_Y - ay) * scale,
                px0 + bx * scale, py0 + (P2S_BED_Y - by) * scale,
                infill_col,
            )
        for chain in chains:
            for k in range(len(chain) - 1):
                ax, ay = chain[k]
                bx, by = chain[k + 1]
                _draw_line(
                    buf, full_w, full_h,
                    px0 + ax * scale, py0 + (P2S_BED_Y - ay) * scale,
                    px0 + bx * scale, py0 + (P2S_BED_Y - by) * scale,
                    perim_col,
                )


def render_quad_preview(filepath, parts, preview_layers, flat_model=False):
    """Render a crisp 2x2 preview PNG (2 isometric views, front/top ortho, P2S G-code plate)."""
    W, H = 840, 680
    hw, hh = W // 2, H // 2
    buf = bytearray(W * H * 3)

    if flat_model:
        # Flat plaques / ornaments look best from elevated front-top angles
        _render_view_into_buf(buf, W, 0, 0, hw, hh, parts, azim_deg=-65, elev_deg=55)
        _render_view_into_buf(buf, W, hw, 0, hw, hh, parts, azim_deg=-90, elev_deg=89.5)
        _render_view_into_buf(buf, W, 0, hh, hw, hh, parts, azim_deg=-125, elev_deg=35)
    else:
        # Upright figurines / trees look best from classic 3/4 + front + rear views
        _render_view_into_buf(buf, W, 0, 0, hw, hh, parts, azim_deg=-55, elev_deg=24)
        _render_view_into_buf(buf, W, hw, 0, hw, hh, parts, azim_deg=-90, elev_deg=12)
        _render_view_into_buf(buf, W, 0, hh, hw, hh, parts, azim_deg=125, elev_deg=22)

    _render_gcode_panel(buf, W, H, hw, hh, hw, hh, preview_layers)

    # Clean divider lines
    for x in range(W):
        idx = (hh * W + x) * 3
        buf[idx : idx + 3] = bytes((180, 190, 205))
    for y in range(H):
        idx = (y * W + hw) * 3
        buf[idx : idx + 3] = bytes((180, 190, 205))

    _write_png(filepath, W, H, buf)
