/* playing_test.c — live-playing behaviour of the assembly engine (freestanding; build line in run_checks.sh).
 * Exit 0 = pass, 1..21 = the check that failed. */
typedef short s16;
extern int dsp_trigger_voicing(int preset, int note, int voicing, const signed char *macros);
extern int dsp_render_block(s16 *out, int frames), dsp_note_on(void *unused, int note, int vel), dsp_note_off(int note);
extern void dsp_set_swell(int);
extern void dsp_set_expr(int);
extern void dsp_set_half(int);
extern unsigned char dsp_voices[];
enum { N = 24000, V_SIZE = 512, V_GATE = 2, V_NOTE = 3 };
static s16 a[2 * N], b[2 * N], gap[2 * 480];
static const signed char zero[8];
extern unsigned char *preset_get(int);
extern int dsp_init(const void *);
extern void drum_init(void), drum_hit(int note, int vel), drum_live(s16 *out, int frames);

static int peak(const s16 *p, int n) {
    int m = 0;
    for (int i = 0; i < n; i++) { int v = p[i] < 0 ? -p[i] : p[i]; if (v > m) m = v; }
    return m;
}
static int held(int note) {
    int c = 0;
    for (int i = 0; i < 16; i++) {
        unsigned char *v = dsp_voices + i * V_SIZE;
        c += v[0] && v[V_GATE] && v[V_NOTE] == note;
    }
    return c;
}
/* Loudest / quietest 5 ms energy (x100) of a dry, steady note with the given LFO shape. */
static long swing(int tex, int shape) {
    unsigned char p[40], *q = preset_get(tex);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[20] = 200; p[21] = 200; p[22] = shape;         /* LFO rate (~5.5 Hz), depth, shape */
    p[24] = p[25] = p[26] = p[27] = 0;               /* no effects */
    dsp_init(p); dsp_note_on(0, 60, 108);
    dsp_render_block(a, N); dsp_render_block(a, N);
    long lo = 0, hi = 0;
    for (int w = 0; w < 100; w++) {
        long e = 1;
        for (int i = 0; i < 480; i++) e += a[w * 480 + i] * (long)a[w * 480 + i];
        if (!w || e < lo) lo = e;
        if (e > hi) hi = e;
    }
    return hi / (lo / 100 + 1);
}
static long energy(const s16 *p, int frames) {
    long e = 0;
    for (int i = 0; i < 2 * frames; i++) e += p[i] * (long)p[i];
    return e / frames;
}
/* Strings, brass, choir and flute: a note played over a held one takes over without a hole in the sound. */
static int legato(int tex) {
    unsigned char p[40], *q = preset_get(tex);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, 60, 100); dsp_note_on(0, 67, 100);
    for (int i = 0; i < 2; i++) if (*(int *)(dsp_voices + i * V_SIZE + 4)) return 7; /* a chord is not legato */
    dsp_init(p); dsp_note_on(0, 60, 100);
    for (int i = 0; i < 3; i++) dsp_render_block(a, N);
    dsp_note_on(0, 36, 100);
    if (*(int *)(dsp_voices + V_SIZE + 4)) return 7;                                 /* a far-off bass is another part */
    dsp_note_off(36); dsp_render_block(b, 9600);
    dsp_note_on(0, 64, 100); dsp_render_block(b, 1920); dsp_note_off(60); dsp_render_block(b, 9600);
    return energy(b + 2 * 2400, 7200) * 5 < energy(a, N) * 2 ? 8 : 0;                 /* dip under 4 dB */
}
/* Percent of the settled energy that a dry C4 has 80..120 ms after the key goes down. */
static long early(int tex, int attack) {
    unsigned char p[40], *q = preset_get(tex);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[16] = attack; p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, 60, 110); dsp_render_block(a, N);
    for (int i = 0; i < 4; i++) dsp_render_block(b, N);
    return energy(a + 2 * 3840, 1920) * 100 / (energy(b, N) + 1);
}
/* Dry energy of a note's first half second, or of 0.2..0.4 s after the key goes up. */
static long touch(int tex, int note, int vel, int after) {
    unsigned char p[40], *q = preset_get(tex);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, note, vel); dsp_render_block(a, N);
    if (!after) return energy(a, N);
    dsp_note_off(note); dsp_render_block(b, 9600); dsp_render_block(b, 9600);
    return energy(b, 9600);
}
/* Percent by which leaning into a held note at full raises its energy. */
static long swell(int tex) {
    long e[2];
    for (int w = 0; w < 2; w++) {
        dsp_init(preset_get(tex)); dsp_note_on(0, 60, 70); dsp_render_block(a, N);
        dsp_set_swell(127 * w); dsp_render_block(a, N); dsp_render_block(a, N); dsp_set_swell(0);
        e[w] = energy(a, N);
    }
    return e[1] * 100 / (e[0] + 1);
}
/* Energy 0.5..0.9 s after a live rimshot over a silent cue: only the cue's room is left by then. */
static long kit_room(int tex, int dry) {
    unsigned char p[40], *q = preset_get(tex);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    if (dry) p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); drum_init(); drum_hit(37, 110);
    for (int n = 0; n < 42240; n += 384) drum_live(n < 23040 ? gap : a + 2 * (n - 23040), 384);
    return energy(a, 19200);
}
/* Energy of a dry flute C5's even partials, in millionths: adding the note to itself half a period later cancels the odd ones. */
static long flute_octave(int vel) {
    unsigned char p[40], *q = preset_get(8);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, 72, vel); dsp_render_block(a, N); dsp_render_block(a, N);
    long even = 0, all = 1;
    for (int i = 0; i < 2 * (N - 46); i += 2) { long s = a[i] + a[i + 92]; even += s * s; all += a[i] * (long)a[i]; }
    return even * 1000 / (all / 1000 + 1);
}
/* Dry middle C on the piano: prompt energy in thousandths of what is left after 3.5 s. */
static long ringing(void) {
    unsigned char p[40], *q = preset_get(0);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, 60, 115); dsp_render_block(a, N);
    for (int i = 0; i < 7; i++) dsp_render_block(b, N);
    return energy(a, 4800) / (energy(b, N) + 1);
}
/* Samples taken by 20 periods of flute C5 from frame `at` on, times 16, averaged over 48 notes. */
static long flute_periods(int at) {
    unsigned char p[40], *q = preset_get(8);
    long sum = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 48; k++) {
        dsp_note_on(0, 72, 100); dsp_render_block(a, N); dsp_note_off(72);
        dsp_render_block(b, N); dsp_render_block(b, N);
        long prev = 0; int n = 0, first = 0;
        for (int i = at; n <= 20 && i < N - 46; i++) {      /* a half-period sum leaves the fundamental */
            long y = 0;
            for (int j = 0; j < 46; j++) y += a[2 * (i + j)];
            if (prev < 0 && y >= 0 && i > first + 46) { if (!n) first = i; if (n++ == 20) sum += i - first; }
            prev = y;
        }
    }
    return sum / 3;
}
/* Energy a dry plucked bass note loses from 0.5 to 1.5 s after the pluck. */
static long pluck_tail(void) {
    unsigned char p[40], *q = preset_get(5 * 256 + 13);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, 36, 115); dsp_render_block(a, N); dsp_render_block(a, N);
    dsp_render_block(b, N); dsp_render_block(b, N);
    return energy(a, 4800) / (energy(b, 4800) + 1);
}
/* Latest against earliest time to half the note's peak, x100, over 16 equal dry trumpet notes. */
static long start_spread(void) {
    unsigned char p[40], *q = preset_get(13 * 256 + 5);
    long lo = 1 << 30, hi = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 16; k++) {
        dsp_note_on(0, 67, 100); dsp_render_block(a, N); dsp_note_off(67);
        dsp_render_block(b, N); dsp_render_block(b, N);
        int t = 0, m = peak(a, 2 * N) / 2;
        while ((a[t] < 0 ? -a[t] : a[t]) < m) t++;
        if (t < lo) lo = t;
        if (t > hi) hi = t;
    }
    return hi * 100 / (lo + 1);
}
/* Loudest against softest of 12 equal short notes on a slow horn cue, as energy between 0.3 and 0.68 s. */
static long slow_swing(void) {
    unsigned char p[40], *q = preset_get(12 * 256 + 4 * 16 + 5);
    long lo = 1L << 62, hi = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 12; k++) {
        dsp_note_on(0, 36, 100); dsp_render_block(a, 14400); dsp_render_block(b, 19200); dsp_note_off(36);
        long e = energy(b, 18240);
        for (int i = 0; i < 130; i++) dsp_render_block(gap, 480);
        if (e < lo) lo = e;
        if (e > hi) hi = e;
    }
    return hi / (lo + 1);
}
/* How much a dry note grows from its first 0.1..0.3 s to 0.7..1 s, energy ratio x100, summed over 8 notes. */
static long fill(int preset, int vel) {
    unsigned char p[40], *q = preset_get(preset);
    long early_e = 0, late_e = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 8; k++) {
        dsp_note_on(0, 60 + k, vel); dsp_render_block(a, N); dsp_render_block(b, N); dsp_note_off(60 + k);
        early_e += energy(a + 2 * 4800, 9600); late_e += energy(b + 2 * 9600, 14400);
        for (int i = 0; i < 130; i++) dsp_render_block(gap, 480);
    }
    return late_e * 100 / (early_e + 1);
}
/* Energy left 50..100 ms after release, per 10000 of the held level: dry trumpet, 4 notes. */
static long ring(void) {
    unsigned char p[40], *q = preset_get(6 * 256 + 7 * 16 + 5);
    long held = 0, after = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 4; k++) {
        dsp_note_on(0, 62 + 2 * k, 85); dsp_render_block(a, N); held += energy(a + 2 * 19200, 4800);
        dsp_note_off(62 + 2 * k); dsp_render_block(b, N); after += energy(b + 2 * 2400, 2400) * 2;
        for (int i = 0; i < 130; i++) dsp_render_block(gap, 480);
    }
    return after * 100 / (held / 100 + 1);
}
/* Held level with expression at 64 against full, energy x1000 (GM curve: 1000 * (64/127)^4 = 64). */
static long expr(void) {
    unsigned char p[40], *q = preset_get(4 * 256 + 4 * 16 + 1);
    long full, half;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    dsp_note_on(0, 64, 100); dsp_render_block(a, N); full = energy(a + 2 * 12000, 9600);
    dsp_note_off(64); for (int i = 0; i < 260; i++) dsp_render_block(gap, 480);
    dsp_init(p); dsp_set_expr(64);
    dsp_note_on(0, 64, 100); dsp_render_block(b, N); half = energy(b + 2 * 12000, 9600);
    dsp_note_off(64); dsp_set_expr(127); for (int i = 0; i < 260; i++) dsp_render_block(gap, 480);
    return half * 1000 / (full + 1);
}
/* Dry piano, energy 0.4..0.5 s after release, with half pedal (1) or without (0); lift = foot up after 0.5 s, then 0.4..0.5 s later. */
static long half(int on, int lift) {
    unsigned char p[40], *q = preset_get(0);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_set_half(on);
    dsp_note_on(0, 60, 100); dsp_render_block(a, N); dsp_note_off(60); dsp_render_block(b, N);
    if (lift) { dsp_set_half(0); dsp_render_block(b, N); }
    long e = energy(b + 2 * 19200, 4800);
    dsp_set_half(0); for (int i = 0; i < 400; i++) dsp_render_block(gap, 480);
    return e;
}
/* How far the pitch of a dry flute moves: summed change from one run of 8 cycles to the next (1/100 samples, jumps left out), 1..1.5 s. */
static long vibrato(int wheel) {
    unsigned char p[40], *q = preset_get(4 * 256 + 4 * 16 + 8);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_set_swell(wheel);
    dsp_note_on(0, 69, 100); dsp_render_block(a, N); dsp_render_block(a, N); dsp_render_block(a, N);
    long sum = 0, prev = 0, start = -1, n = 0, peak = 0, armed = 0;
    for (int i = 0; i < N; i++) if (a[2 * i] > peak) peak = a[2 * i];
    for (int i = 1; i < N; i++) {
        long x = a[2 * i - 2], y = a[2 * i];
        if (y < -peak / 8) armed = 1;
        if (!armed || x >= 0 || y < 0) continue;
        armed = 0;
        long t = 100L * i - 100 * y / (y - x);
        if (start < 0) { start = t; continue; }
        if (++n < 8) continue;
        long d = t - start, step = d > prev ? d - prev : prev - d; if (step < 3000) sum += step; prev = d;
        start = t; n = 0;
    }
    dsp_note_off(69); dsp_set_swell(0); for (int i = 0; i < 300; i++) dsp_render_block(gap, 480);
    return sum;
}
/* Dry strings, horn or trumpet let go after `blocks` x 10 ms: energy from `at` samples later, 50 ms, per 1000 of the energy just before. */
static long tail(int blocks, int preset, int at) {
    unsigned char p[40], *q = preset_get(preset);
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    dsp_note_on(0, 60, 100);
    for (int i = 0; i < blocks; i++) dsp_render_block(gap, 480);
    long was = energy(gap, 480); dsp_note_off(60); dsp_render_block(a, N);
    long now = energy(a + 2 * at, 2400);
    for (int i = 0; i < 300; i++) dsp_render_block(gap, 480);
    return now * 1000 / (was + 1);
}
/* Loudest / quietest 0.1 s (energy x100) of a dry held string note from 1 to 3 s, average of 4 notes. */
static long heave(int note) {
    unsigned char p[40], *q = preset_get(4 * 256 + 4 * 16 + 1);
    long sum = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 4; k++) {
        long lo = 1L << 62, hi = 0;
        dsp_note_on(0, note + k, 100); dsp_render_block(a, N); dsp_render_block(a, N);
        for (int w = 0; w < 20; w++) {
            dsp_render_block(a, 4800);
            long e = energy(a, 4800);
            if (e < lo) lo = e;
            if (e > hi) hi = e;
        }
        dsp_note_off(note + k);
        for (int i = 0; i < 130; i++) dsp_render_block(gap, 480);
        sum += hi * 100 / (lo + 1);
    }
    return sum / 4;
}
/* Vibrato of a soft held trumpet C4 at the given depth: spread of the time that 26 periods take (about half a
   vibrato cycle), in 1/100 samples, average of 6 notes. */
static long brass_vibrato(int depth) {
    unsigned char p[40], *q = preset_get(6 * 256 + 5);
    static long at[600];
    long sum = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[20] = 200; p[21] = depth; p[22] = 0;
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p);
    for (int k = 0; k < 6; k++) {
        long lo = 1L << 62, hi = 0;
        int n = 0;
        double y = 0, z = 0, last = 0;
        dsp_note_on(0, 60, 30);
        for (int i = 0; i < 3; i++) dsp_render_block(a, N);
        for (int i = 0; i < 2; i++) {
            dsp_render_block(a, N);
            for (int j = 0; j < N && n < 600; j++) {              /* fundamental only, then upward zero crossings */
                y += 0.005 * (a[2 * j] - y); z += 0.005 * (y - z);
                if (last < 0 && z >= 0) at[n++] = (long)((i * (double)N + j - z / (z - last)) * 100);
                last = z;
            }
        }
        dsp_note_off(60);
        for (int i = 0; i < 130; i++) dsp_render_block(gap, 480);
        for (int i = 4; i + 26 < n; i++) { long d = at[i + 26] - at[i]; if (d < lo) lo = d; if (d > hi) hi = d; }
        sum += hi - lo;
    }
    return sum / 6;
}
/* A slurred trumpet melody: loudest 20 ms of the first 0.2 s after each change against the 0.1 s before it (energy x100), average of 6. */
static long slur(void) {
    static const unsigned char tune[] = {60, 62, 64, 65, 64, 62, 60};
    unsigned char p[40], *q = preset_get(6 * 256 + 7 * 16 + 5);
    long sum = 0;
    for (int i = 0; i < 40; i++) p[i] = q[i];
    p[24] = p[25] = p[26] = p[27] = 0;
    dsp_init(p); dsp_note_on(0, tune[0], 85); dsp_render_block(a, N);
    for (int k = 1; k < 7; k++) {
        long hi = 0;
        dsp_render_block(a, N); dsp_render_block(b, 4800);
        long before = energy(b, 4800);
        dsp_note_on(0, tune[k], 85);
        for (int w = 0; w < 10; w++) {
            if (w == 3) dsp_note_off(tune[k - 1]);
            dsp_render_block(b, 960);
            long e = energy(b, 960);
            if (e > hi) hi = e;
        }
        sum += hi * 100 / (before + 1);
    }
    return sum / 6;
}
/* Two held notes: the first gives way to the second by no more than 3 dB or so, then comes back. */
static int duet(void) {
    dsp_init(preset_get(6 * 256 + 7 * 16 + 5));
    const float *duck = (const float *)(dsp_voices + 480);
    dsp_note_on(0, 60, 85); dsp_render_block(a, N); dsp_note_on(0, 64, 85);
    dsp_render_block(a, 9600);
    if (*duck < 0.2f || *duck > 0.35f) return 0;
    dsp_render_block(a, N); dsp_render_block(a, N); dsp_render_block(a, N);
    return *duck < 0.02f && held(60) == 1;
}
static int run(void) {
    if (slur() > 250 || !duet()) return 21;                                                 /* slurred: one note gives way to the next, without a jump in level */
    if (fill(6 * 256 + 7 * 16 + 5, 75) < 92) return 20;                                      /* a trumpet speaks at once, then blooms */
    if (ring() < 50) { return 22; }                                                          /* a released trumpet rings on briefly */
    { long e = expr(); if (e < 30 || e > 120) return 23; }                                   /* CC11 expression follows the GM curve */
    { long n = half(0, 0), h = half(1, 0); if (h < 4 * n + 4 || half(1, 1) * 8 > h) return 24; }   /* half pedal lets a note ring longer, lifting damps it */
    { long v0 = vibrato(0), v1 = vibrato(127); if (v1 * 2 < v0 * 3) return 25; }          /* the wheel adds vibrato */
    if (tail(10, 4 * 256 + 4 * 16 + 1, 12000) * 2 > tail(80, 4 * 256 + 4 * 16 + 1, 12000) || tail(10, 3 * 256 + 2 * 16 + 5, 4800) * 2 > tail(80, 3 * 256 + 2 * 16 + 5, 4800)) return 26;
    if (tail(10, 7 * 256 + 5, 4800) < 2 * tail(80, 7 * 256 + 5, 4800)) return 27;          /* a short trumpet note rings longer than a held one */                                                 /* a short stroke stops sooner than a held note */
    if (heave(36) < 400) return 18;                                                          /* a held low string section moves in level */
    if (brass_vibrato(60) > 2400 || brass_vibrato(255) < 5000) return 19;                     /* trumpet: hardly any vibrato at preset depths, still wide at full depth */
    if (fill(4 * 256 + 4 * 16 + 1, 30) * 2 < fill(4 * 256 + 4 * 16 + 1, 110) * 7) return 17;                                             /* a softly bowed note fills out slowly */
    if (start_spread() < 150) return 15;                                                     /* no two starts are alike */
    if (slow_swing() > 8) return 16;                                                         /* ... but short notes on slow cues stay even */
    if (pluck_tail() > 100) return 14;                                                       /* a plucked string fades slowly at the end */
    if (ringing() > 7000) return 12;                                                         /* the aftersound of a held piano note stays */
    if (flute_periods(1500) - flute_periods(14000) < 24) return 13;                          /* a blown note slides up into pitch */
    static const unsigned char held_tex[] = {1, 5, 6, 8};
    for (int i = 0; i < 4; i++) if (swell(held_tex[i]) < 200) return 11;                       /* strings, brass, choir, flute swell */
    if (swell(0) > 105) return 11;                                                           /* a struck string cannot */
    if (kit_room(0, 0) < 20 * kit_room(0, 1) || kit_room(9, 0) < 2 * kit_room(0, 0)) return 12; /* live drums ring in the cue's room, longest with the organ */
    if (touch(0, 60, 110, 0) < 100 * touch(0, 60, 30, 0) || touch(9, 60, 110, 0) > 4 * touch(9, 60, 30, 0)) return 10; /* touch: wide on piano, slight on organ */
    if (flute_octave(40) * 20 < flute_octave(110)) return 10;                          /* a soft flute keeps its overtones */
    if (touch(5, 36, 110, 0) > 400 * touch(5, 36, 30, 0)) return 10;                    /* soft low brass stays audible */
    if (touch(0, 96, 100, 1) < 50 * touch(0, 84, 100, 1) || touch(8, 72, 100, 1) * 1000 > touch(8, 72, 100, 0)) return 10; /* top piano keys have no damper; a flute stops with the breath */
    for (int tex = 5; tex < 7; tex++)                          /* brass and choir speak at once; slow cues still swell */
        if (early(tex, 50) < (tex == 5 ? 32 : 15) || early(tex, 110) > 5) return 9;
    static const unsigned char leg[] = {1, 5, 6, 8};
    for (int i = 0; i < 4; i++) { int rc = legato(leg[i]); if (rc) return rc; }
    if (swing(1, 3) * 2 < swing(1, 0) * 3 || swing(9, 3) * 5 < swing(9, 0) * 6) return 6; /* tremolo strings, organ tremulant */
    for (int tex = 0; tex < 16; tex++) {
        dsp_trigger_voicing(tex, 60, 0, zero); dsp_render_block(a, N);
        int before = peak(a + 2 * (N - 480), 960);
        dsp_trigger_voicing(tex, 60, 0, zero); dsp_render_block(gap, 480);
        if (before > 1000 && peak(gap, 960) * 4 < before) return 1; /* repeat must not cut the ringing sound */
        if (held(60) != 1) return 2;                               /* one key, one held voice */
        dsp_render_block(b, N);
        if (!peak(b, 2 * N)) return 3;
        for (int i = 0; i < 40; i++) { dsp_note_on(0, 48 + i % 5, 100); dsp_render_block(gap, 480); }
        if (held(48) != 1) return 4;                               /* fast repeats never stack */
    }
    /* Fresh load vs. repeat after a full decay: same cue, different performance. */
    dsp_trigger_voicing(0, 60, 0, zero); dsp_render_block(a, N);
    dsp_note_off(0);
    for (int i = 0; i < 40; i++) dsp_render_block(b, N);
    dsp_trigger_voicing(0, 60, 0, zero); dsp_render_block(b, N);
    long d = 0, e = 0;
    for (int i = 0; i < 2 * N; i++) { d += (a[i] - b[i]) * (long)(a[i] - b[i]); e += a[i] * (long)a[i]; }
    return d * 1000 < e ? 5 : 0;
}
__attribute__((force_align_arg_pointer)) void playing_test_start(void) {
    long rc = run();
    __asm__ volatile("syscall" : : "a"(231L), "D"(rc) : "rcx", "r11");
    __builtin_unreachable();
}
