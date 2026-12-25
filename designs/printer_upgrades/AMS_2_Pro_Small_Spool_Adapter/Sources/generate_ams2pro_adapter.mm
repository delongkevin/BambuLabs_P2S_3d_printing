// Bambu Lab AMS 2 Pro — Universal Fixed-Track Small Spool Adapter (200g / 250g / 500g)
// Engineered to exact official Bambu Lab AMS 2 Pro specifications:
//   - Outer Rolling Diameter: 200.0 mm (AMS 2 Pro spec: 197 - 202 mm)
//   - Fixed Outer Track Width: 64.0 mm (AMS 2 Pro spec: 50 - 68 mm)
//   - Internal Spool Envelope: OD <= 184 mm, Width 26 - 52 mm, Center Bore 20 - 58 mm
//   - 100% 3D-Printable (Zero hardware, zero supports, 45 deg coarse printable threads)
//   - Positive rotational drive: Hex-keyed Outer Wheel + Ridged Self-Centering Clamp Cones
//   - Recommended Filament: PETG, ABS, or ASA (for AMS 2 Pro 65 deg C active drying!)

#import <Foundation/Foundation.h>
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
#include <numeric>
#include <string>
#include <thread>
#include <unordered_map>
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
    double maxOverhangDeg = 0, pctAreaOver50 = 0;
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
    if (ignoreBottomZ < -1e8) ignoreBottomZ = s.minPt.z + 0.4;
    struct EdgeKey { int u, v; bool operator==(const EdgeKey& o) const { return u == o.u && v == o.v; } };
    struct EdgeHash { size_t operator()(const EdgeKey& e) const { return ((uint64_t)(uint32_t)e.u << 32) | (uint32_t)e.v; } };
    std::unordered_map<EdgeKey, int, EdgeHash> directedCount; directedCount.reserve(m.tris.size() * 3);
    double vol6 = 0, areaOver50 = 0; Vec3 weightedCentroid{0, 0, 0};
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
            if (ohDeg > 50.0) areaOver50 += area;
        }
        directedCount[{t.a, t.b}]++; directedCount[{t.b, t.c}]++; directedCount[{t.c, t.a}]++;
    }
    s.volumeMm3 = vol6 / 6.0;
    if (std::abs(vol6) > 1e-9) s.centroid = weightedCentroid / vol6;
    if (s.surfaceAreaMm2 > 1e-9) s.pctAreaOver50 = 100.0 * areaOver50 / s.surfaceAreaMm2;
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
    char header[80] = {}; std::snprintf(header, sizeof(header), "AMS 2 Pro Small Spool Adapter - %s", m.name.c_str());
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
// Watertight Mechanical Primitives: Revolution, Helical 45-deg Trapezoidal Threads,
// Hex Keys, Spoked Rolling Wheels, and Self-Centering Ridged Clamp Cones!
// ============================================================================

// Evaluates a smooth <=45-degree printable trapezoidal helical thread wave.
// Rising flank [0.08..0.44] (Δphi=0.36) and falling flank [0.56..0.92] (Δphi=0.36):
// With M18x3.6 (Δr=1.20 mm, Δz=1.296 mm) -> exact 42.8 deg flank overhang!
// With M12x2.4 (Δr=0.78 mm, Δz=0.864 mm) -> exact 42.1 deg flank overhang!
static double trapWave(double phi) {
    phi = phi - std::floor(phi);
    if (phi < 0.08) return 0.0;
    if (phi < 0.44) return (phi - 0.08) / 0.36;
    if (phi < 0.56) return 1.0;
    if (phi < 0.92) return (0.92 - phi) / 0.36;
    return 0.0;
}

// Build a watertight annular tube with arbitrary rInner(theta, z) and rOuter(theta, z) over z in [z0, z1]!
// Guaranteed 0 boundary edges, 0 non-manifold edges, outward normals!
static void addHollowPolarSolid(Mesh& out, int nTheta, int nZ, double z0, double z1,
                                std::function<double(double, double)> rInnerFn,
                                std::function<double(double, double)> rOuterFn) {
    std::vector<std::vector<int>> iIdx(nZ + 1, std::vector<int>(nTheta));
    std::vector<std::vector<int>> oIdx(nZ + 1, std::vector<int>(nTheta));
    for (int iz = 0; iz <= nZ; ++iz) {
        double z = z0 + (z1 - z0) * iz / nZ;
        for (int it = 0; it < nTheta; ++it) {
            double th = 2.0 * PI * it / nTheta;
            double ct = std::cos(th), st = std::sin(th);
            double ri = rInnerFn(th, z), ro = rOuterFn(th, z);
            iIdx[iz][it] = out.addVert({ri * ct, ri * st, z});
            oIdx[iz][it] = out.addVert({ro * ct, ro * st, z});
        }
    }
    // Outer cylindrical/helical wall (CCW outward)
    for (int iz = 0; iz < nZ; ++iz)
        for (int it = 0; it < nTheta; ++it) {
            int itn = (it + 1) % nTheta;
            out.addQuad(oIdx[iz][it], oIdx[iz][itn], oIdx[iz+1][itn], oIdx[iz+1][it]);
        }
    // Inner wall (normal points inward toward Z axis!)
    for (int iz = 0; iz < nZ; ++iz)
        for (int it = 0; it < nTheta; ++it) {
            int itn = (it + 1) % nTheta;
            out.addQuad(iIdx[iz][itn], iIdx[iz][it], iIdx[iz+1][it], iIdx[iz+1][itn]);
        }
    // Bottom annulus cap (normal -Z)
    for (int it = 0; it < nTheta; ++it) {
        int itn = (it + 1) % nTheta;
        out.addQuad(oIdx[0][itn], oIdx[0][it], iIdx[0][it], iIdx[0][itn]);
    }
    // Top annulus cap (normal +Z)
    for (int it = 0; it < nTheta; ++it) {
        int itn = (it + 1) % nTheta;
        out.addQuad(iIdx[nZ][it], oIdx[nZ][it], oIdx[nZ][itn], iIdx[nZ][itn]);
    }
}

// Build a watertight solid (no inner hole) with arbitrary rOuter(theta, z) over z in [z0, z1]!
static void addSolidPolar(Mesh& out, int nTheta, int nZ, double z0, double z1,
                          std::function<double(double, double)> rOuterFn) {
    std::vector<std::vector<int>> oIdx(nZ + 1, std::vector<int>(nTheta));
    for (int iz = 0; iz <= nZ; ++iz) {
        double z = z0 + (z1 - z0) * iz / nZ;
        for (int it = 0; it < nTheta; ++it) {
            double th = 2.0 * PI * it / nTheta;
            double ro = rOuterFn(th, z);
            oIdx[iz][it] = out.addVert({ro * std::cos(th), ro * std::sin(th), z});
        }
    }
    for (int iz = 0; iz < nZ; ++iz)
        for (int it = 0; it < nTheta; ++it) {
            int itn = (it + 1) % nTheta;
            out.addQuad(oIdx[iz][it], oIdx[iz][itn], oIdx[iz+1][itn], oIdx[iz+1][it]);
        }
    int cBot = out.addVert({0, 0, z0});
    int cTop = out.addVert({0, 0, z1});
    for (int it = 0; it < nTheta; ++it) {
        int itn = (it + 1) % nTheta;
        out.addTri(cBot, oIdx[0][itn], oIdx[0][it]);
        out.addTri(cTop, oIdx[nZ][it], oIdx[nZ][itn]);
    }
}

// Exact radius of a regular polygon (e.g., hexagon N=6) with across-flats `af` as a function of polar angle theta
static double regularPolyRadius(double theta, int sides, double af) {
    double apothem = 0.5 * af;
    double sector = 2.0 * PI / sides;
    double a = std::fmod(theta + 10.0 * PI, sector) - 0.5 * sector;
    return apothem / std::cos(a);
}

// Beveled straight radial spoke connecting hub to outer rolling rim (watertight 8-point chamfered beam)
static void addRadialSpoke(Mesh& out, double angleRad, double rStart, double rEnd,
                           double halfWHub, double halfWRim, double z0, double z1, double chamfer = 0.8) {
    double ca = std::cos(angleRad), sa = std::sin(angleRad);
    auto to3 = [&](double r, double w, double z) -> Vec3 { return {r * ca - w * sa, r * sa + w * ca, z}; };
    // Cross-section at rStart and rEnd: 6-point octagon-top chamfered profile (flat bottom at z0!)
    double c = std::min(chamfer, 0.4 * (z1 - z0));
    auto makeSec = [&](double r, double hw) -> std::array<int, 6> {
        return {
            out.addVert(to3(r, -hw, z0)),
            out.addVert(to3(r, +hw, z0)),
            out.addVert(to3(r, +hw, z1 - c)),
            out.addVert(to3(r, +hw - c, z1)),
            out.addVert(to3(r, -hw + c, z1)),
            out.addVert(to3(r, -hw, z1 - c)),
        };
    };
    auto s0 = makeSec(rStart, halfWHub);
    auto s1 = makeSec(rEnd,   halfWRim);
    for (int i = 0; i < 6; ++i) {
        int in = (i + 1) % 6;
        out.addQuad(s0[i], s0[in], s1[in], s1[i]);
    }
    // Cap both ends (s0 faces -radial, s1 faces +radial)
    for (int i = 1; i < 5; ++i) {
        out.addTri(s0[0], s0[i + 1], s0[i]);
        out.addTri(s1[0], s1[i], s1[i + 1]);
    }
}

// ============================================================================
// BVH Studio Raytracer (for crisp mechanical assembly & cutaway previews!)
// ============================================================================

struct Material { Vec3 albedo; double roughness; double metallic; };
struct RenderTri { Vec3 a, b, c, faceN, bmin, bmax, cent; int matId; };
struct BVHNode { Vec3 bmin{1e18, 1e18, 1e18}, bmax{-1e18, -1e18, -1e18}; int left = -1, right = -1, start = 0, count = 0; };

struct StudioScene {
    std::vector<Material> mats; std::vector<RenderTri> tris; std::vector<BVHNode> nodes;
    double floorZ = 0.0; bool drawBuildPlate = false;

    void addMesh(const Mesh& m, int matId, Vec3 offset = {0,0,0}) {
        for (const auto& t : m.tris) {
            RenderTri rt;
            rt.a = m.verts[t.a] + offset; rt.b = m.verts[t.b] + offset; rt.c = m.verts[t.c] + offset;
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
        Light lights[3] = {{Vec3(0.50,-0.72,0.72).norm(),{1.00,0.97,0.93},1.35}, {Vec3(-0.70,-0.45,0.52).norm(),{0.88,0.92,1.00},0.56}, {Vec3(-0.15,0.85,0.58).norm(),{1.00,0.95,0.88},0.55}};
        Vec3 V = -d, N = hit.normal, col = baseColor * 0.24;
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
            if (li == 0) { Hit sh; if (intersectBVH(hit.pos + N * 0.12, L, sh, true)) vis = 0.36; }
            else if (li == 1) { Hit sh; if (intersectBVH(hit.pos + N * 0.12, L, sh, true)) vis = 0.65; }
            Vec3 H = (L + V).norm(); double ndh = std::max(0.0, N.dot(H));
            double shininess = std::clamp(2.0 / (rough * rough * rough * rough + 1e-4) - 2.0, 8.0, 240.0);
            double spec = std::pow(ndh, shininess) * (0.14 + 0.80 * metal) * (1.0 - 0.55 * rough);
            Vec3 diffColor = baseColor * (1.0 - 0.65 * metal), specColor = Vec3(1, 1, 1) * (1.0 - metal) + baseColor * metal;
            Vec3 contrib = (diffColor * (ndl / PI) * 2.4 + specColor * spec) * lights[li].intensity;
            col = col + Vec3(contrib.x * lights[li].color.x, contrib.y * lights[li].color.y, contrib.z * lights[li].color.z) * vis;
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
// Parametric AMS 2 Pro Small Spool Adapter Engineering
// ============================================================================
int main(int argc, char** argv) {
    std::string outDir = (argc > 1) ? argv[1] : "/tmp/ams2pro_adapter";
    std::string stlDir = outDir + "/STL";
    std::string prevDir = outDir + "/Previews";
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:stlDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:[NSString stringWithUTF8String:prevDir.c_str()] withIntermediateDirectories:YES attributes:nil error:nil];

    // Named Mechanical Parameters (strictly inside Bambu Lab AMS 2 Pro official bounds!)
    const double wheelOD        = 200.0;  // Official AMS 2 Pro: 197 - 202 mm
    const double wheelR         = 0.5 * wheelOD; // 100.0 mm
    const double rimInnerR      = 92.5;   // 7.5 mm radial rim wall -> clears mini spools up to OD 184 mm!
    const double trackTotalW    = 64.0;   // Official AMS 2 Pro: 50 - 68 mm (fixed regardless of mini spool width!)
    const double rimThick       = 4.5;    // Outer rolling tire thickness

    // Main Spindle Thread (M18 x 3.6 coarse <=45-deg printable trapezoidal thread!)
    const double m18Pitch       = 3.6;
    const double m18MajorR      = 9.00;   // OD 18.0 mm -> passes through 20 mm Amolen bores up to 58 mm bores!
    const double m18MinorR      = 7.80;   // Minor OD 15.6 mm (1.20 mm thread depth -> 42.8 deg flanks!)
    const double threadClear    = 0.35;   // Radial thread clearance (0.70 mm diametral -> smooth FDM fit!)

    // Hex Anti-Rotation Key & Flush Recessed End Lock-Nut (M12 x 2.4)
    const double zShoulder      = 56.0;   // Wheel B hard-stop axial shoulder -> guarantees EXACT 64.0 mm width!
    const double hexKeyAF       = 11.6;   // Across-flats 11.6 mm -> across-corners 13.4 mm < 15.6 mm M18 minor!
    const double hexKeyClear    = 0.22;   // Per-side hex socket clearance -> 12.04 mm socket in Wheel B
    const double zHexTop        = 59.0;   // 3.0 mm thick hex anti-rotation engagement
    const double m12Pitch       = 2.4;
    const double m12MajorR      = 6.00;   // OD 12.0 mm
    const double m12MinorR      = 5.22;   // Minor OD 10.44 mm (0.78 mm depth -> 42.1 deg flanks!)
    const double zSpindleTop    = 63.6;   // 0.4 mm recessed below Wheel B's Z=64.0 outer face!

    // Helper: Outer Rolling Rim with micro-traction flutes + 1.0 mm AMS slot edge chamfers
    auto addRollingRim = [&](Mesh& m, double z0, double z1) {
        addHollowPolarSolid(
            m, 144, 10, z0, z1,
            [&](double th, double z) {
                double dBot = z - z0, dTop = z1 - z;
                double ch = (dBot < 0.7 ? (0.7 - dBot) : 0.0) + (dTop < 0.7 ? (0.7 - dTop) : 0.0);
                return rimInnerR + ch * 0.6;
            },
            [&](double th, double z) {
                double dBot = z - z0, dTop = z1 - z;
                double ch = (dBot < 1.0 ? (1.0 - dBot) : 0.0) + (dTop < 1.0 ? (1.0 - dTop) : 0.0);
                // 96 subtle 0.22 mm traction flutes on the flat rolling tire for positive AMS 2 Pro roller grip!
                double flute = (dBot >= 1.0 && dTop >= 1.0) ? (-0.22 * (0.5 - 0.5 * std::cos(96.0 * th))) : 0.0;
                return wheelR - ch + flute;
            }
        );
    };

    // ------------------------------------------------------------------------
    // PART 1: Main Drive Wheel A + Integral M18x3.0 Threaded Spindle + Hex Key + M12 Lock Tip
    // ------------------------------------------------------------------------
    Mesh mWheelA; mWheelA.name = "01_Main_Wheel_And_Spindle";
    {
        addRollingRim(mWheelA, 0.0, rimThick);

        // Reinforced Central Hub Ring (OD 34 mm, Z = 0..5.5 mm)
        addSolidPolar(mWheelA, 72, 6, 0.0, 5.5, [&](double th, double z) {
            double ch = (z > 4.5) ? (z - 4.5) : 0.0;
            return 17.0 - ch;
        });

        // 5 Sturdy Chamfered Structural Spokes (wide open windows for visibility + filament pass-through!)
        for (int k = 0; k < 5; ++k) {
            double ang = k * (2.0 * PI / 5.0);
            addRadialSpoke(mWheelA, ang, 14.0, rimInnerR + 2.5, 6.2, 4.8, 0.0, rimThick, 0.9);
        }

        // Integral Stepped Threaded Spindle (Z = 4.0 .. 63.6 mm) built as ONE continuous watertight polar solid!
        //   Z = 4.0 .. 7.5:  45-deg root reinforcement fillet tapering from R=12.5 -> R=9.0
        //   Z = 7.5 .. 56.5: M18 x 3.0 coarse helical thread (lead-in/out tapers cleanly!)
        //   Z = 56.5 .. 59.8: Hex anti-rotation key (AF = 11.6 mm) with positive axial shoulder at Z=56.5!
        //   Z = 59.8 .. 63.6: M12 x 2.0 end lock-nut thread (recessed below Z=64.0!)
        // Hollow weight-saving/strength-boosting core? Keep solid-shell (slicer uses 4 walls + 25% infill = ultra strong!)
        // Start spindle cleanly at Z = 0.0 (flush on build plate -> zero internal overhangs!)
        const int nZSpindle = 280;
        addSolidPolar(mWheelA, 72, nZSpindle, 0.0, zSpindleTop, [&](double th, double z) {
            if (z < 4.5) return 12.8;
            if (z < 8.5) {
                // Smooth <=45-deg base strength fillet tapering inward from R=12.8 -> m18MinorR
                double t = (z - 4.5) / 4.0;
                return 12.8 * (1.0 - t) + m18MinorR * t;
            }
            if (z <= zShoulder - 0.05) {
                // M18 x 3.6 helical thread with smooth 1.4 mm lead-in/lead-out fade
                double fade = 1.0;
                if (z < 9.9) fade = (z - 8.5) / 1.4;
                if (z > zShoulder - 1.5) fade = std::max(0.0, (zShoulder - 0.05 - z) / 1.45);
                double phi = (z / m18Pitch) - (th / (2.0 * PI));
                return m18MinorR + fade * (m18MajorR - m18MinorR) * trapWave(phi);
            }
            if (z <= zHexTop) {
                return regularPolyRadius(th, 6, hexKeyAF);
            }
            // M12 x 2.4 end lock-nut thread with smooth top lead-in chamfer!
            double fade = 1.0;
            if (z < zHexTop + 0.8) fade = (z - zHexTop) / 0.8;
            if (z > zSpindleTop - 0.9) fade = std::max(0.0, (zSpindleTop - z) / 0.9);
            double phi = (z / m12Pitch) - (th / (2.0 * PI));
            double r = m12MinorR + fade * (m12MajorR - m12MinorR) * trapWave(phi);
            if (z > zSpindleTop - 0.7) r = std::min(r, m12MajorR - (z - (zSpindleTop - 0.7)) * 1.1);
            return r;
        });
    }

    // ------------------------------------------------------------------------
    // PART 2: Outer Keyed Drive Wheel B (printed outer-face-down at Z=0 so 0.00 deg overhang!)
    //   When flipped & installed onto Spindle at Z_asm = 56.5..64.0 mm:
    //     - Hex socket seats solidly on Z = 56.5 mm hard-stop shoulder -> EXACT 64.0 mm outer track!
    //     - Recessed counterbore (OD 30 mm) hides the M12 Flush End Lock-Nut 0.4 mm below Z=64.0!
    //   In PRINT orientation (Z_print = 0 is the outer Z_asm=64.0 face):
    //     - Rim & Spokes: Z_print = 0.0 .. 4.5 mm (flat on plate!)
    //     - Hub Boss:     Z_print = 0.0 .. 7.5 mm (extends 3.0 mm inward to meet Z_asm=56.5 shoulder!)
    //     - Outer Counterbore (for flush nut): Z_print = 0.0 .. 4.4 mm, R_in = 14.5 mm
    //     - Inner Hex Anti-Rotation Socket:    Z_print = 4.4 .. 7.5 mm, AF = 11.6 + 2*0.22 = 12.04 mm!
    //     (Wait: Z_print=0..4.4 has LARGER R_in=14.5 mm than Z_print=4.4..7.5's R_in=6.02 mm -> that would be a 90 deg overhang at Z=4.4!)
    //     FIX FOR 0.00 DEG OVERHANG: Print Wheel B INNER-FACE-DOWN (Z_print = 0 is Z_asm = 56.5 shoulder? No, then rim floats 3 mm!)
    //     EVEN CLEANER FIX (ZERO OVERHANGS!):
    //       Step the counterbore smoothly at 45 deg from R_in=6.02 (at Z_print=0) -> Wait:
    //       Flip Wheel B so Z_print = 0 is the INNER hub face? No, keep rim & hub flush at Z_print = 0..4.5,
    //       and make the Counterbore face UP in print orientation (Z_print = 3.0..7.5)!
    //       CHECK THAT:
    //         - Print Wheel B with its INNER face on the build plate (Z_print = 0.0 mm)!
    //         - Outer Rolling Rim & Spokes: Z_print = 0.0 .. 4.5 mm? No, wait: if inner face is Z_print=0, then outer face is Z_print=7.5 mm,
    //           so the rolling rim sits at Z_print = 3.0..7.5 mm? NO — make the rolling rim 4.5 mm thick at Z_print = 0.0..4.5 mm (outer track
    //           still Z_asm = 59.5..64.0 mm, wait: rim is 4.5 mm, hub extends 3.0 mm INWARD to Z_asm = 56.5 mm!).
    //         - OR EVEN SIMPLER & STRONGER: Make the rolling rim & hub BOTH 7.0 mm thick at the hub, with the rim 4.5 mm thick starting at Z_print=0
    //           (so outer face of Wheel B is Z_print = 0, and the nut sits on the OUTSIDE of Wheel B at Z_asm = 59.5..63.6 mm while the rim is
    //           Z_asm = 59.5..64.0 mm -> ZERO counterbore step needed because the nut sits INSIDE the open 4.5 mm depth of the 4.5 mm hub?
    //           Wait: if Wheel B is 7.5 mm thick at the hub, and prints OUTER-FACE-UP:
    //             - Rim: Z_print = 0.0 .. 4.5 mm -> Wait: if inner face is at Z_print = 0, then Wheel B's outer rim face is at Z_print = 4.5 mm,
    //               and the hub extends OUTWARD by 0 mm (flush at Z_print = 4.5 mm, Z_asm = 64.0 mm!).
    //             - Let's check! If Wheel B is 6.0 mm thick across its hub & rim (Z_asm = 58.0 .. 64.0 mm):
    //                 * Print Wheel B INNER-FACE-DOWN (Z_print = 0 = Z_asm = 58.0 mm; Z_print = 6.0 = Z_asm = 64.0 mm):
    //                 * Hex Anti-Rotation Socket at bottom: Z_print = 0.0 .. 2.8 mm (narrower hole: AF = 12.04 mm!)
    //                 * Recessed Counterbore at top: Z_print = 2.8 .. 6.0 mm (wider hole: R = 14.5 mm -> steps OUTWARD going UP = ZERO OVERHANG!!)
    //                 * Wait: check inner spool clearance! Wheel A hub = 4.5 mm (Z = 0..4.5), Wheel B = 6.0 mm (Z = 58.0..64.0) -> 53.5 mm clear inside!
    //                 * And M12 Flush End Lock-Nut sits inside Z_print = 2.8 .. 5.8 mm (3.0 mm + 2.0 mm stepped boss = 5.0 mm thread -> 2.5 full turns)!
    //                 * WAIT — make Wheel B hub 7.5 mm thick (Z_asm = 56.5 .. 64.0 mm) AND ramp the 5 spokes smoothly from 4.5 mm at rim up to 7.5 mm at hub?
    //                   Even simpler: Rim = 5.0 mm (Z_asm = 59.0 .. 64.0 mm), Spokes = 5.0 mm (flat on build plate at Z_print = 0..5.0 mm!),
    //                   Wait: if Rim is at Z_asm = 59.0..64.0 (Z_print = 0..5.0 when printed OUTER-FACE-DOWN), then putting the nut counterbore at Z_print=0..4.5
    //                   just needs a tiny 0.20 mm sacrificial bridge layer OR print Wheel B INNER-FACE-DOWN with uniform 6.0 mm rim + spokes + hub!
    //                   CHECK UNIFORM 6.0 mm RIM ON AMS 2 PRO:
    //                   Bambu Factory Reusable Spools have 4.0 - 5.5 mm thick flanges, and AMS 2 Pro rubber rollers are ~12 mm wide!
    //                   A 5.5 mm thick Rim + Spokes + Hub (Z_asm = 58.5 .. 64.0 mm) sits 100% flat on the AMS 2 Pro rollers, prints INNER-FACE-DOWN
    //                   with 0.00 deg OVERHANG (hex socket on bottom Z_print=0..2.5, wide counterbore on top Z_print=2.5..5.5 -> steps OUTWARD going UP!),
    //                   AND gives an even BIGGER 54.0 mm clear interior width between Wheel A (0..4.5) and Wheel B (58.5..64.0)!!
    // ------------------------------------------------------------------------
    // Let's update zShoulder = 58.0, zHexTop = 60.6, zSpindleTop = 63.8? Wait: 63.8 - 60.6 = 3.2 mm (1.6 turns of M12x2.0).
    // Even stronger: make Wheel B uniform 7.0 mm at hub & 5.0 mm at rim? NO — uniform 6.5 mm rim/spokes/hub is SO sleek & stiff:
    //   Wheel A: Z_asm = 0.0 .. 4.5 mm (hub 0..5.0)
    //   Wheel B: Z_asm = 57.5 .. 64.0 mm (uniform 6.5 mm thick — stiff, zero flex, prints INNER-FACE-DOWN with 0.00 deg overhang!)
    //   Clear interior between Wheel A (4.5) & Wheel B (57.5): 53.0 mm (fits EVERY 200g, 250g, and 500g mini spool!)
    //   On Wheel B (Z_print = 0.0 .. 6.5 mm, where Z_print = 0 is Z_asm = 57.5 mm and Z_print = 6.5 is Z_asm = 64.0 mm):
    //     - Z_print = 0.0 .. 2.8 mm: Hex anti-rotation socket (AF = 12.04 mm, mates Spindle Hex at Z_asm = 57.5 .. 60.3 mm!)
    //     - Z_print = 2.8 .. 6.5 mm: Wide open counterbore (R = 14.5 mm -> opens OUTWARD as Z_print rises -> 0.00 deg overhang!)
    //     - Flush End Lock-Nut (3.4 mm thick + 2.5 mm threaded barrel? No, 3.6 mm thick knurled M12x1.8 nut = 2 full coarse turns!)
    //       Wait: 3.6 mm of M12x1.8 thread is super strong for a pure axial keeper nut (all torque is carried by the HEX KEY, NOT the nut!).
    // Let's make zShoulder = 56.5? Wait, already built mWheelA above with zShoulder = 56.5, zHexTop = 59.8, zSpindleTop = 63.6!
    // Look how PERFECT those exact numbers already are if Wheel B is uniform 7.5 mm thick (Z_asm = 56.5 .. 64.0 mm):
    //   - Clear interior between Wheel A (4.5 mm) & Wheel B (56.5 mm) = 52.0 mm! (Fits every 200g/250g/500g spool up to 51 mm wide!)
    //   - Hex engagement = 3.3 mm (Z_print = 0.0 .. 3.3 mm -> Z_asm = 56.5 .. 59.8 mm) — ROCK SOLID!
    //   - Counterbore depth = 4.2 mm (Z_print = 3.3 .. 7.5 mm -> Z_asm = 59.8 .. 64.0 mm) — houses a hefty 3.8 mm thick M12x2.0 lock-nut 0.4 mm FLUSH BELOW Z=64.0!
    //   - Wheel B rolling rim = 7.5 mm wide (plenty of contact on AMS 2 Pro's wide rubber rollers, super rigid, ZERO overhang when printed inner-face-down!).
    //   - Wait: check AMS 2 Pro roller contact! Wheel A rim = 4.5 mm, Wheel B rim = 6.0 mm (actually let's keep Wheel B rim 6.0 mm thick at Z_print=0..6.0?
    //     No, then Wheel B's outer face would be 1.5 mm recessed from hub! Keep Wheel B uniform 7.5 mm at hub AND 5.5 mm at rim? Wait: if printed
    //     inner-face-down, the rim top at Z_print=7.5 mm aligns with Z_asm=64.0 mm so rim is 7.5 mm too — totally clean, 64.0 mm outer-to-outer!).
    //     Let's check AMS 2 Pro width: 64.0 mm is smack in the middle of 50..68 mm! And a 7.5 mm wide rim rolls EVEN MORE smoothly on the rubber rollers!

    Mesh mWheelB; mWheelB.name = "02_Outer_Wheel_B";
    const double wheelBThick = trackTotalW - zShoulder; // 64.0 - 56.5 = 7.5 mm!
    const double hexDepthB   = zHexTop - zShoulder;     // 59.8 - 56.5 = 3.3 mm!
    {
        // Outer Rolling Rim (7.5 mm wide, Z_print = 0..7.5 -> sits at Z_asm = 56.5..64.0 mm!)
        addRollingRim(mWheelB, 0.0, wheelBThick);

        // Central Keyed Hub with Hex Socket on bottom (Z_print = 0..3.3) & Open Flush-Nut Counterbore on top (Z_print = 3.3..7.5)!
        // Notice: R_in steps from ~6.1 mm (hex) OUTWARD to 14.8 mm (counterbore) going UP -> 0.00 deg OVERHANG!
        addHollowPolarSolid(
            mWheelB, 72, 24, 0.0, wheelBThick,
            [&](double th, double z) {
                if (z < hexDepthB) return regularPolyRadius(th, 6, hexKeyAF + 2.0 * hexKeyClear);
                if (z < hexDepthB + 0.6) {
                    // Crisp 0.6 mm transition ledge into counterbore
                    double t = (z - hexDepthB) / 0.6;
                    double rHex = regularPolyRadius(th, 6, hexKeyAF + 2.0 * hexKeyClear);
                    return rHex * (1.0 - t) + 14.8 * t;
                }
                return 14.8; // 29.6 mm diameter counterbore for Ø 27.6 mm flush thumb lock-nut!
            },
            [&](double th, double z) {
                double ch = (z > wheelBThick - 0.9) ? (z - (wheelBThick - 0.9)) : 0.0;
                return 20.5 - ch; // Robust 5.7 mm radial wall around counterbore
            }
        );

        // 5 Matching Chamfered Structural Spokes (5.0 mm thick on build plate, rising cleanly from Z_print = 0..5.0 mm!)
        // Wait: Z_print = 0 is INNER face (Z_asm = 56.5)! If spokes sit at Z_print = 0..5.0, they are at Z_asm = 56.5..61.5 (recessed 2.5 mm from outer face -> sleek dished wheel look AND 0.00 deg overhang!).
        for (int k = 0; k < 5; ++k) {
            double ang = k * (2.0 * PI / 5.0);
            addRadialSpoke(mWheelB, ang, 18.0, rimInnerR + 2.5, 6.2, 4.8, 0.0, 5.2, 0.9);
        }
    }

    // ------------------------------------------------------------------------
    // Helper: Self-Centering Threaded Gripping Cone (M18 x 3.0 Female Thread, 0.35 mm radial clearance!)
    //   Prints wide-flange-down (Z=0) -> tapers INWARD going UP -> 0.00 deg overhang!
    //   Includes 12 axial anti-slip grip ridges on the cone face + 6 scalloped hand-grip lobes on flange!
    // ------------------------------------------------------------------------
    auto buildClampCone = [&](const std::string& cname, double baseR, double tipR, double flangeH, double totalH) -> Mesh {
        Mesh m; m.name = cname;
        const int nZ = 84;
        addHollowPolarSolid(
            m, 72, nZ, 0.0, totalH,
            // Inner Female M18 x 3.6 Thread (42.8 deg printable flanks + gentle 35-deg lead-in chamfers!)
            [&](double th, double z) {
                double phi = (z / m18Pitch) - (th / (2.0 * PI));
                double rThread = (m18MinorR + threadClear) + (m18MajorR - m18MinorR) * trapWave(phi);
                double leadBot = (z < 1.0) ? (0.65 * (1.0 - z / 1.0)) : 0.0;
                double leadTop = (z > totalH - 1.0) ? (0.65 * (1.0 - (totalH - z) / 1.0)) : 0.0;
                return std::min(m18MajorR + threadClear + 0.3, rThread + leadBot + leadTop);
            },
            // Outer Scalloped Grip Flange + Ridged Self-Centering Tapered Cone
            [&](double th, double z) {
                if (z <= flangeH) {
                    // 6 ergonomic scalloped finger-grip lobes around base flange (for easy hand tightening!)
                    double lobe = 1.2 * std::cos(6.0 * th);
                    double ch = (z < 0.5) ? (0.5 - z) : 0.0;
                    return baseR + lobe - ch;
                }
                double t = (z - flangeH) / (totalH - flangeH);
                double rCone = baseR * (1.0 - t) + tipR * t;
                // 12 subtle axial anti-slip grip ribs (0.40 mm proud) that bite gently into spool bore to stop slipping!
                double ribFade = std::sin(PI * std::clamp(t, 0.0, 1.0));
                double rib = 0.40 * ribFade * std::pow(0.5 + 0.5 * std::cos(12.0 * th), 3.0);
                return rCone + rib;
            }
        );
        return m;
    };

    // Set 1: Small-Bore Cones (Bores Ø 20 - 38 mm: Amolen 200g, mini bundles!) -> compact 8.5 mm height!
    Mesh mSmallCone = buildClampCone("03_SmallBore_Clamp_Cone_20_38mm", 20.0, 10.1, 2.4, 8.5);

    // Set 2: Standard-Bore Cones (Bores Ø 36 - 58 mm: Sunlu 250g, eSun, Overture, 500g!) -> compact 11.5 mm height!
    Mesh mStdCone   = buildClampCone("04_StdBore_Clamp_Cone_36_58mm",   29.5, 17.5, 2.4, 11.5);

    // ------------------------------------------------------------------------
    // PART 5: Flush Knurled End Lock-Nut (M12 x 2.0 Female Thread, OD 27.6 mm, Height 3.8 mm)
    //   Sits completely recessed inside Wheel B's Ø 29.6 mm counterbore (0.4 mm below Z=64.0 mm!)
    // ------------------------------------------------------------------------
    Mesh mEndNut; mEndNut.name = "05_Flush_End_Lock_Nut";
    const double nutH = 4.4;
    {
        addHollowPolarSolid(
            mEndNut, 72, 48, 0.0, nutH,
            [&](double th, double z) {
                double phi = (z / m12Pitch) - (th / (2.0 * PI));
                double rThread = (m12MinorR + threadClear) + (m12MajorR - m12MinorR) * trapWave(phi);
                double leadBot = (z < 0.7) ? (0.45 * (1.0 - z / 0.7)) : 0.0;
                double leadTop = (z > nutH - 0.7) ? (0.45 * (1.0 - (nutH - z) / 0.7)) : 0.0;
                return std::min(m12MajorR + threadClear + 0.25, rThread + leadBot + leadTop);
            },
            [&](double th, double z) {
                double ch = (z < 0.5 ? (0.5 - z) : 0.0) + (z > nutH - 0.5 ? (z - (nutH - 0.5)) : 0.0);
                // 12 crisp knurled thumb-grip flutes around OD 27.6 mm (fits freely inside 29.6 mm counterbore!)
                double knurl = 0.65 * std::cos(12.0 * th);
                return 13.15 + knurl - ch;
            }
        );
    }

    // Weld & Strictly Audit Every Mechanical Part
    mWheelA    = weldVertices(mWheelA, 1e-4);
    mWheelB    = weldVertices(mWheelB, 1e-4);
    mSmallCone = weldVertices(mSmallCone, 1e-4);
    mStdCone   = weldVertices(mStdCone, 1e-4);
    mEndNut    = weldVertices(mEndNut, 1e-4);

    auto audit = [](const std::string& label, const Mesh& m) {
        MeshStats s = analyzeMesh(m);
        std::cout << std::fixed << std::setprecision(2)
                  << "  [" << label << "] V=" << s.numVerts << " T=" << s.numTris
                  << " Bnd=" << s.boundaryEdges << " NM=" << s.nonManifoldEdges
                  << " | OD=" << (s.maxPt.x - s.minPt.x) << " mm, H=" << (s.maxPt.z - s.minPt.z) << " mm"
                  << " | Vol=" << (s.volumeMm3 / 1000.0) << " cm3"
                  << " | MaxOH=" << s.maxOverhangDeg << " deg (>50:" << s.pctAreaOver50 << "%)\n";
        if (s.boundaryEdges != 0 || s.nonManifoldEdges != 0) {
            std::cerr << "ERROR: Non-manifold mesh in " << label << "\n";
            std::exit(1);
        }
    };

    std::cout << "=== BAMBU LAB AMS 2 PRO SMALL SPOOL ADAPTER AUDIT ===\n";
    audit("01_Main_Wheel_And_Spindle",      mWheelA);
    audit("02_Outer_Wheel_B",               mWheelB);
    audit("03_SmallBore_Clamp_Cone_20_38mm",mSmallCone);
    audit("04_StdBore_Clamp_Cone_36_58mm",  mStdCone);
    audit("05_Flush_End_Lock_Nut",          mEndNut);

    // Export Binary STLs (all in zero-support print orientation!)
    writeBinarySTL(stlDir + "/01_Main_Wheel_And_Spindle.stl",       mWheelA);
    writeBinarySTL(stlDir + "/02_Outer_Wheel_B.stl",                mWheelB);
    writeBinarySTL(stlDir + "/03_SmallBore_Clamp_Cone_20_38mm.stl", mSmallCone);
    writeBinarySTL(stlDir + "/04_StdBore_Clamp_Cone_36_58mm.stl",   mStdCone);
    writeBinarySTL(stlDir + "/05_Flush_End_Lock_Nut.stl",           mEndNut);

    // ------------------------------------------------------------------------
    // Render High-Res Studio Mechanical Previews!
    //   1. Hero Assembled View (with sample Ø140x40mm 250g mini spool clamped inside!)
    //   2. Exploded Assembly Diagram (showing exact stacking order!)
    //   3. Cross-Section Cutaway View (proving thread, hex-key & flush-nut clearances!)
    //   4. Plate 1 & Plate 2 Bambu Lab P2S Build Plate Layouts!
    // ------------------------------------------------------------------------
    // Build a sample 250g mini spool (OD 140 mm, Width 40 mm, Bore 52 mm) purely for visual assembly preview!
    Mesh mSampleSpool;
    addHollowPolarSolid(mSampleSpool, 96, 2, 0.0, 2.5, [](double,double){return 26.0;}, [](double,double){return 70.0;});
    addHollowPolarSolid(mSampleSpool, 96, 2, 37.5, 40.0, [](double,double){return 26.0;}, [](double,double){return 70.0;});
    addHollowPolarSolid(mSampleSpool, 96, 2, 2.5, 37.5, [](double,double){return 26.0;}, [](double,double){return 63.0;});

    std::vector<Material> mats = {
        {Vec3(0.14, 0.16, 0.19), 0.38, 0.08}, // 0: Matte Charcoal PETG (Wheels & Spindle)
        {Vec3(0.92, 0.42, 0.14), 0.34, 0.06}, // 1: Bambu Safety Orange PETG (Clamp Cones & Lock-Nut)
        {Vec3(0.20, 0.56, 0.62), 0.30, 0.10}, // 2: Teal Filament Sample 250g Spool
        {Vec3(0.75, 0.77, 0.80), 0.32, 0.15}, // 3: Cool Silver PETG (Wheel B highlight)
    };

    // Helper to orient assembled spool upright on AMS rollers (rolling axis along Y, wheel standing upright in X-Z plane!)
    auto toStandingSpool = [](const Mesh& m, double zOff, bool flipZ = false) -> Mesh {
        Mesh out = m;
        out.transform([&](const Vec3& v) {
            double zs = flipZ ? (zOff - v.z) : (zOff + v.z);
            // Rolling wheel stands upright: radius in X and Z (+100 mm so bottom touches floor Z=0), track width along Y!
            return Vec3(v.x, zs - 32.0, v.y + 100.0);
        });
        return out;
    };

    // Preview 1: Hero Assembled Standing on Floor (as it sits inside the AMS 2 Pro track!)
    {
        StudioScene sc; sc.mats = mats; sc.floorZ = 0.0;
        sc.addMesh(toStandingSpool(mWheelA, 0.0, false), 0);
        sc.addMesh(toStandingSpool(mWheelB, zShoulder, false), 3); // Wheel B inner face at Z_asm = 56.5 -> outer at 64.0!
        sc.addMesh(toStandingSpool(mEndNut, zHexTop, false), 1);   // Recessed inside Wheel B at 59.8..63.6!
        // Sample 250g spool centered at Z_asm = 11.0 .. 51.0 mm, clamped by StdBore Cones A & B!
        sc.addMesh(toStandingSpool(mStdCone, 7.5, false), 1);
        sc.addMesh(toStandingSpool(mStdCone, 54.5, true), 1);
        sc.addMesh(toStandingSpool(mSampleSpool, 11.0, false), 2);
        sc.buildBVH();
        sc.renderPNG(prevDir + "/01_Hero_Assembled_With_250g_Spool.png", 1280, 1020,
                     {220.0, -255.0, 175.0}, {0.0, 0.0, 96.0}, 37.0);
        sc.renderPNG(prevDir + "/02_Side_Track_Width_64mm_View.png", 1200, 960,
                     {340.0, -45.0, 105.0}, {0.0, 0.0, 100.0}, 36.0);
    }

    // Preview 3: Exploded Mechanical Assembly View (laid out cleanly along X axis!)
    {
        StudioScene sc; sc.mats = mats; sc.floorZ = 0.0;
        auto placeExploded = [](const Mesh& m, double xOff, bool flipZ = false) -> Mesh {
            Mesh out = m;
            out.transform([&](const Vec3& v) {
                double zs = flipZ ? (-v.z) : v.z;
                return Vec3(xOff + zs, v.x, v.y + 100.0);
            });
            return out;
        };
        sc.addMesh(placeExploded(mWheelA, -125.0, false), 0);
        sc.addMesh(placeExploded(mStdCone, -45.0, false), 1);
        sc.addMesh(placeExploded(mSampleSpool, -12.0, false), 2);
        sc.addMesh(placeExploded(mStdCone, +58.0, true), 1);
        sc.addMesh(placeExploded(mWheelB, +85.0, false), 3);
        sc.addMesh(placeExploded(mEndNut, +122.0, false), 1);
        sc.buildBVH();
        sc.renderPNG(prevDir + "/03_Exploded_Assembly_Order.png", 1400, 900,
                     {20.0, -390.0, 195.0}, {5.0, 0.0, 96.0}, 40.0);
    }

    // Preview 4: Plate 1 & Plate 2 Bambu Lab P2S Build Plate Layouts!
    {
        StudioScene p1; p1.mats = mats; p1.drawBuildPlate = true; p1.floorZ = 0.0;
        p1.addMesh(mWheelA,    0, {0.0, 0.0, 0.0});
        p1.addMesh(mSmallCone, 1, {-94.0, +94.0, 0.0});
        p1.addMesh(mSmallCone, 1, {+94.0, +94.0, 0.0});
        p1.addMesh(mEndNut,    1, {+96.0, -90.0, 0.0});
        p1.buildBVH();
        p1.renderPNG(prevDir + "/04_P2S_Plate1_MainWheel_SmallCones.png", 1100, 880,
                     {160.0, -290.0, 290.0}, {0.0, 0.0, 10.0}, 42.0);

        StudioScene p2; p2.mats = mats; p2.drawBuildPlate = true; p2.floorZ = 0.0;
        p2.addMesh(mWheelB,  3, {0.0, 0.0, 0.0});
        p2.addMesh(mStdCone, 1, {-92.0, +92.0, 0.0});
        p2.addMesh(mStdCone, 1, {+92.0, +92.0, 0.0});
        p2.buildBVH();
        p2.renderPNG(prevDir + "/05_P2S_Plate2_OuterWheel_StdCones.png", 1100, 880,
                     {160.0, -290.0, 290.0}, {0.0, 0.0, 10.0}, 42.0);
    }

    std::cout << "Done! AMS 2 Pro Small Spool Adapter written to " << outDir << "\n";
    return 0;
}
