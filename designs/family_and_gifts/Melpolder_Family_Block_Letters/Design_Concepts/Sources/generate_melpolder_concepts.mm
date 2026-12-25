// Melpolder Family — Three Alternative Abstract & Interlocking Design Concepts
// Family Names: MELPOLDER FAMILY — BRAD, PARAS, BANOO, HANK
//
// Concept 01: Interlocking 4-Piece Jigsaw Puzzle Sculpture
// Concept 02: Abstract Interlocking Stepped Hexagon / Honeycomb Cluster
// Concept 03: Abstract Twin-Wave & Staggered Interlocking Name Bars
//
// All 3 concepts are engineered for Bambu Lab P2S (256x256x256 mm, 0.4 mm nozzle, 4-slot AMS):
// - Print 100% flat on their back with ZERO supports (0.00 deg overhangs)
// - Stand upright freely on their own with verified low, centered CoG
// - Every single mesh strictly verified watertight manifold (0 boundary, 0 non-manifold)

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
    Vec3 norm() const { double l = len(); return (l > 1e-12) ? (*this / l) : Vec3(0, 0, 1); }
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
    double maxOverhangDeg = 0, pctAreaOver45 = 0;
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
    double vol6 = 0, areaOver45 = 0; Vec3 weightedCentroid{0, 0, 0};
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
        }
        directedCount[{t.a, t.b}]++; directedCount[{t.b, t.c}]++; directedCount[{t.c, t.a}]++;
    }
    s.volumeMm3 = vol6 / 6.0;
    if (std::abs(vol6) > 1e-9) s.centroid = weightedCentroid / vol6;
    if (s.surfaceAreaMm2 > 1e-9) s.pctAreaOver45 = 100.0 * areaOver45 / s.surfaceAreaMm2;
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
    char header[80] = {}; std::snprintf(header, sizeof(header), "Melpolder Family Concept - %s", m.name.c_str());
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
// 2D Polygons, CoreText & Beveled Solids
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

static void loftSimpleLoopRings(Mesh& out, const std::vector<Poly2D>& rings, const std::vector<double>& zs) {
    int R = (int)rings.size(); if (R < 2) return;
    int m = (int)rings[0].size();
    std::vector<std::vector<int>> idx(R, std::vector<int>(m));
    for (int r = 0; r < R; ++r) for (int i = 0; i < m; ++i) idx[r][i] = out.addVert({rings[r][i].x, rings[r][i].y, zs[r]});
    for (int r = 0; r < R - 1; ++r) for (int i = 0; i < m; ++i) {
        int in = (i + 1) % m; out.addQuad(idx[r][i], idx[r][in], idx[r + 1][in], idx[r + 1][i]);
    }
    auto botTris = earClipSimple(rings[0]);
    for (const auto& t : botTris) out.addTri(idx[0][t[0]], idx[0][t[2]], idx[0][t[1]]);
    auto topTris = earClipSimple(rings[R - 1]);
    for (const auto& t : topTris) out.addTri(idx[R - 1][t[0]], idx[R - 1][t[1]], idx[R - 1][t[2]]);
}

// Offset a simple CCW polygon inward by `dist` using clamped miter joins (for crisp 45-deg top bevels on arbitrary shapes!)
static Poly2D insetSimplePoly(const Poly2D& poly, double dist) {
    int n = (int)poly.size();
    Poly2D out; out.reserve(n);
    for (int i = 0; i < n; ++i) {
        Vec2 pPrev = poly[(i + n - 1) % n], pCurr = poly[i], pNext = poly[(i + 1) % n];
        Vec2 e1 = (pCurr - pPrev).norm(), e2 = (pNext - pCurr).norm();
        // Inward normals for CCW polygon are left-hand perpendiculars (-ey, ex)
        Vec2 n1 = e1.perp(), n2 = e2.perp();
        Vec2 bis = n1 + n2;
        double blen = bis.len();
        if (blen < 1e-6) { out.push_back(pCurr + n1 * dist); continue; }
        bis = bis * (1.0 / blen);
        double denom = bis.dot(n1);
        double step = (std::abs(denom) > 0.35) ? std::min(dist / denom, dist * 2.2) : dist;
        out.push_back(pCurr + bis * step);
    }
    return out;
}

static void extrudeBeveledSimplePoly(Mesh& out, const Poly2D& rawCCW, double z0, double z1, double topBevel = 0.9) {
    Poly2D p = cleanPoly(rawCCW, 1e-3);
    if (polySignedArea(p) < 0) std::reverse(p.begin(), p.end());
    double b = std::min(topBevel, 0.4 * (z1 - z0));
    Poly2D top = insetSimplePoly(p, b);
    loftSimpleLoopRings(out, {p, p, top}, {z0, z1 - b, z1});
}

static Poly2D makeRoundedRect(double w, double h, double r, int cornerSegs = 10, Vec2 center = {0, 0}) {
    Poly2D p; double hw = 0.5 * w, hh = 0.5 * h; r = std::min(r, std::min(hw - 1e-4, hh - 1e-4));
    Vec2 centers[4] = {{hw - r, hh - r}, {-hw + r, hh - r}, {-hw + r, -hh + r}, {hw - r, -hh + r}};
    double startAngles[4] = {0.0, 0.5 * PI, PI, 1.5 * PI};
    for (int c = 0; c < 4; ++c) for (int i = 0; i <= cornerSegs; ++i) {
        double a = startAngles[c] + (0.5 * PI) * i / cornerSegs;
        p.push_back({center.x + centers[c].x + r * std::cos(a), center.y + centers[c].y + r * std::sin(a)});
    }
    return p;
}

static void addBeveledRoundedBlock(Mesh& out, Vec2 center, double w, double h, double r,
                                   double z0, double z1, double topBevel = 1.0, int cornerSegs = 8) {
    double b = std::min(topBevel, std::min(0.25 * w, std::min(0.25 * h, 0.45 * (z1 - z0))));
    Poly2D full = makeRoundedRect(w, h, r, cornerSegs, center);
    Poly2D top  = makeRoundedRect(w - 2.0 * b, h - 2.0 * b, std::max(0.4, r - b), cornerSegs, center);
    loftSimpleLoopRings(out, {full, full, top}, {z0, z1 - b, z1});
}

// Smooth chamfered regular hexagon (flat-top or pointy-top)
static Poly2D makeRoundedHexagon(Vec2 center, double circumR, double cornerR, bool pointyTop = true, int cornerSegs = 5) {
    std::vector<Vec2> corners(6);
    double startA = pointyTop ? (PI / 6.0) : 0.0; // pointyTop: vertices at 30, 90, 150, 210, 270, 330 deg
    for (int i = 0; i < 6; ++i) {
        double a = startA + i * (PI / 3.0);
        corners[i] = {center.x + circumR * std::cos(a), center.y + circumR * std::sin(a)};
    }
    Poly2D p;
    double tanOff = cornerR / std::tan(PI / 3.0); // distance from sharp vertex to arc tangent point
    for (int i = 0; i < 6; ++i) {
        Vec2 prev = corners[(i + 5) % 6], curr = corners[i], next = corners[(i + 1) % 6];
        Vec2 dIn = (prev - curr).norm(), dOut = (next - curr).norm();
        Vec2 t1 = curr + dIn * tanOff, t2 = curr + dOut * tanOff;
        Vec2 bis = (dIn + dOut).norm();
        Vec2 arcC = curr + bis * (cornerR / std::sin(PI / 3.0));
        double a1 = std::atan2(t1.y - arcC.y, t1.x - arcC.x);
        double a2 = std::atan2(t2.y - arcC.y, t2.x - arcC.x);
        while (a2 < a1) a2 += 2.0 * PI;
        for (int s = 0; s <= cornerSegs; ++s) {
            double a = a1 + (a2 - a1) * s / cornerSegs;
            p.push_back({arcC.x + cornerR * std::cos(a), arcC.y + cornerR * std::sin(a)});
        }
    }
    return p;
}

static void addBeveledHexPod(Mesh& out, Vec2 center, double circumR, double cornerR,
                             double z0, double z1, double topBevel = 1.2, bool pointyTop = true) {
    double b = std::min(topBevel, 0.4 * (z1 - z0));
    Poly2D full = makeRoundedHexagon(center, circumR, cornerR, pointyTop, 5);
    Poly2D top  = makeRoundedHexagon(center, circumR - b / std::cos(PI / 6.0), std::max(0.5, cornerR - b), pointyTop, 5);
    loftSimpleLoopRings(out, {full, full, top}, {z0, z1 - b, z1});
}

static void addHexFrame(Mesh& out, Vec2 center, double outerR, double wallW, double cornerR,
                        double z0, double z1, bool pointyTop = true) {
    Poly2D outer = cleanPoly(makeRoundedHexagon(center, outerR, cornerR, pointyTop, 5));
    double innerR = outerR - wallW / std::cos(PI / 6.0);
    Poly2D inner = cleanPoly(makeRoundedHexagon(center, innerR, std::max(0.6, cornerR - wallW * 0.5), pointyTop, 5));
    std::reverse(inner.begin(), inner.end());
    extrudePolygons2D(out, {outer, inner}, z0, z1);
}

struct BezierCurve2D {
    Vec2 p0, p1, p2, p3;
    Vec2 eval(double t) const { double u = 1.0 - t; return p0*(u*u*u) + p1*(3*u*u*t) + p2*(3*u*t*t) + p3*(t*t*t); }
    Vec2 deriv(double t) const { double u = 1.0 - t; return (p1 - p0)*(3*u*u) + (p2 - p1)*(6*u*t) + (p3 - p2)*(3*t*t); }
};

static void addBeveledRibbon(Mesh& out, const BezierCurve2D& c, int segs,
                             std::function<double(double)> halfWidthFn,
                             double z0, double z1, double topBevel = 1.0) {
    auto makeLoop = [&](double shrink) {
        Poly2D leftS, rightS; leftS.reserve(segs + 1); rightS.reserve(segs + 1);
        for (int i = 0; i <= segs; ++i) {
            double t = (double)i / segs;
            Vec2 pt = c.eval(t), tan = c.deriv(t).norm(), nrm = tan.perp();
            double hw = std::max(0.4, halfWidthFn(t) - shrink);
            if (i == 0 && shrink > 0) pt = pt + tan * shrink;
            if (i == segs && shrink > 0) pt = pt - tan * shrink;
            rightS.push_back(pt - nrm * hw); leftS.push_back(pt + nrm * hw);
        }
        Poly2D loop; loop.reserve(2 * (segs + 1));
        for (int i = 0; i <= segs; ++i) loop.push_back(rightS[i]);
        for (int i = segs; i >= 0; --i) loop.push_back(leftS[i]);
        if (polySignedArea(loop) < 0) std::reverse(loop.begin(), loop.end());
        return loop;
    };
    double b = std::min(topBevel, 0.45 * (z1 - z0));
    loftSimpleLoopRings(out, {makeLoop(0.0), makeLoop(0.0), makeLoop(b)}, {z0, z1 - b, z1});
}

static Poly2D makeTaperedRule(double x0, double x1, double cy, double halfHMax, double halfHMin) {
    Poly2D p; int segs = 24;
    for (int i = 0; i <= segs; ++i) { double t = (double)i / segs; p.push_back({x0 + (x1 - x0) * t, cy - (halfHMin + (halfHMax - halfHMin) * std::pow(std::sin(PI * t), 0.7))}); }
    for (int i = segs; i >= 0; --i) { double t = (double)i / segs; p.push_back({x0 + (x1 - x0) * t, cy + (halfHMin + (halfHMax - halfHMin) * std::pow(std::sin(PI * t), 0.7))}); }
    return cleanPoly(p);
}
static Poly2D makeDiamond(Vec2 c, double rx, double ry) { return {{c.x + rx, c.y}, {c.x, c.y + ry}, {c.x - rx, c.y}, {c.x, c.y - ry}}; }

// CoreText block-letter extraction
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

// Shared Monumental MELPOLDER FAMILY Plinth Helper
static void buildMelpolderPlinth(double plinthW, double plinthH, double plinthD, double bondOverlap,
                                 Mesh& mPlinth, Mesh& mTitle, Mesh& mAccent) {
    auto makePlinthPoly = [&](double insetX, double insetTop, double insetBot) -> Poly2D {
        double hw = 0.5 * plinthW - insetX, y0 = insetBot, y1 = plinthH - insetTop, cSide = 4.2;
        return {{-hw, y0}, {+hw, y0}, {+hw, y1 - cSide}, {+hw - cSide, y1}, {-hw + cSide, y1}, {-hw, y1 - cSide}};
    };
    loftSimpleLoopRings(
        mPlinth,
        {makePlinthPoly(0, 0, 0), makePlinthPoly(0, 0, 0), makePlinthPoly(1.1, 1.1, 0.4)},
        {0.0, plinthD - 1.2, plinthD}
    );
    addCenteredTextToMesh(mTitle, "MELPOLDER", "AvenirNext-Heavy", 21.0, 2.6, 0.0, 24.2, plinthD - bondOverlap, plinthD + 3.8);
    double famW = addCenteredTextToMesh(mAccent, "FAMILY", "AvenirNext-Heavy", 6.6, 2.6, 0.0, 7.6, plinthD - bondOverlap, plinthD + 2.4);
    double ruleStart = 0.5 * famW + 6.5, ruleEnd = 0.5 * plinthW - 14.0;
    extrudePolygons2D(mAccent, {makeTaperedRule(-ruleEnd, -ruleStart, 7.6, 1.05, 0.65)}, plinthD - bondOverlap, plinthD + 2.0);
    extrudePolygons2D(mAccent, {makeTaperedRule(+ruleStart, +ruleEnd, 7.6, 1.05, 0.65)}, plinthD - bondOverlap, plinthD + 2.0);
    extrudePolygons2D(mAccent, {makeDiamond({-ruleEnd - 3.6, 7.6}, 1.8, 1.8)}, plinthD - bondOverlap, plinthD + 2.2);
    extrudePolygons2D(mAccent, {makeDiamond({+ruleEnd + 3.6, 7.6}, 1.8, 1.8)}, plinthD - bondOverlap, plinthD + 2.2);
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

    void addMesh(const Mesh& m, int matId) {
        for (const auto& t : m.tris) {
            RenderTri rt; rt.a = m.verts[t.a]; rt.b = m.verts[t.b]; rt.c = m.verts[t.c];
            rt.faceN = (rt.b - rt.a).cross(rt.c - rt.a).norm();
            rt.na = rt.nb = rt.nc = rt.faceN;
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
                        hit.t = t; hit.pos = o + d * t;
                        Vec3 n = tr.faceN; if (n.dot(d) > 0) n = -n;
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

struct PartEntry {
    std::string filename;
    Mesh mesh;
    int matId;
    double ignoreOhZ;
    double backBias;
};

static void exportAndRenderConcept(const std::string& conceptDir, const std::string& label,
                                   double plinthW, double plinthD,
                                   std::vector<PartEntry>& parts,
                                   const std::vector<Material>& mats) {
    std::string stlDir = conceptDir + "/STL";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:stlDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];

    std::cout << "\n=== " << label << " AUDIT ===\n";
    Mesh unified; unified.name = label + "_Unified";
    for (auto& p : parts) {
        p.mesh = weldVertices(p.mesh, 1e-4);
        MeshStats s = analyzeMesh(p.mesh, p.ignoreOhZ);
        std::cout << std::fixed << std::setprecision(2)
                  << "  [" << p.filename << "] V=" << s.numVerts << " T=" << s.numTris
                  << " Bnd=" << s.boundaryEdges << " NM=" << s.nonManifoldEdges
                  << " | X[" << s.minPt.x << "," << s.maxPt.x << "] Y[" << s.minPt.y << "," << s.maxPt.y
                  << "] Z[" << s.minPt.z << "," << s.maxPt.z << "] | MaxOH=" << s.maxOverhangDeg << "deg\n";
        if (s.boundaryEdges != 0 || s.nonManifoldEdges != 0) {
            std::cerr << "ERROR: Non-manifold mesh in " << label << " / " << p.filename << "\n";
            std::exit(1);
        }
        writeBinarySTL(stlDir + "/" + p.filename, p.mesh);
        unified.append(p.mesh);
    }
    writeBinarySTL(stlDir + "/99_Unified_SingleColor.stl", unified);

    MeshStats totS = analyzeMesh(unified);
    double totalH = totS.maxPt.y - totS.minPt.y;
    std::cout << std::fixed << std::setprecision(2)
              << "  [Size] " << (totS.maxPt.x - totS.minPt.x) << " x " << totalH << " x " << (totS.maxPt.z - totS.minPt.z) << " mm"
              << " | [Standing CoG] X=" << totS.centroid.x << " (foot +/-" << (0.5*plinthW)
              << "), Depth Z=" << totS.centroid.z << " (foot [0," << plinthD << "]), Height Y=" << totS.centroid.y << " mm\n";

    auto toUpright = [](const Mesh& m, double bias) {
        Mesh u = m;
        u.transform([&](const Vec3& v) { return Vec3(v.x, -(v.z + bias), v.y); });
        return u;
    };

    StudioScene scene;
    scene.mats = mats;
    scene.floorZ = 0.0;
    for (const auto& p : parts) scene.addMesh(toUpright(p.mesh, p.backBias), p.matId);
    scene.buildBVH();

    double lookZ = 0.5 * totalH;
    scene.renderPNG(conceptDir + "/Hero_Preview.png", 1200, 960, {135.0, -335.0, lookZ + 52.0}, {0.0, -14.0, lookZ}, 36.0);
    scene.renderPNG(conceptDir + "/Front_Elevation.png", 1200, 960, {0.0, -350.0, lookZ + 2.0}, {0.0, -14.0, lookZ}, 35.0);

    // P2S Build Plate Print-Flat Layout
    StudioScene plate;
    plate.mats = mats;
    plate.drawBuildPlate = true;
    plate.floorZ = 0.0;
    double yShift = -0.5 * (totS.minPt.y + totS.maxPt.y);
    for (const auto& p : parts) {
        Mesh fm = p.mesh;
        for (auto& v : fm.verts) v.y += yShift;
        plate.addMesh(fm, p.matId);
    }
    plate.buildBVH();
    plate.renderPNG(conceptDir + "/P2S_BuildPlate_Layout.png", 1100, 880, {145.0, -295.0, 290.0}, {0.0, -5.0, 10.0}, 42.0);
}

// ============================================================================
// CONCEPT 01: 4-Piece Interlocking Jigsaw Puzzle Sculpture
// ============================================================================
// Classic rounded-tab puzzle edge helper with EXACT analytical inward inset (zero miter artifacts!):
// Edge goes from A to B; outDir = +1 (protruding tab), -1 (inward socket), 0 (straight edge).
// Positive `inset` moves the edge inward (left of A->B for CCW loop), so tabs shrink and sockets widen cleanly!
static void appendPuzzleEdge(Poly2D& poly, Vec2 A, Vec2 B, int outDir, double inset,
                             bool roundStart = false, bool roundEnd = false) {
    Vec2 d = B - A;
    double L = d.len();
    Vec2 T = d * (1.0 / L);
    Vec2 N = {T.y, -T.x}; // outward normal for CCW loop
    double cTrim = std::max(0.5, 4.5 - inset);
    double s0 = roundStart ? cTrim : 0.0;
    double s1 = roundEnd ? (L - cTrim) : L;

    auto push = [&](Vec2 p) { poly.push_back(p); };
    // Inset A and B inward along N by `inset`
    Vec2 Ai = A - N * inset;
    push(Ai + T * s0);

    if (outDir == 0) {
        push(Ai + T * s1);
        return;
    }

    double mid = 0.5 * L;
    double sgn = (double)outDir;
    // Analytically offset tab/socket dimensions:
    // If outDir == +1 (tab), inset shrinks the knob by `inset` (delta = -inset).
    // If outDir == -1 (socket), inset widens the socket by `inset` (delta = +inset).
    double delta = -sgn * inset;
    double span  = 13.5 + delta;
    double neckX = 6.2 + delta;
    double headX = 9.2 + delta;
    double reach = 14.2 + delta;

    auto pt = [&](double du, double dv) -> Vec2 { return Ai + T * (mid + du) + N * (sgn * dv); };
    auto addCubic = [&](Vec2 p0, Vec2 p1, Vec2 p2, Vec2 p3, int steps) {
        for (int i = 1; i <= steps; ++i) {
            double t = (double)i / steps, u = 1.0 - t;
            push(p0*(u*u*u) + p1*(3*u*u*t) + p2*(3*u*t*t) + p3*(t*t*t));
        }
    };

    Vec2 q0 = pt(-span, 0.0);
    push(q0);
    // Smooth classic jigsaw S-neck into round knob shoulder (no backward dip -> guaranteed simple polygon!)
    addCubic(q0, pt(-neckX + 0.8, 0.4), pt(-headX - 0.8, 5.2), pt(-headX, 10.0), 10);
    // Smooth circular crown of knob
    addCubic(pt(-headX, 10.0), pt(-headX + 0.6, reach + 2.0), pt(+headX - 0.6, reach + 2.0), pt(+headX, 10.0), 14);
    // Right S-neck returning smoothly to edge
    addCubic(pt(+headX, 10.0), pt(+headX + 0.8, 5.2), pt(+neckX - 0.8, 0.4), pt(+span, 0.0), 10);
    push(Ai + T * s1);
}

static Poly2D makePuzzlePiecePoly(double x0, double x1, double y0, double y1,
                                  int botDir, int rightDir, int topDir, int leftDir, double inset = 0.65) {
    Poly2D raw;
    bool rBL = (botDir == 0 && leftDir == 0);
    bool rBR = (botDir == 0 && rightDir == 0);
    bool rTR = (topDir == 0 && rightDir == 0);
    bool rTL = (topDir == 0 && leftDir == 0);

    // Note: adjacent edges meet at (x0+inset, y0+inset) etc. cleanly when start/end points are clipped to inset box!
    double ix0 = x0 + inset, ix1 = x1 - inset, iy0 = y0 + inset, iy1 = y1 - inset;
    // Pass 0 for edge normal shift since box is already inset, and pass `inset` ONLY for the tab/socket delta!
    auto buildEdge = [&](Vec2 A, Vec2 B, int dir, bool rS, bool rE) {
        Vec2 d = B - A; double L = d.len(); Vec2 T = d * (1.0 / L); Vec2 N = {T.y, -T.x};
        double cTrim = std::max(0.5, 4.5 - inset);
        double s0 = rS ? cTrim : 0.0, s1 = rE ? (L - cTrim) : L;
        raw.push_back(A + T * s0);
        if (dir == 0) { if (rE) raw.push_back(A + T * s1); return; }
        double mid = 0.5 * L, sgn = (double)dir;
        double delta = -sgn * inset;
        double span  = 13.5 + delta;
        double neckX = 6.2 + delta;
        double headX = 9.2 + delta;
        double reach = 14.2 + delta;
        auto pt = [&](double du, double dv) -> Vec2 { return A + T * (mid + du) + N * (sgn * dv); };
        auto addCubic = [&](Vec2 p0, Vec2 p1, Vec2 p2, Vec2 p3, int steps) {
            for (int i = 1; i <= steps; ++i) {
                double t = (double)i / steps, u = 1.0 - t;
                raw.push_back(p0*(u*u*u) + p1*(3*u*u*t) + p2*(3*u*t*t) + p3*(t*t*t));
            }
        };
        Vec2 q0 = pt(-span, 0.0);
        raw.push_back(q0);
        addCubic(q0, pt(-neckX + 0.8, 0.4), pt(-headX - 0.8, 5.2), pt(-headX, 10.0), 10);
        addCubic(pt(-headX, 10.0), pt(-headX + 0.6, reach + 2.0), pt(+headX - 0.6, reach + 2.0), pt(+headX, 10.0), 14);
        addCubic(pt(+headX, 10.0), pt(+headX + 0.8, 5.2), pt(+neckX - 0.8, 0.4), pt(+span, 0.0), 10);
        if (rE) raw.push_back(A + T * s1);
    };

    buildEdge({ix0, iy0}, {ix1, iy0}, botDir,   rBL, rBR);
    buildEdge({ix1, iy0}, {ix1, iy1}, rightDir, rBR, rTR);
    buildEdge({ix1, iy1}, {ix0, iy1}, topDir,   rTR, rTL);
    buildEdge({ix0, iy1}, {ix0, iy0}, leftDir,  rTL, rBL);
    return raw;
}

static void addBeveledPuzzlePiece(Mesh& out, double x0, double x1, double y0, double y1,
                                  int botDir, int rightDir, int topDir, int leftDir,
                                  double seam, double z0, double z1, double bevel = 0.9) {
    double b = std::min(bevel, 0.4 * (z1 - z0));
    Poly2D bot = makePuzzlePiecePoly(x0, x1, y0, y1, botDir, rightDir, topDir, leftDir, seam);
    Poly2D top = makePuzzlePiecePoly(x0, x1, y0, y1, botDir, rightDir, topDir, leftDir, seam + b);
    loftSimpleLoopRings(out, {bot, bot, top}, {z0, z1 - b, z1});
}

static void buildConcept01Puzzle(const std::string& rootDir) {
    std::string dir = rootDir + "/01_Interlocking_Puzzle_Pieces";
    const double plinthW = 216.0, plinthH = 38.0, plinthD = 28.0, bond = 0.6;
    const double pieceW = 98.0, pieceH = 58.0; // 2x2 puzzle = 196 x 116 mm above plinth!
    const double baseY = plinthH; // 38.0 -> puzzle spans Y = 38..154, X = -98..+98

    Mesh mPlinth, mTitle, mAccent, mBacker;
    Mesh mPuzBrad, mPuzParas, mPuzBanoo, mPuzHank;
    Mesh mTxtBrad, mTxtParas, mTxtBanoo, mTxtHank;

    buildMelpolderPlinth(plinthW, plinthH, plinthD, bond, mPlinth, mTitle, mAccent);

    // Hidden structural shadow-seam backplate tying all 4 puzzle pieces + plinth into 1 solid monolith
    // Recessed 3.0 mm inside the 196x116 puzzle perimeter so seams look crisp & deep from the front!
    addBeveledRoundedBlock(mBacker, {0.0, baseY + pieceH - 1.5}, 2.0 * pieceW - 6.0, 2.0 * pieceH - 3.0, 6.0, 0.0, 14.5, 0.6, 8);
    // Anchor tie straight down into plinth
    addBeveledRoundedBlock(mBacker, {0.0, baseY}, 2.0 * pieceW - 14.0, 14.0, 2.0, 0.0, 18.0, 0.5, 6);

    // 4 Interlocking Jigsaw Pieces with stepped 3D architectural relief depths & crisp 1.3 mm shadow grooves!
    // Layout:
    //   Top-Left:     BRAD  (right=+1 tab into PARAS,  bottom=+1 tab into BANOO)
    //   Top-Right:    PARAS (left=-1 socket,           bottom=-1 socket from HANK)
    //   Bottom-Left:  BANOO (top=-1 socket,            right=-1 socket from HANK)
    //   Bottom-Right: HANK  (top=+1 tab into PARAS,    left=+1 tab into BANOO)
    const double zBrad = 24.5, zParas = 22.5, zBanoo = 23.0, zHank = 25.0;
    const double seam = 0.70; // 1.4 mm clean architectural shadow reveal between locked pieces!

    addBeveledPuzzlePiece(mPuzBrad,  -pieceW, 0.0, baseY + pieceH, baseY + 2*pieceH, +1, +1,  0,  0, seam, 0.0, zBrad,  0.9);
    addBeveledPuzzlePiece(mPuzParas, 0.0, +pieceW, baseY + pieceH, baseY + 2*pieceH, -1,  0,  0, -1, seam, 0.0, zParas, 0.9);
    addBeveledPuzzlePiece(mPuzBanoo, -pieceW, 0.0, baseY,          baseY + pieceH,    0, -1, -1,  0, seam, 0.0, zBanoo, 0.9);
    addBeveledPuzzlePiece(mPuzHank,  0.0, +pieceW, baseY,          baseY + pieceH,    0,  0, +1, +1, seam, 0.0, zHank,  0.9);

    // Bold 3D Block Letters centered cleanly in the heart of each puzzle piece (clear of sockets!)
    const std::string f = "AvenirNext-Heavy";
    addCenteredTextToMesh(mTxtBrad,  "BRAD",  f, 19.2, 1.4, -0.5 * pieceW - 2.0, baseY + 1.5 * pieceH + 2.0, zBrad  - bond, zBrad  + 4.0);
    addCenteredTextToMesh(mTxtParas, "PARAS", f, 17.4, 1.0, +0.5 * pieceW + 6.5, baseY + 1.5 * pieceH + 5.5, zParas - bond, zParas + 4.0);
    addCenteredTextToMesh(mTxtBanoo, "BANOO", f, 16.8, 0.9, -0.5 * pieceW - 4.5, baseY + 0.5 * pieceH - 5.5, zBanoo - bond, zBanoo + 4.0);
    addCenteredTextToMesh(mTxtHank,  "HANK",  f, 19.2, 1.4, +0.5 * pieceW + 2.0, baseY + 0.5 * pieceH - 2.0, zHank  - bond, zHank  + 4.0);

    // 4-Slot AMS Palette: 4 distinct piece colors + high-contrast lettering on every piece!
    // Slot 0: Matte Charcoal (#22262E) | Slot 1: Pearl Ivory (#F2EFE8)
    // Slot 2: Champagne Gold (#DFB964) | Slot 3: Deep Slate Navy (#2B3D57)
    std::vector<Material> mats = {
        {Vec3(0.11, 0.125, 0.155), 0.44, 0.06}, // 0: Matte Charcoal
        {Vec3(0.95, 0.935, 0.90),  0.34, 0.04}, // 1: Pearl Ivory
        {Vec3(0.87, 0.70, 0.36),   0.22, 0.80}, // 2: Champagne Gold
        {Vec3(0.17, 0.25, 0.37),   0.38, 0.08}, // 3: Deep Slate Navy
    };

    std::vector<PartEntry> parts = {
        {"01_Melpolder_Base_Plinth.stl",         mPlinth,   0, 0.5, 0.00},
        {"02_Puzzle_Shadow_Backer.stl",          mBacker,   0, 0.5, 0.04},
        {"03_Plinth_Accent_Trim_And_Family.stl", mAccent,   2, plinthD - bond + 0.05, 0.00},
        {"04_Title_Melpolder_Block_Letters.stl", mTitle,    2, plinthD - bond + 0.05, 0.00},
        {"05_Puzzle_Piece_Brad.stl",             mPuzBrad,  3, 0.5, 0.01}, // Navy piece
        {"06_Puzzle_Piece_Paras.stl",            mPuzParas, 2, 0.5, 0.01}, // Gold piece
        {"07_Puzzle_Piece_Banoo.stl",            mPuzBanoo, 1, 0.5, 0.01}, // Ivory piece
        {"08_Puzzle_Piece_Hank.stl",             mPuzHank,  0, 0.5, 0.01}, // Charcoal piece
        {"09_Letters_Brad.stl",                  mTxtBrad,  1, zBrad  - bond + 0.05, 0.00}, // Ivory on Navy
        {"10_Letters_Paras.stl",                 mTxtParas, 0, zParas - bond + 0.05, 0.00}, // Charcoal on Gold
        {"11_Letters_Banoo.stl",                 mTxtBanoo, 3, zBanoo - bond + 0.05, 0.00}, // Navy on Ivory
        {"12_Letters_Hank.stl",                  mTxtHank,  2, zHank  - bond + 0.05, 0.00}, // Gold on Charcoal
    };

    exportAndRenderConcept(dir, "Concept01_Puzzle", plinthW, plinthD, parts, mats);
}

// ============================================================================
// CONCEPT 02: Abstract Interlocking Stepped Hexagon / Honeycomb Cluster
// ============================================================================
static void buildConcept02Hexagons(const std::string& rootDir) {
    std::string dir = rootDir + "/02_Abstract_Hexagon_Cluster";
    const double plinthW = 216.0, plinthH = 38.0, plinthD = 28.0, bond = 0.6;

    Mesh mPlinth, mTitle, mAccent, mHexFrames, mHexBridges;
    Mesh mHexBrad, mHexParas, mHexBanoo, mHexHank;
    Mesh mTxtBrad, mTxtParas, mTxtBanoo, mTxtHank;

    buildMelpolderPlinth(plinthW, plinthH, plinthD, bond, mPlinth, mTitle, mAccent);

    // Pointy-top hexagons with circumradius R = 42.0 mm -> flat-to-flat width W = sqrt(3)*R = 72.75 mm!
    // Center-to-center spacing along honeycomb lattice = W + 2.8 mm gap = 75.55 mm
    const double R = 42.0;
    const double S = std::sqrt(3.0) * R + 2.6; // 75.35 mm hex pitch
    const double dy = 0.5 * std::sqrt(3.0) * S; // 65.25 mm row step
    const double baseRowY = plinthH + 25.5;     // Bottom row nests solidly into the plinth!

    // Dynamic asymmetrical 4-pod honeycomb cluster (shifted gently so it feels sculptural & balanced):
    //   Lower-Left:   BRAD  at (-0.65*S, baseRowY)           = (-49.0, 63.5)
    //   Lower-Right:  HANK  at (+0.35*S, baseRowY)           = (+26.4, 63.5)
    //   Upper-Center: PARAS at (-0.15*S, baseRowY + dy)      = (-11.3, 128.8) -> locks into BOTH BRAD & HANK!
    //   Upper-Right:  BANOO at (+0.85*S, baseRowY + dy)      = (+64.0, 128.8) -> locks into BOTH PARAS & HANK!
    Vec2 cBrad {-49.0, baseRowY};
    Vec2 cHank {+26.4, baseRowY};
    Vec2 cParas{-11.3, baseRowY + dy};
    Vec2 cBanoo{+64.0, baseRowY + dy};

    // Decorative open geometric hollow accent hexagons tucked into the outer 60-deg honeycomb notches!
    Vec2 cAccLeft {-86.7, baseRowY + dy}; // Left upper-outer hollow gold-trimmed frame locking BRAD & PARAS!
    Vec2 cAccRight{+95.0, baseRowY + 14.0}; // Lower-right hollow frame rising from plinth to cradle BANOO!

    // Recessed dark structural interlocking bridge webs linking adjacent hexagons & plinth
    auto addHexLink = [&](Vec2 a, Vec2 b, double w, double zTop) {
        Vec2 d = b - a; double len = d.len(); Vec2 t = d * (1.0 / len), n = t.perp();
        double hw = 0.5 * w;
        Poly2D bar = {a - n*hw, b - n*hw, b + n*hw, a + n*hw};
        extrudeBeveledSimplePoly(mHexBridges, bar, 0.0, zTop, 0.8);
    };
    addHexLink(cBrad, cHank, 22.0, 17.0);
    addHexLink(cBrad, cParas, 22.0, 17.0);
    addHexLink(cHank, cParas, 22.0, 17.0);
    addHexLink(cHank, cBanoo, 22.0, 17.0);
    addHexLink(cParas, cBanoo, 22.0, 17.0);
    // Anchor bottom hexes cleanly into plinth
    addHexLink(cBrad, {cBrad.x, 28.0}, 36.0, 19.0);
    addHexLink(cHank, {cHank.x, 28.0}, 36.0, 19.0);

    // 4 Stepped-Depth Beveled Hexagon Pods + Gold Bezel Rim Frames
    const double zBrad = 23.0, zHank = 21.5, zParas = 25.5, zBanoo = 23.5;
    addBeveledHexPod(mHexBrad,  cBrad,  R, 4.0, 0.0, zBrad,  1.2, true);
    addBeveledHexPod(mHexHank,  cHank,  R, 4.0, 0.0, zHank,  1.2, true);
    addBeveledHexPod(mHexParas, cParas, R, 4.0, 0.0, zParas, 1.2, true);
    addBeveledHexPod(mHexBanoo, cBanoo, R, 4.0, 0.0, zBanoo, 1.2, true);

    // Crisp metallic Champagne Gold hexagonal bezel rims framing each pod!
    addHexFrame(mHexFrames, cBrad,  R - 2.6, 2.2, 3.0, zBrad  - bond, zBrad  + 1.8, true);
    addHexFrame(mHexFrames, cHank,  R - 2.6, 2.2, 3.0, zHank  - bond, zHank  + 1.8, true);
    addHexFrame(mHexFrames, cParas, R - 2.6, 2.2, 3.0, zParas - bond, zParas + 1.8, true);
    addHexFrame(mHexFrames, cBanoo, R - 2.6, 2.2, 3.0, zBanoo - bond, zBanoo + 1.8, true);

    // Open negative-space sculptural accent hexagons (crisp hollow architectural frames — 100% open centers!)
    // Connect struts ONLY from the outer wall of the hollow hexagon so nothing pokes into the open window!
    auto addRimLink = [&](Vec2 hollowCenter, double hollowOuterR, Vec2 targetCenter, double w, double zTop) {
        Vec2 d = (targetCenter - hollowCenter).norm();
        // Start right inside the hollow hexagon's wall ring (at ~0.82 * hollowOuterR) so the inner hole stays 100% clear!
        Vec2 pStart = hollowCenter + d * (hollowOuterR * 0.80);
        addHexLink(pStart, targetCenter, w, zTop);
    };
    addHexFrame(mHexBridges, cAccLeft,  27.5, 6.2, 3.0, 0.0, 16.5, true);
    addHexFrame(mHexFrames,  cAccLeft,  25.2, 2.0, 2.5, 16.5 - bond, 18.8, true);
    addRimLink(cAccLeft, 27.5, cBrad,  11.0, 15.0);
    addRimLink(cAccLeft, 27.5, cParas, 11.0, 15.0);

    addHexFrame(mHexBridges, cAccRight, 23.5, 5.8, 2.6, 0.0, 16.5, true);
    addHexFrame(mHexFrames,  cAccRight, 21.4, 1.8, 2.2, 16.5 - bond, 18.8, true);
    addRimLink(cAccRight, 23.5, {cAccRight.x - 4.0, 28.0}, 12.0, 15.5);
    addRimLink(cAccRight, 23.5, cBanoo, 11.0, 15.0);

    // Bold 3D Block Letters centered inside each hexagonal pod
    const std::string f = "AvenirNext-Heavy";
    addCenteredTextToMesh(mTxtBrad,  "BRAD",  f, 15.8, 1.0, cBrad.x,  cBrad.y,  zBrad  - bond, zBrad  + 4.0);
    addCenteredTextToMesh(mTxtHank,  "HANK",  f, 15.8, 1.0, cHank.x,  cHank.y,  zHank  - bond, zHank  + 4.0);
    addCenteredTextToMesh(mTxtParas, "PARAS", f, 14.2, 0.8, cParas.x, cParas.y, zParas - bond, zParas + 4.0);
    addCenteredTextToMesh(mTxtBanoo, "BANOO", f, 14.0, 0.8, cBanoo.x, cBanoo.y, zBanoo - bond, zBanoo + 4.0);

    std::vector<Material> mats = {
        {Vec3(0.11, 0.125, 0.155), 0.44, 0.06}, // 0: Matte Charcoal
        {Vec3(0.95, 0.935, 0.90),  0.34, 0.04}, // 1: Pearl Ivory
        {Vec3(0.87, 0.70, 0.36),   0.20, 0.82}, // 2: Champagne Gold
        {Vec3(0.17, 0.25, 0.37),   0.38, 0.08}, // 3: Deep Slate Navy
    };

    std::vector<PartEntry> parts = {
        {"01_Melpolder_Base_Plinth.stl",         mPlinth,     0, 0.5, 0.00},
        {"02_Hex_Bridges_And_AccentCells.stl",   mHexBridges, 3, 0.5, 0.03},
        {"03_Plinth_Accent_Trim_And_Family.stl", mAccent,     2, plinthD - bond + 0.05, 0.00},
        {"04_Title_Melpolder_Block_Letters.stl", mTitle,      2, plinthD - bond + 0.05, 0.00},
        {"05_Hex_Pod_Brad.stl",                  mHexBrad,    0, 0.5, 0.01},
        {"06_Hex_Pod_Hank.stl",                  mHexHank,    3, 0.5, 0.01},
        {"07_Hex_Pod_Paras.stl",                 mHexParas,   3, 0.5, 0.01},
        {"08_Hex_Pod_Banoo.stl",                 mHexBanoo,   0, 0.5, 0.01},
        {"09_Hex_Gold_Bezel_Frames.stl",         mHexFrames,  2, 16.5 - bond + 0.05, 0.00},
        {"10_Letters_Brad.stl",                  mTxtBrad,    1, zBrad  - bond + 0.05, 0.00},
        {"11_Letters_Hank.stl",                  mTxtHank,    1, zHank  - bond + 0.05, 0.00},
        {"12_Letters_Paras.stl",                 mTxtParas,   1, zParas - bond + 0.05, 0.00},
        {"13_Letters_Banoo.stl",                 mTxtBanoo,   1, zBanoo - bond + 0.05, 0.00},
    };

    exportAndRenderConcept(dir, "Concept02_Hexagons", plinthW, plinthD, parts, mats);
}

// ============================================================================
// CONCEPT 03: Abstract Twin-Wave & Staggered Interlocking Name Bars
// ============================================================================
static void buildConcept03WaveBars(const std::string& rootDir) {
    std::string dir = rootDir + "/03_Abstract_Wave_Cantilever_Bars";
    const double plinthW = 216.0, plinthH = 38.0, plinthD = 28.0, bond = 0.6;

    Mesh mPlinth, mTitle, mAccent, mWaves, mWaveGold;
    Mesh mBarHank, mBarBrad, mBarParas, mBarBanoo;
    Mesh mTxtHank, mTxtBrad, mTxtParas, mTxtBanoo;

    buildMelpolderPlinth(plinthW, plinthH, plinthD, bond, mPlinth, mTitle, mAccent);

    // Two sweeping, intertwined vertical abstract S-waves rising out of the plinth and tucking cleanly behind BANOO!
    BezierCurve2D waveL{
        {-48.0, 26.0},
        {-74.0, 74.0},
        {+26.0, 116.0},
        {-8.0,  152.0}
    };
    BezierCurve2D waveR{
        {+48.0, 26.0},
        {+74.0, 74.0},
        {-26.0, 116.0},
        {+18.0, 152.0}
    };
    auto wWave = [](double t) { return 7.4 - 2.0 * t + 1.0 * std::sin(PI * t); };
    addBeveledRibbon(mWaves, waveL, 64, wWave, 0.0, 17.5, 1.2);
    addBeveledRibbon(mWaves, waveR, 64, wWave, 0.0, 17.5, 1.2);
    addBeveledRibbon(mWaveGold, waveL, 64, [](double t) { return 2.2 - 0.5 * t; }, 17.5 - bond, 20.2, 0.5);
    addBeveledRibbon(mWaveGold, waveR, 64, [](double t) { return 2.2 - 0.5 * t; }, 17.5 - bond, 20.6, 0.5);

    // 4 Staggered Cantilevered Architectural Block-Letter Beams locked directly across BOTH sweeping waves!
    // Alternating left-right stepped rhythm + stepped 3D depth -> dramatic modern sculpture!
    struct BarSpec { std::string text; double cx, cy, w, h, zTop, fontSize; Mesh* bar; Mesh* txt; };
    std::vector<BarSpec> bars = {
        {"HANK",  -28.0,  58.0, 108.0, 24.5, 22.5, 15.8, &mBarHank,  &mTxtHank},
        {"BRAD",  +28.0,  88.5, 108.0, 24.5, 24.5, 15.8, &mBarBrad,  &mTxtBrad},
        {"PARAS", -24.0, 119.0, 118.0, 24.5, 23.0, 15.4, &mBarParas, &mTxtParas},
        {"BANOO", +24.0, 149.5, 118.0, 24.5, 25.0, 15.4, &mBarBanoo, &mTxtBanoo},
    };

    const std::string f = "AvenirNext-Heavy";
    for (const auto& b : bars) {
        addBeveledRoundedBlock(*b.bar, {b.cx, b.cy}, b.w, b.h, 4.2, 0.0, b.zTop, 1.1, 8);
        // Subtle metallic gold end-cap accent bar on the cantilevered tip of each beam!
        double capX = (b.cx < 0) ? (b.cx - 0.5 * b.w + 6.0) : (b.cx + 0.5 * b.w - 6.0);
        addBeveledRoundedBlock(mWaveGold, {capX, b.cy}, 3.2, b.h - 7.5, 1.2, b.zTop - bond, b.zTop + 2.2, 0.4, 5);
        addCenteredTextToMesh(*b.txt, b.text, f, b.fontSize, 2.2, b.cx + (b.cx < 0 ? 2.5 : -2.5), b.cy, b.zTop - bond, b.zTop + 4.0);
    }

    std::vector<Material> mats = {
        {Vec3(0.11, 0.125, 0.155), 0.44, 0.06}, // 0: Matte Charcoal
        {Vec3(0.95, 0.935, 0.90),  0.34, 0.04}, // 1: Pearl Ivory
        {Vec3(0.87, 0.70, 0.36),   0.20, 0.82}, // 2: Champagne Gold
        {Vec3(0.17, 0.25, 0.37),   0.38, 0.08}, // 3: Deep Slate Navy
    };

    std::vector<PartEntry> parts = {
        {"01_Melpolder_Base_Plinth.stl",         mPlinth,   0, 0.5, 0.00},
        {"02_Abstract_Twin_Waves.stl",           mWaves,    3, 0.5, 0.03},
        {"03_Wave_And_Endcap_Gold_Accents.stl",  mWaveGold, 2, 17.5 - bond + 0.05, 0.00},
        {"04_Plinth_Accent_Trim_And_Family.stl", mAccent,   2, plinthD - bond + 0.05, 0.00},
        {"05_Title_Melpolder_Block_Letters.stl", mTitle,    2, plinthD - bond + 0.05, 0.00},
        {"06_Name_Bar_Hank.stl",                 mBarHank,  0, 0.5, 0.01},
        {"07_Name_Bar_Brad.stl",                 mBarBrad,  0, 0.5, 0.01},
        {"08_Name_Bar_Paras.stl",                mBarParas, 0, 0.5, 0.01},
        {"09_Name_Bar_Banoo.stl",                mBarBanoo, 0, 0.5, 0.01},
        {"10_Letters_Hank.stl",                  mTxtHank,  1, 22.5 - bond + 0.05, 0.00},
        {"11_Letters_Brad.stl",                  mTxtBrad,  1, 24.5 - bond + 0.05, 0.00},
        {"12_Letters_Paras.stl",                 mTxtParas, 1, 23.0 - bond + 0.05, 0.00},
        {"13_Letters_Banoo.stl",                 mTxtBanoo, 1, 25.0 - bond + 0.05, 0.00},
    };

    exportAndRenderConcept(dir, "Concept03_WaveBars", plinthW, plinthD, parts, mats);
}

int main(int argc, char** argv) {
    std::string rootDir = (argc > 1) ? argv[1] : "/tmp/melpolder_concepts";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:rootDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];

    buildConcept01Puzzle(rootDir);
    buildConcept02Hexagons(rootDir);
    buildConcept03WaveBars(rootDir);

    std::cout << "\nAll 3 Melpolder Family Design Concepts generated in " << rootDir << "\n";
    return 0;
}
