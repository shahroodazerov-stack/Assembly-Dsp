/* Reverb room check: each texture's tail must decay at the T60 it asks for, organ must sit in a
 * much longer room than piano, and echoes must reach the reverb. Run by tests/run_checks.sh. */
#include <math.h>
#include <stdio.h>
#include <string.h>

void dsp_init(void *preset);
void *preset_get(int index);
float fx_render_reverb_stage2(float *mix, const float *w48, const float *sh48, const float *p, int n);
extern float fx_p_cur[];
enum { P_REV = 0, P_T60 = 5, N = 96, BLOCKS = 750 }; /* 1.5 s */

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

int main(void)
{
    int bad = 0;
    double t[16], dist[16];
    for (int tex = 0; tex < 16; tex++) {
        t[tex] = tail_t60(tex, 0);
        dist[tex] = 10 * log10(wet);
        double want = fx_p_cur[P_T60], echo = tail_t60(tex, 1);
        int ok = fabs(t[tex] / want - 1) < 0.2 && fabs(echo / t[tex] - 1) < 0.05;
        printf("%s  texture %2d  T60 wanted %.2f s, dry %.2f s, echo %.2f s\n", ok ? "PASS" : "FAIL", tex, want, t[tex], echo);
        bad += !ok;
    }
    if (t[9] < 2 * t[0]) { puts("FAIL  organ room is not clearly longer than piano room"); bad++; }
    printf("reverb level: piano %.1f dB, organ %.1f dB\n", dist[0], dist[9]);
    if (dist[9] < dist[0] + 5) { puts("FAIL  organ does not sit clearly further back than piano"); bad++; }
    return bad != 0;
}
