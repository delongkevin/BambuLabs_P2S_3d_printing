// Eternal Embrace — Romantic Abstract Wedding Keepsake Sculpture (v2 Master)
// Designed for Kevin Douglas Delong & Brittany Ann Delong (01/01/2027)
// Engineered for Bambu Lab P2S (256x256x256 mm, 0.4 mm nozzle, AMS-ready, 100% Support-Free)
//
// Compile on macOS:
//   clang++ -std=c++20 -O3 -pthread generate_delong_keepsake.mm \
//     -framework Foundation -framework CoreText -framework CoreGraphics \
//     -framework ImageIO -o generate_delong_keepsake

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

struct Tri {
    int a, b, c;
};

struct Mesh {
    std::string name;
    std::vector<Vec3> verts;
    std::vector<Tri> tris;

    int addVert(const Vec3& v) {
        verts.push_back(v);
        return (int)verts.size() - 1;
    }
    void addTri(int a, int b, int c) {
        if (a == b || b == c || c == a) return;
        Vec3 ab = verts[b] - verts[a];
        Vec3 ac = verts[c] - verts[a];
        if (ab.cross(ac).len2() < 1e-18) return;
        tris.push_back({a, b, c});
    }
    void addQuad(int a, int b, int c, int d) {
        addTri(a, b, c);
        addTri(a, c, d);
    }
    void append(const Mesh& other, const Vec3& offset = {0, 0, 0}) {
        int base = (int)verts.size();
        verts.reserve(verts.size() + other.verts.size());
        for (const auto& v : other.verts) verts.push_back(v + offset);
        tris.reserve(tris.size() + other.tris.size());
        for (const auto& t : other.tris) tris.push_back({t.a + base, t.b + base, t.c + base});
    }
    void transform(const std::function<Vec3(const Vec3&)>& fn) {
        for (auto& v : verts) v = fn(v);
    }
};

struct MeshStats {
    int numVerts = 0;
    int numTris = 0;
    int boundaryEdges = 0;
    int nonManifoldEdges = 0;
    int degenerateTris = 0;
    double volumeMm3 = 0;
    double surfaceAreaMm2 = 0;
    Vec3 minPt{1e9, 1e9, 1e9};
    Vec3 maxPt{-1e9, -1e9, -1e9};
    Vec3 centroid{0, 0, 0};
    double maxOverhangDeg = 0;
    double pctAreaOver45 = 0;
    double pctAreaOver50 = 0;
};

static Mesh weldVertices(const Mesh& in, double eps = 1e-5) {
    Mesh out;
    out.name = in.name;
    double inv = 1.0 / eps;
    struct Key {
        int64_t x, y, z;
        bool operator==(const Key& o) const { return x == o.x && y == o.y && z == o.z; }
    };
    struct KeyHash {
        size_t operator()(const Key& k) const {
            uint64_t h = (uint64_t)k.x * 73856093ULL ^ (uint64_t)k.y * 19349663ULL ^ (uint64_t)k.z * 83492791ULL;
            return (size_t)h;
        }
    };
    std::unordered_map<Key, int, KeyHash> map;
    map.reserve(in.verts.size());
    std::vector<int> remap(in.verts.size());
    for (size_t i = 0; i < in.verts.size(); ++i) {
        Key k{
            (int64_t)std::llround(in.verts[i].x * inv),
            (int64_t)std::llround(in.verts[i].y * inv),
            (int64_t)std::llround(in.verts[i].z * inv)
        };
        auto it = map.find(k);
        if (it == map.end()) {
            int id = (int)out.verts.size();
            out.verts.push_back(in.verts[i]);
            map[k] = id;
            remap[i] = id;
        } else {
            remap[i] = it->second;
        }
    }
    for (const auto& t : in.tris) {
        int a = remap[t.a], b = remap[t.b], c = remap[t.c];
        if (a != b && b != c && c != a) out.addTri(a, b, c);
    }
    return out;
}

static MeshStats analyzeMesh(const Mesh& m, double ignoreBottomZ = -1e9) {
    MeshStats s;
    s.numVerts = (int)m.verts.size();
    s.numTris = (int)m.tris.size();
    for (const auto& v : m.verts) {
        s.minPt.x = std::min(s.minPt.x, v.x);
        s.minPt.y = std::min(s.minPt.y, v.y);
        s.minPt.z = std::min(s.minPt.z, v.z);
        s.maxPt.x = std::max(s.maxPt.x, v.x);
        s.maxPt.y = std::max(s.maxPt.y, v.y);
        s.maxPt.z = std::max(s.maxPt.z, v.z);
    }
    if (ignoreBottomZ < -1e8) ignoreBottomZ = s.minPt.z + 0.5;

    struct EdgeKey {
        int u, v;
        bool operator==(const EdgeKey& o) const { return u == o.u && v == o.v; }
    };
    struct EdgeHash {
        size_t operator()(const EdgeKey& e) const {
            return ((uint64_t)(uint32_t)e.u << 32) | (uint32_t)e.v;
        }
    };
    std::unordered_map<EdgeKey, int, EdgeHash> directedCount;
    directedCount.reserve(m.tris.size() * 3);

    double vol6 = 0;
    Vec3 weightedCentroid{0, 0, 0};
    double areaOver45 = 0, areaOver50 = 0;

    for (const auto& t : m.tris) {
        const Vec3& a = m.verts[t.a];
        const Vec3& b = m.verts[t.b];
        const Vec3& c = m.verts[t.c];
        Vec3 cross = (b - a).cross(c - a);
        double area2 = cross.len();
        if (area2 < 1e-12) {
            s.degenerateTris++;
            continue;
        }
        double area = 0.5 * area2;
        s.surfaceAreaMm2 += area;
        double tetVol6 = a.dot(b.cross(c));
        vol6 += tetVol6;
        weightedCentroid = weightedCentroid + (a + b + c) * (tetVol6 * 0.25);

        Vec3 n = cross / area2;
        double triZ = (a.z + b.z + c.z) / 3.0;
        if (n.z < -1e-4 && triZ > ignoreBottomZ) {
            double ohDeg = std::asin(std::clamp(-n.z, 0.0, 1.0)) * 180.0 / PI;
            if (ohDeg > s.maxOverhangDeg) s.maxOverhangDeg = ohDeg;
            if (ohDeg > 45.0) areaOver45 += area;
            if (ohDeg > 50.0) areaOver50 += area;
        }

        directedCount[{t.a, t.b}]++;
        directedCount[{t.b, t.c}]++;
        directedCount[{t.c, t.a}]++;
    }

    s.volumeMm3 = vol6 / 6.0;
    if (std::abs(vol6) > 1e-9) s.centroid = weightedCentroid / vol6;
    if (s.surfaceAreaMm2 > 1e-9) {
        s.pctAreaOver45 = 100.0 * areaOver45 / s.surfaceAreaMm2;
        s.pctAreaOver50 = 100.0 * areaOver50 / s.surfaceAreaMm2;
    }

    for (const auto& kv : directedCount) {
        int fwd = kv.second;
        auto revIt = directedCount.find({kv.first.v, kv.first.u});
        int rev = (revIt == directedCount.end()) ? 0 : revIt->second;
        if (fwd == 1 && rev == 1) continue;
        if (fwd == 1 && rev == 0) s.boundaryEdges++;
        else s.nonManifoldEdges++;
    }
    return s;
}

static bool writeBinarySTL(const std::string& path, const Mesh& m) {
    std::ofstream f(path, std::ios::binary);
    if (!f) return false;
    char header[80] = {};
    std::snprintf(header, sizeof(header), "Delong Wedding Keepsake 01/01/2027 - %s", m.name.c_str());
    f.write(header, 80);
    uint32_t count = (uint32_t)m.tris.size();
    f.write(reinterpret_cast<const char*>(&count), 4);
    for (const auto& t : m.tris) {
        const Vec3& a = m.verts[t.a];
        const Vec3& b = m.verts[t.b];
        const Vec3& c = m.verts[t.c];
        Vec3 n = (b - a).cross(c - a).norm();
        float data[12] = {
            (float)n.x, (float)n.y, (float)n.z,
            (float)a.x, (float)a.y, (float)a.z,
            (float)b.x, (float)b.y, (float)b.z,
            (float)c.x, (float)c.y, (float)c.z
        };
        f.write(reinterpret_cast<const char*>(data), 48);
        uint16_t attr = 0;
        f.write(reinterpret_cast<const char*>(&attr), 2);
    }
    return true;
}

// ============================================================================
// 2D Polygon Utilities: Nesting, Hole Bridging, Exact Ear-Clipping Triangulation
// ============================================================================

using Poly2D = std::vector<Vec2>;

static double polySignedArea(const Poly2D& p) {
    double a = 0;
    size_t n = p.size();
    for (size_t i = 0; i < n; ++i) {
        const Vec2& p1 = p[i];
        const Vec2& p2 = p[(i + 1) % n];
        a += p1.x * p2.y - p2.x * p1.y;
    }
    return 0.5 * a;
}

static bool pointInPoly(const Vec2& pt, const Poly2D& poly) {
    bool inside = false;
    size_t n = poly.size();
    for (size_t i = 0, j = n - 1; i < n; j = i++) {
        const Vec2& pi = poly[i];
        const Vec2& pj = poly[j];
        if (((pi.y > pt.y) != (pj.y > pt.y)) &&
            (pt.x < (pj.x - pi.x) * (pt.y - pi.y) / (pj.y - pi.y + 1e-30) + pi.x)) {
            inside = !inside;
        }
    }
    return inside;
}

static Poly2D cleanPoly(const Poly2D& in, double eps = 1e-4) {
    Poly2D out;
    for (const auto& p : in) {
        if (out.empty() || (p - out.back()).len() > eps) out.push_back(p);
    }
    while (out.size() > 1 && (out.front() - out.back()).len() <= eps) out.pop_back();
    bool changed = true;
    while (changed && out.size() >= 3) {
        changed = false;
        Poly2D next;
        size_t n = out.size();
        for (size_t i = 0; i < n; ++i) {
            const Vec2& prev = out[(i + n - 1) % n];
            const Vec2& curr = out[i];
            const Vec2& nxt = out[(i + 1) % n];
            Vec2 d1 = curr - prev;
            Vec2 d2 = nxt - curr;
            double l1 = d1.len(), l2 = d2.len();
            if (l1 < eps || l2 < eps) { changed = true; continue; }
            double cross = std::abs(d1.cross(d2));
            if (cross < 1e-7 * l1 * l2 && d1.dot(d2) > 0) {
                changed = true;
                continue;
            }
            next.push_back(curr);
        }
        out = std::move(next);
    }
    return out;
}

static bool pointInTriangle2D(const Vec2& p, const Vec2& a, const Vec2& b, const Vec2& c) {
    double c1 = (b - a).cross(p - a);
    double c2 = (c - b).cross(p - b);
    double c3 = (a - c).cross(p - c);
    return (c1 >= -1e-11 && c2 >= -1e-11 && c3 >= -1e-11);
}

static std::vector<std::array<int, 3>> earClipSimple(const Poly2D& poly) {
    std::vector<std::array<int, 3>> tris;
    int n = (int)poly.size();
    if (n < 3) return tris;
    std::vector<int> idx(n);
    std::iota(idx.begin(), idx.end(), 0);

    int guard = n * n * 2;
    while (idx.size() > 3 && guard-- > 0) {
        bool clipped = false;
        int m = (int)idx.size();
        for (int i = 0; i < m; ++i) {
            int ia = idx[(i + m - 1) % m];
            int ib = idx[i];
            int ic = idx[(i + 1) % m];
            const Vec2& a = poly[ia];
            const Vec2& b = poly[ib];
            const Vec2& c = poly[ic];
            double cross = (b - a).cross(c - a);
            if (cross <= 1e-12) continue;

            bool containsOther = false;
            for (int j = 0; j < m; ++j) {
                int ij = idx[j];
                if (ij == ia || ij == ib || ij == ic) continue;
                const Vec2& p = poly[ij];
                if ((p - a).len() < 1e-8 || (p - b).len() < 1e-8 || (p - c).len() < 1e-8) continue;
                if (pointInTriangle2D(p, a, b, c)) {
                    containsOther = true;
                    break;
                }
            }
            if (!containsOther) {
                tris.push_back({ia, ib, ic});
                idx.erase(idx.begin() + i);
                clipped = true;
                break;
            }
        }
        if (!clipped) {
            int bestI = -1;
            double bestCross = -1e18;
            for (int i = 0; i < m; ++i) {
                int ia = idx[(i + m - 1) % m];
                int ib = idx[i];
                int ic = idx[(i + 1) % m];
                double cross = (poly[ib] - poly[ia]).cross(poly[ic] - poly[ia]);
                if (cross > bestCross) { bestCross = cross; bestI = i; }
            }
            if (bestI >= 0) {
                int ia = idx[(bestI + m - 1) % m];
                int ib = idx[bestI];
                int ic = idx[(bestI + 1) % m];
                if (bestCross > 1e-12) tris.push_back({ia, ib, ic});
                idx.erase(idx.begin() + bestI);
            } else {
                break;
            }
        }
    }
    if (idx.size() == 3) {
        double cross = (poly[idx[1]] - poly[idx[0]]).cross(poly[idx[2]] - poly[idx[0]]);
        if (cross > 1e-12) tris.push_back({idx[0], idx[1], idx[2]});
    }
    return tris;
}

static Poly2D mergeHoleIntoOuter(const Poly2D& outer, const Poly2D& hole) {
    int mIdx = 0;
    for (int i = 1; i < (int)hole.size(); ++i) {
        if (hole[i].x > hole[mIdx].x || (hole[i].x == hole[mIdx].x && hole[i].y > hole[mIdx].y))
            mIdx = i;
    }
    Vec2 M = hole[mIdx];

    double bestX = 1e18;
    int bestEdge = -1;
    int n = (int)outer.size();
    for (int i = 0; i < n; ++i) {
        Vec2 a = outer[i];
        Vec2 b = outer[(i + 1) % n];
        if ((a.y > M.y) == (b.y > M.y)) {
            if (std::abs(a.y - M.y) < 1e-10 && a.x >= M.x && a.x < bestX) {
                bestX = a.x;
                bestEdge = i;
            }
            continue;
        }
        double t = (M.y - a.y) / (b.y - a.y);
        double ix = a.x + t * (b.x - a.x);
        if (ix >= M.x - 1e-10 && ix < bestX) {
            bestX = ix;
            bestEdge = i;
        }
    }
    if (bestEdge < 0) return outer;

    Vec2 I(bestX, M.y);
    Vec2 ea = outer[bestEdge];
    Vec2 eb = outer[(bestEdge + 1) % n];
    int pIdx = (ea.x >= eb.x) ? bestEdge : ((bestEdge + 1) % n);
    Vec2 P = outer[pIdx];

    int bestVert = pIdx;
    double bestAngle = 1e18;
    bool foundReflex = false;
    Vec2 mipA = M, mipB = I, mipC = P;
    if ((mipB - mipA).cross(mipC - mipA) < 0) std::swap(mipB, mipC);

    for (int i = 0; i < n; ++i) {
        if (i == pIdx) continue;
        Vec2 prev = outer[(i + n - 1) % n];
        Vec2 curr = outer[i];
        Vec2 nxt = outer[(i + 1) % n];
        if ((curr - prev).cross(nxt - curr) >= 0) continue;
        if (curr.x < M.x - 1e-9) continue;
        if (pointInTriangle2D(curr, mipA, mipB, mipC)) {
            double ang = std::abs(std::atan2(curr.y - M.y, curr.x - M.x));
            if (!foundReflex || ang < bestAngle ||
                (std::abs(ang - bestAngle) < 1e-9 && (curr - M).len() < (outer[bestVert] - M).len())) {
                foundReflex = true;
                bestAngle = ang;
                bestVert = i;
            }
        }
    }

    Poly2D merged;
    merged.reserve(outer.size() + hole.size() + 2);
    for (int i = 0; i <= bestVert; ++i) merged.push_back(outer[i]);
    for (int i = 0; i < (int)hole.size(); ++i) merged.push_back(hole[(mIdx + i) % hole.size()]);
    merged.push_back(hole[mIdx]);
    for (int i = bestVert; i < n; ++i) merged.push_back(outer[i]);
    return merged;
}

static void extrudePolygons2D(Mesh& out, const std::vector<Poly2D>& rawPolys, double z0, double z1) {
    std::vector<Poly2D> polys;
    for (const auto& rp : rawPolys) {
        Poly2D cp = cleanPoly(rp, 1e-4);
        if (cp.size() >= 3 && std::abs(polySignedArea(cp)) > 1e-5) {
            polys.push_back(std::move(cp));
        }
    }
    if (polys.empty()) return;

    int N = (int)polys.size();
    std::vector<int> depth(N, 0);
    std::vector<int> parent(N, -1);
    std::vector<double> absArea(N, 0);
    for (int i = 0; i < N; ++i) absArea[i] = std::abs(polySignedArea(polys[i]));

    for (int i = 0; i < N; ++i) {
        double bestParentArea = 1e30;
        for (int j = 0; j < N; ++j) {
            if (i == j || absArea[j] <= absArea[i]) continue;
            if (pointInPoly(polys[i][0], polys[j])) {
                depth[i]++;
                if (absArea[j] < bestParentArea) {
                    bestParentArea = absArea[j];
                    parent[i] = j;
                }
            }
        }
    }

    std::map<int, std::vector<int>> children;
    for (int i = 0; i < N; ++i) {
        if (depth[i] % 2 == 1 && parent[i] >= 0) {
            children[parent[i]].push_back(i);
        }
    }

    for (int i = 0; i < N; ++i) {
        if (depth[i] % 2 != 0) continue;
        Poly2D outer = polys[i];
        if (polySignedArea(outer) < 0) std::reverse(outer.begin(), outer.end());

        std::vector<Poly2D> holes;
        for (int hIdx : children[i]) {
            Poly2D h = polys[hIdx];
            if (polySignedArea(h) > 0) std::reverse(h.begin(), h.end());
            holes.push_back(std::move(h));
        }

        std::sort(holes.begin(), holes.end(), [](const Poly2D& a, const Poly2D& b) {
            double ma = -1e18, mb = -1e18;
            for (const auto& p : a) ma = std::max(ma, p.x);
            for (const auto& p : b) mb = std::max(mb, p.x);
            return ma > mb;
        });

        auto addSideWalls = [&](const Poly2D& loop) {
            int m = (int)loop.size();
            std::vector<int> bIdx(m), tIdx(m);
            for (int k = 0; k < m; ++k) {
                bIdx[k] = out.addVert({loop[k].x, loop[k].y, z0});
                tIdx[k] = out.addVert({loop[k].x, loop[k].y, z1});
            }
            for (int k = 0; k < m; ++k) {
                int kn = (k + 1) % m;
                out.addQuad(bIdx[k], bIdx[kn], tIdx[kn], tIdx[k]);
            }
        };
        addSideWalls(outer);
        for (const auto& h : holes) addSideWalls(h);

        Poly2D merged = outer;
        for (const auto& h : holes) {
            merged = mergeHoleIntoOuter(merged, h);
        }
        auto capTris = earClipSimple(merged);

        int baseTop = (int)out.verts.size();
        for (const auto& p : merged) out.addVert({p.x, p.y, z1});
        int baseBot = (int)out.verts.size();
        for (const auto& p : merged) out.addVert({p.x, p.y, z0});

        for (const auto& t : capTris) {
            out.addTri(baseTop + t[0], baseTop + t[1], baseTop + t[2]);
            out.addTri(baseBot + t[0], baseBot + t[2], baseBot + t[1]);
        }
    }
}

// ============================================================================
// CoreText Vector Glyph Path Extraction
// ============================================================================

struct PathCollector {
    std::vector<Poly2D> polys;
    Poly2D current;
    Vec2 curPt{0, 0};
    Vec2 startPt{0, 0};
    bool hasStart = false;
    double scale = 1.0;
    Vec2 offset{0, 0};

    void addPt(const Vec2& p) {
        Vec2 sp = p * scale + offset;
        if (current.empty() || (sp - current.back()).len() > 1e-4) {
            current.push_back(sp);
        }
    }
    void closeSubpath() {
        if (current.size() >= 3) polys.push_back(std::move(current));
        current.clear();
        hasStart = false;
    }
};

static void cgPathApplier(void* info, const CGPathElement* el) {
    auto* c = reinterpret_cast<PathCollector*>(info);
    auto toV = [](CGPoint p) { return Vec2(p.x, p.y); };
    switch (el->type) {
        case kCGPathElementMoveToPoint: {
            if (!c->current.empty()) c->closeSubpath();
            Vec2 p = toV(el->points[0]);
            c->curPt = p; c->startPt = p; c->hasStart = true;
            c->addPt(p);
            break;
        }
        case kCGPathElementAddLineToPoint: {
            Vec2 p = toV(el->points[0]);
            c->addPt(p); c->curPt = p;
            break;
        }
        case kCGPathElementAddQuadCurveToPoint: {
            Vec2 p0 = c->curPt, p1 = toV(el->points[0]), p2 = toV(el->points[1]);
            for (int i = 1; i <= 10; ++i) {
                double t = (double)i / 10.0, u = 1.0 - t;
                c->addPt(p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t));
            }
            c->curPt = p2;
            break;
        }
        case kCGPathElementAddCurveToPoint: {
            Vec2 p0 = c->curPt, p1 = toV(el->points[0]), p2 = toV(el->points[1]), p3 = toV(el->points[2]);
            for (int i = 1; i <= 12; ++i) {
                double t = (double)i / 12.0, u = 1.0 - t;
                c->addPt(p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t));
            }
            c->curPt = p3;
            break;
        }
        case kCGPathElementCloseSubpath: {
            c->closeSubpath();
            break;
        }
    }
}

struct TextLayoutResult {
    std::vector<std::vector<Poly2D>> glyphPolys;
    double minX = 1e9, maxX = -1e9, minY = 1e9, maxY = -1e9;
};

static TextLayoutResult extractTextPolys(const std::string& text,
                                         const std::string& fontName,
                                         double fontSizeMm,
                                         double trackingMm = 0.0) {
    TextLayoutResult res;
    @autoreleasepool {
        double refPt = 100.0;
        double scale = fontSizeMm / refPt;
        NSString* nsText = [NSString stringWithUTF8String:text.c_str()];
        NSString* nsFont = [NSString stringWithUTF8String:fontName.c_str()];
        CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)nsFont, refPt, NULL);

        NSMutableDictionary* attrs = [NSMutableDictionary dictionary];
        attrs[(id)kCTFontAttributeName] = (__bridge id)font;
        if (std::abs(trackingMm) > 1e-6) {
            attrs[(id)kCTKernAttributeName] = @(trackingMm / scale);
        }
        NSAttributedString* attrStr = [[NSAttributedString alloc] initWithString:nsText attributes:attrs];
        CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attrStr);

        CFArrayRef runs = CTLineGetGlyphRuns(line);
        CFIndex runCount = CFArrayGetCount(runs);
        for (CFIndex r = 0; r < runCount; ++r) {
            CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, r);
            CFIndex gCount = CTRunGetGlyphCount(run);
            std::vector<CGGlyph> glyphs(gCount);
            std::vector<CGPoint> positions(gCount);
            CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs.data());
            CTRunGetPositions(run, CFRangeMake(0, 0), positions.data());
            NSDictionary* runAttrs = (__bridge NSDictionary*)CTRunGetAttributes(run);
            CTFontRef runFont = (__bridge CTFontRef)runAttrs[(id)kCTFontAttributeName];
            if (!runFont) runFont = font;

            for (CFIndex g = 0; g < gCount; ++g) {
                CGPathRef path = CTFontCreatePathForGlyph(runFont, glyphs[g], NULL);
                if (!path) continue;
                PathCollector pc;
                pc.scale = scale;
                pc.offset = Vec2(positions[g].x * scale, positions[g].y * scale);
                CGPathApply(path, &pc, cgPathApplier);
                if (!pc.current.empty()) pc.closeSubpath();
                CGPathRelease(path);

                if (!pc.polys.empty()) {
                    for (const auto& poly : pc.polys) {
                        for (const auto& pt : poly) {
                            res.minX = std::min(res.minX, pt.x);
                            res.maxX = std::max(res.maxX, pt.x);
                            res.minY = std::min(res.minY, pt.y);
                            res.maxY = std::max(res.maxY, pt.y);
                        }
                    }
                    res.glyphPolys.push_back(std::move(pc.polys));
                }
            }
        }
        CFRelease(line);
        CFRelease(font);
    }
    return res;
}

static double addCenteredTextToMesh(Mesh& out,
                                    const std::string& text,
                                    const std::string& fontName,
                                    double fontSizeMm,
                                    double trackingMm,
                                    double centerX,
                                    double centerY,
                                    double z0,
                                    double z1) {
    TextLayoutResult layout = extractTextPolys(text, fontName, fontSizeMm, trackingMm);
    if (layout.glyphPolys.empty()) return 0.0;
    double cx = 0.5 * (layout.minX + layout.maxX);
    double cy = 0.5 * (layout.minY + layout.maxY);
    Vec2 shift(centerX - cx, centerY - cy);
    for (auto& gPolys : layout.glyphPolys) {
        for (auto& p : gPolys) {
            for (auto& v : p) v = v + shift;
        }
        extrudePolygons2D(out, gPolys, z0, z1);
    }
    return (layout.maxX - layout.minX);
}

// ============================================================================
// 2D Rounded Rectangle & Decorative Ornament Generators
// ============================================================================

static Poly2D makeRoundedRect(double w, double h, double r, int cornerSegs = 12, Vec2 center = {0, 0}) {
    Poly2D p;
    double hw = 0.5 * w, hh = 0.5 * h;
    r = std::min(r, std::min(hw - 1e-4, hh - 1e-4));
    Vec2 centers[4] = {
        { hw - r,  hh - r},
        {-hw + r,  hh - r},
        {-hw + r, -hh + r},
        { hw - r, -hh + r}
    };
    double startAngles[4] = {0.0, 0.5 * PI, PI, 1.5 * PI};
    for (int c = 0; c < 4; ++c) {
        for (int i = 0; i <= cornerSegs; ++i) {
            double a = startAngles[c] + (0.5 * PI) * i / cornerSegs;
            p.push_back({center.x + centers[c].x + r * std::cos(a),
                         center.y + centers[c].y + r * std::sin(a)});
        }
    }
    return cleanPoly(p);
}

static Poly2D makeTaperedRule(double x0, double x1, double cy, double halfHMax, double halfHMin) {
    Poly2D p;
    int segs = 24;
    for (int i = 0; i <= segs; ++i) {
        double t = (double)i / segs;
        double x = x0 + (x1 - x0) * t;
        double env = std::sin(PI * t);
        double hh = halfHMin + (halfHMax - halfHMin) * std::pow(env, 0.7);
        p.push_back({x, cy - hh});
    }
    for (int i = segs; i >= 0; --i) {
        double t = (double)i / segs;
        double x = x0 + (x1 - x0) * t;
        double env = std::sin(PI * t);
        double hh = halfHMin + (halfHMax - halfHMin) * std::pow(env, 0.7);
        p.push_back({x, cy + hh});
    }
    return cleanPoly(p);
}

static Poly2D makeTinyDiamond(Vec2 c, double rx, double ry) {
    return {{c.x + rx, c.y}, {c.x, c.y + ry}, {c.x - rx, c.y}, {c.x, c.y - ry}};
}

// ============================================================================
// Commemorative Plaque Builder (Flat at Z=0..3.0 mm for razor-sharp FDM text!)
// ============================================================================

struct PlaqueParams {
    double width = 136.0;
    double height = 46.0;
    double cornerR = 3.2;
    double backThick = 2.0;
    double reliefH = 1.0;
};

static void buildCommemorativePlaque(const PlaqueParams& pp, Mesh& outBack, Mesh& outRelief) {
    outBack.name = "Commemorative_Plaque_Back";
    outRelief.name = "Commemorative_Plaque_Text_And_Frame";

    Poly2D baseLoop = makeRoundedRect(pp.width, pp.height, pp.cornerR, 14);
    int m = (int)baseLoop.size();
    auto insetRect = [&](double inset) {
        return makeRoundedRect(pp.width - 2 * inset, pp.height - 2 * inset, std::max(0.5, pp.cornerR - inset), 14);
    };
    Poly2D rings[4] = {insetRect(0.30), baseLoop, baseLoop, insetRect(0.25)};
    double zs[4] = {0.0, 0.35, pp.backThick - 0.25, pp.backThick};

    std::vector<std::vector<int>> ringIdx(4, std::vector<int>(m));
    for (int r = 0; r < 4; ++r) {
        for (int i = 0; i < m; ++i) {
            const Vec2& p = rings[r][i % rings[r].size()];
            ringIdx[r][i] = outBack.addVert({p.x, p.y, zs[r]});
        }
    }
    for (int r = 0; r < 3; ++r) {
        for (int i = 0; i < m; ++i) {
            int in = (i + 1) % m;
            outBack.addQuad(ringIdx[r][i], ringIdx[r][in], ringIdx[r + 1][in], ringIdx[r + 1][i]);
        }
    }
    int cBot = outBack.addVert({0, 0, zs[0]});
    int cTop = outBack.addVert({0, 0, zs[3]});
    for (int i = 0; i < m; ++i) {
        int in = (i + 1) % m;
        outBack.addTri(cBot, ringIdx[0][in], ringIdx[0][i]);
        outBack.addTri(cTop, ringIdx[3][i], ringIdx[3][in]);
    }

    double z0 = pp.backThick;
    double z1 = pp.backThick + pp.reliefH;

    // Crisp raised architectural perimeter border (1.1 mm wide)
    {
        Poly2D outerB = makeRoundedRect(pp.width - 3.6, pp.height - 3.6, 2.4, 12);
        Poly2D innerB = makeRoundedRect(pp.width - 5.8, pp.height - 5.8, 1.5, 12);
        std::reverse(innerB.begin(), innerB.end());
        extrudePolygons2D(outRelief, {outerB, innerB}, z0, z1);
    }

    // Corner diamond accents
    double dxC = 0.5 * (pp.width - 9.8);
    double dyC = 0.5 * (pp.height - 9.8);
    for (int sx : {-1, 1}) {
        for (int sy : {-1, 1}) {
            extrudePolygons2D(outRelief, {makeTinyDiamond({sx * dxC, sy * dyC}, 1.35, 1.35)}, z0, z1);
        }
    }

    // Refined Wedding Typography:
    //   Kevin Douglas Delong      (Georgia-Bold — crisp sturdy serifs >= 0.70 mm for 0.4 mm nozzle!)
    //            &                (Georgia-BoldItalic flanked by tapered calligraphic rules)
    //   Brittany Ann Delong       (Georgia-Bold)
    //        01/01/2027           (Baskerville-Bold — true full-height lining numerals!)
    addCenteredTextToMesh(outRelief, "Kevin Douglas Delong", "Georgia-Bold", 8.6, 0.25, 0.0, +12.8, z0, z1);
    addCenteredTextToMesh(outRelief, "&", "Georgia-BoldItalic", 6.6, 0.0, 0.0, +3.6, z0, z1);
    extrudePolygons2D(outRelief, {makeTaperedRule(-42.0, -7.2, +3.6, 0.58, 0.36)}, z0, z1);
    extrudePolygons2D(outRelief, {makeTaperedRule(+7.2, +42.0, +3.6, 0.58, 0.36)}, z0, z1);
    extrudePolygons2D(outRelief, {makeTinyDiamond({-44.8, +3.6}, 1.1, 1.1)}, z0, z1);
    extrudePolygons2D(outRelief, {makeTinyDiamond({+44.8, +3.6}, 1.1, 1.1)}, z0, z1);

    addCenteredTextToMesh(outRelief, "Brittany Ann Delong", "Georgia-Bold", 8.6, 0.25, 0.0, -5.4, z0, z1);

    // Date using Baskerville-Bold lining figures with generous breathing room to flanking rules!
    double dateW = addCenteredTextToMesh(outRelief, "01/01/2027", "Baskerville-Bold", 6.8, 1.10, 0.0, -14.8, z0, z1);
    double ruleStart = 0.5 * dateW + 3.8;
    double ruleEnd = 52.0;
    if (ruleEnd > ruleStart + 4.0) {
        extrudePolygons2D(outRelief, {makeTaperedRule(-ruleEnd, -ruleStart, -14.8, 0.52, 0.34)}, z0, z1);
        extrudePolygons2D(outRelief, {makeTaperedRule(+ruleStart, +ruleEnd, -14.8, 0.52, 0.34)}, z0, z1);
    }
}

// ============================================================================
// Sculpted Architectural Pedestal Base (100% Watertight, Zero Faceting!)
// ============================================================================

struct PedestalParams {
    double lecternHalfW = 73.5;
    double pocketW = 136.50;
    double pocketH = 46.50;
    double pocketCornerR = 3.45;
    double pocketDepth = 2.15;
};

struct PedestalResult {
    Mesh base;
    Mesh accentBand;
    Vec3 plaqueOrigin;
    Vec3 plaqueAxisX;
    Vec3 plaqueAxisY;
    Vec3 plaqueAxisZ;
};

static PedestalResult buildArchitecturalPedestal(const PedestalParams& p) {
    PedestalResult res;
    res.base.name = "Pedestal_Base";
    res.accentBand.name = "Pedestal_Accent_Band";

    const double zLectBot = 9.0;
    const double zLectTop = 34.5;
    const double lecternLen = 52.4;
    const double dz = zLectTop - zLectBot; // 25.5 mm
    const double dy = std::sqrt(lecternLen * lecternLen - dz * dz); // 45.77 mm

    const double yDeckFront = -6.0;
    const double yLecternFront = yDeckFront - dy;   // -51.77 mm
    const double yFootFront = yLecternFront - 3.2;  // -54.97 mm
    const double yBack = +46.0;
    const double halfW = 98.0;                      // 196 mm total width

    double yLectMid = 0.5 * (yLecternFront + yDeckFront);
    double zLectMid = 0.5 * (zLectBot + zLectTop);
    res.plaqueOrigin = {0.0, yLectMid, zLectMid};
    res.plaqueAxisX = {1.0, 0.0, 0.0};
    res.plaqueAxisY = Vec3(0.0, dy, dz).norm();
    res.plaqueAxisZ = Vec3(0.0, -dz, dy).norm();

    // High-resolution smooth perimeter so curved flanks have ZERO visible faceting!
    const int N_FRONT = 36;
    const int N_SHOULDER = 36;
    const int N_BACK = 96;
    const int N_ARC = 2 * N_SHOULDER + N_BACK; // 168
    const int N_LOOP = N_FRONT + N_ARC;        // 204

    // Improved smooth C1 planform where yMid is anchored cleanly to avoid flank skew!
    auto makePlinthLoop = [&](double yF, double yB, double hW, double flatHW, double yMid) -> std::vector<Vec2> {
        std::vector<Vec2> pts;
        pts.reserve(N_LOOP);
        double ryFront = std::max(4.0, yMid - yF);
        double ryBack = std::max(4.0, yB - yMid);

        // Straight front segment [0 .. N_FRONT-1]
        for (int i = 0; i < N_FRONT; ++i) {
            double t = (double)i / (double)N_FRONT;
            pts.push_back({-flatHW + (2.0 * flatHW) * t, yF});
        }
        // Right front quarter-ellipse (+flatHW, yF) -> (+hW, yMid)
        for (int i = 0; i < N_SHOULDER; ++i) {
            double t = (double)i / (double)N_SHOULDER;
            double ang = -0.5 * PI + 0.5 * PI * t;
            pts.push_back({flatHW + (hW - flatHW) * std::cos(ang), yMid + ryFront * std::sin(ang)});
        }
        // Smooth elliptical rear arch (+hW, yMid) -> (0, yB) -> (-hW, yMid)
        for (int i = 0; i < N_BACK; ++i) {
            double t = (double)i / (double)N_BACK;
            double ang = PI * t;
            double ca = std::cos(ang), sa = std::sin(ang);
            double sc = (ca >= 0 ? 1.0 : -1.0) * std::pow(std::abs(ca), 0.88);
            double ss = std::pow(std::abs(sa), 0.92);
            pts.push_back({hW * sc, yMid + ryBack * ss});
        }
        // Left front quarter-ellipse (-hW, yMid) -> (-flatHW, yF)
        for (int i = 0; i < N_SHOULDER; ++i) {
            double t = (double)i / (double)N_SHOULDER;
            double ang = PI + 0.5 * PI * t;
            pts.push_back({-flatHW + (hW - flatHW) * std::cos(ang), yMid + ryFront * std::sin(ang)});
        }
        return pts;
    };

    double fHW = p.lecternHalfW;
    // Lower rings 0..6 (exact 45-deg overhang-free accent groove!)
    struct RingSpec { double z, yF, yB, hW, yMid; };
    std::vector<RingSpec> lowerSpecs = {
        {0.0,       yFootFront + 0.8,  yBack - 0.8,  halfW - 0.8,  -12.0}, // 0: bottom chamfer
        {0.8,       yFootFront,        yBack,        halfW,        -12.0}, // 1: lower plinth
        {4.2,       yFootFront,        yBack,        halfW,        -12.0}, // 2: groove bottom outer
        {4.6,       yFootFront + 2.0,  yBack - 2.0,  halfW - 2.0,  -12.0}, // 3: groove bottom inner
        {6.6,       yFootFront + 2.0,  yBack - 2.0,  halfW - 2.0,  -12.0}, // 4: groove top inner
        {8.6,       yFootFront,        yBack,        halfW,        -12.0}, // 5: groove top outer (exact 45 deg!)
        {zLectBot,  yLecternFront,     yBack - 0.6,  halfW - 0.6,  -12.0}, // 6: base of upper crown & lectern bottom
    };

    // Upper crown: interpolate 10 smooth vertical rings from zLectBot (9.0) to zLectTop (34.5)
    // along the curved flanks & rear so the silhouette is silky-smooth with ZERO faceting,
    // while keeping the front segment [0..N_FRONT] strictly on the exact flat lectern plane!
    const int N_UPPER_SUB = 10;
    std::vector<RingSpec> allSpecs = lowerSpecs;
    for (int s = 1; s <= N_UPPER_SUB; ++s) {
        double u = (double)s / (double)N_UPPER_SUB;
        double z = zLectBot + (zLectTop - zLectBot) * u;
        double yF = yLecternFront + (yDeckFront - yLecternFront) * u; // EXACT linear plane for front lectern!
        // Smooth architectural curve on rear & width: gentle taper + soft top-edge shoulder rounding!
        double ease = u * u * (3.0 - 2.0 * u);
        double yB = (yBack - 0.6) - 4.8 * u - 1.2 * ease;
        double hW = (halfW - 0.6) - 5.2 * u - 1.4 * ease;
        // Anchor yMid smoothly forward-to-mid so quarter-ellipse shoulders stay broad and smooth!
        double yMid = -12.0 + 18.0 * u; // moves cleanly from -12 up to +6 (always >= yF + 12mm!)
        allSpecs.push_back({z, yF, yB, hW, yMid});
    }

    int nR = (int)allSpecs.size();
    int idxLectBot = 6;
    int idxLectTop = nR - 1;

    std::vector<std::vector<int>> rIdx(nR, std::vector<int>(N_LOOP));
    for (int r = 0; r < nR; ++r) {
        auto loop = makePlinthLoop(allSpecs[r].yF, allSpecs[r].yB, allSpecs[r].hW, fHW, allSpecs[r].yMid);
        for (int i = 0; i < N_LOOP; ++i) {
            rIdx[r][i] = res.base.addVert({loop[i].x, loop[i].y, allSpecs[r].z});
        }
    }

    // Stitch rings 0..idxLectBot completely around 360 deg
    for (int r = 0; r < idxLectBot; ++r) {
        for (int i = 0; i < N_LOOP; ++i) {
            int in = (i + 1) % N_LOOP;
            res.base.addQuad(rIdx[r][i], rIdx[r][in], rIdx[r + 1][in], rIdx[r + 1][i]);
        }
    }

    // Stitch upper rings idxLectBot..idxLectTop along flanks & rear ONLY (i = N_FRONT .. N_LOOP-1)
    for (int r = idxLectBot; r < idxLectTop; ++r) {
        for (int i = N_FRONT; i < N_LOOP; ++i) {
            int in = (i + 1) % N_LOOP;
            res.base.addQuad(rIdx[r][i], rIdx[r][in], rIdx[r + 1][in], rIdx[r + 1][i]);
        }
    }

    // Bottom cap (z = 0) & Top flat sculpture deck cap (z = zLectTop)
    {
        Poly2D botP, topP;
        for (int i = 0; i < N_LOOP; ++i) {
            Vec3 vb = res.base.verts[rIdx[0][i]];
            Vec3 vt = res.base.verts[rIdx[idxLectTop][i]];
            botP.push_back({vb.x, vb.y});
            topP.push_back({vt.x, vt.y});
        }
        for (const auto& t : earClipSimple(botP))
            res.base.addTri(rIdx[0][t[0]], rIdx[0][t[2]], rIdx[0][t[1]]);
        for (const auto& t : earClipSimple(topP))
            res.base.addTri(rIdx[idxLectTop][t[0]], rIdx[idxLectTop][t[1]], rIdx[idxLectTop][t[2]]);
    }

    // Exact Planar Lectern Face with Recessed Plaque Pocket!
    // Outer loop MUST match ALL vertices on all 4 edges of the front opening:
    //   Bottom edge: rIdx[idxLectBot][0 .. N_FRONT]
    //   Right edge:  rIdx[idxLectBot+1 .. idxLectTop][N_FRONT]
    //   Top edge:    rIdx[idxLectTop][N_FRONT-1 .. 0]
    //   Left edge:   rIdx[idxLectTop-1 .. idxLectBot+1][0]
    {
        auto toWorld = [&](double u, double v, double w) -> Vec3 {
            return res.plaqueOrigin + res.plaqueAxisX * u + res.plaqueAxisY * v + res.plaqueAxisZ * w;
        };

        Poly2D outer2D;
        std::vector<int> outerVertIDs;
        auto pushOuterVert = [&](int vid) {
            Vec3 d = res.base.verts[vid] - res.plaqueOrigin;
            outer2D.push_back({d.dot(res.plaqueAxisX), d.dot(res.plaqueAxisY)});
            outerVertIDs.push_back(vid);
        };
        for (int i = 0; i <= N_FRONT; ++i) pushOuterVert(rIdx[idxLectBot][i]);
        int rightMidOuterIdx = -1;
        for (int r = idxLectBot + 1; r <= idxLectTop; ++r) {
            if (r == idxLectBot + N_UPPER_SUB / 2) rightMidOuterIdx = (int)outerVertIDs.size();
            pushOuterVert(rIdx[r][N_FRONT]);
        }
        for (int i = N_FRONT - 1; i >= 0; --i) pushOuterVert(rIdx[idxLectTop][i]);
        for (int r = idxLectTop - 1; r > idxLectBot; --r) pushOuterVert(rIdx[r][0]);

        // Inner pocket opening (CCW in lectern (u,v) plane)
        Poly2D pocketCCW = makeRoundedRect(p.pocketW, p.pocketH, p.pocketCornerR, 14);
        int pm = (int)pocketCCW.size();
        std::vector<int> pocketRimIDs(pm), pocketFloorIDs(pm);
        for (int i = 0; i < pm; ++i) {
            pocketRimIDs[i] = res.base.addVert(toWorld(pocketCCW[i].x, pocketCCW[i].y, 0.0));
            pocketFloorIDs[i] = res.base.addVert(toWorld(pocketCCW[i].x, pocketCCW[i].y, -p.pocketDepth));
        }

        // Pocket floor cap (normal points +w outward!)
        for (const auto& t : earClipSimple(pocketCCW)) {
            res.base.addTri(pocketFloorIDs[t[0]], pocketFloorIDs[t[1]], pocketFloorIDs[t[2]]);
        }

        // Pocket side walls (FIXED WINDING! Normal points inward into pocket cavity so every shared rim edge is opposite!)
        // On the bezel face, the hole boundary traverses pocketCW (i.e. pocketRimIDs[in] -> pocketRimIDs[i]).
        // Therefore the pocket side wall MUST traverse pocketRimIDs[i] -> pocketRimIDs[in] on the rim edge!
        // Wait: (rim[i], rim[in], floor[in], floor[i]):
        //   (rim[in] - rim[i]) is +CCW tangent along pocket rim;
        //   (floor[i] - rim[i]) is -w (into pocket);
        //   Cross(+CCW, -w) points INWARD toward pocket center! EXACTLY RIGHT!
        for (int i = 0; i < pm; ++i) {
            int in = (i + 1) % pm;
            res.base.addQuad(pocketRimIDs[i], pocketRimIDs[in], pocketFloorIDs[in], pocketFloorIDs[i]);
        }

        // Front bezel face = outer2D (CCW) minus pocketCW (CW)
        Poly2D pocketCW = pocketCCW;
        std::vector<int> pocketCWIDs = pocketRimIDs;
        std::reverse(pocketCW.begin(), pocketCW.end());
        std::reverse(pocketCWIDs.begin(), pocketCWIDs.end());

        int mIdx = 0;
        for (int i = 1; i < pm; ++i) {
            if (pocketCW[i].x > pocketCW[mIdx].x) mIdx = i;
        }
        // Pick the right-edge outer vertex closest in Y to pocketCW[mIdx] for a clean horizontal bridge!
        int bridgeOuterIdx = rightMidOuterIdx;
        double bestDy = 1e18;
        for (int i = N_FRONT; i <= N_FRONT + N_UPPER_SUB; ++i) {
            double d = std::abs(outer2D[i].y - pocketCW[mIdx].y);
            if (d < bestDy) { bestDy = d; bridgeOuterIdx = i; }
        }

        Poly2D merged2D;
        std::vector<int> mergedIDs;
        for (int i = 0; i <= bridgeOuterIdx; ++i) {
            merged2D.push_back(outer2D[i]);
            mergedIDs.push_back(outerVertIDs[i]);
        }
        for (int i = 0; i < pm; ++i) {
            int k = (mIdx + i) % pm;
            merged2D.push_back(pocketCW[k]);
            mergedIDs.push_back(pocketCWIDs[k]);
        }
        merged2D.push_back(pocketCW[mIdx]);
        mergedIDs.push_back(pocketCWIDs[mIdx]);
        for (int i = bridgeOuterIdx; i < (int)outer2D.size(); ++i) {
            merged2D.push_back(outer2D[i]);
            mergedIDs.push_back(outerVertIDs[i]);
        }

        for (const auto& t : earClipSimple(merged2D)) {
            res.base.addTri(mergedIDs[t[0]], mergedIDs[t[1]], mergedIDs[t[2]]);
        }
    }

    // Matching 360-degree Silk Gold Accent Band inside the Shadow-Line Groove
    {
        auto loopIn  = makePlinthLoop(yFootFront + 2.0,  yBack - 2.0,  halfW - 2.0,  fHW, -12.0);
        auto loopOut = makePlinthLoop(yFootFront + 0.35, yBack - 0.35, halfW - 0.35, fHW, -12.0);
        std::vector<std::array<int, 4>> bandIdx(N_LOOP);
        for (int i = 0; i < N_LOOP; ++i) {
            bandIdx[i][0] = res.accentBand.addVert({loopIn[i].x,  loopIn[i].y,  4.6});
            bandIdx[i][1] = res.accentBand.addVert({loopOut[i].x, loopOut[i].y, 4.4});
            bandIdx[i][2] = res.accentBand.addVert({loopOut[i].x, loopOut[i].y, 6.8});
            bandIdx[i][3] = res.accentBand.addVert({loopIn[i].x,  loopIn[i].y,  6.6});
        }
        for (int i = 0; i < N_LOOP; ++i) {
            int in = (i + 1) % N_LOOP;
            for (int e = 0; e < 4; ++e) {
                int en = (e + 1) % 4;
                res.accentBand.addQuad(bandIdx[i][e], bandIdx[in][e], bandIdx[in][en], bandIdx[i][en]);
            }
        }
    }

    return res;
}

// ============================================================================
// Twin Intertwined Romantic Abstract Heart-Embrace Ribbons ("Eternal Embrace")
// ============================================================================

struct RibbonSample {
    Vec3 pos;
    double halfW;
    double halfT;
    double rollDeg;
};

static Vec3 catmullRom(const Vec3& p0, const Vec3& p1, const Vec3& p2, const Vec3& p3, double t) {
    double t2 = t * t, t3 = t2 * t;
    return (p1 * 2.0 +
            (p2 - p0) * t +
            (p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * t2 +
            (-p0 + p1 * 3.0 - p2 * 3.0 + p3) * t3) * 0.5;
}

static double catmullRom1D(double p0, double p1, double p2, double p3, double t) {
    double t2 = t * t, t3 = t2 * t;
    return 0.5 * (2.0 * p1 +
                  (p2 - p0) * t +
                  (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
                  (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3);
}

static std::vector<RibbonSample> sampleSpline(const std::vector<RibbonSample>& ctrl, int totalSamples) {
    int n = (int)ctrl.size();
    int fineN = totalSamples * 6;
    std::vector<RibbonSample> fine;
    fine.reserve(fineN + 1);
    for (int i = 0; i <= fineN; ++i) {
        double u = (double)i / fineN * (n - 1);
        int seg = std::min((int)std::floor(u), n - 2);
        double lt = u - seg;
        int i0 = std::max(0, seg - 1), i1 = seg, i2 = seg + 1, i3 = std::min(n - 1, seg + 2);
        RibbonSample s;
        s.pos = catmullRom(ctrl[i0].pos, ctrl[i1].pos, ctrl[i2].pos, ctrl[i3].pos, lt);
        s.halfW = catmullRom1D(ctrl[i0].halfW, ctrl[i1].halfW, ctrl[i2].halfW, ctrl[i3].halfW, lt);
        s.halfT = catmullRom1D(ctrl[i0].halfT, ctrl[i1].halfT, ctrl[i2].halfT, ctrl[i3].halfT, lt);
        s.rollDeg = catmullRom1D(ctrl[i0].rollDeg, ctrl[i1].rollDeg, ctrl[i2].rollDeg, ctrl[i3].rollDeg, lt);
        fine.push_back(s);
    }

    std::vector<double> arc(fine.size(), 0.0);
    for (size_t i = 1; i < fine.size(); ++i) arc[i] = arc[i - 1] + (fine[i].pos - fine[i - 1].pos).len();
    double totalLen = arc.back();

    std::vector<RibbonSample> out;
    out.reserve(totalSamples + 1);
    size_t cur = 0;
    for (int i = 0; i <= totalSamples; ++i) {
        double target = totalLen * i / totalSamples;
        while (cur + 1 < fine.size() && arc[cur + 1] < target) cur++;
        if (cur + 1 >= fine.size()) {
            out.push_back(fine.back());
        } else {
            double denom = std::max(1e-12, arc[cur + 1] - arc[cur]);
            double a = (target - arc[cur]) / denom;
            RibbonSample s;
            s.pos = fine[cur].pos * (1.0 - a) + fine[cur + 1].pos * a;
            s.halfW = fine[cur].halfW * (1.0 - a) + fine[cur + 1].halfW * a;
            s.halfT = fine[cur].halfT * (1.0 - a) + fine[cur + 1].halfT * a;
            s.rollDeg = fine[cur].rollDeg * (1.0 - a) + fine[cur + 1].rollDeg * a;
            out.push_back(s);
        }
    }
    return out;
}

static Mesh buildSculptedRibbon(const std::string& name,
                                const std::vector<RibbonSample>& ctrl,
                                double zBase,
                                int nSlices = 220,
                                int nRadial = 56) {
    Mesh m;
    m.name = name;
    auto samples = sampleSpline(ctrl, nSlices);
    int N = (int)samples.size();

    std::vector<Vec3> T(N);
    for (int i = 0; i < N; ++i) {
        if (i == 0) T[i] = (samples[1].pos - samples[0].pos).norm();
        else if (i == N - 1) T[i] = (samples[N - 1].pos - samples[N - 2].pos).norm();
        else T[i] = (samples[i + 1].pos - samples[i - 1].pos).norm();
    }

    std::vector<Vec3> U(N), V(N);
    Vec3 seedV(0.0, 1.0, 0.0);
    U[0] = seedV.cross(T[0]).norm();
    V[0] = T[0].cross(U[0]).norm();
    for (int i = 1; i < N; ++i) {
        Vec3 axis = T[i - 1].cross(T[i]);
        double sinA = axis.len();
        double cosA = std::clamp(T[i - 1].dot(T[i]), -1.0, 1.0);
        if (sinA < 1e-10) {
            U[i] = U[i - 1];
        } else {
            Vec3 k = axis / sinA;
            double ang = std::atan2(sinA, cosA);
            U[i] = U[i - 1] * std::cos(ang) + k.cross(U[i - 1]) * std::sin(ang) +
                   k * (k.dot(U[i - 1]) * (1.0 - std::cos(ang)));
            U[i] = (U[i] - T[i] * U[i].dot(T[i])).norm();
        }
        V[i] = T[i].cross(U[i]).norm();
    }

    // Sculpted ribbon blade cross-section: wide graceful calligraphic ribbon with subtle faceted central ridge!
    auto evalProfile = [&](double theta, double hw, double ht) -> Vec2 {
        double c = std::cos(theta), s = std::sin(theta);
        // Slightly sharper sculptural crest ridge along centerline, smooth generous rounded edges (>= 1.8 mm)
        double sc = (c >= 0 ? 1.0 : -1.0) * std::pow(std::abs(c), 0.78);
        double ss = (s >= 0 ? 1.0 : -1.0) * std::pow(std::abs(s), 1.24);
        return {hw * sc, ht * ss};
    };

    std::vector<std::vector<int>> rings(N, std::vector<int>(nRadial));
    for (int i = 0; i < N; ++i) {
        double tNorm = (double)i / (double)(N - 1);
        double roll = samples[i].rollDeg * PI / 180.0;
        Vec3 uDir = U[i] * std::cos(roll) + V[i] * std::sin(roll);
        Vec3 vDir = -U[i] * std::sin(roll) + V[i] * std::cos(roll);

        // Organic flared sculptural foot seating smoothly onto pedestal deck
        double flare = 1.0;
        if (tNorm < 0.08) {
            double f = 1.0 - tNorm / 0.08;
            flare = 1.0 + 0.36 * f * f;
        }
        double flatBlend = (tNorm < 0.055) ? (1.0 - tNorm / 0.055) : 0.0;
        flatBlend = flatBlend * flatBlend * (3.0 - 2.0 * flatBlend);

        for (int j = 0; j < nRadial; ++j) {
            double theta = 2.0 * PI * j / nRadial;
            Vec2 prof = evalProfile(theta, samples[i].halfW * flare, samples[i].halfT * flare);
            Vec3 p3d = samples[i].pos + uDir * prof.x + vDir * prof.y;
            if (flatBlend > 0.0) {
                double targetZ = (i == 0) ? zBase : std::max(zBase, samples[i].pos.z);
                p3d.z = p3d.z * (1.0 - flatBlend) + targetZ * flatBlend;
            }
            if (p3d.z < zBase) p3d.z = zBase;
            rings[i][j] = m.addVert(p3d);
        }
    }

    for (int i = 0; i < N - 1; ++i) {
        for (int j = 0; j < nRadial; ++j) {
            int jn = (j + 1) % nRadial;
            m.addQuad(rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]);
        }
    }

    // Flat bottom cap at zBase
    {
        Vec3 cBot{0, 0, 0};
        for (int j = 0; j < nRadial; ++j) cBot = cBot + m.verts[rings[0][j]];
        cBot = cBot / (double)nRadial;
        cBot.z = zBase;
        int cIdx = m.addVert(cBot);
        for (int j = 0; j < nRadial; ++j) {
            int jn = (j + 1) % nRadial;
            m.addTri(cIdx, rings[0][jn], rings[0][j]);
        }
    }

    // Smooth ellipsoidal sculptural apex finial dome
    {
        int last = N - 1;
        double roll = samples[last].rollDeg * PI / 180.0;
        Vec3 uDir = U[last] * std::cos(roll) + V[last] * std::sin(roll);
        Vec3 vDir = -U[last] * std::sin(roll) + V[last] * std::cos(roll);
        Vec3 tDir = T[last];
        double domeLen = std::max(samples[last].halfW, samples[last].halfT) * 1.45;

        const int DOME_RINGS = 8;
        std::vector<int> prevRing = rings[last];
        for (int d = 1; d < DOME_RINGS; ++d) {
            double phi = (0.5 * PI) * d / DOME_RINGS;
            double rScale = std::cos(phi);
            double advance = domeLen * std::sin(phi);
            std::vector<int> curRing(nRadial);
            for (int j = 0; j < nRadial; ++j) {
                double theta = 2.0 * PI * j / nRadial;
                Vec2 prof = evalProfile(theta, samples[last].halfW * rScale, samples[last].halfT * rScale);
                Vec3 pt = samples[last].pos + tDir * advance + uDir * prof.x + vDir * prof.y;
                curRing[j] = m.addVert(pt);
            }
            for (int j = 0; j < nRadial; ++j) {
                int jn = (j + 1) % nRadial;
                m.addQuad(prevRing[j], prevRing[jn], curRing[jn], curRing[j]);
            }
            prevRing = std::move(curRing);
        }
        int tipIdx = m.addVert(samples[last].pos + tDir * domeLen);
        for (int j = 0; j < nRadial; ++j) {
            int jn = (j + 1) % nRadial;
            m.addTri(prevRing[j], prevRing[jn], tipIdx);
        }
    }

    return m;
}

// ============================================================================
// BVH-Accelerated Physically-Based Studio Raytracer
// ============================================================================

struct Material {
    Vec3 albedo;
    double roughness;
    double metallic;
};

struct RenderTri {
    Vec3 a, b, c;
    Vec3 na, nb, nc;
    Vec3 faceN;
    Vec3 bmin, bmax, cent;
    int matId;
};

struct BVHNode {
    Vec3 bmin{1e18, 1e18, 1e18}, bmax{-1e18, -1e18, -1e18};
    int left = -1, right = -1;
    int start = 0, count = 0;
};

struct StudioScene {
    std::vector<Material> mats;
    std::vector<RenderTri> tris;
    std::vector<BVHNode> nodes;
    double floorZ = 0.0;
    bool drawBuildPlate = false;

    void addMesh(const Mesh& m, int matId, bool smoothNormals = true) {
        std::vector<Vec3> vNorm(m.verts.size(), {0, 0, 0});
        for (const auto& t : m.tris) {
            Vec3 fn = (m.verts[t.b] - m.verts[t.a]).cross(m.verts[t.c] - m.verts[t.a]);
            vNorm[t.a] = vNorm[t.a] + fn;
            vNorm[t.b] = vNorm[t.b] + fn;
            vNorm[t.c] = vNorm[t.c] + fn;
        }
        for (auto& n : vNorm) n = n.norm();

        for (const auto& t : m.tris) {
            RenderTri rt;
            rt.a = m.verts[t.a]; rt.b = m.verts[t.b]; rt.c = m.verts[t.c];
            rt.faceN = (rt.b - rt.a).cross(rt.c - rt.a).norm();
            if (smoothNormals) {
                auto pickN = [&](const Vec3& vn) { return (vn.dot(rt.faceN) > 0.78) ? vn : rt.faceN; };
                rt.na = pickN(vNorm[t.a]); rt.nb = pickN(vNorm[t.b]); rt.nc = pickN(vNorm[t.c]);
            } else {
                rt.na = rt.nb = rt.nc = rt.faceN;
            }
            rt.bmin = {std::min({rt.a.x, rt.b.x, rt.c.x}),
                       std::min({rt.a.y, rt.b.y, rt.c.y}),
                       std::min({rt.a.z, rt.b.z, rt.c.z})};
            rt.bmax = {std::max({rt.a.x, rt.b.x, rt.c.x}),
                       std::max({rt.a.y, rt.b.y, rt.c.y}),
                       std::max({rt.a.z, rt.b.z, rt.c.z})};
            rt.cent = (rt.a + rt.b + rt.c) / 3.0;
            rt.matId = matId;
            tris.push_back(rt);
        }
    }

    int buildBVHRec(int start, int count) {
        int nodeId = (int)nodes.size();
        nodes.push_back({});
        Vec3 bmin{1e18, 1e18, 1e18}, bmax{-1e18, -1e18, -1e18};
        for (int i = start; i < start + count; ++i) {
            bmin.x = std::min(bmin.x, tris[i].bmin.x);
            bmin.y = std::min(bmin.y, tris[i].bmin.y);
            bmin.z = std::min(bmin.z, tris[i].bmin.z);
            bmax.x = std::max(bmax.x, tris[i].bmax.x);
            bmax.y = std::max(bmax.y, tris[i].bmax.y);
            bmax.z = std::max(bmax.z, tris[i].bmax.z);
        }
        nodes[nodeId].bmin = bmin;
        nodes[nodeId].bmax = bmax;
        if (count <= 6) {
            nodes[nodeId].start = start;
            nodes[nodeId].count = count;
            return nodeId;
        }
        Vec3 ext = bmax - bmin;
        int axis = (ext.x >= ext.y && ext.x >= ext.z) ? 0 : ((ext.y >= ext.z) ? 1 : 2);
        int mid = start + count / 2;
        std::nth_element(tris.begin() + start, tris.begin() + mid, tris.begin() + start + count,
                         [axis](const RenderTri& l, const RenderTri& r) {
                             if (axis == 0) return l.cent.x < r.cent.x;
                             if (axis == 1) return l.cent.y < r.cent.y;
                             return l.cent.z < r.cent.z;
                         });
        int left = buildBVHRec(start, mid - start);
        int right = buildBVHRec(mid, start + count - mid);
        nodes[nodeId].left = left;
        nodes[nodeId].right = right;
        return nodeId;
    }

    void buildBVH() {
        nodes.clear();
        nodes.reserve(tris.size() * 2);
        if (!tris.empty()) buildBVHRec(0, (int)tris.size());
    }

    static bool intersectAABB(const Vec3& o, const Vec3& invD, const Vec3& bmin, const Vec3& bmax, double tMax) {
        double tx1 = (bmin.x - o.x) * invD.x, tx2 = (bmax.x - o.x) * invD.x;
        double tmin = std::min(tx1, tx2), tmax = std::max(tx1, tx2);
        double ty1 = (bmin.y - o.y) * invD.y, ty2 = (bmax.y - o.y) * invD.y;
        tmin = std::max(tmin, std::min(ty1, ty2));
        tmax = std::min(tmax, std::max(ty1, ty2));
        double tz1 = (bmin.z - o.z) * invD.z, tz2 = (bmax.z - o.z) * invD.z;
        tmin = std::max(tmin, std::min(tz1, tz2));
        tmax = std::min(tmax, std::max(tz1, tz2));
        return tmax >= std::max(0.0, tmin) && tmin < tMax;
    }

    struct Hit {
        double t = 1e18;
        Vec3 pos, normal;
        int matId = -1;
        bool isFloor = false;
    };

    bool intersectBVH(const Vec3& o, const Vec3& d, Hit& hit, bool anyHit = false) const {
        if (nodes.empty()) return false;
        Vec3 invD{1.0 / (std::abs(d.x) > 1e-12 ? d.x : 1e-12),
                  1.0 / (std::abs(d.y) > 1e-12 ? d.y : 1e-12),
                  1.0 / (std::abs(d.z) > 1e-12 ? d.z : 1e-12)};
        int stack[64];
        int sp = 0;
        stack[sp++] = 0;
        bool found = false;
        while (sp > 0) {
            const BVHNode& nd = nodes[stack[--sp]];
            if (!intersectAABB(o, invD, nd.bmin, nd.bmax, hit.t)) continue;
            if (nd.count > 0) {
                for (int i = nd.start; i < nd.start + nd.count; ++i) {
                    const RenderTri& tr = tris[i];
                    Vec3 e1 = tr.b - tr.a, e2 = tr.c - tr.a;
                    Vec3 pvec = d.cross(e2);
                    double det = e1.dot(pvec);
                    if (std::abs(det) < 1e-12) continue;
                    double invDet = 1.0 / det;
                    Vec3 tvec = o - tr.a;
                    double u = tvec.dot(pvec) * invDet;
                    if (u < 0.0 || u > 1.0) continue;
                    Vec3 qvec = tvec.cross(e1);
                    double v = d.dot(qvec) * invDet;
                    if (v < 0.0 || u + v > 1.0) continue;
                    double t = e2.dot(qvec) * invDet;
                    if (t > 1e-4 && t < hit.t) {
                        hit.t = t;
                        hit.pos = o + d * t;
                        double w = 1.0 - u - v;
                        Vec3 n = (tr.na * w + tr.nb * u + tr.nc * v).norm();
                        if (n.dot(d) > 0) n = -n;
                        hit.normal = n;
                        hit.matId = tr.matId;
                        hit.isFloor = false;
                        found = true;
                        if (anyHit) return true;
                    }
                }
            } else {
                if (nd.left >= 0) stack[sp++] = nd.left;
                if (nd.right >= 0) stack[sp++] = nd.right;
            }
        }
        return found;
    }

    Vec3 shade(const Vec3& o, const Vec3& d) const {
        Hit hit;
        intersectBVH(o, d, hit, false);

        if (d.z < -1e-6) {
            double tf = (floorZ - o.z) / d.z;
            if (tf > 1e-4 && tf < hit.t) {
                hit.t = tf;
                hit.pos = o + d * tf;
                hit.normal = {0, 0, 1};
                hit.isFloor = true;
            }
        }

        if (hit.t > 1e17) {
            double g = std::clamp(0.5 * (d.z + 0.45), 0.0, 1.0);
            return Vec3(0.92, 0.91, 0.89) * (1.0 - g) + Vec3(0.79, 0.81, 0.85) * g;
        }

        Vec3 baseColor;
        double rough = 0.35, metal = 0.0;
        if (hit.isFloor) {
            if (drawBuildPlate) {
                bool onPlate = (std::abs(hit.pos.x) <= 128.0 && std::abs(hit.pos.y) <= 128.0);
                if (onPlate) {
                    bool border = (std::abs(hit.pos.x) > 125.0 || std::abs(hit.pos.y) > 125.0);
                    double gx = std::abs(std::fmod(hit.pos.x + 256.0 + 0.5, 20.0) - 0.5);
                    double gy = std::abs(std::fmod(hit.pos.y + 256.0 + 0.5, 20.0) - 0.5);
                    bool grid = (gx < 0.45 || gy < 0.45);
                    if (border) baseColor = {0.78, 0.62, 0.25};
                    else if (grid) baseColor = {0.26, 0.28, 0.31};
                    else baseColor = {0.17, 0.18, 0.20};
                    rough = 0.58;
                } else {
                    baseColor = {0.86, 0.86, 0.87};
                    rough = 0.85;
                }
            } else {
                double dist = std::hypot(hit.pos.x, hit.pos.y);
                double fade = std::exp(-dist * dist / (420.0 * 420.0));
                baseColor = Vec3(0.91, 0.90, 0.88) * fade + Vec3(0.84, 0.84, 0.85) * (1.0 - fade);
                rough = 0.72;
            }
        } else {
            const Material& mat = mats[hit.matId];
            baseColor = mat.albedo;
            rough = mat.roughness;
            metal = mat.metallic;
        }

        struct Light { Vec3 dir; Vec3 color; double intensity; };
        Light lights[3] = {
            {Vec3( 0.55, -0.68, 0.72).norm(), Vec3(1.00, 0.97, 0.92), 1.32},
            {Vec3(-0.72, -0.45, 0.52).norm(), Vec3(0.86, 0.91, 1.00), 0.50},
            {Vec3(-0.20,  0.85, 0.58).norm(), Vec3(1.00, 0.95, 0.88), 0.52}
        };

        Vec3 V = -d;
        Vec3 N = hit.normal;
        Vec3 col = baseColor * 0.20;

        double ao = 0.0;
        {
            Vec3 up = (std::abs(N.z) < 0.9) ? Vec3(0, 0, 1) : Vec3(1, 0, 0);
            Vec3 tx = up.cross(N).norm();
            Vec3 ty = N.cross(tx);
            Vec3 aoDirs[5] = {
                N, (N * 1.2 + tx).norm(), (N * 1.2 - tx).norm(),
                (N * 1.2 + ty).norm(), (N * 1.2 - ty).norm()
            };
            for (const auto& ad : aoDirs) {
                Hit sh; sh.t = 22.0;
                if (!intersectBVH(hit.pos + N * 0.08, ad, sh, true)) ao += 0.2;
            }
        }
        col = col * (0.45 + 0.55 * ao);

        for (int li = 0; li < 3; ++li) {
            Vec3 L = lights[li].dir;
            double ndl = std::max(0.0, N.dot(L));
            if (ndl <= 0.0) continue;

            double vis = 1.0;
            if (li == 0) { Hit sh; if (intersectBVH(hit.pos + N * 0.08, L, sh, true)) vis = 0.28; }
            else if (li == 1) { Hit sh; if (intersectBVH(hit.pos + N * 0.08, L, sh, true)) vis = 0.55; }

            Vec3 H = (L + V).norm();
            double ndh = std::max(0.0, N.dot(H));
            double shininess = std::clamp(2.0 / (rough * rough * rough * rough + 1e-4) - 2.0, 8.0, 260.0);
            double spec = std::pow(ndh, shininess) * (0.14 + 0.86 * metal) * (1.0 - 0.55 * rough);

            Vec3 diffColor = baseColor * (1.0 - 0.65 * metal);
            Vec3 specColor = Vec3(1, 1, 1) * (1.0 - metal) + baseColor * metal;
            Vec3 contrib = (diffColor * (ndl / PI) * 2.4 + specColor * spec) * lights[li].intensity;
            col = col + Vec3(contrib.x * lights[li].color.x,
                             contrib.y * lights[li].color.y,
                             contrib.z * lights[li].color.z) * vis;
        }

        if (metal > 0.2 && !hit.isFloor) {
            Vec3 R = (d - N * (2.0 * d.dot(N))).norm();
            double env = std::clamp(0.45 + 0.55 * R.z, 0.0, 1.0);
            double band = std::pow(std::max(0.0, std::sin(R.x * 3.0 + R.z * 2.5)), 4.0);
            Vec3 envCol = Vec3(1.0, 0.94, 0.80) * (0.28 * env + 0.38 * band);
            col = col + Vec3(envCol.x * baseColor.x, envCol.y * baseColor.y, envCol.z * baseColor.z) * metal;
        }

        auto tone = [](double x) {
            x = std::max(0.0, x);
            double y = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14);
            return std::pow(std::clamp(y, 0.0, 1.0), 1.0 / 2.2);
        };
        return {tone(col.x), tone(col.y), tone(col.z)};
    }

    void renderPNG(const std::string& path, int W, int H, Vec3 camPos, Vec3 lookAt, double fovDeg, Vec3 upHint = {0, 0, 1}) const {
        Vec3 fwd = (lookAt - camPos).norm();
        Vec3 right = fwd.cross(upHint).norm();
        Vec3 up = right.cross(fwd).norm();
        double halfH = std::tan(fovDeg * 0.5 * PI / 180.0);
        double halfW = halfH * (double)W / (double)H;

        std::vector<uint8_t> rgba(W * H * 4);
        std::atomic<int> nextRow{0};
        unsigned nThreads = std::max(2u, std::thread::hardware_concurrency());
        std::vector<std::thread> threads;

        for (unsigned t = 0; t < nThreads; ++t) {
            threads.emplace_back([&]() {
                while (true) {
                    int y = nextRow.fetch_add(1);
                    if (y >= H) break;
                    for (int x = 0; x < W; ++x) {
                        Vec3 sum{0, 0, 0};
                        for (int sy = 0; sy < 2; ++sy) {
                            for (int sx = 0; sx < 2; ++sx) {
                                double u = ((x + 0.25 + 0.5 * sx) / (double)W) * 2.0 - 1.0;
                                double v = 1.0 - ((y + 0.25 + 0.5 * sy) / (double)H) * 2.0;
                                Vec3 dir = (fwd + right * (u * halfW) + up * (v * halfH)).norm();
                                sum = sum + shade(camPos, dir);
                            }
                        }
                        Vec3 c = sum * 0.25;
                        int idx = (y * W + x) * 4;
                        rgba[idx + 0] = (uint8_t)std::clamp(c.x * 255.0, 0.0, 255.0);
                        rgba[idx + 1] = (uint8_t)std::clamp(c.y * 255.0, 0.0, 255.0);
                        rgba[idx + 2] = (uint8_t)std::clamp(c.z * 255.0, 0.0, 255.0);
                        rgba[idx + 3] = 255;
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
            CGImageDestinationAddImage(dest, img, NULL);
            CGImageDestinationFinalize(dest);
            CFRelease(dest);
            CGImageRelease(img);
            CGContextRelease(ctx);
            CGColorSpaceRelease(cs);
        }
    }
};

static double minVertexDistance(const Mesh& a, const Mesh& b) {
    double best2 = 1e18;
    int stepA = std::max(1, (int)a.verts.size() / 4000);
    int stepB = std::max(1, (int)b.verts.size() / 4000);
    for (size_t i = 0; i < a.verts.size(); i += stepA) {
        const Vec3& pa = a.verts[i];
        for (size_t j = 0; j < b.verts.size(); j += stepB) {
            double d2 = (pa - b.verts[j]).len2();
            if (d2 < best2) best2 = d2;
        }
    }
    return std::sqrt(best2);
}

int main(int argc, char** argv) {
    std::string outDir = (argc > 1) ? argv[1] : "/tmp/delong_out";
    std::string stlDir = outDir + "/STL";
    std::string prevDir = outDir + "/Previews";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:stlDir.c_str()]
                              withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:prevDir.c_str()]
                              withIntermediateDirectories:YES attributes:nil error:nil];

    // 1. Sculpted Architectural Pedestal + Silk Gold Accent Band
    PedestalParams pedP;
    PedestalResult ped = buildArchitecturalPedestal(pedP);
    ped.base = weldVertices(ped.base);
    ped.accentBand = weldVertices(ped.accentBand);

    // 2. Flat-Printable Commemorative Plaque (Kevin Douglas Delong & Brittany Ann Delong, 01/01/2027)
    PlaqueParams plqP;
    Mesh plaqueBackFlat, plaqueReliefFlat;
    buildCommemorativePlaque(plqP, plaqueBackFlat, plaqueReliefFlat);
    plaqueBackFlat = weldVertices(plaqueBackFlat);
    plaqueReliefFlat = weldVertices(plaqueReliefFlat);

    // 3. Twin Intertwined Romantic Abstract Heart-Embrace Ribbons ("Eternal Embrace")
    // Key sculptural refinements in v2:
    //   - High-shouldered romantic heart silhouette (widest bulge at ~63% of sculpture height!)
    //   - Wider calligraphic silk-like sculptural ribbon blades (up to 25 mm wide x 9 mm thick) with dramatic twist!
    //   - Graceful inner-curving heart-cleft embrace at the upper crossing + poised ascending twin flames!
    //   - Monotonically rising Z everywhere with controlled overhang <= ~46-48 deg -> 100% SUPPORT-FREE!
    const double zDeck = 34.5;
    const double yC = +17.0;

    // Ribbon A (Kevin — Pearl Ivory, taller sweeping protective arc on left)
    std::vector<RibbonSample> ctrlKevin = {
        {{ +13.5, yC -  5.5, zDeck       }, 10.5, 5.5,  -8.0},
        {{  +6.0, yC -  7.5, zDeck + 14.0},  9.4, 5.0, -18.0},
        {{  -8.5, yC -  8.0, zDeck + 32.0},  9.6, 4.9, -28.0}, // tight romantic V-waist crossing (front)
        {{ -34.0, yC -  5.2, zDeck + 60.0}, 11.4, 4.9, -22.0}, // graceful sweeping lower heart flank
        {{ -58.5, yC -  0.5, zDeck + 94.0}, 12.8, 4.9,  -6.0}, // high lush heart shoulder (widest at ~63% height!)
        {{ -58.0, yC +  5.5, zDeck + 122.0}, 11.8, 4.7, +18.0}, // full upper heart curve turning inward
        {{ -36.5, yC +  9.2, zDeck + 148.0},  9.6, 4.4, +34.0}, // inward heart arch
        {{ -10.0, yC +  8.8, zDeck + 168.0},  7.4, 4.0, +32.0}, // intimate upper embrace weave (back)
        {{  +8.5, yC +  4.8, zDeck + 184.0},  5.0, 3.3, +18.0}, // soaring calligraphic flame taper
        {{ +17.5, yC +  1.0, zDeck + 196.0},  2.9, 2.3,  +6.0}, // ascending poetic finial
    };

    // Ribbon B (Brittany — Silk Champagne Gold, harmonious embracing right arc)
    std::vector<RibbonSample> ctrlBrittany = {
        {{ -13.5, yC +  5.5, zDeck       }, 10.2, 5.4,  +8.0},
        {{  -5.5, yC +  7.5, zDeck + 14.0},  9.2, 4.9, +18.0},
        {{  +9.0, yC +  8.0, zDeck + 32.0},  9.4, 4.8, +28.0}, // tight romantic V-waist crossing (back)
        {{ +33.0, yC +  5.0, zDeck + 58.0}, 11.0, 4.8, +22.0}, // graceful sweeping lower heart flank
        {{ +56.0, yC +  0.2, zDeck + 90.0}, 12.2, 4.8,  +6.0}, // high lush heart shoulder
        {{ +54.5, yC -  5.8, zDeck + 116.0}, 11.2, 4.6, -18.0}, // full upper heart curve
        {{ +33.0, yC -  9.2, zDeck + 140.0},  9.0, 4.3, -34.0}, // inward heart arch
        {{  +7.5, yC -  8.6, zDeck + 158.0},  6.8, 3.9, -30.0}, // intimate upper embrace weave (front)
        {{ -10.5, yC -  4.5, zDeck + 173.0},  4.6, 3.1, -16.0}, // graceful flame taper
        {{ -19.0, yC -  0.8, zDeck + 184.0},  2.7, 2.2,  -5.0}, // ascending finial
    };

    Mesh ribbonKevin = weldVertices(buildSculptedRibbon("Ribbon_Left_Kevin", ctrlKevin, zDeck, 220, 56));
    Mesh ribbonBrittany = weldVertices(buildSculptedRibbon("Ribbon_Right_Brittany", ctrlBrittany, zDeck, 220, 56));

    // 4. Seat Plaque inside Pedestal Pocket for Assembled Preview
    auto seatPlaque = [&](const Mesh& flat) -> Mesh {
        Mesh m = flat;
        m.transform([&](const Vec3& v) {
            return ped.plaqueOrigin
                 + ped.plaqueAxisX * v.x
                 + ped.plaqueAxisY * v.y
                 + ped.plaqueAxisZ * (v.z - pedP.pocketDepth);
        });
        return m;
    };
    Mesh plaqueBackAssembled = seatPlaque(plaqueBackFlat);
    Mesh plaqueReliefAssembled = seatPlaque(plaqueReliefFlat);

    // 5. Strict Automated Verification Audit
    auto printReport = [](const std::string& label, const Mesh& m, double ignoreZ = -1e9) {
        MeshStats s = analyzeMesh(m, ignoreZ);
        std::cout << std::fixed << std::setprecision(2)
                  << "[" << label << "]\n"
                  << "  Verts: " << s.numVerts << "  Tris: " << s.numTris
                  << "  BoundaryEdges: " << s.boundaryEdges
                  << "  NonManifold: " << s.nonManifoldEdges
                  << "  Degenerate: " << s.degenerateTris << "\n"
                  << "  BBox: X[" << s.minPt.x << ", " << s.maxPt.x << "] (" << (s.maxPt.x - s.minPt.x) << " mm)"
                  << "  Y[" << s.minPt.y << ", " << s.maxPt.y << "] (" << (s.maxPt.y - s.minPt.y) << " mm)"
                  << "  Z[" << s.minPt.z << ", " << s.maxPt.z << "] (" << (s.maxPt.z - s.minPt.z) << " mm)\n"
                  << "  Volume: " << (s.volumeMm3 / 1000.0) << " cm^3"
                  << "  Centroid: (" << s.centroid.x << ", " << s.centroid.y << ", " << s.centroid.z << ")\n"
                  << "  MaxOverhang: " << s.maxOverhangDeg << " deg"
                  << "  (>45 deg: " << s.pctAreaOver45 << "%, >50 deg: " << s.pctAreaOver50 << "%)\n";
    };

    std::cout << "=== GEOMETRY & FDM PRINTABILITY AUDIT (v2) ===\n";
    printReport("01_Pedestal_Base", ped.base);
    printReport("02_Pedestal_Accent_Band", ped.accentBand);
    printReport("03_Ribbon_Left_Kevin", ribbonKevin, zDeck + 0.5);
    printReport("04_Ribbon_Right_Brittany", ribbonBrittany, zDeck + 0.5);
    printReport("06_Plaque_Back_Flat", plaqueBackFlat);
    printReport("07_Plaque_Text_And_Frame_Flat", plaqueReliefFlat, plqP.backThick + 0.05);

    double ribbonClearance = minVertexDistance(ribbonKevin, ribbonBrittany);
    std::cout << std::fixed << std::setprecision(2)
              << "[Clearance] Min 3D surface separation between Ribbon Kevin & Ribbon Brittany: "
              << ribbonClearance << " mm\n";

    Mesh sculptureWithPedestal;
    sculptureWithPedestal.name = "Sculpture_With_Pedestal_Unified";
    sculptureWithPedestal.append(ped.base);
    sculptureWithPedestal.append(ped.accentBand);
    sculptureWithPedestal.append(ribbonKevin);
    sculptureWithPedestal.append(ribbonBrittany);

    Mesh plaqueCombinedFlat;
    plaqueCombinedFlat.name = "Commemorative_Plaque_Combined_Flat";
    plaqueCombinedFlat.append(plaqueBackFlat);
    plaqueCombinedFlat.append(plaqueReliefFlat);

    Mesh completeAssembled = sculptureWithPedestal;
    completeAssembled.name = "Delong_Wedding_Sculpture_Complete_Assembled";
    completeAssembled.append(plaqueBackAssembled);
    completeAssembled.append(plaqueReliefAssembled);

    MeshStats totS = analyzeMesh(completeAssembled);
    std::cout << "[Stability] Combined Assembled CoG: (" << totS.centroid.x << ", " << totS.centroid.y
              << ", " << totS.centroid.z << ") mm vs Base Footprint X[-98, +98], Y[-55.0, +46.0]\n";

    // 6. Export Binary STLs
    writeBinarySTL(stlDir + "/01_Pedestal_Base.stl", ped.base);
    writeBinarySTL(stlDir + "/02_Pedestal_Accent_Band.stl", ped.accentBand);
    writeBinarySTL(stlDir + "/03_Ribbon_Left_Kevin.stl", ribbonKevin);
    writeBinarySTL(stlDir + "/04_Ribbon_Right_Brittany.stl", ribbonBrittany);
    writeBinarySTL(stlDir + "/05_Sculpture_With_Pedestal_Unified.stl", sculptureWithPedestal);
    writeBinarySTL(stlDir + "/06_Commemorative_Plaque_Back_Flat.stl", plaqueBackFlat);
    writeBinarySTL(stlDir + "/07_Commemorative_Plaque_Text_And_Frame_Flat.stl", plaqueReliefFlat);
    writeBinarySTL(stlDir + "/08_Commemorative_Plaque_Combined_Flat.stl", plaqueCombinedFlat);
    writeBinarySTL(stlDir + "/09_Delong_Complete_Assembled_Preview.stl", completeAssembled);

    // 7. Render Multi-Angle Studio Previews (generous framing so ENTIRE sculpture breathes cleanly!)
    StudioScene scene;
    // Material 0: Matte Pearl Ivory / Carrara White PLA
    scene.mats.push_back({Vec3(0.94, 0.92, 0.88), 0.34, 0.05});
    // Material 1: Silk Champagne Gold PLA
    scene.mats.push_back({Vec3(0.86, 0.69, 0.36), 0.19, 0.84});
    // Material 2: Deep Matte Obsidian Charcoal PLA (rich museum contrast behind gold text!)
    scene.mats.push_back({Vec3(0.055, 0.060, 0.075), 0.56, 0.03});

    scene.addMesh(ped.base, 0, true);
    scene.addMesh(ped.accentBand, 1, true);
    scene.addMesh(ribbonKevin, 0, true);
    scene.addMesh(ribbonBrittany, 1, true);
    scene.addMesh(plaqueBackAssembled, 2, false);
    scene.addMesh(plaqueReliefAssembled, 1, false);
    scene.floorZ = 0.0;
    scene.buildBVH();

    std::cout << "Rendering v2 studio previews...\n";
    // View 1: Hero 3/4 Gallery Shot (pulled back so full flame apex + pedestal breathe gracefully!)
    scene.renderPNG(prevDir + "/01_Hero_ThreeQuarter.png", 1200, 1050,
                    {168.0, -365.0, 175.0}, {0.0, 4.0, 108.0}, 39.0);
    // View 2: Straight Front Elevation
    scene.renderPNG(prevDir + "/02_Front_Elevation.png", 1050, 1100,
                    {0.0, -395.0, 128.0}, {0.0, 4.0, 112.0}, 38.0);
    // View 3: Right Side Profile
    scene.renderPNG(prevDir + "/03_Side_Profile.png", 950, 1100,
                    {385.0, -5.0, 125.0}, {0.0, 0.0, 112.0}, 38.0);
    // View 4: Rear 3/4 Shot
    scene.renderPNG(prevDir + "/04_Rear_ThreeQuarter.png", 1050, 1000,
                    {-195.0, 345.0, 175.0}, {0.0, 8.0, 108.0}, 39.0);
    // View 5: Macro Close-up of Commemorative Plaque
    Vec3 plaqueCam = ped.plaqueOrigin + ped.plaqueAxisZ * 168.0 - ped.plaqueAxisY * 3.0;
    scene.renderPNG(prevDir + "/05_Plaque_Typography_Closeup.png", 1400, 620,
                    plaqueCam, ped.plaqueOrigin, 22.0, ped.plaqueAxisY);

    // View 6: Bambu Lab P2S 256x256 Build Plate Layout
    StudioScene plateScene;
    plateScene.mats = scene.mats;
    plateScene.drawBuildPlate = true;
    plateScene.floorZ = 0.0;
    auto shiftMesh = [](const Mesh& m, Vec3 off) {
        Mesh out = m;
        for (auto& v : out.verts) v = v + off;
        return out;
    };
    Vec3 scOff(0.0, +24.0, 0.0);
    Vec3 plOff(0.0, -72.0, 0.0);
    plateScene.addMesh(shiftMesh(ped.base, scOff), 0, true);
    plateScene.addMesh(shiftMesh(ped.accentBand, scOff), 1, true);
    plateScene.addMesh(shiftMesh(ribbonKevin, scOff), 0, true);
    plateScene.addMesh(shiftMesh(ribbonBrittany, scOff), 1, true);
    plateScene.addMesh(shiftMesh(plaqueBackFlat, plOff), 2, false);
    plateScene.addMesh(shiftMesh(plaqueReliefFlat, plOff), 1, false);
    plateScene.buildBVH();
    plateScene.renderPNG(prevDir + "/06_P2S_BuildPlate_Layout.png", 1150, 960,
                         {165.0, -335.0, 310.0}, {0.0, -6.0, 72.0}, 43.0);

    std::cout << "Done! v2 output written to " << outDir << "\n";
    return 0;
}
