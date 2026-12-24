/* Drives the assembly voice filter block directly and guards two analog traits:
 * the LP24 ladder keeps bass clean far below cutoff, and 2x oversampling keeps
 * folded harmonics out of the audible band, and the SVF saturates like OTAs.  Also checks that the 4-voice
 * batch matches the single-voice loop bit for bit.  Built by tests/run_checks.sh. */
#include <math.h>
#include <stdio.h>
#include <string.h>

void dsp_init(void *preset);
void dsp_fe_apply_params_filt_drv(void *params, float reso, float drive);
void dsp_fe_filter_nl_block(void *voice, void *params, void *feb, float *in_l, float *in_r,
                            float *out_l, float *out_r, int frames);

extern struct { void *buf, *feb, *voice, *pad; } lad_ctx[4]; /* pending filter batch */
extern int lad_n;

enum { FS = 48000, BLK = 96 };
/* Offsets mirror the .equ contract in src/dsp.s. */
enum { PO_FTYPE = 20, PO_RES_K = 68, V_G_PREV = 240, FEB_GL = 1312, FEB_GR = 1360, FEB_K = 1488 };
static _Alignas(64) char voice[512], params[1024], feb[2048], preset[256];
static _Alignas(64) char peer[512];
static _Alignas(64) float peer_buf[4 * BLK];
static float y[FS], solo[FS];
static int batch; /* queue a second voice so the filter takes the 4-wide path */

static void put(char *b, int off, float v) { memcpy(b + off, &v, 4); }

/* Render 2 s of f0 (plus its octave), keep the last second (1 Hz bins). */
static void render(int ftype, float fc, float reso, float drive, float amp, float oct, int f0) {
    _Alignas(64) float in[BLK], l[BLK], r[BLK];
    float g = tanf((float)M_PI * fc / (2 * FS));
    memset(voice, 0, sizeof voice);
    memcpy(params + PO_FTYPE, &ftype, 4);
    dsp_fe_apply_params_filt_drv(params, reso, drive);
    memcpy(feb + FEB_K, params + PO_RES_K, 4);
    put(voice, V_G_PREV, g); put(voice, V_G_PREV + 4, g);
    for (int i = 0; i < BLK / 8; i++) { put(feb, FEB_GL + 4 * i, g); put(feb, FEB_GR + 4 * i, g); }
    for (int n = 0; n < 2 * FS; n += BLK) {
        for (int i = 0; i < BLK; i++) {
            double w = 2 * M_PI * f0 * (double)(n + i) / FS;
            in[i] = (float)(amp * (sin(w) + oct * sin(2 * w)));
        }
        if (batch) {
            lad_ctx[0].buf = peer_buf; lad_ctx[0].feb = feb; lad_ctx[0].voice = peer + 128;
            peer_buf[0] = 1;
            lad_n = 1;
        }
        dsp_fe_filter_nl_block(voice, params, feb, in, in, l, r, BLK);
        if (n >= FS) memcpy(y + n - FS, l, sizeof l);
    }
}

static double level(int hz) {
    double re = 0, im = 0;
    for (int n = 0; n < FS; n++) {
        double w = 2 * M_PI * ((long)hz * n % FS) / FS;
        re += y[n] * cos(w); im += y[n] * sin(w);
    }
    return hypot(re, im);
}

static int expect(const char *what, double db, double max) {
    printf("%s %s: %.1f dB (max %.1f)\n", db < max ? "PASS" : "FAIL", what, db, max);
    return !(db < max); /* NaN fails */
}

int main(void) {
    int bad = 0;
    dsp_init(preset);

    render(0, 4000, 0.3f, 0.05f, 2.0f, 0, 110);
    double h = 0;
    for (int k = 2; k < 12; k++) h = hypot(h, level(110 * k));
    bad += expect("ladder THD, 110 Hz into 4 kHz cutoff", 20 * log10(h / level(110)), -30);

    for (int ftype = 0; ftype < 5; ftype++) {
        render(ftype, 4000, 0.3f, 0.05f, 2.0f, 0, 110);
        memcpy(solo, y, sizeof y);
        memset(peer, 0, sizeof peer);
        batch = 1;
        render(ftype, 4000, 0.3f, 0.05f, 2.0f, 0, 110);
        batch = 0;
        /* The peer only gets filter state if the batch really ran. */
        int ran = 0;
        for (size_t i = 0; i < sizeof peer; i++) ran |= peer[i];
        int same = ran && !memcmp(solo, y, sizeof y);
        printf("%s filter type %d: 4-voice batch runs and is bit-identical to solo\n", same ? "PASS" : "FAIL", ftype);
        bad += !same;
    }

    /* A hot tone at cutoff must saturate the SVF's OTA integrators (circuit model: -37.7 dB). */
    render(1, 1000, 0.6f, 0.05f, 1.5f, 0, 1000);
    double h3 = 20 * log10(level(3000) / level(1000));
    bad += expect("SVF OTA saturation short of circuit model", fabs(h3 + 37.7), 1.5);

    /* 48k - 4*7019 = 19924 Hz: 4th harmonic leaking through the halfband. */
    render(1, 18000, 0.2f, 1.0f, 0.7f, 0.5f, 7019);
    bad += expect("4th-harmonic foldback, 7019 Hz", 20 * log10(level(48000 - 4 * 7019) / level(7019)), -85);
    return bad;
}
