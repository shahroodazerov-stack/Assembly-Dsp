/*
 * CELLULOID 86 v3 — Hyperreal AVX2 + FMA Polyphonic Synthesizer Engine (Chunk 0).
 * Zero libc, L1-cache-resident state, mult-of-8 sub-blocks (<=96 frames),
 * disp8-biased bases (rbp=dsp_fc+128, rbx=p_base+128, r15=voice+128, r14=rsp+128).
 *
 * Upgrades (Phase 2):
 *  - Remez deg-5 dsp_exp2 + f32 1/12 (<=0.0005c tuning error M12..M108)
 *  - Remez deg-9 dsp_sin8 (-136 dB max error, -163 dBc max spur)
 *  - Branchless B4 PolyBLEP4 + PolyBLAMP4 oscillators; Wave 7 = 0.5*(saw+sq)
 *  - FM decoupled sine modulator, Carson AA index cap, detuned stereo pair, bell FB
 *  - Choir Rosenberg differentiated glottal pulse (OQ=0.62) + pre-SVF F1/F2/F3 vowel morph
 *  - Physical modeling: brass lip-buzz PM, bowed Helmholtz slip-stick, piano/harp
 *    stiffness B + LP hammer, rosin/breath/aspiration BP + 3-pole pink noise,
 *    HybridHit [2.756, 5.404, 1.4142] partials, Sub phase lock + warm H2/H3, 16' organ
 *  - Single-pass 2x HIIR-4c polyphase halfband OS wrapping ZDF 4-pole NL OTA ladder (LP24)
 *    or Cytomic TPT SVF (LP12/BP/HP/Notch) + asymmetric tube/tape tanh_p54 + 11.5 Hz DC block
 *  - Per-voice 2-band acoustic body/soundboard TPT peaking EQ (non-Choir)
 *  - Per-sample 96 kHz cutoff ramp & Hz-domain modulation (zero zipper, no +0.005 R skew)
 *  - RC / smoothstep S-curve attacks, exact r8 key-tracked exp decays (DC_45->4.5 fix,
 *    DC_120->0.12 fix), harmonic release damper, -90 dB ramp-to-0 release tail
 *  - Delayed-onset vibrato w/ rate jitter, 2-pole orthogonal Brownian micro-drift,
 *    wired PR_GLIDE / PR_VEL_SENS / PR_PENV, click-free voice-steal exponential tail,
 *    zero-zipper live macro slew, click-free polyphony gain slew, dsp_tail=432000 (9.0 s)
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ------------------------------------------------------------------ */
/* Voice struct (V_SIZE=384, V_BIAS=128 -> 0..255 disp8 via r15)       */
/* ------------------------------------------------------------------ */
.equ V_SIZE,        384
.equ V_BIAS,        128
.equ V_ACTIVE,      0   - V_BIAS
.equ V_STAGE,       1   - V_BIAS
.equ V_GATE,        2   - V_BIAS
.equ V_NOTE,        3   - V_BIAS
.equ V_AGE,         4   - V_BIAS
.equ V_VEL,         8   - V_BIAS
.equ V_ENV,         12  - V_BIAS
.equ V_INC1,        16  - V_BIAS
.equ V_INC2,        20  - V_BIAS
.equ V_PH1,         24  - V_BIAS
.equ V_PH2,         28  - V_BIAS
.equ V_PH_SUB,      32  - V_BIAS
.equ V_PH3,         36  - V_BIAS    /* companion L or FM prev_mod */
.equ V_PH4,         40  - V_BIAS    /* companion R or FM ph2r */
.equ V_LFO_PH,      44  - V_BIAS
.equ V_FENV,        48  - V_BIAS
.equ V_PENV_D,      52  - V_BIAS
.equ V_TENV,        56  - V_BIAS
.equ V_PLUCK,       60  - V_BIAS
.equ V_SVF1,        64  - V_BIAS    /* LP24 s0,s1 [L,R] or SVF ic1,ic2 [L,R] */
.equ V_SVF2,        80  - V_BIAS    /* LP24 s2,s3 [L,R] */
.equ V_KT_MUL,      96  - V_BIAS    /* cutoff keytrack 2^((note-60)*0.3/12) */
.equ V_ATT_R8,      100 - V_BIAS    /* RC attack r8 or smoothstep u_inc/samp */
.equ V_PAN_LR,      104 - V_BIAS    /* constant-power [panL, panR] */
.equ V_VEL_OCT,     112 - V_BIAS    /* velocity-to-brightness octaves */
.equ V_ATT_MODE,    116 - V_BIAS    /* 0=RC (<30ms), 1=smoothstep (>=30ms) */
.equ V_RNG,         120 - V_BIAS
.equ V_DRIFT_VAL,   124 - V_BIAS    /* S&H LFO held value */
.equ V_AUX,         128 - V_BIAS    /* 8 f32: supersaw phases OR Choir F2/F3 */
.equ V_BODY,        160 - V_BIAS    /* 4 f32: Choir F1 */
.equ V_NZ_S,        176 - V_BIAS    /* 3 f32: noise filter state (lp/hp/pink) */
.equ V_STIFF_B,     188 - V_BIAS    /* f32: piano/harp stiffness B */
/* #25 env-expr extension (192..255) */
.equ V_ATT_U,       192 - V_BIAS
.equ V_LFO_RMUL,    196 - V_BIAS
.equ V_DRIFT1,      200 - V_BIAS
.equ V_DRIFT2,      204 - V_BIAS
.equ V_REL_ENV0,    208 - V_BIAS
.equ V_DEC_R8,      212 - V_BIAS
.equ V_REL_R8,      216 - V_BIAS
.equ V_FENV_R8,     220 - V_BIAS
.equ V_PENV_R8,     224 - V_BIAS
.equ V_PENV_AMT,    228 - V_BIAS    /* signed octaves */
.equ V_LAST_LR,     232 - V_BIAS    /* 2 f32: last rendered sample */
.equ V_G_PREV_LR,   240 - V_BIAS    /* 2 f32: previous block target g_lr */
.equ V_PITCH_PREV,  248 - V_BIAS
.equ V_ARP_PH,      252 - V_BIAS
/* #35 filter-nl extension (256..383, accessed via rsi = r15 + 128) */
.equ VF_HIIR_UP,    0               /* 256: 8 f32 (s0,s1) */
.equ VF_HIIR_DN,    32              /* 288: 8 f32 (ds0,ds1) */
.equ VF_HIIR_ODD,   64              /* 320: 2 f32 */
.equ VF_DC_S,       72              /* 328: 2 f32 */
.equ VF_EQ_ST,      80              /* 336: 8 f32 (band0, band1 ic1/ic2 [L,R]) */
.equ VF_TRANS_R8,   112             /* 368: f32 */
.equ VF_PLK_R8,     116             /* 372: f32 */
.equ VF_FIRST_BLK,  120             /* 376: u32 */
.equ VF_VEL_AMP,    124             /* 380: f32 vel*(0.4+0.6*vel) */

/* ------------------------------------------------------------------ */
/* Preset derived parameter block (p_base: 256 B, PO_BIAS=128)         */
/* ------------------------------------------------------------------ */
.equ PO_BIAS,        128
.equ PO_ENGINE,      0   - PO_BIAS
.equ PO_TEXTURE,     4   - PO_BIAS
.equ PO_CAT,         8   - PO_BIAS
.equ PO_WAVE1,       12  - PO_BIAS
.equ PO_WAVE2,       16  - PO_BIAS
.equ PO_FTYPE,       20  - PO_BIAS
.equ PO_LFO_SHAPE,   24  - PO_BIAS
.equ PO_OSC1_G,      28  - PO_BIAS
.equ PO_OSC2_G,      32  - PO_BIAS
.equ PO_SUB_G,       36  - PO_BIAS
.equ PO_NOISE_G,     40  - PO_BIAS
.equ PO_FM_IDX,      44  - PO_BIAS
.equ PO_OSC1_RAT,    48  - PO_BIAS
.equ PO_OSC2_RAT,    52  - PO_BIAS
.equ PO_COMPL_RAT,   56  - PO_BIAS
.equ PO_COMPR_RAT,   60  - PO_BIAS
.equ PO_CUTOFF_HZ,   64  - PO_BIAS
.equ PO_RES_K,       68  - PO_BIAS   /* k_lad (FTYPE=0) or k_svf (1..4) */
.equ PO_DRV_G,       72  - PO_BIAS
.equ PO_DRV_NORM,    76  - PO_BIAS
.equ PO_ATT_TAU,     80  - PO_BIAS
.equ PO_DEC_TAU,     84  - PO_BIAS
.equ PO_SUSTAIN,     88  - PO_BIAS
.equ PO_REL_TAU,     92  - PO_BIAS
.equ PO_LFO_INC,     96  - PO_BIAS
.equ PO_VIB,         100 - PO_BIAS
.equ PO_LFO_FLT,     104 - PO_BIAS
.equ PO_VOICE_G,     108 - PO_BIAS
.equ PO_FENV_AMT,    112 - PO_BIAS
.equ PO_FENV_TAU,    116 - PO_BIAS
.equ PO_VEL_SENS,    120 - PO_BIAS
.equ PO_PENV_BYTE,   124 - PO_BIAS
.equ PO_GLIDE_SC,    128 - PO_BIAS
.equ PO_TRANS_G,     132 - PO_BIAS
.equ PO_TRANS_R8,    136 - PO_BIAS
.equ PO_DET,         140 - PO_BIAS
.equ PO_COMP_SIDE,   144 - PO_BIAS
.equ PO_PLUCK_TAU,   148 - PO_BIAS
.equ PO_OV_CNT,      152 - PO_BIAS
.equ PO_OV_FLAGS,    156 - PO_BIAS
.equ PO_OV_RAT,      160 - PO_BIAS
.equ PO_OV_G,        176 - PO_BIAS
.equ PO_DRV_BIAS,    192 - PO_BIAS
.equ PO_DRV_TB,      196 - PO_BIAS
.equ PO_ARP_INC,     200 - PO_BIAS
.equ PO_PAN_WIDTH,   204 - PO_BIAS
.equ PO_FM_GRIT,     208 - PO_BIAS

/* Compact 40-float constant bank (disp8 [-128..+28]; [0..2]=0.25,0.5,1.0 for .Li_bc!) */
.equ DC_QTR,         0   - 128
.equ DC_HALF,        4   - 128
.equ DC_1,           8   - 128
.equ DC_0,           12  - 128
.equ DC_2,           16  - 128
.equ DC_3,           20  - 128
.equ DC_4,           24  - 128
.equ DC_5,           28  - 128
.equ DC_6,           32  - 128
.equ DC_8,           36  - 128
.equ DC_10,          40  - 128
.equ DC_18,          44  - 128
.equ DC_30,          48  - 128
.equ DC_45,          52  - 128      /* fixed: 4.5 (was 45.0!) */
.equ DC_105,         56  - 128
.equ DC_440,         60  - 128
.equ DC_19K,         64  - 128
.equ DC_1_3,         68  - 128
.equ DC_1_12,        72  - 128
.equ DC_I255,        76  - 128
.equ DC_N4,          80  - 128
.equ DC_104,         84  - 128
.equ DC_0001,        88  - 128
.equ DC_001,         92  - 128
.equ DC_002,         96  - 128
.equ DC_005,         100 - 128
.equ DC_01,          104 - 128
.equ DC_05,          108 - 128
.equ DC_012,         112 - 128
.equ DC_030,         116 - 128
.equ DC_040,         120 - 128
.equ DC_070,         124 - 128
.equ DC_080,         128 - 128
.equ DC_120,         132 - 128
.equ DC_250,         136 - 128
.equ DC_350,         140 - 128
.equ DC_864,         144 - 128
.equ DC_D1,          148 - 128
.equ DC_ARPD,        152 - 128
.equ DC_I32,         156 - 128

.section .rodata
.balign 32
sc_abs:      .long 0x7fffffff
sc_sign:     .long 0x80000000
sc_lcg_m:    .long 1664525
sc_lcg_a:    .long 1013904223

/* Remez deg-9 sin(2*pi*u) on u in [-0.5, 0.5] (-136.1 dB err, -163.2 dBc spur) */
sc_1:        .long 0x40490FDB
sc_3:        .long 0xC0A55DE4
sc_5:        .long 0x402334F5
sc_7:        .long 0xBF19367C
sc_9:        .long 0x3D9FD824

/* Remez deg-5 2^f on f in [0, 1) (<=0.00050c tuning error M12..M108) */
fc_e5:       .long 0x3AF61906, 0x3C134806, 0x3D64AA23, 0x3E75EAD4, 0x3F31727B, 0x3F7FFFFF

/* Full f32 precision constants */
fc_inv48000: .long 0x37AEC33E       /* 1/48000 */
fc_pi_96k:   .long 0x3809421E       /* pi/96000 */
fc_inv24:    .long 0x34000000       /* 2^-23 */
fc_inv12:    .long 0x3DAAAAAB       /* 1/12 */
fc_inv15:    .long 0x3D888889       /* 1/15 */
fc_inv16:    .long 0x3D800000       /* 1/16 */
fc_inv2pi:   .long 0x3E22F983       /* 1/(2*pi) */
fc_gmin:     .long 0x3A567753       /* tan(pi*25/96000) */
fc_gmax:     .long 0x3F4B2D12       /* tan(pi*20500/96000) */
fc_25:       .long 0x41C80000       /* 25.0 */
fc_250:      .long 0x437A0000       /* 250.0 */
fc_20500:    .long 0x46A02800       /* 20500.0 */
fc_gr_mul:   .long 0x3F818937       /* 1.012 */
fc_049:      .long 0x3EFAE148       /* 0.49 */
fc_045:      .long 0x3EE66666       /* 0.45 */
fc_038:      .long 0x3EC28F5C       /* 0.38 */
fc_025:      .long 0x3E800000       /* 0.25 */
fc_022:      .long 0x3E6147AE       /* 0.22 */
fc_1_33:     .long 0x42055555       /* 33.3333 (1/(0.25-0.22)) */
fc_oq:       .long 0x3F1EB852       /* 0.62 Rosenberg OQ */
fc_inv_oq:   .long 0x3FCE739D       /* 1/0.62 */
fc_1_5:      .long 0x3FC00000       /* 1.5 */
fc_fm_detr:  .long 0x3F801A37       /* 1.0008 */
fc_097:      .long 0x3F7851EC       /* 0.97 */
fc_055:      .long 0x3F0CCCCD       /* 0.55 (poly scale) */
fc_016:      .long 0x3E23D70A       /* 0.16 (Helmholtz/hit) */
fc_008:      .long 0x3DA3D70A       /* 0.08 */
fc_018:      .long 0x3E3851EC       /* 0.18 */
fc_014:      .long 0x3E0F5C29       /* 0.14 */
fc_062:      .long 0x3F1EB852       /* 0.62 */
fc_060:      .long 0x3F19999A       /* 0.60 */
fc_075:      .long 0x3F400000       /* 0.75 */
fc_1_85:     .long 0x3FECCCCD       /* 1.85 choir makeup */
fc_0001_f:   .long 0x3A83126F       /* 0.001 */
fc_kill_m90: .long 0x3804A2B3       /* 3.1622777e-5 (-90 dBFS) */
fc_steal_r1: .long 0x3F7C7812       /* exp(-1/(1.5ms*48k)) */
fc_steal_fl: .long 0x3727C5AC       /* 1e-5 */
fc_mac_s96:  .long 0x3DC2E49A       /* 1-exp(-96/(20ms*48k)) */
fc_mac_s8:   .long 0x3C07F74D       /* 1-exp(-8/(20ms*48k)) */
fc_poly_a96: .long 0x3E1D33E5       /* 1-exp(-96/(12ms*48k)) */
fc_drift_a:  .long 0x3B902DE0       /* 0.0044 */
fc_drift_g:  .long 0x41A970A4       /* 21.18 */
fc_drift_o:  .long 0x3F6902DE       /* 0.9102 */
fc_rc_cap:   .long 0x3F970A3D       /* 1.18 */
fc_c2l:      .long 0x3A176B9A       /* ln(2)/1200 */
fc_u8_dec:   .long 0xBA449BA6       /* -8*4.5/48000 */
fc_u8_k5:    .long 0xBA5A740E       /* -8*5.0/48000 */
fc_u8_att:   .long 0xB9A44DE3       /* -8*1.88031288/48000 */
fc_inv_192:  .long 0x3BAAAAAB       /* 1/192 */
fc_n10:      .long 0xC1200000       /* -10.0 */
fc_t945:     .long 0x446C4000       /* 945.0 */
fc_t105:     .long 0x42D20000       /* 105.0 */
fc_t420:     .long 0x43D20000       /* 420.0 */
fc_t15:      .long 0x41700000       /* 15.0 */
fc_t42:      .long 0x40866666       /* 4.2 */
fc_dc_r:     .long 0x3F7F9DB2       /* 0.9985 (11.5 Hz DC block) */
fc_lad_kmax: .long 0x4080A3D7       /* 4.02 */
fc_lad_k1:   .long 0x3F99999A       /* 1.2 */
fc_lad_k2:   .long 0x4059999A       /* 3.4 */
fc_svf_q0:   .long 0x3F3504F3       /* 0.70710678 */
fc_svf_q1:   .long 0x3FD33333       /* 1.65 */
fc_e5_t1:    .long 0x3D4CCCCD       /* 0.05 */
fc_002_f:    .long 0x3B03126F       /* 0.002 */
fc_020_f:    .long 0x3CA3D70A       /* 0.020 */
fc_030_f:    .long 0x3CF5C28F       /* 0.030 */
fc_012_f:    .long 0x3C449BA6       /* 0.012 */
fc_120_f:    .long 0x3DF5C28F       /* 0.120 */
fc_040_f:    .long 0x3ECCCCCD       /* 0.40 */
fc_333_f:    .long 0x40551EB8       /* 3.33 */
fc_1_8:      .long 0x3FE66666       /* 1.8 */
fc_1_25:     .long 0x3FA00000       /* 1.25 */
fc_00012:    .long 0x38FB53A0       /* 0.00012 (piano stiffness base) */
fc_00008:    .long 0x38A7C5AC       /* 8e-5 */
fc_0004:     .long 0x3B83126F       /* 0.004 */
fc_inv14:    .long 0x3D924925       /* 1/14 */
fc_inv1200:  .long 0x3A5B05B0       /* 1/1200 */
fc_0005_f:   .long 0x3BA3D70A       /* 0.005 s */
fc_6:        .long 0x40C00000       /* 6.0 */
fc_1_6:      .long 0x3E2AAAAB       /* 1/6 */
fc_1_24:     .long 0x3D2AAAAB       /* 1/24 */
fc_1_120:    .long 0x3C088889       /* 1/120 */
fc_010_f:    .long 0x3DCCCCCD       /* 0.10 */
fc_006_f:    .long 0x3D75C28F       /* 0.06 */
fc_035_f:    .long 0x3EB33333       /* 0.35 */
fc_095_f:    .long 0x3F733333       /* 0.95 */
fc_arp_d8:   .long 0x3F7FCE5F       /* exp(-8/(220ms*48k)) */
fc_5_0:      .long 0x40A00000       /* 5.0 */
fc_1_9:      .long 0x3FF33333       /* 1.9 */
fc_2_5:      .long 0x40200000       /* 2.5 */

/* Pink noise coeffs (T11) */
fc_pk0a:     .long 0x3F7F65FE       /* 0.99765 */
fc_pk0b:     .long 0x3DCAD8A1       /* 0.099046 */
fc_pk1a:     .long 0x3F76872B       /* 0.963 */
fc_pk1b:     .long 0x3E97D0FF       /* 0.2965164 */
fc_pk2a:     .long 0x3F11EB85       /* 0.57 */
fc_pk2b:     .long 0x3F86BE97       /* 1.0526913 */
fc_pk3b:     .long 0x3E3D3C36       /* 0.1848 */

/* Noise filter 1-pole coeffs (hp, lp) */
fc_nz_t0_lo: .long 0x3DA70BDE       /* 650 Hz */
fc_nz_t0_sp: .long 0x3E53DF07       /* delta to 2600 Hz */
fc_nz_t1_hp: .long 0x3E203BD6       /* 1.3 kHz */
fc_nz_t1_lp: .long 0x3ED8894C       /* 4.2 kHz */
fc_nz_t5_hp: .long 0x3E14DA4D       /* 1.2 kHz */
fc_nz_t5_lp: .long 0x3EE3EA0F       /* 4.5 kHz */
fc_nz_t6_hp: .long 0x3DE39AA9       /* 0.9 kHz */
fc_nz_t6_lp: .long 0x3EB7EAD5       /* 3.4 kHz */

/* HybridHit metallic partials (T15) & Sub warm (T4/T13) */
fc_hit_rat:  .long 0x4030624E, 0x40ACED91, 0x3FB504F3, 0x3F800000  /* 2.756, 5.404, 1.4142 */
fc_hit_g:    .long 0x3E75C28F, 0x3DF5C28F, 0x3E0F5C29, 0x00000000  /* 0.24, 0.12, 0.14 */
fc_072:      .long 0x3F3851EC       /* 0.72 GlassBells */
fc_1_84:     .long 0x3FEB851F       /* 1.84 NoiseTex trim (+3.5 dB net w/ E7 0.47) */
fc_20:       .long 0x41A00000       /* 20.0 rosen high-head-voice fade slope */

/* HIIR-4c polyphase allpass halfband coeffs [a,a,b,b] */
.balign 16
hiir_c0:     .long 0x3D3A9CE2, 0x3D3A9CE2, 0x3E77975B, 0x3E77975B
hiir_c1:     .long 0x3F0D350D, 0x3F0D350D, 0x3F5A1994, 0x3F5A1994

/* Exact f32 tables (zero-mean symmetric v_ss_det, 2.25x v_ss_gl, exact fm_ratios, rebalanced engine_trim) */
.balign 32
tbl_ss_det:  .float 0.0, 0.28, -0.28, 0.63, -0.63, 1.00, -1.00, 0.0
tbl_ss_gl:   .float 0.5629, 0.4166, 0.1307, 0.3332, 0.0766, 0.2567, 0.0180, 0.0
tbl_fm_rat:  .float 1.0, 1.5, 2.0, 2.756, 3.5, 4.0, 1.41421356, 0.5
tbl_eng_tr:  .float 0.44, 0.55, 0.78, 0.90, 0.72, 0.52, 0.60, 0.47

/* 5 x 8 = 40 float16s for dsp_fc[40] (DC_45 fixed: 0x4480 = 4.5!) */
dsp_f16:
    .word 0x3400, 0x3800, 0x3C00, 0x0000, 0x4000, 0x4200, 0x4400, 0x4500
    .word 0x4600, 0x4800, 0x4900, 0x4C80, 0x4F80, 0x4480, 0x5690, 0x5EE0
    .word 0x74A4, 0x3555, 0x2D55, 0x1C04, 0xC400, 0x3C29, 0x068E, 0x1419
    .word 0x1819, 0x1D1F, 0x211F, 0x2A66, 0x2FAE, 0x34CD, 0x3666, 0x399A
    .word 0x3A66, 0x3CCD, 0x4100, 0x4300, 0x4852, 0x2555, 0x0BDD, 0x2800

/* Per-engine envelope/expression/drift tables (8 engines each) */
eng_kt_oct:   .float 0.02777778, 0.02777778, 0.04166667, 0.02777778, 0.04166667, 0.04166667, 0.0, 0.02777778
eng_rdamp:    .float -0.90, -0.80, -0.40, -0.60, -1.35, -0.85, -0.35, -0.95
eng_vib_del:  .float 0.180, 0.220, 0.350, 0.200, 0.400, 0.250, 0.120, 0.200
eng_vib_ifd:  .float 3.125, 2.631579, 2.222222, 2.777778, 2.0, 2.857143, 4.0, 3.333333
eng_vib_sc:   .float 1.0, 1.0, 0.25, 1.0, 0.15, 0.20, 0.50, 0.75
eng_drf_c:    .float 4.0, 5.0, 0.8, 5.5, 1.2, 1.5, 2.0, 4.5
eng_drf_o:    .float 0.055, 0.065, 0.030, 0.080, 0.025, 0.040, 0.035, 0.070
eng_drf_a:    .float 0.018, 0.025, 0.008, 0.028, 0.006, 0.010, 0.012, 0.020
eng_vel_def:  .float 1.0, 0.55, 0.90, 0.45, 0.85, 0.65, 0.25, 0.95
eng_rmul_sp:  .float 0.10, 0.10, 0.03, 0.10, 0.03, 0.03, 0.05, 0.10
eng_tr_r8:    .long 0x3F7CF86F, 0x3F7F0DB9, 0x3F76B124, 0x3F7F39B5, 0x3F7B4D8A, 0x3F7AB8CA, 0x3F7C7812, 0x3F7EC8AA
tex_penv_c:   .float 8.0, -6.0, 0.0, 0.0, 35.0, -14.0, -10.0, 16.0, -12.0, 0.0, 0.0, 0.0, 6.0, 24.0, 0.0, 40.0
tex_penv_ms:  .float 18.0, 40.0, 20.0, 20.0, 28.0, 55.0, 65.0, 22.0, 35.0, 20.0, 20.0, 20.0, 14.0, 25.0, 20.0, 32.0

/* Choir 5-vowel f32 table: 5 vowels x 3 formants x (g, k, m1) = 180 B (#35) */
.balign 16
choir_vowels:
    /* v0 /u/ */
    .long 0x3CAE47AB,0x3E23D70A,0x3E23D70A, 0x3D3BCA0A,0x3DF5C28F,0xBD4E703B, 0x3E2B2112,0x3D75C28F,0x3C7A3DBB
    /* v1 /o/ */
    .long 0x3CF15817,0x3E0F5C29,0x3E0F5C29, 0x3D56A98A,0x3DE147AE,0xBD6147AE, 0x3E2C81E1,0x3D75C28F,0x3C98ECD6
    /* v2 /a/ */
    .long 0x3D3BCA0A,0x3DF5C28F,0x3DF5C28F, 0x3DA3E0F9,0x3DB851EC,0xBD648E8A, 0x3E2FF494,0x3D75C28F,0x3CDE6FC3
    /* v3 /e/ */
    .long 0x3D0E240A,0x3E051EB8,0x3E051EB8, 0x3DF7D5D2,0x3D99999A,0xBD1FBE77, 0x3E27AFBA,0x3D851EB8,0x3CC3CA5F
    /* v4 /i/ */
    .long 0x3CA0DEC7,0x3E2E147B,0x3E2E147B, 0x3E1AA30E,0x3D851EB8,0xBCEA4A8C, 0x3E48E69C,0x3D75C28F,0x3C98ECD6
cat_vowel_ab: .byte 18,16,1,19, 49,35,50,48, 33,64,16,34, 67,52,33,66

/* Per-engine 2-band stereo TPT body peaking EQ: 8 x 2 x (a1, a2, a3, m1) (#35) */
.balign 16
eng_body_eq:
    .long 0x3F7D21B8,0x3C7E7F27,0x397FDE78,0x3E0832E1, 0x3F6E244D,0x3DCE8B16,0x3C332335,0x3DB0FAAD /* E0 */
    .long 0x3F7D235D,0x3C971DC8,0x39B46CA5,0x3E2D5F11, 0x3F670302,0x3E0F41A8,0x3CB1AC99,0x3DC262CB /* E1 */
    .long 0x3F7C8870,0x3C7DE50C,0x397F4388,0x3DD677D8, 0x3F488F90,0x3E624187,0x3D7F3E3E,0xBD7B97B5 /* E2 */
    .long 0,0,0,0, 0,0,0,0                                                                           /* E3 bypass */
    .long 0x3F7D9ED7,0x3C646C51,0x394DBAA8,0x3E40A285, 0x3F739D90,0x3D92F7C9,0x3BB15339,0xBDAA72AC /* E4 */
    .long 0x3F7EC5B3,0x3BCAC4AC,0x38216118,0x3E09B0A5, 0x3F7CCFDF,0x3C9445F7,0x39ADEC69,0xBDB0FAAD /* E5 */
    .long 0x3F7DB8B6,0x3C49F097,0x3920B9E4,0x3DFE326B, 0x3F6E7D6E,0x3DC887CB,0x3C289CE0,0x3D84B031 /* E6 */
    .long 0x3F7E5B07,0x3C0A82C5,0x3896DA90,0x3E3127B7, 0x3F758622,0x3D74925D,0x3B739F8A,0xBD8AC604 /* E7 */

/* Rebalanced engine table: 9 cols x 8 engines (E1 o2_base 80->10, o2_mix 70->45; E6 o2_base 25->10, o2_mix 60->38; E3 nz_mix 64->32) */
eng_tbl:
    .byte 42, 38, 52, 42, 46, 34, 36, 38   /* +0  o1_g*10 */
    .byte 10, 10,  0, 10, 12,  6, 10, 12   /* +8  o2_base*10 */
    .byte 48, 45,  0, 62, 70, 50, 38, 70   /* +16 o2_mix*10 */
    .byte 16, 16,  2, 14, 22, 10, 12, 48   /* +24 trans_g*20 */
    .byte 20, 20, 23, 20, 20, 15, 22, 20   /* +32 cutoff_mul*2 */
    .byte  0,  0,  0,  5,  0, 40, 10,  0   /* +40 sub_base*10 */
    .byte 30, 30,  9, 30, 18, 60, 30, 30   /* +48 sub_mix*10 */
    .byte  0,  2,  0,  3,  0,  0,  2, 10   /* +56 nz_base*10 */
    .byte 28, 28, 28, 32, 28, 28, 14, 77   /* +64 nz_mix*10 */
draw_tbl:     .byte 18,30, 22,42, 8,42, 3,35
pr_hdr_tbl:   .byte PR_ENGINE,7, PR_TEXTURE,15, PR_CAT,15, PR_WAVE1,7, PR_WAVE2,7
dsp_par_tbl: /* N=12 followed by 10 columns x 12 rows (PR_DRIVE row 5: bias=0, sc=1.90, [0..2.50]) */
    .byte 12
    .byte 0, 4, 8, 12, 20, 24, 28, 32, 36, 40, 44, 48
    .byte 0xFF, PR_SUB, PR_NOISE, PR_DETUNE, PR_RESO, PR_DRIVE, PR_ATTACK, PR_RELEASE, PR_LFO_RATE, PR_LFO_DEPTH, PR_FENV_DECAY, PR_FENV_AMT
    .byte 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 100, 100, 100, 100, 190, 100, 100, 100, 100, 100, 100
    .byte 3, 0, 1, 3, 5, 2, 7, 7, 4, 4, 7, 5
    .byte 50, 18, 12, 35, 32, 70, 18, 32, 18, 32, 18, 27
    .byte 0, 0, 0, 0, 2, 0, 5, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 16, 18, -12, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 45, 100, 100, 100, 85, 250, 100, 100, 100, 100, 100, 100

.section .bss
.balign 32
.globl v_ramp07, v_abs_mask, v_sign_mask, v_qtr, v_half, v_one, v_lcg_m, v_lcg_a, v_lcg_s, dsp_fc
v_ramp07:       .zero 32
v_abs_mask:     .zero 32
v_sign_mask:    .zero 32
v_lcg_m:        .zero 32
v_lcg_a:        .zero 32
v_qtr:          .zero 32
v_half:         .zero 32
v_one:          .zero 32
v_lcg_s:        .zero 32
v_ss_gr:        .zero 32
dsp_vfc:
v_ss_det:       .zero 32
v_ss_gl:        .zero 32
fm_ratios:      .zero 32
engine_trim:    .zero 32
dsp_fc:         .zero 40 * 4

.balign 32
.globl mix_buf
mix_buf:        .zero MIX_BUF_FRAMES * 8
.balign 32
dsp_voices:     .zero 16 * V_SIZE
.balign 32
p_ss_ratios:    .zero 32
dsp_cur_preset: .zero PRESET_SIZE
dsp_preset:     .zero 8
dsp_macro_offs: .zero 8
dsp_mac_tgt:    .zero 32
dsp_mac_cur:    .zero 32
dsp_mac_dirty:  .zero 4
dsp_has_rend:   .zero 4
dsp_steal_lr:   .zero 8
dsp_poly_g:     .zero 4
dsp_tail:       .zero 4
dsp_rng:        .zero 4
.balign 32
p_base:         .zero 256

/* ================================================================== */
/* Shared AVX2 + FMA Math Helpers (rbp = dsp_fc + 128!)                */
/* ================================================================== */
.section .text

/* Public ABI preserved for fx.s (r8 = 8 signed int8 macros, rcx = float[8] scratch) */
.globl dsp_par_eval
dsp_par_eval:
    vmovss xmm4, [rbp + DC_01] ; vmovss xmm5, [rbp + DC_I255] ; xor eax, eax
.Lpe_m:
    movsx r9d, BYTE PTR [r8 + rax] ; vcvtsi2ss xmm0, xmm0, r9d ; vmulss xmm0, xmm0, xmm4
    vmovss [rcx + rax*4], xmm0 ; inc eax ; cmp eax, 8 ; jb .Lpe_m
    jmp .Lpe_core
/* Internal float-macro entry: rcx = float[8] macro offsets */
.Lpe_eval_f:
    vmovss xmm4, [rbp + DC_01] ; vmovss xmm5, [rbp + DC_I255]
.Lpe_core:
    movzx r10d, BYTE PTR [rsi] ; inc rsi ; mov r11d, r10d
.Lpe_l:
    mov r9, rsi ; movzx eax, BYTE PTR [r9] ; add r9, r10
    vxorps xmm0, xmm0, xmm0 ; movzx r8d, BYTE PTR [r9] ; add r9, r10 ; cmp r8d, 0xFF ; je .Lpe_np
    movzx r8d, BYTE PTR [rdi + r8] ; vcvtsi2ss xmm0, xmm0, r8d ; vmulss xmm0, xmm0, xmm5
    movzx r8d, BYTE PTR [r9 + r10] ; vcvtsi2ss xmm1, xmm1, r8d ; vmulss xmm1, xmm1, xmm4 ; vmulss xmm0, xmm0, xmm1
.Lpe_np:
    call .Lpe_b ; add r9, r10 ; vaddss xmm0, xmm0, xmm1
    call .Lpe_mac ; call .Lpe_mac
    call .Lpe_b ; vmaxss xmm0, xmm0, xmm1
    call .Lpe_b ; vminss xmm0, xmm0, xmm1
    vmovss [rdx + rax], xmm0 ; inc rsi ; dec r11d ; jnz .Lpe_l ; ret
.Lpe_b:
    movzx r8d, BYTE PTR [r9] ; add r9, r10 ; vcvtsi2ss xmm1, xmm1, r8d ; vmulss xmm1, xmm1, xmm4 ; ret
.Lpe_mac:
    movzx r8d, BYTE PTR [r9] ; vmovss xmm2, [rcx + r8*4]
    movsx r8d, BYTE PTR [r9 + r10] ; lea r9, [r9 + r10*2]
    vcvtsi2ss xmm1, xmm1, r8d ; vmulss xmm1, xmm1, xmm4 ; vfmadd231ss xmm0, xmm1, xmm2 ; ret

/* Pade [5/4] tanh (packed 2-lane xmm0 -> xmm0; clobbers xmm1..xmm4) */
.Ltanh_p54_x2:
    vbroadcastss xmm1, [rip + fc_t42] ; vminps xmm0, xmm0, xmm1
    vxorps xmm1, xmm1, [rip + v_sign_mask] ; vmaxps xmm0, xmm0, xmm1
    vmulps xmm1, xmm0, xmm0 ; vmulps xmm2, xmm1, xmm1
    vbroadcastss xmm3, [rip + fc_t105] ; vmulps xmm3, xmm3, xmm1 ; vaddps xmm3, xmm3, xmm2
    vbroadcastss xmm4, [rip + fc_t945] ; vaddps xmm3, xmm3, xmm4 ; vmulps xmm0, xmm0, xmm3
    vbroadcastss xmm3, [rip + fc_t15] ; vmulps xmm3, xmm3, xmm2 ; vaddps xmm3, xmm3, xmm4
    vbroadcastss xmm4, [rip + fc_t420] ; vfmadd231ps xmm3, xmm1, xmm4
    vbroadcastss xmm4, [rip + v_one]
    vrcpps xmm2, xmm3 ; vfnmadd213ps xmm3, xmm2, xmm4 ; vfmadd213ps xmm2, xmm3, xmm2
    vmulps xmm0, xmm0, xmm2 ; ret

.globl dsp_drv_norm
dsp_drv_norm:
    vmaxss xmm0, xmm0, [rip + fc_0001_f]
    vmovaps xmm5, xmm0
    vmulss xmm0, xmm0, [rip + fc_008] ; vminss xmm0, xmm0, [rip + fc_018]
    call .Ltanh_p54_x2
    vmulss xmm1, xmm0, xmm0 ; vmovss xmm2, [rbp + DC_1] ; vsubss xmm2, xmm2, xmm1
    vmaxss xmm2, xmm2, [rbp + DC_0001] ; vmulss xmm2, xmm2, xmm5
    vmovss xmm1, [rbp + DC_1] ; vdivss xmm0, xmm1, xmm2 ; ret

/* exp(u) for u <= 0, clamped [-10, 0] -> h=u/16, Taylor5, e^16 (err ~2e-7) */
.Lexp_neg:
    vmaxss xmm0, xmm0, [rip + fc_n10] ; vminss xmm0, xmm0, [rbp + DC_0]
    vmulss xmm1, xmm0, [rip + fc_inv16]
    vmovss xmm0, [rip + fc_1_120]
    vfmadd213ss xmm0, xmm1, [rip + fc_1_24]
    vfmadd213ss xmm0, xmm1, [rip + fc_1_6]
    vfmadd213ss xmm0, xmm1, [rbp + DC_HALF]
    vfmadd213ss xmm0, xmm1, [rbp + DC_1]
    vfmadd213ss xmm0, xmm1, [rbp + DC_1]
    vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, xmm0
    vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, xmm0 ; ret

/* Binary power r8^n8 (xmm0=r8, ecx=n8 in 1..12 -> xmm0, clobbers xmm1) */
.Lpow_r8:
    vmovaps xmm1, xmm0 ; vmovss xmm0, [rbp + DC_1]
.Lpr8_l:
    test ecx, ecx ; jz .Lpr8_d
    test ecx, 1 ; jz .Lpr8_e ; vmulss xmm0, xmm0, xmm1
.Lpr8_e:
    vmulss xmm1, xmm1, xmm1 ; shr ecx, 1 ; jmp .Lpr8_l
.Lpr8_d: ret

dsp_phase_ramp8:
    vmovss xmm2, [rdi] ; vbroadcastss ymm1, xmm0 ; vbroadcastss ymm3, xmm2
    vfmadd231ps ymm3, ymm1, [rip + v_ramp07]
    vroundps ymm0, ymm3, 9 ; vsubps ymm0, ymm3, ymm0
    vfmadd231ss xmm2, xmm1, [rbp + DC_8] ; vroundss xmm3, xmm2, xmm2, 9 ; vsubss xmm2, xmm2, xmm3
    vmovss [rdi], xmm2 ; ret

dsp_tri8_half:
    vaddps ymm0, ymm0, [rip + v_qtr] ; vroundps ymm2, ymm0, 9 ; vsubps ymm0, ymm0, ymm2
    vaddps ymm0, ymm0, ymm0 ; vsubps ymm0, ymm0, [rip + v_one]
    vandps ymm0, ymm0, [rip + v_abs_mask] ; vmovaps ymm1, [rip + v_half] ; vsubps ymm0, ymm1, ymm0 ; ret

dsp_sin_ramp8:
    call dsp_phase_ramp8
/* Public ABI preserved for fx.s: only clobbers ymm0..ymm3, preserves rbp/ymm4..ymm15 */
.globl dsp_sin8
dsp_sin8:
    call dsp_tri8_half ; vmulps ymm1, ymm0, ymm0
    vbroadcastss ymm2, [rip + sc_9]
    vbroadcastss ymm3, [rip + sc_7] ; vfmadd213ps ymm2, ymm1, ymm3
    vbroadcastss ymm3, [rip + sc_5] ; vfmadd213ps ymm2, ymm1, ymm3
    vbroadcastss ymm3, [rip + sc_3] ; vfmadd213ps ymm2, ymm1, ymm3
    vbroadcastss ymm3, [rip + sc_1] ; vfmadd213ps ymm2, ymm1, ymm3
    vmulps ymm0, ymm0, ymm2 ; ret

dsp_exp2:
    vroundss xmm2, xmm0, xmm0, 9 ; vcvttss2si eax, xmm2 ; vsubss xmm1, xmm0, xmm2
    lea r10, [rip + fc_e5] ; vmovss xmm2, [r10] ; mov r11d, 1
.Le2_l: vfmadd213ss xmm2, xmm1, [r10 + r11*4] ; inc r11d ; cmp r11d, 6 ; jb .Le2_l
    add eax, 127 ; cmp eax, 1 ; jl .Le2_z ; cmp eax, 254 ; jg .Le2_hi
    shl eax, 23 ; vmovd xmm3, eax ; vmulss xmm0, xmm2, xmm3 ; ret
.Le2_z: vxorps xmm0, xmm0, xmm0 ; ret
.Le2_hi: vmovss xmm0, [rbp + DC_19K] ; ret

dsp_tan_x:
    vmaxss xmm0, xmm0, [rbp + DC_0] ; vminss xmm0, xmm0, [rip + fm_ratios + 24] ; vmulss xmm1, xmm0, xmm0
    vmovss xmm2, [rbp + DC_105] ; vfnmadd231ss xmm2, xmm1, [rbp + DC_10] ; vmulss xmm2, xmm2, xmm0
    vmovss xmm3, [rbp + DC_105] ; vfnmadd231ss xmm3, xmm1, [rbp + DC_45] ; vfmadd231ss xmm3, xmm1, xmm1
    vdivss xmm0, xmm2, xmm3 ; ret

/* Branchless B4 cubic B-spline PolyBLEP4: ymm0=ph, ymm2=idt -> ymm0 (clobbers ymm3..ymm7) */
dsp_blep4_v:
    vmovaps ymm7, [rip + v_one] ; vaddps ymm6, ymm7, ymm7 ; vxorps ymm3, ymm3, ymm3
    vmulps ymm4, ymm0, ymm2                      /* u0 = ph*idt */
    vsubps ymm5, ymm6, ymm4 ; vmaxps ymm5, ymm5, ymm3 ; vmulps ymm5, ymm5, ymm5 ; vmulps ymm5, ymm5, ymm5 /* a0^4 */
    vsubps ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3 ; vmulps ymm4, ymm4, ymm4 ; vmulps ymm4, ymm4, ymm4 /* b0^4 */
    vaddps ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm5, ymm5, ymm4 /* neg0 = a0^4 - 4*b0^4 */
    vsubps ymm4, ymm7, ymm0 ; vmulps ymm4, ymm4, ymm2 /* u1 = (1-ph)*idt */
    vsubps ymm0, ymm6, ymm4 ; vmaxps ymm0, ymm0, ymm3 ; vmulps ymm0, ymm0, ymm0 ; vmulps ymm0, ymm0, ymm0 /* a1^4 */
    vsubps ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3 ; vmulps ymm4, ymm4, ymm4 ; vmulps ymm4, ymm4, ymm4 /* b1^4 */
    vaddps ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm0, ymm0, ymm4 /* pos1 = a1^4 - 4*b1^4 */
    vsubps ymm0, ymm0, ymm5 ; vbroadcastss ymm3, [rip + fc_inv12] ; vmulps ymm0, ymm0, ymm3 ; ret

/* DC-free Rosenberg differentiated glottal pulse (OQ=0.62, head-voice fade dt>0.03): ymm0=ph, ymm1=dt, ymm2=idt -> ymm0 */
dsp_rosen8:
    vmovaps ymm8, ymm0 ; vmovaps ymm10, ymm1 ; vmovaps ymm11, ymm2
    vbroadcastss ymm1, [rip + fc_oq] ; vcmpps ymm3, ymm8, ymm1, 1 /* ph < OQ */
    vbroadcastss ymm4, [rip + fc_inv_oq] ; vmulps ymm4, ymm8, ymm4 /* x */
    vbroadcastss ymm5, [rbp + DC_2] ; vbroadcastss ymm6, [rbp + DC_3]
    vfnmadd213ps ymm6, ymm4, ymm5 ; vmulps ymm4, ymm4, ymm6 ; vandps ymm9, ymm4, ymm3 /* y */
    vmovaps ymm0, [rip + v_one] ; vsubps ymm0, ymm0, ymm1 ; vaddps ymm0, ymm0, ymm8
    vroundps ymm3, ymm0, 9 ; vsubps ymm0, ymm0, ymm3 ; vmovaps ymm2, ymm11
    call dsp_blep4_v
    vfmadd231ps ymm9, ymm0, [rip + v_half] ; vbroadcastss ymm1, [rip + fc_1_5]
    vmulps ymm9, ymm9, ymm1
    /* Smooth register fade toward sine above dt=0.03 (1440 Hz; 0 at M84, 0.45 at M96, 1.0 at M108) */
    vbroadcastss ymm0, [rip + fc_030_f] ; vsubps ymm10, ymm10, ymm0
    vbroadcastss ymm0, [rip + fc_1_33] ; vmulps ymm10, ymm10, ymm0
    vxorps ymm0, ymm0, ymm0 ; vmaxps ymm10, ymm10, ymm0 ; vminps ymm10, ymm10, [rip + v_one]
    vmovaps ymm0, ymm8 ; call dsp_sin8
    vsubps ymm0, ymm0, ymm9 ; vfmadd231ps ymm9, ymm0, ymm10 ; vmovaps ymm0, ymm9 ; ret

/* dsp_wave8: eax=wave(0..7), ymm0=ph, ymm1=dt, ymm2=idt -> ymm0 (clobbers ymm3..ymm12) */
dsp_wave8:
    test eax, eax ; jz dsp_sin8 ; cmp eax, 1 ; je .Lw8_tri ; cmp eax, 3 ; je .Lw8_sq
    cmp eax, 4 ; je .Lw8_pu ; cmp eax, 6 ; je .Lw8_hol ; cmp eax, 7 ; je .Lw8_ssq
.Lw8_saw:
    vmovaps ymm8, ymm0 ; call dsp_blep4_v
    vaddps ymm8, ymm8, ymm8 ; vsubps ymm8, ymm8, [rip + v_one] ; vsubps ymm0, ymm8, ymm0 ; ret
.Lw8_tri:
    vmovaps ymm10, ymm1 ; vmovaps ymm11, ymm2
    vaddps ymm0, ymm0, [rip + v_qtr] ; vroundps ymm3, ymm0, 9 ; vsubps ymm0, ymm0, ymm3
    vaddps ymm0, ymm0, ymm0 ; vsubps ymm0, ymm0, [rip + v_one] ; vandps ymm8, ymm0, [rip + v_abs_mask] /* w in [0,1] */
    vmovaps ymm7, [rip + v_one] ; vsubps ymm9, ymm7, ymm8 ; vsubps ymm9, ymm9, ymm8 /* tri = 1 - 2w */
    vmulps ymm11, ymm11, [rip + v_half] ; vaddps ymm6, ymm7, ymm7 ; vxorps ymm3, ymm3, ymm3
    /* up = w * 0.5*idt */
    vmulps ymm4, ymm8, ymm11
    vsubps ymm5, ymm6, ymm4 ; vmaxps ymm5, ymm5, ymm3 ; vmulps ymm0, ymm5, ymm5 ; vmulps ymm0, ymm0, ymm0 ; vmulps ymm5, ymm0, ymm5
    vsubps ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3 ; vmulps ymm0, ymm4, ymm4 ; vmulps ymm0, ymm0, ymm0 ; vmulps ymm4, ymm0, ymm4
    vaddps ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm5, ymm5, ymm4
    /* ut = (1-w) * 0.5*idt */
    vsubps ymm4, ymm7, ymm8 ; vmulps ymm4, ymm4, ymm11
    vsubps ymm0, ymm6, ymm4 ; vmaxps ymm0, ymm0, ymm3 ; vmulps ymm1, ymm0, ymm0 ; vmulps ymm1, ymm1, ymm1 ; vmulps ymm0, ymm1, ymm0
    vsubps ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3 ; vmulps ymm1, ymm4, ymm4 ; vmulps ymm1, ymm1, ymm1 ; vmulps ymm4, ymm1, ymm4
    vaddps ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm0, ymm0, ymm4
    vsubps ymm0, ymm0, ymm5
    /* fade BLAMP4 out smoothly for dt in [0.22..0.25] */
    vbroadcastss ymm1, [rip + fc_025] ; vsubps ymm1, ymm1, ymm10
    vbroadcastss ymm2, [rip + fc_1_33] ; vmulps ymm1, ymm1, ymm2 ; vmaxps ymm1, ymm1, ymm3 ; vminps ymm1, ymm1, ymm7
    vmulps ymm10, ymm10, ymm1 ; vbroadcastss ymm2, [rip + fc_inv15] ; vmulps ymm10, ymm10, ymm2
    vfmadd231ps ymm9, ymm0, ymm10 ; vmovaps ymm0, ymm9 ; ret
.Lw8_sq: vmovaps ymm9, [rip + v_half] ; vmovaps ymm11, ymm9 ; jmp .Lw8_pw
.Lw8_pu: vmovaps ymm9, [rip + v_qtr] ; vmovaps ymm11, [rip + v_one] ; vsubps ymm11, ymm11, ymm9
.Lw8_pw:
    vmovaps ymm8, ymm0 ; vmovaps ymm10, ymm2
    vaddps ymm12, ymm0, ymm11 ; vroundps ymm4, ymm12, 9 ; vsubps ymm12, ymm12, ymm4
    call dsp_blep4_v ; vmovaps ymm11, ymm0 ; vmovaps ymm0, ymm12 ; vmovaps ymm2, ymm10 ; call dsp_blep4_v
    vcmpps ymm4, ymm8, ymm9, 1 ; vmovaps ymm6, [rip + v_one] ; vxorps ymm5, ymm6, [rip + v_sign_mask]
    vblendvps ymm5, ymm5, ymm6, ymm4 ; vaddps ymm5, ymm5, ymm11 ; vsubps ymm0, ymm5, ymm0 ; ret
.Lw8_ssq: /* Wave 7 fixed: 0.5*(saw + sq), sharing blep4(ph) */
    vmovaps ymm8, ymm0 ; vmovaps ymm10, ymm2 ; call dsp_blep4_v ; vmovaps ymm9, ymm0
    vaddps ymm0, ymm8, [rip + v_half] ; vroundps ymm4, ymm0, 9 ; vsubps ymm0, ymm0, ymm4
    vmovaps ymm2, ymm10 ; call dsp_blep4_v ; vmovaps ymm11, ymm0
    vaddps ymm4, ymm8, ymm8 ; vsubps ymm4, ymm4, [rip + v_one] ; vsubps ymm4, ymm4, ymm9 /* saw */
    vcmpps ymm5, ymm8, [rip + v_half], 1 ; vmovaps ymm6, [rip + v_one] ; vxorps ymm7, ymm6, [rip + v_sign_mask]
    vblendvps ymm5, ymm7, ymm6, ymm5 ; vaddps ymm5, ymm5, ymm9 ; vsubps ymm5, ymm5, ymm11 /* sq */
    vaddps ymm0, ymm4, ymm5 ; vmulps ymm0, ymm0, [rip + v_half] ; ret
.Lw8_hol:
    vmovaps ymm8, ymm0 ; call dsp_sin8 ; vmovaps ymm9, ymm0
    vaddps ymm0, ymm8, ymm8 ; call dsp_sin8
    vbroadcastss ymm1, [rbp + DC_040] ; vbroadcastss ymm2, [rbp + DC_080]
    vmulps ymm0, ymm0, ymm1 ; vfmadd231ps ymm0, ymm9, ymm2 ; ret

/* ================================================================== */
/* dsp_render_voice(rdi=voice, esi=frames<=96, mult of 8!)             */
/* r14 = rsp + 128; scratch [r14+1536..1663]                           */
/* ================================================================== */
.equ VR_O2L,      -128
.equ VR_PH1_8,    -96
.equ VR_GL,       -64
.equ VR_GR,       -60
.equ VR_DT1,      -56
.equ VR_IDT1,     -52
.equ VR_DT2,      -48
.equ VR_IDT2,     -44
.equ VR_DTCL,     -40
.equ VR_IDTCL,    -36
.equ VR_DTCR,     -32
.equ VR_IDTCR,    -28
.equ VR_PITCH_T,  -24
.equ VR_LFO,      -20
.equ VR_AMP0,     -16
.equ VR_ASTEP,    -12
.equ VR_OLDRSP,   -8
.equ VR_PREL,     0
.equ VR_PRER,     384
.equ VR_O1L,      768
.equ VR_O1R,      1152
.equ VR_PCUR,     1536
.equ VR_PSTEP,    1540
.equ VR_ENV0,     1544
.equ VR_ENV1,     1548
.equ VR_DRFA,     1552
.equ VR_VIB_EFF,  1556
.equ VR_N8,       1560
.equ VR_FRAMES_F, 1564
.equ VR_SIZE,     1920

.Losc8:
    push rax ; vmovss xmm0, [rsi] ; call dsp_phase_ramp8
    vbroadcastss ymm1, [rsi] ; vbroadcastss ymm2, [rsi + 4]
    pop rax ; cmp eax, 5 ; jne .Lo8_g ; mov eax, 2
.Lo8_g: jmp dsp_wave8

dsp_render_voice:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, VR_SIZE ; lea r14, [rsp + 128] ; mov [r14 + VR_OLDRSP], rax
    lea r15, [rdi + V_BIAS] ; mov r12d, esi
    lea rbx, [rip + p_base + PO_BIAS] ; lea rbp, [rip + dsp_fc + 128]
    vcvtsi2ss xmm10, xmm10, esi ; vmovss [r14 + VR_FRAMES_F], xmm10
    mov eax, esi ; shr eax, 3 ; mov [r14 + VR_N8], eax

    /* Amplitude envelope (RC <30ms / smoothstep >=30ms / exact r8 exp decay / -90dB->0 stage 5) */
    vmovss xmm0, [r15 + V_ENV] ; vmovss [r14 + VR_ENV0], xmm0 ; movzx ecx, BYTE PTR [r15 + V_STAGE]
    cmp ecx, 1 ; je .Le_att ; cmp ecx, 2 ; je .Le_dec ; cmp ecx, 4 ; je .Le_rel
    cmp ecx, 5 ; je .Le_die ; vmovss xmm1, [rbx + PO_SUSTAIN] ; jmp .Le_build
.Le_att:
    cmp DWORD PTR [r15 + V_ATT_MODE], 0 ; jne .Le_ass
    vmovss xmm0, [r15 + V_ATT_R8] ; mov ecx, [r14 + VR_N8] ; call .Lpow_r8
    vmovss xmm2, [rip + fc_rc_cap] ; vsubss xmm1, xmm2, [r14 + VR_ENV0]
    vfnmadd231ss xmm2, xmm1, xmm0 ; vmovaps xmm1, xmm2 ; jmp .Le_achk
.Le_ass:
    vmovss xmm1, [r15 + V_ATT_R8] ; vfmadd213ss xmm1, xmm10, [r15 + V_ATT_U]
    vminss xmm1, xmm1, [rbp + DC_1] ; vmovss [r15 + V_ATT_U], xmm1
    vmulss xmm2, xmm1, xmm1 ; vmovss xmm3, [rbp + DC_3] ; vsubss xmm3, xmm3, xmm1 ; vsubss xmm3, xmm3, xmm1
    vmulss xmm1, xmm2, xmm3
.Le_achk:
    vucomiss xmm1, [rbp + DC_1] ; jb .Le_build
    vmovss xmm1, [rbp + DC_1] ; mov BYTE PTR [r15 + V_STAGE], 2 ; jmp .Le_build
.Le_dec:
    vmovss xmm0, [r15 + V_DEC_R8] ; mov ecx, [r14 + VR_N8] ; call .Lpow_r8
    vmovss xmm2, [rbx + PO_SUSTAIN] ; vsubss xmm3, xmm2, [r14 + VR_ENV0]
    vfnmadd231ss xmm2, xmm3, xmm0 ; vmovaps xmm1, xmm2
    vsubss xmm4, xmm1, [rbx + PO_SUSTAIN] ; vandps xmm4, xmm4, [rip + sc_abs]
    vucomiss xmm4, [rbp + DC_0001] ; ja .Le_build
    vmovss xmm1, [rbx + PO_SUSTAIN] ; mov BYTE PTR [r15 + V_STAGE], 3 ; jmp .Le_build
.Le_rel:
    vmovss xmm0, [r15 + V_REL_R8] ; mov ecx, [r14 + VR_N8] ; call .Lpow_r8
    vmulss xmm1, xmm0, [r14 + VR_ENV0]
    vucomiss xmm1, [rip + fc_kill_m90] ; ja .Le_build
    vxorps xmm1, xmm1, xmm1 ; mov BYTE PTR [r15 + V_STAGE], 5 ; jmp .Le_build
.Le_die:
    vxorps xmm1, xmm1, xmm1
.Le_build:
    vmovss [r15 + V_ENV], xmm1 ; vmovss [r14 + VR_ENV1], xmm1
    mov eax, [r15 + V_AGE] ; vcvtsi2ss xmm9, xmm9, eax ; vmulss xmm9, xmm9, [rip + fc_inv48000] /* age_s */
    add eax, r12d ; mov [r15 + V_AGE], eax

    /* LFO w/ per-voice rate jitter & delayed-onset smoothstep vibrato */
    vmovss xmm0, [r15 + V_LFO_PH] ; vmovss xmm1, [rbx + PO_LFO_INC] ; vmulss xmm1, xmm1, [r15 + V_LFO_RMUL]
    vfmadd231ss xmm0, xmm1, xmm10
    xor edx, edx ; vucomiss xmm0, [rbp + DC_1] ; jb .Llfo_ok ; vsubss xmm0, xmm0, [rbp + DC_1] ; mov edx, 1
.Llfo_ok:
    vmovss [r15 + V_LFO_PH], xmm0 ; mov eax, [rbx + PO_LFO_SHAPE] ; cmp eax, 4 ; je .Ll_s4
    vbroadcastss ymm0, xmm0 ; vxorps ymm1, ymm1, ymm1 ; vxorps ymm2, ymm2, ymm2 ; call dsp_wave8 ; jmp .Ll_dn
.Ll_s4: test edx, edx ; jz .Ll_sh ; call .Lnext_rng ; vmovss [r15 + V_DRIFT_VAL], xmm0
.Ll_sh: vmovss xmm0, [r15 + V_DRIFT_VAL]
.Ll_dn: vmovss [r14 + VR_LFO], xmm0 ; vmovss xmm10, [r14 + VR_FRAMES_F]

    mov r8d, [rbx + PO_ENGINE]
    lea rcx, [rip + eng_vib_del] ; vsubss xmm1, xmm9, [rcx + r8*4]
    lea rcx, [rip + eng_vib_ifd] ; vmulss xmm1, xmm1, [rcx + r8*4]
    vmaxss xmm1, xmm1, [rbp + DC_0] ; vminss xmm1, xmm1, [rbp + DC_1]
    vmulss xmm2, xmm1, xmm1 ; vmovss xmm3, [rbp + DC_3] ; vsubss xmm3, xmm3, xmm1 ; vsubss xmm3, xmm3, xmm1
    vmulss xmm1, xmm2, xmm3 ; vmovss [r14 + VR_VIB_EFF], xmm1
    lea rcx, [rip + eng_vib_sc] ; vmulss xmm2, xmm1, [rcx + r8*4]
    cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; jne .Lvib_ok ; vxorps xmm2, xmm2, xmm2
.Lvib_ok:
    vmulss xmm2, xmm2, [rbx + PO_VIB] ; vmovss xmm6, [rbp + DC_1] ; vfmadd231ss xmm6, xmm2, [r14 + VR_LFO] /* vib_mul */

    /* 2-pole orthogonal Brownian micro-drift (scaled by frames/96!) */
    call .Lnext_rng
    vmovss xmm1, [r14 + VR_FRAMES_F] ; vmulss xmm1, xmm1, [rbp + DC_I32] ; vmulss xmm1, xmm1, [rbp + DC_1_3] /* frames/96 */
    vmulss xmm1, xmm1, [rip + fc_drift_a]
    vmovss xmm2, [r15 + V_DRIFT1] ; vmulss xmm3, xmm0, [rip + fc_drift_g] ; vsubss xmm3, xmm3, xmm2
    vfmadd231ss xmm2, xmm3, xmm1
    vmovss xmm4, [rip + fc_1_5] ; vminss xmm2, xmm2, xmm4 ; vxorps xmm4, xmm4, [rip + v_sign_mask] ; vmaxss xmm2, xmm2, xmm4
    vmovss [r15 + V_DRIFT1], xmm2
    vmovss xmm3, [r15 + V_DRIFT2] ; vsubss xmm4, xmm2, xmm3 ; vfmadd231ss xmm3, xmm4, xmm1
    vminss xmm3, xmm3, [rbp + DC_1] ; vmovss xmm4, [rbp + DC_1] ; vxorps xmm4, xmm4, [rip + v_sign_mask] ; vmaxss xmm3, xmm3, xmm4
    vmovss [r15 + V_DRIFT2], xmm3
    vsubss xmm4, xmm2, xmm3 ; vmulss xmm4, xmm4, [rip + fc_drift_o] /* d_orth */
    vmovss xmm5, [rbx + PO_GLIDE_SC]
    lea rcx, [rip + eng_drf_a] ; vmulss xmm0, xmm4, [rcx + r8*4] ; vmulss xmm0, xmm0, xmm5
    vaddss xmm0, xmm0, [rbp + DC_1] ; vmovss [r14 + VR_DRFA], xmm0
    lea rcx, [rip + eng_drf_o] ; vmulss xmm7, xmm4, [rcx + r8*4] ; vmulss xmm7, xmm7, xmm5 /* drift_oct */
    lea rcx, [rip + eng_drf_c] ; vmulss xmm0, xmm3, [rcx + r8*4] ; vmulss xmm0, xmm0, xmm5
    vmovss xmm1, [rbp + DC_1] ; vfmadd231ss xmm1, xmm0, [rip + fc_c2l] ; vmulss xmm6, xmm6, xmm1 /* vib * drift_p */

    /* Pitch env (decayed by r8^n8, 2x safe) */
    vmovss xmm8, [r15 + V_PENV_D] ; vmulss xmm0, xmm8, [r15 + V_PENV_AMT] ; vmulss xmm0, xmm0, [r15 + V_VEL]
    vmovaps xmm9, xmm6 ; call dsp_exp2 ; vmulss xmm9, xmm9, xmm0 ; vmovss [r14 + VR_PITCH_T], xmm9
    vmovss xmm0, [r15 + V_PENV_R8] ; mov ecx, [r14 + VR_N8] ; call .Lpow_r8 ; vmulss xmm0, xmm0, xmm8 ; vmovss [r15 + V_PENV_D], xmm0

    /* Sub-block pitch interpolation setup */
    vmovss xmm0, [r15 + V_PITCH_PREV] ; vmovss [r14 + VR_PCUR], xmm0
    vsubss xmm1, xmm9, xmm0 ; vcvtsi2ss xmm2, xmm2, DWORD PTR [r14 + VR_N8] ; vdivss xmm1, xmm1, xmm2
    vmovss [r14 + VR_PSTEP], xmm1 ; vmovss [r15 + V_PITCH_PREV], xmm9

    /* Aux envelopes: fenv (2x faster in release), tenv, pluck/arp (V_ARP_PH fixed!) */
    vmovss xmm8, [r15 + V_FENV] ; vmovss xmm0, [r15 + V_FENV_R8]
    mov ecx, [r14 + VR_N8] ; cmp BYTE PTR [r15 + V_STAGE], 4 ; jne .Lfenv_m ; add ecx, ecx
.Lfenv_m:
    call .Lpow_r8 ; vmulss xmm9, xmm0, xmm8 ; vmovss [r15 + V_FENV], xmm9 /* save end fenv, use start xmm8 */

    vmovss xmm0, [r15 + V_TENV]
    vmovaps xmm11, xmm0
    lea rsi, [r15 + 256 - V_BIAS] ; vmovss xmm0, [rsi + VF_TRANS_R8] ; mov ecx, [r14 + VR_N8] ; call .Lpow_r8
    vmulss xmm0, xmm0, xmm11 ; vmovss [r15 + V_TENV], xmm0

    vmovss xmm4, [rbp + DC_1] ; vmovaps xmm9, xmm4
    vmovss xmm5, [r15 + V_PLUCK] ; cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; je .Ldo_arp
    vmovss xmm0, [rsi + VF_PLK_R8] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lplk_dn
    mov ecx, [r14 + VR_N8] ; call .Lpow_r8 ; vmulss xmm0, xmm0, xmm5 ; vmovss [r15 + V_PLUCK], xmm0
    vmovss xmm2, [rbp + DC_040] ; jmp .Lplk_bl
.Ldo_arp:
    vmovss xmm3, [r15 + V_ARP_PH] ; vmovss xmm2, [rbx + PO_ARP_INC] ; vfmadd231ss xmm3, xmm2, xmm10
    vucomiss xmm3, [rbp + DC_1] ; jb .Larp_nw
    vsubss xmm3, xmm3, [rbp + DC_1] ; cmp BYTE PTR [r15 + V_GATE], 0 ; je .Larp_nw
    vmovss xmm0, [rbp + DC_1] ; vmovss [r15 + V_PLUCK], xmm0 ; jmp .Larp_st
.Larp_nw:
    vmovss xmm0, [rip + fc_arp_d8] ; mov ecx, [r14 + VR_N8] ; call .Lpow_r8 ; vmulss xmm0, xmm0, xmm5 ; vmovss [r15 + V_PLUCK], xmm0
.Larp_st:
    vmovss [r15 + V_ARP_PH], xmm3 ; vmovss xmm2, [rbp + DC_030]
.Lplk_bl:
    vmovss xmm3, [rbp + DC_1] ; vsubss xmm3, xmm3, xmm2
    vmovaps xmm4, xmm2 ; vfmadd231ss xmm4, xmm5, xmm3
    vmovaps xmm9, xmm2 ; vfmadd231ss xmm9, xmm0, xmm3
.Lplk_dn:
    vmovss xmm0, [rsi + VF_VEL_AMP] ; vmulss xmm0, xmm0, [rbx + PO_VOICE_G] ; vmulss xmm0, xmm0, [r14 + VR_DRFA]
    mov eax, [rbx + PO_TEXTURE]
    cmp eax, 12 ; jne .Lamp_t14 ; vmulss xmm0, xmm0, [rip + fc_055] ; jmp .Lamp_nt
.Lamp_t14: cmp eax, 14 ; jne .Lamp_t11 ; vmulss xmm0, xmm0, [rip + fc_075] ; jmp .Lamp_nt
.Lamp_t11: cmp eax, 11 ; jne .Lamp_nt ; vmulss xmm0, xmm0, [rip + fc_1_84]
.Lamp_nt:
    vmovss xmm1, [r14 + VR_ENV0] ; vmulss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm4
    vmovss xmm2, [r14 + VR_ENV1] ; vmulss xmm2, xmm2, xmm0 ; vmulss xmm2, xmm2, xmm9
    vmovss [r14 + VR_AMP0], xmm1 ; vsubss xmm3, xmm2, xmm1
    vdivss xmm3, xmm3, xmm10 ; vmovss [r14 + VR_ASTEP], xmm3

    /* Cutoff mod in Hz -> g_tgt = tan(pi*fc/96000) (#35: zero cramping, no +0.005 R skew!) */
    vmulss xmm0, xmm8, [rbx + PO_FENV_AMT]
    vmovss xmm1, [r14 + VR_VIB_EFF] ; vmulss xmm1, xmm1, [rip + fc_075] ; vaddss xmm1, xmm1, [rbp + DC_QTR]
    vmulss xmm1, xmm1, [rbx + PO_LFO_FLT] ; vfmadd231ss xmm0, xmm1, [r14 + VR_LFO]
    vaddss xmm0, xmm0, [r15 + V_VEL_OCT] ; vaddss xmm0, xmm0, xmm7
    cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; jne .Lf_na ; vaddss xmm0, xmm0, [r15 + V_PLUCK]
.Lf_na:
    cmp BYTE PTR [r15 + V_STAGE], 4 ; jb .Lf_nrd
    vmovss xmm1, [r15 + V_REL_ENV0] ; vucomiss xmm1, [rbp + DC_0001] ; jbe .Lf_nrd
    vmovss xmm2, [r14 + VR_ENV1] ; vdivss xmm2, xmm2, xmm1 ; vmovss xmm1, [rbp + DC_1] ; vsubss xmm1, xmm1, xmm2
    lea rcx, [rip + eng_rdamp] ; mov r8d, [rbx + PO_ENGINE] ; vfmadd231ss xmm0, xmm1, [rcx + r8*4]
.Lf_nrd:
    vmaxss xmm0, xmm0, [rbp + DC_N4] ; vminss xmm0, xmm0, [rbp + DC_4] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbx + PO_CUTOFF_HZ] ; vmulss xmm0, xmm0, [r15 + V_KT_MUL]
    vmaxss xmm0, xmm0, [rip + fc_25] ; vminss xmm0, xmm0, [rip + fc_20500]
    vmovaps xmm9, xmm0 ; vmulss xmm0, xmm0, [rip + fc_pi_96k] ; call dsp_tan_x
    vmaxss xmm0, xmm0, [rip + fc_gmin] ; vminss xmm0, xmm0, [rip + fc_gmax]
    vmovaps xmm1, xmm0
    cmp DWORD PTR [rbx + PO_ENGINE], 5 ; je .Lg_eq
    vucomiss xmm9, [rip + fc_250] ; jb .Lg_eq
    vmulss xmm1, xmm0, [rip + fc_gr_mul] ; vminss xmm1, xmm1, [rip + fc_gmax]
.Lg_eq:
    vmovss [r14 + VR_GL], xmm0 ; vmovss [r14 + VR_GR], xmm1

    /* Sub-block loop (step 8) */
    xor r13d, r13d
.Lrv_sub:
    cmp r13d, r12d ; jae .Lrv_filt

    /* Interpolate pitch & compute clamped dt[4], idt[4] */
    vmovss xmm0, [r14 + VR_PCUR] ; vaddss xmm0, xmm0, [r14 + VR_PSTEP] ; vmovss [r14 + VR_PCUR], xmm0
    vbroadcastss xmm1, xmm0
    vmovq xmm0, QWORD PTR [r15 + V_INC1] ; vbroadcastss xmm2, xmm0
    vmovq xmm3, QWORD PTR [rbx + PO_COMPL_RAT] ; vmulps xmm3, xmm3, xmm2 ; vmovlhps xmm0, xmm0, xmm3
    vmulps xmm0, xmm0, xmm1
    vbroadcastss xmm2, [rip + fc_049] ; vminps xmm0, xmm0, xmm2
    vbroadcastss xmm2, [rip + fc_0001_f] ; vmulps xmm2, xmm2, [rip + v_qtr] ; vmaxps xmm0, xmm0, xmm2
    vmovaps xmm2, [rip + v_one] ; vdivps xmm3, xmm2, xmm0
    vunpcklps xmm4, xmm0, xmm3 ; vmovups [r14 + VR_DT1], xmm4
    vunpckhps xmm4, xmm0, xmm3 ; vmovups [r14 + VR_DTCL], xmm4

    lea rdi, [r15 + V_PH1] ; vmovss xmm0, [r14 + VR_DT1] ; call dsp_phase_ramp8
    vmovaps [r14 + VR_PH1_8], ymm0

    mov ecx, [rbx + PO_ENGINE] ; mov eax, [rbx + PO_WAVE1]
    cmp ecx, 2 ; je .Lo1_dn                   /* FM skips o1 render */
    cmp ecx, 3 ; jne .Lo1_nch
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1] ; call dsp_rosen8 ; jmp .Lo1_st
.Lo1_nch:
    test ecx, ecx ; jne .Lo1_nbr
    cmp DWORD PTR [rbx + PO_TEXTURE], 5 ; jne .Lo1_nbr
    /* Brass lip-buzz blend: 0.55*saw_blep4 - 0.45*sin(2pi*ph + beta*sin(2pi*ph)) (in-phase H1!) */
    vmovaps ymm8, ymm0 ; call dsp_sin8
    vmovss xmm1, [r14 + VR_ENV1] ; vmulss xmm1, xmm1, [r15 + V_VEL] ; vaddss xmm1, xmm1, [rip + fc_045]
    vmovss xmm2, [rip + fc_025] ; vsubss xmm2, xmm2, [r14 + VR_DT1] ; vmulss xmm2, xmm2, [rbp + DC_8]
    vmaxss xmm2, xmm2, [rbp + DC_0] ; vminss xmm2, xmm2, [rbp + DC_1] ; vmulss xmm1, xmm1, xmm2
    vmulss xmm1, xmm1, [rip + fc_inv2pi]
    vbroadcastss ymm1, xmm1 ; vfmadd231ps ymm8, ymm0, ymm1 ; vmovaps ymm0, ymm8 ; call dsp_sin8
    vmovaps ymm9, ymm0
    vmovaps ymm0, [r14 + VR_PH1_8] ; vmovaps ymm8, ymm0 ; vbroadcastss ymm2, [r14 + VR_IDT1] ; call dsp_blep4_v
    vaddps ymm8, ymm8, ymm8 ; vsubps ymm8, ymm8, [rip + v_one] ; vsubps ymm8, ymm8, ymm0 /* saw_blep4 */
    vbroadcastss ymm1, [rip + fc_055] ; vmulps ymm0, ymm8, ymm1
    vbroadcastss ymm1, [rip + fc_045] ; vfnmadd231ps ymm0, ymm9, ymm1 ; jmp .Lo1_st
.Lo1_nbr:
    cmp eax, 5 ; je .Lo1_ss
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1] ; call dsp_wave8
    cmp DWORD PTR [rbx + PO_ENGINE], 1 ; jne .Lo1_st
    cmp DWORD PTR [rbx + PO_TEXTURE], 1 ; jne .Lo1_st
    cmp DWORD PTR [rbx + PO_WAVE1], 2 ; jne .Lo1_st
    vmovaps ymm9, ymm0 ; vmovaps ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vbroadcastss ymm1, [rip + fc_016] ; vfnmadd231ps ymm9, ymm0, ymm1 ; vmovaps ymm0, ymm9
.Lo1_st:
    vmovaps [r14 + VR_O1L + r13*4], ymm0 ; vmovaps [r14 + VR_O1R + r13*4], ymm0 ; jmp .Lo1_dn
.Lo1_ss:
    vbroadcastss ymm8, [r14 + VR_DT1] ; vmulps ymm8, ymm8, [rip + p_ss_ratios]
    vbroadcastss ymm5, [rip + fc_049] ; vminps ymm8, ymm8, ymm5
    vmovaps ymm5, [rip + v_one] ; vdivps ymm9, ymm5, ymm8
    vmovaps ymm11, [r15 + V_AUX] ; xor ecx, ecx
.Lss_lp:
    vaddps ymm11, ymm11, ymm8 ; vroundps ymm3, ymm11, 9 ; vsubps ymm11, ymm11, ymm3
    vmovaps ymm0, ymm11 ; vmovaps ymm2, ymm9 ; call dsp_blep4_v
    vaddps ymm3, ymm11, ymm11 ; vsubps ymm3, ymm3, [rip + v_one] ; vsubps ymm3, ymm3, ymm0 ; lea eax, [r13 + rcx]
    vmulps ymm4, ymm3, [rip + v_ss_gl] ; call .Lhsum8 ; vmovss [r14 + VR_O1L + rax*4], xmm4
    vmulps ymm4, ymm3, [rip + v_ss_gr] ; call .Lhsum8 ; vmovss [r14 + VR_O1R + rax*4], xmm4
    inc ecx ; cmp ecx, 8 ; jb .Lss_lp ; vmovaps [r15 + V_AUX], ymm11
.Lo1_dn:

    /* Companion detuned oscillators (E1, E3, E4; Choir uses Rosenberg!) */
    mov eax, 0x1A ; mov ecx, [rbx + PO_ENGINE] ; bt eax, ecx ; jnc .Lcmp_dn
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; je .Lcmp_dn ; xor r8d, r8d
.Lcmp_l:
    lea rdi, [r15 + V_PH3 + r8*4] ; lea rsi, [r14 + VR_DTCL + r8*8]
    cmp DWORD PTR [rbx + PO_ENGINE], 3 ; jne .Lcmp_w
    vmovss xmm0, [rsi] ; call dsp_phase_ramp8 ; vbroadcastss ymm1, [rsi] ; vbroadcastss ymm2, [rsi + 4] ; call dsp_rosen8 ; jmp .Lcmp_m
.Lcmp_w:
    mov eax, [rbx + PO_WAVE1] ; call .Losc8
.Lcmp_m:
    imul r9d, r8d, 384 ; lea r9, [r14 + r9 + VR_O1L] ; lea r9, [r9 + r13*4]
    vbroadcastss ymm1, [rbp + DC_080] ; vmulps ymm1, ymm1, [r9]
    vbroadcastss ymm2, [rbx + PO_COMP_SIDE] ; vfmadd231ps ymm1, ymm0, ymm2 ; vmovaps [r9], ymm1
    inc r8d ; cmp r8d, 2 ; jb .Lcmp_l
.Lcmp_dn:

    /* Overtones / Stiffness / HybridHit / Sub-warmth / Organ drawbars (Nyquist muted >=0.45!) */
    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; je .Lov_dn
    mov edx, [rbx + PO_OV_CNT] ; test edx, edx ; jz .Lov_dn
    mov r8d, [rbx + PO_OV_FLAGS] ; vmovss xmm11, [rbp + DC_1]
    test r8d, 2 ; jz .Lov_f1 ; vmovss xmm11, [r15 + V_FENV] ; jmp .Lov_f2
.Lov_f1: test r8d, 4 ; jz .Lov_f2 ; vmovss xmm11, [r15 + V_TENV]
.Lov_f2: vucomiss xmm11, [rbp + DC_0001] ; jbe .Lov_dn
    vxorps ymm8, ymm8, ymm8 ; xor ecx, ecx ; vmovss xmm12, [r15 + V_STIFF_B]
.Lov_lp:
    vmovss xmm0, [rbx + PO_OV_RAT + rcx*4]
    vucomiss xmm12, [rbp + DC_0] ; jbe .Lov_ns
    vmulss xmm1, xmm0, xmm0 ; vmulss xmm1, xmm1, xmm12 ; vmovss xmm2, [rbp + DC_HALF] ; vfmadd213ss xmm1, xmm2, [rbp + DC_1] ; vmulss xmm0, xmm0, xmm1
.Lov_ns:
    vmulss xmm1, xmm0, [r14 + VR_DT1] ; vucomiss xmm1, [rip + fc_045] ; jae .Lov_sk
    vbroadcastss ymm0, xmm0 ; vmulps ymm0, ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vmovss xmm1, [rbx + PO_OV_G + rcx*4] ; vmulss xmm1, xmm1, xmm11
    vbroadcastss ymm1, xmm1 ; vfmadd231ps ymm8, ymm0, ymm1
.Lov_sk:
    inc ecx ; cmp ecx, edx ; jb .Lov_lp
    vaddps ymm0, ymm8, [r14 + VR_O1L + r13*4] ; vmovaps [r14 + VR_O1L + r13*4], ymm0
    vaddps ymm0, ymm8, [r14 + VR_O1R + r13*4] ; vmovaps [r14 + VR_O1R + r13*4], ymm0
.Lov_dn:

    /* Osc 2 or FM (decoupled sine mod, Carson AA cap, detuned stereo R-mod, T3 bell feedback!) */
    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; je .Ldo_fm
    vmovss xmm0, [rbx + PO_OSC2_G] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lo2_sk
    lea rdi, [r15 + V_PH2] ; lea rsi, [r14 + VR_DT2] ; mov eax, [rbx + PO_WAVE2] ; call .Losc8 ; jmp .Lo2_st
.Lo2_sk: vxorps ymm0, ymm0, ymm0
.Lo2_st: vmovaps [r14 + VR_O2L], ymm0 ; jmp .Lno_fm

.Ldo_fm:
    vmovss xmm1, [r15 + V_FENV] ; vmovss xmm2, [rbp + DC_1] ; vsubss xmm2, xmm2, xmm1 ; vfmadd231ss xmm1, xmm2, [rbp + DC_012]
    vmovss xmm3, [r15 + V_VEL] ; vmovss xmm4, [rbp + DC_HALF] ; vfmadd231ss xmm4, xmm3, xmm4
    vmulss xmm2, xmm1, xmm4 ; vmulss xmm2, xmm2, [rbx + PO_FM_IDX]
    /* Carson AA cap: idx_max = max(0, ((0.38/dt1 - 1)/r - 1.5) / (2pi)) */
    vmovss xmm0, [rip + fc_038] ; vdivss xmm0, xmm0, [r14 + VR_DT1] ; vsubss xmm0, xmm0, [rbp + DC_1]
    vdivss xmm0, xmm0, [rbx + PO_OSC2_RAT] ; vsubss xmm0, xmm0, [rip + fc_1_5]
    vmulss xmm0, xmm0, [rip + fc_inv2pi] ; vmaxss xmm0, xmm0, [rbp + DC_0] ; vminss xmm2, xmm2, xmm0
    vmovaps xmm11, xmm2 /* idx_L */
    /* Left mod + carrier (with subtle self-PM feedback on T3) */
    lea rdi, [r15 + V_PH2] ; vmovss xmm0, [r14 + VR_DT2] ; call dsp_sin_ramp8
    vmovaps ymm9, ymm0
    cmp DWORD PTR [rbx + PO_TEXTURE], 3 ; jne .Lfm_nfb
    vmovss xmm1, [rip + fc_008] ; vmulss xmm1, xmm1, [r15 + V_TENV] ; vmulss xmm1, xmm1, [r15 + V_PH3]
    vbroadcastss ymm1, xmm1 ; vaddps ymm9, ymm9, ymm1
    vextractf128 xmm0, ymm0, 1 ; vextractps [r15 + V_PH3], xmm0, 3
.Lfm_nfb:
    vbroadcastss ymm2, xmm11 ; vmovaps ymm0, [r14 + VR_PH1_8] ; vfmadd231ps ymm0, ymm2, ymm9
    call dsp_sin8 ; vmovaps [r14 + VR_O1L + r13*4], ymm0
    /* Right detuned mod (1.0008x) + idx*0.97 */
    lea rdi, [r15 + V_PH4] ; vmovss xmm0, [r14 + VR_DT2] ; vmulss xmm0, xmm0, [rip + fc_fm_detr] ; call dsp_sin_ramp8
    vmulss xmm2, xmm11, [rip + fc_097] ; vbroadcastss ymm2, xmm2
    vmovaps ymm1, [r14 + VR_PH1_8] ; vfmadd231ps ymm1, ymm2, ymm0 ; vmovaps ymm0, ymm1
    call dsp_sin8 ; vmovaps [r14 + VR_O1R + r13*4], ymm0
    vxorps ymm0, ymm0, ymm0 ; vmovaps [r14 + VR_O2L], ymm0
.Lno_fm:

    /* Mix osc1 + osc2 + sub */
    vbroadcastss ymm2, [rbx + PO_OSC1_G] ; vbroadcastss ymm3, [rbx + PO_OSC2_G] ; vmovaps ymm6, [r14 + VR_O2L]
    vmulps ymm0, ymm2, [r14 + VR_O1L + r13*4] ; vfmadd231ps ymm0, ymm3, ymm6 ; vmovaps [r14 + r13*4], ymm0
    vmulps ymm1, ymm2, [r14 + VR_O1R + r13*4] ; vfmadd231ps ymm1, ymm3, ymm6 ; vmovaps [r14 + VR_PRER + r13*4], ymm1
    vmovss xmm0, [rbx + PO_SUB_G] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lno_sb
    vmovss xmm0, [r14 + VR_DT1] ; vmulss xmm0, xmm0, [rbp + DC_HALF]
    lea rdi, [r15 + V_PH_SUB] ; call dsp_sin_ramp8 ; vbroadcastss ymm1, [rbx + PO_SUB_G]
    vmovaps ymm2, [r14 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovaps [r14 + r13*4], ymm2
    vmovaps ymm2, [r14 + VR_PRER + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovaps [r14 + VR_PRER + r13*4], ymm2
.Lno_sb:

    /* Shaped mono-coherent noise + transient (LP hammer, BP rosin/breath/asp, 3-pole pink T11) */
    vmovss xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, [r15 + V_TENV]
    lea rsi, [r15 + 256 - V_BIAS] ; cmp DWORD PTR [rsi + VF_FIRST_BLK], 0 ; je .Lnt_nf
    vmulss xmm0, xmm0, [rbp + DC_HALF]
.Lnt_nf:
    vmovss xmm1, [rbx + PO_NOISE_G] ; vmaxss xmm2, xmm0, xmm1 ; vucomiss xmm2, [rbp + DC_0001] ; jbe .Lno_nt
    vmovss xmm3, [rbp + DC_030] ; vmovss xmm4, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm4, [rbp + DC_070] ; vmulss xmm0, xmm0, xmm3
    vaddss xmm0, xmm0, xmm1 ; vmovaps xmm11, xmm0
    mov eax, [r15 + V_RNG] ; imul eax, eax, 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    vmovd xmm2, eax ; vpbroadcastd ymm2, xmm2 ; vpxor ymm2, ymm2, [rip + v_lcg_s]
    vpmulld ymm2, ymm2, [rip + v_lcg_m] ; vpaddd ymm2, ymm2, [rip + v_lcg_a]
    vpsrld ymm3, ymm2, 8 ; vcvtdq2ps ymm3, ymm3
    vbroadcastss ymm5, [rip + fc_inv24] ; vfmsub213ps ymm3, ymm5, [rip + v_one] /* white [-1,1] */
    vmovaps [r14 + VR_O2L], ymm3
    mov r8d, [rbx + PO_TEXTURE]
    xor ecx, ecx ; vmovss xmm8, [r15 + V_NZ_S] ; vmovss xmm9, [r15 + V_NZ_S + 4] ; vmovss xmm12, [r15 + V_NZ_S + 8]
.Lnz_sh:
    vmovss xmm0, [r14 + VR_O2L + rcx*4]
    cmp r8d, 0 ; je .Lnz_t0 ; cmp r8d, 1 ; je .Lnz_t1 ; cmp r8d, 5 ; je .Lnz_t5
    cmp r8d, 8 ; je .Lnz_t5 ; cmp r8d, 6 ; je .Lnz_t6 ; cmp r8d, 11 ; je .Lnz_t11 ; jmp .Lnz_st
.Lnz_t0: /* Felt piano hammer 1-pole LP (650..2600 Hz by vel) */
    vmovss xmm1, [rip + fc_nz_t0_lo] ; vmovss xmm2, [r15 + V_VEL] ; vfmadd231ss xmm1, xmm2, [rip + fc_nz_t0_sp]
    vsubss xmm0, xmm0, xmm8 ; vfmadd231ss xmm8, xmm0, xmm1 ; vmovaps xmm0, xmm8 ; jmp .Lnz_st
.Lnz_t1: vmovss xmm1, [rip + fc_nz_t1_hp] ; vmovss xmm2, [rip + fc_nz_t1_lp] ; jmp .Lnz_bp
.Lnz_t5: vmovss xmm1, [rip + fc_nz_t5_hp] ; vmovss xmm2, [rip + fc_nz_t5_lp] ; jmp .Lnz_bp
.Lnz_t6: vmovss xmm1, [rip + fc_nz_t6_hp] ; vmovss xmm2, [rip + fc_nz_t6_lp]
.Lnz_bp:
    vsubss xmm3, xmm0, xmm8 ; vfmadd231ss xmm8, xmm3, xmm1 ; vsubss xmm0, xmm0, xmm8
    vsubss xmm3, xmm0, xmm9 ; vfmadd231ss xmm9, xmm3, xmm2 ; vmovaps xmm0, xmm9 ; jmp .Lnz_st
.Lnz_t11: /* 3-pole economy pink noise */
    vmulss xmm8, xmm8, [rip + fc_pk0a] ; vfmadd231ss xmm8, xmm0, [rip + fc_pk0b]
    vmulss xmm9, xmm9, [rip + fc_pk1a] ; vfmadd231ss xmm9, xmm0, [rip + fc_pk1b]
    vmulss xmm12, xmm12, [rip + fc_pk2a] ; vfmadd231ss xmm12, xmm0, [rip + fc_pk2b]
    vmulss xmm0, xmm0, [rip + fc_pk3b] ; vaddss xmm0, xmm0, xmm8 ; vaddss xmm0, xmm0, xmm9 ; vaddss xmm0, xmm0, xmm12
    vmulss xmm0, xmm0, [rbp + DC_QTR]
.Lnz_st:
    vmovss [r14 + VR_O2L + rcx*4], xmm0 ; inc ecx ; cmp ecx, 8 ; jb .Lnz_sh
    vmovss [r15 + V_NZ_S], xmm8 ; vmovss [r15 + V_NZ_S + 4], xmm9 ; vmovss [r15 + V_NZ_S + 8], xmm12
    vbroadcastss ymm4, xmm11 ; vmovaps ymm3, [r14 + VR_O2L]
    vmovaps ymm7, [r14 + r13*4] ; vfmadd231ps ymm7, ymm3, ymm4 ; vmovaps [r14 + r13*4], ymm7
    vmovaps ymm7, [r14 + VR_PRER + r13*4] ; vfmadd231ps ymm7, ymm3, ymm4 ; vmovaps [r14 + VR_PRER + r13*4], ymm7
.Lno_nt:
    add r13d, 8 ; jmp .Lrv_sub

    /* Pre-SVF Choir 3-Formant Vowel-Morph Bank (eng==3, #35) */
.Lrv_filt:
    lea rsi, [r15 + 256 - V_BIAS] ; mov DWORD PTR [rsi + VF_FIRST_BLK], 0
    cmp DWORD PTR [rbx + PO_ENGINE], 3 ; jne .Lno_ch
    mov eax, [rbx + PO_CAT] ; lea rcx, [rip + cat_vowel_ab] ; movzx eax, BYTE PTR [rcx + rax]
    mov edx, eax ; and eax, 15 ; shr edx, 4
    imul eax, eax, 36 ; imul edx, edx, 36
    lea r8, [rip + choir_vowels] ; lea r9, [r8 + rdx] ; add r8, rax
    vmovss xmm10, [r14 + VR_LFO] ; vmulss xmm10, xmm10, [rbp + DC_HALF] ; vaddss xmm10, xmm10, [rbp + DC_HALF] /* t in [0,1] */
    /* Build 3 formants (a1, a2, a3, m1) on stack at [r14+1568..1615] */
    xor ecx, ecx
.Lch_c:
    imul eax, ecx, 12
    vmovss xmm0, [r8 + rax] ; vmovss xmm1, [r9 + rax] ; vsubss xmm1, xmm1, xmm0 ; vfmadd231ss xmm0, xmm1, xmm10 /* g */
    vmovss xmm2, [r8 + rax + 4] ; vmovss xmm1, [r9 + rax + 4] ; vsubss xmm1, xmm1, xmm2 ; vfmadd231ss xmm2, xmm1, xmm10 /* k */
    vmovss xmm3, [r8 + rax + 8] ; vmovss xmm1, [r9 + rax + 8] ; vsubss xmm1, xmm1, xmm3 ; vfmadd231ss xmm3, xmm1, xmm10 /* m1 */
    vaddss xmm4, xmm0, xmm2 ; vfmadd213ss xmm4, xmm0, [rbp + DC_1]
    vmovss xmm5, [rbp + DC_1] ; vdivss xmm5, xmm5, xmm4 /* a1 */
    vmulss xmm6, xmm0, xmm5 ; vmulss xmm7, xmm0, xmm6 /* a2, a3 */
    shl ecx, 4
    vmovss [r14 + 1568 + rcx], xmm5 ; vmovss [r14 + 1572 + rcx], xmm6
    vmovss [r14 + 1576 + rcx], xmm7 ; vmovss [r14 + 1580 + rcx], xmm3
    shr ecx, 4 ; inc ecx ; cmp ecx, 3 ; jb .Lch_c
    /* Load F1 (V_BODY), F2 (V_AUX), F3 (V_AUX+16) states */
    vmovq xmm8,  QWORD PTR [r15 + V_BODY]     ; vmovq xmm9,  QWORD PTR [r15 + V_BODY + 8]
    vmovq xmm10, QWORD PTR [r15 + V_AUX]      ; vmovq xmm11, QWORD PTR [r15 + V_AUX + 8]
    vmovq xmm12, QWORD PTR [r15 + V_AUX + 16] ; vmovq xmm13, QWORD PTR [r15 + V_AUX + 24]
    xor eax, eax ; lea r10d, [r12*4]
    vbroadcastss xmm14, [rbp + DC_012]
    vbroadcastss xmm15, [rip + fc_1_85]
.Lch_lp:
    cmp eax, r10d ; jae .Lch_dn
    vmovss xmm0, [r14 + rax] ; vinsertps xmm0, xmm0, [r14 + VR_PRER + rax], 0x10
    vmulps xmm7, xmm0, xmm14 /* acc = 0.12 * dry */
    /* F1: state (xmm8, xmm9), coeffs [r14+1568..1580] */
    vsubps xmm3, xmm0, xmm9 ; vbroadcastss xmm4, [r14 + 1568] ; vmulps xmm1, xmm8, xmm4
    vbroadcastss xmm5, [r14 + 1572] ; vfmadd231ps xmm1, xmm3, xmm5
    vmovaps xmm2, xmm9 ; vfmadd231ps xmm2, xmm8, xmm5
    vbroadcastss xmm6, [r14 + 1576] ; vfmadd231ps xmm2, xmm3, xmm6
    vaddps xmm4, xmm1, xmm1 ; vsubps xmm8, xmm4, xmm8
    vaddps xmm4, xmm2, xmm2 ; vsubps xmm9, xmm4, xmm9
    vbroadcastss xmm6, [r14 + 1580] ; vfmadd231ps xmm7, xmm1, xmm6
    /* F2: state (xmm10, xmm11), coeffs [r14+1584..1596] */
    vsubps xmm3, xmm0, xmm11 ; vbroadcastss xmm4, [r14 + 1584] ; vmulps xmm1, xmm10, xmm4
    vbroadcastss xmm5, [r14 + 1588] ; vfmadd231ps xmm1, xmm3, xmm5
    vmovaps xmm2, xmm11 ; vfmadd231ps xmm2, xmm10, xmm5
    vbroadcastss xmm6, [r14 + 1592] ; vfmadd231ps xmm2, xmm3, xmm6
    vaddps xmm4, xmm1, xmm1 ; vsubps xmm10, xmm4, xmm10
    vaddps xmm4, xmm2, xmm2 ; vsubps xmm11, xmm4, xmm11
    vbroadcastss xmm6, [r14 + 1596] ; vfmadd231ps xmm7, xmm1, xmm6
    /* F3: state (xmm12, xmm13), coeffs [r14+1600..1612] */
    vsubps xmm3, xmm0, xmm13 ; vbroadcastss xmm4, [r14 + 1600] ; vmulps xmm1, xmm12, xmm4
    vbroadcastss xmm5, [r14 + 1604] ; vfmadd231ps xmm1, xmm3, xmm5
    vmovaps xmm2, xmm13 ; vfmadd231ps xmm2, xmm12, xmm5
    vbroadcastss xmm6, [r14 + 1608] ; vfmadd231ps xmm2, xmm3, xmm6
    vaddps xmm4, xmm1, xmm1 ; vsubps xmm12, xmm4, xmm12
    vaddps xmm4, xmm2, xmm2 ; vsubps xmm13, xmm4, xmm13
    vbroadcastss xmm6, [r14 + 1612] ; vfmadd231ps xmm7, xmm1, xmm6
    /* Makeup * 1.85 -> write back to VR_PREL/PRER */
    vmulps xmm7, xmm7, xmm15
    vmovss [r14 + rax], xmm7 ; vextractps [r14 + VR_PRER + rax], xmm7, 1
    add eax, 4 ; jmp .Lch_lp
.Lch_dn:
    vmovq QWORD PTR [r15 + V_BODY], xmm8 ; vmovq QWORD PTR [r15 + V_BODY + 8], xmm9
    vmovq QWORD PTR [r15 + V_AUX], xmm10 ; vmovq QWORD PTR [r15 + V_AUX + 8], xmm11
    vmovq QWORD PTR [r15 + V_AUX + 16], xmm12 ; vmovq QWORD PTR [r15 + V_AUX + 24], xmm13
.Lno_ch:

    /* ============================================================== */
    /* Single-Pass 2x HIIR-4c + ZDF 4-Pole NL Ladder / TPT SVF +      */
    /* Asymmetric Tube/Tape tanh_p54 + 11.5 Hz DC Block + 2-Band EQ   */
    /* ============================================================== */
    lea rsi, [r15 + 256 - V_BIAS]
    vmovq xmm0, QWORD PTR [r15 + V_G_PREV_LR]
    vmovq xmm1, QWORD PTR [r14 + VR_GL]
    vmovq QWORD PTR [r15 + V_G_PREV_LR], xmm1
    vsubps xmm2, xmm1, xmm0 ; vcvtsi2ss xmm3, xmm3, r12d ; vaddss xmm3, xmm3, xmm3
    vbroadcastss xmm3, xmm3 ; vdivps xmm2, xmm2, xmm3
    vmovq QWORD PTR [r14 + 1616], xmm0  /* g_cur [L,R] */
    vmovq QWORD PTR [r14 + 1624], xmm2  /* dg [L,R] */

    mov ecx, [rbx + PO_FTYPE] ; mov [r14 + 1632], ecx
    vmovss xmm1, [rbx + PO_DRV_G] ; vmaxss xmm1, xmm1, [rip + fc_0001_f] ; vmovss [r14 + 1636], xmm1
    vmovss xmm1, [rbx + PO_DRV_BIAS] ; vmovss [r14 + 1640], xmm1
    vmovss xmm1, [rbx + PO_DRV_TB]   ; vmovss [r14 + 1644], xmm1
    vmovss xmm1, [rbx + PO_DRV_NORM] ; vmulss xmm1, xmm1, [rbp + DC_HALF] ; vmovss [r14 + 1648], xmm1

    /* Filter mode state & loop */
    xor r13d, r13d ; lea r10d, [r12*4]
    vmovaps xmm12, [rsi + VF_HIIR_UP] ; vmovaps xmm13, [rsi + VF_HIIR_UP + 16]
    vmovaps xmm14, [rsi + VF_HIIR_DN] ; vmovaps xmm15, [rsi + VF_HIIR_DN + 16]
.Lfnl_lp:
    cmp r13d, r10d ; jae .Lfnl_dn
    /* Load stereo input [xL, xR] */
    vmovss xmm0, [r14 + r13] ; vinsertps xmm0, xmm0, [r14 + VR_PRER + r13], 0x10
    vmovlhps xmm0, xmm0, xmm0 /* [xL, xR, xL, xR] */
    /* HIIR-4c upsample: stage 0 (c0, s0=xmm12), stage 1 (c1, s1=xmm13) */
    vmovaps xmm1, [rip + hiir_c0] ; vfnmadd231ps xmm0, xmm1, xmm12
    vmovaps xmm2, xmm12 ; vfmadd231ps xmm2, xmm1, xmm0 ; vmovaps xmm12, xmm0
    vmovaps xmm1, [rip + hiir_c1] ; vfnmadd231ps xmm2, xmm1, xmm13
    vmovaps xmm0, xmm13 ; vfmadd231ps xmm0, xmm1, xmm2 ; vmovaps xmm13, xmm2
    vmovaps [r14 + 1664], xmm0 /* s0=lo, s1=hi */

    /* Save HIIR states temporarily to free xmms inside filter+NL */
    vmovaps [rsi + VF_HIIR_UP], xmm12 ; vmovaps [rsi + VF_HIIR_UP + 16], xmm13
    vmovaps [rsi + VF_HIIR_DN], xmm14 ; vmovaps [rsi + VF_HIIR_DN + 16], xmm15

    xor r8d, r8d /* sub-sample 0, 1 @ 96 kHz */
.Lfnl_os:
    vmovq xmm0, QWORD PTR [r14 + 1664 + r8*8]
    /* Advance g_cur += dg */
    vmovq xmm1, QWORD PTR [r14 + 1616] ; vmovq xmm2, QWORD PTR [r14 + 1624]
    vaddps xmm1, xmm1, xmm2 ; vmovq QWORD PTR [r14 + 1616], xmm1 /* g [L,R] */
    vbroadcastss xmm3, [rbx + PO_RES_K] /* k */
    mov ecx, [r14 + 1632] ; test ecx, ecx ; jnz .Lfnl_svf

    /* FTYPE == 0: ZDF 4-Pole Nonlinear OTA Ladder (#35: S = (1-G)*(G3*s0+G2*s1+G*s2+s3)!) */
    vmovaps xmm4, [rip + v_one] ; vaddps xmm2, xmm4, xmm1
    vrcpps xmm5, xmm2 ; vfnmadd213ps xmm2, xmm5, xmm4 ; vfmadd213ps xmm5, xmm2, xmm5 /* inv1pg = 1-G */
    vmulps xmm14, xmm1, xmm5 /* G = g/(1+g) */
    vmulps xmm6, xmm14, xmm14 ; vmulps xmm7, xmm6, xmm14 ; vmulps xmm8, xmm6, xmm6 /* G2, G3, G4 */
    vmovq xmm9,  QWORD PTR [r15 + V_SVF1] ; vmovq xmm10, QWORD PTR [r15 + V_SVF1 + 8] /* s0, s1 */
    vmovq xmm11, QWORD PTR [r15 + V_SVF2] ; vmovq xmm12, QWORD PTR [r15 + V_SVF2 + 8] /* s2, s3 */
    vmovaps xmm13, xmm12 ; vfmadd231ps xmm13, xmm14, xmm11 ; vfmadd231ps xmm13, xmm6, xmm10 ; vfmadd231ps xmm13, xmm7, xmm9
    vmulps xmm13, xmm13, xmm5 /* S = (1-G)*(G3*s0 + G2*s1 + G*s2 + s3) */
    vmovaps xmm5, xmm14 /* keep G in xmm5 */
    vmulps xmm1, xmm3, [rip + v_half] ; vaddps xmm1, xmm1, xmm4
    vmulps xmm0, xmm0, xmm1 ; vmulps xmm14, xmm0, [rip + v_half] /* u_in = 0.5*in*(1+0.5*k) */
    vmovaps xmm0, xmm13 ; vfmadd231ps xmm0, xmm8, xmm14
    vmovaps xmm1, xmm4 ; vfmadd231ps xmm1, xmm3, xmm8
    vrcpps xmm2, xmm1 ; vfnmadd213ps xmm1, xmm2, xmm4 ; vfmadd213ps xmm2, xmm1, xmm2
    vmulps xmm15, xmm0, xmm2 /* y3 */
    /* 1-step NR (16-byte aligned scratch at 1680, 1696, 1712) */
    vmovaps xmm0, xmm14 ; vfnmadd231ps xmm0, xmm3, xmm15
    vmovaps [r14 + 1680], xmm14 ; vmovaps [r14 + 1696], xmm13 ; vmovaps [r14 + 1712], xmm15
    call .Ltanh_p54_x2 /* tx */
    vmovaps xmm4, [rip + v_one] ; vmulps xmm1, xmm0, xmm0 ; vsubps xmm1, xmm4, xmm1
    vxorps xmm2, xmm2, xmm2 ; vmaxps xmm1, xmm1, xmm2 /* dt */
    vmovaps xmm15, [r14 + 1712] ; vmovaps xmm13, [r14 + 1696]
    vfmadd213ps xmm0, xmm8, xmm13 ; vsubps xmm0, xmm0, xmm15 /* F = G4*tx + S - y3 */
    vmulps xmm1, xmm1, xmm3 ; vfmadd213ps xmm1, xmm8, xmm4 /* G4*k*dt + 1 */
    vrcpps xmm2, xmm1 ; vfnmadd213ps xmm1, xmm2, xmm4 ; vfmadd213ps xmm2, xmm1, xmm2
    vfmadd231ps xmm15, xmm0, xmm2 /* y3 += F / (G4*k*dt + 1) */
    vmovaps xmm0, [r14 + 1680] ; vfnmadd231ps xmm0, xmm3, xmm15
    call .Ltanh_p54_x2 /* v = tanh(u_in - k*y3) */
    /* 4 TPT 1-poles */
    vsubps xmm1, xmm0, xmm9  ; vmulps xmm1, xmm1, xmm5 ; vaddps xmm0, xmm1, xmm9  ; vaddps xmm9,  xmm0, xmm1
    vsubps xmm1, xmm0, xmm10 ; vmulps xmm1, xmm1, xmm5 ; vaddps xmm0, xmm1, xmm10 ; vaddps xmm10, xmm0, xmm1
    vsubps xmm1, xmm0, xmm11 ; vmulps xmm1, xmm1, xmm5 ; vaddps xmm0, xmm1, xmm11 ; vaddps xmm11, xmm0, xmm1
    vsubps xmm1, xmm0, xmm12 ; vmulps xmm1, xmm1, xmm5 ; vaddps xmm0, xmm1, xmm12 ; vaddps xmm12, xmm0, xmm1
    vmovq QWORD PTR [r15 + V_SVF1], xmm9  ; vmovq QWORD PTR [r15 + V_SVF1 + 8], xmm10
    vmovq QWORD PTR [r15 + V_SVF2], xmm11 ; vmovq QWORD PTR [r15 + V_SVF2 + 8], xmm12
    vaddps xmm0, xmm0, xmm0 ; jmp .Lfnl_ws

.Lfnl_svf: /* FTYPE 1..4: 2x Cytomic TPT SVF */
    vmovaps xmm4, [rip + v_one] ; vaddps xmm2, xmm1, xmm3 ; vfmadd213ps xmm2, xmm1, xmm4
    vrcpps xmm5, xmm2 ; vfnmadd213ps xmm2, xmm5, xmm4 ; vfmadd213ps xmm5, xmm2, xmm5
    vmulps xmm6, xmm1, xmm5 ; vmulps xmm7, xmm1, xmm6
    vmovq xmm9, QWORD PTR [r15 + V_SVF1] ; vmovq xmm10, QWORD PTR [r15 + V_SVF1 + 8]
    vsubps xmm11, xmm0, xmm10
    vmulps xmm12, xmm9, xmm5 ; vfmadd231ps xmm12, xmm11, xmm6 /* v1 */
    vmovaps xmm13, xmm10 ; vfmadd231ps xmm13, xmm9, xmm6 ; vfmadd231ps xmm13, xmm11, xmm7 /* v2 */
    vaddps xmm1, xmm12, xmm12 ; vsubps xmm9, xmm1, xmm9
    vaddps xmm1, xmm13, xmm13 ; vsubps xmm10, xmm1, xmm10
    vmovq QWORD PTR [r15 + V_SVF1], xmm9 ; vmovq QWORD PTR [r15 + V_SVF1 + 8], xmm10
    cmp ecx, 1 ; jne .Lsf_2 ; vmovaps xmm0, xmm13 ; jmp .Lfnl_ws
.Lsf_2: cmp ecx, 2 ; jne .Lsf_3 ; vmulps xmm0, xmm12, xmm3 ; jmp .Lfnl_ws
.Lsf_3: cmp ecx, 3 ; jne .Lsf_4
    vfnmadd231ps xmm0, xmm12, xmm3 ; vsubps xmm0, xmm0, xmm13 ; jmp .Lfnl_ws
.Lsf_4: /* Notch: x - k*v1 */
    vfnmadd231ps xmm0, xmm12, xmm3

.Lfnl_ws: /* Asymmetric tube/tape tanh_p54(drv*x + bias) - tb */
    vbroadcastss xmm1, [r14 + 1636] ; vbroadcastss xmm2, [r14 + 1640]
    vfmadd213ps xmm0, xmm1, xmm2 ; call .Ltanh_p54_x2
    vbroadcastss xmm2, [r14 + 1644] ; vsubps xmm0, xmm0, xmm2
    vmovq QWORD PTR [r14 + 1728 + r8*8], xmm0
    inc r8d ; cmp r8d, 2 ; jb .Lfnl_os

    /* Restore HIIR states & downsample: d=[ws0, odd]; odd=ws1 */
    vmovaps xmm12, [rsi + VF_HIIR_UP] ; vmovaps xmm13, [rsi + VF_HIIR_UP + 16]
    vmovaps xmm14, [rsi + VF_HIIR_DN] ; vmovaps xmm15, [rsi + VF_HIIR_DN + 16]
    vmovq xmm0, QWORD PTR [r14 + 1728] ; vmovq xmm3, QWORD PTR [rsi + VF_HIIR_ODD]
    vmovlhps xmm0, xmm0, xmm3
    vmovq xmm3, QWORD PTR [r14 + 1736] ; vmovq QWORD PTR [rsi + VF_HIIR_ODD], xmm3
    vmovaps xmm1, [rip + hiir_c0] ; vfnmadd231ps xmm0, xmm1, xmm14
    vmovaps xmm2, xmm14 ; vfmadd231ps xmm2, xmm1, xmm0 ; vmovaps xmm14, xmm0
    vmovaps xmm1, [rip + hiir_c1] ; vfnmadd231ps xmm2, xmm1, xmm15
    vmovaps xmm0, xmm15 ; vfmadd231ps xmm0, xmm1, xmm2 ; vmovaps xmm15, xmm2
    vmovhlps xmm1, xmm0, xmm0 ; vaddps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [r14 + 1648] ; vmulps xmm0, xmm0, xmm1 /* 0.5 * norm */

    /* 11.5 Hz DF2T 1-pole DC blocker (R=0.9985) */
    vmovq xmm1, QWORD PTR [rsi + VF_DC_S] ; vaddps xmm2, xmm0, xmm1
    vbroadcastss xmm3, [rip + fc_dc_r] ; vfmsub213ps xmm3, xmm2, xmm0
    vmovq QWORD PTR [rsi + VF_DC_S], xmm3 ; vmovaps xmm0, xmm2

    /* 2-band stereo TPT body peaking EQ (non-Choir) */
    mov ecx, [rbx + PO_ENGINE] ; cmp ecx, 3 ; je .Lfnl_st
    shl ecx, 5 ; lea r8, [rip + eng_body_eq] ; add r8, rcx
    xor r9d, r9d
.Leq_b:
    mov eax, r9d ; shl eax, 4
    vmovq xmm1, QWORD PTR [rsi + VF_EQ_ST + rax]
    vmovq xmm2, QWORD PTR [rsi + VF_EQ_ST + rax + 8]
    vsubps xmm3, xmm0, xmm2
    vbroadcastss xmm4, [r8 + rax]     ; vmulps xmm5, xmm1, xmm4
    vbroadcastss xmm4, [r8 + rax + 4] ; vfmadd231ps xmm5, xmm3, xmm4 /* v1 */
    vmovaps xmm6, xmm2 ; vfmadd231ps xmm6, xmm1, xmm4
    vbroadcastss xmm4, [r8 + rax + 8] ; vfmadd231ps xmm6, xmm3, xmm4 /* v2 */
    vaddps xmm7, xmm5, xmm5 ; vsubps xmm1, xmm7, xmm1
    vaddps xmm7, xmm6, xmm6 ; vsubps xmm2, xmm7, xmm2
    vmovq QWORD PTR [rsi + VF_EQ_ST + rax], xmm1
    vmovq QWORD PTR [rsi + VF_EQ_ST + rax + 8], xmm2
    vbroadcastss xmm4, [r8 + rax + 12] ; vfmadd231ps xmm0, xmm5, xmm4
    inc r9d ; cmp r9d, 2 ; jb .Leq_b

.Lfnl_st:
    vmovss [r14 + VR_O1L + r13], xmm0 ; vextractps [r14 + VR_O1R + r13], xmm0, 1
    add r13d, 4 ; jmp .Lfnl_lp
.Lfnl_dn:
    vmovaps [rsi + VF_HIIR_UP], xmm12 ; vmovaps [rsi + VF_HIIR_UP + 16], xmm13
    vmovaps [rsi + VF_HIIR_DN], xmm14 ; vmovaps [rsi + VF_HIIR_DN + 16], xmm15

    /* Mix to mix_buf with ramped amp & constant-power pan; save V_LAST_LR */
    lea rbx, [rip + mix_buf] ; vmovss xmm10, [r14 + VR_AMP0] ; vmovss xmm11, [r14 + VR_ASTEP]
    vbroadcastss ymm4, [r15 + V_PAN_LR] ; vbroadcastss ymm5, [r15 + V_PAN_LR + 4]
    xor eax, eax ; lea ecx, [r12*4]
.Lmix_b:
    cmp eax, ecx ; jae .Lmix_dn
    vbroadcastss ymm12, xmm10 ; vbroadcastss ymm13, xmm11
    vfmadd231ps ymm12, ymm13, [rip + v_ramp07] ; vfmadd231ss xmm10, xmm11, [rbp + DC_8]
    vmulps ymm13, ymm12, [r14 + VR_O1L + rax] ; vmulps ymm13, ymm13, ymm4
    vmulps ymm0,  ymm12, [r14 + VR_O1R + rax] ; vmulps ymm0,  ymm0,  ymm5
    vaddps ymm1, ymm13, [rbx + rax]       ; vmovaps [rbx + rax], ymm1
    vaddps ymm1, ymm0,  [rbx + 384 + rax] ; vmovaps [rbx + 384 + rax], ymm1
    add eax, 32 ; jmp .Lmix_b
.Lmix_dn:
    /* Save final rendered [L, R] sample for click-free voice stealing */
    sub ecx, 4 ; js .Lrv_die
    vmovss xmm0, [r14 + VR_O1L + rcx] ; vmulss xmm0, xmm0, xmm10 ; vmulss xmm0, xmm0, [r15 + V_PAN_LR]
    vmovss xmm1, [r14 + VR_O1R + rcx] ; vmulss xmm1, xmm1, xmm10 ; vmulss xmm1, xmm1, [r15 + V_PAN_LR + 4]
    vmovss [r15 + V_LAST_LR], xmm0 ; vmovss [r15 + V_LAST_LR + 4], xmm1
.Lrv_die:
    cmp BYTE PTR [r15 + V_STAGE], 5 ; jne .Lrv_done
    mov BYTE PTR [r15 + V_ACTIVE], 0 ; mov DWORD PTR [r15 + V_ENV], 0
.Lrv_done:
    mov rsp, [r14 + VR_OLDRSP] ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.Lnext_rng:
    imul eax, [r15 + V_RNG], 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    shr eax, 8 ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv24] ; vsubss xmm0, xmm0, [rbp + DC_1] ; ret
.Lhsum8: vextractf128 xmm5, ymm4, 1 ; vaddps xmm4, xmm4, xmm5 ; vhaddps xmm4, xmm4, xmm4 ; vhaddps xmm4, xmm4, xmm4 ; ret

.Leng_mac:
    movzx edx, BYTE PTR [r14 + rax] ; vcvtsi2ss xmm0, xmm0, edx
    movzx edx, BYTE PTR [r14 + rax + 8] ; vcvtsi2ss xmm2, xmm2, edx
    vfmadd231ss xmm0, xmm2, xmm1 ; vmulss xmm0, xmm0, [rbp + DC_01] ; ret
.Lpr_f: movzx eax, BYTE PTR [r12 + rax] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I255] ; ret
.Ltc_tau_s: vmulss xmm0, xmm0, xmm0 ; vfmadd213ss xmm0, xmm2, xmm1 ; ret
.Lepm:
    vmovaps xmm6, xmm0 ; call dsp_exp2 ; vmovss [rdi], xmm0
    vxorps xmm0, xmm6, [rip + v_sign_mask] ; call dsp_exp2 ; vmovss [rdi + 4], xmm0 ; ret

/* ================================================================== */
/* Public DSP API                                                      */
/* ================================================================== */
.globl dsp_note_off
dsp_note_off:
    lea rcx, [rip + dsp_voices] ; mov r8d, 16
.Lno_lp:
    cmp BYTE PTR [rcx], 0 ; je .Lno_nx ; cmp BYTE PTR [rcx + 2], 0 ; je .Lno_nx
    test edi, edi ; jz .Lno_kl ; movzx eax, BYTE PTR [rcx + 3] ; cmp eax, edi ; jne .Lno_nx
.Lno_kl:
    mov BYTE PTR [rcx + 2], 0 ; mov BYTE PTR [rcx + 1], 4
    vmovss xmm0, [rcx + 12] ; vmaxss xmm0, xmm0, [rip + dsp_fc + DC_0001 + 128]
    vmovss [rcx + 208], xmm0 /* V_REL_ENV0 */
.Lno_nx: add rcx, V_SIZE ; dec r8d ; jnz .Lno_lp ; xor eax, eax ; ret

.globl dsp_note_on
dsp_note_on:
    push rbp ; push rbx ; push r13 ; push r14 ; push r15
    mov r14d, edx ; mov eax, esi ; xor ecx, ecx ; mov edx, 127 ; call io_clamp ; mov r13d, eax
    mov eax, r14d ; inc ecx ; call io_clamp ; mov r14d, eax
    lea rbx, [rip + p_base + PO_BIAS] ; lea rbp, [rip + dsp_fc + 128]
    lea r9, [rip + dsp_voices] ; mov r8, r9 ; mov r10d, 16 ; vmovss xmm1, [rbp + DC_18]
.Lon_sc:
    cmp BYTE PTR [r9], 0 ; je .Lon_pk
    vmovss xmm2, [r9 + 12] /* env */
    cmp BYTE PTR [r9 + 2], 0 ; je .Lon_s1 ; vaddss xmm2, xmm2, [rbp + DC_2] ; jmp .Lon_s2
.Lon_s1: vsubss xmm2, xmm2, [rbp + DC_1] /* prefer releasing voices */
.Lon_s2:
    cmp DWORD PTR [r9 + 4], 240 ; jae .Lon_s3 ; vaddss xmm2, xmm2, [rbp + DC_8] /* spare brand-new attacks */
.Lon_s3:
    vucomiss xmm2, xmm1 ; jae .Lon_nx ; vmovaps xmm1, xmm2 ; mov r8, r9
.Lon_nx: add r9, V_SIZE ; dec r10d ; jnz .Lon_sc ; jmp .Lon_go
.Lon_pk: mov r8, r9
.Lon_go:
    /* Click-free voice stealing: accumulate V_LAST_LR into dsp_steal_lr before zeroing */
    cmp BYTE PTR [r8], 0 ; je .Lon_clr
    vmovq xmm0, QWORD PTR [r8 + 232] ; vmovq xmm1, QWORD PTR [rip + dsp_steal_lr]
    vaddps xmm1, xmm1, xmm0 ; vmovq QWORD PTR [rip + dsp_steal_lr], xmm1
.Lon_clr:
    mov rdi, r8 ; lea r15, [r8 + V_BIAS] ; xor eax, eax ; mov ecx, V_SIZE / 8 ; rep stosq
    lea rsi, [r15 + 256 - V_BIAS]
    mov DWORD PTR [r15 + V_ACTIVE], 0x00010101 ; mov [r15 + V_NOTE], r13b
    mov DWORD PTR [rsi + VF_FIRST_BLK], 1
    mov eax, [rip + dsp_rng] ; imul eax, eax, 1664525 ; add eax, 1013904223 ; or eax, 1 ; mov [r15 + V_RNG], eax ; xor ecx, ecx
.Lon_rp:
    imul eax, eax, 1664525 ; add eax, 1013904223 ; mov edx, eax ; shr edx, 16 ; and edx, 255
    vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rbp + DC_I255]
    cmp ecx, 4 ; jae .Lon_r2 ; vmovss [r15 + V_PH1 + rcx*4], xmm0 ; jmp .Lon_rn
.Lon_r2: lea edx, [rcx - 4] ; vmovss [r15 + V_AUX + rdx*4], xmm0
.Lon_rn: inc ecx ; cmp ecx, 11 ; jb .Lon_rp ; mov [rip + dsp_rng], eax
    /* Deterministic per-voice LFO rate jitter [1-sp .. 1+sp] */
    imul eax, [r15 + V_RNG], 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    shr eax, 8 ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv24] ; vsubss xmm0, xmm0, [rbp + DC_1]
    mov ecx, [rbx + PO_ENGINE] ; lea rdx, [rip + eng_rmul_sp]
    vmulss xmm0, xmm0, [rdx + rcx*4] ; vaddss xmm0, xmm0, [rbp + DC_1] ; vmovss [r15 + V_LFO_RMUL], xmm0
    /* FM zero-phase start; Sub phase-locked 0.5*ph1 */
    cmp ecx, 2 ; jne .Lon_nfm
    mov QWORD PTR [r15 + V_PH1], 0 ; mov QWORD PTR [r15 + V_PH3], 0 ; jmp .Lon_pd
.Lon_nfm:
    vmovss xmm0, [r15 + V_PH1] ; vmulss xmm0, xmm0, [rbp + DC_HALF] ; vmovss [r15 + V_PH_SUB], xmm0
.Lon_pd:
    lea eax, [r14 + r14] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I255] ; vmovss [r15 + V_VEL], xmm0
    vmovaps xmm1, xmm0 ; vmulss xmm1, xmm1, [rip + fc_060] ; vaddss xmm1, xmm1, [rip + fc_040_f] ; vmulss xmm1, xmm1, xmm0
    vmovss [rsi + VF_VEL_AMP], xmm1
    vbroadcastss xmm1, [rbp + DC_1] ; vmovups [r15 + V_FENV], xmm1
    vmovss [r15 + V_PITCH_PREV], xmm1

    /* Wired PR_VEL_SENS -> V_VEL_OCT */
    vmovss xmm1, [rbx + PO_VEL_SENS] ; vucomiss xmm1, [rbp + DC_0] ; ja .Lon_vs
    lea rdx, [rip + eng_vel_def] ; vmovss xmm1, [rdx + rcx*4]
.Lon_vs:
    vmovss xmm2, [r15 + V_VEL] ; vsubss xmm2, xmm2, [rip + fc_062] ; vmulss xmm1, xmm1, xmm2 ; vmovss [r15 + V_VEL_OCT], xmm1

    /* Key-tracked exact r8 envelope factors */
    lea eax, [r13 - 60] ; vcvtsi2ss xmm0, xmm0, eax
    lea rdx, [rip + eng_kt_oct] ; vmulss xmm0, xmm0, [rdx + rcx*4] ; call dsp_exp2
    vmaxss xmm0, xmm0, [rip + fc_040_f] ; vminss xmm0, xmm0, [rip + fc_333_f] ; vmovaps xmm8, xmm0 /* inv_kt */
    /* RC vs smoothstep attack scaled by velocity */
    vmovss xmm1, [rip + fc_1_25] ; vmovss xmm2, [r15 + V_VEL] ; vfnmadd231ss xmm1, xmm2, [rbp + DC_HALF]
    vmulss xmm1, xmm1, [rbx + PO_ATT_TAU] ; vmaxss xmm1, xmm1, [rip + fc_002_f]
    vucomiss xmm1, [rip + fc_030_f] ; jae .Lon_ass
    mov DWORD PTR [r15 + V_ATT_MODE], 0
    vmovss xmm0, [rip + fc_u8_att] ; vdivss xmm0, xmm0, xmm1 ; call .Lexp_neg ; vmovss [r15 + V_ATT_R8], xmm0 ; jmp .Lon_ad
.Lon_ass:
    mov DWORD PTR [r15 + V_ATT_MODE], 1
    vmovss xmm0, [rip + fc_inv48000] ; vdivss xmm0, xmm0, xmm1 ; vmovss [r15 + V_ATT_R8], xmm0
.Lon_ad:
    vmovss xmm0, [rip + fc_u8_dec] ; vmulss xmm0, xmm0, xmm8 ; vdivss xmm0, xmm0, [rbx + PO_DEC_TAU] ; call .Lexp_neg ; vmovss [r15 + V_DEC_R8], xmm0
    vmovss xmm0, [rip + fc_u8_k5]  ; vmulss xmm0, xmm0, xmm8 ; vdivss xmm0, xmm0, [rbx + PO_REL_TAU] ; call .Lexp_neg ; vmovss [r15 + V_REL_R8], xmm0
    vmovss xmm0, [rip + fc_u8_k5]  ; vmulss xmm0, xmm0, xmm8 ; vdivss xmm0, xmm0, [rbx + PO_FENV_TAU] ; call .Lexp_neg ; vmovss [r15 + V_FENV_R8], xmm0
    vmovss xmm0, [rbx + PO_TRANS_R8] ; vmovss [rsi + VF_TRANS_R8], xmm0
    vmovss xmm0, [rbx + PO_PLUCK_TAU] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lon_npk
    vmovaps xmm1, xmm0 ; vmovss xmm0, [rip + fc_u8_k5] ; vmulss xmm0, xmm0, xmm8 ; vdivss xmm0, xmm0, xmm1 ; call .Lexp_neg
    vmovss [rsi + VF_PLK_R8], xmm0
.Lon_npk:

    /* Wired PR_PENV / acoustic scoop-drop */
    mov eax, [rbx + PO_PENV_BYTE] ; test eax, eax ; jz .Lon_pd0
    mov edx, eax ; shr edx, 4 ; vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rip + fc_inv12] ; vmovss [r15 + V_PENV_AMT], xmm0
    and eax, 15 ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_QTR] ; call dsp_exp2
    vmulss xmm0, xmm0, [rip + fc_0005_f] ; jmp .Lon_pt
.Lon_pd0:
    mov eax, [rbx + PO_TEXTURE] ; lea rdx, [rip + tex_penv_c]
    vmovss xmm0, [rdx + rax*4] ; vmulss xmm0, xmm0, [rip + fc_inv1200] ; vmovss [r15 + V_PENV_AMT], xmm0
    lea rdx, [rip + tex_penv_ms] ; vmovss xmm0, [rdx + rax*4] ; vmulss xmm0, xmm0, [rbp + DC_001]
.Lon_pt:
    vmovaps xmm1, xmm0 ; vmovss xmm0, [rip + fc_u8_k5] ; vdivss xmm0, xmm0, xmm1 ; call .Lexp_neg ; vmovss [r15 + V_PENV_R8], xmm0
    vmovss xmm0, [r15 + V_PENV_AMT] ; vmulss xmm0, xmm0, [r15 + V_VEL] ; call dsp_exp2 ; vmovss [r15 + V_PITCH_PREV], xmm0

    /* Exact f32 1/12 pitch tuning (<=0.00050c error M12..M108!) */
    lea eax, [r13 - 69] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv12] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_440] ; vmulss xmm0, xmm0, [rip + fc_inv48000]
    vmulss xmm1, xmm0, [rbx + PO_OSC1_RAT] ; vmovss [r15 + V_INC1], xmm1
    vmulss xmm1, xmm0, [rbx + PO_OSC2_RAT] ; vmovss [r15 + V_INC2], xmm1

    /* Piano/Harp stiffness inharmonicity B */
    mov eax, [rbx + PO_TEXTURE] ; test eax, eax ; jz .Lon_stb ; cmp eax, 7 ; jne .Lon_nst
.Lon_stb:
    lea eax, [r13 - 54] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv14] ; call dsp_exp2
    vmulss xmm0, xmm0, [rip + fc_00012] ; vmaxss xmm0, xmm0, [rip + fc_00008] ; vminss xmm0, xmm0, [rip + fc_0004]
    vmovss [r15 + V_STIFF_B], xmm0
.Lon_nst:

    /* Cutoff keytrack factor + snap V_G_PREV_LR (zero initial zipper!) */
    lea eax, [r13 - 60] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv12] ; vmulss xmm0, xmm0, [rbp + DC_030]
    call dsp_exp2 ; vmovss [r15 + V_KT_MUL], xmm0
    vmulss xmm0, xmm0, [rbx + PO_CUTOFF_HZ] ; vmovaps xmm9, xmm0
    vmovss xmm0, [r15 + V_VEL_OCT]
    mov eax, [rbx + PO_TEXTURE] ; test eax, eax ; jz .Lon_gf ; cmp eax, 7 ; je .Lon_gf ; cmp eax, 15 ; jne .Lon_gn
.Lon_gf: vaddss xmm0, xmm0, [rbx + PO_FENV_AMT]
.Lon_gn:
    vmaxss xmm0, xmm0, [rbp + DC_N4] ; vminss xmm0, xmm0, [rbp + DC_4]
    call dsp_exp2 ; vmulss xmm0, xmm0, xmm9
    vmaxss xmm0, xmm0, [rip + fc_25] ; vminss xmm0, xmm0, [rip + fc_20500]
    vmovaps xmm9, xmm0 ; vmulss xmm0, xmm0, [rip + fc_pi_96k] ; call dsp_tan_x
    vmaxss xmm0, xmm0, [rip + fc_gmin] ; vminss xmm0, xmm0, [rip + fc_gmax]
    vmovaps xmm1, xmm0
    cmp DWORD PTR [rbx + PO_ENGINE], 5 ; je .Lon_geq
    vucomiss xmm9, [rip + fc_250] ; jb .Lon_geq
    vmulss xmm1, xmm0, [rip + fc_gr_mul] ; vminss xmm1, xmm1, [rip + fc_gmax]
.Lon_geq:
    vmovss [r15 + V_G_PREV_LR], xmm0 ; vmovss [r15 + V_G_PREV_LR + 4], xmm1

    /* Constant-power pan (E5 SubBass locked exact mono center 1.0/1.0!) */
    cmp DWORD PTR [rbx + PO_ENGINE], 5 ; jne .Lon_pan
    vmovss xmm1, [rbp + DC_1] ; vmovss [r15 + V_PAN_LR], xmm1 ; vmovss [r15 + V_PAN_LR + 4], xmm1 ; jmp .Lon_td
.Lon_pan:
    lea eax, [r13 - 64] ; mov ecx, -32 ; mov edx, 32 ; call io_clamp
    vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I32] ; vmulss xmm0, xmm0, [rbx + PO_PAN_WIDTH]
    vmovss xmm1, [rbp + DC_1] ; vsubss xmm2, xmm1, xmm0 ; vaddss xmm1, xmm1, xmm0
    vmaxss xmm2, xmm2, [rbp + DC_0] ; vmaxss xmm1, xmm1, [rbp + DC_0]
    vsqrtss xmm2, xmm2, xmm2 ; vsqrtss xmm1, xmm1, xmm1
    vmovss [r15 + V_PAN_LR], xmm2 ; vmovss [r15 + V_PAN_LR + 4], xmm1
.Lon_td:
    mov DWORD PTR [rip + dsp_tail], 432000 ; pop r15 ; pop r14 ; pop r13 ; pop rbx ; pop rbp ; xor eax, eax ; ret

.globl dsp_is_active
dsp_is_active:
    lea rcx, [rip + dsp_voices] ; mov edx, 16
.Lia_lp: cmp BYTE PTR [rcx], 0 ; jne .Lia_y ; add rcx, V_SIZE ; dec edx ; jnz .Lia_lp
    cmp DWORD PTR [rip + dsp_tail], 0 ; jg .Lia_y ; xor eax, eax ; ret
.Lia_y: mov eax, 1 ; ret

.globl dsp_render_block
dsp_render_block:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 392
    mov r12, rdi ; mov r13d, esi ; test r13d, r13d ; jle .Lrb_z
    cmp QWORD PTR [rip + dsp_preset], 0 ; je .Lrb_sil
    mov DWORD PTR [rip + dsp_has_rend], 1 ; xor r14d, r14d
.Lrb_ch:
    mov r15d, r13d ; sub r15d, r14d ; cmp r15d, MIX_BUF_FRAMES ; jle .Lrb_c1 ; mov r15d, MIX_BUF_FRAMES
.Lrb_c1:
    lea ebp, [r15 + 7] ; and ebp, -8 /* mult of 8 matching fx.s! */

    /* Zero-zipper live macro slew (only runs while dirty) */
    cmp DWORD PTR [rip + dsp_mac_dirty], 0 ; je .Lrb_nm
    vmovss xmm1, [rip + fc_mac_s96] ; cmp ebp, 96 ; je .Lrb_ms
    mov eax, ebp ; shr eax, 3 ; vcvtsi2ss xmm1, xmm1, eax ; vmulss xmm1, xmm1, [rip + fc_mac_s8]
.Lrb_ms:
    lea rbx, [rip + dsp_mac_cur] ; lea rcx, [rip + dsp_mac_tgt] ; vxorps xmm3, xmm3, xmm3 ; xor eax, eax
.Lrb_ml:
    vmovss xmm0, [rbx + rax*4] ; vmovss xmm2, [rcx + rax*4] ; vsubss xmm2, xmm2, xmm0
    vfmadd231ss xmm0, xmm2, xmm1 ; vmovss [rbx + rax*4], xmm0
    vandps xmm2, xmm2, [rip + sc_abs] ; vmaxss xmm3, xmm3, xmm2
    inc eax ; cmp eax, 8 ; jb .Lrb_ml
    vucomiss xmm3, [rip + dsp_fc + DC_0001 + 128] ; ja .Lrb_ma
    vmovups ymm0, [rcx] ; vmovups [rbx], ymm0 ; mov DWORD PTR [rip + dsp_mac_dirty], 0
.Lrb_ma:
    mov rdi, [rip + dsp_preset] ; call dsp_apply_params
.Lrb_nm:

    lea rdi, [rip + mix_buf] ; xor eax, eax ; mov ecx, MIX_BUF_FRAMES * 2 ; rep stosd
    lea rbx, [rip + dsp_voices] ; xor eax, eax ; mov [rsp], eax ; mov DWORD PTR [rsp + 4], 16
    vxorps xmm0, xmm0, xmm0 ; vmovss [rsp + 384], xmm0 /* sum_env */
.Lrb_vl:
    cmp BYTE PTR [rbx], 0 ; je .Lrb_vn
    vmovss xmm0, [rbx + 12] ; vaddss xmm0, xmm0, [rsp + 384] ; vmovss [rsp + 384], xmm0
    mov DWORD PTR [rsp], 1 ; mov rdi, rbx ; mov esi, ebp ; call dsp_render_voice
    mov DWORD PTR [rip + dsp_tail], 432000
.Lrb_vn: add rbx, V_SIZE ; dec DWORD PTR [rsp + 4] ; jnz .Lrb_vl

    /* Click-free voice-steal exponential tail decay (tau=1.5 ms) */
    vmovq xmm0, QWORD PTR [rip + dsp_steal_lr]
    vandps xmm1, xmm0, [rip + v_abs_mask] ; vmovshdup xmm2, xmm1 ; vmaxss xmm1, xmm1, xmm2
    vucomiss xmm1, [rip + fc_steal_fl] ; jbe .Lrb_ns
    vbroadcastss xmm2, [rip + fc_steal_r1] ; lea rbx, [rip + mix_buf] ; xor eax, eax ; lea ecx, [ebp*4]
.Lrb_sl:
    cmp eax, ecx ; jae .Lrb_se
    vmulps xmm0, xmm0, xmm2
    vaddss xmm3, xmm0, [rbx + rax] ; vmovss [rbx + rax], xmm3
    vmovshdup xmm4, xmm0 ; vaddss xmm3, xmm4, [rbx + 384 + rax] ; vmovss [rbx + 384 + rax], xmm3
    add eax, 4 ; jmp .Lrb_sl
.Lrb_se:
    vmovq QWORD PTR [rip + dsp_steal_lr], xmm0 ; jmp .Lrb_pg
.Lrb_ns:
    mov QWORD PTR [rip + dsp_steal_lr], 0
.Lrb_pg:
    /* Click-free polyphony gain slew: tgt = min(1.0, rsqrt(max(1.0, 0.55*sum_env))) */
    vmovss xmm0, [rsp + 384] ; vmulss xmm0, xmm0, [rip + fc_055] ; vmaxss xmm0, xmm0, [rip + dsp_fc + DC_1 + 128]
    vrsqrtss xmm1, xmm1, xmm0 ; vmovss xmm2, [rip + dsp_fc + DC_1 + 128]
    vmulss xmm3, xmm0, xmm1 ; vfnmadd213ss xmm3, xmm1, xmm2 ; vmulss xmm3, xmm3, [rip + dsp_fc + DC_HALF + 128]
    vfmadd213ss xmm3, xmm1, xmm1 ; vminss xmm1, xmm3, xmm2 /* exact tgt_g */
    vmovss xmm0, [rip + dsp_poly_g] ; vsubss xmm2, xmm1, xmm0
    vmovss xmm3, [rip + fc_poly_a96]
    cmp ebp, 96 ; je .Lrb_pa
    vcvtsi2ss xmm4, xmm4, ebp ; vmulss xmm3, xmm3, xmm4 ; vmulss xmm3, xmm3, [rip + dsp_fc + DC_I32 + 128] ; vmulss xmm3, xmm3, [rip + dsp_fc + DC_1_3 + 128]
.Lrb_pa:
    vmulss xmm2, xmm2, xmm3
    vaddss xmm4, xmm0, xmm2 ; vmovss [rip + dsp_poly_g], xmm4
    /* Ramp across ebp samples if != 1.0 */
    vmovss xmm5, [rip + dsp_fc + DC_1 + 128] ; vsubss xmm6, xmm0, xmm5 ; vandps xmm6, xmm6, [rip + sc_abs]
    vsubss xmm7, xmm4, xmm5 ; vandps xmm7, xmm7, [rip + sc_abs] ; vmaxss xmm6, xmm6, xmm7
    vucomiss xmm6, [rip + dsp_fc + DC_0001 + 128] ; jbe .Lrb_fxp
    vcvtsi2ss xmm7, xmm7, ebp ; vdivss xmm2, xmm2, xmm7 ; lea rbx, [rip + mix_buf] ; xor eax, eax ; lea ecx, [ebp*4]
.Lrb_gl:
    cmp eax, ecx ; jae .Lrb_fxp
    vbroadcastss ymm1, xmm0 ; vbroadcastss ymm3, xmm2 ; vfmadd231ps ymm1, ymm3, [rip + v_ramp07]
    vmulps ymm4, ymm1, [rbx + rax] ; vmovaps [rbx + rax], ymm4
    vmulps ymm4, ymm1, [rbx + 384 + rax] ; vmovaps [rbx + 384 + rax], ymm4
    vfmadd231ss xmm0, xmm2, [rip + dsp_fc + DC_8 + 128] ; add eax, 32 ; jmp .Lrb_gl
.Lrb_fxp:
    mov rdi, r12 ; cmp r15d, ebp ; je .Lrb_fx ; lea rdi, [rsp + 8]
.Lrb_fx:
    mov esi, ebp ; call dsp_render_fx
    cmp r15d, ebp ; je .Lrb_nx
    mov rdi, r12 ; lea rsi, [rsp + 8] ; mov ecx, r15d ; rep movsd
.Lrb_nx:
    mov eax, r15d ; shl rax, 2 ; add r12, rax ; add r14d, r15d ; cmp r14d, r13d ; jb .Lrb_ch
    cmp DWORD PTR [rsp], 0 ; jne .Lrb_ok
    mov eax, [rip + dsp_tail] ; sub eax, r13d ; xor ecx, ecx ; test eax, eax ; cmovs eax, ecx ; mov [rip + dsp_tail], eax
.Lrb_ok: vzeroupper ; mov eax, r13d ; jmp .Lrb_rt
.Lrb_sil: mov rdi, r12 ; xor eax, eax ; mov ecx, r13d ; rep stosd ; mov eax, r13d ; jmp .Lrb_rt
.Lrb_z: xor eax, eax
.Lrb_rt: add rsp, 392 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.globl dsp_init
dsp_init:
    push rbx ; push r12 ; sub rsp, 8
    mov rbx, rdi ; stmxcsr [rsp] ; or DWORD PTR [rsp], 0x8040 ; ldmxcsr [rsp]
    /* Copy exact f32 tables into dsp_vfc, unpack dsp_fc[40] from f16 */
    vmovups ymm0, [rip + tbl_ss_det] ; vmovaps [rip + v_ss_det], ymm0
    vmovups ymm0, [rip + tbl_ss_gl]  ; vmovaps [rip + v_ss_gl], ymm0
    vmovups ymm0, [rip + tbl_fm_rat] ; vmovaps [rip + fm_ratios], ymm0
    vmovups ymm0, [rip + tbl_eng_tr] ; vmovaps [rip + engine_trim], ymm0
    lea rsi, [rip + dsp_f16] ; lea rdi, [rip + dsp_fc] ; mov ecx, 5 ; call dsp_f16_unpack
    vmovaps ymm0, [rip + v_ss_gl] ; vmovaps [rip + v_ss_gr], ymm0
    lea r8, [rip + v_ss_gr + 4] ; mov ecx, 3
.Li_sg: mov eax, [r8] ; xchg eax, [r8 + 4] ; mov [r8], eax ; add r8, 8 ; loop .Li_sg
    lea rsi, [rip + sc_abs] ; lea rdi, [rip + v_abs_mask] ; mov ecx, 4 ; call .Li_bc
    lea rsi, [rip + dsp_fc] ; mov ecx, 3 ; call .Li_bc
    lea r8, [rip + v_ramp07] ; lea r9, [rip + v_lcg_s] ; mov eax, 0x13579BDF ; xor ecx, ecx
.Li_v: vcvtsi2ss xmm0, xmm0, ecx ; vmovss [r8 + rcx*4], xmm0
    mov [r9 + rcx*4], eax ; add eax, 0x11111112 ; inc ecx ; cmp ecx, 8 ; jb .Li_v
    mov rsi, rbx ; lea r12, [rip + dsp_cur_preset] ; mov rdi, r12 ; mov ecx, PRESET_SIZE ; rep movsb
    mov [rip + dsp_preset], r12
    lea rdi, [rip + dsp_voices] ; xor eax, eax ; mov ecx, (16 * V_SIZE) / 8 ; rep stosq
    mov QWORD PTR [rip + dsp_steal_lr], 0
    mov QWORD PTR [rip + dsp_macro_offs], 0
    lea rdi, [rip + dsp_mac_tgt] ; mov ecx, 16 ; rep stosd
    mov DWORD PTR [rip + dsp_mac_dirty], 0
    mov DWORD PTR [rip + dsp_has_rend], 0
    mov eax, [rip + dsp_fc + DC_1 + 128] ; mov [rip + dsp_poly_g], eax
    mov DWORD PTR [rip + dsp_tail], 0
    movzx eax, WORD PTR [r12 + PR_NAME_ID] ; imul eax, eax, 2654435761 ; add eax, 0x1234567 ; or eax, 1 ; mov [rip + dsp_rng], eax
    mov rdi, r12 ; call dsp_apply_params ; mov rdi, r12 ; call dsp_fx_init
    vzeroupper ; add rsp, 8 ; pop r12 ; pop rbx ; xor eax, eax ; ret
.globl dsp_f16_unpack
dsp_f16_unpack: vcvtph2ps ymm0, XMMWORD PTR [rsi] ; vmovaps [rdi], ymm0 ; add rsi, 16 ; add rdi, 32 ; dec ecx ; jnz dsp_f16_unpack ; ret
.Li_bc: vbroadcastss ymm0, [rsi] ; vmovaps [rdi], ymm0 ; add rsi, 4 ; add rdi, 32 ; dec ecx ; jnz .Li_bc ; ret

.globl dsp_set_macros
dsp_set_macros:
    push r12 ; push rbp ; xor eax, eax ; test rdi, rdi ; jz .Lsm_s ; mov rax, [rdi]
.Lsm_s:
    mov [rip + dsp_macro_offs], rax
    lea rbp, [rip + dsp_fc + 128] ; vmovss xmm1, [rbp + DC_01]
    lea rcx, [rip + dsp_macro_offs] ; lea rdx, [rip + dsp_mac_tgt] ; xor eax, eax
.Lsm_t:
    movsx r8d, BYTE PTR [rcx + rax] ; vcvtsi2ss xmm0, xmm0, r8d ; vmulss xmm0, xmm0, xmm1
    vmovss [rdx + rax*4], xmm0 ; inc eax ; cmp eax, 8 ; jb .Lsm_t
    lea rdi, [rip + dsp_macro_offs] ; call dsp_fx_set_macros
    cmp DWORD PTR [rip + dsp_has_rend], 0 ; jne .Lsm_live
    vmovups ymm0, [rip + dsp_mac_tgt] ; vmovups [rip + dsp_mac_cur], ymm0
    mov DWORD PTR [rip + dsp_mac_dirty], 0
    mov r12, [rip + dsp_preset] ; test r12, r12 ; jz .Lsm_r
    mov rdi, r12 ; call dsp_apply_params ; mov rdi, r12 ; call dsp_fx_update_live ; jmp .Lsm_r
.Lsm_live:
    mov DWORD PTR [rip + dsp_mac_dirty], 1
    mov r12, [rip + dsp_preset] ; test r12, r12 ; jz .Lsm_r
    mov rdi, r12 ; call dsp_fx_update_live
.Lsm_r: vzeroupper ; pop rbp ; pop r12 ; xor eax, eax ; ret

dsp_apply_params:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; sub rsp, 96
    mov r12, rdi ; lea rbx, [rip + p_base + PO_BIAS] ; lea rbp, [rip + dsp_fc + 128]
    lea r8, [rip + pr_hdr_tbl] ; xor ecx, ecx
.La_hd:
    movzx eax, BYTE PTR [r8 + rcx*2] ; movzx eax, BYTE PTR [r12 + rax]
    movzx edx, BYTE PTR [r8 + rcx*2 + 1] ; and eax, edx ; mov [rbx + PO_ENGINE + rcx*4], eax
    inc ecx ; cmp ecx, 5 ; jb .La_hd
    mov r13d, [rbx + PO_ENGINE]
    movzx eax, BYTE PTR [r12 + PR_FTYPE] ; cmp eax, 4 ; jbe .La_ft ; mov eax, 1
.La_ft: mov [rbx + PO_FTYPE], eax
    movzx eax, BYTE PTR [r12 + PR_LFO_SHAPE] ; cmp eax, 4 ; jbe .La_ls ; xor eax, eax
.La_ls: mov [rbx + PO_LFO_SHAPE], eax

    mov rdi, r12 ; lea rsi, [rip + dsp_par_tbl] ; lea rdx, [rsp + 32]
    lea rcx, [rip + dsp_mac_cur] ; call .Lpe_eval_f

    mov eax, [rsp + 32] ; cmp r13d, 5 ; jne .La_pw ; xor eax, eax
.La_pw: mov [rbx + PO_PAN_WIDTH], eax

    /* Wired PR_GLIDE, PR_VEL_SENS, PR_PENV */
    mov eax, PR_GLIDE ; call .Lpr_f ; vmovss xmm1, [rip + fc_1_5] ; vfmadd213ss xmm0, xmm1, [rbp + DC_HALF]
    vmovss [rbx + PO_GLIDE_SC], xmm0
    mov eax, PR_VEL_SENS ; call .Lpr_f ; vmulss xmm0, xmm0, [rip + fc_1_8] ; vmovss [rbx + PO_VEL_SENS], xmm0
    movzx eax, BYTE PTR [r12 + PR_PENV] ; mov [rbx + PO_PENV_BYTE], eax

    mov eax, PR_MIX ; call .Lpr_f ; vmovaps xmm7, xmm0
    lea r14, [rip + eng_tbl] ; add r14, r13
    movzx eax, BYTE PTR [r14]      ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_01] ; vmovss [rbx + PO_OSC1_G], xmm0
    mov eax, 8  ; vmovaps xmm1, xmm7     ; call .Leng_mac ; vmovss [rbx + PO_OSC2_G], xmm0
    movzx eax, BYTE PTR [r14 + 24] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_005] ; vmovss [rbx + PO_TRANS_G], xmm0
    mov eax, 40 ; vmovss xmm1, [rsp + 36] ; call .Leng_mac ; vminss xmm0, xmm0, [rbp + DC_080] ; vmovss [rbx + PO_SUB_G], xmm0
    mov eax, 56 ; vmovss xmm1, [rsp + 40] ; call .Leng_mac ; vmovss [rbx + PO_NOISE_G], xmm0

    /* Pitch-centered detune (E1/E3/E4/E5/E6 & supersaw stay at 0.00c concert pitch!) */
    vmovss xmm0, [rsp + 44] ; vmulss xmm0, xmm0, [rbp + DC_D1]
    vaddss xmm1, xmm0, xmm0 ; vmovss [rbx + PO_DET], xmm1
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; je .La_dc
    cmp r13d, 1 ; je .La_dc ; cmp r13d, 3 ; je .La_dc ; cmp r13d, 4 ; je .La_dc
    cmp r13d, 5 ; je .La_dc ; cmp r13d, 6 ; je .La_dc
    vxorps xmm0, xmm0, [rip + v_sign_mask] ; lea rdi, [rbx + PO_OSC1_RAT] ; call .Lepm ; jmp .La_dd
.La_dc:
    vmovss xmm1, [rbp + DC_1] ; vmovss [rbx + PO_OSC1_RAT], xmm1
    vmovss xmm0, [rbx + PO_DET] ; vmulss xmm0, xmm0, [rip + fc_010_f] ; call dsp_exp2 ; vmovss [rbx + PO_OSC2_RAT], xmm0
.La_dd:
    vmovss xmm0, [rbx + PO_DET] ; vmovss xmm1, [rbp + DC_070] ; vmovss xmm3, [rbp + DC_040]
    cmp r13d, 4 ; jne .La_nc4 ; vmovss xmm1, [rbp + DC_030] ; vmovaps xmm3, xmm1
.La_nc4:
    vmulss xmm0, xmm0, xmm1 ; lea rdi, [rbx + PO_COMPL_RAT] ; call .Lepm
    vmovss [rbx + PO_COMP_SIDE], xmm3

    /* Cutoff Hz curve */
    mov eax, PR_CUTOFF ; call .Lpr_f ; vmovss xmm1, [rbp + DC_864] ; vaddss xmm1, xmm1, [rbp + DC_070] ; vmulss xmm0, xmm0, xmm1
    vmovss xmm1, [rip + dsp_mac_cur] ; vfnmadd231ss xmm0, xmm1, [rbp + DC_2]
    vmovss xmm1, [rip + dsp_mac_cur + 4] ; vfmadd231ss xmm0, xmm1, [rbp + DC_080] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_30] ; movzx eax, BYTE PTR [r14 + 32] ; vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rbp + DC_05]
    vmaxss xmm0, xmm0, [rip + fc_25] ; vminss xmm0, xmm0, [rip + fc_20500] ; vmovss [rbx + PO_CUTOFF_HZ], xmm0

    /* Resonance: LP24 4-pole ladder vs SVF Q<=7.1 (#35) */
    vmovss xmm0, [rsp + 52]
    cmp DWORD PTR [rbx + PO_FTYPE], 0 ; jne .La_rsvf
    vmulss xmm1, xmm0, [rip + fc_lad_k2] ; vaddss xmm1, xmm1, [rip + fc_lad_k1]
    vmulss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rip + fc_lad_kmax] ; jmp .La_rst
.La_rsvf:
    vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, [rip + fc_svf_q1] ; vaddss xmm0, xmm0, [rip + fc_svf_q0]
    vmovss xmm1, [rbp + DC_1] ; vdivss xmm0, xmm1, xmm0
    vmovss xmm1, [rip + fc_010_f] ; cmp DWORD PTR [rbx + PO_FTYPE], 1 ; je .La_rmin ; vmovss xmm1, [rip + fc_014]
.La_rmin: vmaxss xmm0, xmm0, xmm1
.La_rst: vmovss [rbx + PO_RES_K], xmm0

    /* Drive + proportional tube bias + exact safe norm */
    vmovss xmm0, [rsp + 56] ; vmovss [rbx + PO_DRV_G], xmm0
    vmovaps xmm5, xmm0 ; vmulss xmm0, xmm0, [rip + fc_008] ; vminss xmm0, xmm0, [rip + fc_018]
    vmovss [rbx + PO_DRV_BIAS], xmm0 ; call .Ltanh_p54_x2 ; vmovss [rbx + PO_DRV_TB], xmm0
    vmovaps xmm0, xmm5 ; call dsp_drv_norm ; vmovss [rbx + PO_DRV_NORM], xmm0

    /* Base envelope taus (seconds; DC_45 fixed -> 4.5, DC_120 fixed -> 0.12!) */
    vmovss xmm0, [rsp + 60] ; vmovss xmm1, [rip + fc_002_f] ; vmovss xmm2, [rbp + DC_8] ; call .Ltc_tau_s ; vmovss [rbx + PO_ATT_TAU], xmm0
    mov eax, PR_DECAY ; call .Lpr_f ; vmovaps xmm8, xmm0
    vmovss xmm1, [rbp + DC_01] ; vmovss xmm2, [rbp + DC_6] ; call .Ltc_tau_s ; vmovss [rbx + PO_DEC_TAU], xmm0
    mov eax, PR_SUSTAIN ; call .Lpr_f ; vmovss [rbx + PO_SUSTAIN], xmm0
    vmovss xmm0, [rsp + 64] ; vmovss xmm1, [rip + fc_020_f] ; vmovss xmm2, [rbp + DC_10] ; call .Ltc_tau_s ; vmovss [rbx + PO_REL_TAU], xmm0

    vmovss xmm0, [rsp + 68] ; vmulss xmm0, xmm0, [rbp + DC_864] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_05] ; vmulss xmm0, xmm0, [rip + fc_inv48000] ; vmovss [rbx + PO_LFO_INC], xmm0
    vmovss xmm0, [rbp + DC_250] ; vmovss xmm1, [rsp + 68] ; vfmadd231ss xmm0, xmm1, [rbp + DC_4]
    vmulss xmm0, xmm0, [rip + fc_inv48000] ; vmovss [rbx + PO_ARP_INC], xmm0
    vmovss xmm0, [rsp + 72]
    vmulss xmm1, xmm0, [rbp + DC_120] ; vmovss [rbx + PO_LFO_FLT], xmm1
    vmulss xmm1, xmm1, [rbp + DC_01]  ; vmovss [rbx + PO_VIB], xmm1

    lea rcx, [rip + engine_trim] ; mov eax, [rcx + r13*4] ; mov [rbx + PO_VOICE_G], eax
    /* Transient r8 (tex=8 Flute override 50 ms breath chiff!) */
    lea rcx, [rip + eng_tr_r8] ; mov eax, [rcx + r13*4]
    cmp DWORD PTR [rbx + PO_TEXTURE], 8 ; jne .La_tr8 ; mov eax, 0x3F7F25E9
.La_tr8: mov [rbx + PO_TRANS_R8], eax

    vxorps xmm0, xmm0, xmm0 ; cmp r13d, 4 ; je .La_plk ; cmp r13d, 2 ; jne .La_ps
.La_plk:
    vmulss xmm1, xmm8, xmm8 ; vmovss xmm0, [rbp + DC_01] ; vfmadd231ss xmm0, xmm1, [rbp + DC_6]
    vmulss xmm0, xmm0, [rbp + DC_250] ; vmaxss xmm0, xmm0, [rip + fc_120_f] ; vminss xmm0, xmm0, [rbp + DC_8]
.La_ps: vmovss [rbx + PO_PLUCK_TAU], xmm0

    vmovss xmm0, [rsp + 80] ; vmulss xmm0, xmm0, [rbp + DC_3] ; vmovss [rbx + PO_FENV_AMT], xmm0
    vmovss xmm0, [rsp + 76] ; vmovss xmm1, [rip + fc_012_f] ; vmovss xmm2, [rbp + DC_250] ; call .Ltc_tau_s ; vmovss [rbx + PO_FENV_TAU], xmm0

    mov DWORD PTR [rbx + PO_FM_IDX], 0
    cmp r13d, 2 ; jne .Le_dn
    vmovss xmm0, [rbp + DC_012] ; vmovss xmm1, [rbp + DC_1] ; vaddss xmm1, xmm1, [rbp + DC_012]
    vfmadd231ss xmm0, xmm1, xmm7
    cmp DWORD PTR [rbx + PO_TEXTURE], 2 ; jne .Lfm_ng ; vmulss xmm0, xmm0, [rip + fc_072] /* glassy sparkle! */
.Lfm_ng: vmovss [rbx + PO_FM_IDX], xmm0
    mov eax, [rbx + PO_WAVE2] ; lea rcx, [rip + fm_ratios] ; mov eax, [rcx + rax*4] ; mov [rbx + PO_OSC2_RAT], eax
    mov eax, [rbp + DC_1] ; mov [rbx + PO_OSC1_RAT], eax
.Le_dn:
    xor ecx, ecx
.La_ss:
    lea r8, [rip + v_ss_det] ; vmovss xmm0, [r8 + rcx*4] ; vmulss xmm0, xmm0, [rbx + PO_DET]
    call dsp_exp2 ; lea r8, [rip + p_ss_ratios] ; vmovss [r8 + rcx*4], xmm0 ; inc ecx ; cmp ecx, 8 ; jb .La_ss

    /* Overtones: E6 organ (16'+2+3+4; softer on T14 Drone), T15 HybridHit [2.756,5.404,1.4142], T4/T13 warm H2/H3, T0/T8 */
    mov QWORD PTR [rbx + PO_OV_CNT], 0 ; mov edx, [rbx + PO_TEXTURE]
    cmp r13d, 6 ; jne .Lov_f
    cmp edx, 14 ; je .Lov_drn
    movzx eax, BYTE PTR [r12 + PR_CUTOFF] ; movzx ecx, BYTE PTR [r12 + PR_DRIVE] ; add eax, ecx ; shr eax, 1
    vcvtsi2ss xmm2, xmm2, eax ; vmulss xmm2, xmm2, [rbp + DC_I255] ; lea r8, [rip + draw_tbl] ; xor ecx, ecx
.Ldr_l: movzx eax, BYTE PTR [r8 + rcx*2] ; vcvtsi2ss xmm0, xmm0, eax ; movzx eax, BYTE PTR [r8 + rcx*2 + 1] ; vcvtsi2ss xmm1, xmm1, eax
    vfmadd231ss xmm0, xmm1, xmm2 ; vmulss xmm0, xmm0, [rbp + DC_005] ; vmovss [rbx + PO_OV_G + rcx*4], xmm0
    inc ecx ; cmp ecx, 4 ; jb .Ldr_l
    mov eax, [rbp + DC_HALF] ; mov [rbx + PO_OV_RAT], eax ; mov eax, [rbp + DC_2] ; mov [rbx + PO_OV_RAT + 4], eax
    mov eax, [rbp + DC_3] ; mov [rbx + PO_OV_RAT + 8], eax ; mov eax, [rbp + DC_4] ; mov [rbx + PO_OV_RAT + 12], eax
    mov DWORD PTR [rbx + PO_OV_CNT], 4 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 1 ; jmp .Lov_sd
.Lov_drn:
    mov eax, [rbp + DC_HALF] ; mov [rbx + PO_OV_RAT], eax ; mov eax, [rip + fm_ratios + 4] ; mov [rbx + PO_OV_RAT + 4], eax
    mov eax, [rbp + DC_2] ; mov [rbx + PO_OV_RAT + 8], eax
    mov eax, [rip + fc_016] ; mov [rbx + PO_OV_G], eax ; mov eax, [rip + fc_010_f] ; mov [rbx + PO_OV_G + 4], eax
    mov eax, [rip + fc_006_f] ; mov [rbx + PO_OV_G + 8], eax
    mov DWORD PTR [rbx + PO_OV_CNT], 3 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 1 ; jmp .Lov_sd
.Lov_f:
    cmp edx, 15 ; jne .Lov_sub
    vmovups xmm0, [rip + fc_hit_rat] ; vmovups [rbx + PO_OV_RAT], xmm0
    vmovups xmm0, [rip + fc_hit_g]   ; vmovups [rbx + PO_OV_G], xmm0
    mov DWORD PTR [rbx + PO_OV_CNT], 3 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 4 ; jmp .Lov_sd
.Lov_sub:
    cmp edx, 4 ; je .Lov_sw ; cmp edx, 13 ; jne .Lov_t0
.Lov_sw:
    mov rax, [rbp + DC_2] ; mov [rbx + PO_OV_RAT], rax
    mov eax, [rip + fc_014] ; mov [rbx + PO_OV_G], eax ; mov eax, [rip + fc_e5_t1] ; mov [rbx + PO_OV_G + 4], eax
    mov DWORD PTR [rbx + PO_OV_CNT], 2 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 1 ; jmp .Lov_sd
.Lov_t0:
    mov rax, [rbp + DC_2] ; mov [rbx + PO_OV_RAT], rax
    test edx, edx ; jnz .Lov_t7
    mov DWORD PTR [rbx + PO_OV_CNT], 2 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 2
    mov eax, [rbp + DC_012] ; mov [rbx + PO_OV_G], eax ; mov eax, [rbp + DC_005] ; mov [rbx + PO_OV_G + 4], eax ; jmp .Lov_sd
.Lov_t7:
    cmp edx, 7 ; jne .Lov_fl
    mov DWORD PTR [rbx + PO_OV_CNT], 2 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 2
    mov eax, [rip + fc_010_f] ; mov [rbx + PO_OV_G], eax ; mov eax, [rip + fc_e5_t1] ; mov [rbx + PO_OV_G + 4], eax ; jmp .Lov_sd
.Lov_fl:
    cmp edx, 8 ; jne .Lov_sd
    mov DWORD PTR [rbx + PO_OV_CNT], 1 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 4
    mov eax, [rbp + DC_QTR] ; mov [rbx + PO_OV_G], eax
.Lov_sd:
    add rsp, 96 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.section .note.GNU-stack,"",@progbits
