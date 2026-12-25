// Melpolder Family — Interlocking Abstract Block-Letter Sculpture
// Family Names: MELPOLDER FAMILY — BRAD, PARAS, BANOO, HANK
// Engineered for Bambu Lab P2S (256x256x256 mm, 0.4 mm nozzle, AMS multi-color ready)
// Prints 100% flat on its back with ZERO supports (0.0 deg overhangs) and stands upright
// stably on its own as a freestanding gallery tabletop sculpture.

#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <limits>
#include <map>
#include <memory>
#include <numeric>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <utility>
#include <vector>

static constexpr double PI = 3.14159265358979323846;

struct Vec2 {
    double x = 0, y = 0;
    Vec2() = default;
    Vec2(double x_, double y_) : x(x_), y(y_) {}
    Vec2 operator+(const Vec2& o) const { return {x + o.x, y + o.y}; }
    Vec2 operator-(const Vec2& o) const { return {x - o.x, y - o.y}; }
    Vec2 operator*(double s) const { return {x * s, y * s}; }
    double dot(const Vec2& o) const { return x * o.x + y * o.y; }
    double cross(const Vec2& o) const { return x * o.y - y * o.x; }
    double len() const { return std::hypot(x, y); }
    Vec2 norm() const { double l = len(); return (l > 1e-12) ? Vec2(x / l, y / l) : Vec2(1, 0); }
    Vec2 perp() const { return {-y, x}; }
};

struct Vec3 {
    double x = 0, y = 0, z = 0;
    Vec3() = default;
    Vec3(double x_, double y_, double z_) : x(x_), y(y_), z(z_) {}
    Vec3 operator+(const Vec3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(const Vec3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator-() const { return {-x, -y, -z}; }
    Vec3 operator*(double s) const { return {x * s, y * s, z * s}; }
    Vec3 operator/(double s) const { return {x / s, y / s, z / s}; }
    double dot(const Vec3& o) const { return x * o.x + y * o.y + z * o.z; }
    Vec3 cross(const Vec3& o) const {
        return {y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x};
    }
    double len2() const { return x * x + y * y + z * z; }
    double len() const { return std::sqrt(len2()); }
    Vec3 norm() const {
        double l = len();
        return (l > 1e-12) ? (*this / l) : Vec3(0, 0, 1);
    }
};

struct Tri { int a, b, c; };

struct Mesh {
    std::string name;
    std::vector<Vec3> verts;
    std::vector<Tri> tris;

    int addVert(const Vec3& v) { verts.push_back(v); return (int)verts.size() - 1; }
    void addTri(int a, int b, int c) {
        if (a == b || b == c || c == a) return;
        Vec3 ab = verts[b] - verts[a], ac = verts[c] - verts[a];
        if (ab.cross(ac).len2() < 1e-18) return;
        tris.push_back({a, b, c});
    }
    void addQuad(int a, int b, int c, int d) { addTri(a, b, c); addTri(a, c, d); }
    void append(const Mesh& other, const Vec3& offset = {0, 0, 0}) {
        int base = (int)verts.size();
        verts.reserve(verts.size() + other.verts.size());
        for (const auto& v : other.verts) verts.push_back(v + offset);
        tris.reserve(tris.size() + other.tris.size());
        for (const auto& t : other.tris) tris.push_back({t.a + base, t.b + base, t.c + base});
    }
    void transform(const std::function<Vec3(const Vec3&)>& fn) { for (auto& v : verts) v = fn(v); }
};

struct MeshStats {
    int numVerts = 0, numTris = 0, boundaryEdges = 0, nonManifoldEdges = 0, degenerateTris = 0;
    double volumeMm3 = 0, surfaceAreaMm2 = 0;
    Vec3 minPt{1e9, 1e9, 1e9}, maxPt{-1e9, -1e9, -1e9}, centroid{0, 0, 0};
    double maxOverhangDeg = 0, pctAreaOver45 = 0, pctAreaOver55 = 0;
};

static Mesh weldVertices(const Mesh& in, double eps = 1e-4) {
    Mesh out; out.name = in.name;
    double inv = 1.0 / eps;
    struct Key { int64_t x, y, z; bool operator==(const Key& o) const { return x == o.x && y == o.y && z == o.z; } };
    struct KeyHash { size_t operator()(const Key& k) const { return (size_t)((uint64_t)k.x * 73856093ULL ^ (uint64_t)k.y * 19349663ULL ^ (uint64_t)k.z * 83492791ULL); } };
    std::unordered_map<Key, int, KeyHash> map; map.reserve(in.verts.size());
    std::vector<int> remap(in.verts.size());
    for (size_t i = 0; i < in.verts.size(); ++i) {
        Key k{(int64_t)std::llround(in.verts[i].x * inv), (int64_t)std::llround(in.verts[i].y * inv), (int64_t)std::llround(in.verts[i].z * inv)};
        auto it = map.find(k);
        if (it == map.end()) { int id = (int)out.verts.size(); out.verts.push_back(in.verts[i]); map[k] = id; remap[i] = id; }
        else remap[i] = it->second;
    }
    for (const auto& t : in.tris) { int a = remap[t.a], b = remap[t.b], c = remap[t.c]; if (a != b && b != c && c != a) out.addTri(a, b, c); }
    return out;
}

static MeshStats analyzeMesh(const Mesh& m, double ignoreBottomZ = -1e9) {
    MeshStats s; s.numVerts = (int)m.verts.size(); s.numTris = (int)m.tris.size();
    for (const auto& v : m.verts) {
        s.minPt.x = std::min(s.minPt.x, v.x); s.minPt.y = std::min(s.minPt.y, v.y); s.minPt.z = std::min(s.minPt.z, v.z);
        s.maxPt.x = std::max(s.maxPt.x, v.x); s.maxPt.y = std::max(s.maxPt.y, v.y); s.maxPt.z = std::max(s.maxPt.z, v.z);
    }
    if (ignoreBottomZ < -1e8) ignoreBottomZ = s.minPt.z + 0.5;
    struct EdgeKey { int u, v; bool operator==(const EdgeKey& o) const { return u == o.u && v == o.v; } };
    struct EdgeHash { size_t operator()(const EdgeKey& e) const { return ((uint64_t)(uint32_t)e.u << 32) | (uint32_t)e.v; } };
    std::unordered_map<EdgeKey, int, EdgeHash> directedCount; directedCount.reserve(m.tris.size() * 3);
    double vol6 = 0, areaOver45 = 0, areaOver55 = 0; Vec3 weightedCentroid{0, 0, 0};
    for (const auto& t : m.tris) {
        const Vec3 &a = m.verts[t.a], &b = m.verts[t.b], &c = m.verts[t.c];
        Vec3 cross = (b - a).cross(c - a); double area2 = cross.len();
        if (area2 < 1e-12) { s.degenerateTris++; continue; }
        double area = 0.5 * area2; s.surfaceAreaMm2 += area;
        double tetVol6 = a.dot(b.cross(c)); vol6 += tetVol6;
        weightedCentroid = weightedCentroid + (a + b + c) * (tetVol6 * 0.25);
        Vec3 n = cross / area2; double triZ = (a.z + b.z + c.z) / 3.0;
        if (n.z < -1e-4 && triZ > ignoreBottomZ) {
            double ohDeg = std::asin(std::clamp(-n.z, 0.0, 1.0)) * 180.0 / PI;
            if (ohDeg > s.maxOverhangDeg) s.maxOverhangDeg = ohDeg;
            if (ohDeg > 45.0) areaOver45 += area;
            if (ohDeg > 55.0) areaOver55 += area;
        }
        directedCount[{t.a, t.b}]++; directedCount[{t.b, t.c}]++; directedCount[{t.c, t.a}]++;
    }
    s.volumeMm3 = vol6 / 6.0;
    if (std::abs(vol6) > 1e-9) s.centroid = weightedCentroid / vol6;
    if (s.surfaceAreaMm2 > 1e-9) { s.pctAreaOver45 = 100.0 * areaOver45 / s.surfaceAreaMm2; s.pctAreaOver55 = 100.0 * areaOver55 / s.surfaceAreaMm2; }
    for (const auto& kv : directedCount) {
        int fwd = kv.second; auto revIt = directedCount.find({kv.first.v, kv.first.u});
        int rev = (revIt == directedCount.end()) ? 0 : revIt->second;
        if (fwd == 1 && rev == 1) continue;
        if (fwd == 1 && rev == 0) s.boundaryEdges++; else s.nonManifoldEdges++;
    }
    return s;
}

static bool writeBinarySTL(const std::string& path, const Mesh& m) {
    std::ofstream f(path, std::ios::binary); if (!f) return false;
    char header[80] = {}; std::snprintf(header, sizeof(header), "Melpolder Family Block Letters - %s", m.name.c_str());
    f.write(header, 80); uint32_t count = (uint32_t)m.tris.size(); f.write(reinterpret_cast<const char*>(&count), 4);
    for (const auto& t : m.tris) {
        const Vec3 &a = m.verts[t.a], &b = m.verts[t.b], &c = m.verts[t.c];
        Vec3 n = (b - a).cross(c - a).norm();
        float data[12] = {(float)n.x,(float)n.y,(float)n.z,(float)a.x,(float)a.y,(float)a.z,(float)b.x,(float)b.y,(float)b.z,(float)c.x,(float)c.y,(float)c.z};
        f.write(reinterpret_cast<const char*>(data), 48); uint16_t attr = 0; f.write(reinterpret_cast<const char*>(&attr), 2);
    }
    return true;
}

// ============================================================================
// 2D Polygons, CoreText Block-Letter Extraction & Watertight Beveled Extrusions
// ============================================================================

using Poly2D = std::vector<Vec2>;

static double polySignedArea(const Poly2D& p) {
    double a = 0; size_t n = p.size();
    for (size_t i = 0; i < n; ++i) a += p[i].x * p[(i + 1) % n].y - p[(i + 1) % n].x * p[i].y;
    return 0.5 * a;
}
static bool pointInPoly(const Vec2& pt, const Poly2D& poly) {
    bool inside = false; size_t n = poly.size();
    for (size_t i = 0, j = n - 1; i < n; j = i++) {
        const Vec2 &pi = poly[i], &pj = poly[j];
        if (((pi.y > pt.y) != (pj.y > pt.y)) && (pt.x < (pj.x - pi.x) * (pt.y - pi.y) / (pj.y - pi.y + 1e-30) + pi.x)) inside = !inside;
    }
    return inside;
}
static Poly2D cleanPoly(const Poly2D& in, double eps = 1e-4) {
    Poly2D out;
    for (const auto& p : in) if (out.empty() || (p - out.back()).len() > eps) out.push_back(p);
    while (out.size() > 1 && (out.front() - out.back()).len() <= eps) out.pop_back();
    bool changed = true;
    while (changed && out.size() >= 3) {
        changed = false; Poly2D next; size_t n = out.size();
        for (size_t i = 0; i < n; ++i) {
            const Vec2 &prev = out[(i + n - 1) % n], &curr = out[i], &nxt = out[(i + 1) % n];
            Vec2 d1 = curr - prev, d2 = nxt - curr; double l1 = d1.len(), l2 = d2.len();
            if (l1 < eps || l2 < eps) { changed = true; continue; }
            if (std::abs(d1.cross(d2)) < 1e-7 * l1 * l2 && d1.dot(d2) > 0) { changed = true; continue; }
            next.push_back(curr);
        }
        out = std::move(next);
    }
    return out;
}
static bool pointInTriangle2D(const Vec2& p, const Vec2& a, const Vec2& b, const Vec2& c) {
    return ((b - a).cross(p - a) >= -1e-11 && (c - b).cross(p - b) >= -1e-11 && (a - c).cross(p - c) >= -1e-11);
}
static std::vector<std::array<int, 3>> earClipSimple(const Poly2D& poly) {
    std::vector<std::array<int, 3>> tris; int n = (int)poly.size(); if (n < 3) return tris;
    std::vector<int> idx(n); std::iota(idx.begin(), idx.end(), 0); int guard = n * n * 2;
    while (idx.size() > 3 && guard-- > 0) {
        bool clipped = false; int m = (int)idx.size();
        for (int i = 0; i < m; ++i) {
            int ia = idx[(i + m - 1) % m], ib = idx[i], ic = idx[(i + 1) % m];
            const Vec2 &a = poly[ia], &b = poly[ib], &c = poly[ic];
            if ((b - a).cross(c - a) <= 1e-12) continue;
            bool containsOther = false;
            for (int j = 0; j < m; ++j) {
                int ij = idx[j]; if (ij == ia || ij == ib || ij == ic) continue;
                const Vec2& p = poly[ij];
                if ((p - a).len() < 1e-8 || (p - b).len() < 1e-8 || (p - c).len() < 1e-8) continue;
                if (pointInTriangle2D(p, a, b, c)) { containsOther = true; break; }
            }
            if (!containsOther) { tris.push_back({ia, ib, ic}); idx.erase(idx.begin() + i); clipped = true; break; }
        }
        if (!clipped) {
            int bestI = -1; double bestCross = -1e18;
            for (int i = 0; i < m; ++i) {
                int ia = idx[(i + m - 1) % m], ib = idx[i], ic = idx[(i + 1) % m];
                double cr = (poly[ib] - poly[ia]).cross(poly[ic] - poly[ia]);
                if (cr > bestCross) { bestCross = cr; bestI = i; }
            }
            if (bestI >= 0) {
                int ia = idx[(bestI + m - 1) % m], ib = idx[bestI], ic = idx[(bestI + 1) % m];
                if (bestCross > 1e-12) tris.push_back({ia, ib, ic});
                idx.erase(idx.begin() + bestI);
            } else break;
        }
    }
    if (idx.size() == 3 && (poly[idx[1]] - poly[idx[0]]).cross(poly[idx[2]] - poly[idx[0]]) > 1e-12)
        tris.push_back({idx[0], idx[1], idx[2]});
    return tris;
}
static Poly2D mergeHoleIntoOuter(const Poly2D& outer, const Poly2D& hole) {
    int mIdx = 0;
    for (int i = 1; i < (int)hole.size(); ++i)
        if (hole[i].x > hole[mIdx].x || (hole[i].x == hole[mIdx].x && hole[i].y > hole[mIdx].y)) mIdx = i;
    Vec2 M = hole[mIdx]; double bestX = 1e18; int bestEdge = -1, n = (int)outer.size();
    for (int i = 0; i < n; ++i) {
        Vec2 a = outer[i], b = outer[(i + 1) % n];
        if ((a.y > M.y) == (b.y > M.y)) { if (std::abs(a.y - M.y) < 1e-10 && a.x >= M.x && a.x < bestX) { bestX = a.x; bestEdge = i; } continue; }
        double ix = a.x + ((M.y - a.y) / (b.y - a.y)) * (b.x - a.x);
        if (ix >= M.x - 1e-10 && ix < bestX) { bestX = ix; bestEdge = i; }
    }
    if (bestEdge < 0) return outer;
    Vec2 I(bestX, M.y), ea = outer[bestEdge], eb = outer[(bestEdge + 1) % n];
    int pIdx = (ea.x >= eb.x) ? bestEdge : ((bestEdge + 1) % n); Vec2 P = outer[pIdx];
    int bestVert = pIdx; double bestAngle = 1e18; bool foundReflex = false;
    Vec2 mipA = M, mipB = I, mipC = P; if ((mipB - mipA).cross(mipC - mipA) < 0) std::swap(mipB, mipC);
    for (int i = 0; i < n; ++i) {
        if (i == pIdx) continue;
        Vec2 prev = outer[(i + n - 1) % n], curr = outer[i], nxt = outer[(i + 1) % n];
        if ((curr - prev).cross(nxt - curr) >= 0 || curr.x < M.x - 1e-9) continue;
        if (pointInTriangle2D(curr, mipA, mipB, mipC)) {
            double ang = std::abs(std::atan2(curr.y - M.y, curr.x - M.x));
            if (!foundReflex || ang < bestAngle || (std::abs(ang - bestAngle) < 1e-9 && (curr - M).len() < (outer[bestVert] - M).len())) {
                foundReflex = true; bestAngle = ang; bestVert = i;
            }
        }
    }
    Poly2D merged; merged.reserve(outer.size() + hole.size() + 2);
    for (int i = 0; i <= bestVert; ++i) merged.push_back(outer[i]);
    for (int i = 0; i < (int)hole.size(); ++i) merged.push_back(hole[(mIdx + i) % hole.size()]);
    merged.push_back(hole[mIdx]);
    for (int i = bestVert; i < n; ++i) merged.push_back(outer[i]);
    return merged;
}

static void extrudePolygons2D(Mesh& out, const std::vector<Poly2D>& rawPolys, double z0, double z1) {
    std::vector<Poly2D> polys;
    for (const auto& rp : rawPolys) { Poly2D cp = cleanPoly(rp, 1e-4); if (cp.size() >= 3 && std::abs(polySignedArea(cp)) > 1e-5) polys.push_back(std::move(cp)); }
    if (polys.empty()) return;
    int N = (int)polys.size(); std::vector<int> depth(N, 0), parent(N, -1); std::vector<double> absArea(N, 0);
    for (int i = 0; i < N; ++i) absArea[i] = std::abs(polySignedArea(polys[i]));
    for (int i = 0; i < N; ++i) {
        double bestParentArea = 1e30;
        for (int j = 0; j < N; ++j) {
            if (i == j || absArea[j] <= absArea[i]) continue;
            if (pointInPoly(polys[i][0], polys[j])) { depth[i]++; if (absArea[j] < bestParentArea) { bestParentArea = absArea[j]; parent[i] = j; } }
        }
    }
    std::map<int, std::vector<int>> children;
    for (int i = 0; i < N; ++i) if (depth[i] % 2 == 1 && parent[i] >= 0) children[parent[i]].push_back(i);
    for (int i = 0; i < N; ++i) {
        if (depth[i] % 2 != 0) continue;
        Poly2D outer = polys[i]; if (polySignedArea(outer) < 0) std::reverse(outer.begin(), outer.end());
        std::vector<Poly2D> holes;
        for (int hIdx : children[i]) { Poly2D h = polys[hIdx]; if (polySignedArea(h) > 0) std::reverse(h.begin(), h.end()); holes.push_back(std::move(h)); }
        std::sort(holes.begin(), holes.end(), [](const Poly2D& a, const Poly2D& b) {
            double ma = -1e18, mb = -1e18; for (const auto& p : a) ma = std::max(ma, p.x); for (const auto& p : b) mb = std::max(mb, p.x); return ma > mb;
        });
        auto addSideWalls = [&](const Poly2D& loop) {
            int m = (int)loop.size(); std::vector<int> bIdx(m), tIdx(m);
            for (int k = 0; k < m; ++k) { bIdx[k] = out.addVert({loop[k].x, loop[k].y, z0}); tIdx[k] = out.addVert({loop[k].x, loop[k].y, z1}); }
            for (int k = 0; k < m; ++k) { int kn = (k + 1) % m; out.addQuad(bIdx[k], bIdx[kn], tIdx[kn], tIdx[k]); }
        };
        addSideWalls(outer); for (const auto& h : holes) addSideWalls(h);
        Poly2D merged = outer; for (const auto& h : holes) merged = mergeHoleIntoOuter(merged, h);
        auto capTris = earClipSimple(merged);
        int baseTop = (int)out.verts.size(); for (const auto& p : merged) out.addVert({p.x, p.y, z1});
        int baseBot = (int)out.verts.size(); for (const auto& p : merged) out.addVert({p.x, p.y, z0});
        for (const auto& t : capTris) { out.addTri(baseTop + t[0], baseTop + t[1], baseTop + t[2]); out.addTri(baseBot + t[0], baseBot + t[2], baseBot + t[1]); }
    }
}

// Loft a closed simple CCW polygon across multiple (inset_ring, z) slices — 100% watertight & 0-overhang when top bevels taper inward!
static void loftSimpleLoopRings(Mesh& out, const std::vector<Poly2D>& rings, const std::vector<double>& zs) {
    int R = (int)rings.size();
    if (R < 2) return;
    int m = (int)rings[0].size();
    std::vector<std::vector<int>> idx(R, std::vector<int>(m));
    for (int r = 0; r < R; ++r) {
        for (int i = 0; i < m; ++i) {
            const Vec2& p = rings[r][i];
            idx[r][i] = out.addVert({p.x, p.y, zs[r]});
        }
    }
    for (int r = 0; r < R - 1; ++r) {
        for (int i = 0; i < m; ++i) {
            int in = (i + 1) % m;
            out.addQuad(idx[r][i], idx[r][in], idx[r + 1][in], idx[r + 1][i]);
        }
    }
    // Cap bottom (ring 0) and top (ring R-1) via ear clipping so non-convex loops work flawlessly!
    auto botTris = earClipSimple(rings[0]);
    for (const auto& t : botTris) out.addTri(idx[0][t[0]], idx[0][t[2]], idx[0][t[1]]);
    auto topTris = earClipSimple(rings[R - 1]);
    for (const auto& t : topTris) out.addTri(idx[R - 1][t[0]], idx[R - 1][t[1]], idx[R - 1][t[2]]);
}

static Poly2D makeRoundedRect(double w, double h, double r, int cornerSegs = 10, Vec2 center = {0, 0}) {
    Poly2D p; double hw = 0.5 * w, hh = 0.5 * h; r = std::min(r, std::min(hw - 1e-4, hh - 1e-4));
    Vec2 centers[4] = {{hw - r, hh - r}, {-hw + r, hh - r}, {-hw + r, -hh + r}, {hw - r, -hh + r}};
    double startAngles[4] = {0.0, 0.5 * PI, PI, 1.5 * PI};
    for (int c = 0; c < 4; ++c) for (int i = 0; i <= cornerSegs; ++i) {
        double a = startAngles[c] + (0.5 * PI) * i / cornerSegs;
        p.push_back({center.x + centers[c].x + r * std::cos(a), center.y + centers[c].y + r * std::sin(a)});
    }
    return p; // preserve exact vertex count (4*(cornerSegs+1)) for ring lofting
}

// Beveled rounded-rectangle solid: dead-flat back at z0 (0 deg overhang!), crisp inward top chamfer at z1
static void addBeveledRoundedBlock(Mesh& out, Vec2 center, double w, double h, double r,
                                   double z0, double z1, double topBevel = 1.0, int cornerSegs = 8) {
    double b = std::min(topBevel, std::min(0.25 * w, std::min(0.25 * h, 0.45 * (z1 - z0))));
    Poly2D full = makeRoundedRect(w, h, r, cornerSegs, center);
    Poly2D top  = makeRoundedRect(w - 2.0 * b, h - 2.0 * b, std::max(0.4, r - b), cornerSegs, center);
    loftSimpleLoopRings(out, {full, full, top}, {z0, z1 - b, z1});
}

// Beveled hollow frame (for the 3 Locking Keystone borders) — 100% watertight
static void addBeveledFrame(Mesh& out, Vec2 center, double outerW, double outerH, double outerR,
                            double wallThick, double z0, double z1) {
    Poly2D outer = cleanPoly(makeRoundedRect(outerW, outerH, outerR, 10, center));
    Poly2D inner = cleanPoly(makeRoundedRect(outerW - 2.0 * wallThick, outerH - 2.0 * wallThick,
                                             std::max(0.5, outerR - wallThick), 10, center));
    std::reverse(inner.begin(), inner.end());
    extrudePolygons2D(out, {outer, inner}, z0, z1);
}

// Smooth beveled cubic Bezier ribbon strip — dead-flat at z0, crisp 45-deg inward chamfer on top at z1!
struct BezierCurve2D {
    Vec2 p0, p1, p2, p3;
    Vec2 eval(double t) const {
        double u = 1.0 - t;
        return p0*(u*u*u) + p1*(3*u*u*t) + p2*(3*u*t*t) + p3*(t*t*t);
    }
    Vec2 deriv(double t) const {
        double u = 1.0 - t;
        return (p1 - p0)*(3*u*u) + (p2 - p1)*(6*u*t) + (p3 - p2)*(3*t*t);
    }
};

static Poly2D makeRibbonLoop(const BezierCurve2D& c, int segs,
                             std::function<double(double)> halfWidthFn, double endShrink = 0.0) {
    Poly2D leftSide, rightSide;
    leftSide.reserve(segs + 1); rightSide.reserve(segs + 1);
    for (int i = 0; i <= segs; ++i) {
        double t = (double)i / segs;
        Vec2 pt = c.eval(t);
        Vec2 tan = c.deriv(t).norm();
        Vec2 nrm = tan.perp();
        double hw = std::max(0.4, halfWidthFn(t) - endShrink);
        // Slightly inset along tangent at endpoints if beveling top
        if (i == 0 && endShrink > 0) pt = pt + tan * endShrink;
        if (i == segs && endShrink > 0) pt = pt - tan * endShrink;
        rightSide.push_back(pt - nrm * hw);
        leftSide.push_back(pt + nrm * hw);
    }
    Poly2D loop;
    loop.reserve(2 * (segs + 1));
    for (int i = 0; i <= segs; ++i) loop.push_back(rightSide[i]);
    for (int i = segs; i >= 0; --i) loop.push_back(leftSide[i]);
    if (polySignedArea(loop) < 0) std::reverse(loop.begin(), loop.end());
    return loop;
}

static void addBeveledRibbon(Mesh& out, const BezierCurve2D& c, int segs,
                             std::function<double(double)> halfWidthFn,
                             double z0, double z1, double topBevel = 1.1) {
    double b = std::min(topBevel, 0.45 * (z1 - z0));
    Poly2D bot = makeRibbonLoop(c, segs, halfWidthFn, 0.0);
    Poly2D top = makeRibbonLoop(c, segs, halfWidthFn, b);
    loftSimpleLoopRings(out, {bot, bot, top}, {z0, z1 - b, z1});
}

static Poly2D makeTaperedRule(double x0, double x1, double cy, double halfHMax, double halfHMin) {
    Poly2D p; int segs = 24;
    for (int i = 0; i <= segs; ++i) { double t = (double)i / segs; p.push_back({x0 + (x1 - x0) * t, cy - (halfHMin + (halfHMax - halfHMin) * std::pow(std::sin(PI * t), 0.7))}); }
    for (int i = segs; i >= 0; --i) { double t = (double)i / segs; p.push_back({x0 + (x1 - x0) * t, cy + (halfHMin + (halfHMax - halfHMin) * std::pow(std::sin(PI * t), 0.7))}); }
    return cleanPoly(p);
}

static Poly2D makeDiamond(Vec2 c, double rx, double ry) {
    return {{c.x + rx, c.y}, {c.x, c.y + ry}, {c.x - rx, c.y}, {c.x, c.y - ry}};
}

// CoreText extraction
struct PathCollector {
    std::vector<Poly2D> polys; Poly2D current; Vec2 curPt{0, 0}, startPt{0, 0}; bool hasStart = false; double scale = 1.0; Vec2 offset{0, 0};
    void addPt(const Vec2& p) { Vec2 sp = p * scale + offset; if (current.empty() || (sp - current.back()).len() > 1e-4) current.push_back(sp); }
    void closeSubpath() { if (current.size() >= 3) polys.push_back(std::move(current)); current.clear(); hasStart = false; }
};
static void cgPathApplier(void* info, const CGPathElement* el) {
    auto* c = reinterpret_cast<PathCollector*>(info); auto toV = [](CGPoint p) { return Vec2(p.x, p.y); };
    switch (el->type) {
        case kCGPathElementMoveToPoint: { if (!c->current.empty()) c->closeSubpath(); Vec2 p = toV(el->points[0]); c->curPt = p; c->startPt = p; c->hasStart = true; c->addPt(p); break; }
        case kCGPathElementAddLineToPoint: { Vec2 p = toV(el->points[0]); c->addPt(p); c->curPt = p; break; }
        case kCGPathElementAddQuadCurveToPoint: { Vec2 p0 = c->curPt, p1 = toV(el->points[0]), p2 = toV(el->points[1]); for (int i = 1; i <= 10; ++i) { double t = i / 10.0, u = 1.0 - t; c->addPt(p0*(u*u)+p1*(2*u*t)+p2*(t*t)); } c->curPt = p2; break; }
        case kCGPathElementAddCurveToPoint: { Vec2 p0 = c->curPt, p1 = toV(el->points[0]), p2 = toV(el->points[1]), p3 = toV(el->points[2]); for (int i = 1; i <= 12; ++i) { double t = i / 12.0, u = 1.0 - t; c->addPt(p0*(u*u*u)+p1*(3*u*u*t)+p2*(3*u*t*t)+p3*(t*t*t)); } c->curPt = p3; break; }
        case kCGPathElementCloseSubpath: c->closeSubpath(); break;
    }
}
struct TextLayoutResult { std::vector<std::vector<Poly2D>> glyphPolys; double minX = 1e9, maxX = -1e9, minY = 1e9, maxY = -1e9; };
static TextLayoutResult extractTextPolys(const std::string& text, const std::string& fontName, double fontSizeMm, double trackingMm = 0.0) {
    TextLayoutResult res;
    @autoreleasepool {
        double refPt = 100.0, scale = fontSizeMm / refPt;
        CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)[NSString stringWithUTF8String:fontName.c_str()], refPt, NULL);
        NSMutableDictionary* attrs = [NSMutableDictionary dictionary]; attrs[(id)kCTFontAttributeName] = (__bridge id)font;
        if (std::abs(trackingMm) > 1e-6) attrs[(id)kCTKernAttributeName] = @(trackingMm / scale);
        NSAttributedString* attrStr = [[NSAttributedString alloc] initWithString:[NSString stringWithUTF8String:text.c_str()] attributes:attrs];
        CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attrStr);
        CFArrayRef runs = CTLineGetGlyphRuns(line);
        for (CFIndex r = 0; r < CFArrayGetCount(runs); ++r) {
            CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, r); CFIndex gCount = CTRunGetGlyphCount(run);
            std::vector<CGGlyph> glyphs(gCount); std::vector<CGPoint> positions(gCount);
            CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs.data()); CTRunGetPositions(run, CFRangeMake(0, 0), positions.data());
            NSDictionary* runAttrs = (__bridge NSDictionary*)CTRunGetAttributes(run);
            CTFontRef runFont = (__bridge CTFontRef)runAttrs[(id)kCTFontAttributeName]; if (!runFont) runFont = font;
            for (CFIndex g = 0; g < gCount; ++g) {
                CGPathRef path = CTFontCreatePathForGlyph(runFont, glyphs[g], NULL); if (!path) continue;
                PathCollector pc; pc.scale = scale; pc.offset = Vec2(positions[g].x * scale, positions[g].y * scale);
                CGPathApply(path, &pc, cgPathApplier); if (!pc.current.empty()) pc.closeSubpath(); CGPathRelease(path);
                if (!pc.polys.empty()) {
                    for (const auto& poly : pc.polys) for (const auto& pt : poly) {
                        res.minX = std::min(res.minX, pt.x); res.maxX = std::max(res.maxX, pt.x);
                        res.minY = std::min(res.minY, pt.y); res.maxY = std::max(res.maxY, pt.y);
                    }
                    res.glyphPolys.push_back(std::move(pc.polys));
                }
            }
        }
        CFRelease(line); CFRelease(font);
    }
    return res;
}
static double addCenteredTextToMesh(Mesh& out, const std::string& text, const std::string& fontName,
                                    double fontSizeMm, double trackingMm, double centerX, double centerY, double z0, double z1) {
    TextLayoutResult layout = extractTextPolys(text, fontName, fontSizeMm, trackingMm);
    if (layout.glyphPolys.empty()) return 0.0;
    Vec2 shift(centerX - 0.5 * (layout.minX + layout.maxX), centerY - 0.5 * (layout.minY + layout.maxY));
    for (auto& gPolys : layout.glyphPolys) { for (auto& p : gPolys) for (auto& v : p) v = v + shift; extrudePolygons2D(out, gPolys, z0, z1); }
    return (layout.maxX - layout.minX);
}

// ============================================================================
// BVH Studio Raytracer
// ============================================================================

struct Material { Vec3 albedo; double roughness; double metallic; };
struct RenderTri { Vec3 a, b, c, na, nb, nc, faceN, bmin, bmax, cent; int matId; };
struct BVHNode { Vec3 bmin{1e18, 1e18, 1e18}, bmax{-1e18, -1e18, -1e18}; int left = -1, right = -1, start = 0, count = 0; };

struct StudioScene {
    std::vector<Material> mats; std::vector<RenderTri> tris; std::vector<BVHNode> nodes;
    double floorZ = 0.0; bool drawBuildPlate = false;

    void addMesh(const Mesh& m, int matId, bool smoothNormals = false) {
        std::vector<Vec3> vNorm(m.verts.size(), {0, 0, 0});
        for (const auto& t : m.tris) {
            Vec3 fn = (m.verts[t.b] - m.verts[t.a]).cross(m.verts[t.c] - m.verts[t.a]);
            vNorm[t.a] = vNorm[t.a] + fn; vNorm[t.b] = vNorm[t.b] + fn; vNorm[t.c] = vNorm[t.c] + fn;
        }
        for (auto& n : vNorm) n = n.norm();
        for (const auto& t : m.tris) {
            RenderTri rt; rt.a = m.verts[t.a]; rt.b = m.verts[t.b]; rt.c = m.verts[t.c];
            rt.faceN = (rt.b - rt.a).cross(rt.c - rt.a).norm();
            if (smoothNormals) {
                auto pickN = [&](const Vec3& vn) { return (vn.dot(rt.faceN) > 0.65) ? vn : rt.faceN; };
                rt.na = pickN(vNorm[t.a]); rt.nb = pickN(vNorm[t.b]); rt.nc = pickN(vNorm[t.c]);
            } else { rt.na = rt.nb = rt.nc = rt.faceN; }
            rt.bmin = {std::min({rt.a.x, rt.b.x, rt.c.x}), std::min({rt.a.y, rt.b.y, rt.c.y}), std::min({rt.a.z, rt.b.z, rt.c.z})};
            rt.bmax = {std::max({rt.a.x, rt.b.x, rt.c.x}), std::max({rt.a.y, rt.b.y, rt.c.y}), std::max({rt.a.z, rt.b.z, rt.c.z})};
            rt.cent = (rt.a + rt.b + rt.c) / 3.0; rt.matId = matId; tris.push_back(rt);
        }
    }
    int buildBVHRec(int start, int count) {
        int nodeId = (int)nodes.size(); nodes.push_back({});
        Vec3 bmin{1e18, 1e18, 1e18}, bmax{-1e18, -1e18, -1e18};
        for (int i = start; i < start + count; ++i) {
            bmin.x = std::min(bmin.x, tris[i].bmin.x); bmin.y = std::min(bmin.y, tris[i].bmin.y); bmin.z = std::min(bmin.z, tris[i].bmin.z);
            bmax.x = std::max(bmax.x, tris[i].bmax.x); bmax.y = std::max(bmax.y, tris[i].bmax.y); bmax.z = std::max(bmax.z, tris[i].bmax.z);
        }
        nodes[nodeId].bmin = bmin; nodes[nodeId].bmax = bmax;
        if (count <= 6) { nodes[nodeId].start = start; nodes[nodeId].count = count; return nodeId; }
        Vec3 ext = bmax - bmin; int axis = (ext.x >= ext.y && ext.x >= ext.z) ? 0 : ((ext.y >= ext.z) ? 1 : 2);
        int mid = start + count / 2;
        std::nth_element(tris.begin() + start, tris.begin() + mid, tris.begin() + start + count,
                         [axis](const RenderTri& l, const RenderTri& r) { return axis == 0 ? (l.cent.x < r.cent.x) : (axis == 1 ? (l.cent.y < r.cent.y) : (l.cent.z < r.cent.z)); });
        int left = buildBVHRec(start, mid - start), right = buildBVHRec(mid, start + count - mid);
        nodes[nodeId].left = left; nodes[nodeId].right = right; return nodeId;
    }
    void buildBVH() { nodes.clear(); nodes.reserve(tris.size() * 2); if (!tris.empty()) buildBVHRec(0, (int)tris.size()); }
    static bool intersectAABB(const Vec3& o, const Vec3& invD, const Vec3& bmin, const Vec3& bmax, double tMax) {
        double tx1 = (bmin.x - o.x) * invD.x, tx2 = (bmax.x - o.x) * invD.x, tmin = std::min(tx1, tx2), tmax = std::max(tx1, tx2);
        double ty1 = (bmin.y - o.y) * invD.y, ty2 = (bmax.y - o.y) * invD.y; tmin = std::max(tmin, std::min(ty1, ty2)); tmax = std::min(tmax, std::max(ty1, ty2));
        double tz1 = (bmin.z - o.z) * invD.z, tz2 = (bmax.z - o.z) * invD.z; tmin = std::max(tmin, std::min(tz1, tz2)); tmax = std::min(tmax, std::max(tz1, tz2));
        return tmax >= std::max(0.0, tmin) && tmin < tMax;
    }
    struct Hit { double t = 1e18; Vec3 pos, normal; int matId = -1; bool isFloor = false; };
    bool intersectBVH(const Vec3& o, const Vec3& d, Hit& hit, bool anyHit = false) const {
        if (nodes.empty()) return false;
        Vec3 invD{1.0 / (std::abs(d.x) > 1e-12 ? d.x : 1e-12), 1.0 / (std::abs(d.y) > 1e-12 ? d.y : 1e-12), 1.0 / (std::abs(d.z) > 1e-12 ? d.z : 1e-12)};
        int stack[64], sp = 0; stack[sp++] = 0; bool found = false;
        while (sp > 0) {
            const BVHNode& nd = nodes[stack[--sp]]; if (!intersectAABB(o, invD, nd.bmin, nd.bmax, hit.t)) continue;
            if (nd.count > 0) {
                for (int i = nd.start; i < nd.start + nd.count; ++i) {
                    const RenderTri& tr = tris[i]; Vec3 e1 = tr.b - tr.a, e2 = tr.c - tr.a, pvec = d.cross(e2);
                    double det = e1.dot(pvec); if (std::abs(det) < 1e-12) continue;
                    double invDet = 1.0 / det; Vec3 tvec = o - tr.a; double u = tvec.dot(pvec) * invDet; if (u < 0.0 || u > 1.0) continue;
                    Vec3 qvec = tvec.cross(e1); double v = d.dot(qvec) * invDet; if (v < 0.0 || u + v > 1.0) continue;
                    double t = e2.dot(qvec) * invDet;
                    if (t > 1e-4 && t < hit.t) {
                        hit.t = t; hit.pos = o + d * t; double w = 1.0 - u - v;
                        Vec3 n = (tr.na * w + tr.nb * u + tr.nc * v).norm(); if (n.dot(d) > 0) n = -n;
                        hit.normal = n; hit.matId = tr.matId; hit.isFloor = false; found = true; if (anyHit) return true;
                    }
                }
            } else { if (nd.left >= 0) stack[sp++] = nd.left; if (nd.right >= 0) stack[sp++] = nd.right; }
        }
        return found;
    }
    Vec3 shade(const Vec3& o, const Vec3& d) const {
        Hit hit; intersectBVH(o, d, hit, false);
        if (d.z < -1e-6) { double tf = (floorZ - o.z) / d.z; if (tf > 1e-4 && tf < hit.t) { hit.t = tf; hit.pos = o + d * tf; hit.normal = {0, 0, 1}; hit.isFloor = true; } }
        if (hit.t > 1e17) { double g = std::clamp(0.5 * (d.z + 0.45), 0.0, 1.0); return Vec3(0.93, 0.92, 0.90) * (1.0 - g) + Vec3(0.80, 0.82, 0.86) * g; }
        Vec3 baseColor; double rough = 0.35, metal = 0.0;
        if (hit.isFloor) {
            if (drawBuildPlate) {
                bool onPlate = (std::abs(hit.pos.x) <= 128.0 && std::abs(hit.pos.y) <= 128.0);
                if (onPlate) {
                    bool border = (std::abs(hit.pos.x) > 125.0 || std::abs(hit.pos.y) > 125.0);
                    double gx = std::abs(std::fmod(hit.pos.x + 256.0 + 0.5, 20.0) - 0.5), gy = std::abs(std::fmod(hit.pos.y + 256.0 + 0.5, 20.0) - 0.5);
                    baseColor = border ? Vec3(0.78, 0.62, 0.25) : ((gx < 0.45 || gy < 0.45) ? Vec3(0.26, 0.28, 0.31) : Vec3(0.17, 0.18, 0.20));
                    rough = 0.58;
                } else { baseColor = {0.86, 0.86, 0.87}; rough = 0.85; }
            } else {
                double dist = std::hypot(hit.pos.x, hit.pos.y), fade = std::exp(-dist * dist / (420.0 * 420.0));
                baseColor = Vec3(0.92, 0.91, 0.89) * fade + Vec3(0.84, 0.84, 0.85) * (1.0 - fade); rough = 0.72;
            }
        } else { const Material& mat = mats[hit.matId]; baseColor = mat.albedo; rough = mat.roughness; metal = mat.metallic; }

        struct Light { Vec3 dir; Vec3 color; double intensity; };
        Light lights[3] = {{Vec3(0.48,-0.74,0.68).norm(),{1.00,0.97,0.92},1.34}, {Vec3(-0.70,-0.48,0.52).norm(),{0.88,0.92,1.00},0.56}, {Vec3(-0.15,0.85,0.58).norm(),{1.00,0.95,0.88},0.55}};
        Vec3 V = -d, N = hit.normal, col = baseColor * 0.22;
        double ao = 0.0;
        {
            Vec3 up = (std::abs(N.z) < 0.9) ? Vec3(0, 0, 1) : Vec3(1, 0, 0), tx = up.cross(N).norm(), ty = N.cross(tx);
            Vec3 aoDirs[5] = {N, (N*1.2+tx).norm(), (N*1.2-tx).norm(), (N*1.2+ty).norm(), (N*1.2-ty).norm()};
            for (const auto& ad : aoDirs) { Hit sh; sh.t = 16.0; if (!intersectBVH(hit.pos + N * 0.12, ad, sh, true)) ao += 0.2; }
        }
        col = col * (0.48 + 0.52 * ao);
        for (int li = 0; li < 3; ++li) {
            Vec3 L = lights[li].dir; double ndl = std::max(0.0, N.dot(L)); if (ndl <= 0.0) continue;
            double vis = 1.0;
            if (li == 0) { Hit sh; if (intersectBVH(hit.pos + N * 0.12, L, sh, true)) vis = 0.34; }
            else if (li == 1) { Hit sh; if (intersectBVH(hit.pos + N * 0.12, L, sh, true)) vis = 0.62; }
            Vec3 H = (L + V).norm(); double ndh = std::max(0.0, N.dot(H));
            double shininess = std::clamp(2.0 / (rough * rough * rough * rough + 1e-4) - 2.0, 8.0, 240.0);
            double spec = std::pow(ndh, shininess) * (0.12 + 0.85 * metal) * (1.0 - 0.55 * rough);
            Vec3 diffColor = baseColor * (1.0 - 0.65 * metal), specColor = Vec3(1, 1, 1) * (1.0 - metal) + baseColor * metal;
            Vec3 contrib = (diffColor * (ndl / PI) * 2.4 + specColor * spec) * lights[li].intensity;
            col = col + Vec3(contrib.x * lights[li].color.x, contrib.y * lights[li].color.y, contrib.z * lights[li].color.z) * vis;
        }
        if (metal > 0.2 && !hit.isFloor) {
            Vec3 R = (d - N * (2.0 * d.dot(N))).norm();
            double env = std::clamp(0.45 + 0.55 * R.z, 0.0, 1.0), band = std::pow(std::max(0.0, std::sin(R.x * 3.0 + R.z * 2.5)), 4.0);
            Vec3 envCol = Vec3(1.0, 0.94, 0.80) * (0.28 * env + 0.35 * band);
            col = col + Vec3(envCol.x * baseColor.x, envCol.y * baseColor.y, envCol.z * baseColor.z) * metal;
        }
        auto tone = [](double x) { x = std::max(0.0, x); double y = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14); return std::pow(std::clamp(y, 0.0, 1.0), 1.0 / 2.2); };
        return {tone(col.x), tone(col.y), tone(col.z)};
    }
    void renderPNG(const std::string& path, int W, int H, Vec3 camPos, Vec3 lookAt, double fovDeg, Vec3 upHint = {0, 0, 1}) const {
        Vec3 fwd = (lookAt - camPos).norm(), right = fwd.cross(upHint).norm(), up = right.cross(fwd).norm();
        double halfH = std::tan(fovDeg * 0.5 * PI / 180.0), halfW = halfH * (double)W / (double)H;
        std::vector<uint8_t> rgba(W * H * 4); std::atomic<int> nextRow{0};
        unsigned nThreads = std::max(2u, std::thread::hardware_concurrency()); std::vector<std::thread> threads;
        for (unsigned t = 0; t < nThreads; ++t) {
            threads.emplace_back([&]() {
                while (true) {
                    int y = nextRow.fetch_add(1); if (y >= H) break;
                    for (int x = 0; x < W; ++x) {
                        Vec3 sum{0, 0, 0};
                        for (int sy = 0; sy < 2; ++sy) for (int sx = 0; sx < 2; ++sx) {
                            double u = ((x + 0.25 + 0.5 * sx) / (double)W) * 2.0 - 1.0, v = 1.0 - ((y + 0.25 + 0.5 * sy) / (double)H) * 2.0;
                            sum = sum + shade(camPos, (fwd + right * (u * halfW) + up * (v * halfH)).norm());
                        }
                        Vec3 c = sum * 0.25; int idx = (y * W + x) * 4;
                        rgba[idx+0] = (uint8_t)std::clamp(c.x * 255.0, 0.0, 255.0); rgba[idx+1] = (uint8_t)std::clamp(c.y * 255.0, 0.0, 255.0);
                        rgba[idx+2] = (uint8_t)std::clamp(c.z * 255.0, 0.0, 255.0); rgba[idx+3] = 255;
                    }
                }
            });
        }
        for (auto& th : threads) th.join();
        @autoreleasepool {
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            CGContextRef ctx = CGBitmapContextCreate(rgba.data(), W, H, 8, W * 4, cs, kCGImageAlphaPremultipliedLast);
            CGImageRef img = CGBitmapContextCreateImage(ctx);
            CFURLRef url = (__bridge CFURLRef)[NSURL fileURLWithPath:[NSString stringWithUTF8String:path.c_str()]];
            CGImageDestinationRef dest = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
            CGImageDestinationAddImage(dest, img, NULL); CGImageDestinationFinalize(dest);
            CFRelease(dest); CGImageRelease(img); CGContextRelease(ctx); CGColorSpaceRelease(cs);
        }
    }
};

// ============================================================================
// Melpolder Family Interlocking Block-Letter Sculpture Architecture
// ============================================================================
// Interlocking 8x5 Matrix (strict crossword, zero unintended collisions):
//   Row 4 (top):     .   .   .  [B]  A   N   O   O
//   Row 3:           .   H   .   R   .   .   .   .
//   Row 2:           P  [A]  R  [A]  S   .   .   .
//   Row 1:           .   N   .   D   .   .   .   .
//   Row 0 (bottom):  .   K   .   .   .   .   .   .
//
// Shared Locking Keystones:
//   [B] at (col 3, row 4) locks BRAD + BANOO
//   [A] at (col 1, row 2) locks HANK + PARAS
//   [A] at (col 3, row 2) locks BRAD + PARAS
//
// Print coordinates:
//   X: width  [-108, +108] mm (216 mm total)
//   Y: height [0, ~166]    mm (standing vertical height; Y=0 is flat shelf foot!)
//   Z: depth  [0, 31.8]    mm (Z=0 is flat build plate back -> 0.0 deg overhangs!)

int main(int argc, char** argv) {
    std::string outDir = (argc > 1) ? argv[1] : "/tmp/melpolder_family";
    std::string stlDir = outDir + "/STL";
    std::string prevDir = outDir + "/Previews";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:stlDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:prevDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];

    // Named Parametric Dimensions — Pure Half-Circle Containment Architecture
    const double plinthW = 228.0;
    const double plinthH = 38.0;
    const double plinthD = 28.0;

    const double archCenterY = plinthH; // Exact center of pure half-circle on top of plinth!
    const double archROut = 112.0;      // Outer radius -> total height = 38 + 112 = 150 mm
    const double archWidth = 12.5;      // Arch structural thickness (R_in = 99.5 mm)
    const double archRMid = archROut - 0.5 * archWidth; // 105.75 mm

    // Solved 8x5 grid parameters: 100% contained inside pure half-circle (margin >= 4.4 mm inside outer rim),
    // with K locked into the plinth and P, H, and right-O locked cleanly into the inner half-circle wall!
    const double pitch = 18.90;
    const double tileSize = 17.40;
    const double keystoneSize = 18.40;
    const double gridXOff = -18.50;
    const double gridBaseY = 44.89; // K bottom edge sits 1.8 mm bonded into Y=38 plinth!
    auto cellCenter = [&](int col, int row) -> Vec2 {
        return {(col - 3.5) * pitch + gridXOff, gridBaseY + row * pitch};
    };

    const double frameD = 18.0;       // Single pure half-circle arch depth
    const double tileD = 22.0;        // Standard letter block depth
    const double keystoneTileD = 24.5;// Proud locking keystone block depth
    const double letterLift = 4.2;    // Bold block letter proud extrusion height
    const double bondOverlap = 0.6;   // Solid AMS overlap into backing

    const std::string blockFont = "AvenirNext-Heavy";

    // Separate watertight meshes for clean Bambu Studio multi-color AMS control
    Mesh mPlinth;         mPlinth.name         = "Melpolder_Base_Plinth";
    Mesh mPlinthAccent;   mPlinthAccent.name   = "Plinth_Accent_Trim_And_Family";
    Mesh mMelpolderTitle; mMelpolderTitle.name = "Title_Melpolder_Block_Letters";
    Mesh mAbstractFrame;  mAbstractFrame.name  = "Abstract_Interlocking_Frame";
    Mesh mRibbonAccent;   mRibbonAccent.name   = "Abstract_Ribbon_Accent";
    Mesh mLetterTiles;    mLetterTiles.name    = "Letter_Block_Tiles";
    Mesh mKeystones;      mKeystones.name      = "Keystone_Lock_Letters_B_A_A";
    Mesh mNameBrad;       mNameBrad.name       = "Name_Letters_Brad";
    Mesh mNameParas;      mNameParas.name      = "Name_Letters_Paras";
    Mesh mNameBanoo;      mNameBanoo.name      = "Name_Letters_Banoo";
    Mesh mNameHank;       mNameHank.name       = "Name_Letters_Hank";

    // ------------------------------------------------------------------------
    // 1. Monumental Self-Supporting Architectural Plinth (Y = 0..38, Z = 0..28)
    //    Bottom face Y = 0 is dead flat across 216 mm x 28 mm for rock-solid standing!
    // ------------------------------------------------------------------------
    {
        // Build custom trapezoidal-shoulder plinth polygon with strictly flat Y=0 bottom!
        auto makePlinthPoly = [&](double insetX, double insetTop, double insetBot) -> Poly2D {
            double hw = 0.5 * plinthW - insetX;
            double y0 = insetBot;
            double y1 = plinthH - insetTop;
            double cSide = 4.2; // crisp architectural corner chamfers at top left/right
            Poly2D p = {
                {-hw, y0},
                {+hw, y0},
                {+hw, y1 - cSide},
                {+hw - cSide, y1},
                {-hw + cSide, y1},
                {-hw, y1 - cSide}
            };
            return p;
        };
        // Z=0..26.8 full footprint (dead flat standing bottom Y=0!), then subtle front-face bevel Z=26.8..28.0
        loftSimpleLoopRings(
            mPlinth,
            {makePlinthPoly(0.0, 0.0, 0.0), makePlinthPoly(0.0, 0.0, 0.0), makePlinthPoly(1.1, 1.1, 0.4)},
            {0.0, plinthD - 1.2, plinthD}
        );

        // Bold 3D Block Letters: MELPOLDER across upper plinth band
        double melW = addCenteredTextToMesh(
            mMelpolderTitle, "MELPOLDER", blockFont, 21.8, 3.0,
            0.0, 24.4, plinthD - bondOverlap, plinthD + 3.8
        );
        std::cout << "[Typography] MELPOLDER span width = " << melW << " mm\n";

        // Crisp Spaced Subtitle: F A M I L Y + twin sleek tapered accent bars on lower plinth band
        double famW = addCenteredTextToMesh(
            mPlinthAccent, "FAMILY", blockFont, 6.8, 2.8,
            0.0, 7.6, plinthD - bondOverlap, plinthD + 2.4
        );
        double ruleStart = 0.5 * famW + 6.5;
        double ruleEnd = 100.0;
        extrudePolygons2D(mPlinthAccent, {makeTaperedRule(-ruleEnd, -ruleStart, 7.6, 1.05, 0.65)}, plinthD - bondOverlap, plinthD + 2.0);
        extrudePolygons2D(mPlinthAccent, {makeTaperedRule(+ruleStart, +ruleEnd, 7.6, 1.05, 0.65)}, plinthD - bondOverlap, plinthD + 2.0);
        extrudePolygons2D(mPlinthAccent, {makeDiamond({-ruleEnd - 3.6, 7.6}, 1.8, 1.8)}, plinthD - bondOverlap, plinthD + 2.2);
        extrudePolygons2D(mPlinthAccent, {makeDiamond({+ruleEnd + 3.6, 7.6}, 1.8, 1.8)}, plinthD - bondOverlap, plinthD + 2.2);
    }

    // ------------------------------------------------------------------------
    // 2. Single Pure Half-Circle Gallery Arch (Zero Extra Inner Arcs!)
    //    All 15 interlocking letter blocks sit 100% inside this pure semicircle.
    //    Shares dead-flat Z=0 back -> 0.0 deg overhang, zero supports!
    // ------------------------------------------------------------------------
    {
        auto buildPureHalfCircle = [&](Mesh& target, double radiusMid, double halfW,
                                       double z0, double z1, double bevel) {
            const int segs = 108;
            // Angle spans slightly below 0 and above PI so both arch feet anchor deeply inside the 38 mm plinth
            // while staying well above Y=0 (y_end = 38 - 112 * sin(0.035*PI) = 25.7 mm > 0)!
            const double aStart = -0.035 * PI;
            const double aEnd   =  1.035 * PI;
            auto makeRingLoop = [&](double shrink) -> Poly2D {
                double rIn  = radiusMid - std::max(0.3, halfW - shrink);
                double rOut = radiusMid + std::max(0.3, halfW - shrink);
                double da = shrink / std::max(10.0, radiusMid);
                double a0 = aStart + da, a1 = aEnd - da;
                Poly2D loop;
                loop.reserve(2 * (segs + 1));
                for (int i = 0; i <= segs; ++i) {
                    double a = a0 + (a1 - a0) * i / segs;
                    loop.push_back({rOut * std::cos(a), archCenterY + rOut * std::sin(a)});
                }
                for (int i = segs; i >= 0; --i) {
                    double a = a0 + (a1 - a0) * i / segs;
                    loop.push_back({rIn * std::cos(a), archCenterY + rIn * std::sin(a)});
                }
                if (polySignedArea(loop) < 0) std::reverse(loop.begin(), loop.end());
                return loop;
            };
            double b = std::min(bevel, 0.45 * (z1 - z0));
            Poly2D bot = makeRingLoop(0.0);
            Poly2D top = makeRingLoop(b);
            loftSimpleLoopRings(target, {bot, bot, top}, {z0, z1 - b, z1});
        };

        // Main pure half-circle structural arch (R_in = 99.5 mm, R_out = 112.0 mm, Z = 0..18.0 mm)
        buildPureHalfCircle(mAbstractFrame, archRMid, 0.5 * archWidth, 0.0, frameD, 1.1);

        // Unbroken Champagne Gold outer halo accent running smoothly around the outer rim (R = 109.0 +/- 1.45 mm)
        // Completely clears every letter block corner (max_r = 107.53 mm) while staying inside the flat arch face!
        buildPureHalfCircle(mRibbonAccent, 109.0, 1.45, frameD - bondOverlap, frameD + 2.2, 0.45);
    }

    // ------------------------------------------------------------------------
    // 3. Interlocking 8x5 Family Name Block-Letter Matrix
    // ------------------------------------------------------------------------
    struct CellDef {
        int col, row;
        std::string ch;
        bool isKeystone;
        std::string owner; // "KEYSTONE", "BRAD", "PARAS", "BANOO", "HANK"
    };

    std::vector<CellDef> cells = {
        // Row 4: BANOO (horizontal) -> [B] at (3,4) is shared with BRAD!
        {3, 4, "B", true,  "KEYSTONE"},
        {4, 4, "A", false, "BANOO"},
        {5, 4, "N", false, "BANOO"},
        {6, 4, "O", false, "BANOO"},
        {7, 4, "O", false, "BANOO"},
        // Row 3: H of HANK, R of BRAD
        {1, 3, "H", false, "HANK"},
        {3, 3, "R", false, "BRAD"},
        // Row 2: PARAS (horizontal) -> [A] at (1,2) shared with HANK, [A] at (3,2) shared with BRAD!
        {0, 2, "P", false, "PARAS"},
        {1, 2, "A", true,  "KEYSTONE"},
        {2, 2, "R", false, "PARAS"},
        {3, 2, "A", true,  "KEYSTONE"},
        {4, 2, "S", false, "PARAS"},
        // Row 1: N of HANK, D of BRAD
        {1, 1, "N", false, "HANK"},
        {3, 1, "D", false, "BRAD"},
        // Row 0: K of HANK (anchors straight into plinth!)
        {1, 0, "K", false, "HANK"},
    };

    // Interlocking Tenon Bridges locking adjacent letters along every word + anchoring K to plinth!
    auto addTenonBridge = [&](Vec2 a, Vec2 b, double thickness, double zTop) {
        Vec2 mid = (a + b) * 0.5;
        Vec2 d = b - a;
        double len = d.len();
        bool horiz = (std::abs(d.x) >= std::abs(d.y));
        double w = horiz ? (len + 4.0) : thickness;
        double h = horiz ? thickness : (len + 4.0);
        addBeveledRoundedBlock(mLetterTiles, mid, w, h, 1.4, 0.0, zTop, 0.8, 6);
    };

    // Horizontal word bridges: BANOO (cols 3..7, row 4) and PARAS (cols 0..4, row 2)
    addTenonBridge(cellCenter(3, 4), cellCenter(7, 4), 11.2, 18.0);
    addTenonBridge(cellCenter(0, 2), cellCenter(4, 2), 11.2, 18.0);
    // Vertical word bridges: HANK (col 1, rows 0..3) and BRAD (col 3, rows 1..4)
    addTenonBridge(cellCenter(1, 0), cellCenter(1, 3), 11.2, 18.0);
    addTenonBridge(cellCenter(3, 1), cellCenter(3, 4), 11.2, 18.0);
    // Solid structural anchor tenon from K (col 1, row 0) straight down into plinth!
    addTenonBridge({cellCenter(1, 0).x, 30.0}, cellCenter(1, 0), 12.6, 19.5);

    // Individual Architectural Block Tiles + Bold 3D Block Letters
    for (const auto& c : cells) {
        Vec2 pos = cellCenter(c.col, c.row);
        if (c.isKeystone) {
            // Proud interlocking keystone tile!
            addBeveledRoundedBlock(mLetterTiles, pos, keystoneSize, keystoneSize, 2.4, 0.0, keystoneTileD, 1.0, 8);
            // Metallic golden interlocking keystone border frame
            addBeveledFrame(mKeystones, pos, keystoneSize - 1.4, keystoneSize - 1.4, 1.9, 1.25,
                            keystoneTileD - bondOverlap, keystoneTileD + 1.9);
            // Proud golden shared locking letter
            addCenteredTextToMesh(
                mKeystones, c.ch, blockFont, 13.4, 0.0,
                pos.x, pos.y, keystoneTileD - bondOverlap, keystoneTileD + 4.4
            );
        } else {
            // Standard architectural chamfered block tile
            addBeveledRoundedBlock(mLetterTiles, pos, tileSize, tileSize, 2.1, 0.0, tileD, 0.9, 8);
            Mesh* target = &mNameBrad;
            if (c.owner == "PARAS") target = &mNameParas;
            else if (c.owner == "BANOO") target = &mNameBanoo;
            else if (c.owner == "HANK") target = &mNameHank;
            addCenteredTextToMesh(
                *target, c.ch, blockFont, 13.8, 0.0,
                pos.x, pos.y, tileD - bondOverlap, tileD + letterLift
            );
        }
    }

    // Weld vertices across every part for strict watertight manifold integrity
    mPlinth         = weldVertices(mPlinth, 1e-4);
    mPlinthAccent   = weldVertices(mPlinthAccent, 1e-4);
    mMelpolderTitle = weldVertices(mMelpolderTitle, 1e-4);
    mAbstractFrame  = weldVertices(mAbstractFrame, 1e-4);
    mRibbonAccent   = weldVertices(mRibbonAccent, 1e-4);
    mLetterTiles    = weldVertices(mLetterTiles, 1e-4);
    mKeystones      = weldVertices(mKeystones, 1e-4);
    mNameBrad       = weldVertices(mNameBrad, 1e-4);
    mNameParas      = weldVertices(mNameParas, 1e-4);
    mNameBanoo      = weldVertices(mNameBanoo, 1e-4);
    mNameHank       = weldVertices(mNameHank, 1e-4);

    // Build single-color unified option
    Mesh mUnified;
    mUnified.name = "Melpolder_Family_Unified_SingleColor";
    mUnified.append(mPlinth);
    mUnified.append(mPlinthAccent);
    mUnified.append(mMelpolderTitle);
    mUnified.append(mAbstractFrame);
    mUnified.append(mRibbonAccent);
    mUnified.append(mLetterTiles);
    mUnified.append(mKeystones);
    mUnified.append(mNameBrad);
    mUnified.append(mNameParas);
    mUnified.append(mNameBanoo);
    mUnified.append(mNameHank);

    // ------------------------------------------------------------------------
    // 4. Watertightness, Overhang & Standing Balance Audit
    // ------------------------------------------------------------------------
    auto printReport = [](const std::string& label, const Mesh& m, double ignoreZ = -1e9) {
        MeshStats s = analyzeMesh(m, ignoreZ);
        std::cout << std::fixed << std::setprecision(2)
                  << "[" << label << "] V=" << s.numVerts << " T=" << s.numTris
                  << " Bnd=" << s.boundaryEdges << " NM=" << s.nonManifoldEdges << " Deg=" << s.degenerateTris
                  << " | X[" << s.minPt.x << "," << s.maxPt.x << "] Y[" << s.minPt.y << "," << s.maxPt.y
                  << "] Z[" << s.minPt.z << "," << s.maxPt.z << "]"
                  << " | Vol=" << (s.volumeMm3 / 1000.0) << "cm3"
                  << " | MaxOH=" << s.maxOverhangDeg << "deg (>45:" << s.pctAreaOver45 << "%)\n";
        if (s.boundaryEdges != 0 || s.nonManifoldEdges != 0) {
            std::cerr << "ERROR: " << label << " is NOT watertight manifold!\n";
            std::exit(1);
        }
    };

    std::cout << "=== MELPOLDER FAMILY INTERLOCKING BLOCK LETTERS AUDIT ===\n";
    printReport("01_Melpolder_Base_Plinth", mPlinth);
    printReport("02_Plinth_Accent_Trim_And_Family", mPlinthAccent, plinthD - bondOverlap + 0.05);
    printReport("03_Title_Melpolder_Block_Letters", mMelpolderTitle, plinthD - bondOverlap + 0.05);
    printReport("04_Abstract_Interlocking_Frame", mAbstractFrame);
    printReport("05_Abstract_Ribbon_Accent", mRibbonAccent, frameD - bondOverlap + 0.05);
    printReport("06_Letter_Block_Tiles", mLetterTiles);
    printReport("07_Keystone_Lock_Letters_B_A_A", mKeystones, keystoneTileD - bondOverlap + 0.05);
    printReport("08_Name_Letters_Brad", mNameBrad, tileD - bondOverlap + 0.05);
    printReport("09_Name_Letters_Paras", mNameParas, tileD - bondOverlap + 0.05);
    printReport("10_Name_Letters_Banoo", mNameBanoo, tileD - bondOverlap + 0.05);
    printReport("11_Name_Letters_Hank", mNameHank, tileD - bondOverlap + 0.05);

    MeshStats totS = analyzeMesh(mUnified);
    std::cout << std::fixed << std::setprecision(2)
              << "[Overall Print Size] " << (totS.maxPt.x - totS.minPt.x) << " x "
              << (totS.maxPt.y - totS.minPt.y) << " x " << (totS.maxPt.z - totS.minPt.z) << " mm\n"
              << "[Standing Balance] CoG when upright: X=" << totS.centroid.x
              << " mm (foot [-" << (0.5 * plinthW) << ",+" << (0.5 * plinthW) << "]), Depth Z=" << totS.centroid.z
              << " mm (foot [0, " << plinthD << "]), Height Y=" << totS.centroid.y << " mm\n";

    // Export Binary STLs (all in print-flat orientation ready for Bambu Studio!)
    writeBinarySTL(stlDir + "/01_Melpolder_Base_Plinth.stl", mPlinth);
    writeBinarySTL(stlDir + "/02_Plinth_Accent_Trim_And_Family.stl", mPlinthAccent);
    writeBinarySTL(stlDir + "/03_Title_Melpolder_Block_Letters.stl", mMelpolderTitle);
    writeBinarySTL(stlDir + "/04_Abstract_Interlocking_Frame.stl", mAbstractFrame);
    writeBinarySTL(stlDir + "/05_Abstract_Ribbon_Accent.stl", mRibbonAccent);
    writeBinarySTL(stlDir + "/06_Letter_Block_Tiles.stl", mLetterTiles);
    writeBinarySTL(stlDir + "/07_Keystone_Lock_Letters_B_A_A.stl", mKeystones);
    writeBinarySTL(stlDir + "/08_Name_Letters_Brad.stl", mNameBrad);
    writeBinarySTL(stlDir + "/09_Name_Letters_Paras.stl", mNameParas);
    writeBinarySTL(stlDir + "/10_Name_Letters_Banoo.stl", mNameBanoo);
    writeBinarySTL(stlDir + "/11_Name_Letters_Hank.stl", mNameHank);
    writeBinarySTL(stlDir + "/12_Melpolder_Family_Unified_SingleColor.stl", mUnified);

    // ------------------------------------------------------------------------
    // 5. Render High-Resolution Studio Previews (Standing Upright Display + P2S Print Plate!)
    // ------------------------------------------------------------------------
    // Transform from print-flat (X=width, Y=height, Z=depth) to upright display (X=width, Y=-depth facing cam, Z=height)
    // Optional tiny visual-only rear offset prevents raytracer coplanar Z-fighting while STLs stay exact Z=0.0000!
    auto toUpright = [](const Mesh& m, double backBias = 0.0) -> Mesh {
        Mesh u = m;
        u.transform([&](const Vec3& v) { return Vec3(v.x, -(v.z + backBias), v.y); });
        return u;
    };

    StudioScene scene;
    scene.mats.push_back({Vec3(0.11, 0.125, 0.155), 0.44, 0.06}); // 0: Matte Charcoal Slate (Plinth, Frame, Tiles)
    scene.mats.push_back({Vec3(0.95, 0.935, 0.90),  0.34, 0.04}); // 1: Pearl Ivory / Matte White (Name Block Letters)
    scene.mats.push_back({Vec3(0.87, 0.70, 0.36),   0.20, 0.82}); // 2: Silk Champagne Gold (Keystone Locks, MELPOLDER, Accents)
    scene.mats.push_back({Vec3(0.17, 0.24, 0.34),   0.38, 0.10}); // 3: Deep Slate Navy (Abstract Sweeping Ribbons)

    scene.addMesh(toUpright(mPlinth, 0.00), 0, false);
    scene.addMesh(toUpright(mPlinthAccent, 0.00), 2, false);
    scene.addMesh(toUpright(mMelpolderTitle, 0.00), 2, false);
    scene.addMesh(toUpright(mAbstractFrame, 0.03), 3, false);
    scene.addMesh(toUpright(mRibbonAccent, 0.00), 2, false);
    scene.addMesh(toUpright(mLetterTiles, 0.015), 0, false);
    scene.addMesh(toUpright(mKeystones), 2, false);
    scene.addMesh(toUpright(mNameBrad), 1, false);
    scene.addMesh(toUpright(mNameParas), 1, false);
    scene.addMesh(toUpright(mNameBanoo), 1, false);
    scene.addMesh(toUpright(mNameHank), 1, false);
    scene.floorZ = 0.0;
    scene.buildBVH();

    std::cout << "Rendering Melpolder Family studio previews...\n";
    scene.renderPNG(prevDir + "/01_Hero_ThreeQuarter.png", 1280, 1020,
                    {135.0, -340.0, 138.0}, {0.0, -14.0, 82.0}, 36.0);
    scene.renderPNG(prevDir + "/02_Front_Elevation.png", 1280, 1020,
                    {0.0, -355.0, 84.0}, {0.0, -14.0, 82.0}, 35.0);
    scene.renderPNG(prevDir + "/03_Left_ThreeQuarter.png", 1200, 960,
                    {-145.0, -330.0, 135.0}, {0.0, -14.0, 82.0}, 36.0);
    scene.renderPNG(prevDir + "/04_Side_Depth_Profile.png", 1050, 960,
                    {280.0, -135.0, 110.0}, {0.0, -14.0, 82.0}, 35.0);
    scene.renderPNG(prevDir + "/05_Rear_Flat_Support_View.png", 1100, 920,
                    {125.0, +320.0, 125.0}, {0.0, -14.0, 82.0}, 36.0);

    // View 6: P2S 256x256 Build Plate Print-Flat Layout (centered at 0,0 on plate!)
    StudioScene plateScene;
    plateScene.mats = scene.mats;
    plateScene.drawBuildPlate = true;
    plateScene.floorZ = 0.0;
    double yCenterShift = -0.5 * (totS.minPt.y + totS.maxPt.y);
    auto shiftFlat = [&](const Mesh& m) -> Mesh {
        Mesh out = m;
        for (auto& v : out.verts) v.y += yCenterShift;
        return out;
    };
    plateScene.addMesh(shiftFlat(mPlinth), 0, false);
    plateScene.addMesh(shiftFlat(mPlinthAccent), 2, false);
    plateScene.addMesh(shiftFlat(mMelpolderTitle), 2, false);
    plateScene.addMesh(shiftFlat(mAbstractFrame), 3, false);
    plateScene.addMesh(shiftFlat(mRibbonAccent), 2, false);
    plateScene.addMesh(shiftFlat(mLetterTiles), 0, false);
    plateScene.addMesh(shiftFlat(mKeystones), 2, false);
    plateScene.addMesh(shiftFlat(mNameBrad), 1, false);
    plateScene.addMesh(shiftFlat(mNameParas), 1, false);
    plateScene.addMesh(shiftFlat(mNameBanoo), 1, false);
    plateScene.addMesh(shiftFlat(mNameHank), 1, false);
    plateScene.buildBVH();
    plateScene.renderPNG(prevDir + "/06_P2S_BuildPlate_Layout.png", 1200, 960,
                         {145.0, -295.0, 290.0}, {0.0, -5.0, 10.0}, 42.0);

    std::cout << "Done! Melpolder Family sculpture written to " << outDir << "\n";
    return 0;
}
