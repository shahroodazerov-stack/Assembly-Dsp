/*
 * CELLULOID 86 v4 — Hyperreal Physical-Modeling AVX2 + FMA Synthesizer Engine (Chunk 0).
 * Pure GNU x86-64 Intel-syntax assembly — AVX2 + FMA + F16C ONLY (ZERO EVEX / AVX-512),
 * zero libc, 100% deterministic, L1-resident state, V_SIZE = 512 B zero-overlap contract.
 *
 * Wave 2B Unified Integration:
 *  - Core Acoustic Physical Models (phys1: tex 0, 1, 5, 6, 7):
 *    * Felt Piano (T0) & Concert Harp (T7): 56-partial stereo stiff-wire Fletcher
 *      dispersion, Weinreich 2-stage unison, velocity-NL felt hammer / pluck-point comb,
 *      coupled keybed & click-free wool key-off damper thump, 3x release damping, 3-mode body EQ
 *    * Bowed Orchestral Strings (T1): 5-desk Concertmaster-anchored Hybrid Helmholtz
 *      (PolyBLAMP4 + Chebyshev Additive), 6 kHz quadrature vibrato, Guettler bow-catch +
 *      cyclostationary stereo rosin, symphonic seating pan, 8-lane AVX2 4-mode wooden body
 *    * Orchestral Brass Swell (T5): 3-horn Fay-Poisson Burgers shock-wave (+ w2==7 reedy),
 *      swell-coupled filter, 800-3400 Hz lip-puff, 3-stage Bell Flare & Bore Formants
 *    * Cathedral Choir (T6): 4-singer quadrature Dynamic-OQ LF-Rosenberg + 2-corner BLAMP4,
 *      5-24 Hz jitter/shimmer, glottal-synced breath, 5-formant vocal tract @ 48 kHz ramp
 *  - Physical Synthesis Models (phys2: tex 2, 3, 4, 8, 9, 10, 11, 12, 13, 14, 15):
 *    * Glass & Bronze/Celesta FM Bells (T2/T3): 8 profiles x 6 radially-split beating modes,
 *      48 kHz Carson-capped stereo FM shimmer, resonant mallet TPT-BP
 *    * Breathy Concert Flute (T8): Chebyshev H1..H4 jet bore, diaphragm AM/pitch vibrato,
 *      overblown H2 chiff, 2-mode SSE TPT-SVF embouchure resonators
 *    * Cathedral Pipe Organ (T9): 8' Principal + 5 micro-detuned ranks + bellows + wind puff
 *    * Evolving Drone (T14, incl. p30 W1==5): 6-partial C-inf choir + sweeping stereo formant
 *    * Sub Pulse / Warm Bass (T4/T13): constructive mono core + punch drop + H2-H4 warmth
 *    * JP-8000 Supersaw (T10/W1==5): 7-strand drift + 145 Hz Side HPF + >M86 sub taper
 *    * Arp Pulse (T12): 6 kHz 3.5 ms C2 smootherstep + 8-step accent + muted-pluck resonance
 *    * Noise Foley (T11): 4-layer foley + post-filter 85 Hz mono sub-thunder
 *    * Hybrid Hit (T15): Brass Slam + 5-mode metallic anvil + Taiko 140->42 Hz + crack/dust
 *  - Nonlinear Filter, ADAA1 & Zero-Zipper Modulation (filtenv):
 *    * Transistor-style (sat(in) - sat(out)) 4-pole ZDF ladder (alpha=0.90 bass comp) & soft-damped
 *      Oberheim-SEM Cytomic TPT SVF @ 2x HIIR-4c OS (fixed dsp_tan_x 45.0f Pade denom!)
 *    * 8-wide AVX2 cancellation-free ADAA1 waveshaper (static + 96 kHz live Grit slew, 0 DC)
 *    * 6 kHz/48 kHz zero-zipper envelopes, quadratic dsp_phase_ramp8_q, 16-tex release damper,
 *      -96 dBFS tail, chord micro-onset stagger, quadrature phase init, analog tolerances
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ================================================================== */
/* Master Voice Struct Contract (V_SIZE = 512, V_BIAS = 128, VF=384)  */
/* ================================================================== */
.equ V_SIZE,        512
.equ V_BIAS,        128
.equ VF_BIAS,       384
.equ P2_VF_BIAS,    384

/* 0..255 via r15 = voice + 128 (disp8 [-128..+127]) */
.equ V_ACTIVE,      0   - V_BIAS
.equ V_STAGE,       1   - V_BIAS
.equ V_GATE,        2   - V_BIAS
.equ V_NOTE,        3   - V_BIAS
.equ V_AGE,         4   - V_BIAS
.equ LEG_AGE,       12000              /* a legato note starts as if 0.25 s old */
.equ V_VEL,         8   - V_BIAS
.equ V_ENV,         12  - V_BIAS
.equ V_INC1,        16  - V_BIAS
.equ V_INC2,        20  - V_BIAS
.equ V_PH1,         24  - V_BIAS
.equ V_PH2,         28  - V_BIAS
.equ V_PH_SUB,      32  - V_BIAS
.equ V_PH3,         36  - V_BIAS
.equ V_PH4,         40  - V_BIAS
.equ V_LFO_PH,      44  - V_BIAS
.equ V_FENV,        48  - V_BIAS
.equ V_PENV_D,      52  - V_BIAS
.equ V_TENV,        56  - V_BIAS
.equ V_PLUCK,       60  - V_BIAS
.equ V_SVF1,        64  - V_BIAS
.equ V_SVF2,        80  - V_BIAS
.equ V_KT_MUL,      96  - V_BIAS
.equ V_ATT_R8,      100 - V_BIAS
.equ V_PAN_LR,      104 - V_BIAS
.equ V_VEL_OCT,     112 - V_BIAS
.equ V_ATT_MODE,    116 - V_BIAS
.equ V_RNG,         120 - V_BIAS
.equ V_DRIFT_VAL,   124 - V_BIAS
.equ V_AUX,         128 - V_BIAS
.equ V_BODY,        160 - V_BIAS
.equ V_NZ_S,        176 - V_BIAS
.equ V_STIFF_B,     188 - V_BIAS
.equ V_ATT_U,       192 - V_BIAS
.equ V_LFO_RMUL,    196 - V_BIAS
.equ V_DRIFT1,      200 - V_BIAS
.equ V_DRIFT2,      204 - V_BIAS
.equ V_REL_ENV0,    208 - V_BIAS
.equ V_DEC_R8,      212 - V_BIAS
.equ V_REL_R8,      216 - V_BIAS
.equ V_FENV_R8,     220 - V_BIAS
.equ V_PENV_R8,     224 - V_BIAS
.equ V_PENV_AMT,    228 - V_BIAS
.equ V_LAST_LR,     232 - V_BIAS
.equ V_G_PREV_LR,   240 - V_BIAS
.equ V_PITCH_PREV,  248 - V_BIAS
.equ V_ARP_PH,      252 - V_BIAS

/* 256..511 via base = voice + 384 (disp8 [-128..+127]) */
.equ VF_HIIR_UP,    256 - VF_BIAS
.equ VF_HIIR_DN,    288 - VF_BIAS
.equ VF_HIIR_ODD,   320 - VF_BIAS
.equ VF_DC_S,       328 - VF_BIAS
.equ VF_EQ_ST,      336 - VF_BIAS
.equ VF_TRANS_R8,   368 - VF_BIAS
.equ VF_PLK_R8,     372 - VF_BIAS
.equ VF_ONSET_DLY,  376 - VF_BIAS
.equ VF_VEL_AMP,    380 - VF_BIAS
.equ V384_EQ_ST,    VF_EQ_ST
.equ V384_TRANS_R8, VF_TRANS_R8
.equ P2_VF_EQ_ST,   VF_EQ_ST
.equ P2_VF_TRANS_R8,VF_TRANS_R8

/* 384..447 (0..+63 rel to voice+384): EXCLUSIVE per-texture union */
.equ VE4X,          16 * V_SIZE        /* voice -> dsp_e4x (must directly follow dsp_voices) */
.equ VE4X_HP,       VE4X + 384         /* body-radiation high-pass state, 2 x (L, R) */
.equ VE4X_LP,       VE4X + 400         /* bowed-body low-pass state, 2 x (L, R) */
.equ VE4X_BR,       VE4X               /* brass: gain, bass roll-off coefficient, makeup of soft notes */
.equ VE4X_WD,       VE4X               /* bowed strings: wood modes, 8-wide a1, a2, a3, m1, then ic1, ic2 for L and R */
.equ VE4_PAMP,      0
.equ VE4_BEAT_A,    32
.equ VE4_BEAT_B,    36
.equ VE4_THUD_X,    40
.equ VE4_THUD_V,    44
.equ VS_BODY_A1,    0
.equ VS_BODY_A2,    16
.equ VS_BODY_A3,    32
.equ VS_BODY_M1,    48
.equ VC_VOW_T,      0
.equ VC_FSCALE,     4
.equ VC_F1_FLR,     8
.equ VC_REG_TRIM,   12
.equ VC_JIT_LP,     16                /* 4 floats each, one per singer */
.equ VC_JIT_HP,     32
.equ VC_JIT_PREV,   48
.equ VX_SS_DRF,     0
.equ VX_SS_HP,      32
.equ VP_DRN_PH,     36
.equ VP_DRN_GPREV,  60
.equ VX_NZ_WPH1,    36
.equ VX_NZ_WPH2,    40
.equ VX_NZ_THPH,    44
.equ VX_NZ_GR1,     48
.equ VX_NZ_GR2,     52
.equ VX_NZ_TH1,     56
.equ VX_NZ_TH2,     60
.equ VX_HIT_DUSTR,  36
.equ VX_HIT_MPH,    40

/* 448..511 (+64..+127): filtenv NL & expr fields */
.equ VF_WS_XPREV,   448 - VF_BIAS
.equ VF_ADAA_UP,    VF_WS_XPREV
.equ VF_RES_TOL,    456 - VF_BIAS
.equ VF_LR_SKEW,    460 - VF_BIAS
.equ V_FILL,        476 - V_BIAS       /* bowed strings, trumpet: how far a note starts below its full level; -1 = slurred */
.equ V_DUCK,        480 - V_BIAS       /* how far this note has given way to the slurred note after it */
.equ VE_ARP_PEAK,   484 - VF_BIAS
.equ P2_VE_ARP_PEAK,VE_ARP_PEAK
.equ VE_AMP_PREV,   488 - VF_BIAS
.equ VE_LFO_SM,     492 - VF_BIAS
.equ VE_DRFA_PREV,  496 - VF_BIAS
.equ VE_ARP_ATT,    500 - VF_BIAS
.equ VE_ARP_BASE,   504 - VF_BIAS
.equ VE_VIB_DRIFT,  508 - VF_BIAS

/* phys2 per-texture fields in 0..191 (rel to r15 = voice + 128) */
.equ V_BM_PH,       128 - V_BIAS
.equ V_BM_ELO,      148 - V_BIAS
.equ V_BM_EMD,      152 - V_BIAS
.equ V_BM_EHI,      156 - V_BIAS
.equ V_BM_R8_LO,    160 - V_BIAS
.equ V_BM_R8_MD,    164 - V_BIAS
.equ V_BM_R8_HI,    168 - V_BIAS
.equ V_BM_IDXP,     172 - V_BIAS
.equ V_BM_SEED,     188 - V_BIAS
.equ V_FL_ENV_SLOW, 128 - V_BIAS
.equ V_FL_CHIFF_PH, 132 - V_BIAS
.equ V_FL_DP_PREV,  136 - V_BIAS
.equ V_FL_P_PREV,   140 - V_BIAS
.equ V_FL_BP_IC1,   160 - V_BIAS
.equ V_FL_BP_IC2,   168 - V_BIAS
.equ V_ORG_PH,      128 - V_BIAS
.equ V_ORG_ENV_SLOW,148 - V_BIAS
.equ V_ORG_BEL_PH,  152 - V_BIAS
.equ V_ORG_SUB_LAG, 156 - V_BIAS
.equ V_ORG_PUFF_IC1,160 - V_BIAS
.equ V_ORG_PUFF_IC2,164 - V_BIAS
.equ VO_WIND,       36                 /* 4 floats: pink wind noise */
.equ V_ORG_DET_JIT, 168 - V_BIAS
.equ V_ORG_BEL_PREV,172 - V_BIAS
.equ V_DRN_MOD1,    36  - V_BIAS
.equ V_DRN_MOD2,    40  - V_BIAS
.equ V_DRN_FMT_IC1, 160 - V_BIAS
.equ V_DRN_FMT_IC2, 168 - V_BIAS
.equ V_DRN_FMT_PH,  188 - V_BIAS
.equ V_ARP_STEP,    160 - V_BIAS
.equ V_ARP_U,       164 - V_BIAS
.equ V_ARP_START,   168 - V_BIAS
.equ V_ARP_PEAK,    172 - V_BIAS
.equ V_NZ_F1_IC1,   160 - V_BIAS
.equ V_NZ_F1_IC2,   164 - V_BIAS
.equ V_NZ_F2_IC1,   168 - V_BIAS
.equ V_NZ_F2_IC2,   172 - V_BIAS
.equ V_HIT_SPH,     160 - V_BIAS
.equ V_HIT_SP,      164 - V_BIAS
.equ V_HIT_SA,      168 - V_BIAS
.equ V_HIT_DUSTL,   172 - V_BIAS

/* Preset Derived Parameter Block (p_base: 256 B, PO_BIAS = 128) */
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
.equ PO_RES_K,       68  - PO_BIAS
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
.equ PO_FM_PROF,     208 - PO_BIAS
.equ PO_ORG_REG,     212 - PO_BIAS
.equ PO_ORG_MIX,     216 - PO_BIAS

/* Compact 40-float constant bank (rbp = dsp_fc + 128; exact fx.s ABI!) */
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
.equ DC_45,          52  - 128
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

/* Per-Block Modulation Buffer (FeBlockBuf: 1536 B, 32-B aligned) */
.equ FEB_AMP_BUF,      0
.equ FEB_FENV_BUF,     384
.equ FEB_TENV_BUF,     768
.equ FEB_LFO_ARR,      1152
.equ FEB_PLK_ARR,      1216
.equ FEB_ENV_ARR,      1264
.equ FEB_GL_ARR,       1312
.equ FEB_GR_ARR,       1360
.equ FEB_PITCH_ARR,    1408
.equ FEB_M4_CUR,       1456
.equ FEB_M4_STEP,      1472
.equ FEB_K_CUR,        1488
.equ FEB_K_STEP,       1492
.equ FEB_D_CUR,        1496
.equ FEB_D_STEP,       1500
.equ FEB_DRV_RAMP,     1504
.equ FEB_FENV_R8E,     1508
.equ FEB_VSCALE,       1512
.equ FEB_FRAMES,       1516
.equ FEB_N8,           1520
.equ FEB_ARP_WRAP_MASK,1524
.equ FEB_D_ORTH,       1528
.equ FEB_VIB_EFF,      1532
.equ FEB_SIZE,         1536

/* Phys1BlockCtx (80 B, 32-B aligned in dsp_render_voice) */
.equ P1C_PREL,      0
.equ P1C_PRER,      8
.equ P1C_FRAMES,    16
.equ P1C_ENV0,      20
.equ P1C_ENV1,      24
.equ P1C_PCUR,      28
.equ P1C_PSTEP,     32
.equ P1C_TENV,      36
.equ P1C_LFO,       40
.equ P1C_VIB_EFF,   44
.equ P1C_D_ORTH,    48
.equ P1C_AGE_S,     52
.equ P1C_ATT_U0,    56
.equ P1C_FIRST_BLK, 60
.equ P1C_BH_DYN,    64
.equ P1C_CH_EFF,    68
.equ P1C_CH_WHF,    72
.equ P1C_LFOPH0,    76
.equ P1C_SIZE,      80

/* dsp_render_voice Stack Frame (r14 = rsp + 128, VR_SIZE = 3840 B) */
.equ VR_O2L,        -128
.equ VR_PH1_8,      -96
.equ VR_DLY_SMP,    -64
.equ VR_TENV0,      -60
.equ VR_DT1,        -56
.equ VR_IDT1,       -52
.equ VR_DT2,        -48
.equ VR_IDT2,       -44
.equ VR_DTCL,       -40
.equ VR_IDTCL,      -36
.equ VR_DTCR,       -32
.equ VR_IDTCR,      -28
.equ VR_DDT1,       -24
.equ VR_DDT2,       -20
.equ VR_DDTCL,      -16
.equ VR_DDTCR,      -12
.equ VR_OLDRSP,     -8
.equ VR_PREL,       0
.equ VR_PRER,       384
.equ VR_O1L,        768
.equ VR_O1R,        1152
.equ VR_ATT_U0,     1536
.equ VR_LFO,        1540
.equ VR_ENV0,       1544
.equ VR_ENV1,       1548
.equ VR_LFOPH0,     1552
.equ VR_VIB_EFF,    1556
.equ VR_N8,         1560
.equ VR_FRAMES_F,   1564
.equ VR_P2_SS_RAT,  1568
.equ VR_P2_AGE_S,   1600
.equ VR_P2_FENV_S,  1604
.equ VR_P2_TENV_S,  1608
.equ VR_P2_AM0,     1612
.equ VR_P2_AM1,     1616
.equ VR_P2_PIT_MUL, 1620
.equ VR_P2_DRF_SC,  1624
.equ VR_P2_VIB_SC,  1628
.equ VR_BM_HLO,     1632
.equ VR_BM_HMD,     1636
.equ VR_BM_HHI,     1640
.equ VR_BM_DBSC,    1644
.equ VR_BM_C0,      1648
.equ VR_BM_S0,      1652
.equ VR_BM_SUBSC,   1656
.equ VR_BM_ELO0,    1660
.equ VR_BM_REG,     1696              /* shares VR_P1CTX, which only tex 0, 1, 5, 6, 7 use */
.equ VR_BM_EHIV,    1664
.equ VR_FL_DP_S,    1632
.equ VR_FL_DP_ST8,  1636
.equ VR_FL_P_S,     1640
.equ VR_FL_P_ST8,   1644
.equ VR_FL_ENV_S,   1648
.equ VR_FL_ENV_ST8, 1652
.equ VR_ORG_ENV_S,  1632
.equ VR_ORG_ENV_ST8,1636
.equ VR_DRN_W0,     1632
.equ VR_DRN_DW,     1664
.equ VR_NZ_WC,      1632
.equ VR_NZ_THG,     1664
.equ VR_P1CTX,      1696
.equ VR_M4_SAVE,    1776
.equ VR_FEB,        1792
.equ VR_POST_TH,    3328
.equ VR_SIZE,       3840

/* ================================================================== */
/* Unified Deduplicated .rodata Tables & dsp_c64 Disp8 Bank           */
/* ================================================================== */
.section .rodata
.balign 32
sc_abs:      .long 0x7fffffff
sc_sign:     .long 0x80000000
sc_lcg_m:    .long 1664525
sc_lcg_a:    .long 1013904223

/* Remez deg-9 sin(2*pi*u) & deg-5 2^f */
sc_1:        .long 0x40490FDB
sc_3:        .long 0xC0A55DE4
sc_5:        .long 0x402334F5
sc_7:        .long 0xBF19367C
sc_9:        .long 0x3D9FD824
fc_e5:       .long 0x3AF61906, 0x3C134806, 0x3D64AA23, 0x3E75EAD4, 0x3F31727B, 0x3F7FFFFF

/* HIIR-4c polyphase allpass halfband coeffs [a,a,b,b]: flat to 20 kHz, -64.9 dB from 28 kHz,
   so everything folding into the audible band is rejected */
.balign 16
hiir_c0:     .long 0x3DB7BF50, 0x3DB7BF50, 0x3E9F38C0, 0x3E9F38C0
hiir_c1:     .long 0x3F13D1CE, 0x3F13D1CE, 0x3F59C7C4, 0x3F59C7C4

/* Wave 3B calibrated engine trims (tight 3.5-4.5 dB parity across all 16 textures & feels!) */
.balign 32
tbl_eng_tr:  .float 0.52, 0.72, 0.96, 1.32, 0.94, 0.35, 0.42, 0.60
tbl_wave_tr: .float 1, 1, 1, .80, 1.19, 1, 1, 1,  1, 1, 1, .67, 1, 1, 1, 1.40   /* tex 12, tex 15 by PR_WAVE2 */

/* Per-texture vibrato & pitch-drift scales. Struck/plucked notes (piano, bells, harp) cannot vibrate their pitch.
   Peak at C4, vel 108: choir ~20 c & flute ~10 c at lfo_depth 100, brass ~6 c at 50 (strings: p1_str_vib_*). */
.balign 16
tex_vib_sc:  .float 0.00, 0.00, 0.00, 0.00, 0.20, 1.33, 0.00, 0.00
             .float 1.10, 0.00, 0.25, 0.75, 0.00, 0.20, 0.00, 0.75
tex_drf_c:   .float 1.20, 0.60, 0.80, 0.80, 1.50, 9.00, 1.20, 1.20
             .float 4.50, 0.10, 1.80, 4.50, 1.20, 1.50, 0.16, 4.50

/* Unified 16-texture acoustic pitch scoop/drop defaults (when PR_PENV == 0) */
fe_tex_penv_c:
             .float 4.5, -50.0, 0.0, 0.0, 220.0, -70.0, -30.0, 10.0
             .float -14.0, -4.0, 0.0, 0.0, 6.0, 110.0, 0.0, 40.0
pe_kt:       .float -0.0556      /* above C4 the slide halves every 1.5 octaves */
fe_tex_penv_ms:                              /* five time constants */
             .float 14.0, 360.0, 20.0, 20.0, 65.0, 240.0, 450.0, 18.0
             .float 650.0, 22.0, 20.0, 20.0, 14.0, 55.0, 20.0, 32.0

dsp_f16:
    .word 0x3400, 0x3800, 0x3C00, 0x0000, 0x4000, 0x4200, 0x4400, 0x4500
    .word 0x4600, 0x4800, 0x4900, 0x4C80, 0x4F80, 0x4480, 0x5690, 0x5EE0
    .word 0x74A4, 0x3555, 0x2D55, 0x1C04, 0xC400, 0x3C29, 0x068E, 0x1419
    .word 0x1819, 0x1D1F, 0x211F, 0x2A66, 0x2FAE, 0x34CD, 0x3666, 0x399A
    .word 0x3A66, 0x3CCD, 0x4100, 0x4300, 0x4852, 0x2555, 0x0BDD, 0x2800

eng_tbl:
    .byte 42, 38, 52, 42, 46, 34, 36, 38
    .byte 10, 10,  0, 10, 12,  6, 10, 12
    .byte 48, 45,  0, 62, 70, 50, 38, 70
    .byte 16, 16,  2, 14, 22, 10, 12, 48
    .byte 20, 20, 23, 20, 20, 15, 22, 20
    .byte  0,  0,  0,  5,  0, 32, 10,  0
    .byte 30, 30,  9, 30, 18, 48, 30, 30
    .byte  0,  2,  0,  3,  0,  0,  2, 10
    .byte 28, 28, 28, 32, 28, 28, 14, 77
pr_hdr_tbl:   .byte PR_ENGINE,7, PR_TEXTURE,15, PR_CAT,15, PR_WAVE1,7, PR_WAVE2,7
dsp_par_tbl:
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

/* Contiguous phys2 2-band stereo TPT Body EQ table (9 x 32 B) + 16-byte tex->row index */
.balign 16
phys2_eq_tbl:
/* Upgraded & Standard Per-Texture 2-Band Stereo TPT Body Peaking EQ Tables (32 B each) */
.balign 16
phys2_eq_e2:       /* E2 (tex 2, 3): 340 Hz -1.4 dB Q=1.1, 4800 Hz +2.0 dB Q=0.9 */
    .long 0x3F7A627A, 0x3CB253B3, 0x39FE035E, 0xBE163511, 0x3F335AFA, 0x3E691AB8, 0x3D977AFC, 0x3E8347F5
phys2_eq_tex4:     /* tex 4 (Sub Pulse): 115 Hz +2.6 dB Q=1.25, 290 Hz -1.6 dB Q=1.5 */
    .long 0x3F7EAA4F, 0x3BF55ACD, 0x386C626F, 0x3E7621F4, 0x3F7C6819, 0x3C9952E3, 0x39BA45B6, 0xBDFBDC04
phys2_eq_tex13:    /* tex 13 (Warm Bass): 145 Hz +3.1 dB Q=1.15, 360 Hz -1.4 dB Q=1.5 */
    .long 0x3F7E38D4, 0x3C1A69A1, 0x38BB9406, 0x3E9FBE3A, 0x3F7B937A, 0x3CBDB811, 0x3A0F123D, 0xBDDC4DD5
phys2_eq_tex11:    /* tex 11 (Noise Foley): 125 Hz +1.8 dB Q=1.20, 3400 Hz -1.4 dB Q=1.4 */
    .long 0x3F7E6B4B, 0x3C05376D, 0x388B81D2, 0x3E3127B7, 0x3F50BE09, 0x3E3CEF2C, 0x3D2B017F, 0xBDEC0A3F
phys2_eq_tex15:    /* tex 15 (Hybrid Hit): 130 Hz +2.2 dB Q=1.25, 850 Hz -0.9 dB Q=1.55 */
    .long 0x3F7E749E, 0x3C0A90B5, 0x3896E9BE, 0x3E500BAE, 0x3F75EE6F, 0x3D5B2251, 0x3B4341B2, 0xBD88F7F0
phys2_eq_e0:       /* tex 8 (Flute, E0 default) */
    .long 0x3F7D21B8, 0x3C7E7F27, 0x397FDE78, 0x3E0832E1, 0x3F6E244D, 0x3DCE8B16, 0x3C332335, 0x3DB0FAAD
phys2_eq_e1:       /* tex 10 (Supersaw, E1 default) */
    .long 0x3F7D235D, 0x3C971DC8, 0x39B46CA5, 0x3E2D5F11, 0x3F670302, 0x3E0F41A8, 0x3CB1AC99, 0x3DC262CB
phys2_eq_e4:       /* tex 12 (Arp Pulse, E4 default) */
    .long 0x3F7D9ED7, 0x3C646C51, 0x394DBAA8, 0x3E40A285, 0x3F739D90, 0x3D92F7C9, 0x3BB15339, 0xBDAA72AC
phys2_eq_e6:       /* tex 9, 14 (Organ/Drone, E6 default) */
    .long 0x3F7DB8B6, 0x3C49F097, 0x3920B9E4, 0x3DFE326B, 0x3F6E7D6E, 0x3DC887CB, 0x3C289CE0, 0x3D84B031


phys2_eq_idx:
    .byte 0xFF,0xFF,  0,   0,   1, 0xFF,0xFF,0xFF,  5,   8,   6,   3,   7,   2,   8,   4

/* Top-64 exact IEEE-754 float32 disp8 bank (rbp = dsp_c64 + 128 in phys1 & phys2!) */
.balign 32
dsp_c64:
fc_1_f: .long 0X3F800000
fc_0_f: .long 0X00000000
fe_050: .long 0X3F000000
fc_025: .long 0X3E800000
fe_045: .long 0X3EE66666
fe_035: .long 0X3EB33333
fe_0001_f: .long 0X38D1B717
fc_055: .long 0X3F0CCCCD
fe_030: .long 0X3E99999A
p1_065: .long 0X3F266666
fc_arp_trim: .long 0X3F333333
fc_040_f: .long 0X3ECCCCCD
fe_014: .long 0X3E0F5C29
p1_br_pi_48k: .long 0X3889421E
fe_075: .long 0X3F400000
fe_inv8: .long 0X3E000000
p1_044: .long 0X3EE147AE
p1_inv20: .long 0X3D4CCCCD
fc_010_f: .long 0X3DCCCCCD
fe_vib_v0: .long 0X3F3851EC
fc_080_f: .long 0X3F4CCCCD
p1_inv006: .long 0X41855555
fc_inv48000: .long 0X37AEC33E
p1_085: .long 0X3F59999A
fe_3: .long 0X40400000
fc_8_f: .long 0X41000000
fe_049: .long 0X3EFAE148
p2_fc_16: .long 0X3E23D70A
fe_u8_k5: .long 0XBA5A740E
p1_006: .long 0X3D75C28F
p1_008: .long 0X3DA3D70A
p1_br_pan_lo: .long 0X3ED70A3D
p1_br_ign_sub: .long 0X3E19999A
fe_060: .long 0X3F19999A
p2_fc_48000: .long 0X473B8000
fe_vib_d0: .long 0X3F933333
fe_hum_015: .long 0X3C75C28F
fe_1_25: .long 0X3FA00000
fe_0001: .long 0X3A83126F
p1_e4_mk_t7: .long 0X3EA3D70A
fc_inv12: .long 0X3DAAAAAB
p1_095: .long 0X3F733333
fc_steal_fl: .long 0X3727C5AC
p1_020: .long 0X3E4CCCCD
fe_00025: .long 0X3983126F
fe_inv255: .long 0X3B808081
p2_fc_28: .long 0X3E8F5C29
p1_str_nyq_f1: .long 0X3EEB851F
fe_2: .long 0X40000000
fc_020_f: .long 0X3CA3D70A
fe_0030: .long 0X3CF5C28F
p1_dt_min: .long 0X37D1B717
p1_112: .long 0X3F8F5C29
fe_1_35: .long 0X3FACCCCD
p1_str_norm_tu: .long 0X3F6147AE
fe_022: .long 0X3E6147AE
fc_1_5: .long 0X3FC00000
p1_ch_0025: .long 0X3CCCCCCD
p2_fc_1250: .long 0X41480000
p1_str_cb_sp: .long 0X404CCCCD
fc_1_24: .long 0X3D2AAAAB
p1_0011: .long 0X3C343958
p1_086: .long 0X3F5C28F6
p1_e4_076: .long 0X3F428F5C
.balign 4
fc_pi_96k: .long 0X3809421E
fc_inv24: .long 0X34000000
fc_inv15: .long 0X3D888889
fc_inv16: .long 0X3D800000
fc_inv120: .long 0X3C088889
fc_1_6: .long 0X3E2AAAAB
fc_1_33: .long 0X42055555
fc_steal_r1: .long 0X3F7C7812
fc_mac_s96: .long 0X3DC2E49A
fc_mac_s8: .long 0X3C07F74D
fc_bend_oct: .float 2.034505e-5  /* 1 / (6 * 8192) */
fc_head: .float 0.64, 0.86  /* held sounds, sounds that die away: those pile up less */
.equ HEAD_DECAY, 0x309D    /* piano, mallets, bells, sub bass, harp, pulse, bass */
fc_poly_a96: .long 0X3E1D33E5
fc_n10: .long 0XC1200000
fc_25: .long 0X41C80000
fc_20500: .long 0X46A02800
fc_1_8: .long 0X3FE66666
fc_002_f: .long 0X3B03126F
fc_012_f: .long 0X3C449BA6
fc_120_f: .long 0X3DF5C28F
fc_pk0a: .long 0X3F7F65FE
fc_pk0b: .long 0X3DCAD8A1
fc_pk1a: .long 0X3F76872B
fc_pk1b: .long 0X3E97D0FF
fc_pk2a: .long 0X3F11EB85
fc_pk2b: .long 0X3F86BE97
fc_pk3b: .long 0X3E3D3C36
fc_drn_trim: .long 0x3F8F5C29  /* 1.12 (Wave 3B loudness parity; compensates Organ 0.46->0.42) */
fc_nz_trim:  .long 0x4009999A  /* 2.15 (Wave 3B Noise/Atmo parity lift) */
fc_ss_sub_s: .long 0X41880000
p2_fc_045: .long 0X3D3851EC
fe_n1: .long 0XBF800000
fe_4: .long 0X40800000
fe_n4: .long 0XC0800000
fe_6: .long 0X40C00000
fe_10: .long 0X41200000
fe_15: .long 0X41700000
fe_28: .long 0X41E00000
fe_45: .long 0X42340000
fe_105: .long 0X42D20000
fe_250: .long 0X437A0000
fe_440: .long 0X43DC0000
fe_19000: .long 0X46947000
fe_sqrt2: .long 0X3FB504F3
fe_1_84: .long 0X3FEB851F
fe_2_5: .long 0X40200000
fe_3_33: .long 0X40551EB8
fe_0875: .long 0X3F600000
fe_062: .long 0X3F1EB852
fe_036: .long 0X3EB851EC
fe_0005_s: .long 0X3BA3D70A
fe_0004: .long 0X3B83126F
fe_0005: .long 0X3A03126F
fe_00012: .long 0X38FB53A0
fe_00008: .long 0X38A7C5AC
fe_1e6: .long 0X358637BD
fe_inv14: .long 0X3D924925
fe_inv32: .long 0X3D000000
fe_inv96: .long 0X3C2AAAAB
fe_inv1200: .long 0X3A5B05B0
fe_c2l: .long 0X3A176B9A
fe_gmin: .long 0X3A567753
fe_gmax: .long 0X3F4B2D12
fe_dc_r: .long 0X3F7F9DB2
fe_lad_alpha: .long 0X3F666666
fe_lad_k1: .long 0X3F99999A
fe_lad_k2: .long 0X4059999A
fe_lad_kmax: .long 0X4080A3D7
fe_svf_q0: .long 0X3F3504F3
fe_svf_q1: .long 0X3FD33333
fe_svf_q2: .long 0X40900000
fe_sqrt2_3: .long 0X3F5105EC
fe_adaa_bsl: .long 0X3DFAD3E7
fe_deff_min: .long 0X3A560A28
fe_tol_lr: .long 0X3BC49BA6
fe_rc_cap: .long 0X3F8CCCCD
fe_u8_att: .long 0XB9D18802
fe_u8_dec: .long 0XBA449BA6
fe_kill_m96: .long 0X3784F352
fe_arp_att_u8: .long 0X3D430C31
fe_arp_d8: .long 0X3F7FCE5F
fe_lfo_slew8: .long 0X3CE06C93
fe_vib_wand:  .float 0.20
fe_vib_drf_i: .long 0X3651B717
fe_drift_a: .long 0X3B902DE0
fe_drift_g: .long 0X41A970A4
fe_drift_o: .long 0X3F6902DE
p1_1e_7: .long 0X33D6BF95
p1_0025: .long 0X3B23D70A
p1_0035: .long 0X3B656042
p1_018: .long 0X3E3851EC
p1_034: .long 0X3EAE147B
p1_078: .long 0X3F47AE14
p1_094: .long 0X3F70A3D7
p1_130: .long 0X3FA66666
p1_14_0: .long 0X41600000
p1_inv11: .long 0X3DBA2E8C
p1_inv18: .long 0X3D638E39
p1_inv22: .long 0X3D3A2E8C
p1_inv37: .long 0X3CDD67C9
p1_nz_900: .long 0X3DE39AA9
p1_nz_3400: .long 0X3EB7EAD5
p1_e4_b0_t0: .long 0X39B24207
p1_e4_bmax_t0: .long 0X3AB78034
p1_e4_b0_t7: .long 0X3888509C
p1_e4_rth_on0: .long 0X3F7FC1BE
p1_e4_rth_of0: .long 0X3F7FAE14
p1_e4_rth_on7: .long 0X3F7F7660
p1_e4_2pi_fs: .long 0X3909421E
p1_e4_off_r8: .long 0X3F7E978D
p1_e4_tr8_t0: .long 0x3F7EEF5F  /* 40 ms knock */
p1_e4_tr8_t7: .long 0X3F66ACDC
p1_nz_t0_lo2: .long 0x3D0B4396
p1_nz_t0_sp2: .long 0x3C9374BC
p1_nz_t0_off: .long 0X3D46C22B
p1_e4_365: .long 0x40D00000  /* 6.5 (high-vel hammer brightness sheen) */
p1_e4_105: .long 0X3F866666
p1_e4_345: .long 0x4094CCCD  /* 4.65 (high-vel harp pluck sparkle) */
p1_e4_0016: .long 0X3C83126F
p1_hp_pluck: .float 0.285, 0.18, 0.0095    /* harp: pluck point as a share of the string from B3 to C5, at C3 and below, change per semitone;
                                fitted to recorded C3, B3, C5, B5, C6 and D6 */
p1_hp_short: .float 0.013, 0.45            /* and its slide toward the middle per semitone above C5, up to here */
p1_e4_0024: .long 0X3CC49BA6
p1_e4_nullf: .long 0x3E99999A  /* finger-width floor of the pluck-point nulls */
p1_rad_g:    .long 0x3C9EECC0  /* 2*pi*150/48000 */
p1_e4_sbk:   .float 11.3  /* soundboard corner: 48000 / 4250 Hz */
p1_e4_reg:   .float 1.0  /* piano hammer brightness at C4 */
p1_e4_knock: .long 0x42340000  /* hammer/keybed knock level */
p1_wd_f:     .float 640, 860, 1090, 1390, 1710, 2230, 2790, 3540          /* violin wood modes, Hz: peaks and dips alternate */
p1_wd_g:     .float -.65, 0.8, -.75, 0.5, -.65, .3, -.65, 1.0
p1_wd_k:     .float .08        /* 1/Q */
p1_str_lpb:  .long 0x3E800000  /* bowed-body low-pass coefficient at C2 ... */
p1_str_lpk:  .long 0x3BF5C28F  /* ... + per semitone */
p1_str_lps:  .float 0.63, -.046, -.32, .25   /* ... opened this much for the softest bowing around C3 and C4, less per semitone away from E3 (closed from C5 up), least and most */
p1_str_lpc:  .float 0.015       /* darker around a cello's lowest string */
p1_str_lph:  .float 0.04        /* ... and off again per semitone from F#5 to C#6 */
p2_fl_hiss:  .float 0.22, 0.15, 0.45     /* broadband breath and its low-pass coefficient, added after the filter; does not thin out with pitch */
p1_e4_felt:  .long 0x3963F389
p1_br_mute_l: .long 0x3EA3D70A  /* mute: the top closes, leaving a 1-2 kHz nasal peak */
p2_bs_pk:     .float 0.32, 0.15, 0.12, 0.03, 0.65  /* plucked bass partials 2-5, then the step from each to the next */
p2_bs_lo:     .float 0.0040877, 3, .4, .5   /* the body is too small for the lowest notes: C2 in phase steps x 3, its offset, then at G1 the level partial 2 gains and partial 1 loses */
p2_bs_pkg:    .float 2.2         /* level made up for the lost upper partials */
p2_nyq_free:  .float .03, .12     /* phase steps whose 12th / 3rd partial stays under 0.36 fs */
p2_bs_th_f:   .float .0015625     /* plucked bass body thump: 75 Hz in phase steps */
p2_bs_th_g:   .float 3.2          /* that thump's level against the string's */
p2_bs_th_dt:  .float 0.00204167    /* 98 Hz in phase steps: it fades above G2 */
p2_bs_att:    .float 0.012        /* plucked bass shortest attack, s */
p2_bs_nz:     .float 0.55, 0.15, 0.0011    /* plucked bass finger noise: level against the string's, low-pass coefficient, per sample: half gone after 19 ms */
p2_bs_dec:    .float 2.6, 0.12, -.5  /* plucked bass's first decay rate against the cue's at C2, and its share more per semitone, from at least */
p1_pz_g:      .float 4.74876
p1_pz_sn:     .float -0.28        /* level of the snap; negative, in phase with what two poles leave of the treble */
p1_pz_snt:    .float 0.0021     /* per sample: half gone after 10 ms */
p1_pz_dec:    .float 2.1         /* pizzicato decay rate, octaves above the cue's at C4, and more per semitone up */
pl_slow:      .float 0.3, 0.11   /* how fast a plucked string fades at the end, against its start: harp, bass */
p1_pz_dkt:    .float 0.055
p1_pz_lp:     .float 6.91152         /* fingertip corner over the note's frequency, times 2 pi */
p1_pz_lpm:    .float .042           /* and its lowest corner: between a cello and a viola on the C below middle C */
p1_hp_loss:   .float 91.7       /* harp: below C5 the string loss eases with pitch (1 / C5 in phase steps) */
p1_hp_dec:    .float 2.0, 0.02, -.4
p1_br_tbn:    .float 1.3, 0.15       /* a song's trombone: brassier when blown hard, and brighter all round */
p1_br_tbo:    .float 2.5, 0.7         /* per unit of velocity above 0.7 */
p1_br_dyn1:   .float 1.9         /* brightness against loudness: x (1.9 - 0.9 x) */
p1_br_dyn2:   .float 0.9
p1_br_tb_n0:  .float 57.0
p1_br_tb_lo:  .float -1.15
fe_spk_org: .long 0x40000000  /* organ speech time at C4 relative to the preset attack */
p2_bl_reg:   .float 0.0055       /* C4: above it the ringing upper modes shrink as 1/f^2 */
p2_bl_dkt:   .float 0.75
p2_bl_hi:    .float 5.0
p2_bl_top:   .float .056        /* VR_BM_REG just below D6 */
p2_bl_ckr:   .float .15         /* VR_BM_REG just below G5 */
p2_bl_ckg:   .float 5           /* click strength */
p2_bl_pure:  .float 6           /* 1 / VR_BM_REG at F5, where upper partials start to fade */
p2_bl_ckf:   .float .235        /* 11.3 kHz in phase steps */
p2_bl_c7:    .float 5.48, 5.9
p2_bl_c7g:   .float .24
p2_bl_lift:  .long 0x3FACCCCD
p2_bl_hold:  .long 0x3EB851EC  /* bell prime left after the strike energy has gone */
pl_touch:     .float 0.09
pl_att:       .float 0.5        /* players' attack time varies by up to +-0.5 octaves per note ... */
pl_att_s:     .float 0.15       /* ... up to this attack in s, and by less and less beyond it, so short notes on slow cues keep their level */
fl_spk_hi:    .float 24.0       /* low flute speaks at most ~2.3x slower than the cue's attack */
ch_spk_c3:    .float 12.0
ch_spk_k:     .float 2.7
ch_spk_lo:    .float -32.0      /* treble voices speak at most ~3x faster than the cue's attack */
st_fill_v:    .float 0.75       /* only below this velocity, */
st_fill_k:    .float 0.9        /* and this much per unit of velocity below it */
st_fill_t:    .float 3.4722222e-5  /* 1 / (0.6 s * 48000) */
leg_dk:       .float 0.29      /* 3 dB */
leg_dk_wind:  .float 0.75
leg_dk_dn:    .float 0.0036969 /* 45 ms per 8 samples */
leg_dk_up:    .float 0.0011105 /* 150 ms */
st_fill_mid:  .float 0.0017361   /* 0.25 / 144 */
br_rel_min:   .float 0.7        /* s to -60 dB: about 130 ms to -20 dB, as recorded trumpets */
fill_held:    .float -2.0
st_swell:     .float 0.135      /* per semitone above C3, up to C4, and per unit of fill */
br_fill_v:    .float 1.08       /* a trumpet swells by this minus the velocity, at most br_fill_max */
br_fill_max:  .float 0.28
br_fill_t:    .float 2.0        /* 0.6 s / 0.3 s */
st_heave:     .float 0.06       /* slow level wander per semitone below C4 */
br_vib_k:     .float 83.333333, 175 /* trumpet: 1 / PO_VIB at full depth; horns use about twice as much */
st_heave_t:   .float 2.0833333e-5 /* 1 / (1 s * 48000) */
fe_spk_slow:  .float 0.9
fe_spk_slow_k: .float 1.6666667
p1_br_spk_hi: .float 10.0       /* low brass speaks at most ~1.4x slower than the cue's attack: more reads as a silent key */
p1_br_spk_lo: .float -18.0      /* treble brass speaks at most ~2x faster than the cue's attack */
p1_rad_kt:   .long 0x3CA3D70A  /* deeper roll-off per semitone below C4 */
p1_rad_kts:  .float 0.08        /* bowed: the lowest string of a cello hardly radiates its fundamental */
p1_rad_mks:  .float 1.94        /* its makeup */
p1_rad_mk:   .long 0x3D4CCCCD  /* makeup per semitone below C4 */
p1_e4_after: .float 0.45, 0.85, 0.0917, .005   /* aftersound decay against the preset's: at C5, from F5 up, step per semitone between, and below C5 */
p1_e4_aft_r: .float 0.42    /* aftersound against prompt sound at C4 */
p1_e4_dir_k: .long 0xC0D00000  /* piano prompt sound: 2^(-6.5 t) = 0.22 s at C4 */
p1_e4_dir_r: .long 0x3A44A5B7  /* its loss per 8 samples */
p1_e4_loss1: .long 0x3B1D4952  /* string loss per 8 samples: 0.30/s per kHz ... */
p1_e4_loss2: .long 0x3CBC6A7F  /* ... + 0.06/s per kHz^2 (f in cycles/sample) */
/* Organ registration: soft level, then what a big registration adds. Ranks 16', 8', 4', 2-2/3', 2', then the 8' pipe's H2, H3, H4, 4' H2, H5+ */
p2_org_rk_s:       .float 0.75, 0.4, 0.012, 0.05, 0.04, 0, 0, 0
p2_org_rk_f:       .float 0.15, 0.6, 1.238, 0.05, 0.81, 0, 0, 0
p2_org_rk_c:       .float 0, 0, 0.1, 0.3, 0.1, 0, 0, 0
p2_org_h_s:        .float 0.04, 0.55, 0.1, 0.5, 0.12
p2_org_h_f:        .float 0.76, -0.43, 0.5, 0.1, -0.07
p2_org_16:         .float 0.1, 40       /* PO_SUB_G at PR_SUB 0, 1 / its rise to a full 16' */
p2_org_out:        .float 2.04, 1.5      /* output gain, extra for a big registration */
/* Wind in the pipes, equally strong in every octave: three one-pole filters and the bare noise */
p2_org_wnd_c:      .float 0.99765, 0.963, 0.57, 0
p2_org_wnd_g:      .float 0.099, 0.2965, 1.0527, 0.1848
p2_org_wnd:        .float 0.004
/* Organ mixture: stop threshold, slope, gain per pipe, pipe harmonics H2 and H3 */
p2_mxt_k:          .float 0.47, 2.5, 0.16, 0.40, 0.18
p2_mxt_det:        .float 0.0005, -0.0008, 0.0009, -0.0006, 0.13, 0.57, 0.31, 0.83   /* detune (1 = 1731 cents), then start phase */
p2_mxt_pan:        .float 1.3, 0.7, 1.3, 0.7, 1.3     /* pipes alternate left and right: [i] left, [i+1] right */
p2_mxt_rank:       .byte 6,8,12,16, 4,6,8,12, 3,4,6,8, 2,4,6,8, 2,2,3,4    /* C2.., C3.., C4.., C5.., C6.. as harmonics of 8' */
p2_org_hi:         .float 0.07, 0.008, 0.03, 0.66     /* H5 gain base, +per wave2, H(n+1)/H(n) per wave2, base */
p1_e4_mid_k: .float 0.0625     /* gone 16 semitones away */
p1_e4x_t0:   .float 0.0658, 2.40  /* strike point / 2, taper * PAMP scale */
p1_e4x_t7:   .float 0.5  /* taper * PAMP scale of harp partials 9 and up */
p1_e4_0095: .long 0X3DC28F5C
p1_e4_0062: .long 0X3D7DF3B6
p1_e4_0042: .long 0X3D2C0831
p1_e4_082: .long 0X3F51EB85
p1_e4_135: .long 0X43070000
p1_e4_95: .long 0X42BE0000
p1_e4_205: .long 0X434D0000
p1_e4_210: .long 0X43520000
p1_e4_150: .long 0X43160000
p1_e4_290: .long 0X43910000
p1_e4_1_4: .long 0X3FB33333
p1_e4_penv_a0: .long 0X3B75C28F
p1_e4_penv_t0: .long 0X3C656042
p1_e4_penv_t7: .long 0X3C9374BC
p1_str_g_dry: .long 0X3F570A3D
p1_str_n2_pi2: .long 0XBE4F817B
p1_str_dt_invw: .long 0X43480000
p1_str_dyn_v: .long 0X3F2E147B
p1_str_beta_0: .long 0X3E1374BC
p1_str_beta_sp: .long 0X3D872B02
p1_str_beta_drf: .long 0X3B449BA6
p1_str_beta_lo: .long 0X3D99999A
p1_str_beta_hi: .long 0X3E178D50
p1_str_bd_lo: .long 0X3D851EB8
p1_str_bd_hi: .long 0X3E28F5C3
p1_str_cb_tap: .long 0X41180000
p1_str_ros_hpa: .float 0.03         /* bow noise starts near 230 Hz: below that the bodies do not carry it */
.Lp1_i32: .float 0.03125
p1_str_ros_nz: .float 0.8, 5, 0.8 /* bow noise about 45 dB below the tone in every 2/3 octave, as measured on recorded violins, violas and cellos; [1] more of it for each step of velocity below [2] */
p1_str_ros_lp0: .long 0X3E801D38
p1_str_ros_lpsp: .long 0X3E6B98A3
p1_str_ros_attk: .long 0X3D1BA5E3
p1_str_ros_ctch: .long 0X419E0652
p1_str_ros_dec: .long 0X3F55C28F
p1_str_lag_inv: .long 0X41FA0000
p1_str_norm_ch: .long 0X3F6B851F
p1_str_pan_mul: .long 0X3FECCCCD
p1_str_init_b0: .long 0X3D37CEE0
p1_br_a_drv: .long 0X3D23D70A
p1_br_a_max: .long 0X3F628F5C
p1_br_aa_slope: .long 0XC1C80000
p1_br_b0_k: .long 0X3E75C28F
p1_br_soft: .float 0.35       /* the softest low horns and trumpets still have some edge */
p1_br_softg: .float 4.3
p1_br_lowk: .float 0.0354       /* 0.85 at C2, 0 at C4 */
p1_br_tpt_gs:  .float 0.4
p1_br_det_cap: .long 0X3B9374BC
p1_br_ln2: .long 0X3F317218
p1_br_det_ras: .long 0X3F81EB85
p1_br_ph2: .float 0.04
p1_br_ph3: .float 0.96
p1_br_ens_a8: .long 0X3C0B4396
p1_br_a2_sc: .long 0X3F83D70A
p1_br_side_hi: .long 0X3F051EB8
p1_br_side_p2: .long 0X3F510069
p1_br_sub_slp: .long 0X42C80000
p1_br_tr_r8: .long 0X3F7F7FA0
p1_br_air:  .float 0.3, 0.19, 0.07, 0.08, 0.012, 0.45     /* air noise against the tone at full force: horn, trumpet; low-pass coefficient; the horn's second low-pass, and its air when soft; the trumpet's second low-pass */
p1_br_horn_up: .float 1.012   /* horns +0.1 dB: room for less hall under held brass */
p1_br_nz_hp: .long 0X3DCB9E5B
p2_fc_950: .long 0X446D8000
p2_fc_4800: .long 0X45960000
p1_br_penv_a: .long 0XBC75C28F
p1_ch_tan3: .long 0X3EAAAAAB
p1_ch_tan5: .long 0X3E0BC6A8
p1_ch_jaw_m: .long 0X40531D72
p1_ch_jaw_c: .long 0X3D9A25C1
p1_ch_reg_b: .long 0X3F7EB852
p1_ch_reg_lo: .long 0X3F547AE1
p1_ch_reg_hi: .long 0X3FA147AE
p1_ch_oq_hi: .long 0X3F3D70A4
p1_ch_oq_sp: .long 0X3E851EB8
p1_ch_ta_hi: .long 0X420A3D71
p1_ch_ta_sp: .long 0X41DEB852
p1_ch_rmin: .long 0X3D1374BC
p1_ch_1p38: .long 0X3FB0A3D7
p1_ch_wh_inv: .long 0X42480000
p1_ch_vow_a: .long 0x3B23D70A
p1_ch_jlp_a: .long 0X3E854E06
p1_ch_jhp_a: .long 0X3D7970D8
p1_ch_jit_p: .float 0.0016     /* +-2.8 cents */
p1_ch_dry_w: .long 0x3EE66666  /* 0.45 (smooth soprano whistle register blend) */
p1_ch_mkup: .long 0X3FF0A3D7
p1_ch_rt_hi: .long 0X3FAE147B
p1_ch_sub_hi: .long 0X3C8DB8BB
p1_ch_sub_is: .long 0X42A81136
p1_ch_n0025: .long 0XBCCCCCCD
p1_ch_oo_u:  .float 0.0175
p1_ch_dry_b: .long 0x3DEB851F  /* 0.115 unfiltered source mixed past the formants */
p1_ch_037: .long 0X3EBD70A4
p2_fc_hit_sa_r8: .long 0X3F7FDDE0
p2_fc_nz_th_a: .long 0X3C354927
p2_fc_nz_trim: .long 0X3FF9999A
p2_fc_00020: .long 0X3951B717
p2_fc_00026: .long 0X3988473D
p2_fc_00145: .long 0X3ABE0DED
p2_fc_0015: .long 0X3AC49BA6
p2_fc_0030257: .long 0X3B464AD3
p2_fc_003960: .long 0X3B81C2E3
p2_fc_0041667: .long 0X3B888889
p2_fc_005195: .long 0X3BAA3AD2
p2_fc_0065: .long 0X3BD4FDF4
p2_fc_007: .long 0X3BE56042
p2_fc_008: .long 0X3C03126F
p2_fc_01: .long 0X3C23D70A
p2_fc_0188015: .long 0X3C9A0586
p2_fc_022: .long 0X3CB43958
p2_fc_035: .long 0X3D0F5C29
p2_fc_055: .long 0X3D6147AE
p2_fc_05570: .long 0X3D642A1E
p2_fc_05730: .long 0X3D6AAEFB
p2_fc_0695: .long 0X3D8E5604
p2_fc_11: .long 0X3DE147AE
p2_fc_19: .long 0X3E428F5C
p2_fc_26316: .long 0X3E86BCA2
p2_fc_27: .long 0X3E8A3D71
p2_fc_3125: .long 0X3EA00000
p2_fc_35526: .long 0X3EB5E50E
p2_fc_38: .long 0X3EC28F5C
p2_fc_48: .long 0X3EF5C28F
p2_fc_58: .long 0X3F147AE1
p2_fc_61803: .long 0X3F1E377A
p2_fc_999: .long 0X3F7FBE77
p2_fc_arp_d8: .long 0X3F7FCABE
p2_fc_detr: .long 0X3F801893
p2_fc_108: .long 0X3F8A3D71
p2_fc_145: .long 0X3FB9999A
p2_fc_160: .long 0X3FCCCCCD
p2_fc_235: .long 0X40166666
p2_fc_240: .long 0X4019999A
p2_fc_280: .long 0X40333333
p2_fc_350: .long 0X40600000
p2_fc_1050: .long 0x42AA0000  /* flute partials thin out quickly above C5 */
p2_fc_14286: .long 0X41649249
p2_fc_1536: .long 0X4175C28F
p2_fc_18_f: .long 0X41900000
p2_fc_35_f: .long 0X420C0000
p2_fc_40_f: .long 0X42200000
p2_fc_42_f: .long 0X42280000
p2_fc_55556: .long 0X425E38E4
p2_fc_110: .long 0X42DC0000
p2_fc_220: .long 0X435C0000
p2_fc_280_hz: .long 0X438C0000
p2_fc_480: .long 0X43F00000
p2_fc_500: .long 0X43FA0000
p2_fc_580: .long 0X44110000
p2_fc_1400: .long 0X44AF0000
p2_fc_1900: .long 0X44ED8000
p2_fc_2100: .long 0X45034000
p2_fc_5200: .long 0X45A28000
p2_fc_5400: .long 0X45A8C000
p2_fc_n12: .long 0XC1400000
p2_fc_inv180: .long 0X3BB60B61
p2_fc_inv150: .long 0X3BDA740E
p2_fc_h255: .long 0X3B008081
p2_fc_inv1200: .long 0X3A5A740E
p2_fc_drn_rmin: .long 0X35FBA882
p2_fc_drn_rmax: .long 0X3712CCF7
p2_fc_drn_fmin: .long 0X3619CA89
p2_fc_drn_fmax: .long 0X36DFB23B
/* Wave 3B dedicated acoustic polish & loudness parity constants (zero alias collisions!) */
fc_arp_trim_v4: .long 0x3F0A3D71  /* 0.54 (Arp loudness parity; preserves dsp_c64 0.70!) */
p1_br_eq_trim:  .long 0x3F266666  /* 0.65 (Brass EQ trim; preserves p1_078 for Choir!) */
p2_fc_96:       .long 0x3F75C28F  /* 0.96 (Bells gain; decoupled from fc_drn_trim!) */
p1_ch_rt_slp:   .long 0x3CD4FDF4  /* 0.026 (Choir soprano register taper slope) */
p1_ch_rt_lo:    .long 0x3EE147AE  /* 0.44 (Choir soprano floor -> aligns C6 dead-on w/ C5/C3!) */
p1_str_bite: .float -0.7, 1.6, 1.05, 0.15   /* treble span and base: bowed, plucked. Recorded bowed strings gain only 0 to 9 dB of treble from soft to loud */
p1_str_2pi:     .long 0x40C90FDB  /* 6.2831853 (2*pi for exact 1/n Helmholtz derivative norm) */
p1_str_wmin:    .long 0x3CB43958  /* 0.022 (bass floor on 2*pi*dt -> warm contrabass C2) */
p2_fl_ov_min:   .float 0.44
p2_fl_v_ov_b2:  .long 0x4029999A  /* 2.65 (Flute vel>64 H2/H3 jet overblow bloom -> 380-480 Hz) */
p2_fl_sft:      .float 0.9, 0.7, 0.0061, 208, 0.6, 2.4   /* soft flute: velocity where it starts, octave lost, then D4 in phase steps and slope to C5, partials 3 and 4 gained */
/* reeds: partials 2, 3 and 4 against 1, then each next against the one before (means of recorded oboes and clarinets) */
p2_reed:        .float 1.2, 0.8, 0.7, 0.7,  0.085, 0.5, 0.25, 0.8
                .float 0.35, 0.6, 0.35, 0.88,  0.5, 0.22, 0.11, 0.45      /* sax, tuba */
                .float 0.8, 0.8, 0.7, 0.85,  0.15, 0.7, 0.5, 1.0      /* accordion, harmonica */
p2_loud:        .float 0.7, 12, 9       /* velocity above which violin and oboe brighten; violin's and oboe's gain per unit */
p2_ob_hi:       .float 1.0
p2_reed_att:    .float 0.012, 0.012, 0.09, 0.045, 0.03, 0.03   /* reeds speak in about 15 ms in this order: oboe, clarinet; sax and tuba slower */
p2_fl_hi:       .float 1.2, 50, .9   /* flute partial n + 1 against n from 4 up: high on low notes, less with pitch (per phase step), at most */
p2_fl_v_ov_b4:  .long 0x3F666666  /* 0.90 (Flute vel>64 H4 sparkle bloom) */
p2_fl_v_ov_air: .long 0x3FE66666  /* 1.80 (Flute vel>64 embouchure air sheen) */

/* --- filtenv tables --- */
.balign 32
fe_v_quad07:    .long 0x00000000, 0x00000000, 0x3F800000, 0x40400000
                .long 0x40C00000, 0x41200000, 0x41700000, 0x41A80000 /* [0,0,1,3,6,10,15,21] */
fe_v_pair14:    .float 1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 4.0, 4.0
fe_v_six:       .float 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0
fe_v_ten:       .float 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0
fe_v_fifteen:   .float 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0, 15.0
fe_v_deff_min:  .long 0x3A560A28, 0x3A560A28, 0x3A560A28, 0x3A560A28
                .long 0x3A560A28, 0x3A560A28, 0x3A560A28, 0x3A560A28

/* HIIR-4c polyphase allpass halfband coefficients [a,a,b,b] */
.balign 16

/* Remez deg-5 2^f on [0, 1) & deg-9 sin(2*pi*ph) */

/* Scalar IEEE-754 float32 constants */

/* Reciprocals & Taylor coefficients */

/* Filter, ADAA, Tolerance & Expression Constants */


/* Per-engine tables (8 engines) */
.balign 16
fe_eng_kt_oct:  .float 0.02777778, 0.02777778, 0.04166667, 0.02777778
                .float 0.04166667, 0.04166667, 0.0, 0.02777778
fe_eng_vib_del: .float 0.180, 0.220, 0.350, 0.200, 0.400, 0.250, 0.120, 0.200
fe_eng_vib_ifd: .float 3.125, 2.631579, 2.222222, 2.777778, 2.0, 2.857143, 4.0, 3.333333
fe_eng_drf_o:   .float 0.055, 0.065, 0.030, 0.080, 0.025, 0.040, 0.035, 0.070
fe_eng_drf_a:   .float 0.050, 0.070, 0.008, 0.080, 0.006, 0.010, 0.036, 0.040
fe_eng_vel_def: .float 1.0, 0.55, 0.90, 0.45, 0.85, 0.65, 0.25, 0.95
fe_eng_rmul_sp: .float 0.10, 0.10, 0.03, 0.10, 0.03, 0.03, 0.05, 0.10
/* Upgraded eng_tr_r8: E7 tightened 35 ms -> 16 ms (0x3F7D58E0) to eliminate p2335 zipper */
fe_eng_tr_r8:   .long 0x3F7CF86F, 0x3F7F0DB9, 0x3F76B124, 0x3F7F39B5
                .long 0x3F7B4D8A, 0x3F7AB8CA, 0x3F7C7812, 0x3F7D58E0

/* Per-texture tables (16 textures) */
.balign 16

/* 16-texture acoustic release harmonic damper (octaves) */
fe_tex_rdamp:
    .long 0xBFECCCCD, 0xBF733333, 0xBEB33333, 0xBEE66666  /* T0=-1.85, T1=-0.95, T2=-0.35, T3=-0.45 */
    .long 0xBF59999A, 0xBFA66666, 0xBF400000, 0xBF4CCCCD  /* T4=-0.85, T5=-1.30, T6=-0.75, T7=-0.80 */
    .long 0xBF266666, 0xBEE66666, 0xBF800000, 0xBF19999A  /* T8=-0.65, T9=-0.45, T10=-1.00, T11=-0.60 */
    .long 0xBFB9999A, 0xBF866666, 0xBECCCCCD, 0xBF4CCCCD  /* T12=-1.45, T13=-1.05, T14=-0.40, T15=-0.80 */

/* How fast the sound stops, relative to the preset's release: breath and wind stop at once, harp strings ring on */
fe_tex_rel:     .float 1, 1, 1, 1, 1, 1.7, 2.5, 0.55, 2.5, 2, 1, 1, 1, 1, 1, 1
fe_org_lvl:     .float 0.7735   /* level curve at vel 108 */
.equ PNO_UNDAMPED, 90           /* F#6: from here up a real piano has no dampers */
fe_undamped_r8: .float 0.9998333 /* 1 s: lets the strings' own decay lead, then frees the voice */

/* Swell from the mod wheel or key pressure */
.equ SWELL_TEX, 0x162           /* strings, brass, choir, flute */
fc_swell_in:    .float 0.007874016
fc_swell_sl:    .float 0.0277778
fc_expr_sl:     .float 0.01
fc_expr_min:    .float 1.0e-5
fc_one:         .float 1.0
swell_vib:      .float 0.008    /* +-14 cents at full wheel */
fc_half_rel:    .float 0.25
fc_swell_g:     .float 0.8      /* +5 dB at full */
fc_swell_oct:   .float 1.0

/* Release fenv decay speedup: 0=1.0x, 1=1.5x, 2=2.0x, 3=2.5x */
fe_tex_rfenv_m: .byte 3, 1, 0, 0, 1, 2, 1, 1, 1, 1, 1, 0, 2, 1, 0, 1

/* Max chord micro-onset stagger in 8-sample sub-blocks (0 = rhythm/bass locked) */
fe_tex_onset_m8:.byte 8, 18, 8, 8, 0, 12, 18, 8, 12, 12, 16, 12, 0, 0, 18, 0

/* Extra filter octaves per unit velocity, for textures whose tone barely followed the touch */
fe_tex_soft_oct:.byte 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 3, 0, 4, 3, 0, 3

/* Legato: slide reach in semitones for textures 1, 5, 6, 8; slide tau 20 ms and release tau 60 ms per 8 samples */
.balign 4
fc_leg_reach:   .float 1.0, 0.0, 0.0, 0.0, 0.7, 1.0, 0.0, 0.3
fc_leg_sl:      .float 0.991701
fc_leg_rel:     .float 0.997226
st_stac_k:      .float 2.6041667e-4  /* 2.5 / 9600 samples */
st_stac_max:    .float 2.5
hn_stac_max:    .float 0.8
br_stac_k:      .float 4.1666667e-5  /* 0.4 / 9600 samples */
br_stac_max:    .float 0.4
fc_leg_rel_lo:  .float 0.995
fc_leg_a90:     .float 2.314815e-4  /* 1 / (0.09 s * 48000) */
fc_leg_a30:     .float 6.944444e-4

/* Max per-note intonation error in half-cents: bowed/blown/sung wander, fixed-pitch stays put */
fe_tex_int_hc:  .byte 1, 5, 1, 1, 0, 5, 6, 1, 4, 1, 3, 1, 0, 0, 3, 0

/* --- phys1 tables --- */
/* --- 32-Byte Aligned AVX2 Vectors --- */
.balign 32
/* Piano/Harp (tex 0, 7) 8-partial vectors */
p1_e4_n_vec:     .long 0x3F800000,0x40000000,0x40400000,0x40800000,0x40A00000,0x40C00000,0x40E00000,0x41000000 /* 1..8 */
p1_e4_nm1_vec:   .long 0x00000000,0x3F800000,0x40000000,0x40400000,0x40800000,0x40A00000,0x40C00000,0x40E00000 /* 0..7 */
p1_e4_st_split:  .long 0x3D23D70A,0x3DCCCCCD,0x3E6147AE,0x3EAE147B,0x3EE147AE,0x3F051EB8,0x3F147AE1,0x3F1EB852 /* 0.04..0.62 */
p1_e4_piano_w:   .float 1.0, 0.95, 0.88, 0.80, 0.74, 0.66, 0.46, 0.46 /* strike beta~1/7.6 + upper sheen */
p1_e4_mid:       .float -.27, -.27, .6, .58, .4, .1, -.6, -.35     /* what the soundboard takes from partials 1-8 at middle C, level made up */
p1_e4_harp_w:    .float 1.0, 0.75, 0.58, 0.48, 0.41, 0.36, 0.32, 0.28 /* ~n^-0.6 gut-string pluck taper */
/* [w0, wa, wb, da, db, d_base, d_det, loss_mul] (EXACT zero-mean pitch!) */
p1_e4_uni_t0:    .long 0x3F19999A,0x3E6147AE,0x3E3851EC,0xBEE66666,0x3F0CCCCD,0x3A03126F,0x3E0F5C29,0x3F19999A
p1_e4_uni_t7:    .long 0x3F2E147B,0x3E3851EC,0x3E0F5C29,0xBED70A3D,0x3F0A3D71,0x3966AFCD,0x3D99999A,0x40A00000
/* Choir (tex 6) 8-wide F1..F4 stereo detune & Singer's Formant vectors */
p1_ch_det14:     .long 0x3F79DB23,0x3F83126F, 0x3F85A1CB,0x3F74BC6A, 0x3F75C28F,0x3F851EB8, 0x3F845A1D,0x3F774BC7
p1_ch_sf_b14:    .long 0x3F800000,0x3F800000, 0x3F47AE14,0x3F47AE14, 0x3EE66666,0x3EE66666, 0x3E800000,0x3E800000
p1_ch_sf_s14:    .long 0x00000000,0x00000000, 0x3EA3D70A,0x3EA3D70A, 0x3F666666,0x3F666666, 0x3FA66666,0x3FA66666

/* --- 16-Byte Aligned XMM Tables --- */
.balign 16
p1_ch_det5:      .long 0x3F78D4FE,0x3F839581, 0x00000000,0x00000000
/* Choir singers [Osc 1, Osc 2, comp L, comp R]: vibrato start, speed offset (Hz), depth, late entry (s) */
p1_ch_vib_ofs:   .float 0.00, 0.41, 0.73, 0.22
p1_ch_vib_hz:    .float 0.00, -0.37, 0.29, -0.61
p1_ch_vib_dep:   .float 2.40, 2.00, 2.70, 2.20
p1_ch_lag_s:     .float 0.000, 0.030, 0.048, 0.018
p1_ch_lead:      .float 1.0, 0.0, 0.0, 0.0      /* singer 1 never waits */
p1_ch_scoop:     .float 0.02, 0.02, 0.02, 0.02      /* 35 cents flat at the start, all four alike so the beating stays */
p1_ch_scoop_inv: .float 2.0, 0, 0, 0   /* 32 bytes in all: what follows keeps its alignment */

/* Felt Piano (tex 0) & Concert Harp (tex 7) 3-Mode TPT Acoustic Body Resonators (96 B) */
p1_tex0_body_eq:
    .long 0x3F7EF306, 0x3C2588E2, 0x38D6F554, 0x3E34A9C6 /* 155 Hz, Q=2.1, +3.2 dB Spruce T1 */
    .long 0x3F7C463F, 0x3CE88B2F, 0x3A565B2C, 0x3E1DB0B9 /* 440 Hz, Q=1.8, +2.4 dB Bridge T2 */
    .long 0x3F6F2FF2, 0x3DE8D45E, 0x3C62A40E, 0x3DBCE503 /* 1850 Hz, Q=2.0, +1.6 dB Rim */
p1_tex7_body_eq:
    .long 0x3F7F3B80, 0x3C3B1A73, 0x390928EF, 0x3E0D1DC7 /* 175 Hz, Q=3.2, +3.8 dB Helmholtz A0 */
    .long 0x3F7D9554, 0x3CDC7655, 0x3A3FAACB, 0x3E08B4F0 /* 415 Hz, Q=2.6, +3.0 dB Belly T1 */
    .long 0x3F68E21D, 0x3E2334F5, 0x3CE4C102, 0x3E0BD91C /* 2650 Hz, Q=2.2, +2.6 dB Sparkle */

/* Bowed Strings (tex 1) 4-Mode Wooden Body Anchor Table (192 B: 4 anchors x 3 x 4 f32) */
p1_str_body_gkm:
    /* Anchor 0: Contrabass (MIDI <= 30) — A0=62, B1-=112, B1+=168, BH=980 Hz */
    .long 0x3B84F83D, 0x3BF034CF, 0x3C3428A4, 0x3D838A78
    .long 0x3E800000, 0x3E86BCA2, 0x3E8E38E4, 0x3F308D3E
    .float 0.8, 0.8, 0.5, 0.05
    /* Anchor 1: Violoncello (MIDI == 44) — A0=98, B1-=174, B1+=246, BH=1480 Hz */
    .long 0x3BD22DFC, 0x3C3A97F2, 0x3C83E874, 0x3DC70100
    .long 0x3E638E39, 0x3E73CF3D, 0x3E800000, 0x3F2AAAAB
    .float 0.8, 0.8, 0.2, 0.02
    /* Anchor 2: Viola (MIDI == 56) — A0=218, B1-=358, B1+=432, BH=2180 Hz */
    .long 0x3C69C8AC, 0x3CBFFB75, 0x3CE7AF62, 0x3E131AC7
    .long 0x3E638E39, 0x3E73CF3D, 0x3E800000, 0x3F25294A
    .long 0x3E800000, 0x3E4CCCCD, 0x3E3851EC, 0x3E19999A
    /* Anchor 3: Violin (MIDI >= 67) — A0=278, B1-=460, B1+=540, BH=2760 Hz */
    .long 0x3C951203, 0x3CF6B5E4, 0x3D10D32C, 0x3E3B03FF
    .long 0x3E555555, 0x3E68BA2F, 0x3E73CF3D, 0x3F25294A
    .long 0x3E99999A, 0x3E800000, 0x3E800000, 0x3E19999A
p1_str_body_bow:
    /* Bowed only: contrabass, then a cello's C2 string fitted to recordings (79, 143, 320, 1480 Hz), then the cello above */
    .long 0x3B84F83D, 0x3BF034CF, 0x3C3428A4, 0x3D838A78
    .long 0x3E800000, 0x3E86BCA2, 0x3E8E38E4, 0x3F308D3E
    .float 0.8, 0.8, 0.5, 0.05
    .float 0.005197, 0.009340, 0.020934, 0.0972
    .float 0.433, 0.286, 0.75, 0.6667
    .float -0.302, 1.206, -0.976, 0.02
    .long 0x3BD22DFC, 0x3C3A97F2, 0x3C83E874, 0x3DC70100
    .long 0x3E638E39, 0x3E73CF3D, 0x3E800000, 0x3F2AAAAB
    .float 0.8, 0.8, 0.2, 0.02
p1_str_i6:   .float 0.16666667
p1_str_i8:   .float 0.125

/* Bowed Strings (tex 1) 1/n^2 Chebyshev Additive Table (n = 1..20, 80 B) */
p1_str_inv_n2:
    .long 0x3F800000, 0x3E800000, 0x3DE38E39, 0x3D800000
    .long 0x3D23D70A, 0x3CE38E39, 0x3CA72F05, 0x3C800000
    .long 0x3C4A4588, 0x3C23D70A, 0x3C0767AB, 0x3BE38E39
    .long 0x3BC1E4BC, 0x3BA72F05, 0x3B91A2B4, 0x3B800000
    .long 0x3B62C4A7, 0x3B4A4588, 0x3B358A48, 0x3B23D70A

/* Cathedral Choir (tex 6) 5-Vowel x 5-Formant Table: (f_rad, k, m1) = 300 B */
choir_vowels_5f:
    /* v0 /u/: 279 626 2705 3200 3567 Hz, fitted to recorded C3, C4 and C5 'oo' notes */
    .long 0x3C95970F,0x3E6147AE,0x3E8E703B, 0x3D27D1D7,0x3DD0E560,0xBDD3A92A, 0x3E354A74,0x3DD70A3D,0x3C2A64C3
    .long 0x3E567750,0x3DA7EF9E,0xBCD8B828, 0x3E6F1009,0x3D75C28F,0x3C3C7F78
    /* v1 /o/ */
    .long 0x3CF3F484,0x3E44EC4F,0x3E3D0BD1, 0x3D61307A,0x3E088889,0xBDB9AF73, 0x3E2CE9CB,0x3DA3D70A,0x3D2A64C3
    .long 0x3E511ABA,0x3D97B426,0xBD11A2B4, 0x3E80ADFD,0x3DAAAAAB,0x3CBF258C
    /* v2 /a/: 615 1180 2900 3050 3930 Hz, fitted to recorded C3 and C4 'ah' notes */
    .long 0x3D24DEEC,0x3E6B851F,0x3E91EB85, 0x3D9E2B31,0x3DCCCCCD,0xBE23D70A, 0x3E425C20,0x3DA3D70A,0x3CF5C28F
    .long 0x3E4C69B8,0x3D8F5C29,0xBD9FBE77, 0x3E83B210,0x3D99999A,0x3D6D9168
    /* v3 /e/ */
    .long 0x3D0761B7,0x3E3DA12F,0x3E39D648, 0x3DF29D5F,0x3DCCCCCD,0xBD9FBE77, 0x3E2CE9CB,0x3DA3D70A,0x3D4B295E
    .long 0x3E57CE75,0x3D97B426,0xBD23D70A, 0x3E8761B7,0x3DAAAAAB,0x3CDA740E
    /* v4 /i/ */
    .long 0x3CA387C6,0x3E555555,0x3E111111, 0x3E18CE9C,0x3DBA2E8C,0xBD98AB4A, 0x3E466190,0x3D9D89D9,0x3D435903
    .long 0x3E668D0F,0x3D97B426,0xBD17B426, 0x3E8D69DF,0x3DAAAAAB,0x3CBF258C
    /* v5 closed-lip hum: 320 Hz and a faint nasal murmur near 1.4 kHz; fitted to recorded hums at C3, G3 and C4 */
    .long 0x3CAB92A6,0x3E99999A,0x3E8A3D71, 0x3D2E40F1,0x3E8F5C29,0x3B83126F, 0x3DC25C20,0x3EB33333,0x3D851EB8
    .long 0x3E20D97C,0x3DF5C28F,0xBCA3D70A, 0x3E6A927F,0x3DF5C28F,0x3B449BA6
    /* v6 the same hum in chest voice: murmur at 1, 1.5 and 3 kHz; fitted to men humming near C3 and G3 */
    .long 0x3CAB92A6,0x3E99999A,0x3E8A3D71, 0x3D8761B7,0x3E3F7CEE,0x3D7DF3B6, 0x3DC66190,0x3E0F5C29,0x3EE66666
    .long 0x3E425C20,0x3E0F5C29,0xBF4CCCCD, 0x3E4F1802,0x3E0F5C29,0xBF4CCCCD

/* --- 4-Byte Aligned Tables & Deduplicated Scalars --- */
.balign 4
/* Bowed Strings 5-Desk Concertmaster-Anchored Ensemble Tables (160 B) */
p1_str_det_ch:   .long 0x00000000, 0xBDE147AE, 0x3DE147AE, 0xBE6147AE, 0x3E6147AE /* 0, +-0.11, +-0.22 */
p1_str_det_tu:   .long 0x00000000, 0xBE051EB8, 0x3E051EB8, 0xBE8A3D71, 0x3E8A3D71 /* 0, +-0.13, +-0.27 */
p1_str_beta_m:   .long 0x3F800000, 0x3F70A3D7, 0x3F87AE14, 0x3F6147AE, 0x3F8F5C29 /* 1.00,0.94,1.06,0.88,1.12 */
p1_str_pan_off:  .float 0.0, -0.60, 0.60, -0.95, 0.95
/* Section balance: the leader sits only slightly above the other desks (same total power as a 0.76 leader) */
p1_str_g_lead:   .float 0.66
p1_str_g_in:     .float 0.388
p1_str_g_out:    .float 0.228
p1_str_g_out_o2: .float 0.25
p1_str_w_lo:     .float 0.50      /* low strings still span half the stage; the bus keeps their bass mono */
/* Brass instruments: B0 and B1 as f, k, 0, gain; low-pass; bass roll-off; gain, its note and slopes; trombone shift
   per semitone; mute's roll-off factor; steepness note and loss per semitone. Fitted to 80 real horn and trumpet notes;
   the trumpet then moved toward a second, brighter player */
.equ BRI_F0, 0
.equ BRI_K0, 4
.equ BRI_AMAX, 8                 /* steepest the wave gets at the steepness note, and less per semitone: keeps loud notes from turning harsh */
.equ BRI_ACK, 24
.equ BRI_M0, 12
.equ BRI_LP, 32
.equ BRI_HP, 36
.equ BRI_G, 40
.equ BRI_GN0, 44
.equ BRI_GLO, 48
.equ BRI_GHI, 52
.equ BRI_TBK, 56
.equ BRI_MUTE, 60
.equ BRI_SN0, 64
.equ BRI_SK, 68
.equ BRI_VK, 72
.equ BRI_VC, 76
.equ BRI_SIZE, 80
p1_br_horn:      .float 551.6, 0.5196, 0.84, 1.04544, 4500, 0.41, 0.002, 1.5, 20000, 0.0290229, 0.82, 60, -0.013, 0, .008, 2, 47, 0.0145, 2.2, -1.2
p1_br_tpt:       .float 1450, .42, 1, 0.342198, 3840, 1.4475, 0, -.2, 20000, 0.199509, 2.6, 72, -0.025, -0.025, 0.0555556, 1.3, 58, .0145, 3, -1
/* Horns 1 & 2: near-side / far-side gain, and how loud they sit against horn 0 */
p1_br_near:      .float 0.89
p1_br_far:       .float 0.15
p1_br_gs_lo:     .float 0.55
p1_br_gs_hi:     .float 0.75
p1_str_lag_s:    .long 0x00000000, 0x3C449BA6, 0x3CB43958, 0x3D03126F, 0x3D2C0831 /* 0,12,22,32,42 ms */
/* Per-desk vibrato as sin/cos parts: ~13 c peak each at lfo_depth 100, desks out of phase, leader widest */
p1_str_vib_sin:  .float 1.65, -0.14, -0.13, 0.90, -1.50
p1_str_vib_cos:  .float 0.00, 1.59, -1.49, 1.07, 0.00
p1_str_ph_off:   .long 0x00000000, 0x3E45A1CB, 0x3F1E353F, 0x3EBDF3B6, 0x3F4F1AA0 /* 0,0.193,0.618,0.371,0.809 */
/* Desk phase offsets relative to r15 = voice + 128 (20 B) */
p1_str_ph_slot:  .long V_PH1, V_PH2, V_PH3, V_PH4, V_ARP_PH

/* Shared deduplicated float32 scalars across all 4 acoustic families */

/* Piano/Harp specific scalars */

/* Bowed Strings specific scalars */

/* Brass Swell specific scalars */

/* Choir specific scalars */

/* Choir category -> (va | vb<<4), 0=u 1=o 2=a 3=e 4=i: each note glides from va to vb.
   Matches the cue texts: hummed cues stay closed, 'ah' cues sing 'ah'. */
p1_cat_vowel_ab: .byte 0x21,0x00,0x55,0x55,0x31,0x23,0x32,0x00,0x21,0x40,0x55,0x22,0x43,0x34,0x22,0x21
/* gain of a held 'oo' (times p1_ch_oo_u), A2 (and below) to G5; above that it opens to 'ah' */
p1_ch_oo_g:  .byte 37, 41, 31, 45, 38, 45, 48, 51, 48, 43, 42, 43, 31, 33, 23, 27, 23, 23
             .byte 25, 29, 21, 24, 23, 27, 23, 25, 25, 32, 34, 35, 41, 53, 52, 87, 101


/* --- phys2 tables --- */
/* --- 8-Lane AVX2 Vector Tables (32-byte aligned) --- */
.balign 32
p2_v_3:         .float 3.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0
p2_v_4:         .float 4.0, 4.0, 4.0, 4.0, 4.0, 4.0, 4.0, 4.0

/* Supersaw (wave1==5) asymmetric zero-mean JP-8000 detune, drift rates, M/S pan */
p2_tbl_ss_det:     .long 0x00000000, 0x3E47AE14, 0xBE4C49BA, 0x3F0FDF3B, 0xBF0DD2F2, 0x3F7A5E35, 0xBF7DF3B6, 0x00000000
p2_tbl_ss_drf_inc: .long 0x00000000, 0x36CAB986, 0x3701530A, 0x372446E3, 0x375535E0, 0x377F274B, 0x379B89ED, 0x00000000
p2_tbl_ss_gm:      .long 0x3F266666, 0x3E74D163, 0x3E74D163, 0x3E558E22, 0x3E558E22, 0x3E2DD69D, 0x3E2DD69D, 0x00000000
p2_tbl_ss_gs:      .long 0x00000000, 0x3DDF6987, 0xBDDF6987, 0x3E1BAA5F, 0xBE1BAA5F, 0x3E2F616D, 0xBE2F616D, 0x00000000
/* Drone W1==5 center-anchored M/S pan (k=0 * 1.35, k=1..6 * 0.72) */
p2_tbl_drn_ss_gm:  .long 0x3F367A10, 0x3E4CFFCE, 0x3E4CFFCE, 0x3E32D099, 0x3E32D099, 0x3E118AE6, 0x3E118AE6, 0x00000000
p2_tbl_drn_ss_gs:  .long 0x00000000, 0x3DA0DB57, 0xBDA0DB57, 0x3DE02889, 0xBDE02889, 0x3DFC8C4B, 0xBDFC8C4B, 0x00000000

/* Organ 5-rank ratios & stops (+2 dB upper-rank mixture brilliance) */
p2_tbl_org_rat:    .long 0x3EFFDA28, 0x3F80189D, 0x3FFFCECF, 0x4040304A, 0x407FB455, 0x00000000, 0x00000000, 0x00000000
p2_tbl_org_base:   .long 0x3E75C28F, 0x3F333333, 0x3EB851EC, 0x3E800000, 0x3E3851EC, 0x00000000, 0x00000000, 0x00000000
p2_tbl_org_slope:  .long 0x3E23D70A, 0x3E0F5C29, 0x3F0A3D71, 0x3F28F5C3, 0x3F19999A, 0x00000000, 0x00000000, 0x00000000

/* Drone 6-partial evolving choir tables */
p2_tbl_drn_rat:    .long 0x40000D41, 0x403FE0C8, 0x40801C67, 0x409FDEE4, 0x40C035F9, 0x40DFC7B8, 0x00000000, 0x00000000
p2_tbl_drn_g:      .long 0x3EA3D70A, 0x3E8F5C29, 0x3E4CCCCD, 0x3E23D70A, 0x3DE147AE, 0x3D99999A, 0x00000000, 0x00000000
p2_tbl_drn_panl:   .long 0x3F8A3D71, 0x3F570A3D, 0x3F947AE1, 0x3F47AE14, 0x3F9C28F6, 0x3F3D70A4, 0x3F800000, 0x3F800000
p2_tbl_drn_panr:   .long 0x3F6B851F, 0x3F947AE1, 0x3F570A3D, 0x3F9C28F6, 0x3F47AE14, 0x3FA147AE, 0x3F800000, 0x3F800000
p2_tbl_drn_moff:   .long 0x00000000, 0x3E800000, 0x3F000000, 0x3E2E147B, 0x3F3AE148, 0x3ED1EB85, 0x00000000, 0x00000000
p2_tbl_drn_c1:     .float  1.0, 0.0, 1.0, 2.0, -1.0, 0.0, 0.0, 0.0
p2_tbl_drn_c2:     .float  0.0, 1.0, 1.0, 0.0,  1.0, 2.0, 0.0, 0.0

/* Arp Pulse 8-step dynamic accent table */
p2_tbl_arp_acc:    .long 0x3F570A3D, 0x3F428F5C, 0x3F6147AE, 0x3F3D70A4, 0x3F7AE148, 0x3F47AE14, 0x3F5C28F6, 0x3F3851EC

/* Engine 2 Bell/Glass 8 profiles x 5 modes (160 B + 160 B + 32 B + 32 B + 48 B) */
.balign 32
p2_bell_fm_rat:
    .long 0x40600000, 0x40800000, 0x401A827A, 0x4030624E
    .long 0x40600000, 0x40200000, 0x40E428F6, 0x4030624E
.balign 16
p2_bell_mode_rat:
    .long 0x400020C5, 0x4023F7CF, 0x40863D71, 0x40C47AE1, 0x4106B852  /* 0: Ice Crystal Chime */
    .long 0x400013A9, 0x40404189, 0x4087AE14, 0x40BB851F, 0x40FF5C29  /* 1: Celestial Glass Harp */
    .long 0x40001893, 0x4030624E, 0x40970A3D, 0x40CF5C29, 0x410D999A  /* 2: Crystal Singing Bowl */
    .long 0x40001D7E, 0x40149BA6, 0x4076E979, 0x40B7BE77, 0x40FD70A4  /* 3: Lead-Crystal Goblet */
    .long 0x3FBFCED9, 0x40001893, 0x4030A3D7, 0x4070E560, 0x40ACED91  /* 4: Orchestral Tubular Chime */
    .long 0x3F9837B5, 0x3FBFC84B, 0x40001062, 0x403FBE77, 0x4085EB85  /* 5: Cathedral Bronze Carillon */
    .float 3.65, 3.15, 7.26, 11.37, 14.14                              /* 6: Concert Celesta: measured steel bar */
    .long 0x3F98624E, 0x3FBFDF3B, 0x40001D7E, 0x40308312, 0x40824DD3  /* 7: Heroic Bronze Bell */
.balign 16
p2_bell_mode_gain:
    .long 0x3E8F5C29, 0x3ED70A3D, 0x3EB851EC, 0x3EAE147B, 0x3E8F5C29
    .long 0x3E99999A, 0x3ECCCCCD, 0x3EB33333, 0x3EA3D70A, 0x3E851EB8
    .long 0x3E8F5C29, 0x3ED70A3D, 0x3EB851EC, 0x3EA8F5C3, 0x3E8A3D71
    .long 0x3E8F5C29, 0x3EE147AE, 0x3EC28F5C, 0x3EB33333, 0x3E8F5C29
    .long 0x3E99999A, 0x3EC28F5C, 0x3EB851EC, 0x3EAE147B, 0x3E8F5C29
    .long 0x3E4CCCCD, 0x3EA3D70A, 0x3ECCCCCD, 0x3EB851EC, 0x3E99999A
    .float .06, .25, .50, .70, .45                                     /* celesta: no octave, a loud high click */
    .long 0x3E428F5C, 0x3EA3D70A, 0x3ECCCCCD, 0x3EC28F5C, 0x3E99999A
.balign 16
p2_mar_rat:     .float 4.0, 9.2, 9.2, 9.2, 9.2     /* a marimba bar is tuned to 4 times the fundamental */
p2_mar_gain:    .float .3, .06, 0, 0, 0
p2_mar_tau:     .float 0.025
p2_ep_rat:      .float 2.0, 3.0, 4.0, 4.0, 4.0     /* an electric piano's tine: near harmonics, the third strongest */
p2_ep_gain:     .float .4, .85, .3, 0, 0
p2_ep_dec:      .float 0.2
p2_xy_gain:     .float .006, 0, 0, 0, 0           /* recorded xylophones are all but pure: partial 2 at -50 dB, nothing at 4 and 6 */
p2_tb_gain:     .float .65, .3, .12, 0, 0         /* tubular bells: partial 2 nearly as strong as the strike note */
p2_bell_beat_hz:
    .long 0x3F147AE1, 0x3F8F5C29, 0x3FE147AE, 0x40147AE1  /* T2 */
    .long 0x3F51EB85, 0x3FB5C28F, 0x40028F5C, 0x401EB852  /* T3 */
p2_bell_stereo_c:  .long 0x3F6BBA86, 0x3F57775C, 0x3F48DBAA, 0x3F428B0C
p2_bell_stereo_s:  .long 0x3EC7AE14, 0xBF0A3D71, 0x3F1EB852, 0xBF266666
p2_bell_phi0:      .long 0x3E800000, 0xBE800000, 0x3E800000, 0xBE800000
p2_bell_tau_lo:    .float 7.0, 6.4
p2_bell_tau_md:    .float 4.6, 4.2
p2_bell_tau_hi:    .float 0.66, 0.72  /* upper modes ring; mallet noise uses env^8 */
p2_bell_mal_b:     .long 0x44E10000, 0x446D8000  /* 1800, 950 Hz */
p2_bell_mal_v:     .long 0x456D8000, 0x45354000  /* 3800, 2900 Hz */
p2_bell_mal_f0:    .long 0x3FE66666, 0x3FB33333  /* 1.8, 1.4 */
p2_bell_mal_hi:    .long 0x46147000, 0x45EA6000  /* 9500, 7500 Hz */
p2_bell_mal_k:     .long 0x3E851EB8, 0x3EB851EC  /* 0.26, 0.36 */
p2_bell_g_pr:      .long 0x3F5C28F6, 0x3F570A3D  /* 0.86, 0.84 */
p2_bell_g_fm:      .long 0x3EC28F5C, 0x3EE147AE  /* 0.38, 0.44 */
p2_bell_g_nm:      .long 0x3F75C28F, 0x3F6B851F  /* 0.96, 0.92 */
p2_bell_fm_b:      .long 0x3E0F5C29, 0x3E3851EC  /* 0.14, 0.18 */
p2_bell_fm_s:      .long 0x3F1EB852, 0x3F4CCCCD  /* 0.62, 0.80 */

/* Sub Pulse (tex 4) & Warm Bass (tex 13) transformer H2/H3/H4 gains & ratios */
.balign 16
p2_fc_sub_ov_g:    .long 0x3EF5C28F, 0x3E6147AE, 0x3E0F5C29, 0x00000000  /* 0.48, 0.22, 0.14, 0 */
p2_fc_wb_ov_g:     .long 0x3F2E147B, 0x3EAE147B, 0x3E6147AE, 0x00000000  /* 0.68, 0.34, 0.22, 0 */
p2_fc_sub_ov_r:    .long 0x40000000, 0x40400000, 0x40800000, 0x00000000  /* 2.0, 3.0, 4.0, 0 */

/* Hybrid Hit (tex 15) 5-mode anvil + Taiko + crack/dust */
.balign 16
p2_fc_hit_sub:     .long 0x42280000, 0x428C0000, 0x420C0000, 0x3F7E7B10  /* 42, 70, 35, sp_r8 (28ms) */
p2_fc_hit_rat5:    .long 0x3F800000, 0x3FB504F3, 0x4030624E, 0x4085C28F, 0x40ACED91
p2_fc_hit_g5:      .long 0x3E75C28F, 0x3E3851EC, 0x3E6147AE, 0x3E0F5C29, 0x3DCCCCCD
p2_fc_hit_panL5:   .long 0x3F800000, 0x3F800000, 0x3F8F5C29, 0x3F5C28F6, 0x3F933333
p2_fc_hit_panR5:   .long 0x3F800000, 0x3F800000, 0x3F6147AE, 0x3F91EB85, 0x3F59999A
p2_fc_hit_nz_a:    .long 0x3DA70BDE, 0x3EB7EAD5, 0x3E56F4EF, 0x3EEEDAA6, 0x3F113BEB /* 650,3400,1800,4800,6400 */

/* Noise Foley (tex 11) constants */
.balign 16
p2_fc_nz_inc:      .long 0x3635C0D0, 0x3692CCF7, 0x35FBA882, 0x00000000  /* 0.13, 0.21, 0.09 Hz / 48k */
p2_fc_nz_fc_k:     .long 0x43DC0000, 0x44DAC000, 0x3E99999A, 0x3EC28F5C  /* 440, 1750, k1=0.30, k2=0.38 */
p2_fc_nz_gr:       .long 0x3F7F1AA0, 0x438EDB6E, 0x3E0F5C29, 0x3E851EB8  /* 0.9965, 285.7143, 0.14, 0.26 */

/* Packed 2-lane SSE constants (Flute & Drone) */
.balign 16
p2_fc_fl_k12:      .long 0x3E2AAAAD, 0x3ED55556, 0x00000000, 0x00000000  /* [1/6.0, 1/2.4] */
p2_fc_drn_fr_vec:  .long 0x3F800000, 0x3F88F5C3, 0x3F800000, 0x3F88F5C3  /* [1.0, 1.07] */
p2_fc_drn_gmax:    .long 0x3EC28F5C, 0x3EC28F5C, 0x3EC28F5C, 0x3EC28F5C  /* [0.38, 0.38] */

/* Deduplicated Scalar Float32 Constants */
.balign 4


/* Deduplicated scalar constant aliases */
.equ fe_0, fc_0_f
.equ fe_1, fc_1_f
.equ fe_8, fc_8_f
.equ fe_n10, fc_n10
.equ fe_25, fc_25
.equ fe_20500, fc_20500
.equ fe_1_5, fc_1_5
.equ fe_070, fc_arp_trim
.equ fe_055, fc_055
.equ fe_040, fc_040_f
.equ fe_025, fc_025
.equ fe_010, fc_010_f
.equ fe_0020, fc_020_f
.equ fe_0012, fc_012_f
.equ fe_0002, fc_002_f
.equ fe_inv6, fc_1_6
.equ fe_inv12, fc_inv12
.equ fe_inv16, fc_inv16
.equ fe_inv24, fc_1_24
.equ fe_inv120, fc_inv120
.equ fe_inv48000, fc_inv48000
.equ fe_pi_96k, fc_pi_96k
.equ fe_inv2p23, fc_inv24
.equ fe_vib_drf_a, p2_fc_045
.equ fe_vib_v1, fe_045
.equ fe_vib_d1, fe_030
.equ p1_inv24_u, fc_inv24
.equ p1_1e_6, fe_1e6
.equ p1_1e_5, fc_steal_fl
.equ p1_1e_4, fe_0001_f
.equ p1_0001, fe_0001
.equ p1_00025, fe_00025
.equ p1_010, fc_010_f
.equ p1_012, fc_120_f
.equ p1_0125, fe_inv8
.equ p1_014, fe_014
.equ p1_022, fe_022
.equ p1_030, fe_030
.equ p1_035, fe_035
.equ p1_040, fc_040_f
.equ p1_045, fe_045
.equ p1_049, fe_049
.equ p1_055, fc_055
.equ p1_060, fe_060
.equ p1_070, fc_arp_trim
.equ p1_072, fe_vib_v0
.equ p1_075, fe_075
.equ p1_080, fc_080_f
.equ p1_125, fe_1_25
.equ p1_135, fe_1_35
.equ p1_150, fc_1_5
.equ p1_2_0, fe_2
.equ p1_3_0, fe_3
.equ p1_333, fe_3_33
.equ p1_4_0, fe_4
.equ p1_8_0, fc_8_f
.equ p1_inv6, fc_1_6
.equ p1_inv12, fc_inv12
.equ p1_inv14, fe_inv14
.equ p1_inv15, fc_inv15
.equ p1_inv16, fc_inv16
.equ p1_inv24, fc_1_24
.equ p1_inv96, fe_inv96
.equ p1_inv120, fc_inv120
.equ p1_inv48k, fc_inv48000
.equ p1_n10, fc_n10
.equ p1_u8_att, fe_u8_att
.equ p1_u8_k5, fe_u8_k5
.equ p1_0015, fe_hum_015
.equ p1_0020, fc_020_f
.equ p1_0030, fe_0030
.equ p1_e4_mk_t0, fe_036
.equ p1_e4_kt_oct, fc_1_24
.equ p1_e4_penv_a7, fc_inv120
.equ p1_str_dyn_e, p1_e4_mk_t7
.equ p1_str_ros_hifl, fe_tol_lr
.equ p1_str_g_cm, p1_e4_076
.equ p1_br_vel_sp, fe_lad_alpha
.equ p1_br_hi_slp, fc_25
.equ p1_br_side_sc, fe_1_35
.equ p1_br_out_trim, fe_lad_alpha
.equ p1_br_sub_dt0, p1_e4_penv_t0
.equ p1_br_ign_nz, p1_e4_1_4
.equ p1_br_penv_t, p1_br_b0_k
.equ p1_ch_3p2, p1_str_cb_sp
.equ p1_ch_jit_g, fe_svf_q2
.equ p1_ch_shim, p1_e4_penv_t7
.equ p1_ch_asp_w, p1_str_norm_ch
.equ p2_fc_nz_th_g, p1_br_side_hi
.equ p2_fc_arp_trim, p1_ch_oq_hi
.equ p2_fc_0, fc_0_f
.equ p2_fc_1e_6, fe_1e6
.equ p2_fc_1e_5, fc_steal_fl
.equ p2_fc_0001, fe_0001_f
.equ p2_fc_00025, fe_00025
.equ p2_fc_001, fe_0001
.equ p2_fc_005, fe_0005_s
.equ p2_fc_006, fe_tol_lr
.equ p2_fc_011, p1_0011
.equ p2_fc_012, fc_012_f
.equ p2_fc_016, p1_e4_0016
.equ p2_fc_018, p1_e4_penv_t7
.equ p2_fc_02, fc_020_f
.equ p2_fc_025, p1_ch_0025
.equ p2_fc_03, fe_0030
.equ p2_fc_05, p1_inv20
.equ p2_fc_06, p1_006
.equ p2_fc_065, p1_str_bd_lo
.equ p2_fc_08, p1_008
.equ p2_fc_10, fc_010_f
.equ p2_fc_12, fc_120_f
.equ p2_fc_125, fe_inv8
.equ p2_fc_14, fe_014
.equ p2_fc_15, p1_br_ign_sub
.equ p2_fc_18, p1_018
.equ p2_fc_20, p1_020
.equ p2_fc_22, fe_022
.equ p2_fc_24, p1_br_b0_k
.equ p2_fc_25, fc_025
.equ p2_fc_26, p1_ch_oq_sp
.equ p2_fc_30, fe_030
.equ p2_fc_32, p1_e4_mk_t7
.equ p2_fc_34, p1_034
.equ p2_fc_35, fe_035
.equ p2_fc_36, fe_036
.equ p2_fc_37, p1_ch_037
.equ p2_fc_40, fc_040_f
.equ p2_fc_42, p1_br_pan_lo
.equ p2_fc_44, p1_044
.equ p2_fc_45, fe_045
.equ p2_fc_46, p1_str_nyq_f1
.equ p2_fc_49, fe_049
.equ p2_fc_50, fe_050
.equ p2_fc_55, fc_055
.equ p2_fc_60, fe_060
.equ p2_fc_62, fe_062
.equ p2_fc_65, p1_065
.equ p2_fc_68, p1_str_dyn_v
.equ p2_fc_70, fc_arp_trim
.equ p2_fc_72, fe_vib_v0
.equ p2_fc_75, fe_075
.equ p2_fc_80, fc_080_f
.equ p2_fc_85, p1_085
.equ p2_fc_86, p1_086
.equ p2_fc_88, p1_str_norm_tu
.equ p2_fc_90, fe_lad_alpha
.equ p2_fc_95, p1_095
.equ p2_fc_1, fc_1_f
.equ p2_fc_112, p1_112
.equ p2_fc_115, fe_vib_d0
.equ p2_fc_120, fe_lad_k1
.equ p2_fc_1_25, fe_1_25
.equ p2_fc_136, p1_ch_rt_hi
.equ p2_fc_140, p1_e4_1_4
.equ p2_fc_sqrt2, fe_sqrt2
.equ p2_fc_150, fc_1_5
.equ p2_fc_2, fe_2
.equ p2_fc_3, fe_3
.equ p2_fc_320, p1_str_cb_sp
.equ p2_fc_6, fe_6
.equ p2_fc_8, fc_8_f
.equ p2_fc_16667, p1_inv006
.equ p2_fc_45_f, fe_45
.equ p2_fc_150_f, p1_e4_150
.equ p2_fc_n4, fe_n4
.equ p2_fc_pi_48k, p1_br_pi_48k
.equ p2_fc_inv255, fe_inv255

/* ================================================================== */
/* Zero-Initialized State (.bss)                                      */
/* ================================================================== */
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
dsp_fc:         .zero 40 * 4

.balign 32
.globl mix_buf
mix_buf:        .zero MIX_BUF_FRAMES * 8
.balign 32
    .globl dsp_voices
dsp_voices:     .zero 16 * V_SIZE
dsp_e4x:        .zero 16 * V_SIZE    /* piano/harp partials 9..56: 6 banks of (phase[8], amp[8]) per voice */
.balign 32
p_ss_ratios:    .zero 32
.balign 32
p_base:         .zero 256
.balign 32
p_prev:
p_prev_res_k:   .zero 4
p_prev_drv_g:   .zero 4
p_prev_osc2_g:  .zero 4
p_prev_sub_g:   .zero 4
p_prev_noise_g: .zero 4
p_prev_fm_idx:  .zero 4
p_prev_dirty:   .zero 4
                .zero 4
    .globl dsp_cur_preset
dsp_cur_preset: .zero PRESET_SIZE
dsp_preset:     .zero 8
dsp_macro_offs: .zero 8
dsp_mac_tgt:    .zero 32
dsp_mac_cur:    .zero 32
dsp_mac_dirty:  .zero 4
dsp_has_rend:   .zero 4
dsp_steal_lr:   .zero 8
dsp_tail:       .zero 4
dsp_rng:        .zero 4
    .globl dsp_bend_tgt
dsp_bend_tgt:   .zero 4      /* pitch ratio - 1, so zeroed memory means no bend */
dsp_bend_cur:   .zero 4
dsp_bend_step:  .zero 4
    .globl dsp_swell_tgt
.globl dsp_reed
dsp_reed:       .zero 4      /* song voices: 0 none, 1 oboe, 2 clarinet, 3 sax, 4 tuba, 5 accordion, 6 harmonica (flute texture), 7 marimba, 8 electric piano, 9 xylophone, 10 tubular bells (bell texture), 11 synth lead, 12 muted trumpet, 13 trombone, 14 contrabass, 15 violin */
dsp_swell_tgt:  .zero 4      /* 0..1: how far the player leans into held strings, brass, choir and flute */
dsp_swell_cur:  .zero 4
dsp_swell_step: .zero 4
    .globl dsp_expr_tgt, dsp_half_on
dsp_expr_tgt:   .zero 4      /* how much expression (CC11) takes off: 0 = nothing */
dsp_expr_cur:   .zero 4
dsp_half_on:    .zero 4      /* half pedal: dampers only brush the strings */
dsp_half_set:   .zero 4      /* voices released that way */
dsp_trem_ph:    .zero 4
.balign 8
dsp_last_on:    .zero 8      /* the voice of the latest note */
dsp_leg_duck:   .zero 8      /* legato pair: the voice being left, if it was the latest note */
dsp_leg_old:    .zero 8      /* legato pair: the voice being left (0 = none) */
dsp_leg_new:    .zero 8      /* ... and the one that took over */
.balign 8
vq_ptr:         .zero 4 * 8     /* voices waiting to nest into the current filter batch */
lad_ctx:        .zero 4 * 32    /* {VR_OS buffer, fe_blk, voice + V_BIAS, pad} per pending filter */
vq_n:           .zero 4
lad_n:          .zero 4

/* ================================================================== */
/* PART 1: Shared AVX2 + FMA Math Helpers (rbp-independent except     */
/*         dsp_par_eval which preserves exact fx.s ABI!)              */
/* ================================================================== */
.section .text

.globl dsp_par_eval
dsp_par_eval:
    vmovss xmm4, [rbp + DC_01] ; vmovss xmm5, [rbp + DC_I255] ; xor eax, eax
.Lpe_m:
    movsx r9d, BYTE PTR [r8 + rax] ; vcvtsi2ss xmm0, xmm0, r9d ; vmulss xmm0, xmm0, xmm4
    vmovss [rcx + rax*4], xmm0 ; inc eax ; cmp eax, 8 ; jb .Lpe_m
    jmp .Lpe_core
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

.Lexp_neg:
    vmaxss xmm0, xmm0, [rip + fc_n10] ; vminss xmm0, xmm0, [rip + fc_0_f]
    vmulss xmm1, xmm0, [rip + fc_inv16]
    vmovss xmm0, [rip + fc_inv120]
    vfmadd213ss xmm0, xmm1, [rip + fc_1_24]
    vfmadd213ss xmm0, xmm1, [rip + fc_1_6]
    vfmadd213ss xmm0, xmm1, [rip + v_half]
    vfmadd213ss xmm0, xmm1, [rip + v_one]
    vfmadd213ss xmm0, xmm1, [rip + v_one]
    vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, xmm0
    vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, xmm0 ; ret

dsp_phase_ramp8:
    vmovss xmm2, [rdi] ; vbroadcastss ymm1, xmm0 ; vbroadcastss ymm3, xmm2
    vfmadd231ps ymm3, ymm1, [rip + v_ramp07]
    vroundps ymm0, ymm3, 9 ; vsubps ymm0, ymm3, ymm0
    vfmadd231ss xmm2, xmm1, [rip + fc_8_f] ; vroundss xmm3, xmm2, xmm2, 9 ; vsubss xmm2, xmm2, xmm3
    vmovss [rdi], xmm2 ; ret

dsp_phase_ramp8_q:
    vmovss xmm2, [rdi] ; vbroadcastss ymm3, xmm2
    vbroadcastss ymm0, xmm0 ; vfmadd231ps ymm3, ymm0, [rip + v_ramp07]
    vfmadd231ss xmm2, xmm0, [rip + fc_8_f]
    vbroadcastss ymm0, xmm1 ; vfmadd231ps ymm3, ymm0, [rip + fe_v_quad07]
    vfmadd231ss xmm2, xmm0, [rip + fe_28]
    vroundps ymm0, ymm3, 9 ; vsubps ymm0, ymm3, ymm0
    vroundss xmm3, xmm2, xmm2, 9 ; vsubss xmm2, xmm2, xmm3
    vmovss [rdi], xmm2 ; ret

dsp_sin_ramp8:
    call dsp_phase_ramp8
.globl dsp_sin8
dsp_sin8:
    vaddps ymm0, ymm0, [rip + v_qtr] ; vroundps ymm2, ymm0, 9 ; vsubps ymm0, ymm0, ymm2
    vaddps ymm0, ymm0, ymm0 ; vsubps ymm0, ymm0, [rip + v_one]
    vandps ymm0, ymm0, [rip + v_abs_mask] ; vmovaps ymm1, [rip + v_half] ; vsubps ymm0, ymm1, ymm0
    vmulps ymm1, ymm0, ymm0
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
.Le2_hi: vmovss xmm0, [rip + fe_19000] ; ret

dsp_tan_x:
    vmaxss xmm0, xmm0, [rip + fc_0_f] ; vminss xmm0, xmm0, [rip + fe_sqrt2] ; vmulss xmm1, xmm0, xmm0
    vmovss xmm2, [rip + fe_105] ; vfnmadd231ss xmm2, xmm1, [rip + fe_10] ; vmulss xmm2, xmm2, xmm0
    vmovss xmm3, [rip + fe_105] ; vfnmadd231ss xmm3, xmm1, [rip + fe_45] ; vfmadd231ss xmm3, xmm1, xmm1
    vdivss xmm0, xmm2, xmm3 ; ret

dsp_blep4_v:
    vmovaps ymm7, [rip + v_one] ; vaddps ymm6, ymm7, ymm7 ; vxorps ymm3, ymm3, ymm3
    vmulps ymm4, ymm0, ymm2
    vsubps ymm5, ymm6, ymm4 ; vmaxps ymm5, ymm5, ymm3 ; vmulps ymm5, ymm5, ymm5 ; vmulps ymm5, ymm5, ymm5
    vsubps ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3 ; vmulps ymm4, ymm4, ymm4 ; vmulps ymm4, ymm4, ymm4
    vaddps ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm5, ymm5, ymm4
    vsubps ymm4, ymm7, ymm0 ; vmulps ymm4, ymm4, ymm2
    vsubps ymm0, ymm6, ymm4 ; vmaxps ymm0, ymm0, ymm3 ; vmulps ymm0, ymm0, ymm0 ; vmulps ymm0, ymm0, ymm0
    vsubps ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3 ; vmulps ymm4, ymm4, ymm4 ; vmulps ymm4, ymm4, ymm4
    vaddps ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm0, ymm0, ymm4
    vsubps ymm0, ymm0, ymm5 ; vbroadcastss ymm3, [rip + fc_inv12] ; vmulps ymm0, ymm0, ymm3 ; ret

dsp_wave8:
    test eax, eax ; jz dsp_sin8 ; cmp eax, 1 ; je .Lw8_tri ; cmp eax, 3 ; je .Lw8_sq
    cmp eax, 4 ; je .Lw8_pu ; cmp eax, 6 ; je .Lw8_hol ; cmp eax, 7 ; je .Lw8_ssq
.Lw8_saw:
    vmovaps ymm8, ymm0 ; call dsp_blep4_v
    vaddps ymm8, ymm8, ymm8 ; vsubps ymm8, ymm8, [rip + v_one] ; vsubps ymm0, ymm8, ymm0 ; ret
.Lw8_tri:
    vmovaps ymm8, ymm0 ; vmovaps ymm10, ymm1 ; vmovaps ymm11, ymm2
    vaddps ymm0, ymm8, [rip + v_qtr] ; vroundps ymm3, ymm0, 9 ; vsubps ymm12, ymm0, ymm3
    vaddps ymm0, ymm12, ymm12 ; vsubps ymm0, ymm0, [rip + v_one] ; vandps ymm0, ymm0, [rip + v_abs_mask]
    vmovaps ymm9, [rip + v_one] ; vsubps ymm9, ymm9, ymm0 ; vsubps ymm9, ymm9, ymm0
    vmovaps ymm0, ymm12 ; call dsp_blamp4_v ; vmovaps ymm12, ymm0
    vaddps ymm0, ymm8, [rip + v_half] ; vaddps ymm0, ymm0, [rip + v_qtr]
    vroundps ymm3, ymm0, 9 ; vsubps ymm0, ymm0, ymm3 ; vmovaps ymm2, ymm11
    call dsp_blamp4_v ; vsubps ymm12, ymm12, ymm0
    vbroadcastss ymm1, [rip + fc_025] ; vsubps ymm1, ymm1, ymm10
    vbroadcastss ymm2, [rip + fc_1_33] ; vmulps ymm1, ymm1, ymm2
    vxorps ymm3, ymm3, ymm3 ; vmaxps ymm1, ymm1, ymm3 ; vminps ymm1, ymm1, [rip + v_one]
    vmulps ymm10, ymm10, ymm1 ; vbroadcastss ymm2, [rip + fc_8_f] ; vmulps ymm10, ymm10, ymm2
    vfmadd231ps ymm9, ymm12, ymm10 ; vmovaps ymm0, ymm9 ; ret
.Lw8_sq: vmovaps ymm9, [rip + v_half] ; vmovaps ymm11, ymm9 ; jmp .Lw8_pw
.Lw8_pu: vmovaps ymm9, [rip + v_qtr] ; vmovaps ymm11, [rip + v_one] ; vsubps ymm11, ymm11, ymm9
.Lw8_pw:
    vmovaps ymm8, ymm0 ; vmovaps ymm10, ymm2
    vaddps ymm12, ymm0, ymm11 ; vroundps ymm4, ymm12, 9 ; vsubps ymm12, ymm12, ymm4
    call dsp_blep4_v ; vmovaps ymm11, ymm0 ; vmovaps ymm0, ymm12 ; vmovaps ymm2, ymm10 ; call dsp_blep4_v
    vcmpps ymm4, ymm8, ymm9, 1 ; vmovaps ymm6, [rip + v_one] ; vxorps ymm5, ymm6, [rip + v_sign_mask]
    vblendvps ymm5, ymm5, ymm6, ymm4 ; vaddps ymm5, ymm5, ymm11 ; vsubps ymm0, ymm5, ymm0 ; ret
.Lw8_ssq:
    vmovaps ymm8, ymm0 ; vmovaps ymm10, ymm2 ; call dsp_blep4_v ; vmovaps ymm9, ymm0
    vaddps ymm0, ymm8, [rip + v_half] ; vroundps ymm4, ymm0, 9 ; vsubps ymm0, ymm0, ymm4
    vmovaps ymm2, ymm10 ; call dsp_blep4_v ; vmovaps ymm11, ymm0
    vaddps ymm4, ymm8, ymm8 ; vsubps ymm4, ymm4, [rip + v_one] ; vsubps ymm4, ymm4, ymm9
    vcmpps ymm5, ymm8, [rip + v_half], 1 ; vmovaps ymm6, [rip + v_one] ; vxorps ymm7, ymm6, [rip + v_sign_mask]
    vblendvps ymm5, ymm7, ymm6, ymm5 ; vaddps ymm5, ymm5, ymm9 ; vsubps ymm5, ymm5, ymm11
    vaddps ymm0, ymm4, ymm5 ; vmulps ymm0, ymm0, [rip + v_half] ; ret
.Lw8_hol:
    vmovaps ymm8, ymm0 ; call dsp_sin8 ; vmovaps ymm9, ymm0
    vaddps ymm0, ymm8, ymm8 ; call dsp_sin8
    vbroadcastss ymm1, [rip + fc_040_f] ; vbroadcastss ymm2, [rip + fc_080_f]
    vmulps ymm0, ymm0, ymm1 ; vfmadd231ps ymm0, ymm9, ymm2 ; ret

.Lnext_rng:
    imul eax, [r15 + V_RNG], 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    shr eax, 8 ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv24] ; vsubss xmm0, xmm0, [rip + v_one] ; ret

.Lwhite8:
    mov eax, [r15 + V_RNG] ; imul eax, eax, 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    vmovd xmm2, eax ; vpbroadcastd ymm2, xmm2 ; vpxor ymm2, ymm2, [rip + v_lcg_s]
    vpmulld ymm2, ymm2, [rip + v_lcg_m] ; vpaddd ymm2, ymm2, [rip + v_lcg_a]
    vpsrld ymm0, ymm2, 8 ; vcvtdq2ps ymm0, ymm0
    vbroadcastss ymm3, [rip + fc_inv24] ; vfmsub213ps ymm0, ymm3, [rip + v_one] ; ret

.Lhsum8:
    vextractf128 xmm5, ymm4, 1 ; vaddps xmm4, xmm4, xmm5 ; vhaddps xmm4, xmm4, xmm4 ; vhaddps xmm4, xmm4, xmm4 ; ret

.Lbody_eq_bands:
    test r9d, r9d ; jle .Lbq_ret
    lea r10d, [r9*4] ; xor r11d, r11d
.Lbq_b:
    mov eax, r11d ; shl eax, 4
    vmovq xmm8,  QWORD PTR [rdi + rax]
    vmovq xmm9,  QWORD PTR [rdi + rax + 8]
    vbroadcastss xmm10, [rsi + rax]
    vbroadcastss xmm11, [rsi + rax + 4]
    vbroadcastss xmm12, [rsi + rax + 8]
    vbroadcastss xmm13, [rsi + rax + 12]
    xor eax, eax
.Lbq_s:
    cmp eax, r10d ; jae .Lbq_bd
    vmovss xmm0, [rcx + rax] ; vinsertps xmm0, xmm0, [r8 + rax], 0x10
    vsubps xmm3, xmm0, xmm9
    vmulps xmm5, xmm8, xmm10 ; vfmadd231ps xmm5, xmm3, xmm11
    vmovaps xmm6, xmm9 ; vfmadd231ps xmm6, xmm8, xmm11 ; vfmadd231ps xmm6, xmm3, xmm12
    vaddps xmm7, xmm5, xmm5 ; vsubps xmm8, xmm7, xmm8
    vaddps xmm7, xmm6, xmm6 ; vsubps xmm9, xmm7, xmm9
    vfmadd231ps xmm0, xmm5, xmm13
    vmovss [rcx + rax], xmm0 ; vextractps [r8 + rax], xmm0, 1
    add eax, 4 ; jmp .Lbq_s
.Lbq_bd:
    mov eax, r11d ; shl eax, 4
    vmovq QWORD PTR [rdi + rax], xmm8
    vmovq QWORD PTR [rdi + rax + 8], xmm9
    inc r11d ; cmp r11d, edx ; jb .Lbq_b
.Lbq_ret:
    ret

.Lp2_mix_o2:
    vucomiss xmm0, [rip + fc_0_f] ; jbe .Lm2_ret
    vmovaps xmm13, xmm0
    lea rdi, [r15 + V_PH2] ; vmovss xmm0, [r14 + VR_DT2] ; vmovss xmm1, [r14 + VR_DDT2]
    call dsp_phase_ramp8_q
    vbroadcastss ymm1, [r14 + VR_DT2] ; vbroadcastss ymm2, [r14 + VR_IDT2]
    mov eax, [rbx + PO_WAVE2] ; cmp eax, 5 ; jne .Lm2_w ; mov eax, 2
.Lm2_w:
    call dsp_wave8
    vbroadcastss ymm1, xmm13
    vfmadd231ps ymm14, ymm0, ymm1 ; vfmadd231ps ymm15, ymm0, ymm1
.Lm2_ret: ret

.Lp2_mix_sub:
    vucomiss xmm0, [rip + p2_fc_1e_5] ; jbe .Lms_ret
    vbroadcastss ymm6, xmm0
    vmovss xmm0, [r14 + VR_DT1] ; vmulss xmm0, xmm0, [rip + v_half]
    vmovss xmm1, [r14 + VR_DDT1] ; vmulss xmm1, xmm1, [rip + v_half]
    lea rdi, [r15 + V_PH_SUB] ; call dsp_phase_ramp8_q ; call dsp_sin8
    vfmadd231ps ymm14, ymm0, ymm6 ; vfmadd231ps ymm15, ymm0, ymm6
.Lms_ret: ret

.Lp2_cheb4:
    call dsp_sin8
    vmovaps ymm4, ymm0 ; vmulps ymm5, ymm4, ymm4
    vaddps ymm6, ymm5, ymm5 ; vsubps ymm6, ymm6, [rip + v_one]
    vmovaps ymm7, [rip + p2_v_3] ; vfnmadd231ps ymm7, ymm5, [rip + p2_v_4] ; vmulps ymm7, ymm7, ymm4
    vmulps ymm8, ymm6, ymm6 ; vaddps ymm8, ymm8, ymm8 ; vsubps ymm8, ymm8, [rip + v_one]
    vbroadcastss ymm1, [rdi]     ; vfmadd231ps ymm4, ymm6, ymm1
    vbroadcastss ymm1, [rdi + 4] ; vfmadd231ps ymm4, ymm7, ymm1
    vbroadcastss ymm1, [rdi + 8] ; vfmadd231ps ymm4, ymm8, ymm1
    vmovaps ymm0, ymm4 ; ret

/* Add harmonics H5..H12 of V_PH1 to ymm4 by Chebyshev recurrence.
 * xmm8 = H5 gain, xmm7 = H(n+1)/H(n), xmm12 = dt; clobbers ymm0..ymm3, ymm5, ymm6, ymm8, ymm9, ecx */
.Lp2_cheb_hi:
    vmovups ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vaddps ymm9, ymm0, ymm0                                       /* 2x */
    vmulps ymm5, ymm9, ymm0 ; vsubps ymm5, ymm5, [rip + v_one]    /* T2 */
    vmovaps ymm6, ymm0 ; vfmsub231ps ymm6, ymm9, ymm5             /* T3 */
    mov ecx, 3
    vucomiss xmm12, [rip + p2_nyq_free] ; ja .Lch_hi
.Lch_lo:                                                          /* H12 below 0.36 fs: no taper needed */
    inc ecx
    vmovaps ymm1, ymm6 ; vfmsub213ps ymm6, ymm9, ymm5 ; vmovaps ymm5, ymm1
    cmp ecx, 5 ; jb .Lch_lo
    vbroadcastss ymm3, xmm8 ; vfmadd231ps ymm4, ymm6, ymm3
    vmulss xmm8, xmm8, xmm7
    cmp ecx, 12 ; jb .Lch_lo
    ret
.Lch_hi:
    inc ecx
    vmovaps ymm1, ymm6 ; vfmsub213ps ymm6, ymm9, ymm5 ; vmovaps ymm5, ymm1   /* T(n) = 2x T(n-1) - T(n-2) */
    cmp ecx, 5 ; jb .Lch_hi
    vcvtsi2ss xmm2, xmm2, ecx ; vmulss xmm2, xmm2, xmm12 ; call .Lp2_nyq44
    vmulss xmm3, xmm3, xmm8 ; vbroadcastss ymm3, xmm3 ; vfmadd231ps ymm4, ymm6, ymm3
    vmulss xmm8, xmm8, xmm7
    cmp ecx, 12 ; jb .Lch_hi
    ret

/* Shared scalar TPT-SVF coeff build: xmm0=g, xmm1=k -> xmm3=a1, xmm4=a2, xmm5=a3 (clobbers xmm2..xmm5) */
.Ltpt_svf_coef:
    vaddss xmm2, xmm0, xmm1 ; vfmadd213ss xmm2, xmm0, [rip + v_one]
    vmovss xmm3, [rip + v_one] ; vdivss xmm3, xmm3, xmm2
    vmulss xmm4, xmm0, xmm3 ; vmulss xmm5, xmm0, xmm4 ; ret

/* Shared Organ/Flute Nyquist tapers: .Lp2_nyq45(xmm2=dt -> xmm2), .Lp2_nyq44(xmm2=dt -> xmm3) */
.Lp2_nyq45:
    vmovss xmm3, [rip + p2_fc_45] ; vsubss xmm2, xmm3, xmm2 ; vmulss xmm2, xmm2, [rip + p2_fc_14286]
    vmaxss xmm2, xmm2, [rip + fc_0_f] ; vminss xmm2, xmm2, [rip + fc_1_f] ; ret
.Lp2_nyq44:
    vmovss xmm3, [rip + p2_fc_44] ; vsubss xmm3, xmm3, xmm2 ; vmulss xmm3, xmm3, [rip + p2_fc_1250]
    vmaxss xmm3, xmm3, [rip + fc_0_f] ; vminss xmm3, xmm3, [rip + fc_1_f] ; ret

/* ================================================================== */
/* PART 2: Filter, NL ADAA1 & Zero-Zipper Modulation (filtenv)        */
/* ================================================================== */
.Lfe_calc_glr:
    vmaxss xmm0, xmm0, [rip + fe_n4]
    vminss xmm0, xmm0, [rip + fe_4]
    call dsp_exp2
    vmulss xmm0, xmm0, [rbx + PO_CUTOFF_HZ]
    vmulss xmm0, xmm0, [r15 + V_KT_MUL]
    vmaxss xmm0, xmm0, [rip + fe_25]
    vminss xmm0, xmm0, [rip + fe_20500]
    vmovaps xmm5, xmm0                      /* save fc_hz */
    vmulss xmm0, xmm0, [rip + fe_pi_96k]
    call dsp_tan_x
    vmaxss xmm0, xmm0, [rip + fe_gmin]
    vminss xmm0, xmm0, [rip + fe_gmax]
    vmovaps xmm1, xmm0
    cmp DWORD PTR [rbx + PO_ENGINE], 5
    je .Lfe_glr_eq
    /* Smooth 250..500 Hz mono-lock ramp: exact bit-for-bit gL==gR for fc <= 250 Hz! */
    vsubss xmm2, xmm5, [rip + fe_250]
    vmaxss xmm2, xmm2, [rip + fe_0]
    vmulss xmm2, xmm2, [rip + fe_0004]
    vminss xmm2, xmm2, [rip + fe_1]
    vmulss xmm2, xmm2, [rsi + VF_LR_SKEW]
    vmovss xmm3, [rip + fe_1]
    vsubss xmm4, xmm3, xmm2                 /* 1 - d */
    vaddss xmm3, xmm3, xmm2                 /* 1 + d */
    vmulss xmm0, xmm0, xmm4                 /* g_L */
    vmulss xmm1, xmm1, xmm3                 /* g_R */
    vmaxss xmm0, xmm0, [rip + fe_gmin] ; vminss xmm0, xmm0, [rip + fe_gmax]
    vmaxss xmm1, xmm1, [rip + fe_gmin] ; vminss xmm1, xmm1, [rip + fe_gmax]
.Lfe_glr_eq:
    ret


.globl dsp_drv_norm
dsp_drv_norm:
dsp_fe_drv_norm:
    vmaxss xmm0, xmm0, [rip + fe_0001]
    vmulss xmm5, xmm0, [rip + fe_sqrt2_3]       /* drv_eff = sqrt(2/3)*drv_raw */
    vmulss xmm1, xmm0, [rip + fe_010]
    vminss xmm1, xmm1, [rip + fe_022]           /* b = min(0.10*drv_raw, 0.22) */
    vmulss xmm2, xmm1, xmm1
    vaddss xmm2, xmm2, [rip + fe_1]             /* 1 + b^2 */
    vsqrtss xmm3, xmm2, xmm2                    /* sqrt(1 + b^2) */
    vmulss xmm0, xmm2, xmm3                     /* (1 + b^2)^(3/2) */
    vdivss xmm0, xmm0, xmm5                     /* norm */
    ret

/* void dsp_fe_apply_params_filt_drv(void *p_base [rdi], float reso [xmm0], float drv_raw [xmm1]) */
dsp_fe_apply_params_filt_drv:
    lea rcx, [rdi + PO_BIAS]
    /* Resonance: FTYPE 0 (LP24 ladder) vs FTYPE 1..4 (SEM SVF w/ r^4 Q boost) */
    mov eax, [rcx + PO_FTYPE]
    test eax, eax
    jnz .Laf_svf
    vmulss xmm2, xmm0, [rip + fe_lad_k2]
    vaddss xmm2, xmm2, [rip + fe_lad_k1]
    vmulss xmm0, xmm0, xmm2
    vminss xmm0, xmm0, [rip + fe_lad_kmax]
    jmp .Laf_rst
.Laf_svf:
    vmulss xmm0, xmm0, xmm0                     /* r^2 */
    vmovss xmm2, [rip + fe_svf_q2]              /* 4.50 */
    vfmadd213ss xmm2, xmm0, [rip + fe_svf_q1]   /* 1.65 + 4.50*r^2 */
    vfmadd213ss xmm0, xmm2, [rip + fe_svf_q0]   /* Q = 0.7071 + r^2*(1.65 + 4.50*r^2) */
    vmovss xmm2, [rip + fe_1]
    vdivss xmm0, xmm2, xmm0                     /* k = 1/Q */
    vmovss xmm2, [rip + fe_010]
    cmp eax, 1
    je .Laf_rmin
    vmovss xmm2, [rip + fe_014]
.Laf_rmin:
    vmaxss xmm0, xmm0, xmm2
.Laf_rst:
    vmovss [rcx + PO_RES_K], xmm0

    /* Algebraic ADAA1 drive parameters */
    vmaxss xmm1, xmm1, [rip + fe_0001]
    vmulss xmm5, xmm1, [rip + fe_sqrt2_3]
    vmovss [rcx + PO_DRV_G], xmm5               /* drv_eff */
    vmulss xmm2, xmm1, [rip + fe_010]
    vminss xmm2, xmm2, [rip + fe_022]
    vmovss [rcx + PO_DRV_BIAS], xmm2            /* bias */
    vmulss xmm3, xmm2, xmm2
    vaddss xmm3, xmm3, [rip + fe_1]             /* 1 + b^2 */
    vsqrtss xmm4, xmm3, xmm3                    /* sqrt(1 + b^2) */
    vdivss xmm0, xmm2, xmm4
    vmovss [rcx + PO_DRV_TB], xmm0              /* f(bias) */
    vmulss xmm0, xmm3, xmm4
    vdivss xmm0, xmm0, xmm5
    vmovss [rcx + PO_DRV_NORM], xmm0            /* exact norm */
    ret

/* ================================================================== */
/* 3. dsp_fe_snap_p_prev(const void *p_base [rdi], int dirty [esi])   */
/*    Snapshots live-ramped p_base fields into .bss p_prev[0..20]     */
/*    and updates p_prev_dirty.                                       */
/* ================================================================== */
dsp_fe_snap_p_prev:
    lea rcx, [rdi + PO_BIAS]
    mov eax, [rcx + PO_RES_K]   ; mov [rip + p_prev_res_k], eax
    mov eax, [rcx + PO_DRV_G]   ; mov [rip + p_prev_drv_g], eax
    mov eax, [rcx + PO_OSC2_G]  ; mov [rip + p_prev_osc2_g], eax
    mov eax, [rcx + PO_SUB_G]   ; mov [rip + p_prev_sub_g], eax
    mov eax, [rcx + PO_NOISE_G] ; mov [rip + p_prev_noise_g], eax
    mov eax, [rcx + PO_FM_IDX]  ; mov [rip + p_prev_fm_idx], eax
    mov [rip + p_prev_dirty], esi
    ret

dsp_fe_note_on:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp
    and rsp, -32
    sub rsp, 96
    mov [rsp + 0], rax                      /* old_rsp */
    mov [rsp + 8], r8                       /* dsp_rng_ptr */

    /* Clamp note [0..127] -> r12d, vel [1..127] -> r13d, active_cnt -> r14d */
    xor eax, eax
    cmp edx, 0 ; cmovl edx, eax
    mov eax, 127
    cmp edx, 127 ; cmovg edx, eax
    mov r12d, edx

    mov eax, 1
    cmp ecx, 1 ; cmovl ecx, eax
    mov eax, 127
    cmp ecx, 127 ; cmovg ecx, eax
    mov r13d, ecx
    mov r14d, r9d

    /* Zero entire 512-B voice struct (zeros VF_WS_XPREV, VE_AMP_PREV, 384..447, etc.) */
    lea rbx, [rsi + PO_BIAS]
    lea r15, [rdi + V_BIAS]
    lea rbp, [rdi + VF_BIAS]
    xor eax, eax
    mov ecx, V_SIZE / 8
    rep stosq
    lea rdi, [rip + dsp_c64 + 128]

    /* Header: ACTIVE=1, STAGE=1, GATE=1, NOTE=note */
    mov DWORD PTR [r15 + V_ACTIVE], 0x00010101
    mov [r15 + V_NOTE], r12b

    /* Deterministic per-voice RNG seed + random V_PH1 & V_AUX[0..6] */
    mov r8, [rsp + 8]
    mov eax, [r8]
    imul eax, eax, 1664525
    add eax, 1013904223
    or eax, 1
    mov [r15 + V_RNG], eax
    /* Draw V_PH1 */
    imul eax, eax, 1664525 ; add eax, 1013904223
    mov edx, eax ; shr edx, 16 ; and edx, 255
    vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rdi + 52]
    vmovss [r15 + V_PH1], xmm0
    /* Draw 7 supersaw phases into V_AUX[0..6] */
    xor ecx, ecx
.Lno_ss_rp:
    imul eax, eax, 1664525 ; add eax, 1013904223
    mov edx, eax ; shr edx, 16 ; and edx, 255
    vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rdi + 52]
    vmovss [r15 + V_AUX + rcx*4], xmm0
    inc ecx ; cmp ecx, 7 ; jb .Lno_ss_rp
    mov [r8], eax                           /* persist updated global dsp_rng */

    mov ecx, [rbx + PO_ENGINE]
    mov [rsp + 32], ecx                     /* save engine */

    /* Quadrature phase initialization (r1-presets + r1-env-expr Blueprint B) */
    cmp ecx, 2
    jne .Lno_quad
    mov QWORD PTR [r15 + V_PH1], 0          /* FM: exact zero-phase start */
    mov QWORD PTR [r15 + V_PH3], 0
    jmp .Lno_ph_dn
.Lno_quad:
    vmovss xmm0, [r15 + V_PH1]
    /* V_PH_SUB = frac(0.5 * V_PH1) */
    vmulss xmm1, xmm0, [rdi - 120]
    vmovss [r15 + V_PH_SUB], xmm1
    /* V_PH2 = frac(V_PH1 + 0.25) (+90 deg quadrature: zero mono null!) */
    vaddss xmm1, xmm0, [rdi - 116]
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_PH2], xmm1
    /* V_PH3 = frac(V_PH1 + 0.125) (+45 deg symmetric companion L) */
    vaddss xmm1, xmm0, [rdi - 68]
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_PH3], xmm1
    /* V_PH4 = frac(V_PH1 + 0.875) (-45 deg symmetric companion R) */
    vaddss xmm1, xmm0, [rip + fe_0875]
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_PH4], xmm1
.Lno_ph_dn:

    /* Per-voice LFO rate jitter [1 - sp .. 1 + sp] */
    call .Lnext_rng
    mov ecx, [rsp + 32]
    lea rdx, [rip + fe_eng_rmul_sp]
    vmulss xmm0, xmm0, [rdx + rcx*4]
    vaddss xmm0, xmm0, [rdi - 128]
    vmovss [r15 + V_LFO_RMUL], xmm0

    /* Velocity & initial envelope state */
    lea eax, [r13 + r13]
    vcvtsi2ss xmm0, xmm0, eax
    vmulss xmm3, xmm0, [rdi + 52]
    /* Touch: +-6% velocity per note, +-9% for bow, lips and voice, so level, brightness & attack vary together (E5 SubBass exact) */
    cmp ecx, 5
    je .Lno_touch
    call .Lnext_rng
    vmovss xmm1, [rdi - 12] ; mov eax, [rbx + PO_TEXTURE] ; mov edx, 0x162 ; bt edx, eax ; jnc .Lno_tch
    vmovss xmm1, [rip + pl_touch]
.Lno_tch:
    vmulss xmm0, xmm0, xmm1
    vfmadd213ss xmm3, xmm0, xmm3 /* v*u + v */
    vminss xmm3, xmm3, [rdi - 128]
.Lno_touch:
    vmovaps xmm0, xmm3
    vmovss [r15 + V_VEL], xmm0
    vmovaps xmm1, xmm0
    vmulss xmm1, xmm1, [rdi + 4]
    vaddss xmm1, xmm1, [rdi - 84]
    vmulss xmm1, xmm1, xmm0
    /* Touch range: a real piano spans more than this curve, an organ pipe hardly answers touch at all. Level at vel 108 stays. */
    mov eax, [rbx + PO_TEXTURE]
    vdivss xmm2, xmm0, [rdi - 36] ; vsqrtss xmm2, xmm2, xmm2 ; vminss xmm2, xmm2, [rdi - 128]
    cmp eax, 5 ; jne .Lno_tr_st
    vmaxss xmm2, xmm2, [rdi - 116] ; vdivss xmm1, xmm1, xmm2    /* brass: its tone already thins out when soft */
.Lno_tr_st:
    cmp eax, 1 ; ja .Lno_tr_o ; jb .Lno_tr_p
    vsqrtss xmm2, xmm2, xmm2                /* strings: half the piano's extra range */
.Lno_tr_p:
    vmulss xmm1, xmm1, xmm2
.Lno_tr_o:
    cmp eax, 9 ; jne .Lno_tr_dn
    vmovss xmm2, [rip + fe_org_lvl] ; vsubss xmm1, xmm1, xmm2 ; vfmadd132ss xmm1, xmm2, [rdi - 96]
.Lno_tr_dn:
    vmovss [rbp + VF_VEL_AMP], xmm1

    vbroadcastss xmm1, [rdi - 128]
    vmovups [r15 + V_FENV], xmm1            /* V_FENV, V_PENV_D, V_TENV, V_PLUCK = 1.0 */
    vmovss [r15 + V_PITCH_PREV], xmm1

    /* Wired PR_VEL_SENS -> V_VEL_OCT */
    vmovss xmm1, [rbx + PO_VEL_SENS]
    vucomiss xmm1, [rdi - 124]
    ja .Lno_vs
    lea rdx, [rip + fe_eng_vel_def]
    vmovss xmm1, [rdx + rcx*4]
.Lno_vs:
    vmovss xmm2, [r15 + V_VEL]
    vsubss xmm2, xmm2, [rip + fe_062]
    vmulss xmm1, xmm1, xmm2
    /* Extra softening per texture: a light touch closes the filter further. Zero at vel 108, so the tuned sound stays. */
    mov eax, [rbx + PO_TEXTURE]
    lea rdx, [rip + fe_tex_soft_oct]
    movzx eax, BYTE PTR [rdx + rax]
    vcvtsi2ss xmm2, xmm2, eax
    vmovss xmm3, [r15 + V_VEL]
    vsubss xmm3, xmm3, [rdi - 36]           /* vel - 0.85 */
    vfmadd231ss xmm1, xmm2, xmm3
    cmp DWORD PTR [rbx + PO_TEXTURE], 9 ; jne .Lno_vo_dn
    vmulss xmm1, xmm1, [rdi - 96]           /* organ: same small share of touch as its level */
.Lno_vo_dn:
    cmp DWORD PTR [rbx + PO_TEXTURE], 8 ; je .Lno_vo_fl
    cmp DWORD PTR [rbx + PO_TEXTURE], 13 ; jne .Lno_vo_st ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; je .Lno_vo_fl ; jmp .Lno_vo_nfl
.Lno_vo_st:
    cmp DWORD PTR [rbx + PO_TEXTURE], 1 ; jne .Lno_vo_nfl ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; je .Lno_vo_nfl
.Lno_vo_fl:
    vmulss xmm2, xmm1, [rdi - 116] ; vmaxss xmm1, xmm1, xmm2     /* flute, bowed strings, plucked bass: when soft, breath, bow or finger sets the tone, not the filter */
.Lno_vo_nfl:
    vmovss [r15 + V_VEL_OCT], xmm1

    /* Deterministic micro-humanization & analog component tolerances */
    /* 1. Envelope timing humanization +-6% */
    call .Lnext_rng
    vmulss xmm0, xmm0, [rdi - 12]
    vaddss xmm0, xmm0, [rdi - 128]
    vmovss [rsp + 16], xmm0                 /* hum_env */

    /* 2. Analog cutoff tolerance +-1.2% (single clean spread, folded into V_KT_MUL) */
    call .Lnext_rng
    vmulss xmm0, xmm0, [rip + fe_0012]
    vaddss xmm0, xmm0, [rdi - 128]
    vmovss [rsp + 20], xmm0                 /* cut_tol */

    /* 3. Analog resonance tolerance +-2.0% -> VF_RES_TOL */
    call .Lnext_rng
    vmulss xmm0, xmm0, [rdi + 68]
    vaddss xmm0, xmm0, [rdi - 128]
    vmovss [rbp + VF_RES_TOL], xmm0

    /* 4. Analog L/R cutoff skew +-0.6% -> VF_LR_SKEW */
    call .Lnext_rng
    vmulss xmm0, xmm0, [rip + fe_tol_lr]
    vmovss [rbp + VF_LR_SKEW], xmm0

    /* 5. Organic 0.15 Hz vibrato-rate drift seed -> VE_VIB_DRIFT in [0, 1) */
    call .Lnext_rng
    vaddss xmm0, xmm0, [rdi - 128]
    vmulss xmm0, xmm0, [rdi - 120]
    vmovss [rbp + VE_VIB_DRIFT], xmm0

    /* 6. Free-running LFO start phase: chord notes never swing their vibrato in lockstep.
       Shapes 0/1 only; saw/square/S&H stay note-synced. */
    cmp DWORD PTR [rbx + PO_LFO_SHAPE], 1
    ja .Lno_lfo_sync
    call .Lnext_rng
    vaddss xmm0, xmm0, [rdi - 128]
    vmulss xmm0, xmm0, [rdi - 120]
    vmovss [r15 + V_LFO_PH], xmm0
.Lno_lfo_sync:

    /* 7. Player intonation (per texture, every note) & VF_ONSET_DLY (chord voices 2+ & non-E5) */
    call .Lnext_rng
    mov eax, [rbx + PO_TEXTURE]
    lea rdx, [rip + fe_tex_int_hc]
    movzx eax, BYTE PTR [rdx + rax]
    vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm1, xmm1, [rdi - 120]          /* half-cents -> cents */
    vmulss xmm1, xmm1, [rip + fe_c2l]
    vfmadd213ss xmm1, xmm0, [rdi - 128]     /* hum_pit = 1 + u * cents * ln2/1200 */
    vmovss [rsp + 24], xmm1                 /* .Lnext_rng clobbers only xmm0/eax */
    call .Lnext_rng                         /* u_dly in xmm0 */
    test r14d, r14d
    jz .Lno_noch
    cmp DWORD PTR [rsp + 32], 5
    je .Lno_noch
    mov eax, [rbx + PO_TEXTURE]
    lea rdx, [rip + fe_tex_onset_m8]
    movzx edx, BYTE PTR [rdx + rax]
    test edx, edx
    jz .Lno_noch
    vaddss xmm0, xmm0, [rdi - 128]
    vmulss xmm0, xmm0, [rdi - 120]       /* [0, 1) */
    vcvtsi2ss xmm2, xmm2, edx
    vmulss xmm0, xmm0, xmm2
    vcvttss2si eax, xmm0
    mov [rbp + VF_ONSET_DLY], eax
.Lno_noch:

    /* Initialize VE_* continuity fields & exact t=0 VE_LFO_SM */
    vmovss xmm0, [rdi - 128]
    vmovss [rbp + VE_DRFA_PREV], xmm0
    vmovss [rbp + VE_ARP_PEAK], xmm0        /* exposed default 1.0 for w2-dsp-phys-2 */
    mov eax, [rbx + PO_LFO_SHAPE]
    cmp eax, 2 ; je .Lno_lsm_saw
    cmp eax, 3 ; je .Lno_lsm_sq
    cmp eax, 4 ; je .Lno_lsm_sh
    /* shape 0 (sine) & 1 (tri): 0.0; the first 8-sample cutoff ramp reaches the real phase while amp ~ 0 */
    jmp .Lno_lsm_dn
.Lno_lsm_saw:
    vmovss xmm0, [rip + fe_n1]
    vmovss [rbp + VE_LFO_SM], xmm0
    jmp .Lno_lsm_dn
.Lno_lsm_sq:
    vmovss xmm0, [rdi - 128]
    vmovss [rbp + VE_LFO_SM], xmm0
    jmp .Lno_lsm_dn
.Lno_lsm_sh:
    call .Lnext_rng
    vmovss [r15 + V_DRIFT_VAL], xmm0
    vmovss [rbp + VE_LFO_SM], xmm0
.Lno_lsm_dn:

    /* Key-tracked exact r8 envelope factors (with hum_env) */
    mov ecx, [rsp + 32]
    lea eax, [r12 - 60]
    vcvtsi2ss xmm0, xmm0, eax
    lea rdx, [rip + fe_eng_kt_oct]
    vmulss xmm0, xmm0, [rdx + rcx*4]
    call dsp_exp2
    vmaxss xmm0, xmm0, [rdi - 84]
    vminss xmm0, xmm0, [rip + fe_3_33]
    vdivss xmm0, xmm0, [rsp + 16]           /* inv_kt_h = inv_kt / hum_env */
    vmovss [rsp + 28], xmm0

    /* Attack: RC (C=1.10, <30 ms) vs C2 quintic smootherstep (>=30 ms) */
    vmovss xmm1, [rdi + 20]
    vmovss xmm2, [r15 + V_VEL]
    vfnmadd231ss xmm1, xmm2, [rdi - 120]
    vmulss xmm1, xmm1, [rbx + PO_ATT_TAU]
    vmulss xmm1, xmm1, [rsp + 16]           /* * hum_env */
    mov eax, [rbx + PO_TEXTURE] ; cmp eax, 1 ; jne .Lno_fill_br ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; je .Lno_fill
    vmovss xmm0, [rip + st_fill_v] ; vsubss xmm0, xmm0, xmm2 ; vmulss xmm0, xmm0, [rip + st_fill_k] ; vmaxss xmm0, xmm0, [rdi - 124] ; jmp .Lno_fill_w
.Lno_fill_br:                               /* a trumpet speaks at once, then blooms, least when loud */
    cmp eax, 5 ; jne .Lno_fill ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lno_fill
    vmovss xmm0, [rip + br_fill_v] ; vsubss xmm0, xmm0, xmm2 ; vminss xmm0, xmm0, [rip + br_fill_max]
.Lno_fill_w:
    vmovss xmm3, [rip + fe_spk_slow] ; vsubss xmm3, xmm3, [rbx + PO_ATT_TAU] ; vmulss xmm3, xmm3, [rip + fe_spk_slow_k]
    vminss xmm3, xmm3, [rdi - 128] ; vmaxss xmm3, xmm3, [rdi - 124]     /* not where the cue swells slowly anyway */
    vmulss xmm0, xmm0, xmm3
    /* Trumpets and soft strings above C3 do not start quieter for it but swell to a higher level: gain g, fill 1 - (1 - fill) / g */
    vaddss xmm3, xmm0, [rdi - 128] ; cmp eax, 5 ; jne .Lno_fill_st ; vxorps xmm0, xmm0, xmm0 ; jmp .Lno_fill_g
.Lno_fill_st:
    lea ecx, [r12 - 48] ; xor edx, edx ; cmp ecx, edx ; cmovl ecx, edx ; mov edx, 12 ; cmp ecx, edx ; cmovg ecx, edx
    vcvtsi2ss xmm3, xmm3, ecx ; vmulss xmm3, xmm3, [rip + st_swell] ; vfmadd213ss xmm3, xmm0, [rdi - 128]
.Lno_fill_g:
    vmulss xmm2, xmm3, [rbp + VF_VEL_AMP] ; vmovss [rbp + VF_VEL_AMP], xmm2
    vsubss xmm0, xmm0, [rdi - 128] ; vdivss xmm0, xmm0, xmm3 ; vaddss xmm0, xmm0, [rdi - 128]
    vmovss [r15 + V_FILL], xmm0
.Lno_fill:
    cmp eax, 9 ; je .Lno_spk ; cmp eax, 6 ; je .Lno_spk ; cmp eax, 8 ; je .Lno_spk ; cmp eax, 5 ; jne .Lno_spk_dn
.Lno_spk:                                   /* organ pipes and horns: longer air columns speak more slowly */
    vmovaps xmm4, xmm1 ; mov ecx, 60 ; sub ecx, r12d ; vcvtsi2ss xmm0, xmm0, ecx
    cmp eax, 9 ; je .Lno_spk_org ; cmp eax, 6 ; je .Lno_spk_ch ; cmp eax, 8 ; jne .Lno_spk_br
    cmp DWORD PTR [rip + dsp_reed], 0 ; je .Lno_spk_fl ; jmp .Lno_spk_dn
.Lno_spk_br:
    vsubss xmm0, xmm0, [rip + fe_6] ; vmulss xmm0, xmm0, [rip + fc_1_5]      /* real horns and trumpets reach level in ~150 ms at C4 */
    vmaxss xmm0, xmm0, [rip + p1_br_spk_lo] ; vminss xmm0, xmm0, [rip + p1_br_spk_hi]
    jmp .Lno_spk_slow
.Lno_spk_ch:                                /* real singers: ~400 ms at C3, ~170 ms at C4 */
    vsubss xmm0, xmm0, [rip + ch_spk_c3] ; vmulss xmm0, xmm0, [rip + ch_spk_k]
    vmaxss xmm0, xmm0, [rip + ch_spk_lo] ; vminss xmm0, xmm0, [rdi - 124]
    jmp .Lno_spk_slow
.Lno_spk_fl:                                /* a flute's air column builds slowly below C5: ~100 ms at C4, more when soft */
    vaddss xmm0, xmm0, [rip + ch_spk_c3] ; vmulss xmm0, xmm0, [rip + ch_spk_k]
    vmaxss xmm0, xmm0, [rdi - 124] ; vminss xmm0, xmm0, [rip + fl_spk_hi]
.Lno_spk_slow:                              /* cues with a slow attack (0.3-0.9 s and up) keep their swell, high or low */
    vmovss xmm2, [rip + fe_spk_slow] ; vsubss xmm2, xmm2, [rbx + PO_ATT_TAU]
    vmulss xmm2, xmm2, [rip + fe_spk_slow_k]
    vminss xmm2, xmm2, [rdi - 128] ; vmaxss xmm2, xmm2, [rdi - 124]
    vmulss xmm0, xmm0, xmm2
    jmp .Lno_spk_x
.Lno_spk_org:
    vmulss xmm4, xmm4, [rip + fe_spk_org]
.Lno_spk_x:
    vmulss xmm0, xmm0, [rdi - 60] ; call dsp_exp2 ; vmulss xmm1, xmm0, xmm4
.Lno_spk_dn:
    cmp DWORD PTR [rbx + PO_TEXTURE], 8 ; jne .Lno_reed ; mov eax, [rip + dsp_reed] ; dec eax ; cmp eax, 5 ; ja .Lno_reed ; lea rdx, [rip + p2_reed_att] ; vminss xmm1, xmm1, [rdx + rax*4]
.Lno_reed:
    cmp DWORD PTR [rip + dsp_reed], 11 ; jne .Lno_lead ; vminss xmm1, xmm1, [rip + p2_reed_att]   /* a lead synth starts at once: a melody's short notes must sound */
.Lno_lead:
    mov eax, [rbx + PO_TEXTURE] ; mov edx, 0x162 ; bt edx, eax ; jnc .Lno_avar
    vmovaps xmm4, xmm1 ; call .Lnext_rng                 /* no two tongued, bowed or sung starts are alike */
    vmovss xmm1, [rip + pl_att_s] ; vdivss xmm1, xmm1, xmm4 ; vmulss xmm1, xmm1, xmm1 ; vminss xmm1, xmm1, [rdi - 128]
    vmulss xmm1, xmm1, [rip + pl_att] ; vmulss xmm0, xmm0, xmm1 ; call dsp_exp2 ; vmulss xmm1, xmm0, xmm4 ; mov eax, [rbx + PO_TEXTURE]
.Lno_avar:
    cmp eax, 13 ; jne .Lno_bsa ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lno_bsa
    cmp BYTE PTR [rip + dsp_guitar], 2 ; je .Lno_bse
    vmaxss xmm1, xmm1, [rip + p2_bs_att]    /* a plucked bass string blooms instead of clicking on */
    jmp .Lno_bsa
.Lno_bse: vminss xmm1, xmm1, [rip + p1_eb_att]      /* an electric bass speaks at once */
.Lno_bsa:
    vmaxss xmm1, xmm1, [rip + fe_0002]
    vucomiss xmm1, [rdi + 72]
    jae .Lno_ass
    mov DWORD PTR [r15 + V_ATT_MODE], 0
    vmovss xmm0, [rip + fe_u8_att]
    vdivss xmm0, xmm0, xmm1
    call .Lexp_neg
    vmovss [r15 + V_ATT_R8], xmm0
    jmp .Lno_att_dn
.Lno_ass:
    mov DWORD PTR [r15 + V_ATT_MODE], 1
    vmovss xmm0, [rdi - 40]
    vdivss xmm0, xmm0, xmm1
    vmovss [r15 + V_ATT_R8], xmm0
.Lno_att_dn:
    vmovss xmm1, [rsp + 28]
    cmp DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Lno_dkt
    vminss xmm1, xmm1, [rip + fc_1_5]       /* piano treble rings longer than plain key tracking gives */
    lea eax, [r12 - 72] ; vcvtsi2ss xmm0, xmm0, eax ; vminss xmm4, xmm0, [rdi - 124] ; vmulss xmm0, xmm0, [rip + p1_e4_after + 8]
    vaddss xmm0, xmm0, [rip + p1_e4_after] ; vmaxss xmm0, xmm0, [rip + p1_e4_after] ; vminss xmm0, xmm0, [rip + p1_e4_after + 4]
    vfmadd231ss xmm0, xmm4, [rip + p1_e4_after + 12]
    vmulss xmm1, xmm1, xmm0                 /* its aftersound fades more slowly than the preset's decay, least so in the treble */
.Lno_dkt:
    cmp DWORD PTR [rbx + PO_TEXTURE], 3 ; jne .Lno_dkb
    vminss xmm1, xmm1, [rip + p2_bl_dkt]    /* a small bell's strike note rings as long as a middle one */
.Lno_dkb:
    cmp DWORD PTR [rip + dsp_reed], 7 ; jne .Lno_dkw ; vdivss xmm1, xmm1, [rip + p2_mar_tau]
.Lno_dkw:
    cmp DWORD PTR [rip + dsp_reed], 8 ; jne .Lno_dke ; vmulss xmm1, xmm1, [rip + p2_ep_dec]
.Lno_dke:
    vmovss xmm0, [rip + fe_u8_dec] ; vmulss xmm0, xmm0, xmm1
    cmp DWORD PTR [rbx + PO_TEXTURE], 7 ; jne .Lno_dknh
    lea eax, [r12 - 60] ; vcvtsi2ss xmm1, xmm1, eax ; vminss xmm1, xmm1, [rdi - 124] ; vmulss xmm1, xmm1, [rip + p1_hp_dec + 4] ; vmaxss xmm1, xmm1, [rip + p1_hp_dec + 8]
    vaddss xmm1, xmm1, [rdi - 128] ; vmulss xmm1, xmm1, [rip + p1_hp_dec] ; cmp BYTE PTR [rip + dsp_guitar], 0 ; je .Lno_dkm   /* gut harp strings */
    vmulss xmm1, xmm1, [rip + p1_gt_dec] ; jmp .Lno_dkm   /* a guitar dies sooner */
.Lno_dknh:
    cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lno_dkp
    cmp DWORD PTR [rbx + PO_TEXTURE], 13 ; jne .Lno_dkpz
    vmovss xmm0, [rip + fe_u8_dec] ; vdivss xmm0, xmm0, [rsp + 16]   /* plucked bass: the hand damps every key alike */
    lea eax, [r12 - 36] ; vcvtsi2ss xmm1, xmm1, eax ; vmulss xmm1, xmm1, [rip + p2_bs_dec + 4] ; vmaxss xmm1, xmm1, [rip + p2_bs_dec + 8]
    vaddss xmm1, xmm1, [rdi - 128] ; vmulss xmm1, xmm1, [rip + p2_bs_dec] ; cmp BYTE PTR [rip + dsp_guitar], 2 ; jne .Lno_dkm
    vmulss xmm1, xmm1, [rip + p1_eb_dec] ; jmp .Lno_dkm    /* and dies sooner */
.Lno_dkpz:
    cmp BYTE PTR [rip + dsp_guitar], 3 ; jne .Lno_dktp ; vmulss xmm0, xmm0, [rip + p1_tp_dec] ; jmp .Lno_dkp   /* a kettledrum head is soon still */
.Lno_dktp:
    cmp DWORD PTR [rbx + PO_TEXTURE], 1 ; jne .Lno_dkp
    vmovaps xmm4, xmm0                      /* pizzicato: the finger damps the string, short ones most */
    lea eax, [r12 - 60] ; vcvtsi2ss xmm0, xmm0, eax
    vmulss xmm0, xmm0, [rip + p1_pz_dkt] ; vaddss xmm0, xmm0, [rip + p1_pz_dec] ; call dsp_exp2
    vmovaps xmm1, xmm4
.Lno_dkm:
    vmulss xmm0, xmm0, xmm1
.Lno_dkp:
    vdivss xmm0, xmm0, [rbx + PO_DEC_TAU] ; call .Lexp_neg ; vmovss [r15 + V_DEC_R8], xmm0
    vmovss xmm0, [rdi - 16]  ; vmulss xmm0, xmm0, [rsp + 28]
    mov eax, [rbx + PO_TEXTURE] ; lea rdx, [rip + fe_tex_rel] ; vmulss xmm0, xmm0, [rdx + rax*4]
    vmovss xmm1, [rbx + PO_REL_TAU] ; cmp eax, 5 ; jne .Lno_rel_br ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lno_rel_br
    vmaxss xmm1, xmm1, [rip + br_rel_min]   /* a trumpet's tube and bell ring on briefly after the breath stops */
.Lno_rel_br:
    vdivss xmm0, xmm0, xmm1 ; call .Lexp_neg ; vmovss [r15 + V_REL_R8], xmm0
    vmovss xmm0, [rdi - 16]  ; vmulss xmm0, xmm0, [rsp + 28]
    vdivss xmm0, xmm0, [rbx + PO_FENV_TAU] ; call .Lexp_neg ; vmovss [r15 + V_FENV_R8], xmm0
    mov eax, [rbx + PO_TRANS_R8] ; mov [rbp + VF_TRANS_R8], eax

    vmovss xmm0, [rbx + PO_PLUCK_TAU]
    vucomiss xmm0, [rdi - 124]
    jbe .Lno_nplk
    vmovaps xmm1, xmm0
    vmovss xmm0, [rdi - 16]
    vmulss xmm0, xmm0, [rsp + 28]
    vdivss xmm0, xmm0, xmm1
    call .Lexp_neg
    vmovss [rbp + VF_PLK_R8], xmm0
.Lno_nplk:

    /* Wired PR_PENV / acoustic scoop-drop */
    mov eax, [rbx + PO_PENV_BYTE]
    test eax, eax
    jz .Lno_pe_def
    mov edx, eax ; shr edx, 4
    vcvtsi2ss xmm0, xmm0, edx
    vmulss xmm0, xmm0, [rdi + 32]
    vmovss [r15 + V_PENV_AMT], xmm0
    and eax, 15
    vcvtsi2ss xmm0, xmm0, eax
    vmulss xmm0, xmm0, [rdi - 116]
    call dsp_exp2
    vmulss xmm0, xmm0, [rip + fe_0005_s]
    jmp .Lno_pe_t
.Lno_pe_def:
    mov eax, [rbx + PO_TEXTURE]
    lea rdx, [rip + fe_tex_penv_c]
    vmovss xmm0, [rdx + rax*4]
    vmulss xmm1, xmm0, [rip + fe_inv1200]
    call .Lnext_rng                         /* scoop depth +-35% per note, +-100% for players */
    mov eax, [rbx + PO_TEXTURE] ; mov edx, 0x162 ; bt edx, eax ; jc .Lpe_play
    vmulss xmm0, xmm0, [rdi - 108]
    vfmadd213ss xmm0, xmm1, xmm1
    jmp .Lpe_st
.Lpe_play:                                  /* strings, brass, choir, flute: players find the pitch, some notes at once */
    vfmadd213ss xmm0, xmm1, xmm1 ; vdivss xmm0, xmm0, [r15 + V_VEL]     /* as far when soft */
    cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lpe_kt
    vmovss xmm0, [rdi - 124]                /* pizzicato: the string is already in tune */
.Lpe_kt:
    vmovss [r15 + V_PENV_AMT], xmm0
    lea eax, [r12 - 60] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + pe_kt] ; vminss xmm0, xmm0, [rdi - 124]
    call dsp_exp2 ; vmulss xmm0, xmm0, [r15 + V_PENV_AMT]
.Lpe_st:
    vmovss [r15 + V_PENV_AMT], xmm0
    mov eax, [rbx + PO_TEXTURE]             /* .Lnext_rng clobbered eax */
    lea rdx, [rip + fe_tex_penv_ms]
    vmovss xmm0, [rdx + rax*4]
    vmulss xmm0, xmm0, [rdi + 24]
.Lno_pe_t:
    vmovaps xmm1, xmm0
    vmovss xmm0, [rdi - 16]
    vdivss xmm0, xmm0, xmm1
    call .Lexp_neg
    vmovss [r15 + V_PENV_R8], xmm0
    vmovss xmm0, [r15 + V_PENV_AMT]
    vmulss xmm0, xmm0, [r15 + V_VEL]
    call dsp_exp2
    vfmadd231ss xmm0, xmm0, [rip + dsp_bend_cur] /* start in tune with a wheel that is already bent */
    vmovss [r15 + V_PITCH_PREV], xmm0

    /* Exact f32 1/12 pitch tuning + chord micro-intonation hum_pit */
    lea eax, [r12 - 69]
    vcvtsi2ss xmm0, xmm0, eax
    vmulss xmm0, xmm0, [rdi + 32]
    call dsp_exp2
    vmulss xmm0, xmm0, [rip + fe_440]
    vmulss xmm0, xmm0, [rdi - 40]
    vmulss xmm0, xmm0, [rsp + 24]           /* * hum_pit */
    vmulss xmm1, xmm0, [rbx + PO_OSC1_RAT] ; vmovss [r15 + V_INC1], xmm1
    vmulss xmm1, xmm0, [rbx + PO_OSC2_RAT] ; vmovss [r15 + V_INC2], xmm1

    /* Cutoff keytrack * analog cut_tol -> V_KT_MUL + exact t=0 V_G_PREV_LR snap */
    lea eax, [r12 - 60]
    vcvtsi2ss xmm0, xmm0, eax
    vmulss xmm0, xmm0, [rdi + 32]
    vmulss xmm0, xmm0, [rdi - 96]
    mov eax, 0x81 ; mov ecx, [rbx + PO_TEXTURE] ; bt eax, ecx ; jnc .Lno_kt
    vmaxss xmm0, xmm0, [rdi - 124] ; vaddss xmm0, xmm0, [rdi + 4]   /* piano, harp: the string model sets brightness, so keep the filter clear */
.Lno_kt:
    cmp ecx, 13 ; jne .Lno_ktb ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lno_kts
    vmaxss xmm1, xmm0, [rdi - 124] ; vfmadd231ss xmm0, xmm1, [rip + fe_3] ; jmp .Lno_kts   /* plucked bass: never filter away the string itself */
.Lno_ktb:
    cmp ecx, 1 ; jne .Lno_kts
    vmaxss xmm1, xmm0, [rdi - 124] ; vfmadd231ss xmm0, xmm1, [rip + fe_3]   /* violins: the cutoff keeps the same harmonics at every pitch above C4 */
    vaddss xmm0, xmm0, [rdi - 120]
.Lno_kts:
    call dsp_exp2
    vmulss xmm0, xmm0, [rsp + 20]           /* * cut_tol (+-1.2%) */
    vmovss [r15 + V_KT_MUL], xmm0

    /* Consistent t=0 cutoff snap across ALL textures (Brass 0.25*fenv, Arp muted-pluck, LFO t=0) */
    vmovss xmm0, [r15 + V_VEL_OCT]
    mov eax, [rbx + PO_TEXTURE]
    cmp eax, 12
    je .Lno_g_arp
    vmovss xmm2, [rbx + PO_FENV_AMT]
    cmp eax, 5
    jne .Lno_g_nbr
    vmulss xmm2, xmm2, [rdi - 116]
.Lno_g_nbr:
    vaddss xmm0, xmm0, xmm2
    vmovss xmm1, [rbp + VE_LFO_SM]
    vmulss xmm1, xmm1, [rdi - 116]
    vfmadd231ss xmm0, xmm1, [rbx + PO_LFO_FLT]
    jmp .Lno_g_narp
.Lno_g_arp:
    vmovss xmm3, [rip + p2_tbl_arp_acc]
    vmulss xmm2, xmm3, [rdi - 52]
    vmulss xmm2, xmm2, [rbx + PO_FENV_AMT]
    vaddss xmm0, xmm0, xmm2
    vfmadd231ss xmm0, xmm3, [rdi - 108]
    vmovss xmm1, [rbp + VE_LFO_SM]
    vmulss xmm1, xmm1, [rdi - 116]
    vmulss xmm1, xmm1, [rdi - 108]
    vfmadd231ss xmm0, xmm1, [rbx + PO_LFO_FLT]
.Lno_g_narp:
    mov rsi, rbp
    call .Lfe_calc_glr
    vmovss [r15 + V_G_PREV_LR], xmm0
    vmovss [r15 + V_G_PREV_LR + 4], xmm1

    /* Constant-power pan (E5 SubBass locked exact mono 1.0/1.0) */
    cmp DWORD PTR [rsp + 32], 5
    jne .Lno_pan
    vmovss xmm1, [rdi - 128]
    vmovss [r15 + V_PAN_LR], xmm1
    vmovss [r15 + V_PAN_LR + 4], xmm1
    jmp .Lfe_no_ret
.Lno_pan:
    lea eax, [r12 - 64]
    mov ecx, -32 ; cmp eax, ecx ; cmovl eax, ecx
    mov ecx, 32  ; cmp eax, ecx ; cmovg eax, ecx
    vcvtsi2ss xmm0, xmm0, eax
    vmulss xmm0, xmm0, [rip + fe_inv32]
    vmulss xmm0, xmm0, [rbx + PO_PAN_WIDTH]
    vmovss xmm1, [rdi - 128]
    vsubss xmm2, xmm1, xmm0
    vaddss xmm1, xmm1, xmm0
    vmaxss xmm2, xmm2, [rdi - 124]
    vmaxss xmm1, xmm1, [rdi - 124]
    vsqrtss xmm2, xmm2, xmm2
    vsqrtss xmm1, xmm1, xmm1
    vmovss [r15 + V_PAN_LR], xmm2
    vmovss [r15 + V_PAN_LR + 4], xmm1

.Lfe_no_ret:
    vmovss xmm0, [rsp + 28]
    vzeroupper
    mov rsp, [rsp + 0]
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    ret

dsp_fe_block_env:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp
    and rsp, -32
    sub rsp, 128
    mov [rsp + 0], rax                      /* old_rsp */

    lea r15, [rdi + V_BIAS]
    lea rbp, [rdi + VF_BIAS]
    lea rdi, [rip + dsp_c64 + 128]
    lea rbx, [rsi + PO_BIAS]
    mov r14, rdx                            /* fe_blk */

    mov [rsp + 8], ecx                      /* frames */
    mov [r14 + FEB_FRAMES], ecx
    vcvtsi2ss xmm0, xmm0, ecx
    vmovss [rsp + 12], xmm0                 /* frames_f */
    mov r12d, ecx
    shr r12d, 3                             /* n8 = frames >> 3 (1..12) */
    mov [r14 + FEB_N8], r12d
    mov DWORD PTR [r14 + FEB_ARP_WRAP_MASK], 0
    test r12d, r12d
    jz .Lbe_ret

    mov eax, [rbx + PO_ENGINE] ; mov [rsp + 64], eax
    mov eax, [rbx + PO_TEXTURE] ; mov [rsp + 68], eax

    /* --- A. 0.15 Hz organic vibrato-rate drift -> lfo_inc8 --- */
    vmovss xmm1, [rbp + VE_VIB_DRIFT]
    vmovss xmm0, [rsp + 12]
    vfmadd231ss xmm1, xmm0, [rip + fe_vib_drf_i]
    vroundss xmm2, xmm1, xmm1, 9
    vsubss xmm1, xmm1, xmm2
    vmovss [rbp + VE_VIB_DRIFT], xmm1
    vaddss xmm2, xmm1, xmm1
    vsubss xmm2, xmm2, [rdi - 128]         /* x = 2*ph - 1 */
    vandps xmm3, xmm2, [rip + v_abs_mask]
    vmovss xmm4, [rdi - 128]
    vsubss xmm4, xmm4, xmm3                 /* 1 - |x| */
    vmulss xmm2, xmm2, xmm4
    vmulss xmm2, xmm2, [rip + fe_4]         /* y in [-1, 1] */
    vmovss xmm0, [rdi - 128]
    vfmadd231ss xmm0, xmm2, [rip + fe_vib_drf_a]
    vmovss xmm2, [r15 + V_DRIFT1] ; vfmadd231ss xmm0, xmm2, [rip + fe_vib_wand]   /* no two cycles take quite the same time */
    vmulss xmm0, xmm0, [rbx + PO_LFO_INC]
    vmulss xmm0, xmm0, [r15 + V_LFO_RMUL]
    vmulss xmm0, xmm0, [rdi - 28]         /* lfo_inc8 */
    vmovss [rsp + 60], xmm0

    /* --- B. 6 kHz LFO vector FEB_LFO_ARR[0..n8-1] + 6 ms analog RC slew --- */
    mov ecx, [rbx + PO_LFO_SHAPE]
    cmp ecx, 3
    jne .Lbe_ntrem
    mov eax, [rsp + 68]
    cmp eax, 1
    je .Lbe_trem                            /* tremolo strings */
    cmp eax, 9
    jne .Lbe_ntrem
    mov eax, [rip + dsp_trem_ph] ; mov [r15 + V_LFO_PH], eax   /* organ tremulant: one unit shakes every pipe together */
    vmovss xmm0, [rbx + PO_LFO_INC] ; vmulss xmm0, xmm0, [rdi - 28] ; vmovss [rsp + 60], xmm0
.Lbe_trem:
    xor ecx, ecx                            /* the filter follows as a sine, never as a square */
.Lbe_ntrem:
    cmp ecx, 4
    je .Lbe_lfo_sh

    /* Shapes 0..3: evaluate 8 lanes (and lanes 8..15 if n8 > 8) */
    vmovss xmm4, [r15 + V_LFO_PH]           /* ph0 */
    vmovss xmm5, [rsp + 60]                 /* lfo_inc8 */
    /* Update V_LFO_PH = frac(ph0 + n8 * lfo_inc8) */
    vcvtsi2ss xmm6, xmm6, r12d
    vmovaps xmm7, xmm4
    vfmadd231ss xmm7, xmm5, xmm6
    vroundss xmm6, xmm7, xmm7, 9
    vsubss xmm7, xmm7, xmm6
    vmovss [r15 + V_LFO_PH], xmm7

    xor r13d, r13d                          /* chunk = 0, then 8 if n8 > 8 */
.Lbe_lfo_chk:
    vbroadcastss ymm0, xmm4
    vbroadcastss ymm1, xmm5
    vfmadd231ps ymm0, ymm1, [rip + v_ramp07]
    vroundps ymm2, ymm0, 9
    vsubps ymm0, ymm0, ymm2                 /* ph_vec in [0, 1) */
    test ecx, ecx ; jz .Lbe_ls0
    cmp ecx, 1 ; je .Lbe_ls1
    cmp ecx, 2 ; je .Lbe_ls2
    /* shape 3: square (ph < 0.5 ? +1 : -1) */
    vcmpps ymm2, ymm0, [rip + v_half], 1
    vmovaps ymm1, [rip + v_one]
    vxorps ymm3, ymm1, [rip + v_sign_mask]
    vblendvps ymm0, ymm3, ymm1, ymm2
    jmp .Lbe_ls_st
.Lbe_ls0:
    call dsp_sin8
    jmp .Lbe_ls_st
.Lbe_ls1:
    /* triangle: 1 - 2 * |2 * frac(ph + 0.25) - 1| */
    vaddps ymm0, ymm0, [rip + v_qtr]
    vroundps ymm2, ymm0, 9
    vsubps ymm0, ymm0, ymm2
    vaddps ymm0, ymm0, ymm0
    vsubps ymm0, ymm0, [rip + v_one]
    vandps ymm0, ymm0, [rip + v_abs_mask]
    vmovaps ymm1, [rip + v_one]
    vsubps ymm1, ymm1, ymm0
    vsubps ymm0, ymm1, ymm0
    jmp .Lbe_ls_st
.Lbe_ls2:
    /* saw: 2*ph - 1 */
    vaddps ymm0, ymm0, ymm0
    vsubps ymm0, ymm0, [rip + v_one]
.Lbe_ls_st:
    vmovups [r14 + FEB_LFO_ARR + r13*4], ymm0
    add r13d, 8
    cmp r13d, r12d
    jae .Lbe_lfo_sl
    /* Advance ph0 by 8*lfo_inc8 for lanes 8..11 */
    vfmadd231ss xmm4, xmm5, [rdi - 28]
    vroundss xmm6, xmm4, xmm4, 9
    vsubss xmm4, xmm4, xmm6
    jmp .Lbe_lfo_chk

.Lbe_lfo_sl:
    cmp ecx, 2
    jb .Lbe_lfo_nosl
    /* Shapes 2/3 (saw/sq): 6 ms analog RC slew sm += (raw - sm)*fe_lfo_slew8 */
    vmovss xmm0, [rbp + VE_LFO_SM]
    vmovss xmm1, [rip + fe_lfo_slew8]
    xor eax, eax
.Lbe_sl_lp:
    vmovss xmm2, [r14 + FEB_LFO_ARR + rax*4]
    vsubss xmm2, xmm2, xmm0
    vfmadd231ss xmm0, xmm2, xmm1
    vmovss [r14 + FEB_LFO_ARR + rax*4], xmm0
    inc eax
    cmp eax, r12d
    jb .Lbe_sl_lp
    vmovss [rbp + VE_LFO_SM], xmm0
    jmp .Lbe_lfo_dn
.Lbe_lfo_nosl:
    lea eax, [r12 - 1]
    mov edx, [r14 + FEB_LFO_ARR + rax*4]
    mov [rbp + VE_LFO_SM], edx
    jmp .Lbe_lfo_dn

.Lbe_lfo_sh:
    /* Shape 4 (S&H): step 6 kHz phase + draw RNG on wrap + 6 ms RC slew */
    vmovss xmm4, [r15 + V_LFO_PH]
    vmovss xmm5, [rsp + 60]
    vmovss xmm6, [rbp + VE_LFO_SM]
    vmovss xmm7, [rip + fe_lfo_slew8]
    xor r13d, r13d
.Lbe_sh_lp:
    vaddss xmm4, xmm4, xmm5
    vucomiss xmm4, [rdi - 128]
    jb .Lbe_sh_nw
    vsubss xmm4, xmm4, [rdi - 128]
    call .Lnext_rng
    vmovss [r15 + V_DRIFT_VAL], xmm0
.Lbe_sh_nw:
    vmovss xmm2, [r15 + V_DRIFT_VAL]
    vsubss xmm2, xmm2, xmm6
    vfmadd231ss xmm6, xmm2, xmm7
    vmovss [r14 + FEB_LFO_ARR + r13*4], xmm6
    inc r13d
    cmp r13d, r12d
    jb .Lbe_sh_lp
    vmovss [r15 + V_LFO_PH], xmm4
    vmovss [rbp + VE_LFO_SM], xmm6
.Lbe_lfo_dn:

    /* --- C. 2-Pole Orthogonal Brownian Micro-Drift --- */
    call .Lnext_rng
    vmovss xmm1, [rsp + 12]
    vmulss xmm1, xmm1, [rip + fe_inv96]     /* frames / 96 */
    vmulss xmm1, xmm1, [rip + fe_drift_a]
    vmovss xmm2, [r15 + V_DRIFT1]
    vmulss xmm3, xmm0, [rip + fe_drift_g]
    vsubss xmm3, xmm3, xmm2
    vfmadd231ss xmm2, xmm3, xmm1
    vmovss xmm4, [rdi + 96]
    vminss xmm2, xmm2, xmm4
    vxorps xmm4, xmm4, [rip + v_sign_mask]
    vmaxss xmm2, xmm2, xmm4
    vmovss [r15 + V_DRIFT1], xmm2

    vmovss xmm3, [r15 + V_DRIFT2]
    vsubss xmm4, xmm2, xmm3
    vfmadd231ss xmm3, xmm4, xmm1
    vminss xmm3, xmm3, [rdi - 128]
    vmaxss xmm3, xmm3, [rip + fe_n1]
    vmovss [r15 + V_DRIFT2], xmm3

    vsubss xmm4, xmm2, xmm3
    vmulss xmm4, xmm4, [rip + fe_drift_o]
    vmovss [r14 + FEB_D_ORTH], xmm4
    vmovss xmm5, [rbx + PO_GLIDE_SC]
    mov r8d, [rsp + 64]

    lea rcx, [rip + fe_eng_drf_a]
    vmovss xmm0, [rcx + r8*4]
    cmp DWORD PTR [rsp + 68], 1 ; jne .Lbe_da_ns ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; je .Lbe_da_ns
    /* a low string section heaves more: C4 as it was, most at C3 and below */
    movzx eax, BYTE PTR [r15 + V_NOTE] ; mov ecx, 60 ; sub ecx, eax ; xor eax, eax ; cmp ecx, eax ; cmovl ecx, eax ; mov eax, 12 ; cmp ecx, eax ; cmovg ecx, eax
    vcvtsi2ss xmm1, xmm1, ecx ; vmulss xmm1, xmm1, [rip + st_heave]
    vcvtsi2ss xmm2, xmm2, DWORD PTR [r15 + V_AGE] ; vmulss xmm2, xmm2, [rip + st_heave_t] ; vminss xmm2, xmm2, [rdi - 128]     /* only once a note is held */
    vmulss xmm2, xmm2, xmm2 ; vmulss xmm2, xmm2, xmm2 ; vfmadd231ss xmm0, xmm1, xmm2
.Lbe_da_ns:
    vmulss xmm0, xmm0, xmm4
    vmulss xmm0, xmm0, xmm5
    vaddss xmm0, xmm0, [rdi - 128] ; vmaxss xmm0, xmm0, [rdi - 116]
    vmovss xmm1, [rbp + VE_DRFA_PREV]
    vmovss [rbp + VE_DRFA_PREV], xmm0
    vmovss [rsp + 16], xmm1
    vsubss xmm0, xmm0, xmm1
    vcvtsi2ss xmm2, xmm2, r12d
    vdivss xmm0, xmm0, xmm2
    vmovss [rsp + 20], xmm0

    lea rcx, [rip + fe_eng_drf_o]
    vmulss xmm0, xmm4, [rcx + r8*4]
    vmulss xmm0, xmm0, xmm5
    vmovss [rsp + 24], xmm0

    mov eax, [rsp + 68]
    lea rcx, [rip + tex_drf_c]
    vmulss xmm0, xmm3, [rcx + rax*4]
    vmulss xmm0, xmm0, xmm5
    vmovss xmm1, [rdi - 128]
    vfmadd231ss xmm1, xmm0, [rip + fe_c2l]
    vmovss [rsp + 28], xmm1                 /* drift_p */

    /* --- D. Effective V_FENV release speedup & FEB_VSCALE --- */
    vmovss xmm0, [r15 + V_FENV_R8]
    cmp BYTE PTR [r15 + V_STAGE], 4
    jb .Lbe_fr8_st
    mov eax, [rsp + 68]
    lea rcx, [rip + fe_tex_rfenv_m]
    movzx eax, BYTE PTR [rcx + rax]
    test eax, eax ; jz .Lbe_fr8_st
    vsqrtss xmm1, xmm0, xmm0                /* sqrt(r8) */
    cmp eax, 1 ; jne .Lbe_fr8_2
    vmulss xmm0, xmm0, xmm1 ; jmp .Lbe_fr8_st
.Lbe_fr8_2:
    vmulss xmm0, xmm0, xmm0                 /* r8^2 */
    cmp eax, 2 ; je .Lbe_fr8_st
    vmulss xmm0, xmm0, xmm1                 /* r8^2.5 (Piano felt damper!) */
.Lbe_fr8_st:
    vmovss [r14 + FEB_FENV_R8E], xmm0

    /* Precompute FEB_VSCALE = VF_VEL_AMP * PO_VOICE_G * tex_trim */
    vmovss xmm0, [rbp + VF_VEL_AMP]
    vmulss xmm0, xmm0, [rbx + PO_VOICE_G]
    mov eax, [rsp + 68]
    cmp eax, 12 ; jne .Lbe_vs14 ; vmulss xmm0, xmm0, [rip + fc_arp_trim_v4] ; jmp .Lbe_vs_st
.Lbe_vs14: cmp eax, 14 ; jne .Lbe_vs11 ; vmulss xmm0, xmm0, [rip + fc_drn_trim] ; jmp .Lbe_vs_st
.Lbe_vs11: cmp eax, 11 ; jne .Lbe_vs_st ; vmulss xmm0, xmm0, [rip + fc_nz_trim]
.Lbe_vs_st:
    vmovss [r14 + FEB_VSCALE], xmm0

    /* --- E. p_prev Live Macro Ramps (m4, 96 kHz k_voice, 96 kHz drv_eff) --- */
    mov ecx, [rbx + PO_FTYPE]
    vmovss xmm5, [rbp + VF_RES_TOL]
    cmp DWORD PTR [rip + p_prev_dirty], 0
    jne .Lbe_mac_dirty

    /* Clean fast path: zero ramps */
    vmovups xmm0, [rbx + PO_OSC2_G]         /* [osc2_g, sub_g, noise_g, fm_idx] */
    vmovups [r14 + FEB_M4_CUR], xmm0
    vxorps xmm1, xmm1, xmm1
    vmovups [r14 + FEB_M4_STEP], xmm1
    vmovss xmm0, [rbx + PO_RES_K]
    vmulss xmm0, xmm0, xmm5
    test ecx, ecx ; jnz .Lbe_kc_svf
    vminss xmm0, xmm0, [rip + fe_lad_kmax] ; jmp .Lbe_kc_st
.Lbe_kc_svf:
    vmovss xmm2, [rdi - 56] ; cmp ecx, 1 ; je .Lbe_kc_m ; vmovss xmm2, [rdi - 80]
.Lbe_kc_m:
    vmaxss xmm0, xmm0, xmm2
.Lbe_kc_st:
    vmovss [r14 + FEB_K_CUR], xmm0
    vmovss [r14 + FEB_K_STEP], xmm1
    vmovss xmm0, [rbx + PO_DRV_G]
    vmaxss xmm0, xmm0, [rip + fe_deff_min]
    vmovss [r14 + FEB_D_CUR], xmm0
    vmovss [r14 + FEB_D_STEP], xmm1
    mov DWORD PTR [r14 + FEB_DRV_RAMP], 0
    jmp .Lbe_mac_dn

.Lbe_mac_dirty:
    /* Live macro moved: 6 kHz m4 ramp + 96 kHz k_voice & drv_eff ramps */
    vmovups xmm0, [rip + p_prev_osc2_g]     /* prev [osc2_g, sub_g, noise_g, fm_idx] */
    vmovups xmm1, [rbx + PO_OSC2_G]         /* curr */
    vmovups [r14 + FEB_M4_CUR], xmm0
    vsubps xmm1, xmm1, xmm0
    vcvtsi2ss xmm2, xmm2, r12d
    vbroadcastss xmm2, xmm2
    vdivps xmm1, xmm1, xmm2
    vmovups [r14 + FEB_M4_STEP], xmm1

    vmovss xmm6, [rsp + 12]
    vaddss xmm6, xmm6, xmm6                 /* 2.0 * frames */
    vmovss xmm7, [rdi - 128]
    vdivss xmm7, xmm7, xmm6                 /* inv_2N */

    vmovss xmm0, [rip + p_prev_res_k] ; vmulss xmm0, xmm0, xmm5
    vmovss xmm1, [rbx + PO_RES_K]     ; vmulss xmm1, xmm1, xmm5
    test ecx, ecx ; jnz .Lbe_kd_svf
    vminss xmm0, xmm0, [rip + fe_lad_kmax]
    vminss xmm1, xmm1, [rip + fe_lad_kmax]
    jmp .Lbe_kd_st
.Lbe_kd_svf:
    vmovss xmm2, [rdi - 56] ; cmp ecx, 1 ; je .Lbe_kd_m ; vmovss xmm2, [rdi - 80]
.Lbe_kd_m:
    vmaxss xmm0, xmm0, xmm2
    vmaxss xmm1, xmm1, xmm2
.Lbe_kd_st:
    vmovss [r14 + FEB_K_CUR], xmm0
    vsubss xmm1, xmm1, xmm0
    vmulss xmm1, xmm1, xmm7
    vmovss [r14 + FEB_K_STEP], xmm1

    vmovss xmm0, [rip + p_prev_drv_g] ; vmaxss xmm0, xmm0, [rip + fe_deff_min]
    vmovss xmm1, [rbx + PO_DRV_G]     ; vmaxss xmm1, xmm1, [rip + fe_deff_min]
    vmovss [r14 + FEB_D_CUR], xmm0
    vsubss xmm2, xmm1, xmm0
    vandps xmm3, xmm2, [rip + v_abs_mask]
    vucomiss xmm3, [rip + fe_1e6]
    jbe .Lbe_dnoramp
    vmulss xmm2, xmm2, xmm7
    vmovss [r14 + FEB_D_STEP], xmm2
    mov DWORD PTR [r14 + FEB_DRV_RAMP], 1
    jmp .Lbe_mac_dn
.Lbe_dnoramp:
    vxorps xmm2, xmm2, xmm2
    vmovss [r14 + FEB_D_STEP], xmm2
    mov DWORD PTR [r14 + FEB_DRV_RAMP], 0
.Lbe_mac_dn:

    /* --- F. 6 kHz Per-Sub-Block Loop (s = 0 .. n8-1) --- */
    mov eax, [rbp + VE_AMP_PREV]
    mov [rsp + 32], eax                     /* amp_prev */
    xor r13d, r13d
.Lbe_sub_lp:
    cmp r13d, r12d
    jae .Lbe_sub_dn

    /* Advance drfa_cur */
    vmovss xmm0, [rsp + 16]
    vaddss xmm0, xmm0, [rsp + 20]
    vmovss [rsp + 16], xmm0

    /* 1. Chord micro-onset delay gate (VF_ONSET_DLY > 0) */
    mov eax, [rbp + VF_ONSET_DLY]
    test eax, eax
    jz .Lbe_nodly
    dec eax
    mov [rbp + VF_ONSET_DLY], eax
    vxorps ymm0, ymm0, ymm0
    mov eax, r13d ; shl eax, 5              /* s * 32 bytes */
    vmovups [r14 + FEB_AMP_BUF + rax], ymm0
    vmovups [r14 + FEB_FENV_BUF + rax], ymm0
    vmovups [r14 + FEB_TENV_BUF + rax], ymm0
    vmovss [r14 + FEB_ENV_ARR + r13*4], xmm0
    vmovss [r14 + FEB_PLK_ARR + r13*4], xmm0
    mov eax, [r15 + V_G_PREV_LR]     ; mov [r14 + FEB_GL_ARR + r13*4], eax
    mov eax, [r15 + V_G_PREV_LR + 4] ; mov [r14 + FEB_GR_ARR + r13*4], eax
    mov eax, [r15 + V_PITCH_PREV]    ; mov [r14 + FEB_PITCH_ARR + r13*4], eax
    jmp .Lbe_sub_nx

.Lbe_nodly:
    /* 2. Amplitude envelope V_ENV (6 kHz exact) */
    vmovss xmm0, [r15 + V_ENV]
    movzx eax, BYTE PTR [r15 + V_STAGE]
    cmp eax, 1 ; je .Lbe_st_att
    cmp eax, 2 ; je .Lbe_st_dec
    cmp eax, 4 ; je .Lbe_st_rel
    cmp eax, 5 ; je .Lbe_st_die
    vmovss xmm1, [rbx + PO_SUSTAIN]         /* stage 3: sustain */
    jmp .Lbe_st_dn
.Lbe_st_att:
    cmp DWORD PTR [r15 + V_ATT_MODE], 0
    jne .Lbe_st_ass
    /* Rounded RC attack (C=1.10) */
    vmovss xmm2, [rip + fe_rc_cap]
    vsubss xmm3, xmm2, xmm0
    vfnmadd231ss xmm2, xmm3, [r15 + V_ATT_R8]
    vmovaps xmm1, xmm2
    jmp .Lbe_st_achk
.Lbe_st_ass:
    /* C2 quintic smootherstep attack: u += 8*V_ATT_R8 */
    vmovss xmm2, [r15 + V_ATT_R8]
    vmovss xmm3, [r15 + V_ATT_U]
    vfmadd231ss xmm3, xmm2, [rdi - 28]
    vminss xmm3, xmm3, [rdi - 128]
    vmovss [r15 + V_ATT_U], xmm3
    vmulss xmm1, xmm3, xmm3
    vmulss xmm1, xmm1, xmm3                 /* u^3 */
    vmovss xmm4, [rip + fe_6]
    vfmsub213ss xmm4, xmm3, [rip + fe_15]
    vfmadd213ss xmm4, xmm3, [rip + fe_10]
    vmulss xmm1, xmm1, xmm4
.Lbe_st_achk:
    vmovss xmm2, [rdi - 128] ; vmovss xmm3, [r15 + V_FILL] ; vucomiss xmm3, [rdi - 124] ; jae .Lbe_st_pk
    vmovss xmm2, [rbx + PO_SUSTAIN]         /* slurred: straight to the held level, no new peak */
.Lbe_st_pk:
    vucomiss xmm1, xmm2
    jb .Lbe_st_dn
    vmovaps xmm1, xmm2
    mov BYTE PTR [r15 + V_STAGE], 2
    jmp .Lbe_st_dn
.Lbe_st_dec:
    vmovss xmm2, [rbx + PO_SUSTAIN]
    vsubss xmm3, xmm0, xmm2
    vmovss xmm4, [r15 + V_DEC_R8]
    vucomiss xmm2, [rdi - 124] ; ja .Lbe_dec1
    mov eax, [rbx + PO_TEXTURE] ; mov edx, 0x2080 ; bt edx, eax ; jnc .Lbe_dec1
    /* Harp and plucked bass: a string loses its first energy fast and its last slowly */
    vmovss xmm6, [rip + pl_slow] ; cmp eax, 7 ; je .Lbe_dec2
    vmovss xmm6, [rip + pl_slow + 4]
.Lbe_dec2:
    vmovaps xmm5, xmm6 ; vfnmadd213ss xmm5, xmm0, xmm0 ; vaddss xmm5, xmm5, xmm6
    vsubss xmm4, xmm4, [rdi - 128] ; vfmadd213ss xmm4, xmm5, [rdi - 128]
.Lbe_dec1:
    vfmadd231ss xmm2, xmm3, xmm4
    vmovaps xmm1, xmm2
    vsubss xmm4, xmm1, [rbx + PO_SUSTAIN]
    vandps xmm4, xmm4, [rip + v_abs_mask]
    vucomiss xmm4, [rip + fe_0005]
    ja .Lbe_st_dn
    vmovss xmm1, [rbx + PO_SUSTAIN]
    mov BYTE PTR [r15 + V_STAGE], 3
    jmp .Lbe_st_dn
.Lbe_st_rel:
    vmulss xmm1, xmm0, [r15 + V_REL_R8]
    vucomiss xmm1, [rip + fe_kill_m96]      /* -96.0 dBFS threshold! */
    ja .Lbe_st_dn
    vxorps xmm1, xmm1, xmm1
    mov BYTE PTR [r15 + V_STAGE], 5
    jmp .Lbe_st_dn
.Lbe_st_die:
    vxorps xmm1, xmm1, xmm1
.Lbe_st_dn:
    vmovss [r15 + V_ENV], xmm1
    vmovss [r14 + FEB_ENV_ARR + r13*4], xmm1
    vmovss [rsp + 36], xmm1                 /* env_next */

    /* 3. V_FENV 6 kHz -> 48 kHz 8-lane linear ramp */
    vmovss xmm2, [r15 + V_FENV]
    vmulss xmm3, xmm2, [r14 + FEB_FENV_R8E]
    vmovss [r15 + V_FENV], xmm3
    vmovss [rsp + 40], xmm3                 /* fenv1 */
    vsubss xmm3, xmm3, xmm2
    vmulss xmm3, xmm3, [rdi - 68]
    vbroadcastss ymm4, xmm2
    vbroadcastss ymm5, xmm3
    vfmadd231ps ymm4, ymm5, [rip + v_ramp07]
    mov eax, r13d ; shl eax, 5
    vmovups [r14 + FEB_FENV_BUF + rax], ymm4

    /* 4. V_TENV 6 kHz -> 48 kHz * 2.0 ms C2 quintic smootherstep onset (age < 96) */
    vmovss xmm2, [r15 + V_TENV]
    vmulss xmm3, xmm2, [rbp + VF_TRANS_R8]
    vmovss [r15 + V_TENV], xmm3
    vsubss xmm3, xmm3, xmm2
    vmulss xmm3, xmm3, [rdi - 68]
    vbroadcastss ymm4, xmm2
    vbroadcastss ymm5, xmm3
    vfmadd231ps ymm4, ymm5, [rip + v_ramp07]
    mov ecx, [r15 + V_AGE]
    cmp ecx, 96
    jae .Lbe_tenv_st
    vcvtsi2ss xmm6, xmm6, ecx
    vbroadcastss ymm6, xmm6
    vaddps ymm6, ymm6, [rip + v_ramp07]
    vbroadcastss ymm7, [rip + fe_inv96]
    vmulps ymm6, ymm6, ymm7
    vminps ymm6, ymm6, [rip + v_one]
    vmulps ymm7, ymm6, ymm6
    vmulps ymm7, ymm7, ymm6                 /* u^3 */
    vmovaps ymm8, [rip + fe_v_six]
    vfmsub213ps ymm8, ymm6, [rip + fe_v_fifteen]
    vfmadd213ps ymm8, ymm6, [rip + fe_v_ten]
    vmulps ymm7, ymm7, ymm8
    vmulps ymm4, ymm4, ymm7
.Lbe_tenv_st:
    vmovups [r14 + FEB_TENV_BUF + rax], ymm4

    /* 5. V_PLUCK / Arp Pulse (tex 12, 3.5 ms C2 smootherstep to VE_ARP_PEAK) */
    vmovss xmm2, [rdi - 128]               /* plk_blend = 1.0 */
    vmovss xmm7, [rdi - 128]               /* plk_next = 1.0 */
    cmp DWORD PTR [rsp + 68], 12
    je .Lbe_do_arp
    vmovss xmm0, [rbp + VF_PLK_R8]
    vucomiss xmm0, [rdi - 124]
    jbe .Lbe_plk_dn
    vmulss xmm7, xmm0, [r15 + V_PLUCK]
    vmovss [r15 + V_PLUCK], xmm7
    vmovss xmm2, [rdi - 84]
    vfmadd231ss xmm2, xmm7, [rdi + 4]  /* 0.40 + 0.60*plk */
    jmp .Lbe_plk_dn

.Lbe_do_arp:
    vmovss xmm3, [r15 + V_PLUCK]
    vmovss xmm4, [r15 + V_ARP_PH]
    vmovss xmm0, [rbx + PO_ARP_INC]
    vfmadd231ss xmm4, xmm0, [rdi - 28]    /* arp_ph += 8*PO_ARP_INC */
    vucomiss xmm4, [rdi - 128]
    jb .Lbe_arp_nw
    vsubss xmm4, xmm4, [rdi - 128]
    cmp BYTE PTR [r15 + V_GATE], 0
    je .Lbe_arp_nw
    mov eax, [r15 + V_ARP_STEP] ; inc eax ; and eax, 7 ; mov [r15 + V_ARP_STEP], eax
    lea rcx, [rip + p2_tbl_arp_acc] ; mov eax, [rcx + rax*4]
    mov [r15 + V_ARP_PEAK], eax ; mov [rbp + VE_ARP_PEAK], eax
    mov edx, 1 ; mov cl, r13b ; shl edx, cl
    or [r14 + FEB_ARP_WRAP_MASK], edx
    vmovss [rbp + VE_ARP_BASE], xmm3
    vmovss xmm5, [rip + fe_arp_att_u8]
    vmovss [rbp + VE_ARP_ATT], xmm5
    jmp .Lbe_arp_eval
.Lbe_arp_nw:
    vmovss xmm5, [rbp + VE_ARP_ATT]
    vucomiss xmm5, [rdi - 124]
    jbe .Lbe_arp_dec
    vaddss xmm5, xmm5, [rip + fe_arp_att_u8]
    vminss xmm5, xmm5, [rdi - 128]
    vmovss [rbp + VE_ARP_ATT], xmm5
.Lbe_arp_eval:
    /* C2 quintic smootherstep(u) from VE_ARP_BASE -> VE_ARP_PEAK! */
    vmulss xmm6, xmm5, xmm5
    vmulss xmm6, xmm6, xmm5
    vmovss xmm7, [rip + fe_6]
    vfmsub213ss xmm7, xmm5, [rip + fe_15]
    vfmadd213ss xmm7, xmm5, [rip + fe_10]
    vmulss xmm6, xmm6, xmm7                 /* s5(u) in [0, 1] */
    vmovss xmm7, [rbp + VE_ARP_BASE]
    vmovss xmm8, [rbp + VE_ARP_PEAK]        /* wired hook for w2-dsp-phys-2! */
    vsubss xmm8, xmm8, xmm7
    vfmadd231ss xmm7, xmm8, xmm6            /* plk_next */
    vucomiss xmm5, [rdi - 128]
    jb .Lbe_arp_st
    vxorps xmm5, xmm5, xmm5
    vmovss [rbp + VE_ARP_ATT], xmm5
    jmp .Lbe_arp_st
.Lbe_arp_dec:
    vmulss xmm7, xmm3, [rip + fe_arp_d8]
.Lbe_arp_st:
    vmovss [r15 + V_ARP_PH], xmm4
    vmovss [r15 + V_PLUCK], xmm7
    vmovss xmm2, [rip + p2_fc_38]
    vfmadd231ss xmm2, xmm7, [rip + fe_062]
.Lbe_plk_dn:
    vmovss [r14 + FEB_PLK_ARR + r13*4], xmm7
    vmovss [rsp + 44], xmm7                 /* plk_next */
    vmovss [rsp + 48], xmm2                 /* plk_blend */

    /* 6. Exact C0-continuous 48 kHz FEB_AMP_BUF[s*8] */
    vmovss xmm3, [rsp + 36]                 /* env_next */
    vmulss xmm3, xmm3, xmm2                 /* * plk_blend */
    /* Trumpets and softly bowed strings speak at once but take longer to fill out: gain 1 - fill / (1 + (t / T)^4), T 0.6 s, trumpet 0.3 s */
    vmovss xmm0, [r15 + V_FILL] ; vucomiss xmm0, [rdi - 124] ; ja .Lbe_fill_on
    vucomiss xmm0, [rip + fill_held] ; ja .Lbe_nfill                       /* 0 or slurred; -2 - x = released at x */
    vmovss xmm1, [rip + fill_held] ; vsubss xmm0, xmm1, xmm0 ; vfnmadd231ss xmm3, xmm3, xmm0 ; jmp .Lbe_nfill
.Lbe_fill_on:
    vcvtsi2ss xmm1, xmm1, DWORD PTR [r15 + V_AGE] ; vmulss xmm1, xmm1, [rip + st_fill_t]
    cmp DWORD PTR [rbx + PO_TEXTURE], 5 ; jne .Lbe_fill_mid ; vmulss xmm1, xmm1, [rip + br_fill_t] ; jmp .Lbe_fill_st
.Lbe_fill_mid:                              /* strings around C4 take longest: T * 1.3 there, back to 0.6 s at C3 and C5 */
    movzx eax, BYTE PTR [r15 + V_NOTE] ; sub eax, 60 ; imul eax, eax ; neg eax ; add eax, 144 ; jle .Lbe_fill_st
    vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + st_fill_mid] ; vfnmadd231ss xmm1, xmm1, xmm0 ; vmovss xmm0, [r15 + V_FILL]
.Lbe_fill_st:
    vmulss xmm1, xmm1, xmm1 ; vfmadd213ss xmm1, xmm1, [rdi - 128] ; vdivss xmm0, xmm0, xmm1 ; vfnmadd231ss xmm3, xmm3, xmm0
    cmp BYTE PTR [r15 + V_STAGE], 4 ; jb .Lbe_nfill                        /* released: the breath or bow has stopped, so it fills no further */
    vmovss xmm1, [rip + fill_held] ; vsubss xmm1, xmm1, xmm0 ; vmovss [r15 + V_FILL], xmm1
.Lbe_nfill:
    /* Slurred: one player cannot hold two notes, so the old one gives way a little until its key goes up, and comes back if that takes over 0.3 s */
    cmp BYTE PTR [r15 + V_STAGE], 4 ; jae .Lbe_dk_g                  /* released: as it is */
    vxorps xmm0, xmm0, xmm0 ; vmovss xmm1, [rip + leg_dk_up] ; lea rax, [r15 - V_BIAS] ; cmp rax, [rip + dsp_leg_duck] ; jne .Lbe_dk_s
    mov rax, [rip + dsp_leg_new] ; cmp DWORD PTR [rax + 4], LEG_AGE + 14400 ; ja .Lbe_dk_s
    vmovss xmm0, [rip + leg_dk] ; vmovss xmm1, [rip + leg_dk_dn]
.Lbe_dk_s:
    vsubss xmm0, xmm0, [r15 + V_DUCK] ; vfmadd213ss xmm0, xmm1, [r15 + V_DUCK] ; vmovss [r15 + V_DUCK], xmm0
.Lbe_dk_g:
    vfnmadd231ss xmm3, xmm3, [r15 + V_DUCK]
    vmulss xmm3, xmm3, [rsp + 16]           /* * drfa_cur */
    vmulss xmm3, xmm3, [r14 + FEB_VSCALE]   /* * voice_scale */
    lea eax, [r13 + 1] ; vcvtsi2ss xmm0, xmm0, eax ; vmovss xmm1, [rip + dsp_swell_cur]
    vfmadd231ss xmm1, xmm0, [rip + dsp_swell_step] ; vmovss [rsp + 72], xmm1                /* swell */
    vmulss xmm1, xmm1, [rip + fc_swell_g] ; vfmadd231ss xmm3, xmm3, xmm1
    vmovss xmm4, [rsp + 32]                 /* amp_prev */
    vsubss xmm5, xmm3, xmm4
    vmulss xmm5, xmm5, [rdi - 68]
    vbroadcastss ymm6, xmm4
    vbroadcastss ymm7, xmm5
    vfmadd231ps ymm6, ymm7, [rip + v_ramp07]
    mov eax, r13d ; shl eax, 5
    vmovups [r14 + FEB_AMP_BUF + rax], ymm6
    vmovss [rsp + 32], xmm3                 /* amp_prev = amp_next */

    /* 7. Dynamic Vibrato Swell + 6 kHz Pitch Target FEB_PITCH_ARR[s] */
    mov ecx, [r15 + V_AGE]
    vcvtsi2ss xmm0, xmm0, ecx
    vmulss xmm0, xmm0, [rdi - 40]  /* age_s */
    add ecx, 8
    mov [r15 + V_AGE], ecx                  /* advance V_AGE += 8 */

    mov r8d, [rsp + 64]                     /* engine */
    vmovss xmm1, [rdi + 12]          /* 1.15 */
    vmovss xmm2, [r15 + V_VEL]
    vfnmadd231ss xmm1, xmm2, [rdi - 96] /* 1.15 - 0.30*vel */
    lea rcx, [rip + fe_eng_vib_del]
    vmulss xmm1, xmm1, [rcx + r8*4]         /* del_eff */
    vmovss xmm3, [r15 + V_LFO_RMUL] ; vsubss xmm3, xmm3, [rdi - 128] ; vmulss xmm3, xmm3, [rip + fe_4]
    vfmadd231ss xmm1, xmm1, xmm3            /* each note's vibrato sets in a little sooner or later */
    vsubss xmm0, xmm0, xmm1
    lea rcx, [rip + fe_eng_vib_ifd]
    vmulss xmm0, xmm0, [rcx + r8*4]
    vmaxss xmm0, xmm0, [rdi - 124]
    vminss xmm0, xmm0, [rdi - 128]
    vmulss xmm1, xmm0, xmm0
    vmovss xmm3, [rdi - 32]
    vsubss xmm3, xmm3, xmm0 ; vsubss xmm3, xmm3, xmm0
    vmulss xmm1, xmm1, xmm3
    vmulss xmm3, xmm1, [rdi + 4]            /* depth wanders up to +-60% with the slow drift */
    vfmadd231ss xmm1, xmm3, [r15 + V_DRIFT2]
    vmovss [rsp + 52], xmm1
    vmovss [r14 + FEB_VIB_EFF], xmm1

    vmovss xmm3, [rdi - 52]          /* 0.72 */
    vfmadd231ss xmm3, xmm2, [rdi - 112] /* 0.72 + 0.45*vel */
    vmulss xmm3, xmm3, xmm1                 /* vib_vel */
    cmp BYTE PTR [r15 + V_STAGE], 4
    jb .Lbe_vib_nr
    vmovss xmm4, [r15 + V_REL_ENV0]
    vucomiss xmm4, [rdi - 104]
    jbe .Lbe_vib_nr
    vmovss xmm5, [rsp + 36]                 /* env_next */
    vdivss xmm5, xmm5, xmm4
    vmaxss xmm5, xmm5, [rdi - 124]
    vminss xmm5, xmm5, [rdi - 128]
    vmovss xmm4, [rdi - 100]
    vfmadd231ss xmm4, xmm5, [rdi - 112]  /* 0.55 + 0.45*rel_ratio */
    vmulss xmm3, xmm3, xmm4
.Lbe_vib_nr:
    mov eax, [rsp + 68]
    lea rcx, [rip + tex_vib_sc]
    vmulss xmm3, xmm3, [rcx + rax*4]
    vmulss xmm3, xmm3, [rbx + PO_VIB]
    cmp eax, 5 ; jne .Lbe_vib_nbr
    vmovss xmm0, [rip + br_vib_k] ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; je .Lbe_vib_tr ; vmovss xmm0, [rip + br_vib_k + 4]
.Lbe_vib_tr:
    vmulss xmm0, xmm0, [rbx + PO_VIB] ; vminss xmm0, xmm0, [rdi - 128] ; vmulss xmm3, xmm3, xmm0     /* brass players barely use vibrato: as the square of the depth */
.Lbe_vib_nbr:
    vmovss xmm0, [rsp + 72] ; vfmadd231ss xmm3, xmm0, [rip + swell_vib]   /* wheel or pressure: the player adds vibrato */
    vmovss xmm0, [rdi - 128]
    vfmadd231ss xmm0, xmm3, [r14 + FEB_LFO_ARR + r13*4] /* vib_mul */
    vmulss xmm0, xmm0, [rsp + 28]           /* vib_mul * drift_p */
    lea eax, [r13 + 1] ; vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm1, xmm1, [rip + dsp_bend_step] ; vaddss xmm1, xmm1, [rip + dsp_bend_cur]
    vfmadd231ss xmm0, xmm0, xmm1            /* * (1 + bend) */
    vmovss [rsp + 56], xmm0

    /* Exact 6 kHz pitch envelope */
    vmovss xmm1, [r15 + V_PENV_D]
    vmulss xmm0, xmm1, [r15 + V_PENV_AMT]
    vmulss xmm0, xmm0, [r15 + V_VEL]
    vmulss xmm1, xmm1, [r15 + V_PENV_R8]
    vmovss [r15 + V_PENV_D], xmm1
    call dsp_exp2
    vmulss xmm0, xmm0, [rsp + 56]
    vmovss [r14 + FEB_PITCH_ARR + r13*4], xmm0

    /* 8. 6 kHz Cutoff (Brass swell-coupled + Arp muted-pluck) + 16-Tex Release Damper */
    vmovss xmm1, [rsp + 52]
    vmulss xmm1, xmm1, [rdi - 72]
    vaddss xmm1, xmm1, [rdi - 116]
    vmulss xmm1, xmm1, [rbx + PO_LFO_FLT]
    mov eax, [rsp + 68]
    cmp eax, 12
    je .Lbe_cut_arp
    vmovss xmm0, [rsp + 40]
    cmp eax, 5
    jne .Lbe_cut_nbr
    vmulss xmm0, xmm0, [rdi - 116]
    vmovss xmm2, [rsp + 36]
    vfmadd231ss xmm0, xmm2, [rdi - 72]
.Lbe_cut_nbr:
    vmulss xmm0, xmm0, [rbx + PO_FENV_AMT]
    vfmadd231ss xmm0, xmm1, [r14 + FEB_LFO_ARR + r13*4]
    jmp .Lbe_cut_na
.Lbe_cut_arp:
    vmovss xmm2, [rsp + 44]
    vmulss xmm0, xmm2, [rdi - 52]
    vmulss xmm0, xmm0, [rbx + PO_FENV_AMT]
    vfmadd231ss xmm0, xmm2, [rdi - 108]
    vmulss xmm1, xmm1, [rdi - 108]
    vfmadd231ss xmm0, xmm1, [r14 + FEB_LFO_ARR + r13*4]
.Lbe_cut_na:
    vaddss xmm0, xmm0, [r15 + V_VEL_OCT]
    vmovss xmm1, [rsp + 72] ; vfmadd231ss xmm0, xmm1, [rip + fc_swell_oct]
    vaddss xmm0, xmm0, [rsp + 24]
    cmp BYTE PTR [r15 + V_STAGE], 4
    jb .Lbe_cut_nrd
    vmovss xmm1, [r15 + V_REL_ENV0]
    vucomiss xmm1, [rdi - 104]
    jbe .Lbe_cut_nrd
    vmovss xmm2, [rsp + 36]                 /* env_next */
    vdivss xmm2, xmm2, xmm1
    vmovss xmm1, [rdi - 128]
    vsubss xmm1, xmm1, xmm2
    vmaxss xmm1, xmm1, [rdi - 124]
    vminss xmm1, xmm1, [rdi - 128]         /* p_rel in [0, 1] */
    /* Concave release curve q_rel = p_rel * (1.35 - 0.35 * p_rel) */
    vmovss xmm2, [rdi + 84]
    vfnmadd231ss xmm2, xmm1, [rdi - 108]
    vmulss xmm1, xmm1, xmm2
    mov eax, [rsp + 68]
    lea rcx, [rip + fe_tex_rdamp]
    vfmadd231ss xmm0, xmm1, [rcx + rax*4]
.Lbe_cut_nrd:
    mov rsi, rbp
    call .Lfe_calc_glr
    vmovss [r14 + FEB_GL_ARR + r13*4], xmm0
    vmovss [r14 + FEB_GR_ARR + r13*4], xmm1

.Lbe_sub_nx:
    inc r13d
    jmp .Lbe_sub_lp

.Lbe_sub_dn:
    mov eax, [rsp + 32]
    mov [rbp + VE_AMP_PREV], eax            /* persist exact C0 amp_prev */

.Lbe_ret:
    vzeroupper
    mov rsp, [rsp + 0]
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    ret

dsp_fe_filter_nl_block:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    /* 6 pushes = 48 B -> arg7 out_r at [rsp+56], arg8 frames at [rsp+64] */
    mov r11, [rsp + 56]                     /* out_r */
    mov r12d, [rsp + 64]                    /* frames (mult of 8, 8..96) */
    mov rax, rsp
    and rsp, -32
    sub rsp, 1664                           /* [0..1535]: VR_OS (192 stereo pairs), [1536..1663]: locals */
    mov [rsp + 1536], rax                   /* old_rsp */
    mov [rsp + 1544], r9                    /* out_l */
    mov [rsp + 1552], r11                   /* out_r */

    lea r15, [rdi + V_BIAS]
    lea rbp, [rdi + VF_BIAS]
    lea rbx, [rsi + PO_BIAS]
    mov r14, rdx                            /* fe_blk */
    test r12d, r12d
    jle .Lfn_ret

    /* ============================================================== */
    /* PASS 1: HIIR-4c 2x Upsample (in_l/in_r -> [rsp + 0..16*N-1])   */
    /* ============================================================== */
    vmovaps xmm12, [rbp + VF_HIIR_UP]
    vmovaps xmm13, [rbp + VF_HIIR_UP + 16]
    vmovaps xmm10, [rip + hiir_c0]
    vmovaps xmm11, [rip + hiir_c1]
    xor r13d, r13d
    lea r10d, [r12*4]
.Lfn_up_lp:
    cmp r13d, r10d ; jae .Lfn_up_dn
    vmovss xmm0, [rcx + r13]
    vinsertps xmm0, xmm0, [r8 + r13], 0x10
    vmovlhps xmm0, xmm0, xmm0               /* [xL, xR, xL, xR] */
    vfnmadd231ps xmm0, xmm10, xmm12
    vmovaps xmm2, xmm12 ; vfmadd231ps xmm2, xmm10, xmm0 ; vmovaps xmm12, xmm0
    vfnmadd231ps xmm2, xmm11, xmm13
    vmovaps xmm0, xmm13 ; vfmadd231ps xmm0, xmm11, xmm2 ; vmovaps xmm13, xmm2
    vmovaps [rsp + r13*4], xmm0             /* [s0L, s0R, s1L, s1R] */
    add r13d, 4 ; jmp .Lfn_up_lp
.Lfn_up_dn:
    vmovaps [rbp + VF_HIIR_UP], xmm12
    vmovaps [rbp + VF_HIIR_UP + 16], xmm13

    /* ============================================================== */
    /* PASS 2A: Nonlinear ZDF Filter @ 96 kHz (in-place on [rsp])     */
    /* ============================================================== */
    /* Both filters are latency-bound, so up to 4 voices share one 8-lane pass (bit-identical to solo).
     * Each voice queues its buffer here, then renders the next waiting voice nested on its own
     * stack; the innermost voice runs the batch and every outer voice resumes already filtered. */
    mov eax, [rip + lad_n] ; inc DWORD PTR [rip + lad_n]
    shl eax, 5 ; lea rdx, [rip + lad_ctx] ; add rdx, rax
    mov [rdx], rsp ; mov [rdx + 8], r14 ; mov [rdx + 16], r15
.Lfn_q:
    mov eax, [rip + vq_n] ; dec eax ; js .Lfn_run
    mov [rip + vq_n], eax
    lea rdx, [rip + vq_ptr] ; mov rdi, [rdx + rax*8] ; mov esi, r12d ; call dsp_render_voice
    mov r10d, r12d ; shl r10d, 4
    cmp DWORD PTR [rip + lad_n], 0 ; je .Lfn_save_g
    jmp .Lfn_q                                  /* nested voice was still in its onset delay */
.Lfn_run:
    mov eax, [rip + lad_n] ; mov DWORD PTR [rip + lad_n], 0
    cmp eax, 1 ; ja .Lfn_quad
.Lfn_2a:
    vmovq xmm12, QWORD PTR [r15 + V_G_PREV_LR]  /* g_cur [L, R, 0, 0] */
    vmovss xmm0, [r14 + FEB_K_CUR]
    vmovss xmm1, [r14 + FEB_K_STEP]
    vbroadcastss xmm1, xmm1 ; vmovq xmm1, xmm1  /* [dk, dk, 0, 0] */
    vmovaps [rsp + 1568], xmm1
    mov ecx, [rbx + PO_FTYPE]
    mov r10d, r12d ; shl r10d, 4                /* 16 * frames bytes in VR_OS */
    xor r13d, r13d
    test ecx, ecx ; jnz .Lfn_svf

    /* --- FTYPE == 0: 4-Stage Transistor-Style Saturated ZDF Ladder --- */
    vbroadcastss xmm14, xmm0 ; vmovq xmm14, xmm14           /* k_cur [L, R, 0, 0] */
    vbroadcastss xmm15, [rip + fe_lad_alpha]
    vfmadd213ps xmm15, xmm14, [rip + v_one]
    vbroadcastss xmm0, [rip + fe_040]
    vmulps xmm15, xmm15, xmm0 ; vmovq xmm15, xmm15          /* comp_in = 0.40*(1+0.90*k) */
    vbroadcastss xmm2, [rip + fe_036]
    vmulps xmm2, xmm1, xmm2 ; vmovaps [rsp + 1584], xmm2    /* dcomp = 0.36*dk */
    vmovq xmm8,  QWORD PTR [r15 + V_SVF1]                   /* s0 */
    vmovq xmm9,  QWORD PTR [r15 + V_SVF1 + 8]               /* s1 */
    vmovq xmm10, QWORD PTR [r15 + V_SVF2]                   /* s2 */
    vmovq xmm11, QWORD PTR [r15 + V_SVF2 + 8]               /* s3 */
.Lfn_lad_lp:
    cmp r13d, r10d ; jae .Lfn_lad_dn
    /* Refresh dg every 16 OS stereo pairs (128 B = 1 sub-block at 6 kHz) */
    test r13d, 127 ; jnz .Lfn_lad_nog
    mov eax, r13d ; shr eax, 7
    vmovss xmm1, [r14 + FEB_GL_ARR + rax*4]
    vinsertps xmm1, xmm1, [r14 + FEB_GR_ARR + rax*4], 0x10
    vsubps xmm13, xmm1, xmm12
    vbroadcastss xmm2, [rip + fe_inv16]
    vmulps xmm13, xmm13, xmm2               /* dg = (g_tgt[s] - g_cur) * 0.0625 */
.Lfn_lad_nog:
    vmovq xmm0, QWORD PTR [rsp + r13]
    vaddps xmm12, xmm12, xmm13              /* g += dg */
    vaddps xmm14, xmm14, [rsp + 1568]       /* k += dk */
    vaddps xmm15, xmm15, [rsp + 1584]       /* comp_in += 0.36*dk */
    /* u_eff = x * comp_in; u_est = u_eff - k * s3 */
    vmulps xmm4, xmm0, xmm15
    vmovaps xmm0, xmm4 ; vfnmadd231ps xmm0, xmm14, xmm11
    /* 8-wide AVX2 Mystran pivots [tu, t0, t1, t2] = rsqrt_nr(1 + v^2) */
    vmovlhps xmm0, xmm0, xmm8 ; vmovlhps xmm1, xmm9, xmm10
    vinsertf128 ymm0, ymm0, xmm1, 1
    vfmadd213ps ymm0, ymm0, [rip + v_one]
    vrsqrtps ymm1, ymm0 ; vmulps ymm2, ymm0, [rip + v_half]
    vmulps ymm3, ymm1, ymm1 ; vbroadcastss ymm0, [rip + fe_1_5]
    vfnmadd231ps ymm0, ymm2, ymm3 ; vmulps ymm1, ymm1, ymm0
    /* t3 = rsqrt_nr(1 + s3^2); tO = [t0, t1, t2, t3] */
    vmovaps xmm0, xmm11 ; vfmadd213ps xmm0, xmm0, [rip + v_one]
    vrsqrtps xmm2, xmm0 ; vmulps xmm3, xmm0, [rip + v_half]
    vmulps xmm5, xmm2, xmm2 ; vbroadcastss xmm0, [rip + fe_1_5]
    vfnmadd231ps xmm0, xmm3, xmm5 ; vmulps xmm2, xmm2, xmm0
    vperm2f128 ymm2, ymm1, ymm2, 0x21 ; vshufpd ymm2, ymm1, ymm2, 0x5
    /* Each stage integrates g*(sat(in) - sat(out)) like a transistor ladder pair, so the
       passband stays clean and distortion concentrates around and above cutoff.
       inv = rcp_nr(1 + g*tO); h = g*[tu, t0, t1, t2]*inv; p = [s0, s1, s2, s3]*inv */
    vmovlhps xmm5, xmm12, xmm12 ; vinsertf128 ymm5, ymm5, xmm5, 1
    vmovaps ymm7, [rip + v_one]
    vfmadd213ps ymm2, ymm5, ymm7
    vrcpps ymm6, ymm2 ; vfnmadd213ps ymm2, ymm6, ymm7 ; vfmadd213ps ymm6, ymm2, ymm6
    vmulps ymm1, ymm1, ymm5 ; vmulps ymm1, ymm1, ymm6 /* [h0, h1, h2, h3] */
    vmovaps ymm5, ymm1                      /* keep h for the forward cascade */
    vmovlhps xmm0, xmm8, xmm9 ; vmovlhps xmm3, xmm10, xmm11
    vinsertf128 ymm0, ymm0, xmm3, 1
    vmulps ymm0, ymm0, ymm6                 /* [p0, p1, p2, p3] */
    vextractf128 xmm3, ymm1, 1              /* [h2, h3] */
    vextractf128 xmm6, ymm0, 1              /* [p2, p3] */
    /* Mystran-pivot ZDF feedback solve */
    vmovhlps xmm2, xmm1, xmm1 ; vmovhlps xmm7, xmm0, xmm0
    vfmadd231ps xmm7, xmm2, xmm0            /* p1 + h1*p0 */
    vmovhlps xmm2, xmm6, xmm6               /* p3 */
    vfmadd231ps xmm6, xmm3, xmm7            /* p2 + h2*(p1 + h1*p0) */
    vmovhlps xmm7, xmm3, xmm3               /* h3 */
    vfmadd231ps xmm2, xmm7, xmm6            /* S_nl */
    vmulps xmm1, xmm1, xmm3 ; vmovhlps xmm3, xmm1, xmm1 ; vmulps xmm1, xmm1, xmm3 /* G_nl */
    vfmadd231ps xmm2, xmm1, xmm4            /* S_nl + G_nl*u_eff */
    vmovaps xmm7, [rip + v_one]
    vfmadd213ps xmm1, xmm14, xmm7           /* 1 + k*G_nl */
    vrcpps xmm3, xmm1 ; vfnmadd213ps xmm1, xmm3, xmm7 ; vfmadd213ps xmm3, xmm1, xmm3
    vmulps xmm1, xmm2, xmm3                 /* y3_piv */
    /* Forward cascade: y[i] = h[i]*y[i-1] + p[i]; s[i] = 2*y[i] - s[i] */
    vextractf128 xmm6, ymm0, 1              /* [p2, p3] */
    vextractf128 xmm7, ymm5, 1              /* [h2, h3] */
    vfnmadd231ps xmm4, xmm14, xmm1          /* u = u_eff - k*y3 */
    vfmadd213ps xmm4, xmm5, xmm0
    vaddps xmm1, xmm4, xmm4 ; vsubps xmm1, xmm1, xmm8 ; vmovq xmm8, xmm1
    vmovhlps xmm5, xmm5, xmm5 ; vmovhlps xmm0, xmm0, xmm0
    vfmadd213ps xmm4, xmm5, xmm0
    vaddps xmm1, xmm4, xmm4 ; vsubps xmm1, xmm1, xmm9 ; vmovq xmm9, xmm1
    vfmadd213ps xmm4, xmm7, xmm6
    vaddps xmm1, xmm4, xmm4 ; vsubps xmm1, xmm1, xmm10 ; vmovq xmm10, xmm1
    vmovhlps xmm7, xmm7, xmm7 ; vmovhlps xmm0, xmm6, xmm6
    vfmadd231ps xmm0, xmm7, xmm4            /* y3 */
    vaddps xmm1, xmm0, xmm0 ; vsubps xmm1, xmm1, xmm11 ; vmovq xmm11, xmm1
    vbroadcastss xmm1, [rip + fe_2_5] ; vmulps xmm0, xmm0, xmm1
    vmovq QWORD PTR [rsp + r13], xmm0
    add r13d, 8 ; jmp .Lfn_lad_lp
.Lfn_lad_dn:
    vmovq QWORD PTR [r15 + V_SVF1],     xmm8  ; vmovq QWORD PTR [r15 + V_SVF1 + 8], xmm9
    vmovq QWORD PTR [r15 + V_SVF2],     xmm10 ; vmovq QWORD PTR [r15 + V_SVF2 + 8], xmm11
    jmp .Lfn_save_g

    /* --- 2..4 voices: same arithmetic as .Lfn_lad_lp (or SVFSTEP) in lanes [L,R] x 4 ---
     * Keep both loops in step. Spills: [0]=dk [32]=dcomp [64]=h0..h3 [192]=p0..p3 [320]=1.5 */
/* One SVF step on w = x (one voice) or y (four voices): input and output in mm0 */
.macro SVFSTEP w, dk
    vaddps \w\()mm10, \w\()mm10, \w\()mm11              /* g += dg */
    vaddps \w\()mm12, \w\()mm12, [rsp + \dk]       /* k += dk */
    /* Passive SEM damping: k_eff = k + 0.35*(1 - rsqrt_nr(1 + 0.25*ic1^2)) */
    vmulps \w\()mm1, \w\()mm8, \w\()mm8 ; vfmadd213ps \w\()mm1, \w\()mm15, \w\()mm14
    vrsqrtps \w\()mm2, \w\()mm1 ; vmulps \w\()mm3, \w\()mm1, [rip + v_half]
    vmulps \w\()mm4, \w\()mm2, \w\()mm2 ; vbroadcastss \w\()mm1, [rip + fe_1_5] ; vfnmadd231ps \w\()mm1, \w\()mm3, \w\()mm4
    vmulps \w\()mm7, \w\()mm2, \w\()mm1 ; vsubps \w\()mm2, \w\()mm14, \w\()mm7  /* \w\()mm7 = OTA 2 gain at ic1 */
    vmovaps \w\()mm3, \w\()mm12 ; vfmadd231ps \w\()mm3, \w\()mm13, \w\()mm2 /* k_eff */
    /* OTA integrators: v1 += g*sat(hp), v2 += g*sat(v1), sat(x) = x*rsqrt(1 + 0.25*x^2).
       hp pivot = linear solve (x - (k+g)*ic1 - ic2) / (1 + g*(k+g)) */
    vsubps \w\()mm4, \w\()mm0, \w\()mm9                 /* x - ic2 */
    vaddps \w\()mm1, \w\()mm10, \w\()mm3
    vmovaps \w\()mm5, \w\()mm4 ; vfnmadd231ps \w\()mm5, \w\()mm1, \w\()mm8
    vfmadd213ps \w\()mm1, \w\()mm10, \w\()mm14 ; vdivps \w\()mm5, \w\()mm5, \w\()mm1
    vmulps \w\()mm1, \w\()mm5, \w\()mm5 ; vfmadd213ps \w\()mm1, \w\()mm15, \w\()mm14
    vrsqrtps \w\()mm2, \w\()mm1 ; vmulps \w\()mm5, \w\()mm1, [rip + v_half]
    vmulps \w\()mm6, \w\()mm2, \w\()mm2 ; vbroadcastss \w\()mm1, [rip + fe_1_5] ; vfnmadd231ps \w\()mm1, \w\()mm5, \w\()mm6
    vmulps \w\()mm6, \w\()mm2, \w\()mm1
    vmulps \w\()mm6, \w\()mm10, \w\()mm6 ; vmulps \w\()mm7, \w\()mm10, \w\()mm7 /* ga, gb */
    vaddps \w\()mm2, \w\()mm3, \w\()mm7 ; vfmadd213ps \w\()mm2, \w\()mm6, \w\()mm14
    vmovaps \w\()mm1, \w\()mm8 ; vfmadd231ps \w\()mm1, \w\()mm4, \w\()mm6
    vdivps \w\()mm1, \w\()mm1, \w\()mm2                 /* v1 = (ic1 + ga*(x - ic2)) / (1 + ga*(k + gb)) */
    vmovaps \w\()mm2, \w\()mm9 ; vfmadd231ps \w\()mm2, \w\()mm1, \w\()mm7   /* v2 = ic2 + gb*v1 */
    vaddps \w\()mm4, \w\()mm1, \w\()mm1 ; vsubps \w\()mm8, \w\()mm4, \w\()mm8
    vaddps \w\()mm4, \w\()mm2, \w\()mm2 ; vsubps \w\()mm9, \w\()mm4, \w\()mm9
    cmp DWORD PTR [rbx + PO_FTYPE], 1 ; jne .Lfn_sf2\w ; vmovaps \w\()mm0, \w\()mm2 ; jmp .Lfn_sf_st\w
.Lfn_sf2\w: cmp DWORD PTR [rbx + PO_FTYPE], 2 ; jne .Lfn_sf3\w ; vmulps \w\()mm0, \w\()mm1, \w\()mm12 ; jmp .Lfn_sf_st\w
.Lfn_sf3\w: cmp DWORD PTR [rbx + PO_FTYPE], 3 ; jne .Lfn_sf4\w
    vfnmadd231ps \w\()mm0, \w\()mm1, \w\()mm3 ; vsubps \w\()mm0, \w\()mm0, \w\()mm2 ; jmp .Lfn_sf_st\w
.Lfn_sf4\w:
    vfnmadd231ps \w\()mm0, \w\()mm1, \w\()mm3
.Lfn_sf_st\w:
.endm
.macro Q4LOAD y, x, xt, ofs
    mov rax, [rcx + 16]  ; vmovsd \x,  QWORD PTR [rax + \ofs]
    mov rax, [rcx + 48]  ; vmovhps \x, \x, QWORD PTR [rax + \ofs]
    mov rax, [rcx + 80]  ; vmovsd \xt, QWORD PTR [rax + \ofs]
    mov rax, [rcx + 112] ; vmovhps \xt, \xt, QWORD PTR [rax + \ofs]
    vinsertf128 \y, \y, \xt, 1
.endm
.macro Q4SAVE y, x, xt, ofs
    vextractf128 \xt, \y, 1
    mov rax, [rcx + 16]  ; vmovlps QWORD PTR [rax + \ofs], \x
    mov rax, [rcx + 48]  ; vmovhps QWORD PTR [rax + \ofs], \x
    mov rax, [rcx + 80]  ; vmovlps QWORD PTR [rax + \ofs], \xt
    mov rax, [rcx + 112] ; vmovhps QWORD PTR [rax + \ofs], \xt
.endm
.macro Q4FEB y, x, xt, ofs                       /* one broadcast fe_blk float per voice */
    mov rax, [rcx + 8]   ; vmovss \x,  [rax + \ofs]
    mov rax, [rcx + 40]  ; vinsertps \x,  \x,  [rax + \ofs], 0x20
    mov rax, [rcx + 72]  ; vmovss \xt, [rax + \ofs]
    mov rax, [rcx + 104] ; vinsertps \xt, \xt, [rax + \ofs], 0x20
    vinsertf128 \y, \y, \xt, 1 ; vmovsldup \y, \y
.endm
.macro Q4RSQ d, v                                /* d = rsqrt_nr(1 + v^2); clobbers ymm6, ymm7 */
    vmovaps \d, \v ; vfmadd213ps \d, \d, [rip + v_one]
    vrsqrtps ymm6, \d ; vmulps \d, \d, [rip + v_half]
    vmulps ymm7, ymm6, ymm6
    vfnmadd213ps \d, ymm7, [rsp + 320] ; vmulps \d, \d, ymm6
.endm
.macro Q4HP i, s                                 /* ymm0 = sat gain in -> out; h[i], p[i] to stack */
    Q4RSQ ymm1, \s
    vmovaps ymm7, [rip + v_one]
    vmovaps ymm2, ymm1 ; vfmadd213ps ymm2, ymm12, ymm7
    vrcpps ymm6, ymm2 ; vfnmadd213ps ymm2, ymm6, ymm7 ; vfmadd213ps ymm6, ymm2, ymm6
    vmulps ymm0, ymm0, ymm12 ; vmulps ymm0, ymm0, ymm6 ; vmovaps [rsp + 64 + 32*\i], ymm0
    vmulps ymm6, ymm6, \s ; vmovaps [rsp + 192 + 32*\i], ymm6
    vmovaps ymm0, ymm1
.endm
.macro Q4STAGE i, s                              /* ymm0 = h*ymm0 + p; s = 2*ymm0 - s */
    vmovaps ymm1, [rsp + 64 + 32*\i] ; vfmadd213ps ymm0, ymm1, [rsp + 192 + 32*\i]
    vaddps ymm1, ymm0, ymm0 ; vsubps \s, ymm1, \s
.endm
.macro Q4DG dg, g                                /* dg = (g_tgt[s] - g_cur) / 16; clobbers ymm1, ymm2 */
    mov edx, r13d ; shr edx, 5                  /* 4 * sub-block */
    mov rax, [rcx + 8]   ; vmovss xmm1, [rax + FEB_GL_ARR + rdx] ; vinsertps xmm1, xmm1, [rax + FEB_GR_ARR + rdx], 0x10
    mov rax, [rcx + 40]  ; vinsertps xmm1, xmm1, [rax + FEB_GL_ARR + rdx], 0x20 ; vinsertps xmm1, xmm1, [rax + FEB_GR_ARR + rdx], 0x30
    mov rax, [rcx + 72]  ; vmovss xmm2, [rax + FEB_GL_ARR + rdx] ; vinsertps xmm2, xmm2, [rax + FEB_GR_ARR + rdx], 0x10
    mov rax, [rcx + 104] ; vinsertps xmm2, xmm2, [rax + FEB_GL_ARR + rdx], 0x20 ; vinsertps xmm2, xmm2, [rax + FEB_GR_ARR + rdx], 0x30
    vinsertf128 ymm1, ymm1, xmm2, 1
    vsubps \dg, ymm1, \g
    vbroadcastss ymm2, [rip + fe_inv16] ; vmulps \dg, \dg, ymm2
.endm
.macro Q4IN y, x                                 /* next sample pair of each voice; clobbers xmm1 */
    vmovsd \x, QWORD PTR [r8 + r13]  ; vmovhps \x, \x, QWORD PTR [r9 + r13]
    vmovsd xmm1, QWORD PTR [r11 + r13] ; vmovhps xmm1, xmm1, QWORD PTR [rdi + r13]
    vinsertf128 \y, \y, xmm1, 1
.endm
.macro Q4OUT                                     /* ymm0 -> buffers; clobbers xmm1 */
    vextractf128 xmm1, ymm0, 1
    vmovlps QWORD PTR [r8 + r13], xmm0  ; vmovhps QWORD PTR [r9 + r13], xmm0
    vmovlps QWORD PTR [r11 + r13], xmm1 ; vmovhps QWORD PTR [rdi + r13], xmm1
.endm
.Lfn_quad:
    lea rcx, [rip + lad_ctx]
.Lq4_fill:                                      /* unused slots mirror slot 0 (identical stores) */
    cmp eax, 4 ; jae .Lq4_init
    mov edx, eax ; shl edx, 5
    vmovups ymm0, [rcx] ; vmovups [rcx + rdx], ymm0
    inc eax ; jmp .Lq4_fill
.Lq4_init:
    mov rsi, rsp ; sub rsp, 352
    mov r8, [rcx] ; mov r9, [rcx + 32] ; mov r11, [rcx + 64] ; mov rdi, [rcx + 96]
    vbroadcastss ymm0, [rip + fe_1_5] ; vmovaps [rsp + 320], ymm0
    Q4LOAD ymm8,  xmm8,  xmm0, V_SVF1
    Q4LOAD ymm9,  xmm9,  xmm0, V_SVF1+8
    cmp DWORD PTR [rbx + PO_FTYPE], 0 ; jne .Lq4_svf
    Q4LOAD ymm10, xmm10, xmm0, V_SVF2
    Q4LOAD ymm11, xmm11, xmm0, V_SVF2+8
    Q4LOAD ymm12, xmm12, xmm0, V_G_PREV_LR      /* g_cur */
    Q4FEB  ymm14, xmm14, xmm0, FEB_K_CUR        /* k_cur */
    Q4FEB  ymm1,  xmm1,  xmm0, FEB_K_STEP
    vmovaps [rsp], ymm1
    vbroadcastss ymm2, [rip + fe_036] ; vmulps ymm2, ymm1, ymm2 ; vmovaps [rsp + 32], ymm2
    vbroadcastss ymm15, [rip + fe_lad_alpha]
    vfmadd213ps ymm15, ymm14, [rip + v_one]
    vbroadcastss ymm0, [rip + fe_040] ; vmulps ymm15, ymm15, ymm0
    mov r10d, r12d ; shl r10d, 4
    xor r13d, r13d
.Lq4_lp:
    test r13d, 127 ; jnz .Lq4_nog
    Q4DG ymm13, ymm12
.Lq4_nog:
    Q4IN  ymm4, xmm4
    vaddps ymm12, ymm12, ymm13
    vaddps ymm14, ymm14, [rsp]
    vaddps ymm15, ymm15, [rsp + 32]
    vmulps ymm4, ymm4, ymm15                    /* u_eff */
    vmovaps ymm3, ymm4 ; vfnmadd231ps ymm3, ymm14, ymm11
    Q4RSQ ymm0, ymm3
    Q4HP 0, ymm8
    Q4HP 1, ymm9
    Q4HP 2, ymm10
    Q4HP 3, ymm11
    /* S_nl = p3 + h3*(p2 + h2*(p1 + h1*p0)); G_nl = h0*h1*h2*h3 */
    vmovaps ymm1, [rsp + 96] ; vmovaps ymm2, [rsp + 128] ; vmovaps ymm3, [rsp + 160]
    vmovaps ymm0, [rsp + 192]
    vfmadd213ps ymm0, ymm1, [rsp + 224]
    vfmadd213ps ymm0, ymm2, [rsp + 256]
    vfmadd213ps ymm0, ymm3, [rsp + 288]
    vmulps ymm2, ymm2, [rsp + 64] ; vmulps ymm1, ymm1, ymm3 ; vmulps ymm1, ymm1, ymm2
    vfmadd231ps ymm0, ymm1, ymm4
    vmovaps ymm7, [rip + v_one]
    vfmadd213ps ymm1, ymm14, ymm7
    vrcpps ymm3, ymm1 ; vfnmadd213ps ymm1, ymm3, ymm7 ; vfmadd213ps ymm3, ymm1, ymm3
    vmulps ymm1, ymm0, ymm3                     /* y3_piv */
    vmovaps ymm0, ymm4 ; vfnmadd231ps ymm0, ymm14, ymm1
    Q4STAGE 0, ymm8
    Q4STAGE 1, ymm9
    Q4STAGE 2, ymm10
    Q4STAGE 3, ymm11
    vbroadcastss ymm1, [rip + fe_2_5] ; vmulps ymm0, ymm0, ymm1
    Q4OUT
    add r13d, 8 ; cmp r13d, r10d ; jb .Lq4_lp
    Q4SAVE ymm8,  xmm8,  xmm0, V_SVF1
    Q4SAVE ymm9,  xmm9,  xmm0, V_SVF1+8
    Q4SAVE ymm10, xmm10, xmm0, V_SVF2
    Q4SAVE ymm11, xmm11, xmm0, V_SVF2+8
    mov rsp, rsi
    jmp .Lfn_save_g

.Lq4_svf:
    Q4LOAD ymm10, xmm10, xmm0, V_G_PREV_LR      /* g_cur */
    Q4FEB  ymm12, xmm12, xmm0, FEB_K_CUR        /* k_cur */
    Q4FEB  ymm1,  xmm1,  xmm0, FEB_K_STEP
    vmovaps [rsp], ymm1
    vbroadcastss ymm13, [rip + fe_035]
    vmovaps ymm14, [rip + v_one] ; vmovaps ymm15, [rip + v_qtr]
    mov r10d, r12d ; shl r10d, 4
    xor r13d, r13d
.Lq4s_lp:
    test r13d, 127 ; jnz .Lq4s_nog
    Q4DG ymm11, ymm10
.Lq4s_nog:
    Q4IN  ymm0, xmm0
    SVFSTEP y, 0
    Q4OUT
    add r13d, 8 ; cmp r13d, r10d ; jb .Lq4s_lp
    Q4SAVE ymm8,  xmm8,  xmm0, V_SVF1
    Q4SAVE ymm9,  xmm9,  xmm0, V_SVF1+8
    mov rsp, rsi
    jmp .Lfn_save_g

    /* --- FTYPE 1..4: Oberheim-SEM TPT SVF with OTA-Saturated Integrators --- */
.Lfn_svf:
    vmovaps xmm10, xmm12                    /* g_cur [L, R, 0, 0] */
    vbroadcastss xmm12, xmm0 ; vmovq xmm12, xmm12 /* k_cur [L, R, 0, 0] */
    vmovq xmm8, QWORD PTR [r15 + V_SVF1] ; vmovq xmm9, QWORD PTR [r15 + V_SVF1 + 8]
    vbroadcastss xmm13, [rip + fe_035]
    vmovaps xmm14, [rip + v_one] ; vmovaps xmm15, [rip + v_qtr]
.Lfn_svf_lp:
    cmp r13d, r10d ; jae .Lfn_svf_dn
    test r13d, 127 ; jnz .Lfn_svf_nog
    mov eax, r13d ; shr eax, 7
    vmovss xmm1, [r14 + FEB_GL_ARR + rax*4]
    vinsertps xmm1, xmm1, [r14 + FEB_GR_ARR + rax*4], 0x10
    vsubps xmm11, xmm1, xmm10
    vbroadcastss xmm2, [rip + fe_inv16]
    vmulps xmm11, xmm11, xmm2               /* dg */
.Lfn_svf_nog:
    vmovq xmm0, QWORD PTR [rsp + r13]
    SVFSTEP x, 1568
    vmovq QWORD PTR [rsp + r13], xmm0
    add r13d, 8 ; jmp .Lfn_svf_lp
.Lfn_svf_dn:
    vmovq QWORD PTR [r15 + V_SVF1], xmm8 ; vmovq QWORD PTR [r15 + V_SVF1 + 8], xmm9

.Lfn_save_g:
    /* Persist exact final-sub-block target g_L, g_R into V_G_PREV_LR */
    mov eax, r12d ; shr eax, 3 ; dec eax
    mov edx, [r14 + FEB_GL_ARR + rax*4] ; mov [r15 + V_G_PREV_LR], edx
    mov edx, [r14 + FEB_GR_ARR + rax*4] ; mov [r15 + V_G_PREV_LR + 4], edx

    /* ============================================================== */
    /* PASS 2B: 8-Wide AVX2 1st-Order Cancellation-Free ADAA1         */
    /* ============================================================== */
    vmovq xmm8, QWORD PTR [rbp + VF_WS_XPREV]
    vmovq xmm0, QWORD PTR [rsp + r10 - 8]
    vmovq QWORD PTR [rbp + VF_WS_XPREV], xmm0 /* save last raw 96 kHz filter sample */
    vmovaps ymm13, [rip + v_one]
    cmp DWORD PTR [r14 + FEB_DRV_RAMP], 0
    jne .Lfn_adaa_dyn

    /* --- Static fast path (p_prev_dirty == 0 or drv_g unchanged) --- */
    vbroadcastss ymm10, [rbx + PO_DRV_G]
    vbroadcastss ymm11, [rbx + PO_DRV_BIAS]
    vbroadcastss ymm12, [rbx + PO_DRV_TB]
    vbroadcastss ymm14, [rbx + PO_DRV_NORM] /* normalize BEFORE HIIR dn -> zero state jump on 0<->1! */
    vfmadd213ps xmm8, xmm10, xmm11          /* u_prev */
    vmulps xmm9, xmm8, xmm8 ; vaddps xmm9, xmm9, xmm13 ; vsqrtps xmm9, xmm9
    vmovlhps xmm8, xmm8, xmm8 ; vinsertf128 ymm8, ymm8, xmm8, 1
    vmovlhps xmm9, xmm9, xmm9 ; vinsertf128 ymm9, ymm9, xmm9, 1
    xor r13d, r13d
.Lfn_adaa_st_lp:
    cmp r13d, r10d ; jae .Lfn_pass3
    vmovaps ymm0, [rsp + r13]
    vfmadd213ps ymm0, ymm10, ymm11
    vmulps ymm1, ymm0, ymm0 ; vaddps ymm1, ymm1, ymm13 ; vsqrtps ymm1, ymm1
    vperm2f128 ymm2, ymm8, ymm0, 0x21 ; vshufpd ymm2, ymm2, ymm0, 0x5
    vperm2f128 ymm3, ymm9, ymm1, 0x21 ; vshufpd ymm3, ymm3, ymm1, 0x5
    vmovaps ymm8, ymm0 ; vmovaps ymm9, ymm1
    vaddps ymm0, ymm0, ymm2 ; vaddps ymm1, ymm1, ymm3
    vdivps ymm0, ymm0, ymm1 ; vsubps ymm0, ymm0, ymm12
    vmulps ymm0, ymm0, ymm14
    vmovaps [rsp + r13], ymm0
    add r13d, 32 ; jmp .Lfn_adaa_st_lp

    /* --- Dynamic 96 kHz live Grit slew path (8-wide AVX2, exact 0 DC & zero bow!) --- */
.Lfn_adaa_dyn:
    vbroadcastss ymm12, [r14 + FEB_D_CUR]   /* d0 */
    vbroadcastss ymm14, [r14 + FEB_D_STEP]  /* dd */
    /* Compute initial previous-sample (b_p, sb_p, u_p, s_p) from d0 & x_prev */
    vbroadcastss xmm10, [rip + fe_adaa_bsl]
    vmulps xmm10, xmm12, xmm10
    vbroadcastss xmm0, [rip + fe_022]
    vminps xmm10, xmm10, xmm0               /* b_p */
    vmulps xmm11, xmm10, xmm10 ; vaddps xmm11, xmm11, xmm13 ; vsqrtps xmm11, xmm11 /* sb_p */
    vfmadd213ps xmm8, xmm12, xmm10          /* u_p = d0*x_prev + b_p */
    vmulps xmm9, xmm8, xmm8 ; vaddps xmm9, xmm9, xmm13 ; vsqrtps xmm9, xmm9 /* s_p */
    vmovlhps xmm8, xmm8, xmm8   ; vinsertf128 ymm8, ymm8, xmm8, 1
    vmovlhps xmm9, xmm9, xmm9   ; vinsertf128 ymm9, ymm9, xmm9, 1
    vmovlhps xmm10, xmm10, xmm10 ; vinsertf128 ymm10, ymm10, xmm10, 1
    vmovlhps xmm11, xmm11, xmm11 ; vinsertf128 ymm11, ymm11, xmm11, 1
    /* d_vec = d0 + dd * [1,1,2,2,3,3,4,4], dd_half = 0.5*dd, d_step4 = 4*dd */
    vfmadd231ps ymm12, ymm14, [rip + fe_v_pair14]
    vmulps ymm15, ymm14, [rip + v_half]  /* 0.5*dd */
    vbroadcastss ymm0, [rip + fe_4]
    vmulps ymm14, ymm14, ymm0               /* 4.0*dd */
    xor r13d, r13d
.Lfn_adaa_dyn_lp:
    cmp r13d, r10d ; jae .Lfn_pass3
    vmovaps ymm0, [rsp + r13]               /* x (4 stereo pairs) */
    vbroadcastss ymm1, [rip + fe_adaa_bsl]
    vmulps ymm1, ymm12, ymm1
    vbroadcastss ymm2, [rip + fe_022]
    vminps ymm1, ymm1, ymm2                 /* b = min(0.12247449*d, 0.22) */
    vmulps ymm2, ymm1, ymm1 ; vaddps ymm2, ymm2, ymm13 ; vsqrtps ymm2, ymm2 /* sb */
    vfmadd213ps ymm0, ymm12, ymm1           /* u = d*x + b */
    vmulps ymm3, ymm0, ymm0 ; vaddps ymm3, ymm3, ymm13 ; vsqrtps ymm3, ymm3 /* s */
    /* Shift previous stereo pairs for u_p, s_p */
    vperm2f128 ymm4, ymm8, ymm0, 0x21 ; vshufpd ymm4, ymm4, ymm0, 0x5
    vperm2f128 ymm5, ymm9, ymm3, 0x21 ; vshufpd ymm5, ymm5, ymm3, 0x5
    vmovaps ymm8, ymm0 ; vmovaps ymm9, ymm3
    vaddps ymm0, ymm0, ymm4 ; vaddps ymm3, ymm3, ymm5
    vdivps ymm0, ymm0, ymm3                 /* y_raw = (u + u_p)/(s + s_p) */
    /* Exact zero-input ADAA subtraction: y_zero = (b + b_p)/(sb + sb_p) -> EXACT 0 DC! */
    vperm2f128 ymm4, ymm10, ymm1, 0x21 ; vshufpd ymm4, ymm4, ymm1, 0x5
    vperm2f128 ymm5, ymm11, ymm2, 0x21 ; vshufpd ymm5, ymm5, ymm2, 0x5
    vmovaps ymm10, ymm1 ; vmovaps ymm11, ymm2
    vaddps ymm6, ymm1, ymm4                 /* b + b_p */
    vaddps ymm7, ymm2, ymm5                 /* sb + sb_p */
    vdivps ymm3, ymm6, ymm7                 /* y_zero */
    vsubps ymm0, ymm0, ymm3                 /* y_raw - y_zero */
    /* Exact midpoint small-signal unity norm: ((1 + b_mid^2)^(3/2)) / d_mid */
    vmulps ymm6, ymm6, [rip + v_half]    /* b_mid = 0.5*(b + b_p) */
    vfmadd213ps ymm6, ymm6, ymm13           /* 1 + b_mid^2 */
    vsqrtps ymm4, ymm6                      /* sqrt(1 + b_mid^2) */
    vmulps ymm6, ymm6, ymm4                 /* (1 + b_mid^2)^(3/2) */
    vsubps ymm5, ymm12, ymm15               /* d_mid = d_vec - 0.5*dd */
    vmaxps ymm5, ymm5, [rip + fe_v_deff_min]
    vdivps ymm6, ymm6, ymm5                 /* norm_mid */
    vmulps ymm0, ymm0, ymm6                 /* normalized 96 kHz output! */
    vmovaps [rsp + r13], ymm0
    vaddps ymm12, ymm12, ymm14              /* d_vec += 4*dd */
    add r13d, 32 ; jmp .Lfn_adaa_dyn_lp

    /* ============================================================== */
    /* PASS 3: HIIR-4c 2x Downsample + 0.5 + 11.5 Hz DC Blocker       */
    /* ============================================================== */
.Lfn_pass3:
    vmovaps xmm9, [rip + v_half]         /* both ADAA paths output unity-normalized 96 kHz! */
    mov rdx, [rsp + 1544]                   /* out_l */
    mov rcx, [rsp + 1552]                   /* out_r */
    vmovaps xmm14, [rbp + VF_HIIR_DN]
    vmovaps xmm15, [rbp + VF_HIIR_DN + 16]
    vmovq xmm12, QWORD PTR [rbp + VF_HIIR_ODD]
    vmovq xmm13, QWORD PTR [rbp + VF_DC_S]
    vmovaps xmm10, [rip + hiir_c0]
    vmovaps xmm11, [rip + hiir_c1]
    vbroadcastss xmm8, [rip + fe_dc_r]
    xor r13d, r13d
    lea r10d, [r12*4]
.Lfn_dn_lp:
    cmp r13d, r10d ; jae .Lfn_dn_dn
    vmovaps xmm0, [rsp + r13*4]
    vmovhlps xmm3, xmm0, xmm0
    vmovlhps xmm0, xmm0, xmm12
    vmovaps xmm12, xmm3
    vfnmadd231ps xmm0, xmm10, xmm14
    vmovaps xmm2, xmm14 ; vfmadd231ps xmm2, xmm10, xmm0 ; vmovaps xmm14, xmm0
    vfnmadd231ps xmm2, xmm11, xmm15
    vmovaps xmm0, xmm15 ; vfmadd231ps xmm0, xmm11, xmm2 ; vmovaps xmm15, xmm2
    vmovhlps xmm1, xmm0, xmm0
    vaddps xmm0, xmm0, xmm1
    vmulps xmm0, xmm0, xmm9
    /* 11.5 Hz DF2T 1-pole DC blocker (R = 0.9985) */
    vaddps xmm2, xmm0, xmm13
    vmovaps xmm1, xmm8 ; vfmsub213ps xmm1, xmm2, xmm0 ; vmovaps xmm13, xmm1
    vmovss [rdx + r13], xmm2
    vextractps [rcx + r13], xmm2, 1
    add r13d, 4 ; jmp .Lfn_dn_lp
.Lfn_dn_dn:
    vmovaps [rbp + VF_HIIR_DN], xmm14
    vmovaps [rbp + VF_HIIR_DN + 16], xmm15
    vmovq QWORD PTR [rbp + VF_HIIR_ODD], xmm12
    vmovq QWORD PTR [rbp + VF_DC_S], xmm13

.Lfn_ret:
    vzeroupper
    mov rsp, [rsp + 1536]
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    ret

dsp_fe_pitch_subblock:
    mov ecx, ecx
    lea rax, [rdi + V_BIAS]
    lea r9,  [rsi + PO_BIAS]
    vmovss xmm6, [rax + V_PITCH_PREV]
    vmovss xmm7, [rdx + FEB_PITCH_ARR + rcx*4]
    vmovss [rax + V_PITCH_PREV], xmm7
    /* base_inc4 = [V_INC1, V_INC2, V_INC1*COMPL_RAT, V_INC1*COMPR_RAT] */
    vmovq xmm0, QWORD PTR [rax + V_INC1]
    vbroadcastss xmm2, xmm0
    vmovq xmm3, QWORD PTR [r9 + PO_COMPL_RAT]
    vmulps xmm3, xmm3, xmm2
    vmovlhps xmm0, xmm0, xmm3               /* base_inc4 */
    vbroadcastss xmm6, xmm6
    vbroadcastss xmm7, xmm7
    vmulps xmm1, xmm0, xmm6                 /* dt0[4] */
    vmulps xmm2, xmm0, xmm7                 /* dt1[4] */
    vbroadcastss xmm3, [rip + fe_049]
    vbroadcastss xmm4, [rip + fe_00025]
    vminps xmm1, xmm1, xmm3 ; vmaxps xmm1, xmm1, xmm4
    vminps xmm2, xmm2, xmm3 ; vmaxps xmm2, xmm2, xmm4
    vmovaps xmm5, [rip + v_one]
    vdivps xmm3, xmm5, xmm1                 /* idt0[4] */
    vsubps xmm2, xmm2, xmm1
    vbroadcastss xmm4, [rip + fe_inv8]
    vmulps xmm2, xmm2, xmm4                 /* ddt1[4] */
    vunpcklps xmm4, xmm1, xmm3 ; vmovups [r8 + 0],  xmm4 /* dt1,idt1,dt2,idt2 */
    vunpckhps xmm4, xmm1, xmm3 ; vmovups [r8 + 16], xmm4 /* dtcl,idtcl,dtcr,idtcr */
    vmovups [r8 + 32], xmm2                              /* ddt1,ddt2,ddtcl,ddtcr */
    ret

dsp_fe_mix_block:
    test r9d, r9d
    jle .Lmx_ret
    lea r10, [rdi + V_BIAS]
    lea r11, [rdi + VF_BIAS]
    vbroadcastss ymm4, [r10 + V_PAN_LR]
    vbroadcastss ymm5, [r10 + V_PAN_LR + 4]
    xor eax, eax
    lea r9d, [r9*4]
.Lmx_lp:
    cmp eax, r9d ; jae .Lmx_dn
    vmovups ymm12, [rsi + FEB_AMP_BUF + rax]
    vmulps ymm0, ymm12, [rdx + rax] ; vmulps ymm0, ymm0, ymm4
    vmulps ymm1, ymm12, [rcx + rax] ; vmulps ymm1, ymm1, ymm5
    vaddps ymm2, ymm0, [r8 + rax]
    vmovups [r8 + rax], ymm2
    vaddps ymm2, ymm1, [r8 + MIX_BUF_R_OFFSET + rax]
    vmovups [r8 + MIX_BUF_R_OFFSET + rax], ymm2
    add eax, 32 ; jmp .Lmx_lp
.Lmx_dn:
    /* Exact final-sample V_LAST_LR (fixes legacy off-by-1 bug!) */
    sub r9d, 4 ; js .Lmx_die
    vmovss xmm2, [rsi + FEB_AMP_BUF + r9]
    vmovss xmm0, [rdx + r9] ; vmulss xmm0, xmm0, xmm2 ; vmulss xmm0, xmm0, [r10 + V_PAN_LR]
    vmovss xmm1, [rcx + r9] ; vmulss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [r10 + V_PAN_LR + 4]
    vmovss [r10 + V_LAST_LR], xmm0
    vmovss [r10 + V_LAST_LR + 4], xmm1
.Lmx_die:
    cmp BYTE PTR [r10 + V_STAGE], 5
    jne .Lmx_vzu
    mov BYTE PTR [r10 + V_ACTIVE], 0
    mov DWORD PTR [r10 + V_ENV], 0
    mov DWORD PTR [r11 + VE_AMP_PREV], 0
    mov QWORD PTR [r10 + V_LAST_LR], 0
.Lmx_vzu:
    vzeroupper
.Lmx_ret:
    ret


/* ================================================================== */
/* PART 3: Core Acoustic Physical Models (phys1: T0, 1, 5, 6, 7)      */
/* ================================================================== */
/* Internal 8-sample 1-pole HP -> LP bandpass in-place on [rdi] (xmm1=hp_c, xmm2=lp_c, state [r15+V_NZ_S]) */
.Lp1_bp8:
    vmovss  xmm8, [r15 + V_NZ_S] ; vmovss xmm9, [r15 + V_NZ_S + 4] ; xor ecx, ecx
.Lbp8_l:
    vmovss  xmm0, [rdi + rcx*4]
    vsubss  xmm3, xmm0, xmm8 ; vfmadd231ss xmm8, xmm3, xmm1 ; vsubss xmm0, xmm0, xmm8
    vsubss  xmm3, xmm0, xmm9 ; vfmadd231ss xmm9, xmm3, xmm2
    vmovss  [rdi + rcx*4], xmm9
    inc     ecx ; cmp ecx, 8 ; jb .Lbp8_l
    vmovss  [r15 + V_NZ_S], xmm8 ; vmovss [r15 + V_NZ_S + 4], xmm9
    ret

dsp_blamp4_v:
    vmovaps ymm7, [rip + v_one]
    vaddps  ymm6, ymm7, ymm7
    vxorps  ymm3, ymm3, ymm3
    /* u0 = ph * idt */
    vmulps  ymm4, ymm0, ymm2
    vsubps  ymm5, ymm6, ymm4 ; vmaxps ymm5, ymm5, ymm3
    vmulps  ymm1, ymm5, ymm5 ; vmulps ymm1, ymm1, ymm1 ; vmulps ymm5, ymm5, ymm1
    vsubps  ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3
    vmulps  ymm1, ymm4, ymm4 ; vmulps ymm1, ymm1, ymm1 ; vmulps ymm4, ymm4, ymm1
    vaddps  ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm5, ymm5, ymm4
    /* u1 = (1 - ph) * idt */
    vsubps  ymm4, ymm7, ymm0 ; vmulps ymm4, ymm4, ymm2
    vsubps  ymm0, ymm6, ymm4 ; vmaxps ymm0, ymm0, ymm3
    vmulps  ymm1, ymm0, ymm0 ; vmulps ymm1, ymm1, ymm1 ; vmulps ymm0, ymm0, ymm1
    vsubps  ymm4, ymm7, ymm4 ; vmaxps ymm4, ymm4, ymm3
    vmulps  ymm1, ymm4, ymm4 ; vmulps ymm1, ymm1, ymm1 ; vmulps ymm4, ymm4, ymm1
    vaddps  ymm4, ymm4, ymm4 ; vaddps ymm4, ymm4, ymm4 ; vsubps ymm0, ymm0, ymm4
    vaddps  ymm0, ymm0, ymm5
    vbroadcastss ymm3, [rip + p1_inv120]
    vmulps  ymm0, ymm0, ymm3
    ret

/* ------------------------------------------------------------------ */
/* dsp_helm8_v — 8-Wide Hybrid BLAMP4 + Chebyshev Additive Helmholtz  */
/* Input:  ymm0 = ph[0..7], xmm1 = dt, xmm2 = idt, xmm3 = beta        */
/* Output: ymm0 = helm[0..7]                                          */
/* Clobbers: rax, rcx, rdx, ymm0..ymm15 (preserves rbx,rbp,rdi,rsi,r8..r15) */
/* ------------------------------------------------------------------ */
dsp_helm8_v:
    mov     rax, rsp ; and rsp, -32 ; sub rsp, 128 ; mov [rsp + 112], rax
    /* [rsp+0]=ph8(32B), [rsp+32]=blamp(32B), [rsp+64]=dt, [68]=idt, [72]=beta, [76]=alpha, [80]=hb */
    vmovaps [rsp], ymm0
    vmovss  [rsp + 64], xmm1
    vmovss  [rsp + 68], xmm2
    vmovss  [rsp + 72], xmm3

    /* alpha = clamp((dt - 0.015) * 200.0, 0.0, 1.0) */
    vsubss  xmm4, xmm1, [rbp + 16]
    vmulss  xmm4, xmm4, [rip + p1_str_dt_invw]
    vxorps  xmm5, xmm5, xmm5
    vmaxss  xmm4, xmm4, xmm5
    vminss  xmm4, xmm4, [rbp - 128]
    vmovss  [rsp + 76], xmm4
    vucomiss xmm4, [rbp - 128]
    jae     .Lhv_add

    /* Branch A: Odd-symmetric Helmholtz asymmetric triangle + 2-corner B4 PolyBLAMP4 */
    vbroadcastss ymm10, [rsp + 72]          /* beta */
    vmulps  ymm11, ymm10, [rip + v_half]    /* hb */
    vmovaps ymm12, [rip + v_one]
    vsubps  ymm13, ymm12, ymm10             /* 1 - beta */
    vsubps  ymm14, ymm12, ymm11             /* 1 - hb */
    vmovaps ymm8, [rsp]                     /* ph */
    /* Seg 1 (ph < hb): -2*ph / beta */
    vaddps  ymm0, ymm8, ymm8 ; vxorps ymm1, ymm1, ymm1 ; vsubps ymm0, ymm1, ymm0 ; vdivps ymm9, ymm0, ymm10
    /* Seg 2 (hb <= ph < 1-hb): -1 + 2*(ph-hb)/(1-beta) */
    vsubps  ymm0, ymm8, ymm11 ; vaddps ymm0, ymm0, ymm0 ; vdivps ymm0, ymm0, ymm13 ; vsubps ymm0, ymm0, ymm12
    /* Seg 3 (ph >= 1-hb): 2*(1-ph)/beta */
    vsubps  ymm1, ymm12, ymm8 ; vaddps ymm1, ymm1, ymm1 ; vdivps ymm1, ymm1, ymm10
    vcmpps  ymm2, ymm8, ymm11, 1
    vcmpps  ymm3, ymm8, ymm14, 1
    vblendvps ymm0, ymm1, ymm0, ymm3
    vblendvps ymm15, ymm0, ymm9, ymm2       /* y_raw */

    /* ds * dt = 2*dt / (beta*(1-beta)) */
    vmulps  ymm0, ymm10, ymm13
    vbroadcastss ymm1, [rsp + 64] ; vaddps ymm1, ymm1, ymm1
    vdivps  ymm10, ymm1, ymm0

    /* Corner +ds at frac(ph - hb) */
    vsubps  ymm0, ymm8, ymm11 ; vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1
    vbroadcastss ymm2, [rsp + 68] ; call dsp_blamp4_v ; vmovaps ymm9, ymm0
    /* Corner -ds at frac(ph + hb) */
    vmovaps ymm0, [rsp] ; vaddps ymm0, ymm0, ymm11 ; vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1
    vbroadcastss ymm2, [rsp + 68] ; call dsp_blamp4_v
    vsubps  ymm9, ymm9, ymm0
    vfmadd231ps ymm15, ymm9, ymm10

    vmovss  xmm4, [rsp + 76] ; vxorps xmm5, xmm5, xmm5 ; vucomiss xmm4, xmm5 ; jbe .Lhv_ret
    vmovaps [rsp + 32], ymm15

.Lhv_add:
    /* Branch B: Exact Phase-Matched Bandlimited Chebyshev Additive Helmholtz (n <= 20) */
    vmovss  xmm0, [rbp - 112] ; vdivss xmm0, xmm0, [rsp + 64] ; vcvttss2si ecx, xmm0
    cmp     ecx, 20 ; jle .Lhv_nm ; mov ecx, 20
.Lhv_nm:
    vxorps  ymm15, ymm15, ymm15 ; test ecx, ecx ; jle .Lhv_ad_dn
    vmovaps ymm0, [rsp] ; call dsp_sin8 ; vmovaps ymm9, ymm0          /* s_prev1 */
    vmovaps ymm0, [rsp] ; vaddps ymm0, ymm0, [rip + v_qtr] ; call dsp_sin8
    vaddps  ymm10, ymm0, ymm0                                         /* two_c */
    vxorps  ymm8, ymm8, ymm8                                          /* s_prev2 = 0 */

    /* Scalar Chebyshev for sin(pi*n*beta) via clean broadcast dsp_sin8 */
    vmovss  xmm0, [rsp + 72] ; vmulss xmm0, xmm0, [rbp - 120] ; vmovss [rsp + 80], xmm0
    vbroadcastss ymm0, xmm0 ; call dsp_sin8 ; vmovaps xmm12, xmm0     /* sb_prev1 */
    vmovss  xmm0, [rsp + 80] ; vaddss xmm0, xmm0, [rbp - 116]
    vbroadcastss ymm0, xmm0 ; call dsp_sin8 ; vaddss xmm13, xmm0, xmm0 /* two_cb */
    vxorps  xmm11, xmm11, xmm11                                       /* sb_prev2 = 0 */

    lea     rdx, [rip + p1_str_inv_n2]
    xor     eax, eax
    vmovss  xmm14, [rsp + 64]                                         /* fn = n*dt */
.Lhv_lp:
    test    eax, eax ; jz .Lhv_n1
    vmulps  ymm0, ymm10, ymm9 ; vsubps ymm0, ymm0, ymm8 ; vmovaps ymm8, ymm9 ; vmovaps ymm9, ymm0
    vmulss  xmm0, xmm13, xmm12 ; vsubss xmm0, xmm0, xmm11 ; vmovaps xmm11, xmm12 ; vmovaps xmm12, xmm0
.Lhv_n1:
    vmovss  xmm1, [rbp - 128]
    vucomiss xmm14, [rbp - 84] ; jbe .Lhv_fok
    vmovss  xmm1, [rbp + 60] ; vsubss xmm1, xmm1, xmm14
    vmulss  xmm1, xmm1, [rbp - 44] ; vxorps xmm2, xmm2, xmm2 ; vmaxss xmm1, xmm1, xmm2
.Lhv_fok:
    vmulss  xmm1, xmm1, xmm12 ; vmulss xmm1, xmm1, [rdx + rax*4]
    vbroadcastss ymm1, xmm1 ; vfmadd231ps ymm15, ymm9, ymm1
    vaddss  xmm14, xmm14, [rsp + 64]
    inc     eax ; cmp eax, ecx ; jb .Lhv_lp

    vmovss  xmm0, [rsp + 72] ; vmovss xmm1, [rbp - 128] ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm0, xmm0, xmm1
    vmovss  xmm1, [rip + p1_str_n2_pi2] ; vdivss xmm1, xmm1, xmm0 ; vbroadcastss ymm1, xmm1
    vmulps  ymm15, ymm15, ymm1

.Lhv_ad_dn:
    vmovss  xmm4, [rsp + 76] ; vucomiss xmm4, [rbp - 128] ; jae .Lhv_ret
    vbroadcastss ymm4, xmm4 ; vmovaps ymm0, [rsp + 32]
    vsubps  ymm15, ymm15, ymm0 ; vfmadd213ps ymm15, ymm4, ymm0
.Lhv_ret:
    vmovaps ymm0, ymm15
    mov     rsp, [rsp + 112]
    ret

/* ------------------------------------------------------------------ */
/* dsp_brass_fay8_v — 8-Wide Fay-Poisson Burgers Shock-Wave Brass Osc */
/* Input:  ymm0 = ph[0..7], xmm1 = a, edx = reedy_odd (PO_WAVE2==7)   */
/* Output: ymm0 = y[0..7] (exact zero DC, constant RMS=0.7071)        */
/* Clobbers: ymm0..ymm10 (preserves ymm11..ymm15 & ALL GPRs!)         */
/* ------------------------------------------------------------------ */
dsp_brass_fay8_v:
    vmovaps ymm4, ymm0                        /* ph[0..7] preserved in ymm4! */
    vmovaps xmm0, xmm1                        /* a */
    vmovss  xmm5, [rbp - 128]
    vmulss  xmm3, xmm0, xmm0                  /* a2 */
    vsubss  xmm6, xmm5, xmm3                  /* 1 - a2 */
    vmaxss  xmm6, xmm6, [rip + p1_1e_7]
    vsqrtss xmm6, xmm6, xmm6                  /* s1ma2 */
    vaddss  xmm7, xmm5, xmm3                  /* 1 + a2 */
    vaddss  xmm8, xmm0, xmm0                  /* 2*a */
    vmulss  xmm9, xmm0, [rip + p1_br_b0_k]    /* b0 = 0.24*a */
    vsubss  xmm10, xmm5, xmm9                 /* 1 - b0 */
    vmulss  xmm1, xmm9, xmm9                  /* b0^2 */
    vfmadd231ss xmm1, xmm10, xmm10            /* b0^2 + (1-b0)^2 */
    vmulss  xmm2, xmm9, xmm10 ; vaddss xmm2, xmm2, xmm2
    vfmadd231ss xmm1, xmm2, xmm6              /* rms2 */
    vmaxss  xmm1, xmm1, [rip + p1_1e_7] ; vsqrtss xmm1, xmm1, xmm1
    vdivss  xmm1, xmm5, xmm1                  /* inv_norm */
    vmulss  xmm9, xmm9, xmm1                  /* c_s */
    vmulss  xmm10, xmm10, xmm6 ; vmulss xmm10, xmm10, xmm1 /* c_pk */

    vbroadcastss ymm7, xmm7
    vbroadcastss ymm8, xmm8
    vbroadcastss ymm9, xmm9
    vbroadcastss ymm10, xmm10

    vmovaps ymm0, ymm4 ; call dsp_sin8 ; vmovaps ymm5, ymm0             /* s */
    vaddps  ymm0, ymm4, [rip + v_qtr] ; call dsp_sin8 ; vmovaps ymm6, ymm0 /* c */

    vmovaps ymm1, ymm7 ; vfnmadd231ps ymm1, ymm8, ymm6
    vdivps  ymm0, ymm5, ymm1                  /* pk_pos */
    test    edx, edx ; jz .Lbf_dn
    vmovaps ymm2, ymm7 ; vfmadd231ps ymm2, ymm8, ymm6
    vdivps  ymm2, ymm5, ymm2                  /* pk_neg */
    vbroadcastss ymm3, [rbp - 80]
    vsubps  ymm2, ymm2, ymm0
    vfmadd231ps ymm0, ymm2, ymm3
.Lbf_dn:
    vmulps  ymm0, ymm0, ymm10
    vfmadd231ps ymm0, ymm5, ymm9
    ret

/* ------------------------------------------------------------------ */
/* dsp_rosen_dyn8_v — 8-Wide Dynamic-OQ C0 LF-Rosenberg + 2-Corner    */
/*                    PolyBLAMP4 Glottal Source (Cathedral Choir)     */
/* Input:  ymm0 = ph[0..7], xmm1 = dt, xmm2 = idt, xmm3 = eff,        */
/*         xmm4 = oq_ofs                                              */
/* Output: ymm0 = glottal_y[0..7], ymm1 = open_env[0..7]              */
/* Clobbers: ymm2..ymm15 (preserves ALL GPRs!)                        */
/* ------------------------------------------------------------------ */
dsp_rosen_dyn8_v:
    vmovaps ymm8, ymm0
    vmovaps xmm10, xmm1
    vbroadcastss ymm11, xmm2

    /* p = clamp(0.74 - 0.26*eff + oq_ofs, 0.44, 0.78) */
    vmovss  xmm5, [rip + p1_ch_oq_hi]
    vfnmadd231ss xmm5, xmm3, [rip + p1_ch_oq_sp]
    vaddss  xmm5, xmm5, xmm4
    vmaxss  xmm5, xmm5, [rbp - 64]
    vminss  xmm5, xmm5, [rip + p1_078]

    /* r = min(1-p, max(ta_s*dt, 0.036, 3.2*dt)) */
    vmovss  xmm6, [rip + p1_ch_ta_hi]
    vfnmadd231ss xmm6, xmm3, [rip + p1_ch_ta_sp]
    vmulss  xmm6, xmm6, xmm10
    vmaxss  xmm6, xmm6, [rip + p1_ch_rmin]
    vmulss  xmm7, xmm10, [rbp + 108]
    vmaxss  xmm6, xmm6, xmm7
    vmovss  xmm7, [rbp - 128] ; vsubss xmm7, xmm7, xmm5
    vminss  xmm6, xmm6, xmm7

    vmovss  xmm0, [rbp - 128]
    vdivss  xmm12, xmm0, xmm5                 /* inv_p */
    vdivss  xmm13, xmm0, xmm6                 /* inv_r */
    vmulss  xmm14, xmm6, xmm12                /* r * inv_p */
    vmovss  xmm15, [rbp + 64]
    vfmadd231ss xmm15, xmm14, xmm15           /* a = 2 + 2*r*inv_p */

    vmovss  xmm2, [rbp - 128] ; vfmadd231ss xmm2, xmm14, [rbp - 108]
    vmovss  xmm0, [rip + p1_ch_1p38] ; vdivss xmm14, xmm0, xmm2 /* norm */

    /* Segment 1 [0, p) & open_env */
    vbroadcastss ymm1, xmm5
    vcmpps  ymm2, ymm8, ymm1, 1               /* m1 = (ph < p) */
    vbroadcastss ymm3, xmm12 ; vmulps ymm3, ymm8, ymm3 /* x */
    vbroadcastss ymm4, xmm15 ; vaddps ymm0, ymm4, [rip + v_one]
    vfnmadd213ps ymm0, ymm3, ymm4 ; vmulps ymm9, ymm3, ymm0 ; vandps ymm9, ymm9, ymm2

    vmovaps ymm0, [rip + v_one] ; vsubps ymm0, ymm0, ymm3 ; vmulps ymm0, ymm0, ymm3
    vbroadcastss ymm4, [rip + p1_4_0] ; vmulps ymm0, ymm0, ymm4 ; vandps ymm4, ymm0, ymm2 /* open_env */

    /* Segment 2 [p, p+r): -(1 - (ph-p)*inv_r)^2 */
    vaddss  xmm0, xmm5, xmm6 ; vbroadcastss ymm0, xmm0
    vcmpps  ymm0, ymm8, ymm0, 1 ; vandnps ymm2, ymm2, ymm0
    vsubps  ymm3, ymm8, ymm1 ; vbroadcastss ymm0, xmm13
    vfnmadd213ps ymm0, ymm3, [rip + v_one] ; vmulps ymm0, ymm0, ymm0
    vxorps  ymm0, ymm0, [rip + v_sign_mask] ; vandps ymm0, ymm0, ymm2
    vorps   ymm9, ymm9, ymm0

    /* d0_dt, dp_dt, dc_corr */
    vmulss  xmm0, xmm15, xmm12                /* d0 */
    vaddss  xmm1, xmm15, [rbp + 64] ; vmulss xmm1, xmm1, xmm12
    vaddss  xmm2, xmm13, xmm13 ; vaddss xmm1, xmm1, xmm2 /* dp */
    vaddss  xmm2, xmm0, xmm1
    vmulss  xmm0, xmm0, xmm10 ; vmulss xmm1, xmm1, xmm10
    vmulss  xmm2, xmm2, xmm10 ; vmulss xmm2, xmm2, xmm10 ; vmulss xmm2, xmm2, [rip + p1_inv6]

    /* Pack preserved scalars in ymm10/ymm12 across dsp_blamp4_v calls */
    vmovaps ymm13, ymm4
    vinsertps xmm10, xmm10, xmm5, 0x10
    vinsertps xmm10, xmm10, xmm0, 0x20
    vinsertps xmm10, xmm10, xmm1, 0x30
    vinsertps xmm12, xmm2, xmm14, 0x10

    vmovaps ymm0, ymm8 ; vmovaps ymm2, ymm11 ; call dsp_blamp4_v
    vshufps xmm1, xmm10, xmm10, 0xAA ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm9, ymm0, ymm1

    vshufps xmm1, xmm10, xmm10, 0x55 ; vbroadcastss ymm1, xmm1
    vmovaps ymm0, [rip + v_one] ; vsubps ymm0, ymm0, ymm1 ; vaddps ymm0, ymm0, ymm8
    vroundps ymm3, ymm0, 9 ; vsubps ymm0, ymm0, ymm3
    vmovaps ymm2, ymm11 ; call dsp_blamp4_v
    vshufps xmm1, xmm10, xmm10, 0xFF ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm9, ymm0, ymm1

    vbroadcastss ymm1, xmm12 ; vsubps ymm9, ymm9, ymm1
    vshufps xmm2, xmm12, xmm12, 0x55 ; vbroadcastss ymm2, xmm2
    vmulps  ymm9, ymm9, ymm2

    /* Smooth C1 whistle-register crossfade: dt in [0.020 .. 0.040] */
    vsubss  xmm0, xmm10, [rbp + 68] ; vmulss xmm0, xmm0, [rip + p1_ch_wh_inv]
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vucomiss xmm0, xmm1 ; jbe .Lrdv_dn
    vmulss  xmm1, xmm0, xmm0 ; vmovss xmm2, [rbp - 32] ; vsubss xmm2, xmm2, xmm0 ; vsubss xmm2, xmm2, xmm0
    vmulss  xmm10, xmm1, xmm2
    vmovaps ymm0, ymm8 ; call dsp_sin8
    vbroadcastss ymm1, xmm10
    vsubps  ymm0, ymm0, ymm9 ; vfmadd231ps ymm9, ymm0, ymm1
    vmovaps ymm2, [rip + v_one] ; vsubps ymm2, ymm2, ymm1 ; vmulps ymm13, ymm13, ymm2
.Lrdv_dn:
    vmovaps ymm0, ymm9
    vmovaps ymm1, ymm13
    ret

/* Internal Piano/Harp helper: normalized stiff ratios ymm0 = n*sqrt((1+Bn^2)/(1+B))
 * Input: xmm0 = B, ymm13 = n[8]; Output: ymm0 = ratios; Clobbers: ymm0..ymm3 */
.Lp1_e4_ratios:
    vbroadcastss ymm1, xmm0
    vmovaps ymm2, [rip + v_one]
    vmulps  ymm3, ymm13, ymm13 ; vfmadd231ps ymm2, ymm1, ymm3
    vaddss  xmm3, xmm0, [rbp - 128] ; vbroadcastss ymm3, xmm3
    vdivps  ymm2, ymm2, ymm3 ; vsqrtps ymm2, ymm2
    vmulps  ymm0, ymm2, ymm13
    ret

/* Per-8-sample partial decay from frequency-dependent string loss.
 * Input: ymm0 = ratios, xmm4 = loss multiplier; Output: ymm1; Clobbers: ymm0..ymm3 */
.Lp1_e4_dec:
    vbroadcastss ymm1, [r15 + V_INC1] ; vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm2, [rip + p1_e4_loss2]
    vmulps  ymm3, ymm1, ymm2 ; vmulps ymm2, ymm0, ymm2
    vbroadcastss ymm1, [rip + p1_e4_loss1]
    vaddps  ymm3, ymm3, ymm1 ; vaddps ymm2, ymm2, ymm1
    vmulps  ymm2, ymm2, ymm0
    vbroadcastss ymm1, [r15 + V_INC1] ; vfnmadd231ps ymm2, ymm3, ymm1   /* relative to H1 */
    vbroadcastss ymm0, xmm4 ; vmovaps ymm1, [rip + v_one]
    vfmadd213ps ymm2, ymm0, ymm1
    vbroadcastss ymm0, [r14 + E4S_DIR] ; vaddps ymm2, ymm2, ymm0 ; vdivps ymm1, ymm1, ymm2
    ret

/* Soundboard radiation falls off above ~4.2 kHz: ymm8 *= (1 + (f1 / 4.2k)^4) / (1 + (f / 4.2k)^4).
 * Input: ymm0 = partial frequencies in cycles/sample; Clobbers: ymm0, ymm1 */
.Lp1_e4_sb:
    vbroadcastss ymm1, [rip + p1_e4_sbk] ; vmulps ymm0, ymm0, ymm1
    vmulps  ymm0, ymm0, ymm0 ; vmulps ymm0, ymm0, ymm0 ; vaddps ymm0, ymm0, [rip + v_one]
    vdivps  ymm8, ymm8, ymm0
    vbroadcastss ymm0, [r15 + V_INC1] ; vmulps ymm0, ymm0, ymm1      /* relative to H1 */
    vmulps  ymm0, ymm0, ymm0 ; vmulps ymm0, ymm0, ymm0 ; vfmadd213ps ymm0, ymm8, ymm8 ; vmovaps ymm8, ymm0
    ret

/* Note-on for partials 9..56. Input: ymm14 = 1/hammer (or pluck) bandwidth in partials,
 * r8 = p1_e4x_t0/t7. Same excitation law as partials 1..8, continued with a 1/n taper. */
.Lp1_e4x_on:
    lea     r11, [r15 - V_BIAS + VE4X] ; mov ecx, 6
    vmovaps ymm13, [rip + p1_e4_n_vec]
.Le4xo:
    vbroadcastss ymm0, [rip + fc_8_f] ; vaddps ymm13, ymm13, ymm0
    vmovss  xmm0, [r15 + V_STIFF_B] ; call .Lp1_e4_ratios
    vbroadcastss ymm1, [r15 + V_INC1] ; vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm8, [rbp - 64] ; vsubps ymm8, ymm8, ymm0      /* Nyquist mute */
    vbroadcastss ymm2, [rbp - 44] ; vmulps ymm8, ymm8, ymm2
    vxorps  ymm2, ymm2, ymm2 ; vmaxps ymm8, ymm8, ymm2 ; vminps ymm8, ymm8, [rip + v_one]
    call    .Lp1_e4_sb
    vbroadcastss ymm0, [r8] ; vmulps ymm0, ymm0, ymm13 ; call dsp_sin8
    vandps  ymm0, ymm0, [rip + v_abs_mask] ; vmaxps ymm0, ymm0, [rip + v_qtr]
    vmulps  ymm8, ymm8, ymm0
    vbroadcastss ymm0, [r8 + 4] ; vmulps ymm8, ymm8, ymm0
    vsubps  ymm0, ymm13, [rip + v_one] ; vmulps ymm0, ymm0, ymm14
    vmovaps ymm1, [rip + v_one] ; vfmadd231ps ymm1, ymm0, ymm0
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Le4xo7
    vsqrtps ymm0, ymm1 ; vmulps ymm1, ymm1, ymm0
.Le4xo7:
    vmulps  ymm1, ymm1, ymm13 ; vdivps ymm8, ymm8, ymm1
    vxorps  ymm0, ymm0, ymm0
    vmovaps [r11], ymm0 ; vmovaps [r11 + 32], ymm8
    add     r11, 64 ; dec ecx ; jnz .Le4xo
    ret

dsp_phys1_apply_params:
    mov     ecx, [rdi + 4]                    /* PO_TEXTURE */
    mov     eax, [rip + v_one]                /* 1.0f bit pattern */
    test    ecx, ecx ; jz .Lp1ap_e4
    cmp     ecx, 7 ; je .Lp1ap_e4
    cmp     ecx, 1 ; je .Lp1ap_str
    cmp     ecx, 5 ; je .Lp1ap_br
    cmp     ecx, 6 ; je .Lp1ap_ch
    xor     eax, eax ; ret

.Lp1ap_e4:
    /* Piano/Harp: clear legacy 2-overtone table, lock concert pitch, set 14ms/8ms trans_r8 */
    mov     [rdi + 48], eax                   /* PO_OSC1_RAT = 1.0 */
    mov     QWORD PTR [rdi + 152], 0          /* PO_OV_CNT = 0, PO_OV_FLAGS = 0 */
    mov     edx, [rip + p1_e4_tr8_t0]
    test    ecx, ecx ; jz .Lp1ap_e4t
    mov     edx, [rip + p1_e4_tr8_t7]
.Lp1ap_e4t:
    mov     [rdi + 136], edx                  /* PO_TRANS_R8 */
    mov     eax, 1 ; ret

.Lp1ap_str:
    /* Bowed Strings: concert pitch anchor, clear legacy overtones */
    mov     [rdi + 48], eax                   /* PO_OSC1_RAT = 1.0 */
    mov     QWORD PTR [rdi + 152], 0          /* PO_OV_CNT = 0 */
    mov     eax, 1 ; ret

.Lp1ap_br:
    /* Brass Swell (E0 tex 5): pitch-centered PO_OSC1/2_RAT=1.0, 85ms lip-puff trans_r8 */
    cmp     DWORD PTR [rdi + 0], 0 ; jne .Lp1ap_skip
    mov     [rdi + 48], eax                   /* PO_OSC1_RAT = 1.0 */
    mov     [rdi + 52], eax                   /* PO_OSC2_RAT = 1.0 */
    mov     edx, [rip + p1_br_tr_r8]
    mov     [rdi + 136], edx                  /* PO_TRANS_R8 = 85 ms */
    mov     eax, 1 ; ret

.Lp1ap_ch:
    /* Cathedral Choir (E3 tex 6): concert-pitch O1/O2, bass-safe comp_side = 0.34 */
    cmp     DWORD PTR [rdi + 0], 3 ; jne .Lp1ap_skip
    mov     [rdi + 48], eax                   /* PO_OSC1_RAT = 1.0 */
    mov     [rdi + 52], eax                   /* PO_OSC2_RAT = 1.0 */
    mov     edx, [rip + p1_034]
    mov     [rdi + 144], edx                  /* PO_COMP_SIDE = 0.34 */
    mov     eax, 1 ; ret

.Lp1ap_skip:
    xor     eax, eax ; ret

dsp_phys1_note_on:
    mov     eax, [rsi + 4]                    /* PO_TEXTURE */
    test    eax, eax ; jz .Lp1no_go
    cmp     eax, 7 ; je .Lp1no_go
    cmp     eax, 1 ; je .Lp1no_go
    cmp     eax, 5 ; je .Lp1no_chk_e0
    cmp     eax, 6 ; je .Lp1no_chk_e3
    xor     eax, eax ; ret
.Lp1no_chk_e0:
    cmp     DWORD PTR [rsi + 0], 0 ; je .Lp1no_go
    xor     eax, eax ; ret
.Lp1no_chk_e3:
    cmp     DWORD PTR [rsi + 0], 3 ; je .Lp1no_go
    xor     eax, eax ; ret

.Lp1no_go:
    push    rbp ; push rbx ; push r12 ; push r13 ; push r15
    lea     r15, [rdi + V_BIAS]
    lea     rbx, [rsi + PO_BIAS]
    lea     r12, [rdi + 384]                  /* r12 = voice + 384 (union + V384_*) */
    lea     rbp, [rip + dsp_c64 + 128]
    movzx   r13d, BYTE PTR [r15 + V_NOTE]
    mov     QWORD PTR [rdi + VE4X_HP], 0 ; mov QWORD PTR [rdi + VE4X_HP + 8], 0
    mov     QWORD PTR [rdi + VE4X_LP], 0 ; mov QWORD PTR [rdi + VE4X_LP + 8], 0

    cmp     eax, 1 ; je .Lp1no_str
    cmp     eax, 5 ; je .Lp1no_br
    cmp     eax, 6 ; je .Lp1no_ch

    /* -------- tex 0 (Felt Piano) & tex 7 (Concert Harp) Init -------- */
    /* Zero coherent phases V_AUX[8], Body Band 2 V_BODY[4], VF_EQ_ST[8], V_NZ_S, beat_ab, thud_x */
    vxorps  ymm0, ymm0, ymm0
    vmovaps [r15 + V_AUX], ymm0
    vmovups [r12 + V384_EQ_ST], ymm0
    vmovaps [r15 + V_BODY], xmm0
    mov     QWORD PTR [r15 + V_NZ_S], 0
    mov     DWORD PTR [r15 + V_NZ_S + 8], 0
    mov     QWORD PTR [r12 + VE4_BEAT_A], 0
    mov     DWORD PTR [r12 + VE4_THUD_X], 0

    /* Crisp struck/plucked attack tightening (0.40/3.5ms piano, 0.35/2.5ms harp) */
    vmovss  xmm1, [rbp + 20] ; vmovss xmm2, [r15 + V_VEL]
    vfnmadd231ss xmm1, xmm2, [rbp - 120]
    vmulss  xmm1, xmm1, [rbx + PO_ATT_TAU]
    test    eax, eax ; jnz .Lp1no_e4a7
    vmulss  xmm1, xmm1, [rbp - 84] ; vmaxss xmm1, xmm1, [rip + p1_0035] ; jmp .Lp1no_e4ac
.Lp1no_e4a7:
    vmulss  xmm1, xmm1, [rbp - 108] ; vmaxss xmm1, xmm1, [rip + p1_0025]
.Lp1no_e4ac:
    vucomiss xmm1, [rbp + 72] ; jae .Lp1no_e4ass
    mov     DWORD PTR [r15 + V_ATT_MODE], 0
    vmovss  xmm0, [rip + p1_u8_att] ; vdivss xmm0, xmm0, xmm1 ; call .Lexp_neg
    vmovss  [r15 + V_ATT_R8], xmm0 ; jmp .Lp1no_e4ad
.Lp1no_e4ass:
    mov     DWORD PTR [r15 + V_ATT_MODE], 1
    vmovss  xmm0, [rbp - 40] ; vdivss xmm0, xmm0, xmm1 ; vmovss [r15 + V_ATT_R8], xmm0
.Lp1no_e4ad:


    /* Cache key-tracked inv_kt = clamp(2^((note-60)/24), 0.40, 3.33) in V_ARP_PH (252) */
    lea     ecx, [r13 - 60] ; vcvtsi2ss xmm0, xmm0, ecx
    vmulss  xmm0, xmm0, [rbp + 112] ; call dsp_exp2
    vmaxss  xmm0, xmm0, [rbp - 84] ; vminss xmm0, xmm0, [rip + p1_333]
    vmovss  [r15 + V_ARP_PH], xmm0

    /* Stiff-wire inharmonicity B(note) */
    lea     ecx, [r13 - 60] ; vcvtsi2ss xmm0, xmm0, ecx
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Lp1no_e4b7
    vmulss  xmm0, xmm0, [rip + p1_inv18] ; call dsp_exp2
    vmulss  xmm0, xmm0, [rip + p1_e4_b0_t0]
    vmaxss  xmm0, xmm0, [rbp - 104] ; vminss xmm0, xmm0, [rip + p1_e4_bmax_t0]
    jmp     .Lp1no_e4bst
.Lp1no_e4b7:
    vmulss  xmm0, xmm0, [rip + p1_inv15] ; call dsp_exp2
    vmulss  xmm0, xmm0, [rip + p1_e4_b0_t7]
    vmaxss  xmm0, xmm0, [rbp + 76] ; vminss xmm0, xmm0, [rbp + 24]
.Lp1no_e4bst:
    vmovss  [r15 + V_STIFF_B], xmm0
    vmovaps ymm13, [rip + p1_e4_n_vec] ; call .Lp1_e4_ratios
    vmovaps ymm9, ymm0

    /* reg_sc, v_nl, w1_tint, sub_warmth */
    lea     ecx, [r13 - 48] ; vcvtsi2ss xmm0, xmm0, ecx
    vmovss  xmm1, [rbp + 80] ; vfnmadd231ss xmm1, xmm0, [rbp + 116]
    vmaxss  xmm1, xmm1, [rbp - 112] ; vminss xmm1, xmm1, [rbp + 84]
    vmovss  xmm0, [rbp - 128] ; vdivss xmm0, xmm0, [r15 + V_ARP_PH]
    vmaxss  xmm10, xmm1, xmm0                /* hammer cutoff is near-constant in Hz: bass keeps more partials */
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Lp1no_e4reg
    vsqrtss xmm1, xmm0, xmm0 ; vmulss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm0
    vmulss  xmm10, xmm1, [rip + p1_e4_reg]   /* ^2.5: flat wound-string spectra, near-pure treble */
    vmovss  xmm1, [rbx + PO_CUTOFF_HZ] ; vmulss xmm1, xmm1, [rip + p1_e4_felt] ; vsqrtss xmm1, xmm1, xmm1 ; vsqrtss xmm1, xmm1, xmm1
    vmaxss  xmm1, xmm1, [rbp - 96] ; vminss xmm1, xmm1, [rbp + 96]
    vmulss  xmm10, xmm10, xmm1               /* cutoff sets the hammer felt: low = muted, high = hard */
.Lp1no_e4reg:
    vmovss  xmm1, [r15 + V_VEL] ; vsqrtss xmm2, xmm1, xmm1 ; vmulss xmm11, xmm1, xmm2
    vmovss  xmm12, [rbp - 128]
    mov     ecx, [rbx + PO_WAVE1]
    test    ecx, ecx ; jnz .Lp1no_e4w6 ; vmovss xmm12, [rbp + 120] ; jmp .Lp1no_e4wt
.Lp1no_e4w6:
    cmp     ecx, 6 ; jne .Lp1no_e4wt ; vmovss xmm12, [rip + p1_094]
.Lp1no_e4wt:
    vmulss  xmm10, xmm10, xmm12
    vmovss  xmm13, [rbp - 128] ; vmovss xmm0, [rbx + PO_SUB_G]
    vfmadd231ss xmm13, xmm0, [rbp - 92]

    /* Smooth Nyquist mute window ymm8 */
    vbroadcastss ymm0, [r15 + V_INC1] ; vmulps ymm0, ymm0, ymm9
    vbroadcastss ymm1, [rbp - 64] ; vsubps ymm1, ymm1, ymm0
    vbroadcastss ymm2, [rbp - 44] ; vmulps ymm1, ymm1, ymm2
    vxorps  ymm2, ymm2, ymm2 ; vmaxps ymm1, ymm1, ymm2 ; vminps ymm8, ymm1, [rip + v_one]
    call    .Lp1_e4_sb

    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Lp1no_e4p7
    /* Felt Piano (tex 0): wool-felt hammer contact + bass H1 tilt + keybed knock */
    vmovss  xmm0, [rbp - 36]
    vfmadd231ss xmm0, xmm11, [rip + p1_e4_365]
    vmovss  xmm1, [rbx + PO_OSC2_G] ; vfmadd231ss xmm0, xmm1, [rbp - 100]
    vmulss  xmm0, xmm0, xmm10 ; vmaxss xmm0, xmm0, [rbp - 100]
    vmovss  xmm1, [rbp - 128] ; vdivss xmm0, xmm1, xmm0 ; vbroadcastss ymm0, xmm0 ; vmovaps ymm14, ymm0
    vmulps  ymm0, ymm0, [rip + p1_e4_nm1_vec] ; vmulps ymm0, ymm0, ymm0
    vaddps  ymm0, ymm0, [rip + v_one] ; vsqrtps ymm1, ymm0 ; vmulps ymm0, ymm0, ymm1
    vmovaps ymm1, [rip + p1_e4_piano_w] ; vdivps ymm0, ymm1, ymm0
    lea     ecx, [r13 - 60] ; vcvtsi2ss xmm1, xmm1, ecx ; vandps xmm1, xmm1, [rip + v_abs_mask]
    vmovss  xmm2, [rbp - 128] ; vfnmadd231ss xmm2, xmm1, [rip + p1_e4_mid_k] ; vmaxss xmm2, xmm2, [rbp - 124]
    vbroadcastss ymm1, xmm2 ; vmovaps ymm2, [rip + v_one] ; vfnmadd132ps ymm1, ymm2, [rip + p1_e4_mid] ; vmulps ymm0, ymm0, ymm1
    lea     ecx, [r13 - 35] ; vcvtsi2ss xmm1, xmm1, ecx
    vmovss  xmm2, [rbp + 124] ; vfmadd231ss xmm2, xmm1, [rip + p1_e4_0016]
    vmaxss  xmm2, xmm2, [rbp + 124] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss  xmm2, xmm2, xmm13 ; vmulss xmm2, xmm2, xmm0
    vblendps ymm0, ymm0, ymm2, 1
    vbroadcastss ymm1, [rip + p1_e4_mk_t0] ; vmulps ymm0, ymm0, ymm1 ; vmulps ymm0, ymm0, ymm8
    vmovaps [r12 + VE4_PAMP], ymm0
    vmovss  xmm0, [rbp - 108] ; vmovss xmm1, [r15 + V_VEL]
    vfmadd231ss xmm0, xmm1, [rbp - 92] ; vmulss xmm0, xmm0, [rip + p1_e4_0095]
    vmovss  [r12 + VE4_THUD_V], xmm0
    mov     eax, [rip + p1_e4_tr8_t0] ; mov [r12 + V384_TRANS_R8], eax
    lea     r8, [rip + p1_e4x_t0] ; call .Lp1_e4x_on
    jmp     .Lp1no_ok

.Lp1no_e4p7:
    /* Concert Harp (tex 7): pluck-point comb + Lorentzian + bridge knock */
    lea     ecx, [r13 - 48] ; vcvtsi2ss xmm0, xmm0, ecx       /* long bass strings are plucked nearer the end */
    vmulss  xmm0, xmm0, [rip + p1_hp_pluck + 8] ; vaddss xmm0, xmm0, [rip + p1_hp_pluck + 4]
    vmaxss  xmm0, xmm0, [rip + p1_hp_pluck + 4] ; vminss xmm0, xmm0, [rip + p1_hp_pluck]
    lea     ecx, [r13 - 72] ; xor eax, eax ; test ecx, ecx ; cmovs ecx, eax ; vcvtsi2ss xmm1, xmm1, ecx
    vfmadd231ss xmm0, xmm1, [rip + p1_hp_short] ; vminss xmm0, xmm0, [rip + p1_hp_short + 4]
    sub     rsp, 16 ; vmulss xmm1, xmm0, [rbp - 120] ; vmovss [rsp], xmm1    /* pluck point / 2 for partials 9 and up */
    mov     eax, [rip + p1_e4x_t7] ; mov [rsp + 4], eax
    vmovss  xmm1, [r15 + V_VEL]
    vfnmadd231ss xmm0, xmm1, [rip + p1_e4_0024]
    vmulss  xmm0, xmm0, [rbp - 120] ; vbroadcastss ymm0, xmm0
    vmulps  ymm0, ymm0, [rip + p1_e4_n_vec] ; call dsp_sin8
    vbroadcastss ymm1, xmm0 ; vmaxps ymm1, ymm1, [rip + v_qtr]
    vandps  ymm2, ymm0, [rip + v_sign_mask]
    vandps  ymm3, ymm0, [rip + v_abs_mask]
    vbroadcastss ymm4, [rip + p1_e4_nullf] ; vmulps ymm4, ymm4, ymm1
    vmaxps  ymm3, ymm3, ymm4 ; vorps ymm3, ymm3, ymm2 ; vdivps ymm5, ymm3, ymm1
    vmovss  xmm0, [rip + p1_e4_105]
    vfmadd231ss xmm0, xmm11, [rip + p1_e4_345]
    vmovss  xmm1, [rbx + PO_OSC2_G] ; vfmadd231ss xmm0, xmm1, [rbp - 92]
    vmulss  xmm0, xmm0, xmm10 ; vmaxss xmm0, xmm0, [rbp - 92]
    cmp     BYTE PTR [rip + dsp_guitar], 0 ; je .Lp1no_hbri
    vmulss  xmm0, xmm0, [rip + p1_gt_bri]    /* soft fingers near the middle of the string */
.Lp1no_hbri:
    vmovss  xmm1, [rbp - 128] ; vdivss xmm0, xmm1, xmm0 ; vbroadcastss ymm0, xmm0 ; vmovaps ymm14, ymm0
    vmulps  ymm0, ymm0, [rip + p1_e4_nm1_vec] ; vmulps ymm0, ymm0, ymm0 ; vaddps ymm0, ymm0, [rip + v_one]
    lea     rax, [rip + p1_e4_harp_w] ; cmp BYTE PTR [rip + dsp_guitar], 4 ; jne .Lp1no_mg ; lea rax, [rip + p1_mg_w]
.Lp1no_mg:
    vmulps  ymm1, ymm5, [rax] ; vdivps ymm0, ymm1, ymm0
    vmulss  xmm2, xmm13, xmm0 ; vblendps ymm0, ymm0, ymm2, 1
    vbroadcastss ymm1, [rbp + 28] ; vmulps ymm0, ymm0, ymm1 ; vmulps ymm0, ymm0, ymm8
    vmovaps [r12 + VE4_PAMP], ymm0
    vmovss  xmm0, [rbp - 116] ; vmovss xmm1, [r15 + V_VEL]
    vfmadd231ss xmm0, xmm1, [rbp - 72] ; vmulss xmm0, xmm0, [rbp - 60]
    vmovss  [r12 + VE4_THUD_V], xmm0
    mov     eax, [rip + p1_e4_tr8_t7] ; mov [r12 + V384_TRANS_R8], eax
    mov     r8, rsp ; call .Lp1_e4x_on ; add rsp, 16
    jmp     .Lp1no_ok

    /* -------- tex 1 (Bowed Orchestral Strings) Init -------- */
.Lp1no_str:
    /* Zero 4-mode body ic1/ic2, edge prev, rosin filter states */
    vxorps  ymm0, ymm0, ymm0
    vmovaps [r15 + V_AUX], ymm0               /* ic1[8] = 0 (overwrites .Lon_rp random!) */
    vmovups [r12 + V384_EQ_ST], ymm0          /* ic2[8] = 0 */
    vmovaps [r15 + V_BODY], xmm0              /* prev_edge L/R, ros R = 0 */
    mov     QWORD PTR [r15 + V_NZ_S], 0       /* ros L = 0 */

    /* Golden-spaced 5-desk phases from V_PH1 (zero mono cancellation or H2 nulls!) */
    vmovss  xmm0, [r15 + V_PH1]
    vmulss  xmm1, xmm0, [rbp - 120] ; vmovss [r15 + V_PH_SUB], xmm1
    lea     rdx, [rip + p1_str_ph_off]
    lea     rcx, [rip + p1_str_ph_slot]
    mov     eax, 1
.Lp1no_sph:
    vaddss  xmm1, xmm0, [rdx + rax*4]
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    movsxd  r8, DWORD PTR [rcx + rax*4]
    vmovss  [r15 + r8], xmm1
    inc     eax ; cmp eax, 5 ; jb .Lp1no_sph

    /* Smooth initial trackers: prev_beta -> V_NZ_S+8, prev_cbite -> V_STIFF_B */
    vmovss  xmm0, [rip + p1_str_beta_0]
    vmovss  xmm1, [r15 + V_VEL]
    vfnmadd231ss xmm0, xmm1, [rip + p1_str_init_b0]
    vmovss  [r15 + V_NZ_S + 8], xmm0
    mov     eax, [rbp - 32] ; mov [r15 + V_STIFF_B], eax

    /* Register-adaptive 4-Mode Wooden Body Init -> [r12 + 0..63] (VS_BODY_A1..M1) */
    lea     rax, [rip + p1_str_body_gkm]
    cmp     DWORD PTR [rbx + PO_SUSTAIN], 0 ; je .Lsbi_n
    lea     ecx, [r13 - 31] ; cmp ecx, 44 - 31 ; jae .Lsbi_n
    lea     rax, [rip + p1_str_body_bow]       /* bowed G1 to G#2 pass through the lowest string of a cello */
    cmp     r13d, 36 ; jge .Lsbi_c
    lea     ecx, [r13 - 30] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rip + p1_str_i6] ; jmp .Lsbi_go
.Lsbi_c:
    add     rax, 48 ; lea ecx, [r13 - 36] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rip + p1_str_i8] ; jmp .Lsbi_go
.Lsbi_n:
    cmp     r13d, 30 ; jle .Lsbi_0
    cmp     r13d, 44 ; jl  .Lsbi_01
    cmp     r13d, 56 ; jl  .Lsbi_12
    cmp     r13d, 67 ; jl  .Lsbi_23
    add     rax, 96 ; vmovss xmm0, [rbp - 128] ; jmp .Lsbi_go
.Lsbi_0:
    vxorps  xmm0, xmm0, xmm0 ; jmp .Lsbi_go
.Lsbi_01:
    lea     ecx, [r13 - 30] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rip + p1_inv14] ; jmp .Lsbi_go
.Lsbi_12:
    add     rax, 48 ; lea ecx, [r13 - 44] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rbp + 32] ; jmp .Lsbi_go
.Lsbi_23:
    add     rax, 96 ; lea ecx, [r13 - 56] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rip + p1_inv11]
.Lsbi_go:
    vbroadcastss xmm0, xmm0
    vmovaps xmm1, [rax]      ; vmovaps xmm4, [rax + 48] ; vsubps xmm4, xmm4, xmm1 ; vfmadd231ps xmm1, xmm4, xmm0 /* g */
    vmovaps xmm2, [rax + 16] ; vmovaps xmm4, [rax + 64] ; vsubps xmm4, xmm4, xmm2 ; vfmadd231ps xmm2, xmm4, xmm0 /* k */
    vmovaps xmm3, [rax + 32] ; vmovaps xmm4, [rax + 80] ; vsubps xmm4, xmm4, xmm3 ; vfmadd231ps xmm3, xmm4, xmm0 /* m1 */
    vaddps  xmm4, xmm1, xmm2 ; vmovaps xmm5, [rip + v_one] ; vfmadd213ps xmm4, xmm1, xmm5
    vdivps  xmm5, xmm5, xmm4                  /* a1 */
    vmulps  xmm6, xmm1, xmm5                  /* a2 */
    vmulps  xmm7, xmm1, xmm6                  /* a3 */
    vmovaps [r12 + VS_BODY_A1], xmm5
    vmovaps [r12 + VS_BODY_A2], xmm6
    vmovaps [r12 + VS_BODY_A3], xmm7
    vmovaps [r12 + VS_BODY_M1], xmm3

    /* Wood modes: fixed in Hz, so every note gets its own colour; lower for the larger instruments below D4 */
    lea     r8, [r15 - V_BIAS + VE4X_WD] ; lea rdx, [rip + p1_wd_f]
    lea     ecx, [r13 - 62] ; xor eax, eax ; test ecx, ecx ; cmovg ecx, eax
    mov     eax, -14 ; cmp ecx, eax ; cmovl ecx, eax
    vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rip + fc_1_24] ; call dsp_exp2
    vmulss  xmm4, xmm0, [rbp - 76] ; vmovss xmm6, [rip + p1_wd_k] ; xor eax, eax
.Lp1no_wd:
    vmulss  xmm0, xmm4, [rdx + rax*4] ; call dsp_tan_x                      /* g */
    vaddss  xmm1, xmm0, xmm6 ; vfmadd213ss xmm1, xmm0, [rbp - 128]
    vmovss  xmm2, [rbp - 128] ; vdivss xmm2, xmm2, xmm1 ; vmovss [r8 + rax*4], xmm2
    vmulss  xmm2, xmm2, xmm0 ; vmovss [r8 + rax*4 + 32], xmm2
    vmulss  xmm2, xmm2, xmm0 ; vmovss [r8 + rax*4 + 64], xmm2
    vmulss  xmm1, xmm6, [rdx + rax*4 + 32] ; vmovss [r8 + rax*4 + 96], xmm1
    inc     eax ; cmp eax, 8 ; jb .Lp1no_wd
    vxorps  ymm0, ymm0, ymm0
    vmovaps [r8 + 128], ymm0 ; vmovaps [r8 + 160], ymm0 ; vmovaps [r8 + 192], ymm0 ; vmovaps [r8 + 224], ymm0

    /* True Symphonic Orchestral Seating Panning (Violins LEFT, Cellos/Basses RIGHT!) */
    mov     eax, 58 ; sub eax, r13d
    cmp     eax, -24 ; jge .Lsp_lo ; mov eax, -24
.Lsp_lo:
    cmp     eax, 24 ; jle .Lsp_hi ; mov eax, 24
.Lsp_hi:
    vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + 112]
    cmp     r13d, 40 ; jge .Lsp_nb ; vmulss xmm0, xmm0, [rbp - 52]
.Lsp_nb:
    vmovss  xmm1, [rbx + PO_PAN_WIDTH] ; vmulss xmm1, xmm1, [rip + p1_str_pan_mul]
    vminss  xmm1, xmm1, [rbp - 100] ; vmulss xmm0, xmm0, xmm1
    vmovss  xmm1, [rbp - 128] ; vsubss xmm2, xmm1, xmm0 ; vaddss xmm1, xmm1, xmm0
    vxorps  xmm3, xmm3, xmm3 ; vmaxss xmm2, xmm2, xmm3 ; vmaxss xmm1, xmm1, xmm3
    vsqrtss xmm2, xmm2, xmm2 ; vsqrtss xmm1, xmm1, xmm1
    vmovss  [r15 + V_PAN_LR], xmm2 ; vmovss [r15 + V_PAN_LR + 4], xmm1
    jmp     .Lp1no_ok

    /* -------- tex 5 (Orchestral Brass Swell) Init -------- */
.Lp1no_br:
    /* Section starts together (+/-14 deg): from quadrature the horns beat up to level only after ~300 ms */
    vmovss  xmm0, [r15 + V_PH1]
    vaddss  xmm1, xmm0, [rip + p1_br_ph2] ; vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2 ; vmovss [r15 + V_PH2], xmm1
    vaddss  xmm1, xmm0, [rip + p1_br_ph3] ; vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2 ; vmovss [r15 + V_PH3], xmm1
    vmulss  xmm1, xmm0, [rbp - 120] ; vmovss [r15 + V_PH_SUB], xmm1
    mov     DWORD PTR [r15 + V_PH4], 0        /* V_BR_ENS = 0 */
    mov     DWORD PTR [r15 + V_NZ_S + 8], 0   /* air noise */
    mov     eax, [rbp - 12] ; mov [r15 + V_STIFF_B], eax /* V_BR_APREV = 0.06 */
    vxorps  ymm0, ymm0, ymm0
    vmovups [r12 + V384_EQ_ST], ymm0          /* B0/B1 SVF states = 0 */
    mov     QWORD PTR [r15 + V_BODY], 0       /* B2 LP state = 0 */
    mov     DWORD PTR [r15 + V_BODY + 12], 0  /* air noise */
    mov     QWORD PTR [r15 + V_NZ_S], 0
    mov     eax, [rip + p1_br_tr_r8] ; mov [r12 + V384_TRANS_R8], eax


    /* One fixed tone curve per instrument at every pitch, as in the recordings: peak near 450 Hz (horn), 1450 Hz (trumpet) */
    lea     rsi, [rip + p1_br_horn] ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lbri_hn ; add rsi, BRI_SIZE
.Lbri_hn:
    vcvtsi2ss xmm5, xmm5, r13d
    /* Gain: least at the note where the curve lets most through */
    vsubss  xmm0, xmm5, [rsi + BRI_GN0] ; vmulss xmm1, xmm0, [rsi + BRI_GLO] ; vmulss xmm0, xmm0, [rsi + BRI_GHI]
    vmaxss  xmm0, xmm0, xmm1 ; vaddss xmm0, xmm0, [rsi + BRI_G] ; vmovss [r15 + VE4X_BR - V_BIAS], xmm0
    /* Notes below a trumpet's range move to a longer tube, down to a trombone at C2 */
    vsubss  xmm0, xmm5, [rip + p1_br_tb_n0] ; vmulss xmm0, xmm0, [rsi + BRI_TBK]
    vxorps  xmm1, xmm1, xmm1 ; vminss xmm0, xmm0, xmm1 ; vmaxss xmm0, xmm0, [rip + p1_br_tb_lo] ; call dsp_exp2
    vmovaps xmm7, xmm0
    cmp DWORD PTR [rip + dsp_reed], 13 ; jne .Lbri_nt   /* trombone blown harder than medium: the whole tone curve moves up */
    vmovss xmm0, [r15 + V_VEL] ; vsubss xmm0, xmm0, [rip + p1_br_tbo + 4] ; vmaxss xmm0, xmm0, [rbp - 124]
    vmulss xmm0, xmm0, [rip + p1_br_tbo] ; vaddss xmm0, xmm0, [rbp - 128] ; vmulss xmm7, xmm7, xmm0
    vmulss xmm0, xmm0, [r15 + VE4X_BR - V_BIAS] ; vmovss [r15 + VE4X_BR - V_BIAS], xmm0   /* and the level it cost comes back */
.Lbri_nt:
    vmulss  xmm0, xmm7, [rsi + BRI_HP] ; cmp DWORD PTR [rbx + PO_WAVE2], 7 ; jne .Lbri_nm ; vmulss xmm0, xmm0, [rsi + BRI_MUTE]
.Lbri_nm:
    vmovss  [r15 + VE4X_BR - V_BIAS + 4], xmm0
    /* B0, B1 -> [r15 + V_AUX + 0..31], B1 gain k1_sc -> [r15 + V_ARP_PH] */
    xor     ecx, ecx
.Lbri_b:
    vmulss  xmm0, xmm7, [rsi + rcx + BRI_F0] ; vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vaddss  xmm2, xmm0, [rsi + rcx + BRI_K0] ; vfmadd213ss xmm2, xmm0, [rbp - 128]
    vmovss  xmm3, [rbp - 128] ; vdivss xmm3, xmm3, xmm2
    vmulss  xmm4, xmm0, xmm3 ; vmulss xmm5, xmm0, xmm4 ; vmovss xmm2, [rsi + rcx + BRI_M0]
    vmovss  [r15 + rcx + V_AUX + 0], xmm3 ; vmovss [r15 + rcx + V_AUX + 4], xmm4
    vmovss  [r15 + rcx + V_AUX + 8], xmm5 ; vmovss [r15 + rcx + V_AUX + 12], xmm2
    add     ecx, 16 ; cmp ecx, 32 ; jb .Lbri_b
    vmovss  [r15 + V_ARP_PH], xmm2
    /* Init B1 m1_1 at a=0.06 */
    vmovss  xmm0, [rbp - 116] ; vmovss xmm1, [rbp - 12] ; vfmadd231ss xmm0, xmm1, [rbp + 36]
    vmulss  xmm0, xmm0, xmm2 ; vmovss [r15 + V_AUX + 28], xmm0

    /* B2 Bell HF LP G -> [r15 + V_BODY + 8] */
    vmulss  xmm0, xmm7, [rsi + BRI_LP] ; vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vaddss  xmm1, xmm0, [rbp - 128] ; vdivss xmm0, xmm0, xmm1
    vmovss  [r15 + V_BODY + 8], xmm0
    jmp     .Lp1no_ok

    /* -------- tex 6 (Cathedral Wordless Choir) Init -------- */
.Lp1no_ch:
    /* Zero 80 B 5-formant state (V_AUX, VF_EQ_ST, V_BODY) & breath states */
    vxorps  ymm0, ymm0, ymm0
    vmovaps [r15 + V_AUX], ymm0
    vmovups [r12 + V384_EQ_ST], ymm0
    vmovaps [r15 + V_BODY], xmm0
    mov     QWORD PTR [r15 + V_NZ_S], 0

    /* Quadrature 4-singer phases (fixes mono cancellation & V_PH4=0 bug!) */
    vmovss  xmm0, [r15 + V_PH1]
    vaddss  xmm1, xmm0, [rbp - 116] ; vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2 ; vmovss [r15 + V_PH2], xmm1
    vmulss  xmm1, xmm0, [rbp - 120] ; vmovss [r15 + V_PH_SUB], xmm1
    vmovss  xmm0, [r15 + V_PH3]
    vaddss  xmm1, xmm0, [rip + p1_ch_037] ; vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2 ; vmovss [r15 + V_PH4], xmm1

    /* Choir 64 B union state [voice + 384..447] */
    mov     DWORD PTR [r12 + VC_VOW_T], 0
    lea     ecx, [r13 - 60] ; vcvtsi2ss xmm4, xmm4, ecx
    vmovss  xmm0, [rip + p1_ch_reg_b] ; vfmadd231ss xmm0, xmm4, [rbp + 116]
    vmaxss  xmm0, xmm0, [rip + p1_ch_reg_lo] ; vminss xmm0, xmm0, [rip + p1_ch_reg_hi]
    vmovss  [r12 + VC_FSCALE], xmm0

    /* Soprano F1 jaw-opening floor */
    vmovss  xmm0, [r15 + V_INC1] ; vmulss xmm0, xmm0, [rip + p1_ch_jaw_m]
    vminss  xmm0, xmm0, [rip + p1_ch_jaw_c]
    lea     ecx, [r13 - 58] ; vcvtsi2ss xmm1, xmm1, ecx ; vmulss xmm1, xmm1, [rbp - 68]   /* ramps in over F4 and up, before the pitch passes a low F1 */
    vxorps  xmm2, xmm2, xmm2 ; vmaxss xmm1, xmm1, xmm2 ; vminss xmm1, xmm1, [rbp - 128]
    vmulss  xmm0, xmm0, xmm1 ; vmovss [r12 + VC_F1_FLR], xmm0

    /* Register-balanced makeup gain = 1.88 * clamp(1.12 - (note-60)*0.026, 0.50, 1.36) */
    vmovss  xmm0, [rbp + 80] ; vfnmadd231ss xmm0, xmm4, [rip + p1_ch_rt_slp]
    vmaxss  xmm0, xmm0, [rip + p1_ch_rt_lo] ; vminss xmm0, xmm0, [rip + p1_ch_rt_hi]
    vmulss  xmm0, xmm0, [rip + p1_ch_mkup] ; vmovss [r12 + VC_REG_TRIM], xmm0

    vxorps  xmm0, xmm0, xmm0
    vmovups [r12 + VC_JIT_LP], xmm0 ; vmovups [r12 + VC_JIT_HP], xmm0 ; vmovups [r12 + VC_JIT_PREV], xmm0

.Lp1no_ok:
    vzeroupper
    pop     r15 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    mov     eax, 1 ; ret

dsp_phys1_osc_subblock:
    mov     eax, [rsi + 4]                    /* PO_TEXTURE */
    test    eax, eax ; jz .Losc_go
    cmp     eax, 7 ; je .Losc_go
    cmp     eax, 1 ; je .Losc_go
    cmp     eax, 5 ; je .Losc_chk_e0
    cmp     eax, 6 ; je .Losc_chk_e3
    xor     eax, eax ; ret
.Losc_chk_e0:
    cmp     DWORD PTR [rsi + 0], 0 ; je .Losc_go
    xor     eax, eax ; ret
.Losc_chk_e3:
    cmp     DWORD PTR [rsi + 0], 3 ; je .Losc_go
    xor     eax, eax ; ret

.Losc_go:
    push    rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    lea     r15, [rdi + V_BIAS]
    lea     rbx, [rsi + PO_BIAS]
    lea     rbp, [rip + dsp_c64 + 128]
    cmp     eax, 1 ; je .Losc_str
    cmp     eax, 5 ; je .Losc_br
    cmp     eax, 6 ; je .Losc_ch

/* ================================================================== */
/* 4A. Felt Piano (tex 0) & Concert Harp (tex 7) 56-Partial Stereo    */
/* ================================================================== */
.equ E4S_PREL,      -128            /* 8 B */
.equ E4S_PRER,      -120            /* 8 B */
.equ E4S_FIRST,     -112            /* 4 B */
.equ E4S_OLDRSP,    -8              /* 8 B */
.equ E4S_RAT,       0               /* 32 B */
.equ E4S_DEC8,      32              /* 32 B */
.equ E4S_ACL,       64              /* 32 B */
.equ E4S_ASL,       96              /* 32 B */
.equ E4S_ACR,       128             /* 32 B */
.equ E4S_ASR,       160             /* 32 B */
.equ E4S_ACL_N,     192             /* 32 B */
.equ E4S_ASL_N,     224             /* 32 B */
.equ E4S_ACR_N,     256             /* 32 B */
.equ E4S_ASR_N,     288             /* 32 B */
.equ E4S_WLA,       320             /* 32 B */
.equ E4S_WLB,       352             /* 32 B */
.equ E4S_WRA,       384             /* 32 B */
.equ E4S_WRB,       416             /* 32 B */
.equ E4S_NZTMP,     448             /* 32 B */
.equ E4S_W0,        -108
.equ E4S_DPSIA,     -104
.equ E4S_DPSIB,     -100
.equ E4S_WTHUD,     -96
.equ E4S_RTHUD,     -92
.equ E4S_TV,        -88
.equ E4S_PCUR,      -84
.equ E4S_PSTEP,     -80
.equ E4S_TENV,      -76
.equ E4S_DT1,       -72
.equ E4S_LOSS,      -68
.equ E4S_DIR,       -64
.equ E4S_NV,        480             /* 32 B: current partial numbers */
.equ E4S_DTS,       512             /* 12 x f32: per-sub-block dt */
.equ E4S_BAS,       576             /* 13 x f32: per-sub-block unison phases */
.equ E4S_BBS,       640             /* 13 x f32 */
.equ E4S_ROTS,      704             /* 32 B: sin, cos of one phase step */
.equ E4S_ROTC,      736

    mov     rax, rsp ; and rsp, -32 ; sub rsp, 896 ; lea r14, [rsp + 128] ; mov [r14 + E4S_OLDRSP], rax
    mov     rax, [rdx + P1C_PREL] ; mov [r14 + E4S_PREL], rax
    mov     rax, [rdx + P1C_PRER] ; mov [r14 + E4S_PRER], rax
    mov     eax, [rdx + P1C_FIRST_BLK] ; mov [r14 + E4S_FIRST], eax
    mov     r12d, [rdx + P1C_FRAMES]
    mov     eax, [rdx + P1C_PCUR]  ; mov [r14 + E4S_PCUR], eax
    mov     eax, [rdx + P1C_PSTEP] ; mov [r14 + E4S_PSTEP], eax
    mov     eax, [rdx + P1C_TENV]  ; mov [r14 + E4S_TENV], eax

    /* Stiff ratios -> E4S_RAT */
    vmovaps ymm13, [rip + p1_e4_n_vec] ; vmovaps [r14 + E4S_NV], ymm13
    vmovss  xmm0, [r15 + V_STIFF_B] ; call .Lp1_e4_ratios ; vmovaps [r14 + E4S_RAT], ymm0

    /* Unison & damping table */
    lea     r8, [rip + p1_e4_uni_t0]
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; je .Le4_t0
    lea     r8, [rip + p1_e4_uni_t7]
.Le4_t0:
    /* Weinreich two-stage decay: the 0.77 prompt part dies fast, the 0.23 aftersound follows the envelope */
    mov     DWORD PTR [r14 + E4S_DIR], 0
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Le4_nodir
    vmovss  xmm4, [r15 + V_ARP_PH]
    vmulss  xmm0, xmm4, [rdx + P1C_AGE_S] ; vmulss xmm0, xmm0, [rip + p1_e4_dir_k] ; call dsp_exp2
    vmovss  xmm1, [rbp - 128] ; vdivss xmm1, xmm1, xmm4 ; vmaxss xmm1, xmm4, xmm1
    vmulss  xmm1, xmm1, [rip + p1_e4_aft_r]  /* bass and treble: the aftersound takes over sooner */
    vaddss  xmm1, xmm0, xmm1 ; vdivss xmm0, xmm0, xmm1
    vmulss  xmm0, xmm0, xmm4 ; vmulss xmm0, xmm0, [rip + p1_e4_dir_r] ; vmovss [r14 + E4S_DIR], xmm0
.Le4_nodir:
    /* Frequency-dependent string loss, eased at high velocity, 8x under the piano's felt damper */
    vmovss  xmm4, [r8 + 28]
    vmovss  xmm1, [r15 + V_VEL] ; vsubss xmm1, xmm1, [rbp - 92] ; vmaxss xmm1, xmm1, [rbp - 124]
    vmovss  xmm2, [rbp - 128] ; vfnmadd231ss xmm2, xmm1, [rbp + 36] ; vmulss xmm4, xmm4, xmm2
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; je .Le4_ndp
    vmovss  xmm1, [r15 + V_INC1] ; vmulss xmm1, xmm1, [rip + p1_hp_loss] ; vminss xmm1, xmm1, [rbp - 128] ; vmulss xmm4, xmm4, xmm1 ; jmp .Le4_nd
.Le4_ndp:
    cmp     BYTE PTR [r15 + V_STAGE], 4 ; jb .Le4_nd
    cmp     BYTE PTR [r15 + V_NOTE], PNO_UNDAMPED ; jae .Le4_nd
    vmulss  xmm4, xmm4, [rbp - 28]
.Le4_nd:
    vmovss  [r14 + E4S_LOSS], xmm4
    vmovaps ymm0, [r14 + E4S_RAT] ; call .Lp1_e4_dec ; vmovaps [r14 + E4S_DEC8], ymm1

    /* Stereo quadrature weights */
    mov     eax, [r8] ; mov [r14 + E4S_W0], eax
    vmovaps ymm0, [rip + v_one]
    vaddps  ymm1, ymm0, [rip + p1_e4_st_split]
    vsubps  ymm2, ymm0, [rip + p1_e4_st_split]
    vbroadcastss ymm3, [r8 + 4] ; vmulps ymm4, ymm3, ymm1 ; vmovaps [r14 + E4S_WLA], ymm4
    vmulps  ymm4, ymm3, ymm2 ; vmovaps [r14 + E4S_WRA], ymm4
    vbroadcastss ymm3, [r8 + 8] ; vmulps ymm4, ymm3, ymm2 ; vmovaps [r14 + E4S_WLB], ymm4
    vmulps  ymm4, ymm3, ymm1 ; vmovaps [r14 + E4S_WRB], ymm4

    /* delta_uni */
    vmovss  xmm0, [r8 + 20] ; vmovss xmm1, [rbx + PO_DET] ; vfmadd231ss xmm0, xmm1, [r8 + 24]
    movzx   eax, BYTE PTR [r15 + V_NOTE]
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Le4_ur1
    sub     eax, 24 ; vcvtsi2ss xmm1, xmm1, eax ; vmulss xmm1, xmm1, [rbp + 112]
    vmaxss  xmm1, xmm1, [rbp - 108] ; vminss xmm1, xmm1, [rbp - 128]
    vmulss  xmm0, xmm0, xmm1
.Le4_ur1:
    vmovss  xmm1, [r15 + V_INC1] ; vmaxss xmm1, xmm1, [rbp - 104]
    vmovss  xmm2, [rbp + 16] ; vdivss xmm2, xmm2, xmm1 ; vminss xmm2, xmm2, [rbp - 128]
    vmulss  xmm0, xmm0, xmm2 ; vmulss xmm0, xmm0, [rbp - 28]
    vmulss  xmm1, xmm0, [r8 + 12] ; vmovss [r14 + E4S_DPSIA], xmm1
    vmulss  xmm1, xmm0, [r8 + 16] ; vmovss [r14 + E4S_DPSIB], xmm1

    /* Mechanical thud freq & damping */
    movzx   eax, BYTE PTR [r15 + V_NOTE] ; sub eax, 60 ; vcvtsi2ss xmm0, xmm0, eax
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Le4_th7
    vaddss  xmm0, xmm0, [rip + p1_e4_135]
    vmaxss  xmm0, xmm0, [rip + p1_e4_95] ; vminss xmm0, xmm0, [rip + p1_e4_205]
    vmovss  xmm1, [rip + p1_e4_rth_on0]
    cmp     BYTE PTR [r15 + V_STAGE], 4 ; jb .Le4_ths
    vmulss  xmm0, xmm0, [rip + p1_e4_082] ; vmovss xmm1, [rip + p1_e4_rth_of0] ; jmp .Le4_ths
.Le4_th7:
    vmovss  xmm1, [rip + p1_e4_210] ; vfmadd231ss xmm1, xmm0, [rip + p1_e4_1_4]
    vmaxss  xmm0, xmm1, [rip + p1_e4_150] ; vminss xmm0, xmm0, [rip + p1_e4_290]
    vmovss  xmm1, [rip + p1_e4_rth_on7]
.Le4_ths:
    vmulss  xmm0, xmm0, [rip + p1_e4_2pi_fs]
    vmovss  [r14 + E4S_WTHUD], xmm0 ; vmovss [r14 + E4S_RTHUD], xmm1

    /* Initial C/S -> E4S_ACL..ASR */
    lea     rsi, [r15 + 256]                  /* rsi = voice + 384 */
    vmovaps ymm4, [rsi + VE4_PAMP]
    vmovss  xmm5, [rsi + VE4_BEAT_A] ; vmovss xmm6, [rsi + VE4_BEAT_B]
    vmovss  [r14 + E4S_BAS], xmm5 ; vmovss [r14 + E4S_BBS], xmm6
    lea     rdi, [r14 + E4S_ACL] ; call .Lp1_e4_cs

    xor     r13d, r13d
.Le4_sub:
    cmp     r13d, r12d ; jae .Le4_done
    vmovss  xmm0, [r14 + E4S_PCUR] ; vaddss xmm0, xmm0, [r14 + E4S_PSTEP] ; vmovss [r14 + E4S_PCUR], xmm0
    vmulss  xmm0, xmm0, [r15 + V_INC1]
    vmaxss  xmm0, xmm0, [rbp + 76] ; vminss xmm0, xmm0, [rbp - 24]
    vmovss  [r14 + E4S_DT1], xmm0

    lea     rsi, [r15 + 256]
    vmovss  xmm5, [rsi + VE4_BEAT_A] ; vfmadd231ss xmm5, xmm0, [r14 + E4S_DPSIA]
    vroundss xmm1, xmm5, xmm5, 9 ; vsubss xmm5, xmm5, xmm1 ; vmovss [rsi + VE4_BEAT_A], xmm5
    vmovss  xmm6, [rsi + VE4_BEAT_B] ; vfmadd231ss xmm6, xmm0, [r14 + E4S_DPSIB]
    vroundss xmm1, xmm6, xmm6, 9 ; vsubss xmm6, xmm6, xmm1 ; vmovss [rsi + VE4_BEAT_B], xmm6
    mov     eax, r13d ; shr eax, 1 ; vmovss [r14 + rax + E4S_DTS], xmm0
    vmovss  [r14 + rax + E4S_BAS + 4], xmm5 ; vmovss [r14 + rax + E4S_BBS + 4], xmm6
    vmovaps ymm4, [rsi + VE4_PAMP] ; vmulps ymm4, ymm4, [r14 + E4S_DEC8] ; vmovaps [rsi + VE4_PAMP], ymm4

    lea     rdi, [r14 + E4S_ACL_N] ; call .Lp1_e4_cs

    /* Register-resident 8-sample inner loop writing DIRECTLY to ctx->preL/R! */
    vbroadcastss ymm5, [r14 + E4S_DT1] ; vmulps ymm5, ymm5, [r14 + E4S_RAT]
    lea     rdi, [r15 + V_AUX] ; call .Lp1_e4_rot
    vbroadcastss ymm0, [rbp - 68]
    vmovaps ymm6,  [r14 + E4S_ACL]
    vmovaps ymm10, [r14 + E4S_ACL_N] ; vsubps ymm10, ymm10, ymm6 ; vmulps ymm10, ymm10, ymm0
    vmovaps ymm7,  [r14 + E4S_ASL]
    vmovaps ymm11, [r14 + E4S_ASL_N] ; vsubps ymm11, ymm11, ymm7 ; vmulps ymm11, ymm11, ymm0
    vmovaps ymm8,  [r14 + E4S_ACR]
    vmovaps ymm12, [r14 + E4S_ACR_N] ; vsubps ymm12, ymm12, ymm8 ; vmulps ymm12, ymm12, ymm0
    vmovaps ymm9,  [r14 + E4S_ASR]
    vmovaps ymm13, [r14 + E4S_ASR_N] ; vsubps ymm13, ymm13, ymm9 ; vmulps ymm13, ymm13, ymm0

    lea     rsi, [r15 + 256]
    vmovss  xmm15, [rsi + VE4_THUD_X]
    mov     eax, [rsi + VE4_THUD_V] ; mov [r14 + E4S_TV], eax
    mov     r8, [r14 + E4S_PREL]
    mov     r9, [r14 + E4S_PRER]
    mov     eax, r13d ; mov ecx, 8
.Le4_k:
    vmulps  ymm1, ymm6, ymm14 ; vfmadd231ps ymm1, ymm7, ymm4
    vextractf128 xmm2, ymm1, 1 ; vaddps xmm1, xmm1, xmm2 ; vhaddps xmm1, xmm1, xmm1 ; vhaddps xmm1, xmm1, xmm1
    vmulps  ymm3, ymm8, ymm14 ; vfmadd231ps ymm3, ymm9, ymm4
    vextractf128 xmm2, ymm3, 1 ; vaddps xmm3, xmm3, xmm2 ; vhaddps xmm3, xmm3, xmm3 ; vhaddps xmm3, xmm3, xmm3
    vmovss  xmm0, [r14 + E4S_WTHUD] ; vmovss xmm2, [r14 + E4S_RTHUD]
    vfmadd231ss xmm15, xmm0, [r14 + E4S_TV] ; vmulss xmm15, xmm15, xmm2
    vmovss  xmm0, [r14 + E4S_TV] ; vfnmadd231ss xmm0, xmm15, [r14 + E4S_WTHUD]
    vmulss  xmm0, xmm0, xmm2 ; vmovss [r14 + E4S_TV], xmm0
    vaddss  xmm1, xmm1, xmm15 ; vmovss [r8 + rax*4], xmm1
    vaddss  xmm3, xmm3, xmm15 ; vmovss [r9 + rax*4], xmm3
    vaddps  ymm6, ymm6, ymm10 ; vaddps ymm7, ymm7, ymm11
    vaddps  ymm8, ymm8, ymm12 ; vaddps ymm9, ymm9, ymm13
    vmulps  ymm0, ymm14, [r14 + E4S_ROTC] ; vfmadd231ps ymm0, ymm4, [r14 + E4S_ROTS]     /* rotate by one step */
    vmulps  ymm4, ymm4, [r14 + E4S_ROTC] ; vfnmadd231ps ymm4, ymm14, [r14 + E4S_ROTS]
    vmovaps ymm14, ymm0
    inc     eax ; dec ecx ; jnz .Le4_k

    vmovss  [rsi + VE4_THUD_X], xmm15
    mov     eax, [r14 + E4S_TV] ; mov [rsi + VE4_THUD_V], eax
    vmovaps ymm0, [r14 + E4S_ACL_N] ; vmovaps [r14 + E4S_ACL], ymm0
    vmovaps ymm0, [r14 + E4S_ASL_N] ; vmovaps [r14 + E4S_ASL], ymm0
    vmovaps ymm0, [r14 + E4S_ACR_N] ; vmovaps [r14 + E4S_ACR], ymm0
    vmovaps ymm0, [r14 + E4S_ASR_N] ; vmovaps [r14 + E4S_ASR], ymm0

    /* Strictly transient-gated wool-felt (2-pole LP) / harp-pluck (BP) noise + 6 kHz tenv decay */
    vmovss  xmm0, [rbx + PO_TRANS_G] ; vmovss xmm1, [rbx + PO_NOISE_G]
    vfmadd231ss xmm0, xmm1, [rbp - 36]
    vmovss  xmm2, [r14 + E4S_TENV]
    vmulss  xmm0, xmm0, xmm2
    vmulss  xmm2, xmm2, [rsi + V384_TRANS_R8] ; vmovss [r14 + E4S_TENV], xmm2
    cmp     DWORD PTR [r14 + E4S_FIRST], 0 ; je .Le4_nznf
    vmulss  xmm0, xmm0, [rbp - 120]
.Le4_nznf:
    vmovss  xmm1, [rbp - 96] ; vmovss xmm2, [r15 + V_VEL] ; vfmadd231ss xmm1, xmm2, [rbp - 88]
    vmulss  xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rbp - 100]
    vxorps  xmm1, xmm1, xmm1
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Le4_nzadd
    vmulss  xmm0, xmm0, [rip + p1_e4_knock]
    vmovss  xmm2, [rbp + 64] ; vdivss xmm2, xmm2, [r15 + V_ARP_PH] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss  xmm0, xmm0, xmm2 ; vmulss xmm2, xmm2, xmm2 ; vmulss xmm2, xmm2, xmm2 ; vmulss xmm0, xmm0, xmm2   /* light hammers above C6 */
    vmovss  xmm2, [r15 + V_NZ_S + 8] ; vucomiss xmm2, [rbp + 40] ; jbe .Le4_nzo0
    vmovaps xmm1, xmm2 ; vmulss xmm2, xmm2, [rip + p1_e4_off_r8] ; vmovss [r15 + V_NZ_S + 8], xmm2 ; jmp .Le4_nzadd
.Le4_nzo0:
    mov     DWORD PTR [r15 + V_NZ_S + 8], 0
.Le4_nzadd:
    vaddss  xmm11, xmm0, xmm1
    vucomiss xmm11, [rbp - 104] ; jbe .Le4_nx
    call    .Lwhite8
    vmovaps [r14 + E4S_NZTMP], ymm0
    cmp     DWORD PTR [rbx + PO_TEXTURE], 0 ; jne .Le4_nz7
    vmovss  xmm8, [r15 + V_NZ_S] ; vmovss xmm9, [r15 + V_NZ_S + 4] ; xor ecx, ecx
    vmovss  xmm1, [rip + p1_nz_t0_off]
    cmp     BYTE PTR [r15 + V_STAGE], 4 ; jae .Le4_nz0l
    vmovss  xmm1, [rip + p1_nz_t0_lo2] ; vmovss xmm2, [r15 + V_VEL] ; vfmadd231ss xmm1, xmm2, [rip + p1_nz_t0_sp2]
.Le4_nz0l:
    vmovss  xmm0, [r14 + E4S_NZTMP + rcx*4]
    vsubss  xmm0, xmm0, xmm8 ; vfmadd231ss xmm8, xmm0, xmm1
    vsubss  xmm0, xmm8, xmm9 ; vfmadd231ss xmm9, xmm0, xmm1
    vmovss  [r14 + E4S_NZTMP + rcx*4], xmm9
    inc     ecx ; cmp ecx, 8 ; jb .Le4_nz0l
    vmovss  [r15 + V_NZ_S], xmm8 ; vmovss [r15 + V_NZ_S + 4], xmm9 ; jmp .Le4_nzmx
.Le4_nz7:
    lea     rdi, [r14 + E4S_NZTMP] ; vmovss xmm1, [rip + p1_nz_900] ; vmovss xmm2, [rip + p1_nz_3400]
    call    .Lp1_bp8
    vmulss  xmm11, xmm11, [rbp - 36]
.Le4_nzmx:
    vbroadcastss ymm4, xmm11 ; vmovaps ymm3, [r14 + E4S_NZTMP]
    vmovups ymm0, [r8 + r13*4] ; vfmadd231ps ymm0, ymm3, ymm4 ; vmovups [r8 + r13*4], ymm0
    vmovups ymm0, [r9 + r13*4] ; vfmadd231ps ymm0, ymm3, ymm4 ; vmovups [r9 + r13*4], ymm0
.Le4_nx:
    add     r13d, 8 ; jmp .Le4_sub

.Le4_done:
    /* Partials 9..56: same strings, own phase/amp banks; a bank is skipped once inaudible */
    lea     rsi, [r15 - V_BIAS + VE4X] ; mov r13d, 6
.Le4x_bk:
    vbroadcastss ymm0, [rip + fc_8_f] ; vaddps ymm13, ymm0, [r14 + E4S_NV] ; vmovaps [r14 + E4S_NV], ymm13
    vmovaps ymm4, [rsi + 32] ; vbroadcastss ymm0, [rip + p1_1e_7]
    vcmpps  ymm0, ymm4, ymm0, 14 ; vmovmskps eax, ymm0 ; test eax, eax ; jz .Le4x_nx
    vmovss  xmm0, [r15 + V_STIFF_B] ; call .Lp1_e4_ratios ; vmovaps [r14 + E4S_RAT], ymm0
    vmovss  xmm4, [r14 + E4S_LOSS] ; call .Lp1_e4_dec ; vmovaps [r14 + E4S_DEC8], ymm1
    vmovaps ymm4, [rsi + 32]
    vmovss  xmm5, [r14 + E4S_BAS] ; vmovss xmm6, [r14 + E4S_BBS]
    lea     rdi, [r14 + E4S_ACL] ; call .Lp1_e4_cs
    mov     r8, [r14 + E4S_PREL] ; mov r9, [r14 + E4S_PRER]
    xor     eax, eax
.Le4x_sub:
    vmovaps ymm4, [rsi + 32] ; vmulps ymm4, ymm4, [r14 + E4S_DEC8] ; vmovaps [rsi + 32], ymm4
    mov     ecx, eax ; shr ecx, 1
    vmovss  xmm5, [r14 + rcx + E4S_BAS + 4] ; vmovss xmm6, [r14 + rcx + E4S_BBS + 4]
    vbroadcastss ymm15, [r14 + rcx + E4S_DTS] ; vmulps ymm15, ymm15, [r14 + E4S_RAT]
    lea     rdi, [r14 + E4S_ACL_N] ; call .Lp1_e4_cs
    vmovaps ymm5, ymm15 ; mov rdi, rsi ; call .Lp1_e4_rot
    lea     rdi, [r14 + E4S_ACL_N]
    vbroadcastss ymm0, [rbp - 68]
    vmovaps ymm6, [r14 + E4S_ACL] ; vmovaps ymm1, [rdi] ; vmovaps [r14 + E4S_ACL], ymm1
    vsubps  ymm10, ymm1, ymm6 ; vmulps ymm10, ymm10, ymm0
    vmovaps ymm7, [r14 + E4S_ASL] ; vmovaps ymm1, [rdi + 32] ; vmovaps [r14 + E4S_ASL], ymm1
    vsubps  ymm11, ymm1, ymm7 ; vmulps ymm11, ymm11, ymm0
    vmovaps ymm8, [r14 + E4S_ACR] ; vmovaps ymm1, [rdi + 64] ; vmovaps [r14 + E4S_ACR], ymm1
    vsubps  ymm12, ymm1, ymm8 ; vmulps ymm12, ymm12, ymm0
    vmovaps ymm9, [r14 + E4S_ASR] ; vmovaps ymm1, [rdi + 96] ; vmovaps [r14 + E4S_ASR], ymm1
    vsubps  ymm13, ymm1, ymm9 ; vmulps ymm13, ymm13, ymm0
    mov     ecx, 8
.Le4x_k:
    vmulps  ymm1, ymm6, ymm14 ; vfmadd231ps ymm1, ymm7, ymm4
    vmulps  ymm3, ymm8, ymm14 ; vfmadd231ps ymm3, ymm9, ymm4
    vhaddps ymm1, ymm1, ymm3 ; vhaddps ymm1, ymm1, ymm1
    vextractf128 xmm2, ymm1, 1 ; vaddps xmm1, xmm1, xmm2 ; vshufps xmm2, xmm1, xmm1, 0x55
    vaddss  xmm1, xmm1, [r8 + rax*4] ; vmovss [r8 + rax*4], xmm1
    vaddss  xmm2, xmm2, [r9 + rax*4] ; vmovss [r9 + rax*4], xmm2
    vaddps  ymm6, ymm6, ymm10 ; vaddps ymm7, ymm7, ymm11
    vaddps  ymm8, ymm8, ymm12 ; vaddps ymm9, ymm9, ymm13
    vmulps  ymm0, ymm14, [r14 + E4S_ROTC] ; vfmadd231ps ymm0, ymm4, [r14 + E4S_ROTS]     /* rotate by one step */
    vmulps  ymm4, ymm4, [r14 + E4S_ROTC] ; vfnmadd231ps ymm4, ymm14, [r14 + E4S_ROTS]
    vmovaps ymm14, ymm0
    inc     eax ; dec ecx ; jnz .Le4x_k
    cmp     eax, r12d ; jb .Le4x_sub
.Le4x_nx:
    add     rsi, 64 ; dec r13d ; jnz .Le4x_bk

    mov     rsp, [r14 + E4S_OLDRSP]
    jmp     .Losc_ret1

/* Partial oscillators for 8 samples: exact sine and cosine at the first sample and of the step, the
 * loop rotates in between. In: ymm5 = step, [rdi] = phases (advanced by 8 steps).
 * Out: ymm14 = sin, ymm4 = cos, E4S_ROTS/ROTC. Clobbers ymm0-ymm3 */
.Lp1_e4_rot:
    vmovaps ymm0, ymm5 ; call dsp_sin8 ; vmovaps [r14 + E4S_ROTS], ymm0
    vaddps  ymm0, ymm5, [rip + v_qtr] ; call dsp_sin8 ; vmovaps [r14 + E4S_ROTC], ymm0
    vaddps  ymm4, ymm5, [rdi]
    vbroadcastss ymm0, [rip + fc_8_f] ; vfmadd213ps ymm0, ymm5, [rdi]
    vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1 ; vmovaps [rdi], ymm0
    vmovaps ymm0, ymm4 ; call dsp_sin8 ; vmovaps ymm14, ymm0
    vaddps  ymm0, ymm4, [rip + v_qtr] ; call dsp_sin8 ; vmovaps ymm4, ymm0
    ret

/* Piano/Harp quadrature helper: compute (aCL,aSL,aCR,aSR) -> [rdi] */
.Lp1_e4_cs:
    vmovaps ymm13, [r14 + E4S_NV]
    vbroadcastss ymm0, xmm5 ; vmulps ymm7, ymm0, ymm13
    vmovaps ymm0, ymm7 ; call dsp_sin8 ; vmovaps ymm8, ymm0
    vaddps  ymm0, ymm7, [rip + v_qtr] ; call dsp_sin8 ; vmovaps ymm9, ymm0
    vbroadcastss ymm0, xmm6 ; vmulps ymm7, ymm0, ymm13
    vmovaps ymm0, ymm7 ; call dsp_sin8 ; vmovaps ymm10, ymm0
    vaddps  ymm0, ymm7, [rip + v_qtr] ; call dsp_sin8 ; vmovaps ymm11, ymm0
    vbroadcastss ymm12, [r14 + E4S_W0]
    vmovaps ymm0, ymm12 ; vfmadd231ps ymm0, ymm9, [r14 + E4S_WLA] ; vfmadd231ps ymm0, ymm11, [r14 + E4S_WLB]
    vmulps  ymm0, ymm0, ymm4 ; vmovaps [rdi], ymm0
    vmulps  ymm0, ymm8, [r14 + E4S_WLA] ; vfmadd231ps ymm0, ymm10, [r14 + E4S_WLB]
    vmulps  ymm0, ymm0, ymm4 ; vmovaps [rdi + 32], ymm0
    vmovaps ymm0, ymm12 ; vfmadd231ps ymm0, ymm9, [r14 + E4S_WRA] ; vfmadd231ps ymm0, ymm11, [r14 + E4S_WRB]
    vmulps  ymm0, ymm0, ymm4 ; vmovaps [rdi + 64], ymm0
    vmulps  ymm0, ymm8, [r14 + E4S_WRA] ; vfmadd231ps ymm0, ymm10, [r14 + E4S_WRB]
    vmulps  ymm0, ymm0, ymm4 ; vmovaps [rdi + 96], ymm0
    ret

/* ================================================================== */
/* 4B. Bowed Orchestral Strings (tex 1) 5-Desk Helmholtz + Rosin      */
/* ================================================================== */
.equ STS_PREL,      -128            /* 8 B */
.equ STS_PRER,      -120            /* 8 B */
.equ STS_CTX,       -112            /* 8 B */
.equ STS_N8_F,      -104            /* 4 B */
.equ STS_OLDRSP,    -8              /* 8 B */
.equ STS_ACCL,      0               /* 32 B */
.equ STS_ACCR,      32              /* 32 B */
.equ STS_SLIP8,     64              /* 32 B */
.equ STS_NZL,       96              /* 32 B */
.equ STS_NZR,       128             /* 32 B */
.equ STS_RAT_CUR,   -52
.equ STS_RAT_STP,   -32
.equ STS_DGL,       160
.equ STS_DGR,       180
.equ STS_BETA_C,    -100
.equ STS_BETA_S,    -96
.equ STS_CB_C,      -92
.equ STS_CB_S,      -88
.equ STS_ENORM,     -84
.equ STS_ROS_G,     -80
.equ STS_ROS_HPA,   -76
.equ STS_ROS_LPA,   -72
.equ STS_SUB_EFF,   -68
.equ STS_PCUR,      -64
.equ STS_PSTEP,     -60
.equ STS_DT0,       -56
.equ STS_LFO4,      224             /* 32 B: [s0, c0, s1, c1, 0,0,0,0] */
.equ STS_TG,        256             /* 32 B: tremolo gain per desk */
.equ STS_TGS,       288             /* 32 B: its step per sub-block */

.Losc_str:
    mov     rax, rsp ; and rsp, -32 ; sub rsp, 512 ; lea r14, [rsp + 128] ; mov [r14 + STS_OLDRSP], rax
    mov     [r14 + STS_CTX], rdx
    mov     rax, [rdx + P1C_PREL] ; mov [r14 + STS_PREL], rax
    mov     rax, [rdx + P1C_PRER] ; mov [r14 + STS_PRER], rax
    mov     r12d, [rdx + P1C_FRAMES]
    mov     eax, r12d ; shr eax, 3 ; vcvtsi2ss xmm0, xmm0, eax ; vmovss [r14 + STS_N8_F], xmm0
    mov     eax, [rdx + P1C_PCUR]  ; mov [r14 + STS_PCUR], eax
    mov     eax, [rdx + P1C_PSTEP] ; mov [r14 + STS_PSTEP], eax

    /* Register parameters from V_NOTE */
    movzx   eax, BYTE PTR [r15 + V_NOTE] ; vcvtsi2ss xmm8, xmm8, eax /* xmm8 = note_f */
    vxorps  xmm9, xmm9, xmm9                  /* 0.0 */
    vmovss  xmm10, [rbp - 128]              /* 1.0 */

    /* t_reg = clamp((note - 30) / 37, 0, 1) */
    lea     ecx, [rax - 30] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rip + p1_inv37]
    vmaxss  xmm0, xmm0, xmm9 ; vminss xmm0, xmm0, xmm10 /* xmm0 = t_reg */
    vmovss  xmm1, [rip + p1_str_ros_hpa] ; vmovss [r14 + STS_ROS_HPA], xmm1
    vmovss  xmm1, [rip + p1_str_ros_lp0] ; vfmadd231ss xmm1, xmm0, [rip + p1_str_ros_lpsp] ; vmovss [r14 + STS_ROS_LPA], xmm1

    /* w_spread = clamp(0.50 + 0.86*max(0, (note-44)/18), 0.50, 1.0) -> xmm11 */
    lea     ecx, [rax - 44] ; vcvtsi2ss xmm1, xmm1, ecx ; vmulss xmm1, xmm1, [rip + p1_inv18]
    vmaxss  xmm1, xmm1, xmm9 ; vmovss xmm11, [rip + p1_str_w_lo] ; vfmadd231ss xmm11, xmm1, [rbp + 120]
    vminss  xmm11, xmm11, xmm10

    /* det_scale = min(det_lo, det_hi) -> xmm12 */
    lea     ecx, [rax - 34] ; vcvtsi2ss xmm1, xmm1, ecx ; vmulss xmm1, xmm1, [rip + p1_inv14]
    vmaxss  xmm1, xmm1, xmm9 ; vmovss xmm2, [rbp - 100] ; vfmadd231ss xmm2, xmm1, [rbp - 112] ; vminss xmm2, xmm2, xmm10
    lea     ecx, [rax - 74] ; vcvtsi2ss xmm1, xmm1, ecx ; vmulss xmm1, xmm1, [rip + p1_inv22]
    vmaxss  xmm1, xmm1, xmm9 ; vmovaps xmm3, xmm10 ; vfnmadd231ss xmm3, xmm1, [rbp - 100] ; vmaxss xmm3, xmm3, [rbp - 112]
    vminss  xmm12, xmm2, xmm3                 /* det_scale */

    /* sub_eff = PO_SUB_G * clamp((64 - note)/12, 0, 1) */
    mov     ecx, 64 ; sub ecx, eax ; vcvtsi2ss xmm1, xmm1, ecx ; vmulss xmm1, xmm1, [rbp + 32]
    vmaxss  xmm1, xmm1, xmm9 ; vminss xmm1, xmm1, xmm10
    vmulss  xmm1, xmm1, [rbx + PO_SUB_G] ; vmovss [r14 + STS_SUB_EFF], xmm1

    /* ros_hi_fade = clamp((104 - note)/32, 0.006, 1.0) -> xmm13 */
    mov     ecx, 104 ; sub ecx, eax ; vcvtsi2ss xmm13, xmm13, ecx ; vmulss xmm13, xmm13, [rip + .Lp1_i32]
    vmaxss  xmm13, xmm13, [rip + p1_str_ros_hifl] ; vminss xmm13, xmm13, xmm10

    /* Dynamic bow pressure dyn = clamp(0.68*vel + 0.32*env1, 0, 1) -> xmm14 */
    vmovss  xmm14, [r15 + V_VEL] ; vmovss xmm1, [rip + dsp_swell_cur] ; vfmadd231ss xmm14, xmm1, [rbp - 108]
    vmulss xmm14, xmm14, [rip + p1_str_dyn_v]
    vmovss  xmm1, [rdx + P1C_ENV1] ; vfmadd231ss xmm14, xmm1, [rbp + 28]
    vmaxss  xmm14, xmm14, xmm9 ; vminss xmm14, xmm14, xmm10

    /* ctx->bh_dyn = 0.70 + 0.65 * dyn */
    vmovss  xmm0, [rbp - 88] ; vfmadd231ss xmm0, xmm14, [rbp - 92]
    vmovss  [rdx + P1C_BH_DYN], xmm0

    /* beta_tgt, cbite_tgt, edge_norm + 6 kHz ramps */
    vmovss  xmm0, [rip + p1_str_beta_0] ; vfnmadd231ss xmm0, xmm14, [rip + p1_str_beta_sp]
    vmovss  xmm1, [rdx + P1C_D_ORTH] ; vfmadd231ss xmm0, xmm1, [rip + p1_str_beta_drf]
    vmaxss  xmm0, xmm0, [rip + p1_str_beta_lo] ; vminss xmm0, xmm0, [rip + p1_str_beta_hi] /* beta_tgt */
    vmovss  xmm2, [r15 + V_NZ_S + 8] ; vmovss [r14 + STS_BETA_C], xmm2
    vmovss  [r15 + V_NZ_S + 8], xmm0
    vsubss  xmm0, xmm0, xmm2 ; vdivss xmm0, xmm0, [r14 + STS_N8_F] ; vmovss [r14 + STS_BETA_S], xmm0

    vmovss  xmm1, [r15 + V_INC1]
    vmovaps xmm2, xmm10 ; vfnmadd231ss xmm2, xmm1, [rip + p1_str_cb_tap]
    vmaxss  xmm2, xmm2, [rip + p1_012] ; vminss xmm2, xmm2, xmm10 /* hi_edge_taper */
    /* Pitch-normalized 1/n bridge-force emphasis: bite = (base + span*dyn^3)*hi_edge_taper */
    lea     r8, [rip + p1_str_bite] ; cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lstr_bow ; add r8, 8
.Lstr_bow:
    vmulss  xmm0, xmm14, xmm14 ; vmulss xmm0, xmm0, xmm14 ; vmulss xmm0, xmm0, [r8]
    vaddss  xmm0, xmm0, [r8 + 4]
    vmulss  xmm0, xmm0, xmm2                  /* bite_amt */
    cmp DWORD PTR [rip + dsp_reed], 15 ; jne .Lst_nv    /* a violin bowed harder than medium grows a sharper edge */
    vmovss xmm4, [r15 + V_VEL] ; vsubss xmm4, xmm4, [rip + p2_loud] ; vmaxss xmm4, xmm4, [rbp - 124]
    vmulss xmm4, xmm4, [rip + p2_loud + 4] ; vaddss xmm4, xmm4, [rbp - 128] ; vmulss xmm0, xmm0, xmm4
.Lst_nv:
    vmovaps xmm3, xmm0
    vmulss  xmm1, xmm1, [rip + p1_str_2pi] ; vmaxss xmm1, xmm1, [rip + p1_str_wmin]
    vdivss  xmm0, xmm0, xmm1                  /* cbite_tgt = bite_amt / max(0.022, 2*pi*dt) */
    vmovss  xmm2, [r15 + V_STIFF_B] ; vmovss [r14 + STS_CB_C], xmm2
    vmovss  [r15 + V_STIFF_B], xmm0
    vsubss  xmm1, xmm0, xmm2 ; vdivss xmm1, xmm1, [r14 + STS_N8_F] ; vmovss [r14 + STS_CB_S], xmm1

    /* enorm = 1 / sqrt(1 + (1.80 * bite_amt)^2) — exact RMS parity across all octaves & velocities! */
    vmulss  xmm3, xmm3, [rip + fc_1_8] ; vmovaps xmm2, xmm10 ; vfmadd231ss xmm2, xmm3, xmm3
    vsqrtss xmm2, xmm2, xmm2 ; vdivss xmm2, xmm10, xmm2 ; vmovss [r14 + STS_ENORM], xmm2

    /* Effective att_tau = max(0.002, (1.25 - 0.5*vel)*PO_ATT_TAU) -> xmm15 */
    vmovss  xmm15, [rbp + 20] ; vmovss xmm1, [r15 + V_VEL] ; vfnmadd231ss xmm15, xmm1, [rbp - 120]
    vmulss  xmm15, xmm15, [rbx + PO_ATT_TAU] ; vmaxss xmm15, xmm15, [rip + p1_0025]

    /* Guettler Bow-Catch + Continuous Rosin Sheen */
    vxorps  xmm0, xmm0, xmm0
    cmp     BYTE PTR [r15 + V_STAGE], 1 ; jne .Lstr_nc
    vmovss  xmm1, [r15 + V_ATT_U] ; vucomiss xmm1, [rbp - 112] ; jae .Lstr_nc
    vaddss  xmm1, xmm1, [rdx + P1C_ATT_U0] ; vmulss xmm1, xmm1, [rbp - 120] /* u_mid */
    vmovss  xmm2, [rbp - 112] ; vsubss xmm2, xmm2, xmm1
    vmulss  xmm0, xmm1, xmm2 ; vmulss xmm0, xmm0, [rip + p1_str_ros_ctch] ; vmaxss xmm0, xmm0, xmm9
.Lstr_nc:
    vmovaps xmm1, xmm15 ; vmaxss xmm1, xmm1, [rbp - 8]
    vmovss  xmm2, [rbp - 112] ; vdivss xmm2, xmm2, xmm1 ; vminss xmm2, xmm2, xmm10 /* att_spd */
    vmovss  xmm3, [rbp - 108] ; vmovss xmm4, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm4, [rbp - 92]
    vmulss  xmm0, xmm0, xmm3 ; vmulss xmm0, xmm0, xmm4 ; vmulss xmm0, xmm0, xmm2
    vmulss  xmm0, xmm0, [rip + p1_str_ros_attk] /* ros_att */
    vmovss  xmm1, [rbp - 116] ; vfmadd231ss xmm1, xmm4, [rbp - 72]
    vmovss  xmm2, [rbp - 112] ; vmovss xmm3, [rdx + P1C_ENV1] ; vfmadd231ss xmm2, xmm3, [rbp - 100]
    vmulss  xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rbx + PO_NOISE_G] ; vmulss xmm1, xmm1, [rip + p1_str_ros_nz]
    vmovss  xmm2, [rip + p1_str_ros_nz + 8] ; vsubss xmm2, xmm2, xmm4 ; vxorps xmm3, xmm3, xmm3 ; vmaxss xmm2, xmm2, xmm3   /* a slow, light bow rustles more against its tone */
    vmulss  xmm2, xmm2, [rip + p1_str_ros_nz + 4] ; vucomiss xmm3, [rbx + PO_SUSTAIN] ; jae .Lstr_nsn ; vfmadd231ss xmm1, xmm1, xmm2
.Lstr_nsn:
    vaddss  xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, xmm13 ; vmovss [r14 + STS_ROS_G], xmm0

    vmovss  xmm1, [r15 + V_LFO_PH]
    vmovss  xmm0, [rdx + P1C_LFOPH0]
    vaddss  xmm2, xmm0, [rbp - 116]         /* lfo_ph0 + 0.25 */
    vaddss  xmm3, xmm1, [rbp - 116]         /* lfo_ph1 + 0.25 */
    vxorps  ymm4, ymm4, ymm4 ; vmovaps [r14 + STS_LFO4], ymm4
    vmovss  [r14 + STS_LFO4 + 0],  xmm0 ; vmovss [r14 + STS_LFO4 + 4],  xmm2
    vmovss  [r14 + STS_LFO4 + 8],  xmm1 ; vmovss [r14 + STS_LFO4 + 12], xmm3
    vmovaps ymm0, [r14 + STS_LFO4] ; call dsp_sin8 ; vmovaps [r14 + STS_LFO4], ymm0

    /* Gain parity norm: str_norm = (0.88 if w1==5 else 0.92)*sqrt(1 + (o2_g/o1_g)^2) -> xmm13 */
    vmovss  xmm0, [rbx + PO_OSC1_G] ; vmaxss xmm0, xmm0, [rbp + 24]
    vmovss  xmm1, [rbx + PO_OSC2_G] ; vdivss xmm1, xmm1, xmm0
    vmovss  xmm0, [rbp - 128] ; vfmadd231ss xmm0, xmm1, xmm1 ; vsqrtss xmm0, xmm0, xmm0
    vmovss  xmm13, [rip + p1_str_norm_ch]
    lea     r8, [rip + p1_str_det_ch]
    cmp     DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Lstr_chm
    vmovss  xmm13, [rbp + 88]
    lea     r8, [rip + p1_str_det_tu]
.Lstr_chm:
    vmulss  xmm13, xmm13, xmm0                /* str_norm */
    /* lag_scale = min(1.0, att_tau / 0.40) -> xmm15 */
    vdivss  xmm15, xmm15, [rbp - 84] ; vminss xmm15, xmm15, [rbp - 128]
    /* det_eff = PO_DET * det_scale -> xmm12 */
    vmulss  xmm12, xmm12, [rbx + PO_DET]
    /* vib_amt = ctx->vib_eff * PO_VIB -> xmm14 */
    vmovss  xmm14, [rdx + P1C_VIB_EFF] ; vmulss xmm14, xmm14, [rbx + PO_VIB]

    /* Tremolo bowing (PR_LFO_SHAPE 3): one stroke per LFO cycle instead of vibrato.
       Gain dips and rosin rises at every bow change; desks start apart and wander. */
    vmovaps ymm0, [rip + v_one] ; vxorps ymm1, ymm1, ymm1
    cmp     DWORD PTR [rbx + PO_LFO_SHAPE], 3 ; jne .Lstr_ntr
    vxorps  xmm14, xmm14, xmm14
    vmovss  xmm0, [r15 + V_LFO_PH] ; call .Lstr_trem ; vmovaps [r14 + STS_TGS], ymm0
    vmovss  xmm0, [rdx + P1C_LFOPH0] ; call .Lstr_trem
    vmovaps ymm1, [r14 + STS_TGS] ; vsubps ymm1, ymm1, ymm0
    vbroadcastss ymm2, [r14 + STS_N8_F] ; vdivps ymm1, ymm1, ymm2
    vmovss  xmm2, [rbp - 32] ; vaddss xmm3, xmm0, xmm0 ; vsubss xmm2, xmm2, xmm3   /* rosin * (3 - 2*gain) */
    vmulss  xmm2, xmm2, [r14 + STS_ROS_G] ; vmovss [r14 + STS_ROS_G], xmm2
.Lstr_ntr:
    vmovaps [r14 + STS_TG], ymm0 ; vmovaps [r14 + STS_TGS], ymm1

    /* Populate 5 desks: rat_cur[5], rat_step[5], desk_gl[5], desk_gr[5] */
    xor     r9d, r9d
.Lstr_dp:
    /* base_rat = dsp_exp2(det_tbl[d] * det_eff) */
    vmovss  xmm0, [r8 + r9*4] ; vmulss xmm0, xmm0, xmm12 ; call dsp_exp2 ; vmovaps xmm4, xmm0
    /* v0, v1 from STS_LFO4 [s0,c0,s1,c1] */
    lea     rcx, [rip + p1_str_vib_sin] ; vmovss xmm5, [rcx + r9*4]
    lea     rcx, [rip + p1_str_vib_cos] ; vmovss xmm6, [rcx + r9*4]
    vmulss  xmm0, xmm5, [r14 + STS_LFO4 + 0] ; vfmadd231ss xmm0, xmm6, [r14 + STS_LFO4 + 4] ; vmulss xmm0, xmm0, xmm14 /* v0 */
    vmulss  xmm1, xmm5, [r14 + STS_LFO4 + 8] ; vfmadd231ss xmm1, xmm6, [r14 + STS_LFO4 + 12] ; vmulss xmm1, xmm1, xmm14 /* v1 */
    vaddss  xmm2, xmm0, [rbp - 128] ; vmulss xmm2, xmm2, xmm4 ; vmovss [r14 + STS_RAT_CUR + r9*4], xmm2
    vsubss  xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm4 ; vdivss xmm1, xmm1, [r14 + STS_N8_F]
    vmovss  [r14 + STS_RAT_STP + r9*4], xmm1

    /* desk_w[d]: 1.0 for d==0, smoothstep((age_s - lag*lag_scale)*31.25) for d>=1 */
    vmovss  xmm0, [rbp - 128]
    test    r9d, r9d ; jz .Lstr_dw0
    mov     rsi, [r14 + STS_CTX] ; vmovss xmm0, [rsi + P1C_AGE_S]
    lea     rcx, [rip + p1_str_lag_s] ; vfnmadd231ss xmm0, xmm15, [rcx + r9*4]
    vmulss  xmm0, xmm0, [rip + p1_str_lag_inv]
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vmulss  xmm1, xmm0, xmm0 ; vmovss xmm2, [rbp - 32] ; vsubss xmm2, xmm2, xmm0 ; vsubss xmm2, xmm2, xmm0
    vmulss  xmm0, xmm1, xmm2
.Lstr_dw0:
    /* g_d = g_base[d] * str_norm * desk_w */
    test    r9d, r9d ; jnz .Lstr_dg1
    vmovss  xmm1, [rip + p1_str_g_lead] ; jmp .Lstr_dgm
.Lstr_dg1:
    cmp     r9d, 3 ; jae .Lstr_dg3
    vmovss  xmm1, [rip + p1_str_g_in] ; jmp .Lstr_dgm
.Lstr_dg3:
    vmovss  xmm1, [rip + p1_str_g_out] ; vmovss xmm2, [rbx + PO_OSC2_G] ; vfmadd231ss xmm1, xmm2, [rip + p1_str_g_out_o2]
.Lstr_dgm:
    vmulss  xmm1, xmm1, xmm13 ; vmulss xmm1, xmm1, xmm0
    lea     rcx, [rip + p1_str_pan_off] ; vmulss xmm2, xmm11, [rcx + r9*4] /* dp = pan_off * w_spread */
    vmovss  xmm3, [rbp - 128] ; vsubss xmm4, xmm3, xmm2 ; vaddss xmm5, xmm3, xmm2
    vxorps  xmm6, xmm6, xmm6 ; vmaxss xmm4, xmm4, xmm6 ; vmaxss xmm5, xmm5, xmm6
    vsqrtss xmm4, xmm4, xmm4 ; vsqrtss xmm5, xmm5, xmm5
    vmulss  xmm4, xmm4, xmm1 ; vmovss [r14 + STS_DGL + r9*4], xmm4
    vmulss  xmm5, xmm5, xmm1 ; vmovss [r14 + STS_DGR + r9*4], xmm5
    inc     r9d ; cmp r9d, 5 ; jb .Lstr_dp

    /* 8-sample sub-block loop (r13d = 0, 8, ..., r12d-8) */
    xor     r13d, r13d
.Lstr_sub:
    cmp     r13d, r12d ; jae .Lstr_done
    vmovss  xmm0, [r14 + STS_PCUR] ; vaddss xmm0, xmm0, [r14 + STS_PSTEP] ; vmovss [r14 + STS_PCUR], xmm0
    vmovss  xmm0, [r14 + STS_BETA_C] ; vaddss xmm0, xmm0, [r14 + STS_BETA_S] ; vmovss [r14 + STS_BETA_C], xmm0
    vmovss  xmm0, [r14 + STS_CB_C] ; vaddss xmm0, xmm0, [r14 + STS_CB_S] ; vmovss [r14 + STS_CB_C], xmm0
    vxorps  ymm0, ymm0, ymm0
    vmovaps [r14 + STS_ACCL], ymm0
    vmovaps [r14 + STS_ACCR], ymm0

    xor     r9d, r9d                          /* desk 0..4 */
.Lstr_dk:
    vmovss  xmm0, [r14 + STS_RAT_CUR + r9*4] ; vaddss xmm0, xmm0, [r14 + STS_RAT_STP + r9*4]
    vmovss  [r14 + STS_RAT_CUR + r9*4], xmm0
    vmulss  xmm0, xmm0, [r15 + V_INC1] ; vmulss xmm0, xmm0, [r14 + STS_PCUR]
    vmaxss  xmm0, xmm0, [rbp + 76] ; vminss xmm0, xmm0, [rbp - 24] /* dt_d */
    test    r9d, r9d ; jnz .Lstr_ns0 ; vmovss [r14 + STS_DT0], xmm0
.Lstr_ns0:
    vmovaps xmm6, xmm0                        /* save dt_d in xmm6 across dsp_phase_ramp8 */
    lea     rcx, [rip + p1_str_ph_slot] ; movsxd rdi, DWORD PTR [rcx + r9*4] ; add rdi, r15
    call    dsp_phase_ramp8                   /* ymm0 = ph8 (preserves ymm4..15 & r9!) */
    vmovaps xmm1, xmm6                        /* dt_d */
    vmovss  xmm2, [rbp - 128] ; vdivss xmm2, xmm2, xmm1 /* idt_d */
    lea     rcx, [rip + p1_str_beta_m] ; vmovss xmm3, [r14 + STS_BETA_C] ; vmulss xmm3, xmm3, [rcx + r9*4]
    vmaxss  xmm3, xmm3, [rip + p1_str_bd_lo] ; vminss xmm3, xmm3, [rip + p1_str_bd_hi] /* b_d */

    /* Desk 0: compute 8-wide cyclostationary slip pulse -> [r14 + STS_SLIP8] */
    test    r9d, r9d ; jnz .Lstr_nh0
    vmovaps ymm4, [rip + v_one] ; vsubps ymm5, ymm4, ymm0 ; vminps ymm5, ymm5, ymm0 /* min(ph, 1-ph) */
    vmulss  xmm7, xmm3, [rbp - 120] ; vdivss xmm7, xmm4, xmm7 ; vbroadcastss ymm7, xmm7 /* 1/(0.5*b_d) */
    vfnmadd231ps ymm4, ymm5, ymm7 ; vxorps ymm5, ymm5, ymm5 ; vmaxps ymm4, ymm4, ymm5
    vmovaps [r14 + STS_SLIP8], ymm4
.Lstr_nh0:
    call    dsp_helm8_v                       /* ymm0 = helm8 (preserves r9, r12..r15, rbx, rbp!) */
    vmovss  xmm1, [r14 + STS_TG + r9*4] ; vaddss xmm2, xmm1, [r14 + STS_TGS + r9*4] ; vmovss [r14 + STS_TG + r9*4], xmm2
    vbroadcastss ymm1, xmm1 ; vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm1, [r14 + STS_DGL + r9*4] ; vmovaps ymm2, [r14 + STS_ACCL]
    vfmadd231ps ymm2, ymm0, ymm1 ; vmovaps [r14 + STS_ACCL], ymm2
    vbroadcastss ymm1, [r14 + STS_DGR + r9*4] ; vmovaps ymm2, [r14 + STS_ACCR]
    vfmadd231ps ymm2, ymm0, ymm1 ; vmovaps [r14 + STS_ACCR], ymm2
    inc     r9d ; cmp r9d, 5 ; jb .Lstr_dk

    /* 5-instruction AVX2 1-Zero Bow-Edge Emphasis on L & R + PO_OSC1_G -> preL / preR */
    vbroadcastss ymm0, [r14 + STS_CB_C]
    vmovss  xmm1, [r14 + STS_ENORM] ; vmulss xmm1, xmm1, [rbx + PO_OSC1_G] ; vbroadcastss ymm1, xmm1
    mov     r8, [r14 + STS_PREL] ; mov r9, [r14 + STS_PRER]

    vmovaps ymm2, [r14 + STS_ACCL]
    vextractf128 xmm3, ymm2, 1 ; vbroadcastss xmm4, DWORD PTR [r15 + V_BODY]
    vextractps DWORD PTR [r15 + V_BODY], xmm3, 3
    vperm2f128 ymm5, ymm4, ymm2, 0x20 ; vpalignr ymm5, ymm2, ymm5, 12
    vsubps  ymm5, ymm2, ymm5 ; vfmadd231ps ymm2, ymm5, ymm0 ; vmulps ymm2, ymm2, ymm1
    vmovups [r8 + r13*4], ymm2

    vmovaps ymm2, [r14 + STS_ACCR]
    vextractf128 xmm3, ymm2, 1 ; vbroadcastss xmm4, DWORD PTR [r15 + V_BODY + 4]
    vextractps DWORD PTR [r15 + V_BODY + 4], xmm3, 3
    vperm2f128 ymm5, ymm4, ymm2, 0x20 ; vpalignr ymm5, ymm2, ymm5, 12
    vsubps  ymm5, ymm2, ymm5 ; vfmadd231ps ymm2, ymm5, ymm0 ; vmulps ymm2, ymm2, ymm1
    vmovups [r9 + r13*4], ymm2

    /* Register-gated Sub-Octave Doubling */
    vmovss  xmm0, [r14 + STS_SUB_EFF] ; vucomiss xmm0, [rbp - 104] ; jbe .Lstr_nsb
    vmovss  xmm0, [r14 + STS_DT0] ; vmulss xmm0, xmm0, [rbp - 120]
    lea     rdi, [r15 + V_PH_SUB] ; call dsp_sin_ramp8
    vbroadcastss ymm1, [r14 + STS_SUB_EFF]
    vmovups ymm2, [r8 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovups [r8 + r13*4], ymm2
    vmovups ymm2, [r9 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovups [r9 + r13*4], ymm2
.Lstr_nsb:

    /* Cyclostationary Stereo Bow-Hair Rosin (2-lane SSE HP->LP!) */
    vmovss  xmm0, [r14 + STS_ROS_G] ; vucomiss xmm0, [rip + p1_1e_6] ; jbe .Lstr_nx
    call    .Lwhite8 ; vmovaps ymm4, ymm0  /* wL -> ymm4 */
    call    .Lwhite8
    vbroadcastss ymm6, [rbp - 100] ; vmulps ymm6, ymm4, ymm6
    vbroadcastss ymm7, [rip + p1_str_ros_dec] ; vfmadd231ps ymm6, ymm0, ymm7 /* wR */
    vmovaps [r14 + STS_NZL], ymm4 ; vmovaps [r14 + STS_NZR], ymm6

    /* 2-lane packed stereo 1-pole HP -> LP: xmm8 = [hpL, hpR], xmm9 = [lpL, lpR] */
    vmovss  xmm8, [r15 + V_NZ_S]     ; vinsertps xmm8, xmm8, [r15 + V_BODY + 8], 0x10
    vmovss  xmm9, [r15 + V_NZ_S + 4] ; vinsertps xmm9, xmm9, [r15 + V_BODY + 12], 0x10
    vbroadcastss xmm1, [r14 + STS_ROS_HPA]
    vbroadcastss xmm2, [r14 + STS_ROS_LPA]
    xor     ecx, ecx
.Lstr_rl:
    vmovss  xmm0, [r14 + STS_NZL + rcx*4] ; vinsertps xmm0, xmm0, [r14 + STS_NZR + rcx*4], 0x10
    vsubps  xmm3, xmm0, xmm8 ; vfmadd231ps xmm8, xmm3, xmm1 ; vsubps xmm0, xmm0, xmm8
    vsubps  xmm3, xmm0, xmm9 ; vfmadd231ps xmm9, xmm3, xmm2
    vmovss  [r14 + STS_NZL + rcx*4], xmm9 ; vextractps [r14 + STS_NZR + rcx*4], xmm9, 1
    inc     ecx ; cmp ecx, 8 ; jb .Lstr_rl
    vmovss  [r15 + V_NZ_S], xmm8     ; vextractps [r15 + V_BODY + 8], xmm8, 1
    vmovss  [r15 + V_NZ_S + 4], xmm9 ; vextractps [r15 + V_BODY + 12], xmm9, 1

    /* Cyclostationary slip modulation: ros_gain * (0.65 + 0.35 * slip8) */
    vbroadcastss ymm0, [rbp - 92] ; vbroadcastss ymm1, [rbp - 108]
    vfmadd231ps ymm0, ymm1, [r14 + STS_SLIP8]
    vbroadcastss ymm1, [r14 + STS_ROS_G] ; vmulps ymm0, ymm0, ymm1
    vmovups ymm2, [r8 + r13*4] ; vfmadd231ps ymm2, ymm0, [r14 + STS_NZL] ; vmovups [r8 + r13*4], ymm2
    vmovups ymm2, [r9 + r13*4] ; vfmadd231ps ymm2, ymm0, [r14 + STS_NZR] ; vmovups [r9 + r13*4], ymm2
.Lstr_nx:
    add     r13d, 8 ; jmp .Lstr_sub

.Lstr_done:
    mov     rsp, [r14 + STS_OLDRSP]
    jmp     .Losc_ret1

/* xmm0 = stroke phase -> ymm0 = per-desk gain 1 - D*(1 - |sin(pi*ph_d)|)^2, D = min(1.8*PO_LFO_FLT, 0.85) */
.Lstr_trem:
    vmovss  xmm1, [rbp - 128] ; vaddss xmm1, xmm1, [r15 + V_DRIFT2] ; vmulss xmm1, xmm1, [rbp - 108]
    vbroadcastss ymm0, xmm0 ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm0, ymm1, [rip + p1_str_ph_off] ; vmulps ymm0, ymm0, [rip + v_half]
    call    dsp_sin8
    vandps  ymm0, ymm0, [rip + v_abs_mask] ; vmovaps ymm1, [rip + v_one] ; vsubps ymm0, ymm1, ymm0
    vmovss  xmm2, [rbx + PO_LFO_FLT] ; vmulss xmm2, xmm2, [rip + fc_1_8] ; vminss xmm2, xmm2, [rbp - 36] ; vbroadcastss ymm2, xmm2
    vmulps  ymm0, ymm0, ymm0 ; vfnmadd213ps ymm0, ymm2, ymm1
    ret

/* ================================================================== */
/* 4C. Orchestral Brass Swell (tex 5) 3-Horn Fay-Poisson Burgers      */
/* ================================================================== */
.equ BRS_PREL,      -128            /* 8 B */
.equ BRS_PRER,      -120            /* 8 B */
.equ BRS_FIRST,     -112            /* 4 B */
.equ BRS_OLDRSP,    -8              /* 8 B */
.equ BRS_NZTMP,     0               /* 32 B */
.equ BRS_ACUR,      -108
.equ BRS_ASTP,      -104
.equ BRS_ECUR,      -100
.equ BRS_ESTP,      -96
.equ BRS_GSIDE,     -92
.equ BRS_MIXG,      -88
.equ BRS_PCUR,      -84
.equ BRS_PSTEP,     -80
.equ BRS_TENV,      -76
.equ BRS_DT1,       -72
.equ BRS_ACAP,      -68
.equ BRS_DETL,      -64
.equ BRS_RE1,       -60
.equ BRS_RE2,       -56

.Losc_br:
    mov     rax, rsp ; and rsp, -32 ; sub rsp, 384 ; lea r14, [rsp + 128] ; mov [r14 + BRS_OLDRSP], rax
    mov     rax, [rdx + P1C_PREL] ; mov [r14 + BRS_PREL], rax
    mov     rax, [rdx + P1C_PRER] ; mov [r14 + BRS_PRER], rax
    mov     eax, [rdx + P1C_FIRST_BLK] ; mov [r14 + BRS_FIRST], eax
    mov     r12d, [rdx + P1C_FRAMES]
    mov     eax, [rdx + P1C_PCUR]  ; mov [r14 + BRS_PCUR], eax
    mov     eax, [rdx + P1C_PSTEP] ; mov [r14 + BRS_PSTEP], eax
    mov     eax, [rdx + P1C_TENV]  ; mov [r14 + BRS_TENV], eax

    mov     eax, r12d ; shr eax, 3 ; vcvtsi2ss xmm10, xmm10, eax /* n8_f */

    /* Dynamic shock steepening a_tgt + 6 kHz ramp */
    movzx   eax, BYTE PTR [r15 + V_NOTE] ; mov ecx, 60 ; sub ecx, eax ; vcvtsi2ss xmm2, xmm2, ecx
    vmulss  xmm2, xmm2, [rip + p1_br_lowk] ; vmaxss xmm2, xmm2, [rbp - 124] ; vminss xmm2, xmm2, [rbp - 36]
    lea     r8, [rip + p1_br_horn]
    cmp     DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lbr_lk ; add r8, BRI_SIZE ; vmaxss xmm2, xmm2, [rbp - 120]   /* so is a trumpet at any pitch */
.Lbr_lk:
    vmovss  xmm0, [r15 + V_VEL]
    vmovss  xmm1, [rip + dsp_swell_cur] ; vfmadd231ss xmm0, xmm1, [rbp - 108]    /* swell: up to +0.35 velocity of brassiness */
    cmp DWORD PTR [rip + dsp_reed], 13 ; jne .Lbr_ntb ; vmulss xmm0, xmm0, [rip + p1_br_tbn] ; vaddss xmm0, xmm0, [rip + p1_br_tbn + 4]
.Lbr_ntb:
    vmovss  xmm1, [rbp - 36] ; vsubss xmm1, xmm1, xmm0 ; vmaxss xmm1, xmm1, [rbp - 124]
    vmovaps xmm3, xmm0 ; vfmadd231ss xmm0, xmm1, xmm2     /* a long low horn is bright even when blown softly */
    vmovss  xmm1, [r8 + BRI_VK] ; vfmadd213ss xmm3, xmm1, [r8 + BRI_VC]                 /* the brassy edge needs force, less so on a long tube */
    vsubss  xmm1, xmm0, xmm3 ; vfmadd231ss xmm3, xmm1, xmm2 ; vmulss xmm1, xmm2, [rip + p1_br_soft] ; vmaxss xmm3, xmm3, xmm1
    vmovaps xmm1, xmm0 ; vminss xmm0, xmm0, xmm3 ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm2
    vmovss  xmm3, [rbp - 128] ; vfmadd132ss xmm1, xmm3, [rip + p1_br_softg] ; vmovss [r15 + VE4X_BR - V_BIAS + 8], xmm1   /* dark notes keep their level */
    vmulss  xmm0, xmm0, [rip + p1_br_vel_sp] ; vaddss xmm0, xmm0, [rbp - 56]
    vmulss  xmm0, xmm0, [rdx + P1C_ENV1]
    vmovss  xmm1, [rip + p1_br_dyn1] ; vfnmadd231ss xmm1, xmm0, [rip + p1_br_dyn2] ; vmulss xmm0, xmm0, xmm1
    vmovss  xmm1, [rbx + PO_DRV_G] ; vminss xmm1, xmm1, [rbp + 96]
    vmulss  xmm1, xmm1, [rip + p1_br_a_drv] ; vaddss xmm1, xmm1, [rbp - 12]
    vfmadd231ss xmm1, xmm0, [rbp - 48]
    /* Shorter horn, fewer cycles to steepen in: higher notes stay rounder */
    movzx   eax, BYTE PTR [r15 + V_NOTE] ; vcvtsi2ss xmm2, xmm2, eax
    vsubss  xmm2, xmm2, [r8 + BRI_SN0] ; vmovss xmm3, [rbp - 128] ; vfnmadd231ss xmm3, xmm2, [r8 + BRI_SK]
    vmaxss  xmm3, xmm3, [rbp - 108] ; vminss xmm3, xmm3, [rbp - 128]
    vmovss  xmm0, [r8 + BRI_AMAX] ; vfnmadd231ss xmm0, xmm2, [r8 + BRI_ACK] ; vminss xmm0, xmm0, [rip + p1_br_a_max]
    vminss  xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm3 ; vmaxss xmm1, xmm1, [rbp - 12]
    vmovss  xmm0, [r15 + V_STIFF_B] ; vmovss [r14 + BRS_ACUR], xmm0
    vmovss  [r15 + V_STIFF_B], xmm1
    vsubss  xmm2, xmm1, xmm0 ; vdivss xmm2, xmm2, xmm10 ; vmovss [r14 + BRS_ASTP], xmm2

    /* Dynamic B1 Bell Brassiness m1_1 -> [r15 + V_AUX + 28] */
    vmovss  xmm0, [r15 + V_INC1] ; vmaxss xmm0, xmm0, [rbp + 48]
    vmulss  xmm0, xmm0, [rip + p1_br_aa_slope] ; call dsp_exp2
    vminss  xmm0, xmm0, [r15 + V_STIFF_B]
    vmovss  xmm1, [rbp - 116] ; vfmadd231ss xmm1, xmm0, [rbp + 36]
    vmulss  xmm1, xmm1, [r15 + V_ARP_PH] ; vmovss [r15 + V_AUX + 28], xmm1

    /* Per-sub-block env ramp + g_side + br_mix_gain */
    vmovss  xmm0, [rdx + P1C_ENV0] ; vmovss [r14 + BRS_ECUR], xmm0
    vmovss  xmm1, [rdx + P1C_ENV1] ; vsubss xmm1, xmm1, xmm0 ; vdivss xmm1, xmm1, xmm10
    vmovss  [r14 + BRS_ESTP], xmm1
    vmovss  xmm0, [rbx + PO_OSC2_G] ; vmulss xmm1, xmm0, [rbp + 84]
    vmaxss  xmm1, xmm1, [rip + p1_br_gs_lo] ; vminss xmm1, xmm1, [rip + p1_br_gs_hi]
    cmp     DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lbr_gs ; vmulss xmm1, xmm1, [rip + p1_br_tpt_gs]   /* a trumpet is one player: its unison beats less */
.Lbr_gs:
    vmovss  [r14 + BRS_GSIDE], xmm1
    vmulss  xmm2, xmm1, xmm1 ; vmovss xmm3, [rbp - 128] ; vfmadd231ss xmm3, xmm2, [rip + p1_br_side_p2]
    vsqrtss xmm3, xmm3, xmm3
    vmovss  xmm2, [rbx + PO_OSC1_G] ; vfmadd231ss xmm2, xmm0, [rbp - 52]
    vdivss  xmm2, xmm2, xmm3 ; vmulss xmm2, xmm2, [rip + p1_br_out_trim]
    cmp     DWORD PTR [rbx + PO_WAVE1], 3 ; je .Lbr_tpt ; vmulss xmm2, xmm2, [rip + p1_br_horn_up]
.Lbr_tpt:
    vmovss [r14 + BRS_MIXG], xmm2

    xor     r13d, r13d
.Lbr_sub:
    cmp     r13d, r12d ; jae .Lbr_done
    vmovss  xmm0, [r14 + BRS_PCUR] ; vaddss xmm0, xmm0, [r14 + BRS_PSTEP] ; vmovss [r14 + BRS_PCUR], xmm0
    vmulss  xmm0, xmm0, [r15 + V_INC1]
    vmaxss  xmm0, xmm0, [rbp + 48] ; vminss xmm0, xmm0, [rbp - 24]
    vmovss  [r14 + BRS_DT1], xmm0             /* dt1 */

    vmovss  xmm1, [r14 + BRS_ACUR] ; vaddss xmm1, xmm1, [r14 + BRS_ASTP] ; vmovss [r14 + BRS_ACUR], xmm1
    vmovss  xmm2, [r14 + BRS_ECUR] ; vaddss xmm2, xmm2, [r14 + BRS_ESTP] ; vmovss [r14 + BRS_ECUR], xmm2
    vmovss  xmm3, [r15 + V_PH4] ; vsubss xmm4, xmm2, xmm3
    vfmadd231ss xmm3, xmm4, [rip + p1_br_ens_a8] ; vmovss [r15 + V_PH4], xmm3 /* ens_env */

    /* Onset micro-asynchrony rel_e1, rel_e2 */
    vucomiss xmm2, [rbp - 104] ; jbe .Lbr_efl
    vdivss  xmm4, xmm3, xmm2 ; vxorps xmm5, xmm5, xmm5 ; vmaxss xmm4, xmm4, xmm5 ; vminss xmm4, xmm4, [rbp - 128]
    vaddss  xmm5, xmm4, [rbp - 128] ; vmulss xmm5, xmm5, [rbp - 120] ; jmp .Lbr_est
.Lbr_efl:
    vmovss  xmm5, [rbp - 88] ; vmovss xmm4, [rbp - 84]
.Lbr_est:
    vmovss  [r14 + BRS_RE1], xmm5 ; vmovss [r14 + BRS_RE2], xmm4

    /* Nyquist AA cap: a_cap = 2^(-25.0 * dt1) */
    vmulss  xmm0, xmm0, [rip + p1_br_aa_slope] ; call dsp_exp2 ; vmovss [r14 + BRS_ACAP], xmm0

    /* Unison detune + high-note taper */
    vmovss  xmm0, [rbp - 12] ; vsubss xmm0, xmm0, [r14 + BRS_DT1] ; vmulss xmm0, xmm0, [rip + p1_br_hi_slp]
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vmovss  xmm2, [rbx + PO_DET] ; vmulss xmm2, xmm2, [rbp - 108] ; vminss xmm2, xmm2, [rip + p1_br_det_cap]
    vmulss  xmm2, xmm2, [rip + p1_br_ln2] ; vmulss xmm2, xmm2, xmm0 ; vmovss [r14 + BRS_DETL], xmm2

    /* Set edx = (PO_WAVE2 == 7) */
    xor     edx, edx ; cmp DWORD PTR [rbx + PO_WAVE2], 7 ; sete dl

    /* Horn 0 (Center) -> ymm11 */
    lea     rdi, [r15 + V_PH1] ; vmovss xmm0, [r14 + BRS_DT1] ; call dsp_phase_ramp8
    vmovss  xmm1, [r14 + BRS_ACUR] ; vminss xmm1, xmm1, [r14 + BRS_ACAP]
    call    dsp_brass_fay8_v ; vmovaps ymm11, ymm0

    /* Horn 1 (Left, warmer 0.94*a) -> ymm12 */
    vmovss  xmm0, [rbp - 128] ; vsubss xmm0, xmm0, [r14 + BRS_DETL] ; vmulss xmm0, xmm0, [r14 + BRS_DT1]
    vmaxss  xmm0, xmm0, [rbp + 48] ; vminss xmm0, xmm0, [rbp - 24]
    lea     rdi, [r15 + V_PH2] ; call dsp_phase_ramp8
    vmovss  xmm1, [r14 + BRS_ACUR] ; vmulss xmm1, xmm1, [rip + p1_094] ; vminss xmm1, xmm1, [r14 + BRS_ACAP]
    call    dsp_brass_fay8_v
    vbroadcastss ymm1, [r14 + BRS_RE1] ; vmulps ymm12, ymm0, ymm1

    /* Horn 2 (Right, brighter 1.03*a) -> ymm13 */
    vmovss  xmm0, [rbp - 128] ; vmovss xmm1, [r14 + BRS_DETL] ; vfmadd231ss xmm0, xmm1, [rip + p1_br_det_ras]
    vmulss  xmm0, xmm0, [r14 + BRS_DT1] ; vmaxss xmm0, xmm0, [rbp + 48] ; vminss xmm0, xmm0, [rbp - 24]
    lea     rdi, [r15 + V_PH3] ; call dsp_phase_ramp8
    vmovss  xmm1, [r14 + BRS_ACUR] ; vmulss xmm1, xmm1, [rip + p1_br_a2_sc] ; vminss xmm1, xmm1, [r14 + BRS_ACAP]
    call    dsp_brass_fay8_v
    vbroadcastss ymm1, [r14 + BRS_RE2] ; vmulps ymm13, ymm0, ymm1

    /* Stereo seating matrix: L=(H0 + g_side*(0.89*H1 + 0.15*H2))*mix_g, R=(H0 + g_side*(0.15*H1 + 0.89*H2))*mix_g */
    vbroadcastss ymm4, [rip + p1_br_near]
    vbroadcastss ymm5, [rip + p1_br_far]
    vbroadcastss ymm6, [r14 + BRS_GSIDE]
    vbroadcastss ymm7, [r14 + BRS_MIXG]
    vmulps  ymm0, ymm12, ymm4 ; vfmadd231ps ymm0, ymm13, ymm5 ; vfmadd213ps ymm0, ymm6, ymm11 ; vmulps ymm0, ymm0, ymm7
    vmulps  ymm1, ymm12, ymm5 ; vfmadd231ps ymm1, ymm13, ymm4 ; vfmadd213ps ymm1, ymm6, ymm11 ; vmulps ymm1, ymm1, ymm7
    mov     r8, [r14 + BRS_PREL] ; mov r9, [r14 + BRS_PRER]
    vmovups [r8 + r13*4], ymm0 ; vmovups [r9 + r13*4], ymm1

    /* Register-tapered Sub + Lip-Catch Sub-Harmonic */
    vmovss  xmm4, [r14 + BRS_TENV]
    vmovss  xmm0, [rip + p1_br_sub_dt0] ; vsubss xmm0, xmm0, [r14 + BRS_DT1] ; vmulss xmm0, xmm0, [rip + p1_br_sub_slp]
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vmovss  xmm2, [rbp - 128] ; vmovss xmm3, [r14 + BRS_ECUR] ; vfnmadd231ss xmm2, xmm3, [rbp - 92]
    vmovss  xmm3, [rbp - 108] ; vmovss xmm5, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm5, [rbp - 92]
    vmulss  xmm2, xmm2, xmm3 ; vmulss xmm2, xmm2, xmm4
    vmulss  xmm2, xmm2, [rbx + PO_OSC1_G] ; vmulss xmm2, xmm2, [rbp + 0]
    vmovss  xmm3, [rbx + PO_SUB_G] ; vfmadd231ss xmm2, xmm3, [rbp - 36]
    vmulss  xmm11, xmm2, xmm0
    vucomiss xmm11, [rbp - 104] ; jbe .Lbr_nsb
    vmovss  xmm0, [r14 + BRS_DT1] ; vmulss xmm0, xmm0, [rbp - 120]
    lea     rdi, [r15 + V_PH_SUB] ; call dsp_sin_ramp8
    vbroadcastss ymm1, xmm11
    vmovups ymm2, [r8 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovups [r8 + r13*4], ymm2
    vmovups ymm2, [r9 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovups [r9 + r13*4], ymm2
.Lbr_nsb:

    /* The player's air: noise that follows the tone, strongest below 2 kHz. A horn's is darker, and faint until blown hard */
    vmovss  xmm11, [r15 + V_VEL] ; vmulss xmm1, xmm11, xmm11 ; vmulss xmm1, xmm1, xmm11 ; vmovss xmm2, [rip + p1_br_air] ; vfmadd213ss xmm1, xmm2, [rip + p1_br_air + 16]
    vmulss  xmm11, xmm11, [rip + p1_br_air + 4] ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; je .Lbr_air ; vmovaps xmm11, xmm1
.Lbr_air:
    vmulss  xmm11, xmm11, [rbx + PO_OSC1_G] ; call .Lwhite8 ; vmovaps [r14 + BRS_NZTMP], ymm0
    vmovss  xmm2, [r15 + V_NZ_S + 8] ; lea eax, [r13 + 8] ; mov ecx, r13d
    vmovss  xmm3, [r15 + V_BODY + 12] ; vmovss xmm5, [rip + p1_br_air + 20] ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; je .Lbr_airl ; vmovss xmm5, [rip + p1_br_air + 12]
.Lbr_airl:
    mov     edi, ecx ; and edi, 7 ; vmovss xmm0, [r14 + rdi*4 + BRS_NZTMP] ; vsubss xmm0, xmm0, xmm2 ; vfmadd231ss xmm2, xmm0, [rip + p1_br_air + 8]
    vsubss  xmm0, xmm2, xmm3 ; vfmadd231ss xmm3, xmm0, xmm5 ; vmulss xmm0, xmm3, xmm11
    vaddss  xmm1, xmm0, [r8 + rcx*4] ; vmovss [r8 + rcx*4], xmm1 ; vaddss xmm1, xmm0, [r9 + rcx*4] ; vmovss [r9 + rcx*4], xmm1
    inc     ecx ; cmp ecx, eax ; jb .Lbr_airl
    vmovss  [r15 + V_NZ_S + 8], xmm2 ; vmovss [r15 + V_BODY + 12], xmm3
    /* Lip-Ignition Embouchure Air-Puff (800-3400 Hz BP) + Velvet Sustain Noise */
    vmovss  xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, xmm4
    cmp     DWORD PTR [r14 + BRS_FIRST], 0 ; je .Lbr_nznf ; vmulss xmm0, xmm0, [rbp - 120]
.Lbr_nznf:
    vmovss  xmm1, [rbp - 128] ; vmovss xmm2, [r14 + BRS_ECUR] ; vfnmadd231ss xmm1, xmm2, [rbp - 100]
    vmulss  xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rip + p1_br_ign_nz]
    vxorps  xmm1, xmm1, xmm1 ; cmp DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lbr_hnz        /* a horn has only its darker air above */
    vmovss  xmm1, [rbx + PO_NOISE_G] ; vmulss xmm1, xmm1, [rbp + 0]
.Lbr_hnz:
    vmaxss  xmm2, xmm0, xmm1 ; vucomiss xmm2, [rbp - 104] ; jbe .Lbr_nx
    vmovss  xmm3, [rbp - 96] ; vmovss xmm5, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm5, [rbp - 88]
    vfmadd213ss xmm0, xmm3, xmm1 ; vmovaps xmm11, xmm0
    /* same noise as the air: an extra draw would shift the pitch drift, which shares the generator */
    lea     rdi, [r14 + BRS_NZTMP] ; vmovss xmm1, [rip + p1_br_nz_hp] ; vmovss xmm2, [rip + p1_nz_3400]
    call    .Lp1_bp8
    vbroadcastss ymm4, xmm11 ; vmovaps ymm3, [r14 + BRS_NZTMP]
    vmovups ymm0, [r8 + r13*4] ; vfmadd231ps ymm0, ymm3, ymm4 ; vmovups [r8 + r13*4], ymm0
    vmovups ymm0, [r9 + r13*4] ; vfmadd231ps ymm0, ymm3, ymm4 ; vmovups [r9 + r13*4], ymm0
.Lbr_nx:
    /* Smooth 6 kHz tenv decay */
    vmovss  xmm0, [r14 + BRS_TENV] ; vmulss xmm0, xmm0, [r15 + 256 + V384_TRANS_R8] ; vmovss [r14 + BRS_TENV], xmm0
    add     r13d, 8 ; jmp .Lbr_sub

.Lbr_done:
    mov     rsp, [r14 + BRS_OLDRSP]
    jmp     .Losc_ret1

/* ================================================================== */
/* 4D. Cathedral Wordless Choir (tex 6) 4-Singer LF-Rosenberg + Breath*/
/* ================================================================== */
.equ CHS_PREL,      -128            /* 8 B */
.equ CHS_PRER,      -120            /* 8 B */
.equ CHS_FIRST,     -112            /* 4 B */
.equ CHS_OLDRSP,    -8              /* 8 B */
.equ CHS_OPEN8,     0               /* 32 B */
.equ CHS_O1,        32              /* 32 B */
.equ CHS_S1L,       64              /* 32 B */
.equ CHS_S1R,       96              /* 32 B */
.equ CHS_NZTMP,     128             /* 32 B */
.equ CHS_EFF,       -108
.equ CHS_WHF,       -104
.equ CHS_PCUR,      -92
.equ CHS_PSTEP,     -88
.equ CHS_TENV,      -84
.equ CHS_DT1,       -80
.equ CHS_IDT1,      -76
.equ CHS_DT2,       -72
.equ CHS_IDT2,      -68
.equ CHS_DTCL,      -64
.equ CHS_IDTCL,     -60
.equ CHS_DTCR,      -56
.equ CHS_IDTCR,     -52
.equ CHS_OPENR,     160             /* 32 B */
.equ CHS_RAT,       192             /* pitch ratio per singer, 16 B + step */
.equ CHS_RATS,      208
.equ CHS_G,         224             /* gain per singer, 16 B + step */
.equ CHS_GS,        240
.equ CHS_INC,       256             /* 16 B */

.Losc_ch:
    mov     rax, rsp ; and rsp, -32 ; sub rsp, 448 ; lea r14, [rsp + 128] ; mov [r14 + CHS_OLDRSP], rax
    mov     rax, [rdx + P1C_PREL] ; mov [r14 + CHS_PREL], rax
    mov     rax, [rdx + P1C_PRER] ; mov [r14 + CHS_PRER], rax
    mov     eax, [rdx + P1C_FIRST_BLK] ; mov [r14 + CHS_FIRST], eax
    mov     r12d, [rdx + P1C_FRAMES]
    mov     eax, [rdx + P1C_PCUR]  ; mov [r14 + CHS_PCUR], eax
    mov     eax, [rdx + P1C_PSTEP] ; mov [r14 + CHS_PSTEP], eax
    mov     eax, [rdx + P1C_TENV]  ; mov [r14 + CHS_TENV], eax

    /* Vocal effort eff = clamp(0.5*(env0+env1)*vel, 0, 1) -> ctx->ch_eff */
    vmovss  xmm0, [rdx + P1C_ENV0] ; vaddss xmm0, xmm0, [rdx + P1C_ENV1]
    vmovss  xmm2, [rip + dsp_swell_cur] ; vmulss xmm2, xmm2, [rbp - 108] ; vaddss xmm2, xmm2, [r15 + V_VEL]
    vmulss  xmm0, xmm0, [rbp - 120] ; vmulss xmm0, xmm0, xmm2
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vmovss  [r14 + CHS_EFF], xmm0 ; vmovss [rdx + P1C_CH_EFF], xmm0

    /* Whistle-register C1 fade u = clamp((V_INC1 - 0.020)*50, 0, 1) -> ctx->ch_wh_fade */
    vmovss  xmm0, [r15 + V_INC1] ; vsubss xmm0, xmm0, [rbp + 68] ; vmulss xmm0, xmm0, [rip + p1_ch_wh_inv]
    vmaxss  xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vmulss  xmm2, xmm0, xmm0 ; vmovss xmm3, [rbp - 32] ; vsubss xmm3, xmm3, xmm0 ; vsubss xmm3, xmm3, xmm0
    vmulss  xmm4, xmm2, xmm3                  /* wh_fade */
    vmovss  [r14 + CHS_WHF], xmm4 ; vmovss [rdx + P1C_CH_WHF], xmm4

    /* Four separate singers. Lanes: [Osc 1, Osc 2, comp L, comp R].
       Each has its own 5..24 Hz pitch jitter ... */
    call    .Lwhite8                       /* xmm0 = 4 noise values in [-1, 1) */
    lea     rsi, [r15 + 256]                  /* rsi = voice + 384 (VC_*) */
    vcvtsi2ss xmm1, xmm1, r12d ; vmulss xmm1, xmm1, [rip + p1_inv96] ; vbroadcastss xmm1, xmm1 /* frames/96 */
    vbroadcastss xmm3, [rip + p1_ch_jlp_a] ; vmulps xmm3, xmm3, xmm1
    vmovups xmm2, [rsi + VC_JIT_LP] ; vsubps xmm0, xmm0, xmm2 ; vfmadd231ps xmm2, xmm0, xmm3 ; vmovups [rsi + VC_JIT_LP], xmm2
    vbroadcastss xmm3, [rip + p1_ch_jhp_a] ; vmulps xmm3, xmm3, xmm1
    vmovups xmm5, [rsi + VC_JIT_HP] ; vsubps xmm0, xmm2, xmm5 ; vfmadd231ps xmm5, xmm0, xmm3 ; vmovups [rsi + VC_JIT_HP], xmm5
    vsubps  xmm0, xmm2, xmm5 ; vbroadcastss xmm1, [rip + p1_ch_jit_g] ; vmulps xmm0, xmm0, xmm1
    vmovaps xmm6, [rip + v_one] ; vminps xmm0, xmm0, xmm6
    vxorps  xmm7, xmm6, [rip + v_sign_mask] ; vmaxps xmm0, xmm0, xmm7
    vsubss  xmm6, xmm6, xmm4 ; vbroadcastss xmm6, xmm6 ; vmulps xmm0, xmm0, xmm6
    vmovups xmm8, [rsi + VC_JIT_PREV] ; vmovups [rsi + VC_JIT_PREV], xmm0
    vinsertf128 ymm8, ymm8, xmm0, 1           /* jitter [block start x4 | block end x4] */

    /* ... its own vibrato phase and speed: sin(2pi*(lfo + ofs + hz*age)) ... */
    vcvtsi2ss xmm1, xmm1, r12d ; vmulss xmm1, xmm1, [rip + fc_inv48000]
    vmovss  xmm2, [rdx + P1C_AGE_S] ; vaddss xmm1, xmm1, xmm2
    vbroadcastss xmm1, xmm1 ; vbroadcastss xmm2, xmm2 ; vinsertf128 ymm9, ymm2, xmm1, 1  /* age, seconds */
    vbroadcastss xmm0, [rdx + P1C_LFOPH0] ; vbroadcastss xmm1, [r15 + V_LFO_PH] ; vinsertf128 ymm0, ymm0, xmm1, 1
    vbroadcastf128 ymm1, [rip + p1_ch_vib_ofs] ; vaddps ymm0, ymm0, ymm1
    vbroadcastf128 ymm1, [rip + p1_ch_vib_hz] ; vfmadd231ps ymm0, ymm9, ymm1
    call    dsp_sin8
    vmovss  xmm1, [rdx + P1C_VIB_EFF] ; vmulss xmm1, xmm1, [rbx + PO_VIB] ; vbroadcastss ymm1, xmm1
    vbroadcastf128 ymm2, [rip + p1_ch_vib_dep] ; vmulps ymm1, ymm1, ymm2
    vmovaps ymm3, [rip + v_one] ; vfmadd213ps ymm0, ymm1, ymm3
    vbroadcastss ymm1, [rip + p1_ch_jit_p] ; vfmadd231ps ymm0, ymm8, ymm1            /* pitch ratio */
    /* ... and slides up into the note from its own depth below, settled after a quarter second */
    vbroadcastss ymm1, [rip + p1_ch_scoop_inv] ; vmulps ymm1, ymm1, ymm9 ; vsubps ymm1, ymm3, ymm1
    vxorps  ymm2, ymm2, ymm2 ; vmaxps ymm1, ymm1, ymm2 ; vmulps ymm1, ymm1, ymm1
    vmovss  xmm4, [r15 + V_FILL] ; vucomiss xmm4, xmm2 ; jb .Lch_slur      /* a slurred note is sung straight on */
    vbroadcastf128 ymm2, [rip + p1_ch_scoop] ; vfnmadd213ps ymm1, ymm2, ymm3 ; vmulps ymm0, ymm0, ymm1
.Lch_slur:

    /* ... and its own entry: a smoothstep fade that starts 0-48 ms late, with a little shimmer */
    vbroadcastf128 ymm1, [rip + p1_ch_lag_s] ; vsubps ymm1, ymm9, ymm1
    vbroadcastss ymm2, [rip + p1_str_lag_inv] ; vmulps ymm1, ymm1, ymm2
    vbroadcastf128 ymm2, [rip + p1_ch_lead] ; vmaxps ymm1, ymm1, ymm2 ; vminps ymm1, ymm1, ymm3
    vmulps  ymm2, ymm1, ymm1 ; vbroadcastss ymm4, [rbp - 32] ; vsubps ymm4, ymm4, ymm1 ; vsubps ymm4, ymm4, ymm1
    vmulps  ymm1, ymm2, ymm4
    vbroadcastss ymm2, [rip + p1_ch_shim] ; vfmadd213ps ymm2, ymm8, ymm3 ; vmulps ymm1, ymm1, ymm2

    mov     eax, r12d ; shr eax, 3 ; vcvtsi2ss xmm2, xmm2, eax ; vbroadcastss xmm2, xmm2
    vextractf128 xmm3, ymm0, 1 ; vsubps xmm3, xmm3, xmm0 ; vdivps xmm3, xmm3, xmm2
    vmovaps [r14 + CHS_RAT], xmm0 ; vmovaps [r14 + CHS_RATS], xmm3
    vextractf128 xmm3, ymm1, 1 ; vsubps xmm3, xmm3, xmm1 ; vdivps xmm3, xmm3, xmm2
    vmovaps [r14 + CHS_G], xmm1 ; vmovaps [r14 + CHS_GS], xmm3
    /* Phase increments before pitch bend, drift and vibrato */
    vmovss  xmm0, [r15 + V_INC1] ; vmulss xmm1, xmm0, [rbx + PO_COMPL_RAT] ; vmulss xmm2, xmm0, [rbx + PO_COMPR_RAT]
    vinsertps xmm0, xmm0, [r15 + V_INC2], 0x10 ; vinsertps xmm0, xmm0, xmm1, 0x20 ; vinsertps xmm0, xmm0, xmm2, 0x30
    vmovaps [r14 + CHS_INC], xmm0

    xor     r13d, r13d
.Lch_sub:
    cmp     r13d, r12d ; jae .Lch_done
    vmovss  xmm0, [r14 + CHS_PCUR] ; vaddss xmm0, xmm0, [r14 + CHS_PSTEP] ; vmovss [r14 + CHS_PCUR], xmm0
    vmovaps xmm1, [r14 + CHS_G] ; vaddps xmm1, xmm1, [r14 + CHS_GS] ; vmovaps [r14 + CHS_G], xmm1
    vmovaps xmm1, [r14 + CHS_RAT] ; vaddps xmm1, xmm1, [r14 + CHS_RATS] ; vmovaps [r14 + CHS_RAT], xmm1

    /* 4-lane packed [dt1, dt2, dtcl, dtcr] -> clamp [2.5e-5, 0.49] & idt[4] */
    vbroadcastss xmm0, xmm0 ; vmulps xmm0, xmm0, xmm1 ; vmulps xmm0, xmm0, [r14 + CHS_INC]
    vbroadcastss xmm1, [rbp + 76] ; vmaxps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rbp - 24]    ; vminps xmm0, xmm0, xmm1
    vmovaps xmm2, [rip + v_one] ; vdivps xmm3, xmm2, xmm0
    vunpcklps xmm4, xmm0, xmm3 ; vmovups [r14 + CHS_DT1], xmm4
    vunpckhps xmm4, xmm0, xmm3 ; vmovups [r14 + CHS_DTCL], xmm4

    /* Singer 1 (Osc 1, Center) -> CHS_O1 + CHS_OPEN8 */
    lea     rdi, [r15 + V_PH1] ; vmovss xmm0, [r14 + CHS_DT1] ; call dsp_phase_ramp8
    vmovss  xmm1, [r14 + CHS_DT1] ; vmovss xmm2, [r14 + CHS_IDT1]
    vmovss  xmm3, [r14 + CHS_EFF] ; vxorps xmm4, xmm4, xmm4
    call    dsp_rosen_dyn8_v
    vbroadcastss ymm2, [r14 + CHS_G] ; vmulps ymm0, ymm0, ymm2
    vmovaps [r14 + CHS_O1], ymm0

    /* Singer 2 (Comp L, oq_ofs = -0.025) -> CHS_S1L = 0.80*O1 + comp_side*cL */
    lea     rdi, [r15 + V_PH3] ; vmovss xmm0, [r14 + CHS_DTCL] ; call dsp_phase_ramp8
    vmovss  xmm1, [r14 + CHS_DTCL] ; vmovss xmm2, [r14 + CHS_IDTCL]
    vmovss  xmm3, [r14 + CHS_EFF] ; vmovss xmm4, [rip + p1_ch_n0025]
    call    dsp_rosen_dyn8_v
    vmovaps [r14 + CHS_OPEN8], ymm1
    vbroadcastss ymm1, [rbp - 48] ; vmulps ymm1, ymm1, [r14 + CHS_O1]
    vmovss xmm2, [rbx + PO_COMP_SIDE] ; vmulss xmm2, xmm2, [r14 + CHS_G + 8] ; vbroadcastss ymm2, xmm2
    vfmadd231ps ymm1, ymm0, ymm2
    vmovaps [r14 + CHS_S1L], ymm1

    /* Singer 3 (Comp R, oq_ofs = +0.025) -> CHS_S1R = 0.80*O1 + comp_side*cR */
    lea     rdi, [r15 + V_PH4] ; vmovss xmm0, [r14 + CHS_DTCR] ; call dsp_phase_ramp8
    vmovss  xmm1, [r14 + CHS_DTCR] ; vmovss xmm2, [r14 + CHS_IDTCR]
    vmovss  xmm3, [r14 + CHS_EFF] ; vmovss xmm4, [rbp + 100]
    call    dsp_rosen_dyn8_v
    vmovaps [r14 + CHS_OPENR], ymm1
    vbroadcastss ymm1, [rbp - 48] ; vmulps ymm1, ymm1, [r14 + CHS_O1]
    vmovss xmm2, [rbx + PO_COMP_SIDE] ; vmulss xmm2, xmm2, [r14 + CHS_G + 12] ; vbroadcastss ymm2, xmm2
    vfmadd231ps ymm1, ymm0, ymm2
    vmovaps [r14 + CHS_S1R], ymm1

    /* Singer 4 (Osc 2, vocal glottal honoring PO_WAVE2, zero sawtooth!) -> ymm0 */
    vmovss  xmm0, [rbx + PO_OSC2_G] ; vxorps xmm1, xmm1, xmm1 ; vucomiss xmm0, xmm1 ; jbe .Lch_o2z
    lea     rdi, [r15 + V_PH2] ; vmovss xmm0, [r14 + CHS_DT2]
    mov     eax, [rbx + PO_WAVE2] ; test eax, eax ; jnz .Lch_o2r
    call    dsp_sin_ramp8 ; jmp .Lch_mix
.Lch_o2r:
    call    dsp_phase_ramp8
    vmovss  xmm1, [r14 + CHS_DT2] ; vmovss xmm2, [r14 + CHS_IDT2]
    vmovss  xmm3, [r14 + CHS_EFF] ; vmovss xmm4, [rbp - 60] /* +0.05 */
    cmp     eax, 1 ; jne .Lch_o2g
    vmulss  xmm3, xmm3, [rbp + 4] ; vmovss xmm4, [rbp - 8] /* 0.6*eff, +0.08 */
.Lch_o2g:
    call    dsp_rosen_dyn8_v ; jmp .Lch_mix
.Lch_o2z:
    vxorps  ymm0, ymm0, ymm0
.Lch_mix:
    /* Mix O1 + O2 -> preL / preR */
    vbroadcastss ymm2, [rbx + PO_OSC1_G]
    vmovss  xmm3, [rbx + PO_OSC2_G] ; vmulss xmm3, xmm3, [r14 + CHS_G + 4] ; vbroadcastss ymm3, xmm3
    vmulps  ymm5, ymm2, [r14 + CHS_S1L] ; vfmadd231ps ymm5, ymm3, ymm0
    vmulps  ymm6, ymm2, [r14 + CHS_S1R] ; vfmadd231ps ymm6, ymm3, ymm0
    mov     r8, [r14 + CHS_PREL] ; mov r9, [r14 + CHS_PRER]
    vmovups [r8 + r13*4], ymm5 ; vmovups [r9 + r13*4], ymm6

    /* Register-faded cathedral Sub: sub_eff = PO_SUB_G * clamp((0.0173 - dt1)*84.0336, 0, 1)^2 */
    vmovss  xmm0, [rip + p1_ch_sub_hi] ; vsubss xmm0, xmm0, [r14 + CHS_DT1]
    vmulss  xmm0, xmm0, [rip + p1_ch_sub_is]
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm0, xmm0, xmm1 ; vminss xmm0, xmm0, [rbp - 128]
    vmulss  xmm0, xmm0, xmm0 ; vmulss xmm11, xmm0, [rbx + PO_SUB_G]
    vucomiss xmm11, [rbp - 104] ; jbe .Lch_nsb
    vmovss  xmm0, [r14 + CHS_DT1] ; vmulss xmm0, xmm0, [rbp - 120]
    lea     rdi, [r15 + V_PH_SUB] ; call dsp_sin_ramp8
    vbroadcastss ymm1, xmm11
    vmovups ymm2, [r8 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovups [r8 + r13*4], ymm2
    vmovups ymm2, [r9 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovups [r9 + r13*4], ymm2
.Lch_nsb:

    /* Glottal-synchronized pre-formant breath aspiration (0.9-3.4 kHz BP * (0.35 + 0.65*open_env)) */
    vmovss  xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, [r14 + CHS_TENV]
    cmp     DWORD PTR [r14 + CHS_FIRST], 0 ; je .Lch_nznf ; vmulss xmm0, xmm0, [rbp - 120]
.Lch_nznf:
    vmovss  xmm1, [rbp - 96] ; vmovss xmm2, [r15 + V_VEL] ; vfmadd231ss xmm1, xmm2, [rbp - 88]
    vfmadd213ss xmm0, xmm1, [rbx + PO_NOISE_G]
    vmovss  xmm1, [rip + p1_130] ; vmovss xmm2, [r14 + CHS_EFF] ; vfnmadd231ss xmm1, xmm2, [rbp - 112]
    vmovss  xmm2, [rbp - 128]  ; vmovss xmm3, [r14 + CHS_WHF] ; vfnmadd231ss xmm2, xmm3, [rip + p1_ch_asp_w]
    vmulss  xmm0, xmm0, xmm1 ; vmulss xmm11, xmm0, xmm2
    vucomiss xmm11, [rbp - 104] ; jbe .Lch_nx
    call    .Lwhite8 ; vmovaps [r14 + CHS_NZTMP], ymm0
    lea     rdi, [r14 + CHS_NZTMP] ; vmovss xmm1, [rip + p1_nz_900] ; vmovss xmm2, [rip + p1_nz_3400]
    call    .Lp1_bp8

    /* Breath follows the left singer's open glottis on the left, the right singer's on the right */
    vbroadcastss ymm4, xmm11 ; vmulps ymm4, ymm4, [r14 + CHS_NZTMP]
    vbroadcastss ymm0, [rbp - 108] ; vbroadcastss ymm1, [rbp - 92] ; vmovaps ymm2, ymm0
    vfmadd231ps ymm0, ymm1, [r14 + CHS_OPEN8] ; vfmadd213ps ymm0, ymm4, [r8 + r13*4] ; vmovups [r8 + r13*4], ymm0
    vfmadd231ps ymm2, ymm1, [r14 + CHS_OPENR] ; vfmadd213ps ymm2, ymm4, [r9 + r13*4] ; vmovups [r9 + r13*4], ymm2
.Lch_nx:
    vmovss  xmm0, [r14 + CHS_TENV] ; vmulss xmm0, xmm0, [r15 + 256 + V384_TRANS_R8] ; vmovss [r14 + CHS_TENV], xmm0
    add     r13d, 8 ; jmp .Lch_sub

.Lch_done:
    mov     rsp, [r14 + CHS_OLDRSP]

.Losc_ret1:
    vzeroupper
    pop     r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    mov     eax, 1 ; ret

.Lp1_ch_build_5f:
    /* Inputs: r8=va_ptr, r9=vb_ptr, xmm10=t, xmm11=fscale, xmm12=f1_floor,
     *         xmm13=eff, xmm14=spread_sc, rdi=out_160B (32-B aligned) */
    vmovss  xmm0, [r8 + 12] ; vmovss xmm1, [r9 + 12] ; vsubss xmm1, xmm1, xmm0
    vfmadd231ss xmm0, xmm1, xmm10 ; vmulss xmm0, xmm0, xmm11
    vmulss  xmm9, xmm0, [rip + p1_078]        /* f1_cap = 0.78 * F2 */

    xor     ecx, ecx
.Lcb5_lp:
    imul    eax, ecx, 12
    vmovss  xmm0, [r8 + rax]     ; vmovss xmm1, [r9 + rax]     ; vsubss xmm1, xmm1, xmm0 ; vfmadd231ss xmm0, xmm1, xmm10
    vmulss  xmm0, xmm0, xmm11
    test    ecx, ecx ; jnz .Lcb5_nf1
    vucomiss xmm12, xmm0 ; jbe .Lcb5_nf1 ; vminss xmm0, xmm12, xmm9
.Lcb5_nf1:
    vmovss  xmm2, [r8 + rax + 4] ; vmovss xmm1, [r9 + rax + 4] ; vsubss xmm1, xmm1, xmm2 ; vfmadd231ss xmm2, xmm1, xmm10
    vmovss  xmm3, [r8 + rax + 8] ; vmovss xmm1, [r9 + rax + 8] ; vsubss xmm1, xmm1, xmm3 ; vfmadd231ss xmm3, xmm1, xmm10
    mov     edx, ecx ; shl edx, 3
    vmovss  [rdi + rdx],      xmm0 ; vmovss [rdi + rdx + 4],   xmm0
    vmovss  [rdi + rdx + 32], xmm2 ; vmovss [rdi + rdx + 36],  xmm2
    vmovss  [rdi + rdx + 96], xmm3 ; vmovss [rdi + rdx + 100], xmm3
    inc     ecx ; cmp ecx, 4 ; jb .Lcb5_lp

    /* 8-wide AVX2 stereo detune + fast_tan + TPT a1/a2/a3 + dyn_g for F1..F4 */
    vmovaps ymm0, [rdi] ; vmovaps ymm1, [rip + v_one]
    vmovaps ymm2, [rip + p1_ch_det14] ; vsubps ymm2, ymm2, ymm1
    vbroadcastss ymm3, xmm14 ; vfmadd213ps ymm2, ymm3, ymm1
    vmulps  ymm0, ymm0, ymm2 ; vbroadcastss ymm3, [rip + p1_044] ; vminps ymm0, ymm0, ymm3
    vmulps  ymm2, ymm0, ymm0
    vbroadcastss ymm3, [rip + p1_ch_tan5] ; vbroadcastss ymm4, [rip + p1_ch_tan3]
    vfmadd213ps ymm3, ymm2, ymm4 ; vfmadd213ps ymm3, ymm2, ymm1 ; vmulps ymm0, ymm0, ymm3 /* g[8] */
    vmovaps ymm2, [rdi + 32] ; vaddps ymm2, ymm2, ymm0 ; vfmadd213ps ymm2, ymm0, ymm1
    vdivps  ymm3, ymm1, ymm2 ; vmulps ymm4, ymm0, ymm3 ; vmulps ymm5, ymm0, ymm4
    vmovaps [rdi], ymm3 ; vmovaps [rdi + 32], ymm4 ; vmovaps [rdi + 64], ymm5
    vbroadcastss ymm6, xmm13 ; vmovaps ymm7, [rip + p1_ch_sf_s14]
    vfmadd213ps ymm7, ymm6, [rip + p1_ch_sf_b14] ; vmulps ymm7, ymm7, [rdi + 96] ; vmovaps [rdi + 96], ymm7

    /* F5 (2-wide XMM packed L/R) */
    vmovss  xmm0, [r8 + 48] ; vmovss xmm1, [r9 + 48] ; vsubss xmm1, xmm1, xmm0 ; vfmadd231ss xmm0, xmm1, xmm10
    vmulss  xmm0, xmm0, xmm11 ; vshufps xmm0, xmm0, xmm0, 0
    vmovaps xmm1, [rip + v_one] ; vmovaps xmm2, [rip + p1_ch_det5] ; vsubps xmm2, xmm2, xmm1
    vbroadcastss xmm3, xmm14 ; vfmadd213ps xmm2, xmm3, xmm1
    vmulps  xmm0, xmm0, xmm2 ; vbroadcastss xmm3, [rip + p1_044] ; vminps xmm0, xmm0, xmm3
    vmulps  xmm2, xmm0, xmm0 ; vbroadcastss xmm3, [rip + p1_ch_tan5] ; vbroadcastss xmm4, [rip + p1_ch_tan3]
    vfmadd213ps xmm3, xmm2, xmm4 ; vfmadd213ps xmm3, xmm2, xmm1 ; vmulps xmm0, xmm0, xmm3
    vmovss  xmm2, [r8 + 52] ; vmovss xmm3, [r9 + 52] ; vsubss xmm3, xmm3, xmm2 ; vfmadd231ss xmm2, xmm3, xmm10
    vbroadcastss xmm2, xmm2 ; vaddps xmm2, xmm2, xmm0 ; vfmadd213ps xmm2, xmm0, xmm1
    vdivps  xmm3, xmm1, xmm2 ; vmulps xmm4, xmm0, xmm3 ; vmulps xmm5, xmm0, xmm4
    vmovlhps xmm3, xmm3, xmm4 ; vmovaps [rdi + 128], xmm3
    vmovss  xmm6, [r8 + 56] ; vmovss xmm7, [r9 + 56] ; vsubss xmm7, xmm7, xmm6 ; vfmadd231ss xmm6, xmm7, xmm10
    vmovss  xmm7, [rip + p1_130] ; vfmadd213ss xmm7, xmm13, [rip + p1_020]
    vmulss  xmm6, xmm6, xmm7 ; vbroadcastss xmm6, xmm6
    vmovlhps xmm5, xmm5, xmm6 ; vmovaps [rdi + 144], xmm5
    ret

dsp_phys1_pre_filter:
    cmp     DWORD PTR [rsi + 0], 3 ; je .Lpf_go /* PO_ENGINE == 3 (Choir) */
    xor     eax, eax ; ret
.Lpf_go:
    push    rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov     rbp, rsp ; and rsp, -32 ; sub rsp, 384
    mov     r12, [rdx + P1C_PREL]
    mov     r13, [rdx + P1C_PRER]
    lea     r15, [rdi + V_BIAS]
    lea     r14, [rdi + 384]                  /* r14 = voice + 384 (VC_* and V384_EQ_ST) */
    mov     rbx, rdx                          /* rbx = ctx */

    /* Vowel pair va, vb from PO_CAT */
    mov     eax, [rsi + 8]                    /* PO_CAT */
    and     eax, 15
    lea     rcx, [rip + p1_cat_vowel_ab]
    movzx   eax, BYTE PTR [rcx + rax]
    mov     edx, eax ; and eax, 15 ; shr edx, 4
    /* From G#5 up sopranos open 'oo' and 'oh' to 'ah': the pitch is past those vowels' formants,
     * whose outputs otherwise cancel and leave near-silent notes from A5 to D6. */
    cmp     BYTE PTR [r15 + V_NOTE], 80 ; jb .Lpf_vow
    mov     ecx, 2 ; cmp eax, ecx ; cmovb eax, ecx ; cmp edx, ecx ; cmovb edx, ecx
    cmp     eax, 5 ; cmove eax, ecx ; cmp edx, 5 ; cmove edx, ecx    /* a hum opens too */
.Lpf_vow:
    imul    eax, eax, 60 ; imul edx, edx, 60
    lea     r8, [rip + choir_vowels_5f] ; lea r9, [r8 + rdx] ; add r8, rax

    /* 0.8 s glide from vowel a to b: t1 = t0 + (0.0025 * frames/96) * (1 - t0) */
    mov     r10d, [rbx + P1C_FRAMES]
    vmovss  xmm0, [rip + v_one]
    vmovss  xmm10, [r14 + VC_VOW_T]           /* t0 */
    vsubss  xmm0, xmm0, xmm10
    vcvtsi2ss xmm1, xmm1, r10d ; vmulss xmm1, xmm1, [rip + p1_inv96] ; vmulss xmm1, xmm1, [rip + p1_ch_vow_a]
    vmovaps xmm15, xmm10 ; vfmadd231ss xmm15, xmm0, xmm1 /* t1 */
    vmovss  [r14 + VC_VOW_T], xmm15

    /* A hum holds one blend for the whole note: chest voice (v6) up to C3, head voice (v5) from A#3 */
    lea     rcx, [rip + choir_vowels_5f + 5*60] ; cmp r8, rcx ; jne .Lpf_nohum
    lea     r9, [r8 + 60]
    movzx   eax, BYTE PTR [r15 + V_NOTE] ; mov ecx, 58 ; sub ecx, eax
    vcvtsi2ss xmm10, xmm10, ecx ; vmulss xmm10, xmm10, [rip + fc_010_f]
    vxorps  xmm1, xmm1, xmm1 ; vmaxss xmm10, xmm10, xmm1 ; vminss xmm10, xmm10, [rip + v_one]
    vmovaps xmm15, xmm10
.Lpf_nohum:
    vmovss  xmm11, [r14 + VC_FSCALE]
    vmovss  xmm12, [r14 + VC_F1_FLR]
    vmovss  xmm13, [rbx + P1C_CH_EFF]
    vmovss  xmm0,  [rbx + P1C_CH_WHF]
    vmovss  xmm14, [rip + v_one] ; vfnmadd231ss xmm14, xmm0, [rip + p1_072] /* spread_sc */

    /* Save dry_g and makeup at [rsp+320..335] before calls */
    vmovss  xmm1, [rip + p1_ch_dry_b] ; vfmadd231ss xmm1, xmm0, [rip + p1_ch_dry_w]
    lea     rcx, [rip + choir_vowels_5f + 5*60] ; cmp r8, rcx ; jne .Lpf_open
    vmulss  xmm1, xmm0, [rip + p1_ch_dry_w]   /* closed lips let no unfiltered source past */
.Lpf_open:
    vmovss  xmm2, [r14 + VC_REG_TRIM]
    /* A held 'oo' swells wherever a partial meets its narrow F1: the table evens the notes out, about 2 dB below an 'ah' */
    lea     rcx, [rip + choir_vowels_5f] ; cmp r8, rcx ; jne .Lpf_nooo ; cmp r9, rcx ; jne .Lpf_nooo
    movzx   eax, BYTE PTR [r15 + V_NOTE] ; sub eax, 45 ; xor ecx, ecx ; test eax, eax ; cmovs eax, ecx
    lea     rcx, [rip + p1_ch_oo_g] ; movzx eax, BYTE PTR [rcx + rax]
    vcvtsi2ss xmm3, xmm3, eax ; vmulss xmm3, xmm3, [rip + p1_ch_oo_u] ; vmulss xmm2, xmm2, xmm3
.Lpf_nooo:
    vmovss  [rsp + 320], xmm1 ; vmovss [rsp + 324], xmm1
    vmovss  [rsp + 328], xmm2 ; vmovss [rsp + 332], xmm2

    /* Build c0 at [rsp+0] (xmm10=t0) and c1 at [rsp+160] (xmm10=t1) */
    vmovss  [rsp + 336], xmm15                /* stash t1 */
    mov     rdi, rsp ; call .Lp1_ch_build_5f
    vmovss  xmm10, [rsp + 336]
    lea     rdi, [rsp + 160] ; call .Lp1_ch_build_5f

    /* Compute 48 kHz per-sample deltas = (c1 - c0) / frames */
    mov     r10d, [rbx + P1C_FRAMES]
    vcvtsi2ss xmm0, xmm0, r10d ; vmovss xmm1, [rip + v_one] ; vdivss xmm0, xmm1, xmm0
    vbroadcastss ymm6, xmm0

    vmovaps ymm12, [rsp + 0]
    vmovaps ymm13, [rsp + 32]
    vmovaps ymm14, [rsp + 64]
    vmovaps ymm15, [rsp + 96]
    vsubps  ymm0, ymm12, [rsp + 160] ; vxorps ymm0, ymm0, [rip + v_sign_mask] ; vmulps ymm0, ymm0, ymm6 ; vmovaps [rsp + 160], ymm0
    vsubps  ymm0, ymm13, [rsp + 192] ; vxorps ymm0, ymm0, [rip + v_sign_mask] ; vmulps ymm0, ymm0, ymm6 ; vmovaps [rsp + 192], ymm0
    vsubps  ymm0, ymm14, [rsp + 224] ; vxorps ymm0, ymm0, [rip + v_sign_mask] ; vmulps ymm0, ymm0, ymm6 ; vmovaps [rsp + 224], ymm0
    vsubps  ymm0, ymm15, [rsp + 256] ; vxorps ymm0, ymm0, [rip + v_sign_mask] ; vmulps ymm0, ymm0, ymm6 ; vmovaps [rsp + 256], ymm0
    vmovaps xmm0, [rsp + 288] ; vsubps xmm0, xmm0, [rsp + 128] ; vmulps xmm0, xmm0, xmm6 ; vmovaps [rsp + 288], xmm0
    vmovaps xmm0, [rsp + 304] ; vsubps xmm0, xmm0, [rsp + 144] ; vmulps xmm0, xmm0, xmm6 ; vmovaps [rsp + 304], xmm0

    /* Load 80 B formant state (V_AUX, VF_EQ_ST, V_BODY) */
    vmovaps ymm8,  [r15 + V_AUX]              /* F1..F4 ic1[8] (32-B aligned) */
    vmovups ymm9,  [r14 + V384_EQ_ST]         /* F1..F4 ic2[8] (16-B aligned -> vmovups!) */
    vmovq   xmm10, QWORD PTR [r15 + V_BODY]   /* F5 ic1[L,R] (upper 64b zeroed!) */
    vmovq   xmm11, QWORD PTR [r15 + V_BODY + 8] /* F5 ic2[L,R] (upper 64b zeroed!) */

    xor     eax, eax ; shl r10d, 2
.Lpf5_lp:
    cmp     eax, r10d ; jae .Lpf5_dn
    vmovss    xmm0, [r12 + rax]
    vinsertps xmm0, xmm0, [r13 + rax], 0x10
    vmovlhps  xmm0, xmm0, xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1

    /* 8-wide AVX2 F1..F4 TPT-SVF */
    vsubps      ymm3, ymm0, ymm9
    vmulps      ymm1, ymm8, ymm12 ; vfmadd231ps ymm1, ymm3, ymm13
    vmovaps     ymm2, ymm9 ; vfmadd231ps ymm2, ymm8, ymm13 ; vfmadd231ps ymm2, ymm3, ymm14
    vaddps      ymm4, ymm1, ymm1 ; vsubps ymm8, ymm4, ymm8
    vaddps      ymm4, ymm2, ymm2 ; vsubps ymm9, ymm4, ymm9

    /* Alternating sum (+F1 - F2 + F3 - F4) -> [accL, accR] */
    vmulps      ymm5, ymm1, ymm15
    vextractf128 xmm6, ymm5, 1 ; vaddps xmm5, xmm5, xmm6
    vmovhlps    xmm6, xmm5, xmm5 ; vaddps xmm7, xmm5, xmm6

    /* 2-wide F5 TPT-SVF (vmovq zeroes upper 64b -> zero dead-lane microcode stalls!) */
    vmovq       xmm4, QWORD PTR [rsp + 128]
    vmovq       xmm5, QWORD PTR [rsp + 136]
    vmovq       xmm6, QWORD PTR [rsp + 144]
    vsubps      xmm3, xmm0, xmm11
    vmulps      xmm1, xmm10, xmm4 ; vfmadd231ps xmm1, xmm3, xmm5
    vmovaps     xmm2, xmm11 ; vfmadd231ps xmm2, xmm10, xmm5 ; vfmadd231ps xmm2, xmm3, xmm6
    vaddps      xmm3, xmm1, xmm1 ; vsubps xmm10, xmm3, xmm10
    vaddps      xmm3, xmm2, xmm2 ; vsubps xmm11, xmm3, xmm11
    vmovq       xmm2, QWORD PTR [rsp + 152] ; vfmadd231ps xmm7, xmm1, xmm2
    vmovq       xmm3, QWORD PTR [rsp + 320] ; vfmadd231ps xmm7, xmm0, xmm3
    vmovq       xmm3, QWORD PTR [rsp + 328] ; vmulps xmm7, xmm7, xmm3
    vmovss      [r12 + rax], xmm7 ; vextractps [r13 + rax], xmm7, 1

    /* 48 kHz per-sample coefficient ramp */
    vaddps      ymm12, ymm12, [rsp + 160]
    vaddps      ymm13, ymm13, [rsp + 192]
    vaddps      ymm14, ymm14, [rsp + 224]
    vaddps      ymm15, ymm15, [rsp + 256]
    vmovaps     xmm4, [rsp + 128] ; vaddps xmm4, xmm4, [rsp + 288] ; vmovaps [rsp + 128], xmm4
    vmovaps     xmm6, [rsp + 144] ; vaddps xmm6, xmm6, [rsp + 304] ; vmovaps [rsp + 144], xmm6

    add     eax, 4 ; jmp .Lpf5_lp
.Lpf5_dn:
    vmovaps [r15 + V_AUX], ymm8
    vmovups [r14 + V384_EQ_ST], ymm9
    vmovq   QWORD PTR [r15 + V_BODY], xmm10
    vmovq   QWORD PTR [r15 + V_BODY + 8], xmm11
    vzeroupper
    mov     rsp, rbp ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    mov     eax, 1 ; ret


dsp_phys1_post_body:
    mov eax, [rsi + 4]
    /* A body far smaller than the wavelength barely radiates: 12 dB/oct below ~150 Hz (T0, T1, T5),
     * with makeup gain toward the bass so low notes stay as loud. */
    cmp eax, 7 ; jae .Lpb_core ; cmp eax, 6 ; je .Lpb_core
    movzx r10d, BYTE PTR [rdi + V_BIAS + V_NOTE] ; mov r11d, 60 ; sub r11d, r10d
    mov r10d, 0 ; cmovs r11d, r10d ; vcvtsi2ss xmm4, xmm4, r11d
    vmovss xmm3, [rip + p1_rad_kt] ; cmp eax, 1 ; jne .Lpb_kt ; vmovss xmm8, [rip + v_one] ; cmp DWORD PTR [rsi + PO_BIAS + PO_SUSTAIN], 0 ; je .Lpb_kt
    movzx r9d, BYTE PTR [rdi + V_BIAS + V_NOTE] ; sub r9d, 36 ; mov r11d, r9d ; neg r11d ; cmovns r9d, r11d
    mov r11d, 8 ; sub r11d, r9d ; cmovs r11d, r10d ; mov r9d, r11d ; vcvtsi2ss xmm6, xmm6, r11d ; vmulss xmm6, xmm6, [rip + p1_rad_kts]   /* most at C2, none 8 semitones away */
    vfmadd213ss xmm3, xmm4, xmm6 ; vaddss xmm3, xmm3, [rip + v_one]
    vmovss xmm5, [rip + p1_rad_mk] ; vfmadd213ss xmm4, xmm5, [rip + v_one]
    vfmadd132ss xmm6, xmm8, [rip + p1_rad_mks] ; vmulss xmm4, xmm4, xmm6 ; jmp .Lpb_kt2      /* as loud as its neighbours */
.Lpb_kt:
    vfmadd213ss xmm3, xmm4, [rip + v_one]
    vmovss xmm5, [rip + p1_rad_mk] ; vfmadd213ss xmm4, xmm5, [rip + v_one]
.Lpb_kt2:
    vbroadcastss xmm4, xmm4
    vmulss xmm5, xmm3, [rip + p1_rad_g] ; vbroadcastss xmm5, xmm5
    vmovq xmm2, QWORD PTR [rdi + VE4X_HP] ; vmovq xmm3, QWORD PTR [rdi + VE4X_HP + 8]
    vxorps xmm9, xmm9, xmm9 ; vxorps xmm10, xmm10, xmm10 ; vbroadcastss xmm11, [rip + p1_020]
    vbroadcastss xmm8, [rip + v_one]         /* bowed body: 2-pole low-pass, darker for larger instruments */
    cmp eax, 1 ; jne .Lpb_nlp
    movzx r10d, BYTE PTR [rdi + V_BIAS + V_NOTE] ; sub r10d, 36 ; vcvtsi2ss xmm6, xmm6, r10d
    vmovss xmm7, [rip + p1_str_lpk] ; vfmadd213ss xmm6, xmm7, [rip + p1_str_lpb]
    cmp DWORD PTR [rsi + PO_BIAS + PO_SUSTAIN], 0 ; je .Lpb_nhi
    mov r11d, 49 ; cmp r10d, r11d ; cmovg r10d, r11d ; sub r10d, 41 ; jle .Lpb_nhi   /* bowed above F5: recorded violins get darker again */
    vcvtsi2ss xmm7, xmm7, r10d ; vfnmadd231ss xmm6, xmm7, [rip + p1_str_lph]
    vfmadd132ss xmm7, xmm8, [rip + p1_str_lph] ; vbroadcastss xmm7, xmm7 ; vmulps xmm4, xmm4, xmm7      /* as loud as before */
.Lpb_nhi:
    vmaxss xmm6, xmm6, [rip + p1_020] ; vminss xmm6, xmm6, xmm8
    cmp DWORD PTR [rsi + PO_BIAS + PO_SUSTAIN], 0 ; je .Lpb_pz
    vcvtsi2ss xmm7, xmm7, r9d ; vfnmadd231ss xmm6, xmm7, [rip + p1_str_lpc]
    movzx r11d, BYTE PTR [rdi + V_BIAS + V_NOTE] ; sub r11d, 52 ; mov r9d, r11d ; neg r9d ; cmovs r9d, r11d ; vcvtsi2ss xmm12, xmm12, r9d
    vmulss xmm12, xmm12, [rip + p1_str_lps + 4] ; vaddss xmm12, xmm12, [rip + p1_str_lps] ; vmaxss xmm12, xmm12, [rip + p1_str_lps + 8] ; vminss xmm12, xmm12, [rip + p1_str_lps + 12]
    vsubss xmm7, xmm8, [rdi + V_BIAS + V_VEL] ; vfmadd132ss xmm7, xmm8, xmm12 ; vmulss xmm6, xmm6, xmm7 ; vminss xmm6, xmm6, xmm8      /* soft notes keep their treble */
    vbroadcastss xmm8, xmm6 ; jmp .Lpb_nlp
.Lpb_pz:                                       /* pizzicato: soft fingertip, two poles just above the fundamental, whose loss is made up */
    vmovss xmm6, [rdi + V_BIAS + V_INC1] ; vmulss xmm6, xmm6, [rip + p1_pz_lp] ; vmaxss xmm6, xmm6, [rip + p1_pz_lpm]
    vminss xmm6, xmm6, xmm8
    /* The finger lets the string go with a snap: treble past the fingertip, gone within a tenth of a second; none above G5 */
    vcvtsi2ss xmm9, xmm9, DWORD PTR [rdi + V_BIAS + V_AGE] ; vmulss xmm9, xmm9, [rip + p1_pz_snt] ; vfmadd213ss xmm9, xmm9, xmm8
    mov r11d, 43 ; sub r11d, r10d ; vcvtsi2ss xmm10, xmm10, r11d ; vmulss xmm10, xmm10, [rip + p1_inv18]
    vxorps xmm11, xmm11, xmm11 ; vmaxss xmm10, xmm10, xmm11 ; vmaxss xmm11, xmm10, xmm8 ; vmulss xmm10, xmm10, xmm11 ; vminss xmm10, xmm10, [rip + fe_3] ; vmulss xmm10, xmm10, [rip + p1_pz_sn] ; vdivss xmm9, xmm10, xmm9
    vmovss xmm11, [rip + fc_1_8] ; vsubss xmm11, xmm11, [rdi + V_BIAS + V_VEL] ; vmulss xmm9, xmm9, xmm11 ; vbroadcastss xmm9, xmm9      /* a soft pluck snaps too */
    vmovq xmm10, QWORD PTR [rdi + VE4X_WD] ; vbroadcastss xmm11, [rip + p1_020]             /* its state sits in the wood modes, which a pluck does not use */
    vbroadcastss xmm8, xmm6 ; vbroadcastss xmm6, [rip + p1_pz_g] ; vmulps xmm4, xmm4, xmm6
.Lpb_nlp:
    cmp eax, 5 ; jne .Lpb_nmute                /* brass: corner and gain set per note */
    vmovss xmm4, [rdi + VE4X_BR] ; vmulss xmm4, xmm4, [rdi + VE4X_BR + 8] ; vbroadcastss xmm4, xmm4 ; vbroadcastss xmm5, [rdi + VE4X_BR + 4]
    cmp DWORD PTR [rsi + 16], 7 ; jne .Lpb_nmute   /* PO_WAVE2 == 7: muted brass */
    vaddps xmm4, xmm4, xmm4 ; vbroadcastss xmm8, [rip + p1_br_mute_l]
.Lpb_nmute:
    vmovq xmm6, QWORD PTR [rdi + VE4X_LP] ; vmovq xmm7, QWORD PTR [rdi + VE4X_LP + 8]
    xor r10d, r10d
.Lpb_rad:
    vmovss xmm1, [rdx + r10*4] ; vinsertps xmm1, xmm1, [rcx + r10*4], 0x10
    vsubps xmm1, xmm1, xmm2 ; vfmadd231ps xmm2, xmm1, xmm5
    vsubps xmm1, xmm1, xmm3 ; vfmadd231ps xmm3, xmm1, xmm5
    vmulps xmm1, xmm1, xmm4 ; vsubps xmm12, xmm1, xmm10 ; vfmadd231ps xmm10, xmm12, xmm11
    vsubps xmm1, xmm1, xmm6 ; vfmadd231ps xmm6, xmm1, xmm8 ; vsubps xmm1, xmm6, xmm7 ; vfmadd231ps xmm7, xmm1, xmm8
    vfmadd213ps xmm12, xmm9, xmm7
    vmovss [rdx + r10*4], xmm12 ; vextractps [rcx + r10*4], xmm12, 1
    inc r10d ; cmp r10d, r8d ; jb .Lpb_rad
    vmovq QWORD PTR [rdi + VE4X_HP], xmm2 ; vmovq QWORD PTR [rdi + VE4X_HP + 8], xmm3
    vmovq QWORD PTR [rdi + VE4X_LP], xmm6 ; vmovq QWORD PTR [rdi + VE4X_LP + 8], xmm7
    cmp eax, 1 ; jne .Lpb_core ; cmp DWORD PTR [rsi + PO_BIAS + PO_SUSTAIN], 0 ; jne .Lpb_core ; vmovq QWORD PTR [rdi + VE4X_WD], xmm10
.Lpb_core:
    test eax, eax ; jz .Lpb_e4
    cmp eax, 7 ; je .Lpb_e4
    cmp eax, 1 ; je .Lpb_str
    cmp eax, 5 ; je .Lpb_br
    ret

.Lpb_e4:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov r12, rdi ; mov r13, rdx ; mov r14, rcx ; mov r15d, r8d
    lea rbx, [rip + p1_tex0_body_eq]
    test eax, eax ; jz .Lpbe4_go
    lea rbx, [rip + p1_tex7_body_eq]
.Lpbe4_go:
    lea rdi, [r12 + 336] ; mov rsi, rbx ; mov edx, 2
    mov rcx, r13 ; mov r8, r14 ; mov r9d, r15d ; call .Lbody_eq_bands
    lea rdi, [r12 + 160] ; lea rsi, [rbx + 32] ; mov edx, 1
    mov rcx, r13 ; mov r8, r14 ; mov r9d, r15d ; call .Lbody_eq_bands
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

.Lpb_str:
    test    r8d, r8d ; jle .Lpb_ret1
    /* Wood modes, left and right side by side: x += sum(m1 * bandpass) */
    cmp     DWORD PTR [rsi + PO_BIAS + PO_SUSTAIN], 0 ; je .Lpbs_wk   /* a fingertip hardly drives the wood modes */
    lea     r9, [rdi + VE4X_WD] ; xor eax, eax
    vmovaps ymm12, [r9] ; vmovaps ymm13, [r9 + 32] ; vmovaps ymm14, [r9 + 64] ; vmovaps ymm15, [r9 + 96]
    vmovaps ymm8, [r9 + 128] ; vmovaps ymm9, [r9 + 160] ; vmovaps ymm10, [r9 + 192] ; vmovaps ymm11, [r9 + 224]
.Lpbs_wl:
    vbroadcastss ymm1, DWORD PTR [rdx + rax*4] ; vbroadcastss ymm2, DWORD PTR [rcx + rax*4]
    vsubps  ymm3, ymm1, ymm9 ; vsubps ymm4, ymm2, ymm11
    vmulps  ymm5, ymm8, ymm12 ; vfmadd231ps ymm5, ymm3, ymm13
    vmulps  ymm6, ymm10, ymm12 ; vfmadd231ps ymm6, ymm4, ymm13
    vmulps  ymm3, ymm3, ymm14 ; vfmadd231ps ymm3, ymm8, ymm13          /* v2 - ic2 */
    vmulps  ymm4, ymm4, ymm14 ; vfmadd231ps ymm4, ymm10, ymm13
    vaddps  ymm7, ymm5, ymm5 ; vsubps ymm8, ymm7, ymm8
    vaddps  ymm7, ymm6, ymm6 ; vsubps ymm10, ymm7, ymm10
    vaddps  ymm3, ymm3, ymm3 ; vaddps ymm9, ymm9, ymm3
    vaddps  ymm4, ymm4, ymm4 ; vaddps ymm11, ymm11, ymm4
    vmulps  ymm5, ymm5, ymm15 ; vmulps ymm6, ymm6, ymm15
    vhaddps ymm5, ymm5, ymm6 ; vextractf128 xmm6, ymm5, 1 ; vaddps xmm5, xmm5, xmm6 ; vhaddps xmm5, xmm5, xmm5
    vaddss  xmm1, xmm1, xmm5 ; vmovss [rdx + rax*4], xmm1
    vmovshdup xmm5, xmm5 ; vaddss xmm2, xmm2, xmm5 ; vmovss [rcx + rax*4], xmm2
    inc     eax ; cmp eax, r8d ; jb .Lpbs_wl
    vmovaps [r9 + 128], ymm8 ; vmovaps [r9 + 160], ymm9 ; vmovaps [r9 + 192], ymm10 ; vmovaps [r9 + 224], ymm11
.Lpbs_wk:
    vmovaps ymm8,  [rdi + 128]                /* V_AUX: ic1[8] (32-B aligned) */
    vmovups ymm9,  [rdi + 336]                /* VF_EQ_ST: ic2[8] (16-B aligned -> vmovups!) */
    vbroadcastss ymm10, [rip + p1_str_g_dry]
    vbroadcastf128 ymm12, XMMWORD PTR [rdi + 384 + VS_BODY_A1]
    vbroadcastf128 ymm13, XMMWORD PTR [rdi + 384 + VS_BODY_A2]
    vbroadcastf128 ymm14, XMMWORD PTR [rdi + 384 + VS_BODY_A3]
    /* Apply dynamic Bridge Hill coupling xmm0 to lane 3 of m1 */
    vmovaps xmm1, [rdi + 384 + VS_BODY_M1]
    vmovss  xmm2, [rdi + 384 + VS_BODY_M1 + 12]
    vmulss  xmm2, xmm2, xmm0
    vinsertps xmm1, xmm1, xmm2, 0x30
    vinsertf128 ymm15, ymm1, xmm1, 1

    xor     eax, eax ; shl r8d, 2
.Lpbs_lp:
    cmp     eax, r8d ; jae .Lpbs_dn
    vbroadcastss xmm1, DWORD PTR [rdx + rax]
    vbroadcastss xmm2, DWORD PTR [rcx + rax]
    vinsertf128 ymm0, ymm1, xmm2, 1

    vsubps      ymm3, ymm0, ymm9
    vmulps      ymm5, ymm8, ymm12 ; vfmadd231ps ymm5, ymm3, ymm13
    vmovaps     ymm6, ymm9 ; vfmadd231ps ymm6, ymm8, ymm13 ; vfmadd231ps ymm6, ymm3, ymm14
    vaddps      ymm7, ymm5, ymm5 ; vsubps ymm8, ymm7, ymm8
    vaddps      ymm7, ymm6, ymm6 ; vsubps ymm9, ymm7, ymm9

    vmulps      ymm5, ymm5, ymm15
    vhaddps     ymm5, ymm5, ymm5 ; vhaddps ymm5, ymm5, ymm5
    vfmadd231ps ymm5, ymm0, ymm10
    vmovss      DWORD PTR [rdx + rax], xmm5
    vextractf128 xmm6, ymm5, 1
    vmovss      DWORD PTR [rcx + rax], xmm6
    add     eax, 4 ; jmp .Lpbs_lp
.Lpbs_dn:
    vmovaps [rdi + 128], ymm8
    vmovups [rdi + 336], ymm9
    jmp     .Lpb_ret1



.Lpb_br:
    push rbx ; push r12 ; push r13 ; push r14
    mov r12, rdi ; mov r13, rdx ; mov r14, rcx ; mov ebx, r8d
    lea rdi, [r12 + 336] ; lea rsi, [r12 + 128] ; mov edx, 2
    mov rcx, r13 ; mov r8, r14 ; mov r9d, ebx ; call .Lbody_eq_bands
    vmovq xmm8, QWORD PTR [r12 + 160]
    vbroadcastss xmm9, [r12 + 168]
    vbroadcastss xmm10, [rip + p1_br_eq_trim]
    xor eax, eax ; lea ecx, [rbx*4]
.Lpbbr_lp:
    cmp eax, ecx ; jae .Lpbbr_dn
    vmovss xmm0, [r13 + rax] ; vinsertps xmm0, xmm0, [r14 + rax], 0x10
    vsubps xmm1, xmm0, xmm8 ; vmulps xmm1, xmm1, xmm9
    vaddps xmm0, xmm8, xmm1 ; vaddps xmm8, xmm0, xmm1
    vmulps xmm0, xmm0, xmm10
    vmovss [r13 + rax], xmm0 ; vextractps [r14 + rax], xmm0, 1
    add eax, 4 ; jmp .Lpbbr_lp
.Lpbbr_dn:
    vmovq QWORD PTR [r12 + 160], xmm8
    pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

.Lpb_ret1:
    vzeroupper ; ret

/* ================================================================== */
/* PART 4: Physical Synthesis Models (phys2: T2,3,4,8..15 + W1==5)    */
/* ================================================================== */
.Lp2_rng_u01:
    call .Lnext_rng
    vaddss xmm0, xmm0, [rbp - 128] ; vmulss xmm0, xmm0, [rbp - 120] ; ret

/* .Lp2_bm_carson(xmm0=dt1, xmm1=r_fm) -> xmm0=idx_max (<-80 dBc Bessel cap); clobbers xmm2 */
.Lp2_bm_carson:
    vmovss xmm2, [rbp + 60] ; vdivss xmm2, xmm2, xmm0 ; vsubss xmm2, xmm2, [rbp - 128]
    vdivss xmm2, xmm2, xmm1 ; vsubss xmm2, xmm2, [rip + p2_fc_235]
    vmulss xmm2, xmm2, [rip + p2_fc_05730] ; vmaxss xmm0, xmm2, [rbp - 124] ; ret

/* .Lp2_drn_weights6(xmm0=m1, xmm1=m2) -> ymm0 = 6 C-inf weights [w0..w5,0,0]; clobbers ymm0..ymm5 */
.Lp2_drn_weights6:
    vbroadcastss ymm4, xmm0 ; vbroadcastss ymm5, xmm1
    vmulps ymm0, ymm4, [rip + p2_tbl_drn_c1]
    vfmadd231ps ymm0, ymm5, [rip + p2_tbl_drn_c2]
    vaddps ymm0, ymm0, [rip + p2_tbl_drn_moff]
    call dsp_sin8
    vmovaps ymm1, [rip + v_half] ; vfmadd213ps ymm0, ymm1, ymm1
    vmulps ymm0, ymm0, ymm0
    vbroadcastss ymm1, [rbp + 120] ; vbroadcastss ymm2, [rbp - 80]
    vfmadd213ps ymm0, ymm1, ymm2
    vmulps ymm0, ymm0, [rip + p2_tbl_drn_g] ; ret

dsp_phys2_apply_params:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 8
    lea rbp, [rip + dsp_c64 + 128]
    mov r12, rdi                       /* preset */
    lea rbx, [rsi + PO_BIAS]           /* p_base + 128 */
    mov r14, rdx                       /* p_ss_ratios */
    mov r13d, [rbx + PO_TEXTURE]
    mov r15d, [rbx + PO_ENGINE]

    /* 1) Always populate p_ss_ratios[0..7] from JP-8000 p2_tbl_ss_det!
     *    tex 14 (Drone) scales detune by 0.38; tex 10 (Supersaw) by 0.62 for concert center anchor. */
    vmovss xmm6, [rbx + PO_DET]
    cmp r13d, 14 ; jne .Lp2ap_ss10
    vmulss xmm6, xmm6, [rip + p2_fc_38] ; jmp .Lp2ap_ssd
.Lp2ap_ss10:
    cmp r13d, 10 ; jne .Lp2ap_ssd
    vmulss xmm6, xmm6, [rip + fe_062]
.Lp2ap_ssd:
    xor ecx, ecx ; lea r8, [rip + p2_tbl_ss_det]
.Lp2ap_ssl:
    vmovss xmm0, [r8 + rcx*4] ; vmulss xmm0, xmm0, xmm6
    call dsp_exp2
    vmovss [r14 + rcx*4], xmm0
    inc ecx ; cmp ecx, 8 ; jb .Lp2ap_ssl

    /* 2) Check if tex is owned by phys2: mask bits {2,3,4,8,9,10,11,12,13,14,15} = 0xFF1C */
    mov eax, 0xFF1C ; bt eax, r13d ; jnc .Lp2ap_not_ours

    /* Clear legacy PO_OV_CNT/PO_OV_FLAGS (overridden below for tex 4, 12, 13) */
    mov QWORD PTR [rbx + PO_OV_CNT], 0

    /* Pitch-centered detune for ALL 11 textures (incl. E0 Flute tex 8 & E7 tex 11/15!):
     * PO_OSC1_RAT = 1.0; PO_OSC2_RAT = 1.0 for Supersaw, 2^(0.03*det) Drone, 2^(0.10*det) else */
    mov eax, [rbp - 128] ; mov [rbx + PO_OSC1_RAT], eax
    cmp r13d, 10 ; jne .Lp2ap_o2c
    mov [rbx + PO_OSC2_RAT], eax ; jmp .Lp2ap_o2dn
.Lp2ap_o2c:
    vmovss xmm0, [rbx + PO_DET]
    vmovss xmm1, [rbp - 56]
    cmp r13d, 14 ; jne .Lp2ap_o2r
    vmovss xmm1, [rbp + 72]
.Lp2ap_o2r:
    vmulss xmm0, xmm0, xmm1 ; call dsp_exp2 ; vmovss [rbx + PO_OSC2_RAT], xmm0
.Lp2ap_o2dn:

    /* Dispatch texture-specific parameter derivation */
    cmp r15d, 2 ; je .Lp2ap_e2
    cmp r13d, 8 ; je .Lp2ap_t8
    cmp r13d, 9 ; je .Lp2ap_t9
    cmp r13d, 4 ; je .Lp2ap_t4
    cmp r13d, 13 ; je .Lp2ap_t13
    cmp r13d, 12 ; je .Lp2ap_t12
    cmp r13d, 15 ; je .Lp2ap_t15
    jmp .Lp2ap_ours_ok                   /* tex 10, 11, 14 done! */

.Lp2ap_e2: /* Tex 2 (Glass Bells) & Tex 3 (Orchestral FM Bells) */
    mov eax, r13d ; sub eax, 2 ; and eax, 1  /* tex_idx in {0, 1} */
    mov ecx, [rbx + PO_WAVE2] ; and ecx, 3
    lea edx, [rcx + rax*4] ; mov [rbx + PO_FM_PROF], edx
    movzx ecx, BYTE PTR [r12 + PR_MIX] ; vcvtsi2ss xmm0, xmm0, ecx ; vmulss xmm0, xmm0, [rbp + 52]
    lea rcx, [rip + p2_bell_fm_b] ; vmovss xmm1, [rcx + rax*4]
    lea rcx, [rip + p2_bell_fm_s] ; vfmadd231ss xmm1, xmm0, [rcx + rax*4]
    cmp edx, 6 ; jne .Lp2ap_fmi ; vmulss xmm1, xmm1, [rbp - 120]   /* celesta: FM only fills in the bar's click */
.Lp2ap_fmi:
    vmovss [rbx + PO_FM_IDX], xmm1
    lea rcx, [rip + p2_bell_fm_rat] ; mov ecx, [rcx + rdx*4] ; mov [rbx + PO_OSC2_RAT], ecx
    mov ecx, [rbp - 88] ; mov [rbx + PO_TRANS_G], ecx /* 0.70 resonant mallet gain! */
    test eax, eax ; jnz .Lp2ap_ours_ok
    vmovss xmm1, [rbx + PO_SUB_G] ; vmulss xmm1, xmm1, [rbp - 96] ; vmovss [rbx + PO_SUB_G], xmm1
    jmp .Lp2ap_ours_ok

.Lp2ap_t8: /* Tex 8 (Flute): 50 ms breath chiff tau */
    mov DWORD PTR [rbx + PO_TRANS_R8], 0x3F7F25E9
    jmp .Lp2ap_ours_ok

.Lp2ap_t9: /* Tex 9 (Cathedral Pipe Organ): registration & upper-stop mix pull */
    movzx eax, BYTE PTR [r12 + PR_CUTOFF] ; movzx ecx, BYTE PTR [r12 + PR_DRIVE] ; add eax, ecx
    vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + p2_fc_h255] ; vmovss [rbx + PO_ORG_REG], xmm0
    movzx eax, BYTE PTR [r12 + PR_MIX] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + 52]
    vmovss [rbx + PO_ORG_MIX], xmm0
    jmp .Lp2ap_ours_ok

.Lp2ap_t4: /* Tex 4 (Sub Pulse): mono lock + H2/H3/H4 transformer warmth */
    mov DWORD PTR [rbx + PO_PAN_WIDTH], 0
    vmovups xmm0, [rip + p2_fc_sub_ov_r] ; vmovups [rbx + PO_OV_RAT], xmm0
    vmovups xmm0, [rip + p2_fc_sub_ov_g] ; vmovups [rbx + PO_OV_G], xmm0
    mov DWORD PTR [rbx + PO_OV_CNT], 3 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 8
    jmp .Lp2ap_ours_ok

.Lp2ap_t13: /* Tex 13 (Warm Bass): mono lock + Neve/Moog H2/H3/H4 warmth */
    mov DWORD PTR [rbx + PO_PAN_WIDTH], 0
    vmovups xmm0, [rip + p2_fc_sub_ov_r] ; vmovups [rbx + PO_OV_RAT], xmm0
    vmovups xmm0, [rip + p2_fc_wb_ov_g]  ; vmovups [rbx + PO_OV_G], xmm0
    mov DWORD PTR [rbx + PO_OV_CNT], 3 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 8
    jmp .Lp2ap_ours_ok

.Lp2ap_t12: /* Tex 12 (Arp Pulse): muted-pluck H2 ping */
    mov eax, [rbp + 64]  ; mov [rbx + PO_OV_RAT], eax
    mov eax, [rbp - 20] ; mov [rbx + PO_OV_G], eax
    mov DWORD PTR [rbx + PO_OV_CNT], 1 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 16
    jmp .Lp2ap_ours_ok

.Lp2ap_t15: /* Tex 15 (Hybrid Hit): 35ms anvil/crack master tau (crack uses tenv^2 = 17.5ms) */
    mov DWORD PTR [rbx + PO_TRANS_R8], 0x3F7EC8AA

.Lp2ap_ours_ok:
    mov eax, 1 ; jmp .Lp2ap_ret
.Lp2ap_not_ours:
    xor eax, eax
.Lp2ap_ret:
    vzeroupper ; add rsp, 8 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

dsp_phys2_note_on:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 8
    lea rbp, [rip + dsp_c64 + 128]
    lea r15, [rdi + V_BIAS]            /* voice + 128 */
    lea r14, [rdi + P2_VF_BIAS]        /* voice + 384 (disp8 to 256..511!) */
    lea rbx, [rsi + PO_BIAS]           /* p_base + 128 */
    vmovaps xmm8, xmm0                 /* inv_kt */

    /* Ensure non-zero V_RNG if caller called standalone without seeding */
    mov eax, [r15 + V_RNG] ; test eax, eax ; jnz .Lp2no_rng_ok
    mov DWORD PTR [r15 + V_RNG], 0x13579BDF
.Lp2no_rng_ok:

    mov r13d, [rbx + PO_TEXTURE]
    mov eax, 0xFF1C ; bt eax, r13d ; jnc .Lp2no_ret
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Lp2no_nss
    mov DWORD PTR [r14 + VX_SS_DRF], 0
    mov DWORD PTR [r14 + VX_SS_DRF + 28], 0
    mov DWORD PTR [r14 + VX_SS_HP], 0
    mov r12d, 1
.Lp2no_ssl:
    call .Lp2_rng_u01
    vmovss [r14 + VX_SS_DRF + r12*4], xmm0
    inc r12d ; cmp r12d, 7 ; jb .Lp2no_ssl
    cmp r13d, 10 ; jne .Lp2no_nss
    /* Quadrature lock V_PH2 = frac(V_AUX[0] + 0.25) so PO_OSC2_RAT=1.0 never cancels center strand! */
    vmovss xmm0, [r15 + V_AUX] ; vaddss xmm0, xmm0, [rbp - 116]
    vroundss xmm1, xmm0, xmm0, 9 ; vsubss xmm0, xmm0, xmm1 ; vmovss [r15 + V_PH2], xmm0
.Lp2no_nss:

    /* B) Dispatch on PO_TEXTURE */
    mov r13d, [rbx + PO_TEXTURE]
    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; je .Lp2no_e2
    cmp r13d, 4  ; je .Lp2no_e5
    cmp r13d, 13 ; je .Lp2no_e5
    cmp r13d, 8  ; je .Lp2no_t8
    cmp r13d, 9  ; je .Lp2no_t9
    cmp r13d, 14 ; je .Lp2no_t14
    cmp r13d, 12 ; je .Lp2no_t12
    cmp r13d, 11 ; je .Lp2no_t11
    cmp r13d, 15 ; je .Lp2no_t15
    jmp .Lp2no_ret                       /* tex 10 done above; tex 0,1,5,6,7 untouched */

/* --- Tex 2, 3 (Engine 2: Glass Bells / Orchestral FM Bells) --- */
.Lp2no_e2:
    xor eax, eax
    mov QWORD PTR [r15 + V_PH1], rax
    mov QWORD PTR [r15 + V_PH_SUB], rax
    mov DWORD PTR [r15 + V_PH4], eax
    mov QWORD PTR [r15 + V_BM_PH], rax
    mov QWORD PTR [r15 + V_BM_PH + 8], rax
    mov DWORD PTR [r15 + V_BM_PH + 16], eax
    mov QWORD PTR [r15 + V_NZ_S], rax
    vmovss xmm1, [rbp - 128]
    vmovss [r15 + V_BM_ELO], xmm1
    vmovss [r15 + V_BM_EMD], xmm1
    vmovss [r15 + V_BM_EHI], xmm1

    mov r8d, r13d ; sub r8d, 2 ; and r8d, 1 /* tex_idx */
    vmovss xmm7, [rbx + PO_FENV_TAU]
    cmp DWORD PTR [rip + dsp_reed], 7 ; jne .Lp2no_bmr ; vmulss xmm7, xmm7, [rip + p2_mar_tau]   /* a wooden bar stops almost at once */
.Lp2no_bmr:
    lea rcx, [rip + p2_bell_tau_lo] ; vmulss xmm2, xmm7, [rcx + r8*4]
    vmovss xmm0, [rbp - 16] ; vmulss xmm0, xmm0, xmm8 ; vdivss xmm0, xmm0, xmm2
    call .Lexp_neg ; vmovss [r15 + V_BM_R8_LO], xmm0

    lea rcx, [rip + p2_bell_tau_md] ; vmulss xmm2, xmm7, [rcx + r8*4]
    test r8d, r8d ; jz .Lp2no_bmd               /* metal: upper modes die much faster in small bells */
    vmaxss xmm0, xmm8, [rbp - 128] ; vdivss xmm2, xmm2, xmm0
.Lp2no_bmd:
    vmovss xmm0, [rbp - 16] ; vmulss xmm0, xmm0, xmm8 ; vdivss xmm0, xmm0, xmm2
    call .Lexp_neg ; vmovss [r15 + V_BM_R8_MD], xmm0

    vmovss xmm2, [rbp - 120] ; vfmadd231ss xmm2, xmm8, xmm2
    lea rcx, [rip + p2_bell_tau_hi] ; vmovss xmm3, [rcx + r8*4]
    vmovss xmm0, [rbp - 16] ; vmulss xmm0, xmm0, xmm2 ; vdivss xmm0, xmm0, xmm3
    call .Lexp_neg ; vmovss [r15 + V_BM_R8_HI], xmm0

    /* Initial Carson-capped FM index V_BM_IDXP */
    vmovss xmm0, [r15 + V_INC1] ; vmovss xmm1, [rbx + PO_OSC2_RAT] ; call .Lp2_bm_carson
    vmovss xmm2, [r15 + V_VEL] ; vmulss xmm3, xmm2, xmm2 ; vmulss xmm4, xmm3, xmm2
    vmovss xmm5, [rbp - 112] ; vfmadd231ss xmm5, xmm3, [rbp - 100]
    vmovss xmm6, [rbp - 96] ; vfmadd231ss xmm6, xmm4, [rbp - 88]
    vmovss xmm1, [rbp - 128]  ; vfmadd231ss xmm1, xmm6, [rbp - 112]
    vmulss xmm1, xmm1, xmm5 ; vmulss xmm1, xmm1, [rbx + PO_FM_IDX]
    vminss xmm1, xmm1, xmm0 ; vmovss [r15 + V_BM_IDXP], xmm1

    /* Resonant mallet TPT-BP g_mallet -> V_NZ_S + 8 */
    vmovss xmm2, [r15 + V_VEL]
    vmovss xmm3, [r15 + V_INC1] ; vmulss xmm3, xmm3, [rbp + 8]
    lea rcx, [rip + p2_bell_mal_b]  ; vmovss xmm0, [rcx + r8*4]
    lea rcx, [rip + p2_bell_mal_v]  ; vfmadd231ss xmm0, xmm2, [rcx + r8*4]
    lea rcx, [rip + p2_bell_mal_f0] ; vfmadd231ss xmm0, xmm3, [rcx + r8*4]
    lea rcx, [rip + p2_bell_mal_b]  ; vmaxss xmm0, xmm0, [rcx + r8*4]
    lea rcx, [rip + p2_bell_mal_hi] ; vminss xmm0, xmm0, [rcx + r8*4]
    vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vmovss [r15 + V_NZ_S + 8], xmm0

    /* Per-voice radial beat seed [0.88..1.12] */
    call .Lnext_rng
    vmovss xmm1, [rbp - 128] ; vfmadd231ss xmm1, xmm0, [rip + p2_fc_12]
    vmovss [r15 + V_BM_SEED], xmm1
    jmp .Lp2no_ret

/* --- Tex 4 (Sub Pulse) & Tex 13 (Warm Bass): Constructive Phase-Locked Mono + Punch --- */
.Lp2no_e5:
    vxorps xmm0, xmm0, xmm0 ; vmovss xmm1, [rbp - 120]
    vmovaps xmm2, xmm0 ; cmp DWORD PTR [rbx + PO_WAVE1], 2 ; jne .Lp2no_e5w1 ; vmovaps xmm2, xmm1
.Lp2no_e5w1: vmovss [r15 + V_PH1], xmm2
    vmovaps xmm2, xmm0 ; cmp DWORD PTR [rbx + PO_WAVE2], 2 ; jne .Lp2no_e5w2 ; vmovaps xmm2, xmm1
.Lp2no_e5w2: vmovss [r15 + V_PH2], xmm2
    vmovss [r15 + V_PH_SUB], xmm0
    vmovss xmm1, [rbp - 128] ; vmovss [r15 + V_PAN_LR], xmm1 ; vmovss [r15 + V_PAN_LR + 4], xmm1
    jmp .Lp2no_ret

/* --- Tex 8 (Breathy Concert Flute): Quadrature O2 + Constructive H2 Chiff --- */
.Lp2no_t8:
    vmovss xmm0, [r15 + V_PH1]
    vaddss xmm1, xmm0, [rbp - 116] ; vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_PH2], xmm1
    vaddss xmm1, xmm0, xmm0 ; vaddss xmm1, xmm1, [rbp - 72]
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_FL_CHIFF_PH], xmm1
    xor eax, eax
    mov DWORD PTR [r15 + V_FL_ENV_SLOW], eax
    mov QWORD PTR [r15 + V_FL_DP_PREV], rax
    mov DWORD PTR [r15 + V_NZ_S], eax
    mov QWORD PTR [r15 + V_FL_BP_IC1], rax
    mov QWORD PTR [r15 + V_FL_BP_IC2], rax
    jmp .Lp2no_ret

/* --- Tex 9 (Cathedral Pipe Organ): 5-Rank Phases + Pipe Jitter + -4c/22ms Scoop --- */
.Lp2no_t9:
    /* If standalone caller didn't pre-seed V_AUX[0..4,6], seed from V_RNG */
    vmovss xmm0, [r15 + V_ORG_PH] ; vorps xmm0, xmm0, [r15 + V_ORG_PH + 4]
    vucomiss xmm0, [rbp - 124] ; jne .Lp2no_t9_hs
    xor r12d, r12d
.Lp2no_t9_sp:
    call .Lp2_rng_u01 ; vmovss [r15 + V_ORG_PH + r12*4], xmm0
    inc r12d ; cmp r12d, 5 ; jb .Lp2no_t9_sp
    call .Lp2_rng_u01 ; vmovss [r15 + V_ORG_BEL_PH], xmm0
.Lp2no_t9_hs:
    xor eax, eax
    mov DWORD PTR [r15 + V_ORG_ENV_SLOW], eax
    mov DWORD PTR [r15 + V_ORG_SUB_LAG], eax
    mov QWORD PTR [r15 + V_ORG_PUFF_IC1], rax
    mov [r14 + VO_WIND], rax ; mov [r14 + VO_WIND + 8], rax
    call .Lnext_rng ; vmulss xmm0, xmm0, [rip + p2_fc_00020]
    vmovss [r15 + V_ORG_DET_JIT], xmm0
    /* Snap V_ORG_BEL_PREV = sin(V_ORG_BEL_PH) for zero block-0 jump */
    vbroadcastss ymm0, [r15 + V_ORG_BEL_PH] ; call dsp_sin8
    vmovss [r15 + V_ORG_BEL_PREV], xmm0
    jmp .Lp2no_ret

/* --- Tex 14 (Evolving Overtone Drone): Disjoint from V_AUX & 384..419 (p30 safe!) --- */
.Lp2no_t14:
    /* Quadrature V_PH2 = frac(V_PH1 + 0.25) */
    vmovss xmm0, [r15 + V_PH1] ; vaddss xmm0, xmm0, [rbp - 116]
    vroundss xmm1, xmm0, xmm0, 9 ; vsubss xmm0, xmm0, xmm1 ; vmovss [r15 + V_PH2], xmm0
    /* Seed 6 independent partial phases VP_DRN_PH[0..5] @ 420..443 */
    xor r12d, r12d
.Lp2no_dph:
    call .Lp2_rng_u01 ; vmovss [r14 + VP_DRN_PH + r12*4], xmm0
    inc r12d ; cmp r12d, 6 ; jb .Lp2no_dph
    /* Seed slow crossfade phases drn_mod1 (V_PH3), drn_mod2 (V_PH4), drn_fmt_ph (V_STIFF_B) */
    call .Lp2_rng_u01 ; vmovss [r15 + V_DRN_MOD1], xmm0
    vmulss xmm0, xmm0, [rip + p2_fc_61803] ; vaddss xmm0, xmm0, [rip + p2_fc_37]
    vroundss xmm1, xmm0, xmm0, 9 ; vsubss xmm0, xmm0, xmm1 ; vmovss [r15 + V_DRN_MOD2], xmm0
    call .Lp2_rng_u01 ; vmovss [r15 + V_DRN_FMT_PH], xmm0
    xor eax, eax
    mov QWORD PTR [r15 + V_DRN_FMT_IC1], rax
    mov QWORD PTR [r15 + V_DRN_FMT_IC2], rax
    mov QWORD PTR [r15 + V_NZ_S], rax
    mov DWORD PTR [r15 + V_NZ_S + 8], eax
    /* Snap VP_DRN_GPREV = tan(clamp(clamp(3.5*f0,580,2100)*2^(1.15*sin(fmt_ph)),280,4800)*pi/48k) */
    vbroadcastss ymm0, [r15 + V_DRN_FMT_PH] ; call dsp_sin8
    vmulss xmm0, xmm0, [rbp + 12] ; call dsp_exp2 ; vmovaps xmm4, xmm0
    vmovss xmm1, [r15 + V_INC1] ; vmulss xmm1, xmm1, [rbp + 8]
    vmulss xmm1, xmm1, [rip + p2_fc_350]
    vmaxss xmm1, xmm1, [rip + p2_fc_580] ; vminss xmm1, xmm1, [rip + p2_fc_2100]
    vmulss xmm0, xmm1, xmm4
    vmaxss xmm0, xmm0, [rip + p2_fc_280_hz] ; vminss xmm0, xmm0, [rip + p2_fc_4800]
    vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vmovss [r14 + VP_DRN_GPREV], xmm0
    jmp .Lp2no_ret

/* --- Tex 12 (Arp Pulse): Init V_BODY + VE_ARP_PEAK (484) + V_PLUCK --- */
.Lp2no_t12:
    mov DWORD PTR [r15 + V_ARP_STEP], 0
    mov eax, [rbp - 128]
    mov [r15 + V_ARP_U], eax
    mov [r15 + V_ARP_START], eax
    mov eax, [rip + p2_tbl_arp_acc]    /* 0.84 */
    mov [r15 + V_ARP_PEAK], eax
    mov [r14 + P2_VE_ARP_PEAK], eax    /* Sync VE_ARP_PEAK hook for r1-env-expr! */
    mov [r15 + V_PLUCK], eax
    jmp .Lp2no_ret

/* --- Tex 11 (Noise Textures): Seed 3 slow sweep phases, clear foley filters --- */
.Lp2no_t11:
    xor eax, eax
    mov QWORD PTR [r15 + V_NZ_F1_IC1], rax
    mov QWORD PTR [r15 + V_NZ_F2_IC1], rax
    mov QWORD PTR [r15 + V_NZ_S], rax
    mov DWORD PTR [r15 + V_NZ_S + 8], eax
    mov QWORD PTR [r14 + VX_NZ_GR1], rax
    mov QWORD PTR [r14 + VX_NZ_TH1], rax
    call .Lp2_rng_u01 ; vmovss [r14 + VX_NZ_WPH1], xmm0
    call .Lp2_rng_u01 ; vmovss [r14 + VX_NZ_WPH2], xmm0
    call .Lp2_rng_u01 ; vmovss [r14 + VX_NZ_THPH], xmm0
    jmp .Lp2no_ret

/* --- Tex 15 (Hybrid Hit): Init Taiko sub-boom + 5-mode anvil + crack/dust --- */
.Lp2no_t15:
    xor eax, eax
    mov DWORD PTR [r15 + V_HIT_SPH], eax
    mov DWORD PTR [r15 + V_HIT_DUSTL], eax
    mov QWORD PTR [r15 + V_NZ_S], rax
    mov DWORD PTR [r15 + V_NZ_S + 8], eax
    mov DWORD PTR [r14 + VX_HIT_DUSTR], eax
    mov QWORD PTR [r14 + VX_HIT_MPH], rax
    mov QWORD PTR [r14 + VX_HIT_MPH + 8], rax
    mov eax, [rbp - 128]
    mov [r15 + V_HIT_SP], eax
    mov [r15 + V_HIT_SA], eax

.Lp2no_ret:
    vzeroupper ; add rsp, 8 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

dsp_phys2_block_prep:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 8
    lea rbp, [rip + dsp_c64 + 128]
    lea r15, [rdi + V_BIAS]            /* voice + 128 */
    lea r12, [rdi + P2_VF_BIAS]        /* voice + 384 */
    lea rbx, [rsi + PO_BIAS]           /* p_base + 128 */
    mov r14, rdx                       /* vr_base (rsp + 128) */
    mov r13d, r8d                      /* frames */

    /* Default common block outputs: AM0=AM1=PIT_MUL=DRF_SC=1.0, VIB_SC=-1.0 */
    vmovss xmm0, [rbp - 128]
    vmovss [r14 + VR_P2_AM0], xmm0
    vmovss [r14 + VR_P2_AM1], xmm0
    vmovss [r14 + VR_P2_PIT_MUL], xmm0
    vmovss [r14 + VR_P2_DRF_SC], xmm0
    vmovss xmm1, [rip + p2_fc_n4]      /* negative sentinel = keep engine vib_sc */
    vmovss [r14 + VR_P2_VIB_SC], xmm1

    /* Snapshot V_FENV & V_TENV into block header for sub-block consumers */
    mov eax, [r15 + V_FENV] ; mov [r14 + VR_P2_FENV_S], eax
    mov eax, [r15 + V_TENV] ; mov [r14 + VR_P2_TENV_S], eax

    vcvtsi2ss xmm9, xmm9, r13d         /* frames_f */
    mov eax, r13d ; shr eax, 3 ; vcvtsi2ss xmm10, xmm10, eax /* n8_f */

    mov eax, [rbx + PO_TEXTURE] ; mov edx, 0xFF1C ; bt edx, eax ; jnc .Lbp_ret
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Lbp_nss
    vbroadcastss ymm4, xmm9
    vmovups ymm0, [r12 + VX_SS_DRF]
    vfmadd231ps ymm0, ymm4, [rip + p2_tbl_ss_drf_inc]
    vroundps ymm2, ymm0, 9 ; vsubps ymm0, ymm0, ymm2
    vmovups [r12 + VX_SS_DRF], ymm0
    vmovss xmm1, [rbx + PO_GLIDE_SC] ; vmulss xmm1, xmm1, [rip + p2_fc_00145]
    vbroadcastss ymm5, xmm1
    call dsp_sin8
    vmovaps ymm1, [rip + v_one] ; vfmadd231ps ymm1, ymm0, ymm5
    vmulps ymm1, ymm1, [rcx]           /* p_ss_ratios * (1 + sin8 * drf_sc) */
    vmovups [r14 + VR_P2_SS_RAT], ymm1
.Lbp_nss:

    /* B) Dispatch per texture */
    mov eax, [rbx + PO_TEXTURE]
    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; je .Lbp_e2
    cmp eax, 8  ; je .Lbp_t8
    cmp eax, 9  ; je .Lbp_t9
    cmp eax, 14 ; je .Lbp_t14
    cmp eax, 11 ; je .Lbp_t11
    jmp .Lbp_ret                       /* tex 4, 10, 13, 15 need no extra block prep */

/* --- Tex 2, 3 (Engine 2: Bells / FM) --- */
.Lbp_e2:
    vmovss xmm0, [r15 + V_VEL] ; vmulss xmm1, xmm0, xmm0 ; vmulss xmm2, xmm1, xmm0
    vmovss xmm3, [rbp - 112] ; vfmadd231ss xmm3, xmm0, [rbp - 100] ; vmovss [r14 + VR_BM_HLO], xmm3
    vmovss xmm3, [rbp - 112] ; vfmadd231ss xmm3, xmm1, [rbp - 100] ; vmovss [r14 + VR_BM_HMD], xmm3
    vmovss xmm3, [rbp - 96] ; vfmadd231ss xmm3, xmm2, [rbp - 88] ; vmovss [r14 + VR_BM_HHI], xmm3
    mov ecx, [rbp - 128] ; mov [r14 + VR_BM_REG], ecx
    cmp eax, 3 ; jne .Lbp_bm_sm                 /* small metal bells: nearly pure strike note, only the click is rich */
    vmovss xmm0, [rip + p2_bl_reg] ; vdivss xmm0, xmm0, [r15 + V_INC1] ; vminss xmm0, xmm0, [rbp - 128]
    vmulss xmm3, xmm0, xmm0 ; vmovss [r14 + VR_BM_REG], xmm3
    vmovss xmm3, [r14 + VR_BM_HHI] ; vdivss xmm3, xmm3, xmm0 ; vmovss [r14 + VR_BM_HHI], xmm3
.Lbp_bm_sm:
    vmovss xmm3, [rip + p2_fc_68] ; vmovss xmm4, [rbx + PO_DET]
    vfmadd231ss xmm3, xmm4, [rip + p2_fc_1536] ; vmulss xmm3, xmm3, [r15 + V_BM_SEED]
    vmovss [r14 + VR_BM_DBSC], xmm3
    vmovss xmm0, [r15 + V_INC1]
    vsubss xmm1, xmm0, [rip + p2_fc_0015] ; vmulss xmm1, xmm1, [rip + p2_fc_500]
    vmaxss xmm1, xmm1, [rbp + 0] ; vminss xmm1, xmm1, [rbp - 128]
    vmulss xmm1, xmm1, [rip + p2_bell_stereo_s] ; vmovss [r14 + VR_BM_S0], xmm1
    vmovss xmm2, [rbp - 128] ; vfnmadd231ss xmm2, xmm1, xmm1
    vmaxss xmm2, xmm2, [rbp - 124] ; vsqrtss xmm2, xmm2, xmm2 ; vmovss [r14 + VR_BM_C0], xmm2
    vmovss xmm1, [rip + p2_fc_055] ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, [rip + p2_fc_40_f]
    vmaxss xmm1, xmm1, [rbp - 124] ; vminss xmm1, xmm1, [rbp - 128]
    vmovss xmm2, [r14 + VR_BM_REG] ; vmulss xmm2, xmm2, [rip + p2_bl_pure] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm2, xmm2, xmm2 ; vmulss xmm1, xmm1, xmm2        /* and small metal bells have no hum an octave down */
    vmovss [r14 + VR_BM_SUBSC], xmm1
    jmp .Lbp_ret

/* --- Tex 8 (Flute): Coupled Diaphragm Breath-Pressure Vibrato --- */
.Lbp_t8:
    mov eax, [rbp - 8] ; mov [r14 + VR_P2_DRF_SC], eax
    mov eax, [rbp - 116] ; mov [r14 + VR_P2_VIB_SC], eax
    /* depth_scale = clamp(0.30 + 1.25 * PO_LFO_FLT, 0.30, 1.0)  [1.25 * 1.2 = 1.50] */
    vmovss xmm0, [rbp - 96] ; vmovss xmm1, [rbx + PO_LFO_FLT]
    vfmadd231ss xmm0, xmm1, [rbp + 20]
    vmaxss xmm0, xmm0, [rbp - 96] ; vminss xmm0, xmm0, [rbp - 128]
    vmulss xmm0, xmm0, [r14 + VR_VIB_EFF] ; vmulss xmm0, xmm0, [r14 + VR_LFO] /* fl_dp_tgt */
    /* fl_p_tgt = clamp((0.28+0.72*v)*(0.25+0.75*env1)*(1+0.28*dp), 0.05, 1.45) */
    vmovss xmm1, [rbp + 56] ; vmovss xmm2, [r15 + V_VEL] ; vfmadd231ss xmm1, xmm2, [rbp - 52]
    vmovss xmm2, [rbp - 116] ; vmovss xmm3, [r14 + VR_ENV1] ; vfmadd231ss xmm2, xmm3, [rbp - 72]
    vmulss xmm1, xmm1, xmm2
    vmovss xmm2, [rbp - 128] ; vfmadd231ss xmm2, xmm0, [rbp + 56]
    vmulss xmm1, xmm1, xmm2
    vmaxss xmm1, xmm1, [rbp - 60] ; vminss xmm1, xmm1, [rip + p2_fc_145] /* fl_p_tgt */

    vmovss xmm2, [r15 + V_FL_DP_PREV] ; vmovss [r15 + V_FL_DP_PREV], xmm0
    vmovss xmm3, [r15 + V_FL_P_PREV]  ; vmovss [r15 + V_FL_P_PREV], xmm1
    /* Coupled diaphragm AM: 1.0 + 0.11 * dp */
    vmovss xmm4, [rbp - 128] ; vfmadd231ss xmm4, xmm2, [rip + p2_fc_11] ; vmovss [r14 + VR_P2_AM0], xmm4
    vmovss xmm4, [rbp - 128] ; vfmadd231ss xmm4, xmm0, [rip + p2_fc_11] ; vmovss [r14 + VR_P2_AM1], xmm4
    /* Sub-block ramps */
    vmovss [r14 + VR_FL_DP_S], xmm2 ; vsubss xmm0, xmm0, xmm2 ; vdivss xmm0, xmm0, xmm10 ; vmovss [r14 + VR_FL_DP_ST8], xmm0
    vmovss [r14 + VR_FL_P_S], xmm3  ; vsubss xmm1, xmm1, xmm3 ; vdivss xmm1, xmm1, xmm10 ; vmovss [r14 + VR_FL_P_ST8], xmm1
    vmovss xmm2, [r14 + VR_ENV0] ; vmovss [r14 + VR_FL_ENV_S], xmm2
    vmovss xmm3, [r14 + VR_ENV1] ; vsubss xmm3, xmm3, xmm2 ; vdivss xmm3, xmm3, xmm10 ; vmovss [r14 + VR_FL_ENV_ST8], xmm3
    jmp .Lbp_ret

/* --- Tex 9 (Cathedral Pipe Organ): Slow Bellows Windchest Breathing --- */
.Lbp_t9:
    mov eax, [rbp - 60] ; mov [r14 + VR_P2_DRF_SC], eax
    mov DWORD PTR [r14 + VR_P2_VIB_SC], 0
    /* bel_inc = (0.48 + 0.125 * PO_LFO_FLT) * V_LFO_RMUL / 48000 */
    vmovss xmm0, [rip + p2_fc_48] ; vmovss xmm1, [rbx + PO_LFO_FLT]
    vfmadd231ss xmm0, xmm1, [rbp - 68]
    vmulss xmm0, xmm0, [r15 + V_LFO_RMUL] ; vmulss xmm0, xmm0, [rbp - 40]
    vmovss xmm1, [r15 + V_ORG_BEL_PH] ; vfmadd231ss xmm1, xmm0, xmm9
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_ORG_BEL_PH], xmm1
    vbroadcastss ymm0, xmm1 ; call dsp_sin8 /* xmm0 = bel_tgt */
    /* Tremulant (PR_LFO_SHAPE 3): the wind shakes at the LFO rate, up to (1 + 15*PO_LFO_FLT) times the bellows sway */
    cmp DWORD PTR [rbx + PO_LFO_SHAPE], 3 ; jne .Lbp_ntr
    vmovss xmm0, [rbx + PO_LFO_FLT] ; vmulss xmm0, xmm0, [rip + fe_15] ; vaddss xmm0, xmm0, [rbp - 128]
    vmulss xmm0, xmm0, [r14 + VR_LFO]
.Lbp_ntr:
    vmovss xmm1, [r15 + V_ORG_BEL_PREV] ; vmovss [r15 + V_ORG_BEL_PREV], xmm0
    /* Bellows pitch (+/-0.45c) & AM (+/-2.2%) */
    vmovss xmm2, [rbp - 128] ; vfmadd231ss xmm2, xmm0, [rip + p2_fc_00026] ; vmovss [r14 + VR_P2_PIT_MUL], xmm2
    vmovss xmm2, [rbp - 128] ; vfmadd231ss xmm2, xmm1, [rip + p2_fc_022]   ; vmovss [r14 + VR_P2_AM0], xmm2
    vmovss xmm2, [rbp - 128] ; vfmadd231ss xmm2, xmm0, [rip + p2_fc_022]   ; vmovss [r14 + VR_P2_AM1], xmm2
    /* Sub-block env ramp */
    vmovss xmm2, [r14 + VR_ENV0] ; vmovss [r14 + VR_ORG_ENV_S], xmm2
    vmovss xmm3, [r14 + VR_ENV1] ; vsubss xmm3, xmm3, xmm2 ; vdivss xmm3, xmm3, xmm10 ; vmovss [r14 + VR_ORG_ENV_ST8], xmm3
    jmp .Lbp_ret

/* --- Tex 14 (Evolving Overtone Drone): 6-Partial C-inf Crossfade Weights --- */
.Lbp_t14:
    mov eax, [rbp - 8] ; mov [r14 + VR_P2_DRF_SC], eax
    mov DWORD PTR [r14 + VR_P2_VIB_SC], 0
    /* 1) w0 at start (m1_start, m2_start) -> VR_DRN_W0 */
    vmovss xmm6, [r15 + V_DRN_MOD1] ; vmovss xmm7, [r15 + V_DRN_MOD2]
    vmovaps xmm0, xmm6 ; vmovaps xmm1, xmm7 ; call .Ldrn_touch
    vmovups [r14 + VR_DRN_W0], ymm0 ; vmovaps ymm8, ymm0
    /* 2) Advance m1, m2 by clamp(0.75*lfo_inc, 0.09/fs, 0.42/fs) * lfo_rmul * frames */
    vmovss xmm0, [rbx + PO_LFO_INC] ; vmulss xmm0, xmm0, [rbp - 72]
    vmaxss xmm0, xmm0, [rip + p2_fc_drn_rmin] ; vminss xmm0, xmm0, [rip + p2_fc_drn_rmax]
    vmulss xmm0, xmm0, [r15 + V_LFO_RMUL] ; vmulss xmm0, xmm0, xmm9
    vaddss xmm6, xmm6, xmm0 ; vroundss xmm2, xmm6, xmm6, 9 ; vsubss xmm6, xmm6, xmm2
    vmovss [r15 + V_DRN_MOD1], xmm6
    vfmadd231ss xmm7, xmm0, [rip + p2_fc_61803] ; vroundss xmm2, xmm7, xmm7, 9 ; vsubss xmm7, xmm7, xmm2
    vmovss [r15 + V_DRN_MOD2], xmm7
    /* 3) w1 at end -> dw = (w1 - w0) / n8 -> VR_DRN_DW */
    vmovaps xmm0, xmm6 ; vmovaps xmm1, xmm7 ; call .Ldrn_touch
    vsubps ymm0, ymm0, ymm8 ; vbroadcastss ymm1, xmm10 ; vdivps ymm0, ymm0, ymm1
    vmovups [r14 + VR_DRN_DW], ymm0
    jmp .Lbp_ret

/* Weights of partial k scaled by 1 + 0.25*k*(vel - 0.85): a soft drone keeps fewer overtones */
.Ldrn_touch:
    call .Lp2_drn_weights6
    vmovss xmm1, [r15 + V_VEL] ; vsubss xmm1, xmm1, [rbp - 36] ; vmulss xmm1, xmm1, [rbp - 116]
    vbroadcastss ymm1, xmm1 ; vmulps ymm1, ymm1, [rip + v_ramp07]
    vfmadd231ps ymm0, ymm0, ymm1 ; ret

/* --- Tex 11 (Noise Textures): Dual Sweeping Wind Formant TPT-SVF Coeffs --- */
.Lbp_t11:
    /* Advance [wph1, wph2, thph] packed in xmm0, evaluate 3 sines in 1 call! */
    vmovups xmm0, [r12 + VX_NZ_WPH1]   /* lanes 0..2 = wph1, wph2, thph */
    vbroadcastss xmm1, xmm9
    vfmadd231ps xmm0, xmm1, [rip + p2_fc_nz_inc]
    vroundps xmm2, xmm0, 9 ; vsubps xmm0, xmm0, xmm2
    vmovss [r12 + VX_NZ_WPH1], xmm0
    vextractps [r12 + VX_NZ_WPH2], xmm0, 1
    vextractps [r12 + VX_NZ_THPH], xmm0, 2
    call dsp_sin8                     /* xmm0 = [s1, s2, sth, ...] */
    vmovaps xmm6, xmm0
    /* Formant 1: fc1 = 440 * 2^(0.75*s1), k1 = 0.30, gain1 = 0.70 + 0.25*s1 */
    vmulss xmm0, xmm6, [rbp - 72] ; call dsp_exp2
    vmulss xmm0, xmm0, [rip + p2_fc_nz_fc_k] ; vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vmovss xmm1, [rip + p2_fc_nz_fc_k + 8] /* k1 */
    call .Ltpt_svf_coef
    vmovss xmm2, [rbp - 88] ; vfmadd231ss xmm2, xmm6, [rbp - 116] ; vmulss xmm2, xmm2, xmm1
    vmovss [r14 + VR_NZ_WC],      xmm3
    vmovss [r14 + VR_NZ_WC + 4],  xmm4
    vmovss [r14 + VR_NZ_WC + 8],  xmm5
    vmovss [r14 + VR_NZ_WC + 12], xmm2
    /* Formant 2: fc2 = 1750 * 2^(0.65*s2), k2 = 0.38, gain2 = 0.50 + 0.20*s2 */
    vshufps xmm7, xmm6, xmm6, 0x55     /* s2 */
    vmulss xmm0, xmm7, [rbp - 92] ; call dsp_exp2
    vmulss xmm0, xmm0, [rip + p2_fc_nz_fc_k + 4] ; vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vmovss xmm1, [rip + p2_fc_nz_fc_k + 12] /* k2 */
    call .Ltpt_svf_coef
    vmovss xmm2, [rbp - 120] ; vfmadd231ss xmm2, xmm7, [rbp + 44] ; vmulss xmm2, xmm2, xmm1
    vmovss [r14 + VR_NZ_WC + 16], xmm3
    vmovss [r14 + VR_NZ_WC + 20], xmm4
    vmovss [r14 + VR_NZ_WC + 24], xmm5
    vmovss [r14 + VR_NZ_WC + 28], xmm2
    /* Sub-thunder swell gain: PO_NOISE_G * 0.52 * (0.65 + 0.35*sth) */
    vshufps xmm7, xmm6, xmm6, 0xAA     /* sth */
    vmovss xmm2, [rbp - 92] ; vfmadd231ss xmm2, xmm7, [rbp - 108]
    vmulss xmm2, xmm2, [rip + p2_fc_nz_th_g] ; vmulss xmm2, xmm2, [rbx + PO_NOISE_G]
    vmovss [r14 + VR_NZ_THG], xmm2
    jmp .Lbp_ret

.Lbp_ret:
    vzeroupper ; add rsp, 8 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

dsp_phys2_ss_sub8:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov r12, rdx ; mov r13, rcx
    lea r15, [rdi + V_BIAS]
    lea rbx, [rdi + P2_VF_BIAS]
    /* Select M/S pan tables, side scale (1.0 vs st_d), and AA crossfade threshold (0.050 vs 0.016) */
    test r8d, r8d ; jnz .Lss_cfg_drn
    lea r9,  [rip + p2_tbl_ss_gm]
    lea r10, [rip + p2_tbl_ss_gs]
    vmovss xmm15, [rbp - 128]
    vmovss xmm0, [rsi + VR_DT1] ; vsubss xmm0, xmm0, [rip + p2_fc_045] ; vmulss xmm0, xmm0, [rip + p1_br_hi_slp]
    jmp .Lss_cfg_ok
.Lss_cfg_drn:
    lea r9,  [rip + p2_tbl_drn_ss_gm]
    lea r10, [rip + p2_tbl_drn_ss_gs]
    vmovaps xmm15, xmm0
    vmovss xmm0, [rsi + VR_DT1] ; vsubss xmm0, xmm0, [rip + p2_fc_016] ; vmulss xmm0, xmm0, [rip + p2_fc_55556]
.Lss_cfg_ok:
    vmaxss xmm0, xmm0, [rbp - 124] ; vminss xmm0, xmm0, [rbp - 128]
    vbroadcastss ymm10, xmm0
    vbroadcastss ymm8, [rsi + VR_DT1]
    vmulps ymm8, ymm8, [rsi + VR_P2_SS_RAT]
    vbroadcastss ymm5, [rbp - 24] ; vminps ymm8, ymm8, ymm5
    vbroadcastss ymm5, [rbp + 48] ; vmaxps ymm8, ymm8, ymm5
    vmovaps ymm5, [rip + v_one] ; vdivps ymm9, ymm5, ymm8
    vmovups ymm11, [r15 + V_AUX]
    vmovss xmm12, [rbx + VX_SS_HP]
    vmovss xmm13, [rip + p2_fc_0188015]
    xor eax, eax
.Lss_lp:
    vaddps ymm11, ymm11, ymm8
    vroundps ymm3, ymm11, 9 ; vsubps ymm11, ymm11, ymm3
    vucomiss xmm10, [rip + p2_fc_999] ; jae .Lss_sin
    vmovaps ymm0, ymm11 ; vmovaps ymm2, ymm9 ; call dsp_blep4_v
    vaddps ymm3, ymm11, ymm11 ; vsubps ymm3, ymm3, [rip + v_one] ; vsubps ymm3, ymm3, ymm0
    vucomiss xmm10, [rbp + 24] ; jbe .Lss_ms
    vmovaps ymm6, ymm3
    vmovaps ymm0, ymm11 ; call dsp_sin8
    vsubps ymm0, ymm0, ymm6 ; vfmadd231ps ymm6, ymm0, ymm10 ; vmovaps ymm3, ymm6
    jmp .Lss_ms
.Lss_sin:
    vmovaps ymm0, ymm11 ; call dsp_sin8 ; vmovaps ymm3, ymm0
.Lss_ms:
    vmulps ymm4, ymm3, [r9]  ; call .Lhsum8 ; vmovaps xmm14, xmm4
    vmulps ymm4, ymm3, [r10] ; call .Lhsum8
    vmulss xmm4, xmm4, xmm15
    vsubss xmm5, xmm4, xmm12 ; vfmadd231ss xmm12, xmm5, xmm13
    vsubss xmm4, xmm4, xmm12
    vaddss xmm0, xmm14, xmm4 ; vmovss [r12 + rax*4], xmm0
    vsubss xmm1, xmm14, xmm4 ; vmovss [r13 + rax*4], xmm1
    inc eax ; cmp eax, 8 ; jb .Lss_lp
    vmovups [r15 + V_AUX], ymm11
    vmovss [rbx + VX_SS_HP], xmm12
    vzeroupper ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret
dsp_phys2_osc_subblock:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, 256 /* 32B-aligned local scratch! */
    mov [rsp + 248], rax               /* save old rsp (keeps rbp free for dsp_fc+128!) */
    lea rbp, [rip + dsp_c64 + 128]
    /* Local scratch map:
     *   [rsp + 0..31]    temp vec 0 (o1L / airL / puff)
     *   [rsp + 32..63]   temp vec 1 (o1R / airR / wn8)
     *   [rsp + 64..95]   temp vec 2 (o2 / dt_r / dt_p)
     *   [rsp + 96..127]  temp vec 3 (gL_r / gL_p)
     *   [rsp + 128..159] temp vec 4 (gR_r / gR_p)
     *   [rsp + 160..223] scalar params / saved post_th_buf ([rsp+240])
     */
    mov [rsp + 240], r8                /* save post_th_buf */
    lea r15, [rdi + V_BIAS]            /* voice + 128 */
    lea rbx, [rsi + PO_BIAS]           /* p_base + 128 */
    mov r14, rdx                       /* vr_base */
    mov r13d, ecx                      /* sub-block sample offset 0,8..88 */

    mov eax, [rbx + PO_TEXTURE]
    mov ecx, 0xFF1C ; bt ecx, eax ; jnc .Los_not_ours

    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; je .Los_bells
    cmp eax, 8  ; je .Los_flute
    cmp eax, 9  ; je .Los_organ
    cmp eax, 14 ; je .Los_drone
    cmp eax, 4  ; je .Los_bass
    cmp eax, 13 ; je .Los_bass
    cmp eax, 10 ; je .Los_ss_gen
    cmp eax, 12 ; je .Los_arp
    cmp eax, 11 ; je .Los_noise
    cmp eax, 15 ; je .Los_hit
    jmp .Los_not_ours

/* ================================================================== */
/* TEX 2 & 3: Glass Bells & Orchestral/Bronze/Celesta FM Bells (E2)   */
/* ================================================================== */
.Los_bells:
    /* NOTE: VR_PH1_8 is ALREADY populated by .Lrv_sub! Do NOT re-advance V_PH1! */
    /* ymm13 = VR_P2_AGE_S + (r13 + [0..7])/48000 */
    vcvtsi2ss xmm0, xmm0, r13d ; vmulss xmm0, xmm0, [rbp - 40]
    vaddss xmm0, xmm0, [r14 + VR_P2_AGE_S] ; vbroadcastss ymm13, xmm0
    vbroadcastss ymm1, [rbp - 40] ; vfmadd231ps ymm13, ymm1, [rip + v_ramp07]

    /* Advance 3 differential modal envelopes (6 kHz -> 48 kHz ramps) */
    vmovss xmm4, [r15 + V_BM_ELO] ; vmovss [r14 + VR_BM_ELO0], xmm4
    vmulss xmm5, xmm4, [r15 + V_BM_R8_LO] ; vmovss [r15 + V_BM_ELO], xmm5
    vmovss xmm6, [r15 + V_BM_EMD] ; vmulss xmm7, xmm6, [r15 + V_BM_R8_MD] ; vmovss [r15 + V_BM_EMD], xmm7
    vmovss xmm8, [r15 + V_BM_EHI] ; vmulss xmm9, xmm8, [r15 + V_BM_R8_HI] ; vmovss [r15 + V_BM_EHI], xmm9

    vsubss xmm0, xmm7, xmm6 ; vmulss xmm0, xmm0, [rbp - 68]
    vbroadcastss ymm12, xmm6 ; vbroadcastss ymm1, xmm0 ; vfmadd231ps ymm12, ymm1, [rip + v_ramp07]
    vsubss xmm0, xmm9, xmm8 ; vmulss xmm0, xmm0, [rbp - 68]
    vbroadcastss ymm11, xmm8 ; vbroadcastss ymm1, xmm0 ; vfmadd231ps ymm11, ymm1, [rip + v_ramp07]
    vmovups [r14 + VR_BM_EHIV], ymm11

    mov r12d, [rbx + PO_TEXTURE] ; sub r12d, 2 ; and r12d, 1 /* tex_idx */
    mov r9d, [rbx + PO_FM_PROF]
    mov r8d, r12d ; shl r8d, 4
    lea r10, [rip + p2_bell_beat_hz] ; add r10, r8

    /* Mode 0: Radially-Split Prime (1.0000x) */
    vmovups ymm10, [r14 + VR_PH1_8]
    vmovaps ymm0, ymm10 ; call dsp_sin8 ; vmovaps ymm9, ymm0
    vmovss xmm0, [r10] ; vmulss xmm0, xmm0, [r14 + VR_BM_DBSC] ; vbroadcastss ymm0, xmm0
    vbroadcastss ymm1, [rip + p2_bell_phi0] ; vfmadd213ps ymm0, ymm13, ymm1
    vaddps ymm0, ymm0, ymm10 ; call dsp_sin8
    lea rcx, [rip + p2_bell_g_pr] ; vbroadcastss ymm4, [rcx + r12*4]
    vbroadcastss ymm5, [r14 + VR_BM_C0] ; vmulps ymm5, ymm5, ymm4
    vbroadcastss ymm6, [r14 + VR_BM_S0] ; vmulps ymm6, ymm6, ymm4
    vmulps ymm14, ymm9, ymm5 ; vmovaps ymm15, ymm14
    vfmadd231ps ymm14, ymm0, ymm6
    vfnmadd231ps ymm15, ymm0, ymm6

    imul eax, r9d, 20
    lea rdx, [rip + p2_bell_mode_rat]  ; add rdx, rax
    lea r11, [rip + p2_bell_mode_gain] ; add r11, rax

    cmp DWORD PTR [rip + dsp_reed], 7 ; jne .Lbm_wood ; lea rdx, [rip + p2_mar_rat] ; lea r11, [rip + p2_mar_gain]
.Lbm_wood:
    cmp DWORD PTR [rip + dsp_reed], 8 ; jne .Lbm_tine ; lea rdx, [rip + p2_ep_rat] ; lea r11, [rip + p2_ep_gain]
.Lbm_tine:
    cmp DWORD PTR [rip + dsp_reed], 9 ; jne .Lbm_xyl ; lea rdx, [rip + p2_ep_rat] ; lea r11, [rip + p2_xy_gain]
.Lbm_xyl:
    cmp DWORD PTR [rip + dsp_reed], 10 ; jne .Lbm_tub ; lea rdx, [rip + p2_ep_rat] ; lea r11, [rip + p2_tb_gain]
.Lbm_tub:
    /* Modes 1..3: Independent Radially-Split Inharmonic Modes */
    xor ecx, ecx
.Lbm_m13:
    vmovss xmm0, [r14 + VR_DT1] ; vmulss xmm0, xmm0, [rdx + rcx*4]
    vmovss xmm1, [rbp + 60] ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, [rbp - 44]
    vmaxss xmm1, xmm1, [rbp - 124] ; vminss xmm1, xmm1, [rbp - 128]
    vucomiss xmm1, [rbp - 124] ; jbe .Lbm_m13_nx
    vmulss xmm4, xmm1, [r11 + rcx*4] ; vmulss xmm4, xmm4, [r14 + VR_BM_REG]
    lea rdi, [r15 + V_BM_PH + rcx*4] ; call dsp_phase_ramp8 ; vmovaps ymm10, ymm0
    test ecx, ecx ; jnz .Lbm_k12
    vmulss xmm4, xmm4, [r14 + VR_BM_HLO] ; vmulss xmm4, xmm4, [r14 + VR_BM_ELO0] ; vbroadcastss ymm8, xmm4 ; jmp .Lbm_ev
.Lbm_k12:
    vmulss xmm4, xmm4, [r14 + VR_BM_HMD] ; vbroadcastss ymm8, xmm4 ; vmulps ymm8, ymm8, ymm12
    cmp ecx, 1 ; je .Lbm_ev ; vmulps ymm8, ymm8, ymm12
.Lbm_ev:
    vmovaps ymm0, ymm10 ; call dsp_sin8 ; vmovaps ymm9, ymm0
    vmovss xmm0, [r10 + rcx*4 + 4] ; vmulss xmm0, xmm0, [r14 + VR_BM_DBSC] ; vbroadcastss ymm0, xmm0
    lea rax, [rip + p2_bell_phi0] ; vbroadcastss ymm1, [rax + rcx*4 + 4]
    vfmadd213ps ymm0, ymm13, ymm1 ; vaddps ymm0, ymm0, ymm10 ; call dsp_sin8
    lea rax, [rip + p2_bell_stereo_c] ; vbroadcastss ymm4, [rax + rcx*4 + 4] ; vmulps ymm4, ymm4, ymm8
    lea rax, [rip + p2_bell_stereo_s] ; vbroadcastss ymm5, [rax + rcx*4 + 4] ; vmulps ymm5, ymm5, ymm8
    vfmadd231ps ymm14, ymm9, ymm4 ; vfmadd231ps ymm15, ymm9, ymm4
    vfmadd231ps ymm14, ymm0, ymm5 ; vfnmadd231ps ymm15, ymm0, ymm5
.Lbm_m13_nx:
    inc ecx ; cmp ecx, 3 ; jb .Lbm_m13

    /* Modes 4..5: Fast Strike Clink & Edge Ping */
    vmovss xmm0, [r15 + V_BM_EHI] ; vucomiss xmm0, [rbp + 40] ; jbe .Lbm_fm
    mov ecx, 3
.Lbm_m45:
    vmovss xmm5, [rbp - 128] ; vmovss xmm4, [rdx + rcx*4] ; vmovss xmm0, [r14 + VR_BM_REG] ; vucomiss xmm0, [rip + p2_bl_top] ; jbe .Lbm_top
    cmp ecx, 4 ; jne .Lbm_nt ; vucomiss xmm0, [rip + p2_bl_ckr] ; ja .Lbm_nt    /* from G5 up, the mallet's click stays near 11 kHz */
    vmovss xmm5, [rip + p2_bl_c7g] ; vmovss xmm0, [rip + p2_bl_ckf] ; vdivss xmm0, xmm0, [r14 + VR_DT1] ; vmaxss xmm4, xmm4, xmm0 ; jmp .Lbm_nt
.Lbm_top:
    lea rax, [rip + p2_bl_c7 - 12]           /* from D6 up, every bar clicks near 5.5x and 5.9x */
    vmovss xmm5, [rip + p2_bl_c7g] ; vmaxss xmm4, xmm4, [rax + rcx*4]
.Lbm_nt:
    vmulss xmm0, xmm4, [r14 + VR_DT1]            /* xmm0 stays the phase step for dsp_sin_ramp8 */
    vmovss xmm1, [rbp + 60] ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, [rbp - 44]
    vmaxss xmm1, xmm1, [rbp - 124] ; vminss xmm1, xmm1, [rbp - 128]
    vucomiss xmm1, [rbp - 124] ; jbe .Lbm_m45_nx
    vucomiss xmm4, [rip + p2_bl_hi] ; ja .Lbm_hi    /* partials below ~5x belong to large bells */
    vmulss xmm1, xmm1, [r14 + VR_BM_REG]
.Lbm_hi:
    vmulss xmm1, xmm1, xmm5 ; vmulss xmm1, xmm1, [r11 + rcx*4] ; vmulss xmm1, xmm1, [r14 + VR_BM_HHI]
    vbroadcastss ymm8, xmm1
    lea rdi, [r15 + V_BM_PH + rcx*4] ; call dsp_sin_ramp8
    vmulps ymm8, ymm8, ymm11
    cmp ecx, 3 ; je .Lbm_p4
    vmulps ymm8, ymm8, ymm11
    vmovss xmm4, [r14 + VR_BM_REG] ; vucomiss xmm4, [rip + p2_bl_ckr] ; ja .Lbm_nck    /* the click is loud and over in a moment */
    vmulps ymm4, ymm11, ymm11 ; vmulps ymm4, ymm4, ymm4 ; vmulps ymm4, ymm4, ymm4 ; vmulps ymm8, ymm8, ymm4 ; vbroadcastss ymm4, [rip + p2_bl_ckg] ; vmulps ymm8, ymm8, ymm4
.Lbm_nck:
    vbroadcastss ymm4, [rbp + 88] ; vbroadcastss ymm5, [rbp + 80] ; jmp .Lbm_p45
.Lbm_p4:
    vbroadcastss ymm4, [rbp + 80] ; vbroadcastss ymm5, [rbp + 88]
.Lbm_p45:
    vmulps ymm0, ymm0, ymm8
    vfmadd231ps ymm14, ymm0, ymm4 ; vfmadd231ps ymm15, ymm0, ymm5
.Lbm_m45_nx:
    inc ecx ; cmp ecx, 5 ; jb .Lbm_m45

    /* Anti-Aliased Stereo FM Shimmer Core (48 kHz ramped idx) */
.Lbm_fm:
    lea rdi, [r15 + V_PH2] ; vmovss xmm0, [r14 + VR_DT2] ; call dsp_phase_ramp8 ; vmovaps ymm10, ymm0
    lea rdi, [r15 + V_PH4] ; vmovss xmm0, [r14 + VR_DT2] ; vmulss xmm0, xmm0, [rip + p2_fc_detr] ; call dsp_phase_ramp8 ; vmovaps ymm9, ymm0

    vmovss xmm0, [r14 + VR_DT1] ; vmovss xmm1, [rbx + PO_OSC2_RAT] ; call .Lp2_bm_carson
    vmovss xmm1, [r15 + V_BM_EHI] ; vmulss xmm1, xmm1, [r14 + VR_BM_HHI] ; vmulss xmm1, xmm1, [rbp - 112]
    vaddss xmm1, xmm1, [r15 + V_BM_EMD] ; vmulss xmm1, xmm1, [r14 + VR_BM_HMD]
    vmovss xmm2, [r14 + VR_BM_REG] ; vmulss xmm2, xmm2, [rip + p2_bl_pure] ; vminss xmm2, xmm2, [rbp - 128] ; vmulss xmm2, xmm2, xmm2 ; vmulss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rbx + PO_FM_IDX]   /* bells above F5 ring ever purer */
    vminss xmm1, xmm1, xmm0
    vmovss xmm2, [r15 + V_BM_IDXP] ; vmovss [r15 + V_BM_IDXP], xmm1
    vmaxss xmm3, xmm1, xmm2 ; vucomiss xmm3, [rbp + 40] ; jbe .Lbm_out

    vsubss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rbp - 68]
    vbroadcastss ymm8, xmm2 ; vbroadcastss ymm3, xmm1 ; vfmadd231ps ymm8, ymm3, [rip + v_ramp07]
    lea rcx, [rip + p2_bell_g_fm] ; vbroadcastss ymm6, [rcx + r12*4]
    vbroadcastss ymm7, [rbp + 44] ; vbroadcastss ymm5, [rbp - 48]
    vfmadd231ps ymm7, ymm12, ymm5 ; vmulps ymm7, ymm7, ymm6

    vmovaps ymm0, ymm10 ; call dsp_sin8 ; vmovaps ymm6, ymm0
    test r12d, r12d ; jz .Lbm_nfb
    vmovss xmm0, [r14 + VR_DT2] ; vaddss xmm0, xmm0, xmm0 ; vucomiss xmm0, [rbp + 56] ; jae .Lbm_nfb
    vaddps ymm0, ymm10, ymm10 ; call dsp_sin8
    vmovss xmm1, [rbp + 92] ; vmulss xmm1, xmm1, [r14 + VR_BM_HHI] ; vbroadcastss ymm1, xmm1
    vmulps ymm1, ymm1, ymm11 ; vfmadd231ps ymm6, ymm0, ymm1
.Lbm_nfb:
    vmovups ymm0, [r14 + VR_PH1_8] ; vfmadd231ps ymm0, ymm8, ymm6 ; call dsp_sin8
    vfmadd231ps ymm14, ymm0, ymm7

    vmovaps ymm0, ymm9 ; call dsp_sin8
    vbroadcastss ymm1, [rip + p2_fc_96] ; vmulps ymm1, ymm1, ymm8
    vmovups ymm2, [r14 + VR_PH1_8] ; vfmadd231ps ymm2, ymm1, ymm0 ; vmovaps ymm0, ymm2 ; call dsp_sin8
    vfmadd231ps ymm15, ymm0, ymm7

.Lbm_out:
    test r12d, r12d ; jz .Lbm_nh                 /* metal bells: fast strike loss, then a long quiet hum */
    vbroadcastss ymm4, [rip + p2_bl_hold] ; vmovaps ymm5, [rip + v_one] ; vsubps ymm5, ymm5, ymm4
    vfmadd213ps ymm5, ymm11, ymm4 ; vbroadcastss ymm4, [rip + p2_bl_lift] ; vmulps ymm5, ymm5, ymm4 ; vmulps ymm14, ymm14, ymm5 ; vmulps ymm15, ymm15, ymm5
.Lbm_nh:
    lea rcx, [rip + p2_bell_g_nm] ; vmovss xmm0, [rcx + r12*4] ; vmulss xmm0, xmm0, [rbx + PO_OSC1_G]
    vbroadcastss ymm4, xmm0
    vmulps ymm14, ymm14, ymm4 ; vmulps ymm15, ymm15, ymm4

    /* Mono-Coherent Hum Tone (0.5*f0, faded above MIDI 89) */
    vmovss xmm0, [rbx + PO_SUB_G] ; vmulss xmm0, xmm0, [r14 + VR_BM_SUBSC] ; call .Lp2_mix_sub

.Lbm_mal: /* Velocity-Tracked Resonant Mallet Contact Transient (TPT-BP) */
    vmovss xmm5, [rbx + PO_TRANS_G] ; vmulss xmm5, xmm5, [r14 + VR_BM_HHI]
    vmovss xmm6, [rbx + PO_NOISE_G] ; vmulss xmm6, xmm6, [rbp - 108]
    vmovups ymm10, [r14 + VR_BM_EHIV]
    vmulps ymm10, ymm10, ymm10 ; vmulps ymm10, ymm10, ymm10 ; vmulps ymm10, ymm10, ymm10
    vmovups [r14 + VR_BM_EHIV], ymm10 ; vmovaps xmm0, xmm10
    vfmadd213ss xmm0, xmm5, xmm6 ; vucomiss xmm0, [rbp + 40] ; jbe .Lbm_st
    call .Lwhite8 ; vmovaps [rsp + 32], ymm0
    vmovss xmm0, [r15 + V_NZ_S + 8]
    lea rcx, [rip + p2_bell_mal_k] ; vmovss xmm1, [rcx + r12*4]
    call .Ltpt_svf_coef ; vmovaps xmm7, xmm5
    vmovss xmm8, [r15 + V_NZ_S] ; vmovss xmm9, [r15 + V_NZ_S + 4]
    xor ecx, ecx
.Lbm_mlp:
    vmovss xmm10, [r14 + VR_BM_EHIV + rcx*4]
    vfmadd213ss xmm10, xmm5, xmm6
    vmovss xmm0, [rsp + 32 + rcx*4] ; vsubss xmm2, xmm0, xmm9
    vmulss xmm0, xmm8, xmm3 ; vfmadd231ss xmm0, xmm2, xmm4
    vmovaps xmm11, xmm9 ; vfmadd231ss xmm11, xmm8, xmm4 ; vfmadd231ss xmm11, xmm2, xmm7
    vaddss xmm12, xmm0, xmm0 ; vsubss xmm8, xmm12, xmm8
    vaddss xmm12, xmm11, xmm11 ; vsubss xmm9, xmm12, xmm9
    vmulss xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, xmm10
    vmovss [rsp + 32 + rcx*4], xmm0
    inc ecx ; cmp ecx, 8 ; jb .Lbm_mlp
    vmovss [r15 + V_NZ_S], xmm8 ; vmovss [r15 + V_NZ_S + 4], xmm9
    vmovaps ymm0, [rsp + 32]
    vaddps ymm14, ymm14, ymm0 ; vaddps ymm15, ymm15, ymm0
.Lbm_st:
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm15
    jmp .Los_done

/* ================================================================== */
/* TEX 8: Breathy Concert Flute (Chebyshev Jet + Chiff + 2-Mode SVF)  */
/* ================================================================== */
.Los_flute:
    /* Advance sub-block ramps: env_s, dp_s, fp_s; read tenv_s */
    vmovss xmm4, [r14 + VR_FL_ENV_S] ; vaddss xmm4, xmm4, [r14 + VR_FL_ENV_ST8] ; vmovss [r14 + VR_FL_ENV_S], xmm4
    vmovss xmm5, [r14 + VR_FL_DP_S]  ; vaddss xmm5, xmm5, [r14 + VR_FL_DP_ST8]  ; vmovss [r14 + VR_FL_DP_S], xmm5
    vmovss xmm6, [r14 + VR_FL_P_S]   ; vaddss xmm6, xmm6, [r14 + VR_FL_P_ST8]   ; vmovss [r14 + VR_FL_P_S], xmm6
    vmovss xmm7, [r14 + VR_P2_TENV_S]
    /* Update VR_P2_TENV_S for next sub-block */
    lea r10, [r15 + 256]               /* voice + 384 */
    vmulss xmm0, xmm7, [r10 + P2_VF_TRANS_R8] ; vmovss [r14 + VR_P2_TENV_S], xmm0

    /* 55ms onset lag tracker */
    vmovss xmm0, [r15 + V_FL_ENV_SLOW]
    vsubss xmm1, xmm4, xmm0 ; vfmadd231ss xmm0, xmm1, [rip + p2_fc_0030257]
    vmovss [r15 + V_FL_ENV_SLOW], xmm0
    vsubss xmm1, xmm4, xmm0 ; vmaxss xmm1, xmm1, [rbp - 124] /* onset_chiff */

    vmovss xmm8, [rbp - 108] ; vmovss xmm2, [r15 + V_VEL]
    vfmadd231ss xmm8, xmm2, [rbp - 92] /* vel_c */
    vmulss xmm9, xmm8, xmm8                  /* vel_c2 */

    /* chiff_h2 = min(1.0, (0.95*tenv_s + 1.50*onset_chiff) * vel_c2) */
    vmulss xmm0, xmm7, [rbp + 36] ; vfmadd231ss xmm0, xmm1, [rbp + 96]
    vmulss xmm0, xmm0, xmm9 ; vminss xmm10, xmm0, [rbp - 128] /* chiff_h2 */

    /* edge_env = tenv_s^3 * vel_c2 */
    vmulss xmm11, xmm7, xmm7 ; vmulss xmm11, xmm11, xmm7 ; vmulss xmm11, xmm11, xmm9

    /* reg_warm = clamp(1.08 - 10.5 * max(0, dt1 - 0.006), 0.32, 1.0) */
    vmovss xmm12, [r14 + VR_DT1]
    vsubss xmm0, xmm12, [rip + p2_fc_006] ; vmaxss xmm0, xmm0, [rbp - 124]
    vmovss xmm1, [rip + p2_fc_108] ; vfnmadd231ss xmm1, xmm0, [rip + p2_fc_1050]
    vmaxss xmm1, xmm1, [rbp + 28] ; vminss xmm13, xmm1, [rbp - 128] /* reg_warm */

    /* Chebyshev b2, b3, b4, norm_jet (with vel>64 breath-pressure overblow bloom!) */
    vmovss xmm7, [rip + dsp_swell_cur] ; vmulss xmm7, xmm7, [rbp - 108] ; vaddss xmm7, xmm7, [r15 + V_VEL]
    vsubss xmm7, xmm7, [rbp - 120] ; vmaxss xmm7, xmm7, [rbp - 124] /* v_ov */
    vmaxss xmm7, xmm7, [rip + p2_fl_ov_min]   /* a soft flute keeps its overtones: breath pressure alone thins them ~10 dB */
    vmovss xmm0, [rbp - 128]
    cmp DWORD PTR [rbx + PO_WAVE1], 6 ; jne .Lfl_wa ; vmovss xmm0, [rbp + 12]
.Lfl_wa:
    vmulss xmm14, xmm6, xmm6           /* p2 */
    /* b2 = (0.34+1.15*v_ov)*w_asym*fp_s*(0.45+0.55*fp_s)*reg_warm*nyq(2*dt1,0.36,0.44) */
    vmovss xmm1, [rip + p2_fc_34] ; vfmadd231ss xmm1, xmm7, [rip + p2_fl_v_ov_b2]
    vmulss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm6
    vmovss xmm2, [rbp - 112] ; vfmadd231ss xmm2, xmm6, [rbp - 100] ; vmulss xmm1, xmm1, xmm2
    vmulss xmm1, xmm1, xmm13
    vaddss xmm3, xmm12, xmm12
    vmovss xmm2, [rbp - 64] ; vsubss xmm2, xmm2, xmm3 ; vmulss xmm2, xmm2, [rbp + 104]
    vmaxss xmm2, xmm2, [rbp - 124] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm1, xmm1, xmm2 ; vmulss xmm2, xmm13, [rbp + 96] ; vminss xmm2, xmm2, [rbp - 128] /* thinner still above C5 */ ; vmovss [rsp + 200], xmm2
    vmulss xmm1, xmm1, xmm2 ; vmovss [rsp + 160], xmm1 /* b2 */

    /* b3 = (0.22+1.15*v_ov)*p2*(0.40+0.60*fp_s)*reg_warm*nyq(3*dt1,0.36,0.44) */
    vmovss xmm2, [rbp + 92] ; vfmadd231ss xmm2, xmm7, [rip + p2_fl_v_ov_b2] ; vmulss xmm2, xmm2, xmm14
    vmovss xmm3, [rbp - 84] ; vfmadd231ss xmm3, xmm6, [rbp + 4] ; vmulss xmm2, xmm2, xmm3
    vmulss xmm2, xmm2, xmm13
    vmulss xmm3, xmm12, [rbp - 32]
    vmovss xmm0, [rbp - 64] ; vsubss xmm0, xmm0, xmm3 ; vmulss xmm0, xmm0, [rbp + 104]
    vmaxss xmm0, xmm0, [rbp - 124] ; vminss xmm0, xmm0, [rbp - 128]
    vmulss xmm2, xmm2, xmm0 ; vmulss xmm2, xmm2, xmm13 ; vmovss [rsp + 164], xmm2 /* b3 */

    /* b4 = (0.065+0.45*v_ov)*p2*fp_s*reg_warm*nyq(4*dt1,0.34,0.42) */
    vmovss xmm3, [rip + p2_fc_065] ; vfmadd231ss xmm3, xmm7, [rip + p2_fl_v_ov_b4]
    vmulss xmm3, xmm3, xmm14 ; vmulss xmm3, xmm3, xmm6 ; vmulss xmm3, xmm3, xmm13
    vmulss xmm0, xmm12, [rip + p2_v_4]
    vmovss xmm4, [rbp - 4] ; vsubss xmm4, xmm4, xmm0 ; vmulss xmm4, xmm4, [rbp + 104]
    vmaxss xmm4, xmm4, [rbp - 124] ; vminss xmm4, xmm4, [rbp - 128]
    vmulss xmm3, xmm3, xmm4 ; vmulss xmm3, xmm3, xmm13 ; vmovss [rsp + 168], xmm3 /* b4 */

    /* Below loud, real players have less octave up to C5, and more of partials 3 and 4 from C5 up */
    vmovss xmm14, [rip + p2_fl_sft] ; vsubss xmm14, xmm14, [r15 + V_VEL] ; vmaxss xmm14, xmm14, [rbp - 124]
    vmulss xmm0, xmm14, [rip + fe_3] ; vminss xmm0, xmm0, [rbp - 128]                   /* 1 for soft and medium */
    vmulss xmm14, xmm14, [rip + fc_1_5]                                                    /* 1 for soft, 0.5 for medium */
    vsubss xmm4, xmm12, [rip + p2_fl_sft + 8] ; vmulss xmm4, xmm4, [rip + p2_fl_sft + 12] ; vmaxss xmm4, xmm4, [rbp - 124]
    vsubss xmm7, xmm4, [rbp - 128] ; vmulss xmm7, xmm7, [rbp - 112] ; vmaxss xmm7, xmm7, [rbp - 124] ; vminss xmm7, xmm7, [rbp - 128]     /* 0 at C5, 1 from B5 up */
    vminss xmm4, xmm4, [rbp - 128] ; vmulss xmm0, xmm0, xmm4                              /* 0 at D4, 1 from C5 up */
    vmulss xmm4, xmm2, [rip + p2_fl_sft + 16] ; vfmadd231ss xmm2, xmm4, xmm0 ; vmulss xmm4, xmm14, xmm7 ; vfmadd231ss xmm2, xmm2, xmm4 ; vmovss [rsp + 164], xmm2
    vmulss xmm4, xmm3, [rip + p2_fl_sft + 20] ; vfmadd231ss xmm3, xmm4, xmm0 ; vmovss [rsp + 168], xmm3
    vfnmadd231ss xmm14, xmm14, xmm7 ; vmulss xmm14, xmm14, [rip + p2_fl_sft + 4] ; vfnmadd231ss xmm1, xmm1, xmm14 ; vmovss [rsp + 160], xmm1

    mov eax, [rip + dsp_reed] ; dec eax ; cmp eax, 5 ; ja .Lfl_nr ; inc eax
    shl eax, 4 ; lea rcx, [rip + p2_reed - 16] ; add rcx, rax
    vmovss xmm1, [rcx] ; vmovss xmm2, [rcx + 4] ; vmovss xmm3, [rcx + 8]
    cmp eax, 3 * 16 ; jb 1f ; cmp eax, 4 * 16 ; ja 1f   /* sax and tuba blown harder are brighter: partials x 2 v^2 */
    vmovss xmm7, [r15 + V_VEL] ; vmulss xmm7, xmm7, xmm7 ; vaddss xmm7, xmm7, xmm7
    vmulss xmm1, xmm1, xmm7 ; vmulss xmm2, xmm2, xmm7 ; vmulss xmm3, xmm3, xmm7
1:  cmp eax, 16 ; jne 1f                               /* an oboe blown harder than medium brightens; softer it stays as it was */
    vmovss xmm7, [r15 + V_VEL] ; vsubss xmm7, xmm7, [rip + p2_loud] ; vmaxss xmm7, xmm7, [rbp - 124] ; vmulss xmm7, xmm7, [rip + p2_loud + 8] ; vaddss xmm7, xmm7, [rbp - 128]
    vmulss xmm1, xmm1, xmm7 ; vmulss xmm2, xmm2, xmm7 ; vmulss xmm3, xmm3, xmm7
1:  vmovss [rsp + 160], xmm1 ; vmovss [rsp + 164], xmm2 ; vmovss [rsp + 168], xmm3
.Lfl_nr:
    /* norm_jet = 1 / (1 + 0.38*b2 + 0.30*b3 + 0.20*b4) */
    vmovss xmm0, [rbp - 128]
    vfmadd231ss xmm0, xmm1, [rip + p2_fc_38]
    vfmadd231ss xmm0, xmm2, [rbp - 96]
    vfmadd231ss xmm0, xmm3, [rbp + 44]
    vmovss xmm4, [rbp - 128] ; vdivss xmm4, xmm4, xmm0 ; vmovss [rsp + 172], xmm4

    /* Overblown H2 chiff: dt_ch = min(0.45, dt1*(2 + 0.011*chiff_h2)) */
    vmovss xmm0, [rbp + 64] ; vfmadd231ss xmm0, xmm10, [rbp + 116]
    vmulss xmm0, xmm0, xmm12 ; vminss xmm0, xmm0, [rbp - 112] ; vmovss [rsp + 176], xmm0
    vmovss xmm1, [rbp - 112] ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, [rip + p2_fc_14286]
    vmaxss xmm1, xmm1, [rbp - 124] ; vminss xmm1, xmm1, [rbp - 128]
    vmulss xmm1, xmm1, xmm10 ; vmulss xmm1, xmm1, [rbp - 36] ; vmovss [rsp + 180], xmm1 /* g_ch2 */

    /* Air gains */
    vsubss xmm0, xmm12, [rip + p2_fc_0065] ; vmaxss xmm0, xmm0, [rbp - 124]
    vmovss xmm1, [rbp - 128] ; vfnmadd231ss xmm1, xmm0, [rip + p2_fc_42_f]
    vmaxss xmm1, xmm1, [rbp + 72] ; vminss xmm1, xmm1, [rbp - 128] /* hi_nz */
    vmovss xmm2, [rbp - 4] ; vfmadd231ss xmm2, xmm8, [rip + p2_fc_58]
    vmovss xmm3, [rbp - 128]  ; vfmadd231ss xmm3, xmm5, [rbp - 116]
    vmulss xmm2, xmm2, xmm3 ; vmulss xmm2, xmm2, [rbx + PO_NOISE_G]
    vmulss xmm0, xmm2, [rip + p2_fl_hiss] ; vmovss [rsp + 196], xmm0 ; vmulss xmm2, xmm2, xmm1 /* breath_base */
    vmulss xmm3, xmm11, [rbx + PO_TRANS_G] ; vmulss xmm3, xmm3, [rip + p2_fc_240]
    vfmadd231ss xmm3, xmm2, [rbp - 12] ; vmulss xmm3, xmm3, xmm1 /* edge_burst */
    vmulss xmm0, xmm2, [rip + p2_fc_19] ; vmovss [rsp + 184], xmm0 /* air_bore_g */
    vmovss xmm7, [rip + dsp_swell_cur] ; vmulss xmm7, xmm7, [rbp - 108] ; vaddss xmm7, xmm7, [r15 + V_VEL]
    vsubss xmm7, xmm7, [rbp - 120] ; vmaxss xmm7, xmm7, [rbp - 124]   /* v_ov: edge air comes only with force */
    vmovss xmm0, [rbp - 92] ; vfmadd231ss xmm0, xmm7, [rip + p2_fl_v_ov_air]
    vmulss xmm0, xmm0, xmm3 ; vmovss [rsp + 188], xmm0 /* air_edge_g */
    vmulss xmm0, xmm3, [rbp - 80] ; vmovss [rsp + 192], xmm0 /* air_side_g */

    cmp DWORD PTR [rip + dsp_reed], 0 ; je .Lfl_nr3         /* little air escapes a reed */
    .irp o, 184, 188, 192, 196
    vmovss xmm0, [rsp + \o] ; vmulss xmm0, xmm0, [rbp - 116] ; vmovss [rsp + \o], xmm0
    .endr
.Lfl_nr3:
    /* BP1 & BP2 TPT-SVF coeffs */
    vmulss xmm14, xmm12, [rbp + 8] /* f_inst */
    vaddss xmm0, xmm14, xmm14 ; vmaxss xmm0, xmm0, [rip + p2_fc_480] ; vminss xmm0, xmm0, [rip + p2_fc_5400]
    vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x ; vmovaps xmm4, xmm0 /* g1 */
    vmovss xmm0, [rip + p2_fc_1900] ; vfmadd231ss xmm0, xmm14, [rbp - 72]
    vmaxss xmm0, xmm0, [rip + p2_fc_2100] ; vminss xmm0, xmm0, [rip + p2_fc_5200]
    vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x /* g2 */
    vunpcklps xmm4, xmm4, xmm0         /* [g1, g2] */
    vmovq xmm5, QWORD PTR [rip + p2_fc_fl_k12] /* [k1, k2] */
    vaddps xmm6, xmm4, xmm5 ; vfmadd213ps xmm6, xmm4, [rip + v_one]
    vmovaps xmm10, [rip + v_one] ; vdivps xmm10, xmm10, xmm6 /* a1 = [a1_1, a1_2] */
    vmulps xmm11, xmm4, xmm10          /* a2 */
    vmulps xmm13, xmm4, xmm11          /* a3 */

    /* 1) 8-wide Chebyshev jet bore + chiff -> [rsp+0] (save across potential O2 wave8!) */
    vmovups ymm0, [r14 + VR_PH1_8] ; lea rdi, [rsp + 160] ; call .Lp2_cheb4 ; vmovaps ymm4, ymm0
    vmovss xmm7, [rip + p2_fl_hi] ; vfnmadd231ss xmm7, xmm12, [rip + p2_fl_hi + 4]
    vmaxss xmm7, xmm7, [rbp + 4] ; vminss xmm7, xmm7, [rip + p2_fl_hi + 8]
    mov eax, [rip + dsp_reed] ; dec eax ; cmp eax, 5 ; ja .Lfl_nr2 ; inc eax ; shl eax, 4 ; lea rcx, [rip + p2_reed - 4] ; vmovss xmm7, [rcx + rax]
    mov DWORD PTR [rsp + 180], 0      /* no overblown chiff */
    cmp eax, 16 ; jne .Lfl_nr2                  /* a loud oboe: its upper partials stop falling away */
    vmovss xmm8, [r15 + V_VEL] ; vsubss xmm8, xmm8, [rip + p2_loud] ; vmaxss xmm8, xmm8, [rbp - 124] ; vfmadd231ss xmm7, xmm8, [rip + p2_ob_hi]
.Lfl_nr2:
    vmulss xmm8, xmm7, [rsp + 168] ; call .Lp2_cheb_hi
    vbroadcastss ymm1, [rsp + 172] ; vmulps ymm4, ymm4, ymm1

    lea rdi, [r15 + V_FL_CHIFF_PH] ; vmovss xmm0, [rsp + 176] ; call dsp_sin_ramp8
    vbroadcastss ymm1, [rsp + 180] ; vfmadd231ps ymm4, ymm0, ymm1
    vmovss xmm1, [rbx + PO_OSC1_G] ; vmulss xmm1, xmm1, [rip + p2_fc_136]
    vbroadcastss ymm1, xmm1 ; vmulps ymm14, ymm4, ymm1 /* ymm14 = tone */

    /* 2) Packed 2-lane SSE TPT-SVF embouchure air */
    call .Lwhite8 ; vmovaps [rsp + 64], ymm0
    vmovq xmm8, QWORD PTR [r15 + V_FL_BP_IC1]
    vmovq xmm9, QWORD PTR [r15 + V_FL_BP_IC2]
    vmovq xmm4, QWORD PTR [rip + p2_fc_fl_k12]
    vmovss xmm5, [rsp + 184] ; vmovss xmm6, [rsp + 188] ; vmovss xmm7, [rsp + 192]
    xor eax, eax
.Lfl_svf:
    vbroadcastss xmm0, [rsp + 64 + rax*4]
    vsubps xmm3, xmm0, xmm9
    vmulps xmm1, xmm10, xmm8 ; vfmadd231ps xmm1, xmm11, xmm3
    vmovaps xmm2, xmm9 ; vfmadd231ps xmm2, xmm11, xmm8 ; vfmadd231ps xmm2, xmm13, xmm3
    vaddps xmm0, xmm1, xmm1 ; vsubps xmm8, xmm0, xmm8
    vaddps xmm0, xmm2, xmm2 ; vsubps xmm9, xmm0, xmm9
    vmulps xmm1, xmm1, xmm4
    vshufps xmm2, xmm1, xmm1, 0x55
    vmulss xmm3, xmm1, xmm5 ; vfmadd231ss xmm3, xmm2, xmm6
    vsubss xmm12, xmm2, xmm1 ; vmulss xmm12, xmm12, xmm7
    vaddss xmm0, xmm3, xmm12 ; vmovss [rsp + rax*4], xmm0
    vsubss xmm0, xmm3, xmm12 ; vmovss [rsp + 32 + rax*4], xmm0
    inc eax ; cmp eax, 8 ; jb .Lfl_svf
    vmovq QWORD PTR [r15 + V_FL_BP_IC1], xmm8
    vmovq QWORD PTR [r15 + V_FL_BP_IC2], xmm9

    vaddps ymm15, ymm14, [rsp + 32]    /* preR = tone + airR */
    vaddps ymm14, ymm14, [rsp]         /* preL = tone + airL */

    vmovss xmm0, [rbx + PO_OSC2_G] ; vmulss xmm0, xmm0, [rbp - 96] ; call .Lp2_mix_o2
    vmovss xmm0, [rbx + PO_SUB_G]  ; vmulss xmm0, xmm0, [rbp + 92] ; vmulss xmm0, xmm0, [rsp + 200] ; call .Lp2_mix_sub
.Lfl_st:
    call .Lwhite8 ; vbroadcastss ymm1, [rsp + 196]
    vmulps ymm0, ymm0, ymm1 ; vmovups [rsp], ymm0
    vmovss xmm2, [r15 + V_NZ_S] ; vmovss xmm4, [rip + p2_fl_hiss + 4] ; vmovss xmm3, [r15 + V_VEL] ; vfmadd231ss xmm4, xmm3, [rip + p2_fl_hiss + 8] ; mov rax, [rsp + 240] ; lea rax, [rax + r13*4] ; xor ecx, ecx
.Lfl_hs:                                           /* breath gets weaker with frequency */
    vmovss xmm0, [rsp + rcx*4] ; vsubss xmm0, xmm0, xmm2 ; vfmadd231ss xmm2, xmm0, xmm4 ; vmovss [rax + rcx*4], xmm2
    inc ecx ; cmp ecx, 8 ; jb .Lfl_hs
    vmovss [r15 + V_NZ_S], xmm2
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm15
    jmp .Los_done

/* ================================================================== */
/* TEX 9: Cathedral Pipe Organ (8' Core + 5 Independent Ranks + Puff) */
/* ================================================================== */
.Los_organ:
    vmovss xmm4, [r14 + VR_ORG_ENV_S] ; vaddss xmm4, xmm4, [r14 + VR_ORG_ENV_ST8] ; vmovss [r14 + VR_ORG_ENV_S], xmm4
    vmovss xmm5, [r14 + VR_P2_TENV_S]
    lea r10, [r15 + 256]
    vmulss xmm0, xmm5, [r10 + P2_VF_TRANS_R8] ; vmovss [r14 + VR_P2_TENV_S], xmm0

    /* 32ms chiff onset lag & 42ms 16' Bourdon speech lag */
    vmovss xmm0, [r15 + V_ORG_ENV_SLOW]
    vsubss xmm1, xmm4, xmm0 ; vfmadd231ss xmm0, xmm1, [rip + p2_fc_005195]
    vmovss [r15 + V_ORG_ENV_SLOW], xmm0
    vsubss xmm1, xmm4, xmm0 ; vmaxss xmm1, xmm1, [rbp - 124] /* onset_c */
    vmulss xmm2, xmm4, [rip + p2_fc_6] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm2, xmm2, xmm5 ; vmulss xmm2, xmm2, [rbp - 100]
    vfmadd231ss xmm2, xmm1, [rip + p2_fc_240] ; vminss xmm6, xmm2, [rbp - 128] /* chiff_e */

    vmovss xmm7, [r15 + V_ORG_SUB_LAG]
    vmovss xmm0, [rbp - 128] ; vsubss xmm0, xmm0, xmm7
    vfmadd231ss xmm7, xmm0, [rip + p2_fc_003960] ; vmovss [r15 + V_ORG_SUB_LAG], xmm7

    vmovss xmm8, [rbx + PO_ORG_REG]    /* reg */
    vmovss xmm9, [rbp - 52] ; vmovss xmm0, [rbx + PO_ORG_MIX]
    vfmadd231ss xmm9, xmm0, [rip + p2_fc_90] /* mix_pull */
    vxorps xmm10, xmm10, xmm10
    cmp DWORD PTR [rbx + PO_WAVE1], 3 ; jne .Lorg_nr ; vmovss xmm10, [rbp - 128] /* is_reed */
.Lorg_nr:
    vmovss xmm12, [r14 + VR_DT1]

    /* Compute 5-rank dt_r[0..4] -> [rsp+64..80] */
    vmovss xmm11, [r15 + V_ORG_DET_JIT] /* jit */
    /* r0: 16' = dt1 * rat[0] * (1 - jit) */
    vmovss xmm0, [rbp - 128] ; vsubss xmm0, xmm0, xmm11
    vmulss xmm0, xmm0, [rip + p2_tbl_org_rat] ; vmulss xmm0, xmm0, xmm12 ; vmovss [rsp + 64], xmm0
    /* r1: 8'b = dt1 * rat[1] * (1 + jit) */
    vmovss xmm0, [rbp - 128] ; vaddss xmm0, xmm0, xmm11
    vmulss xmm0, xmm0, [rip + p2_tbl_org_rat + 4] ; vmulss xmm0, xmm0, xmm12 ; vmovss [rsp + 68], xmm0
    /* r2: 4' = dt1 * rat[2] * (1 - 1.2*jit) * (1 + 0.005*chiff_e) */
    vmovss xmm0, [rbp - 128] ; vfnmadd231ss xmm0, xmm11, [rip + p2_fc_120]
    vmovss xmm1, [rbp - 128] ; vfmadd231ss xmm1, xmm6, [rip + p2_fc_005]
    vmulss xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rip + p2_tbl_org_rat + 8] ; vmulss xmm0, xmm0, xmm12 ; vmovss [rsp + 72], xmm0
    /* r3: 2-2/3' = dt1 * rat[3] * (1 + 1.4*jit) * (1 + 0.007*chiff_e) */
    vmovss xmm0, [rbp - 128] ; vfmadd231ss xmm0, xmm11, [rip + p2_fc_140]
    vmovss xmm1, [rbp - 128] ; vfmadd231ss xmm1, xmm6, [rip + p2_fc_007]
    vmulss xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rip + p2_tbl_org_rat + 12] ; vmulss xmm0, xmm0, xmm12 ; vmovss [rsp + 76], xmm0
    /* r4: 2' = dt1 * rat[4] * (1 - 1.5*jit) */
    vmovss xmm0, [rbp - 128] ; vfnmadd231ss xmm0, xmm11, [rbp + 96]
    vmulss xmm0, xmm0, [rip + p2_tbl_org_rat + 16] ; vmulss xmm0, xmm0, xmm12 ; vmovss [rsp + 80], xmm0

    /* Stop gains & Nyquist tapers -> gL_r[0..4] ([rsp+96]), gR_r[0..4] ([rsp+128]) */
    vmulss xmm13, xmm12, [rbp + 8] /* f_inst */
    vsubss xmm0, xmm13, [rip + p2_fc_150_f] ; vmulss xmm0, xmm0, [rip + p2_fc_inv180]
    vmaxss xmm0, xmm0, [rbp - 124] ; vminss xmm14, xmm0, [rbp - 128] /* st_w */

    /* g_16 (mono) */
    vsubss xmm0, xmm12, [rbp + 100] ; vmaxss xmm0, xmm0, [rbp - 124]
    vmovss xmm1, [rbp - 128] ; vfnmadd231ss xmm1, xmm0, [rbp - 28]
    vmaxss xmm1, xmm1, [rbp - 112] ; vminss xmm1, xmm1, [rbp - 128]
    vmovss xmm0, [rip + p2_tbl_org_base] ; vfmadd231ss xmm0, xmm8, [rip + p2_tbl_org_slope]
    vmovss xmm2, [rbx + PO_SUB_G] ; vsubss xmm2, xmm2, [rip + p2_org_16] ; vmulss xmm2, xmm2, [rip + p2_org_16 + 4]   /* PR_SUB draws the 16' stop: 0 off, 21 up full */
    vmaxss xmm2, xmm2, [rbp - 124] ; vminss xmm2, xmm2, [rbp - 128] ; vmulss xmm0, xmm0, xmm2
    vmulss xmm0, xmm0, xmm7 ; vmulss xmm0, xmm0, xmm1
    vmovss xmm2, [rsp + 64] ; call .Lp2_nyq45
    vmulss xmm0, xmm0, xmm2 ; vmovss [rsp + 96], xmm0 ; vmovss [rsp + 128], xmm0

    /* g_8 (core -> [rsp+160]) & g_8b (celeste) */
    vmovss xmm3, [rip + p2_tbl_org_base + 4] ; vfmadd231ss xmm3, xmm8, [rip + p2_tbl_org_slope + 4]
    vmovss [rsp + 160], xmm3
    vmovss xmm0, [rbp + 56] ; vmovss xmm1, [rbx + PO_DET] ; vfmadd231ss xmm0, xmm1, [rbp + 108]
    vmulss xmm0, xmm0, xmm3
    vmovss xmm2, [rsp + 68] ; call .Lp2_nyq45 ; vmulss xmm0, xmm0, xmm2
    vmulss xmm1, xmm14, [rbp - 8]
    vmovss xmm2, [rbp - 128] ; vsubss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 100], xmm2
    vmovss xmm2, [rbp - 128] ; vaddss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 132], xmm2

    /* g_4 */
    vmovss xmm0, [rip + p2_tbl_org_base + 8] ; vfmadd231ss xmm0, xmm8, [rip + p2_tbl_org_slope + 8]
    vmulss xmm0, xmm0, xmm9 ; vfmadd231ss xmm0, xmm6, [rip + p2_fc_34]
    vmovss xmm2, [rsp + 72] ; call .Lp2_nyq45 ; vmulss xmm0, xmm0, xmm2
    vmulss xmm1, xmm14, [rbp - 56]
    vmovss xmm2, [rbp - 128] ; vaddss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 104], xmm2
    vmovss xmm2, [rbp - 128] ; vsubss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 136], xmm2

    /* g_223 */
    vmovss xmm0, [rip + p2_tbl_org_base + 12] ; vfmadd231ss xmm0, xmm8, [rip + p2_tbl_org_slope + 12]
    vmulss xmm0, xmm0, xmm9
    vmovss xmm1, [rbp - 128] ; vfmadd231ss xmm1, xmm10, [rbp - 100] ; vmulss xmm0, xmm0, xmm1
    vfmadd231ss xmm0, xmm6, [rbp - 4]
    vmovss xmm2, [rsp + 76] ; call .Lp2_nyq45 ; vmulss xmm0, xmm0, xmm2
    vmulss xmm1, xmm14, [rbp - 80]
    vmovss xmm2, [rbp - 128] ; vsubss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 108], xmm2
    vmovss xmm2, [rbp - 128] ; vaddss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 140], xmm2

    /* g_2 */
    vmovss xmm0, [rip + p2_tbl_org_base + 16] ; vfmadd231ss xmm0, xmm8, [rip + p2_tbl_org_slope + 16]
    vmulss xmm0, xmm0, xmm9
    vmovss xmm1, [rbp - 128] ; vfmadd231ss xmm1, xmm10, [rbp - 116] ; vmulss xmm0, xmm0, xmm1
    vfmadd231ss xmm0, xmm6, [rbp + 0]
    vmovss xmm2, [rsp + 80] ; call .Lp2_nyq45 ; vmulss xmm0, xmm0, xmm2
    vmulss xmm1, xmm14, [rbp - 20]
    vmovss xmm2, [rbp - 128] ; vaddss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 112], xmm2
    vmovss xmm2, [rbp - 128] ; vsubss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, xmm0 ; vmovss [rsp + 144], xmm2

    /* p8_h2, p8_h3, p8_h4, p4_h2 -> [rsp+164..176] */
    vmovss xmm0, [rip + p2_fc_26] ; vfmadd231ss xmm0, xmm8, [rip + p2_fc_18]
    vmovss xmm1, [rbp - 128]  ; vfnmadd231ss xmm1, xmm10, [rbp - 116] ; vmulss xmm0, xmm0, xmm1
    vaddss xmm2, xmm12, xmm12
    call .Lp2_nyq44
    vmulss xmm0, xmm0, xmm3 ; vmovss [rsp + 164], xmm0

    vmovss xmm0, [rbp - 80] ; vfmadd231ss xmm0, xmm8, [rbp - 20]
    vfmadd231ss xmm0, xmm10, [rbp + 44]
    vmulss xmm2, xmm12, [rbp - 32]
    call .Lp2_nyq44
    vmulss xmm0, xmm0, xmm3 ; vmovss [rsp + 168], xmm0

    vmovss xmm0, [rbp - 60] ; vfmadd231ss xmm0, xmm8, [rbp - 8]
    vmulss xmm2, xmm12, [rip + p2_v_4]
    vmovss xmm3, [rbp - 4] ; vsubss xmm3, xmm3, xmm2 ; vmulss xmm3, xmm3, [rbp + 104]
    vmaxss xmm3, xmm3, [rbp - 124] ; vminss xmm3, xmm3, [rbp - 128]
    vmulss xmm0, xmm0, xmm3 ; vmovss [rsp + 172], xmm0

    vmovss xmm0, [rbp - 20] ; vfmadd231ss xmm0, xmm8, [rbp - 80]
    call .Lp2_nyq44
    vmulss xmm0, xmm0, xmm3 ; vmovss [rsp + 176], xmm0

    /* Puff SVF params, once per block: f_puff = clamp(950 + 2.8*f_inst, 1400, 5200) -> [rsp+180..192] */
    test r13d, r13d ; jnz .Lorg_pfk
    vmovss xmm0, [rip + p2_fc_950] ; vfmadd231ss xmm0, xmm13, [rip + p2_fc_280]
    vmaxss xmm0, xmm0, [rip + p2_fc_1400] ; vminss xmm0, xmm0, [rip + p2_fc_5200]
    vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x
    vmovss xmm1, [rip + p2_fc_3125]
    call .Ltpt_svf_coef ; vmovss [rsp + 180], xmm3 ; vmovss [rsp + 184], xmm4 ; vmovss [rsp + 188], xmm5
.Lorg_pfk:

    vsubss xmm0, xmm12, [rip + p2_fc_012] ; vmaxss xmm0, xmm0, [rbp - 124]
    vmovss xmm1, [rbp - 128] ; vfnmadd231ss xmm1, xmm0, [rip + p2_fc_35_f]
    vmaxss xmm1, xmm1, [rbp + 100] ; vminss xmm1, xmm1, [rbp - 128]
    vmovss xmm2, [rbp - 100] ; vmovss xmm3, [r15 + V_VEL] ; vfmadd231ss xmm2, xmm3, [rbp - 112]
    vmulss xmm2, xmm2, xmm6 ; vmulss xmm2, xmm2, [rbx + PO_TRANS_G] ; vmulss xmm2, xmm2, [rip + p2_fc_240]
    vmovss xmm3, [rbx + PO_NOISE_G] ; vfmadd231ss xmm2, xmm3, [rbp - 60]
    vmulss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, [rip + p2_fc_3125] ; vmovss [rsp + 192], xmm2 /* puff_g*kp */

    /* Registration: a soft cue is one stopped 8' flute, a big one (osc2 mix above ~120) the principal chorus.
       As in recorded choruses the octave ranks stand level with the 8' and the quint stays far below. */
    vmovss xmm0, [rbx + PO_ORG_MIX] ; vsubss xmm0, xmm0, [rip + p2_mxt_k] ; vmulss xmm0, xmm0, [rip + p2_mxt_k + 4]
    vminss xmm0, xmm0, [rbp - 128] ; vmaxss xmm0, xmm0, [rbp - 124] ; vmovss [rsp + 196], xmm0
    vbroadcastss ymm0, xmm0 ; vbroadcastss ymm1, xmm6
    vmovups ymm2, [rip + p2_org_rk_s] ; vfmadd231ps ymm2, ymm0, [rip + p2_org_rk_f] ; vfmadd231ps ymm2, ymm1, [rip + p2_org_rk_c]
    vmulps ymm3, ymm2, [rsp + 96] ; vmovaps [rsp + 96], ymm3 ; vmulps ymm3, ymm2, [rsp + 128] ; vmovaps [rsp + 128], ymm3
    vmovups xmm2, [rip + p2_org_h_s] ; vfmadd231ps xmm2, xmm0, [rip + p2_org_h_f]
    vmulps xmm2, xmm2, [rsp + 164] ; vmovups [rsp + 164], xmm2

    /* 1) Core 8' Principal Chebyshev H1..H4 */
    vmovups ymm0, [r14 + VR_PH1_8] ; lea rdi, [rsp + 164] ; call .Lp2_cheb4 ; vmovaps ymm4, ymm0
    /* Pipe harmonics H5..H12: wave2 sets their roll-off, reeds double them */
    vcvtsi2ss xmm7, xmm7, DWORD PTR [rbx + PO_WAVE2]
    vmovss xmm8, [rip + p2_org_hi] ; vfmadd231ss xmm8, xmm7, [rip + p2_org_hi + 4]   /* H5 gain */
    vfmadd231ss xmm8, xmm8, xmm10
    vmovss xmm1, [rsp + 196] ; vmovss xmm2, [rip + p2_org_h_s + 16] ; vfmadd231ss xmm2, xmm1, [rip + p2_org_h_f + 16] ; vmulss xmm8, xmm8, xmm2
    vmulss xmm7, xmm7, [rip + p2_org_hi + 8] ; vaddss xmm7, xmm7, [rip + p2_org_hi + 12]
    call .Lp2_cheb_hi
    vbroadcastss ymm1, [rsp + 160] ; vmulps ymm14, ymm4, ymm1
    vmovaps ymm15, ymm14

    /* 2) 5 independent pipe ranks */
    xor r12d, r12d
.Lorg_rk:
    lea rdi, [r15 + V_ORG_PH + r12*4]
    vmovss xmm0, [rsp + 64 + r12*4]
    call dsp_sin_ramp8
    cmp r12d, 2 ; jb .Lorg_n4                    /* 4', 2-2/3' and 2' pipes carry their own octave */
    vmovss xmm2, [rsp + 64 + r12*4] ; vaddss xmm2, xmm2, xmm2 ; call .Lp2_nyq44
    vmulss xmm2, xmm3, [rsp + 176] ; vbroadcastss ymm2, xmm2
    vmulps ymm1, ymm0, ymm0 ; vaddps ymm1, ymm1, ymm1 ; vsubps ymm1, ymm1, [rip + v_one]
    vfmadd231ps ymm0, ymm1, ymm2
.Lorg_n4:
    vbroadcastss ymm1, [rsp + 96 + r12*4]
    vbroadcastss ymm2, [rsp + 128 + r12*4]
    vfmadd231ps ymm14, ymm0, ymm1
    vfmadd231ps ymm15, ymm0, ymm2
    inc r12d ; cmp r12d, 5 ; jb .Lorg_rk

    /* Mixture: four small principal pipes per key, drawn by the big registrations (osc2 mix above ~120).
       The set breaks back an octave or a fifth lower every octave up, so its pitch stays near 0.4-4 kHz. */
    vmovss xmm0, [rsp + 196] ; vucomiss xmm0, [rbp - 124] ; jbe .Lorg_nmx
    cmp DWORD PTR [rbx + PO_CAT], 13 ; je .Lorg_nmx          /* a calliope has no mixture */
    vmulss xmm0, xmm0, [rip + p2_mxt_k + 8] ; vmovss [rsp + 196], xmm0
    movzx eax, BYTE PTR [r15 + V_NOTE] ; xor ecx, ecx ; sub eax, 36 ; cmovs eax, ecx
    mov ecx, 12 ; xor edx, edx ; div ecx ; mov ecx, 4 ; cmp eax, ecx ; cmova eax, ecx
    lea rcx, [rip + p2_mxt_rank] ; lea rsi, [rcx + rax*4]
    mov eax, [r15 + V_AGE] ; add eax, r13d ; vcvtsi2ss xmm0, xmm0, eax ; vbroadcastss ymm0, xmm0
    vaddps ymm0, ymm0, [rip + v_ramp07] ; vbroadcastss ymm1, [r15 + V_INC1] ; vmulps ymm0, ymm0, ymm1
    vmovaps [rsp], ymm0                               /* cycles of the 8' note since key-down */
    xor r12d, r12d
.Lorg_mx:
    movzx eax, BYTE PTR [rsi + r12] ; vcvtsi2ss xmm8, xmm8, eax
    lea rcx, [rip + p2_mxt_det] ; vbroadcastss ymm1, [rcx + r12*4]
    vmovaps ymm0, [rsp] ; vmulps ymm0, ymm0, ymm1 ; vaddps ymm0, ymm0, [r14 + VR_PH1_8]   /* detuned 8' phase */
    vbroadcastss ymm1, xmm8 ; vmulps ymm0, ymm0, ymm1 ; vbroadcastss ymm1, [rcx + r12*4 + 16] ; vaddps ymm0, ymm0, ymm1
    call dsp_sin8
    vmulss xmm8, xmm8, xmm12                          /* this pipe's phase increment */
    vaddps ymm9, ymm0, ymm0 ; vmulps ymm5, ymm9, ymm0 ; vsubps ymm5, ymm5, [rip + v_one]    /* T2 */
    vucomiss xmm8, [rip + p2_nyq_free + 4] ; ja .Lorg_mxn
    vbroadcastss ymm3, [rip + p2_mxt_k + 12] ; vmovaps ymm4, ymm0 ; vfmadd231ps ymm4, ymm5, ymm3   /* third partial below 0.36 fs: no taper */
    vfmsub213ps ymm5, ymm9, ymm0 ; vbroadcastss ymm3, [rip + p2_mxt_k + 16] ; vfmadd231ps ymm4, ymm5, ymm3
    jmp .Lorg_mxg
.Lorg_mxn:
    vmovaps xmm2, xmm8 ; call .Lp2_nyq45 ; vbroadcastss ymm4, xmm2 ; vmulps ymm4, ymm4, ymm0
    vaddss xmm2, xmm8, xmm8 ; call .Lp2_nyq44 ; vmulss xmm3, xmm3, [rip + p2_mxt_k + 12] ; vbroadcastss ymm3, xmm3
    vfmadd231ps ymm4, ymm5, ymm3
    vfmsub213ps ymm5, ymm9, ymm0                      /* T3 */
    vmulss xmm2, xmm8, [rbp - 32] ; call .Lp2_nyq44 ; vmulss xmm3, xmm3, [rip + p2_mxt_k + 16] ; vbroadcastss ymm3, xmm3
    vfmadd231ps ymm4, ymm5, ymm3
.Lorg_mxg:
    lea rcx, [rip + p2_mxt_pan]
    vmovss xmm1, [rsp + 196] ; vmulss xmm2, xmm1, [rcx + r12*4 + 4] ; vmulss xmm1, xmm1, [rcx + r12*4]
    vbroadcastss ymm1, xmm1 ; vbroadcastss ymm2, xmm2
    vfmadd231ps ymm14, ymm4, ymm1 ; vfmadd231ps ymm15, ymm4, ymm2
    inc r12d ; cmp r12d, 4 ; jb .Lorg_mx
.Lorg_nmx:

    vmovss xmm0, [rbx + PO_OSC1_G] ; vmovss xmm1, [rsp + 196] ; vmulss xmm1, xmm1, [rip + p2_org_out + 4] ; vaddss xmm1, xmm1, [rip + p2_org_out] ; vmulss xmm0, xmm0, xmm1 ; vbroadcastss ymm1, xmm0
    vmulps ymm14, ymm14, ymm1 ; vmulps ymm15, ymm15, ymm1

    /* 3) Narrowband wind-sheet air puff TPT-SVF */
    vmovaps xmm12, xmm1 ; call .Lwhite8 ; vmovaps xmm1, xmm12 ; vmovaps [rsp + 32], ymm0
    vmovss xmm4, [r15 + V_ORG_PUFF_IC1] ; vmovss xmm5, [r15 + V_ORG_PUFF_IC2]
    vmovss xmm6, [rsp + 180] ; vmovss xmm7, [rsp + 184] ; vmovss xmm8, [rsp + 188]
    vmovss xmm9, [rsp + 192]
    vmovups xmm10, [r15 + 256 + VO_WIND] ; vmovups xmm11, [rip + p2_org_wnd_c] ; vmovups xmm13, [rip + p2_org_wnd_g] ; vmulss xmm12, xmm1, [rip + p2_org_wnd]
    xor eax, eax
.Lorg_pf:
    vmovss xmm0, [rsp + 32 + rax*4] ; vsubss xmm3, xmm0, xmm5
    vmulss xmm1, xmm6, xmm4 ; vfmadd231ss xmm1, xmm7, xmm3
    vmovaps xmm2, xmm5 ; vfmadd231ss xmm2, xmm7, xmm4 ; vfmadd231ss xmm2, xmm8, xmm3
    vaddss xmm0, xmm1, xmm1 ; vsubss xmm4, xmm0, xmm4
    vaddss xmm0, xmm2, xmm2 ; vsubss xmm5, xmm0, xmm5
    vmulss xmm1, xmm1, xmm9
    vbroadcastss xmm0, [rsp + 32 + rax*4] ; vmulps xmm0, xmm0, xmm13 ; vfmadd213ps xmm10, xmm11, xmm0      /* wind */
    vhaddps xmm0, xmm10, xmm10 ; vhaddps xmm0, xmm0, xmm0 ; vfmadd231ss xmm1, xmm0, xmm12
    vmovss [rsp + rax*4], xmm1
    inc eax ; cmp eax, 8 ; jb .Lorg_pf
    vmovups [r15 + 256 + VO_WIND], xmm10
    vmovss [r15 + V_ORG_PUFF_IC1], xmm4 ; vmovss [r15 + V_ORG_PUFF_IC2], xmm5
    vaddps ymm14, ymm14, [rsp] ; vaddps ymm15, ymm15, [rsp]
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm15
    jmp .Los_done

/* ================================================================== */
/* TEX 14: Evolving Overtone Drone (W1 in {0,5,6} + 6-Partial Choir)  */
/* ================================================================== */
.Los_drone:
    /* st_d = clamp((dt1*48000 - 110)/150, 0, 1) -> [rsp+160] */
    vmovss xmm0, [r14 + VR_DT1] ; vmulss xmm0, xmm0, [rbp + 8]
    vsubss xmm0, xmm0, [rip + p2_fc_110] ; vmulss xmm0, xmm0, [rip + p2_fc_inv150]
    vmaxss xmm0, xmm0, [rbp - 124] ; vminss xmm0, xmm0, [rbp - 128]
    vmovss [rsp + 160], xmm0

    /* 1) O1 -> [rsp+0] (L), [rsp+32] (R) */
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Ldrn_o1w
    lea rdi, [r15 - V_BIAS] ; mov rsi, r14 ; lea rdx, [rsp] ; lea rcx, [rsp + 32]
    mov r8d, 1 ; vmovss xmm0, [rsp + 160] ; call dsp_phys2_ss_sub8
    jmp .Ldrn_o1_dn
.Ldrn_o1w:
    vmovups ymm0, [r14 + VR_PH1_8]
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1]
    mov eax, [rbx + PO_WAVE1] ; call dsp_wave8
    vmovaps [rsp], ymm0 ; vmovaps [rsp + 32], ymm0
.Ldrn_o1_dn:

    /* 2) 6-partial evolving harmonic choir (VP_DRN_PH @ voice+420..443) */
    mov eax, r13d ; shr eax, 3 ; vcvtsi2ss xmm0, xmm0, eax ; vbroadcastss ymm0, xmm0
    vmovups ymm1, [r14 + VR_DRN_W0] ; vfmadd231ps ymm1, ymm0, [r14 + VR_DRN_DW] /* w_cur */
    vbroadcastss ymm2, [r14 + VR_DT1] ; vmulps ymm2, ymm2, [rip + p2_tbl_drn_rat] /* dt_p */
    vmovaps [rsp + 64], ymm2
    vbroadcastss ymm3, [rbp - 64] ; vsubps ymm3, ymm3, ymm2
    vbroadcastss ymm4, [rip + p2_fc_14286] ; vmulps ymm3, ymm3, ymm4
    vxorps ymm5, ymm5, ymm5 ; vmaxps ymm3, ymm3, ymm5 ; vminps ymm3, ymm3, [rip + v_one]
    vmulps ymm1, ymm1, ymm3            /* g_p */
    vbroadcastss ymm6, [rsp + 160]     /* st_d */
    vmovaps ymm7, [rip + v_one]
    vmovaps ymm4, [rip + p2_tbl_drn_panl] ; vsubps ymm4, ymm4, ymm7 ; vfmadd213ps ymm4, ymm6, ymm7 ; vmulps ymm4, ymm4, ymm1
    vmovaps ymm5, [rip + p2_tbl_drn_panr] ; vsubps ymm5, ymm5, ymm7 ; vfmadd213ps ymm5, ymm6, ymm7 ; vmulps ymm5, ymm5, ymm1
    vmovaps [rsp + 96], ymm4           /* gL_p */
    vmovaps [rsp + 128], ymm5          /* gR_p */

    vxorps ymm14, ymm14, ymm14 ; vxorps ymm15, ymm15, ymm15
    lea r10, [r15 + 256 + VP_DRN_PH]   /* &VP_DRN_PH[0] */
    xor r12d, r12d
.Ldrn_ch:
    lea rdi, [r10 + r12*4] ; vmovss xmm0, [rsp + 64 + r12*4]
    call dsp_sin_ramp8
    vbroadcastss ymm1, [rsp + 96 + r12*4]
    vbroadcastss ymm2, [rsp + 128 + r12*4]
    vfmadd231ps ymm14, ymm0, ymm1
    vfmadd231ps ymm15, ymm0, ymm2
    inc r12d ; cmp r12d, 6 ; jb .Ldrn_ch

    /* Combine O1 + 1.60 * ov, scale by PO_OSC1_G -> ymm14/ymm15 */
    vbroadcastss ymm1, [rip + p2_fc_160]
    vfmadd213ps ymm14, ymm1, [rsp]
    vfmadd213ps ymm15, ymm1, [rsp + 32]
    vbroadcastss ymm1, [rbx + PO_OSC1_G]
    vmulps ymm14, ymm14, ymm1 ; vmulps ymm15, ymm15, ymm1

    /* 3) O2 (0.80 * PO_OSC2_G; smooth saw->sin AA fade when w2==2!) */
    vmovss xmm0, [rbx + PO_OSC2_G] ; vucomiss xmm0, [rbp - 124] ; jbe .Ldrn_no2
    lea rdi, [r15 + V_PH2] ; vmovss xmm0, [r14 + VR_DT2] ; call dsp_phase_ramp8
    vmovaps [rsp + 64], ymm0           /* save ph2_8 */
    vmovss xmm4, [r14 + VR_DT2]
    cmp DWORD PTR [rbx + PO_WAVE2], 2 ; jne .Ldrn_o2w
    vsubss xmm5, xmm4, [rip + p2_fc_016] ; vmulss xmm5, xmm5, [rip + p2_fc_55556]
    vmaxss xmm5, xmm5, [rbp - 124] ; vminss xmm5, xmm5, [rbp - 128]
    vucomiss xmm5, [rip + p2_fc_999] ; jb .Ldrn_o2b
    call dsp_sin8 ; jmp .Ldrn_o2m
.Ldrn_o2b:
    vmovss [rsp + 164], xmm5
    vbroadcastss ymm1, [r14 + VR_DT2] ; vbroadcastss ymm2, [r14 + VR_IDT2]
    mov eax, 2 ; call dsp_wave8
    vmovss xmm5, [rsp + 164] ; vucomiss xmm5, [rbp + 24] ; jbe .Ldrn_o2m
    vmovaps [rsp + 96], ymm0
    vmovaps ymm0, [rsp + 64] ; call dsp_sin8
    vmovaps ymm1, [rsp + 96] ; vsubps ymm0, ymm0, ymm1
    vbroadcastss ymm2, [rsp + 164] ; vfmadd231ps ymm1, ymm0, ymm2 ; vmovaps ymm0, ymm1
    jmp .Ldrn_o2m
.Ldrn_o2w:
    vbroadcastss ymm1, [r14 + VR_DT2] ; vbroadcastss ymm2, [r14 + VR_IDT2]
    mov eax, [rbx + PO_WAVE2] ; cmp eax, 5 ; jne .Ldrn_o2g ; mov eax, 2
.Ldrn_o2g: call dsp_wave8
.Ldrn_o2m:
    vmovss xmm1, [rbx + PO_OSC2_G] ; vmulss xmm1, xmm1, [rbp - 48] ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm14, ymm0, ymm1 ; vfmadd231ps ymm15, ymm0, ymm1
.Ldrn_no2:

    /* 4) Treble-tapered mono Sub */
    vmovss xmm0, [rbx + PO_SUB_G] ; vucomiss xmm0, [rbp - 124] ; jbe .Ldrn_nsb
    vmovss xmm1, [r14 + VR_DT1] ; vsubss xmm1, xmm1, [rip + p2_fc_018] ; vmaxss xmm1, xmm1, [rbp - 124]
    vmovss xmm2, [rbp - 128] ; vfnmadd231ss xmm2, xmm1, [rip + p2_fc_18_f]
    vmaxss xmm2, xmm2, [rbp + 0] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm0, xmm0, xmm2 ; call .Lp2_mix_sub
.Ldrn_nsb:

    /* 5) Silky 550..2400 Hz bowed-metal cathedral air sheen */
    vmovss xmm1, [r14 + VR_DT1] ; vsubss xmm1, xmm1, [rip + p2_fc_008] ; vmaxss xmm1, xmm1, [rbp - 124]
    vmovss xmm2, [rbp - 128] ; vfnmadd231ss xmm2, xmm1, [rip + p2_fc_45_f]
    vmaxss xmm2, xmm2, [rbp + 68] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm5, xmm2, [rbx + PO_NOISE_G] ; vmulss xmm5, xmm5, [rbp - 80]
    vucomiss xmm5, [rbp - 104] ; jbe .Ldrn_st
    call .Lwhite8 ; vmovaps [rsp + 64], ymm0
    vmovss xmm6, [r15 + V_NZ_S] ; vmovss xmm7, [r15 + V_NZ_S + 4]
    vmovss xmm8, [rip + p2_fc_0695] ; vmovss xmm9, [rip + p2_fc_27]
    xor eax, eax
.Ldrn_nz:
    vmovss xmm0, [rsp + 64 + rax*4]
    vsubss xmm1, xmm0, xmm6 ; vfmadd231ss xmm6, xmm1, xmm8 ; vsubss xmm0, xmm0, xmm6
    vsubss xmm1, xmm0, xmm7 ; vfmadd231ss xmm7, xmm1, xmm9
    vmulss xmm0, xmm7, xmm5 ; vmovss [rsp + 64 + rax*4], xmm0
    inc eax ; cmp eax, 8 ; jb .Ldrn_nz
    vmovss [r15 + V_NZ_S], xmm6 ; vmovss [r15 + V_NZ_S + 4], xmm7
    vaddps ymm14, ymm14, [rsp + 64] ; vaddps ymm15, ymm15, [rsp + 64]
.Ldrn_st:
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm15
    jmp .Los_done

/* ================================================================== */
/* TEX 4 (Sub Pulse) & TEX 13 (Warm Bass) — Strictly Mono E5          */
/* ================================================================== */
.Los_bass:
    cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lbs_held
    /* Plucked string: partials 1-4 as recorded, 5-12 falling away */
    vmovss xmm0, [rip + p2_bs_lo] ; vdivss xmm0, xmm0, [r14 + VR_DT1] ; vsubss xmm0, xmm0, [rip + p2_bs_lo + 4]
    vmaxss xmm0, xmm0, [rbp - 124] ; vminss xmm0, xmm0, [rbp - 128] ; vmovss [rsp], xmm0         /* 0 from C2 up, 1 from G1 down */
    vmovups ymm0, [r14 + VR_PH1_8] ; lea rdi, [rip + p2_bs_pk] ; cmp BYTE PTR [rip + dsp_guitar], 2 ; jne .Lp2bs_up ; lea rdi, [rip + p1_eb_pk]
.Lp2bs_up: call .Lp2_cheb4
    vmovss xmm12, [r14 + VR_DT1] ; vmovss xmm8, [rip + p2_bs_pk + 12] ; vmovss xmm7, [rip + p2_bs_pk + 16]
    vmovss xmm1, [rsp] ; vfmadd231ss xmm8, xmm8, xmm1 ; call .Lp2_cheb_hi
    vmovups ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vmovss xmm1, [rsp] ; vmulss xmm2, xmm1, [rip + p2_bs_lo + 8] ; vmulss xmm1, xmm1, [rip + p2_bs_lo + 12] ; vbroadcastss ymm2, xmm2 ; vbroadcastss ymm1, xmm1
    vmulps ymm3, ymm0, ymm0 ; vaddps ymm3, ymm3, ymm3 ; vsubps ymm3, ymm3, [rip + v_one]             /* partial 2 */
    vfmadd231ps ymm4, ymm3, ymm2 ; vfnmadd231ps ymm4, ymm0, ymm1 ; vmovaps ymm14, ymm4 ; jmp .Lbs_o1
.Lbs_held:
    /* 1) O1 */
    vmovups ymm0, [r14 + VR_PH1_8]
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1]
    mov eax, [rbx + PO_WAVE1] ; cmp eax, 5 ; jne .Lbs_w1 ; mov eax, 2
.Lbs_w1: call dsp_wave8 ; vmovaps ymm14, ymm0

    /* 2) Dynamic velocity+fenv H2/H3/H4 transformer warmth (Nyquist tapered!) */
    vmovss xmm4, [r14 + VR_P2_FENV_S]
    vmovss xmm5, [r15 + V_VEL]
    vmovss xmm6, [rbp - 100] ; vfmadd231ss xmm6, xmm4, [rbp - 112]
    vmovss xmm7, [rbp - 88] ; vfmadd231ss xmm7, xmm5, [rbp - 96]
    vmulss xmm6, xmm6, xmm7            /* dyn (H2, H3) */
    vmovss xmm7, [rbp + 4] ; vfmadd231ss xmm7, xmm5, [rbp - 84]
    vmulss xmm7, xmm7, xmm4            /* dyn4 (H4) */
    vmovss xmm8, [r14 + VR_DT1]
    xor r12d, r12d
.Lbs_ov:
    vmovss xmm0, [rbx + PO_OV_RAT + r12*4] ; vmulss xmm1, xmm0, xmm8
    vucomiss xmm1, [rbp - 112] ; jae .Lbs_ov_nx
    vmovss xmm2, [rbp - 112] ; vsubss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, [rbp - 44]
    vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm2, xmm2, [rbx + PO_OV_G + r12*4]
    cmp r12d, 2 ; je .Lbs_h4 ; vmulss xmm2, xmm2, xmm6 ; jmp .Lbs_hgo
.Lbs_h4: vmulss xmm2, xmm2, xmm7
.Lbs_hgo:
    vbroadcastss ymm9, xmm2
    vbroadcastss ymm0, xmm0 ; vmulps ymm0, ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vfmadd231ps ymm14, ymm0, ymm9
.Lbs_ov_nx:
    inc r12d ; cmp r12d, 3 ; jb .Lbs_ov

.Lbs_o1:
    vbroadcastss ymm1, [rbx + PO_OSC1_G] ; vmulps ymm14, ymm14, ymm1

    cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; je .Lbs_no2     /* one plucked string: no second oscillator, nothing an octave below */
    vmovss xmm0, [rbx + PO_OSC2_G] ; call .Lp2_mix_o2
    vmovss xmm0, [rbx + PO_SUB_G] ; call .Lp2_mix_sub
.Lbs_no2:

    /* 4) Attack Chest-Thump Glue (0.10 * sub_g * tenv * sin(ph1)) */
    vmovss xmm5, [r14 + VR_P2_TENV_S]
    lea r10, [r15 + 256]
    vmulss xmm0, xmm5, [r10 + P2_VF_TRANS_R8] ; vmovss [r14 + VR_P2_TENV_S], xmm0
    vmovss xmm4, [rbx + PO_SUB_G]
    vmulss xmm6, xmm4, xmm5 ; vmulss xmm6, xmm6, [rbp - 56]
    vucomiss xmm6, [rbp + 40] ; jbe .Lbs_nz
    vbroadcastss ymm6, xmm6
    vmovups ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vfmadd231ps ymm14, ymm0, ymm6

.Lbs_nz:
    vmovss xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, xmm5
    vmovss xmm1, [rbx + PO_NOISE_G] ; vmaxss xmm2, xmm0, xmm1
    vucomiss xmm2, [rbp - 104] ; jbe .Lbs_st
    vmovss xmm3, [rbp - 96] ; vmovss xmm4, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm4, [rbp - 88]
    vfmadd213ss xmm0, xmm3, xmm1 ; vbroadcastss ymm4, xmm0
    call .Lwhite8 ; vfmadd231ps ymm14, ymm0, ymm4
.Lbs_st:
    cmp DWORD PTR [rbx + PO_SUSTAIN], 0 ; jne .Lbs_stg
    vmovss xmm5, [r14 + VR_P2_TENV_S] ; vmulss xmm5, xmm5, [rip + p2_bs_th_g] ; vmulss xmm5, xmm5, [rbx + PO_OSC1_G]
    vmovss xmm0, [rip + p2_bs_th_dt] ; vdivss xmm0, xmm0, [r14 + VR_DT1] ; vminss xmm0, xmm0, [rbp - 128]
    vmulss xmm0, xmm0, xmm0 ; vmulss xmm5, xmm5, xmm0        /* the pull thumps the body; gone two octaves up, where the string is too short to move it */
    vbroadcastss ymm4, xmm5
    vmovss xmm1, [r15 + V_NZ_S] ; vbroadcastss ymm0, xmm1 ; vbroadcastss ymm2, [rip + p2_bs_th_f]
    vfmadd231ps ymm0, ymm2, [rip + v_ramp07] ; vfmadd231ss xmm1, xmm2, [rip + fc_8_f] ; vmovss [r15 + V_NZ_S], xmm1
    call dsp_sin8 ; vfmadd231ps ymm14, ymm0, ymm4
    vbroadcastss ymm0, [rip + p2_bs_pkg] ; vmulps ymm14, ymm14, ymm0
    /* The finger rubs the string as it lets go: noise that joins after the filter, so soft notes keep it */
    call .Lwhite8 ; vmovups [rsp], ymm0
    mov eax, [r15 + V_AGE] ; add eax, r13d ; vcvtsi2ss xmm4, xmm4, eax ; vmulss xmm4, xmm4, [rip + p2_bs_nz + 8] ; vfmadd213ss xmm4, xmm4, [rbp - 128]
    vmovss xmm5, [rip + p2_bs_nz] ; vmulss xmm5, xmm5, [rbx + PO_OSC1_G] ; vdivss xmm5, xmm5, xmm4
    vmovss xmm2, [r15 + V_NZ_S + 4] ; vmovss xmm3, [r15 + V_NZ_S + 8] ; vmovss xmm4, [rip + p2_bs_nz + 4]
    mov rax, [rsp + 240] ; lea rax, [rax + r13*4] ; xor ecx, ecx
.Lbs_fn:
    vmovss xmm0, [rsp + rcx*4] ; vsubss xmm0, xmm0, xmm2 ; vfmadd231ss xmm2, xmm0, xmm4
    vsubss xmm0, xmm2, xmm3 ; vfmadd231ss xmm3, xmm0, xmm4
    vmulss xmm0, xmm3, xmm5 ; vmovss [rax + rcx*4], xmm0
    inc ecx ; cmp ecx, 8 ; jb .Lbs_fn
    vmovss [r15 + V_NZ_S + 4], xmm2 ; vmovss [r15 + V_NZ_S + 8], xmm3
.Lbs_stg:
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm14 /* EXACT L==R mono! */
    jmp .Los_done

/* ================================================================== */
/* TEX 10 (Supersaw / E1) & TEX 12 (Arp Pulse / E4)                   */
/* ================================================================== */
.Los_ss_gen:
.Los_arp:
    /* 1) O1 (JP-8000 Supersaw if wave1==5, else wave8 + E1/E4 companions) */
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Lsa_w1
    lea rdi, [r15 - V_BIAS] ; mov rsi, r14 ; lea rdx, [rsp] ; lea rcx, [rsp + 32]
    xor r8d, r8d ; vxorps xmm0, xmm0, xmm0 ; call dsp_phys2_ss_sub8
    vmovaps ymm14, [rsp] ; vmovaps ymm15, [rsp + 32]
    jmp .Lsa_cmp_dn
.Lsa_w1:
    vmovups ymm0, [r14 + VR_PH1_8]
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1]
    mov eax, [rbx + PO_WAVE1] ; call dsp_wave8
    vmovaps ymm14, ymm0 ; vmovaps ymm15, ymm0
    /* Companions L (V_PH3) & R (V_PH4): 0.80*o1 + PO_COMP_SIDE*comp */
    lea rdi, [r15 + V_PH3] ; vmovss xmm0, [r14 + VR_DTCL] ; vmovss xmm1, [r14 + VR_DDTCL] ; call dsp_phase_ramp8_q
    vbroadcastss ymm1, [r14 + VR_DTCL] ; vbroadcastss ymm2, [r14 + VR_IDTCL]
    mov eax, [rbx + PO_WAVE1] ; call dsp_wave8
    vbroadcastss ymm1, [rbp - 48] ; vmulps ymm14, ymm14, ymm1
    vbroadcastss ymm2, [rbx + PO_COMP_SIDE] ; vfmadd231ps ymm14, ymm0, ymm2

    lea rdi, [r15 + V_PH4] ; vmovss xmm0, [r14 + VR_DTCR] ; vmovss xmm1, [r14 + VR_DDTCR] ; call dsp_phase_ramp8_q
    vbroadcastss ymm1, [r14 + VR_DTCR] ; vbroadcastss ymm2, [r14 + VR_IDTCR]
    mov eax, [rbx + PO_WAVE1] ; call dsp_wave8
    vbroadcastss ymm1, [rbp - 48] ; vmulps ymm15, ymm15, ymm1
    vbroadcastss ymm2, [rbx + PO_COMP_SIDE] ; vfmadd231ps ymm15, ymm0, ymm2
.Lsa_cmp_dn:

    /* 2) Tex 12 Arp Pulse: Nyquist-muted H2 muted-pluck resonance ping */
    cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; jne .Lsa_nh2
    vmovss xmm0, [r14 + VR_DT1] ; vaddss xmm0, xmm0, xmm0
    vucomiss xmm0, [rbp - 112] ; jae .Lsa_nh2
    vmovss xmm1, [rbp - 112] ; vsubss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, [rbp - 44]
    vminss xmm1, xmm1, [rbp - 128]
    vmovss xmm2, [r15 + V_PLUCK] ; vmulss xmm2, xmm2, xmm2
    vmulss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rbp - 20]
    vbroadcastss ymm4, xmm1
    vmovups ymm0, [r14 + VR_PH1_8] ; vaddps ymm0, ymm0, ymm0 ; call dsp_sin8
    vfmadd231ps ymm14, ymm0, ymm4 ; vfmadd231ps ymm15, ymm0, ymm4
.Lsa_nh2:

    /* Scale by PO_OSC1_G */
    vbroadcastss ymm1, [rbx + PO_OSC1_G] ; vmulps ymm14, ymm14, ymm1 ; vmulps ymm15, ymm15, ymm1

    vmovss xmm0, [rbx + PO_OSC2_G] ; call .Lp2_mix_o2
    vmovss xmm0, [rbx + PO_SUB_G]
    cmp DWORD PTR [rbx + PO_TEXTURE], 10 ; jne .Lsa_sb_go
    vmovss xmm1, [r14 + VR_DT1] ; vsubss xmm1, xmm1, [rbp + 100] ; vmaxss xmm1, xmm1, [rbp - 124]
    vmovss xmm2, [rbp - 128] ; vfnmadd231ss xmm2, xmm1, [rip + fc_ss_sub_s]
    vmaxss xmm2, xmm2, [rbp + 0] ; vminss xmm2, xmm2, [rbp - 128]
    vmulss xmm0, xmm0, xmm2
.Lsa_sb_go:
    call .Lp2_mix_sub
    vmovss xmm5, [r14 + VR_P2_TENV_S]
    lea r10, [r15 + 256]
    vmulss xmm0, xmm5, [r10 + P2_VF_TRANS_R8] ; vmovss [r14 + VR_P2_TENV_S], xmm0
    vmovss xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, xmm5
    vmovss xmm1, [rbx + PO_NOISE_G]
    cmp DWORD PTR [rbx + PO_TEXTURE], 10 ; jne .Lsa_nz_go
    vmovss xmm2, [r14 + VR_DT1] ; vsubss xmm2, xmm2, [rip + p2_fc_045] ; vmaxss xmm2, xmm2, [rbp - 124]
    vmovss xmm3, [rbp - 128] ; vfnmadd231ss xmm3, xmm2, [rip + p1_br_hi_slp]
    vmaxss xmm3, xmm3, [rbp - 56] ; vminss xmm3, xmm3, [rbp - 128]
    vmulss xmm1, xmm1, xmm3
.Lsa_nz_go:
    vmaxss xmm2, xmm0, xmm1
    vucomiss xmm2, [rbp - 104] ; jbe .Lsa_st
    vmovss xmm3, [rbp - 96] ; vmovss xmm4, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm4, [rbp - 88]
    vfmadd213ss xmm0, xmm3, xmm1 ; vbroadcastss ymm4, xmm0
    call .Lwhite8 ; vfmadd231ps ymm14, ymm0, ymm4 ; vfmadd231ps ymm15, ymm0, ymm4
.Lsa_st:
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm15
    jmp .Los_done

/* ================================================================== */
/* TEX 11: Noise Textures — 4-Layer Cinema Foley + Post 85 Hz Thunder */
/* ================================================================== */
.Los_noise:
    /* 1) O1 (Supersaw if wave1==5, else wave8) */
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Lnz_o1w
    lea rdi, [r15 - V_BIAS] ; mov rsi, r14 ; lea rdx, [rsp] ; lea rcx, [rsp + 32]
    xor r8d, r8d ; vxorps xmm0, xmm0, xmm0 ; call dsp_phys2_ss_sub8
    vmovaps ymm14, [rsp] ; vmovaps ymm15, [rsp + 32]
    jmp .Lnz_o1_dn
.Lnz_o1w:
    vmovups ymm0, [r14 + VR_PH1_8]
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1]
    mov eax, [rbx + PO_WAVE1] ; call dsp_wave8
    vmovaps ymm14, ymm0 ; vmovaps ymm15, ymm0
.Lnz_o1_dn:
    vbroadcastss ymm1, [rbx + PO_OSC1_G] ; vmulps ymm14, ymm14, ymm1 ; vmulps ymm15, ymm15, ymm1

    vmovss xmm0, [rbx + PO_OSC2_G] ; call .Lp2_mix_o2
    vmovss xmm0, [rbx + PO_SUB_G]  ; call .Lp2_mix_sub
    vmovaps [rsp], ymm14 ; vmovaps [rsp + 32], ymm15

    /* 3) 4-Layer Cinema Foley */
    lea r12, [r15 + 256]               /* voice + 384 */
    vmovss xmm5, [r14 + VR_P2_TENV_S]
    vmulss xmm0, xmm5, [r12 + P2_VF_TRANS_R8] ; vmovss [r14 + VR_P2_TENV_S], xmm0
    vmovss xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, xmm5
    vmovss xmm1, [rbx + PO_NOISE_G] ; vmaxss xmm2, xmm0, xmm1
    vucomiss xmm2, [rbp - 104] ; ja .Lnz_run
    /* Silent foley -> zero post_th_buf[r13..r13+7] if non-NULL */
    mov r9, [rsp + 240] ; test r9, r9 ; jz .Lnz_st_only
    vxorps ymm0, ymm0, ymm0 ; vmovups [r9 + r13*4], ymm0
    jmp .Lnz_st_only

.Lnz_run:
    vmovss xmm3, [rbp - 96] ; vmovss xmm4, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm4, [rbp - 88]
    vfmadd213ss xmm0, xmm3, xmm1 ; vmovaps xmm14, xmm0 /* tot_n */
    vmovss xmm15, [r14 + VR_NZ_THG]    /* th_g */
    call .Lwhite8 ; vmovaps [rsp + 64], ymm0        /* w8[0..7] */

    lea rdx, [r14 + VR_NZ_WC]
    mov r9, [rsp + 240]                /* post_th_buf (may be NULL) */
    vmovss xmm8,  [r15 + V_NZ_S]     ; vmovss xmm9,  [r15 + V_NZ_S + 4] ; vmovss xmm10, [r15 + V_NZ_S + 8]
    vmovss xmm11, [r15 + V_NZ_F1_IC1]; vmovss xmm12, [r15 + V_NZ_F1_IC2]
    xor eax, eax
.Lnz_fol:
    vmovss xmm0, [rsp + 64 + rax*4]    /* w */
    /* 3-pole Kellet pink */
    vmulss xmm8,  xmm8,  [rip + fc_pk0a] ; vfmadd231ss xmm8,  xmm0, [rip + fc_pk0b]
    vmulss xmm9,  xmm9,  [rip + fc_pk1a] ; vfmadd231ss xmm9,  xmm0, [rip + fc_pk1b]
    vmulss xmm10, xmm10, [rip + fc_pk2a] ; vfmadd231ss xmm10, xmm0, [rip + fc_pk2b]
    vmulss xmm1,  xmm0,  [rip + fc_pk3b] ; vaddss xmm1, xmm1, xmm8 ; vaddss xmm1, xmm1, xmm9 ; vaddss xmm1, xmm1, xmm10
    vmulss xmm1,  xmm1,  [rbp - 116] /* pk */

    /* Wind Formant 1 TPT-SVF BP */
    vsubss xmm3, xmm1, xmm12
    vmulss xmm4, xmm11, [rdx] ; vfmadd231ss xmm4, xmm3, [rdx + 4]
    vmovaps xmm5, xmm12 ; vfmadd231ss xmm5, xmm11, [rdx + 4] ; vfmadd231ss xmm5, xmm3, [rdx + 8]
    vaddss xmm11, xmm4, xmm4 ; vsubss xmm11, xmm11, [r15 + V_NZ_F1_IC1] ; vmovss [r15 + V_NZ_F1_IC1], xmm11
    vaddss xmm12, xmm5, xmm5 ; vsubss xmm12, xmm12, [r15 + V_NZ_F1_IC2] ; vmovss [r15 + V_NZ_F1_IC2], xmm12
    vmulss xmm6, xmm4, [rdx + 12]      /* bp1 */

    /* Wind Formant 2 TPT-SVF BP driven by decorrelated w_alt = w8[(i+4)&7] */
    lea ecx, [eax + 4] ; and ecx, 7
    vmovss xmm2, [rsp + 64 + rcx*4]    /* w_alt */
    vmulss xmm3, xmm2, [rbp - 100] ; vsubss xmm3, xmm3, [r15 + V_NZ_F2_IC2]
    vmovss xmm4, [r15 + V_NZ_F2_IC1] ; vmulss xmm4, xmm4, [rdx + 16] ; vfmadd231ss xmm4, xmm3, [rdx + 20]
    vmovss xmm5, [r15 + V_NZ_F2_IC2] ; vmovss xmm7, [r15 + V_NZ_F2_IC1]
    vfmadd231ss xmm5, xmm7, [rdx + 20] ; vfmadd231ss xmm5, xmm3, [rdx + 24]
    vaddss xmm7, xmm4, xmm4 ; vsubss xmm7, xmm7, [r15 + V_NZ_F2_IC1] ; vmovss [r15 + V_NZ_F2_IC1], xmm7
    vaddss xmm7, xmm5, xmm5 ; vsubss xmm7, xmm7, [r15 + V_NZ_F2_IC2] ; vmovss [r15 + V_NZ_F2_IC2], xmm7
    vmulss xmm7, xmm4, [rdx + 28]      /* bp2 */

    /* Soft rain/vinyl micro-grains */
    vandps xmm3, xmm0, [rip + v_abs_mask]
    vsubss xmm3, xmm3, [rip + p2_fc_nz_gr]
    vmaxss xmm3, xmm3, [rbp - 124]
    vmulss xmm3, xmm3, [rip + p2_fc_nz_gr + 4]
    vandps xmm4, xmm0, [rip + v_sign_mask] ; vorps xmm3, xmm3, xmm4
    vmovss xmm4, [r12 + VX_NZ_GR1] ; vsubss xmm3, xmm3, xmm4 ; vfmadd231ss xmm4, xmm3, [rip + p2_fc_nz_gr + 8] ; vmovss [r12 + VX_NZ_GR1], xmm4
    vmovss xmm5, [r12 + VX_NZ_GR2] ; vsubss xmm3, xmm4, xmm5 ; vfmadd231ss xmm5, xmm3, [rip + p2_fc_nz_gr + 12] ; vmovss [r12 + VX_NZ_GR2], xmm5
    vfnmadd231ss xmm4, xmm5, [rbp - 100] /* grain */

    /* 85 Hz 2-pole sub-thunder floor -> post_th_buf[r13 + i] */
    vmovss xmm5, [r12 + VX_NZ_TH1] ; vsubss xmm3, xmm1, xmm5 ; vfmadd231ss xmm5, xmm3, [rip + p2_fc_nz_th_a] ; vmovss [r12 + VX_NZ_TH1], xmm5
    vmovss xmm13, [r12 + VX_NZ_TH2] ; vsubss xmm3, xmm5, xmm13 ; vfmadd231ss xmm13, xmm3, [rip + p2_fc_nz_th_a] ; vmovss [r12 + VX_NZ_TH2], xmm13
    test r9, r9 ; jz .Lnz_npth
    vmulss xmm5, xmm13, xmm15 ; lea ecx, [r13 + rax] ; vmovss [r9 + rcx*4], xmm5
.Lnz_npth:

    /* Stereo mix L/R */
    vsubss xmm2, xmm2, xmm1 ; vmulss xmm2, xmm2, [rbp - 80] /* air_s */
    vmulss xmm1, xmm1, [rip + p2_fc_24]
    vmovaps xmm3, xmm1
    vfmadd231ss xmm3, xmm6, [rbp + 12]
    vfmadd231ss xmm3, xmm7, [rbp - 96]
    vfmadd231ss xmm3, xmm4, [rip + p2_fc_36]
    vaddss xmm3, xmm3, xmm2 ; vmulss xmm3, xmm3, xmm14
    vaddss xmm3, xmm3, [rsp + rax*4] ; vmovss [rsp + rax*4], xmm3

    vmovaps xmm3, xmm1
    vfmadd231ss xmm3, xmm6, [rbp - 96]
    vfmadd231ss xmm3, xmm7, [rbp + 12]
    vfnmadd231ss xmm3, xmm4, [rbp + 28]
    vsubss xmm3, xmm3, xmm2 ; vmulss xmm3, xmm3, xmm14
    vaddss xmm3, xmm3, [rsp + 32 + rax*4] ; vmovss [rsp + 32 + rax*4], xmm3

    inc eax ; cmp eax, 8 ; jb .Lnz_fol
    vmovss [r15 + V_NZ_S], xmm8 ; vmovss [r15 + V_NZ_S + 4], xmm9 ; vmovss [r15 + V_NZ_S + 8], xmm10
.Lnz_st_only:
    vmovaps ymm0, [rsp] ; vmovaps ymm1, [rsp + 32]
    vmovups [r14 + VR_PREL + r13*4], ymm0
    vmovups [r14 + VR_PRER + r13*4], ymm1
    jmp .Los_done

/* ================================================================== */
/* TEX 15: Hybrid Orchestral Hit (Taiko + 5-Mode Anvil + Slam + Dust) */
/* ================================================================== */
.Los_hit:
    /* 1) O1 (Supersaw if wave1==5; else wave8 + Brass Slam PM punch) */
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; jne .Lht_o1w
    lea rdi, [r15 - V_BIAS] ; mov rsi, r14 ; lea rdx, [rsp] ; lea rcx, [rsp + 32]
    xor r8d, r8d ; vxorps xmm0, xmm0, xmm0 ; call dsp_phys2_ss_sub8
    vmovaps ymm14, [rsp] ; vmovaps ymm15, [rsp + 32]
    jmp .Lht_anv
.Lht_o1w:
    vmovups ymm0, [r14 + VR_PH1_8]
    vbroadcastss ymm1, [r14 + VR_DT1] ; vbroadcastss ymm2, [r14 + VR_IDT1]
    mov eax, [rbx + PO_WAVE1] ; call dsp_wave8
    vmovaps ymm14, ymm0
    /* Brass slam wave-steepening PM punch if fenv_s > 0.01 */
    vmovss xmm4, [r14 + VR_P2_FENV_S] ; vucomiss xmm4, [rip + p2_fc_01] ; jbe .Lht_nbp
    vmovss xmm5, [rbp - 116] ; vsubss xmm5, xmm5, [r14 + VR_DT1] ; vmulss xmm5, xmm5, [rbp - 28]
    vmaxss xmm5, xmm5, [rbp - 124] ; vminss xmm5, xmm5, [rbp - 128]
    vmulss xmm5, xmm5, xmm4 ; vmulss xmm5, xmm5, [r15 + V_VEL] ; vmulss xmm5, xmm5, [rip + p2_fc_05570]
    vbroadcastss ymm6, xmm5
    vmovups ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vmovups ymm1, [r14 + VR_PH1_8] ; vfmadd231ps ymm1, ymm0, ymm6 ; vmovaps ymm0, ymm1 ; call dsp_sin8
    vbroadcastss ymm1, [rbp - 52] ; vmulps ymm14, ymm14, ymm1
    vbroadcastss ymm1, [rbp + 56] ; vfnmadd231ps ymm14, ymm0, ymm1
.Lht_nbp:
    vmovaps ymm15, ymm14

.Lht_anv: /* 2) 5-Mode Continuous-Phase Metallic Anvil (VX_HIT_MPH @ voice+424..439) */
    lea r12, [r15 + 256]               /* voice + 384 */
    vmovss xmm9, [r14 + VR_P2_TENV_S]  /* e_mid = tenv_s */
    vmovss [rsp + 160], xmm9           /* save tenv_s for crack */
    vmulss xmm0, xmm9, [r12 + P2_VF_TRANS_R8] ; vmovss [r14 + VR_P2_TENV_S], xmm0
    vmovss xmm8, [r14 + VR_DT1]
    vmulss xmm12, xmm9, xmm9           /* e_fast = tenv^2 */
    vmaxss xmm13, xmm9, [rbp - 124] ; vsqrtss xmm13, xmm13, xmm13 /* e_slow */

    /* Mode 0 (1.0): reuse VR_PH1_8 */
    vucomiss xmm8, [rbp - 64] ; jae .Lht_m1
    vucomiss xmm13, [rbp - 104] ; jbe .Lht_m1
    vmovss xmm0, [rbp - 64] ; vsubss xmm0, xmm0, xmm8
    vmulss xmm0, xmm0, [rbp - 44] ; vminss xmm0, xmm0, [rbp - 128]
    vmulss xmm0, xmm0, xmm13 ; vmulss xmm0, xmm0, [rip + p2_fc_hit_g5]
    vbroadcastss ymm4, xmm0
    vmovups ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vfmadd231ps ymm14, ymm0, ymm4 ; vfmadd231ps ymm15, ymm0, ymm4
.Lht_m1:
    xor r8d, r8d
.Lht_alp:
    lea r9, [rip + p2_fc_hit_rat5 + 4] ; vmovss xmm4, [r9 + r8*4] ; vmulss xmm4, xmm4, xmm8 /* dtm */
    vucomiss xmm4, [rbp - 64] ; jae .Lht_anx
    vmovaps xmm5, xmm13
    cmp r8d, 1 ; jb .Lht_aeok ; vmovaps xmm5, xmm9 ; je .Lht_aeok ; vmovaps xmm5, xmm12
.Lht_aeok:
    vucomiss xmm5, [rbp - 104] ; jbe .Lht_anx
    vmovss xmm6, [rbp - 64] ; vsubss xmm6, xmm6, xmm4
    vmulss xmm6, xmm6, [rbp - 44] ; vminss xmm6, xmm6, [rbp - 128]
    lea r9, [rip + p2_fc_hit_g5 + 4] ; vmulss xmm6, xmm6, [r9 + r8*4] ; vmulss xmm6, xmm6, xmm5
    lea rdi, [r12 + VX_HIT_MPH + r8*4] ; vmovaps xmm0, xmm4 ; call dsp_sin_ramp8
    lea r9, [rip + p2_fc_hit_panL5 + 4] ; vmulss xmm1, xmm6, [r9 + r8*4] ; vbroadcastss ymm4, xmm1
    lea r9, [rip + p2_fc_hit_panR5 + 4] ; vmulss xmm2, xmm6, [r9 + r8*4] ; vbroadcastss ymm5, xmm2
    vfmadd231ps ymm14, ymm0, ymm4 ; vfmadd231ps ymm15, ymm0, ymm5
.Lht_anx:
    inc r8d ; cmp r8d, 4 ; jb .Lht_alp

    /* Scale O1+Anvil by PO_OSC1_G */
    vbroadcastss ymm1, [rbx + PO_OSC1_G] ; vmulps ymm14, ymm14, ymm1 ; vmulps ymm15, ymm15, ymm1

    vmovss xmm0, [rbx + PO_OSC2_G] ; call .Lp2_mix_o2

    /* 4) Deep Taiko / Sub-Boom (140 -> 42 Hz, 6 kHz smooth decay, strictly mono!) */
    vmovss xmm4, [r15 + V_HIT_SP] ; vmulss xmm0, xmm4, [rip + p2_fc_hit_sub + 12] ; vmovss [r15 + V_HIT_SP], xmm0
    vmovss xmm5, [r15 + V_HIT_SA] ; vmulss xmm0, xmm5, [rip + p2_fc_hit_sa_r8]    ; vmovss [r15 + V_HIT_SA], xmm0
    vmovss [rsp + 164], xmm5           /* save hit_sa for dust ducking */
    vmovss xmm6, [r15 + V_VEL]
    /* f_boom = 42 + (70 + 35*vel)*sp */
    vmovss xmm0, [rip + p2_fc_hit_sub + 4] ; vfmadd231ss xmm0, xmm6, [rip + p2_fc_hit_sub + 8]
    vfmadd213ss xmm0, xmm4, [rip + p2_fc_hit_sub] ; vmulss xmm0, xmm0, [rbp - 40]
    lea rdi, [r15 + V_HIT_SPH] ; call dsp_phase_ramp8 ; vmovaps ymm8, ymm0
    call dsp_sin8 ; vmovaps ymm9, ymm0
    vaddps ymm0, ymm8, ymm8 ; call dsp_sin8
    vmulss xmm1, xmm4, [rip + p2_fc_18] ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm9, ymm0, ymm1       /* sin(sph) + 0.18*sp*sin(2*sph) */
    /* b_amp = (0.42 + 0.32*sub_g) * sa * (0.60 + 0.40*vel) */
    vmovss xmm1, [rbp - 4] ; vmovss xmm2, [rbx + PO_SUB_G] ; vfmadd231ss xmm1, xmm2, [rbp + 28]
    vmovss xmm2, [rbp + 4] ; vfmadd231ss xmm2, xmm6, [rbp - 84]
    vmulss xmm1, xmm1, xmm5 ; vmulss xmm1, xmm1, xmm2 ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm14, ymm9, ymm1 ; vfmadd231ps ymm15, ymm9, ymm1

    /* 5) Sculpted Impact Crack (650..3.4k BP, tenv^2) + Blooming Stereo Dust Tail (1.8..6.4k) */
    vmovss xmm4, [rsp + 160]           /* tenv_s */
    vmovss xmm5, [rsp + 164]           /* hit_sa */
    vmovss xmm0, [rbp - 96] ; vfmadd231ss xmm0, xmm6, [rbp - 88]
    vmulss xmm0, xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, xmm4 ; vmulss xmm0, xmm0, xmm4
    vmulss xmm10, xmm0, [rbp - 36] /* crk_g */
    vmovss xmm1, [rbp - 128] ; vfnmadd231ss xmm1, xmm5, [rbp + 88]
    vmulss xmm11, xmm1, [rbx + PO_NOISE_G] ; vmulss xmm11, xmm11, [rbp - 52] /* dst_g */
    vmaxss xmm2, xmm10, xmm11 ; vucomiss xmm2, [rbp - 104] ; jbe .Lht_st

    vmovaps [rsp], ymm14 ; vmovaps [rsp + 32], ymm15
    call .Lwhite8 ; vmovaps [rsp + 64], ymm0
    vmovss xmm4, [r15 + V_NZ_S]        /* c_hp */
    vmovss xmm5, [r15 + V_NZ_S + 4]    /* c_lp */
    vmovss xmm6, [r15 + V_NZ_S + 8]    /* d_hp */
    vmovss xmm7, [r15 + V_HIT_DUSTL]   /* d_lpl */
    vmovss xmm8, [r12 + VX_HIT_DUSTR]  /* d_lpr */
    xor eax, eax
.Lht_nz:
    vmovss xmm0, [rsp + 64 + rax*4]    /* w */
    lea ecx, [eax + 3] ; and ecx, 7
    vmovss xmm1, [rsp + 64 + rcx*4]    /* w_alt */
    vsubss xmm2, xmm0, xmm4 ; vfmadd231ss xmm4, xmm2, [rip + p2_fc_hit_nz_a]
    vsubss xmm2, xmm0, xmm4 ; vsubss xmm2, xmm2, xmm5 ; vfmadd231ss xmm5, xmm2, [rip + p2_fc_hit_nz_a + 4]
    vsubss xmm2, xmm0, xmm6 ; vfmadd231ss xmm6, xmm2, [rip + p2_fc_hit_nz_a + 8]
    vsubss xmm3, xmm0, xmm6 ; vsubss xmm3, xmm3, xmm7 ; vfmadd231ss xmm7, xmm3, [rip + p2_fc_hit_nz_a + 12]
    vsubss xmm3, xmm1, xmm6 ; vsubss xmm3, xmm3, xmm8 ; vfmadd231ss xmm8, xmm3, [rip + p2_fc_hit_nz_a + 16]
    vmulss xmm2, xmm5, xmm10
    vmovaps xmm3, xmm2 ; vfmadd231ss xmm3, xmm7, xmm11 ; vaddss xmm3, xmm3, [rsp + rax*4] ; vmovss [rsp + rax*4], xmm3
    vmovaps xmm3, xmm2 ; vfmadd231ss xmm3, xmm8, xmm11 ; vaddss xmm3, xmm3, [rsp + 32 + rax*4] ; vmovss [rsp + 32 + rax*4], xmm3
    inc eax ; cmp eax, 8 ; jb .Lht_nz
    vmovss [r15 + V_NZ_S], xmm4 ; vmovss [r15 + V_NZ_S + 4], xmm5 ; vmovss [r15 + V_NZ_S + 8], xmm6
    vmovss [r15 + V_HIT_DUSTL], xmm7 ; vmovss [r12 + VX_HIT_DUSTR], xmm8
    vmovaps ymm14, [rsp] ; vmovaps ymm15, [rsp + 32]
.Lht_st:
    vmovups [r14 + VR_PREL + r13*4], ymm14
    vmovups [r14 + VR_PRER + r13*4], ymm15

.Los_done:
    mov eax, 1 ; jmp .Los_ret
.Los_not_ours:
    xor eax, eax
.Los_ret:
    vzeroupper ; mov rsp, [rsp + 248] ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

dsp_phys2_pre_filter:
    cmp DWORD PTR [rsi + 4], 14        /* PO_TEXTURE == 14? */
    jne .Lpf_noop
    test r8d, r8d ; jle .Lpf_noop
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 8
    lea rbp, [rip + dsp_c64 + 128]
    lea r15, [rdi + V_BIAS]            /* voice + 128 */
    lea r12, [rdi + P2_VF_BIAS]        /* voice + 384 */
    lea rbx, [rsi + PO_BIAS]           /* p_base + 128 */
    mov r13, rdx ; mov r14, rcx        /* preL, preR */

    /* Advance drn_fmt_ph by clamp(0.85*lfo_inc, 0.11/fs, 0.32/fs) * lfo_rmul * frames */
    vcvtsi2ss xmm7, xmm7, r8d
    vmovss xmm0, [rbx + PO_LFO_INC] ; vmulss xmm0, xmm0, [rbp - 36]
    vmaxss xmm0, xmm0, [rip + p2_fc_drn_fmin] ; vminss xmm0, xmm0, [rip + p2_fc_drn_fmax]
    vmulss xmm0, xmm0, [r15 + V_LFO_RMUL]
    vmovss xmm1, [r15 + V_DRN_FMT_PH] ; vfmadd231ss xmm1, xmm0, xmm7
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm2
    vmovss [r15 + V_DRN_FMT_PH], xmm1

    /* fc_fmt = clamp(clamp(3.5*f0, 580, 2100) * 2^(1.15*sin(fmt_ph)), 280, 4800) */
    vbroadcastss ymm0, xmm1 ; call dsp_sin8
    vmulss xmm0, xmm0, [rbp + 12] ; call dsp_exp2 ; vmovaps xmm4, xmm0
    vmovss xmm1, [r15 + V_INC1] ; vmulss xmm1, xmm1, [rbp + 8]
    vmulss xmm1, xmm1, [rip + p2_fc_350]
    vmaxss xmm1, xmm1, [rip + p2_fc_580] ; vminss xmm1, xmm1, [rip + p2_fc_2100]
    vmulss xmm0, xmm1, xmm4
    vmaxss xmm0, xmm0, [rip + p2_fc_280_hz] ; vminss xmm0, xmm0, [rip + p2_fc_4800]
    vmulss xmm0, xmm0, [rbp - 76] ; call dsp_tan_x /* g_tgt */

    vmovss xmm1, [r12 + VP_DRN_GPREV]  /* g_cur */
    vmovss [r12 + VP_DRN_GPREV], xmm0  /* persist g_tgt */
    vsubss xmm0, xmm0, xmm1 ; vdivss xmm0, xmm0, xmm7 /* dg_f -> xmm0, g_cur -> xmm1 */
    vmovaps xmm2, xmm1 ; vmovaps xmm1, xmm0 ; vmovaps xmm0, xmm2 /* xmm0=g_cur, xmm1=dg_f */

    /* Zero-zipper per-sample stereo TPT-SVF (packed 2-lane SSE!) */
    vmovq xmm8,  QWORD PTR [r15 + V_DRN_FMT_IC1]
    vmovq xmm9,  QWORD PTR [r15 + V_DRN_FMT_IC2]
    vbroadcastss xmm10, [rip + p2_fc_26316]
    vmovq xmm11, QWORD PTR [rip + p2_fc_drn_fr_vec]
    vmovq xmm12, QWORD PTR [rip + p2_fc_drn_gmax]
    vbroadcastss xmm13, [rbp + 20]
    vbroadcastss xmm14, [rip + p2_fc_35526]
    vbroadcastss xmm15, [rbp - 128]
    xor eax, eax
.Lpf_lp:
    vaddss xmm0, xmm0, xmm1
    vshufps xmm2, xmm0, xmm0, 0x00
    vmulps xmm2, xmm2, xmm11 ; vminps xmm2, xmm2, xmm12
    vaddps xmm3, xmm2, xmm10
    vmovaps xmm4, xmm15 ; vfmadd231ps xmm4, xmm2, xmm3 ; vdivps xmm4, xmm15, xmm4
    vmulps xmm5, xmm2, xmm4 ; vmulps xmm6, xmm2, xmm5
    vmovss xmm3, [r13 + rax*4] ; vinsertps xmm3, xmm3, [r14 + rax*4], 0x10
    vsubps xmm7, xmm3, xmm9
    vmulps xmm2, xmm4, xmm8 ; vfmadd231ps xmm2, xmm5, xmm7
    vmovaps xmm4, xmm9 ; vfmadd231ps xmm4, xmm5, xmm8 ; vfmadd231ps xmm4, xmm6, xmm7
    vaddps xmm5, xmm2, xmm2 ; vsubps xmm8, xmm5, xmm8
    vaddps xmm6, xmm4, xmm4 ; vsubps xmm9, xmm6, xmm9
    vmulps xmm3, xmm3, xmm13 ; vfmadd231ps xmm3, xmm2, xmm14
    vmovss [r13 + rax*4], xmm3
    vextractps DWORD PTR [r14 + rax*4], xmm3, 1
    inc eax ; cmp eax, r8d ; jb .Lpf_lp

    vmovq QWORD PTR [r15 + V_DRN_FMT_IC1], xmm8
    vmovq QWORD PTR [r15 + V_DRN_FMT_IC2], xmm9
    vzeroupper ; add rsp, 8 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
.Lpf_noop:
    ret


dsp_phys2_post_filter:
    test r9d, r9d ; jle .Lpo_noop
    mov eax, [rsi + 4]
    cmp eax, 8 ; je .Lpo_add ; cmp eax, 11 ; je .Lpo_add
    cmp eax, 13 ; jne .Lpo_eq ; cmp DWORD PTR [rsi + PO_BIAS + PO_SUSTAIN], 0 ; jne .Lpo_eq
.Lpo_add:
    test r8, r8 ; jz .Lpo_eq
    xor r10d, r10d ; lea r11d, [r9*4]
.Lpo_th:
    cmp r10d, r11d ; jae .Lpo_th_dn
    vmovups ymm0, [r8 + r10]
    vaddps ymm1, ymm0, [rdx + r10] ; vmovups [rdx + r10], ymm1
    vaddps ymm2, ymm0, [rcx + r10] ; vmovups [rcx + r10], ymm2
    add r10d, 32 ; jmp .Lpo_th
.Lpo_th_dn:
    vzeroupper
.Lpo_eq:
    lea r10, [rip + phys2_eq_idx] ; movzx eax, BYTE PTR [r10 + rax]
    cmp eax, 0xFF ; je .Lpo_noop
    shl eax, 5 ; lea rsi, [rip + phys2_eq_tbl] ; add rsi, rax
    lea rdi, [rdi + 336]
    mov r8, rcx ; mov rcx, rdx ; mov edx, 2
    jmp .Lbody_eq_bands
.Lpo_noop:
    ret

/* ================================================================== */
/* PART 5: Unified dsp_render_voice & Public DSP API                  */
/* ================================================================== */
.Leng_mac:
    movzx edx, BYTE PTR [r14 + rax] ; vcvtsi2ss xmm0, xmm0, edx
    movzx edx, BYTE PTR [r14 + rax + 8] ; vcvtsi2ss xmm2, xmm2, edx
    vfmadd231ss xmm0, xmm2, xmm1 ; vmulss xmm0, xmm0, [rbp + DC_01] ; ret
.Lpr_f: movzx eax, BYTE PTR [r12 + rax] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I255] ; ret
.Ltc_tau_s: vmulss xmm0, xmm0, xmm0 ; vfmadd213ss xmm0, xmm2, xmm1 ; ret
.Lepm:
    vmovaps xmm6, xmm0 ; call dsp_exp2 ; vmovss [rdi], xmm0
    vxorps xmm0, xmm6, [rip + v_sign_mask] ; call dsp_exp2 ; vmovss [rdi + 4], xmm0 ; ret

dsp_render_voice:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, VR_SIZE ; lea r14, [rsp + 128] ; mov [r14 + VR_OLDRSP], rax
    lea r15, [rdi + V_BIAS] ; mov r12d, esi
    lea rbx, [rip + p_base + PO_BIAS] ; lea rbp, [rip + dsp_fc + 128]
    vcvtsi2ss xmm0, xmm0, esi ; vmovss [r14 + VR_FRAMES_F], xmm0
    mov eax, esi ; shr eax, 3 ; mov [r14 + VR_N8], eax

    mov eax, [r15 + 256 + VF_ONSET_DLY] ; shl eax, 3 ; mov [r14 + VR_DLY_SMP], eax
    mov eax, [r15 + V_AGE] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv48000]
    vmovss [r14 + VR_P2_AGE_S], xmm0
    mov eax, [r15 + V_ENV]    ; mov [r14 + VR_ENV0], eax
    mov eax, [r15 + V_ATT_U]  ; mov [r14 + VR_ATT_U0], eax
    mov eax, [r15 + V_TENV]   ; mov [r14 + VR_TENV0], eax
    mov eax, [r15 + V_LFO_PH] ; mov [r14 + VR_LFOPH0], eax

    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base] ; lea rdx, [r14 + VR_FEB] ; mov ecx, r12d
    call dsp_fe_block_env

    cmp [r14 + VR_DLY_SMP], r12d ; jae .Lrv_done

    mov eax, [r14 + VR_N8] ; dec eax
    mov ecx, [r14 + VR_FEB + FEB_ENV_ARR + rax*4] ; mov [r14 + VR_ENV1], ecx
    mov ecx, [r14 + VR_FEB + FEB_LFO_ARR + rax*4] ; mov [r14 + VR_LFO], ecx
    mov ecx, [r14 + VR_FEB + FEB_VIB_EFF]         ; mov [r14 + VR_VIB_EFF], ecx

    mov eax, [rbx + PO_TEXTURE]
    mov edx, 0xFF1C ; bt edx, eax ; jc .Lrv_p2

    /* PATH A: Core Acoustic Physical Models (phys1: T0, 1, 5, 6, 7) */
    mov r13d, [r14 + VR_DLY_SMP]
    test r13d, r13d ; jz .Lrv_p1_nd
    vxorps ymm0, ymm0, ymm0 ; xor ecx, ecx
.Lrv_p1_z:
    vmovaps [r14 + VR_PREL + rcx*4], ymm0 ; vmovaps [r14 + VR_PRER + rcx*4], ymm0
    add ecx, 8 ; cmp ecx, r13d ; jb .Lrv_p1_z
.Lrv_p1_nd:
    lea rdx, [r14 + VR_P1CTX]
    lea rax, [r14 + VR_PREL + r13*4] ; mov [rdx + P1C_PREL], rax
    lea rax, [r14 + VR_PRER + r13*4] ; mov [rdx + P1C_PRER], rax
    mov ecx, r12d ; sub ecx, r13d ; mov [rdx + P1C_FRAMES], ecx
    mov eax, [r14 + VR_ENV0]    ; mov [rdx + P1C_ENV0], eax
    mov eax, [r14 + VR_ENV1]    ; mov [rdx + P1C_ENV1], eax
    mov eax, [r14 + VR_TENV0]   ; mov [rdx + P1C_TENV], eax
    mov eax, [r14 + VR_LFO]     ; mov [rdx + P1C_LFO], eax
    mov eax, [r14 + VR_VIB_EFF] ; mov [rdx + P1C_VIB_EFF], eax
    mov eax, [r14 + VR_FEB + FEB_D_ORTH] ; mov [rdx + P1C_D_ORTH], eax
    mov eax, [r14 + VR_P2_AGE_S]; mov [rdx + P1C_AGE_S], eax
    mov eax, [r14 + VR_ATT_U0]  ; mov [rdx + P1C_ATT_U0], eax
    mov DWORD PTR [rdx + P1C_FIRST_BLK], 0
    mov eax, [r14 + VR_LFOPH0]  ; mov [rdx + P1C_LFOPH0], eax
    mov eax, [r14 + VR_N8] ; dec eax
    vmovss xmm0, [r15 + V_PITCH_PREV] ; vmovss [rdx + P1C_PCUR], xmm0
    vmovss xmm1, [r14 + VR_FEB + FEB_PITCH_ARR + rax*4] ; vmovss [r15 + V_PITCH_PREV], xmm1
    vsubss xmm1, xmm1, xmm0 ; shr ecx, 3 ; vcvtsi2ss xmm2, xmm2, ecx ; vdivss xmm1, xmm1, xmm2
    vmovss [rdx + P1C_PSTEP], xmm1

    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base]
    call dsp_phys1_osc_subblock
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base] ; lea rdx, [r14 + VR_P1CTX]
    call dsp_phys1_pre_filter
    jmp .Lrv_filt

    /* PATH B: Physical Synthesis Models (phys2: T2, 3, 4, 8..15) */
.Lrv_p2:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base] ; mov rdx, r14
    lea rcx, [rip + p_ss_ratios] ; mov r8d, r12d
    call dsp_phys2_block_prep

    mov eax, [rbx + PO_TEXTURE]
    cmp eax, 8 ; je .Lrv_am ; cmp eax, 9 ; jne .Lrv_nam
.Lrv_am:
    vmovss xmm0, [r14 + VR_P2_AM0] ; vmovss xmm1, [r14 + VR_P2_AM1]
    vsubss xmm1, xmm1, xmm0 ; vdivss xmm1, xmm1, [r14 + VR_FRAMES_F]
    xor ecx, ecx ; lea edx, [r12*4]
.Lrv_aml:
    cmp ecx, edx ; jae .Lrv_amd
    vbroadcastss ymm2, xmm0 ; vbroadcastss ymm3, xmm1
    vfmadd231ps ymm2, ymm3, [rip + v_ramp07]
    vfmadd231ss xmm0, xmm1, [rip + fc_8_f]
    vmulps ymm2, ymm2, [r14 + VR_FEB + FEB_AMP_BUF + rcx]
    vmovups [r14 + VR_FEB + FEB_AMP_BUF + rcx], ymm2
    add ecx, 32 ; jmp .Lrv_aml
.Lrv_amd:
    cmp DWORD PTR [rbx + PO_TEXTURE], 9 ; jne .Lrv_nam
    vbroadcastss ymm1, [r14 + VR_P2_PIT_MUL]
    vmulps ymm0, ymm1, [r14 + VR_FEB + FEB_PITCH_ARR]
    vmovups [r14 + VR_FEB + FEB_PITCH_ARR], ymm0
    vmulps xmm0, xmm1, [r14 + VR_FEB + FEB_PITCH_ARR + 32]
    vmovups [r14 + VR_FEB + FEB_PITCH_ARR + 32], xmm0
.Lrv_nam:

    cmp DWORD PTR [rip + p_prev_dirty], 0 ; je .Lrv_m4_ok
    vmovups xmm0, [rbx + PO_OSC2_G] ; vmovaps [r14 + VR_M4_SAVE], xmm0
    vmovups xmm0, [r14 + VR_FEB + FEB_M4_CUR] ; vmovups [rbx + PO_OSC2_G], xmm0
.Lrv_m4_ok:

    xor r13d, r13d
.Lrv_sub:
    cmp r13d, r12d ; jae .Lrv_p2_pf
    cmp r13d, [r14 + VR_DLY_SMP] ; jae .Lrv_sgo
    vxorps ymm0, ymm0, ymm0
    vmovaps [r14 + VR_PREL + r13*4], ymm0
    vmovaps [r14 + VR_PRER + r13*4], ymm0
    vmovaps [r14 + VR_POST_TH + r13*4], ymm0
    add r13d, 8 ; jmp .Lrv_sub
.Lrv_sgo:
    cmp DWORD PTR [rip + p_prev_dirty], 0 ; je .Lrv_sm4
    vmovups xmm0, [rbx + PO_OSC2_G] ; vaddps xmm0, xmm0, [r14 + VR_FEB + FEB_M4_STEP]
    vmovups [rbx + PO_OSC2_G], xmm0
.Lrv_sm4:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base] ; lea rdx, [r14 + VR_FEB]
    mov ecx, r13d ; shr ecx, 3 ; lea r8, [r14 + VR_DT1]
    call dsp_fe_pitch_subblock
    lea rdi, [r15 + V_PH1] ; vmovss xmm0, [r14 + VR_DT1] ; vmovss xmm1, [r14 + VR_DDT1]
    call dsp_phase_ramp8_q ; vmovaps [r14 + VR_PH1_8], ymm0

    mov eax, [r14 + VR_FEB + FEB_FENV_BUF + r13*4] ; mov [r14 + VR_P2_FENV_S], eax
    mov eax, [r14 + VR_FEB + FEB_TENV_BUF + r13*4] ; mov [r14 + VR_P2_TENV_S], eax
    cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; jne .Lrv_splk
    mov ecx, r13d ; shr ecx, 3
    mov eax, [r14 + VR_FEB + FEB_PLK_ARR + rcx*4] ; mov [r15 + V_PLUCK], eax
.Lrv_splk:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base] ; mov rdx, r14
    mov ecx, r13d ; lea r8, [r14 + VR_POST_TH]
    call dsp_phys2_osc_subblock
    add r13d, 8 ; jmp .Lrv_sub

.Lrv_p2_pf:
    cmp DWORD PTR [rip + p_prev_dirty], 0 ; je .Lrv_m4_rs
    vmovaps xmm0, [r14 + VR_M4_SAVE] ; vmovups [rbx + PO_OSC2_G], xmm0
.Lrv_m4_rs:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base]
    lea rdx, [r14 + VR_PREL] ; lea rcx, [r14 + VR_PRER] ; mov r8d, r12d
    call dsp_phys2_pre_filter

.Lrv_filt:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base] ; lea rdx, [r14 + VR_FEB]
    lea rcx, [r14 + VR_PREL] ; lea r8, [r14 + VR_PRER] ; lea r9, [r14 + VR_O1L]
    lea rax, [r14 + VR_O1R]
    sub rsp, 16 ; mov [rsp], rax ; mov [rsp + 8], r12d
    call dsp_fe_filter_nl_block
    add rsp, 16

    mov eax, [rbx + PO_TEXTURE] ; mov edx, 0xFF1C ; bt edx, eax ; jc .Lrv_pb2
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base]
    lea rdx, [r14 + VR_O1L] ; lea rcx, [r14 + VR_O1R] ; mov r8d, r12d
    vmovss xmm0, [r14 + VR_P1CTX + P1C_BH_DYN]
    call dsp_phys1_post_body ; jmp .Lrv_mix
.Lrv_pb2:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [rip + p_base]
    lea rdx, [r14 + VR_O1L] ; lea rcx, [r14 + VR_O1R]
    lea r8, [r14 + VR_POST_TH] ; mov r9d, r12d
    call dsp_phys2_post_filter

.Lrv_mix:
    lea rdi, [r15 - V_BIAS] ; lea rsi, [r14 + VR_FEB]
    lea rdx, [r14 + VR_O1L] ; lea rcx, [r14 + VR_O1R]
    lea r8, [rip + mix_buf] ; mov r9d, r12d
    call dsp_fe_mix_block

.Lrv_done:
    vzeroupper
    mov rsp, [r14 + VR_OLDRSP] ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.globl dsp_note_off
dsp_note_off:
    lea rcx, [rip + dsp_voices] ; mov r8d, 16
.Ldoff_lp:
    cmp BYTE PTR [rcx + 0], 0 ; je .Ldoff_nx
    cmp BYTE PTR [rcx + 2], 0 ; je .Ldoff_nx
    test edi, edi ; jz .Ldoff_hit
    movzx eax, BYTE PTR [rcx + 3] ; cmp eax, edi ; jne .Ldoff_nx
.Ldoff_hit:
    cmp DWORD PTR [rcx + 376], 0 ; je .Ldoff_rel
    mov DWORD PTR [rcx + 376], 0
    mov BYTE PTR [rcx + 2], 0 ; mov BYTE PTR [rcx + 1], 5 ; mov BYTE PTR [rcx + 0], 0
    mov DWORD PTR [rcx + 12], 0 ; mov DWORD PTR [rcx + 488], 0 ; mov QWORD PTR [rcx + 232], 0
    jmp .Ldoff_nx
.Ldoff_rel:
    /* Left for a legato note less than 0.4 s ago: the player has moved on, so fade within ~60 ms */
    cmp rcx, [rip + dsp_leg_old] ; jne .Ldoff_nlg ; mov rax, [rip + dsp_leg_new]
    mov QWORD PTR [rip + dsp_leg_old], 0 ; cmp DWORD PTR [rax + 4], LEG_AGE + 19200 ; ja .Ldoff_nlg
    vmovss xmm1, [rip + fc_leg_rel] ; cmp DWORD PTR [rip + p_base + 4], 1 ; jne 1f ; cmp BYTE PTR [rcx + 3], 60 ; jae 1f
    vmovss xmm1, [rip + fc_leg_rel_lo]      /* a low bowed note lets go sooner, or it muddies the next one's pitch */
1:  vmovss xmm0, [rcx + 216] ; vminss xmm0, xmm0, xmm1 ; vmovss [rcx + 216], xmm0
.Ldoff_nlg:
    /* A short bowed stroke is stopped by the bow: release up to 3.5x faster under 0.15 s, as usual from 0.35 s */
    vmovss xmm1, [rip + st_stac_max] ; cmp DWORD PTR [rip + p_base + 4], 1 ; je 2f
    cmp DWORD PTR [rip + p_base + 4], 5 ; jne 1f ; cmp DWORD PTR [rip + p_base + PO_BIAS + PO_WAVE1], 3 ; je 3f
    vmovss xmm1, [rip + hn_stac_max]        /* horns too, less */
2:  cmp DWORD PTR [rip + p_base + PO_BIAS + PO_SUSTAIN], 0 ; je 1f
    mov eax, 16800 ; sub eax, [rcx + 4] ; jle 1f ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + st_stac_k] ; vminss xmm0, xmm0, xmm1 ; vaddss xmm0, xmm0, [rip + fc_one]
9:  vmovss xmm1, [rip + fc_one] ; vsubss xmm1, xmm1, [rcx + 216] ; vmulss xmm1, xmm1, xmm0 ; vmovss xmm0, [rip + fc_one] ; vsubss xmm0, xmm0, xmm1 ; vmovss [rcx + 216], xmm0
    jmp 1f
3:  /* A short trumpet note rings a little longer, as tongued ones do in recordings: up to 0.6x the release rate */
    mov eax, 16800 ; sub eax, [rcx + 4] ; jle 1f ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + br_stac_k] ; vminss xmm0, xmm0, [rip + br_stac_max]
    vmovss xmm1, [rip + fc_one] ; vsubss xmm0, xmm1, xmm0 ; jmp 9b
1:
    mov BYTE PTR [rcx + 2], 0 ; mov BYTE PTR [rcx + 1], 4
    vmovss xmm0, [rcx + 12] ; vmaxss xmm0, xmm0, [rip + fe_0001_f]
    vmovss [rcx + 208], xmm0
    cmp DWORD PTR [rip + p_base + 4], 0 ; jne .Ldoff_nx
    cmp BYTE PTR [rcx + 3], PNO_UNDAMPED ; jb .Ldoff_dmp      /* no damper: no thump, no dulling, the string rings on */
    mov DWORD PTR [rcx + 208], 0 ; mov eax, [rip + fe_undamped_r8] ; mov [rcx + 216], eax ; jmp .Ldoff_nx
.Ldoff_dmp:
    cmp DWORD PTR [rip + dsp_half_on], 0 ; je 1f
    vmovss xmm0, [rip + fc_one] ; vsubss xmm1, xmm0, [rcx + 216] ; vmulss xmm1, xmm1, [rip + fc_half_rel] ; vsubss xmm0, xmm0, xmm1 ; vmovss [rcx + 216], xmm0
    mov eax, 16 ; sub eax, r8d ; bts [rip + dsp_half_set], eax
1:
    vmovss xmm0, [rcx + 12] ; vucomiss xmm0, [rip + p1_0015] ; jbe .Ldoff_nx
    vmovss xmm1, [rcx + 8]
    vmovss xmm2, [rip + p1_035] ; vfmadd231ss xmm2, xmm1, [rip + p1_065]
    vmulss xmm2, xmm2, [rip + p1_e4_0062]
    vaddss xmm2, xmm2, [rcx + 384 + VE4_THUD_V] ; vmovss [rcx + 384 + VE4_THUD_V], xmm2
    vmovss xmm2, [rip + p1_030] ; vfmadd231ss xmm2, xmm1, [rip + p1_070]
    vmulss xmm2, xmm2, [rip + p1_e4_0042] ; vmovss [rcx + 176 + 8], xmm2
.Ldoff_nx:
    add rcx, V_SIZE ; dec r8d ; jnz .Ldoff_lp ; xor eax, eax ; ret

.globl dsp_set_half
/* dsp_set_half(edi = 0/1): half pedal. A piano note let go rings on 4x longer; lifting the foot damps it. */
dsp_set_half:
    mov [rip + dsp_half_on], edi ; test edi, edi ; jnz .Lsh_r
    lea rcx, [rip + dsp_voices] ; xor eax, eax
.Lsh_l:
    btr [rip + dsp_half_set], eax ; jnc .Lsh_n ; cmp BYTE PTR [rcx + 1], 4 ; jne .Lsh_n
    vmovss xmm0, [rip + fc_one] ; vsubss xmm1, xmm0, [rcx + 216] ; vdivss xmm1, xmm1, [rip + fc_half_rel] ; vsubss xmm0, xmm0, xmm1 ; vmovss [rcx + 216], xmm0
.Lsh_n: add rcx, V_SIZE ; inc eax ; cmp eax, 16 ; jb .Lsh_l
.Lsh_r: ret

.globl dsp_note_on
dsp_note_on:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov r14d, edx ; mov eax, esi ; xor ecx, ecx ; mov edx, 127 ; call io_clamp ; mov r13d, eax
    mov eax, r14d ; inc ecx ; call io_clamp ; mov r14d, eax
    mov edi, r13d ; test edi, edi ; jz .Lon_nk ; call dsp_note_off  /* restruck key releases its old voice (0 = all) */
.Lon_nk:
    lea rbp, [rip + dsp_fc + 128]
    lea r9, [rip + dsp_voices] ; mov r8, r9 ; xor r11d, r11d ; xor r12d, r12d ; xor ebx, ebx
    mov r10d, 16 ; vmovss xmm1, [rbp + DC_18]
.Lon_sc:
    cmp BYTE PTR [r9], 0 ; jne .Lon_act
    test r11, r11 ; jnz .Lon_nx ; mov r11, r9 ; jmp .Lon_nx
.Lon_act:
    inc r12d
    vmovss xmm2, [r9 + 12]
    cmp BYTE PTR [r9 + 2], 0 ; je .Lon_s1 ; vaddss xmm2, xmm2, [rbp + DC_2]
    inc ebx ; mov rsi, r9 ; jmp .Lon_s2                 /* held notes, and the last one seen */
.Lon_s1: vsubss xmm2, xmm2, [rbp + DC_1]
.Lon_s2:
    cmp DWORD PTR [r9 + 4], 240 ; jae .Lon_s3 ; vaddss xmm2, xmm2, [rbp + DC_8]
.Lon_s3:
    vucomiss xmm2, xmm1 ; jae .Lon_nx ; vmovaps xmm1, xmm2 ; mov r8, r9
.Lon_nx:
    add r9, V_SIZE ; dec r10d ; jnz .Lon_sc
    test r11, r11 ; jz .Lon_stl ; mov r15, r11 ; jmp .Lon_init
.Lon_stl:
    mov r15, r8
    vmovq xmm0, QWORD PTR [r15 + 232] ; vmovq xmm1, QWORD PTR [rip + dsp_steal_lr]
    vaddps xmm1, xmm1, xmm0 ; vmovq QWORD PTR [rip + dsp_steal_lr], xmm1
.Lon_init:
    test ebx, ebx ; jnz .Lon_held ; call fx_rev_sync            /* rsi only matters with a note held */
.Lon_held:
    /* Legato: strings, brass, choir & flute, when exactly one note has been held for over 0.1 s.
       Notes struck together, and further notes of a held chord, keep their own full attack. */
    mov eax, [rip + p_base + 4] ; mov edx, 0x162 ; bt edx, eax ; jnc .Lon_nleg
    dec ebx ; jnz .Lon_nleg ; cmp rsi, r15 ; je .Lon_nleg
    movzx eax, BYTE PTR [rsi + 3] ; sub eax, r13d ; add eax, 12 ; cmp eax, 24 ; ja .Lon_nleg   /* over an octave away: another part */
    cmp DWORD PTR [rsi + 4], 4800 ; jae .Lon_leg
.Lon_nleg: xor esi, esi
.Lon_leg: mov [rip + dsp_leg_old], rsi ; mov [rip + dsp_leg_new], r15
    /* The old note gives way only if it was the melody's last one: a drone under a melody stays */
    xor eax, eax ; cmp rsi, [rip + dsp_last_on] ; cmovne rsi, rax ; mov [rip + dsp_leg_duck], rsi ; mov [rip + dsp_last_on], r15
    mov rdi, r15 ; lea rsi, [rip + p_base] ; mov edx, r13d ; mov ecx, r14d
    lea r8, [rip + dsp_rng] ; mov r9d, r12d
    call dsp_fe_note_on
    mov eax, [rip + p_base + 4] ; mov edx, 0xFF1C ; bt edx, eax ; jc .Lon_p2
    mov rdi, r15 ; lea rsi, [rip + p_base] ; call dsp_phys1_note_on ; jmp .Lon_td
.Lon_p2:
    mov rdi, r15 ; lea rsi, [rip + p_base] ; call dsp_phys2_note_on
.Lon_td:
    mov rsi, [rip + dsp_leg_old] ; test rsi, rsi ; jz .Lon_end
    /* No new bow catch, tongue or breath burst; vibrato and section are already going */
    vmovss xmm0, [rip + fe_022] ; vmovss [r15 + 56], xmm0
    mov DWORD PTR [r15 + 4], LEG_AGE ; mov DWORD PTR [r15 + 376], 0 ; mov DWORD PTR [r15 + V_BIAS + V_FILL], 0xBF800000
    cmp DWORD PTR [rip + p_base + PO_BIAS + PO_SUSTAIN], 0 ; jne .Lon_lsu ; mov DWORD PTR [r15 + V_BIAS + V_FILL], 0
.Lon_lsu:
    mov eax, [rip + leg_dk]                                             /* both 3 dB down make one player's level */
    cmp DWORD PTR [rip + p_base + 4], 8 ; je .Lon_tng ; cmp DWORD PTR [rip + p_base + 4], 5 ; jne .Lon_dk
    cmp DWORD PTR [rip + p_base + PO_BIAS + PO_WAVE1], 3 ; jne .Lon_dk
.Lon_tng: mov eax, [rip + leg_dk_wind]                                  /* flute, trumpet: the new note begins a little lower, as breath and valves do */
.Lon_dk:
    mov [r15 + V_BIAS + V_DUCK], eax
    /* Attack 3x faster, within 30..90 ms */
    cmp DWORD PTR [r15 + 116], 0 ; je .Lon_lat
    vmovss xmm0, [r15 + 100] ; vmulss xmm0, xmm0, [rbp + DC_3] ; vmaxss xmm0, xmm0, [rip + fc_leg_a90] ; vminss xmm0, xmm0, [rip + fc_leg_a30] ; vmovss [r15 + 100], xmm0
.Lon_lat:
    /* Slide in from the old note, by at most the texture's reach (brass 0.7, choir 1, strings 1, flute 0.3 st) */
    movzx eax, BYTE PTR [rsi + 3] ; sub eax, r13d ; vcvtsi2ss xmm0, xmm0, eax
    mov eax, [rip + p_base + 4] ; lea rcx, [rip + fc_leg_reach] ; vmovss xmm1, [rcx + rax*4 - 4]
    vminss xmm0, xmm0, xmm1 ; vxorps xmm1, xmm1, [rip + v_sign_mask] ; vmaxss xmm0, xmm0, xmm1
    vmulss xmm0, xmm0, [rip + fc_inv12] ; vdivss xmm1, xmm0, [r15 + 8] ; vmovss [r15 + 228], xmm1
    mov eax, [rip + fc_leg_sl] ; mov [r15 + 224], eax
    call dsp_exp2 ; vfmadd231ss xmm0, xmm0, [rip + dsp_bend_cur] ; vmovss [r15 + 248], xmm0
.Lon_end:
    mov DWORD PTR [rip + dsp_tail], 432000
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; xor eax, eax ; ret

.globl dsp_is_active
dsp_is_active:
    lea rcx, [rip + dsp_voices] ; mov edx, 16
.Lia_lp: cmp BYTE PTR [rcx], 0 ; jne .Lia_y ; add rcx, V_SIZE ; dec edx ; jnz .Lia_lp
    cmp DWORD PTR [rip + dsp_tail], 0 ; jg .Lia_y ; xor eax, eax ; ret
.Lia_y: mov eax, 1 ; ret

/* Render queued voices, last first: nesting makes them mix in ascending order. In: ebp = frames */
.Lrb_flush:
    mov eax, [rip + vq_n] ; dec eax ; js .Lrb_fd
    mov [rip + vq_n], eax
    lea rdx, [rip + vq_ptr] ; mov rdi, [rdx + rax*8] ; mov esi, ebp ; call dsp_render_voice
    jmp .Lrb_flush
.Lrb_fd: ret

.globl dsp_render_block
dsp_render_block:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 392
    mov r12, rdi ; mov r13d, esi ; test r13d, r13d ; jle .Lrb_z
    cmp QWORD PTR [rip + dsp_preset], 0 ; je .Lrb_sil
    mov DWORD PTR [rip + dsp_has_rend], 1 ; xor r14d, r14d
.Lrb_ch:
    mov r15d, r13d ; sub r15d, r14d ; cmp r15d, MIX_BUF_FRAMES ; jle .Lrb_c1 ; mov r15d, MIX_BUF_FRAMES
.Lrb_c1:
    lea ebp, [r15 + 7] ; and ebp, -8

    cmp DWORD PTR [rip + dsp_mac_dirty], 0 ; jne .Lrb_mgo
    cmp DWORD PTR [rip + p_prev_dirty], 0 ; je .Lrb_nm
    lea rdi, [rip + p_base] ; xor esi, esi ; call dsp_fe_snap_p_prev ; jmp .Lrb_nm
.Lrb_mgo:
    lea rdi, [rip + p_base] ; mov esi, 1 ; call dsp_fe_snap_p_prev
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

    /* Pitch bend: ~12 ms slew, ramped linearly per 8-sample sub-block */
    vmovss xmm0, [rip + dsp_bend_tgt] ; vsubss xmm0, xmm0, [rip + dsp_bend_cur]
    vmulss xmm0, xmm0, [rip + fc_poly_a96] ; vmulss xmm0, xmm0, [rip + fc_inv12] ; vmovss [rip + dsp_bend_step], xmm0
    /* Swell: same ramp, a third of the speed, as bow and breath take time */
    vmovss xmm0, [rip + dsp_swell_tgt] ; vsubss xmm0, xmm0, [rip + dsp_swell_cur]
    mov eax, [rip + p_base + 4] ; mov edx, SWELL_TEX ; bt edx, eax ; jc .Lrb_sw ; vxorps xmm0, xmm0, xmm0 ; mov DWORD PTR [rip + dsp_swell_cur], 0
.Lrb_sw:
    vmulss xmm0, xmm0, [rip + fc_poly_a96] ; vmulss xmm0, xmm0, [rip + fc_swell_sl] ; vmovss [rip + dsp_swell_step], xmm0

    lea rdi, [rip + mix_buf] ; xor eax, eax ; mov ecx, MIX_BUF_FRAMES * 2 ; rep stosd
    lea rbx, [rip + dsp_voices] ; xor eax, eax ; mov [rsp], eax ; mov [rip + fx_note_held], eax ; mov DWORD PTR [rsp + 4], 16
.Lrb_vl:
    cmp BYTE PTR [rbx], 0 ; je .Lrb_vn
    movzx eax, BYTE PTR [rbx + 2] ; or [rip + fx_note_held], eax
    mov DWORD PTR [rsp], 1 ; mov DWORD PTR [rip + dsp_tail], 432000
    mov eax, [rip + vq_n] ; lea rdx, [rip + vq_ptr] ; mov [rdx + rax*8], rbx
    inc eax ; mov [rip + vq_n], eax
    cmp eax, 4 ; jb .Lrb_vn
    call .Lrb_flush
.Lrb_vn: add rbx, V_SIZE ; dec DWORD PTR [rsp + 4] ; jnz .Lrb_vl
    mov eax, ebp ; shr eax, 3 ; vcvtsi2ss xmm0, xmm0, eax ; vmovss xmm1, [rip + dsp_bend_cur]
    vfmadd231ss xmm1, xmm0, [rip + dsp_bend_step] ; vmovss [rip + dsp_bend_cur], xmm1
    vmovss xmm1, [rip + dsp_swell_cur] ; vfmadd231ss xmm1, xmm0, [rip + dsp_swell_step] ; vmovss [rip + dsp_swell_cur], xmm1
    vcvtsi2ss xmm0, xmm0, ebp ; vmovss xmm1, [rip + dsp_trem_ph] ; vfmadd231ss xmm1, xmm0, [rip + p_base + PO_BIAS + PO_LFO_INC]
    vroundss xmm0, xmm1, xmm1, 9 ; vsubss xmm1, xmm1, xmm0 ; vmovss [rip + dsp_trem_ph], xmm1
    call .Lrb_flush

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
    /* Fixed headroom, so chords add up as in a room and a held note stays put when others join it */
    mov eax, [rip + p_base + 4] ; mov edx, HEAD_DECAY ; xor ecx, ecx ; bt edx, eax ; setc cl ; lea rdx, [rip + fc_head]
    vbroadcastss ymm0, [rdx + rcx*4] ; lea rbx, [rip + mix_buf] ; xor eax, eax ; lea ecx, [ebp*4]
.Lrb_gl:
    vmulps ymm1, ymm0, [rbx + rax] ; vmovaps [rbx + rax], ymm1
    vmulps ymm1, ymm0, [rbx + 384 + rax] ; vmovaps [rbx + 384 + rax], ymm1
    add eax, 32 ; cmp eax, ecx ; jb .Lrb_gl
    /* Expression: a second pass over the dry mix, before the room, so tails ring on; ~17 ms ramp per 8 samples */
    vmovss xmm0, [rip + dsp_expr_cur] ; vmaxss xmm1, xmm0, [rip + dsp_expr_tgt] ; vucomiss xmm1, [rip + fc_expr_min] ; jbe .Lrb_fxp
    xor eax, eax
.Lrb_ex:
    vmovss xmm1, [rip + dsp_expr_tgt] ; vsubss xmm1, xmm1, xmm0 ; vfmadd231ss xmm0, xmm1, [rip + fc_expr_sl]
    vbroadcastss ymm1, xmm0 ; vmulps ymm2, ymm1, [rbx + rax] ; vmovaps ymm3, [rbx + rax] ; vsubps ymm3, ymm3, ymm2 ; vmovaps [rbx + rax], ymm3
    vmulps ymm2, ymm1, [rbx + 384 + rax] ; vmovaps ymm3, [rbx + 384 + rax] ; vsubps ymm3, ymm3, ymm2 ; vmovaps [rbx + 384 + rax], ymm3
    add eax, 32 ; cmp eax, ecx ; jb .Lrb_ex
    vmovss [rip + dsp_expr_cur], xmm0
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
    lea rsi, [rip + dsp_f16] ; lea rdi, [rip + dsp_fc] ; mov ecx, 5 ; call dsp_f16_unpack
    lea rsi, [rip + sc_abs] ; lea rdi, [rip + v_abs_mask] ; mov ecx, 4 ; call .Li_bc
    lea rsi, [rip + dsp_fc] ; mov ecx, 3 ; call .Li_bc
    lea r8, [rip + v_ramp07] ; lea r9, [rip + v_lcg_s] ; mov eax, 0x13579BDF ; xor ecx, ecx
.Li_v: vcvtsi2ss xmm0, xmm0, ecx ; vmovss [r8 + rcx*4], xmm0
    mov [r9 + rcx*4], eax ; add eax, 0x11111112 ; inc ecx ; cmp ecx, 8 ; jb .Li_v
    mov rsi, rbx ; lea r12, [rip + dsp_cur_preset] ; mov rdi, r12 ; mov ecx, PRESET_SIZE ; rep movsb
    mov [rip + dsp_preset], r12
    lea rdi, [rip + dsp_voices] ; xor eax, eax ; mov ecx, (16 * V_SIZE) / 8 ; rep stosq
    lea rdi, [rip + p_prev] ; mov ecx, 4 ; rep stosq
    mov QWORD PTR [rip + dsp_steal_lr], 0
    mov QWORD PTR [rip + dsp_macro_offs], 0
    lea rdi, [rip + dsp_mac_tgt] ; mov ecx, 16 ; rep stosd
    mov DWORD PTR [rip + dsp_mac_dirty], 0
    mov DWORD PTR [rip + dsp_has_rend], 0
    mov DWORD PTR [rip + dsp_tail], 0
    movzx eax, WORD PTR [r12 + PR_NAME_ID] ; imul eax, eax, 2654435761 ; add eax, 0x1234567 ; or eax, 1 ; mov [rip + dsp_rng], eax
    mov rdi, r12 ; call dsp_apply_params
    lea rdi, [rip + p_base] ; xor esi, esi ; call dsp_fe_snap_p_prev
    mov rdi, r12 ; call dsp_fx_init
    vzeroupper ; add rsp, 8 ; pop r12 ; pop rbx ; xor eax, eax ; ret
.globl dsp_f16_unpack
dsp_f16_unpack: vcvtph2ps ymm0, XMMWORD PTR [rsi] ; vmovaps [rdi], ymm0 ; add rsi, 16 ; add rdi, 32 ; dec ecx ; jnz dsp_f16_unpack ; ret
.Li_bc: vbroadcastss ymm0, [rsi] ; vmovaps [rdi], ymm0 ; add rsi, 4 ; add rdi, 32 ; dec ecx ; jnz .Li_bc ; ret

/* dsp_set_bend(edi = 14-bit MIDI value, 8192 = centre): +-2 semitones on every sounding voice */
.globl dsp_set_bend
dsp_set_bend:
    sub edi, 8192 ; vcvtsi2ss xmm0, xmm0, edi ; vmulss xmm0, xmm0, [rip + fc_bend_oct] ; call dsp_exp2
    vsubss xmm0, xmm0, [rip + fc_1_f] ; vmovss [rip + dsp_bend_tgt], xmm0 ; vzeroupper ; ret

/* dsp_set_expr(edi = 0..127): expression, General MIDI curve (40 log10) */
.globl dsp_set_expr
dsp_set_expr:
    vcvtsi2ss xmm0, xmm0, edi ; vmulss xmm0, xmm0, [rip + fc_swell_in] ; vmulss xmm0, xmm0, xmm0
    vxorps xmm1, xmm1, xmm1 ; mov eax, 1 ; vcvtsi2ss xmm1, xmm1, eax
    vsubss xmm0, xmm1, xmm0 ; vmovss [rip + dsp_expr_tgt], xmm0 ; ret

/* dsp_set_swell(edi = 0..127): louder and brighter held strings, brass, choir and flute */
.globl dsp_set_swell
dsp_set_swell:
    vcvtsi2ss xmm0, xmm0, edi ; vmulss xmm0, xmm0, [rip + fc_swell_in] ; vmovss [rip + dsp_swell_tgt], xmm0 ; ret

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
    mov rdi, r12 ; call dsp_apply_params
    lea rdi, [rip + p_base] ; xor esi, esi ; call dsp_fe_snap_p_prev
    mov rdi, r12 ; call dsp_fx_update_live ; jmp .Lsm_r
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
    /* Noise Texture: PR_MIX below 1/4 fades the pitched oscillator out (weather has no pitch) */
    cmp DWORD PTR [rbx + PO_TEXTURE], 11 ; jne .La_nzt
    vaddss xmm2, xmm7, xmm7 ; vaddss xmm2, xmm2, xmm2 ; vminss xmm2, xmm2, [rbp + DC_1]
    vmulss xmm1, xmm2, [rbx + PO_OSC1_G] ; vmovss [rbx + PO_OSC1_G], xmm1
    vmovss xmm3, [rbp + DC_2] ; vsubss xmm3, xmm3, xmm2 ; vmulss xmm3, xmm3, [rbx + PO_NOISE_G]
    vmovss [rbx + PO_NOISE_G], xmm3   /* up to +6 dB noise as the tone leaves */
.La_nzt:

    vmovss xmm0, [rsp + 44] ; vmulss xmm0, xmm0, [rbp + DC_D1]
    vaddss xmm1, xmm0, xmm0 ; vmovss [rbx + PO_DET], xmm1
    vmovss xmm1, [rbp + DC_1] ; vmovss [rbx + PO_OSC1_RAT], xmm1
    vmovss xmm0, [rbx + PO_DET] ; vmulss xmm0, xmm0, [rip + fc_010_f] ; call dsp_exp2 ; vmovss [rbx + PO_OSC2_RAT], xmm0
    vmovss xmm0, [rbx + PO_DET] ; vmovss xmm1, [rbp + DC_070] ; vmovss xmm3, [rbp + DC_040]
    cmp r13d, 4 ; jne .La_nc4 ; vmovss xmm1, [rbp + DC_030] ; vmovaps xmm3, xmm1
.La_nc4:
    vmulss xmm0, xmm0, xmm1 ; lea rdi, [rbx + PO_COMPL_RAT] ; call .Lepm
    vmovss [rbx + PO_COMP_SIDE], xmm3

    mov eax, PR_CUTOFF ; call .Lpr_f ; vmovss xmm1, [rbp + DC_864] ; vaddss xmm1, xmm1, [rbp + DC_070] ; vmulss xmm0, xmm0, xmm1
    vmovss xmm1, [rip + dsp_mac_cur] ; vfnmadd231ss xmm0, xmm1, [rbp + DC_2]
    vmovss xmm1, [rip + dsp_mac_cur + 4] ; vfmadd231ss xmm0, xmm1, [rbp + DC_080] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_30] ; movzx eax, BYTE PTR [r14 + 32] ; vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rbp + DC_05]
    vmaxss xmm0, xmm0, [rip + fc_25] ; vminss xmm0, xmm0, [rip + fc_20500] ; vmovss [rbx + PO_CUTOFF_HZ], xmm0

    lea rdi, [rip + p_base] ; vmovss xmm0, [rsp + 52] ; vmovss xmm1, [rsp + 56]
    call dsp_fe_apply_params_filt_drv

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

    lea rcx, [rip + tbl_eng_tr] ; mov eax, [rcx + r13*4] ; mov [rbx + PO_VOICE_G], eax
    mov ecx, [rbx + PO_WAVE2] ; and ecx, 7 ; mov eax, [rbx + PO_TEXTURE] ; cmp eax, 12 ; je .La_wtr ; cmp eax, 15 ; jne .La_wtd
    add ecx, 8
.La_wtr:                                    /* arp, hybrid hit: level the second wave shapes */
    lea rdx, [rip + tbl_wave_tr] ; vmovss xmm0, [rdx + rcx*4] ; vmulss xmm0, xmm0, [rbx + PO_VOICE_G] ; vmovss [rbx + PO_VOICE_G], xmm0
.La_wtd:
    lea rcx, [rip + fe_eng_tr_r8] ; mov eax, [rcx + r13*4] ; mov [rbx + PO_TRANS_R8], eax

    vxorps xmm0, xmm0, xmm0 ; cmp r13d, 4 ; je .La_plk ; cmp r13d, 2 ; jne .La_ps
.La_plk:
    vmulss xmm1, xmm8, xmm8 ; vmovss xmm0, [rbp + DC_01] ; vfmadd231ss xmm0, xmm1, [rbp + DC_6]
    vmulss xmm0, xmm0, [rbp + DC_250] ; vmaxss xmm0, xmm0, [rip + fc_120_f] ; vminss xmm0, xmm0, [rbp + DC_8]
.La_ps: vmovss [rbx + PO_PLUCK_TAU], xmm0

    vmovss xmm0, [rsp + 80] ; vmulss xmm0, xmm0, [rbp + DC_3] ; vmovss [rbx + PO_FENV_AMT], xmm0
    vmovss xmm0, [rsp + 76] ; vmovss xmm1, [rip + fc_012_f] ; vmovss xmm2, [rbp + DC_250] ; call .Ltc_tau_s ; vmovss [rbx + PO_FENV_TAU], xmm0
    mov DWORD PTR [rbx + PO_FM_IDX], 0
    mov QWORD PTR [rbx + PO_OV_CNT], 0

    lea rdi, [rip + p_base] ; mov rsi, r12 ; call dsp_phys1_apply_params
    test eax, eax ; jnz .La_done
    mov rdi, r12 ; lea rsi, [rip + p_base] ; lea rdx, [rip + p_ss_ratios] ; call dsp_phys2_apply_params
.La_done:
    add rsp, 96 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.section .note.GNU-stack,"",@progbits

.section .rodata
.balign 4
p1_mg_w:    .float 1.0, 0.19, 0.07, 0.04, 0.09, 0.07, 0.05, 0.03   /* palm-muted guitar */
p1_tp_dec:  .float 6.0
p1_gt_dec:  .float 5.0
p1_gt_bri:  .float 0.22
p1_eb_att:  .float 0.003
p1_eb_dec:  .float 0.13
p1_eb_pk:   .float 0.32, 0.4, 0.12, 0.03   /* electric bass: a stronger third partial */
.section .bss
.globl dsp_guitar
dsp_guitar: .zero 1                      /* 1: a General MIDI guitar part, 2: an electric bass part, 3: timpani, 4: muted guitar, set while a song plays one */
