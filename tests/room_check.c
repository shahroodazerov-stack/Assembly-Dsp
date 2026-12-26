/* Reverb room check: each texture's tail must decay at the T60 it asks for, organ must sit in a
 * much longer room than piano, echoes must reach the reverb, and no pure organ tone may drop out. String, brass and choir
 * sections must also sound wide with every effect off, and survive mono. Run by tests/run_checks.sh. */
#include <complex.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

void dsp_init(void *preset);
void *preset_get(int index);
float fx_render_reverb_stage2(float *mix, const float *w48, const float *sh48, const float *p, int n);
int dsp_note_on(void *unused, int note, int velocity);
int dsp_note_off(int note);
int dsp_render_block(short *out, int frames);
extern float fx_p_cur[];
extern int fx_note_held;
enum { P_REV = 0, P_T60 = 5, N = 96, BLOCKS = 750 }; /* 1.5 s */

/* T60 around 8 kHz, from the 0.1-0.3 s and 0.4-0.6 s energies of a dry impulse. */
static double treble_t60(int preset)
{
    static _Alignas(32) float mix[2 * N], w48[2 * N], sh[2 * N];
    double early = 0, late = 0;
    double complex z1 = 0, z2 = 0;
    dsp_init(preset_get(preset));
    for (int b = 0; b < 300; b++) {
        memset(mix, 0, sizeof mix);
        if (b == 0) mix[0] = 1.0f;
        fx_render_reverb_stage2(mix, w48, sh, fx_p_cur, N);
        double e = 0;
        for (int i = 0; i < N; i++) { /* shift 8 kHz to 0 (the block is 16 periods), then two 800 Hz poles */
            z1 += 0.1 * (mix[i] * cexp(-I * M_PI / 3 * i) - z1);
            z2 += 0.1 * (z1 - z2);
            e += creal(z2 * conj(z2));
        }
        if (b >= 50 && b < 150) early += e;
        if (b >= 200) late += e;
    }
    return 60 * 0.3 / (10 * log10(early / late));
}

/* Impulse into the dry or the echo bus; returns T60 from the 0.3-0.7 s and 0.9-1.3 s energies. */
static double wet; /* reverb energy of the last impulse, relative to the dry hit */

static double tail_t60(int preset, int via_echo)
{
    static _Alignas(32) float mix[2 * N], w48[2 * N], sh[2 * N];
    double early = 0, late = 0, lp[2][2] = {{0}};
    wet = 0;
    dsp_init(preset_get(preset));
    for (int b = 0; b < BLOCKS; b++) {
        memset(mix, 0, sizeof mix);
        memset(w48, 0, sizeof w48);
        if (b == 0) (via_echo ? w48 : mix)[0] = 1.0f;
        fx_render_reverb_stage2(mix, w48, sh, fx_p_cur, N);
        if (b == 0 && !via_echo) mix[0] -= 1.0f; /* leave only the reverb */
        for (int i = 0; i < 2 * N; i++) wet += (double)mix[i] * mix[i];
        double e = 0;
        for (int i = 0; i < 2 * N; i++) { /* two 800 Hz poles: air loss makes treble decay faster by design */
            double *z = lp[i / N];
            z[0] += 0.1 * (mix[i] - z[0]);
            z[1] += 0.1 * (z[0] - z[1]);
            e += z[1] * z[1];
        }
        if (b >= 150 && b < 350) early += e;
        if (b >= 450 && b < 650) late += e;
    }
    return early > 0 && late > 0 ? 60 * 0.6 / (10 * log10(early / late)) : 0;
}

/* One dry C4: left/right correlation, and the level lost when summed to mono (dB). */
static double section_corr(int tex, double *mono_loss)
{
    static short out[2 * 2 * 48000];
    unsigned char p[40];
    double ll = 0, rr = 0, lr = 0;
    memcpy(p, preset_get(tex), sizeof p);
    memset(p + 24, 0, 4); /* reverb, delay, chorus, shimmer */
    dsp_init(p);
    dsp_note_on(0, 60, 100);
    for (int b = 0; b < 1000; b++) dsp_render_block(out + b * 2 * N, N);
    for (int i = 48000; i < 96000; i++) {
        double l = out[2 * i], r = out[2 * i + 1];
        ll += l * l; rr += r * r; lr += l * r;
    }
    *mono_loss = -10 * log10((ll + rr + 2 * lr) / (2 * (ll + rr)));
    return lr / sqrt(ll * rr);
}

/* Pure tones, one second each, notes first to last: spread in level (dB) that the room alone adds. */
static double tone_spread(int preset, int first, int last)
{
    static _Alignas(32) float mix[2 * N], w48[2 * N], sh[2 * N];
    double lo = 1e9, hi = -1e9;
    for (int note = first; note <= last; note++) {
        double e = 0, w = 2 * M_PI * 440 * pow(2, (note - 69) / 12.0) / 48000;
        dsp_init(preset_get(preset));
        for (int b = 0; b < 500; b++) {
            for (int i = 0; i < N; i++) mix[i] = mix[i + N] = 0.1 * sin(w * (b * N + i));
            fx_render_reverb_stage2(mix, w48, sh, fx_p_cur, N);
            for (int i = 0; i < 2 * N; i++) e += (double)mix[i] * mix[i];
        }
        e = 10 * log10(e);
        lo = fmin(lo, e); hi = fmax(hi, e);
    }
    return hi - lo;
}

/* The same note ten times, 0.6 s long: spread in level (dB) between the repeats. */
static double repeat_spread(int preset, int note)
{
    static short out[2 * N];
    double lo = 1e9, hi = -1e9;
    dsp_init(preset_get(preset));
    for (int r = 0; r < 10; r++) {
        double e = 0;
        dsp_note_on(0, note, 90);
        for (int b = 0; b < 565; b++) {
            if (b == 300) dsp_note_off(note);
            dsp_render_block(out, N);
            if (b >= 75 && b < 300)
                for (int i = 0; i < 2 * N; i++) e += (double)out[i] * out[i];
        }
        e = 10 * log10(e);
        lo = fmin(lo, e); hi = fmax(hi, e);
    }
    return hi - lo;
}

int main(void)
{
    int bad = 0;
    double t[16], dist[16];
    for (int tex = 0; tex < 16; tex++) {
        t[tex] = tail_t60(tex, 0);
        dist[tex] = 10 * log10(wet);
        double want = fx_p_cur[P_T60], echo = tail_t60(tex, 1);
        double treble = treble_t60(tex); /* air alone allows 1.7 s at 8 kHz */
        int ok = fabs(t[tex] / want - 1) < 0.2 && fabs(echo / t[tex] - 1) < 0.05 && treble < 1.6;
        printf("%s  texture %2d  T60 wanted %.2f s, dry %.2f s, echo %.2f s, 8 kHz %.2f s\n", ok ? "PASS" : "FAIL", tex, want, t[tex], echo, treble);
        bad += !ok;
    }
    if (t[9] < 2 * t[0]) { puts("FAIL  organ room is not clearly longer than piano room"); bad++; }
    printf("reverb level: piano %.1f dB, organ %.1f dB\n", dist[0], dist[9]);
    if (dist[9] < dist[0] + 5) { puts("FAIL  organ does not sit clearly further back than piano"); bad++; }
    tail_t60(6 * 256 + 5, 0); /* a trumpet cue */
    double trumpet = 10 * log10(wet);
    printf("%s  trumpet sits %.1f dB nearer than the horn\n", trumpet < dist[5] - 1.5 ? "PASS" : "FAIL", dist[5] - trumpet);
    bad += !(trumpet < dist[5] - 1.5);
    double spread = tone_spread(3161, 51, 63); /* a soft organ: nearly pure tones */
    printf("%s  organ tones vary by %.1f dB in the room\n", spread < 8 ? "PASS" : "FAIL", spread);
    bad += !(spread < 8);
    spread = tone_spread(3, 84, 108);
    printf("%s  high bell tones vary by %.1f dB in the room\n", spread < 6 ? "PASS" : "FAIL", spread);
    bad += !(spread < 6);
    static const int repeated[][2] = {{149, 72}, {805, 81}, {256, 84}, {1477, 84}}; /* two horns, a piano, a high horn */
    for (int i = 0; i < 4; i++) {
        spread = repeat_spread(repeated[i][0], repeated[i][1]);
        printf("%s  cue %d repeats note %d within %.1f dB\n", spread < 4 ? "PASS" : "FAIL", repeated[i][0], repeated[i][1], spread);
        bad += !(spread < 4);
    }
    for (int tex = 0; tex < 10; tex++) { /* brass, choir, flute and organ: the late tail stays back under a held note only */
        static short out[2 * N];
        double level[2];
        tail_t60(tex, 0); level[0] = wet;
        dsp_note_on(0, 60, 90); dsp_render_block(out, N);
        int held = fx_note_held;
        dsp_note_off(60); dsp_render_block(out, N);
        int left = fx_note_held;
        fx_note_held = 1; tail_t60(tex, 0); level[1] = wet; fx_note_held = 0;
        double back = 10 * log10(level[0] / level[1]);
        int ok = held && !left && ((tex == 5 || tex == 6 || tex == 8 || tex == 9) ? back > 2 : fabs(back) < 0.01);
        printf("%s  texture %d  room %.1f dB lower under a held note\n", ok ? "PASS" : "FAIL", tex, back);
        bad += !ok;
    }
    static const int section[] = {1, 5, 6}; /* strings, brass, choir */
    for (int i = 0; i < 3; i++) {
        double loss, c = section_corr(section[i], &loss);
        int ok = c < 0.9 && loss < 1.5;
        printf("%s  section %d  L/R correlation %.2f, mono loss %.1f dB\n", ok ? "PASS" : "FAIL", section[i], c, loss);
        bad += !ok;
    }
    return bad != 0;
}
