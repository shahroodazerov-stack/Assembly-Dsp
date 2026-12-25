/*
 * CELLULOID 86 v4 — Hyperrealistic AVX2 + FMA Spatial FX & Hollywood Master Bus (Chunk 0).
 * Pure GNU x86-64 assembly (Intel syntax), AVX2 + FMA ONLY (ZERO EVEX / AVX-512),
 * zero libc, 100% deterministic IEEE-754 float32 signal path (FTZ/DAZ safe):
 *
 *   - Stage 1a: Native 48 kHz Bass-Safe 6-Tap Solina / Dimension-D Ensemble Chorus
 *       (CH_LEN=1440, LR4 160 Hz bass-bypass, 6-lane AVX2 vgatherdps Hermite4,
 *        cancellation-free ADAA1 BBD compander, 240 Hz BW2 wet sub-guard, 16 kHz silky LP,
 *        Dimension-D crossfeed; writes ch_delta = ch_out - dry into SF_W48L/R)
 *   - Stage 1b: 24 kHz Multi-Head Analog Tape Echo (HB FIR gated strictly by fx_dly_act)
 *       (DLY_LEN=24000, 90 Hz magnetic head-bump, 2x HIIR-4c ADAA1 soft magnetic hysteresis,
 *        golden-ratio dual-head + RE-201 head 1, capstan wow/flutter/azimuth, C1 ducking,
 *        2x 200 Hz Side HPF, auto-sleep; upsampled & accumulated += SF_W48L/R)
 *   - Stage 1.5: Native 48 kHz True-Stereo 4-Grain Phase-Locked WSOLA Velvet Shimmer
 *       (SHIM_GRAIN=3584, 240 Hz BW2 HP, 6-pole Chebyshev-II 8.2 kHz pre-AA,
 *        Niemitalo Opt-6p5o-2x, +12st & feel-aware +7st cathedral fifth, 4-stage prime velvet
 *        allpass diffuser, 11.5 kHz silky post-LP; reads clean mix_buf -> SF_SH48L/R)
 *   - Stage 2: 48 kHz Scoring-Stage Early Reflections + Diffuser + 16-Line Velvet FDN
 *       (24-tap 3-zone AIR Lyndhurst / Abbey Road ER, LR4 280 Hz ER Side monoizer,
 *        85 Hz HPF + 4-stage mod-gain cross-coupled stereo diffuser, 16-line split-bank prime
 *        FDN [64+128 KiB], 3-band proportional TPT shelving, paraunitary velvet scattering,
 *        LR4 275 Hz Late Side HPF + 330 Hz Mid LF shelf; merges dry + SF_W48 + 0.11*SF_SH48 + rev)
 *   - Stage 3 + Stage 4: Abbey Road / Sterling Mastering Console & Noise-Shaped TPDF Output
 *       (NaN/Inf +-8.0 guard, 25 Hz sub HPF, LR4 185 Hz M/S bass rescue + 2.8 kHz Side air,
 *        4-band Pultec/Sterling EQ, singularity-free ADAA1 console + Thiran 0.5-samp AP +
 *        250 Hz LF iron-core transformer + 10 Hz DC servo, 19 kHz LP, 120 Hz SC-HPF dual-stage
 *        glue compressor, exact 48-tap BS.1770-4 32-sample peak-hold lookahead limiter + C2
 *        ceiling, 2nd-order psychoacoustic noise-shaped TPDF dither w/ auto-black gate,
 *        exact v3 UI telemetry ABI: fx_scope_l, fx_scope_pos, fx_peak_l, fx_peak_r)
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ================================================================== */
/* Pool, Algorithm, Parameter & Stack Frame Constants                 */
/* ================================================================== */

/* fx_p_tgt / fx_p_cur offsets (float32) */
.equ FP_REV_MIX,        0
.equ FP_DLY_MIX,        4
.equ FP_CH_MIX,         8
.equ FP_SH_MIX,         12
.equ FP_HF_RAT,         16
.equ FP_T60,            20
.equ FP_DLY_FB,         24
.equ FP_DLY_LP,         28
.equ FP_PRED_L,         32
.equ FP_DLY_BASE,       36
.equ FP_DLY_HPA,        40
.equ FP_BYTES,          48

/* Stage 1 & 1.5 dimensions (Chorus48, Tape Delay24, WSOLA Shimmer48) */
.equ CH_LEN,            1440    /* 30.00 ms @ 48 kHz */
.equ CH_STRIDE,         1456    /* 16-sample wrap mirror */
.equ DLY_LEN,           24000   /* 1.000 s @ 24 kHz */
.equ DLY_STRIDE,        24016   /* 16-sample wrap mirror */
.equ SHIM_LEN,          4096    /* 85.33 ms @ 48 kHz (pow2) */
.equ SHIM_MASK,         4095
.equ SHIM_GRAIN,        3584    /* 74.67 ms @ 48 kHz (13.393 Hz) */
.equ SHIM_SEARCH_HALF,  140     /* +-140 lags -> full period down to 171 Hz */
.equ SHIM_COARSE_STEP,  2       /* Nyquist = 12 kHz > 8.2 kHz passband */
.equ SHIM_WIN_HALF,     142     /* SEARCH_HALF + COARSE_STEP */
.equ SHIM_TPL_LEN,      64      /* 8 AVX2 iterations per candidate lag */
.equ SHIM_CAND_LEN,     348     /* 2 * WIN_HALF + TPL_LEN */
.equ SHIM_AP_FLOATS,    1408    /* (64 + 128 + 256 + 256) * 2 ch = 5632 B */

/* Stage 2 dimensions (48 kHz Scoring-Stage ER + Diffuser + 16-Line FDN) */
.equ PRE_LEN,           4096    /* 85.33 ms @ 48 kHz (shared ER & pre-delay ring) */
.equ PRE_MASK,          4095
.equ FDN_A_LEN,         2048    /* Bank A interleaved [2048][8] = 64 KiB */
.equ FDN_A_MASK,        2047
.equ FDN_B_LEN,         4096    /* Bank B interleaved [4096][8] = 128 KiB */
.equ FDN_B_MASK,        4095
.equ SCAT_LEN,          256     /* Velvet scattering interleaved [256][8] x 2 = 16 KiB */
.equ SCAT_MASK,         255
.equ AP_FLOATS,         4096    /* (256 + 256 + 512 + 1024) * 2 = 16 KiB */

/* Stage 3 dimensions (BS.1770-4 Lookahead Limiter) */
.equ LIM_LA,            32
.equ LIM_MASK,          31

/* dsp_render_fx 32-byte aligned stack scratch (SF_W48R-SF_W48L == SF_SH48R-SF_SH48L == 384!) */
.equ SF_OLDRSP,         0
.equ SF_W48L,           32      /* 96 floats = 384 B (ch_delta + dly_wet48) */
.equ SF_W48R,           416     /* 96 floats = 384 B (SF_W48L + MIX_BUF_R_OFFSET) */
.equ SF_SH48L,          800     /* 96 floats = 384 B (native 48 kHz shimmer L) */
.equ SF_SH48R,          1184    /* 96 floats = 384 B (SF_SH48L + MIX_BUF_R_OFFSET) */
.equ SF_SIZE,           1568    /* 49 * 32 B (16B & 32B aligned; -1312 B vs v3) */

/* ================================================================== */
/* Read-Only Exact IEEE-754 Float32 Constants & Tables                */
/* ================================================================== */
.section .rodata
.balign 32

/* Shared deduplicated AVX2 integer vectors & scalar math constants */
v_n1_i:         .long -1, -1, -1, -1, -1, -1, -1, -1
v_1_i:          .long 1, 1, 1, 1, 1, 1, 1, 1
v_lane07_i:     .long 0, 1, 2, 3, 4, 5, 6, 7
fc_8:           .float 8.0
fc_10:          .float 10.0
fc_576:         .float 576.0
fc_1248:        .float 1248.0
fc_00001:       .float 0.0001
fc_000001:      .float 0.00001
fc_inv96:       .float 0.0104166667
fc_send_in:     .float 0.00238037   /* fc_hall_in at the piano's send of 130% */
fc_hall_in:     .float 0.0000183105 /* s16 -> hall input: 0.6, so a choked hat still stops clearly */
fc_pan8:        .float 0.0165286   /* 1 - exp(-8/480): 10 ms glide in 8-frame steps */
fc_slew96:      .float 0.000991277 /* 0.09516258 / 96 (tau = 20 ms) */
fc_1e_12:       .long  0x2B8CBCCC  /* 1e-12 */

/* 9 rows x 10 cols (column-major) for dsp_par_eval (DC_01=0.01, DC_I255=1/255) */
fx_par_tbl:
    .byte 9
    .byte 0, 4, 8, 12, 16, 20, 24, 28, 32
    .byte PR_REVERB, PR_DELAY, PR_CHORUS, PR_SHIMMER, PR_CUTOFF, PR_REVERB, PR_DELAY, PR_CUTOFF, PR_REVERB
    .byte 0,  0,  0,  0, 14,  6, 28, 34,  0
    .byte 72, 56, 80, 65, 18, 28, 30, 49, 100
    .byte 6,  6,  3,  1,  1,  6,  6,  1,  6
    .byte 26, 20, 30, 35,  8, 24, 14, 12, 30
    .byte 0,  4,  0,  0,  0,  7,  0,  0,  0
    .byte 0, 12,  0,  0, -6, 14,  0, -10, 0
    .byte 0,  0,  0,  0, 10,  6, 20, 34,  0
    .byte 72, 65, 85, 85, 42, 85, 68, 83, 100

.balign 32
/* ---- Stage 1 & 1.5 .rodata (Chorus48, Tape Delay24, Shimmer48) ---- */
/* ---- Native 48 kHz 6-Tap Bass-Safe Solina / Dimension-D Chorus Tables ---- */
ch_base_d:      .long 0x43DA6666, 0x441F999A, 0x44606666, 0x44006666
                .long 0x44353333, 0x447ACCCD, 0x43DA6666, 0x43DA6666
                /* [436.8, 638.4, 897.6, 513.6, 724.8, 1003.2, 436.8, 436.8] @ 48 kHz */
ch_ph_ofs:      .long 0x00000000, 0x3EAAAAAB, 0x3F2AAAAB, 0x3E2AAAAB
                .long 0x3F000000, 0x3F555555, 0x00000000, 0x00000000
                /* [0, 1/3, 2/3, 1/6, 1/2, 5/6, 0, 0] Solina hex stagger */
v_ch_len_i:     .long CH_LEN, CH_LEN, CH_LEN, CH_LEN, CH_LEN, CH_LEN, CH_LEN, CH_LEN
v_ch_bofs:      .long 0, 0, 0, CH_STRIDE, CH_STRIDE, CH_STRIDE, 0, 0

/* ---- Shimmer 32-byte aligned AVX2 vector tables ---- */
v_shim_mask:    .long 4095, 4095, 4095, 4095, 4095, 4095, 4095, 4095
v_shim_lofs:    .long 0, 0, 0, 0, 4096, 4096, 4096, 4096
v_shim_n2:      .long -2, -2, -2, -2, -2, -2, -2, -2
/* +12 st +-4c: spanL=3567.4575, spanR=3600.5808 */
sh_oct_span:    .long 0x455EF752, 0x455EF752, 0x455EF752, 0x455EF752
                .long 0x4561094B, 0x4561094B, 0x4561094B, 0x4561094B
/* +7 st +-3c: spanL=1776.6350, spanR=1795.2463 */
sh_5th_span:    .long 0x44DE1454, 0x44DE1454, 0x44DE1454, 0x44DE1454
                .long 0x44E067DF, 0x44E067DF, 0x44E067DF, 0x44E067DF
/* 4-grain 45-deg stereo stagger: L=[0,.25,.5,.75], R=[.125,.375,.625,.875] */
sh_ph_init:     .long 0x00000000, 0x3E800000, 0x3F000000, 0x3F400000
                .long 0x3E000000, 0x3EC00000, 0x3F200000, 0x3F600000

/* ---- Chorus 16-byte aligned filter/LFO/ADAA tables ---- */
.balign 16
ch_lfo_inc:     .long 0x3A180B24, 0x3A22877F, 0x3ABA1F4B, 0x3AAFA2F0
                /* [0.29, 0.31, 0.71, 0.67] Hz @ 500 Hz block rate */
ch_xov_c:       .long 0x3F7C3C97, 0x3C290E8C, 0x38E29D3E, 0x3FB504F3
                /* LR4 BW2 160 Hz @ 48 kHz: [a1, a2, a3, k=sqrt(2)] */
ch_whp_c:       .long 0x3F7A6035, 0x3C7BB9D6, 0x397D1554, 0x3FB504F3
                /* Post-BBD BW2 HPF 240 Hz @ 48 kHz: [a1, a2, a3, k=sqrt(2)] */
ch_bbd_c:       .long 0x3EB33333, 0x3DA3D70A, 0x3DA35176, 0x40389D8A
                /* BBD ADAA1: [drv=0.35, b=0.08, f32(b/F0)=0.07974522, scale=2.884615] */
ch_mod_s:       .long 0x42D33333  /* 105.6  (+-2.20 ms @ 48 kHz) */
ch_mod_f:       .long 0x4175C28F  /*  15.36 (+-0.32 ms @ 48 kHz) */
ch_norm:        .long 0x3F13CD3A  /* 1/sqrt(3) = 0.5773503 */
ch_wlp_g:       .long 0x3F224C29  /* TPT 1-pole LP 16.0 kHz @ 48k (~12.5 kHz net rolloff) */
ch_bbd_f0:      .long 0x3F8068B1  /* sqrt(1 + 0.08^2) = 1.003195 */
ch_dim_c:       .long 0x3F7E266E, 0x3DF5C28F /* Dimension-D unit-RMS crossfeed [a=0.9927739, b=0.12] */

/* ---- Hyperrealistic Multi-Head Analog Tape Echo Tables (@ 24 kHz) ---- */
.balign 16
dly_lfo_inc:    .long 0x39F12C28, 0x3A8AEFB3, 0x3C0754F3, 0x3A41FC8F
                /* [0.23, 0.53, 4.13, 0.37] Hz @ 500 Hz block rate [wow1, wow2, flt, az] */
dly_lfo_dep:    .long 0x41828F5C, 0x40B851EC, 0x40028F5C, 0x400A3D71
                /* [16.32, 5.76, 2.04, 2.16] samples @ 24 kHz */
dly_out_m:      .long 0x3F3851EC, 0x3E23D70A, 0x3E0F5C29, 0x3E6147AE
                /* Multi-head stereo bloom: [0.72, 0.16, 0.14, 0.22] */
dly_hp_c:       .long 0x3C8A3939, 0x3D0E3C7C, 0x3B9A0D64, 0x3D50F2B5
                /* [65Hz HP, 135Hz bass HP, 18Hz DC, 200Hz Side HP] @ 24 kHz */
dly_hiir_c0:    .long 0x3D3A9CE2, 0x3D3A9CE2, 0x3E77975B, 0x3E77975B  /* HIIR-4c stage 0 */
dly_hiir_c1:    .long 0x3F0D350D, 0x3F0D350D, 0x3F5A1994, 0x3F5A1994  /* HIIR-4c stage 1 */
dly_sat_c:      .long 0x3F933333, 0x3DA3D70A, 0x3E801D38, 0x3E0F5C29
                /* Magnetic hysteresis: [drv=1.15, k_hyst=0.08, a_hyst=0.2502229, b=0.14] */
dly_duck_c:     .long 0x3C61FB8C, 0x3928070E, 0x3BAA3916, 0x3FE66666
                /* Ducking: [att3ms, rel260ms, sm8ms, amt=1.8] */
v_dly_len_i:    .long DLY_LEN, DLY_LEN, DLY_LEN, DLY_LEN
v_dly_bofs:     .long 0, DLY_STRIDE, 0, DLY_STRIDE
dly_bump_svf:   .long 0x3F7E0908, 0x3C3F8C05, 0x39106E00, 0x3F800000, 0x3EB23714, 0x00000000
                /* 90 Hz Q=1.25 +3.75 dB TPT-SVF Peak @ 24 kHz -> net +1.77 dB @ 96 Hz */
dly_ratios:     .long 0x3F7638BF, 0x3F1E377A  /* [R_offset=0.9618034, Head1_phi^-1=0.6180340] */
dly_fb_m:       .long 0x3F6147AE, 0x3DF5C28F  /* [h2=0.88, h1=0.12] (L1 norm = 1.000) */
dly_sat_c2:     .long 0x3E0DF9B3, 0x3F813F92, 0x3F54356B  /* [f32(b/F0), F0, scale] */
dly_slew_c:     .long 0x3A729D14, 0x3DF5C28F  /* [slew45ms=0.00092550, max=0.12] */
dly_in_m:       .long 0x3F3851EC, 0x3E8F5C29, 0x3E6147AE  /* [0.72, 0.28, 0.22] */

/* 19-tap Blackman Half-Band FIR (Tape Delay ONLY) */
fxm_hb_taps:    .long 0x3E9C9024, 0xBD95D207, 0x3CB1645A, 0xBB972291, 0x39AA8A13
fxm_hb_up_taps: .float 0.61157441, -0.14630901, 0.043308594, -0.00922455, 0.000650556

/* ---- Shimmer Filter, Opt-6p5o-2x & Velvet Allpass Tables ---- */
.balign 16
sh_hp240_svf:   .long 0x3F7A6035, 0x3C7BB9D6, 0x397D1554, 0x3F800000, 0xBFB504F3, 0xBF800000
/* 6-Pole Chebyshev-II Pre-AA LP (f_-3dB = 8.2 kHz, Rs = 80 dB, f_stop = 15497 Hz) */
sh_aa_s0:       .long 0x3E222FAC, 0x3E99FD6A, 0x3E222FAC, 0xBEE72474, 0x3D8D462A
sh_aa_s1:       .long 0x3E516071, 0x3E8D7C9B, 0x3E516071, 0xBF0EF2F2, 0x3E7985DE
sh_aa_s2:       .long 0x3E97524A, 0x3E8E126E, 0x3E97524A, 0xBF47D0F9, 0x3F262C7A
/* 11.5 kHz BW2 Silky Post-LP (Cytomic TPT-SVF) */
sh_post11k5_svf:.long 0x3E9FE93D, 0x3E95C5E8, 0x3E8C471E, 0x00000000, 0x00000000, 0x3F800000
/* Niemitalo Optimal 6-point 5th-order (2x) polynomial coefficients (18 floats = 72 B) */
sh_opt6_c0:     .long 0x3ECF6DB8, 0x3DBD7A0C, 0x3B19E203
sh_opt6_c1:     .long 0x3E911D7C, 0x3E5E3DD7, 0x3C5683CD
sh_opt6_c2:     .long 0xBE43EE07, 0x3E25C377, 0x3CF15675
sh_opt6_c3:     .long 0xBE28AB61, 0xBACA9170, 0x3D0B3BF2
sh_opt6_c4:     .long 0x3D1D861F, 0xBD6A007A, 0x3C98EC9B
sh_opt6_c5:     .long 0x3D30DCFD, 0xBC93AFC1, 0x3AC773C9
/* 4-stage stereo mutually-prime velvet allpass (disjoint from reverb ap_len_l/r!) */
sh_ap_len_l:    .long 43, 83, 139, 211
sh_ap_len_r:    .long 53, 97, 163, 239
sh_ap_masks:    .long 63, 127, 255, 255
sh_ap_offs_b:   .long 0, 512, 1536, 3584
sh_ap_g:        .long 0x3F0CCCCD, 0x3F051EB8, 0x3F147AE1, 0x3F0A3D71

/* Scalar constants */
sh_inc:         .long 0x39924925  /* 1.0 / 3584.0 */
sh_dmin:        .long 0x431C0000  /* 156.0 */
sh_wsola_bias:  .long 0x33DB2188  /* 0.002 / 140^2 */
sh_wsola_clamp: .long 0x43100000  /* 144.0 */
sh_wsola_ninf:  .long 0xF1000000  /* -1e30 */
sh_wsola_neps:  .long 0xAB8CBCCC  /* -1e-12 */
sh_5th_lp5k5:   .long 0x3F03628E  /* 1 - exp(-2*pi*5500/48000) */
sh_c001:        .long 0x3C23D70A  /* 0.01 */
fxm_fc_0125:    .long 0x3E000000  /* 0.125 = (pi/4)/(2*pi) for exact sin/cos(mix*pi/4) */
fxm_fc_16:      .float 16.0
fxm_fc_9600:    .float 9600.0     /* 400 ms safe default @ 24 kHz */
fxm_fc_23850:   .float 23850.0
fxm_fc_23900:   .float 23900.0

/* Texture delay base table (D_ms = 220 + b*10 @ 24 kHz) */
fxm_tex_delay_b:.byte 19,33,29,24,12,27,38,17, 26,35,23,41,6,14,44,21
/* Texture 0..15 -> room T60 scale (%): keys/strings in a scoring stage, choir/organ/drone in a cathedral */
fx_tex_t60_u8:  .byte 75, 85, 100, 100, 100, 95, 150, 80, 90, 180, 85, 100, 80, 100, 160, 100
/* Texture 0..15 -> +12st shimmer level (%). < 100 marks an acoustic instrument: no +7st either */
fx_tex_oct_u8:  .byte 25, 30, 100, 100, 100, 20, 50, 35, 30, 30, 100, 100, 100, 100, 100, 100
/* Texture 0..15 -> reverb send (%): how far back the player sits. Close piano, far organ.
 * Choir stays below 200: more hides its quick start behind the slower build of the reverb */
fx_tex_dist_u8: .byte 130, 190, 130, 130, 100, 200, 190, 150, 170, 200, 120, 120, 100, 100, 160, 130
fx_room_min:    .float 0.55       /* smallest room; 0.5 lets the short tails ring more */
fx_room_ref:    .float 2.8        /* T60 (s) of the full-size hall the ER/FDN lengths describe */
/* Feel 0..15 -> +7st fifth halo (*0.01) */
sh_cat_5th_u8:  .byte 18, 0, 6, 10, 12, 18, 16, 0, 14, 4, 10, 0, 22, 12, 24, 20

.balign 32
/* ---- Stage 2 .rodata (24-Tap 3-Zone ER, Diffuser, 16-Line Velvet FDN) ---- */
/* ---- 24-Tap 3-Zone 3D Scoring-Stage ER Tables (384 B, 32-byte aligned) ----
 * Contiguous block addressed from single base pointer `er_tbl`:
 *   +0   er_dl[24] (96 B): prime delays L (6.52..74.10 ms)
 *   +96  er_dr[24] (96 B): prime delays R (6.60..74.40 ms, alternating binaural ITDs)
 *   +192 er_gs[24] (96 B): signed ipsilateral gains (energy-calibrated * 0.675)
 *   +288 er_gc[24] (96 B): signed contralateral gains
 * The signs are searched so that dry + echoes stay even from 100 Hz to 6 kHz in every room size
 * and in mono: pure organ tones and high bells expose any comb.
 */
er_tbl:
er_dl:
    .long 313, 401, 449, 509, 619, 647, 751, 859
    .long 967, 1013, 1181, 1249, 1423, 1459, 1699, 1787
    .long 1979, 2089, 2389, 2591, 2663, 3067, 3257, 3557
er_dr:
    .long 317, 379, 467, 499, 641, 613, 761, 839
    .long 997, 971, 1193, 1291, 1399, 1487, 1667, 1811
    .long 2011, 2063, 2399, 2551, 2689, 3083, 3229, 3571
er_gs:
    .float -0.102930747, 0.0912194997, 0.0930622518, 0.0838012472, 0.0888030007, -0.0936292484, 0.0876554996, -0.0734400004
    .float 0.0896129981, -0.0948240012, -0.0869872496, -0.0783405006, -0.0825660005, -0.0274589993, -0.0250965003, 0.0683235005
    .float 0.0870480016, 0.0974767506, 0.0841995031, -0.0214920007, 0.0303547494, 0.0667304993, -0.0732240006, 0.0324202515
er_gc:
    .float 0.0952222496, -0.03804975, -0.0479857512, -0.0730485022, 0.0472095013, 0.0346882492, -0.0635512471, 0.0448605008
    .float 0.0319882482, -0.0252989996, 0.0694440007, -0.0314482488, -0.0259402506, -0.0707467496, 0.0679657534, 0.0471689999
    .float 0.0438547507, -0.0465749986, -0.0549720004, -0.0823905021, -0.0723330006, -0.0281204991, 0.0315090008, 0.0606082492

/* 3-Zone Distance-Progressive Air/Wall LP (9.5 / 5.2 / 2.6 kHz exact -3 dB) */
v_er_zlp_a:      .long 0x3F2B6B9A, 0x3F2B6B9A, 0x3EF6420C, 0x3EF6420C, 0x3E9283F4, 0x3E9283F4, 0x00000000, 0x00000000

/* ---- 16-Line Split-Bank Prime FDN Tables (32-byte aligned) ---- */
v_fdn_primes_a:  .float 1181.0, 1277.0, 1367.0, 1481.0, 1597.0, 1723.0, 1861.0, 2003.0
v_fdn_primes_b:  .float 2153.0, 2333.0, 2521.0, 2749.0, 3011.0, 3319.0, 3659.0, 4019.0
/* Mutually-prime Paraunitary Velvet Scattering delays (<= 255) */
v_fdn_scatd_a:   .long 19, 29, 37, 47, 59, 71, 83, 97
v_fdn_scatd_b:   .long 113, 131, 149, 167, 181, 199, 223, 241
/* 16 uncorrelated prime LFO increments (cycles per 96 samples: 0.19..0.83 Hz @ 48 kHz) */
v_fdn_inc96_a:   .long 0x39C73ABD, 0x39F12C28, 0x3A180B24, 0x3A22877F, 0x3A41FC8F, 0x3A56F545, 0x3A61719F, 0x3A766A55
v_fdn_inc96_b:   .long 0x3A8AEFB3, 0x3A9AAA3B, 0x3A9FE868, 0x3AAFA2F0, 0x3ABA1F4B, 0x3ABF5D79, 0x3ACF1801, 0x3AD9945B
/* Deterministic initial LFO phases [0, 1) */
v_fdn_ph0_a:     .long 0x00000000, 0x3EBD70A4, 0x3F35C28F, 0x3E428F5C, 0x3F07AE14, 0x3F63D70A, 0x3DE147AE, 0x3F2B851F
v_fdn_ph0_b:     .long 0x3E947AE1, 0x3F547AE1, 0x3ED1EB85, 0x3F7851EC, 0x3E051EB8, 0x3F1C28F6, 0x3D8F5C29, 0x3EF0A3D7
/* Proportional Sub-Control + DC Blocker TPT corners: f_dc[i] = 14.5 * sqrt(eff_M[i] / mean) Hz */
v_fdn_gcdc_a:    .long 0x3A307CA0, 0x3A381C82, 0x3A3EE3A2, 0x3A472259, 0x3A4F4CFA, 0x3A57C229, 0x3A6096FE, 0x3A696B5E
v_fdn_gcdc_b:    .long 0x3A727612, 0x3A7CD287, 0x3A83958C, 0x3A898193, 0x3A8FDC0D, 0x3A9704DB, 0x3A9EA15B, 0x3AA62A1B

/* Lossless 16x16 Orthogonal Butterfly Tables (192 B each: dinA, dinB, doutA, doutB, permA, permB) */
q16_tbl1:
    .long 0x00000000, 0x80000000, 0x80000000, 0x00000000, 0x80000000, 0x00000000, 0x80000000, 0x00000000
    .long 0x80000000, 0x00000000, 0x00000000, 0x80000000, 0x00000000, 0x80000000, 0x00000000, 0x80000000
    .long 0x00000000, 0x00000000, 0x80000000, 0x00000000, 0x00000000, 0x80000000, 0x80000000, 0x00000000
    .long 0x00000000, 0x80000000, 0x00000000, 0x00000000, 0x80000000, 0x00000000, 0x00000000, 0x80000000
    .long 1, 2, 3, 4, 5, 6, 7, 0
    .long 3, 4, 5, 6, 7, 0, 1, 2

q16_tbl2:
    .long 0x00000000, 0x00000000, 0x80000000, 0x80000000, 0x00000000, 0x80000000, 0x00000000, 0x80000000
    .long 0x00000000, 0x80000000, 0x80000000, 0x00000000, 0x80000000, 0x80000000, 0x00000000, 0x00000000
    .long 0x80000000, 0x00000000, 0x00000000, 0x80000000, 0x00000000, 0x00000000, 0x80000000, 0x00000000
    .long 0x80000000, 0x80000000, 0x00000000, 0x00000000, 0x00000000, 0x80000000, 0x00000000, 0x80000000
    .long 5, 6, 7, 0, 1, 2, 3, 4
    .long 2, 3, 4, 5, 6, 7, 0, 1

/* Orthonormal Stereo Injection & Post-Scattering Multi-Tap Extraction (pi/8 quadrature) */
v_fdn_wl_a:      .long 0x3EA73D75, 0x3E0A8BD4, 0xBEA73D75, 0xBE0A8BD4, 0x3E0A8BD4, 0xBEA73D75, 0xBE0A8BD4, 0x3EA73D75
v_fdn_wl_b:      .long 0xBEA73D75, 0xBE0A8BD4, 0x3EA73D75, 0x3E0A8BD4, 0xBE0A8BD4, 0x3EA73D75, 0x3E0A8BD4, 0xBEA73D75
v_fdn_wr_a:      .long 0x3E0A8BD4, 0xBEA73D75, 0xBE0A8BD4, 0x3EA73D75, 0xBEA73D75, 0xBE0A8BD4, 0x3EA73D75, 0x3E0A8BD4
v_fdn_wr_b:      .long 0xBE0A8BD4, 0x3EA73D75, 0x3E0A8BD4, 0xBEA73D75, 0x3EA73D75, 0x3E0A8BD4, 0xBEA73D75, 0xBE0A8BD4
v_fdn_tapl_a:    .long 0x3E0A8BD4, 0xBE0A8BD4, 0x3EA73D75, 0xBEA73D75, 0xBE0A8BD4, 0x3EA73D75, 0xBEA73D75, 0x3E0A8BD4
v_fdn_tapl_b:    .long 0x3EA73D75, 0xBEA73D75, 0x3E0A8BD4, 0xBE0A8BD4, 0xBEA73D75, 0x3E0A8BD4, 0xBE0A8BD4, 0x3EA73D75
v_fdn_tapr_a:    .long 0xBEA73D75, 0x3EA73D75, 0x3E0A8BD4, 0xBE0A8BD4, 0x3EA73D75, 0x3E0A8BD4, 0xBE0A8BD4, 0xBEA73D75
v_fdn_tapr_b:    .long 0x3E0A8BD4, 0xBE0A8BD4, 0xBEA73D75, 0x3EA73D75, 0xBE0A8BD4, 0xBEA73D75, 0x3EA73D75, 0x3E0A8BD4

/* AVX2 Masks, Butterfly Signs & Index Helpers (32-byte aligned) */
rev_fdn_scc:     .long 0, 0, 0x80000000, 0x80000000, 0, 0, 0x80000000, 0x80000000
rev_fdn_sf0:     .long 0, 0, 0, 0, 0x80000000, 0x80000000, 0x80000000, 0x80000000
v_fdn_mask_a:    .long 2047, 2047, 2047, 2047, 2047, 2047, 2047, 2047
v_fdn_mask_b:    .long 4095, 4095, 4095, 4095, 4095, 4095, 4095, 4095 /* shared with ER PRE_MASK */
v_scat_mask:     .long 255, 255, 255, 255, 255, 255, 255, 255

/* 4-Stage Mod-Gain Cross-Coupled Stereo Input Diffuser Tables */
ap_inc96_8:      .long 0x3A61719F, 0x3AAFA2F0, 0x3AE94EE4, 0x3A8AEFB3, 0x3A61719F, 0x3AAFA2F0, 0x3AE94EE4, 0x3A8AEFB3
ap_g0_8:         .long 0x3F1EB852, 0x3F147AE1, 0x3F0A3D71, 0x3F000000, 0x3F1EB852, 0x3F147AE1, 0x3F0A3D71, 0x3F000000
ap_ph0_8:        .long 0x3E051EB8, 0x3ED1EB85, 0x3F3AE148, 0x3F63D70A, 0x3EC28F5C, 0x3F28F5C3, 0x3F7AE148, 0x3E0F5C29
ap_len_l:        .long 137, 223, 367, 541
ap_len_r:        .long 163, 241, 401, 587
ap_masks:        .long 255, 255, 511, 1023
ap_offs_b:       .long 0, 2048, 4096, 8192

/* 16-Byte Aligned Filter Coefficients & Scalar Float32 Constants */
.balign 16
er_shp_c:        .long 0x3F797355, 0x3C924D43, 0x39AB9C66, 0x3FB504F3  /* [a1,a2,a3,k=sqrt(2)] BW2 280 Hz x2 = LR4 */
svf_rev_side275: .long 0x3F7990E5, 0x3C8FC156, 0x39A59CAC, 0x3F800000, 0xBFB504F3, 0xBF800000 /* BW2 275 Hz x2 = LR4 */
v_er_hp140:      .long 0x3C94C140  /* 0.01815856 (140 Hz 1-pole ER HPF) */
v_er_cpre:       .long 0x3F51EB85  /* 0.8200 (pre-delay direct send) */
v_er_cfeed:      .long 0x3FB0A3D7  /* 1.3800 (ER->FDN smooth crossfade) */
rev_sh_to_rev:   .long 0x3EA3D70A  /* 0.3200 (native 48k shimmer -> reverb send) */
rev_sh_to_dir:   .long 0x3DE147AE  /* 0.1100 (native 48k shimmer -> direct crystalline halo) */
rev_fdn_k:       .long 0xB916E6F8  /* -3 * ln(10) / 48000 */
v_fdn_gch:       .float 0.3118269   /* 6500 Hz TPT air high-shelf */
v_fdn_gcl:       .long 0x3C989C10  /* 0.01862910388 (290 Hz TPT warmth low-shelf) */
v_fdn_inv_lor:   .long 0x3F5E9BD3  /* 1 / 1.15 = 0.86956522 */
v_fdn_glo_cap:   .long 0x3F7F9DB2  /* 0.9985 strict passivity ceiling */
rev_fdn_mod_a:   .float 20           /* samples (+-0.4 ms): keeps single tail modes from ringing on held tones */
v_in_hp85:       .long 0x3C354927  /* 0.01106480371 (85 Hz 1-pole input HPF) */
v_rev_gmc:       .long 0x3CAD385C  /* 0.02114503757 (330 Hz TPT Mid LF shelf) */
v_rev_mcomp:     .long 0x3ED413CD  /* sqrt(2) - 1 = 0.41421356 */
ap_mod_g:        .long 0x3D8F5C29  /* 0.07 */
ap_rot_c:        .long 0x3F6C835E  /* cos(pi/8) = 0.92387953 */
ap_rot_s:        .long 0x3EC3EF15  /* sin(pi/8) = 0.38268343 */
rev_fc_008:      .float 0.08
rev_fc_060:      .float 0.60
rev_fc_085:      .float 0.85
rev_fc_095:      .float 0.95
rev_air:         .float 1.28        /* 1/s: treble decay rate from air, fits 4, 8 and 12 kHz through the 6.5 kHz shelf */
rev_air_wall:    .float 1.5
rev_fc_9:        .float 9.0
rev_n10:         .float -10.0
rev_exp_1_16:    .float 0.0625
rev_exp_c3:      .long 0x3E2AAAAB  /* 1/6 */
rev_exp_c4:      .long 0x3D2AAAAB  /* 1/24 */
rev_exp_c5:      .long 0x3C088889  /* 1/120 */

.balign 16
/* ---- Stage 3 & 4 .rodata (Mastering EQ, BS.1770-4 Limiter, Noise Shaper) ---- */
/* Master bus Cytomic TPT-SVFs @ 48 kHz: (a1, a2, a3, m0, m1, m2) */
.balign 16
svf_sub_hp25:    .long 0x3F7F6886, 0x3AD5F876, 0x36334176, 0x3F800000, 0xBFB504F3, 0xBF800000
svf_side_hp185:  .long 0x3F7BA757, 0x3C4305C6, 0x391722AE, 0x3F800000, 0xBFB504F3, 0xBF800000 /* BW2 185 Hz x2 = LR4 */
svf_side_air:    .long 0x3F3FBC8E, 0x3E146A97, 0x3CE5C47F, 0x3F9820D7, 0xBE1AE364, 0xBE4106BA /* +1.5 dB @ 2.8 kHz Q=0.65 */
svf_low_warm:    .long 0x3F7DFFE8, 0x3BA5E170, 0x37D8AA2B, 0x3F800000, 0x3DA789BC, 0x3DDF970C /* +0.9 dB @ 80 Hz Q=0.65 Pultec */
svf_mud_320:     .long 0x3F799802, 0x3CA74DC7, 0x39E049FB, 0x3F800000, 0xBE379631, 0x00000000 /* -1.4 dB @ 320 Hz Q=0.90 */
svf_silk_3800:   .long 0x3F33A744, 0x3E36812D, 0x3D3966AB, 0x3F800000, 0x3E7E326B, 0x00000000 /* +1.4 dB @ 3.8 kHz Q=0.65 */
svf_air_9500:    .long 0x3EB18F75, 0x3E892002, 0x3E53CBBB, 0x3FACAAD1, 0xBEA0031E, 0xBEB2AB43 /* +2.6 dB @ 9.5 kHz Q=0.60 */
svf_ult_lp19k:   .long 0x3D93EDC8, 0x3E59E464, 0x3F2078EF, 0x00000000, 0x00000000, 0x3F800000 /* BW2 19 kHz LPF */

/* Exact 48-tap ITU-R BS.1770-4 Annex 2 polyphase FIR (12 x 4 floats, newest->oldest) */
.balign 16
bs1770_taps:
    .long 0xBC07C8D6, 0xBC9F4C26, 0xBCF5A05B, 0x3ADFA525  /* tap  0 */
    .long 0x3C739D08, 0x3D0B41BE, 0x3CF6A774, 0x3C33B6FE  /* tap  1 */
    .long 0xBCD9A794, 0xBD751CCF, 0xBD59E0B8, 0xBCA0BEB3  /* tap  2 */
    .long 0x3D42B0E8, 0x3DD5C454, 0x3DBB8F56, 0x3D07C8D6  /* tap  3 */
    .long 0xBDD12B07, 0xBE52CFEC, 0xBE2F3A2A, 0xBD731D3C  /* tap  4 */
    .long 0x3F787B0E, 0x3F4D28E2, 0x3EF4BA26, 0x3E0C66F6  /* tap  5 */
    .long 0x3E0C66F6, 0x3EF4BA26, 0x3F4D28E2, 0x3F787B0E  /* tap  6 */
    .long 0xBD731D3C, 0xBE2F3A2A, 0xBE52CFEC, 0xBDD12B07  /* tap  7 */
    .long 0x3D07C8D6, 0x3DBB8F56, 0x3DD5C454, 0x3D42B0E8  /* tap  8 */
    .long 0xBCA0BEB3, 0xBD59E0B8, 0xBD751CCF, 0xBCD9A794  /* tap  9 */
    .long 0x3C33B6FE, 0x3CF6A774, 0x3D0B41BE, 0x3C739D08  /* tap 10 */
    .long 0x3ADFA525, 0xBCF5A05B, 0xBC9F4C26, 0xBC07C8D6  /* tap 11 */

/* 16-byte aligned vector constant for C2 rsqrt Newton-Raphson step */
.balign 16
mc_1p5_v:        .float 1.5, 1.5, 1.5, 1.5

/* Master bus scalar IEEE-754 float32 constants */
mc_half_neg:     .float -0.5
mc_third:        .long 0x3EAAAAAB  /* 1/3 = 0.333333343 (Thiran 0.5-samp AP) */
mc_sat_g2:       .long 0x3DFAE148  /* 0.35^2 = 0.1225 (ADAA1 console drive^2) */
mc_xfmr_a:       .long 0x3D03DF2C  /* 1 - exp(-2*pi*250/48000) = 0.03219526 */
mc_xfmr_k2:      .long 0x3CCCCCCD  /* 0.025 (LF iron-core H2 warmth) */
mc_sat_dc:       .long 0x3AAB75EA  /* 1 - exp(-2*pi*10/48000) = 0.00130814 */
mc_sc_g:         .long 0x3BFF5BE3  /* tan(pi*120/48000)/(1+tan) = 0.00779294 */
mc_ms_a:         .float 0.00208116
mc_l2_c2:        .float -0.34484843
mc_l2_c1:        .float  2.02466578
mc_l2_c0:        .float -1.67487759
mc_gl_thr:       .float  4.65069933 /* -(-4.65069933) = -14 dBFS power threshold */
mc_gl_hw:        .float  0.99657843 /* 6 dB soft knee half-width in log2 power */
mc_gl_ksc:       .float -0.06271458 /* -0.25 / (4 * hw) */
mc_gl_n025:      .float -0.25       /* 2:1 ratio on power (log2_ms) */
mc_gl_fa:        .float  0.00138792 /* 15 ms fast attack (shared by limiter slow att) */
mc_gl_fr:        .float  0.00032046 /* 65 ms fast release */
mc_gl_sa:        .float  0.00034698 /* 60 ms slow attack */
mc_gl_sr:        .float  0.00006510 /* 320 ms slow release */
mc_gl_n6:        .float -6.0
mc_e2_c1:        .float  0.69514614
mc_e2_c2:        .float  0.22756439
mc_e2_c3:        .float  0.07711909
mc_gl_mkup:      .float  1.18850223 /* +1.5 dB makeup gain */
mc_lim_th:       .long 0x3F5851EC  /* 0.845 (-1.46 dBTP target ceiling) */
mc_lim_att:      .long 0x3E800000  /* 0.25 (99.94% settled over 26 LA samples) */
mc_lim_relf:     .long 0x39C68E6C  /* 55 ms fast release = 0.00037872 */
mc_lim_rels:     .long 0x38AEC161  /* 250 ms slow release = 0.00008333 */
mc_c2_knee:      .long 0x3F51EB85  /* 0.820 (-1.72 dBFS safety knee) */
mc_c2_span:      .long 0x3D851EB8  /* 0.065 (ceil = 0.885 = -1.06 dBFS) */
mc_c2_ispan:     .long 0x41762762  /* 1/0.065 = 15.384615 */
mc_pk_dec:       .long 0x3F7ED917  /* 0.99560547 (exact v3 peak meter decay) */
mc_32767:        .float 32767.0
mc_32766:        .long 0x46FFFC00  /* 32766.0 (strict 0-clip ceiling) */
mc_i2_24:        .long 0x33800000  /* 2^-24 = 5.96046448e-8 */
mc_ns_c1:        .long 0x3F91EB85  /* +1.140 (2nd-order NTF c1) */
mc_ns_c2:        .long 0xBED70A3D  /* -0.420 (2nd-order NTF c2) */
mc_dith_open:    .long 0x3DD435AD  /* 0.103618 (-110 dBFS open threshold in 16-bit LSB units) */
mc_dith_thr:     .long 0x3D54B6A6  /* 0.051932 (-116 dBFS hold threshold in 16-bit LSB units) */
mc_dith_att:     .long 0x3B888889  /* 0.004166667 (~5 ms smooth attack ramp) */
mc_dith_dec:     .long 0x3F7EB852  /* 0.995 (~4.2 ms tau smooth auto-black decay) */

/* ================================================================== */
/* BSS: Public Telemetry, Macro/Slew State & Deterministic FX Pools   */
/* ================================================================== */
.section .bss
.balign 32
fx_zero_start:
fx_macro_offs:  .zero 8
.globl fx_scope_l, fx_scope_pos, fx_peak_l, fx_peak_r
fx_scope_l:     .zero FX_SCOPE_LEN * 2
fx_scope_pos:   .zero 4
fx_peak_l:      .zero 4
fx_peak_r:      .zero 4                 /* MUST remain adjacent at fx_peak_l + 4! */

.balign 32
fx_p_tgt:       .zero FP_BYTES
fx_p_cur:       .zero FP_BYTES
fx_has_rend:    .zero 4
fx_fdn_dirty:   .zero 4
fx_pan_tgt:     .zero 8                 /* f32 L, R: how far the players' dry sound is turned down, 0 = not at all */
fx_pan_cur:     .zero 8
fx_rev_act:     .zero 4
fx_rev_qcnt:    .zero 4
.balign 32
fx_glue_zero_end:
fx_send_g:      .zero 4                 /* s16 -> hall input for fx_send_ptr: the same seat whatever the cue's own send is */
fx_hall_only:   .zero 4                 /* 1 = reverb without the dry sound (dsp_fx_add_hall) */
.balign 8
.globl fx_send_ptr
fx_send_ptr:    .zero 8                 /* s16 stereo that only the room hears, one frame per rendered frame; 0 = none */
fx_room_lock:   .zero 8                 /* f32 T60, HF ratio of a shared room; 0 = off. Survives dsp_fx_init */

.balign 32
/* ---- Stage 1 & 1.5 .bss (244,192 B = 238.47 KiB; contiguous L/R pools!) ---- */
fx_mod_zero_start:

/* 32-byte aligned vector state (224 B) */
ch_dcur:        .zero 32          /* 8 f32: current chorus delays */
sh_oct_ph:      .zero 32          /* +0:  8 f32 octave grain phases */
sh_oct_ofs:     .zero 32          /* +32: 8 f32 octave WSOLA offsets */
sh_5th_ph:      .zero 32          /* +0:  8 f32 fifth grain phases */
sh_5th_ofs:     .zero 32          /* +32: 8 f32 fifth WSOLA offsets */
dly_hiir_up:    .zero 32          /* 8 f32: 2x HIIR-4c upsample s0[4], s1[4] */
dly_hiir_dn:    .zero 32          /* 8 f32: 2x HIIR-4c downsample ds0[4], ds1[4] */

/* 16-byte aligned SSE filter/LFO state (192 B -> offset 416 B) */
ch_lfo_ph:      .zero 16          /* [pLs, pRs, pLf, pRf] */
ch_xov1_st:     .zero 16          /* LR4 Stage 1 BW2 SVF */
ch_xov2_ic1:    .zero 16          /* LR4 Stage 2 packed SVF ic1 [hiL,hiR,loM,loM] */
ch_xov2_ic2:    .zero 16          /* LR4 Stage 2 packed SVF ic2 [hiL,hiR,loM,loM] */
ch_whp_st:      .zero 16          /* Post-BBD 240 Hz BW2 HPF */
dly_lfo_ph:     .zero 16          /* [p_wow1, p_wow2, p_flt, p_az] */
dly_bump_st:    .zero 16          /* 90 Hz Magnetic Head-Bump SVF */
sh_hp_st:       .zero 16          /* 240 Hz BW2 HPF SVF stereo state */
sh_aa0_st:      .zero 16          /* Cheby-II stage 0 DF2T stereo state */
sh_aa1_st:      .zero 16          /* Cheby-II stage 1 DF2T stereo state */
sh_aa2_st:      .zero 16          /* Cheby-II stage 2 DF2T stereo state */
sh_post_st:     .zero 16          /* 11.5 kHz BW2 Post-LP SVF stereo state */

/* 8-byte stereo scalar pairs (104 B -> offset 520 B) */
ch_bbd_wp:      .zero 8           /* BBD ADAA1 prev w [L, R] */
ch_bbd_Fp:      .zero 8           /* BBD ADAA1 prev F1(w) [L, R] */
ch_wlp_lr:      .zero 8           /* 16 kHz TPT 1-pole LP state */
dly_hiir_odd:   .zero 8           /* 2x HIIR-4c odd sample delay [L, R] */
dly_adaa_wp:    .zero 8           /* Tape ADAA1 prev w [L, R] */
dly_adaa_Fp:    .zero 8           /* Tape ADAA1 prev F1(w) [L, R] */
dly_hyst_m:     .zero 8           /* Magnetic flux hysteresis lag [mL, mR] */
dly_lp1_lr:     .zero 8           /* Feedback LP pole 1 [L, R] */
dly_lp2_lr:     .zero 8           /* Feedback LP pole 2 [L, R] */
dly_hp_lr:      .zero 8           /* Feedback sub-rumble HP [L, R] */
dly_dc_lr:      .zero 8           /* Feedback 18 Hz DC servo [L, R] */
dly_side_hp:    .zero 8           /* Output 2x 200 Hz Side HPF [s1, s2] */
sh_5th_lp:      .zero 8           /* +7st warm 5.5 kHz 1-pole LP stereo state */

/* 4-byte counters, slews & activity flags (56 B -> offset 576 B, exact mult of 32!) */
ch_w:           .zero 4           /* Chorus ring write idx 0..1439 */
fx_ch_act:      .zero 4           /* 1 once chorus active (click-free live mute) */
dly_dcur:       .zero 4           /* Slewed capstan base delay @ 24 kHz */
dly_env:        .zero 4           /* Ducking attack/release envelope */
dly_duck_s:     .zero 4           /* C1 smoothed ducking gain (init -> 1.0) */
dly_w:          .zero 4           /* Delay ring write idx 0..23999 */
fx_dly_act:     .zero 4           /* 1 while delay active/decaying (gates HB FIR!) */
fx_dly_qcnt:    .zero 4           /* Quiet block counter for delay auto-sleep */
sh_w:           .zero 4           /* Shimmer ring write idx 0..4095 */
sh_ap_w:        .zero 4           /* Velvet allpass write counter */
sh_5th_mix:     .zero 4           /* Feel/texture-aware +7st blend [0..0.24] */
sh_oct_mix:     .zero 4           /* +12st octave blend (per texture) */
fx_sh_act:      .zero 4           /* 1 while shimmer state is warm/active */
fx_sh_qcnt:     .zero 4           /* Muted block counter for shimmer auto-sleep flush */

/* Half-Band FIR history (Tape Delay ONLY: 1,424 B; hb_sh_l/r DELETED!) */
.balign 32
hb_dn_l:        .zero (18 + 96) * 4     /* 456 B */
hb_dn_r:        .zero (18 + 96) * 4     /* 456 B */
hb_up_l:        .zero (9 + 48 + 7) * 4  /* 256 B */
hb_up_r:        .zero (9 + 48 + 7) * 4  /* 256 B */

/* Contiguous float32 delay pools (242,176 B = 236.50 KiB) */
.balign 32
chorus_l:       .zero CH_STRIDE * 4       /*   5,824 B */
chorus_r:       .zero CH_STRIDE * 4       /*   5,824 B (contiguous with chorus_l!) */
delay_l:        .zero DLY_STRIDE * 4      /*  96,064 B */
delay_r:        .zero DLY_STRIDE * 4      /*  96,064 B (contiguous with delay_l!) */
shim_buf_l:     .zero SHIM_LEN * 4        /*  16,384 B */
shim_buf_r:     .zero SHIM_LEN * 4        /*  16,384 B (contiguous with shim_buf_l!) */
sh_ap_buf:      .zero SHIM_AP_FLOATS * 4  /*   5,632 B */
fx_mod_zero_end:

.balign 32
/* ---- Stage 2 .bss (262,944 B = 256.78 KiB) ---- */
fx_rev_bss_start:
/* 32-byte aligned vector state (704 B) */
fdn_sH:          .zero 64          /* 16 f32: TPT high-shelf states */
fdn_sL:          .zero 64          /* 16 f32: TPT low-shelf states */
fdn_sDC:         .zero 64          /* 16 f32: TPT proportional sub/DC states */
fdn_ghi:         .zero 64          /* 16 f32: high-band gain */
fdn_dmh:         .zero 64          /* 16 f32: g_mid - g_hi */
fdn_rlom1:       .zero 64          /* 16 f32: g_lo/g_mid - 1 */
fdn_ph:          .zero 64          /* 16 f32: delay LFO phases */
fdn_dcur:        .zero 64          /* 16 f32: current delays */
fdn_dinc:        .zero 64          /* 16 f32: per-sample delay inc */
ap_ph:           .zero 32          /* 8 f32: [phL0..3, phR0..3] (quadrature) */
ap_gcur:         .zero 32          /* 8 f32: [gL0..3, gR0..3] */
ap_ginc:         .zero 32          /* 8 f32: [incL0..3, incR0..3] */
fdn_len:         .zero 64          /* 16 f32: line lengths scaled to this cue's room */
er_d:            .zero 192         /* 48 u32: ER delays L[24], R[24] scaled to this cue's room */
er_zlp_st:       .zero 32          /* 8 f32: [z0L, z0R, z1L, z1R, z2L, z2R, 0, 0] */
/* 16-byte aligned SVF state (48 B) */
er_shp_st:       .zero 16          /* 4 f32: [ic1a, ic2a, ic1b, ic2b] LR4 280 Hz ER Side HPF */
rev_side_hp1:    .zero 16          /* 4 f32: BW2 275 Hz Late Side HPF stage 1 */
rev_side_hp2:    .zero 16          /* 4 f32: BW2 275 Hz Late Side HPF stage 2 (LR4) */
/* 8-byte / 4-byte scalar state (24 B) */
er_hp_ms:        .zero 8           /* 2 f32: [hp_M, hp_S] 140 Hz 1-pole ER HPF */
in_hp_lr:        .zero 8           /* 2 f32: [hp_L, hp_R] 85 Hz 1-pole diffuser input HPF */
rev_mid_lp:      .zero 4           /* 1 f32: 330 Hz TPT Mid +3.01 dB LF shelf state */
rev_late_g:      .zero 4           /* 1 f32: late-field output gain for this cue's room */
fdn_w:           .zero 4           /* u32: unified ring write index (mod 4096) */
/* Delay pools (262,144 B = 256.00 KiB, all 32-byte aligned) */
.balign 32
rev_pre_l:       .zero PRE_LEN * 4         /*  16,384 B ( 16 KiB) */
rev_pre_r:       .zero PRE_LEN * 4         /*  16,384 B ( 16 KiB) */
ap_buf:          .zero AP_FLOATS * 4       /*  16,384 B ( 16 KiB) */
fdn_scat_a:      .zero SCAT_LEN * 8 * 4    /*   8,192 B (  8 KiB) */
fdn_scat_b:      .zero SCAT_LEN * 8 * 4    /*   8,192 B (  8 KiB) */
fdn_pool_a:      .zero FDN_A_LEN * 8 * 4   /*  65,536 B ( 64 KiB) */
fdn_pool_b:      .zero FDN_B_LEN * 8 * 4   /* 131,072 B (128 KiB) */
fx_rev_bss_end:

.balign 32
/* ---- Stage 3 & 4 .bss (800 B = 0.78 KiB) ---- */
m_master_zero_start:
m_sub_hp:        .zero 16
m_side_hp:       .zero 16
m_side_hp2:      .zero 16
m_side_air:      .zero 16
m_low_warm:      .zero 16
m_mud:           .zero 16
m_silk:          .zero 16
m_air:           .zero 16
m_ult_lp:        .zero 16
m_sat_xprev:     .zero 8
m_sat_rprev:     .zero 8          /* initialized to [1.0, 1.0] */
m_sat_ap:        .zero 8
m_sat_phi:       .zero 8
m_sat_dc:        .zero 8
m_gl_schp:       .zero 8          /* 120 Hz TPT 1-pole SC-HPF [sL, sR] */
m_gl_ms:         .zero 4
m_gl_grf:        .zero 4
m_gl_grs:        .zero 4
m_lim_g:         .zero 4          /* fast limiter gain (initialized to 1.0) */
m_lim_gs:        .zero 4          /* slow limiter hold gain (initialized to 1.0) */
m_lim_w:         .zero 4
m_dith_e1:       .zero 8          /* 2nd-order NS error e[n-1] [L, R] */
m_dith_e2:       .zero 8          /* 2nd-order NS error e[n-2] [L, R] */
m_dith_g:        .zero 4          /* auto-black gate gain [0..1] */
.balign 32
m_tp_lr:         .zero 96         /* 3 x ymm: [L0..3|R0..3], [L4..7|R4..7], [L8..11|R8..11] */
m_pk_ring:       .zero 128        /* 32-sample sliding true-peak max ring */
lim_buf_l:       .zero LIM_LA * 4 /* 128 B */
lim_buf_r:       .zero LIM_LA * 4 /* 128 B */
fx_dither_l:     .zero 32
fx_dither_r:     .zero 32
m_master_zero_end:

/* ================================================================== */
/* Public FX ABI (Preserved 100% for src/dsp.s & src/ui.s)            */
/* ================================================================== */
.section .text

.globl dsp_fx_set_macros
dsp_fx_set_macros:
    xor eax, eax
    test rdi, rdi
    jz .Lfsm_s
    mov rax, [rdi]
.Lfsm_s:
    mov [rip + fx_macro_offs], rax
    xor eax, eax
    ret

/* dsp_fx_lock_room(edi): 1 = every cue loaded from now on plays in the current cue's room, 0 = its own again.
 * Only the hall is shared; each cue keeps its distance (reverb send) and pre-delay. */
.globl dsp_fx_lock_room
dsp_fx_lock_room:
    xor eax, eax
    test edi, edi
    jz .Lflr_s
    mov ecx, [rip + fx_p_tgt + FP_T60]
    mov eax, [rip + fx_p_tgt + FP_HF_RAT]
    shl rax, 32
    or rax, rcx
.Lflr_s:
    mov [rip + fx_room_lock], rax
    ret

/* dsp_fx_set_pan(xmm0 = left gain, xmm1 = right gain, 0..1): places the player in front of the effects, so
 * the room answers from both sides. dsp_fx_init centres it. Glides over 10 ms while sounding. */
.globl dsp_fx_set_pan
dsp_fx_set_pan:
    vunpcklps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + v_one]
    vsubps xmm0, xmm1, xmm0
    vmovlps [rip + fx_pan_tgt], xmm0
    cmp DWORD PTR [rip + fx_has_rend], 0
    jne .Lfsp_r
    vmovlps [rip + fx_pan_cur], xmm0
.Lfsp_r:
    ret

.globl dsp_fx_update_live
dsp_fx_update_live:
    push rbp
    push rbx
    push r12
    sub rsp, 32
    mov r12, rdi
    test r12, r12
    jz .Lfxu_r
    lea rbx, [rip + fx_p_tgt]
    lea rbp, [rip + dsp_fc + 128]
    mov rdi, r12
    lea rsi, [rip + fx_par_tbl]
    mov rdx, rbx
    mov rcx, rsp
    lea r8, [rip + fx_macro_offs]
    call dsp_par_eval

    /* Convert FP_T60 from 0.1*s -> seconds [0.60..8.50] */
    vmovss xmm0, [rbx + FP_T60]
    vmulss xmm0, xmm0, [rip + fc_10]
    movzx eax, BYTE PTR [r12 + PR_TEXTURE]
    and eax, 15
    lea rcx, [rip + fx_tex_dist_u8]
    movzx edx, BYTE PTR [rcx + rax]
    vcvtsi2ss xmm1, xmm1, edx
    vmovss xmm2, [rip + fc_send_in]
    vdivss xmm2, xmm2, xmm1
    vmovss [rip + fx_send_g], xmm2
    vmulss xmm1, xmm1, [rip + sh_c001]
    vmulss xmm1, xmm1, [rbx + FP_REV_MIX]
    vmovss [rbx + FP_REV_MIX], xmm1
    lea rcx, [rip + fx_tex_t60_u8]
    movzx eax, BYTE PTR [rcx + rax]
    vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm1, xmm1, [rip + sh_c001]
    vmulss xmm0, xmm0, xmm1
    vmovss [rbx + FP_T60], xmm0
    mov rax, [rip + fx_room_lock]       /* an ensemble shares one hall: keep its T60 and air */
    test rax, rax
    jz .Lfxu_own_room
    vmovd xmm0, eax
    vmovss [rbx + FP_T60], xmm0
    shr rax, 32
    mov [rbx + FP_HF_RAT], eax
.Lfxu_own_room:

    /* Room geometry is fixed per cue: moving Space while playing must not bend the tail's pitch */
    cmp DWORD PTR [rip + fx_has_rend], 0
    jne .Lfxu_room_ok
    call fx_rev_set_room
.Lfxu_room_ok:

    /* Convert FP_PRED_L from [0..1] -> [576..1824] samples (12..38 ms @ 48 kHz) */
    vmovss xmm0, [rbx + FP_PRED_L]
    vmovss xmm1, [rip + fc_576]
    vfmadd231ss xmm1, xmm0, [rip + fc_1248]
    vmovss [rbx + FP_PRED_L], xmm1

    /* Stage 1 & 1.5 live update: texture delay base, sub-rumble HPF (65/135 Hz), 5th shimmer */
    mov rdi, r12
    mov rsi, rbx                        /* fx_p_tgt */
    lea rdx, [rip + fx_p_cur]
    xor ecx, ecx
    cmp DWORD PTR [rip + fx_has_rend], 0
    sete cl                             /* snap = (fx_has_rend == 0) */
    call fx_mod_update_live

    /* Before first render block (CLI --macros / init), snap cur=tgt immediately */
    cmp DWORD PTR [rip + fx_has_rend], 0
    jne .Lfxu_live
    lea rsi, [rip + fx_p_tgt]
    lea rdi, [rip + fx_p_cur]
    mov ecx, FP_BYTES / 4
    rep movsd
    lea rdi, [rip + fx_p_cur]
    call fx_update_fdn_coefs
    mov DWORD PTR [rip + fx_fdn_dirty], 0
    jmp .Lfxu_r
.Lfxu_live:
    mov DWORD PTR [rip + fx_fdn_dirty], 1
.Lfxu_r:
    add rsp, 32
    pop r12
    pop rbx
    pop rbp
    xor eax, eax
    ret

.globl dsp_fx_init
dsp_fx_init:
    push r12
    mov r12, rdi
    /* Zero 100% of glue FX state (including fx_macro_offs for repeatable dsp_init determinism) */
    lea rdi, [rip + fx_zero_start]
    xor eax, eax
    mov ecx, (fx_glue_zero_end - fx_zero_start) / 4
    rep stosd

    /* Zero & deterministically seed all 3 FX subsystems (Stage 1/1.5, Stage 2, Stage 3/4) */
    call fx_mod_init
    call fx_rev_init
    call fx_master_init

    mov rdi, r12
    call dsp_fx_update_live
    pop r12
    xor eax, eax
    ret

/* dsp_fx_add_hall(rdi = s16 stereo in/out, esi = frames, mult of 8): adds the current room's answer to a
 * finished sound. The sound itself passes untouched; no chorus, echo, shimmer or pan. */
.globl dsp_fx_add_hall
dsp_fx_add_hall:
    push rbx
    push r12
    sub rsp, 392
    mov rbx, rdi
    mov r12d, esi
    mov DWORD PTR [rip + fx_hall_only], 1
.Lah_l:
    xor eax, eax
    mov [rip + fx_p_tgt + FP_DLY_MIX], rax  /* echo, chorus */
    mov [rip + fx_p_cur + FP_DLY_MIX], rax
    mov [rip + fx_p_tgt + FP_SH_MIX], eax
    mov [rip + fx_p_cur + FP_SH_MIX], eax
    mov [rip + fx_pan_tgt], rax
    mov [rip + fx_pan_cur], rax
    mov esi, 96
    cmp r12d, esi
    cmovb esi, r12d
    test esi, esi
    jz .Lah_d
    lea rdx, [rip + mix_buf]
    vbroadcastss xmm2, [rip + fc_hall_in]
.Lah_i:
    vpmovsxwd xmm0, QWORD PTR [rbx + rax*4]     /* L R L R */
    vcvtdq2ps xmm0, xmm0
    vmulps xmm0, xmm0, xmm2
    vshufps xmm0, xmm0, xmm0, 0xD8              /* L L R R */
    vmovlps [rdx + rax*4], xmm0
    vmovhps [rdx + rax*4 + MIX_BUF_R_OFFSET], xmm0
    add eax, 2
    cmp eax, esi
    jb .Lah_i
    mov [rsp + 384], esi
    mov rdi, rsp
    call dsp_render_fx
    mov esi, [rsp + 384]
    sub r12d, esi
    xor eax, eax
.Lah_o:
    vmovdqu xmm0, [rsp + rax*4]
    vpaddsw xmm0, xmm0, [rbx + rax*4]
    vmovdqu [rbx + rax*4], xmm0
    add eax, 4
    cmp eax, esi
    jb .Lah_o
    lea rbx, [rbx + rsi*4]
    jmp .Lah_l
.Lah_d:
    mov DWORD PTR [rip + fx_hall_only], 0
    add rsp, 392
    pop r12
    pop rbx
    ret

/* ================================================================== */
/* dsp_render_fx(rdi=out_s16_stereo, esi=frames <=96 mult of 8)        */
/*   Stage 1a (Chorus48)  : clean mix_buf -> WRITES ch_delta -> SF_W48 */
/*   Stage 1b (Delay24)   : clean mix_buf -> ACCUM  += dly   -> SF_W48 */
/*   Stage 1.5 (Shimmer48): clean mix_buf -> WRITES sh48     -> SF_SH48*/
/*   Stage 2 (Reverb48)   : merges dry + SF_W48 + 0.11*SF_SH48 + rev   */
/*   Stage 3+4 (Master)   : mix_buf -> S16LE [r12] + UI telemetry      */
/* ================================================================== */
.globl dsp_render_fx
dsp_render_fx:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rax, rsp
    and rsp, -32
    sub rsp, SF_SIZE
    mov [rsp + SF_OLDRSP], rax

    mov r12, rdi                        /* out S16LE stereo */
    mov r13d, esi                       /* N frames (mult of 8, <= 96) */
    lea r14, [rip + mix_buf]            /* clean dry planar L (+0) / R (+384) */
    lea r15, [rip + fx_p_cur]
    mov DWORD PTR [rip + fx_has_rend], 1

    /* ---- Entry 8-wide AVX2 NaN/Inf guard + +-8.0 clamp on clean dry mix_buf ---- */
    vbroadcastss ymm4, [rip + fc_8]
    vxorps ymm5, ymm4, [rip + v_sign_mask]
    xor ecx, ecx
.Lin_grd:
    cmp ecx, r13d
    jae .Lin_grd_dn
    vmovups ymm0, [r14 + rcx*4]
    vmovups ymm1, [r14 + MIX_BUF_R_OFFSET + rcx*4]
    vcmpordps ymm2, ymm0, ymm0 ; vandps ymm0, ymm0, ymm2
    vcmpordps ymm2, ymm1, ymm1 ; vandps ymm1, ymm1, ymm2
    vminps ymm0, ymm0, ymm4 ; vmaxps ymm0, ymm0, ymm5
    vminps ymm1, ymm1, ymm4 ; vmaxps ymm1, ymm1, ymm5
    vmovsd xmm2, [rip + fx_pan_cur]
    vmovsd xmm3, [rip + fx_pan_tgt]
    vsubps xmm3, xmm3, xmm2
    vbroadcastss xmm6, [rip + fc_pan8]
    vfmadd231ps xmm2, xmm3, xmm6
    vmovlps [rip + fx_pan_cur], xmm2
    vbroadcastss ymm3, xmm2
    vmovshdup xmm2, xmm2
    vbroadcastss ymm2, xmm2
    vfnmadd231ps ymm0, ymm0, ymm3
    vfnmadd231ps ymm1, ymm1, ymm2
    vmovups [r14 + rcx*4], ymm0
    vmovups [r14 + MIX_BUF_R_OFFSET + rcx*4], ymm1
    add ecx, 8
    jmp .Lin_grd
.Lin_grd_dn:
    vzeroupper

    /* ---- Smooth parameter slew (tau = 20 ms scaled by N) ---- */
    vcvtsi2ss xmm0, xmm0, r13d
    vmulss xmm0, xmm0, [rip + fc_slew96]
    vminss xmm0, xmm0, [rip + v_one]
    lea r8, [rip + fx_p_tgt]
    xor ecx, ecx
.Lslew_l:
    vmovss xmm1, [r15 + rcx*4]
    vmovss xmm2, [r8 + rcx*4]
    vsubss xmm2, xmm2, xmm1
    vfmadd231ss xmm1, xmm2, xmm0
    vmovss [r15 + rcx*4], xmm1
    inc ecx
    cmp ecx, 9                          /* FP_REV_MIX .. FP_PRED_L */
    jb .Lslew_l

    /* Recompute 16-line 3-band FDN TPT shelving coefs when T60 or hf_ratio changed */
    cmp DWORD PTR [rip + fx_fdn_dirty], 0
    je .Lfdn_cd
    mov rdi, r15                        /* preserves r8 = &fx_p_tgt! */
    call fx_update_fdn_coefs
    vmovss xmm0, [r15 + FP_T60]
    vsubss xmm0, xmm0, [r8 + FP_T60]
    vandps xmm0, xmm0, [rip + v_abs_mask]
    vmovss xmm1, [r15 + FP_HF_RAT]
    vsubss xmm1, xmm1, [r8 + FP_HF_RAT]
    vandps xmm1, xmm1, [rip + v_abs_mask]
    vmaxss xmm0, xmm0, xmm1
    vucomiss xmm0, [rip + fc_00001]
    ja .Lfdn_cd
    mov DWORD PTR [rip + fx_fdn_dirty], 0
.Lfdn_cd:

    /* Track Stage 2 reverb send activity so live macro mute decays tails cleanly */
    vmovss xmm0, [r15 + FP_REV_MIX]
    vmaxss xmm0, xmm0, [r8 + FP_REV_MIX]
    vmaxss xmm0, xmm0, [r15 + FP_SH_MIX]
    vmaxss xmm0, xmm0, [r8 + FP_SH_MIX]
    vucomiss xmm0, [rip + fc_00001]
    jbe .Lact_r0
    mov DWORD PTR [rip + fx_rev_act], 1
    mov DWORD PTR [rip + fx_rev_qcnt], 0
.Lact_r0:

    /* Fast-skip gate: bypass Stages 1, 1.5 & 2 ONLY when all 4 wet engines are idle */
    vmovss xmm0, [r15 + FP_CH_MIX]
    vmaxss xmm0, xmm0, [r15 + FP_DLY_MIX]
    vmaxss xmm0, xmm0, [r8 + FP_DLY_MIX]
    vmaxss xmm0, xmm0, [r15 + FP_SH_MIX]
    vucomiss xmm0, [rip + fc_00001]
    ja .Lrun_stage1
    mov eax, [rip + fx_ch_act]
    or  eax, [rip + fx_dly_act]
    or  eax, [rip + fx_sh_act]
    or  eax, [rip + fx_rev_act]
    jz .Lskip_wet
.Lrun_stage1:

    /* ======== STAGE 1a: Native 48 kHz Bass-Safe Ensemble Chorus -> SF_W48L/R ======== */
    mov rdi, r14                        /* clean dry mix_buf L (UNMODIFIED!) */
    lea rsi, [r14 + MIX_BUF_R_OFFSET]   /* clean dry mix_buf R (UNMODIFIED!) */
    lea rdx, [rsp + SF_W48L]
    lea rcx, [rsp + SF_W48R]
    mov r8d, r13d
    vmovss xmm0, [r15 + FP_CH_MIX]
    call fx_render_chorus48

    /* ======== STAGE 1b: 24 kHz Multi-Head Analog Tape Echo -> += SF_W48L/R ======== */
    mov rdi, r14                        /* clean dry mix_buf L (UNMODIFIED!) */
    lea rsi, [r14 + MIX_BUF_R_OFFSET]   /* clean dry mix_buf R (UNMODIFIED!) */
    lea rdx, [rsp + SF_W48L]
    lea rcx, [rsp + SF_W48R]
    mov r8d, r13d
    mov r9, r15                         /* fx_p_cur */
    vmovss xmm0, [rip + fx_p_tgt + FP_DLY_BASE]
    vmovss xmm1, [rip + fx_p_tgt + FP_DLY_MIX]
    call fx_render_delay24

    /* ======== STAGE 1.5: Native 48 kHz True-Stereo Velvet Shimmer -> SF_SH48L/R ======== */
    mov rdi, r14                        /* clean dry mix_buf L (UNMODIFIED!) */
    lea rsi, [r14 + MIX_BUF_R_OFFSET]   /* clean dry mix_buf R (UNMODIFIED!) */
    lea rdx, [rsp + SF_SH48L]
    lea rcx, [rsp + SF_SH48R]
    mov r8d, r13d
    vmovss xmm0, [r15 + FP_SH_MIX]
    call fx_render_shimmer48

    /* ======== STAGE 2: 48 kHz Scoring-Stage ER + Diffuser + 16-Line Velvet FDN ======== */
    cmp DWORD PTR [rip + fx_rev_act], 0
    je .Lno_rev48
    mov rdi, r14                        /* clean dry mix_buf (L at +0, R at +384) */
    lea rsi, [rsp + SF_W48L]            /* ch_delta + dly_wet (R at +384) */
    lea rdx, [rsp + SF_SH48L]           /* native 48 kHz shimmer (R at +384) */
    mov rcx, r15                        /* fx_p_cur */
    mov r8d, r13d                       /* N frames (mult of 8, <= 96) */
    call fx_render_reverb_stage2        /* returns xmm0 = scalar peak_abs */

    /* Stage 2 Auto-Sleep Check (500 consecutive quiet blocks after send muted) */
    vmovss xmm1, [r15 + FP_REV_MIX]
    vmaxss xmm1, xmm1, [rip + fx_p_tgt + FP_REV_MIX]
    vmaxss xmm1, xmm1, [r15 + FP_SH_MIX]
    vmaxss xmm1, xmm1, [rip + fx_p_tgt + FP_SH_MIX]
    vucomiss xmm1, [rip + fc_00001]
    ja .Lwet_merged
    vucomiss xmm0, [rip + fc_000001]
    jbe .Lrev_qinc
    mov DWORD PTR [rip + fx_rev_qcnt], 0
    jmp .Lwet_merged
.Lrev_qinc:
    inc DWORD PTR [rip + fx_rev_qcnt]
    cmp DWORD PTR [rip + fx_rev_qcnt], 500
    jb .Lwet_merged
    mov DWORD PTR [rip + fx_rev_act], 0
    jmp .Lwet_merged

.Lno_rev48:
    mov rdi, r14
    lea rsi, [rsp + SF_W48L]
    lea rdx, [rsp + SF_SH48L]
    mov ecx, r13d
    call fx_merge_norev

.Lskip_wet:
.Lwet_merged:
    mov rax, [rip + fx_send_ptr]
    test rax, rax
    jz .Lsend_n
    lea rax, [rax + r13*4]
    mov [rip + fx_send_ptr], rax
.Lsend_n:
    /* ======== STAGE 3 & 4: Abbey Road/Sterling Mastering Console + Noise-Shaped TPDF ======== */
    call fx_render_master_stage34
    mov rsp, [rsp + SF_OLDRSP]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/* Stage 1 & Stage 1.5 Routines (Chorus48, Tape Delay24, Shimmer48)   */
/* ================================================================== */
/* ------------------------------------------------------------------ */
/* Internal Helpers                                                   */
/* ------------------------------------------------------------------ */

/* 2-lane SSE Cytomic TPT-SVF step (identical to fx_svf_step in src/fx.s).
 * In: xmm0=[L,R], rdi=state[16B], rsi=coeffs[24B: a1,a2,a3,m0,m1,m2].
 * Out: xmm0=[yL,yR]. Clobbers: xmm0..xmm6. Preserves all GPRs & xmm7..xmm15. */
.Lfxm_svf_step:
    vmovq xmm1, QWORD PTR [rdi]
    vmovq xmm2, QWORD PTR [rdi + 8]
    vsubps xmm3, xmm0, xmm2
    vbroadcastss xmm4, [rsi]
    vbroadcastss xmm5, [rsi + 4]
    vmulps xmm4, xmm4, xmm1
    vfmadd231ps xmm4, xmm5, xmm3
    vmulps xmm5, xmm5, xmm1
    vbroadcastss xmm6, [rsi + 8]
    vfmadd231ps xmm5, xmm6, xmm3
    vaddps xmm5, xmm5, xmm2
    vaddps xmm6, xmm4, xmm4 ; vsubps xmm1, xmm6, xmm1
    vaddps xmm6, xmm5, xmm5 ; vsubps xmm2, xmm6, xmm2
    vmovq QWORD PTR [rdi], xmm1
    vmovq QWORD PTR [rdi + 8], xmm2
    vbroadcastss xmm6, [rsi + 12] ; vmulps xmm0, xmm0, xmm6
    vbroadcastss xmm6, [rsi + 16] ; vfmadd231ps xmm0, xmm4, xmm6
    vbroadcastss xmm6, [rsi + 20] ; vfmadd231ps xmm0, xmm5, xmm6
    ret

/* 19-tap Blackman Half-Band Decimator (48k -> 24k) for one channel (Delay ONLY).
 * In: rdi=hb_dn buf (18+96 f32), rsi=in48 (N f32), rdx=out24 (N/2 f32), ecx=N (even, <=96). */
.Lfxm_hb_dn_ch:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, ecx
    test r12d, r12d
    jz .Lhbd_ret
    lea rdi, [rbx + 72]
    rep movsd                           /* copy N dwords into hb_dn[18..] */
    mov r10d, r12d
    shr r10d, 1                         /* N2 = N/2 */
    vmovss xmm10, [rip + v_half]
    lea r11, [rip + fxm_hb_taps]
    vmovss xmm11, [r11]
    vmovss xmm12, [r11 + 4]
    vmovss xmm13, [r11 + 8]
    vmovss xmm14, [r11 + 12]
    vmovss xmm15, [r11 + 16]
    xor ecx, ecx
.Lhbd_l:
    cmp ecx, r10d
    jae .Lhbd_sh
    lea eax, [ecx*2 + 9]
    lea r8, [rbx + rax*4]
    vmulss xmm0, xmm10, [r8]
    vmovss xmm1, [r8 - 4]  ; vaddss xmm1, xmm1, [r8 + 4]  ; vfmadd231ss xmm0, xmm1, xmm11
    vmovss xmm1, [r8 - 12] ; vaddss xmm1, xmm1, [r8 + 12] ; vfmadd231ss xmm0, xmm1, xmm12
    vmovss xmm1, [r8 - 20] ; vaddss xmm1, xmm1, [r8 + 20] ; vfmadd231ss xmm0, xmm1, xmm13
    vmovss xmm1, [r8 - 28] ; vaddss xmm1, xmm1, [r8 + 28] ; vfmadd231ss xmm0, xmm1, xmm14
    vmovss xmm1, [r8 - 36] ; vaddss xmm1, xmm1, [r8 + 36] ; vfmadd231ss xmm0, xmm1, xmm15
    vmovss [rdx + rcx*4], xmm0
    inc ecx
    jmp .Lhbd_l
.Lhbd_sh:
    lea rsi, [rbx + r12*4]
    mov rdi, rbx
    mov ecx, 18
    rep movsd
.Lhbd_ret:
    pop r12
    pop rbx
    ret

/* 19-tap Blackman Half-Band Upsampler-Accumulator (24k -> 48k, += out48) for one channel.
 * In: rdi=hb_up buf (64 f32), rsi=in24 (N2 f32), rdx=out48 (2*N2 f32, ACCUMULATED), ecx=N2 (<=48). */
.Lfxm_hb_up_add_ch:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, ecx
    test r12d, r12d
    jz .Lhbu_ret
    lea rdi, [rbx + 36]                 /* +9 floats */
    rep movsd                           /* copy N2 dwords */
    lea r11, [rip + fxm_hb_up_taps]
    vmovss xmm11, [r11]
    vmovss xmm12, [r11 + 4]
    vmovss xmm13, [r11 + 8]
    vmovss xmm14, [r11 + 12]
    vmovss xmm15, [r11 + 16]
    xor ecx, ecx
.Lhbu_l:
    cmp ecx, r12d
    jae .Lhbu_sh
    lea r8, [rbx + rcx*4]
    vmovss xmm0, [r8 + 16] ; vaddss xmm0, xmm0, [r8 + 20] ; vmulss xmm0, xmm0, xmm11
    vmovss xmm1, [r8 + 12] ; vaddss xmm1, xmm1, [r8 + 24] ; vfmadd231ss xmm0, xmm1, xmm12
    vmovss xmm1, [r8 + 8]  ; vaddss xmm1, xmm1, [r8 + 28] ; vfmadd231ss xmm0, xmm1, xmm13
    vmovss xmm1, [r8 + 4]  ; vaddss xmm1, xmm1, [r8 + 32] ; vfmadd231ss xmm0, xmm1, xmm14
    vmovss xmm1, [r8]      ; vaddss xmm1, xmm1, [r8 + 36] ; vfmadd231ss xmm0, xmm1, xmm15
    vaddss xmm0, xmm0, [rdx + rcx*8]
    vmovss [rdx + rcx*8], xmm0
    vmovss xmm1, [r8 + 20]              /* x[k+5] exact center tap (2*0.5=1.0) */
    vaddss xmm1, xmm1, [rdx + rcx*8 + 4]
    vmovss [rdx + rcx*8 + 4], xmm1
    inc ecx
    jmp .Lhbu_l
.Lhbu_sh:
    lea rsi, [rbx + r12*4]
    mov rdi, rbx
    mov ecx, 9
    rep movsd
.Lhbu_ret:
    pop r12
    pop rbx
    ret

/* 48 kHz OS Exact Cancellation-Free ADAA1 Soft Magnetic Hysteresis sub-step (2-lane SSE).
 * In: xmm0 = [xL, xR]. Out: xmm0 = [yL, yR]. Clobbers: xmm0..xmm4 ONLY! */
.Ldly_sat_sub:
    vmovq xmm1, QWORD PTR [rip + dly_hyst_m]
    vbroadcastss xmm2, [rip + dly_sat_c + 4]                    /* k_hyst = 0.08 */
    vfmadd231ps xmm0, xmm1, xmm2                                /* x + k*m */
    vbroadcastss xmm2, [rip + dly_sat_c]                        /* drv = 1.15 */
    vbroadcastss xmm3, [rip + dly_sat_c + 12]                   /* b = 0.14 */
    vfmadd213ps xmm0, xmm2, xmm3                                /* w = drv*(x+k*m) + b */
    vmulps xmm2, xmm0, xmm0
    vaddps xmm2, xmm2, [rip + v_one]
    vsqrtps xmm2, xmm2                                          /* Fn = sqrt(1 + w^2) */
    vmovq xmm3, QWORD PTR [rip + dly_adaa_wp]
    vmovq xmm4, QWORD PTR [rip + dly_adaa_Fp]
    vmovq QWORD PTR [rip + dly_adaa_wp], xmm0
    vmovq QWORD PTR [rip + dly_adaa_Fp], xmm2
    vaddps xmm0, xmm0, xmm3                                     /* w + wp */
    vaddps xmm2, xmm2, xmm4                                     /* Fn + Fp >= 2.0 */
    vdivps xmm0, xmm0, xmm2                                     /* exact cancellation-free ADAA1 */
    vbroadcastss xmm2, [rip + dly_sat_c2]     ; vsubps xmm0, xmm0, xmm2
    vbroadcastss xmm2, [rip + dly_sat_c2 + 8] ; vmulps xmm0, xmm0, xmm2
    /* Update magnetic flux lag state m += (y - m) * a_hyst */
    vsubps xmm2, xmm0, xmm1
    vbroadcastss xmm3, [rip + dly_sat_c + 8]
    vfmadd231ps xmm1, xmm2, xmm3
    vmovq QWORD PTR [rip + dly_hyst_m], xmm1
    ret

/* 2x HIIR-4c (48 kHz) Oversampled ADAA1 Soft Magnetic Hysteresis (stereo SSE [L, R]).
 * Exposed as .globl for direct FFT aliasing verification in test_fxmod.c!
 * In: xmm0 = [xL, xR]. Out: xmm0 = [yL, yR].
 * Clobbers: xmm0..xmm6, xmm10, xmm11. Preserves ALL GPRs & xmm7..xmm9, xmm12..xmm15. */
fx_dly_sat_os2:
    vmovlhps xmm0, xmm0, xmm0                                   /* [xL, xR, xL, xR] */
    vmovaps xmm10, [rip + dly_hiir_up]
    vmovaps xmm11, [rip + dly_hiir_up + 16]
    vmovaps xmm1, [rip + dly_hiir_c0] ; vfnmadd231ps xmm0, xmm1, xmm10
    vmovaps xmm2, xmm10 ; vfmadd231ps xmm2, xmm1, xmm0 ; vmovaps xmm10, xmm0
    vmovaps xmm1, [rip + dly_hiir_c1] ; vfnmadd231ps xmm2, xmm1, xmm11
    vmovaps xmm0, xmm11 ; vfmadd231ps xmm0, xmm1, xmm2 ; vmovaps xmm11, xmm2
    vmovaps [rip + dly_hiir_up], xmm10
    vmovaps [rip + dly_hiir_up + 16], xmm11
    vmovhlps xmm5, xmm0, xmm0                                   /* save s1=[s1L,s1R] in xmm5 */

    call .Ldly_sat_sub                                          /* p0 in xmm0 */
    vmovaps xmm6, xmm0                                          /* save p0 in xmm6 */
    vmovaps xmm0, xmm5                                          /* s1 */
    call .Ldly_sat_sub                                          /* p1 in xmm0 */

    /* HIIR-4c downsample (exact src/dsp.s L1227-1235) */
    vmovq xmm3, QWORD PTR [rip + dly_hiir_odd]
    vmovq QWORD PTR [rip + dly_hiir_odd], xmm0                  /* store p1 -> odd delay */
    vmovlhps xmm0, xmm6, xmm3                                   /* [p0L, p0R, oddL, oddR] */
    vmovaps xmm10, [rip + dly_hiir_dn]
    vmovaps xmm11, [rip + dly_hiir_dn + 16]
    vmovaps xmm1, [rip + dly_hiir_c0] ; vfnmadd231ps xmm0, xmm1, xmm10
    vmovaps xmm2, xmm10 ; vfmadd231ps xmm2, xmm1, xmm0 ; vmovaps xmm10, xmm0
    vmovaps xmm1, [rip + dly_hiir_c1] ; vfnmadd231ps xmm2, xmm1, xmm11
    vmovaps xmm0, xmm11 ; vfmadd231ps xmm0, xmm1, xmm2 ; vmovaps xmm11, xmm2
    vmovaps [rip + dly_hiir_dn], xmm10
    vmovaps [rip + dly_hiir_dn + 16], xmm11
    vmovhlps xmm1, xmm0, xmm0
    vaddps xmm0, xmm0, xmm1
    vmulps xmm0, xmm0, [rip + v_half]
    ret

/* Shimmer helper: 2-lane SSE DF2T stereo biquad.
 * In: xmm0=[L,R], rdi=state[16B], rsi=coeffs[20B: b0,b1,b2,a1,a2]. Out: xmm0=[yL,yR]. */
.Lsh_bq_stereo:
    vmovq xmm1, QWORD PTR [rdi]         /* z1 */
    vmovq xmm2, QWORD PTR [rdi + 8]     /* z2 */
    vbroadcastss xmm3, [rsi]            /* b0 */
    vfmadd213ps xmm3, xmm0, xmm1        /* y = b0*x + z1 */
    vbroadcastss xmm4, [rsi + 4]        /* b1 */
    vmulps xmm1, xmm0, xmm4
    vbroadcastss xmm4, [rsi + 12]       /* a1 */
    vfnmadd231ps xmm1, xmm3, xmm4
    vaddps xmm1, xmm1, xmm2             /* z1' */
    vbroadcastss xmm4, [rsi + 8]        /* b2 */
    vmulps xmm2, xmm0, xmm4
    vbroadcastss xmm4, [rsi + 16]       /* a2 */
    vfnmadd231ps xmm2, xmm3, xmm4       /* z2' */
    vmovq QWORD PTR [rdi], xmm1
    vmovq QWORD PTR [rdi + 8], xmm2
    vmovaps xmm0, xmm3
    ret

/* Shimmer helper: 2-stage stereo prime velvet allpass diffuser.
 * In: xmm0=[L,R], ecx=first stage (0=pre, 2=post), edx=ap_w.
 * Out: xmm0=[L,R]. Clobbers: eax, ecx, r9, r10, r11, rdi, rsi, xmm1..xmm3. */
.Lsh_ap2_stereo:
    lea r9, [rip + sh_ap_buf]
    lea r11d, [ecx + 2]
.Lap2_lp:
    lea rsi, [rip + sh_ap_offs_b] ; mov eax, [rsi + rcx*4] ; lea r10, [r9 + rax]
    lea rsi, [rip + sh_ap_masks]  ; mov esi, [rsi + rcx*4]
    lea rdi, [rip + sh_ap_len_l]  ; mov eax, edx ; sub eax, [rdi + rcx*4] ; and eax, esi
    vmovss xmm1, [r10 + rax*8]
    lea rdi, [rip + sh_ap_len_r]  ; mov eax, edx ; sub eax, [rdi + rcx*4] ; and eax, esi
    vmovss xmm2, [r10 + rax*8 + 4]
    vunpcklps xmm1, xmm1, xmm2          /* d = [dL, dR] */
    lea rdi, [rip + sh_ap_g] ; vbroadcastss xmm2, [rdi + rcx*4]
    vmovaps xmm3, xmm0 ; vfmadd231ps xmm3, xmm1, xmm2 /* v = x + g*d */
    mov eax, edx ; and eax, esi
    vmovlps [r10 + rax*8], xmm3         /* buf[w & mask] = v */
    vfnmadd231ps xmm1, xmm3, xmm2       /* y = d - g*v */
    vmovaps xmm0, xmm1
    inc ecx
    cmp ecx, r11d
    jb .Lap2_lp
    ret

/* Fast 8-wide AVX2 64-sample NCC: rdi=cand_ptr, [rsp+8]=tpl[64] -> xmm0 = dot / sqrt(ec + 1e-12) */
.Lsh_ncc64:
    vxorps ymm0, ymm0, ymm0             /* dot */
    vxorps ymm1, ymm1, ymm1             /* ec */
    xor eax, eax
.Lncc_lp:
    vmovups ymm2, [rdi + rax]
    vmovaps ymm3, [rsp + 8 + rax]       /* +8 accounts for return addr; 32B-aligned! */
    vfmadd231ps ymm0, ymm2, ymm3
    vfmadd231ps ymm1, ymm2, ymm2
    add eax, 32
    cmp eax, 256
    jb .Lncc_lp
    vextractf128 xmm2, ymm0, 1 ; vaddps xmm0, xmm0, xmm2 ; vhaddps xmm0, xmm0, xmm0 ; vhaddps xmm0, xmm0, xmm0
    vextractf128 xmm3, ymm1, 1 ; vaddps xmm1, xmm1, xmm3 ; vhaddps xmm1, xmm1, xmm1 ; vhaddps xmm1, xmm1, xmm1
    vaddss xmm1, xmm1, [rip + fc_1e_12]
    vsqrtss xmm1, xmm1, xmm1
    vdivss xmm0, xmm0, xmm1
    ret

/* Cold-path WSOLA phase-lock on wrapped grain(s) (~1 in 448 samples).
 * In: eax=bitmask (bits 0..7), rsi=&sh_*_ph (64B), rdx=&sh_*_span (32B), r8d=sh_w.
 * Preserves: rbx, rbp, r12..r15, rsi, rdx, r8d. Clobbers: eax, ecx, r9..r11, rdi, ymm0..ymm15. */
.Lsh_wsola_wraps:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp
    and rsp, -32
    sub rsp, 1728                       /* [0..255]=tpl[64], [256..1663]=cand[352], [1664..1695]=scores[8] */

    mov r12d, eax                       /* wrap bitmask */
    mov r13, rsi                        /* state ptr (ph[8], ofs[8]) */
    mov r14, rdx                        /* span ptr (span[8]) */
    mov r15d, r8d                       /* sh_w */

.Lw_next_bit:
    bsf ebx, r12d                       /* k in 0..7 */
    jz .Lw_done
    btr r12d, ebx

    /* ref_k = (k & 4) | ((k + 1) & 3) */
    mov ecx, ebx
    inc ecx
    and ecx, 3
    mov eax, ebx
    and eax, 4
    or ecx, eax                         /* ecx = ref_k */

    /* Select channel ring buffer: shim_buf_l (k<4) or shim_buf_r (k>=4) */
    lea r9, [rip + shim_buf_l]
    test ebx, 4
    jz .Lw_chl
    lea r9, [rip + shim_buf_r]
.Lw_chl:
    /* d_ref = (1 - ph[ref_k]) * span[ref_k] + dmin + ofs[ref_k] */
    vmovss xmm0, [rip + v_one]
    vsubss xmm0, xmm0, [r13 + rcx*4]
    vmulss xmm0, xmm0, [r14 + rcx*4]
    vaddss xmm0, xmm0, [rip + sh_dmin]
    vaddss xmm0, xmm0, [r13 + 32 + rcx*4]
    vcvtsi2ss xmm1, xmm1, r15d
    vsubss xmm1, xmm1, xmm0             /* r_ref_f = w - d_ref */
    vroundss xmm2, xmm1, xmm1, 9        /* floor(r_ref_f) */
    vsubss xmm12, xmm1, xmm2            /* xmm12 = ref_frac */
    vcvttss2si r10d, xmm2               /* r_ref_i */

    /* Copy tpl[0..63] & compute e_ref */
    sub r10d, 32
    vxorps ymm5, ymm5, ymm5             /* e_ref acc */
    xor ecx, ecx
.Lw_tpl_cp:
    mov eax, r10d ; add eax, ecx ; and eax, SHIM_MASK
    vmovss xmm0, [r9 + rax*4]
    vmovss [rsp + rcx*4], xmm0
    vfmadd231ss xmm5, xmm0, xmm0
    inc ecx
    cmp ecx, SHIM_TPL_LEN
    jb .Lw_tpl_cp

    /* If silence (e_ref < 1e-12), offset = 0.0 */
    vucomiss xmm5, [rip + fc_1e_12]
    jae .Lw_active
    mov DWORD PTR [r13 + 32 + rbx*4], 0
    jmp .Lw_next_bit

.Lw_active:
    /* d_nom = (1 - ph[k]) * span[k] + dmin */
    vmovss xmm0, [rip + v_one]
    vsubss xmm0, xmm0, [r13 + rbx*4]
    vmulss xmm0, xmm0, [r14 + rbx*4]
    vaddss xmm0, xmm0, [rip + sh_dmin]
    vcvtsi2ss xmm1, xmm1, r15d
    vsubss xmm1, xmm1, xmm0             /* r_nom_f = w - d_nom */
    vroundss xmm2, xmm1, xmm1, 9
    vsubss xmm13, xmm1, xmm2            /* xmm13 = nom_frac */
    vcvttss2si r10d, xmm2               /* r_nom_i */

    /* Copy cand[0..347] into [rsp + 256] */
    sub r10d, (SHIM_WIN_HALF + 32)
    xor ecx, ecx
.Lw_cand_cp:
    mov eax, r10d ; add eax, ecx ; and eax, SHIM_MASK
    mov edx, [r9 + rax*4]
    mov [rsp + 256 + rcx*4], edx
    inc ecx
    cmp ecx, SHIM_CAND_LEN
    jb .Lw_cand_cp

    /* Coarse search: lag = -140 .. +140 step 2, center tie-breaker (1 - bias*lag^2) */
    vmovss xmm14, [rip + sh_wsola_ninf] /* best_sc */
    xor r11d, r11d                      /* best_lag */
    mov r10d, -SHIM_SEARCH_HALF
.Lw_coarse:
    mov eax, SHIM_WIN_HALF
    sub eax, r10d
    lea rdi, [rsp + 256 + rax*4]
    call .Lsh_ncc64                     /* xmm0 = raw_ncc(lag) */
    mov eax, r10d ; imul eax, eax
    vcvtsi2ss xmm1, xmm1, eax
    vmovss xmm2, [rip + v_one]
    vfnmadd231ss xmm2, xmm1, [rip + sh_wsola_bias]
    vmulss xmm0, xmm0, xmm2
    vucomiss xmm0, xmm14
    jbe .Lw_c_next
    vmovaps xmm14, xmm0
    mov r11d, r10d
.Lw_c_next:
    add r10d, SHIM_COARSE_STEP
    cmp r10d, SHIM_SEARCH_HALF
    jle .Lw_coarse

    /* Fine search: lag = best_lag - 2 .. best_lag + 2 step 1 */
    lea r9d, [r11d - 2]                 /* lo = r9d */
    vmovss xmm14, [rip + sh_wsola_ninf]
    xor r11d, r11d                      /* best_idx in 0..4 */
    xor ecx, ecx
.Lw_fine:
    lea r10d, [r9d + ecx]
    mov eax, SHIM_WIN_HALF
    sub eax, r10d
    lea rdi, [rsp + 256 + rax*4]
    call .Lsh_ncc64
    vmovss [rsp + 1664 + rcx*4], xmm0
    vucomiss xmm0, xmm14
    jbe .Lw_f_next
    vmovaps xmm14, xmm0
    mov r11d, ecx
.Lw_f_next:
    inc ecx
    cmp ecx, 5
    jb .Lw_fine

    /* frac_lag = float(lo + best_idx) + parabolic_shift */
    lea eax, [r9d + r11d]
    vcvtsi2ss xmm0, xmm0, eax
    cmp r11d, 0
    je .Lw_nopara
    cmp r11d, 4
    je .Lw_nopara
    vmovss xmm1, [rsp + 1664 + r11*4 - 4]   /* ym */
    vmovss xmm2, [rsp + 1664 + r11*4]       /* y0 */
    vmovss xmm3, [rsp + 1664 + r11*4 + 4]   /* yp */
    vaddss xmm4, xmm2, xmm2                 /* 2*y0 */
    vsubss xmm5, xmm1, xmm4
    vaddss xmm5, xmm5, xmm3                 /* denom = ym - 2*y0 + yp */
    vucomiss xmm5, [rip + sh_wsola_neps]
    jae .Lw_nopara
    vsubss xmm1, xmm1, xmm3                 /* ym - yp */
    vmulss xmm1, xmm1, [rip + v_half]       /* 0.5*(ym - yp) */
    vdivss xmm1, xmm1, xmm5                 /* shift */
    vmovss xmm2, [rip + v_half]
    vminss xmm1, xmm1, xmm2
    vxorps xmm2, xmm2, [rip + v_sign_mask]
    vmaxss xmm1, xmm1, xmm2
    vaddss xmm0, xmm0, xmm1
.Lw_nopara:
    /* delta = clamp(frac_lag + nom_frac - ref_frac, -144.0, +144.0) */
    vaddss xmm0, xmm0, xmm13
    vsubss xmm0, xmm0, xmm12
    vmovss xmm1, [rip + sh_wsola_clamp]
    vminss xmm0, xmm0, xmm1
    vxorps xmm1, xmm1, [rip + v_sign_mask]
    vmaxss xmm0, xmm0, xmm1
    vmovss [r13 + 32 + rbx*4], xmm0
    jmp .Lw_next_bit

.Lw_done:
    mov rsi, r13
    mov rdx, r14
    mov r8d, r15d
    mov rsp, rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* Shared 8-wide AVX2 4-Grain Phase-Locked WSOLA + Niemitalo Opt-6p5o-2x Pitch Shifter.
 * In: rsi=&sh_*_ph (64B), rdx=&sh_*_span (32B), r8d=sh_w.
 * Out: xmm0=[outL, outR]. Preserves: rbx, rbp, r12..r15, r8d. */
.Lsh_shift8:
    /* 1. Synchronously advance ALL 8 grain phases */
    vmovaps ymm0, [rsi]
    vbroadcastss ymm1, [rip + sh_inc]
    vaddps ymm0, ymm0, ymm1
    vmovaps ymm2, [rip + v_one]
    vcmpps ymm3, ymm0, ymm2, 13         /* GE_OS */
    vmovmskps eax, ymm3
    test eax, eax
    jz .Ls8_nowrap
    vsubps ymm1, ymm0, ymm2
    vblendvps ymm0, ymm0, ymm1, ymm3
    vmovaps [rsi], ymm0                 /* MUST store all 8 phases BEFORE WSOLA! */
    call .Lsh_wsola_wraps
    vmovaps ymm0, [rsi]
    jmp .Ls8_ph_ok
.Ls8_nowrap:
    vmovaps [rsi], ymm0
.Ls8_ph_ok:
    /* 2. All 8 Hann weights: w = 0.25 * (1 - cos(2*pi*ph)) via dsp_sin8 */
    vmovaps ymm8, ymm0                  /* save ph[0..7] */
    vaddps ymm0, ymm0, [rip + v_qtr]
    call dsp_sin8                       /* clobbers ymm0..ymm3 ONLY */
    vmovaps ymm1, [rip + v_one]
    vsubps ymm0, ymm1, ymm0
    vmulps ymm9, ymm0, [rip + v_qtr]    /* ymm9 = Hann weights (sum L=1, sum R=1) */

    /* 3. All 8 fractional read positions: d = (1 - ph)*span + ofs + dmin */
    vmovaps ymm1, [rip + v_one]
    vsubps ymm1, ymm1, ymm8             /* 1 - ph */
    vmovaps ymm2, [rdx]                 /* span[0..7] */
    vfmadd213ps ymm1, ymm2, [rsi + 32]  /* (1 - ph)*span + ofs */
    vbroadcastss ymm2, [rip + sh_dmin]
    vaddps ymm1, ymm1, ymm2             /* d[0..7] */

    vmovd xmm0, r8d
    vpbroadcastd ymm0, xmm0
    vcvtdq2ps ymm0, ymm0
    vsubps ymm0, ymm0, ymm1             /* f = w - d */
    vroundps ymm1, ymm0, 9              /* fl = floor(f) */
    vsubps ymm2, ymm0, ymm1             /* mu in [0, 1) */
    vsubps ymm10, ymm2, [rip + v_half]  /* ymm10 = z = mu - 0.5 */
    vcvttps2dq ymm1, ymm1
    vpaddd ymm1, ymm1, [rip + v_shim_n2] /* i = fl - 2 */

    /* 4. Gather 6 sample vectors (ym2..y3) across contiguous [shim_buf_l, shim_buf_r] */
    lea rdi, [rip + shim_buf_l]
    vmovdqa ymm6, [rip + v_shim_mask]
    vmovdqa ymm7, [rip + v_shim_lofs]
    vmovdqa ymm5, [rip + v_1_i]

    vpand ymm3, ymm1, ymm6 ; vpaddd ymm3, ymm3, ymm7 ; vpcmpeqd ymm4, ymm4, ymm4
    vgatherdps ymm8,  [rdi + ymm3*4], ymm4  /* ym2 */
    vpaddd ymm1, ymm1, ymm5
    vpand ymm3, ymm1, ymm6 ; vpaddd ymm3, ymm3, ymm7 ; vpcmpeqd ymm4, ymm4, ymm4
    vgatherdps ymm11, [rdi + ymm3*4], ymm4  /* ym1 */
    vpaddd ymm1, ymm1, ymm5
    vpand ymm3, ymm1, ymm6 ; vpaddd ymm3, ymm3, ymm7 ; vpcmpeqd ymm4, ymm4, ymm4
    vgatherdps ymm12, [rdi + ymm3*4], ymm4  /* y0 */
    vpaddd ymm1, ymm1, ymm5
    vpand ymm3, ymm1, ymm6 ; vpaddd ymm3, ymm3, ymm7 ; vpcmpeqd ymm4, ymm4, ymm4
    vgatherdps ymm13, [rdi + ymm3*4], ymm4  /* y1 */
    vpaddd ymm1, ymm1, ymm5
    vpand ymm3, ymm1, ymm6 ; vpaddd ymm3, ymm3, ymm7 ; vpcmpeqd ymm4, ymm4, ymm4
    vgatherdps ymm14, [rdi + ymm3*4], ymm4  /* y2 */
    vpaddd ymm1, ymm1, ymm5
    vpand ymm3, ymm1, ymm6 ; vpaddd ymm3, ymm3, ymm7 ; vpcmpeqd ymm4, ymm4, ymm4
    vgatherdps ymm15, [rdi + ymm3*4], ymm4  /* y3 */

    /* 5. Niemitalo Optimal 6-point 5th-order (2x) Horner evaluation (0 spills!) */
    vaddps ymm0, ymm13, ymm12           /* e1 = y1 + y0 */
    vsubps ymm1, ymm13, ymm12           /* o1 = y1 - y0 */
    vaddps ymm2, ymm14, ymm11           /* e2 = y2 + ym1 */
    vsubps ymm3, ymm14, ymm11           /* o2 = y2 - ym1 */
    vaddps ymm4, ymm15, ymm8            /* e3 = y3 + ym2 */
    vsubps ymm5, ymm15, ymm8            /* o3 = y3 - ym2 */
    vmovaps ymm11, ymm0 ; vmovaps ymm12, ymm2 ; vmovaps ymm13, ymm4
    vmovaps ymm14, ymm1 ; vmovaps ymm15, ymm3 ; vmovaps ymm8,  ymm5

    lea rcx, [rip + sh_opt6_c0]
    /* c5 (odd) */
    vbroadcastss ymm0, [rcx + 60] ; vmulps ymm0, ymm0, ymm14
    vbroadcastss ymm2, [rcx + 64] ; vfmadd231ps ymm0, ymm15, ymm2
    vbroadcastss ymm2, [rcx + 68] ; vfmadd231ps ymm0, ymm8,  ymm2
    /* c4 (even) */
    vbroadcastss ymm1, [rcx + 48] ; vmulps ymm1, ymm1, ymm11
    vbroadcastss ymm2, [rcx + 52] ; vfmadd231ps ymm1, ymm12, ymm2
    vbroadcastss ymm2, [rcx + 56] ; vfmadd231ps ymm1, ymm13, ymm2
    vfmadd213ps ymm0, ymm10, ymm1
    /* c3 (odd) */
    vbroadcastss ymm1, [rcx + 36] ; vmulps ymm1, ymm1, ymm14
    vbroadcastss ymm2, [rcx + 40] ; vfmadd231ps ymm1, ymm15, ymm2
    vbroadcastss ymm2, [rcx + 44] ; vfmadd231ps ymm1, ymm8,  ymm2
    vfmadd213ps ymm0, ymm10, ymm1
    /* c2 (even) */
    vbroadcastss ymm1, [rcx + 24] ; vmulps ymm1, ymm1, ymm11
    vbroadcastss ymm2, [rcx + 28] ; vfmadd231ps ymm1, ymm12, ymm2
    vbroadcastss ymm2, [rcx + 32] ; vfmadd231ps ymm1, ymm13, ymm2
    vfmadd213ps ymm0, ymm10, ymm1
    /* c1 (odd) */
    vbroadcastss ymm1, [rcx + 12] ; vmulps ymm1, ymm1, ymm14
    vbroadcastss ymm2, [rcx + 16] ; vfmadd231ps ymm1, ymm15, ymm2
    vbroadcastss ymm2, [rcx + 20] ; vfmadd231ps ymm1, ymm8,  ymm2
    vfmadd213ps ymm0, ymm10, ymm1
    /* c0 (even) */
    vbroadcastss ymm1, [rcx + 0]  ; vmulps ymm1, ymm1, ymm11
    vbroadcastss ymm2, [rcx + 4]  ; vfmadd231ps ymm1, ymm12, ymm2
    vbroadcastss ymm2, [rcx + 8]  ; vfmadd231ps ymm1, ymm13, ymm2
    vfmadd213ps ymm0, ymm10, ymm1

    /* 6. Hann window blend & 3-instruction stereo horizontal reduction -> [L, R] */
    vmulps ymm0, ymm0, ymm9
    vextractf128 xmm1, ymm0, 1
    vhaddps xmm0, xmm0, xmm1
    vhaddps xmm0, xmm0, xmm0            /* [sumL, sumR, sumL, sumR] */
    ret

/* Internal helper: flush shimmer audio state on auto-sleep (PRESERVES sh_5th_mix & sh_oct_mix!) */
.Lsh_flush_state:
    vxorps ymm0, ymm0, ymm0
    vmovaps [rip + sh_oct_ofs], ymm0
    vmovaps [rip + sh_5th_ofs], ymm0
    vmovaps [rip + sh_hp_st], xmm0
    vmovaps [rip + sh_aa0_st], xmm0
    vmovaps [rip + sh_aa1_st], xmm0
    vmovaps [rip + sh_aa2_st], xmm0
    vmovaps [rip + sh_post_st], xmm0
    vmovq QWORD PTR [rip + sh_5th_lp], xmm0
    mov DWORD PTR [rip + sh_w], 0
    mov DWORD PTR [rip + sh_ap_w], 0
    mov DWORD PTR [rip + fx_sh_act], 0
    mov DWORD PTR [rip + fx_sh_qcnt], 0
    vmovaps ymm1, [rip + sh_ph_init]
    vmovaps [rip + sh_oct_ph], ymm1
    vmovaps [rip + sh_5th_ph], ymm1
    lea rdi, [rip + shim_buf_l]
    xor eax, eax
    mov ecx, (SHIM_LEN * 2 + SHIM_AP_FLOATS)
    rep stosd
    ret

/* ================================================================== */
/* Public Module API (Wave 2B Integration & Standalone C Verification)*/
/* ================================================================== */

/*
 * void fx_mod_init(void)
 * Zeroes all Stage 1 + Stage 1.5 .bss state & pools, enables FTZ/DAZ, and initializes
 * exact ADAA1 steady states (bit-exact 0.0 digital silence), chorus base delays,
 * capstan default delay, ducking unity, and shimmer 45-degree stereo grain stagger.
 */
fx_mod_init:
    sub rsp, 16
    stmxcsr [rsp]
    or DWORD PTR [rsp], 0x8040          /* FTZ + DAZ matching src/dsp.s */
    ldmxcsr [rsp]
    add rsp, 16

    lea rdi, [rip + fx_mod_zero_start]
    xor eax, eax
    mov ecx, (fx_mod_zero_end - fx_mod_zero_start) / 4
    rep stosd

    /* Chorus initial base delays & exact ADAA1 BBD steady state (0.0 on digital silence) */
    vmovaps ymm0, [rip + ch_base_d]
    vmovaps [rip + ch_dcur], ymm0
    vbroadcastss xmm0, [rip + ch_bbd_c + 4]     /* b = 0.08 */
    vmovq QWORD PTR [rip + ch_bbd_wp], xmm0
    vbroadcastss xmm0, [rip + ch_bbd_f0]        /* F0 = sqrt(1 + 0.08^2) */
    vmovq QWORD PTR [rip + ch_bbd_Fp], xmm0

    /* Tape Delay exact ADAA1 steady state, unity C1 ducking, safe 400 ms default capstan */
    vbroadcastss xmm0, [rip + dly_sat_c + 12]   /* b = 0.14 */
    vmovq QWORD PTR [rip + dly_adaa_wp], xmm0
    vbroadcastss xmm0, [rip + dly_sat_c2 + 4]   /* F0 = sqrt(1 + 0.14^2) */
    vmovq QWORD PTR [rip + dly_adaa_Fp], xmm0
    mov eax, [rip + v_one]
    mov [rip + dly_duck_s], eax
    mov eax, [rip + fxm_fc_9600]
    mov [rip + dly_dcur], eax

    /* Shimmer 4-grain 45-degree stereo stagger */
    vmovaps ymm0, [rip + sh_ph_init]
    vmovaps [rip + sh_oct_ph], ymm0
    vmovaps [rip + sh_5th_ph], ymm0

    vzeroupper
    xor eax, eax
    ret

/*
 * void fx_mod_update_live(const uint8_t *preset, float *p_tgt, float *p_cur, int snap)
 * SysV ABI: rdi=preset (40B), rsi=fx_p_tgt, rdx=fx_p_cur, ecx=snap (1 if fx_has_rend==0 else 0).
 * Updates:
 *   - p_tgt[FP_DLY_BASE] = (220 + tex_delay_b[tex]*10) * 24.0 @ 24 kHz
 *   - p_tgt[FP_DLY_HPA]  = 135 Hz for SubPulse (4) / WarmBass (13), else 65 Hz (head-bump open!)
 *   - sh_5th_mix         = 0.01 * sh_cat_5th_u8[cat] (0.0 for SubPulse / WarmBass)
 *   - If snap!=0: snaps dly_dcur & p_cur[FP_DLY_BASE/HPA]; else updates p_cur[FP_DLY_HPA] live.
 */
fx_mod_update_live:
    test rdi, rdi
    jz .Lmup_ret

    /* Texture delay base @ 24 kHz: (220 + byte*10) * 24 */
    movzx eax, BYTE PTR [rdi + PR_TEXTURE]
    and eax, 15
    mov r9d, eax
    lea r10, [rip + fxm_tex_delay_b]
    movzx eax, BYTE PTR [r10 + rax]
    imul eax, eax, 10
    add eax, 220
    imul eax, eax, 24
    vcvtsi2ss xmm0, xmm0, eax           /* dly_base_24k */

    /* Sub-rumble HPF: 135 Hz for SubPulse (4) / WarmBass (13), else 65 Hz */
    mov r8d, [rip + dly_hp_c]
    cmp r9d, 4
    je .Lmup_h135
    cmp r9d, 13
    jne .Lmup_hdone
.Lmup_h135:
    mov r8d, [rip + dly_hp_c + 4]
.Lmup_hdone:
    test rsi, rsi
    jz .Lmup_cur
    vmovss [rsi + FP_DLY_BASE], xmm0
    mov [rsi + FP_DLY_HPA], r8d
.Lmup_cur:
    test rdx, rdx
    jz .Lmup_sh5
    mov [rdx + FP_DLY_HPA], r8d
    test ecx, ecx
    jz .Lmup_sh5
    vmovss [rdx + FP_DLY_BASE], xmm0
    vmovss [rip + dly_dcur], xmm0
.Lmup_sh5:
    test ecx, ecx
    jz .Lmup_cat
    vmovss [rip + dly_dcur], xmm0
.Lmup_cat:
    /* Texture-aware octave halo: acoustic instruments keep only a trace of pitch-shifted air */
    lea r10, [rip + fx_tex_oct_u8]
    movzx r11d, BYTE PTR [r10 + r9]
    vcvtsi2ss xmm1, xmm1, r11d
    vmulss xmm1, xmm1, [rip + sh_c001]
    vmovss [rip + sh_oct_mix], xmm1
    /* Feel-aware +7st halo (0 on SubPulse=4, WarmBass=13 & acoustic textures, where it adds wrong notes) */
    movzx eax, BYTE PTR [rdi + PR_CAT]
    and eax, 15
    lea r10, [rip + sh_cat_5th_u8]
    movzx eax, BYTE PTR [r10 + rax]
    cmp r11d, 100
    jb .Lmup_s5z
    cmp r9d, 4
    je .Lmup_s5z
    cmp r9d, 13
    jne .Lmup_s5ok
.Lmup_s5z:
    xor eax, eax
.Lmup_s5ok:
    vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm1, xmm1, [rip + sh_c001]
    vmovss [rip + sh_5th_mix], xmm1
.Lmup_ret:
    xor eax, eax
    ret

/*
 * void fx_render_chorus48(const float *in48L, const float *in48R,
 *                         float *out48L, float *out48R,
 *                         int frames, float ch_mix)
 * SysV ABI: rdi=inL, rsi=inR, rdx=outL (SF_W48L), rcx=outR (SF_W48R), r8d=N (<=96), xmm0=ch_mix.
 * Leaves inL/inR (mix_buf) COMPLETELY UNMODIFIED!
 * Writes ch_delta = ch_out - dry into out48L/R (or zeroes out48L/R if chorus has never engaged).
 */
fx_render_chorus48:
    test r8d, r8d
    jle .Lch_early_ret

    /* Constant-power blend check & zero-click fx_ch_act latch */
    vucomiss xmm0, [rip + fc_00001]
    ja .Lch_engage
    cmp DWORD PTR [rip + fx_ch_act], 0
    jne .Lch_run_unity
    /* Chorus never engaged: zero SF_W48L/R cleanly at zero DSP cost */
    mov r9, rcx
    mov rdi, rdx
    xor eax, eax
    mov ecx, r8d
    rep stosd
    mov rdi, r9
    mov ecx, r8d
    rep stosd
.Lch_early_ret:
    ret

.Lch_run_unity:
    /* Macro swept to 0 mid-note: keep LR4 allpass engaged (gd=1.0, gw=0.0) for zero click */
    vmovss xmm1, [rip + v_one]       /* gd = 1.0 */
    vxorps xmm2, xmm2, xmm2             /* gw = 0.0 */
    jmp .Lch_start

.Lch_engage:
    mov DWORD PTR [rip + fx_ch_act], 1
    /* gd = cos(ch_mix * pi/4), gw = sin(ch_mix * pi/4) via dsp_sin8 (u = ch_mix * 0.125) */
    vmulss xmm0, xmm0, [rip + fxm_fc_0125]
    vaddss xmm1, xmm0, [rip + v_qtr]
    vinsertps xmm0, xmm0, xmm1, 0x10
    vmovlhps xmm0, xmm0, xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1
    call dsp_sin8                       /* preserves all GPRs! */
    vmovaps xmm2, xmm0                  /* lane 0 = gw */
    vshufps xmm1, xmm0, xmm0, 0x55      /* lane 0 = gd */

.Lch_start:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, 192 ; mov [rsp], rax
    /* Stack layout: [rsp+8]=gd, [rsp+12]=gw, [rsp+32]=SIN0, [rsp+64]=CH_D, [rsp+96]=CH_S */
    vmovss [rsp + 8], xmm1
    vmovss [rsp + 12], xmm2
    mov r12, rdi ; mov r13, rsi ; mov r14, rdx ; mov r15, rcx ; mov ebx, r8d

    /* Advance 4-lane chorus LFOs scaled by N/96 */
    vcvtsi2ss xmm5, xmm5, ebx
    vmulss xmm5, xmm5, [rip + fc_inv96]
    vbroadcastss xmm5, xmm5
    vmovaps xmm0, [rip + ch_lfo_ph]
    vfmadd231ps xmm0, xmm5, [rip + ch_lfo_inc]
    vroundps xmm1, xmm0, 9 ; vsubps xmm0, xmm0, xmm1
    vmovaps [rip + ch_lfo_ph], xmm0

    /* Slow 6-tap sine [pLs,pLs,pLs, pRs,pRs,pRs, pLs,pLs] + ch_ph_ofs */
    vmovss [rsp + 64], xmm0
    vextractps [rsp + 76], xmm0, 1
    vbroadcastss ymm4, [rsp + 64]
    vbroadcastss ymm5, [rsp + 76]
    vblendps ymm0, ymm4, ymm5, 0x38
    vaddps ymm0, ymm0, [rip + ch_ph_ofs]
    call dsp_sin8
    vmovaps [rsp + 32], ymm0

    /* Fast 6-tap sine */
    vmovaps xmm2, [rip + ch_lfo_ph]
    vextractps [rsp + 64], xmm2, 2
    vextractps [rsp + 76], xmm2, 3
    vbroadcastss ymm4, [rsp + 64]
    vbroadcastss ymm5, [rsp + 76]
    vblendps ymm0, ymm4, ymm5, 0x38
    vaddps ymm0, ymm0, [rip + ch_ph_ofs]
    call dsp_sin8

    /* Modulated target & per-sample linear delay ramp across N frames @ 48 kHz */
    vbroadcastss ymm1, [rip + ch_mod_f] ; vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm1, [rip + ch_mod_s] ; vfmadd231ps ymm0, ymm1, [rsp + 32]
    vaddps ymm0, ymm0, [rip + ch_base_d]
    vsubps ymm0, ymm0, [rip + ch_dcur]
    vcvtsi2ss xmm1, xmm1, ebx ; vbroadcastss ymm1, xmm1
    vdivps ymm0, ymm0, ymm1
    vmovaps [rsp + 96], ymm0
    vmovaps ymm0, [rip + ch_dcur]
    vmovaps [rsp + 64], ymm0

    mov r8d, [rip + ch_w]
    lea rdi, [rip + chorus_l]           /* chorus_r == rdi + CH_STRIDE*4! */
    xor r10d, r10d
.Lch48_lp:
    cmp r10d, ebx
    jae .Lch48_dn
    /* Load dry [inL, inR] -> xmm15 */
    vmovss xmm0, [r12 + r10*4]
    vinsertps xmm0, xmm0, [r13 + r10*4], 0x10
    vmovaps xmm15, xmm0

    /* 1a. LR4 Stage 1 (2-lane SSE BW2 TPT-SVF -> lp1 in xmm5, hp1 in xmm0) */
    vmovq xmm1, QWORD PTR [rip + ch_xov1_st]
    vmovq xmm2, QWORD PTR [rip + ch_xov1_st + 8]
    vsubps xmm3, xmm0, xmm2
    vbroadcastss xmm4, [rip + ch_xov_c]
    vbroadcastss xmm5, [rip + ch_xov_c + 4]
    vmulps xmm4, xmm4, xmm1 ; vfmadd231ps xmm4, xmm5, xmm3       /* v1 */
    vmulps xmm5, xmm5, xmm1
    vbroadcastss xmm6, [rip + ch_xov_c + 8]
    vfmadd231ps xmm5, xmm6, xmm3 ; vaddps xmm5, xmm5, xmm2       /* v2 = lp1 */
    vaddps xmm6, xmm4, xmm4 ; vsubps xmm1, xmm6, xmm1
    vaddps xmm6, xmm5, xmm5 ; vsubps xmm2, xmm6, xmm2
    vmovq QWORD PTR [rip + ch_xov1_st], xmm1
    vmovq QWORD PTR [rip + ch_xov1_st + 8], xmm2
    vbroadcastss xmm6, [rip + ch_xov_c + 12]
    vfnmadd231ps xmm0, xmm4, xmm6 ; vsubps xmm0, xmm0, xmm5      /* hp1 = x - k*v1 - v2 */

    /* 1b. Pack 4-lane [hp1L, hp1R, lp1M, lp1M] -> Stage 2 LR4 in ONE 4-lane SSE SVF! */
    vshufps xmm6, xmm5, xmm5, 0x01
    vaddss xmm5, xmm5, xmm6 ; vmulss xmm5, xmm5, [rip + v_half]  /* lp1M = 0.5*(lp1L+lp1R) */
    vshufps xmm5, xmm5, xmm5, 0x00                               /* [lp1M, lp1M, lp1M, lp1M] */
    vmovlhps xmm0, xmm0, xmm5                                    /* [hp1L, hp1R, lp1M, lp1M] */

    vmovaps xmm1, [rip + ch_xov2_ic1]
    vmovaps xmm2, [rip + ch_xov2_ic2]
    vsubps xmm3, xmm0, xmm2
    vbroadcastss xmm4, [rip + ch_xov_c]
    vbroadcastss xmm5, [rip + ch_xov_c + 4]
    vmulps xmm4, xmm4, xmm1 ; vfmadd231ps xmm4, xmm5, xmm3       /* v1 */
    vmulps xmm5, xmm5, xmm1
    vbroadcastss xmm6, [rip + ch_xov_c + 8]
    vfmadd231ps xmm5, xmm6, xmm3 ; vaddps xmm5, xmm5, xmm2       /* v2 (lanes 2,3 = loM) */
    vaddps xmm6, xmm4, xmm4 ; vsubps xmm1, xmm6, xmm1
    vaddps xmm6, xmm5, xmm5 ; vsubps xmm2, xmm6, xmm2
    vmovaps [rip + ch_xov2_ic1], xmm1
    vmovaps [rip + ch_xov2_ic2], xmm2
    vbroadcastss xmm6, [rip + ch_xov_c + 12]
    vfnmadd231ps xmm0, xmm4, xmm6 ; vsubps xmm14, xmm0, xmm5     /* xmm14 = [hiL, hiR, ..] */
    vmovhlps xmm13, xmm5, xmm5                                   /* xmm13 = [loM, loM, ..] */

    /* 2. Write hiL/hiR into 48 kHz rings with 16-sample wrap mirror */
    vmovss [rdi + r8*4], xmm14
    vextractps [rdi + r8*4 + CH_STRIDE*4], xmm14, 1
    cmp r8d, 16 ; jae .Lch48_m
    vmovss [rdi + r8*4 + CH_LEN*4], xmm14
    vextractps [rdi + r8*4 + (CH_STRIDE + CH_LEN)*4], xmm14, 1
.Lch48_m:

    /* 3. Ramp 6 delays & AVX2 6-tap vgatherdps Cubic Hermite4 (ONE pass for L+R!) */
    vmovaps ymm10, [rsp + 64]
    vaddps ymm10, ymm10, [rsp + 96]
    vmovaps [rsp + 64], ymm10

    vmovd xmm0, r8d ; vpbroadcastd ymm0, xmm0 ; vcvtdq2ps ymm0, ymm0
    vsubps ymm0, ymm0, ymm10
    vroundps ymm1, ymm0, 9 ; vsubps ymm2, ymm0, ymm1             /* mu */
    vcvttps2dq ymm1, ymm1 ; vpaddd ymm1, ymm1, [rip + v_n1_i] /* i0 = fl - 1 */
    vpxor ymm3, ymm3, ymm3 ; vpcmpgtd ymm3, ymm3, ymm1
    vpand ymm3, ymm3, [rip + v_ch_len_i] ; vpaddd ymm1, ymm1, ymm3 /* branchless mod CH_LEN */
    vpaddd ymm1, ymm1, [rip + v_ch_bofs]                         /* L=0, R=+CH_STRIDE */

    vpcmpeqd ymm12, ymm12, ymm12 ; vgatherdps ymm4, [rdi + ymm1*4], ymm12
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpcmpeqd ymm12, ymm12, ymm12 ; vgatherdps ymm0, [rdi + ymm1*4], ymm12
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpcmpeqd ymm12, ymm12, ymm12 ; vgatherdps ymm5, [rdi + ymm1*4], ymm12
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpcmpeqd ymm12, ymm12, ymm12 ; vgatherdps ymm6, [rdi + ymm1*4], ymm12

    vmovaps ymm11, [rip + v_half]
    vsubps ymm7, ymm5, ymm4 ; vmulps ymm7, ymm7, ymm11           /* c1 */
    vsubps ymm8, ymm0, ymm5 ; vaddps ymm4, ymm7, ymm8            /* v; w=c1+v */
    vsubps ymm6, ymm6, ymm0 ; vfmadd231ps ymm8, ymm6, ymm11      /* v + 0.5*(x2-x0) */
    vaddps ymm6, ymm4, ymm8 ; vaddps ymm4, ymm4, ymm6            /* a; b_neg=w+a */
    vfmsub213ps ymm6, ymm2, ymm4 ; vfmadd213ps ymm6, ymm2, ymm7
    vfmadd231ps ymm0, ymm6, ymm2                                 /* [t0,t1,t2,t3,t4,t5,x,x] */

    /* Sum 3 taps L + 3 taps R & scale by 1/sqrt(3) */
    vextractf128 xmm1, ymm0, 1
    vshufps xmm2, xmm0, xmm0, 0x0E
    vaddss xmm3, xmm0, xmm2
    vshufps xmm4, xmm0, xmm0, 0x01 ; vaddss xmm3, xmm3, xmm4     /* sL */
    vshufps xmm4, xmm2, xmm2, 0x01 ; vaddss xmm4, xmm4, xmm1
    vshufps xmm5, xmm1, xmm1, 0x01 ; vaddss xmm4, xmm4, xmm5     /* sR */
    vunpcklps xmm0, xmm3, xmm4
    vbroadcastss xmm1, [rip + ch_norm] ; vmulps xmm0, xmm0, xmm1

    /* 4. Exact Cancellation-Free 1st-Order ADAA BBD Compander: (w + wp)/(Fn + Fp) */
    vbroadcastss xmm1, [rip + ch_bbd_c]
    vbroadcastss xmm2, [rip + ch_bbd_c + 4]
    vfmadd213ps xmm0, xmm1, xmm2                                 /* w = drv*s + b */
    vmulps xmm1, xmm0, xmm0 ; vaddps xmm1, xmm1, [rip + v_one] ; vsqrtps xmm2, xmm1 /* Fn */
    vmovq xmm3, QWORD PTR [rip + ch_bbd_wp]
    vmovq xmm4, QWORD PTR [rip + ch_bbd_Fp]
    vmovq QWORD PTR [rip + ch_bbd_wp], xmm0
    vmovq QWORD PTR [rip + ch_bbd_Fp], xmm2
    vaddps xmm0, xmm0, xmm3
    vaddps xmm2, xmm2, xmm4
    vdivps xmm0, xmm0, xmm2
    vbroadcastss xmm1, [rip + ch_bbd_c + 8]  ; vsubps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + ch_bbd_c + 12] ; vmulps xmm0, xmm0, xmm1

    /* 5. Post-BBD BW2 HPF @ 240 Hz (kills DC + <150 Hz IMD) */
    vmovq xmm1, QWORD PTR [rip + ch_whp_st]
    vmovq xmm2, QWORD PTR [rip + ch_whp_st + 8]
    vsubps xmm3, xmm0, xmm2
    vbroadcastss xmm4, [rip + ch_whp_c]
    vbroadcastss xmm5, [rip + ch_whp_c + 4]
    vmulps xmm4, xmm4, xmm1 ; vfmadd231ps xmm4, xmm5, xmm3
    vmulps xmm5, xmm5, xmm1
    vbroadcastss xmm6, [rip + ch_whp_c + 8]
    vfmadd231ps xmm5, xmm6, xmm3 ; vaddps xmm5, xmm5, xmm2
    vaddps xmm6, xmm4, xmm4 ; vsubps xmm1, xmm6, xmm1
    vaddps xmm6, xmm5, xmm5 ; vsubps xmm2, xmm6, xmm2
    vmovq QWORD PTR [rip + ch_whp_st], xmm1
    vmovq QWORD PTR [rip + ch_whp_st + 8], xmm2
    vbroadcastss xmm6, [rip + ch_whp_c + 12]
    vfnmadd231ps xmm0, xmm4, xmm6 ; vsubps xmm0, xmm0, xmm5

    /* 6. Silky TPT 1-pole LP (16 kHz pole -> ~12.5 kHz net silky rolloff) */
    vmovq xmm1, QWORD PTR [rip + ch_wlp_lr]
    vbroadcastss xmm2, [rip + ch_wlp_g]
    vsubps xmm3, xmm0, xmm1 ; vmulps xmm3, xmm3, xmm2
    vaddps xmm0, xmm3, xmm1 ; vaddps xmm1, xmm0, xmm3
    vmovq QWORD PTR [rip + ch_wlp_lr], xmm1

    /* 7. Dimension-D spatial cross-feed, bass-bypass recombine & ch_delta = ch_out - dry */
    vshufps xmm1, xmm0, xmm0, 0x01
    vbroadcastss xmm2, [rip + ch_dim_c]     ; vmulps xmm0, xmm0, xmm2
    vbroadcastss xmm2, [rip + ch_dim_c + 4] ; vfmadd231ps xmm0, xmm1, xmm2
    vbroadcastss xmm1, [rsp + 12] ; vmulps xmm0, xmm0, xmm1      /* gw * dimD */
    vbroadcastss xmm1, [rsp + 8]  ; vfmadd231ps xmm0, xmm14, xmm1 /* + gd * hi */
    vaddps xmm0, xmm0, xmm13                                     /* + loM = ch_out */
    vsubps xmm0, xmm0, xmm15                                     /* ch_delta = ch_out - dry */
    vmovss [r14 + r10*4], xmm0
    vextractps [r15 + r10*4], xmm0, 1

    inc r8d ; cmp r8d, CH_LEN ; jb .Lch48_wn ; xor r8d, r8d
.Lch48_wn:
    inc r10d ; jmp .Lch48_lp
.Lch48_dn:
    mov [rip + ch_w], r8d
    vmovaps ymm0, [rsp + 64] ; vmovaps [rip + ch_dcur], ymm0
    vzeroupper
    mov rsp, [rsp]
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    ret

/*
 * void fx_render_delay24(const float *in48L, const float *in48R,
 *                        float *out48L, float *out48R,
 *                        int frames, const float *p_cur,
 *                        float tgt_dly_base, float tgt_dly_mix)
 * SysV ABI: rdi=in48L, rsi=in48R, rdx=out48L (ACCUMULATED +=), rcx=out48R (ACCUMULATED +=),
 *           r8d=frames (even, <=96), r9=fx_p_cur, xmm0=tgt_dly_base, xmm1=tgt_dly_mix.
 * HB FIR runs ONLY when fx_dly_act != 0! Leaves in48L/R (mix_buf) COMPLETELY UNMODIFIED!
 */
fx_render_delay24:
    test r8d, r8d
    jle .Ldly_early_ret

    /* Wake check: if max(p_cur[FP_DLY_MIX], tgt_dly_mix) > 0.0001 -> fx_dly_act=1, qcnt=0 */
    vmovss xmm2, [r9 + FP_DLY_MIX]
    vmaxss xmm3, xmm2, xmm1
    vucomiss xmm3, [rip + fc_00001]
    jbe .Ldly_chk_act
    mov DWORD PTR [rip + fx_dly_act], 1
    mov DWORD PTR [rip + fx_dly_qcnt], 0
.Ldly_chk_act:
    cmp DWORD PTR [rip + fx_dly_act], 0
    jne .Ldly_run
.Ldly_early_ret:
    ret

.Ldly_run:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, 960 ; mov [rsp], rax
    /* Local aligned stack layout (960 B):
     *   [0]=oldrsp, [8]=base_d, [12]=mix, [16]=fb, [20]=lp_a, [24]=hp_a, [28]=slew,
     *   [32]=dcur, [36]=az, [40]=max_mix, [48]=h1_pair(8B),
     *   [64]=in48L, [72]=in48R, [80]=out48L, [88]=out48R, [96]=N,
     *   [128]=D24L(192B), [320]=D24R(192B), [512]=W24L(192B), [704]=W24R(192B) */
    vmovss [rsp + 8], xmm0              /* tgt_dly_base */
    vmovss [rsp + 12], xmm2             /* p_cur[FP_DLY_MIX] */
    vmovss [rsp + 40], xmm3             /* max(cur_mix, tgt_mix) */
    mov eax, [r9 + FP_DLY_FB]   ; mov [rsp + 16], eax
    mov eax, [r9 + FP_DLY_LP]   ; mov [rsp + 20], eax
    mov eax, [r9 + FP_DLY_HPA]  ; mov [rsp + 24], eax
    mov [rsp + 64], rdi
    mov [rsp + 72], rsi
    mov [rsp + 80], rdx
    mov [rsp + 88], rcx
    mov [rsp + 96], r8d
    mov ebx, r8d
    shr ebx, 1                          /* N2 = N/2 @ 24 kHz (<= 48) */

    /* 1. 19-tap Blackman HB Decimate 48k -> 24k (ONLY runs when fx_dly_act != 0!) */
    lea rdi, [rip + hb_dn_l] ; mov rsi, [rsp + 64] ; lea rdx, [rsp + 128] ; mov ecx, [rsp + 96] ; call .Lfxm_hb_dn_ch
    lea rdi, [rip + hb_dn_r] ; mov rsi, [rsp + 72] ; lea rdx, [rsp + 320] ; mov ecx, [rsp + 96] ; call .Lfxm_hb_dn_ch

    lea r12, [rsp + 128]                /* D24L */
    lea r13, [rsp + 320]                /* D24R */
    lea r14, [rsp + 512]                /* W24L */
    lea r15, [rsp + 704]                /* W24R */

    /* 2. Advance 4-lane tape LFOs [wow1, wow2, flt, az] scaled by N/96 */
    mov eax, [rsp + 96]
    vcvtsi2ss xmm5, xmm5, eax ; vmulss xmm5, xmm5, [rip + fc_inv96] ; vbroadcastss xmm5, xmm5
    vmovaps xmm0, [rip + dly_lfo_ph]
    vfmadd231ps xmm0, xmm5, [rip + dly_lfo_inc]
    vroundps xmm1, xmm0, 9 ; vsubps xmm0, xmm0, xmm1
    vmovaps [rip + dly_lfo_ph], xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1
    call dsp_sin8
    vmulps xmm0, xmm0, [rip + dly_lfo_dep]
    vextractps [rsp + 36], xmm0, 3                               /* az_ofs */
    vshufps xmm1, xmm0, xmm0, 0x01 ; vaddss xmm1, xmm1, xmm0
    vshufps xmm2, xmm0, xmm0, 0x02 ; vaddss xmm1, xmm1, xmm2     /* mod_common */
    vaddss xmm1, xmm1, [rsp + 8]                                 /* tgt */
    vmovss xmm2, [rip + dly_dcur]
    vsubss xmm1, xmm1, xmm2
    vmulss xmm1, xmm1, [rip + dly_slew_c]
    vmovss xmm3, [rip + dly_slew_c + 4]
    vminss xmm1, xmm1, xmm3
    vxorps xmm3, xmm3, [rip + v_sign_mask]
    vmaxss xmm1, xmm1, xmm3
    vmovss [rsp + 28], xmm1                                      /* slew */
    vmovss [rsp + 32], xmm2                                      /* dcur */

    mov r8d, [rip + dly_w]
    vxorps xmm15, xmm15, xmm15          /* 4-head peak tracker for auto-sleep */
    xor r10d, r10d
.Ldly24_lp:
    cmp r10d, ebx
    jae .Ldly24_dn

    /* Advance slewed capstan delay & build 4-head vector [dL2, dR2, dL1, dR1] */
    vmovss xmm0, [rsp + 32] ; vaddss xmm0, xmm0, [rsp + 28]
    vminss xmm0, xmm0, [rip + fxm_fc_23850] ; vmaxss xmm0, xmm0, [rip + fxm_fc_16]
    vmovss [rsp + 32], xmm0
    vmovss xmm1, [rsp + 36]                                      /* az */
    vaddss xmm2, xmm0, xmm1                                      /* dL2 */
    vmulss xmm3, xmm0, [rip + dly_ratios] ; vsubss xmm3, xmm3, xmm1 /* dR2 = 0.9618*dcur - az */
    vunpcklps xmm2, xmm2, xmm3                                   /* [dL2, dR2] */
    vbroadcastss xmm4, [rip + dly_ratios + 4]                    /* phi^-1 = 0.618034 */
    vmulps xmm3, xmm2, xmm4                                      /* [dL1, dR1] */
    vmovlhps xmm9, xmm2, xmm3                                    /* [dL2, dR2, dL1, dR1] */
    vbroadcastss xmm1, [rip + fxm_fc_23900] ; vminps xmm9, xmm9, xmm1
    vbroadcastss xmm1, [rip + fc_8]     ; vmaxps xmm9, xmm9, xmm1

    /* 4-lane SSE/AVX2 vgatherdps Hermite4 for ALL 4 tape heads! */
    lea rdi, [rip + delay_l]
    vmovd xmm0, r8d ; vpshufd xmm0, xmm0, 0 ; vcvtdq2ps xmm0, xmm0
    vsubps xmm0, xmm0, xmm9
    vroundps xmm1, xmm0, 9 ; vsubps xmm2, xmm0, xmm1             /* mu */
    vcvttps2dq xmm1, xmm1 ; vpaddd xmm1, xmm1, [rip + v_n1_i]
    vpxor xmm3, xmm3, xmm3 ; vpcmpgtd xmm3, xmm3, xmm1
    vpand xmm3, xmm3, [rip + v_dly_len_i] ; vpaddd xmm1, xmm1, xmm3
    vpaddd xmm1, xmm1, [rip + v_dly_bofs]

    vpcmpeqd xmm12, xmm12, xmm12 ; vgatherdps xmm4, [rdi + xmm1*4], xmm12
    vpaddd xmm1, xmm1, [rip + v_1_i]
    vpcmpeqd xmm12, xmm12, xmm12 ; vgatherdps xmm0, [rdi + xmm1*4], xmm12
    vpaddd xmm1, xmm1, [rip + v_1_i]
    vpcmpeqd xmm12, xmm12, xmm12 ; vgatherdps xmm5, [rdi + xmm1*4], xmm12
    vpaddd xmm1, xmm1, [rip + v_1_i]
    vpcmpeqd xmm12, xmm12, xmm12 ; vgatherdps xmm6, [rdi + xmm1*4], xmm12

    vmovaps xmm11, [rip + v_half]
    vsubps xmm7, xmm5, xmm4 ; vmulps xmm7, xmm7, xmm11
    vsubps xmm8, xmm0, xmm5 ; vaddps xmm4, xmm7, xmm8
    vsubps xmm6, xmm6, xmm0 ; vfmadd231ps xmm8, xmm6, xmm11
    vaddps xmm6, xmm4, xmm8 ; vaddps xmm4, xmm4, xmm6
    vfmsub213ps xmm6, xmm2, xmm4 ; vfmadd213ps xmm6, xmm2, xmm7
    vfmadd231ps xmm0, xmm6, xmm2                                 /* [h2L, h2R, h1L, h1R] */

    /* Peak track across all 4 heads for auto-sleep */
    vandps xmm1, xmm0, [rip + v_abs_mask]
    vmaxps xmm15, xmm15, xmm1

    /* Multi-head stereo bloom output + 2x 200 Hz Side HPF */
    vmovhlps xmm1, xmm0, xmm0                                    /* [h1L, h1R] */
    vmovq QWORD PTR [rsp + 48], xmm1                             /* save h1 */
    vmovaps xmm14, xmm0                                          /* save h2 in xmm14 */
    vshufps xmm2, xmm0, xmm0, 0x01                               /* [h2R, h2L] */
    vshufps xmm3, xmm1, xmm1, 0x01                               /* [h1R, h1L] */
    vbroadcastss xmm4, [rip + dly_out_m]      ; vmulps xmm5, xmm0, xmm4
    vbroadcastss xmm4, [rip + dly_out_m + 4]  ; vfmadd231ps xmm5, xmm2, xmm4
    vbroadcastss xmm4, [rip + dly_out_m + 8]  ; vfmadd231ps xmm5, xmm1, xmm4
    vbroadcastss xmm4, [rip + dly_out_m + 12] ; vfmadd231ps xmm5, xmm3, xmm4

    vextractps eax, xmm5, 1 ; vmovd xmm1, eax
    vaddss xmm2, xmm5, xmm1 ; vmulss xmm2, xmm2, [rip + v_half]  /* mid */
    vsubss xmm3, xmm5, xmm1 ; vmulss xmm3, xmm3, [rip + v_half]  /* side */
    vmovss xmm4, [rip + dly_hp_c + 12]                           /* 200 Hz Side HP */
    vmovss xmm5, [rip + dly_side_hp]
    vsubss xmm6, xmm3, xmm5 ; vfmadd231ss xmm5, xmm6, xmm4 ; vmovss [rip + dly_side_hp], xmm5
    vsubss xmm3, xmm3, xmm5
    vmovss xmm5, [rip + dly_side_hp + 4]
    vsubss xmm6, xmm3, xmm5 ; vfmadd231ss xmm5, xmm6, xmm4 ; vmovss [rip + dly_side_hp + 4], xmm5
    vsubss xmm3, xmm3, xmm5
    vaddss xmm0, xmm2, xmm3 ; vmulss xmm0, xmm0, [rsp + 12] ; vmovss [r14 + r10*4], xmm0
    vsubss xmm0, xmm2, xmm3 ; vmulss xmm0, xmm0, [rsp + 12] ; vmovss [r15 + r10*4], xmm0

    /* Feedback multi-head sum (0.88*h2 + 0.12*h1) */
    vbroadcastss xmm1, [rip + dly_fb_m] ; vmulps xmm0, xmm14, xmm1
    vmovq xmm2, QWORD PTR [rsp + 48]
    vbroadcastss xmm1, [rip + dly_fb_m + 4] ; vfmadd231ps xmm0, xmm2, xmm1

    /* 1. Sub-rumble HPF (65 Hz / 135 Hz) */
    vmovq xmm1, QWORD PTR [rip + dly_hp_lr]
    vbroadcastss xmm2, [rsp + 24]
    vsubps xmm3, xmm0, xmm1 ; vfmadd231ps xmm1, xmm3, xmm2
    vmovq QWORD PTR [rip + dly_hp_lr], xmm1 ; vsubps xmm0, xmm0, xmm1

    /* 2. Magnetic Tape Head-Bump (+1.77 dB net @ 96 Hz) */
    lea rdi, [rip + dly_bump_st] ; lea rsi, [rip + dly_bump_svf] ; call .Lfxm_svf_step

    /* 3. Dual-pole Tape LP */
    vmovq xmm1, QWORD PTR [rip + dly_lp1_lr]
    vmovq xmm2, QWORD PTR [rip + dly_lp2_lr]
    vbroadcastss xmm3, [rsp + 20]
    vsubps xmm4, xmm0, xmm1 ; vfmadd231ps xmm1, xmm4, xmm3
    vsubps xmm4, xmm1, xmm2 ; vfmadd231ps xmm2, xmm4, xmm3
    vmovq QWORD PTR [rip + dly_lp1_lr], xmm1
    vmovq QWORD PTR [rip + dly_lp2_lr], xmm2

    /* 4. 2x HIIR-4c (48 kHz) OS ADAA1 Soft Magnetic Hysteresis */
    vmovaps xmm0, xmm2
    call fx_dly_sat_os2

    /* 5. 18 Hz DC Blocker + feedback scale */
    vmovq xmm1, QWORD PTR [rip + dly_dc_lr]
    vbroadcastss xmm2, [rip + dly_hp_c + 8]
    vsubps xmm3, xmm0, xmm1 ; vfmadd231ps xmm1, xmm3, xmm2
    vmovq QWORD PTR [rip + dly_dc_lr], xmm1 ; vsubps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rsp + 16] ; vmulps xmm0, xmm0, xmm1

    /* 6. Smooth C1 Dual-Stage Attack Ducking */
    vmovss xmm1, [r12 + r10*4]                                   /* inL */
    vmovss xmm2, [r13 + r10*4]                                   /* inR */
    vandps xmm3, xmm1, [rip + v_abs_mask]
    vandps xmm4, xmm2, [rip + v_abs_mask]
    vmaxss xmm3, xmm3, xmm4                                      /* pk_in */
    vmovss xmm5, [rip + dly_env]
    vmovss xmm4, [rip + dly_duck_c + 4]                          /* rel 260 ms */
    vucomiss xmm3, xmm5 ; jbe .Ld24_dk ; vmovss xmm4, [rip + dly_duck_c] /* att 3 ms */
.Ld24_dk:
    vsubss xmm3, xmm3, xmm5 ; vfmadd231ss xmm5, xmm3, xmm4
    vmovss [rip + dly_env], xmm5
    vmovss xmm3, [rip + v_one]
    vmovaps xmm4, xmm3 ; vfmadd231ss xmm4, xmm5, [rip + dly_duck_c + 12]
    vdivss xmm3, xmm3, xmm4                                      /* duck_tgt */
    vmovss xmm5, [rip + dly_duck_s]
    vsubss xmm3, xmm3, xmm5 ; vfmadd231ss xmm5, xmm3, [rip + dly_duck_c + 8]
    vmovss [rip + dly_duck_s], xmm5                              /* duck_s */

    /* 7. Golden Ping-Pong Cross-Swap + NaN/clamp +-8.0 + write */
    vmulss xmm6, xmm1, [rip + dly_in_m]
    vfmadd231ss xmm6, xmm2, [rip + dly_in_m + 4]
    vmulss xmm6, xmm6, xmm5                                      /* duck*(0.72*inL + 0.28*inR) */
    vmulss xmm7, xmm2, [rip + dly_in_m + 8]
    vmulss xmm7, xmm7, xmm5                                      /* duck*(0.22*inR) */
    vshufps xmm0, xmm0, xmm0, 0x01                               /* swap [satR, satL] */
    vunpcklps xmm6, xmm6, xmm7
    vaddps xmm0, xmm0, xmm6
    vcmpordps xmm1, xmm0, xmm0 ; vandps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + fc_8] ; vminps xmm0, xmm0, xmm1
    vxorps xmm1, xmm1, [rip + v_sign_mask] ; vmaxps xmm0, xmm0, xmm1

    lea rdi, [rip + delay_l]
    vmovss [rdi + r8*4], xmm0
    vextractps [rdi + r8*4 + DLY_STRIDE*4], xmm0, 1
    cmp r8d, 16 ; jae .Ld24_m
    vmovss [rdi + r8*4 + DLY_LEN*4], xmm0
    vextractps [rdi + r8*4 + (DLY_STRIDE + DLY_LEN)*4], xmm0, 1
.Ld24_m:
    inc r8d ; cmp r8d, DLY_LEN ; jb .Ld24_wn ; xor r8d, r8d
.Ld24_wn:
    inc r10d ; jmp .Ldly24_lp
.Ldly24_dn:
    mov [rip + dly_w], r8d
    mov eax, [rsp + 32] ; mov [rip + dly_dcur], eax

    /* Auto-sleep check when delay mix == 0 & full 1.0 s delay line is silent */
    vmovss xmm0, [rsp + 40]
    vucomiss xmm0, [rip + fc_00001]
    ja .Ldly_up
    vmovhlps xmm1, xmm15, xmm15 ; vmaxps xmm15, xmm15, xmm1
    vshufps xmm1, xmm15, xmm15, 0x01 ; vmaxss xmm15, xmm15, xmm1
    vucomiss xmm15, [rip + fc_000001]
    jbe .Ldly_qinc
    mov DWORD PTR [rip + fx_dly_qcnt], 0
    jmp .Ldly_up
.Ldly_qinc:
    inc DWORD PTR [rip + fx_dly_qcnt]
    cmp DWORD PTR [rip + fx_dly_qcnt], 520  /* 1.04 s > max 1.00 s ring */
    jb .Ldly_up
    mov DWORD PTR [rip + fx_dly_act], 0

.Ldly_up:
    /* 3. 19-tap Blackman HB Upsample-Accumulate 24k -> 48k (+= SF_W48L/R) */
    lea rdi, [rip + hb_up_l] ; lea rsi, [rsp + 512] ; mov rdx, [rsp + 80] ; mov ecx, ebx ; call .Lfxm_hb_up_add_ch
    lea rdi, [rip + hb_up_r] ; lea rsi, [rsp + 704] ; mov rdx, [rsp + 88] ; mov ecx, ebx ; call .Lfxm_hb_up_add_ch

    vzeroupper
    mov rsp, [rsp]
    pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp
    ret

/*
 * void fx_render_shimmer48(const float *in48L, const float *in48R,
 *                          float *out48L, float *out48R,
 *                          int frames, float sh_mix)
 * SysV ABI: rdi=in48L (mix_buf L), rsi=in48R (mix_buf R),
 *           rdx=out48L (SF_SH48L), rcx=out48R (SF_SH48R), r8d=frames (<=96), xmm0=sh_mix.
 * Leaves mix_buf COMPLETELY UNMODIFIED!
 * Clean zero-click macro bypass & auto-sleep flush (preserves sh_5th_mix / sh_oct_mix!).
 */
fx_render_shimmer48:
    test r8d, r8d
    jle .Lsh_early_ret

    /* Clean bypass & auto-sleep flush when sh_mix <= 0.0001 */
    vucomiss xmm0, [rip + fc_00001]
    ja .Lsh_active
    mov r9, rcx
    mov rdi, rdx
    xor eax, eax
    mov ecx, r8d
    rep stosd
    mov rdi, r9
    mov ecx, r8d
    rep stosd
    cmp DWORD PTR [rip + fx_sh_act], 0
    je .Lsh_early_ret
    inc DWORD PTR [rip + fx_sh_qcnt]
    cmp DWORD PTR [rip + fx_sh_qcnt], 32    /* 64 ms muted -> flush stale buffers & sleep */
    jb .Lsh_early_ret
    call .Lsh_flush_state
    vzeroupper
.Lsh_early_ret:
    ret

.Lsh_active:
    mov DWORD PTR [rip + fx_sh_act], 1
    mov DWORD PTR [rip + fx_sh_qcnt], 0

    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                         /* [0]=sh_mix, [8]=outL, [16]=outR, [24]=acc_lr */
    vmovss [rsp], xmm0
    mov [rsp + 8], rdx
    mov [rsp + 16], rcx

    mov r12, rdi                        /* inL */
    mov r13, rsi                        /* inR */
    mov r14d, r8d                       /* frames */
    mov r8d, [rip + sh_w]
    mov ebx, [rip + sh_ap_w]
    xor r15d, r15d

.Lsh_lp:
    cmp r15d, r14d
    jae .Lsh_dn

    /* Load native 48 kHz true-stereo dry sample [inL, inR] */
    vmovss xmm0, [r12 + r15*4]
    vmovss xmm1, [r13 + r15*4]
    vunpcklps xmm0, xmm0, xmm1

    /* 1. 240 Hz BW2 HPF (Cytomic TPT-SVF) */
    lea rdi, [rip + sh_hp_st]  ; lea rsi, [rip + sh_hp240_svf] ; call .Lfxm_svf_step

    /* 2. 6-Pole Chebyshev-II Pre-AA LP @ 8.2 kHz (3 stereo DF2T stages) */
    lea rdi, [rip + sh_aa0_st] ; lea rsi, [rip + sh_aa_s0]     ; call .Lsh_bq_stereo
    lea rdi, [rip + sh_aa1_st] ; lea rsi, [rip + sh_aa_s1]     ; call .Lsh_bq_stereo
    lea rdi, [rip + sh_aa2_st] ; lea rsi, [rip + sh_aa_s2]     ; call .Lsh_bq_stereo

    /* 3. 2-Stage Pre-Velvet Prime Allpass Diffuser */
    xor ecx, ecx ; mov edx, ebx ; call .Lsh_ap2_stereo

    /* Write pre-conditioned stereo sample into contiguous [shim_buf_l, shim_buf_r] */
    lea rdi, [rip + shim_buf_l] ; vmovss [rdi + r8*4], xmm0
    lea rdi, [rip + shim_buf_r] ; vextractps [rdi + r8*4], xmm0, 1

    /* 4a. +12 st (+-4c) 4-Grain Phase-Locked WSOLA Octave Shifter */
    vxorps xmm0, xmm0, xmm0
    vmovq QWORD PTR [rsp + 24], xmm0
    vmovss xmm1, [rip + sh_oct_mix]
    vucomiss xmm1, [rip + fc_00001]
    jbe .Lsh_skip_oct
    lea rsi, [rip + sh_oct_ph] ; lea rdx, [rip + sh_oct_span] ; call .Lsh_shift8
    vbroadcastss xmm1, [rip + sh_oct_mix] ; vmulps xmm0, xmm0, xmm1
    vmovq QWORD PTR [rsp + 24], xmm0
.Lsh_skip_oct:

    /* 4b. Optional Feel-Aware Warm +7 st (+-3c) Fifth Cathedral Halo */
    vmovss xmm1, [rip + sh_5th_mix]
    vucomiss xmm1, [rip + fc_00001]
    jbe .Lsh_skip_5th
    lea rsi, [rip + sh_5th_ph] ; lea rdx, [rip + sh_5th_span] ; call .Lsh_shift8
    vmovq xmm1, QWORD PTR [rip + sh_5th_lp]
    vsubps xmm2, xmm0, xmm1
    vbroadcastss xmm3, [rip + sh_5th_lp5k5]
    vfmadd231ps xmm1, xmm2, xmm3
    vmovq QWORD PTR [rip + sh_5th_lp], xmm1
    vmovq xmm0, QWORD PTR [rsp + 24]
    vbroadcastss xmm2, [rip + sh_5th_mix]
    vfmadd231ps xmm0, xmm1, xmm2
    vmovq QWORD PTR [rsp + 24], xmm0
.Lsh_skip_5th:

    /* 5. 2-Stage Post-Velvet Prime Allpass Diffuser */
    vmovq xmm0, QWORD PTR [rsp + 24]
    mov ecx, 2 ; mov edx, ebx ; call .Lsh_ap2_stereo

    /* 6. 11.5 kHz BW2 Silky Post-LP (Cytomic TPT-SVF) + sh_mix scale */
    lea rdi, [rip + sh_post_st] ; lea rsi, [rip + sh_post11k5_svf] ; call .Lfxm_svf_step
    vbroadcastss xmm1, [rsp]
    vmulps xmm0, xmm0, xmm1

    /* Store stereo output directly to SF_SH48L / SF_SH48R */
    mov rdi, [rsp + 8]  ; vmovss [rdi + r15*4], xmm0
    mov rdi, [rsp + 16] ; vextractps [rdi + r15*4], xmm0, 1

    inc r8d ; and r8d, SHIM_MASK
    inc ebx
    inc r15d
    jmp .Lsh_lp

.Lsh_dn:
    mov [rip + sh_w], r8d
    mov [rip + sh_ap_w], ebx
    vzeroupper
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/* Stage 2 Routines (Scoring-Stage ER, Diffuser, 16-Line Velvet FDN)  */
/* ================================================================== */
/* ------------------------------------------------------------------ */
/* void fx_rev_init(void)                                             */
/* Zeroes all reverb state & delay pools and loads deterministic LFO  */
/* initial phases, base prime delays, and diffuser base gains.        */
/* Caller should invoke fx_update_fdn_coefs(p_cur) once params exist. */
/* Clobbers: rax, rcx, rdi, rsi. Preserves all callee-saved & ymm.    */
/* ------------------------------------------------------------------ */
fx_rev_init:
    lea rdi, [rip + fx_rev_bss_start]
    xor eax, eax
    mov ecx, (fx_rev_bss_end - fx_rev_bss_start) / 4
    rep stosd

    lea rsi, [rip + v_fdn_ph0_a]    ; lea rdi, [rip + fdn_ph]   ; mov ecx, 16 ; rep movsd
    lea rsi, [rip + ap_ph0_8]       ; lea rdi, [rip + ap_ph]    ; mov ecx, 8  ; rep movsd
    lea rsi, [rip + ap_g0_8]        ; lea rdi, [rip + ap_gcur]  ; mov ecx, 8  ; rep movsd
    ret

/* ------------------------------------------------------------------ */
/* fx_rev_set_room(xmm0 = T60 seconds)                                */
/* Mean free path grows with T60, so shorter rooms get closer walls:  */
/* size = clamp(T60 / 2.8, 0.55, 1) scales every ER and FDN length.    */
/* Longer rooms keep full size; late gain = sqrt(2.8 / T60) holds the */
/* tail's energy so a cathedral is longer, not louder.                */
/* Call before the first block only. Clobbers rax, rcx, rdx, ymm0..2. */
/* ------------------------------------------------------------------ */
fx_rev_set_room:
    vmovss xmm1, [rip + fx_room_ref]
    vdivss xmm0, xmm0, xmm1             /* T60 / ref */
    vmovss xmm2, [rip + v_one]
    vmaxss xmm1, xmm0, xmm2
    vdivss xmm1, xmm2, xmm1
    vsqrtss xmm1, xmm1, xmm1
    vmulss xmm1, xmm1, [rip + rev_fc_085]
    vmovss [rip + rev_late_g], xmm1
    vminss xmm0, xmm0, xmm2
    vmaxss xmm0, xmm0, [rip + fx_room_min]
    vbroadcastss ymm0, xmm0             /* size */
    vmulps ymm1, ymm0, [rip + v_fdn_primes_a]
    vmulps ymm2, ymm0, [rip + v_fdn_primes_b]
    vmovaps [rip + fdn_len], ymm1
    vmovaps [rip + fdn_len + 32], ymm2
    vmovaps [rip + fdn_dcur], ymm1
    vmovaps [rip + fdn_dcur + 32], ymm2
    lea rax, [rip + er_tbl]
    lea rdx, [rip + er_d]
    xor ecx, ecx
.Lroom_er:
    vcvtdq2ps ymm1, [rax + rcx]
    vmulps ymm1, ymm1, ymm0
    vcvtps2dq ymm1, ymm1
    vmovdqa [rdx + rcx], ymm1
    add ecx, 32
    cmp ecx, 192
    jb .Lroom_er
    vzeroupper
    ret

/* ------------------------------------------------------------------ */
/* void fx_update_fdn_coefs(rdi = const float *p_cur)                 */
/* void fx_update_fdn_coefs_f(xmm0 = float t60, xmm1 = float hf_rat)  */
/* Computes 16-line 3-band proportional TPT shelving coefficients     */
/* (fdn_ghi, fdn_dmh, fdn_rlom1) with guaranteed passivity <= 0.9985. */
/* Preserves r8 and all SysV callee-saved GPRs (rbx, rbp, r12..r15).  */
/* Clobbers: rcx, rdx, ymm0..ymm11.                                   */
/* ------------------------------------------------------------------ */
fx_update_fdn_coefs:
    vmovss xmm0, [rdi + FP_T60]
    vmovss xmm1, [rdi + FP_HF_RAT]
fx_update_fdn_coefs_f:
    /* NaN-sanitizing clamp: T60 in [0.5, 9.0], hf_ratio in [0.08, 0.95] */
    vmaxss xmm0, xmm0, [rip + v_half]
    vminss xmm0, xmm0, [rip + rev_fc_9]
    vmaxss xmm1, xmm1, [rip + rev_fc_008]
    /* Air alone takes 105 dB/km at 8 kHz, so no hall rings there past 1.7 s: hf <= 1 / (1.5 + 1.28 * T60) */
    vmovss xmm2, [rip + rev_air]
    vfmadd213ss xmm2, xmm0, [rip + rev_air_wall]
    vmovss xmm3, [rip + v_one]
    vdivss xmm2, xmm3, xmm2
    vminss xmm1, xmm1, xmm2
    vminss xmm1, xmm1, [rip + rev_fc_095]
    vmovss xmm2, [rip + rev_fdn_k]
    vdivss xmm2, xmm2, xmm0             /* k / T60 */
    vbroadcastss ymm10, xmm2
    vbroadcastss ymm11, xmm1            /* hf_ratio */
    vbroadcastss ymm6, [rip + rev_n10]

    xor ecx, ecx                        /* bank byte offset: 0 (A) then 32 (B) */
.Luc_bank:
    lea rdx, [rip + v_fdn_scatd_a]      /* eff_M = line length + scattering delay */
    vcvtdq2ps ymm0, [rdx + rcx]
    lea rdx, [rip + fdn_len]
    vaddps ymm0, ymm0, [rdx + rcx]
    vmulps ymm0, ymm0, ymm10
    vmaxps ymm0, ymm0, ymm6             /* x_mid = max(eff_M * k / T60, -10) */
    vdivps ymm7, ymm0, ymm11
    vmaxps ymm7, ymm7, ymm6             /* x_hi  = max(x_mid / hf_ratio, -10) */
    vbroadcastss ymm1, [rip + v_fdn_inv_lor]
    vmulps ymm8, ymm0, ymm1
    vmaxps ymm8, ymm8, ymm6             /* x_lo  = max(x_mid / 1.15, -10) */

    call .Lrev_exp8                     /* ymm0 = g_mid */
    vmovaps ymm5, ymm0                  /* save g_mid */
    vmovaps ymm0, ymm7
    call .Lrev_exp8                     /* ymm0 = g_hi */
    lea rdx, [rip + fdn_ghi]
    vmovaps [rdx + rcx], ymm0
    vsubps ymm4, ymm5, ymm0             /* d_mh = max(g_mid - g_hi, 0) */
    vxorps ymm3, ymm3, ymm3
    vmaxps ymm4, ymm4, ymm3
    lea rdx, [rip + fdn_dmh]
    vmovaps [rdx + rcx], ymm4

    vmovaps ymm0, ymm8
    call .Lrev_exp8                     /* ymm0 = g_lo */
    vbroadcastss ymm1, [rip + v_fdn_glo_cap]
    vminps ymm0, ymm0, ymm1             /* strict passivity cap: g_lo <= 0.9985 */
    vdivps ymm0, ymm0, ymm5             /* g_lo / g_mid */
    vsubps ymm0, ymm0, [rip + v_one]    /* r_lo_m1 = g_lo/g_mid - 1 */
    vxorps ymm3, ymm3, ymm3
    vmaxps ymm0, ymm0, ymm3
    vbroadcastss ymm1, [rip + v_half]
    vminps ymm0, ymm0, ymm1
    lea rdx, [rip + fdn_rlom1]
    vmovaps [rdx + rcx], ymm0

    add ecx, 32
    cmp ecx, 64
    jb .Luc_bank
    vzeroupper
    ret

/* Internal (P5(x/16))^16 vector exp(x) for x in [-10, 0] (clobbers ymm0..ymm3) */
.Lrev_exp8:
    vbroadcastss ymm1, [rip + rev_exp_1_16]
    vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm2, [rip + rev_exp_c5]
    vbroadcastss ymm3, [rip + rev_exp_c4] ; vfmadd213ps ymm2, ymm0, ymm3
    vbroadcastss ymm3, [rip + rev_exp_c3] ; vfmadd213ps ymm2, ymm0, ymm3
    vbroadcastss ymm3, [rip + v_half] ; vfmadd213ps ymm2, ymm0, ymm3
    vbroadcastss ymm3, [rip + v_one]   ; vfmadd213ps ymm2, ymm0, ymm3
    vfmadd213ps ymm0, ymm2, ymm3
    vmulps ymm0, ymm0, ymm0
    vmulps ymm0, ymm0, ymm0
    vmulps ymm0, ymm0, ymm0
    vmulps ymm0, ymm0, ymm0
    ret

/* ------------------------------------------------------------------ */
/* Internal Helper: 8-Line Interleaved Hermite4 Read + NaN/Clamp      */
/* In:  rdi=pool base, rsi=bank byte offset (0 or 32), r8d=w,         */
/*      ymm11=pool mask (2047 or 4095).                               */
/* Out: ymm0=8 interpolated samples (clamped +-8.0, NaN->0).          */
/* Clobbers: rcx, rdx, ymm1..ymm5, ymm10..ymm14. Preserves ymm8/9.    */
/* ------------------------------------------------------------------ */
fx_fdn_herm8:
    lea rcx, [rip + fdn_dcur]
    lea rdx, [rip + fdn_dinc]
    vmovaps ymm10, [rcx + rsi]
    vaddps ymm10, ymm10, [rdx + rsi]
    vmovaps [rcx + rsi], ymm10

    vmovd xmm0, r8d
    vpbroadcastd ymm0, xmm0
    vcvtdq2ps ymm0, ymm0
    vsubps ymm0, ymm0, ymm10            /* f = w - d */
    vroundps ymm1, ymm0, 9              /* fl = floor(f) */
    vsubps ymm2, ymm0, ymm1             /* mu in [0, 1) */
    vcvttps2dq ymm1, ymm1
    vpaddd ymm1, ymm1, [rip + v_n1_i] /* i0 = fl - 1 */
    vmovdqa ymm12, [rip + v_lane07_i]

    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm4, [rdi + ymm3*4], ymm13   /* x[-1] */
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm0, [rdi + ymm3*4], ymm13   /* x[0] */
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm5, [rdi + ymm3*4], ymm13   /* x[+1] */
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm14, [rdi + ymm3*4], ymm13  /* x[+2] */

    /* De Soras 10-instruction AVX2 Cubic Hermite4 */
    vmovaps ymm11, [rip + v_half]
    vsubps ymm12, ymm5, ymm4 ; vmulps ymm12, ymm12, ymm11
    vsubps ymm13, ymm0, ymm5 ; vaddps ymm4, ymm12, ymm13
    vsubps ymm14, ymm14, ymm0 ; vfmadd231ps ymm13, ymm14, ymm11
    vaddps ymm14, ymm4, ymm13 ; vaddps ymm4, ymm4, ymm14
    vfmsub213ps ymm14, ymm2, ymm4 ; vfmadd213ps ymm14, ymm2, ymm12
    vfmadd231ps ymm0, ymm14, ymm2

    /* NaN/Inf guard + clamp +-8.0 */
    vcmpordps ymm1, ymm0, ymm0 ; vandps ymm0, ymm0, ymm1
    vbroadcastss ymm1, [rip + fc_8] ; vminps ymm0, ymm0, ymm1
    vxorps ymm1, ymm1, [rip + v_sign_mask] ; vmaxps ymm0, ymm0, ymm1
    ret

/* ------------------------------------------------------------------ */
/* Internal Helper: 3-Band Proportional TPT Shelving + Sub/DC Blocker */
/* In:  ymm0=m[0..7], rsi=bank byte offset (0 or 32).                 */
/* Out: ymm0=damped y[0..7]. Clobbers: rcx, ymm1..ymm3.               */
/* ------------------------------------------------------------------ */
fx_fdn_damp8:
    /* 1. TPT High-Shelf Air Absorption (6500 Hz ISO-9613 relaxation) */
    lea rcx, [rip + fdn_sH] ; vmovaps ymm1, [rcx + rsi]
    vsubps ymm2, ymm0, ymm1
    vbroadcastss ymm3, [rip + v_fdn_gch]
    vmulps ymm2, ymm2, ymm3             /* vh */
    vaddps ymm3, ymm2, ymm1             /* lph */
    vaddps ymm1, ymm3, ymm2             /* sH' */
    vmovaps [rcx + rsi], ymm1
    lea rcx, [rip + fdn_ghi] ; vmulps ymm0, ymm0, [rcx + rsi]
    lea rcx, [rip + fdn_dmh] ; vfmadd231ps ymm0, ymm3, [rcx + rsi]

    /* 2. TPT Low-Mid Warmth Shelf (290 Hz concert-hall body) */
    lea rcx, [rip + fdn_sL] ; vmovaps ymm1, [rcx + rsi]
    vsubps ymm2, ymm0, ymm1
    vbroadcastss ymm3, [rip + v_fdn_gcl]
    vmulps ymm2, ymm2, ymm3             /* vl */
    vaddps ymm3, ymm2, ymm1             /* lpl */
    vaddps ymm1, ymm3, ymm2             /* sL' */
    vmovaps [rcx + rsi], ymm1
    lea rcx, [rip + fdn_rlom1] ; vfmadd231ps ymm0, ymm3, [rcx + rsi]

    /* 3. TPT Proportional Sub-Control + DC Blocker */
    lea rcx, [rip + fdn_sDC] ; vmovaps ymm1, [rcx + rsi]
    vsubps ymm2, ymm0, ymm1
    lea rcx, [rip + v_fdn_gcdc_a] ; vmulps ymm2, ymm2, [rcx + rsi]
    vaddps ymm3, ymm2, ymm1             /* lpd */
    vaddps ymm1, ymm3, ymm2             /* sDC' */
    lea rcx, [rip + fdn_sDC] ; vmovaps [rcx + rsi], ymm1
    vsubps ymm0, ymm0, ymm3
    ret

/* ------------------------------------------------------------------ */
/* Internal Helper: Lossless 16x16 Orthogonal Butterfly Q16           */
/* Q16 = D_out * P_swap * (H16 / 4) * D_in (exact 2^-2 = zero error!) */
/* In:  ymm0=Bank A, ymm1=Bank B, rsi=q16_tbl (192 B).                */
/* Out: ymm0=outA, ymm1=outB. Clobbers: ymm2..ymm5.                   */
/* ------------------------------------------------------------------ */
fx_fdn_q16:
    vxorps ymm0, ymm0, [rsi]
    vxorps ymm1, ymm1, [rsi + 32]
    vpermilps ymm2, ymm0, 0xB1 ; vaddsubps ymm0, ymm2, ymm0
    vpermilps ymm3, ymm1, 0xB1 ; vaddsubps ymm1, ymm3, ymm1
    vmovaps ymm4, [rip + rev_fdn_scc]
    vpermilps ymm2, ymm0, 0x4E ; vxorps ymm0, ymm0, ymm4 ; vaddps ymm0, ymm0, ymm2
    vpermilps ymm3, ymm1, 0x4E ; vxorps ymm1, ymm1, ymm4 ; vaddps ymm1, ymm1, ymm3
    vmovaps ymm5, [rip + rev_fdn_sf0]
    vperm2f128 ymm2, ymm0, ymm0, 0x01 ; vxorps ymm0, ymm0, ymm5 ; vaddps ymm0, ymm0, ymm2
    vperm2f128 ymm3, ymm1, ymm1, 0x01 ; vxorps ymm1, ymm1, ymm5 ; vaddps ymm1, ymm1, ymm3
    vaddps ymm2, ymm0, ymm1             /* cA -> Bank B */
    vsubps ymm3, ymm0, ymm1             /* cB -> Bank A */
    vmovdqa ymm4, [rsi + 128] ; vpermps ymm0, ymm4, ymm3
    vmovdqa ymm5, [rsi + 160] ; vpermps ymm1, ymm5, ymm2
    vxorps ymm0, ymm0, [rsi + 64]
    vxorps ymm1, ymm1, [rsi + 96]
    vmovaps ymm4, [rip + v_qtr]
    vmulps ymm0, ymm0, ymm4
    vmulps ymm1, ymm1, ymm4
    ret

/* ------------------------------------------------------------------ */
/* Internal Helper: 1-Channel Scalar Cytomic TPT-SVF Step             */
/* In:  xmm0[0]=x, rdi=state[ic1,0,ic2,0], rsi=coeffs[a1,a2,a3,m0,m1,m2] */
/* Out: xmm0[0]=y. Clobbers: xmm1..xmm6. Preserves ymm7..ymm15, GPRs. */
/* ------------------------------------------------------------------ */
rev_svf_step_1:
    vmovss xmm1, [rdi]                  /* ic1 */
    vmovss xmm2, [rdi + 8]              /* ic2 */
    vsubss xmm3, xmm0, xmm2             /* v3 = x - ic2 */
    vmovss xmm4, [rsi]                  /* a1 */
    vmovss xmm5, [rsi + 4]              /* a2 */
    vmulss xmm4, xmm4, xmm1
    vfmadd231ss xmm4, xmm5, xmm3        /* v1 */
    vmulss xmm5, xmm5, xmm1
    vmovss xmm6, [rsi + 8]              /* a3 */
    vfmadd231ss xmm5, xmm6, xmm3
    vaddss xmm5, xmm5, xmm2             /* v2 */
    vaddss xmm6, xmm4, xmm4 ; vsubss xmm1, xmm6, xmm1
    vaddss xmm6, xmm5, xmm5 ; vsubss xmm2, xmm6, xmm2
    vmovss [rdi], xmm1
    vmovss [rdi + 8], xmm2
    vmulss xmm0, xmm0, [rsi + 12]
    vfmadd231ss xmm0, xmm4, [rsi + 16]
    vfmadd231ss xmm0, xmm5, [rsi + 20]
    ret

/* ------------------------------------------------------------------ */
/* float fx_render_reverb_stage2(                                     */
/*     rdi = float *mix_lr,        // [L[0..95], R[0..95]] (+384 B)   */
/*     rsi = const float *w48_lr,  // [W48L, W48R] (ch_delta+dly_wet) */
/*     rdx = const float *sh48_lr, // [SH48L, SH48R] (48k shimmer)    */
/*     rcx = const float *p_cur,   // fx_p_cur                        */
/*     r8d = int n_frames          // N <= 96 (mult of 8)             */
/* ) -> xmm0 = float peak_abs (for Stage 2 auto-sleep check)          */
/*                                                                    */
/* Local aligned stack scratch (96 B; dsp_render_fx SF_SIZE unchanged):*/
/*   [rsp+0..31]  er_z_tmp[8]  (3-zone ER raw sums, lanes 6..7 = 0)   */
/*   [rsp+32..39] er_out[2]    (scaled stereo ER output)              */
/*   [rsp+40..47] diff_in[2]   (diffused stereo input to FDN)         */
/*   [rsp+48..55] rev_pk[2]    (running [pkL, pkR] peak tracker)      */
/*   [rsp+56..63] dry_lr[2]    (clean dry [L, R] for final merge)     */
/* ------------------------------------------------------------------ */
fx_render_reverb_stage2:
    test r8d, r8d
    jg .Lrs2_go
    vxorps xmm0, xmm0, xmm0
    ret
.Lrs2_go:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp
    and rsp, -32
    sub rsp, 96

    mov r12, rdi                        /* mix_buf (L at +0, R at +384) */
    mov r13, rsi                        /* SF_W48L/R (R at +384) */
    mov r14, rdx                        /* SF_SH48L/R (R at +384) */
    mov r15, rcx                        /* fx_p_cur */
    mov ebx, r8d                        /* N frames */

    /* ---- Block-Rate LFO Ramp Update (16 FDN lines + 4x2 Diffuser gains) ---- */
    vcvtsi2ss xmm5, xmm5, ebx
    vmulss xmm5, xmm5, [rip + fc_inv96]
    vbroadcastss ymm5, xmm5             /* scale = N / 96 */
    vcvtsi2ss xmm6, xmm6, ebx
    vbroadcastss ymm6, xmm6             /* (float)N */
    vbroadcastss ymm7, [rip + rev_fdn_mod_a]

    /* FDN Bank A (lines 0..7) */
    vmovaps ymm0, [rip + fdn_ph]
    vfmadd231ps ymm0, ymm5, [rip + v_fdn_inc96_a]
    vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1
    vmovaps [rip + fdn_ph], ymm0
    call dsp_sin8
    vmulps ymm0, ymm0, ymm7
    vaddps ymm0, ymm0, [rip + fdn_len]
    vsubps ymm0, ymm0, [rip + fdn_dcur]
    vdivps ymm0, ymm0, ymm6
    vmovaps [rip + fdn_dinc], ymm0

    /* FDN Bank B (lines 8..15) */
    vmovaps ymm0, [rip + fdn_ph + 32]
    vfmadd231ps ymm0, ymm5, [rip + v_fdn_inc96_b]
    vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1
    vmovaps [rip + fdn_ph + 32], ymm0
    call dsp_sin8
    vmulps ymm0, ymm0, ymm7
    vaddps ymm0, ymm0, [rip + fdn_len + 32]
    vsubps ymm0, ymm0, [rip + fdn_dcur + 32]
    vdivps ymm0, ymm0, ymm6
    vmovaps [rip + fdn_dinc + 32], ymm0

    /* 4-Stage Diffuser mod-gain LFOs (all 8 L+R in ONE dsp_sin8 call!) */
    vmovaps ymm0, [rip + ap_ph]
    vfmadd231ps ymm0, ymm5, [rip + ap_inc96_8]
    vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1
    vmovaps [rip + ap_ph], ymm0
    call dsp_sin8
    vbroadcastss ymm1, [rip + ap_mod_g]
    vmulps ymm0, ymm0, ymm1
    vaddps ymm0, ymm0, [rip + ap_g0_8]
    vsubps ymm0, ymm0, [rip + ap_gcur]
    vdivps ymm0, ymm0, ymm6
    vmovaps [rip + ap_ginc], ymm0

    /* Clamp pre_d into [1 .. 4000] (pre_d + 71 <= 4071 < PRE_LEN = 4096) */
    vmovss xmm0, [r15 + FP_PRED_L]
    vcvttss2si r11d, xmm0
    cmp r11d, 1
    jge .Lpd_lo_ok
    mov r11d, 1
.Lpd_lo_ok:
    cmp r11d, 4000
    jle .Lpd_hi_ok
    mov r11d, 4000
.Lpd_hi_ok:

    mov QWORD PTR [rsp + 48], 0         /* zero [pkL, pkR] peak tracker */
    mov r8d, [rip + fdn_w]              /* unified mod-4096 ring write index */
    xor r10d, r10d                      /* sample counter 0..N-1 */

    /* ---- Sample Loop (48 kHz) ---- */
.Lrev_lp:
    cmp r10d, ebx
    jae .Lrev_dn

    /* 1. Read clean dry L/R, spill for final merge, write rev_pre_l/r[w].
     * Chorus and echoes feed the room too, so repeats sit in the same space as the note. */
    vmovss xmm6, [r12 + r10*4]
    vmovss xmm7, [r12 + MIX_BUF_R_OFFSET + r10*4]
    lea rdi, [rip + rev_pre_l]
    lea rsi, [rip + rev_pre_r]
    vunpcklps xmm0, xmm6, xmm7
    vmovq QWORD PTR [rsp + 56], xmm0    /* spill clean dry [L, R] */
    vaddss xmm6, xmm6, [r13 + r10*4]
    vaddss xmm7, xmm7, [r13 + MIX_BUF_R_OFFSET + r10*4]
    mov rax, [rip + fx_send_ptr]
    test rax, rax
    jz .Lrev_nosend
    vmovd xmm0, [rax + r10*4]
    vpmovsxwd xmm0, xmm0
    vcvtdq2ps xmm0, xmm0
    vbroadcastss xmm1, [rip + fx_send_g]
    vmulps xmm0, xmm0, xmm1
    vaddss xmm6, xmm6, xmm0
    vmovshdup xmm0, xmm0
    vaddss xmm7, xmm7, xmm0
.Lrev_nosend:
    vmovss [rdi + r8*4], xmm6
    vmovss [rsi + r8*4], xmm7

    /* 2. 24-Tap 3-Zone 3D Scoring-Stage Early Reflections */
    vmovd xmm10, r8d
    vpbroadcastd ymm10, xmm10           /* 8x w */
    vmovdqa ymm11, [rip + v_fdn_mask_b] /* 8x 4095 (PRE_MASK == FDN_B_MASK) */
    lea rcx, [rip + er_tbl]             /* +192=gs, +288=gc */
    lea rax, [rip + er_d]               /* +0=dl, +96=dr (room-scaled) */
    xor edx, edx                        /* zone byte offset: 0, 32, 64 */
    xor r9d, r9d                        /* scratch byte offset: 0, 8, 16 */
.Ler_z:
    vpsubd ymm0, ymm10, [rax + rdx]
    vpand ymm0, ymm0, ymm11
    vpcmpeqd ymm2, ymm2, ymm2
    vgatherdps ymm3, [rdi + ymm0*4], ymm2   /* sL[0..7] */
    vpsubd ymm1, ymm10, [rax + rdx + 96]
    vpand ymm1, ymm1, ymm11
    vpcmpeqd ymm2, ymm2, ymm2
    vgatherdps ymm4, [rsi + ymm1*4], ymm2   /* sR[0..7] */
    vmovaps ymm0, [rcx + rdx + 192]         /* er_gs */
    vmovaps ymm1, [rcx + rdx + 288]         /* er_gc */
    vmulps ymm2, ymm3, ymm0
    vfmadd231ps ymm2, ymm4, ymm1            /* partial L[0..7] */
    vmulps ymm5, ymm4, ymm0
    vfmadd231ps ymm5, ymm3, ymm1            /* partial R[0..7] */
    vextractf128 xmm0, ymm2, 1 ; vaddps xmm2, xmm2, xmm0
    vextractf128 xmm1, ymm5, 1 ; vaddps xmm5, xmm5, xmm1
    vhaddps xmm2, xmm2, xmm5
    vhaddps xmm2, xmm2, xmm2                /* [zL, zR, zL, zR] */
    vmovq QWORD PTR [rsp + r9], xmm2
    add r9d, 8
    add edx, 32
    cmp edx, 96
    jb .Ler_z
    mov QWORD PTR [rsp + 24], 0         /* zero lanes 6..7 */

    /* 3-Zone Distance-Progressive Air/Wall LP (9.5 / 5.2 / 2.6 kHz) in ONE AVX2 step */
    vmovaps ymm1, [rsp]
    vmovaps ymm0, [rip + er_zlp_st]
    vsubps ymm1, ymm1, ymm0
    vfmadd231ps ymm0, ymm1, [rip + v_er_zlp_a]
    vmovaps [rip + er_zlp_st], ymm0

    /* Sum 3 zones -> xmm3 = [sumL, sumR] */
    vextractf128 xmm1, ymm0, 1
    vmovhlps xmm2, xmm0, xmm0
    vaddps xmm3, xmm0, xmm2
    vaddps xmm3, xmm3, xmm1

    /* M/S decompose -> xmm0 = [M, S] */
    vshufps xmm1, xmm3, xmm3, 0x01
    vaddss xmm2, xmm3, xmm1
    vsubss xmm3, xmm3, xmm1
    vunpcklps xmm0, xmm2, xmm3
    vmulps xmm0, xmm0, [rip + v_half]

    /* Shared 140 Hz 1-pole ER HPF on [M, S] */
    vmovq xmm1, QWORD PTR [rip + er_hp_ms]
    vbroadcastss xmm2, [rip + v_er_hp140]
    vsubps xmm3, xmm0, xmm1
    vfmadd231ps xmm1, xmm3, xmm2
    vmovq QWORD PTR [rip + er_hp_ms], xmm1
    vsubps xmm0, xmm0, xmm1             /* [M_hp, S_hp] */

    /* LR4 (2x BW2 @ 280 Hz) Cytomic TPT-SVF Side LF-Monoizer on S only */
    vmovaps xmm9, xmm0                  /* preserve M_hp in lane 0 */
    vshufps xmm0, xmm0, xmm0, 0x01      /* S_hp in lane 0 */
    lea rcx, [rip + er_shp_c]
    lea rdx, [rip + er_shp_st]
    vmovss xmm11, [rcx]                 /* a1 */
    vmovss xmm12, [rcx + 4]             /* a2 */
    vmovss xmm13, [rcx + 8]             /* a3 */
    vmovss xmm14, [rcx + 12]            /* k = sqrt(2) */
    /* Stage 1 */
    vmovss xmm1, [rdx]
    vmovss xmm2, [rdx + 4]
    vsubss xmm3, xmm0, xmm2
    vmulss xmm4, xmm11, xmm1 ; vfmadd231ss xmm4, xmm12, xmm3
    vmulss xmm5, xmm12, xmm1 ; vfmadd231ss xmm5, xmm13, xmm3 ; vaddss xmm5, xmm5, xmm2
    vaddss xmm3, xmm4, xmm4 ; vsubss xmm1, xmm3, xmm1 ; vmovss [rdx], xmm1
    vaddss xmm3, xmm5, xmm5 ; vsubss xmm2, xmm3, xmm2 ; vmovss [rdx + 4], xmm2
    vfnmadd231ss xmm0, xmm4, xmm14 ; vsubss xmm0, xmm0, xmm5
    /* Stage 2 */
    vmovss xmm1, [rdx + 8]
    vmovss xmm2, [rdx + 12]
    vsubss xmm3, xmm0, xmm2
    vmulss xmm4, xmm11, xmm1 ; vfmadd231ss xmm4, xmm12, xmm3
    vmulss xmm5, xmm12, xmm1 ; vfmadd231ss xmm5, xmm13, xmm3 ; vaddss xmm5, xmm5, xmm2
    vaddss xmm3, xmm4, xmm4 ; vsubss xmm1, xmm3, xmm1 ; vmovss [rdx + 8], xmm1
    vaddss xmm3, xmm5, xmm5 ; vsubss xmm2, xmm3, xmm2 ; vmovss [rdx + 12], xmm2
    vfnmadd231ss xmm0, xmm4, xmm14 ; vsubss xmm0, xmm0, xmm5

    /* Reconstruct stereo ER [L=M+S, R=M-S], spill er_out, keep er_u*rev_mix in xmm10 */
    vaddss xmm1, xmm9, xmm0
    vsubss xmm2, xmm9, xmm0
    vunpcklps xmm8, xmm1, xmm2          /* [er_u_L, er_u_R] */
    vbroadcastss xmm1, [r15 + FP_REV_MIX]
    vmulps xmm10, xmm8, xmm1            /* er_u * rev_mix */
    vbroadcastss xmm2, [rip + rev_fc_060]
    vmulps xmm8, xmm10, xmm2            /* er_out = 0.60 * er_u * rev_mix */
    vmovq QWORD PTR [rsp + 32], xmm8    /* spill er_out [L, R] */

    /* 3. Pre-Delay + ER->FDN Crossfade + Native 48k Shimmer Send -> 85 Hz Input HPF */
    /* late_in = (0.82*pre + 1.38*er_u)*rev_mix + 0.32*sh48 */
    mov edx, r8d ; sub edx, r11d ; and edx, PRE_MASK
    vmovss xmm0, [rdi + rdx*4]          /* pre_L */
    sub edx, 71 ; and edx, PRE_MASK
    vmovss xmm1, [rsi + rdx*4]          /* pre_R (+1.48 ms offset) */
    vunpcklps xmm0, xmm0, xmm1
    vmovss xmm1, [r15 + FP_REV_MIX]
    vmulss xmm1, xmm1, [rip + v_er_cpre] /* 0.82 * rev_mix */
    vbroadcastss xmm1, xmm1
    vmulps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + v_er_cfeed] /* 1.38 */
    vfmadd231ps xmm0, xmm10, xmm1       /* + 1.38 * er_u * rev_mix */
    vmovss xmm2, [r14 + r10*4]          /* sh48_L */
    vmovss xmm3, [r14 + MIX_BUF_R_OFFSET + r10*4] /* sh48_R */
    vunpcklps xmm2, xmm2, xmm3
    vbroadcastss xmm1, [rip + rev_sh_to_rev] /* 0.32 */
    vfmadd231ps xmm0, xmm2, xmm1        /* + 0.32 * sh48 */

    /* 85 Hz 1-pole input HPF */
    vmovq xmm1, QWORD PTR [rip + in_hp_lr]
    vbroadcastss xmm2, [rip + v_in_hp85]
    vsubps xmm3, xmm0, xmm1 ; vfmadd231ps xmm1, xmm3, xmm2 ; vsubps xmm0, xmm0, xmm1
    vmovq QWORD PTR [rip + in_hp_lr], xmm1

    /* 4. 4-Stage Mod-Gain Cross-Coupled Stereo Schroeder Diffuser */
    vmovaps ymm4, [rip + ap_gcur]
    vaddps ymm4, ymm4, [rip + ap_ginc]
    vmovaps [rip + ap_gcur], ymm4

    lea r9, [rip + ap_buf]
    xor ecx, ecx
.Lap_st:
    lea rdx, [rip + ap_offs_b] ; mov edx, [rdx + rcx*4] ; add rdx, r9
    lea rsi, [rip + ap_masks]  ; mov esi, [rsi + rcx*4]
    lea rdi, [rip + ap_len_l]  ; mov eax, r8d ; sub eax, [rdi + rcx*4] ; and eax, esi
    vmovss xmm1, [rdx + rax*8]
    lea rdi, [rip + ap_len_r]  ; mov eax, r8d ; sub eax, [rdi + rcx*4] ; and eax, esi
    vmovss xmm2, [rdx + rax*8 + 4]
    vunpcklps xmm1, xmm1, xmm2          /* d = [dL, dR] */
    lea rdi, [rip + ap_gcur]
    vmovss xmm2, [rdi + rcx*4]          /* gL */
    vmovss xmm3, [rdi + rcx*4 + 16]     /* gR */
    vunpcklps xmm2, xmm2, xmm3          /* g = [gL, gR] */
    vmovaps xmm3, xmm0 ; vfmadd231ps xmm3, xmm1, xmm2   /* v = x + g*d */
    mov eax, r8d ; and eax, esi
    vmovlps [rdx + rax*8], xmm3
    vfnmadd231ps xmm1, xmm3, xmm2       /* x = d - g*v */
    vmovaps xmm0, xmm1
    test ecx, 1                         /* Givens 22.5 deg orthogonal rotation on stages 1 & 3 */
    jz .Lap_nr
    vmovss xmm2, [rip + ap_rot_c]
    vmovss xmm3, [rip + ap_rot_s]
    vshufps xmm4, xmm0, xmm0, 0x01      /* [xR, xL] */
    vmulss xmm5, xmm0, xmm2 ; vfmadd231ss xmm5, xmm4, xmm3      /* nl = c*xL + s*xR */
    vmulss xmm6, xmm4, xmm2 ; vfnmadd231ss xmm6, xmm0, xmm3     /* nr = c*xR - s*xL */
    vunpcklps xmm0, xmm5, xmm6
.Lap_nr:
    inc ecx ; cmp ecx, 4 ; jb .Lap_st
    vmovq QWORD PTR [rsp + 40], xmm0    /* spill diffused [xL, xR] */

    /* 5. 16-Line Split-Bank Prime FDN Hermite4 Read + 3-Band Proportional TPT Damping */
    /* Bank A (lines 0..7) -> save damped yA in ymm9 */
    lea rdi, [rip + fdn_pool_a]
    xor esi, esi
    vmovdqa ymm11, [rip + v_fdn_mask_a]
    call fx_fdn_herm8
    call fx_fdn_damp8
    vmovaps ymm9, ymm0

    /* Bank B (lines 8..15) -> damped yB in ymm1, yA in ymm0 */
    lea rdi, [rip + fdn_pool_b]
    mov esi, 32
    vmovdqa ymm11, [rip + v_fdn_mask_b]
    call fx_fdn_herm8
    call fx_fdn_damp8
    vmovaps ymm1, ymm0
    vmovaps ymm0, ymm9

    /* 6. Paraunitary Velvet Scattering U(z) = Q2 * diag(z^-s_i) * Q1 */
    lea rsi, [rip + q16_tbl1]
    call fx_fdn_q16                     /* ymm0=u1A, ymm1=u1B */

    vmovd xmm2, r8d ; vpbroadcastd ymm2, xmm2
    vmovdqa ymm11, [rip + v_scat_mask]
    vmovdqa ymm12, [rip + v_lane07_i]
    mov eax, r8d ; and eax, SCAT_MASK ; shl eax, 5

    lea rdi, [rip + fdn_scat_a]
    vpsubd ymm3, ymm2, [rip + v_fdn_scatd_a]
    vpand ymm3, ymm3, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm4, [rdi + ymm3*4], ymm13
    vmovaps [rdi + rax], ymm0           /* write u1A */
    vmovaps ymm0, ymm4                  /* d1A */

    lea rdi, [rip + fdn_scat_b]
    vpsubd ymm3, ymm2, [rip + v_fdn_scatd_b]
    vpand ymm3, ymm3, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm5, [rdi + ymm3*4], ymm13
    vmovaps [rdi + rax], ymm1           /* write u1B */
    vmovaps ymm1, ymm5                  /* d1B */

    lea rsi, [rip + q16_tbl2]
    call fx_fdn_q16                     /* ymm0=qA, ymm1=qB */

    /* 7. Post-Scattering Orthonormal Multi-Tap Stereo Extraction */
    vmulps ymm2, ymm0, [rip + v_fdn_tapl_a]
    vfmadd231ps ymm2, ymm1, [rip + v_fdn_tapl_b]
    vextractf128 xmm3, ymm2, 1 ; vaddps xmm2, xmm2, xmm3 ; vhaddps xmm2, xmm2, xmm2 ; vhaddps xmm2, xmm2, xmm2
    vmulps ymm3, ymm0, [rip + v_fdn_tapr_a]
    vfmadd231ps ymm3, ymm1, [rip + v_fdn_tapr_b]
    vextractf128 xmm4, ymm3, 1 ; vaddps xmm3, xmm3, xmm4 ; vhaddps xmm3, xmm3, xmm3 ; vhaddps xmm3, xmm3, xmm3

    /* 8. LR4 Side HPF @ 275 Hz + 1-Pole TPT Mid +3.01 dB LF Shelf @ 330 Hz */
    vaddss xmm7, xmm2, xmm3 ; vmulss xmm7, xmm7, [rip + v_half] /* mid */
    vsubss xmm2, xmm2, xmm3 ; vmulss xmm2, xmm2, [rip + v_half] /* side */

    /* Preserve qA, qB in ymm8, ymm9 across scalar SVF & merge */
    vmovaps ymm8, ymm0
    vmovaps ymm9, ymm1
    vmovaps xmm0, xmm2
    lea rsi, [rip + svf_rev_side275]
    lea rdi, [rip + rev_side_hp1] ; call rev_svf_step_1
    lea rdi, [rip + rev_side_hp2] ; call rev_svf_step_1         /* xmm0 = side_hp2 */

    /* Mid 1-pole TPT +3.01 dB LF shelf @ 330 Hz */
    vmovss xmm1, [rip + rev_mid_lp]
    vsubss xmm2, xmm7, xmm1
    vmulss xmm2, xmm2, [rip + v_rev_gmc]
    vaddss xmm3, xmm2, xmm1             /* lpm */
    vaddss xmm1, xmm3, xmm2             /* sM' */
    vmovss [rip + rev_mid_lp], xmm1
    vfmadd231ss xmm7, xmm3, [rip + v_rev_mcomp]                 /* mid_out */

    vaddss xmm2, xmm7, xmm0             /* late_raw_L = mid_out + side_hp2 */
    vsubss xmm3, xmm7, xmm0             /* late_raw_R = mid_out - side_hp2 */
    vunpcklps xmm1, xmm2, xmm3          /* [late_raw_L, late_raw_R] */

    /* 9. Auto-Sleep Peak Tracker + Stage 2 Merge (NO SF_GDCH dry multiply!) */
    /* out = dry + w48 + 0.11*sh48 + er_out + late_g*late_raw */
    vmovq xmm2, QWORD PTR [rsp + 32]    /* er_out [L, R] */
    vmovq xmm3, QWORD PTR [rsp + 48]    /* running [pkL, pkR] */
    vandps xmm4, xmm1, [rip + v_abs_mask]
    vmaxps xmm3, xmm3, xmm4
    vandps xmm4, xmm2, [rip + v_abs_mask]
    vmaxps xmm3, xmm3, xmm4
    vmovq QWORD PTR [rsp + 48], xmm3

    vbroadcastss xmm3, [rip + rev_late_g]
    vfmadd231ps xmm2, xmm1, xmm3        /* rev_out = er_out + late_g*late_raw */

    vmovq xmm0, QWORD PTR [rsp + 56]    /* clean dry [L, R] */
    vmovss xmm3, [r13 + r10*4]          /* w48_L (ch_delta + dly_wet) */
    vmovss xmm4, [r13 + MIX_BUF_R_OFFSET + r10*4] /* w48_R */
    vunpcklps xmm3, xmm3, xmm4
    vaddps xmm0, xmm0, xmm3             /* dry + w48 */
    vmovss xmm3, [r14 + r10*4]          /* sh48_L */
    vmovss xmm4, [r14 + MIX_BUF_R_OFFSET + r10*4] /* sh48_R */
    vunpcklps xmm3, xmm3, xmm4
    vbroadcastss xmm4, [rip + rev_sh_to_dir] /* 0.11 */
    vfmadd231ps xmm0, xmm3, xmm4        /* + 0.11*sh48 */
    cmp DWORD PTR [rip + fx_hall_only], 0
    je .Lrev_full
    vxorps xmm0, xmm0, xmm0
.Lrev_full:
    vaddps xmm0, xmm0, xmm2             /* + rev_out */
    vmovss [r12 + r10*4], xmm0
    vextractps [r12 + MIX_BUF_R_OFFSET + r10*4], xmm0, 1

    /* 10. Orthonormal Stereo Injection + NaN/Clamp Guard + Split-Bank Write */
    vbroadcastss ymm2, [rsp + 40]       /* diffused xL */
    vbroadcastss ymm3, [rsp + 44]       /* diffused xR */
    vfmadd231ps ymm8, ymm2, [rip + v_fdn_wl_a]
    vfmadd231ps ymm8, ymm3, [rip + v_fdn_wr_a]
    vfmadd231ps ymm9, ymm2, [rip + v_fdn_wl_b]
    vfmadd231ps ymm9, ymm3, [rip + v_fdn_wr_b]

    vbroadcastss ymm4, [rip + fc_8]
    vxorps ymm5, ymm4, [rip + v_sign_mask]

    vcmpordps ymm6, ymm8, ymm8 ; vandps ymm8, ymm8, ymm6
    vminps ymm8, ymm8, ymm4 ; vmaxps ymm8, ymm8, ymm5
    mov eax, r8d ; and eax, FDN_A_MASK ; shl eax, 5
    lea rdi, [rip + fdn_pool_a] ; vmovaps [rdi + rax], ymm8

    vcmpordps ymm6, ymm9, ymm9 ; vandps ymm9, ymm9, ymm6
    vminps ymm9, ymm9, ymm4 ; vmaxps ymm9, ymm9, ymm5
    mov eax, r8d ; shl eax, 5
    lea rdi, [rip + fdn_pool_b] ; vmovaps [rdi + rax], ymm9

    inc r8d ; and r8d, FDN_B_MASK
    inc r10d
    jmp .Lrev_lp

.Lrev_dn:
    mov [rip + fdn_w], r8d
    vmovq xmm0, QWORD PTR [rsp + 48]    /* [pkL, pkR] */
    vshufps xmm1, xmm0, xmm0, 0x01
    vmaxss xmm0, xmm0, xmm1             /* return scalar peak_abs in xmm0 */
    vzeroupper
    mov rsp, rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* void fx_merge_norev(                                               */
/*     rdi = float *mix_lr,        // [L[0..95], R[0..95]] (+384 B)   */
/*     rsi = const float *w48_lr,  // [W48L, W48R] (ch_delta+dly_wet) */
/*     rdx = const float *sh48_lr, // [SH48L, SH48R] (48k shimmer)    */
/*     ecx = int n_frames          // N <= 96 (mult of 8)             */
/* )                                                                  */
/* Fast AVX2 bypass merge when fx_rev_act == 0 (replaces .Lno_rev48): */
/*   mix_lr = dry + w48_lr + 0.11 * sh48_lr (NO SF_GDCH dry multiply!)*/
/* ------------------------------------------------------------------ */
fx_merge_norev:
    vbroadcastss ymm2, [rip + rev_sh_to_dir] /* 0.11 */
    xor eax, eax
.Lmn_lp:
    cmp eax, ecx
    jae .Lmn_dn
    vmovups ymm0, [rdi + rax*4]
    vaddps ymm0, ymm0, [rsi + rax*4]
    vfmadd231ps ymm0, ymm2, [rdx + rax*4]
    vmovups [rdi + rax*4], ymm0

    vmovups ymm1, [rdi + MIX_BUF_R_OFFSET + rax*4]
    vaddps ymm1, ymm1, [rsi + MIX_BUF_R_OFFSET + rax*4]
    vfmadd231ps ymm1, ymm2, [rdx + MIX_BUF_R_OFFSET + rax*4]
    vmovups [rdi + MIX_BUF_R_OFFSET + rax*4], ymm1

    add eax, 8
    jmp .Lmn_lp
.Lmn_dn:
    vzeroupper
    ret

/* ================================================================== */
/* Stage 3 & Stage 4 Routines (Mastering Console & Noise-Shaped TPDF) */
/* ================================================================== */
/* ------------------------------------------------------------------ */
/* fx_master_init()                                                    */
/* Zeroes master bus state & telemetry, initializes unity ADAA1/lim    */
/* state and deterministic 8-lane AVX2 TPDF dither LCG seeds.          */
/* Preserves: rbx, rbp, r12..r15. Clobbers: rax, rcx, rdx, rdi, r8, r9 */
/* ------------------------------------------------------------------ */
fx_master_init:
    /* Zero 800 B master bus .bss state */
    lea rdi, [rip + m_master_zero_start]
    xor eax, eax
    mov ecx, (m_master_zero_end - m_master_zero_start) / 4
    rep stosd

    /* Zero UI telemetry (idempotent when called from dsp_fx_init) */
    lea rdi, [rip + fx_scope_l]
    mov ecx, (FX_SCOPE_LEN * 2) / 4
    rep stosd
    mov DWORD PTR [rip + fx_scope_pos], 0
    mov DWORD PTR [rip + fx_peak_l], 0
    mov DWORD PTR [rip + fx_peak_r], 0

    /* ADAA1 r_prev = [1.0, 1.0] & dual-stage limiter unity gain = 1.0 */
    mov eax, 0x3F800000
    mov [rip + m_sat_rprev], eax
    mov [rip + m_sat_rprev + 4], eax
    mov [rip + m_lim_g], eax
    mov [rip + m_lim_gs], eax

    /* Deterministic 8-lane AVX2 TPDF dither seeds (byte-identical renders) */
    lea r8, [rip + fx_dither_l]
    lea r9, [rip + fx_dither_r]
    mov eax, 0x9E3779B9
    mov edx, 0x517CC1B7
    xor ecx, ecx
.Lmi_dith:
    mov [r8 + rcx*4], eax
    mov [r9 + rcx*4], edx
    add eax, 0x11111112
    add edx, 0x22222224
    inc ecx
    cmp ecx, 8
    jb .Lmi_dith
    ret

/* ------------------------------------------------------------------ */
/* fx_render_master_stage34                                            */
/* In:  r12  = out_s16_stereo (int16_t*, interleaved L/R)              */
/*      r13d = frames (multiple of 8, <= MIX_BUF_FRAMES = 96)          */
/*      r14  = mix_buf (float*, L at [r14], R at [r14+384])            */
/* Out: mix_buf overwritten with Stage 3 float32 output;               */
/*      out_s16_stereo written with Stage 4 noise-shaped S16LE;        */
/*      fx_scope_l, fx_scope_pos, fx_peak_l, fx_peak_r updated.        */
/* Preserves: rbx, rbp, r12..r15, rsp.                                 */
/* ------------------------------------------------------------------ */
fx_render_master_stage34:
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -32
    sub rsp, 128                        /* 32B-aligned Stage 4 scratch [rsp+0..127] */

    test r13d, r13d
    jz .Lm_ret

    /* ======== STAGE 3A: 8-wide NaN/Inf Guard, Sub HPF, M/S Console & 4-Band EQ ======== */
    vbroadcastss ymm4, [rip + fc_8]
    vxorps ymm5, ymm4, [rip + v_sign_mask]
    xor ecx, ecx
.Lcl_lp:
    vmovups ymm0, [r14 + rcx*4]
    vmovups ymm1, [r14 + MIX_BUF_R_OFFSET + rcx*4]
    vcmpordps ymm2, ymm0, ymm0 ; vandps ymm0, ymm0, ymm2
    vcmpordps ymm2, ymm1, ymm1 ; vandps ymm1, ymm1, ymm2
    vminps ymm0, ymm0, ymm4 ; vmaxps ymm0, ymm0, ymm5
    vminps ymm1, ymm1, ymm4 ; vmaxps ymm1, ymm1, ymm5
    vmovups [r14 + rcx*4], ymm0
    vmovups [r14 + MIX_BUF_R_OFFSET + rcx*4], ymm1
    add ecx, 8
    cmp ecx, r13d
    jb .Lcl_lp

    /* 1. sub_hp25 (25 Hz BW2 HPF) */
    lea rdi, [rip + m_sub_hp]  ; lea rsi, [rip + svf_sub_hp25]  ; call .Lsvf_blk_lr

    /* 2. M/S Spatial Console: 8-wide (L,R)->(M,S), LR4 side_hp185 + side_air on S, 8-wide (M,S)->(L,R) */
    vmovaps ymm4, [rip + v_half]
    xor ecx, ecx
.Lms_enc:
    vmovups ymm0, [r14 + rcx*4]
    vmovups ymm1, [r14 + MIX_BUF_R_OFFSET + rcx*4]
    vaddps ymm2, ymm0, ymm1 ; vmulps ymm2, ymm2, ymm4          /* M */
    vsubps ymm3, ymm0, ymm1 ; vmulps ymm3, ymm3, ymm4          /* S */
    vmovups [r14 + rcx*4], ymm2
    vmovups [r14 + MIX_BUF_R_OFFSET + rcx*4], ymm3
    add ecx, 8
    cmp ecx, r13d
    jb .Lms_enc

    cmp QWORD PTR [rip + fx_room_lock], 0   /* ensemble parts keep a low side: a seat left of centre must stay there */
    jne .Lside_low
    lea rdi, [rip + m_side_hp]  ; lea rsi, [rip + svf_side_hp185] ; call .Lsvf_blk_r
    lea rdi, [rip + m_side_hp2] ; lea rsi, [rip + svf_side_hp185] ; call .Lsvf_blk_r
.Lside_low:
    lea rdi, [rip + m_side_air] ; lea rsi, [rip + svf_side_air]   ; call .Lsvf_blk_r

    xor ecx, ecx
.Lms_dec:
    vmovups ymm0, [r14 + rcx*4]                                /* M */
    vmovups ymm1, [r14 + MIX_BUF_R_OFFSET + rcx*4]             /* S */
    vaddps ymm2, ymm0, ymm1                                    /* L = M + S */
    vsubps ymm3, ymm0, ymm1                                    /* R = M - S */
    vmovups [r14 + rcx*4], ymm2
    vmovups [r14 + MIX_BUF_R_OFFSET + rcx*4], ymm3
    add ecx, 8
    cmp ecx, r13d
    jb .Lms_dec

    /* 3. 4-Band Abbey Road / Sterling Sound Mastering EQ */
    lea rdi, [rip + m_low_warm] ; lea rsi, [rip + svf_low_warm]  ; call .Lsvf_blk_lr
    lea rdi, [rip + m_mud]      ; lea rsi, [rip + svf_mud_320]   ; call .Lsvf_blk_lr
    lea rdi, [rip + m_silk]     ; lea rsi, [rip + svf_silk_3800] ; call .Lsvf_blk_lr
    lea rdi, [rip + m_air]      ; lea rsi, [rip + svf_air_9500]  ; call .Lsvf_blk_lr

    /* ======== STAGE 3B: ADAA1 + Thiran AP + 250 Hz LF Iron-Core Xfmr + 10 Hz DC Servo ======== */
    /* All 5 stereo state pairs + constants stay in XMM registers for the full block! */
    vmovq xmm8,  QWORD PTR [rip + m_sat_xprev]
    vmovq xmm9,  QWORD PTR [rip + m_sat_rprev]
    vmovq xmm10, QWORD PTR [rip + m_sat_ap]
    vmovq xmm11, QWORD PTR [rip + m_sat_phi]
    vmovq xmm12, QWORD PTR [rip + m_sat_dc]
    vbroadcastss xmm13, [rip + mc_third]
    vbroadcastss xmm14, [rip + mc_sat_g2]
    vmovaps xmm15, [rip + v_one]
    xor ecx, ecx
.Lsat_lp:
    vmovss xmm0, [r14 + rcx*4]
    vinsertps xmm0, xmm0, [r14 + MIX_BUF_R_OFFSET + rcx*4], 0x10 /* [xL, xR, 0, 0] */

    /* Lossless 0.5-sample Thiran Allpass linear bypass: y_ap = x_prev + (1/3)*(x - ap_prev) */
    vsubps xmm3, xmm0, xmm10
    vfmadd213ps xmm3, xmm13, xmm8
    vmovaps xmm10, xmm3

    /* Singularity-free ADAA1: r = sqrt(1 + g^2 * x^2) >= 1.0 */
    vmulps xmm4, xmm0, xmm0
    vfmadd213ps xmm4, xmm14, xmm15
    vsqrtps xmm4, xmm4

    vaddps xmm1, xmm0, xmm8                     /* x + x_prev */
    vaddps xmm2, xmm4, xmm9                     /* r + r_prev >= 2.0 */
    vmovaps xmm8, xmm0
    vmovaps xmm9, xmm4

    /* 250 Hz LF Iron-Core Transformer flux -> bounded H2 warmth */
    vsubps xmm5, xmm0, xmm11
    vbroadcastss xmm6, [rip + mc_xfmr_a]
    vfmadd231ps xmm11, xmm5, xmm6
    vmulps xmm5, xmm11, xmm11                   /* phi^2 */
    vmovaps xmm7, [rip + v_half]
    vfmadd213ps xmm7, xmm5, xmm15               /* 1 + 0.5*phi^2 >= 1.0 */

    /* Single packed 4-lane vdivps for BOTH stereo ADAA1 & stereo iron-core xfmr */
    vmovlhps xmm1, xmm1, xmm5                   /* [x+xp L, R, phi2 L, R] */
    vmovlhps xmm2, xmm2, xmm7                   /* [r+rp L, R, 1+.5*phi2 L, R] */
    vdivps   xmm4, xmm1, xmm2                   /* [y_adaa L, R, xfmr L, R] */

    vmovhlps xmm5, xmm4, xmm4                   /* [xfmr L, R, xfmr L, R] */
    vfnmadd231ps xmm4, xmm1, [rip + v_half]     /* h_adaa = y_adaa - 0.5*(x + xp) */
    vaddps   xmm4, xmm3, xmm4                   /* y_ap + h_adaa */
    vbroadcastss xmm6, [rip + mc_xfmr_k2]
    vfmadd231ps xmm4, xmm5, xmm6                /* + k2 * xfmr */

    /* 10 Hz DC Servo */
    vsubps xmm3, xmm4, xmm12
    vbroadcastss xmm6, [rip + mc_sat_dc]
    vfmadd231ps xmm12, xmm3, xmm6
    vsubps xmm0, xmm4, xmm12

    vmovss [r14 + rcx*4], xmm0
    vextractps [r14 + MIX_BUF_R_OFFSET + rcx*4], xmm0, 1
    inc ecx
    cmp ecx, r13d
    jb .Lsat_lp

    vmovq QWORD PTR [rip + m_sat_xprev], xmm8
    vmovq QWORD PTR [rip + m_sat_rprev], xmm9
    vmovq QWORD PTR [rip + m_sat_ap], xmm10
    vmovq QWORD PTR [rip + m_sat_phi], xmm11
    vmovq QWORD PTR [rip + m_sat_dc], xmm12

    /* 5. ult_lp19k (19 kHz BW2 LPF) */
    lea rdi, [rip + m_ult_lp] ; lea rsi, [rip + svf_ult_lp19k] ; call .Lsvf_blk_lr

    /* ======== STAGE 3C: 120 Hz TPT 1-Pole SC-HPF + Dual-Stage Log2 Glue Compressor ======== */
    vmovq xmm10, QWORD PTR [rip + m_gl_schp]
    vbroadcastss xmm11, [rip + mc_sc_g]
    vmovss xmm12, [rip + m_gl_grf]
    vmovss xmm13, [rip + m_gl_grs]
    vmovss xmm15, [rip + m_gl_ms]
    vmovss xmm7,  [rip + mc_gl_hw]
    vxorps xmm8,  xmm7, [rip + v_sign_mask]
    xor r10d, r10d
.Lgl_lp:
    vmovss xmm9, [r14 + r10*4]
    vinsertps xmm9, xmm9, [r14 + MIX_BUF_R_OFFSET + r10*4], 0x10

    /* 120 Hz TPT 1-pole Sidechain HPF (audio xmm9 phase-untouched!) */
    vsubps xmm2, xmm9, xmm10
    vmulps xmm2, xmm2, xmm11                    /* v = G*(x - s) */
    vaddps xmm3, xmm2, xmm10                    /* y_lp = v + s */
    vaddps xmm10, xmm3, xmm2                    /* s_next = y_lp + v */
    vsubps xmm1, xmm9, xmm3                     /* x_sc = x - y_lp */

    vmulps xmm1, xmm1, xmm1
    vshufps xmm2, xmm1, xmm1, 0x01 ; vaddss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rip + v_half]
    vsubss xmm1, xmm1, xmm15 ; vfmadd231ss xmm15, xmm1, [rip + mc_ms_a]
    vmaxss xmm1, xmm15, [rip + fc_1e_12]
    vmovd eax, xmm1 ; mov ecx, eax ; shr ecx, 23 ; sub ecx, 127
    and eax, 0x007FFFFF ; or eax, 0x3F800000 ; vmovd xmm2, eax
    vcvtsi2ss xmm3, xmm3, ecx
    vmovss xmm4, [rip + mc_l2_c2] ; vfmadd213ss xmm4, xmm2, [rip + mc_l2_c1]
    vfmadd213ss xmm4, xmm2, [rip + mc_l2_c0] ; vaddss xmm4, xmm4, xmm3
    vaddss xmm4, xmm4, [rip + mc_gl_thr]
    vxorps xmm0, xmm0, xmm0
    vucomiss xmm4, xmm8 ; jbe .Lgl_done
    vucomiss xmm4, xmm7 ; jae .Lgl_hi
    vaddss xmm0, xmm4, xmm7 ; vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, [rip + mc_gl_ksc]
    jmp .Lgl_done
.Lgl_hi:
    vmulss xmm0, xmm4, [rip + mc_gl_n025]
.Lgl_done:
    vmovss xmm2, [rip + mc_gl_fr] ; vucomiss xmm0, xmm12 ; jae .Lgl_f1 ; vmovss xmm2, [rip + mc_gl_fa]
.Lgl_f1:
    vsubss xmm3, xmm0, xmm12 ; vfmadd231ss xmm12, xmm3, xmm2
    vmovss xmm2, [rip + mc_gl_sr] ; vucomiss xmm0, xmm13 ; jae .Lgl_s1 ; vmovss xmm2, [rip + mc_gl_sa]
.Lgl_s1:
    vsubss xmm3, xmm0, xmm13 ; vfmadd231ss xmm13, xmm3, xmm2
    vminss xmm0, xmm12, xmm13
    vmaxss xmm0, xmm0, [rip + mc_gl_n6]
    vxorps xmm1, xmm1, xmm1 ; vminss xmm0, xmm0, xmm1
    vroundss xmm1, xmm0, xmm0, 9 ; vcvttss2si eax, xmm1 ; vsubss xmm2, xmm0, xmm1
    vmovss xmm3, [rip + mc_e2_c3] ; vfmadd213ss xmm3, xmm2, [rip + mc_e2_c2]
    vfmadd213ss xmm3, xmm2, [rip + mc_e2_c1] ; vfmadd213ss xmm3, xmm2, [rip + v_one]
    add eax, 127 ; shl eax, 23 ; vmovd xmm4, eax ; vmulss xmm3, xmm3, xmm4
    vmulss xmm3, xmm3, [rip + mc_gl_mkup]
    vbroadcastss xmm3, xmm3 ; vmulps xmm9, xmm9, xmm3

    vmovss [r14 + r10*4], xmm9
    vextractps [r14 + MIX_BUF_R_OFFSET + r10*4], xmm9, 1
    inc r10d
    cmp r10d, r13d
    jb .Lgl_lp

    vmovq QWORD PTR [rip + m_gl_schp], xmm10
    vmovss [rip + m_gl_grf], xmm12
    vmovss [rip + m_gl_grs], xmm13
    vmovss [rip + m_gl_ms], xmm15

    /* ======== STAGE 3D: 48-Tap BS.1770-4 (256-bit In-Register!) + 32-Samp Peak-Hold Limiter + C2 ======== */
    mov r8d, [rip + m_lim_w]
    lea r9,  [rip + bs1770_taps]
    lea rdi, [rip + m_pk_ring]
    lea rsi, [rip + lim_buf_l]
    lea r11, [rip + lim_buf_r]
    vmovaps ymm10, [rip + m_tp_lr]              /* [L0..3 | R0..3] */
    vmovaps ymm11, [rip + m_tp_lr + 32]         /* [L4..7 | R4..7] */
    vmovaps ymm12, [rip + m_tp_lr + 64]         /* [L8..11 | R8..11] */
    vmovss  xmm13, [rip + m_lim_gs]
    vmovss  xmm14, [rip + m_lim_g]
    vmovaps ymm15, [rip + v_abs_mask]
    xor r10d, r10d
.Llim_lp:
    vmovss xmm9, [r14 + r10*4]
    vinsertps xmm9, xmm9, [r14 + MIX_BUF_R_OFFSET + r10*4], 0x10

    /* Shift 12-tap stereo BS.1770-4 history IN REGISTERS (zero memory ops, zero STLF!) */
    vpalignr ymm12, ymm12, ymm11, 12            /* [L7..10 | R7..10] */
    vpalignr ymm11, ymm11, ymm10, 12            /* [L3..6  | R3..6 ] */
    vpslldq  ymm10, ymm10, 4                    /* [0, L0..2 | 0, R0..2] */
    vshufps  xmm0, xmm9, xmm9, 0x55             /* [R_new x4] */
    vinsertf128 ymm0, ymm9, xmm0, 1             /* [L_new, ... | R_new, ...] */
    vblendps ymm10, ymm10, ymm0, 0x11           /* [L_new, L0..2 | R_new, R0..2] */

    /* Exact 48-tap (4-phase x 12-tap) stereo BS.1770-4 FIR: 4 parallel 256-bit FMA chains! */
    vbroadcastf128 ymm4, [r9 +   0] ; vpermilps ymm3, ymm10, 0x00 ; vmulps      ymm0, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 +  16] ; vpermilps ymm3, ymm10, 0x55 ; vmulps      ymm1, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 +  32] ; vpermilps ymm3, ymm10, 0xAA ; vmulps      ymm2, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 +  48] ; vpermilps ymm3, ymm10, 0xFF ; vmulps      ymm5, ymm3, ymm4

    vbroadcastf128 ymm4, [r9 +  64] ; vpermilps ymm3, ymm11, 0x00 ; vfmadd231ps ymm0, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 +  80] ; vpermilps ymm3, ymm11, 0x55 ; vfmadd231ps ymm1, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 +  96] ; vpermilps ymm3, ymm11, 0xAA ; vfmadd231ps ymm2, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 + 112] ; vpermilps ymm3, ymm11, 0xFF ; vfmadd231ps ymm5, ymm3, ymm4

    vbroadcastf128 ymm4, [r9 + 128] ; vpermilps ymm3, ymm12, 0x00 ; vfmadd231ps ymm0, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 + 144] ; vpermilps ymm3, ymm12, 0x55 ; vfmadd231ps ymm1, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 + 160] ; vpermilps ymm3, ymm12, 0xAA ; vfmadd231ps ymm2, ymm3, ymm4
    vbroadcastf128 ymm4, [r9 + 176] ; vpermilps ymm3, ymm12, 0xFF ; vfmadd231ps ymm5, ymm3, ymm4

    vaddps ymm0, ymm0, ymm1
    vaddps ymm2, ymm2, ymm5
    vaddps ymm0, ymm0, ymm2                     /* [p0..3_L | p0..3_R] */
    vpermilps ymm1, ymm11, 0xA5                 /* [L5, L5, L6, L6 | R5, R5, R6, R6] */
    vandps ymm0, ymm0, ymm15
    vandps ymm1, ymm1, ymm15
    vmaxps ymm0, ymm0, ymm1
    vextractf128 xmm1, ymm0, 1
    vmaxps xmm0, xmm0, xmm1
    vmovhlps xmm1, xmm0, xmm0
    vmaxps xmm0, xmm0, xmm1
    vshufps xmm1, xmm0, xmm0, 0x01
    vmaxss xmm7, xmm0, xmm1                     /* stereo BS.1770-4 true peak */

    /* STLF-free 32-byte aligned update + 32-sample sliding-window max over m_pk_ring[0..31] */
    mov eax, r8d ; shr eax, 3 ; shl eax, 5      /* chunk byte offset: (r8 >> 3) * 32 */
    mov ecx, r8d ; and ecx, 7                   /* lane index 0..7 */
    vmovd xmm2, ecx ; vpbroadcastd ymm2, xmm2
    vpcmpeqd ymm2, ymm2, [rip + v_lane07_i]
    vbroadcastss ymm1, xmm7
    vmovaps ymm0, [rdi + rax]
    vblendvps ymm0, ymm0, ymm1, ymm2
    vmovaps [rdi + rax], ymm0
    vmaxps  ymm0, ymm0, [rdi]
    vmaxps  ymm0, ymm0, [rdi + 32]
    vmaxps  ymm0, ymm0, [rdi + 64]
    vmaxps  ymm0, ymm0, [rdi + 96]
    vextractf128 xmm1, ymm0, 1
    vmaxps  xmm0, xmm0, xmm1
    vmovhlps xmm1, xmm0, xmm0
    vmaxps  xmm0, xmm0, xmm1
    vshufps xmm1, xmm0, xmm0, 0x01
    vmaxss  xmm7, xmm0, xmm1

    vmovss xmm1, [rip + v_one]
    vmovss xmm2, [rip + mc_lim_th]
    vucomiss xmm7, xmm2 ; jbe .Llim_tgt
    vdivss xmm1, xmm2, xmm7
.Llim_tgt:
    /* Fast lookahead stage (xmm14): att=0.25, rel=55ms */
    vmovss xmm2, [rip + mc_lim_relf]
    vucomiss xmm1, xmm14 ; jae .Llim_f ; vmovss xmm2, [rip + mc_lim_att]
.Llim_f:
    vsubss xmm3, xmm1, xmm14 ; vfmadd231ss xmm14, xmm3, xmm2
    /* Slow program-hold stage (xmm13): att=15ms (mc_gl_fa), rel=250ms */
    vmovss xmm2, [rip + mc_lim_rels]
    vucomiss xmm1, xmm13 ; jae .Llim_s ; vmovss xmm2, [rip + mc_gl_fa]
.Llim_s:
    vsubss xmm3, xmm1, xmm13 ; vfmadd231ss xmm13, xmm3, xmm2
    vminss xmm7, xmm14, xmm13                   /* g_lim = min(g_fast, g_slow) */

    /* Read 32-sample delayed audio & store current */
    vmovss xmm0, [rsi + r8*4]
    vinsertps xmm0, xmm0, [r11 + r8*4], 0x10
    vmovss [rsi + r8*4], xmm9
    vextractps [r11 + r8*4], xmm9, 1
    inc r8d ; and r8d, LIM_MASK
    vbroadcastss xmm1, xmm7 ; vmulps xmm0, xmm0, xmm1

    /* C2 algebraic soft safety ceiling (knee=0.820, ceil=0.885) */
    vandps xmm1, xmm0, xmm15
    vandps xmm2, xmm0, [rip + v_sign_mask]
    vbroadcastss xmm3, [rip + mc_c2_knee]
    vcmpps xmm4, xmm1, xmm3, 14                 /* |x| > 0.820 */
    vsubps xmm5, xmm1, xmm3 ; vbroadcastss xmm6, [rip + mc_c2_ispan] ; vmulps xmm5, xmm5, xmm6
    vmulps xmm6, xmm5, xmm5 ; vaddps xmm6, xmm6, [rip + v_one]
    vrsqrtps xmm7, xmm6
    vmulps xmm8, xmm7, xmm7 ; vmulps xmm8, xmm8, xmm6
    vbroadcastss xmm1, [rip + mc_half_neg] ; vfmadd213ps xmm8, xmm1, [rip + mc_1p5_v]
    vmulps xmm7, xmm7, xmm8
    vmulps xmm5, xmm5, xmm7 ; vbroadcastss xmm6, [rip + mc_c2_span] ; vfmadd213ps xmm5, xmm6, xmm3
    vorps xmm5, xmm5, xmm2
    vblendvps xmm0, xmm0, xmm5, xmm4

    vmovss [r14 + r10*4], xmm0
    vextractps [r14 + MIX_BUF_R_OFFSET + r10*4], xmm0, 1
    inc r10d
    cmp r10d, r13d
    jb .Llim_lp

    mov [rip + m_lim_w], r8d
    vmovaps [rip + m_tp_lr], ymm10
    vmovaps [rip + m_tp_lr + 32], ymm11
    vmovaps [rip + m_tp_lr + 64], ymm12
    vmovss  [rip + m_lim_gs], xmm13
    vmovss  [rip + m_lim_g], xmm14

    /* ======== STAGE 4: Telemetry + 2nd-Order Psychoacoustic Noise-Shaped TPDF -> S16LE ======== */
    vmovq xmm12, QWORD PTR [rip + fx_peak_l]
    vmovdqa ymm13, [rip + fx_dither_l]
    vmovdqa ymm14, [rip + fx_dither_r]
    vmovdqa ymm15, [rip + v_lcg_m]
    vmovdqa ymm11, [rip + v_lcg_a]
    vmovq xmm9,  QWORD PTR [rip + m_dith_e1]
    vmovq xmm10, QWORD PTR [rip + m_dith_e2]
    vbroadcastss xmm8, [rip + m_dith_g]
    mov r8d, [rip + fx_scope_pos]
    lea r9, [rip + fx_scope_l]
    xor ebx, ebx
.Lout_lp:
    cmp ebx, r13d
    jae .Lout_dn
    vmovups ymm0, [r14 + rbx*4]
    vmovups ymm1, [r14 + MIX_BUF_R_OFFSET + rbx*4]

    /* Final NaN/Inf guard + clamp +-1.0 */
    vcmpordps ymm2, ymm0, ymm0 ; vandps ymm0, ymm0, ymm2
    vcmpordps ymm2, ymm1, ymm1 ; vandps ymm1, ymm1, ymm2
    vmovaps ymm4, [rip + v_one] ; vxorps ymm5, ymm4, [rip + v_sign_mask]
    vminps ymm0, ymm0, ymm4 ; vmaxps ymm0, ymm0, ymm5
    vminps ymm1, ymm1, ymm4 ; vmaxps ymm1, ymm1, ymm5

    /* Peak & scope telemetry (100% ABI-identical to v3) */
    vunpcklps xmm2, xmm0, xmm1
    vandps xmm3, xmm2, [rip + v_abs_mask]
    vbroadcastss xmm4, [rip + mc_pk_dec] ; vmulps xmm12, xmm12, xmm4 ; vmaxps xmm12, xmm12, xmm3
    vmulss xmm3, xmm2, [rip + mc_32767] ; vcvtss2si eax, xmm3
    mov [r9 + r8*2], ax ; inc r8d ; and r8d, FX_SCOPE_LEN - 1

    /* Scale 8 stereo samples to LSB units -> aligned stack scratch [rsp+0..63] */
    vbroadcastss ymm6, [rip + mc_32767]
    vmulps ymm0, ymm0, ymm6 ; vmovaps [rsp], ymm0
    vmulps ymm1, ymm1, ymm6 ; vmovaps [rsp + 32], ymm1

    /* Deterministic 8-wide AVX2 TPDF dither in [-1.0, +1.0] LSB -> [rsp+64..127] */
    vbroadcastss ymm7, [rip + mc_i2_24]
    vpmulld ymm13, ymm13, ymm15 ; vpaddd ymm13, ymm13, ymm11 ; vpsrld ymm2, ymm13, 8
    vpmulld ymm13, ymm13, ymm15 ; vpaddd ymm13, ymm13, ymm11 ; vpsrld ymm3, ymm13, 8
    vpsubd ymm2, ymm2, ymm3 ; vcvtdq2ps ymm2, ymm2 ; vmulps ymm2, ymm2, ymm7
    vmovaps [rsp + 64], ymm2

    vpmulld ymm14, ymm14, ymm15 ; vpaddd ymm14, ymm14, ymm11 ; vpsrld ymm2, ymm14, 8
    vpmulld ymm14, ymm14, ymm15 ; vpaddd ymm14, ymm14, ymm11 ; vpsrld ymm3, ymm14, 8
    vpsubd ymm2, ymm2, ymm3 ; vcvtdq2ps ymm2, ymm2 ; vmulps ymm2, ymm2, ymm7
    vmovaps [rsp + 96], ymm2

    /* 8-sample stereo 2nd-order psychoacoustic noise shaper + auto-black gate */
    vbroadcastss xmm6, [rip + mc_ns_c1]         /* +1.140 */
    vbroadcastss xmm7, [rip + mc_ns_c2]         /* -0.420 */
    lea rdi, [r12 + rbx*4]
    xor ecx, ecx
.Lns_lp:
    vmovss xmm0, [rsp + rcx*4]
    vinsertps xmm0, xmm0, [rsp + 32 + rcx*4], 0x10 /* s = [sL, sR, 0, 0] */

    /* Auto-black activity gate with -110/-116 dBFS hysteresis & smooth ~5 ms attack/release */
    vandps xmm1, xmm0, [rip + v_abs_mask]
    vshufps xmm2, xmm1, xmm1, 0x01
    vmaxss xmm1, xmm1, xmm2
    vmovss xmm2, [rip + mc_dith_open]
    vucomiss xmm8, [rip + v_half]
    jb .Lns_chk
    vmovss xmm2, [rip + mc_dith_thr]
.Lns_chk:
    vucomiss xmm1, xmm2
    jae .Lns_act
    vbroadcastss xmm2, [rip + mc_dith_dec]
    vmulps xmm8, xmm8, xmm2
    vucomiss xmm8, [rip + fc_00001]
    jae .Lns_go
    vxorps xmm8, xmm8, xmm8
    jmp .Lns_go
.Lns_act:
    vbroadcastss xmm2, [rip + mc_dith_att]
    vaddps xmm8, xmm8, xmm2
    vminps xmm8, xmm8, [rip + v_one]
.Lns_go:
    /* v = s + c1*e1 + c2*e2 */
    vmovaps xmm1, xmm0
    vfmadd231ps xmm1, xmm9, xmm6
    vfmadd231ps xmm1, xmm10, xmm7

    /* Quantize RNE with gated TPDF dither & strict +-32766 zero-clip clamp */
    vmovss xmm2, [rsp + 64 + rcx*4]
    vinsertps xmm2, xmm2, [rsp + 96 + rcx*4], 0x10
    vfmadd213ps xmm2, xmm8, xmm1                /* v + g_d * d */
    vbroadcastss xmm3, [rip + mc_32766]
    vminps xmm2, xmm2, xmm3
    vxorps xmm3, xmm3, [rip + v_sign_mask]
    vmaxps xmm2, xmm2, xmm3
    vcvtps2dq xmm4, xmm2
    vcvtdq2ps xmm5, xmm4

    /* Update error feedback: e2 = e1; e1 = g_d * (v - y) */
    vmovaps xmm10, xmm9
    vsubps  xmm9, xmm1, xmm5
    vmulps  xmm9, xmm9, xmm8

    /* Pack [int32 L, R] -> [int16 L, R] and write interleaved S16LE */
    vpackssdw xmm4, xmm4, xmm4
    vmovd [rdi + rcx*4], xmm4

    inc ecx
    cmp ecx, 8
    jb .Lns_lp

    add ebx, 8
    jmp .Lout_lp
.Lout_dn:
    mov [rip + fx_scope_pos], r8d
    vmovq QWORD PTR [rip + fx_peak_l], xmm12
    vmovdqa [rip + fx_dither_l], ymm13
    vmovdqa [rip + fx_dither_r], ymm14
    vmovq QWORD PTR [rip + m_dith_e1], xmm9
    vmovq QWORD PTR [rip + m_dith_e2], xmm10
    vmovss [rip + m_dith_g], xmm8

.Lm_ret:
    vzeroupper
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* .Lsvf_blk_lr — Stereo 2-lane SSE Cytomic TPT-SVF block pass         */
/* In:  rdi=state[16], rsi=coeffs[24], r14=mix_buf, r13d=frames (>0)   */
/* Keeps ic1, ic2 and all 6 coefficients in XMM registers for block!   */
/* Clobbers: ecx, xmm0..xmm12. Preserves: rdi, rsi, r12..r15.          */
/* ------------------------------------------------------------------ */
.Lsvf_blk_lr:
    vmovq xmm1, QWORD PTR [rdi]                 /* ic1 = [L, R, 0, 0] */
    vmovq xmm2, QWORD PTR [rdi + 8]             /* ic2 = [L, R, 0, 0] */
    vbroadcastss xmm4, [rsi]                    /* a1 */
    vbroadcastss xmm5, [rsi + 4]                /* a2 */
    vbroadcastss xmm6, [rsi + 8]                /* a3 */
    vbroadcastss xmm7, [rsi + 12]               /* m0 */
    vbroadcastss xmm8, [rsi + 16]               /* m1 */
    vbroadcastss xmm9, [rsi + 20]               /* m2 */
    xor ecx, ecx
.Lsvf_lr_lp:
    vmovss xmm0, [r14 + rcx*4]
    vinsertps xmm0, xmm0, [r14 + MIX_BUF_R_OFFSET + rcx*4], 0x10
    vsubps xmm3, xmm0, xmm2                     /* v3 = x - ic2 */
    vmulps xmm10, xmm4, xmm1
    vfmadd231ps xmm10, xmm5, xmm3               /* v1 = a1*ic1 + a2*v3 */
    vmulps xmm11, xmm5, xmm1
    vfmadd231ps xmm11, xmm6, xmm3               /* d2 = a2*ic1 + a3*v3 */
    vaddps xmm12, xmm11, xmm2                   /* v2 = ic2 + d2 */
    vaddps xmm11, xmm12, xmm11                  /* ic2' = v2 + d2 = 2*v2 - ic2 */
    vaddps xmm2, xmm10, xmm10
    vsubps xmm1, xmm2, xmm1                     /* ic1' = 2*v1 - ic1 */
    vmovaps xmm2, xmm11
    vmulps xmm0, xmm0, xmm7
    vfmadd231ps xmm0, xmm10, xmm8
    vfmadd231ps xmm0, xmm12, xmm9
    vmovss [r14 + rcx*4], xmm0
    vextractps [r14 + MIX_BUF_R_OFFSET + rcx*4], xmm0, 1
    inc ecx
    cmp ecx, r13d
    jb .Lsvf_lr_lp
    vmovq QWORD PTR [rdi], xmm1
    vmovq QWORD PTR [rdi + 8], xmm2
    ret

/* ------------------------------------------------------------------ */
/* .Lsvf_blk_r — Mono scalar Cytomic TPT-SVF block pass on mix_buf R   */
/* (Used for M/S Side channel: side_hp185 x2 and side_air)             */
/* In:  rdi=state[16] (uses lane 0), rsi=coeffs[24], r14=mix_buf, r13d */
/* ------------------------------------------------------------------ */
.Lsvf_blk_r:
    vmovss xmm1, [rdi]                          /* ic1_S */
    vmovss xmm2, [rdi + 8]                      /* ic2_S */
    vmovss xmm4, [rsi]                          /* a1 */
    vmovss xmm5, [rsi + 4]                      /* a2 */
    vmovss xmm6, [rsi + 8]                      /* a3 */
    vmovss xmm7, [rsi + 12]                     /* m0 */
    vmovss xmm8, [rsi + 16]                     /* m1 */
    vmovss xmm9, [rsi + 20]                     /* m2 */
    xor ecx, ecx
.Lsvf_r_lp:
    vmovss xmm0, [r14 + MIX_BUF_R_OFFSET + rcx*4]
    vsubss xmm3, xmm0, xmm2                     /* v3 */
    vmulss xmm10, xmm4, xmm1
    vfmadd231ss xmm10, xmm5, xmm3               /* v1 */
    vmulss xmm11, xmm5, xmm1
    vfmadd231ss xmm11, xmm6, xmm3               /* d2 */
    vaddss xmm12, xmm11, xmm2                   /* v2 */
    vaddss xmm11, xmm12, xmm11                  /* ic2' */
    vaddss xmm2, xmm10, xmm10
    vsubss xmm1, xmm2, xmm1                     /* ic1' */
    vmovaps xmm2, xmm11
    vmulss xmm0, xmm0, xmm7
    vfmadd231ss xmm0, xmm10, xmm8
    vfmadd231ss xmm0, xmm12, xmm9
    vmovss [r14 + MIX_BUF_R_OFFSET + rcx*4], xmm0
    inc ecx
    cmp ecx, r13d
    jb .Lsvf_r_lp
    vmovss [rdi], xmm1
    vmovss [rdi + 8], xmm2
    ret

.section .note.GNU-stack,"",@progbits
