/*
 * CELLULOID 86 v3 — Build-time StateMap-PAQ Encoder (bit-exact twin of src/loader.s).
 *
 * StateMap-PAQ v3-Lean:
 *   - 20 byte-context masks (0..9 contiguous + 10 sparse), 24 x86/AVX2 packed contexts + nib3,
 *     4 slim text contexts, 8 indirect byte contexts (ictab[256K]), bh_bits=21
 *   - Per-model uncapped float32 StateMap (flat 0.5f / 1.0f init)
 *   - 4-mixer exact scalar IEEE-754 float32 dot/Adagrad (lr=0.16f, eps=7.0f)
 *   - Direct 32-bin uncapped APM (n0=7.0f, 50/50 blend, shared StateMap update)
 *   - Exact x87 80-bit long double init_tables (100% bit-exact with src/loader.s)
 *
 * Usage:
 *   pack_cm <c0.text> <c0.bin> <c0.str> <c1.text> <c1.bin> <c1.str> <c2.raw> <out_dir>
 */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <math.h>

#define CM_BH_BITS 21
#define MAX_FEAT   64
#define N_IC       8

float g_st_tab[4096], g_sq_tab[4096];

void cm_init_tables(void) {
    for (int i = 0; i < 4096; i++) {
        long double num = (long double)(2 * i + 1);
        long double den = (long double)(8191 - 2 * i);
        g_st_tab[i] = (float)logl(num / den);
        long double x = (long double)(2048 - i) / 256.0L;
        g_sq_tab[i] = (float)(1.0L / (1.0L + expl(x)));
    }
}

static inline float cm_stretch(float p) {
    int i = (int)(p * 4096.0f);
    if (i < 0) i = 0;
    if (i > 4095) i = 4095;
    return g_st_tab[i];
}
static inline float cm_squash(float x) {
    int i = (int)(x * 256.0f) + 2048;
    if (i < 0) i = 0;
    if (i > 4095) i = 4095;
    return g_sq_tab[i];
}
static inline uint32_t h32(uint32_t x) {
    x ^= x >> 16; x *= 0x85ebca6bu;
    x ^= x >> 13; x *= 0xc2b2ae35u;
    x ^= x >> 16; return x;
}

typedef struct {
    uint8_t state, rem, imm_len, rex, vex, vmap, op, op2;  /* 0..7 */
    uint8_t modrm, p66, prev_op[3], pst, modrm_m, pad0;    /* 8..15 */
    uint8_t prev_st[9], pad1[3];                           /* 16..27 */
} X86St;

void cm_x86_feed(X86St *st, uint8_t b) {
    st->prev_st[st->state] = b;
    int s = st->state;
    if (s == 0) {
        if ((b & 0xF0) == 0x40 || b == 0x66 || (b & 0xFE) == 0xF2) {
            if (b == 0x66) st->p66 = 1;
            st->rex = b; return;
        }
        if ((b & 0xFE) == 0xC4) { st->vex = b; st->vmap = 1; st->state = (b == 0xC4) ? 6 : 8; return; }
        if (b == 0x0F) { st->op = b; st->vmap = 1; st->state = 7; return; }
        st->op = b; st->op2 = 0; st->vmap = 0; st->imm_len = 0;
        st->prev_op[2] = st->prev_op[1]; st->prev_op[1] = st->prev_op[0]; st->prev_op[0] = b;
        int i4 = st->p66 ? 2 : 4;
        if ((b & 0xFE) == 0xE8) { st->state = 4; st->rem = 4; return; }
        if ((b & 0xF0) == 0x70 || b == 0xEB || b == 0xE2 || (b & 0xC7) == 0x04 || b == 0xA8) { st->state = 5; st->rem = 1; return; }
        if ((b & 0xF8) == 0xB8) { st->state = 5; st->rem = (st->rex & 8) ? 8 : i4; return; }
        if ((b & 0xC7) == 0x05 || b == 0xA9) { st->state = 5; st->rem = i4; return; }
        if ((b & 0xF0) == 0x50 || b == 0xC3 || b == 0x99 || b == 0xFC || b == 0xF5 || (b >= 0xA4 && b <= 0xAF)) {
            st->rex = 0; st->vex = 0; st->p66 = 0; return;
        }
        if (b == 0x83 || b == 0x6B || (b & 0xFE) == 0xC0 || b == 0xC6 || b == 0x80) st->imm_len = 1;
        else if (b == 0x81 || b == 0x69 || b == 0xC7) st->imm_len = i4;
        st->state = 2;
    } else if (s == 6) { st->vmap = b & 31; st->state = 8; }
    else if (s == 8) { st->rex = b; st->state = 7; }
    else if (s == 7) {
        st->op2 = b; st->imm_len = 0;
        st->prev_op[2] = st->prev_op[1]; st->prev_op[1] = st->prev_op[0]; st->prev_op[0] = b;
        if (!st->vex && st->vmap == 1 && (b & 0xF0) == 0x80) { st->state = 4; st->rem = 4; return; }
        if (st->vmap == 1 && (b == 0x05 || b == 0x77 || (b & 0xF8) == 0xC8)) {
            st->state = 0; st->rex = 0; st->vex = 0; st->p66 = 0; return;
        }
        if (st->vmap == 3 || (st->vmap == 1 && (b == 0xC2 || b == 0xC6 || (b & 0xFC) == 0x70 || b == 0xBA || b == 0xA4 || b == 0xAC)))
            st->imm_len = 1;
        st->state = 2;
    } else if (s == 2) {
        st->modrm = b; int mod = b >> 6, rm = b & 7;
        if (st->vmap == 0 && (st->op & 0xFE) == 0xF6 && ((b >> 3) & 7) == 0)
            st->imm_len = (st->op & 1) ? (st->p66 ? 2 : 4) : 1;
        int disp = (mod == 0 && rm == 5) ? 4 : (mod == 1 ? 1 : (mod == 2 ? 4 : 0));
        if (mod != 3 && rm == 4) { st->state = 3; st->rem = disp; return; }
        if (disp) { st->state = 4; st->rem = disp; return; }
        if (st->imm_len) { st->state = 5; st->rem = st->imm_len; return; }
        st->state = 0; st->rex = 0; st->vex = 0; st->p66 = 0;
    } else if (s == 3) {
        int disp = st->rem;
        if (disp) { st->state = 4; st->rem = disp; return; }
        if (st->imm_len) { st->state = 5; st->rem = st->imm_len; return; }
        st->state = 0; st->rex = 0; st->vex = 0; st->p66 = 0;
    } else {
        if (--st->rem == 0) {
            if (s == 4 && st->imm_len) { st->state = 5; st->rem = st->imm_len; }
            else { st->state = 0; st->rex = 0; st->vex = 0; st->p66 = 0; }
        }
    }
}

void cm_x86_bcj(uint8_t *buf, int n, uint32_t base_vaddr, int inv) {
    X86St xs; memset(&xs, 0, sizeof(xs));
    for (int i = 0; i < n; i++) {
        int is_rel = (xs.state == 4 && xs.rem == 4 &&
                      ((xs.vmap == 0 && (xs.op & 0xFE) == 0xE8) ||
                       (!xs.vex && xs.vmap == 1 && (xs.op2 & 0xF0) == 0x80) ||
                       ((xs.modrm & 0xC7) == 0x05)));
        if (is_rel && i + 4 <= n) {
            uint32_t off = base_vaddr + (uint32_t)(i + 4 + xs.imm_len);
            if (!inv) {
                uint32_t v; memcpy(&v, buf + i, 4); uint32_t t = v + off;
                buf[i] = t >> 24; buf[i+1] = t >> 16; buf[i+2] = t >> 8; buf[i+3] = t;
            } else {
                uint32_t t = ((uint32_t)buf[i]<<24)|((uint32_t)buf[i+1]<<16)|((uint32_t)buf[i+2]<<8)|buf[i+3];
                uint32_t v = t - off; memcpy(buf + i, &v, 4);
            }
        }
        cm_x86_feed(&xs, buf[i]);
    }
}

typedef struct { uint8_t tag[4], st[4]; } Bh;
static uint8_t *bh_get(Bh *t, uint32_t mask, uint32_t key) {
    uint32_t h = h32(key); Bh *b = &t[h & mask]; uint8_t tg = (uint8_t)(h >> 24); if (!tg) tg = 1;
    for (int k = 0; k < 4; k++) if (b->tag[k] == tg) return &b->st[k];
    for (int k = 0; k < 4; k++) if (!b->tag[k]) { b->tag[k] = tg; b->st[k] = 0; return &b->st[k]; }
    int ev = (h >> 20) & 3; b->tag[ev] = tg; b->st[ev] = 0; return &b->st[ev];
}

typedef struct { uint32_t lo, hi, code; uint8_t *p; } RC;
static int rc_bit(RC *rc, uint32_t p12, int enc, int bit) {
    if (p12 < 1) p12 = 1; if (p12 > 4095) p12 = 4095;
    uint32_t mid = rc->lo + (uint32_t)(((uint64_t)(rc->hi - rc->lo) * p12) >> 12);
    if (!enc) bit = (rc->code <= mid);
    if (bit) rc->hi = mid; else rc->lo = mid + 1;
    while (((rc->lo ^ rc->hi) & 0xFF000000u) == 0) {
        if (enc) *rc->p++ = (uint8_t)(rc->hi >> 24);
        else rc->code = (rc->code << 8) | *rc->p++;
        rc->lo <<= 8; rc->hi = (rc->hi << 8) | 0xFFu;
    }
    return bit;
}

/* Masks 0..9 are (1u<<k)-1; masks 10..19 are sparse lag masks */
static const uint8_t SPARSE_MASKS[10] = { 0x02,0x04,0x05,0x06,0x09,0x0A,0x0B,0x0D,0x15,0x13 };
/* Leading byte is always 0 (XS_STATE); 28=b[0], 29=b[1] (S_B = S_XS + 28) */
static const uint8_t X86_PACK3[24][3] = {
    {5,6,7}, {10,11,12}, {6,8,1}, {4,3,10}, {13,14,6},
    {7,8,1}, {1,28,13},  {1,5,28}, {6,28,10}, {13,28,10},
    {7,3,5}, {7,14,10}, {4,7,28}, {8,28,10}, {10,11,28}, {3,5,28},
    {7,8,28}, {3,7,14}, {14,28,29}, {2,7,28}, {5,7,14}, {3,8,1}, {4,5,7}, {6,7,28}
};

typedef struct { float w[16][256][MAX_FEAT], g[16][256][MAX_FEAT]; } GMode;

size_t cm_spaq_codec(uint8_t *buf, int n, int warm_n, const int *se, const uint8_t *sm, int ns,
                     uint8_t *stream, int enc) {
    uint32_t bmask = (1u << CM_BH_BITS) - 1;
    Bh *bh = calloc(1u << CM_BH_BITS, sizeof(Bh));
    GMode *ms_all = calloc(3, sizeof(GMode));
    float (*smap)[256] = malloc(MAX_FEAT * 256 * sizeof(float));
    float (*smap_n)[256] = malloc(MAX_FEAT * 256 * sizeof(float));
    for (int m = 0; m < MAX_FEAT; m++)
        for (int s = 0; s < 256; s++) { smap[m][s] = 0.5f; smap_n[m][s] = 1.0f; }

    uint8_t *ictab = calloc(1 << 18, sizeof(uint8_t));

    RC rc = { 0, 0xFFFFFFFFu, 0, stream };
    if (!enc) for (int i = 0; i < 4; i++) rc.code = (rc.code << 8) | *rc.p++;

    uint32_t wcur = 0, wprev = 0, sec = 0;
    int str_idx = 0, col = 0, seg = 0;
    uint8_t cb = 0;
    X86St xs; memset(&xs, 0, sizeof(xs));

    for (int i = 0; i < n; i++) {
        while (seg < ns && i >= se[seg]) {
            seg++; memset(&xs, 0, sizeof(xs));
            str_idx = col = 0; wcur = wprev = 0; sec = 0; cb = 0;
        }
        int mode = sm[seg];
        GMode *ms = &ms_all[mode];
        uint8_t b[9]; for (int k = 0; k < 9; k++) b[k] = (i > k) ? buf[i - 1 - k] : 0;

        uint32_t ctx[MAX_FEAT]; memset(ctx, 0, sizeof(ctx));
        for (int k = 0; k < 20; k++) {
            uint32_t mask = (k < 10) ? ((1u << k) - 1u) : (uint32_t)SPARSE_MASKS[k - 10];
            uint32_t h = (uint32_t)(1 + mode * 17 + k * 127);
            for (int j = 0; j < 9; j++) if (mask & (1u << j)) {
                uint8_t v = (mode == 2 && j >= col) ? 0 : b[j];
                h = h32(h * 127u + v + 1);
            }
            ctx[k] = h;
        }
        int base_nc = (mode == 0) ? 54 : (mode == 2 ? 50 : 25);

        if (mode == 2) {
            uint32_t sg = (uint32_t)((uint8_t)(str_idx >> 4));
            sec = (uint32_t)((sg >= 1) + (sg >= 2) + (sg >= 10) + (sg >= 26));
            cb = (uint8_t)((col < 4) ? col : (col < 16) ? (4 + (col >> 2)) : 8);
            uint32_t keys[6] = {
                sec ^ 188u,
                sg ^ 208u,
                ((sec << 8) | (uint32_t)col) ^ 228u,
                ((sg << 8) | (uint32_t)cb) ^ 248u,
                wcur ^ 268u,
                wprev ^ 288u,
            };
            for (int a = 0; a < 6; a++)
                for (int k = 0; k < 5; k++)
                    ctx[20 + a * 5 + k] = h32(ctx[k] ^ keys[a]);
        } else if (mode == 0) {
            uint32_t k0 = (((uint32_t)xs.rem << 8) | xs.state) ^ 188u;
            uint32_t k1 = (((uint32_t)xs.vex << 16) | ((uint32_t)xs.rex << 8) | xs.state) ^ 208u;
            for (int k = 0; k < 5; k++) ctx[20 + k] = h32(ctx[k] ^ k0);
            for (int k = 0; k < 5; k++) ctx[25 + k] = h32(ctx[k] ^ k1);
            xs.pst = xs.prev_st[xs.state];
            xs.modrm_m = xs.modrm & 0xC7;
            uint8_t xf[40]; memcpy(xf, &xs, 28); memcpy(xf + 28, b, 9);
            for (int k = 0; k < 24; k++) {
                uint32_t v = ((uint32_t)xf[0] << 24) | ((uint32_t)xf[X86_PACK3[k][0]] << 16)
                           | ((uint32_t)xf[X86_PACK3[k][1]] << 8) | (uint32_t)xf[X86_PACK3[k][2]];
                ctx[30 + k] = h32(v);
            }
        } else {
            uint32_t k0 = (uint32_t)(i & 1) ^ 188u;
            for (int k = 0; k < 5; k++) ctx[20 + k] = h32(ctx[k] ^ k0);
        }

        uint32_t ic_h[N_IC];
        for (int k = 0; k < N_IC; k++) {
            int si = base_nc - 1 - k;
            ic_h[k] = ctx[si] & 0x3FFFFu;
            uint32_t pv = ictab[ic_h[k]];
            if (k >= (N_IC >> 1)) pv |= ((uint32_t)b[0] << 8);
            ctx[base_nc + k] = h32(pv ^ (uint32_t)((N_IC - k) * 97u));
        }
        int use_nc = base_nc + N_IC;

        int c0 = 1;
        uint8_t cur = enc ? buf[i] : 0;
        for (int bit = (mode == 2 ? 6 : 7); bit >= 0; bit--) {
            float x[MAX_FEAT]; memset(x, 0, sizeof(x)); uint8_t *stp[MAX_FEAT];
            for (int m = 0; m < use_nc; m++) {
                uint8_t *p = bh_get(bh, bmask, ctx[m] * 31u + c0 + m * 97u);
                stp[m] = p;
                x[m] = cm_stretch(smap[m][*p]);
            }
            x[MAX_FEAT - 1] = 1.0f;

            int c0_b = (mode == 0) ? (xs.state & 7) : ((mode == 2) ? (cb & 7) : ((b[0] >> 5) & 7));
            int cm[6] = {
                (c0_b * 4 + (b[0] >> 6)) * 8 + bit,
                c0 & 255,
                (mode == 0) ? ((xs.state & 7)*4 + (xs.rem & 3)) : ((mode == 2) ? ((int)(sec & 7)*8 + ((b[0]>>4)&7)) : ((b[0]>>3)&31)),
                (b[1] & 0xF8) | bit,
                (b[0] & 31) * 8 + bit,
                (b[0] & 0xE0) | ((b[1] >> 3) & 0x1C) | (b[2] >> 6),
            };

            /* Exact scalar left-to-right IEEE-754 float32 6-base + 6-cascaded meta-mixer */
            float mvb[13], sum = 0.0f;
            float *mv = mvb + 1;
            mvb[0] = 1.0f;
            for (int k = 0; k < 6; k++) {
                float acc = 0.0f;
                const float *wk = ms->w[k][cm[k]];
                for (int m = 0; m < MAX_FEAT; m++) acc += wk[m] * x[m];
                mv[k] = acc; sum += acc;
            }
            float sx = sum * (1.0f / 6.0f);
            for (int k = 6; k < 12; k++) {
                float acc = 0.0f;
                const float *wk = ms->w[k][cm[k - 6]];
                for (int m = 0; m < 7; m++) acc += wk[m] * mvb[m];
                sx += acc;
                mv[k] = sx;
            }
            float p = cm_squash(sx);
            uint32_t p12 = (uint32_t)(p * 4096.0f + 0.5f);

            int y = (i < warm_n) ? ((buf[i] >> bit) & 1) : rc_bit(&rc, p12, enc, (cur >> bit) & 1);
            if (!enc && i >= warm_n) cur = (uint8_t)((cur << 1) | y);

            float yf = (float)y;
            for (int k = 11; k >= 0; k--) {
                int is_m = (k >= 6);
                int nf = is_m ? 7 : MAX_FEAT;
                const float *fv = is_m ? mvb : x;
                float lr = is_m ? 0.007f : 0.11f;
                int row = cm[is_m ? (k - 6) : k];
                float ek = yf - cm_squash(mv[k]);
                float *wk = ms->w[k][row], *gk = ms->g[k][row];
                for (int m = nf - 1; m >= 0; m--) {
                    float gr = ek * fv[m];
                    gk[m] += gr * gr;
                    wk[m] += lr * (gr / sqrtf(gk[m] + 3.0f));
                }
            }
            for (int m = 0; m < use_nc; m++) {
                uint8_t s = *stp[m];
                float sn = smap_n[m][s] + 1.0f;
                smap_n[m][s] = sn;
                float sp = smap[m][s];
                smap[m][s] = sp + (yf - sp) / sn;
                int c0s = s & 15, c1s = s >> 4;
                if (y) { if (c1s < 15) c1s++; else if (c0s > 1) c0s >>= 1; if (c0s > 2) c0s = (c0s + 1) >> 1; }
                else   { if (c0s < 15) c0s++; else if (c1s > 1) c1s >>= 1; if (c1s > 2) c1s = (c1s + 1) >> 1; }
                *stp[m] = (uint8_t)((c1s << 4) | c0s);
            }
            c0 = (c0 << 1) | y;
        }
        if (!enc && i >= warm_n) buf[i] = cur;
        uint8_t sb = buf[i];
        for (int k = 0; k < N_IC; k++) ictab[ic_h[k]] = sb;
        if (mode == 0) cm_x86_feed(&xs, sb);
        else if (!sb) { str_idx++; col = 0; if (wcur) { wprev = wcur; wcur = 0; } }
        else { col++; if ((sb|32) >= 'a' && (sb|32) <= 'z') wcur = wcur*31u + (sb|32); else if (wcur) { wprev = wcur; wcur = 0; } }
    }
    if (enc) for (int i = 0; i < 4; i++) { *rc.p++ = (uint8_t)(rc.lo >> 24); rc.lo <<= 8; }
    size_t sz = (size_t)(rc.p - stream);
    free(bh); free(ms_all); free(smap); free(smap_n); free(ictab);
    return sz;
}

#ifndef CM_LIBRARY_ONLY
static uint8_t *rd_file(const char *p, int *len) {
    FILE *f = fopen(p, "rb");
    if (!f) { perror(p); exit(1); }
    fseek(f, 0, SEEK_END); *len = (int)ftell(f); rewind(f);
    uint8_t *b = malloc(*len ? *len : 1);
    if (*len && fread(b, 1, *len, f) != (size_t)*len) { perror(p); exit(1); }
    fclose(f); return b;
}
static void wr_file(const char *p, const uint8_t *b, size_t n) {
    FILE *f = fopen(p, "wb");
    if (!f || fwrite(b, 1, n, f) != n) { perror(p); exit(1); }
    fclose(f);
}

/* ================================================================== */
/* Stage-0 Optimal NRV-S5 Compressor + Exact Bitstream Verifier        */
/* ================================================================== */
static inline int s0_ss11_bits(int v) { return 2 * (31 - __builtin_clz(v)); }
static inline int s0_len_bits(int l)  { return l == 2 ? 1 : (l == 3 ? 2 : 2 + s0_ss11_bits(l - 2)); }

typedef struct { uint8_t *out; int len, bit_pos, bits_left; } S0BitW;
static inline void s0_putbit(S0BitW *w, int b) {
    if (w->bits_left == 0) { w->bit_pos = w->len++; w->out[w->bit_pos] = 0; w->bits_left = 8; }
    w->bits_left--;
    if (b) w->out[w->bit_pos] |= (uint8_t)(1u << w->bits_left);
}
static inline void s0_putss11(S0BitW *w, int v) {
    int k = 31 - __builtin_clz(v);
    for (int j = k - 1; j >= 0; j--) {
        s0_putbit(w, (v >> j) & 1);
        s0_putbit(w, j == 0 ? 1 : 0);
    }
}

static int s0_compress_nrv5(const uint8_t *in, int n, uint8_t *out) {
    enum { KMAX = 64 };
    typedef struct { int off, cost, prev_pos, prev_k, len; } St;
    St (*st)[KMAX] = calloc((size_t)(n + 1), sizeof(*st));
    int *nst = calloc((size_t)(n + 1), sizeof(int));
    st[0][0] = (St){1, 0, -1, -1, 0}; nst[0] = 1;

    #define ADD_ST(POS, OFF, COST, PPOS, PK, LEN) do { \
        int _p = (POS), _o = (OFF), _c = (COST), _k = nst[_p], _f = -1; \
        for (int _j = 0; _j < _k; _j++) if (st[_p][_j].off == _o) { _f = _j; break; } \
        if (_f >= 0) { \
            if (_c < st[_p][_f].cost) st[_p][_f] = (St){_o, _c, (PPOS), (PK), (LEN)}; \
        } else if (_k < KMAX) { \
            st[_p][_k] = (St){_o, _c, (PPOS), (PK), (LEN)}; nst[_p] = _k + 1; \
        } else { \
            int _w = 0; for (int _j = 1; _j < KMAX; _j++) if (st[_p][_j].cost > st[_p][_w].cost) _w = _j; \
            if (_c < st[_p][_w].cost) st[_p][_w] = (St){_o, _c, (PPOS), (PK), (LEN)}; \
        } \
    } while (0)

    for (int i = 0; i < n; i++) {
        int gmin = 1000000000, gbest = 0;
        for (int j = 0; j < nst[i]; j++)
            if (st[i][j].cost < gmin) { gmin = st[i][j].cost; gbest = j; }
        for (int j = 0; j < nst[i]; j++) {
            if (st[i][j].cost <= gmin + 24)
                ADD_ST(i + 1, st[i][j].off, st[i][j].cost + 9, i, j, 0);
            int o = st[i][j].off;
            if (o <= i && in[i] == in[i - o]) {
                int ml = 1; while (i + ml < n && in[i + ml] == in[i - o + ml]) ml++;
                for (int l = 2; l <= ml; l++)
                    ADD_ST(i + l, o, st[i][j].cost + 3 + s0_len_bits(l), i, j, -l); /* negative = rep */
            }
        }
        for (int p = 0; p < i; p++) {
            if (in[p] != in[i]) continue;
            int ml = 1; while (i + ml < n && in[p + ml] == in[i + ml]) ml++;
            if (ml < 2) continue;
            int d = i - p;
            int dc = 1 + s0_ss11_bits(3 + ((d - 1) >> 5)) + 5;
            for (int l = 2; l <= ml; l++)
                ADD_ST(i + l, d, gmin + dc + s0_len_bits(l), i, gbest, l);
        }
    }
    #undef ADD_ST

    int best_k = 0;
    for (int j = 1; j < nst[n]; j++) if (st[n][j].cost < st[n][best_k].cost) best_k = j;

    typedef struct { int len, off; uint8_t lit; } Tok;
    Tok *toks = malloc((size_t)(n + 1) * sizeof(Tok));
    int nt = 0, cp = n, ck = best_k;
    while (cp > 0) {
        St s = st[cp][ck];
        toks[nt++] = (Tok){s.len, s.off, s.len == 0 ? in[s.prev_pos] : 0};
        cp = s.prev_pos; ck = s.prev_k;
    }

    S0BitW w = {out, 0, 0, 0};
    for (int ti = nt - 1; ti >= 0; ti--) {
        int l = toks[ti].len, d = toks[ti].off;
        if (l == 0) {
            s0_putbit(&w, 1);
            w.out[w.len++] = toks[ti].lit;
        } else {
            s0_putbit(&w, 0);
            if (l < 0) {
                l = -l;
                s0_putss11(&w, 2);
            } else {
                s0_putss11(&w, 3 + ((d - 1) >> 5));
                int lo = (d - 1) & 31;
                for (int b = 4; b >= 0; b--) s0_putbit(&w, (lo >> b) & 1);
            }
            if (l == 2) s0_putbit(&w, 0);
            else if (l == 3) { s0_putbit(&w, 1); s0_putbit(&w, 0); }
            else { s0_putbit(&w, 1); s0_putbit(&w, 1); s0_putss11(&w, l - 2); }
        }
    }

    /* Exact bit-level decode simulation matching src/stage0.s */
    uint8_t *dec = calloc((size_t)n, 1);
    int sp = 0, dp = 0, last_off = 1;
    uint8_t bb = 0x80;
    #define GETBIT(R) do { \
        int _c = (bb >> 7) & 1; bb = (uint8_t)(bb << 1); \
        if (bb == 0) { uint8_t _nb = out[sp++]; _c = (_nb >> 7) & 1; bb = (uint8_t)((_nb << 1) | 1); } \
        (R) = _c; \
    } while (0)
    #define GETSS11(V) do { int _v = 1, _b, _s; do { GETBIT(_b); _v = (_v << 1) | _b; GETBIT(_s); } while (!_s); (V) = _v; } while (0)
    while (dp < n) {
        int f; GETBIT(f);
        if (f) {
            dec[dp++] = out[sp++];
        } else {
            int mo; GETSS11(mo);
            if (mo != 2) {
                int v = mo - 3;
                for (int k = 0; k < 5; k++) { int b; GETBIT(b); v = (v << 1) | b; }
                last_off = v + 1;
            }
            int len = 2, b;
            GETBIT(b);
            if (b) {
                len = 3; GETBIT(b);
                if (b) { int v; GETSS11(v); len = v + 2; }
            }
            for (int k = 0; k < len; k++) { dec[dp] = dec[dp - last_off]; dp++; }
        }
    }
    #undef GETBIT
    #undef GETSS11
    if (dp != n || sp != w.len || memcmp(dec, in, (size_t)n) != 0) {
        fprintf(stderr, "ERROR: Stage-0 NRV-S5 round-trip mismatch! dp=%d/%d sp=%d/%d\n", dp, n, sp, w.len);
        exit(1);
    }
    free(dec); free(toks); free(st); free(nst);
    return w.len;
}

int main(int argc, char **argv) {
    if (argc == 4 && strcmp(argv[1], "--s0") == 0) {
        int n; uint8_t *in = rd_file(argv[2], &n);
        uint8_t *flt = calloc(4096, 1);
        memcpy(flt, in, (size_t)n);
        for (int i = 0; i + 4 < n; i++) {
            if (flt[i] == 0xE8) {
                uint32_t v; memcpy(&v, flt + i + 1, 4);
                uint32_t t = v + (0x480000u + (uint32_t)i + 1u);
                if ((t >> 16) == 0x0048u) { memcpy(flt + i + 1, &t, 4); i += 4; }
            }
        }
        /* Verify exact byte-by-byte repne scasb inverse matching src/stage0.s */
        uint8_t *ver = calloc(4096, 1);
        memcpy(ver, flt, (size_t)n);
        for (int j = 0; j < n; j++) {
            if (ver[j] == 0xE8 && ver[j + 3] == 0x48 && ver[j + 4] == 0x00) {
                uint32_t t; memcpy(&t, ver + j + 1, 4);
                uint32_t v = t - (0x480000u + (uint32_t)j + 1u);
                memcpy(ver + j + 1, &v, 4);
            }
        }
        if (memcmp(ver, in, (size_t)n) != 0) {
            fprintf(stderr, "ERROR: Stage-0 E8 filter round-trip mismatch!\n");
            return 1;
        }
        uint8_t *out = malloc((size_t)n * 2 + 64);
        int z = s0_compress_nrv5(flt, n, out);
        wr_file(argv[3], out, (size_t)z);
        free(ver); free(flt); free(in); free(out);
        return 0;
    }
    if (argc != 9) {
        fprintf(stderr, "usage: %s c0.text c0.bin c0.str c1.text c1.bin c1.str c2.raw out_dir\n", argv[0]);
        return 2;
    }
    cm_init_tables();
    int l0t, l0r, l0s, l1t, l1r, l1s, l2t;
    uint8_t *c0t = rd_file(argv[1], &l0t), *c0r = rd_file(argv[2], &l0r), *c0s = rd_file(argv[3], &l0s);
    uint8_t *c1t = rd_file(argv[4], &l1t), *c1r = rd_file(argv[5], &l1r), *c1s = rd_file(argv[6], &l1s);
    uint8_t *c2t = rd_file(argv[7], &l2t);

    uint8_t *c0t_orig = malloc(l0t); memcpy(c0t_orig, c0t, l0t);
    uint8_t *c1t_orig = malloc(l1t); memcpy(c1t_orig, c1t, l1t);
    cm_x86_bcj(c0t, l0t, 0x500000, 0);
    cm_x86_bcj(c1t, l1t, 0x600000, 0);

    int n0 = l0t + l0r + l0s;
    uint8_t *b0 = malloc(n0);
    memcpy(b0, c0t, l0t); memcpy(b0 + l0t, c0r, l0r); memcpy(b0 + l0t + l0r, c0s, l0s);
    int se0[3] = { l0t, l0t + l0r, n0 };
    uint8_t sm0[3] = { 0, 1, 2 };

    int n1 = n0 + l1t + l1r + l1s;
    uint8_t *b1 = malloc(n1);
    memcpy(b1, b0, n0);
    memcpy(b1 + n0, c1t, l1t); memcpy(b1 + n0 + l1t, c1r, l1r); memcpy(b1 + n0 + l1t + l1r, c1s, l1s);
    int se1[6] = { l0t, l0t + l0r, n0, n0 + l1t, n0 + l1t + l1r, n1 };
    uint8_t sm1[6] = { 0, 1, 2, 0, 1, 2 };

    int se2[1] = { l2t };
    uint8_t sm2[1] = { 2 };

    uint8_t *z0b = malloc(n0 + 4096), *z1b = malloc(n1 + 4096), *z2b = malloc(l2t + 4096);
    size_t z0 = cm_spaq_codec(b0, n0, 0, se0, sm0, 3, z0b, 1);
    size_t z1 = cm_spaq_codec(b1, n1, n0, se1, sm1, 6, z1b, 1);
    size_t z2 = cm_spaq_codec(c2t, l2t, 0, se2, sm2, 1, z2b, 1);

    uint8_t *d0 = calloc(n0, 1), *d1 = calloc(n1, 1), *d2 = calloc(l2t, 1);
    cm_spaq_codec(d0, n0, 0, se0, sm0, 3, z0b, 0);
    memcpy(d1, d0, n0);
    cm_spaq_codec(d1, n1, n0, se1, sm1, 6, z1b, 0);
    cm_spaq_codec(d2, l2t, 0, se2, sm2, 1, z2b, 0);
    if (memcmp(d0, b0, n0) != 0 || memcmp(d1 + n0, b1 + n0, n1 - n0) != 0 || memcmp(d2, c2t, l2t) != 0) {
        fprintf(stderr, "ERROR: StateMap-PAQ round-trip mismatch!\n");
        return 1;
    }
    cm_x86_bcj(d0, l0t, 0x500000, 1);
    cm_x86_bcj(d1 + n0, l1t, 0x600000, 1);
    if (memcmp(d0, c0t_orig, l0t) != 0 || memcmp(d1 + n0, c1t_orig, l1t) != 0) {
        fprintf(stderr, "ERROR: x86_bcj inverse mismatch!\n");
        return 1;
    }

    char path[512];
    snprintf(path, sizeof(path), "%s/c0.z", argv[8]); wr_file(path, z0b, z0);
    snprintf(path, sizeof(path), "%s/c1.z", argv[8]); wr_file(path, z1b, z1);
    snprintf(path, sizeof(path), "%s/c2.z", argv[8]); wr_file(path, z2b, z2);
    printf("PACK_CM  C0=%zu  C1=%zu  C2=%zu  TOTAL=%zu B\n", z0, z1, z2, z0 + z1 + z2);
    return 0;
}
#endif
