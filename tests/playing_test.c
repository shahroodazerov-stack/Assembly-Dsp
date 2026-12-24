/* playing_test.c — live-playing behaviour of the assembly engine (freestanding; build line in run_checks.sh).
 * Exit 0 = pass, 1..5 = the check that failed. */
typedef short s16;
extern int dsp_trigger_voicing(int preset, int note, int voicing, const signed char *macros);
extern int dsp_render_block(s16 *out, int frames), dsp_note_on(void *unused, int note, int vel), dsp_note_off(int note);
extern unsigned char dsp_voices[];
enum { N = 24000, V_SIZE = 512, V_GATE = 2, V_NOTE = 3 };
static s16 a[2 * N], b[2 * N], gap[2 * 480];
static const signed char zero[8];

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
static int run(void) {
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
