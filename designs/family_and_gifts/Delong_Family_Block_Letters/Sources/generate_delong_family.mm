// Delong Family — Three Showstopping Abstract & Interlocking Keepsake Sculptures
// Family Members (10):
//   Parents:   Kevin (36), Brittany (38)
//   Daughters: Hannah (11), Juliet (6), Brynlee (2)
//   Pets:      Clover (Cat), Bonnie (Cat), Freedom (Dog), Clover (Bunny), Ruby (Pomeranian)
//
// Concept 01: Tree of Life Family Medallion (canopy + heart trunk + root pet garden + leaves)
// Concept 02: 10-Piece Interlocking Family Jigsaw Puzzle Mosaic (3-tier family lock + pet icons)
// Concept 03: "Under One Roof" Architectural House & Stepped Honeycomb (gable roof + 10 hexes)
//
// All 3 concepts are engineered for Bambu Lab P2S (256x256x256 mm, 0.4 mm nozzle, 4-slot AMS):
// - Print 100% flat on their back with ZERO supports (0.00 deg overhangs)
// - Stand upright freely on a 28 mm deep monumental DELONG FAMILY plinth
// - Strictly verified watertight manifold (0 boundary, 0 non-manifold edges)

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
    double maxOverhangDeg = 0;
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
    double vol6 = 0; Vec3 weightedCentroid{0, 0, 0};
    for (const auto& t : m.tris) {
        const Vec3 &a = m.verts[t.a], &b = m.verts[t.b], &c = m.verts[t.c];
        Vec3 cross = (b - a).cross(c - a); double area2 = cross.len();
        if (area2 < 1e-12) { s.degenerateTris++; continue; }
        s.surfaceAreaMm2 += 0.5 * area2;
        double tetVol6 = a.dot(b.cross(c)); vol6 += tetVol6;
        weightedCentroid = weightedCentroid + (a + b + c) * (tetVol6 * 0.25);
        Vec3 n = cross / area2; double triZ = (a.z + b.z + c.z) / 3.0;
        if (n.z < -1e-4 && triZ > ignoreBottomZ) {
            double ohDeg = std::asin(std::clamp(-n.z, 0.0, 1.0)) * 180.0 / PI;
            if (ohDeg > s.maxOverhangDeg) s.maxOverhangDeg = ohDeg;
        }
        directedCount[{t.a, t.b}]++; directedCount[{t.b, t.c}]++; directedCount[{t.c, t.a}]++;
    }
    s.volumeMm3 = vol6 / 6.0;
    if (std::abs(vol6) > 1e-9) s.centroid = weightedCentroid / vol6;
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
    char header[80] = {}; std::snprintf(header, sizeof(header), "Delong Family Sculpture - %s", m.name.c_str());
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
// 2D Polygons, CoreText, Custom Animal Silhouettes & Beveled Extrusions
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

static Poly2D makeRoundedRect(double w, double h, double r, int cornerSegs = 8, Vec2 center = {0, 0}) {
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

static void addRoundedFrame(Mesh& out, Vec2 center, double outerW, double outerH, double outerR,
                            double wallW, double z0, double z1) {
    Poly2D outer = cleanPoly(makeRoundedRect(outerW, outerH, outerR, 8, center));
    Poly2D inner = cleanPoly(makeRoundedRect(outerW - 2*wallW, outerH - 2*wallW, std::max(0.5, outerR - wallW), 8, center));
    std::reverse(inner.begin(), inner.end());
    extrudePolygons2D(out, {outer, inner}, z0, z1);
}

static Poly2D makeRoundedHexagon(Vec2 center, double circumR, double cornerR, bool pointyTop = true, int cornerSegs = 5) {
    std::vector<Vec2> corners(6);
    double startA = pointyTop ? (PI / 6.0) : 0.0;
    for (int i = 0; i < 6; ++i) {
        double a = startA + i * (PI / 3.0);
        corners[i] = {center.x + circumR * std::cos(a), center.y + circumR * std::sin(a)};
    }
    Poly2D p;
    double tanOff = cornerR / std::tan(PI / 3.0);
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
                             double z0, double z1, double topBevel = 1.1, bool pointyTop = true) {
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

static Poly2D makeEllipsePoly(Vec2 c, double rx, double ry, int segs = 40) {
    Poly2D p; p.reserve(segs);
    for (int i = 0; i < segs; ++i) {
        double a = 2.0 * PI * i / segs;
        p.push_back({c.x + rx * std::cos(a), c.y + ry * std::sin(a)});
    }
    return p;
}

static void addBeveledOvalPod(Mesh& out, Vec2 c, double rx, double ry, double z0, double z1, double bevel = 1.1) {
    double b = std::min(bevel, 0.4 * (z1 - z0));
    loftSimpleLoopRings(out, {makeEllipsePoly(c, rx, ry, 44), makeEllipsePoly(c, rx, ry, 44), makeEllipsePoly(c, rx - b, ry - b, 44)},
                        {z0, z1 - b, z1});
}

static void addOvalFrame(Mesh& out, Vec2 c, double rx, double ry, double wallW, double z0, double z1) {
    Poly2D outer = makeEllipsePoly(c, rx, ry, 44);
    Poly2D inner = makeEllipsePoly(c, rx - wallW, ry - wallW, 44);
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
                             double z0, double z1, double topBevel = 0.9) {
    auto makeLoop = [&](double shrink) {
        Poly2D leftS, rightS; leftS.reserve(segs + 1); rightS.reserve(segs + 1);
        for (int i = 0; i <= segs; ++i) {
            double t = (double)i / segs;
            Vec2 pt = c.eval(t), tan = c.deriv(t).norm(), nrm = tan.perp();
            double hw = std::max(0.35, halfWidthFn(t) - shrink);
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

// ============================================================================
// Custom Sculpted 3D Icons: Heart, Botanical Leaf, Cat, Bunny, Dog, Pomeranian!
// (Guaranteed simple CCW polygons with chunky 0.4 mm nozzle-friendly silhouettes!)
// ============================================================================

static Poly2D smoothClosedSpline(const std::vector<Vec2>& ctrl, int subdiv = 4) {
    // Chaikin corner-cutting subdivision for silky-smooth, guaranteed non-crossing organic silhouettes!
    Poly2D p = ctrl;
    for (int iter = 0; iter < subdiv; ++iter) {
        Poly2D next; next.reserve(p.size() * 2);
        int n = (int)p.size();
        for (int i = 0; i < n; ++i) {
            Vec2 a = p[i], b = p[(i + 1) % n];
            next.push_back(a * 0.75 + b * 0.25);
            next.push_back(a * 0.25 + b * 0.75);
        }
        p = std::move(next);
    }
    p = cleanPoly(p, 1e-3);
    if (polySignedArea(p) < 0) std::reverse(p.begin(), p.end());
    return p;
}

static Poly2D transformPoly(const Poly2D& in, Vec2 center, double scale, bool flipX = false) {
    Poly2D out; out.reserve(in.size());
    for (const auto& pt : in) out.push_back({center.x + (flipX ? -pt.x : pt.x) * scale, center.y + pt.y * scale});
    if (polySignedArea(out) < 0) std::reverse(out.begin(), out.end());
    return out;
}

static Poly2D makeHeartPoly(Vec2 center, double heightMm) {
    Poly2D p; int segs = 56;
    for (int i = 0; i < segs; ++i) {
        double t = 2.0 * PI * i / segs;
        double x = 16.0 * std::pow(std::sin(t), 3.0);
        double y = 13.0 * std::cos(t) - 5.0 * std::cos(2*t) - 2.0 * std::cos(3*t) - std::cos(4*t);
        p.push_back({x, y});
    }
    // Normalize to heightMm centered at center
    double minY = 1e9, maxY = -1e9;
    for (const auto& v : p) { minY = std::min(minY, v.y); maxY = std::max(maxY, v.y); }
    double sc = heightMm / (maxY - minY), midY = 0.5 * (minY + maxY);
    for (auto& v : p) v = {center.x + v.x * sc, center.y + (v.y - midY) * sc};
    if (polySignedArea(p) < 0) std::reverse(p.begin(), p.end());
    return cleanPoly(p, 1e-3);
}

static Poly2D makeLeafPoly(Vec2 base, double angleRad, double lengthMm, double halfWMm) {
    double ca = std::cos(angleRad), sa = std::sin(angleRad);
    auto rot = [&](double u, double v) -> Vec2 { return {base.x + u * ca - v * sa, base.y + u * sa + v * ca}; };
    Poly2D p; int segs = 14;
    for (int i = 0; i <= segs; ++i) {
        double t = (double)i / segs;
        p.push_back(rot(t * lengthMm, -halfWMm * std::sin(PI * t) * std::pow(1.0 - 0.15 * t, 0.5)));
    }
    for (int i = segs - 1; i >= 1; --i) {
        double t = (double)i / segs;
        p.push_back(rot(t * lengthMm, +halfWMm * std::sin(PI * t) * std::pow(1.0 - 0.15 * t, 0.5)));
    }
    if (polySignedArea(p) < 0) std::reverse(p.begin(), p.end());
    return cleanPoly(p, 1e-3);
}

// Sitting Cat Silhouette (unit height ~1.0, facing right: pointy ears + sleek back + graceful curled tail!)
static Poly2D makeCatIcon(Vec2 center, double heightMm, bool flipX = false) {
    std::vector<Vec2> ctrl = {
        {-0.24, -0.48}, {+0.34, -0.48}, // flat sitting base & front paws
        {+0.36, -0.36}, {+0.25, -0.26}, // front paw top -> chest
        {+0.26, -0.02}, {+0.32, +0.12}, // chest -> cheek/chin
        {+0.42, +0.18}, {+0.34, +0.26}, // cute cat nose -> forehead
        {+0.28, +0.49}, {+0.14, +0.34}, // RIGHT pointy cat ear!
        {+0.04, +0.34}, {-0.04, +0.50}, // crown -> LEFT pointy cat ear!
        {-0.12, +0.26}, {-0.09, +0.12}, // back of head -> neck
        {-0.22, -0.04}, {-0.26, -0.18}, // arched back -> tail top root
        {-0.38, -0.06}, {-0.34, +0.08}, // inner curve of graceful upright curled tail!
        {-0.42, +0.18}, {-0.54, +0.12}, // curled tail tip
        {-0.56, -0.08}, {-0.46, -0.28}, // outer sweep of tail
        {-0.32, -0.38},                 // tail bottom -> haunch
    };
    Poly2D s = smoothClosedSpline(ctrl, 2);
    return transformPoly(s, center, heightMm, flipX);
}

// Sitting Bunny Silhouette (tall unmistakable dual upright bunny ears + fluffy round cotton tail!)
static Poly2D makeBunnyIcon(Vec2 center, double heightMm, bool flipX = false) {
    std::vector<Vec2> ctrl = {
        {-0.32, -0.46}, {+0.36, -0.46}, // flat base & tucked paws
        {+0.38, -0.34}, {+0.28, -0.26}, // front paw -> chest
        {+0.32, -0.10}, {+0.42, -0.02}, // chest -> bunny nose
        {+0.38, +0.08}, {+0.24, +0.16}, // nose -> forehead
        {+0.32, +0.46}, {+0.22, +0.50}, // FRONT tall upright bunny ear!
        {+0.12, +0.22}, {+0.06, +0.22}, // gap between the two bunny ears!
        {-0.04, +0.49}, {-0.14, +0.46}, // BACK tall angled bunny ear!
        {-0.10, +0.12}, {-0.28, -0.04}, // neck -> plump rounded back
        {-0.38, -0.20}, {-0.48, -0.22}, // back -> fluffy round pom-pom tail!
        {-0.52, -0.34}, {-0.42, -0.42}, // bottom of fluffy tail -> haunch
    };
    Poly2D s = smoothClosedSpline(ctrl, 2);
    return transformPoly(s, center, heightMm, flipX);
}

// Noble Sitting Dog Silhouette (Freedom! Distinct dog snout, alert ear, proud chest, cheerful upward tail!)
static Poly2D makeDogIcon(Vec2 center, double heightMm, bool flipX = false) {
    std::vector<Vec2> ctrl = {
        {-0.34, -0.48}, {+0.36, -0.48}, // sitting base & front paws
        {+0.38, -0.36}, {+0.24, -0.26}, // paw -> upright front leg
        {+0.24, +0.02}, {+0.36, +0.12}, // proud chest -> jaw
        {+0.52, +0.16}, {+0.52, +0.28}, // distinct dog muzzle/snout!
        {+0.34, +0.34}, {+0.24, +0.46}, // stop -> forehead -> ear tip
        {+0.10, +0.48}, {+0.02, +0.28}, // perky/folded dog ear -> back of head
        {-0.04, +0.12}, {-0.22, -0.08}, // neck -> sloping strong dog back
        {-0.30, -0.14}, {-0.44, +0.08}, // tail top edge rising cheerfully behind!
        {-0.54, +0.04}, {-0.46, -0.14}, // tail tip -> outer underside
        {-0.36, -0.28}, {-0.38, -0.38}, // tail base -> strong haunch
    };
    Poly2D s = smoothClosedSpline(ctrl, 2);
    return transformPoly(s, center, heightMm, flipX);
}

// Fluffy Pomeranian Silhouette (Ruby! Tiny perky spitz ears, fluffy ruff chest, iconic plumed tail curled over back!)
static Poly2D makePomeranianIcon(Vec2 center, double heightMm, bool flipX = false) {
    std::vector<Vec2> ctrl = {
        {-0.30, -0.46}, {+0.32, -0.46}, // dainty compact paws
        {+0.34, -0.34}, {+0.28, -0.24}, // paw -> FLUFFY POM CHEST RUFF!
        {+0.40, -0.10}, {+0.36, +0.06}, // big fluffy chest puff!
        {+0.48, +0.14}, {+0.44, +0.24}, // tiny foxy Pom muzzle!
        {+0.32, +0.30}, {+0.26, +0.48}, // front tiny pointed spitz ear!
        {+0.16, +0.36}, {+0.08, +0.48}, // back tiny pointed spitz ear!
        {-0.02, +0.30}, {-0.04, +0.18}, // fluffy crown -> neck
        {-0.18, +0.34}, {-0.38, +0.32}, // ICONIC FLUFFY PLUMED TAIL CURLED OVER BACK!
        {-0.48, +0.16}, {-0.44, -0.08}, // fluffy tail plume outer curve
        {-0.40, -0.28}, {-0.36, -0.40}, // fluffy rear -> dainty back paw
    };
    Poly2D s = smoothClosedSpline(ctrl, 2);
    return transformPoly(s, center, heightMm, flipX);
}

enum class PetKind { Cat, Bunny, Dog, Pomeranian };
static void addPetIcon(Mesh& out, PetKind kind, Vec2 center, double heightMm, double z0, double z1, bool flipX = false) {
    Poly2D p;
    switch (kind) {
        case PetKind::Cat:        p = makeCatIcon(center, heightMm, flipX); break;
        case PetKind::Bunny:      p = makeBunnyIcon(center, heightMm, flipX); break;
        case PetKind::Dog:        p = makeDogIcon(center, heightMm, flipX); break;
        case PetKind::Pomeranian: p = makePomeranianIcon(center, heightMm, flipX); break;
    }
    extrudePolygons2D(out, {p}, z0, z1);
}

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

// Shared Monumental DELONG FAMILY Plinth
static void buildDelongPlinth(double plinthW, double plinthH, double plinthD, double bondOverlap,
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
    addCenteredTextToMesh(mTitle, "DELONG", "AvenirNext-Heavy", 21.5, 4.6, 0.0, 23.6, plinthD - bondOverlap, plinthD + 3.8);
    double famW = addCenteredTextToMesh(mAccent, "FAMILY", "AvenirNext-Heavy", 6.6, 3.0, 0.0, 7.4, plinthD - bondOverlap, plinthD + 2.4);
    double ruleStart = 0.5 * famW + 6.5, ruleEnd = 0.5 * plinthW - 15.0;
    extrudePolygons2D(mAccent, {makeTaperedRule(-ruleEnd, -ruleStart, 7.4, 1.05, 0.65)}, plinthD - bondOverlap, plinthD + 2.0);
    extrudePolygons2D(mAccent, {makeTaperedRule(+ruleStart, +ruleEnd, 7.4, 1.05, 0.65)}, plinthD - bondOverlap, plinthD + 2.0);
    extrudePolygons2D(mAccent, {makeDiamond({-ruleEnd - 3.8, 7.4}, 1.8, 1.8)}, plinthD - bondOverlap, plinthD + 2.2);
    extrudePolygons2D(mAccent, {makeDiamond({+ruleEnd + 3.8, 7.4}, 1.8, 1.8)}, plinthD - bondOverlap, plinthD + 2.2);
}

// ============================================================================
// BVH Studio Raytracer
// ============================================================================

struct Material { Vec3 albedo; double roughness; double metallic; };
struct RenderTri { Vec3 a, b, c, faceN, bmin, bmax, cent; int matId; };
struct BVHNode { Vec3 bmin{1e18, 1e18, 1e18}, bmax{-1e18, -1e18, -1e18}; int left = -1, right = -1, start = 0, count = 0; };

struct StudioScene {
    std::vector<Material> mats; std::vector<RenderTri> tris; std::vector<BVHNode> nodes;
    double floorZ = 0.0; bool drawBuildPlate = false;

    void addMesh(const Mesh& m, int matId) {
        for (const auto& t : m.tris) {
            RenderTri rt; rt.a = m.verts[t.a]; rt.b = m.verts[t.b]; rt.c = m.verts[t.c];
            rt.faceN = (rt.b - rt.a).cross(rt.c - rt.a).norm();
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
                        hit.t = t; hit.pos = o + d * t; Vec3 n = tr.faceN; if (n.dot(d) > 0) n = -n;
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
                double dist = std::hypot(hit.pos.x, hit.pos.y), fade = std::exp(-dist * dist / (460.0 * 460.0));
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
    scene.renderPNG(conceptDir + "/Hero_Preview.png", 1280, 1020, {145.0, -370.0, lookZ + 55.0}, {0.0, -14.0, lookZ}, 36.0);
    scene.renderPNG(conceptDir + "/Front_Elevation.png", 1280, 1020, {0.0, -385.0, lookZ + 2.0}, {0.0, -14.0, lookZ}, 35.0);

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
    plate.renderPNG(conceptDir + "/P2S_BuildPlate_Layout.png", 1100, 880, {150.0, -305.0, 295.0}, {0.0, -5.0, 10.0}, 42.0);
}

// ============================================================================
// CONCEPT 01: Tree of Life Family Medallion
//   Outer circular gallery halo + intertwined trunk & branches + sculpted leaves
//   + Parents heart-trunk (Brittany & Kevin) + 3 Daughters canopy (Hannah, Juliet, Brynlee)
//   + 5 Pets garden meadow with sculpted Cat / Dog / Bunny / Pomeranian silhouettes!
// ============================================================================
static void buildConcept01TreeOfLife(const std::string& rootDir) {
    std::string dir = rootDir + "/01_Tree_Of_Life_Medallion";
    const double plinthW = 232.0, plinthH = 36.0, plinthD = 28.0, bond = 0.6;
    const std::string f = "AvenirNext-Heavy";

    Mesh mPlinth, mTitle, mPlinthAcc;
    Mesh mTreeArchAndBranches, mGoldHaloAndLeaves;
    Mesh mParentPods, mKidPods, mPetPods;
    Mesh mParentText, mKidText, mPetTextAndIcons;

    buildDelongPlinth(plinthW, plinthH, plinthD, bond, mPlinth, mTitle, mPlinthAcc);

    // 1. Grand Open Arch Halo Frame rising from the DELONG FAMILY plinth (pure circular arc R=112!)
    const double archCY = 82.0;
    const double archROut = 116.0; // Total height = 82 + 116 = 198 mm, width = 232 mm -> fits 256x256 P2S bed!
    // Angle where circle meets plinth top Y = 36: sin(a) = (36 - 82)/116 = -0.396 -> a = -23.3 deg!
    {
        auto buildHaloRing = [&](Mesh& target, double rMid, double hw, double z0, double z1, double bevel) {
            const int segs = 120;
            const double a0 = -0.155 * PI, a1 = 1.155 * PI; // anchors deeply inside plinth at y ~ 27 mm (>0)!
            auto mk = [&](double shrink) {
                double rIn = rMid - std::max(0.3, hw - shrink), rOut = rMid + std::max(0.3, hw - shrink);
                double da = shrink / rMid;
                Poly2D loop; loop.reserve(2 * (segs + 1));
                for (int i = 0; i <= segs; ++i) { double a = (a0+da) + ((a1-da)-(a0+da))*i/segs; loop.push_back({rOut*std::cos(a), archCY + rOut*std::sin(a)}); }
                for (int i = segs; i >= 0; --i) { double a = (a0+da) + ((a1-da)-(a0+da))*i/segs; loop.push_back({rIn*std::cos(a), archCY + rIn*std::sin(a)}); }
                if (polySignedArea(loop) < 0) std::reverse(loop.begin(), loop.end());
                return loop;
            };
            double b = std::min(bevel, 0.45 * (z1 - z0));
            loftSimpleLoopRings(target, {mk(0), mk(0), mk(b)}, {z0, z1 - b, z1});
        };
        buildHaloRing(mTreeArchAndBranches, archROut - 5.5, 5.5, 0.0, 17.5, 1.1);
        buildHaloRing(mGoldHaloAndLeaves,   archROut - 3.0, 1.5, 17.5 - bond, 19.8, 0.45);
    }

    // 2. Sculpted Tree of Life Trunk, Roots & Sweeping Canopy Branches (Z = 0..16.5 mm, gold spine on trunk!)
    {
        // Intertwined Twin Trunk curves rising from plinth center into the 3 daughter canopy pods
        BezierCurve2D trunkL{{-18, 26}, {-28, 78}, {-22, 118}, {-62, 152}}; // sweeps to Hannah (left)
        BezierCurve2D trunkR{{+18, 26}, {+28, 78}, {+22, 118}, {+62, 152}}; // sweeps to Brynlee (right)
        BezierCurve2D trunkC{{  0, 26}, { -6, 90}, { +6, 134}, {  0, 176}}; // rises straight to Juliet (crown)
        // Outer graceful boughs tying Hannah & Brynlee to the circular medallion rim
        BezierCurve2D boughL{{-62, 152}, {-88, 158}, {-96, 136}, {-104, 120}};
        BezierCurve2D boughR{{+62, 152}, {+88, 158}, {+96, 136}, {+104, 120}};
        // Sweeping root tendrils tying all 5 pet pods along the lower garden meadow to the plinth & trunk!
        BezierCurve2D rootL{{-12, 68}, {-44, 62}, {-76, 56}, {-94, 60}};
        BezierCurve2D rootR{{+12, 68}, {+44, 62}, {+76, 56}, {+94, 60}};

        addBeveledRibbon(mTreeArchAndBranches, trunkL, 48, [](double t){ return 6.0 - 2.4*t; }, 0.0, 16.5, 0.9);
        addBeveledRibbon(mTreeArchAndBranches, trunkR, 48, [](double t){ return 6.0 - 2.4*t; }, 0.0, 16.5, 0.9);
        addBeveledRibbon(mTreeArchAndBranches, trunkC, 48, [](double t){ return 5.8 - 2.2*t; }, 0.0, 16.5, 0.9);
        addBeveledRibbon(mTreeArchAndBranches, boughL, 32, [](double t){ return 3.6 - 0.8*t; }, 0.0, 16.0, 0.8);
        addBeveledRibbon(mTreeArchAndBranches, boughR, 32, [](double t){ return 3.6 - 0.8*t; }, 0.0, 16.0, 0.8);
        addBeveledRibbon(mTreeArchAndBranches, rootL,  36, [](double t){ return 4.6 - 0.8*t; }, 0.0, 16.0, 0.8);
        addBeveledRibbon(mTreeArchAndBranches, rootR,  36, [](double t){ return 4.6 - 0.8*t; }, 0.0, 16.0, 0.8);

        // Delicate sculpted golden botanical leaves nestled cleanly INSIDE the circular canopy medallion!
        struct LeafDef { Vec2 pos; double angDeg, len, hw; };
        std::vector<LeafDef> leaves = {
            {{-34, 174}, 148, 16, 4.8}, {{+34, 174},  32, 16, 4.8},
            {{-84, 130}, 200, 15, 4.5}, {{+84, 130}, -20, 15, 4.5},
            {{-74, 158}, 140, 14, 4.3}, {{+74, 158},  40, 14, 4.3},
            {{-34, 130}, 162, 13, 4.2}, {{+34, 130},  18, 13, 4.2},
            {{-92,  94}, 150, 14, 4.2}, {{+92,  94},  30, 14, 4.2},
        };
        for (const auto& lf : leaves) {
            Poly2D lp = makeLeafPoly(lf.pos, lf.angDeg * PI / 180.0, lf.len, lf.hw);
            extrudePolygons2D(mTreeArchAndBranches, {lp}, 0.0, 15.0);
            Poly2D lpGold = makeLeafPoly(lf.pos + Vec2(std::cos(lf.angDeg*PI/180.0)*2.2, std::sin(lf.angDeg*PI/180.0)*2.2),
                                         lf.angDeg * PI / 180.0, lf.len - 4.4, lf.hw - 1.5);
            extrudePolygons2D(mGoldHaloAndLeaves, {lpGold}, 15.0 - bond, 17.6);
        }
    }

    // 3. Parents Heart-Trunk Anchor: BRITTANY (38) & KEVIN (36) joined by a gleaming Golden Heart!
    {
        const double py = 104.0, zPar = 25.5;
        addBeveledRoundedBlock(mParentPods, {-48.0, py}, 82.0, 26.0, 11.0, 0.0, zPar, 1.1, 8);
        addBeveledRoundedBlock(mParentPods, {+48.0, py}, 82.0, 26.0, 11.0, 0.0, zPar, 1.1, 8);
        addRoundedFrame(mGoldHaloAndLeaves, {-48.0, py}, 78.6, 22.6, 9.5, 1.6, zPar - bond, zPar + 1.8);
        addRoundedFrame(mGoldHaloAndLeaves, {+48.0, py}, 78.6, 22.6, 9.5, 1.6, zPar - bond, zPar + 1.8);

        addCenteredTextToMesh(mParentText, "BRITTANY", f, 11.6, 0.6, -48.0, py, zPar - bond, zPar + 3.8);
        addCenteredTextToMesh(mParentText, "KEVIN",    f, 12.6, 1.2, +48.0, py, zPar - bond, zPar + 3.8);

        // Central Sculpted Golden Heart joining Brittany & Kevin right on the Tree Trunk!
        addBeveledOvalPod(mParentPods, {0.0, py}, 15.0, 15.0, 0.0, zPar + 1.2, 1.0);
        extrudePolygons2D(mGoldHaloAndLeaves, {makeHeartPoly({0.0, py - 0.5}, 18.0)}, zPar + 1.2 - bond, zPar + 4.8);
    }

    // 4. Upper Canopy — The 3 Daughters (gracefully scaled by age: Hannah 11, Juliet 6, Brynlee 2!)
    {
        const double zKid = 23.5;
        // Hannah (11) — left canopy pod (largest daughter oval)
        addBeveledRoundedBlock(mKidPods, {-56.0, 145.0}, 70.0, 24.5, 11.5, 0.0, zKid, 1.0, 8);
        addRoundedFrame(mGoldHaloAndLeaves, {-56.0, 145.0}, 66.8, 21.3, 10.0, 1.5, zKid - bond, zKid + 1.6);
        addCenteredTextToMesh(mKidText, "HANNAH", f, 10.8, 0.6, -56.0, 145.0, zKid - bond, zKid + 3.6);

        // Juliet (6) — top center crown pod
        addBeveledRoundedBlock(mKidPods, {0.0, 173.0}, 64.0, 23.5, 11.0, 0.0, zKid + 1.0, 1.0, 8);
        addRoundedFrame(mGoldHaloAndLeaves, {0.0, 173.0}, 60.8, 20.3, 9.5, 1.5, zKid + 1.0 - bond, zKid + 2.6);
        addCenteredTextToMesh(mKidText, "JULIET", f, 10.4, 0.7, 0.0, 173.0, zKid + 1.0 - bond, zKid + 4.6);

        // Brynlee (2) — right canopy pod
        addBeveledRoundedBlock(mKidPods, {+56.0, 145.0}, 68.0, 23.5, 11.0, 0.0, zKid, 1.0, 8);
        addRoundedFrame(mGoldHaloAndLeaves, {+56.0, 145.0}, 64.8, 20.3, 9.5, 1.5, zKid - bond, zKid + 1.6);
        addCenteredTextToMesh(mKidText, "BRYNLEE", f, 9.8, 0.4, +56.0, 145.0, zKid - bond, zKid + 3.6);
    }

    // 5. Lower Root Garden — All 5 Beloved Pets with Custom Sculpted Animal Silhouettes!
    {
        struct PetDef { std::string name; PetKind kind; double x, y; bool flip; };
        // Gentle smiling meadow arc right above the DELONG FAMILY plinth!
        std::vector<PetDef> pets = {
            {"CLOVER",  PetKind::Cat,        -84.0, 62.0, false},
            {"BONNIE",  PetKind::Cat,        -42.0, 56.5, false},
            {"FREEDOM", PetKind::Dog,          0.0, 54.5, false},
            {"CLOVER",  PetKind::Bunny,      +42.0, 56.5, true },
            {"RUBY",    PetKind::Pomeranian, +84.0, 62.0, true },
        };
        const double zPet = 21.5;
        for (const auto& pt : pets) {
            // Anchor foot connecting each pet pod cleanly into plinth (Y=30)
            addBeveledRoundedBlock(mTreeArchAndBranches, {pt.x, 42.0}, 14.0, 26.0, 2.0, 0.0, 15.5, 0.6, 5);
            // Charming rounded badge pod (38.5 x 32.0 mm)
            addBeveledRoundedBlock(mPetPods, {pt.x, pt.y}, 39.0, 31.0, 7.5, 0.0, zPet, 0.9, 7);
            addRoundedFrame(mGoldHaloAndLeaves, {pt.x, pt.y}, 36.2, 28.2, 6.2, 1.2, zPet - bond, zPet + 1.5);
            // Custom sculpted 3D animal silhouette above the name!
            addPetIcon(mPetTextAndIcons, pt.kind, {pt.x, pt.y + 5.6}, 13.0, zPet - bond, zPet + 3.4, pt.flip);
            // Crisp block-letter pet name with generous margin inside gold bezel!
            double fs = (pt.name.size() >= 7) ? 5.6 : (pt.name.size() >= 6 ? 6.2 : 6.8);
            addCenteredTextToMesh(mPetTextAndIcons, pt.name, f, fs, 0.25, pt.x, pt.y - 7.6, zPet - bond, zPet + 3.2);
        }
    }

    // 4-Slot Luxury Botanical Gallery AMS Palette:
    // 0: Matte Charcoal Slate | 1: Pearl Ivory | 2: Champagne Gold | 3: Deep Forest Emerald / Pine
    std::vector<Material> mats = {
        {Vec3(0.11, 0.125, 0.155), 0.44, 0.06}, // 0: Matte Charcoal (Plinth & Parent Pods)
        {Vec3(0.95, 0.935, 0.90),  0.34, 0.04}, // 1: Pearl Ivory (Names & Pet Icons)
        {Vec3(0.87, 0.70, 0.36),   0.20, 0.82}, // 2: Silk Champagne Gold (Halo, Heart, Leaves, Frames, DELONG)
        {Vec3(0.16, 0.30, 0.25),   0.40, 0.06}, // 3: Deep Forest Sage (Tree Trunk, Branches, Canopy & Pet Pods)
    };

    std::vector<PartEntry> parts = {
        {"01_Delong_Base_Plinth.stl",        mPlinth,              0, 0.5, 0.00},
        {"02_Tree_Frame_And_Branches.stl",   mTreeArchAndBranches, 3, 0.5, 0.03},
        {"03_Parent_Pods_Kevin_Brittany.stl",mParentPods,          0, 0.5, 0.01},
        {"04_Kid_Pods_Hannah_Juliet_Brynlee.stl", mKidPods,        3, 0.5, 0.01},
        {"05_Pet_Pods_Five_Pets.stl",        mPetPods,             0, 0.5, 0.01},
        {"06_Plinth_Accent_And_Family.stl",  mPlinthAcc,           2, plinthD - bond + 0.05, 0.00},
        {"07_Title_Delong_Block_Letters.stl",mTitle,               2, plinthD - bond + 0.05, 0.00},
        {"08_Gold_Halo_Heart_Leaves_Trim.stl",mGoldHaloAndLeaves,  2, 15.0 - bond + 0.05, 0.00},
        {"09_Letters_Parents.stl",           mParentText,          1, 25.5 - bond + 0.05, 0.00},
        {"10_Letters_Kids.stl",              mKidText,             1, 23.5 - bond + 0.05, 0.00},
        {"11_Letters_And_Icons_Pets.stl",    mPetTextAndIcons,     1, 21.5 - bond + 0.05, 0.00},
    };

    exportAndRenderConcept(dir, "Delong_01_TreeOfLife", plinthW, plinthD, parts, mats);
}

// ============================================================================
// CONCEPT 02: 10-Piece Interlocking Family Puzzle Mosaic
//   3-Tier Classic Jigsaw Lock:
//     Top Row (2 Grand Pieces):     BRITTANY (38) <-> KEVIN (36) + Golden Center Heart
//     Middle Row (3 Kid Pieces):    HANNAH (11) <-> JULIET (6) <-> BRYNLEE (2)
//     Bottom Row (5 Pet Pieces):    CLOVER(cat) <-> BONNIE(cat) <-> FREEDOM(dog) <-> CLOVER(bunny) <-> RUBY(pom)
// ============================================================================
static Poly2D makePuzzlePieceMulti(double x0, double x1, double y0, double y1,
                                   const std::vector<std::pair<double,int>>& botTabs,   // (xPos, dir)
                                   const std::vector<std::pair<double,int>>& rightTabs, // (yPos, dir)
                                   const std::vector<std::pair<double,int>>& topTabs,   // (xPos, dir)
                                   const std::vector<std::pair<double,int>>& leftTabs,  // (yPos, dir)
                                   double inset, double knobScale = 1.0) {
    Poly2D raw;
    double ix0 = x0 + inset, ix1 = x1 - inset, iy0 = y0 + inset, iy1 = y1 - inset;

    auto buildEdge = [&](Vec2 A, Vec2 B, const std::vector<std::pair<double,int>>& tabs, bool horiz, bool rS, bool rE) {
        Vec2 d = B - A; double L = d.len(); Vec2 T = d * (1.0 / L); Vec2 N = {T.y, -T.x};
        double cTrim = std::max(0.5, 4.0 - inset);
        double s0 = rS ? cTrim : 0.0, s1 = rE ? (L - cTrim) : L;
        raw.push_back(A + T * s0);

        // Sort tabs in order along A -> B
        std::vector<std::pair<double,int>> ordered;
        for (const auto& tb : tabs) {
            double coord = tb.first;
            double distAlong = horiz ? ((coord - A.x) * T.x) : ((coord - A.y) * T.y);
            if (distAlong > 8.0 && distAlong < L - 8.0) ordered.push_back({distAlong, tb.second});
        }
        std::sort(ordered.begin(), ordered.end(), [](auto& a, auto& b){ return a.first < b.first; });

        for (const auto& tb : ordered) {
            double pos = tb.first;
            int dir = tb.second;
            if (dir == 0) continue;
            double sgn = (double)dir;
            double delta = -sgn * inset;
            double span  = 8.8 * knobScale + delta;
            double neckX = 4.0 * knobScale + delta;
            double headX = 6.2 * knobScale + delta;
            double reach = 9.6 * knobScale + delta;

            auto pt = [&](double du, double dv) -> Vec2 { return A + T * (pos + du) + N * (sgn * dv); };
            auto addCubic = [&](Vec2 p0, Vec2 p1, Vec2 p2, Vec2 p3, int steps) {
                for (int i = 1; i <= steps; ++i) {
                    double t = (double)i / steps, u = 1.0 - t;
                    raw.push_back(p0*(u*u*u) + p1*(3*u*u*t) + p2*(3*u*t*t) + p3*(t*t*t));
                }
            };
            Vec2 q0 = pt(-span, 0.0);
            raw.push_back(q0);
            addCubic(q0, pt(-neckX + 0.5, 0.3), pt(-headX - 0.5, 3.6*knobScale), pt(-headX, 6.8*knobScale), 8);
            addCubic(pt(-headX, 6.8*knobScale), pt(-headX + 0.4, reach + 1.4*knobScale), pt(+headX - 0.4, reach + 1.4*knobScale), pt(+headX, 6.8*knobScale), 12);
            addCubic(pt(+headX, 6.8*knobScale), pt(+headX + 0.5, 3.6*knobScale), pt(+neckX - 0.5, 0.3), pt(+span, 0.0), 8);
        }
        if (rE) raw.push_back(A + T * s1);
    };

    bool rBL = botTabs.empty() && leftTabs.empty();
    bool rBR = botTabs.empty() && rightTabs.empty();
    bool rTR = topTabs.empty() && rightTabs.empty();
    bool rTL = topTabs.empty() && leftTabs.empty();

    buildEdge({ix0, iy0}, {ix1, iy0}, botTabs,   true,  rBL, rBR);
    buildEdge({ix1, iy0}, {ix1, iy1}, rightTabs, false, rBR, rTR);
    buildEdge({ix1, iy1}, {ix0, iy1}, topTabs,   true,  rTR, rTL);
    buildEdge({ix0, iy1}, {ix0, iy0}, leftTabs,  false, rTL, rBL);
    return raw;
}

static void addBeveledMultiPuzzle(Mesh& out, double x0, double x1, double y0, double y1,
                                  const std::vector<std::pair<double,int>>& botTabs,
                                  const std::vector<std::pair<double,int>>& rightTabs,
                                  const std::vector<std::pair<double,int>>& topTabs,
                                  const std::vector<std::pair<double,int>>& leftTabs,
                                  double seam, double z0, double z1, double bevel = 0.8, double knobScale = 1.0) {
    double b = std::min(bevel, 0.4 * (z1 - z0));
    Poly2D bot = makePuzzlePieceMulti(x0, x1, y0, y1, botTabs, rightTabs, topTabs, leftTabs, seam, knobScale);
    Poly2D top = makePuzzlePieceMulti(x0, x1, y0, y1, botTabs, rightTabs, topTabs, leftTabs, seam + b, knobScale);
    loftSimpleLoopRings(out, {bot, bot, top}, {z0, z1 - b, z1});
}

static void buildConcept02Puzzle10(const std::string& rootDir) {
    std::string dir = rootDir + "/02_Heart_Interlocking_Puzzle_Mosaic";
    const double plinthW = 236.0, plinthH = 36.0, plinthD = 28.0, bond = 0.6;
    const double totalW = 220.0; // X in [-110, +110]
    const double y0 = plinthH;   // 36.0
    const double hPets = 44.0, hKids = 46.0, hParents = 50.0; // total puzzle height = 140 mm -> Y = 36..176!
    const double y1 = y0 + hPets;    // 80.0
    const double y2 = y1 + hKids;    // 126.0
    const double y3 = y2 + hParents; // 176.0
    const double seam = 0.65;
    const std::string f = "AvenirNext-Heavy";

    Mesh mPlinth, mTitle, mPlinthAcc, mBacker, mHeartBadge;
    Mesh mPiecesSlot0, mPiecesSlot1, mPiecesSlot2, mPiecesSlot3;
    Mesh mTextSlot0, mTextSlot1, mTextSlot2, mTextSlot3;

    buildDelongPlinth(plinthW, plinthH, plinthD, bond, mPlinth, mTitle, mPlinthAcc);

    // Hidden structural shadow backplate tying all 10 interlocking puzzle pieces & plinth cleanly together
    addBeveledRoundedBlock(mBacker, {0.0, 0.5*(y0+y3) - 1.5}, totalW - 6.0, (y3 - y0) - 3.0, 5.0, 0.0, 14.5, 0.5, 8);
    addBeveledRoundedBlock(mBacker, {0.0, y0}, totalW - 14.0, 14.0, 2.0, 0.0, 18.0, 0.5, 6);

    // Row 3 (Top — Parents): Brittany [-110, 0], Kevin [0, +110]
    // Shared tabs down into Kids Row at X = -72, -18, +18, +72 -> wait: Kids dividers at X = -36.67, +36.67!
    // Put vertical tabs cleanly inside each piece:
    //   Brittany <-> Hannah at X = -73.0 (+1 down from Brittany)
    //   Brittany <-> Juliet at X = -18.0 (-1 up from Juliet)
    //   Kevin    <-> Juliet at X = +18.0 (+1 down from Kevin)
    //   Kevin    <-> Brynlee at X = +73.0 (-1 up from Brynlee)
    //   Brittany <-> Kevin at Y = 0.5*(y2+y3) = 151.0 (+1 right from Brittany)
    double zBrit = 25.5, zKev = 24.5;
    addBeveledMultiPuzzle(mPiecesSlot3, -110, 0, y2, y3, {{-73,+1}, {-18,-1}}, {{151,+1}}, {}, {}, seam, 0.0, zBrit, 0.85, 1.0);
    addBeveledMultiPuzzle(mPiecesSlot2, 0, +110, y2, y3, {{+18,+1}, {+73,-1}}, {}, {}, {{151,-1}}, seam, 0.0, zKev,  0.85, 1.0);
    addCenteredTextToMesh(mTextSlot1, "BRITTANY", f, 15.2, 0.8, -58.0, 152.5, zBrit - bond, zBrit + 3.8);
    addCenteredTextToMesh(mTextSlot0, "KEVIN",    f, 16.5, 1.5, +59.0, 152.5, zKev  - bond, zKev  + 3.8);

    // Sculpted Golden Heart Medallion crowning the top center seam between Brittany & Kevin!
    addBeveledOvalPod(mPiecesSlot0, {0.0, y3 + 3.0}, 15.5, 15.5, 0.0, 26.2, 1.0);
    extrudePolygons2D(mHeartBadge, {makeHeartPoly({0.0, y3 + 2.5}, 18.5)}, 26.2 - bond, 29.8);

    // Row 2 (Middle — Daughters): Hannah [-110, -36.67], Juliet [-36.67, +36.67], Brynlee [+36.67, +110]
    // Pets dividers at X = -66, -22, +22, +66 (5 pieces of width 44 mm!)
    // Vertical locks between Kids and Pets:
    //   Hannah  <-> Clover(Cat) at X = -88 (+1 down)
    //   Hannah  <-> Bonnie      at X = -51 (-1 up)
    //   Juliet  <-> Freedom     at X =   0 (+1 down)
    //   Brynlee <-> Clover(Bun) at X = +51 (-1 up)
    //   Brynlee <-> Ruby        at X = +88 (+1 down)
    double k1 = -110.0, k2 = -36.67, k3 = +36.67, k4 = +110.0;
    double yKidMid = 0.5 * (y1 + y2); // 103.0
    double zHan = 23.0, zJul = 24.5, zBry = 23.0;
    addBeveledMultiPuzzle(mPiecesSlot1, k1, k2, y1, y2, {{-88,+1},{-51,-1}}, {{yKidMid,+1}}, {{-73,-1}}, {}, seam, 0.0, zHan, 0.8, 0.82);
    addBeveledMultiPuzzle(mPiecesSlot0, k2, k3, y1, y2, {{0,+1}},            {{yKidMid,-1}}, {{-18,+1},{+18,-1}}, {{yKidMid,-1}}, seam, 0.0, zJul, 0.8, 0.82);
    addBeveledMultiPuzzle(mPiecesSlot3, k3, k4, y1, y2, {{+51,-1},{+88,+1}}, {},             {{+73,+1}}, {{yKidMid,+1}}, seam, 0.0, zBry, 0.8, 0.82);

    addCenteredTextToMesh(mTextSlot3, "HANNAH",  f, 11.4, 0.5, 0.5*(k1+k2) - 1.5, yKidMid + 1.0, zHan - bond, zHan + 3.6);
    addCenteredTextToMesh(mTextSlot2, "JULIET",  f, 11.4, 0.7, 0.0,               yKidMid - 1.0, zJul - bond, zJul + 3.6);
    addCenteredTextToMesh(mTextSlot1, "BRYNLEE", f, 10.6, 0.3, 0.5*(k3+k4) + 1.5, yKidMid + 1.0, zBry - bond, zBry + 3.6);

    // Row 1 (Bottom — 5 Beloved Pets with Sculpted Silhouettes!): widths 44 mm each: [-110,-66,-22,+22,+66,+110]
    double yPetMid = 0.5 * (y0 + y1); // 58.0
    struct PetPuz { std::string name; PetKind kind; double x0, x1, z; int pSlot, tSlot;
                    std::vector<std::pair<double,int>> rT, tT, lT; bool flip; };
    std::vector<PetPuz> petPuzzles = {
        {"CLOVER",  PetKind::Cat,        -110, -66, 22.5, 0, 2, {{yPetMid,+1}}, {{-88,-1}}, {},             false},
        {"BONNIE",  PetKind::Cat,        -66,  -22, 23.5, 2, 0, {{yPetMid,-1}}, {{-51,+1}}, {{yPetMid,-1}}, false},
        {"FREEDOM", PetKind::Dog,        -22,  +22, 22.0, 1, 3, {{yPetMid,+1}}, {{  0,-1}}, {{yPetMid,+1}}, false},
        {"CLOVER",  PetKind::Bunny,      +22,  +66, 23.5, 0, 1, {{yPetMid,-1}}, {{+51,+1}}, {{yPetMid,-1}}, true },
        {"RUBY",    PetKind::Pomeranian, +66, +110, 22.5, 2, 0, {},             {{+88,-1}}, {{yPetMid,+1}}, true },
    };
    Mesh* pMeshes[4] = {&mPiecesSlot0, &mPiecesSlot1, &mPiecesSlot2, &mPiecesSlot3};
    Mesh* tMeshes[4] = {&mTextSlot0,   &mTextSlot1,   &mTextSlot2,   &mTextSlot3};

    for (const auto& pp : petPuzzles) {
        addBeveledMultiPuzzle(*pMeshes[pp.pSlot], pp.x0, pp.x1, y0, y1, {}, pp.rT, pp.tT, pp.lT, seam, 0.0, pp.z, 0.75, 0.68);
        double cx = 0.5 * (pp.x0 + pp.x1);
        // Nudge icon slightly clear of top socket if top has inward socket (-1)
        bool hasTopSocket = (!pp.tT.empty() && pp.tT[0].second == -1);
        double iconY = hasTopSocket ? (yPetMid + 2.0) : (yPetMid + 5.8);
        double textY = hasTopSocket ? (yPetMid - 10.5) : (yPetMid - 9.0);
        addPetIcon(*tMeshes[pp.tSlot], pp.kind, {cx, iconY}, 12.2, pp.z - bond, pp.z + 3.2, pp.flip);
        double fs = (pp.name.size() >= 7) ? 5.7 : 6.6;
        addCenteredTextToMesh(*tMeshes[pp.tSlot], pp.name, f, fs, 0.25, cx, textY, pp.z - bond, pp.z + 3.2);
    }

    std::vector<Material> mats = {
        {Vec3(0.11, 0.125, 0.155), 0.44, 0.06}, // 0: Matte Charcoal
        {Vec3(0.95, 0.935, 0.90),  0.34, 0.04}, // 1: Pearl Ivory
        {Vec3(0.87, 0.70, 0.36),   0.22, 0.80}, // 2: Champagne Gold
        {Vec3(0.17, 0.25, 0.37),   0.38, 0.08}, // 3: Deep Slate Navy
    };

    std::vector<PartEntry> parts = {
        {"01_Delong_Base_Plinth.stl",        mPlinth,      0, 0.5, 0.00},
        {"02_Puzzle_Shadow_Backer.stl",      mBacker,      0, 0.5, 0.04},
        {"03_Plinth_Accent_And_Family.stl",  mPlinthAcc,   2, plinthD - bond + 0.05, 0.00},
        {"04_Title_Delong_Block_Letters.stl",mTitle,       2, plinthD - bond + 0.05, 0.00},
        {"05_Puzzle_Pieces_Charcoal.stl",    mPiecesSlot0, 0, 0.5, 0.01},
        {"06_Puzzle_Pieces_Ivory.stl",       mPiecesSlot1, 1, 0.5, 0.01},
        {"07_Puzzle_Pieces_Gold.stl",        mPiecesSlot2, 2, 0.5, 0.01},
        {"08_Puzzle_Pieces_Navy.stl",        mPiecesSlot3, 3, 0.5, 0.01},
        {"09_Gold_Crown_Heart_Badge.stl",    mHeartBadge,  2, 26.2 - bond + 0.05, 0.00},
        {"10_Letters_Icons_Charcoal.stl",    mTextSlot0,   0, 22.0 - bond + 0.05, 0.00},
        {"11_Letters_Icons_Ivory.stl",       mTextSlot1,   1, 22.0 - bond + 0.05, 0.00},
        {"12_Letters_Icons_Gold.stl",        mTextSlot2,   2, 22.0 - bond + 0.05, 0.00},
        {"13_Letters_Icons_Navy.stl",        mTextSlot3,   3, 22.0 - bond + 0.05, 0.00},
    };

    exportAndRenderConcept(dir, "Delong_02_Puzzle10", plinthW, plinthD, parts, mats);
}

// ============================================================================
// CONCEPT 03: "Under One Roof" — Architectural House Gable & 10-Cell Honeycomb
//   Iconic pitched architectural roof frame + golden apex heart + 3-tier stepped
//   interlocking honeycomb: Parents (2) -> Daughters (3) -> Pets with Icons (5)!
// ============================================================================
static void buildConcept03UnderOneRoof(const std::string& rootDir) {
    std::string dir = rootDir + "/03_Under_One_Roof_Honeycomb";
    const double plinthW = 236.0, plinthH = 36.0, plinthD = 28.0, bond = 0.6;
    const std::string f = "AvenirNext-Heavy";

    Mesh mPlinth, mTitle, mPlinthAcc;
    Mesh mHouseFrameAndWebs, mGoldRoofAndBezels;
    Mesh mPodsDark, mPodsNavy;
    Mesh mLettersAndIcons;

    buildDelongPlinth(plinthW, plinthH, plinthD, bond, mPlinth, mTitle, mPlinthAcc);

    // 1. Iconic Architectural House-Roof Frame (Left Wall -> Eave -> Gable Peak -> Eave -> Right Wall!)
    //    Spans X in [-112, +112], eaves at Y = 114, gable apex at (0, 200) -> 236 x 200 mm!
    {
        auto addStrut = [&](Vec2 a, Vec2 b, double hw, double z0, double z1, double bev, Mesh& target) {
            Vec2 d = b - a; double L = d.len(); Vec2 t = d * (1.0 / L), n = t.perp();
            Poly2D bot = {a - n*hw, b - n*hw, b + n*hw, a + n*hw};
            double b2 = std::min(bev, 0.4 * (z1 - z0));
            double hw2 = std::max(0.3, hw - b2);
            Vec2 a2 = a + t*b2, b2p = b - t*b2;
            Poly2D top = {a2 - n*hw2, b2p - n*hw2, b2p + n*hw2, a2 + n*hw2};
            loftSimpleLoopRings(target, {bot, bot, top}, {z0, z1 - b2, z1});
        };
        // Continuous outer house frame polygon (hollow thick house perimeter!)
        // Outer corners: (-112, 26) -> (-112, 114) -> (-118, 114) [eave overhang!] -> (0, 200) -> (+118, 114) -> (+112, 114) -> (+112, 26)
        // Build cleanly as overlapping beveled mitered roof & wall beams (watertight & zero sharp cusp issues!)
        const double zRoof = 18.5;
        // Left & Right vertical side walls anchored deeply into plinth
        addStrut({-108, 24}, {-108, 120}, 5.5, 0.0, zRoof, 1.0, mHouseFrameAndWebs);
        addStrut({+108, 24}, {+108, 120}, 5.5, 0.0, zRoof, 1.0, mHouseFrameAndWebs);
        // Sweeping pitched roof rafters meeting cleanly at gable peak (0, 206) with subtle architectural eave overhangs!
        addStrut({-116, 114}, {  +4, 206}, 6.2, 0.0, zRoof, 1.1, mHouseFrameAndWebs);
        addStrut({+116, 114}, {  -4, 206}, 6.2, 0.0, zRoof, 1.1, mHouseFrameAndWebs);

        // Gleaming Metallic Gold Roofline & Wall Inlay Trim!
        addStrut({-108, 28}, {-108, 119}, 1.6, zRoof - bond, zRoof + 2.2, 0.4, mGoldRoofAndBezels);
        addStrut({+108, 28}, {+108, 119}, 1.6, zRoof - bond, zRoof + 2.2, 0.4, mGoldRoofAndBezels);
        addStrut({-114, 116}, { +1, 206}, 1.8, zRoof - bond, zRoof + 2.4, 0.4, mGoldRoofAndBezels);
        addStrut({+114, 116}, { -1, 206}, 1.8, zRoof - bond, zRoof + 2.4, 0.4, mGoldRoofAndBezels);

        // Golden Heart Emblem nestled right under the roof peak!
        addBeveledOvalPod(mHouseFrameAndWebs, {0.0, 183.0}, 11.5, 11.5, 0.0, 21.0, 0.8);
        extrudePolygons2D(mGoldRoofAndBezels, {makeHeartPoly({0.0, 182.5}, 14.5)}, 21.0 - bond, 24.4);
        // Tie heart apex cleanly into roof peak
        addStrut({0, 183}, {0, 204}, 5.5, 0.0, 17.5, 0.7, mHouseFrameAndWebs);
    }

    // 2. Three-Tier Interlocking Stepped Hexagon Honeycomb (ALL 10 Family Members Under One Roof!)
    auto addWebLink = [&](Vec2 a, Vec2 b, double hw, double zTop) {
        Vec2 d = b - a; double L = d.len(); Vec2 t = d * (1.0 / L), n = t.perp();
        Poly2D bot = {a - n*hw, b - n*hw, b + n*hw, a + n*hw};
        loftSimpleLoopRings(mHouseFrameAndWebs, {bot, bot, bot}, {0.0, zTop - 0.5, zTop});
    };

    // Tier 1 (Bottom Hearth — 5 Beloved Pets, R = 23.0 mm -> flat-to-flat width = 39.8 mm, spacing 41.5 mm -> [-83, -41.5, 0, +41.5, +83])
    const double rPet = 22.8, yPet = 56.5, zPet = 22.0;
    struct PetHex { std::string name; PetKind kind; double x; bool flip; bool dark; };
    std::vector<PetHex> petHexes = {
        {"CLOVER",  PetKind::Cat,        -83.0, false, true },
        {"BONNIE",  PetKind::Cat,        -41.5, false, false},
        {"FREEDOM", PetKind::Dog,          0.0, false, true },
        {"CLOVER",  PetKind::Bunny,      +41.5, true,  false},
        {"RUBY",    PetKind::Pomeranian, +83.0, true,  true },
    };
    for (const auto& ph : petHexes) {
        Mesh& podM = ph.dark ? mPodsDark : mPodsNavy;
        addBeveledHexPod(podM, {ph.x, yPet}, rPet, 2.4, 0.0, zPet, 0.9, true);
        addHexFrame(mGoldRoofAndBezels, {ph.x, yPet}, rPet - 1.7, 1.3, 1.8, zPet - bond, zPet + 1.5, true);
        addWebLink({ph.x, 28.0}, {ph.x, yPet}, 8.0, 16.5);
        addPetIcon(mLettersAndIcons, ph.kind, {ph.x, yPet + 6.4}, 11.2, zPet - bond, zPet + 3.2, ph.flip);
        double fs = (ph.name.size() >= 7) ? 5.1 : (ph.name.size() >= 6 ? 5.6 : 6.2);
        addCenteredTextToMesh(mLettersAndIcons, ph.name, f, fs, 0.2, ph.x, yPet - 5.6, zPet - bond, zPet + 3.0);
    }
    // Horizontal tie across all 5 pet hexes + outer walls!
    addWebLink({-108, yPet}, {+108, yPet}, 8.0, 16.0);

    // Tier 2 (Middle — 3 Daughters: Hannah 11, Juliet 6, Brynlee 2, R = 29.0 mm -> width 50.2 mm, spacing 56 mm!)
    const double rKid = 29.5, yKid = 99.5, zKid = 24.2;
    struct KidHex { std::string name; double x; double fs; bool dark; };
    std::vector<KidHex> kidHexes = {
        {"HANNAH",  -58.0, 7.9, false},
        {"JULIET",    0.0, 8.4, true },
        {"BRYNLEE", +58.0, 7.2, false},
    };
    for (const auto& kh : kidHexes) {
        Mesh& podM = kh.dark ? mPodsDark : mPodsNavy;
        addBeveledHexPod(podM, {kh.x, yKid}, rKid, 2.8, 0.0, zKid, 1.0, true);
        addHexFrame(mGoldRoofAndBezels, {kh.x, yKid}, rKid - 2.0, 1.5, 2.2, zKid - bond, zKid + 1.6, true);
        addCenteredTextToMesh(mLettersAndIcons, kh.name, f, kh.fs, 0.35, kh.x, yKid, zKid - bond, zKid + 3.6);
    }
    addWebLink({-108, yKid}, {+108, yKid}, 8.5, 16.5);
    addWebLink({-58, yKid}, {-83, yPet}, 7.0, 16.0);
    addWebLink({-58, yKid}, {-41.5, yPet}, 7.0, 16.0);
    addWebLink({  0, yKid}, {-41.5, yPet}, 7.0, 16.0);
    addWebLink({  0, yKid}, {+41.5, yPet}, 7.0, 16.0);
    addWebLink({+58, yKid}, {+41.5, yPet}, 7.0, 16.0);
    addWebLink({+58, yKid}, {+83, yPet}, 7.0, 16.0);

    // Tier 3 (Upper Heart — Parents: Brittany 38 & Kevin 36, R = 34.5 mm -> grandest stepped hexes!)
    const double rPar = 34.5, yPar = 144.0, zPar = 26.5;
    addBeveledHexPod(mPodsDark, {-33.5, yPar}, rPar, 3.2, 0.0, zPar, 1.1, true);
    addBeveledHexPod(mPodsNavy, {+33.5, yPar}, rPar, 3.2, 0.0, zPar, 1.1, true);
    addHexFrame(mGoldRoofAndBezels, {-33.5, yPar}, rPar - 2.2, 1.8, 2.4, zPar - bond, zPar + 1.8, true);
    addHexFrame(mGoldRoofAndBezels, {+33.5, yPar}, rPar - 2.2, 1.8, 2.4, zPar - bond, zPar + 1.8, true);
    addCenteredTextToMesh(mLettersAndIcons, "BRITTANY", f, 8.2, 0.30, -33.5, yPar, zPar - bond, zPar + 3.8);
    addCenteredTextToMesh(mLettersAndIcons, "KEVIN",    f, 10.4, 0.85, +33.5, yPar, zPar - bond, zPar + 3.8);

    // Lock Parents cleanly to Kids below, Roof rafters above, and Heart at apex!
    addWebLink({-33.5, yPar}, {+33.5, yPar}, 9.0, 17.0);
    addWebLink({-33.5, yPar}, {-58.0, yKid}, 8.0, 16.5);
    addWebLink({-33.5, yPar}, {  0.0, yKid}, 8.0, 16.5);
    addWebLink({+33.5, yPar}, {  0.0, yKid}, 8.0, 16.5);
    addWebLink({+33.5, yPar}, {+58.0, yKid}, 8.0, 16.5);
    addWebLink({-33.5, yPar}, {  0.0, 177.0}, 7.0, 16.5);
    addWebLink({+33.5, yPar}, {  0.0, 177.0}, 7.0, 16.5);

    std::vector<Material> mats = {
        {Vec3(0.11, 0.125, 0.155), 0.44, 0.06}, // 0: Matte Charcoal
        {Vec3(0.95, 0.935, 0.90),  0.34, 0.04}, // 1: Pearl Ivory
        {Vec3(0.87, 0.70, 0.36),   0.20, 0.82}, // 2: Champagne Gold
        {Vec3(0.17, 0.25, 0.37),   0.38, 0.08}, // 3: Deep Slate Navy
    };

    std::vector<PartEntry> parts = {
        {"01_Delong_Base_Plinth.stl",        mPlinth,            0, 0.5, 0.00},
        {"02_House_Frame_And_Webs.stl",      mHouseFrameAndWebs, 3, 0.5, 0.03},
        {"03_Plinth_Accent_And_Family.stl",  mPlinthAcc,         2, plinthD - bond + 0.05, 0.00},
        {"04_Title_Delong_Block_Letters.stl",mTitle,             2, plinthD - bond + 0.05, 0.00},
        {"05_Hex_Pods_Charcoal.stl",         mPodsDark,          0, 0.5, 0.01},
        {"06_Hex_Pods_Navy.stl",             mPodsNavy,          3, 0.5, 0.01},
        {"07_Gold_Roof_Heart_And_Bezels.stl",mGoldRoofAndBezels, 2, 18.5 - bond + 0.05, 0.00},
        {"08_Letters_And_Pet_Icons.stl",     mLettersAndIcons,   1, 22.0 - bond + 0.05, 0.00},
    };

    exportAndRenderConcept(dir, "Delong_03_UnderOneRoof", plinthW, plinthD, parts, mats);
}

int main(int argc, char** argv) {
    std::string rootDir = (argc > 1) ? argv[1] : "/tmp/delong_family";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:rootDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];

    buildConcept01TreeOfLife(rootDir);
    buildConcept02Puzzle10(rootDir);
    buildConcept03UnderOneRoof(rootDir);

    std::cout << "\nAll 3 Delong Family (10-Member) Concepts generated in " << rootDir << "\n";
    return 0;
}
