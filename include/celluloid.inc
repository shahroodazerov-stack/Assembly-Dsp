/*
 * CELLULOID 86 — shared contract for all pure x86-64 assembly modules.
 * Target: Linux x86-64, GNU as (Intel syntax), no libc, raw syscalls only.
 * Baseline ISA: x86-64 + SSE2.  All pixels are uint32 0x00RRGGBB.
 */
.equ SAMPLE_RATE,       48000
.equ PRESET_COUNT,      4096
.equ CATEGORY_COUNT,    16
.equ PRESETS_PER_CAT,   256
.equ MIX_BUF_R_OFFSET,  1024   /* mix_buf right-channel float offset (bytes = 4*offset) */

/* ------------------------------------------------------------------ */
/* Preset record (40 bytes, packed, little endian).                    */
/* Table is indexed: index = category*256 + scene*16 + texture.        */
/* ------------------------------------------------------------------ */
.equ PRESET_SIZE,       40
.equ PR_NAME_ID,        0    /* u16: 0..4095 -> name = adj[id&63] + " " + noun[id>>6] */
.equ PR_CAT,            2    /* u8: 0..15  feel category                            */
.equ PR_SCENE,          3    /* u8: 0..15  scene phrase index inside the category   */
.equ PR_TEXTURE,        4    /* u8: 0..15  sonic texture phrase index               */
.equ PR_ENGINE,         5    /* u8: 0..7   voice architecture (see below)           */
.equ PR_WAVE1,          6    /* u8: 0..7   main oscillator wave                     */
.equ PR_WAVE2,          7    /* u8: 0..7   second oscillator wave                   */
.equ PR_DETUNE,         8    /* u8: 0..255 cents/spread 0..50                       */
.equ PR_MIX,            9    /* u8: 0..255 osc2 level / FM index                    */
.equ PR_SUB,            10   /* u8: 0..255 sub oscillator level                     */
.equ PR_NOISE,          11   /* u8: 0..255 noise / breath level                     */
.equ PR_CUTOFF,         12   /* u8: 0..255 30 Hz..19 kHz exponential                */
.equ PR_RESO,           13   /* u8: 0..255 resonance                                */
.equ PR_FTYPE,          14   /* u8: 0=LP24 1=LP12 2=BP 3=HP 4=Notch                 */
.equ PR_DRIVE,          15   /* u8: 0..255 saturation/drive                         */
.equ PR_ATTACK,         16   /* u8: 0..255 2 ms..8 s                                */
.equ PR_DECAY,          17   /* u8: 0..255 10 ms..6 s                               */
.equ PR_SUSTAIN,        18   /* u8: 0..255 sustain level                            */
.equ PR_RELEASE,        19   /* u8: 0..255 20 ms..10 s                              */
.equ PR_LFO_RATE,       20   /* u8: 0..255 0.05..20 Hz                              */
.equ PR_LFO_DEPTH,      21   /* u8: 0..255 vibrato/filter/tremolo depth             */
.equ PR_LFO_SHAPE,      22   /* u8: 0=sine 1=tri 2=saw 3=square 4=S&H               */
.equ PR_GLIDE,          23   /* u8: 0..255 analog pitch drift amount                */
.equ PR_REVERB,         24   /* u8: 0..255 reverb mix                               */
.equ PR_DELAY,          25   /* u8: 0..255 delay mix                                */
.equ PR_CHORUS,         26   /* u8: 0..255 chorus / ensemble width                  */
.equ PR_SHIMMER,        27   /* u8: 0..255 air/shimmer send                         */
.equ PR_M_WARMTH,       28   /* u8: 0..255 macro: Warmth                            */
.equ PR_M_AIR,          29   /* u8: 0..255 macro: Air                               */
.equ PR_M_GRIT,         30   /* u8: 0..255 macro: Grit                              */
.equ PR_M_WIDTH,        31   /* u8: 0..255 macro: Width                             */
.equ PR_M_MOTION,       32   /* u8: 0..255 macro: Motion                            */
.equ PR_M_TENSION,      33   /* u8: 0..255 macro: Tension                           */
.equ PR_M_SPACE,        34   /* u8: 0..255 macro: Space                             */
.equ PR_M_BLOOM,        35   /* u8: 0..255 macro: Bloom                            */
.equ PR_FENV_AMT,       36   /* u8: 0..255 filter envelope depth 0..3 octaves      */
.equ PR_FENV_DECAY,     37   /* u8: 0..255 filter envelope decay 12 ms..2.5 s      */
.equ PR_VEL_SENS,       38   /* u8: 0..255 velocity-to-brightness 0..1.8 octaves   */
.equ PR_PENV,           39   /* u8: hi nibble pitch env semitones, lo nibble 5ms*2^(n/4) */

/*
 * PR_ENGINE:
 *   0 Analog Poly   1 String Ensemble   2 FM Glass/Bell   3 Choir/Pad
 *   4 Pluck/Keys    5 Sub Bass          6 Organ/Drone     7 Hybrid Texture
 * PR_WAVE1 / PR_WAVE2:
 *   0 sine  1 triangle  2 saw (PolyBLEP)  3 square (PolyBLEP)
 *   4 pulse 25%  5 supersaw/saw-stack  6 hollow (sine+2nd harmonic)  7 saw+square
 *
 * Suggested mappings (implementations may refine):
 *   attack  s = 0.002 + (b/255)^2 * 8.0
 *   decay   s = 0.010 + (b/255)^2 * 6.0
 *   release s = 0.020 + (b/255)^2 * 10.0
 *   cutoff  Hz = 30 * 2^(b/255 * 9.35)
 *   reso    Q = 0.6 + (b/255)^2 * 18
 *   lfo Hz  = 0.05 * 2^(b/255 * 8.64)   (0.05 .. 20 Hz)
 *   detune  cents = (b/255) * 50
 *   fenv    oct   = (b/255) * 3.0
 *   fenv dec s    = 0.012 + (b/255)^2 * 2.5
 *   vel sens oct  = (b/255) * 1.8 * (velocity - 0.62)
 *   penv          = 2^((hi nibble)/12) decaying in 0.005*2^((lo nibble)/4) s
 */

/* ------------------------------------------------------------------ */
/* Preset data + text API  (src/presets.s, src/preset_text.s)          */
/* ------------------------------------------------------------------ */
/* preset_table: global label, 4096 records of 40 bytes.                */
/*   preset_count()                       -> eax = 4096                 */
/*   preset_get(edi=index)                -> rax = record ptr (clamped) */
/*   preset_build_name(rdi=rec, rsi=buf)  -> eax = len; NUL terminated, */
/*                                           buf >= 48 bytes            */
/*   preset_build_scene(rdi=rec, rsi=buf) -> eax = len; Capitalized    */
/*                                           scene phrase, no stop      */
/*   preset_build_texture(rdi=rec, rsi=buf)-> eax = len; lower-case     */
/*                                           texture phrase, no stop    */
/*   preset_build_desc(rdi=rec, rsi=buf)  -> eax = len; "Scene — texture." */
/*                                           (UTF-8 em dash), buf >= 192 */
/*   preset_category_name(edi=cat)        -> rax = ptr to ASCII NUL str */
/*                                           uppercase, e.g. "GRIEF"    */
/*   preset_category_sub(edi=cat)         -> rax = ptr to ASCII NUL str */
/*                                           e.g. "loss, absence"       */
/*   preset_category_count()              -> eax = 16                  */
/*                                                                     */
/* Phrase/structure rules:                                             */
/*   - scene phrase starts with a capital letter, no final punctuation  */
/*   - texture phrase starts lower-case, no final period                */
/*   - full desc = scene + " \xE2\x80\x94 " + texture + "."             */
/*   - all text ASCII except the em dash in preset_build_desc           */
/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */
/* DSP engine API  (src/dsp.s)                                         */
/* ------------------------------------------------------------------ */
/* dsp_init(rdi=preset_ptr)            -> eax=0                        */
/*     Selects preset, clears voices + FX state.                       */
/* dsp_note_on(esi=midi_note, edx=velocity 1..127) -> eax=0            */
/* dsp_note_off(edi=midi_note, 0 = all notes)      -> eax=0            */
/* dsp_render_block(rdi=out_s16_stereo, esi=frames)-> eax=frames       */
/*     Interleaved signed 16-bit stereo, 48 kHz.  Must handle          */
/*     frames=0..65536, any pointer, and always fill the buffer.       */
/* dsp_fx_init(rdi=preset_ptr)         -> eax=0        (src/fx.s)      */
/*     Reset FX state and map the preset FX bytes.                     */
/* dsp_render_fx(rdi=out_s16_stereo, esi=frames<=256) -> eax=frames   */
/*     Process mix_buf through the stereo FX bus and write S16.       */
/* mix_buf (src/dsp.s): 256-frame stereo float mix, L at offset 0 and  */
/*     R at MIX_BUF_R_OFFSET floats; global cross-module symbol.       */
/* dsp_set_macros(rdi=s8[8] offsets)   -> eax=0 (live, no voice reset) */
/*     Offsets are signed -100..+100 for the 8 Timbre DNA macros.      */
/* dsp_fx_update_live(rdi=preset_ptr)  -> eax=0        (src/fx.s)      */
/*     Updates FX mixes/damping/decay smoothly without clearing tails. */
/* Telemetry (src/fx.s): fx_scope_l/r (256 floats), fx_scope_pos (u32),*/
/*     fx_peak_l/r (float), fx_rms_l/r (float).                        */
/* dsp_is_active()                     -> eax=1 while gate/release/FX  */
/*     tail is audible, 0 when silent.                                 */
/* dsp_param_count()                   -> eax=optional (0 if unused)   */
/* Output is full-scale protected (soft limiter), no DC, no clipping.  */
/* Polyphony: up to 16 voices.  Must be pure SSE2 (no AVX).            */
/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */
/* Live audio backend  (src/audio.s)                                   */
/* ------------------------------------------------------------------ */
/* audio_live_start()                  -> eax=1 ok, 0 unavailable      */
/*     Tries CELLULOID_APLAY env path, then /usr/bin/aplay,            */
/*     /bin/aplay, /usr/local/bin/aplay.  Spawns:                      */
/*       aplay -q -t raw -f S16_LE -r 48000 -c 2                       */
/*     with a pipe on its stdin.                                       */
/* audio_live_write(rdi=s16_ptr, esi=frames) -> eax=frames or 0        */
/* audio_live_stop()                   -> void (closes pipe, reaps)    */
/* audio_live_active()                 -> eax=1 if backend connected   */
/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */
/* UI state, renderer and input  (src/ui.s, src/font.s)                */
/* ------------------------------------------------------------------ */
.equ UI_WIDTH,          1280
.equ UI_HEIGHT,         800
.equ UI_BAND_H,         16
.equ UI_BANDS,          50
.equ UI_BAND_PIXELS,    20480    /* 1280 * 16 */
.equ UI_BAND_BYTES,     81920    /* 1280 * 16 * 4 */

.equ UI_CUR_PRESET,     0        /* dword 0..4095, selected cue                 */
.equ UI_CATEGORY,       4        /* dword 0..15, current feel                  */
.equ UI_LIST_SCROLL,    8        /* dword 0..248, top visible cue row          */
.equ UI_PLAYING,        12       /* dword 0/1, audition latch                  */
.equ UI_NOTE,           16       /* dword midi note (60 = C4)                  */
.equ UI_OCTAVE,         20       /* dword 2..6 (base note = (octave+1)*12)     */
.equ UI_TICK,           24       /* dword animation tick                       */
.equ UI_AUDIO_LIVE,     28       /* dword 1 = live output connected            */
.equ UI_STATUS,         32       /* dword 0 normal, 1 = audio unavailable note */
.equ UI_NEED_REDRAW,    36       /* dword set to 1 by callbacks if redraw      */
.equ UI_TEX_FILTER,     40       /* dword -1 = all, 0..15 = archetype filter   */
.equ UI_VOICING,        44       /* dword 0=single, 1=5th, 2=triad, 3=open     */
.equ UI_MACROS,         48       /* 8 signed bytes (-100..+100) live offsets   */
.equ UI_EXPORT_FLASH,   56       /* dword toast timer after WAV export         */
.equ UI_EXPORT_REQ,     60       /* dword 1 = x11 should export current WAV    */
.equ UI_DRAG_KNOB,      64       /* dword -1 = none, 0..7 = active knob drag   */
.equ UI_DRAG_START_Y,   68       /* dword drag anchor Y                        */
.equ UI_DRAG_START_VAL, 72       /* dword drag anchor offset                   */
.equ UI_MACROS_DIRTY,   76       /* dword 1 = push macro offsets to DSP        */
.equ UI_LAST_KNOB,      80       /* dword last clicked knob (-1 none)          */
.equ UI_LAST_CLICK_MS,  84       /* qword monotonic ms of last knob click      */
.equ UI_EXPORT_OK,      92       /* dword 1 = last export ok, 0 = failed       */
.equ UI_SIZE,           128

/* ui_init(rdi=ctx): set all UI_* fields to defaults (preset 0, cat 0,   */
/*   scroll 0, playing 0, note 60, octave 4, tick 0, audio_live 0).     */
/* ui_render_band(rdi=ctx, esi=band_top, rdx=fb_ptr):                   */
/*   band_top in {0,16,...,784}; fb_ptr is 1280*16 uint32 pixels,       */
/*   top row first, stride 1280*4, pixel = 0x00RRGGBB.  Must overwrite  */
/*   all 20480 pixels, clipped to screen (band 49 is rows 784..799).    */
/* ui_click(rdi=ctx, esi=x, edx=y) -> eax=1 if state changed, else 0.  */
/* ui_drag(rdi=ctx, esi=x, edx=y)  -> eax=1 if state changed, else 0.  */
/* ui_release(rdi=ctx)             -> eax=1 if state changed, else 0.  */
/* ui_key(rdi=ctx, esi=keysym)     -> eax=1 if state changed, else 0.  */
/*   Keysym values: ASCII for letters (a..z, A..Z), XK_LEFT 0xFF51,     */
/*   XK_UP 0xFF52, XK_RIGHT 0xFF53, XK_DOWN 0xFF54, XK_SPACE 0x20,      */
/*   XK_RETURN 0xFF0D.  Escape / q-close is handled by x11.s.           */
/*   Note keys: a w s e d f t g y h u j k -> C C# D D# E F F# G G# A A# B C */
/*   z / x = octave down / up.  Space = toggle UI_PLAYING.              */
/*   r = reset live macros, v = cycle voicing, f = random cue,          */
/*   [ / ] = cycle texture filter, e/p = export WAV.                    */
/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */
/* X11 interactive front end  (src/x11.s)                              */
/* ------------------------------------------------------------------ */
/* x11_run() -> eax (0 normal exit, negative on fatal display error)    */
/*   Opens DISPLAY (:N unix socket), creates a 1280x800 window named    */
/*   "CELLULOID 86", renders UI bands, handles Expose/Key/Button/Motion  */
/*   events, drives dsp_* and audio_live_* for auditioning, and updates */
/*   WM_NAME with current cue/note/playing state for testability.       */
/*   Returns on Escape / window destroy / connection loss.              */
/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */
/* OS + text helpers  (src/io.s)                                       */
/* ------------------------------------------------------------------ */
/* io_write_all(rdi=fd, rsi=buf, rdx=len) -> rax=0 ok, neg errno fail   */
/* io_read_all(rdi=fd, rsi=buf, rdx=len)  -> rax=bytes read or neg      */
/* io_open_write(rdi=path)                -> rax=fd (O_WRONLY|CREAT|TRUNC 0644) */
/* io_close(edi=fd)                                                     */
/* io_strlen(rdi=s)                       -> rax                        */
/* io_print(rdi=s)                        -> write(1, s)                */
/* io_println(rdi=s)                      -> write(1, s + "\n")         */
/* io_print_err(rdi=s)                    -> write(2, s)                */
/* io_print_uint(edi=val)                 -> decimal to stdout          */
/* io_u32_to_dec(edi=val, rsi=buf)        -> eax=len, NUL terminated    */
/* io_atoi(rdi=s)                         -> eax=value, -1 on error     */
/* io_parse_ms(rdi=s)                     -> eax=milliseconds ("6.5" -> 6500), -1 error */
/* io_sleep_ms(edi=ms)                                                  */
/* io_clock_us()                          -> rax CLOCK_MONOTONIC us     */
/* io_getenv(rdi=name)                    -> rax=value ptr or 0         */
/* ------------------------------------------------------------------ */

/* X11 keysyms used by ui_key / x11_run */
.equ XK_SPACE,          0x20
.equ XK_RETURN,         0xFF0D
.equ XK_ESCAPE,         0xFF1B
.equ XK_LEFT,           0xFF51
.equ XK_UP,             0xFF52
.equ XK_RIGHT,          0xFF53
.equ XK_DOWN,           0xFF54
.equ XK_HOME,           0xFF50
.equ XK_END,            0xFF57

/* Syscall numbers (x86-64 Linux) */
.equ NR_read,           0
.equ NR_write,          1
.equ NR_open,           2
.equ NR_close,          3
.equ NR_stat,           4
.equ NR_mmap,           9
.equ NR_munmap,         11
.equ NR_rt_sigaction,   13
.equ NR_rt_sigprocmask, 14
.equ NR_ioctl,          16
.equ NR_pipe,           22
.equ NR_nanosleep,      35
.equ NR_getpid,         39
.equ NR_socket,         41
.equ NR_connect,        42
.equ NR_accept,         43
.equ NR_sendto,         44
.equ NR_recvfrom,       45
.equ NR_bind,           49
.equ NR_listen,         50
.equ NR_fork,           57
.equ NR_execve,         59
.equ NR_exit,           60
.equ NR_wait4,          61
.equ NR_kill,           62
.equ NR_uname,          63
.equ NR_fcntl,          72
.equ NR_gettimeofday,   96
.equ NR_getrusage,      98
.equ NR_tgkill,         234
.equ NR_clock_gettime,  228
.equ NR_poll,           7
.equ NR_pipe2,          293
.equ NR_exit_group,     231
.equ NR_set_tid_address, 218
.equ AF_UNIX,           1
.equ SOCK_STREAM,       1
.equ CLOCK_MONOTONIC,   1
