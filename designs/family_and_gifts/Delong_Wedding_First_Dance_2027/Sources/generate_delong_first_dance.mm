// First Dance — Romantic Wedding Keepsake Sculpture (v2 Gallery Refinement)
// Designed for Kevin Douglas Delong & Brittany Anne Delong (01/01/2027)
// Groom (short brown hair, tailored tuxedo with white shirt & lapels) &
// Bride (shoulder-length wavy blonde hair, sweeping pleated bridal gown)
// holding each other closely on their wedding first dance.
// Engineered for Bambu Lab P2S (256x256x256 mm, 0.4 mm nozzle, AMS 4-color ready)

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
    char header[80] = {}; std::snprintf(header, sizeof(header), "Delong First Dance 01/01/2027 - %s", m.name.c_str());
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
// 2D Polygons, CoreText Plaque & Architectural Pedestal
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
static Poly2D makeRoundedRect(double w, double h, double r, int cornerSegs = 12, Vec2 center = {0, 0}) {
    Poly2D p; double hw = 0.5 * w, hh = 0.5 * h; r = std::min(r, std::min(hw - 1e-4, hh - 1e-4));
    Vec2 centers[4] = {{hw - r, hh - r}, {-hw + r, hh - r}, {-hw + r, -hh + r}, {hw - r, -hh + r}};
    double startAngles[4] = {0.0, 0.5 * PI, PI, 1.5 * PI};
    for (int c = 0; c < 4; ++c) for (int i = 0; i <= cornerSegs; ++i) {
        double a = startAngles[c] + (0.5 * PI) * i / cornerSegs;
        p.push_back({center.x + centers[c].x + r * std::cos(a), center.y + centers[c].y + r * std::sin(a)});
    }
    return cleanPoly(p);
}
static Poly2D makeTaperedRule(double x0, double x1, double cy, double halfHMax, double halfHMin) {
    Poly2D p; int segs = 24;
    for (int i = 0; i <= segs; ++i) { double t = (double)i / segs; p.push_back({x0 + (x1 - x0) * t, cy - (halfHMin + (halfHMax - halfHMin) * std::pow(std::sin(PI * t), 0.7))}); }
    for (int i = segs; i >= 0; --i) { double t = (double)i / segs; p.push_back({x0 + (x1 - x0) * t, cy + (halfHMin + (halfHMax - halfHMin) * std::pow(std::sin(PI * t), 0.7))}); }
    return cleanPoly(p);
}
static Poly2D makeTinyDiamond(Vec2 c, double rx, double ry) { return {{c.x + rx, c.y}, {c.x, c.y + ry}, {c.x - rx, c.y}, {c.x, c.y - ry}}; }

struct PlaqueParams { double width = 136.0, height = 46.0, cornerR = 3.2, backThick = 2.0, reliefH = 1.0; };
static void buildCommemorativePlaque(const PlaqueParams& pp, Mesh& outBack, Mesh& outRelief) {
    outBack.name = "Commemorative_Plaque_Back"; outRelief.name = "Commemorative_Plaque_Text_And_Frame";
    Poly2D baseLoop = makeRoundedRect(pp.width, pp.height, pp.cornerR, 14); int m = (int)baseLoop.size();
    auto insetRect = [&](double inset) { return makeRoundedRect(pp.width - 2*inset, pp.height - 2*inset, std::max(0.5, pp.cornerR - inset), 14); };
    Poly2D rings[4] = {insetRect(0.30), baseLoop, baseLoop, insetRect(0.25)}; double zs[4] = {0.0, 0.35, pp.backThick - 0.25, pp.backThick};
    std::vector<std::vector<int>> ringIdx(4, std::vector<int>(m));
    for (int r = 0; r < 4; ++r) for (int i = 0; i < m; ++i) { const Vec2& p = rings[r][i % rings[r].size()]; ringIdx[r][i] = outBack.addVert({p.x, p.y, zs[r]}); }
    for (int r = 0; r < 3; ++r) for (int i = 0; i < m; ++i) { int in = (i + 1) % m; outBack.addQuad(ringIdx[r][i], ringIdx[r][in], ringIdx[r+1][in], ringIdx[r+1][i]); }
    int cBot = outBack.addVert({0, 0, zs[0]}), cTop = outBack.addVert({0, 0, zs[3]});
    for (int i = 0; i < m; ++i) { int in = (i + 1) % m; outBack.addTri(cBot, ringIdx[0][in], ringIdx[0][i]); outBack.addTri(cTop, ringIdx[3][i], ringIdx[3][in]); }
    double z0 = pp.backThick, z1 = pp.backThick + pp.reliefH;
    { Poly2D outerB = makeRoundedRect(pp.width - 3.6, pp.height - 3.6, 2.4, 12), innerB = makeRoundedRect(pp.width - 5.8, pp.height - 5.8, 1.5, 12); std::reverse(innerB.begin(), innerB.end()); extrudePolygons2D(outRelief, {outerB, innerB}, z0, z1); }
    double dxC = 0.5 * (pp.width - 9.8), dyC = 0.5 * (pp.height - 9.8);
    for (int sx : {-1, 1}) for (int sy : {-1, 1}) extrudePolygons2D(outRelief, {makeTinyDiamond({sx * dxC, sy * dyC}, 1.35, 1.35)}, z0, z1);
    addCenteredTextToMesh(outRelief, "Kevin Douglas Delong", "Georgia-Bold", 8.6, 0.25, 0.0, +12.8, z0, z1);
    addCenteredTextToMesh(outRelief, "&", "Georgia-BoldItalic", 6.6, 0.0, 0.0, +3.6, z0, z1);
    extrudePolygons2D(outRelief, {makeTaperedRule(-42.0, -7.2, +3.6, 0.58, 0.36)}, z0, z1);
    extrudePolygons2D(outRelief, {makeTaperedRule(+7.2, +42.0, +3.6, 0.58, 0.36)}, z0, z1);
    extrudePolygons2D(outRelief, {makeTinyDiamond({-44.8, +3.6}, 1.1, 1.1)}, z0, z1);
    extrudePolygons2D(outRelief, {makeTinyDiamond({+44.8, +3.6}, 1.1, 1.1)}, z0, z1);
    addCenteredTextToMesh(outRelief, "Brittany Anne Delong", "Georgia-Bold", 8.6, 0.25, 0.0, -5.4, z0, z1);
    double dateW = addCenteredTextToMesh(outRelief, "01/01/2027", "Baskerville-Bold", 6.8, 1.10, 0.0, -14.8, z0, z1);
    double ruleStart = 0.5 * dateW + 3.8, ruleEnd = 52.0;
    if (ruleEnd > ruleStart + 4.0) {
        extrudePolygons2D(outRelief, {makeTaperedRule(-ruleEnd, -ruleStart, -14.8, 0.52, 0.34)}, z0, z1);
        extrudePolygons2D(outRelief, {makeTaperedRule(+ruleStart, +ruleEnd, -14.8, 0.52, 0.34)}, z0, z1);
    }
}

struct PedestalParams { double lecternHalfW = 73.5, pocketW = 136.50, pocketH = 46.50, pocketCornerR = 3.45, pocketDepth = 2.15; };
struct PedestalResult { Mesh base, accentBand; Vec3 plaqueOrigin, plaqueAxisX, plaqueAxisY, plaqueAxisZ; };

static PedestalResult buildArchitecturalPedestal(const PedestalParams& p) {
    PedestalResult res; res.base.name = "Pedestal_Base"; res.accentBand.name = "Pedestal_Accent_Band";
    const double zLectBot = 9.0, zLectTop = 34.5, lecternLen = 52.4;
    const double dz = zLectTop - zLectBot, dy = std::sqrt(lecternLen * lecternLen - dz * dz);
    const double yDeckFront = -6.0, yLecternFront = yDeckFront - dy, yFootFront = yLecternFront - 3.2, yBack = +48.0, halfW = 98.0;
    res.plaqueOrigin = {0.0, 0.5 * (yLecternFront + yDeckFront), 0.5 * (zLectBot + zLectTop)};
    res.plaqueAxisX = {1.0, 0.0, 0.0}; res.plaqueAxisY = Vec3(0.0, dy, dz).norm(); res.plaqueAxisZ = Vec3(0.0, -dz, dy).norm();

    const int N_FRONT = 36, N_SHOULDER = 36, N_BACK = 96, N_ARC = 2 * N_SHOULDER + N_BACK, N_LOOP = N_FRONT + N_ARC;
    auto makePlinthLoop = [&](double yF, double yB, double hW, double flatHW, double yMid) -> std::vector<Vec2> {
        std::vector<Vec2> pts; pts.reserve(N_LOOP);
        double ryFront = std::max(4.0, yMid - yF), ryBack = std::max(4.0, yB - yMid);
        for (int i = 0; i < N_FRONT; ++i) pts.push_back({-flatHW + (2.0 * flatHW) * i / N_FRONT, yF});
        for (int i = 0; i < N_SHOULDER; ++i) { double a = -0.5 * PI + 0.5 * PI * i / N_SHOULDER; pts.push_back({flatHW + (hW - flatHW) * std::cos(a), yMid + ryFront * std::sin(a)}); }
        for (int i = 0; i < N_BACK; ++i) { double a = PI * i / N_BACK, ca = std::cos(a), sa = std::sin(a); pts.push_back({hW * (ca >= 0 ? 1.0 : -1.0) * std::pow(std::abs(ca), 0.88), yMid + ryBack * std::pow(std::abs(sa), 0.92)}); }
        for (int i = 0; i < N_SHOULDER; ++i) { double a = PI + 0.5 * PI * i / N_SHOULDER; pts.push_back({-flatHW + (hW - flatHW) * std::cos(a), yMid + ryFront * std::sin(a)}); }
        return pts;
    };
    double fHW = p.lecternHalfW;
    struct RingSpec { double z, yF, yB, hW, yMid; };
    std::vector<RingSpec> allSpecs = {
        {0.0, yFootFront + 0.8, yBack - 0.8, halfW - 0.8, -12.0},
        {0.8, yFootFront,       yBack,       halfW,       -12.0},
        {4.2, yFootFront,       yBack,       halfW,       -12.0},
        {4.6, yFootFront + 2.0, yBack - 2.0, halfW - 2.0, -12.0},
        {6.6, yFootFront + 2.0, yBack - 2.0, halfW - 2.0, -12.0},
        {8.6, yFootFront,       yBack,       halfW,       -12.0},
        {zLectBot, yLecternFront, yBack - 0.6, halfW - 0.6, -12.0},
    };
    const int N_UPPER_SUB = 10;
    for (int s = 1; s <= N_UPPER_SUB; ++s) {
        double u = (double)s / N_UPPER_SUB, ease = u * u * (3.0 - 2.0 * u);
        allSpecs.push_back({zLectBot + (zLectTop - zLectBot)*u, yLecternFront + (yDeckFront - yLecternFront)*u, (yBack - 0.6) - 4.5*u - 1.0*ease, (halfW - 0.6) - 5.2*u - 1.4*ease, -12.0 + 18.0*u});
    }
    int nR = (int)allSpecs.size(), idxLectBot = 6, idxLectTop = nR - 1;
    std::vector<std::vector<int>> rIdx(nR, std::vector<int>(N_LOOP));
    for (int r = 0; r < nR; ++r) { auto loop = makePlinthLoop(allSpecs[r].yF, allSpecs[r].yB, allSpecs[r].hW, fHW, allSpecs[r].yMid); for (int i = 0; i < N_LOOP; ++i) rIdx[r][i] = res.base.addVert({loop[i].x, loop[i].y, allSpecs[r].z}); }
    for (int r = 0; r < idxLectBot; ++r) for (int i = 0; i < N_LOOP; ++i) { int in = (i + 1) % N_LOOP; res.base.addQuad(rIdx[r][i], rIdx[r][in], rIdx[r+1][in], rIdx[r+1][i]); }
    for (int r = idxLectBot; r < idxLectTop; ++r) for (int i = N_FRONT; i < N_LOOP; ++i) { int in = (i + 1) % N_LOOP; res.base.addQuad(rIdx[r][i], rIdx[r][in], rIdx[r+1][in], rIdx[r+1][i]); }
    {
        Poly2D botP, topP;
        for (int i = 0; i < N_LOOP; ++i) { botP.push_back({res.base.verts[rIdx[0][i]].x, res.base.verts[rIdx[0][i]].y}); topP.push_back({res.base.verts[rIdx[idxLectTop][i]].x, res.base.verts[rIdx[idxLectTop][i]].y}); }
        for (const auto& t : earClipSimple(botP)) res.base.addTri(rIdx[0][t[0]], rIdx[0][t[2]], rIdx[0][t[1]]);
        for (const auto& t : earClipSimple(topP)) res.base.addTri(rIdx[idxLectTop][t[0]], rIdx[idxLectTop][t[1]], rIdx[idxLectTop][t[2]]);
    }
    {
        auto toWorld = [&](double u, double v, double w) -> Vec3 { return res.plaqueOrigin + res.plaqueAxisX * u + res.plaqueAxisY * v + res.plaqueAxisZ * w; };
        Poly2D outer2D; std::vector<int> outerVertIDs;
        auto pushOuterVert = [&](int vid) { Vec3 d = res.base.verts[vid] - res.plaqueOrigin; outer2D.push_back({d.dot(res.plaqueAxisX), d.dot(res.plaqueAxisY)}); outerVertIDs.push_back(vid); };
        for (int i = 0; i <= N_FRONT; ++i) pushOuterVert(rIdx[idxLectBot][i]);
        for (int r = idxLectBot + 1; r <= idxLectTop; ++r) pushOuterVert(rIdx[r][N_FRONT]);
        for (int i = N_FRONT - 1; i >= 0; --i) pushOuterVert(rIdx[idxLectTop][i]);
        for (int r = idxLectTop - 1; r > idxLectBot; --r) pushOuterVert(rIdx[r][0]);
        Poly2D pocketCCW = makeRoundedRect(p.pocketW, p.pocketH, p.pocketCornerR, 14); int pm = (int)pocketCCW.size();
        std::vector<int> pocketRimIDs(pm), pocketFloorIDs(pm);
        for (int i = 0; i < pm; ++i) { pocketRimIDs[i] = res.base.addVert(toWorld(pocketCCW[i].x, pocketCCW[i].y, 0.0)); pocketFloorIDs[i] = res.base.addVert(toWorld(pocketCCW[i].x, pocketCCW[i].y, -p.pocketDepth)); }
        for (const auto& t : earClipSimple(pocketCCW)) res.base.addTri(pocketFloorIDs[t[0]], pocketFloorIDs[t[1]], pocketFloorIDs[t[2]]);
        for (int i = 0; i < pm; ++i) { int in = (i + 1) % pm; res.base.addQuad(pocketRimIDs[i], pocketRimIDs[in], pocketFloorIDs[in], pocketFloorIDs[i]); }
        Poly2D pocketCW = pocketCCW; std::vector<int> pocketCWIDs = pocketRimIDs; std::reverse(pocketCW.begin(), pocketCW.end()); std::reverse(pocketCWIDs.begin(), pocketCWIDs.end());
        int mIdx = 0; for (int i = 1; i < pm; ++i) if (pocketCW[i].x > pocketCW[mIdx].x) mIdx = i;
        int bridgeOuterIdx = N_FRONT; double bestDy = 1e18;
        for (int i = N_FRONT; i <= N_FRONT + N_UPPER_SUB; ++i) { double d = std::abs(outer2D[i].y - pocketCW[mIdx].y); if (d < bestDy) { bestDy = d; bridgeOuterIdx = i; } }
        Poly2D merged2D; std::vector<int> mergedIDs;
        for (int i = 0; i <= bridgeOuterIdx; ++i) { merged2D.push_back(outer2D[i]); mergedIDs.push_back(outerVertIDs[i]); }
        for (int i = 0; i < pm; ++i) { int k = (mIdx + i) % pm; merged2D.push_back(pocketCW[k]); mergedIDs.push_back(pocketCWIDs[k]); }
        merged2D.push_back(pocketCW[mIdx]); mergedIDs.push_back(pocketCWIDs[mIdx]);
        for (int i = bridgeOuterIdx; i < (int)outer2D.size(); ++i) { merged2D.push_back(outer2D[i]); mergedIDs.push_back(outerVertIDs[i]); }
        for (const auto& t : earClipSimple(merged2D)) res.base.addTri(mergedIDs[t[0]], mergedIDs[t[1]], mergedIDs[t[2]]);
    }
    {
        auto loopIn = makePlinthLoop(yFootFront + 2.0, yBack - 2.0, halfW - 2.0, fHW, -12.0);
        auto loopOut = makePlinthLoop(yFootFront + 0.35, yBack - 0.35, halfW - 0.35, fHW, -12.0);
        std::vector<std::array<int, 4>> bandIdx(N_LOOP);
        for (int i = 0; i < N_LOOP; ++i) {
            bandIdx[i][0] = res.accentBand.addVert({loopIn[i].x, loopIn[i].y, 4.6}); bandIdx[i][1] = res.accentBand.addVert({loopOut[i].x, loopOut[i].y, 4.4});
            bandIdx[i][2] = res.accentBand.addVert({loopOut[i].x, loopOut[i].y, 6.8}); bandIdx[i][3] = res.accentBand.addVert({loopIn[i].x, loopIn[i].y, 6.6});
        }
        for (int i = 0; i < N_LOOP; ++i) { int in = (i + 1) % N_LOOP; for (int e = 0; e < 4; ++e) { int en = (e + 1) % 4; res.accentBand.addQuad(bandIdx[i][e], bandIdx[in][e], bandIdx[in][en], bandIdx[i][en]); } }
    }
    return res;
}

// ============================================================================
// Refined Gallery First Dance Couple SDF (Willow-Tree / Lladró Aesthetic!)
// ============================================================================

inline double smin(double a, double b, double k) {
    if (k <= 1e-9) return std::min(a, b);
    double h = std::max(k - std::abs(a - b), 0.0) / k;
    return std::min(a, b) - h * h * k * 0.25;
}
inline double smax(double a, double b, double k) { return -smin(-a, -b, k); }

inline double sdEllipsoid(const Vec3& p, const Vec3& c, const Vec3& r) {
    Vec3 q = p - c;
    Vec3 q1{q.x / r.x, q.y / r.y, q.z / r.z};
    double k0 = q1.len();
    if (k0 < 1e-12) return -std::min({r.x, r.y, r.z});
    Vec3 q2{q.x / (r.x * r.x), q.y / (r.y * r.y), q.z / (r.z * r.z)};
    return k0 * (k0 - 1.0) / q2.len();
}

inline double sdCapsule(const Vec3& p, const Vec3& a, const Vec3& b, double ra, double rb) {
    Vec3 pa = p - a, ba = b - a;
    double ba2 = ba.len2();
    double h = (ba2 > 1e-12) ? std::clamp(pa.dot(ba) / ba2, 0.0, 1.0) : 0.0;
    return (pa - ba * h).len() - (ra + (rb - ra) * h);
}

// Smooth curved 3-point Bezier limb (eliminates sharp elbow kinks — gives graceful flowing arms!)
inline double sdCurvedLimb(const Vec3& p, const Vec3& p0, const Vec3& p1, const Vec3& p2, double r0, double r1, double r2) {
    double best = 1e9;
    Vec3 prev = p0;
    double prevR = r0;
    const int SEGS = 8;
    for (int i = 1; i <= SEGS; ++i) {
        double t = (double)i / SEGS, u = 1.0 - t;
        Vec3 cur = p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t);
        double curR = r0 * (u * u) + r1 * (2.0 * u * t) + r2 * (t * t);
        best = std::min(best, sdCapsule(p, prev, cur, prevR, curR));
        prev = cur; prevR = curR;
    }
    return best;
}

inline Vec3 toLocal(const Vec3& p, const Vec3& c, double yawDeg, double pitchDeg, double rollDeg) {
    Vec3 q = p - c;
    double cy = std::cos(-yawDeg * PI / 180.0), sy = std::sin(-yawDeg * PI / 180.0);
    q = {q.x * cy - q.y * sy, q.x * sy + q.y * cy, q.z};
    double cr = std::cos(-rollDeg * PI / 180.0), sr = std::sin(-rollDeg * PI / 180.0);
    q = {q.x * cr + q.z * sr, q.y, -q.x * sr + q.z * cr};
    double cp = std::cos(-pitchDeg * PI / 180.0), sp = std::sin(-pitchDeg * PI / 180.0);
    q = {q.x, q.y * cp - q.z * sp, q.y * sp + q.z * cp};
    return q;
}

inline Vec3 fromLocal(const Vec3& q, const Vec3& c, double yawDeg, double pitchDeg, double rollDeg) {
    Vec3 p = q;
    double cp = std::cos(pitchDeg * PI / 180.0), sp = std::sin(pitchDeg * PI / 180.0);
    p = {p.x, p.y * cp - p.z * sp, p.y * sp + p.z * cp};
    double cr = std::cos(rollDeg * PI / 180.0), sr = std::sin(rollDeg * PI / 180.0);
    p = {p.x * cr + p.z * sr, p.y, -p.x * sr + p.z * cr};
    double cy = std::cos(yawDeg * PI / 180.0), sy = std::sin(yawDeg * PI / 180.0);
    p = {p.x * cy - p.y * sy, p.x * sy + p.y * cy, p.z};
    return p + c;
}

// Serene Willow-Tree / Gallery Porcelain Head SDF!
// Smooth, luminous, graceful human silhouette — ZERO hollow eye sockets!
// Delicate cheekbone curve, refined tapered jawline & chin, subtle nose profile!
static double sdSereneGalleryHead(const Vec3& q, double s, bool feminine) {
    // Graceful ovoid cranium
    double cran = sdEllipsoid(q, {0.0, 0.8 * s, 2.0 * s}, {8.4 * s, 9.8 * s, 10.5 * s});
    // Tapered cheek & jawline (smooth seamless egg contour)
    double jawW = feminine ? 5.8 * s : 6.5 * s;
    double jaw = sdEllipsoid(q, {0.0, -2.2 * s, -4.4 * s}, {jawW, 7.6 * s, 8.4 * s});
    double chin = sdEllipsoid(q, {0.0, -5.8 * s, -9.2 * s}, {feminine ? 2.6 * s : 3.2 * s, 3.2 * s, 2.8 * s});
    double d = smin(cran, jaw, 4.2 * s);
    d = smin(d, chin, 3.0 * s);

    // Very subtle, graceful gallery profile nose bridge (catching soft light in 3/4 view without cartoonish bulge)
    double nose = sdCapsule(q, {0.0, -7.8 * s, 0.8 * s}, {0.0, -9.4 * s, -2.8 * s}, 1.3 * s, feminine ? 1.05 * s : 1.25 * s);
    d = smin(d, nose, 2.8 * s);

    // Subtle soft ears
    double earL = sdEllipsoid(q, {-8.0 * s, 1.0 * s, -1.2 * s}, {1.2 * s, 1.9 * s, 2.9 * s});
    double earR = sdEllipsoid(q, {+8.0 * s, 1.0 * s, -1.2 * s}, {1.2 * s, 1.9 * s, 2.9 * s});
    d = smin(d, std::min(earL, earR), 1.6 * s);
    return d;
}

struct CoupleSDF {
    double zDeck = 34.5;
    double xOff = -4.5; // centers combined couple visual weight dead-center above the plaque!
    double yC = 17.5;

    Vec3 gHeadC, bHeadC;
    double gHeadYaw = 26.0, gHeadPitch = -7.0, gHeadRoll = 12.0;
    double bHeadYaw = -30.0, bHeadPitch = 5.0, bHeadRoll = -13.0;

    CoupleSDF() {
        gHeadC = {xOff - 10.5, yC + 1.2, zDeck + 150.5};
        bHeadC = {xOff +  6.2, yC - 1.5, zDeck + 137.8};
    }

    // 1. Bride's Sweeping Bridal Gown + Groom's Crisp White Dress Shirt V-Front (Pearl White AMS Slot!)
    double sdBrideGownAndGroomShirt(const Vec3& p) const {
        double d = 100.0;

        // ---- BRIDE'S FLOWING WEDDING GOWN ----
        double z = p.z - zDeck;
        if (z >= -4.0 && z <= 125.0) {
            double u = std::clamp(z / 118.0, 0.0, 1.0);
            double cx = (xOff + 11.5) + 2.8 * std::sin(u * PI) - 2.6 * std::pow(u, 2.2);
            double cy = (yC - 0.8) - 1.4 * std::sin(u * PI * 0.9);
            double dx = p.x - cx, dy = p.y - cy;
            double angR = 26.0 * PI / 180.0;
            double lx = dx * std::cos(angR) - dy * std::sin(angR);
            double ly = dx * std::sin(angR) + dy * std::cos(angR);

            double rx, ry;
            if (z < 86.0) {
                double t = std::clamp(z / 86.0, 0.0, 1.0);
                // Sweeping romantic A-line / princess silhouette!
                double flare = std::pow(1.0 - t, 1.48);
                rx = 10.8 + 27.5 * flare;
                ry = 9.2 + 22.0 * flare;
                double hipBump = std::exp(-std::pow((z - 67.0) / 11.5, 2.0));
                rx += 2.5 * hipBump;
                ry += 2.0 * hipBump;
            } else {
                double t = std::clamp((z - 86.0) / 28.0, 0.0, 1.0);
                double bust = std::sin(t * PI * 0.82);
                rx = 10.8 + 3.4 * bust;
                ry = 9.2 + 3.2 * bust;
                if (ly < 0.0) ry += 1.9 * std::exp(-std::pow((z - 104.0) / 8.0, 2.0));
            }

            // Lush flowing fabric drapery folds swirling softly as she dances!
            double theta = std::atan2(ly, lx);
            double pleatEnv = std::clamp(1.0 - z / 83.0, 0.0, 1.0);
            pleatEnv = pleatEnv * pleatEnv * (3.0 - 2.0 * pleatEnv);
            double swirl = 0.65 * (1.0 - z / 86.0);
            double folds = (2.10 * std::cos(8.0 * theta + swirl) + 0.95 * std::cos(12.0 * theta + 1.4 * swirl)) * pleatEnv;
            double trainBias = 4.8 * pleatEnv * std::max(0.0, std::cos(theta - 0.55));

            double effRx = rx + folds + trainBias;
            double effRy = ry + folds + 0.72 * trainBias;
            double rNorm = std::hypot(lx / std::max(2.0, effRx), ly / std::max(2.0, effRy));
            double dRadial = (rNorm - 1.0) * std::min(effRx, effRy) * 0.85;

            // Graceful sweetheart neckline
            double neckZ = 112.8 - 3.2 * std::exp(-std::pow(lx / 4.5, 2.0)) * (ly < 0 ? 1.0 : 0.6)
                           - 2.2 * std::pow(std::clamp(std::abs(lx) / 14.0, 0.0, 1.0), 2.0);
            double gown = smax(dRadial, z - neckZ, 2.0);
            gown = std::max(gown, -z);

            // Delicate sculpted bridal waist sash
            double sash = sdEllipsoid({lx, ly, z - 86.2}, {0, 0, 0}, {12.0, 10.4, 2.3});
            gown = smin(gown, sash, 1.6);
            d = std::min(d, gown);
        }

        // ---- GROOM'S CRISP WHITE DRESS SHIRT V-FRONT & COLLAR ----
        if (z >= 96.0 && z <= 136.0) {
            double u = std::clamp((z - 64.0) / 68.0, 0.0, 1.0);
            double cx = (xOff - 16.5) + 4.8 * u;
            double cy = (yC + 2.2) - 1.2 * u;
            double angG = -26.0 * PI / 180.0;
            double dx = p.x - cx, dy = p.y - cy;
            double lx = dx * std::cos(angG) - dy * std::sin(angG);
            double ly = dx * std::sin(angG) + dy * std::cos(angG);

            // Crisp V-shaped white dress shirt front nestled cleanly INSIDE the tuxedo lapels!
            double vT = std::clamp((z - 108.0) / 21.0, 0.0, 1.0);
            double halfV = 1.0 + 4.4 * vT;
            double dShirtW = std::abs(lx) - halfV;
            double dShirtY = std::abs(ly + 6.8) - 2.9; // front sits smoothly at ly = -9.7 (flush inside jacket!)
            double dShirtZ = std::max(107.0 - z, z - 128.5);
            double shirt = std::max({dShirtW, dShirtY, dShirtZ}) - 0.5;
            // Smooth rounded white dress collar band hugging his neck cleanly
            double collar = sdEllipsoid({lx, ly, z - 128.8}, {0.0, -0.4, 0.0}, {7.0, 7.2, 2.5});
            d = std::min(d, smin(shirt, collar, 1.6));
        }

        return d;
    }

    // 2. Groom's Tailored Wedding Tuxedo / Suit (Matte Charcoal / Black)
    double sdGroomSuit(const Vec3& p) const {
        double z = p.z - zDeck;
        if (z < -4.0 || z > 142.0) return 100.0;

        // Tailored trousers in a graceful waltz stance (slight natural sway!)
        Vec3 hipL(xOff - 22.0, yC + 1.5, zDeck + 78.0), kneeL(xOff - 24.0, yC - 0.8, zDeck + 40.0), footL(xOff - 24.5, yC + 2.2, zDeck + 0.0);
        Vec3 hipR(xOff - 10.5, yC + 3.8, zDeck + 78.0), kneeR(xOff - 11.0, yC + 2.5, zDeck + 40.0), footR(xOff - 11.2, yC + 5.2, zDeck + 0.0);
        double legL = smin(sdCapsule(p, footL, kneeL, 7.1, 7.8), sdCapsule(p, kneeL, hipL, 7.8, 9.2), 3.0);
        double legR = smin(sdCapsule(p, footR, kneeR, 6.9, 7.6), sdCapsule(p, kneeR, hipR, 7.6, 9.0), 3.0);
        double shoeL = sdEllipsoid(p, {xOff - 23.8, yC - 2.6, zDeck + 3.0}, {6.4, 9.8, 3.8});
        double shoeR = sdEllipsoid(p, {xOff - 10.5, yC + 0.6, zDeck + 3.0}, {6.0, 9.0, 3.6});
        double legs = smin(std::min(legL, legR), std::min(shoeL, shoeR), 2.4);

        // Structured tailored tuxedo jacket with NATURAL SLOPING MALE SHOULDERS (no boxy shoulder pads!)
        double u = std::clamp((z - 64.0) / 67.0, 0.0, 1.0);
        double cx = (xOff - 16.5) + 4.8 * u;
        double cy = (yC + 2.2) - 1.2 * u;
        double angG = -26.0 * PI / 180.0;
        double dx = p.x - cx, dy = p.y - cy;
        double lx = dx * std::cos(angG) - dy * std::sin(angG);
        double ly = dx * std::sin(angG) + dy * std::cos(angG);

        // Clean athletic V-taper: hips (15.6) -> trim waist (14.2) -> broad chest (19.6) -> smooth shoulder taper!
        double rx = 15.6 - 1.6 * std::sin(u * PI * 0.72) + 5.2 * std::pow(u, 1.35);
        double ry = 10.4 + 1.6 * std::sin(u * PI * 0.85);
        double rNorm = std::hypot(lx / rx, ly / ry);
        double dTorso = (rNorm - 1.0) * std::min(rx, ry) * 0.85;

        // NATURAL ANATOMICAL TRAPEZIUS & SHOULDER SLOPE!
        // Drops smoothly from z=130.5 at neck (lx=0) down to z=120.5 at outer shoulder tip (|lx|=20)!
        double shoulderCurve = 10.5 * std::pow(std::clamp(std::abs(lx) / 21.0, 0.0, 1.0), 1.75);
        double dTop = z - (130.5 - shoulderCurve);
        double dHem = 64.5 - z;
        double jacket = smax(dTorso, dTop, 3.4);
        jacket = smax(jacket, dHem, 2.2);

        // Natural rounded deltoid shoulder joints seated cleanly BELOW the trapezius slope!
        Vec3 shL = fromLocal({-18.0, 0.2, 0.0}, {xOff - 12.2, yC + 1.2, zDeck + 118.0}, 26.0, 0.0, 0.0);
        Vec3 shR = fromLocal({+16.5, 0.5, 0.0}, {xOff - 12.2, yC + 1.2, zDeck + 118.5}, 26.0, 0.0, 0.0);
        jacket = smin(jacket, sdEllipsoid(p, shL, {6.8, 6.8, 7.0}), 3.8);
        jacket = smin(jacket, sdEllipsoid(p, shR, {6.6, 6.6, 6.8}), 3.8);

        // Crisp V-opening cutout ONLY on FRONT of jacket (ly < -4.5 -> ly + 4.5 < 0)! Back stays 100% smooth & solid!
        double vT = std::clamp((z - 107.0) / 22.0, 0.0, 1.0);
        double vHalf = 0.8 + 4.8 * vT;
        double vCut = std::max({std::abs(lx) - vHalf, ly + 4.5, 107.0 - z});
        jacket = smax(jacket, -vCut, 0.9);

        // Raised sculpted tuxedo lapels flanking the V-opening on the front!
        double lapelL = sdCapsule({lx, ly, z}, {-1.4, -10.8, 108.0}, {-5.6, -10.4, 127.0}, 1.35, 1.65);
        double lapelR = sdCapsule({lx, ly, z}, {+1.4, -10.8, 108.0}, {+5.6, -10.4, 127.0}, 1.35, 1.65);
        jacket = smin(jacket, std::min(lapelL, lapelR), 0.9);

        // Crisp sculpted tuxedo bowtie sitting proudly right at his collar!
        double bowL = sdEllipsoid({lx, ly, z}, {-2.2, -10.8, 126.8}, {2.4, 1.5, 1.35});
        double bowR = sdEllipsoid({lx, ly, z}, {+2.2, -10.8, 126.8}, {2.4, 1.5, 1.35});
        double bowC = sdEllipsoid({lx, ly, z}, { 0.0, -11.0, 126.8}, {1.1, 1.3, 1.05});
        jacket = smin(jacket, std::min({bowL, bowR, bowC}), 0.6);

        // Groom's RIGHT Arm (Inner Sleeve): curves smoothly behind Brittany's back to hold her right waist!
        Vec3 gRElbow(xOff + 7.5, yC + 12.2, zDeck + 96.5);
        Vec3 gRWrist(xOff + 20.5, yC + 5.0, zDeck + 88.5);
        double rSleeve = sdCurvedLimb(p, shR, gRElbow, gRWrist, 6.4, 5.5, 4.3);

        // Groom's LEFT Arm (Outer Sleeve): graceful natural dance curve down-and-in to clasp Brittany's hand!
        Vec3 gLElbow(xOff - 30.5, yC - 5.5, zDeck + 95.5);
        Vec3 gLWrist(xOff - 12.2, yC - 15.2, zDeck + 104.8);
        double lSleeve = sdCurvedLimb(p, shL, gLElbow, gLWrist, 6.5, 5.5, 4.3);

        double d = smin(legs, jacket, 3.2);
        d = smin(d, rSleeve, 3.2);
        d = smin(d, lSleeve, 3.2);
        d = std::max(d, -z);
        return d;
    }

    // 3. Couple's Skin — Serene Gallery Heads, Necks, Graceful Feminine Arms & Tender Clasped Hands!
    double sdCoupleSkin(const Vec3& p) const {
        // ---- GROOM HEAD, NECK & HANDS ----
        Vec3 gq = toLocal(p, gHeadC, gHeadYaw, gHeadPitch, gHeadRoll);
        double gHead = sdSereneGalleryHead(gq, 1.15, false);
        Vec3 gNeckBot(xOff - 11.8, yC + 1.4, zDeck + 125.0);
        Vec3 gNeckTop = gHeadC + Vec3(0.0, 0.8, -8.5);
        double gNeck = sdCapsule(p, gNeckBot, gNeckTop, 6.3, 5.6);
        double gPart = smin(gHead, gNeck, 3.4);

        // Tender clasped hands right at heart level between them!
        Vec3 claspCenter(xOff - 8.5, yC - 15.8, zDeck + 106.2);
        double gLHand = sdEllipsoid(p, claspCenter + Vec3(-1.8, 0.0, -0.4), {4.2, 3.4, 3.5});
        double gRHand = sdEllipsoid(p, {xOff + 22.0, yC + 2.2, zDeck + 88.0}, {3.8, 4.5, 3.3});
        gPart = std::min({gPart, gLHand, gRHand});

        // ---- BRIDE HEAD, NECK, DELICATE SHOULDERS & GRACEFUL ARMS ----
        Vec3 bq = toLocal(p, bHeadC, bHeadYaw, bHeadPitch, bHeadRoll);
        double bHead = sdSereneGalleryHead(bq, 1.06, true);
        Vec3 bNeckBot(xOff + 9.8, yC - 1.5, zDeck + 111.0);
        Vec3 bNeckTop = bHeadC + Vec3(0.7, 0.5, -7.8);
        double bNeck = sdCapsule(p, bNeckBot, bNeckTop, 5.0, 4.5);

        // Graceful smooth collarbone & slender feminine shoulders above sweetheart neckline
        Vec3 bChestC(xOff + 10.0, yC - 1.8, zDeck + 111.5);
        double bChest = sdEllipsoid(p, bChestC, {11.8, 7.8, 6.5});
        Vec3 bShL = fromLocal({-11.8, 0.0, 0.0}, {xOff + 10.2, yC - 1.6, zDeck + 113.5}, -26.0, 0.0, -5.0);
        Vec3 bShR = fromLocal({+12.2, 0.0, 0.0}, {xOff + 10.2, yC - 1.6, zDeck + 113.2}, -26.0, 0.0, -5.0);
        double bShoulders = smin(bChest, sdEllipsoid(p, bShL, {4.8, 4.6, 4.4}), 3.8);
        bShoulders = smin(bShoulders, sdEllipsoid(p, bShR, {4.8, 4.6, 4.4}), 3.8);

        // Bride's INNER arm: flows smoothly UP & OVER Kevin's right shoulder to rest lovingly at his collar!
        Vec3 bInMid(xOff - 5.5, yC + 7.5, zDeck + 121.0);
        Vec3 bInHand(xOff - 14.8, yC + 4.8, zDeck + 128.5);
        double bInArm = sdCurvedLimb(p, bShL, bInMid, bInHand, 4.0, 3.4, 2.9);

        // Bride's OUTER-FRONT arm: smooth, sweeping dancer's curve (NO stiff 90-deg angle!)
        // Curves gracefully forward & across to place her delicate hand warmly inside Kevin's clasped hand!
        Vec3 bOutMid(xOff + 19.5, yC - 13.5, zDeck + 99.5);
        Vec3 bOutWrist(xOff - 5.5, yC - 15.0, zDeck + 107.2);
        double bOutArm = sdCurvedLimb(p, bShR, bOutMid, bOutWrist, 4.0, 3.4, 2.8);
        double bOutHand = sdEllipsoid(p, claspCenter + Vec3(+1.8, 0.4, +0.9), {3.6, 2.9, 3.0});

        double bPart = smin(bHead, bNeck, 3.0);
        bPart = smin(bPart, bShoulders, 3.8);
        bPart = smin(bPart, bInArm, 2.4);
        bPart = smin(bPart, bOutArm, 2.6);
        bPart = smin(bPart, bOutHand, 1.8);

        return std::min(gPart, bPart);
    }

    // 4. Groom's Short Brown Hair (Clean, tailored modern groom haircut!)
    double sdGroomHair(const Vec3& p) const {
        Vec3 q = toLocal(p, gHeadC, gHeadYaw, gHeadPitch, gHeadRoll);
        if (q.len() > 22.0) return 100.0;
        double s = 1.15;

        double crown = sdEllipsoid(q, {0.2 * s, 1.2 * s, 3.5 * s}, {9.0 * s, 10.5 * s, 9.9 * s});
        // Smooth side-swept top styling (refined, not lumpy!)
        double sweep = sdEllipsoid(q, {-1.4 * s, -3.4 * s, 8.2 * s}, {6.6 * s, 6.2 * s, 3.6 * s});
        double backNape = sdEllipsoid(q, {0.0, 4.8 * s, -1.6 * s}, {7.6 * s, 6.0 * s, 6.6 * s});
        double hair = smin(crown, sweep, 3.2);
        hair = smin(hair, backNape, 3.2);

        // Clean tailored hairline across forehead, temples & tapered nape
        double frontFactor = std::clamp((-q.y) / (9.0 * s), 0.0, 1.0);
        double partDip = 0.85 * std::exp(-std::pow((q.x + 3.0 * s) / (2.4 * s), 2.0)) * frontFactor;
        double hairlineZ = (-5.2 * s) + (10.6 * s) * std::pow(frontFactor, 0.88) + partDip;
        double sideCut = 2.4 * s * std::exp(-std::pow((q.y - 0.5 * s) / (3.8 * s), 2.0)) * std::clamp((std::abs(q.x) - 4.8 * s) / (4.0 * s), 0.0, 1.0);
        double cutPlane = (hairlineZ + sideCut) - q.z;

        double comb = 0.14 * std::sin(q.x * 1.1 + q.y * 0.4);
        hair = smax(hair + comb, cutPlane, 1.9);
        return hair;
    }

    // 5. Bride's Shoulder-Length Wavy Blonde Hair!
    // Soft side-swept bangs/part framing her forehead, silky romantic waves draping smoothly right ONTO her shoulders!
    double sdBrideHair(const Vec3& p) const {
        if (p.z < zDeck + 94.0 || p.z > zDeck + 166.0) return 100.0;
        Vec3 q = toLocal(p, bHeadC, bHeadYaw, bHeadPitch, bHeadRoll);
        double s = 1.06;

        // Smooth natural crown volume (less bulky in front, sleek romantic side-part)
        double cap = sdEllipsoid(q, {0.4 * s, 1.6 * s, 3.0 * s}, {9.3 * s, 10.9 * s, 10.2 * s});
        // Asymmetric diagonal side-swept face opening so her bangs frame her forehead gracefully!
        double sweepShift = 1.6 * s * std::clamp((q.x + 4.0 * s) / (9.0 * s), 0.0, 1.0);
        double faceOpening = sdEllipsoid(q, {-0.4 * s, -7.8 * s, -2.4 * s + sweepShift}, {6.9 * s, 7.6 * s, 9.0 * s});
        double hair = smax(cap, -faceOpening, 1.8);

        // 15 overlapping silky sculpted shoulder-length waves sweeping smoothly down onto her shoulders & upper back!
        double strands = 100.0;
        const int N_LOCKS = 15;
        for (int i = 0; i < N_LOCKS; ++i) {
            double u = (double)i / (double)(N_LOCKS - 1);
            double angDeg = -102.0 + 212.0 * u; // wraps gracefully from left temple around back to right collarbone!
            double ang = angDeg * PI / 180.0;
            double sx = std::sin(ang), sy = std::cos(ang);
            double waveSign = (i % 2 == 0) ? 1.0 : -1.0;

            Vec3 p0(sx * 7.6 * s, sy * 8.4 * s + 1.0 * s,  4.8 * s);
            Vec3 p1(sx * 9.5 * s, sy * 10.0 * s + 1.4 * s, -5.0 * s);
            Vec3 p2(sx * (11.2 + 0.55 * waveSign) * s, sy * (10.8 + 0.4 * waveSign) * s + 2.0 * s, -15.5 * s);
            // Drapes gracefully down to shoulder/upper-collarbone height (curling softly onto her shoulders!)
            Vec3 p3(sx * 11.6 * s, sy * 9.8 * s + 2.2 * s, -24.5 * s);

            Vec3 w0 = fromLocal(p0, bHeadC, bHeadYaw, bHeadPitch, bHeadRoll);
            Vec3 w1 = fromLocal(p1, bHeadC, bHeadYaw, bHeadPitch, bHeadRoll);
            Vec3 w2 = fromLocal(p2, bHeadC, bHeadYaw, bHeadPitch, bHeadRoll);
            Vec3 w3 = fromLocal(p3, bHeadC, bHeadYaw, bHeadPitch, bHeadRoll);

            // Tuck inner-left strands gently behind Kevin's cheek so they nestle cleanly without clipping!
            if (angDeg < -45.0) {
                w2.x += 2.4; w2.y += 2.6;
                w3.x += 3.8; w3.y += 3.2; w3.z += 3.0;
            }
            // Softly feathered layered shoulder-length wave ends (organic salon variation!)
            double featherZ = 1.9 * std::sin(i * 1.85) + 1.2 * std::cos(ang * 2.0);
            if (angDeg > 70.0) {
                w3.y -= 1.8;
                w3.z = std::max(w3.z, zDeck + 108.8 + featherZ * 0.6);
            } else {
                w3.z = std::max(w3.z, zDeck + 106.5 + featherZ);
            }

            double rBase = 3.25 * s;
            double dSeg = sdCapsule(p, w0, w1, rBase * 0.90, rBase);
            dSeg = smin(dSeg, sdCapsule(p, w1, w2, rBase, rBase * 0.94), 2.0);
            dSeg = smin(dSeg, sdCapsule(p, w2, w3, rBase * 0.94, rBase * 0.68), 2.0);
            strands = smin(strands, dSeg, 2.4);
        }

        // Gentle silky wave sheen
        double waveTex = 0.24 * std::sin(q.z * 0.62 + std::atan2(q.x, q.y) * 2.0);
        hair = smin(hair, strands, 2.6) + waveTex;
        hair = smax(hair, -sdEllipsoid(q, {-0.3 * s, -8.5 * s, -3.2 * s + 0.6 * sweepShift}, {6.3 * s, 6.8 * s, 8.2 * s}), 1.5);
        return hair;
    }
};

// ============================================================================
// High-Resolution Parallel Marching Cubes (Standard Bourke Tables)
// ============================================================================

static const int MC_EDGE_TABLE[256] = {
0x0  , 0x109, 0x203, 0x30a, 0x406, 0x50f, 0x605, 0x70c, 0x80c, 0x905, 0xa0f, 0xb06, 0xc0a, 0xd03, 0xe09, 0xf00,
0x190, 0x99 , 0x393, 0x29a, 0x596, 0x49f, 0x795, 0x69c, 0x99c, 0x895, 0xb9f, 0xa96, 0xd9a, 0xc93, 0xf99, 0xe90,
0x230, 0x339, 0x33 , 0x13a, 0x636, 0x73f, 0x435, 0x53c, 0xa3c, 0xb35, 0x83f, 0x936, 0xe3a, 0xf33, 0xc39, 0xd30,
0x3a0, 0x2a9, 0x1a3, 0xaa , 0x7a6, 0x6af, 0x5a5, 0x4ac, 0xbac, 0xaa5, 0x9af, 0x8a6, 0xfaa, 0xea3, 0xda9, 0xca0,
0x460, 0x569, 0x663, 0x76a, 0x66 , 0x16f, 0x265, 0x36c, 0xc6c, 0xd65, 0xe6f, 0xf66, 0x86a, 0x963, 0xa69, 0xb60,
0x5f0, 0x4f9, 0x7f3, 0x6fa, 0x1f6, 0xff , 0x3f5, 0x2fc, 0xdfc, 0xcf5, 0xfff, 0xef6, 0x9fa, 0x8f3, 0xbf9, 0xaf0,
0x650, 0x759, 0x453, 0x55a, 0x256, 0x35f, 0x55 , 0x15c, 0xe5c, 0xf55, 0xc5f, 0xd56, 0xa5a, 0xb53, 0x859, 0x950,
0x7c0, 0x6c9, 0x5c3, 0x4ca, 0x3c6, 0x2cf, 0x1c5, 0xcc , 0xfcc, 0xec5, 0xdcf, 0xcc6, 0xbca, 0xac3, 0x9c9, 0x8c0,
0x8c0, 0x9c9, 0xac3, 0xbca, 0xcc6, 0xdcf, 0xec5, 0xfcc, 0xcc , 0x1c5, 0x2cf, 0x3c6, 0x4ca, 0x5c3, 0x6c9, 0x7c0,
0x950, 0x859, 0xb53, 0xa5a, 0xd56, 0xc5f, 0xf55, 0xe5c, 0x15c, 0x55 , 0x35f, 0x256, 0x55a, 0x453, 0x759, 0x650,
0xaf0, 0xbf9, 0x8f3, 0x9fa, 0xef6, 0xfff, 0xcf5, 0xdfc, 0x2fc, 0x3f5, 0xff , 0x1f6, 0x6fa, 0x7f3, 0x4f9, 0x5f0,
0xb60, 0xa69, 0x963, 0x86a, 0xf66, 0xe6f, 0xd65, 0xc6c, 0x36c, 0x265, 0x16f, 0x66 , 0x76a, 0x663, 0x569, 0x460,
0xca0, 0xda9, 0xea3, 0xfaa, 0x8a6, 0x9af, 0xaa5, 0xbac, 0x4ac, 0x5a5, 0x6af, 0x7a6, 0xaa , 0x1a3, 0x2a9, 0x3a0,
0xd30, 0xc39, 0xf33, 0xe3a, 0x936, 0x83f, 0xb35, 0xa3c, 0x53c, 0x435, 0x73f, 0x636, 0x13a, 0x33 , 0x339, 0x230,
0xe90, 0xf99, 0xc93, 0xd9a, 0xa96, 0xb9f, 0x895, 0x99c, 0x69c, 0x795, 0x49f, 0x596, 0x29a, 0x393, 0x99 , 0x190,
0xf00, 0xe09, 0xd03, 0xc0a, 0xb06, 0xa0f, 0x905, 0x80c, 0x70c, 0x605, 0x50f, 0x406, 0x30a, 0x203, 0x109, 0x0
};

static const int MC_TRI_TABLE[256][16] = {
{-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,8,3,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,1,9,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,8,3,9,8,1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,2,10,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,8,3,1,2,10,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{9,2,10,0,2,9,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{2,8,3,2,10,8,10,9,8,-1,-1,-1,-1,-1,-1,-1},
{3,11,2,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,11,2,8,11,0,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,9,0,2,3,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,11,2,1,9,11,9,8,11,-1,-1,-1,-1,-1,-1,-1},
{3,10,1,11,10,3,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,10,1,0,8,10,8,11,10,-1,-1,-1,-1,-1,-1,-1},
{3,9,0,3,11,9,11,10,9,-1,-1,-1,-1,-1,-1,-1},
{9,8,10,10,8,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,7,8,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,3,0,7,3,4,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,1,9,8,4,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,1,9,4,7,1,7,3,1,-1,-1,-1,-1,-1,-1,-1},
{1,2,10,8,4,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{3,4,7,3,0,4,1,2,10,-1,-1,-1,-1,-1,-1,-1},
{9,2,10,9,0,2,8,4,7,-1,-1,-1,-1,-1,-1,-1},
{2,10,9,2,9,7,2,7,3,7,9,4,-1,-1,-1,-1},
{8,4,7,3,11,2,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{11,4,7,11,2,4,2,0,4,-1,-1,-1,-1,-1,-1,-1},
{9,0,1,8,4,7,2,3,11,-1,-1,-1,-1,-1,-1,-1},
{4,7,11,9,4,11,9,11,2,9,2,1,-1,-1,-1,-1},
{3,10,1,3,11,10,7,8,4,-1,-1,-1,-1,-1,-1,-1},
{1,11,10,1,4,11,1,0,4,7,11,4,-1,-1,-1,-1},
{4,7,8,9,0,11,9,11,10,11,0,3,-1,-1,-1,-1},
{4,7,11,4,11,9,9,11,10,-1,-1,-1,-1,-1,-1,-1},
{9,5,4,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{9,5,4,0,8,3,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,5,4,1,5,0,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{8,5,4,8,3,5,3,1,5,-1,-1,-1,-1,-1,-1,-1},
{1,2,10,9,5,4,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{3,0,8,1,2,10,4,9,5,-1,-1,-1,-1,-1,-1,-1},
{5,2,10,5,4,2,4,0,2,-1,-1,-1,-1,-1,-1,-1},
{2,10,5,3,2,5,3,5,4,3,4,8,-1,-1,-1,-1},
{9,5,4,2,3,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,11,2,0,8,11,4,9,5,-1,-1,-1,-1,-1,-1,-1},
{0,5,4,0,1,5,2,3,11,-1,-1,-1,-1,-1,-1,-1},
{2,1,5,2,5,8,2,8,11,4,8,5,-1,-1,-1,-1},
{10,3,11,10,1,3,9,5,4,-1,-1,-1,-1,-1,-1,-1},
{4,9,5,0,8,1,8,10,1,8,11,10,-1,-1,-1,-1},
{5,4,0,5,0,11,5,11,10,11,0,3,-1,-1,-1,-1},
{5,4,8,5,8,10,10,8,11,-1,-1,-1,-1,-1,-1,-1},
{9,7,8,5,7,9,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{9,3,0,9,5,3,5,7,3,-1,-1,-1,-1,-1,-1,-1},
{0,7,8,0,1,7,1,5,7,-1,-1,-1,-1,-1,-1,-1},
{1,5,3,3,5,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{9,7,8,9,5,7,10,1,2,-1,-1,-1,-1,-1,-1,-1},
{10,1,2,9,5,0,5,3,0,5,7,3,-1,-1,-1,-1},
{8,0,2,8,2,5,8,5,7,10,5,2,-1,-1,-1,-1},
{2,10,5,2,5,3,3,5,7,-1,-1,-1,-1,-1,-1,-1},
{7,9,5,7,8,9,3,11,2,-1,-1,-1,-1,-1,-1,-1},
{9,5,7,9,7,2,9,2,0,2,7,11,-1,-1,-1,-1},
{2,3,11,0,1,8,1,7,8,1,5,7,-1,-1,-1,-1},
{11,2,1,11,1,7,7,1,5,-1,-1,-1,-1,-1,-1,-1},
{9,5,8,8,5,7,10,1,3,10,3,11,-1,-1,-1,-1},
{5,7,0,5,0,9,7,11,0,1,0,10,11,10,0,-1},
{11,10,0,11,0,3,10,5,0,8,0,7,5,7,0,-1},
{11,10,5,7,11,5,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{10,6,5,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,8,3,5,10,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{9,0,1,5,10,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,8,3,1,9,8,5,10,6,-1,-1,-1,-1,-1,-1,-1},
{1,6,5,2,6,1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,6,5,1,2,6,3,0,8,-1,-1,-1,-1,-1,-1,-1},
{9,6,5,9,0,6,0,2,6,-1,-1,-1,-1,-1,-1,-1},
{5,9,8,5,8,2,5,2,6,3,2,8,-1,-1,-1,-1},
{2,3,11,10,6,5,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{11,0,8,11,2,0,10,6,5,-1,-1,-1,-1,-1,-1,-1},
{0,1,9,2,3,11,5,10,6,-1,-1,-1,-1,-1,-1,-1},
{5,10,6,1,9,2,9,11,2,9,8,11,-1,-1,-1,-1},
{6,3,11,6,5,3,5,1,3,-1,-1,-1,-1,-1,-1,-1},
{0,8,11,0,11,5,0,5,1,5,11,6,-1,-1,-1,-1},
{3,11,6,0,3,6,0,6,5,0,5,9,-1,-1,-1,-1},
{6,5,9,6,9,11,11,9,8,-1,-1,-1,-1,-1,-1,-1},
{5,10,6,4,7,8,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,3,0,4,7,3,6,5,10,-1,-1,-1,-1,-1,-1,-1},
{1,9,0,5,10,6,8,4,7,-1,-1,-1,-1,-1,-1,-1},
{10,6,5,1,9,7,1,7,3,7,9,4,-1,-1,-1,-1},
{6,1,2,6,5,1,4,7,8,-1,-1,-1,-1,-1,-1,-1},
{1,2,5,5,2,6,3,0,4,3,4,7,-1,-1,-1,-1},
{8,4,7,9,0,5,0,6,5,0,2,6,-1,-1,-1,-1},
{7,3,9,7,9,4,3,2,9,5,9,6,2,6,9,-1},
{3,11,2,7,8,4,10,6,5,-1,-1,-1,-1,-1,-1,-1},
{5,10,6,4,7,2,4,2,0,2,7,11,-1,-1,-1,-1},
{0,1,9,4,7,8,2,3,11,5,10,6,-1,-1,-1,-1},
{9,2,1,9,11,2,9,4,11,7,11,4,5,10,6,-1},
{8,4,7,3,11,5,3,5,1,5,11,6,-1,-1,-1,-1},
{5,1,11,5,11,6,1,0,11,7,11,4,0,4,11,-1},
{0,5,9,0,6,5,0,3,6,11,6,3,8,4,7,-1},
{6,5,9,6,9,11,4,7,9,7,11,9,-1,-1,-1,-1},
{10,4,9,6,4,10,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,10,6,4,9,10,0,8,3,-1,-1,-1,-1,-1,-1,-1},
{10,0,1,10,6,0,6,4,0,-1,-1,-1,-1,-1,-1,-1},
{8,3,1,8,1,6,8,6,4,6,1,10,-1,-1,-1,-1},
{1,4,9,1,2,4,2,6,4,-1,-1,-1,-1,-1,-1,-1},
{3,0,8,1,2,9,2,4,9,2,6,4,-1,-1,-1,-1},
{0,2,4,4,2,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{8,3,2,8,2,4,4,2,6,-1,-1,-1,-1,-1,-1,-1},
{10,4,9,10,6,4,11,2,3,-1,-1,-1,-1,-1,-1,-1},
{0,8,2,2,8,11,4,9,10,4,10,6,-1,-1,-1,-1},
{3,11,2,0,1,6,0,6,4,6,1,10,-1,-1,-1,-1},
{6,4,1,6,1,10,4,8,1,2,1,11,8,11,1,-1},
{9,6,4,9,3,6,9,1,3,11,6,3,-1,-1,-1,-1},
{8,11,1,8,1,0,11,6,1,9,1,4,6,4,1,-1},
{3,11,6,3,6,0,0,6,4,-1,-1,-1,-1,-1,-1,-1},
{6,4,8,11,6,8,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{7,10,6,7,8,10,8,9,10,-1,-1,-1,-1,-1,-1,-1},
{0,7,3,0,10,7,0,9,10,6,7,10,-1,-1,-1,-1},
{10,6,7,1,10,7,1,7,8,1,8,0,-1,-1,-1,-1},
{10,6,7,10,7,1,1,7,3,-1,-1,-1,-1,-1,-1,-1},
{1,2,6,1,6,8,1,8,9,8,6,7,-1,-1,-1,-1},
{2,6,9,2,9,1,6,7,9,0,9,3,7,3,9,-1},
{7,8,0,7,0,6,6,0,2,-1,-1,-1,-1,-1,-1,-1},
{7,3,2,6,7,2,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{2,3,11,10,6,8,10,8,9,8,6,7,-1,-1,-1,-1},
{2,0,7,2,7,11,0,9,7,6,7,10,9,10,7,-1},
{1,8,0,1,7,8,1,10,7,6,7,10,2,3,11,-1},
{11,2,1,11,1,7,10,6,1,6,7,1,-1,-1,-1,-1},
{8,9,6,8,6,7,9,1,6,11,6,3,1,3,6,-1},
{0,9,1,11,6,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{7,8,0,7,0,6,3,11,0,11,6,0,-1,-1,-1,-1},
{7,11,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{7,6,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{3,0,8,11,7,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,1,9,11,7,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{8,1,9,8,3,1,11,7,6,-1,-1,-1,-1,-1,-1,-1},
{10,1,2,6,11,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,2,10,3,0,8,6,11,7,-1,-1,-1,-1,-1,-1,-1},
{2,9,0,2,10,9,6,11,7,-1,-1,-1,-1,-1,-1,-1},
{6,11,7,2,10,3,10,8,3,10,9,8,-1,-1,-1,-1},
{7,2,3,6,2,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{7,0,8,7,6,0,6,2,0,-1,-1,-1,-1,-1,-1,-1},
{2,7,6,2,3,7,0,1,9,-1,-1,-1,-1,-1,-1,-1},
{1,6,2,1,8,6,1,9,8,8,7,6,-1,-1,-1,-1},
{10,7,6,10,1,7,1,3,7,-1,-1,-1,-1,-1,-1,-1},
{10,7,6,1,7,10,1,8,7,1,0,8,-1,-1,-1,-1},
{0,3,7,0,7,10,0,10,9,6,10,7,-1,-1,-1,-1},
{7,6,10,7,10,8,8,10,9,-1,-1,-1,-1,-1,-1,-1},
{6,8,4,11,8,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{3,6,11,3,0,6,0,4,6,-1,-1,-1,-1,-1,-1,-1},
{8,6,11,8,4,6,9,0,1,-1,-1,-1,-1,-1,-1,-1},
{9,4,6,9,6,3,9,3,1,11,3,6,-1,-1,-1,-1},
{6,8,4,6,11,8,2,10,1,-1,-1,-1,-1,-1,-1,-1},
{1,2,10,3,0,11,0,6,11,0,4,6,-1,-1,-1,-1},
{4,11,8,4,6,11,0,2,9,2,10,9,-1,-1,-1,-1},
{10,9,3,10,3,2,9,4,3,11,3,6,4,6,3,-1},
{8,2,3,8,4,2,4,6,2,-1,-1,-1,-1,-1,-1,-1},
{0,4,2,4,6,2,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,9,0,2,3,4,2,4,6,4,3,8,-1,-1,-1,-1},
{1,9,4,1,4,2,2,4,6,-1,-1,-1,-1,-1,-1,-1},
{8,1,3,8,6,1,8,4,6,6,10,1,-1,-1,-1,-1},
{10,1,0,10,0,6,6,0,4,-1,-1,-1,-1,-1,-1,-1},
{4,6,3,4,3,8,6,10,3,0,3,9,10,9,3,-1},
{10,9,4,6,10,4,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,9,5,7,6,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,8,3,4,9,5,11,7,6,-1,-1,-1,-1,-1,-1,-1},
{5,0,1,5,4,0,7,6,11,-1,-1,-1,-1,-1,-1,-1},
{11,7,6,8,3,4,3,5,4,3,1,5,-1,-1,-1,-1},
{9,5,4,10,1,2,7,6,11,-1,-1,-1,-1,-1,-1,-1},
{6,11,7,1,2,10,0,8,3,4,9,5,-1,-1,-1,-1},
{7,6,11,5,4,10,4,2,10,4,0,2,-1,-1,-1,-1},
{3,4,8,3,5,4,3,2,5,10,5,2,11,7,6,-1},
{7,2,3,7,6,2,5,4,9,-1,-1,-1,-1,-1,-1,-1},
{9,5,4,0,8,6,0,6,2,6,8,7,-1,-1,-1,-1},
{3,6,2,3,7,6,1,5,0,5,4,0,-1,-1,-1,-1},
{6,2,8,6,8,7,2,1,8,4,8,5,1,5,8,-1},
{9,5,4,10,1,6,1,7,6,1,3,7,-1,-1,-1,-1},
{1,6,10,1,7,6,1,0,7,8,7,0,9,5,4,-1},
{4,0,10,4,10,5,0,3,10,6,10,7,3,7,10,-1},
{7,6,10,7,10,8,5,4,10,4,8,10,-1,-1,-1,-1},
{6,9,5,6,11,9,11,8,9,-1,-1,-1,-1,-1,-1,-1},
{3,6,11,0,6,3,0,5,6,0,9,5,-1,-1,-1,-1},
{0,11,8,0,5,11,0,1,5,5,6,11,-1,-1,-1,-1},
{6,11,3,6,3,5,5,3,1,-1,-1,-1,-1,-1,-1,-1},
{1,2,10,9,5,11,9,11,8,11,5,6,-1,-1,-1,-1},
{0,11,3,0,6,11,0,9,6,5,6,9,1,2,10,-1},
{11,8,5,11,5,6,8,0,5,10,5,2,0,2,5,-1},
{6,11,3,6,3,5,2,10,3,10,5,3,-1,-1,-1,-1},
{5,8,9,5,2,8,5,6,2,3,8,2,-1,-1,-1,-1},
{9,5,6,9,6,0,0,6,2,-1,-1,-1,-1,-1,-1,-1},
{1,5,8,1,8,0,5,6,8,3,8,2,6,2,8,-1},
{1,5,6,2,1,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,3,6,1,6,10,3,8,6,5,6,9,8,9,6,-1},
{10,1,0,10,0,6,9,5,0,5,6,0,-1,-1,-1,-1},
{0,3,8,5,6,10,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{10,5,6,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{11,5,10,7,5,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{11,5,10,11,7,5,8,3,0,-1,-1,-1,-1,-1,-1,-1},
{5,11,7,5,10,11,1,9,0,-1,-1,-1,-1,-1,-1,-1},
{10,7,5,10,11,7,9,8,1,8,3,1,-1,-1,-1,-1},
{11,1,2,11,7,1,7,5,1,-1,-1,-1,-1,-1,-1,-1},
{0,8,3,1,2,7,1,7,5,7,2,11,-1,-1,-1,-1},
{9,7,5,9,2,7,9,0,2,2,11,7,-1,-1,-1,-1},
{7,5,2,7,2,11,5,9,2,3,2,8,9,8,2,-1},
{2,5,10,2,3,5,3,7,5,-1,-1,-1,-1,-1,-1,-1},
{8,2,0,8,5,2,8,7,5,10,2,5,-1,-1,-1,-1},
{9,0,1,5,10,3,5,3,7,3,10,2,-1,-1,-1,-1},
{9,8,2,9,2,1,8,7,2,10,2,5,7,5,2,-1},
{1,3,5,3,7,5,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,8,7,0,7,1,1,7,5,-1,-1,-1,-1,-1,-1,-1},
{9,0,3,9,3,5,5,3,7,-1,-1,-1,-1,-1,-1,-1},
{9,8,7,5,9,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{5,8,4,5,10,8,10,11,8,-1,-1,-1,-1,-1,-1,-1},
{5,0,4,5,11,0,5,10,11,11,3,0,-1,-1,-1,-1},
{0,1,9,8,4,10,8,10,11,10,4,5,-1,-1,-1,-1},
{10,11,4,10,4,5,11,3,4,9,4,1,3,1,4,-1},
{2,5,1,2,8,5,2,11,8,4,5,8,-1,-1,-1,-1},
{0,4,11,0,11,3,4,5,11,2,11,1,5,1,11,-1},
{0,2,5,0,5,9,2,11,5,4,5,8,11,8,5,-1},
{9,4,5,2,11,3,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{2,5,10,3,5,2,3,4,5,3,8,4,-1,-1,-1,-1},
{5,10,2,5,2,4,4,2,0,-1,-1,-1,-1,-1,-1,-1},
{3,10,2,3,5,10,3,8,5,4,5,8,0,1,9,-1},
{5,10,2,5,2,4,1,9,2,9,4,2,-1,-1,-1,-1},
{8,4,5,8,5,3,3,5,1,-1,-1,-1,-1,-1,-1,-1},
{0,4,5,1,0,5,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{8,4,5,8,5,3,9,0,5,0,3,5,-1,-1,-1,-1},
{9,4,5,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,11,7,4,9,11,9,10,11,-1,-1,-1,-1,-1,-1,-1},
{0,8,3,4,9,7,9,11,7,9,10,11,-1,-1,-1,-1},
{1,10,11,1,11,4,1,4,0,7,4,11,-1,-1,-1,-1},
{3,1,4,3,4,8,1,10,4,7,4,11,10,11,4,-1},
{4,11,7,9,11,4,9,2,11,9,1,2,-1,-1,-1,-1},
{9,7,4,9,11,7,9,1,11,2,11,1,0,8,3,-1},
{11,7,4,11,4,2,2,4,0,-1,-1,-1,-1,-1,-1,-1},
{11,7,4,11,4,2,8,3,4,3,2,4,-1,-1,-1,-1},
{2,9,10,2,7,9,2,3,7,7,4,9,-1,-1,-1,-1},
{9,10,7,9,7,4,10,2,7,8,7,0,2,0,7,-1},
{3,7,10,3,10,2,7,4,10,1,10,0,4,0,10,-1},
{1,10,2,8,7,4,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,9,1,4,1,7,7,1,3,-1,-1,-1,-1,-1,-1,-1},
{4,9,1,4,1,7,0,8,1,8,7,1,-1,-1,-1,-1},
{4,0,3,7,4,3,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{4,8,7,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{9,10,8,10,11,8,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{3,0,9,3,9,11,11,9,10,-1,-1,-1,-1,-1,-1,-1},
{0,1,10,0,10,8,8,10,11,-1,-1,-1,-1,-1,-1,-1},
{3,1,10,11,3,10,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,2,11,1,11,9,9,11,8,-1,-1,-1,-1,-1,-1,-1},
{3,0,9,3,9,11,1,2,9,2,11,9,-1,-1,-1,-1},
{0,2,11,8,0,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{3,2,11,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{2,3,8,2,8,10,10,8,9,-1,-1,-1,-1,-1,-1,-1},
{9,10,2,0,9,2,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{2,3,8,2,8,10,0,1,8,1,10,8,-1,-1,-1,-1},
{1,10,2,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{1,3,8,9,1,8,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,9,1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{0,3,8,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1},
{-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1}
};

static Mesh extractSDFMesh(const std::string& name, const std::function<double(const Vec3&)>& sdf,
                           Vec3 bmin, Vec3 bmax, double pitch, double zFloorSnap = -1e9) {
    int nx = (int)std::ceil((bmax.x - bmin.x) / pitch) + 2;
    int ny = (int)std::ceil((bmax.y - bmin.y) / pitch) + 2;
    int nz = (int)std::ceil((bmax.z - bmin.z) / pitch) + 2;
    Vec3 origin = bmin - Vec3(pitch, pitch, pitch);
    std::vector<float> grid((size_t)nx * ny * nz, 10.0f);
    auto gIdx = [&](int x, int y, int z) -> size_t { return ((size_t)z * ny + y) * nx + x; };

    unsigned nThreads = std::max(2u, std::thread::hardware_concurrency());
    std::atomic<int> nextZ{0}; std::vector<std::thread> threads;
    for (unsigned t = 0; t < nThreads; ++t) {
        threads.emplace_back([&]() {
            while (true) {
                int z = nextZ.fetch_add(1); if (z >= nz) break;
                double pz = origin.z + z * pitch;
                for (int y = 0; y < ny; ++y) {
                    double py = origin.y + y * pitch;
                    for (int x = 0; x < nx; ++x) {
                        if (x == 0 || y == 0 || z == 0 || x == nx - 1 || y == ny - 1 || z == nz - 1) grid[gIdx(x, y, z)] = 10.0f;
                        else {
                            float v = (float)sdf({origin.x + x * pitch, py, pz});
                            if (std::abs(v) < 1e-6f) v = (v >= 0 ? 1e-6f : -1e-6f);
                            grid[gIdx(x, y, z)] = v;
                        }
                    }
                }
            }
        });
    }
    for (auto& th : threads) th.join();

    Mesh m; m.name = name;
    std::unordered_map<uint64_t, int> edgeVert; edgeVert.reserve(250000);
    static const int cOff[8][3] = {{0,0,0},{1,0,0},{1,1,0},{0,1,0},{0,0,1},{1,0,1},{1,1,1},{0,1,1}};
    static const int eVerts[12][2] = {{0,1},{1,2},{2,3},{3,0},{4,5},{5,6},{6,7},{7,4},{0,4},{1,5},{2,6},{3,7}};

    auto getEdgeVert = [&](int x, int y, int z, int e) -> int {
        int c0 = eVerts[e][0], c1 = eVerts[e][1];
        int x0 = x+cOff[c0][0], y0 = y+cOff[c0][1], z0 = z+cOff[c0][2];
        int x1 = x+cOff[c1][0], y1 = y+cOff[c1][1], z1 = z+cOff[c1][2];
        int mx = std::min(x0, x1), my = std::min(y0, y1), mz = std::min(z0, z1);
        int axis = (x0 != x1) ? 0 : ((y0 != y1) ? 1 : 2);
        uint64_t key = (((uint64_t)mz * ny + my) * nx + mx) * 3ULL + axis;
        auto it = edgeVert.find(key); if (it != edgeVert.end()) return it->second;
        float v0 = grid[gIdx(x0, y0, z0)], v1 = grid[gIdx(x1, y1, z1)];
        double t = std::clamp((double)(-v0) / (double)(v1 - v0), 0.02, 0.98);
        Vec3 p0{origin.x + x0 * pitch, origin.y + y0 * pitch, origin.z + z0 * pitch};
        Vec3 p1{origin.x + x1 * pitch, origin.y + y1 * pitch, origin.z + z1 * pitch};
        int id = m.addVert(p0 + (p1 - p0) * t);
        edgeVert[key] = id; return id;
    };

    for (int z = 0; z < nz - 1; ++z)
        for (int y = 0; y < ny - 1; ++y)
            for (int x = 0; x < nx - 1; ++x) {
                int cubeIdx = 0;
                for (int c = 0; c < 8; ++c) if (grid[gIdx(x+cOff[c][0], y+cOff[c][1], z+cOff[c][2])] < 0.0f) cubeIdx |= (1 << c);
                int edges = MC_EDGE_TABLE[cubeIdx]; if (edges == 0) continue;
                int vIds[12]; for (int e = 0; e < 12; ++e) if (edges & (1 << e)) vIds[e] = getEdgeVert(x, y, z, e);
                for (int i = 0; MC_TRI_TABLE[cubeIdx][i] != -1; i += 3)
                    m.addTri(vIds[MC_TRI_TABLE[cubeIdx][i]], vIds[MC_TRI_TABLE[cubeIdx][i+2]], vIds[MC_TRI_TABLE[cubeIdx][i+1]]);
            }

    if (!m.verts.empty()) {
        std::vector<std::vector<int>> adj(m.verts.size());
        for (const auto& t : m.tris) {
            adj[t.a].push_back(t.b); adj[t.a].push_back(t.c);
            adj[t.b].push_back(t.a); adj[t.b].push_back(t.c);
            adj[t.c].push_back(t.a); adj[t.c].push_back(t.b);
        }
        auto laplaceStep = [&](double lambda) {
            std::vector<Vec3> next = m.verts;
            for (size_t i = 0; i < m.verts.size(); ++i) {
                if (adj[i].empty()) continue;
                bool onFloor = (zFloorSnap > -1e8 && std::abs(m.verts[i].z - zFloorSnap) < pitch * 0.75);
                Vec3 avg{0, 0, 0}; for (int nb : adj[i]) avg = avg + m.verts[nb]; avg = avg / (double)adj[i].size();
                Vec3 moved = m.verts[i] + (avg - m.verts[i]) * lambda;
                if (onFloor) moved.z = zFloorSnap;
                next[i] = moved;
            }
            m.verts = std::move(next);
        };
        for (int iter = 0; iter < 4; ++iter) { laplaceStep(0.45); laplaceStep(-0.47); }
        if (zFloorSnap > -1e8) for (auto& v : m.verts) if (v.z < zFloorSnap + 0.12) v.z = zFloorSnap;
    }
    return m;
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

    void addMesh(const Mesh& m, int matId, bool smoothNormals = true) {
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
                auto pickN = [&](const Vec3& vn) { return (vn.dot(rt.faceN) > 0.60) ? vn : rt.faceN; };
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
        if (hit.t > 1e17) { double g = std::clamp(0.5 * (d.z + 0.45), 0.0, 1.0); return Vec3(0.92, 0.91, 0.89) * (1.0 - g) + Vec3(0.79, 0.81, 0.85) * g; }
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
                baseColor = Vec3(0.91, 0.90, 0.88) * fade + Vec3(0.84, 0.84, 0.85) * (1.0 - fade); rough = 0.72;
            }
        } else { const Material& mat = mats[hit.matId]; baseColor = mat.albedo; rough = mat.roughness; metal = mat.metallic; }

        struct Light { Vec3 dir; Vec3 color; double intensity; };
        Light lights[3] = {{Vec3(0.52,-0.72,0.68).norm(),{1.00,0.97,0.92},1.32}, {Vec3(-0.72,-0.45,0.52).norm(),{0.88,0.92,1.00},0.52}, {Vec3(-0.18,0.85,0.58).norm(),{1.00,0.95,0.88},0.55}};
        Vec3 V = -d, N = hit.normal, col = baseColor * 0.22;
        double ao = 0.0;
        {
            Vec3 up = (std::abs(N.z) < 0.9) ? Vec3(0, 0, 1) : Vec3(1, 0, 0), tx = up.cross(N).norm(), ty = N.cross(tx);
            Vec3 aoDirs[5] = {N, (N*1.2+tx).norm(), (N*1.2-tx).norm(), (N*1.2+ty).norm(), (N*1.2-ty).norm()};
            for (const auto& ad : aoDirs) { Hit sh; sh.t = 18.0; if (!intersectBVH(hit.pos + N * 0.12, ad, sh, true)) ao += 0.2; }
        }
        col = col * (0.48 + 0.52 * ao);
        for (int li = 0; li < 3; ++li) {
            Vec3 L = lights[li].dir; double ndl = std::max(0.0, N.dot(L)); if (ndl <= 0.0) continue;
            double vis = 1.0;
            if (li == 0) { Hit sh; if (intersectBVH(hit.pos + N * 0.12, L, sh, true)) vis = 0.32; }
            else if (li == 1) { Hit sh; if (intersectBVH(hit.pos + N * 0.12, L, sh, true)) vis = 0.60; }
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

int main(int argc, char** argv) {
    std::string outDir = (argc > 1) ? argv[1] : "/tmp/delong_dance_v2";
    std::string stlDir = outDir + "/STL";
    std::string prevDir = outDir + "/Previews";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:stlDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:prevDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];

    // 1. Pedestal + Accent Band + Flat Plaque
    PedestalParams pedP;
    PedestalResult ped = buildArchitecturalPedestal(pedP);
    ped.base = weldVertices(ped.base, 1e-5);
    ped.accentBand = weldVertices(ped.accentBand, 1e-5);

    PlaqueParams plqP;
    Mesh plaqueBackFlat, plaqueReliefFlat;
    buildCommemorativePlaque(plqP, plaqueBackFlat, plaqueReliefFlat);
    plaqueBackFlat = weldVertices(plaqueBackFlat, 1e-5);
    plaqueReliefFlat = weldVertices(plaqueReliefFlat, 1e-5);

    // 2. Sculpt the Refined First Dance Couple at High Resolution!
    CoupleSDF couple;
    double bodyPitch = 0.62;
    double detailPitch = 0.50;
    std::cout << "Sculpting Refined First Dance Couple (body=" << bodyPitch << "mm, head/hair=" << detailPitch << "mm)...\n";

    Mesh brideGown = extractSDFMesh("Bride_Wedding_Gown_And_Shirt",
        [&](const Vec3& p) { return couple.sdBrideGownAndGroomShirt(p); },
        {-32, -18, 34.0}, {52, 56, 174.0}, bodyPitch, couple.zDeck);

    Mesh groomSuit = extractSDFMesh("Groom_Suit",
        [&](const Vec3& p) {
            return smax(couple.sdGroomSuit(p), -couple.sdBrideGownAndGroomShirt(p) + 0.12, 0.5);
        },
        {-46, -24, 34.0}, {28, 42, 170.0}, bodyPitch, couple.zDeck);

    Mesh groomHair = extractSDFMesh("Groom_Short_Brown_Hair",
        [&](const Vec3& p) { return couple.sdGroomHair(p); },
        {-32, 2, 170.0}, {4, 36, 206.0}, detailPitch);

    Mesh brideHair = extractSDFMesh("Bride_Shoulder_Length_Blonde_Hair",
        [&](const Vec3& p) {
            double d = couple.sdBrideHair(p);
            d = smax(d, -couple.sdGroomHair(p) + 0.15, 0.5);
            return d;
        },
        {-20, -4, 136.0}, {32, 42, 194.0}, detailPitch);

    Mesh coupleSkin = extractSDFMesh("Couple_Skin_Heads_And_Arms",
        [&](const Vec3& p) {
            double d = couple.sdCoupleSkin(p);
            // Carve cleanly just inside hair and clothing (with 0.40 mm bonding overlap for rock-solid AMS print!)
            d = std::max(d, -(couple.sdGroomHair(p) + 0.40));
            d = std::max(d, -(couple.sdBrideHair(p) + 0.40));
            d = std::max(d, -(couple.sdGroomSuit(p) + 0.40));
            d = std::max(d, -(couple.sdBrideGownAndGroomShirt(p) + 0.40));
            return d;
        },
        {-38, -24, 114.0}, {30, 36, 202.0}, detailPitch);

    // Unified single-shell watertight couple for single-color heirloom printing!
    Mesh coupleUnified = extractSDFMesh("First_Dance_Couple_Unified",
        [&](const Vec3& p) {
            return std::min({
                couple.sdBrideGownAndGroomShirt(p),
                couple.sdGroomSuit(p),
                couple.sdCoupleSkin(p),
                couple.sdGroomHair(p),
                couple.sdBrideHair(p)
            });
        },
        {-46, -24, 34.0}, {52, 56, 206.0}, 0.62, couple.zDeck);

    // Seat plaque for assembled preview
    auto seatPlaque = [&](const Mesh& flat) -> Mesh {
        Mesh m = flat;
        m.transform([&](const Vec3& v) { return ped.plaqueOrigin + ped.plaqueAxisX * v.x + ped.plaqueAxisY * v.y + ped.plaqueAxisZ * (v.z - pedP.pocketDepth); });
        return m;
    };
    Mesh plaqueBackAssembled = seatPlaque(plaqueBackFlat);
    Mesh plaqueReliefAssembled = seatPlaque(plaqueReliefFlat);

    // 3. Automated Watertightness, Overhang & Balance Audit
    auto printReport = [](const std::string& label, const Mesh& m, double ignoreZ = -1e9) {
        MeshStats s = analyzeMesh(m, ignoreZ);
        std::cout << std::fixed << std::setprecision(2)
                  << "[" << label << "] V=" << s.numVerts << " T=" << s.numTris
                  << " Bnd=" << s.boundaryEdges << " NM=" << s.nonManifoldEdges << " Deg=" << s.degenerateTris
                  << " | X[" << s.minPt.x << "," << s.maxPt.x << "] Y[" << s.minPt.y << "," << s.maxPt.y
                  << "] Z[" << s.minPt.z << "," << s.maxPt.z << "]"
                  << " | Vol=" << (s.volumeMm3 / 1000.0) << "cm3"
                  << " | MaxOH=" << s.maxOverhangDeg << "deg (>45:" << s.pctAreaOver45 << "%, >55:" << s.pctAreaOver55 << "%)\n";
    };

    std::cout << "=== FIRST DANCE COUPLE GEOMETRY AUDIT (v2) ===\n";
    printReport("01_Pedestal_Base", ped.base);
    printReport("02_Pedestal_Accent_Band", ped.accentBand);
    printReport("03_Groom_Suit", groomSuit, couple.zDeck + 0.5);
    printReport("04_Groom_Brown_Hair", groomHair);
    printReport("05_Bride_Wedding_Gown_And_Shirt", brideGown, couple.zDeck + 0.5);
    printReport("06_Bride_Blonde_Hair", brideHair);
    printReport("07_Couple_Skin_Heads_And_Arms", coupleSkin);
    printReport("08_Couple_Unified", coupleUnified, couple.zDeck + 0.5);
    printReport("09_Plaque_Back_Flat", plaqueBackFlat);
    printReport("10_Plaque_Text_And_Frame_Flat", plaqueReliefFlat, plqP.backThick + 0.05);

    Mesh sculptureWithPedestalUnified;
    sculptureWithPedestalUnified.name = "First_Dance_With_Pedestal_Unified";
    sculptureWithPedestalUnified.append(ped.base);
    sculptureWithPedestalUnified.append(ped.accentBand);
    sculptureWithPedestalUnified.append(coupleUnified);

    Mesh plaqueCombinedFlat;
    plaqueCombinedFlat.name = "Commemorative_Plaque_Combined_Flat";
    plaqueCombinedFlat.append(plaqueBackFlat);
    plaqueCombinedFlat.append(plaqueReliefFlat);

    Mesh completeAssembled = sculptureWithPedestalUnified;
    completeAssembled.name = "Delong_First_Dance_Complete_Assembled";
    completeAssembled.append(plaqueBackAssembled);
    completeAssembled.append(plaqueReliefAssembled);

    MeshStats totS = analyzeMesh(completeAssembled);
    std::cout << "[Stability] Combined CoG: (" << totS.centroid.x << ", " << totS.centroid.y
              << ", " << totS.centroid.z << ") mm vs Base Footprint X[-98, +98], Y[-55.0, +48.0]\n";

    // Export Binary STLs
    writeBinarySTL(stlDir + "/01_Pedestal_Base.stl", ped.base);
    writeBinarySTL(stlDir + "/02_Pedestal_Accent_Band.stl", ped.accentBand);
    writeBinarySTL(stlDir + "/03_Groom_Suit.stl", groomSuit);
    writeBinarySTL(stlDir + "/04_Groom_Short_Brown_Hair.stl", groomHair);
    writeBinarySTL(stlDir + "/05_Bride_Wedding_Gown_And_Shirt.stl", brideGown);
    writeBinarySTL(stlDir + "/06_Bride_Shoulder_Length_Blonde_Hair.stl", brideHair);
    writeBinarySTL(stlDir + "/07_Couple_Skin_Heads_And_Arms.stl", coupleSkin);
    writeBinarySTL(stlDir + "/08_First_Dance_Sculpture_With_Pedestal_Unified.stl", sculptureWithPedestalUnified);
    writeBinarySTL(stlDir + "/09_Commemorative_Plaque_Back_Flat.stl", plaqueBackFlat);
    writeBinarySTL(stlDir + "/10_Commemorative_Plaque_Text_And_Frame_Flat.stl", plaqueReliefFlat);
    writeBinarySTL(stlDir + "/11_Commemorative_Plaque_Combined_Flat.stl", plaqueCombinedFlat);

    // 4. Render Multi-Angle Studio Previews (4-Color Simple Palette!)
    // Simple 4-Slot AMS Palette:
    //   Slot 1: Pearl Ivory / Bridal White (Pedestal, Gown, Groom Shirt, Porcelain Skin)
    //   Slot 2: Warm Champagne Blonde / Gold (Bride's Shoulder-Length Blonde Hair, Base Trim, Plaque Text)
    //   Slot 3: Warm Chestnut Brown (Groom's Short Brown Hair)
    //   Slot 4: Deep Matte Charcoal / Black (Groom's Tuxedo, Plaque Backing)
    // (Note: Skin is rendered in warm porcelain ivory to show the clean 4-color gallery look; it is a separate mesh so a 5th peach/beige spool is also supported!)
    StudioScene scene;
    scene.mats.push_back({Vec3(0.95, 0.93, 0.89), 0.36, 0.04}); // 0: Pearl Bridal White
    scene.mats.push_back({Vec3(0.89, 0.75, 0.42), 0.30, 0.25}); // 1: Warm Golden Blonde
    scene.mats.push_back({Vec3(0.075, 0.080, 0.100), 0.50, 0.05}); // 2: Matte Charcoal Tuxedo
    scene.mats.push_back({Vec3(0.27, 0.16, 0.09), 0.44, 0.04}); // 3: Chestnut Brown Hair
    scene.mats.push_back({Vec3(0.94, 0.86, 0.79), 0.42, 0.02}); // 4: Soft Porcelain Ivory/Bisque Skin
    scene.mats.push_back({Vec3(0.86, 0.69, 0.36), 0.20, 0.80}); // 5: Champagne Gold Trim & Text

    scene.addMesh(ped.base, 0, true);
    scene.addMesh(ped.accentBand, 5, true);
    scene.addMesh(groomSuit, 2, true);
    scene.addMesh(groomHair, 3, true);
    scene.addMesh(brideGown, 0, true);
    scene.addMesh(brideHair, 1, true);
    scene.addMesh(coupleSkin, 4, true);
    scene.addMesh(plaqueBackAssembled, 2, false);
    scene.addMesh(plaqueReliefAssembled, 5, false);
    scene.floorZ = 0.0;
    scene.buildBVH();

    std::cout << "Rendering v2 First Dance studio previews...\n";
    scene.renderPNG(prevDir + "/01_Hero_ThreeQuarter.png", 1200, 1080,
                    {148.0, -335.0, 162.0}, {0.0, 5.0, 104.0}, 39.0);
    scene.renderPNG(prevDir + "/02_Front_Elevation.png", 1050, 1100,
                    {0.0, -360.0, 124.0}, {0.0, 5.0, 104.0}, 38.0);
    scene.renderPNG(prevDir + "/03_Hero_Left_ThreeQuarter.png", 1050, 1000,
                    {-155.0, -325.0, 160.0}, {0.0, 5.0, 104.0}, 39.0);
    scene.renderPNG(prevDir + "/04_Couple_Closeup.png", 1100, 1050,
                    {36.0, -172.0, 156.0}, {-1.0, 14.0, 148.0}, 35.0);
    scene.renderPNG(prevDir + "/05_Rear_ThreeQuarter.png", 1050, 1000,
                    {142.0, 315.0, 165.0}, {0.0, 14.0, 112.0}, 39.0);

    // View 6: P2S 256x256 Build Plate Print Layout
    StudioScene plateScene;
    plateScene.mats = scene.mats;
    plateScene.drawBuildPlate = true;
    plateScene.floorZ = 0.0;
    auto shiftMesh = [](const Mesh& m, Vec3 off) { Mesh out = m; for (auto& v : out.verts) v = v + off; return out; };
    Vec3 scOff(0.0, +24.0, 0.0), plOff(0.0, -72.0, 0.0);
    plateScene.addMesh(shiftMesh(ped.base, scOff), 0, true);
    plateScene.addMesh(shiftMesh(ped.accentBand, scOff), 5, true);
    plateScene.addMesh(shiftMesh(groomSuit, scOff), 2, true);
    plateScene.addMesh(shiftMesh(groomHair, scOff), 3, true);
    plateScene.addMesh(shiftMesh(brideGown, scOff), 0, true);
    plateScene.addMesh(shiftMesh(brideHair, scOff), 1, true);
    plateScene.addMesh(shiftMesh(coupleSkin, scOff), 4, true);
    plateScene.addMesh(shiftMesh(plaqueBackFlat, plOff), 2, false);
    plateScene.addMesh(shiftMesh(plaqueReliefFlat, plOff), 5, false);
    plateScene.buildBVH();
    plateScene.renderPNG(prevDir + "/06_P2S_BuildPlate_Layout.png", 1150, 960,
                         {160.0, -330.0, 305.0}, {0.0, -6.0, 68.0}, 43.0);

    std::cout << "Done! v2 output written to " << outDir << "\n";
    return 0;
}
