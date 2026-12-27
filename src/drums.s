/*
 * CELLULOID 86 — General MIDI drum kit for song renders and live play (Chunk 1).
 *
 * Every hit is a struck object: up to 160 decaying modes (drum skin, metal plate or bar) plus two layers
 * of filtered noise for wires, sticks and wash. Harder strokes are shorter contacts, so they excite
 * higher modes. No two hits are the same: strike position, tuning and noise vary a little each time.
 * Pitches, decays and levels of the common drums were fitted to recordings of a real kit (Salamander Drumkit,
 * CC BY-SA 3.0); claves, triangle, tambourine and guiro follow measurements of University of Iowa recordings;
 * snare, toms and open congas were then refitted to Freesound recordings of several drums.
 * Only measurements were used: no sample data is in this program.
 * All voices share one small room. Setup math is x87 (once per hit), rendering is AVX2.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ DR_VOICES, 32
.equ DR_LINE,   4096               /* floats per room delay line */
.equ DR_BLOCK,  384
.equ DR_FIRST,  35                 /* GM notes 35..81 */
.equ DR_LAST,   81
.equ DR_HAND,   60                 /* bongos and up: hand percussion */

/* voice */
.equ DR_MODES,  160
.equ DV_X,          0*4*DR_MODES       /* f32[DR_MODES]: modes as rotating phasors */
.equ DV_Y,          1*4*DR_MODES
.equ DV_C,          2*4*DR_MODES
.equ DV_S,          3*4*DR_MODES
.equ DV_W,          4*4*DR_MODES       /* rad/sample, for the pitch drop of a stretched skin */
.equ DV_GL,         5*4*DR_MODES
.equ DV_GR,         6*4*DR_MODES
.equ DV_D,          7*4*DR_MODES       /* how much of the mode builds up after the hit */
.equ DV_H,       8*4*DR_MODES
.equ DV_NB,         DV_H + 0           /* bytes of modes in use (multiple of 32) */
.equ DV_LIFE,       DV_H + 4           /* frames left, 0 = free */
.equ DV_ENV,        DV_H + 8
.equ DV_ENVK,       DV_H + 12          /* below 1 once choked */
.equ DV_DW,         DV_H + 16
.equ DV_DWK,        DV_H + 20
.equ DV_CHOKE,      DV_H + 24
.equ DV_RTN,        DV_H + 28          /* extra bursts left (claps, ratchets) */
.equ DV_RTI,        DV_H + 32
.equ DV_RTT,        DV_H + 36
.equ DV_B,          DV_H + 40          /* build-up still missing, and its decay */
.equ DV_BK,         DV_H + 44
.equ DV_ND,         DV_H + 48          /* f32[4] = layer 1 left, right, layer 2 left, right */
.equ DV_NA,         DV_H + 64
.equ DV_KD,         DV_H + 80
.equ DV_KA,         DV_H + 96
.equ DV_NG,         DV_H + 112
.equ DV_A1,         DV_H + 128
.equ DV_A2,         DV_H + 144
.equ DV_A3,         DV_H + 160
.equ DV_K,          DV_H + 176
.equ DV_HP,         DV_H + 192         /* all ones = highpass, 0 = bandpass */
.equ DV_IC,         DV_H + 208         /* 4 x f32[4] filter state */
.equ DV_SEND,        DV_H + 272         /* share that reaches the room */
.equ DV_SIZE,    DV_H + 288

/* patch: f32 each */
.equ DP_KIND,   0                  /* 0 skin, 1 plate, 2 bar, 3 bell, 4 triangle */
.equ DP_F0,     4                  /* lowest mode, Hz */
.equ DP_F1,     8                  /* highest mode, plates only */
.equ DP_T,      12                 /* seconds to -60 dB at F0 */
.equ DP_TS,     16                 /* decay ~ (f/F0)^-TS */
.equ DP_AS,     20                 /* level ~ (f/F0)^-AS */
.equ DP_FC,     24                 /* stick contact cutoff at velocity 100, Hz */
.equ DP_G,      28
.equ DP_GD,     32                 /* pitch drop depth and time constant */
.equ DP_GT,     36
.equ DP_N1,     40                 /* two layers of: Hz, damping, highpass, gain, attack s, decay s */
.equ DP_N2,     64
.equ DP_RTN,    88
.equ DP_RTI,    92                 /* seconds */
.equ DP_CHOKE,  96
.equ DP_LV,     100                /* level: also scales the two gains above */
.equ DP_FK,     104                /* above this the modes die off faster, Hz */
.equ DP_BT,     108                /* highs of a plate swell with this time constant, s; 0 = at once */
.equ DP_SIZE,   112

.section .rodata
.balign 32
.Ld_rofs: .long -887, -1051, -1259, -1433, -1613, -1871, -2129, -2399          /* delays, samples */
.Ld_rmask: .long DR_LINE - 1, DR_LINE - 1, DR_LINE - 1, DR_LINE - 1, DR_LINE - 1, DR_LINE - 1, DR_LINE - 1, DR_LINE - 1
.Ld_rbase: .long 0*DR_LINE, 1*DR_LINE, 2*DR_LINE, 3*DR_LINE, 4*DR_LINE, 5*DR_LINE, 6*DR_LINE, 7*DR_LINE
.Ld_fb:   .float 0.808, 0.777, 0.739, 0.709, 0.679, 0.638, 0.600, 0.562   /* 0.6 s */
.Ld_inl:  .float 1, 0, -1, 0, 1, 0, -1, 0
.Ld_inr:  .float 0, 1, 0, -1, 0, 1, 0, -1
.Ld_quart:.float 0.25
.Ld_damp: .float 0.42
.Ld_wet:  .float 0.30
.Ld_close: .float 0.2              /* hand percussion is played close to its microphone */
.Ld_nz:   .float 4.656613e-10
.Ld_1:    .float 1, 1, 1, 1
.Ld_2:    .float 2, 2, 2, 2
.Ld_3:    .float 3
.Ld_m3:   .float -3
.Ld_9:    .float 9
.Ld_27:   .float 27
.Ld_full: .float 24000             /* loudest hit: leaves the band as much room as fc_head in dsp.s leaves its notes */
.Ld_knee: .float 27000
.Ld_room: .float 5700              /* what is left above the knee */
.Ld_abs:  .long 0x7FFFFFFF
.Ld_half: .float 0.5
.Ld_sr:   .float 48000
.Ld_wk:   .float 1.308996939e-4    /* 2 pi / 48000 */
.Ld_pik:  .float 6.544984695e-5    /* pi / 48000 */
.Ld_t60:  .float -2.076205e-4      /* log2(0.001) / 48000 */
.Ld_tau:  .float -3.005615e-5      /* log2(1/e) / 48000 */
.Ld_100:  .float 100
.Ld_i40:  .float 0.025
.Ld_i12:  .float 0.083333333
.Ld_velp: .float 1.6
.Ld_i127: .float 0.0078740157
.Ld_1p4:  .float 1.4
.Ld_inm:  .float 0.00625          /* 1 / DR_MODES */
.Ld_bf:   .float 3000
.Ld_i64:  .float 0.015625
.Ld_i32k: .float 3.0517578e-5
.Ld_det:  .float 0.004
.Ld_clap: .float 0.12
.Ld_vary: .float 0.35
.Ld_top:  .float 20000
.Ld_chk:  .float 0.9988            /* choke: 17 ms */

/* mode frequency ratios: circular skin, free bar, bell plate, triangle; 0 ends */
.Ld_rat:  .float 1, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501, 3.600, 4.060, 4.154, 4.610, 4.832, 5.131, 5.412, 5.977
          .float 1, 2.756, 5.404, 8.933, 1.006, 3.62, 6.9, 0
          .float 1, 1.504, 2.31, 2.98, 3.87, 4.21, 5.53, 6.41
          .float 1, 1.93, 1.951, 2.87, 2.893, 3.56, 3.71, 4.39, 4.42, 4.93, 5.58, 5.62, 6.27, 7.01, 7.76, 8.63   /* bent rod: pairs in and out of its plane beat */
.Ld_kn:   .byte 16, DR_MODES, 7, 8, 16
.Ld_kr:   .byte 0, 0, 16, 24, 32

.balign 4
.macro dp kind, f0, f1, t, ts, as, fc, g, gd=0, gt=0.02
    .float \kind, \f0, \f1, \t, \ts, \as, \fc, \g, \gd, \gt
.endm
.macro dn hz=1000, k=1, hp=0, g=0, a=0.0002, t=0.01
    .float \hz, \k, \hp, \g, \a, \t
.endm
.macro dx n=0, i=0, choke=0, lv=1, fk=9000, bt=0
    .float \n, \i, \choke, \lv, \fk, \bt
.endm
.Ld_pat:
/* 0 kick */        dp 0, 49.4, 0, 0.689, 0.342, 2.33, 300, 1.07, 1.3, 0.016
                    dn 2620, 1.84, 0, 1.79, 0.00095, 0.0192
                    dn 1350, 2, 0, 0.966, 0.00199, 0.0978
                    dx 0, 0, 0, 0.694, 11030, 0
/* 1 snare */       dp 0, 194, 0, 0.451, 0.185, 1.4, 1639, 0.375, 0.5, 0.0102
                    dn 2625, 2, 0, 0.91, 0.00428, 0.402
                    dn 8969, 0.443, 1, 0.0182, 0.000376, 0.0135
                    dx 0, 0, 0, 0.852, 9518, 0
/* 2 rim shot */    dp 0, 194, 0, 0.277, 0, 1.32, 774, 0.405, 0.08, 0.012
                    dn 3050, 2, 0, 0.575, 0.0124, 0.342
                    dn 2670, 1.15, 0, 0.532, 0.000155, 0.0212
                    dx 0, 0, 0, 1.09, 10760, 0
/* 3 side stick */  dp 3, 590, 0, 0.133, 0.0118, 0.343, 4710, 0.166, 0, 0.02
                    dn 515, 2, 0, 1.38, 0.000111, 0.0934
                    dn 6180, 0.3, 1, 0.0614, 0.00448, 0.135
                    dx 0, 0, 0, 0.782, 20000, 0
/* 4 clap */        dp 2, 1000, 0, 0.02, 0.5, 0.3, 3000, 0
                    dn 1250, 0.75, 0, 1.5, 0.0003, 0.04
                    dn 3400, 1.2, 0, 0.35, 0.002, 0.07
                    dx 3, 0.0105, 0, 1.49
/* 5 tom */         dp 0, 97.9, 0, 2.4, 1.79, 2.44, 1943, 0.637, 0.295, 0.06
                    dn 3664, 2, 0, 1.51, 0.00171, 0.0526
                    dn 430, 1.99, 0, 1.63, 0.00285, 0.169
                    dx 0, 0, 0, 0.692, 1420, 0
/* 6 closed hat */  dp 1, 268, 14660, 0.12, 0, 1.11, 5180, 0.0365, 0, 0.02
                    dn 8130, 0.823, 1, 2.41, 0.00396, 0.1
                    dn 5600, 1.95, 0, 9, 0.00535, 0.05
                    dx 0, 0, 1, 0.104, 16440, 0.0151
/* 7 pedal hat */   dp 1, 218, 17510, 0.12, 1.6, 2.44, 6290, 0.0192, 0, 0.02
                    dn 1370, 2, 1, 0.677, 0.0197, 0.1
                    dn 652, 0.715, 0, 0.41, 0.00283, 0.05
                    dx 0, 0, 1, 1.08, 19690, 0.0241
/* 8 open hat */    dp 1, 361, 17840, 5.98, 0, 0.544, 24000, 0.0937, 0, 0.02
                    dn 3940, 0.67, 1, 0.864, 0.00268, 0.5
                    dn 15000, 1.47, 0, 4.65, 0.000395, 0.3
                    dx 0, 0, 1, 0.0568, 18280, 0.0198
/* 9 crash */       dp 1, 229, 19000, 4.06, 0, 0.335, 24000, 0.0752, 0, 0.02
                    dn 3720, 0.307, 1, 0.48, 0.0507, 0.623
                    dn 10450, 1.86, 0, 0.322, 0.000196, 0.217
                    dx 0, 0, 0, 0.377, 19940, 0.0611
/* 10 ride */       dp 1, 257, 18910, 8.47, 0, 0.753, 24000, 0.0601, 0, 0.02
                    dn 3300, 0.697, 1, 0.7, 0.000634, 0.5
                    dn 9150, 2, 0, 6.57, 0.000408, 0.0145
                    dx 0, 0, 0, 0.0655, 9530, 0.0128
/* 11 ride bell */  dp 1, 408, 18100, 3.73, 0, 0.345, 13520, 0.05, 0, 0.02
                    dn 6940, 0.3, 1, 0.537, 0.0001, 0.3
                    dn 4120, 2, 0, 4.78, 0.000582, 0.0999
                    dx 0, 0, 0, 0.069, 15440, 0.0179
/* 12 china */      dp 1, 291, 15200, 3.82, 0.168, -0.511, 8490, 0.0403, 0, 0.02
                    dn 3690, 0.528, 0, 9, 0.00944, 0.5
                    dn 7030, 0.547, 1, 0.73, 0.000212, 0.0329
                    dx 0, 0, 0, 0.109, 16510, 0.0773
/* 13 tambourine */ dp 1, 5600, 19500, 0.6, 0, -0.6, 20000, 0.07
                    dn 11500, 0.8, 1, 0.5, 0.001, 0.2
                    dn 1800, 1, 0, 0.2, 0.0003, 0.02
                    dx 2, 0.019, 0, 0.092, 20000
/* 14 cowbell */    dp 3, 490, 0, 1.07, 1.6, 2.5, 353, 0.134, 0, 0.02
                    dn 3890, 2, 0, 0.743, 0.00206, 0.0263
                    dn 269, 2, 0, 0.001, 0.000102, 0.0807
                    dx 0, 0, 0, 2.05, 567, 0
/* 15 bongo */      dp 0, 240, 0, 0.42, 0.9, 1.05, 2400, 0.62, 0.05, 0.02
                    dn 1700, 0.8, 0, 0.45, 0.0002, 0.018
                    dn
                    dx 0, 0, 0, 0.202
/* 16 muted conga */ dp 0, 330, 0, 0.09, 0.6, 0.6, 3600, 0.52, 0.05, 0.01
                    dn 2300, 0.7, 0, 0.85, 0.0002, 0.028
                    dn
                    dx 0, 0, 0, 0.153
/* 17 agogo */      dp 3, 800, 0, 0.85, 0.6, 0.6, 7000, 0.36
                    dn 5200, 0.8, 0, 0.2, 0.0001, 0.01
                    dn
                    dx 0, 0, 0, 0.247
/* 18 shaker */     dp 2, 1000, 0, 0.02, 0.5, 0.3, 3000, 0
                    dn 6400, 0.9, 0, 0.9, 0.007, 0.15
                    dn 9000, 1, 1, 0.22, 0.004, 0.05
                    dx 0, 0, 0, 0.541
/* 19 guiro */      dp 2, 1000, 0, 0.02, 0.5, 0.3, 3000, 0
                    dn 2760, 0.35, 0, 0.8, 0.0008, 0.022
                    dn 1780, 0.25, 0, 2, 0.0008, 0.022
                    dx 9, 0.0095, 0, 1.05
/* 20 claves */     dp 2, 2480, 0, 0.062, 0.3, 0.9, 9000, 0.6
                    dn 4000, 0.8, 0, 0.3, 0.0001, 0.006
                    dn
                    dx 0, 0, 0, 0.291
/* 21 wood block */ dp 2, 880, 0, 0.11, 0.6, 0.55, 5000, 0.62
                    dn 1900, 0.7, 0, 0.45, 0.0002, 0.016
                    dn
                    dx 0, 0, 0, 0.241
/* 22 triangle */   dp 4, 1950, 0, 7.5, 0.1, -1, 8500, 0.12
                    dn 9000, 0.8, 0, 0.12, 0.0001, 0.006
                    dn
                    dx 0, 0, 2, 0.075, 14000
/* 23 whistle */    dp 2, 1000, 0, 0.02, 0.5, 0.3, 3000, 0
                    dn 2350, 0.02, 0, 9, 0.012, 0.3
                    dn 4800, 0.6, 0, 0.1, 0.012, 0.3
                    dx 3, 0.03, 0, 0.835

/* 24 long guiro */ dp 2, 1000, 0, 0.02, 0.5, 0.3, 3000, 0
                    dn 2760, 0.35, 0, 0.8, 0.0008, 0.022
                    dn 1780, 0.25, 0, 2, 0.0008, 0.022
                    dx 26, 0.0135, 0, 0.9

/* 25 splash */     dp 1, 449, 11820, 1.5, 0, 0.0338, 23670, 0.0217, 0, 0.02
                    dn 8000, 0.482, 1, 1.03, 0.0448, 0.5
                    dn 8970, 0.881, 0, 0.262, 0.000136, 0.0638
                    dx 0, 0, 0, 0.566, 20000, 0.275
/* 26 held triangle */ dp 4, 1950, 0, 0.3, 0.3, -1, 8500, 0.12
                    dn 9000, 0.8, 0, 0.12, 0.0001, 0.006
                    dn
                    dx 0, 0, 2, 0.075, 14000
/* 27 vibraslap */   dp 2, 1000, 0, 0.02, 0.5, 0.3, 3000, 0
                    dn 3100, 0.4, 0, 0.9, 0.0008, 0.022
                    dn
                    dx 9, 0.0095, 0, 1.26

/* 28 conga */      dp 0, 240, 0, 0.983, 0.716, 2.03, 2410, 0.239, 0.185, 0.0166
                    dn 2344, 2, 0, 0.228, 0.000199, 0.0569
                    dn
                    dx 0, 0, 0, 0.55
/* 29 low bongo */  dp 0, 275, 0, 0.254, 0.037, 1.97, 645, 0.599, 0.241, 0.037
                    dn 991, 0.89, 0, 2.04, 0.0005, 0.0674
                    dn 4395, 1.52, 0, 0.182, 0.0004, 0.031
                    dx 0, 0, 0, 0.35, 3690

/* GM note -> patch, semitones, pan (-64..63, audience view) */
.Ld_map:
    .byte 0,-2,0,   0,0,0,    3,0,-14,  1,0,-5,   4,0,8,    2,0,-5          /* 35 kicks, stick, snare, clap, snare 2 */
    .byte 5,-7,40,  6,0,-30,  5,-4,28,  7,0,-30,  5,0,14,   8,0,-30         /* 41 toms and hats */
    .byte 5,3,0,    5,6,-14,  9,0,-38,  5,9,-26,  10,0,36,  12,0,46         /* 47 toms, crash, ride, china */
    .byte 11,0,36,  13,0,20,  25,0,-20,  14,0,16,  9,-2,44,  27,-5,-20       /* 53 bell, tambourine, splash, cowbell */
    .byte 10,2,42,  15,10,-28, 29,0,-28, 16,3,24, 28,0,24,  28,-7,18        /* 59 ride 2, bongos, congas */
    .byte 5,12,-34, 5,8,-24,  17,5,30,  17,0,30,  18,0,-40, 18,0,36         /* 65 timbales, agogos, cabasa, maracas */
    .byte 23,0,20,  23,0,20,  19,0,-24, 24,0,-24, 20,0,22,  21,5,-18        /* 71 whistles, guiros, claves, blocks */
    .byte 21,0,-18, 15,14,26, 15,8,26,  26,0,-32, 22,0,-32                  /* 77 block, cuicas, triangles */
.if . - .Ld_map != 3*(DR_LAST - DR_FIRST + 1) ; .error "drum map size" ; .endif

.section .bss
.balign 32
dr_voice:  .zero DR_VOICES*DV_SIZE
dr_line:   .zero 8*DR_LINE*4
dr_buf:    .zero DR_BLOCK*8
dr_send:   .zero DR_BLOCK*8         /* room input, right after dr_buf */
dr_lp:     .zero 32
dr_out:    .zero DR_BLOCK*4
dr_rng:    .zero 16                /* noise, 4 lanes */
dr_pos:    .zero 4
dr_rand:   .zero 4                 /* strike variation */
dr_seed:   .zero 4                 /* fixed per patch: a cymbal keeps its own modes */
dr_tmp:    .zero 4
dr_near:   .zero 4
dr_gain:   .zero 4
dr_fmul:   .zero 4
dr_cut:    .zero 4
dr_hard:   .zero 4                 /* contact cutoff against velocity 100 */
dr_panl:   .zero 4
dr_panr:   .zero 4
dr_long:   .zero 4                 /* longest decay, seconds */
dr_tail:   .zero 4                 /* frames until the longest hall is silent too; the song ends sooner on digital silence */
dr_end:

.section .text
/* drum_init: silence, and the same random sequence for every render */
.globl drum_init
drum_init:
    lea rdi, [rip + dr_voice] ; mov ecx, offset dr_end - dr_voice ; xor eax, eax ; rep stosb
    lea rdi, [rip + dr_rng] ; mov DWORD PTR [rdi], 0x1D872B41 ; mov DWORD PTR [rdi + 4], 0x5F356495
    mov DWORD PTR [rdi + 8], 0x32C1FE07 ; mov DWORD PTR [rdi + 12], 0x7A3B90D3 ; mov DWORD PTR [rip + dr_rand], 1
    ret

/* x87: st0 = 2^st0 */
.Lx2: fld st(0) ; frndint ; fsub st(1), st ; fxch ; f2xm1 ; fadd DWORD PTR [rip + .Ld_1] ; fscale ; fstp st(1) ; ret
/* x87: st0 = st0^st1 (st0 > 0), pops both */
.Lxp: fyl2x ; jmp .Lx2
/* rdx = state: next random value on the x87 stack, -1..1 */
.Lxr: imul eax, [rdx], 1664525 ; add eax, 1013904223 ; mov [rdx], eax ; sar eax, 16 ; mov [rip + dr_tmp], eax
    fild DWORD PTR [rip + dr_tmp] ; fmul DWORD PTR [rip + .Ld_i32k] ; ret
/* x87: st0 seconds -> per-sample factor to -60 dB; keeps the longest */
.Lxt: fld DWORD PTR [rip + dr_long] ; fcomip st, st(1) ; jae 1f ; fst DWORD PTR [rip + dr_long]
1:  fdivr DWORD PTR [rip + .Ld_t60] ; jmp .Lx2

/* drum_hit(edi = GM note, esi = velocity 1..127) */
.globl drum_hit
drum_hit:
    sub edi, DR_FIRST ; cmp edi, DR_LAST - DR_FIRST ; ja .Ldh_no
    push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov eax, [rip + .Ld_1] ; cmp edi, DR_HAND - DR_FIRST ; cmovae eax, [rip + .Ld_close] ; mov [rip + dr_near], eax
    lea rax, [rip + .Ld_map] ; lea ecx, [rdi + rdi*2] ; add rax, rcx
    movzx ecx, BYTE PTR [rax] ; imul edx, ecx, 0x3C6EF35F ; mov [rip + dr_seed], edx
    imul ecx, ecx, DP_SIZE ; lea r12, [rip + .Ld_pat] ; add r12, rcx

    /* pitch: semitones plus a trace of variation */
    movsx ecx, BYTE PTR [rax + 1] ; mov [rip + dr_tmp], ecx ; fild DWORD PTR [rip + dr_tmp] ; fmul DWORD PTR [rip + .Ld_i12]
    movsx ecx, BYTE PTR [rax + 2] ; push rcx ; lea rdx, [rip + dr_rand] ; call .Lxr ; fmul DWORD PTR [rip + .Ld_det] ; faddp
    call .Lx2 ; fstp DWORD PTR [rip + dr_fmul]
    /* balance: 1 +- pan */
    pop rcx ; mov [rip + dr_tmp], ecx ; fild DWORD PTR [rip + dr_tmp] ; fmul DWORD PTR [rip + .Ld_i64]
    fld DWORD PTR [rip + .Ld_1] ; fsub st, st(1) ; fstp DWORD PTR [rip + dr_panl]
    fadd DWORD PTR [rip + .Ld_1] ; fstp DWORD PTR [rip + dr_panr]
    /* stroke: level and contact cutoff */
    mov [rip + dr_tmp], esi
    fld DWORD PTR [rip + .Ld_velp] ; fild DWORD PTR [rip + dr_tmp] ; fmul DWORD PTR [rip + .Ld_i127] ; call .Lxp
    fst DWORD PTR [rip + dr_tmp] ; fmul DWORD PTR [r12 + DP_LV] ; fstp DWORD PTR [rip + dr_gain] ; push QWORD PTR [rip + dr_tmp] ; mov [rip + dr_tmp], esi
    fild DWORD PTR [rip + dr_tmp] ; fsub DWORD PTR [rip + .Ld_100] ; fmul DWORD PTR [rip + .Ld_i40] ; call .Lx2
    fst DWORD PTR [rip + dr_hard]
    fmul DWORD PTR [r12 + DP_FC] ; fstp DWORD PTR [rip + dr_cut]
    mov DWORD PTR [rip + dr_long], 0

    /* choke the group, then take a free voice or the one nearest its end */
    cvttss2si r8d, [r12 + DP_CHOKE] ; lea rcx, [rip + dr_voice] ; mov rbx, rcx ; mov edx, DR_VOICES
.Ldh_v:
    test r8d, r8d ; jz .Ldh_n ; cmp [rcx + DV_CHOKE], r8d ; jne .Ldh_n
    mov eax, [rip + .Ld_chk] ; mov [rcx + DV_ENVK], eax ; mov eax, 9600 ; cmp [rcx + DV_LIFE], eax ; jbe .Ldh_n ; mov [rcx + DV_LIFE], eax
.Ldh_n: mov eax, [rcx + DV_LIFE] ; cmp eax, [rbx + DV_LIFE] ; cmovb rbx, rcx
    add rcx, DV_SIZE ; dec edx ; jnz .Ldh_v
    mov rdi, rbx ; mov ecx, DV_SIZE/4 ; xor eax, eax ; rep stosd
    mov [rbx + DV_CHOKE], r8d ; mov eax, [rip + .Ld_1] ; mov [rbx + DV_ENV], eax ; mov [rbx + DV_ENVK], eax
    mov eax, [rip + dr_near] ; mov [rbx + DV_SEND], eax
    cvttss2si eax, [r12 + DP_KIND] ; cmp eax, 2 ; jne 1f ; mov eax, [rip + .Ld_clap] ; mov [rbx + DV_SEND], eax     /* claps: little hall, they stop short */
1:

    /* modes: r13d index, r14d count */
    cvttss2si r15d, [r12 + DP_KIND] ; lea rax, [rip + .Ld_kn] ; movzx r14d, BYTE PTR [rax + r15] ; xor r13d, r13d
    lea eax, [r14*4 + 31] ; and eax, -32 ; cmp DWORD PTR [r12 + DP_G], r13d ; jne .Ldh_nb ; xor eax, eax ; xor r14d, r14d
.Ldh_nb: mov [rbx + DV_NB], eax
.Ldh_m: cmp r13d, r14d ; jae .Ldh_md
    cmp r15d, 1 ; je .Ldh_pl
    lea rax, [rip + .Ld_kr] ; movzx eax, BYTE PTR [rax + r15] ; add eax, r13d ; lea rcx, [rip + .Ld_rat] ; fld DWORD PTR [rcx + rax*4] ; jmp .Ldh_f
.Ldh_pl:                                                       /* plate: denser towards the bottom, jittered, fixed per cymbal */
    mov [rip + dr_tmp], r13d ; fld DWORD PTR [rip + .Ld_1p4] ; fild DWORD PTR [rip + dr_tmp] ; lea rdx, [rip + dr_seed] ; call .Lxr
    fmul DWORD PTR [rip + .Ld_half] ; faddp ; fadd DWORD PTR [rip + .Ld_1] ; fmul DWORD PTR [rip + .Ld_inm] ; call .Lxp
    fld DWORD PTR [r12 + DP_F1] ; fdiv DWORD PTR [r12 + DP_F0] ; fsub DWORD PTR [rip + .Ld_1] ; fmulp ; fadd DWORD PTR [rip + .Ld_1]
.Ldh_f:                                                        /* st0 = f/F0 */
    fld DWORD PTR [r12 + DP_TS] ; fchs ; fld st(1) ; call .Lxp ; fmul DWORD PTR [r12 + DP_T]
    fld st(1) ; fmul DWORD PTR [r12 + DP_F0] ; fdiv DWORD PTR [r12 + DP_FK] ; fmul st, st ; fadd DWORD PTR [rip + .Ld_1] ; fdivp ; call .Lxt   /* st0 = decay, st1 = ratio */
    fld DWORD PTR [r12 + DP_AS] ; fchs ; fld st(2) ; call .Lxp                                             /* amp, decay, ratio */
    fld st(2) ; fmul DWORD PTR [r12 + DP_F0] ; fmul DWORD PTR [rip + dr_fmul]                              /* Hz, amp, decay, ratio */
    fld DWORD PTR [rip + .Ld_top] ; fcomip st, st(1) ; ja 1f ; fldz ; fstp st(2)                           /* above hearing: mute */
1:  cmp DWORD PTR [r12 + DP_BT], 0 ; je 1f
    fld st(0) ; fdiv DWORD PTR [rip + .Ld_bf] ; fmul st, st ; fld st(0) ; fadd DWORD PTR [rip + .Ld_1] ; fdivp ; fstp DWORD PTR [rbx + r13*4 + DV_D]
1:  fld st(0) ; fdiv DWORD PTR [rip + dr_cut] ; fmul st, st ; fadd DWORD PTR [rip + .Ld_1] ; fdivp st(2), st
    lea rdx, [rip + dr_rand] ; call .Lxr ; fmul DWORD PTR [rip + .Ld_vary] ; fadd DWORD PTR [rip + .Ld_1] ; fmulp st(2), st
    fxch ; fmul DWORD PTR [r12 + DP_G] ; fmul DWORD PTR [rip + dr_gain]
    lea rdx, [rip + dr_seed] ; call .Lxr ; fldz ; fcomip st, st(1) ; fstp st(0) ; jbe 1f ; cmp r15d, 1 ; jne 1f ; fchs
1:  fstp DWORD PTR [rbx + r13*4 + DV_X]                                                                    /* Hz, decay, ratio */
    fmul DWORD PTR [rip + .Ld_wk] ; fst DWORD PTR [rbx + r13*4 + DV_W] ; fsincos                           /* cos, sin, decay */
    fmul st, st(2) ; fstp DWORD PTR [rbx + r13*4 + DV_C] ; fmulp ; fstp DWORD PTR [rbx + r13*4 + DV_S] ; fstp st(0)
    /* each mode leans to one side; plates spread wide, skins little */
    lea rdx, [rip + dr_seed] ; call .Lxr ; fmul DWORD PTR [rip + .Ld_half] ; cmp r15d, 1 ; je 1f ; fmul DWORD PTR [rip + .Ld_half]
1:  fld DWORD PTR [rip + .Ld_1] ; fsub st, st(1) ; fmul DWORD PTR [rip + dr_panl] ; fstp DWORD PTR [rbx + r13*4 + DV_GL]
    fadd DWORD PTR [rip + .Ld_1] ; fmul DWORD PTR [rip + dr_panr] ; fstp DWORD PTR [rbx + r13*4 + DV_GR]
    inc r13d ; jmp .Ldh_m
.Ldh_md:
    fld DWORD PTR [r12 + DP_GD] ; fmul DWORD PTR [rsp] ; pop rax ; fstp DWORD PTR [rbx + DV_DW]            /* harder = more stretch */
    fld DWORD PTR [rip + .Ld_tau] ; fdiv DWORD PTR [r12 + DP_GT] ; call .Lx2 ; fstp DWORD PTR [rbx + DV_DWK]

    cmp DWORD PTR [r12 + DP_BT], 0 ; je 1f
    mov eax, [rip + .Ld_1] ; mov [rbx + DV_B], eax ; fld DWORD PTR [rip + .Ld_tau] ; fdiv DWORD PTR [r12 + DP_BT] ; call .Lx2 ; fstp DWORD PTR [rbx + DV_BK]
1:
    /* noise layers */
    xor r13d, r13d ; lea r14, [r12 + DP_N1]
.Ldh_l:
    mov eax, [rip + .Ld_1] ; mov [rbx + r13*4 + DV_ND], eax ; mov [rbx + r13*4 + DV_NA], eax
    xor eax, eax ; cmp DWORD PTR [r14 + 8], 0 ; setne al ; neg eax ; mov [rbx + r13*4 + DV_HP], eax
    fld DWORD PTR [r14] ; fmul DWORD PTR [rip + .Ld_pik] ; fptan ; fstp st(0)                              /* g */
    fld DWORD PTR [r14 + 4] ; fst DWORD PTR [rbx + r13*4 + DV_K] ; fadd st, st(1) ; fmul st, st(1) ; fadd DWORD PTR [rip + .Ld_1]
    fdivr DWORD PTR [rip + .Ld_1] ; fst DWORD PTR [rbx + r13*4 + DV_A1] ; fmul st, st(1) ; fst DWORD PTR [rbx + r13*4 + DV_A2]
    fmulp ; fstp DWORD PTR [rbx + r13*4 + DV_A3]
    fld DWORD PTR [rip + .Ld_tau] ; fdiv DWORD PTR [r14 + 16] ; call .Lx2 ; fstp DWORD PTR [rbx + r13*4 + DV_KA]
    fld DWORD PTR [r14 + 20] ; call .Lxt ; fstp DWORD PTR [rbx + r13*4 + DV_KD]
    fld DWORD PTR [r14 + 12] ; fmul DWORD PTR [rip + dr_gain]
    fld1 ; fld DWORD PTR [rip + dr_hard] ; fcomi st, st(1) ; fcmovnb st, st(1) ; fstp st(1)               /* a soft stroke on a skin rattles */
    test r15d, r15d ; jnz 1f ; mov eax, [rip + dr_near] ; cmp eax, [rip + .Ld_1] ; jne 1f                  /* wires and stick less; */
    fmul st(1), st                                                                                         /* bare hands do not */
1:  fstp st(0)
    lea rax, [rip + dr_panl] ; test r13b, 1 ; jz 1f ; add rax, 4
1:  fmul DWORD PTR [rax] ; fstp DWORD PTR [rbx + r13*4 + DV_NG]
    inc r13d ; cmp r13d, 2 ; jne 1f ; add r14, DP_N2 - DP_N1
1:  cmp r13d, 4 ; jb .Ldh_l

    cvttss2si eax, [r12 + DP_RTN] ; mov [rbx + DV_RTN], eax
    movss xmm0, [r12 + DP_RTI] ; mulss xmm0, [rip + .Ld_sr] ; cvttss2si ecx, xmm0 ; mov [rbx + DV_RTI], ecx ; mov [rbx + DV_RTT], ecx
    imul eax, ecx ; movss xmm0, [rip + dr_long] ; mulss xmm0, [rip + .Ld_sr] ; mulss xmm0, [rip + .Ld_1p4] ; cvttss2si ecx, xmm0
    add eax, ecx ; mov [rbx + DV_LIFE], eax ; mov DWORD PTR [rip + dr_tail], 48000
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx
.Ldh_no: ret

/* drum_render(rdi = s16 stereo out, esi = frames, at most DR_BLOCK) */
.globl drum_render
drum_render:
    push rbx ; push r12 ; push r13 ; mov r12, rdi ; mov r13d, esi
    sub [rip + dr_tail], esi
    lea rdi, [rip + dr_buf] ; lea ecx, [rsi*2] ; xor eax, eax ; rep stosd
    lea rdi, [rip + dr_send] ; lea ecx, [rsi*2] ; rep stosd
    vmovdqa xmm11, [rip + dr_rng]
    lea rbx, [rip + dr_voice] ; mov r9d, DR_VOICES
.Ldr_v:
    mov ecx, [rbx + DV_LIFE] ; test ecx, ecx ; jz .Ldr_vn
    cmp ecx, r13d ; cmova ecx, r13d ; sub [rbx + DV_LIFE], ecx ; mov DWORD PTR [rip + dr_tail], 480000
    lea rdi, [rip + dr_buf] ; mov r8d, [rbx + DV_NB]
    vmovaps xmm12, [rbx + DV_A1] ; vmovaps xmm13, [rbx + DV_A2] ; vmovaps xmm14, [rbx + DV_A3] ; vmovaps xmm15, [rbx + DV_K]
.Ldr_s:
    vxorps xmm8, xmm8, xmm8 ; vxorps xmm9, xmm9, xmm9 ; vbroadcastss ymm7, [rbx + DV_DW] ; vbroadcastss ymm10, [rbx + DV_B] ; xor eax, eax
    test r8d, r8d ; jz .Ldr_nz
.Ldr_m:
    vmovaps ymm2, [rbx + rax + DV_X] ; vmovaps ymm3, [rbx + rax + DV_Y] ; vmulps ymm4, ymm7, [rbx + rax + DV_W]
    vfnmadd231ps ymm2, ymm3, ymm4 ; vfmadd231ps ymm3, ymm2, ymm4               /* extra turn while the skin is stretched */
    vmovaps ymm4, [rbx + rax + DV_C] ; vmovaps ymm5, [rbx + rax + DV_S]
    vmulps ymm6, ymm2, ymm4 ; vfnmadd231ps ymm6, ymm3, ymm5 ; vmulps ymm3, ymm3, ymm4 ; vfmadd231ps ymm3, ymm2, ymm5
    vmovaps [rbx + rax + DV_X], ymm6 ; vmovaps [rbx + rax + DV_Y], ymm3
    vmulps ymm4, ymm10, [rbx + rax + DV_D] ; vfnmadd231ps ymm3, ymm3, ymm4
    vfmadd231ps ymm8, ymm3, [rbx + rax + DV_GL] ; vfmadd231ps ymm9, ymm3, [rbx + rax + DV_GR]
    add eax, 32 ; cmp eax, r8d ; jb .Ldr_m
    vhaddps ymm8, ymm8, ymm9 ; vextractf128 xmm9, ymm8, 1 ; vaddps xmm8, xmm8, xmm9 ; vhaddps xmm8, xmm8, xmm8  /* L, R */
.Ldr_nz:
    vpslld xmm0, xmm11, 13 ; vpxor xmm11, xmm11, xmm0 ; vpsrld xmm0, xmm11, 17 ; vpxor xmm11, xmm11, xmm0
    vpslld xmm0, xmm11, 5 ; vpxor xmm11, xmm11, xmm0 ; vcvtdq2ps xmm0, xmm11
    vbroadcastss xmm1, [rip + .Ld_nz] ; vmulps xmm0, xmm0, xmm1
    .irp st, 0, 32                                                              /* two filters in series */
    vmovaps xmm2, [rbx + DV_IC + \st] ; vmovaps xmm3, [rbx + DV_IC + 16 + \st]
    vsubps xmm4, xmm0, xmm3 ; vmulps xmm5, xmm12, xmm2 ; vfmadd231ps xmm5, xmm13, xmm4            /* band */
    vmulps xmm6, xmm13, xmm2 ; vfmadd231ps xmm6, xmm14, xmm4 ; vaddps xmm6, xmm6, xmm3            /* low */
    vaddps xmm1, xmm5, xmm5 ; vsubps xmm1, xmm1, xmm2 ; vmovaps [rbx + DV_IC + \st], xmm1
    vaddps xmm1, xmm6, xmm6 ; vsubps xmm1, xmm1, xmm3 ; vmovaps [rbx + DV_IC + 16 + \st], xmm1
    vmulps xmm5, xmm5, xmm15 ; vsubps xmm0, xmm0, xmm5 ; vsubps xmm0, xmm0, xmm6                  /* high */
    vmovaps xmm1, [rbx + DV_HP] ; vblendvps xmm0, xmm5, xmm0, xmm1
    .endr
    vmovaps xmm2, [rbx + DV_ND] ; vmovaps xmm3, [rbx + DV_NA] ; vsubps xmm4, xmm2, xmm3 ; vmulps xmm0, xmm0, xmm4
    vmulps xmm2, xmm2, [rbx + DV_KD] ; vmulps xmm3, xmm3, [rbx + DV_KA] ; vmovaps [rbx + DV_ND], xmm2 ; vmovaps [rbx + DV_NA], xmm3
    vmulps xmm0, xmm0, [rbx + DV_NG] ; vmovhlps xmm1, xmm0, xmm0 ; vaddps xmm0, xmm0, xmm1 ; vaddps xmm0, xmm0, xmm8
    vbroadcastss xmm1, [rbx + DV_ENV] ; vmovq xmm2, QWORD PTR [rdi] ; vfmadd231ps xmm2, xmm0, xmm1 ; vmovlps QWORD PTR [rdi], xmm2
    vbroadcastss xmm2, [rbx + DV_SEND] ; vmulps xmm0, xmm0, xmm2 ; vmovq xmm2, QWORD PTR [rdi + DR_BLOCK*8] ; vfmadd231ps xmm2, xmm0, xmm1 ; vmovlps QWORD PTR [rdi + DR_BLOCK*8], xmm2
    vmulss xmm1, xmm1, [rbx + DV_ENVK] ; vmovss [rbx + DV_ENV], xmm1
    vmulss xmm7, xmm7, [rbx + DV_DWK] ; vmovss [rbx + DV_DW], xmm7
    vmulss xmm10, xmm10, [rbx + DV_BK] ; vmovss [rbx + DV_B], xmm10
    cmp DWORD PTR [rbx + DV_RTN], 0 ; je .Ldr_sn ; dec DWORD PTR [rbx + DV_RTT] ; jnz .Ldr_sn
    dec DWORD PTR [rbx + DV_RTN] ; mov eax, [rbx + DV_RTI] ; mov [rbx + DV_RTT], eax
    vmovq xmm0, QWORD PTR [rip + .Ld_1] ; vmovlps QWORD PTR [rbx + DV_ND], xmm0 ; vmovlps QWORD PTR [rbx + DV_NA], xmm0
.Ldr_sn: add rdi, 8 ; dec ecx ; jnz .Ldr_s
.Ldr_vn: add rbx, DV_SIZE ; dec r9d ; jnz .Ldr_v
    vmovdqa [rip + dr_rng], xmm11

    /* one small room for the whole kit: 8 delay lines, Householder feedback */
    lea rdi, [rip + dr_buf] ; lea rbx, [rip + dr_line] ; mov r8d, [rip + dr_pos] ; vmovaps ymm10, [rip + dr_lp]
.Ldr_r:
    vmovd xmm0, r8d ; vpbroadcastd ymm0, xmm0 ; vpaddd ymm0, ymm0, [rip + .Ld_rofs] ; vpand ymm0, ymm0, [rip + .Ld_rmask]
    vpor ymm0, ymm0, [rip + .Ld_rbase] ; vpcmpeqd ymm1, ymm1, ymm1 ; vgatherdps ymm2, [rbx + ymm0*4], ymm1
    vbroadcastss ymm1, [rip + .Ld_damp] ; vsubps ymm2, ymm2, ymm10 ; vfmadd132ps ymm2, ymm10, ymm1 ; vmovaps ymm10, ymm2   /* walls soak up treble */
    vhaddps ymm3, ymm2, ymm2 ; vhaddps ymm3, ymm3, ymm3 ; vextractf128 xmm4, ymm3, 1 ; vaddss xmm3, xmm3, xmm4
    vmulss xmm3, xmm3, [rip + .Ld_quart] ; vbroadcastss ymm3, xmm3 ; vsubps ymm3, ymm2, ymm3
    vmulps ymm3, ymm3, [rip + .Ld_fb]
    vbroadcastss ymm4, [rdi + DR_BLOCK*8] ; vbroadcastss ymm5, [rdi + DR_BLOCK*8 + 4]
    vfmadd231ps ymm3, ymm4, [rip + .Ld_inl] ; vfmadd231ps ymm3, ymm5, [rip + .Ld_inr]
    vextractf128 xmm4, ymm3, 1
    .irp i, 0, 1, 2, 3
    vextractps [rbx + r8*4 + \i*DR_LINE*4], xmm3, \i ; vextractps [rbx + r8*4 + (\i + 4)*DR_LINE*4], xmm4, \i
    .endr
    inc r8d ; and r8d, DR_LINE - 1
    vextractf128 xmm3, ymm2, 1 ; vsubps xmm2, xmm2, xmm3 ; vmovhlps xmm3, xmm2, xmm2 ; vaddps xmm2, xmm2, xmm3             /* L = even, R = odd */
    vbroadcastss xmm3, [rip + .Ld_wet] ; vmovq xmm0, QWORD PTR [rdi] ; vfmadd231ps xmm0, xmm2, xmm3
    /* bus: soft saturation, never past full scale */
    vbroadcastss xmm3, [rip + .Ld_3] ; vminps xmm0, xmm0, xmm3 ; vbroadcastss xmm3, [rip + .Ld_m3] ; vmaxps xmm0, xmm0, xmm3
    vmulps xmm1, xmm0, xmm0 ; vbroadcastss xmm3, [rip + .Ld_27] ; vaddps xmm2, xmm1, xmm3 ; vmulps xmm0, xmm0, xmm2
    vbroadcastss xmm2, [rip + .Ld_9] ; vfmadd132ps xmm1, xmm3, xmm2 ; vdivps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + .Ld_full] ; vmulps xmm0, xmm0, xmm1 ; vcvtps2dq xmm0, xmm0 ; vpackssdw xmm0, xmm0, xmm0 ; vmovd [r12], xmm0
    add r12, 4 ; add rdi, 8 ; dec r13d ; jnz .Ldr_r
    mov [rip + dr_pos], r8d ; vmovaps [rip + dr_lp], ymm10
    vzeroupper ; pop r13 ; pop r12 ; pop rbx ; ret

/* drum_live(rdi = s16 stereo out, esi = frames, a multiple of 8 up to DR_BLOCK): one live block of the cue with
 * the kit played over it. The kit also rings in the cue's room.
 * Peaks bend towards full scale instead of clipping; everything up to 27,000 passes unchanged. */
.globl drum_live
drum_live:
    cmp DWORD PTR [rip + dr_tail], 0 ; jg 1f ; jmp dsp_render_block
1:  push rbx ; push r12 ; push r13 ; mov rbx, rdi ; mov r12d, esi
    lea rdi, [rip + dr_out] ; call drum_render
    lea rax, [rip + dr_out] ; mov [rip + fx_send_ptr], rax
    mov rdi, rbx ; mov esi, r12d ; call dsp_render_block ; and QWORD PTR [rip + fx_send_ptr], 0
    lea rsi, [rip + dr_out] ; mov rdi, rbx ; mov edx, r12d ; pop r13 ; pop r12 ; pop rbx                       /* runs on */

/* drum_sum(rdi = s16 stereo, rsi = s16 stereo added to it, edx = frames, a multiple of 4) */
.globl drum_sum
drum_sum:
    vbroadcastss ymm5, [rip + .Ld_knee] ; vbroadcastss ymm6, [rip + .Ld_room] ; vbroadcastss ymm7, [rip + .Ld_abs]
.Ldm_l:
    vpmovsxwd ymm0, [rdi] ; vpmovsxwd ymm1, [rsi] ; vpaddd ymm0, ymm0, ymm1 ; vcvtdq2ps ymm0, ymm0
    vandps ymm1, ymm0, ymm7 ; vsubps ymm2, ymm1, ymm5 ; vxorps ymm3, ymm3, ymm3 ; vmaxps ymm2, ymm2, ymm3      /* overshoot */
    vaddps ymm3, ymm2, ymm6 ; vdivps ymm3, ymm6, ymm3 ; vmulps ymm2, ymm2, ymm3 ; vminps ymm1, ymm1, ymm5 ; vaddps ymm1, ymm1, ymm2
    vandnps ymm0, ymm7, ymm0 ; vorps ymm0, ymm0, ymm1 ; vcvtps2dq ymm0, ymm0
    vextracti128 xmm1, ymm0, 1 ; vpackssdw xmm0, xmm0, xmm1 ; vmovdqu [rdi], xmm0
    add rdi, 16 ; add rsi, 16 ; sub edx, 4 ; ja .Ldm_l
    vzeroupper ; ret

/* drum_busy() -> eax = 1 while a voice or the room sounds */
.globl drum_busy
drum_busy:
    xor eax, eax ; cmp DWORD PTR [rip + dr_tail], 0 ; setg al ; ret
