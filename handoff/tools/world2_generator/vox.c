// Isometric voxel raycaster with shadowed point lights, a directional light, glass tinting and AO.
// Projection: sx = x - y + NY, sy = (x+y)/2 - z + NZ   (1 world unit = 1 px across)
#include <math.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct { float x, y, z, r, g, b, rad, size; } Light;

static int NX, NY, NZ;
static float PS = 1.f;
void set_ps(float p) { PS = p; }
static const uint8_t *G;
static const uint8_t *VIS, *BLK;
static const float *TINT, *NRM;

static inline int getv(int x, int y, int z) {
    if (x < 0 || y < 0 || z < 0 || x >= NX || y >= NY || z >= NZ) return 0;
    return G[((size_t)x * NY + y) * NZ + z];
}
static inline uint32_t hash3(uint32_t a, uint32_t b, uint32_t c) {
    uint32_t h = a * 374761393u + b * 668265263u + c * 2246822519u;
    h = (h ^ (h >> 13)) * 1274126177u; return h ^ (h >> 16);
}
static inline float rnd(uint32_t h) { return (h & 0xffffff) / 16777216.0f; }

// returns transmittance (rgb in tr), 0 if blocked
static int trace(float px, float py, float pz, float dx, float dy, float dz, float L, float *tr) {
    int ix = (int)floorf(px), iy = (int)floorf(py), iz = (int)floorf(pz);
    int sx = dx > 0 ? 1 : -1, sy = dy > 0 ? 1 : -1, sz = dz > 0 ? 1 : -1;
    float adx = fabsf(dx), ady = fabsf(dy), adz = fabsf(dz);
    float tdx = adx > 1e-6f ? 1.f / adx : 1e30f, tdy = ady > 1e-6f ? 1.f / ady : 1e30f, tdz = adz > 1e-6f ? 1.f / adz : 1e30f;
    float tmx = adx > 1e-6f ? ((sx > 0 ? (ix + 1 - px) : (px - ix)) * tdx) : 1e30f;
    float tmy = ady > 1e-6f ? ((sy > 0 ? (iy + 1 - py) : (py - iy)) * tdy) : 1e30f;
    float tmz = adz > 1e-6f ? ((sz > 0 ? (iz + 1 - pz) : (pz - iz)) * tdz) : 1e30f;
    tr[0] = tr[1] = tr[2] = 1.f;
    int last = -1;
    for (int it = 0; it < 4000; it++) {
        float t;
        if (tmx < tmy && tmx < tmz) { t = tmx; ix += sx; tmx += tdx; }
        else if (tmy < tmz) { t = tmy; iy += sy; tmy += tdy; }
        else { t = tmz; iz += sz; tmz += tdz; }
        if (t >= L) return 1;
        if (ix < -1 || iy < -1 || iz < -1 || ix > NX || iy > NY || iz > NZ) return 1;
        int m = getv(ix, iy, iz);
        if (!m) { last = -1; continue; }
        if (BLK[m]) return 0;
        if (m != last) {  // tint once per glass run
            tr[0] *= TINT[m * 3]; tr[1] *= TINT[m * 3 + 1]; tr[2] *= TINT[m * 3 + 2];
            last = m;
            if (tr[0] + tr[1] + tr[2] < 0.01f) return 0;
        }
    }
    return 1;
}

static float AOK[32][3];
static int aok_init = 0;
static void init_aok(void) {
    for (int i = 0; i < 32; i++) {
        uint32_t h = hash3(i, 7, 13);
        float u = rnd(h), v = rnd(hash3(i, 9, 2)), w = rnd(hash3(i, 3, 5));
        float th = 6.2831853f * u, z = 0.15f + 0.85f * v, r = sqrtf(1 - z * z);
        float s = 1.5f + 6.5f * w * w;
        AOK[i][0] = r * cosf(th) * s; AOK[i][1] = r * sinf(th) * s; AOK[i][2] = z * s;
    }
    aok_init = 1;
}

void render(const uint8_t *grid, int nx, int ny, int nz,
            const uint8_t *vis, const uint8_t *blk, const float *tint, const float *nrm,
            const Light *lights, int nl,
            const float *dirl,     // dx,dy,dz (towards light), r,g,b, enabled, softness
            const float *amb,      // r,g,b, skyfactor, ao strength
            int W, int H, int y0, int y1,
            uint8_t *omat, uint8_t *oface, float *opos, float *odepth, float *olight) {
    NX = nx; NY = ny; NZ = nz; G = grid; VIS = vis; BLK = blk; TINT = tint; NRM = nrm;
    if (!aok_init) init_aok();
    #pragma omp parallel for schedule(dynamic, 4)
    for (int py = y0; py < y1; py++) {
        for (int px = 0; px < W; px++) {
            size_t o = (size_t)(py - y0) * W + px;
            omat[o] = 0; oface[o] = 0; odepth[o] = -1e9f;
            olight[o * 3] = olight[o * 3 + 1] = olight[o * 3 + 2] = 0;
            float a = (px + 0.5f) * PS - NY, b = (py + 0.5f) * PS - NZ;
            float z0 = (float)NZ, s = b + z0;
            float x0 = (a + 2 * s) * 0.5f, yy0 = (2 * s - a) * 0.5f;
            float t0 = 0; if (x0 - NX > t0) t0 = x0 - NX; if (yy0 - NY > t0) t0 = yy0 - NY;
            float x = x0 - t0, y = yy0 - t0, z = z0 - t0;
            if (x < 0 || y < 0 || z < 0) continue;
            int ix = (int)floorf(x), iy = (int)floorf(y), iz = (int)floorf(z);
            float tmx = x - ix, tmy = y - iy, tmz = z - iz;
            int hit = 0, face = 0, m = 0; float th = 0;
            for (int it = 0; it < 8000; it++) {
                if (tmx <= tmy && tmx <= tmz) { th = tmx; ix--; tmx += 1; face = 0; }
                else if (tmy <= tmz) { th = tmy; iy--; tmy += 1; face = 1; }
                else { th = tmz; iz--; tmz += 1; face = 2; }
                if (ix < 0 || iy < 0 || iz < 0) break;
                m = getv(ix, iy, iz);
                if (m && VIS[m]) { hit = 1; break; }
            }
            if (!hit) continue;
            float hx = x - th, hy = y - th, hz = z - th;
            omat[o] = (uint8_t)m; oface[o] = (uint8_t)face;
            opos[o * 3] = hx; opos[o * 3 + 1] = hy; opos[o * 3 + 2] = hz;
            odepth[o] = hx + hy + hz;
            float n[3] = {0, 0, 0}; n[face] = 1;
            if (NRM[m * 3] != 0 || NRM[m * 3 + 1] != 0 || NRM[m * 3 + 2] != 0) { n[0] = NRM[m * 3]; n[1] = NRM[m * 3 + 1]; n[2] = NRM[m * 3 + 2]; }
            // start point just outside the surface (use face normal, not override)
            float fn[3] = {0, 0, 0}; fn[face] = 1;
            float sx0 = hx + fn[0] * 0.05f, sy0 = hy + fn[1] * 0.05f, sz0 = hz + fn[2] * 0.05f;
            // ambient occlusion
            int occ = 0;
            for (int k = 0; k < 32; k++) {
                float ox = AOK[k][0], oy = AOK[k][1], oz = AOK[k][2];
                float d[3];
                // rotate kernel (+z hemisphere) onto face normal
                if (face == 2) { d[0] = ox; d[1] = oy; d[2] = oz; }
                else if (face == 0) { d[0] = oz; d[1] = ox; d[2] = oy; }
                else { d[0] = ox; d[1] = oz; d[2] = oy; }
                int vx = (int)floorf(sx0 + fn[0] * 0.5f + d[0]), vy = (int)floorf(sy0 + fn[1] * 0.5f + d[1]), vz = (int)floorf(sz0 + fn[2] * 0.5f + d[2]);
                int mm = getv(vx, vy, vz);
                if (mm && BLK[mm]) occ++;
            }
            float ao = 1.f - amb[4] * occ / 32.f;
            float sky = 1.f - amb[3] + amb[3] * (0.55f + 0.45f * n[2]);
            float L[3] = {amb[0] * ao * sky, amb[1] * ao * sky, amb[2] * ao * sky};
            float tr[3];
            for (int li = 0; li < nl; li++) {
                const Light *l = &lights[li];
                float cx = l->x - sx0, cy = l->y - sy0, cz = l->z - sz0;
                float dc = sqrtf(cx * cx + cy * cy + cz * cz);
                if (dc < l->rad * 1.6f) {   // soft bounce fill, unshadowed
                    float ff = 1 - dc / (l->rad * 1.6f); float nd = (n[0] * cx + n[1] * cy + n[2] * cz) / (dc + 1e-3f);
                    float kb = 0.06f * ff * ff * (0.6f + 0.4f * nd);
                    L[0] += l->r * kb; L[1] += l->g * kb; L[2] += l->b * kb;
                }
                if (dc > l->rad + l->size) continue;
                int ns = l->size > 0.5f ? 3 : 1;
                for (int si = 0; si < ns; si++) {
                    uint32_t h = hash3(px, py, li * 7 + si);
                    float jx = (rnd(h) - .5f) * l->size, jy = (rnd(hash3(h, 1, 2)) - .5f) * l->size, jz = (rnd(hash3(h, 3, 4)) - .5f) * l->size;
                    float lx = l->x + jx - sx0, ly = l->y + jy - sy0, lz = l->z + jz - sz0;
                    float d = sqrtf(lx * lx + ly * ly + lz * lz);
                    if (d > l->rad || d < 1e-3f) continue;
                    lx /= d; ly /= d; lz /= d;
                    float ndl = n[0] * lx + n[1] * ly + n[2] * lz;
                    if (ndl <= 0) continue;
                    float f = 1 - d / l->rad; float q = d / (0.5f * l->rad);
                    float att = f * sqrtf(f) / (1 + q * q);
                    if (!trace(sx0, sy0, sz0, lx, ly, lz, d - 0.5f, tr)) continue;
                    float k = ndl * att / ns;
                    L[0] += l->r * k * tr[0]; L[1] += l->g * k * tr[1]; L[2] += l->b * k * tr[2];
                }
            }
            if (dirl[6] > 0) {
                uint32_t h = hash3(px, py, 99);
                float dx = dirl[0] + (rnd(h) - .5f) * dirl[7], dy = dirl[1] + (rnd(hash3(h, 5, 6)) - .5f) * dirl[7], dz = dirl[2];
                float dl = sqrtf(dx * dx + dy * dy + dz * dz); dx /= dl; dy /= dl; dz /= dl;
                float ndl = n[0] * dx + n[1] * dy + n[2] * dz;
                if (ndl > 0 && trace(sx0, sy0, sz0, dx, dy, dz, 3000.f, tr)) {
                    L[0] += dirl[3] * ndl * tr[0]; L[1] += dirl[4] * ndl * tr[1]; L[2] += dirl[5] * ndl * tr[2];
                }
            }
            olight[o * 3] = L[0]; olight[o * 3 + 1] = L[1]; olight[o * 3 + 2] = L[2];
        }
    }
}

// volumetric light shafts: march along each view ray, accumulate directional-light visibility (for window shafts / lamp haze)
void shafts(int W, int H, int y0, int y1, const float *dirl, const Light *lights, int nl, float step, float *out) {
    #pragma omp parallel for schedule(dynamic, 4)
    for (int py = y0; py < y1; py++) {
        for (int px = 0; px < W; px++) {
            size_t o = (size_t)(py - y0) * W + px;
            float a = (px + 0.5f) * PS - NY, b = (py + 0.5f) * PS - NZ;
            float z0 = (float)NZ, s = b + z0;
            float x0 = (a + 2 * s) * 0.5f, yy0 = (2 * s - a) * 0.5f;
            float t0 = 0; if (x0 - NX > t0) t0 = x0 - NX; if (yy0 - NY > t0) t0 = yy0 - NY;
            float acc[3] = {0, 0, 0}; float tr[3];
            float jit = rnd(hash3(px, py, 777)) * step;
            for (float t = t0 + jit; ; t += step) {
                float x = x0 - t, y = yy0 - t, z = z0 - t;
                if (x < 0 || y < 0 || z < 0) break;
                int m = getv((int)x, (int)y, (int)z);
                if (m && VIS[m]) break;
                if (dirl[6] > 0 && trace(x, y, z, dirl[0], dirl[1], dirl[2], 3000.f, tr)) {
                    acc[0] += dirl[3] * tr[0] * step; acc[1] += dirl[4] * tr[1] * step; acc[2] += dirl[5] * tr[2] * step;
                }
                for (int li = 0; li < nl; li++) {
                    const Light *l = &lights[li];
                    float lx = l->x - x, ly = l->y - y, lz = l->z - z;
                    float d2 = lx * lx + ly * ly + lz * lz, r = l->rad * 0.45f;
                    if (d2 > r * r) continue;
                    float f = 1 - sqrtf(d2) / r; f = f * f * f;
                    acc[0] += l->r * f * step * 0.5f; acc[1] += l->g * f * step * 0.5f; acc[2] += l->b * f * step * 0.5f;
                }
            }
            out[o * 3] = acc[0]; out[o * 3 + 1] = acc[1]; out[o * 3 + 2] = acc[2];
        }
    }
}
