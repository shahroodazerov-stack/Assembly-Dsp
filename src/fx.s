/*
 * CELLULOID 86 v3 — Hyperrealistic AVX2 + FMA Spatial FX & Hollywood Master Bus (Chunk 0).
 * Pure x86-64 assembly, zero libc, 100% deterministic float32 signal path:
 *   - 24 kHz float32 bus (19-tap Blackman Half-Band FIR 48k<->24k):
 *       * 6-tap staggered Solina Ensemble Chorus (dual-rate sine drift, Hermite4,
 *         per-sample delay ramp, 135 Hz wet HPF, 8.5 kHz BBD LPF, const-power blend)
 *       * True Stereo Ping-Pong Tape Delay (1.0 s, 110/180 Hz LF cut, dual-pole HF LP,
 *         even+odd Pade sat + 18 Hz DC block, wow/flutter, attack ducking, capstan slew)
 *       * Grain-Free Octave Shimmer (260 Hz HP, 4-pole BW2 AA @ 4.2 kHz, 85.3 ms
 *         dual-grain Hann OLA, 90-deg L/R stagger, +-3c detune, Hermite4, BW2 LP @ 7.2 kHz)
 *   - 48 kHz float32 Scoring-Stage Reverb:
 *       * 16-tap Abbey-Road/AIR Early Reflections (6.5 kHz air LP)
 *       * Shared 12..38 ms pre-delay (+1.48 ms R offset) + 110 Hz input HPF
 *       * 4-stage stereo Schroeder allpass diffuser
 *       * Interleaved 8-line mutually-prime FDN (vgatherdps Hermite4, per-sample
 *         sine mod ramp, Jot per-line damping from T60 & hf_ratio, 15 Hz DC block,
 *         orthogonal sign-flipped rotated Hadamard Q, unit-norm inject/extract)
 *   - 48 kHz float32 Master Bus & TPDF Output:
 *       * NaN/Inf guard, Cytomic TPT-SVFs (sub_hp25, M/S side_hp140+side_air2k8,
 *         mud_350, silk_3800, air_9500)
 *       * Transformer/tape saturation + 10 Hz DC servo + ult_lp19k
 *       * Program-dependent log2 soft-knee glue compressor (-14 dBFS, 2:1, +1.5 dB)
 *       * 32-sample Kaiser true-peak lookahead limiter + C2 ceiling (-1.21 dBFS)
 *       * Deterministic AVX2 TPDF dither -> unbiased round-to-nearest-even S16LE
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* Pool dimensions (float32 elements) */
.equ CH_LEN,      720
.equ CH_STRIDE,   736           /* 16-sample wrap mirror */
.equ DLY_LEN,     24000         /* 1.000 s @ 24 kHz */
.equ DLY_STRIDE,  24016         /* 16-sample wrap mirror */
.equ SHIM_LEN,    4096
.equ SHIM_MASK,   4095
.equ SHIM_STRIDE, 4112          /* 16-sample wrap mirror */
.equ SHIM_GRAIN,  2048          /* 85.33 ms @ 24 kHz */
.equ PRE_LEN,     4096          /* 85.33 ms @ 48 kHz */
.equ PRE_MASK,    4095
.equ FDN_LEN,     4096          /* pow2 interleaved [4096][8] */
.equ FDN_MASK,    4095
.equ AP_FLOATS,   4096          /* (256+256+512+1024)*2 = 16384 B */
.equ LIM_LA,      32
.equ LIM_MASK,    31

/* fx_p_tgt / fx_p_cur offsets (float32) */
.equ FP_REV_MIX,  0
.equ FP_DLY_MIX,  4
.equ FP_CH_MIX,   8
.equ FP_SH_MIX,   12
.equ FP_HF_RAT,   16
.equ FP_T60,      20
.equ FP_DLY_FB,   24
.equ FP_DLY_LP,   28
.equ FP_PRED_L,   32
.equ FP_DLY_BASE, 36
.equ FP_DLY_HPA,  40
.equ FP_BYTES,    48

/* ================================================================== */
/* Read-Only Exact Float32 Constants & Tables                          */
/* ================================================================== */
.section .rodata
.balign 32
v_fdn_primes: .float 1409.0, 1811.0, 2039.0, 2477.0, 2657.0, 3169.0, 3457.0, 3803.0
v_fdn_inc96:  .long 0x39B24207, 0x39F12C28, 0x3A180B24, 0x3A41FC8F, 0x3A61719F, 0x3A85B185, 0x3A9FE868, 0x3ABF5D79
v_fdn_ph0:    .float 0.00, 0.37, 0.71, 0.19, 0.53, 0.89, 0.11, 0.67
v_fdn_din:    .long 0, 0x80000000, 0x80000000, 0, 0x80000000, 0, 0x80000000, 0
v_fdn_scc:    .long 0, 0, 0x80000000, 0x80000000, 0, 0, 0x80000000, 0x80000000
v_fdn_sf0:    .long 0, 0, 0, 0, 0x80000000, 0x80000000, 0x80000000, 0x80000000
v_fdn_dout:   .long 0, 0, 0x80000000, 0, 0, 0x80000000, 0x80000000, 0
v_fdn_rot1:   .long 1, 2, 3, 4, 5, 6, 7, 0
v_fdn_wl:     .long 0x3EB504F3, 0xBEB504F3, 0x3EB504F3, 0xBEB504F3, 0xBEB504F3, 0x3EB504F3, 0xBEB504F3, 0x3EB504F3
v_fdn_wr:     .long 0x3EB504F3, 0x3EB504F3, 0xBEB504F3, 0xBEB504F3, 0xBEB504F3, 0xBEB504F3, 0x3EB504F3, 0x3EB504F3
v_fdn_tap_l:  .long 0x3EB504F3, 0xBEB504F3, 0x3EB504F3, 0xBEB504F3, 0x3EB504F3, 0xBEB504F3, 0x3EB504F3, 0xBEB504F3
v_fdn_tap_r:  .long 0x3EB504F3, 0x3EB504F3, 0xBEB504F3, 0xBEB504F3, 0x3EB504F3, 0x3EB504F3, 0xBEB504F3, 0xBEB504F3
v_fdn_lane:   .long 0, 1, 2, 3, 4, 5, 6, 7
v_fdn_mask:   .long 4095, 4095, 4095, 4095, 4095, 4095, 4095, 4095
v_fdn_k:      .long 0xB916E6F8  /* -3 * ln(10) / 48000 */
v_is8:        .long 0x3EB504F3  /* 1 / sqrt(8) */
v_fdn_mod_a:  .float 13.0
v_fdn_dc15:   .long 0x3B008DAB  /* 1 - exp(-2*pi*15/48000) */
v_in_hp110:   .long 0x3C6A38EB  /* 1 - exp(-2*pi*110/48000) */
v_er_lp65:    .long 0x3F12ACAE  /* 1 - exp(-2*pi*6500/48000) */
v_n10:        .float -10.0
v_exp_1_16:   .float 0.0625
v_exp_c2:     .float 0.5
v_exp_c3:     .long 0x3E2AAAAB  /* 1/6 */
v_exp_c4:     .long 0x3D2AAAAB  /* 1/24 */
v_exp_c5:     .long 0x3C088889  /* 1/120 */

/* 19-tap Blackman Half-Band FIR (M=5 symmetric around 0.5) */
hb_taps:      .long 0x3E9C9024, 0xBD95D207, 0x3CB1645A, 0xBB972291, 0x39AA8A13
/* Pre-scaled 2*c for 1:2 zero-stuff upsampler (sum of 4*c = 1.0) */
hb_up_taps:   .float 0.61157441, -0.14630901, 0.043308594, -0.00922455, 0.000650556

/* 6-tap Solina Ensemble base delays (24 kHz) & dual-rate LFOs */
.balign 32
ch_base_d:    .float 218.4, 319.2, 448.8, 256.8, 362.4, 501.6, 0.0, 0.0
ch_ph_ofs:    .long 0x00000000, 0x3EAAAAAB, 0x3F2AAAAB, 0x3E2AAAAB, 0x3F000000, 0x3F555555, 0, 0
ch_lfo_inc_s: .long 0x3A180B24, 0x3A22877F /* 0.29, 0.31 Hz @ 500 Hz */
ch_lfo_inc_f: .long 0x3ABA1F4B, 0x3AAFA2F0 /* 0.71, 0.67 Hz @ 500 Hz */
ch_mod_s:     .float 52.8       /* +-2.20 ms @ 24 kHz */
ch_mod_f:     .float 7.68       /* +-0.32 ms @ 24 kHz */
ch_norm:      .float 0.57735027 /* 1/sqrt(3) */
ch_hp135:     .long 0x3D0E3C7C  /* 135 Hz @ 24 kHz */
ch_lp8500:    .long 0x3F6457C8  /* 8.5 kHz @ 24 kHz */
fc_pi_qtr:    .float 0.78539816

/* True Stereo Ping-Pong Tape Delay @ 24 kHz */
dly_wow_inc:  .long 0x39DC3372  /* 0.21 Hz @ 500 Hz */
dly_flt_inc:  .long 0x3BF27BB3  /* 3.70 Hz @ 500 Hz */
dly_wow_dep:  .float 16.8       /* +-0.70 ms */
dly_flt_dep:  .float 1.92       /* +-0.08 ms */
dly_hp110:    .long 0x3CE88C53
dly_hp180:    .long 0x3D3C8ACA
dly_dc18:     .float 0.00470130
dly_duck_a:   .float 0.00692039 /* 6 ms @ 24 kHz */
dly_duck_r:   .float 0.00018938 /* 220 ms @ 24 kHz */
dly_slew_a:   .float 0.00092550 /* 45 ms @ 24 kHz */
dly_slew_mx:  .float 0.12
dly_x_self:   .float 0.85
dly_x_opp:    .float 0.18
dly_sat_h2:   .float 0.12

/* Shimmer @ 24 kHz */
sh_hp260:     .long 0x3D86C3AC
sh_lp4200:    .float 0.16748380, 0.33496760, 0.16748380, -0.55703100, 0.22696620
sh_lp7200:    .float 0.39133577, 0.78267155, 0.39133577,  0.36952738, 0.19581571
sh_inc_l:     .long  0x3A000000     /* 1/2048 -> speed = 1 + span/2048 = 1.9965 (-3c) */
sh_inc_r:     .long  0x3A000000     /* 1/2048 -> speed = 1 + span/2048 = 2.0035 (+3c) */
sh_span_l:    .float 2040.832       /* 2048 * 0.9965 */
sh_span_r:    .float 2055.168       /* 2048 * 1.0035 */
sh_to_rev:    .float 0.30
sh_to_dir:    .float 0.12

/* 16-tap Abbey-Road/AIR Scoring-Stage ER @ 48 kHz (gs/gc pre-scaled * 0.65) */
er_d16:       .word 397,461, 677,769, 941,1087, 1283,1433, 1607,1787, 1997,2179, 2411,2593, 2833,2999
er_gs16:      .float 0.1950,0.1885, 0.1040,0.0975, 0.1560,0.1495, 0.0780,0.0780
              .float 0.1235,0.1170, 0.0650,0.0650, 0.0975,0.0910, 0.0520,0.0520
er_gc16:      .float 0.0780,0.0845, 0.1755,0.1690, 0.0780,0.0715, 0.1365,0.1300
              .float 0.0715,0.0650, 0.1105,0.1040, 0.0585,0.0585, 0.0845,0.0780

/* 4-stage stereo Schroeder allpass diffuser @ 48 kHz */
ap_len_l:     .long 151, 229, 373, 521
ap_len_r:     .long 179, 251, 409, 571
ap_masks:     .long 255, 255, 511, 1023
ap_offs_b:    .long 0, 2048, 4096, 8192
ap_g:         .float 0.68, 0.64, 0.58, 0.54

/* Master bus Cytomic TPT-SVFs @ 48 kHz: (a1, a2, a3, m0, m1, m2) */
.balign 16
svf_sub_hp25:   .float 0.99768867, 0.00163247, 0.00000267, 1.0,        -1.41421356, -1.0
svf_side_hp140: .long 0x3F7C1EB6, 0x3C2E4274, 0x38F0E376, 0x3F800000, 0xBFB504F3, 0xBF800000 /* BW2 165 Hz x2 = LR4 */
svf_side_air:   .float 0.76445156, 0.14666176, 0.02813739, 1.14815362, -0.10837729, -0.14815362
svf_mud_350:    .float 0.98095996, 0.02247522, 0.00051494, 1.0,        -0.10635770,  0.0
svf_silk_3800:  .long 0x3F4EFE0B, 0x3E524707, 0x3D559D5B, 0x3F800000, 0xBCBCA31C, 0x00000000 /* -0.3 dB @ 3.8 kHz */
svf_air_9500:   .long 0x3ED4AA61, 0x3E8F57BF, 0x3E413C00, 0x3FB0B06E, 0xBE94C9CC, 0xBEC2C1BA /* +2.8 dB @ 8.5 kHz */
svf_ult_lp19k:  .float 0.07223088, 0.21278530, 0.62684527, 0.0,         0.0,         1.0

/* 6-tap Kaiser true-peak interpolator taps */
k_h50:        .float 0.0297361, -0.1338635, 0.6041274, 0.6041274, -0.1338635, 0.0297361
k_h25:        .float 0.0324647, -0.1313784, 0.8861541, 0.2679835, -0.0678375, 0.0126136

/* Master sat / glue / limiter / TPDF / slew scalars */
fc_0:         .float 0.0
fc_1:         .float 1.0
fc_1p5:       .float 1.5
fc_2:         .float 2.0
fc_2p5:       .float 2.5
fc_3:         .float 3.0
fc_4:         .float 4.0
fc_8:         .float 8.0
fc_9:         .float 9.0
fc_10:        .float 10.0
fc_24:        .float 24.0
fc_27:        .float 27.0
fc_220:       .float 220.0
fc_576:       .float 576.0
fc_1248:      .float 1248.0
fc_00001:     .float 0.0001
fc_000001:    .float 0.00001
fc_040:       .float 0.40
fc_042:       .float 0.42
fc_085:       .float 0.85
fc_0015:      .float 0.015
fc_sat_dc:    .float 0.00130814
fc_ms_a:      .float 0.00208116
fc_ms_min:    .long  0x2B8CBCCC /* 1e-12 */
fc_l2_c2:     .float -0.34484843
fc_l2_c1:     .float  2.02466578
fc_l2_c0:     .float -1.67487759
fc_gl_thr:    .float  4.65069933 /* -(-4.65069933) */
fc_gl_hw:     .float  0.99657843
fc_gl_ksc:    .float -0.06271458 /* -0.25 * 0.25085833 */
fc_gl_n025:   .float -0.25
fc_gl_fa:     .float  0.00138792
fc_gl_fr:     .float  0.00032046
fc_gl_sa:     .float  0.00034698
fc_gl_sr:     .float  0.00006510
fc_gl_n6:     .float -6.0
fc_e2_c1:     .float  0.69514614
fc_e2_c2:     .float  0.22756439
fc_e2_c3:     .float  0.07711909
fc_gl_mkup:   .float  1.18850223 /* +1.5 dB */
fc_lim_th:    .float  0.825
fc_lim_att:   .float  0.12208749
fc_lim_rel:   .float  0.00024507
fc_c2_knee:   .float  0.75
fc_c2_span:   .float  0.120
fc_c2_ispan:  .float  8.33333333
fc_pk_dec:    .long   0x3F7ED917 /* 0.99560547 */
fc_32767:     .float  32767.0
fc_n32768:    .float -32768.0
fc_i2_24:     .long   0x33800000 /* 2^-24 = 5.96046448e-8 */
fc_slew96:    .float  0.000991277 /* 0.09516258 / 96 (tau=20 ms) */
fc_inv042:    .float  2.38095238  /* 1/0.42 */
fc_sat_tl:    .float  0.25

/* Updated texture delay base table (D_ms = 220 + b*10 @ 24 kHz; fixes Arp/Sub/WarmBass!) */
tex_delay_b:  .byte 19,33,29,24,12,27,38,17, 26,35,23,41,6,14,44,21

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

/* ================================================================== */
/* BSS: State, Telemetry, and 385.4 KiB Float32 Delay Pools            */
/* ================================================================== */
.section .bss
.balign 32
fx_macro_offs: .zero 8
fx_zero_start:
.globl fx_scope_l, fx_scope_pos, fx_peak_l, fx_peak_r
fx_scope_l:    .zero FX_SCOPE_LEN * 2
fx_scope_pos:  .zero 4
fx_peak_l:     .zero 4
fx_peak_r:     .zero 4

.balign 32
fx_p_tgt:      .zero FP_BYTES
fx_p_cur:      .zero FP_BYTES
fx_has_rend:   .zero 4
fx_fdn_dirty:  .zero 4
fx_dly_act:    .zero 4
fx_rev_act:    .zero 4
fx_dly_qcnt:   .zero 4
fx_rev_qcnt:   .zero 4

/* Reverb 48 kHz state */
.balign 32
fdn_lp:        .zero 32
fdn_hp:        .zero 32
fdn_g0:        .zero 32
fdn_plp:       .zero 32
fdn_ph:        .zero 32
fdn_dcur:      .zero 32
fdn_dinc:      .zero 32
er_lp_lr:      .zero 8
in_hp_lr:      .zero 8
fdn_w:         .zero 4
pre_w:         .zero 4
ap_w:          .zero 4

/* 24 kHz Chorus / Delay / Shimmer state */
.balign 32
ch_dcur:       .zero 32
ch_dinc:       .zero 32
ch_lfo_ph:     .zero 16         /* [pLs, pRs, pLf, pRf] */
ch_hp_lr:      .zero 8
ch_lp_lr:      .zero 8
ch_w:          .zero 4

dly_lfo_ph:    .zero 8          /* [wow, flutter] */
dly_dcur:      .zero 4
dly_lp1_lr:    .zero 8
dly_lp2_lr:    .zero 8
dly_hp_lr:     .zero 8
dly_dc_lr:     .zero 8
dly_env:       .zero 4
dly_w:         .zero 4

sh_hp:         .zero 4
sh_aa1_z:      .zero 8          /* z1, z2 */
sh_aa2_z:      .zero 8          /* z1, z2 */
.balign 16
sh_post_z:     .zero 16         /* L/R z1, L/R z2 */
sh_ph_l:       .zero 4
sh_ph_r:       .zero 4
sh_w:          .zero 4

/* Half-band FIR history buffers */
.balign 32
hb_dn_l:       .zero (18 + 96) * 4
hb_dn_r:       .zero (18 + 96) * 4
hb_up_l:       .zero (9 + 48 + 7) * 4
hb_up_r:       .zero (9 + 48 + 7) * 4
hb_sh_l:       .zero (9 + 48 + 7) * 4
hb_sh_r:       .zero (9 + 48 + 7) * 4

/* Master bus state (TPT-SVF ic1/ic2 packed SSE, sat DC, glue, TP limiter, TPDF) */
.balign 16
m_sub_hp:      .zero 16
m_side_hp:     .zero 16
m_side_hp2:    .zero 16
m_side_air:    .zero 16
m_mud:         .zero 16
m_silk:        .zero 16
m_air:         .zero 16
m_ult_lp:      .zero 16
m_sat_dc:      .zero 8
m_gl_ms:       .zero 4
m_gl_grf:      .zero 4
m_gl_grs:      .zero 4
m_lim_g:       .zero 4
m_lim_w:       .zero 4
m_tp_l:        .zero 24         /* 6 floats */
m_tp_r:        .zero 24         /* 6 floats */
.balign 32
lim_buf_l:     .zero LIM_LA * 4
lim_buf_r:     .zero LIM_LA * 4
fx_dither_l:   .zero 32
fx_dither_r:   .zero 32

/* Large float32 delay pools */
.balign 32
fx_pool:
chorus_l:      .zero CH_STRIDE * 4
chorus_r:      .zero CH_STRIDE * 4
delay_l:       .zero DLY_STRIDE * 4
delay_r:       .zero DLY_STRIDE * 4
shim_buf:      .zero SHIM_STRIDE * 4
rev_pre_l:     .zero PRE_LEN * 4
rev_pre_r:     .zero PRE_LEN * 4
ap_buf:        .zero AP_FLOATS * 4
fdn_pool:      .zero FDN_LEN * 8 * 4
fx_pool_end:

/* ================================================================== */
/* Helpers                                                             */
/* ================================================================== */
.section .text

/* Scalar 4-pt Cubic Hermite (Catmull-Rom) on ring buffer with 16-samp wrap mirror.
 * In: rdi=buf, esi=write_idx, edx=len, xmm0=delay (>=4, <len).
 * Out: xmm0=interpolated sample. Clobbers: eax, xmm0..xmm6. */
fx_herm_1:
    vcvtsi2ss xmm1, xmm1, esi
    vsubss xmm1, xmm1, xmm0
    vroundss xmm2, xmm1, xmm1, 9    /* floor */
    vsubss xmm6, xmm1, xmm2         /* mu in [0,1) */
    vcvttss2si eax, xmm2
    dec eax                         /* i0 = floor(w - d) - 1 */
    test eax, eax
    jns .Lhm_ok
    add eax, edx
    jns .Lhm_ok
    add eax, edx
.Lhm_ok:
    cmp eax, edx
    jb .Lhm_rd
    sub eax, edx
.Lhm_rd:
    vmovss xmm3, [rdi + rax*4]      /* x[-1] */
    vmovss xmm0, [rdi + rax*4 + 4]  /* x[0] */
    vmovss xmm1, [rdi + rax*4 + 8]  /* x[+1] */
    vmovss xmm4, [rdi + rax*4 + 12] /* x[+2] */
    vsubss xmm5, xmm1, xmm3
    vmulss xmm5, xmm5, [rip + v_half]   /* c1 = 0.5*(x1-xm1) */
    vsubss xmm2, xmm0, xmm1             /* v = x0-x1 */
    vaddss xmm3, xmm5, xmm2             /* w = c1+v */
    vsubss xmm4, xmm4, xmm0
    vfmadd231ss xmm2, xmm4, [rip + v_half] /* v + 0.5*(x2-x0) */
    vaddss xmm4, xmm3, xmm2             /* a */
    vaddss xmm3, xmm3, xmm4             /* b_neg = w + a */
    vfmsub213ss xmm4, xmm6, xmm3
    vfmadd213ss xmm4, xmm6, xmm5
    vfmadd231ss xmm0, xmm4, xmm6
    ret

/* Vectorized 8-line FDN gain & Jot damping update (exp(x) = (P5(x/16))^16).
 * Reads fx_p_cur[FP_T60], fx_p_cur[FP_HF_RAT]; writes fdn_g0[8], fdn_plp[8]. */
fx_update_fdn_coefs:
    vmovss xmm0, [rip + fx_p_cur + FP_T60]
    vbroadcastss ymm1, [rip + v_fdn_k]
    vbroadcastss ymm0, xmm0
    vdivps ymm0, ymm1, ymm0             /* k / T60 */
    vmulps ymm0, ymm0, [rip + v_fdn_primes]
    vbroadcastss ymm6, [rip + v_n10]
    vmaxps ymm0, ymm0, ymm6             /* x0 = max(d*k/T60, -10) */
    vbroadcastss ymm1, [rip + fx_p_cur + FP_HF_RAT]
    vdivps ymm7, ymm0, ymm1
    vmaxps ymm7, ymm7, ymm6             /* xhi = max(x0/hf_ratio, -10) */
    call .Lexp8
    vmovaps [rip + fdn_g0], ymm0
    vmovaps ymm5, ymm0
    vmovaps ymm0, ymm7
    call .Lexp8                         /* ghi */
    vsubps ymm1, ymm5, ymm0
    vaddps ymm2, ymm5, ymm0
    vdivps ymm1, ymm1, ymm2             /* p_lp = (g0 - ghi) / (g0 + ghi) */
    vxorps ymm3, ymm3, ymm3
    vmaxps ymm1, ymm1, ymm3
    vbroadcastss ymm3, [rip + fc_1]
    vminps ymm1, ymm1, ymm3
    vmovaps [rip + fdn_plp], ymm1
    ret
.Lexp8:
    vbroadcastss ymm1, [rip + v_exp_1_16]
    vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm2, [rip + v_exp_c5]
    vbroadcastss ymm3, [rip + v_exp_c4] ; vfmadd213ps ymm2, ymm0, ymm3
    vbroadcastss ymm3, [rip + v_exp_c3] ; vfmadd213ps ymm2, ymm0, ymm3
    vbroadcastss ymm3, [rip + v_exp_c2] ; vfmadd213ps ymm2, ymm0, ymm3
    vbroadcastss ymm3, [rip + fc_1]     ; vfmadd213ps ymm2, ymm0, ymm3
    vfmadd213ps ymm0, ymm2, ymm3
    vmulps ymm0, ymm0, ymm0
    vmulps ymm0, ymm0, ymm0
    vmulps ymm0, ymm0, ymm0
    vmulps ymm0, ymm0, ymm0
    ret

/* 2-lane SSE Cytomic TPT-SVF step.
 * In: xmm0=[L,R], rdi=state[4 f32: ic1L,ic1R,ic2L,ic2R], rsi=coeffs[6 f32: a1,a2,a3,m0,m1,m2].
 * Out: xmm0=[yL,yR]. Clobbers: xmm1..xmm6. */
fx_svf_step:
    vmovq xmm1, QWORD PTR [rdi]         /* ic1 */
    vmovq xmm2, QWORD PTR [rdi + 8]     /* ic2 */
    vsubps xmm3, xmm0, xmm2             /* v3 = x - ic2 */
    vbroadcastss xmm4, [rsi]            /* a1 */
    vbroadcastss xmm5, [rsi + 4]        /* a2 */
    vmulps xmm4, xmm4, xmm1
    vfmadd231ps xmm4, xmm5, xmm3        /* v1 */
    vmulps xmm5, xmm5, xmm1
    vbroadcastss xmm6, [rsi + 8]        /* a3 */
    vfmadd231ps xmm5, xmm6, xmm3
    vaddps xmm5, xmm5, xmm2             /* v2 */
    vaddps xmm6, xmm4, xmm4 ; vsubps xmm1, xmm6, xmm1
    vaddps xmm6, xmm5, xmm5 ; vsubps xmm2, xmm6, xmm2
    vmovq QWORD PTR [rdi], xmm1
    vmovq QWORD PTR [rdi + 8], xmm2
    vbroadcastss xmm6, [rsi + 12] ; vmulps xmm0, xmm0, xmm6
    vbroadcastss xmm6, [rsi + 16] ; vfmadd231ps xmm0, xmm4, xmm6
    vbroadcastss xmm6, [rsi + 20] ; vfmadd231ps xmm0, xmm5, xmm6
    ret

/* 19-tap Blackman Half-Band Decimator (48k -> 24k) for one channel.
 * In: rdi=hb_dn buf (18+96 f32), rsi=in48 (N f32), rdx=out24 (N/2 f32), ecx=N (mult of 8, <=96). */
fx_hb_dn_ch:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, ecx                       /* N frames */
    lea rdi, [rbx + 72]
    shl ecx, 2
    rep movsb                           /* copy N*4 bytes into hb_dn[18..] */
    mov r10d, r12d
    shr r10d, 1                         /* N2 = N/2 */
    vmovss xmm10, [rip + v_half]
    lea r11, [rip + hb_taps]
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
    pop r12
    pop rbx
    ret

/* 19-tap Blackman Half-Band Upsampler (24k -> 48k) for one channel.
 * In: rdi=hb_up buf (64 f32), rsi=in24 (N/2 f32), rdx=out48 (N f32), ecx=N2 (<=48). */
fx_hb_up_ch:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, ecx                       /* N2 */
    lea rdi, [rbx + 36]                 /* +9 floats */
    rep movsd                           /* copy N2 dwords */
    lea r11, [rip + hb_up_taps]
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
    vmovss [rdx + rcx*8], xmm0
    mov eax, [r8 + 20]                  /* x[k+5] exact center tap (2*0.5=1.0) */
    mov [rdx + rcx*8 + 4], eax
    inc ecx
    jmp .Lhbu_l
.Lhbu_sh:
    lea rsi, [rbx + r12*4]
    mov rdi, rbx
    mov ecx, 9
    rep movsd
    pop r12
    pop rbx
    ret

/* ================================================================== */
/* Public FX API                                                       */
/* ================================================================== */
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
    vmovss [rbx + FP_T60], xmm0

    /* Convert FP_PRED_L from [0..1] -> [576..1824] samples (12..38 ms @ 48 kHz) */
    vmovss xmm0, [rbx + FP_PRED_L]
    vmovss xmm1, [rip + fc_576]
    vfmadd231ss xmm1, xmm0, [rip + fc_1248]
    vmovss [rbx + FP_PRED_L], xmm1

    /* Texture delay base @ 24 kHz: (220 + byte*10) * 24 samples */
    movzx eax, BYTE PTR [r12 + PR_TEXTURE]
    and eax, 15
    mov r9d, eax
    lea rcx, [rip + tex_delay_b]
    movzx eax, BYTE PTR [rcx + rax]
    imul eax, eax, 10
    add eax, 220
    imul eax, eax, 24
    vcvtsi2ss xmm1, xmm1, eax
    vmovss [rbx + FP_DLY_BASE], xmm1

    /* Delay HPF: 180 Hz for SubPulse (4) / WarmBass (13), else 110 Hz */
    mov eax, [rip + dly_hp110]
    cmp r9d, 4
    je .Lfxu_h18
    cmp r9d, 13
    jne .Lfxu_hst
.Lfxu_h18:
    mov eax, [rip + dly_hp180]
.Lfxu_hst:
    mov [rbx + FP_DLY_HPA], eax

    /* Before first render block (CLI --macros / init), snap cur=tgt immediately */
    cmp DWORD PTR [rip + fx_has_rend], 0
    jne .Lfxu_live
    lea rsi, [rip + fx_p_tgt]
    lea rdi, [rip + fx_p_cur]
    mov ecx, FP_BYTES / 4
    rep movsd
    mov eax, [rbx + FP_DLY_BASE]
    mov [rip + dly_dcur], eax
    call fx_update_fdn_coefs
    mov DWORD PTR [rip + fx_fdn_dirty], 0
    jmp .Lfxu_r
.Lfxu_live:
    mov eax, [rbx + FP_DLY_HPA]
    mov [rip + fx_p_cur + FP_DLY_HPA], eax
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
    lea rdi, [rip + fx_zero_start]
    xor eax, eax
    mov ecx, (fx_pool_end - fx_zero_start) / 4
    rep stosd

    /* Deterministic FDN modulation phases & initial delay lengths */
    lea rsi, [rip + v_fdn_ph0]
    lea rdi, [rip + fdn_ph]
    mov ecx, 8
    rep movsd
    lea rsi, [rip + v_fdn_primes]
    lea rdi, [rip + fdn_dcur]
    mov ecx, 8
    rep movsd

    /* Initial chorus delays */
    lea rsi, [rip + ch_base_d]
    lea rdi, [rip + ch_dcur]
    mov ecx, 8
    rep movsd
    /* Shimmer stereo 90-degree grain stagger */
    mov eax, [rip + v_qtr]
    mov [rip + sh_ph_r], eax
    /* Limiter initial unity gain */
    mov eax, [rip + fc_1]
    mov [rip + m_lim_g], eax

    /* Deterministic AVX2 TPDF dither seeds (byte-identical renders!) */
    lea r8, [rip + fx_dither_l]
    lea r9, [rip + fx_dither_r]
    mov eax, 0x9E3779B9
    mov edx, 0x517CC1B7
    xor ecx, ecx
.Li_dith:
    mov [r8 + rcx*4], eax
    mov [r9 + rcx*4], edx
    add eax, 0x11111112
    add edx, 0x22222224
    inc ecx
    cmp ecx, 8
    jb .Li_dith

    mov rdi, r12
    call dsp_fx_update_live
    pop r12
    xor eax, eax
    ret

/* ================================================================== */
/* dsp_render_fx(rdi=out_s16_stereo, esi=frames <=96 mult of 8)        */
/* ================================================================== */
/* Aligned stack scratch buffers (32-byte aligned) */
.equ SF_OLDRSP, 0
.equ SF_GDCH,   8
.equ SF_GWCH,   12
.equ SF_DLYSL,  16
.equ SF_DLYD,   20
.equ SF_SHOUT,  24
.equ SF_REV_EN, 28
.equ SF_D24L,   32      /* 48 floats = 192 B */
.equ SF_D24R,   224     /* 192 B */
.equ SF_W24L,   416     /* 192 B */
.equ SF_W24R,   608     /* 192 B */
.equ SF_SH24L,  800     /* 192 B */
.equ SF_SH24R,  992     /* 192 B */
.equ SF_W48L,   1184    /* 96 floats = 384 B */
.equ SF_W48R,   1568    /* 384 B */
.equ SF_SH48L,  1952    /* 384 B */
.equ SF_SH48R,  2336    /* 384 B */
.equ SF_SIN0,   2720    /* 32 B */
.equ SF_SIN1,   2752    /* 32 B */
.equ SF_CH_D,   2784    /* 32 B */
.equ SF_CH_S,   2816    /* 32 B */
.equ SF_SIZE,   2880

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

    mov r12, rdi                        /* out S16LE */
    mov r13d, esi                       /* N frames (mult of 8, <= 96) */
    mov ebx, esi
    shr ebx, 1                          /* N2 = N/2 @ 24 kHz (<= 48) */
    lea r14, [rip + mix_buf]
    lea r15, [rip + fx_p_cur]
    mov DWORD PTR [rip + fx_has_rend], 1

    /* ---- Smooth parameter slew (tau = 20 ms scaled by N) ---- */
    vcvtsi2ss xmm0, xmm0, r13d
    vmulss xmm0, xmm0, [rip + fc_slew96]
    vminss xmm0, xmm0, [rip + fc_1]
    lea r8, [rip + fx_p_tgt]
    xor ecx, ecx
.Lslew_l:
    vmovss xmm1, [r15 + rcx*4]
    vmovss xmm2, [r8 + rcx*4]
    vsubss xmm2, xmm2, xmm1
    vfmadd231ss xmm1, xmm2, xmm0
    vmovss [r15 + rcx*4], xmm1
    inc ecx
    cmp ecx, 9                          /* REV_MIX..PRED_L */
    jb .Lslew_l

    /* Recompute FDN damping/gains when T60 or hf_ratio changed */
    cmp DWORD PTR [rip + fx_fdn_dirty], 0
    je .Lfdn_cd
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

    /* Track FX send activity so live macro mute still decays tails cleanly */
    vmovss xmm0, [r15 + FP_DLY_MIX]
    vmaxss xmm0, xmm0, [r8 + FP_DLY_MIX]
    vucomiss xmm0, [rip + fc_00001]
    jbe .Lact_d0
    mov DWORD PTR [rip + fx_dly_act], 1
    mov DWORD PTR [rip + fx_dly_qcnt], 0
.Lact_d0:
    vmovss xmm0, [r15 + FP_REV_MIX]
    vmaxss xmm0, xmm0, [r8 + FP_REV_MIX]
    vmaxss xmm0, xmm0, [r15 + FP_SH_MIX]
    vmaxss xmm0, xmm0, [r8 + FP_SH_MIX]
    vucomiss xmm0, [rip + fc_00001]
    jbe .Lact_r0
    mov DWORD PTR [rip + fx_rev_act], 1
    mov DWORD PTR [rip + fx_rev_qcnt], 0
.Lact_r0:

    /* Constant-power Chorus blend: gd = cos(mix * pi/4), gw = sin(mix * pi/4) */
    vmovss xmm0, [r15 + FP_CH_MIX]
    vucomiss xmm0, [rip + fc_00001]
    ja .Lch_trig
    mov eax, [rip + fc_1]
    mov [rsp + SF_GDCH], eax
    mov DWORD PTR [rsp + SF_GWCH], 0
    jmp .Lch_t_dn
.Lch_trig:
    vmulss xmm0, xmm0, [rip + fc_pi_qtr]
    /* sin/cos via dsp_sin8 (input in cycles [0,1)) */
    vmulss xmm0, xmm0, [rip + fc_inv_2pi]
    vaddss xmm1, xmm0, [rip + v_qtr]
    vinsertps xmm0, xmm0, xmm1, 0x10
    vmovlhps xmm0, xmm0, xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1
    call dsp_sin8
    vmovss [rsp + SF_GWCH], xmm0
    vextractps [rsp + SF_GDCH], xmm0, 1
.Lch_t_dn:

    /* ======== STAGE 1: 24 kHz Float32 Bus (Chorus + Tape Delay + Shimmer) ======== */
    mov eax, [rip + fx_dly_act]
    or eax, [rip + fx_rev_act]
    cmp DWORD PTR [rsp + SF_GWCH], 0
    jne .Lrun24
    test eax, eax
    jz .Lskip_wet
.Lrun24:
    /* Downsample mix_buf L/R -> D24L/R */
    lea rdi, [rip + hb_dn_l] ; mov rsi, r14 ; lea rdx, [rsp + SF_D24L] ; mov ecx, r13d ; call fx_hb_dn_ch
    lea rdi, [rip + hb_dn_r] ; lea rsi, [r14 + 384] ; lea rdx, [rsp + SF_D24R] ; mov ecx, r13d ; call fx_hb_dn_ch

    /* Zero wet24 and sh24 scratch buffers */
    lea rdi, [rsp + SF_W24L] ; xor eax, eax ; mov ecx, 96 ; rep stosd
    lea rdi, [rsp + SF_SH24L] ; xor eax, eax ; mov ecx, 96 ; rep stosd

    /* ---- 1a. 6-Tap Staggered Solina Ensemble Chorus @ 24 kHz ---- */
    cmp DWORD PTR [rsp + SF_GWCH], 0
    je .Lno_ch24
    /* Advance dual-rate LFOs (scaled by N/96) */
    vcvtsi2ss xmm5, xmm5, r13d
    vmulss xmm5, xmm5, [rip + fc_inv96]
    vbroadcastss xmm5, xmm5
    vmovaps xmm0, [rip + ch_lfo_ph]
    vmovq xmm1, QWORD PTR [rip + ch_lfo_inc_s]
    vmovq xmm2, QWORD PTR [rip + ch_lfo_inc_f]
    vmovlhps xmm1, xmm1, xmm2
    vfmadd231ps xmm0, xmm1, xmm5
    vroundps xmm1, xmm0, 9 ; vsubps xmm0, xmm0, xmm1
    vmovaps [rip + ch_lfo_ph], xmm0

    /* Build exact [pLs,pLs,pLs, pRs,pRs,pRs, pLs,pLs] + ch_ph_ofs */
    vmovss [rsp + SF_CH_D], xmm0
    vextractps [rsp + SF_CH_D + 12], xmm0, 1
    vbroadcastss ymm3, [rsp + SF_CH_D]
    vbroadcastss ymm4, [rsp + SF_CH_D + 12]
    vblendps ymm0, ymm3, ymm4, 0x38     /* lanes 3,4,5 = pRs! */
    vaddps ymm0, ymm0, [rip + ch_ph_ofs]
    call dsp_sin8
    vmovaps [rsp + SF_SIN0], ymm0

    vmovaps xmm2, [rip + ch_lfo_ph]
    vextractps [rsp + SF_CH_D], xmm2, 2
    vextractps [rsp + SF_CH_D + 12], xmm2, 3
    vbroadcastss ymm3, [rsp + SF_CH_D]
    vbroadcastss ymm4, [rsp + SF_CH_D + 12]
    vblendps ymm0, ymm3, ymm4, 0x38
    vaddps ymm0, ymm0, [rip + ch_ph_ofs]
    call dsp_sin8
    vbroadcastss ymm1, [rip + ch_mod_f]
    vmulps ymm0, ymm0, ymm1
    vbroadcastss ymm1, [rip + ch_mod_s]
    vfmadd231ps ymm0, ymm1, [rsp + SF_SIN0]
    vaddps ymm0, ymm0, [rip + ch_base_d]
    vsubps ymm0, ymm0, [rip + ch_dcur]
    vcvtsi2ss xmm1, xmm1, ebx
    vbroadcastss ymm1, xmm1
    vdivps ymm0, ymm0, ymm1             /* per-sample delay step for 6 taps */
    vmovaps [rsp + SF_CH_S], ymm0
    vmovaps ymm0, [rip + ch_dcur]
    vmovaps [rsp + SF_CH_D], ymm0

    mov r8d, [rip + ch_w]
    vmovss xmm10, [rip + ch_hp135]
    vmovss xmm11, [rip + ch_lp8500]
    vmovss xmm12, [rip + ch_norm]
    vmovss xmm13, [rsp + SF_GWCH]
    vmovq xmm14, QWORD PTR [rip + ch_hp_lr]
    vmovq xmm15, QWORD PTR [rip + ch_lp_lr]
    xor r10d, r10d
.Lch_lp:
    cmp r10d, ebx
    jae .Lch_dn
    /* Write dry24 L/R + wrap mirror */
    lea rdi, [rip + chorus_l]
    vmovss xmm0, [rsp + SF_D24L + r10*4]
    vmovss [rdi + r8*4], xmm0
    cmp r8d, 16 ; jae .Lch_m1 ; vmovss [rdi + r8*4 + CH_LEN*4], xmm0
.Lch_m1:
    lea rdi, [rip + chorus_r]
    vmovss xmm0, [rsp + SF_D24R + r10*4]
    vmovss [rdi + r8*4], xmm0
    cmp r8d, 16 ; jae .Lch_m2 ; vmovss [rdi + r8*4 + CH_LEN*4], xmm0
.Lch_m2:
    /* Ramp 6 delays */
    vmovaps ymm0, [rsp + SF_CH_D]
    vaddps ymm0, ymm0, [rsp + SF_CH_S]
    vmovaps [rsp + SF_CH_D], ymm0

    /* 3 taps L */
    lea rdi, [rip + chorus_l] ; mov esi, r8d ; mov edx, CH_LEN
    vmovss xmm0, [rsp + SF_CH_D] ; call fx_herm_1 ; vmovaps xmm7, xmm0
    vmovss xmm0, [rsp + SF_CH_D + 4] ; call fx_herm_1 ; vaddss xmm7, xmm7, xmm0
    vmovss xmm0, [rsp + SF_CH_D + 8] ; call fx_herm_1 ; vaddss xmm7, xmm7, xmm0
    /* 3 taps R */
    lea rdi, [rip + chorus_r]
    vmovss xmm0, [rsp + SF_CH_D + 12] ; call fx_herm_1 ; vmovaps xmm8, xmm0
    vmovss xmm0, [rsp + SF_CH_D + 16] ; call fx_herm_1 ; vaddss xmm8, xmm8, xmm0
    vmovss xmm0, [rsp + SF_CH_D + 20] ; call fx_herm_1 ; vaddss xmm8, xmm8, xmm0

    vunpcklps xmm0, xmm7, xmm8
    vbroadcastss xmm1, xmm12 ; vmulps xmm0, xmm0, xmm1
    /* 1-pole HPF 135 Hz + 1-pole LPF 8.5 kHz */
    vbroadcastss xmm1, xmm10
    vsubps xmm2, xmm0, xmm14 ; vfmadd231ps xmm14, xmm2, xmm1 ; vsubps xmm0, xmm0, xmm14
    vbroadcastss xmm1, xmm11
    vsubps xmm2, xmm0, xmm15 ; vfmadd231ps xmm15, xmm2, xmm1
    vbroadcastss xmm1, xmm13 ; vmulps xmm2, xmm15, xmm1
    vmovss [rsp + SF_W24L + r10*4], xmm2
    vextractps [rsp + SF_W24R + r10*4], xmm2, 1

    inc r8d ; cmp r8d, CH_LEN ; jb .Lch_wn ; xor r8d, r8d
.Lch_wn:
    inc r10d ; jmp .Lch_lp
.Lch_dn:
    mov [rip + ch_w], r8d
    vmovq QWORD PTR [rip + ch_hp_lr], xmm14
    vmovq QWORD PTR [rip + ch_lp_lr], xmm15
    vmovaps ymm0, [rsp + SF_CH_D] ; vmovaps [rip + ch_dcur], ymm0
.Lno_ch24:

    /* ---- 1b. True Stereo Ping-Pong Tape Delay @ 24 kHz ---- */
    cmp DWORD PTR [rip + fx_dly_act], 0
    je .Lno_dly24
    vcvtsi2ss xmm5, xmm5, r13d
    vmulss xmm5, xmm5, [rip + fc_inv96]
    vbroadcastss xmm5, xmm5
    vmovq xmm0, QWORD PTR [rip + dly_lfo_ph]
    vmovq xmm1, QWORD PTR [rip + dly_wow_inc]
    vfmadd231ps xmm0, xmm1, xmm5
    vroundps xmm1, xmm0, 9 ; vsubps xmm0, xmm0, xmm1
    vmovq QWORD PTR [rip + dly_lfo_ph], xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1
    call dsp_sin8
    vmulss xmm1, xmm0, [rip + dly_wow_dep]
    vshufps xmm0, xmm0, xmm0, 0x55
    vfmadd231ss xmm1, xmm0, [rip + dly_flt_dep]
    vaddss xmm1, xmm1, [rip + fx_p_tgt + FP_DLY_BASE] /* modulated target */
    vmovss xmm2, [rip + dly_dcur]
    vsubss xmm1, xmm1, xmm2
    vmulss xmm1, xmm1, [rip + dly_slew_a]
    vmovss xmm3, [rip + dly_slew_mx]
    vminss xmm1, xmm1, xmm3
    vxorps xmm3, xmm3, [rip + v_sign_mask]
    vmaxss xmm1, xmm1, xmm3
    vmovss [rsp + SF_DLYSL], xmm1       /* per-sample capstan step */
    vmovss [rsp + SF_DLYD], xmm2

    mov r8d, [rip + dly_w]
    vmovq xmm10, QWORD PTR [rip + dly_hp_lr]
    vmovq xmm11, QWORD PTR [rip + dly_lp1_lr]
    vmovq xmm12, QWORD PTR [rip + dly_lp2_lr]
    vmovq xmm13, QWORD PTR [rip + dly_dc_lr]
    vmovss xmm14, [rip + dly_env]
    vxorps xmm15, xmm15, xmm15          /* peak tracker */
    xor r10d, r10d
.Ldly_lp:
    cmp r10d, ebx
    jae .Ldly_dn
    vmovss xmm0, [rsp + SF_DLYD]
    vaddss xmm0, xmm0, [rsp + SF_DLYSL]
    vminss xmm0, xmm0, [rip + fc_23900]
    vmaxss xmm0, xmm0, [rip + fc_4]
    vmovss [rsp + SF_DLYD], xmm0
    vmovaps xmm9, xmm0

    /* Read delay L & R with Hermite4 */
    lea rdi, [rip + delay_l] ; mov esi, r8d ; mov edx, DLY_LEN ; call fx_herm_1 ; vmovaps xmm7, xmm0
    lea rdi, [rip + delay_r] ; vmovaps xmm0, xmm9 ; call fx_herm_1 ; vmovaps xmm8, xmm0
    vunpcklps xmm0, xmm7, xmm8          /* [rL, rR] */

    /* Peak track for auto-sleep */
    vandps xmm1, xmm0, [rip + v_abs_mask]
    vmaxps xmm15, xmm15, xmm1

    /* Output cross-bleed: outL = 0.85*rL + 0.18*rR, outR = 0.18*rL + 0.85*rR */
    vshufps xmm1, xmm0, xmm0, 0x01
    vbroadcastss xmm2, [rip + dly_x_self] ; vmulps xmm2, xmm2, xmm0
    vbroadcastss xmm3, [rip + dly_x_opp]  ; vfmadd231ps xmm2, xmm1, xmm3
    vbroadcastss xmm3, [r15 + FP_DLY_MIX] ; vmulps xmm2, xmm2, xmm3
    vaddss xmm3, xmm2, [rsp + SF_W24L + r10*4] ; vmovss [rsp + SF_W24L + r10*4], xmm3
    vextractps eax, xmm2, 1 ; vmovd xmm2, eax
    vaddss xmm3, xmm2, [rsp + SF_W24R + r10*4] ; vmovss [rsp + SF_W24R + r10*4], xmm3

    /* Feedback conditioning: HPF (110/180) -> Dual-pole LP -> Even+Odd Pade Sat -> 18 Hz DC */
    vbroadcastss xmm1, [r15 + FP_DLY_HPA]
    vsubps xmm2, xmm0, xmm10 ; vfmadd231ps xmm10, xmm2, xmm1 ; vsubps xmm0, xmm0, xmm10
    vbroadcastss xmm1, [r15 + FP_DLY_LP]
    vsubps xmm2, xmm0, xmm11 ; vfmadd231ps xmm11, xmm2, xmm1
    vsubps xmm2, xmm11, xmm12 ; vfmadd231ps xmm12, xmm2, xmm1
    /* Sat: u = clamp(x + 0.12*x^2, -3, 3); y = u*(27+u^2)/(27+9*u^2) */
    vmulps xmm1, xmm12, xmm12
    vbroadcastss xmm2, [rip + dly_sat_h2] ; vmovaps xmm0, xmm12 ; vfmadd231ps xmm0, xmm1, xmm2
    vbroadcastss xmm2, [rip + fc_3] ; vminps xmm0, xmm0, xmm2
    vxorps xmm2, xmm2, [rip + v_sign_mask] ; vmaxps xmm0, xmm0, xmm2
    vmulps xmm1, xmm0, xmm0
    vbroadcastss xmm2, [rip + fc_27]
    vaddps xmm3, xmm2, xmm1 ; vmulps xmm0, xmm0, xmm3
    vbroadcastss xmm3, [rip + fc_9] ; vfmadd231ps xmm2, xmm1, xmm3
    vdivps xmm0, xmm0, xmm2
    vbroadcastss xmm1, [rip + dly_dc18]
    vsubps xmm2, xmm0, xmm13 ; vfmadd231ps xmm13, xmm2, xmm1 ; vsubps xmm0, xmm0, xmm13
    vbroadcastss xmm1, [r15 + FP_DLY_FB] ; vmulps xmm0, xmm0, xmm1

    /* Ping-pong swap: writeL = duck*0.5*(inL+inR) + fb*satR, writeR = fb*satL! */
    vmovss xmm1, [rsp + SF_D24L + r10*4]
    vmovss xmm2, [rsp + SF_D24R + r10*4]
    vandps xmm3, xmm1, [rip + v_abs_mask]
    vandps xmm4, xmm2, [rip + v_abs_mask]
    vmaxss xmm3, xmm3, xmm4
    vmovss xmm4, [rip + dly_duck_r]
    vucomiss xmm3, xmm14 ; jbe .Ldk_ok ; vmovss xmm4, [rip + dly_duck_a]
.Ldk_ok:
    vsubss xmm3, xmm3, xmm14 ; vfmadd231ss xmm14, xmm3, xmm4
    vmovss xmm3, [rip + fc_1] ; vaddss xmm4, xmm14, xmm14 ; vaddss xmm4, xmm4, xmm3
    vdivss xmm3, xmm3, xmm4             /* duck = 1/(1+2*env) */
    vaddss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rip + v_half] ; vmulss xmm1, xmm1, xmm3
    vshufps xmm0, xmm0, xmm0, 0x01      /* swap L<->R for true alternating ping-pong! */
    vaddss xmm1, xmm1, xmm0             /* new writeL */
    vextractps eax, xmm0, 1             /* new writeR */
    lea rdi, [rip + delay_l] ; vmovss [rdi + r8*4], xmm1
    cmp r8d, 16 ; jae .Ldl_m1 ; vmovss [rdi + r8*4 + DLY_LEN*4], xmm1
.Ldl_m1:
    lea rdi, [rip + delay_r] ; mov [rdi + r8*4], eax
    cmp r8d, 16 ; jae .Ldl_m2 ; mov [rdi + r8*4 + DLY_LEN*4], eax
.Ldl_m2:
    inc r8d ; cmp r8d, DLY_LEN ; jb .Ldl_wn ; xor r8d, r8d
.Ldl_wn:
    inc r10d ; jmp .Ldly_lp
.Ldly_dn:
    mov [rip + dly_w], r8d
    vmovq QWORD PTR [rip + dly_hp_lr], xmm10
    vmovq QWORD PTR [rip + dly_lp1_lr], xmm11
    vmovq QWORD PTR [rip + dly_lp2_lr], xmm12
    vmovq QWORD PTR [rip + dly_dc_lr], xmm13
    vmovss [rip + dly_env], xmm14
    mov eax, [rsp + SF_DLYD] ; mov [rip + dly_dcur], eax
    /* Auto-sleep check when delay mix == 0 */
    vmovss xmm0, [r15 + FP_DLY_MIX] ; vmaxss xmm0, xmm0, [rip + fx_p_tgt + FP_DLY_MIX]
    vucomiss xmm0, [rip + fc_00001] ; ja .Lno_dly24
    vshufps xmm1, xmm15, xmm15, 0x01 ; vmaxss xmm15, xmm15, xmm1
    vucomiss xmm15, [rip + fc_000001] ; ja .Lno_dly24
    inc DWORD PTR [rip + fx_dly_qcnt]
    cmp DWORD PTR [rip + fx_dly_qcnt], 250 ; jb .Lno_dly24
    mov DWORD PTR [rip + fx_dly_act], 0
.Lno_dly24:

    /* ---- 1c. Grain-Free Dual-Grain Hann Octave Shimmer @ 24 kHz ---- */
    vmovss xmm0, [r15 + FP_SH_MIX]
    vucomiss xmm0, [rip + fc_00001]
    jbe .Lno_sh24
    mov r8d, [rip + sh_w]
    vmovss xmm10, [rip + sh_hp]
    vmovq xmm11, QWORD PTR [rip + sh_aa1_z]
    vmovq xmm12, QWORD PTR [rip + sh_aa2_z]
    vmovaps xmm13, [rip + sh_post_z]
    vmovss xmm14, [rip + sh_ph_l]
    vmovss xmm15, [rip + sh_ph_r]
    xor r10d, r10d
.Lsh_lp:
    cmp r10d, ebx
    jae .Lsh_dn
    /* Pre-filter: mono -> 260 Hz HP -> 2x BW2 4.2 kHz AA LP */
    vmovss xmm0, [rsp + SF_D24L + r10*4]
    vaddss xmm0, xmm0, [rsp + SF_D24R + r10*4]
    vmulss xmm0, xmm0, [rip + v_half]
    vsubss xmm1, xmm0, xmm10 ; vfmadd231ss xmm10, xmm1, [rip + sh_hp260] ; vsubss xmm0, xmm0, xmm10
    lea rsi, [rip + sh_lp4200]
    vmovaps xmm9, xmm11 ; call .Ldf2t_1 ; vmovaps xmm11, xmm9
    vmovaps xmm9, xmm12 ; call .Ldf2t_1 ; vmovaps xmm12, xmm9
    lea rdi, [rip + shim_buf]
    vmovss [rdi + r8*4], xmm0
    cmp r8d, 16 ; jae .Lsh_m1 ; vmovss [rdi + r8*4 + SHIM_LEN*4], xmm0
.Lsh_m1:
    /* Advance stereo detuned phases (+-3c around +12 st) */
    vaddss xmm14, xmm14, [rip + sh_inc_l] ; vroundss xmm1, xmm14, xmm14, 9 ; vsubss xmm14, xmm14, xmm1
    vaddss xmm15, xmm15, [rip + sh_inc_r] ; vroundss xmm1, xmm15, xmm15, 9 ; vsubss xmm15, xmm15, xmm1
    /* Compute Hann weights for L and R via dsp_sin8 (cos(2pi*p) = sin(2pi*(p+0.25))) */
    vaddss xmm0, xmm14, [rip + v_qtr]
    vaddss xmm1, xmm15, [rip + v_qtr]
    vinsertps xmm0, xmm0, xmm1, 0x10
    vinsertf128 ymm0, ymm0, xmm0, 1
    call dsp_sin8
    vmovaps xmm6, xmm0                  /* [cosL, cosR] */
    vmovss xmm5, [rip + v_half]
    vbroadcastss xmm5, xmm5
    vmovaps xmm4, [rip + v_one]
    vsubps xmm6, xmm4, xmm6 ; vmulps xmm6, xmm6, xmm5 /* [wL0, wR0] */
    vmovaps [rsp + SF_SIN0], xmm6

    /* Read L pair (pL0, frac(pL0+0.5)) */
    lea rdi, [rip + shim_buf] ; mov esi, r8d ; mov edx, SHIM_LEN
    vmovss xmm1, [rip + fc_1] ; vsubss xmm0, xmm1, xmm14
    vmovss xmm2, [rip + sh_span_l] ; vmovss xmm3, [rip + fc_4]
    vfmadd213ss xmm0, xmm2, xmm3 ; call fx_herm_1
    vmovss xmm4, [rsp + SF_SIN0] ; vmulss xmm7, xmm0, xmm4
    vaddss xmm0, xmm14, [rip + v_half] ; vroundss xmm1, xmm0, xmm0, 9 ; vsubss xmm0, xmm0, xmm1
    vmovss xmm1, [rip + fc_1] ; vsubss xmm0, xmm1, xmm0
    vmovss xmm2, [rip + sh_span_l] ; vmovss xmm3, [rip + fc_4]
    vfmadd213ss xmm0, xmm2, xmm3 ; call fx_herm_1
    vmovss xmm1, [rip + fc_1] ; vsubss xmm1, xmm1, [rsp + SF_SIN0] ; vfmadd231ss xmm7, xmm0, xmm1

    /* Read R pair (pR0, frac(pR0+0.5)) */
    lea rdi, [rip + shim_buf] ; mov esi, r8d ; mov edx, SHIM_LEN
    vmovss xmm1, [rip + fc_1] ; vsubss xmm0, xmm1, xmm15
    vmovss xmm2, [rip + sh_span_r] ; vmovss xmm3, [rip + fc_4]
    vfmadd213ss xmm0, xmm2, xmm3 ; call fx_herm_1
    vmovss xmm4, [rsp + SF_SIN0 + 4] ; vmulss xmm8, xmm0, xmm4
    vaddss xmm0, xmm15, [rip + v_half] ; vroundss xmm1, xmm0, xmm0, 9 ; vsubss xmm0, xmm0, xmm1
    vmovss xmm1, [rip + fc_1] ; vsubss xmm0, xmm1, xmm0
    vmovss xmm2, [rip + sh_span_r] ; vmovss xmm3, [rip + fc_4]
    vfmadd213ss xmm0, xmm2, xmm3 ; call fx_herm_1
    vmovss xmm1, [rip + fc_1] ; vsubss xmm1, xmm1, [rsp + SF_SIN0 + 4] ; vfmadd231ss xmm8, xmm0, xmm1

    /* Stereo post-LP BW2 @ 7.2 kHz */
    vunpcklps xmm0, xmm7, xmm8
    lea rsi, [rip + sh_lp7200]
    vmovq xmm1, xmm13 ; vmovhlps xmm2, xmm13, xmm13
    vbroadcastss xmm3, [rsi] ; vmulps xmm4, xmm0, xmm3 ; vaddps xmm4, xmm4, xmm1 /* y */
    vbroadcastss xmm3, [rsi + 4] ; vmulps xmm1, xmm0, xmm3
    vbroadcastss xmm3, [rsi + 12] ; vfnmadd231ps xmm1, xmm4, xmm3 ; vaddps xmm1, xmm1, xmm2 /* z1' */
    vbroadcastss xmm3, [rsi + 8] ; vmulps xmm2, xmm0, xmm3
    vbroadcastss xmm3, [rsi + 16] ; vfnmadd231ps xmm2, xmm4, xmm3 /* z2' */
    vmovlhps xmm13, xmm1, xmm2
    vbroadcastss xmm3, [r15 + FP_SH_MIX] ; vmulps xmm4, xmm4, xmm3
    vmovss [rsp + SF_SH24L + r10*4], xmm4
    vextractps [rsp + SF_SH24R + r10*4], xmm4, 1

    inc r8d ; and r8d, SHIM_MASK
    inc r10d ; jmp .Lsh_lp
.Lsh_dn:
    mov [rip + sh_w], r8d
    vmovss [rip + sh_hp], xmm10
    vmovq QWORD PTR [rip + sh_aa1_z], xmm11
    vmovq QWORD PTR [rip + sh_aa2_z], xmm12
    vmovaps [rip + sh_post_z], xmm13
    vmovss [rip + sh_ph_l], xmm14
    vmovss [rip + sh_ph_r], xmm15
.Lno_sh24:

    /* Upsample 24k -> 48k: wet (chorus+delay) and shimmer */
    lea rdi, [rip + hb_up_l] ; lea rsi, [rsp + SF_W24L]  ; lea rdx, [rsp + SF_W48L]  ; mov ecx, ebx ; call fx_hb_up_ch
    lea rdi, [rip + hb_up_r] ; lea rsi, [rsp + SF_W24R]  ; lea rdx, [rsp + SF_W48R]  ; mov ecx, ebx ; call fx_hb_up_ch
    lea rdi, [rip + hb_sh_l] ; lea rsi, [rsp + SF_SH24L] ; lea rdx, [rsp + SF_SH48L] ; mov ecx, ebx ; call fx_hb_up_ch
    lea rdi, [rip + hb_sh_r] ; lea rsi, [rsp + SF_SH24R] ; lea rdx, [rsp + SF_SH48R] ; mov ecx, ebx ; call fx_hb_up_ch

    /* ======== STAGE 2: 48 kHz Float32 ER + Diffuser + Interleaved Prime FDN ======== */
    cmp DWORD PTR [rip + fx_rev_act], 0
    je .Lno_rev48
    mov DWORD PTR [rsp + SF_REV_EN], 1
    vmovss xmm0, [r15 + FP_PRED_L] ; vcvttss2si r11d, xmm0 /* pre_d */
    mov eax, [rip + pre_w] ; mov [rsp + SF_DLYD], eax
    mov ebx, [rip + ap_w]
    mov r8d, [rip + fdn_w]

    /* Compute smooth per-sample FDN delay modulation ramp (once per block!) */
    vmovaps ymm0, [rip + fdn_ph]
    vcvtsi2ss xmm1, xmm1, r13d ; vmulss xmm1, xmm1, [rip + fc_inv96] ; vbroadcastss ymm1, xmm1
    vfmadd231ps ymm0, ymm1, [rip + v_fdn_inc96]
    vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1
    vmovaps [rip + fdn_ph], ymm0
    call dsp_sin8
    vbroadcastss ymm1, [rip + v_fdn_mod_a]
    vmulps ymm0, ymm0, ymm1
    vaddps ymm0, ymm0, [rip + v_fdn_primes]
    vsubps ymm0, ymm0, [rip + fdn_dcur]
    vcvtsi2ss xmm1, xmm1, r13d ; vbroadcastss ymm1, xmm1
    vdivps ymm0, ymm0, ymm1
    vmovaps [rip + fdn_dinc], ymm0

    vxorps xmm15, xmm15, xmm15          /* FDN peak tracker */
    xor r10d, r10d
.Lrev_lp:
    cmp r10d, r13d
    jae .Lrev_dn
    /* Load 48k dry & shimmer */
    vmovss xmm0, [r14 + r10*4]
    vmovss xmm1, [r14 + 384 + r10*4]
    vunpcklps xmm6, xmm0, xmm1          /* dry L,R */
    vmovss xmm0, [rsp + SF_SH48L + r10*4]
    vmovss xmm1, [rsp + SF_SH48R + r10*4]
    vunpcklps xmm7, xmm0, xmm1          /* sh48 L,R */

    /* Write dry into rev_pre_l/r */
    mov eax, [rsp + SF_DLYD]
    lea rdi, [rip + rev_pre_l] ; vmovss [rdi + rax*4], xmm6
    lea rdi, [rip + rev_pre_r] ; vextractps [rdi + rax*4], xmm6, 1

    /* 16-tap Abbey-Road/AIR Scoring-Stage ER */
    vxorps xmm8, xmm8, xmm8             /* [er_l, er_r] */
    lea rdi, [rip + rev_pre_l]
    lea rsi, [rip + rev_pre_r]
    lea rcx, [rip + er_d16]
    lea rdx, [rip + er_gs16]
    lea r9, [rip + er_gc16]
    push rbx
    xor ebx, ebx
.Ler_l:
    movzx r8d, WORD PTR [rcx + rbx*2]
    neg r8d ; add r8d, eax ; and r8d, PRE_MASK
    vmovss xmm0, [rdi + r8*4]
    vmovss xmm1, [rdx + rbx*4] ; vmovss xmm2, [r9 + rbx*4]
    vfmadd231ss xmm8, xmm0, xmm1        /* er_l += s*gs */
    vshufps xmm8, xmm8, xmm8, 0x01 ; vfmadd231ss xmm8, xmm0, xmm2 ; vshufps xmm8, xmm8, xmm8, 0x01
    movzx r8d, WORD PTR [rcx + rbx*2 + 2]
    neg r8d ; add r8d, eax ; and r8d, PRE_MASK
    vmovss xmm0, [rsi + r8*4]
    vmovss xmm1, [rdx + rbx*4 + 4] ; vmovss xmm2, [r9 + rbx*4 + 4]
    vfmadd231ss xmm8, xmm0, xmm2        /* er_l += s*gc */
    vshufps xmm8, xmm8, xmm8, 0x01 ; vfmadd231ss xmm8, xmm0, xmm1 ; vshufps xmm8, xmm8, xmm8, 0x01
    add ebx, 2 ; cmp ebx, 16 ; jb .Ler_l
    pop rbx
    mov r8d, [rip + fdn_w]              /* reload fdn_w (er loop reused r8d) */

    /* ER 6.5 kHz air LP */
    vmovq xmm0, QWORD PTR [rip + er_lp_lr]
    vbroadcastss xmm1, [rip + v_er_lp65]
    vsubps xmm2, xmm8, xmm0 ; vfmadd231ps xmm0, xmm2, xmm1
    vmovq QWORD PTR [rip + er_lp_lr], xmm0
    vbroadcastss xmm1, [r15 + FP_REV_MIX] ; vmulps xmm8, xmm0, xmm1
    vbroadcastss xmm1, [rip + fc_040] ; vmulps xmm8, xmm8, xmm1 /* er_out */

    /* Pre-delay tap -> Send mix (dry*rev_mix + 0.30*sh48) -> 110 Hz HPF */
    mov edx, eax ; sub edx, r11d ; and edx, PRE_MASK
    vmovss xmm0, [rdi + rdx*4]
    sub edx, 71 ; and edx, PRE_MASK
    vmovss xmm1, [rsi + rdx*4]
    vunpcklps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [r15 + FP_REV_MIX] ; vmulps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + sh_to_rev] ; vfmadd231ps xmm0, xmm7, xmm1
    vmovq xmm1, QWORD PTR [rip + in_hp_lr]
    vbroadcastss xmm2, [rip + v_in_hp110]
    vsubps xmm3, xmm0, xmm1 ; vfmadd231ps xmm1, xmm3, xmm2 ; vsubps xmm0, xmm0, xmm1
    vmovq QWORD PTR [rip + in_hp_lr], xmm1

    /* 4-stage Stereo Schroeder Allpass Diffuser */
    lea r9, [rip + ap_buf]
    xor ecx, ecx
.Lap_l:
    lea rdx, [rip + ap_offs_b] ; mov edx, [rdx + rcx*4] ; add rdx, r9
    lea rsi, [rip + ap_masks]  ; mov esi, [rsi + rcx*4]
    lea rdi, [rip + ap_len_l]  ; mov eax, ebx ; sub eax, [rdi + rcx*4] ; and eax, esi
    vmovss xmm1, [rdx + rax*8]
    lea rdi, [rip + ap_len_r]  ; mov eax, ebx ; sub eax, [rdi + rcx*4] ; and eax, esi
    vmovss xmm2, [rdx + rax*8 + 4]
    vunpcklps xmm1, xmm1, xmm2          /* d */
    lea rdi, [rip + ap_g] ; vbroadcastss xmm2, [rdi + rcx*4]
    vmovaps xmm3, xmm0 ; vfmadd231ps xmm3, xmm1, xmm2 /* v = x + g*d */
    mov eax, ebx ; and eax, esi
    vmovlps [rdx + rax*8], xmm3         /* buf[w&mk] = v */
    vfnmadd231ps xmm1, xmm3, xmm2       /* x = d - g*v */
    vmovaps xmm0, xmm1
    inc ecx ; cmp ecx, 4 ; jb .Lap_l
    vmovaps xmm9, xmm0                  /* diffused [inL, inR] */

    /* ---- Interleaved 8-line Prime FDN (Hermite4 via vgatherdps) ---- */
    vmovaps ymm10, [rip + fdn_dcur]
    vaddps ymm10, ymm10, [rip + fdn_dinc]
    vmovaps [rip + fdn_dcur], ymm10
    vmovd xmm0, r8d
    vpbroadcastd ymm0, xmm0
    vcvtdq2ps ymm0, ymm0
    vsubps ymm0, ymm0, ymm10            /* f = w - d */
    vroundps ymm1, ymm0, 9              /* fl */
    vsubps ymm2, ymm0, ymm1             /* mu in [0,1) */
    vcvttps2dq ymm1, ymm1
    vpaddd ymm1, ymm1, [rip + v_n1_i]   /* i0 = fl - 1 */
    lea rdi, [rip + fdn_pool]
    vmovdqa ymm11, [rip + v_fdn_mask]
    vmovdqa ymm12, [rip + v_fdn_lane]
    /* Gather x[-1], x[0], x[+1], x[+2] */
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm4, [rdi + ymm3*4], ymm13   /* xm1 */
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm0, [rdi + ymm3*4], ymm13   /* x0 */
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm5, [rdi + ymm3*4], ymm13   /* x1 */
    vpaddd ymm1, ymm1, [rip + v_1_i]
    vpand ymm3, ymm1, ymm11 ; vpslld ymm3, ymm3, 3 ; vpor ymm3, ymm3, ymm12
    vpcmpeqd ymm13, ymm13, ymm13 ; vgatherdps ymm14, [rdi + ymm3*4], ymm13  /* x2 */

    /* De Soras 10-inst Cubic Hermite4 */
    vmovaps ymm11, [rip + v_half]
    vsubps ymm12, ymm5, ymm4 ; vmulps ymm12, ymm12, ymm11   /* c1 */
    vsubps ymm13, ymm0, ymm5 ; vaddps ymm4, ymm12, ymm13    /* v; w=c1+v */
    vsubps ymm14, ymm14, ymm0 ; vfmadd231ps ymm13, ymm14, ymm11
    vaddps ymm14, ymm4, ymm13 ; vaddps ymm4, ymm4, ymm14    /* a; b_neg=w+a */
    vfmsub213ps ymm14, ymm2, ymm4 ; vfmadd213ps ymm14, ymm2, ymm12
    vfmadd231ps ymm0, ymm14, ymm2       /* m = interpolated 8 lines */

    /* NaN/Inf guard inside tank (vcmpordps + clamp +-8.0) */
    vcmpordps ymm1, ymm0, ymm0 ; vandps ymm0, ymm0, ymm1
    vbroadcastss ymm1, [rip + fc_8] ; vminps ymm0, ymm0, ymm1
    vxorps ymm1, ymm1, [rip + v_sign_mask] ; vmaxps ymm0, ymm0, ymm1

    /* Normalized orthogonal stereo tap extraction */
    vmulps ymm1, ymm0, [rip + v_fdn_tap_l]
    vextractf128 xmm2, ymm1, 1 ; vaddps xmm1, xmm1, xmm2 ; vhaddps xmm1, xmm1, xmm1 ; vhaddps xmm1, xmm1, xmm1
    vmulps ymm2, ymm0, [rip + v_fdn_tap_r]
    vextractf128 xmm3, ymm2, 1 ; vaddps xmm2, xmm2, xmm3 ; vhaddps xmm2, xmm2, xmm2 ; vhaddps xmm2, xmm2, xmm2
    vunpcklps xmm1, xmm1, xmm2          /* [lateL, lateR] */
    vandps xmm2, xmm1, [rip + v_abs_mask] ; vmaxps xmm15, xmm15, xmm2
    vbroadcastss xmm2, [rip + fc_085] ; vfmadd231ps xmm8, xmm1, xmm2 /* ER + 0.85*late */

    /* Jot 1-pole per-line damping + g0 + 15 Hz DC blocker */
    vmovaps ymm1, [rip + fdn_lp]
    vsubps ymm1, ymm1, ymm0
    vmovaps ymm2, [rip + fdn_plp]
    vfmadd213ps ymm1, ymm2, ymm0
    vmovaps [rip + fdn_lp], ymm1
    vmulps ymm0, ymm1, [rip + fdn_g0]
    vmovaps ymm1, [rip + fdn_hp]
    vsubps ymm2, ymm0, ymm1
    vbroadcastss ymm3, [rip + v_fdn_dc15]
    vfmadd231ps ymm1, ymm2, ymm3
    vmovaps [rip + fdn_hp], ymm1
    vsubps ymm0, ymm0, ymm1

    /* Lossless orthogonal matrix Q = D_out * R1 * (H8/sqrt8) * D_in */
    vxorps ymm0, ymm0, [rip + v_fdn_din]
    vpermilps ymm1, ymm0, 0xB1 ; vaddsubps ymm0, ymm1, ymm0
    vpermilps ymm1, ymm0, 0x4E ; vxorps ymm0, ymm0, [rip + v_fdn_scc] ; vaddps ymm0, ymm0, ymm1
    vperm2f128 ymm1, ymm0, ymm0, 0x01 ; vxorps ymm0, ymm0, [rip + v_fdn_sf0] ; vaddps ymm0, ymm0, ymm1
    vmovaps ymm1, [rip + v_fdn_rot1] ; vpermps ymm0, ymm1, ymm0
    vxorps ymm0, ymm0, [rip + v_fdn_dout]
    vbroadcastss ymm1, [rip + v_is8] ; vmulps ymm0, ymm0, ymm1

    /* Unit-norm orthogonal input injection + write */
    vbroadcastss ymm1, xmm9 ; vfmadd231ps ymm0, ymm1, [rip + v_fdn_wl]
    vshufps xmm2, xmm9, xmm9, 0x55 ; vbroadcastss ymm2, xmm2 ; vfmadd231ps ymm0, ymm2, [rip + v_fdn_wr]
    vcmpordps ymm1, ymm0, ymm0 ; vandps ymm0, ymm0, ymm1
    vbroadcastss ymm1, [rip + fc_8] ; vminps ymm0, ymm0, ymm1
    vxorps ymm1, ymm1, [rip + v_sign_mask] ; vmaxps ymm0, ymm0, ymm1
    mov eax, r8d ; shl eax, 5
    vmovaps [rdi + rax], ymm0

    /* Advance pointers & blend dry*gd_ch + wet48 + 0.12*sh48 + rev_out */
    inc r8d ; and r8d, FDN_MASK
    mov [rip + fdn_w], r8d
    inc ebx
    mov eax, [rsp + SF_DLYD] ; inc eax ; and eax, PRE_MASK ; mov [rsp + SF_DLYD], eax

    vbroadcastss xmm1, [rsp + SF_GDCH] ; vmulps xmm6, xmm6, xmm1
    vbroadcastss xmm1, [rip + sh_to_dir] ; vfmadd231ps xmm6, xmm7, xmm1
    vmovss xmm0, [rsp + SF_W48L + r10*4] ; vmovss xmm1, [rsp + SF_W48R + r10*4]
    vunpcklps xmm0, xmm0, xmm1
    vaddps xmm6, xmm6, xmm0
    vaddps xmm6, xmm6, xmm8
    vmovss [r14 + r10*4], xmm6
    vextractps [r14 + 384 + r10*4], xmm6, 1

    inc r10d
    jmp .Lrev_lp
.Lrev_dn:
    mov eax, [rsp + SF_DLYD] ; mov [rip + pre_w], eax
    mov [rip + ap_w], ebx
    mov [rip + fdn_w], r8d
    /* Auto-sleep check */
    vmovss xmm0, [r15 + FP_REV_MIX] ; vmaxss xmm0, xmm0, [rip + fx_p_tgt + FP_REV_MIX]
    vmaxss xmm0, xmm0, [r15 + FP_SH_MIX] ; vmaxss xmm0, xmm0, [rip + fx_p_tgt + FP_SH_MIX]
    vucomiss xmm0, [rip + fc_00001] ; ja .Lwet_merged
    vshufps xmm1, xmm15, xmm15, 0x01 ; vmaxss xmm15, xmm15, xmm1
    vucomiss xmm15, [rip + fc_000001] ; ja .Lwet_merged
    inc DWORD PTR [rip + fx_rev_qcnt]
    cmp DWORD PTR [rip + fx_rev_qcnt], 500 ; jb .Lwet_merged
    mov DWORD PTR [rip + fx_rev_act], 0
    jmp .Lwet_merged

.Lno_rev48:
    /* Mix dry*gd_ch + wet48 (chorus/delay) + 0.12*sh48 */
    vbroadcastss ymm7, [rsp + SF_GDCH]
    vbroadcastss ymm8, [rip + sh_to_dir]
    xor ecx, ecx
.Lmrg_l:
    cmp ecx, r13d ; jae .Lwet_merged
    vmovups ymm0, [r14 + rcx*4] ; vmulps ymm0, ymm0, ymm7
    vaddps ymm0, ymm0, [rsp + SF_W48L + rcx*4]
    vfmadd231ps ymm0, ymm8, [rsp + SF_SH48L + rcx*4]
    vmovups [r14 + rcx*4], ymm0
    vmovups ymm1, [r14 + 384 + rcx*4] ; vmulps ymm1, ymm1, ymm7
    vaddps ymm1, ymm1, [rsp + SF_W48R + rcx*4]
    vfmadd231ps ymm1, ymm8, [rsp + SF_SH48R + rcx*4]
    vmovups [r14 + 384 + rcx*4], ymm1
    add ecx, 8 ; jmp .Lmrg_l
.Lskip_wet:
.Lwet_merged:

    /* ======== STAGE 3: 48 kHz Hollywood Master Bus ======== */
    mov r8d, [rip + m_lim_w]
    vmovss xmm14, [rip + m_lim_g]
    vmovss xmm15, [rip + m_gl_ms]
    xor r10d, r10d
.Lm_lp:
    cmp r10d, r13d
    jae .Lm_dn
    vmovss xmm0, [r14 + r10*4]
    vmovss xmm1, [r14 + 384 + r10*4]
    vunpcklps xmm0, xmm0, xmm1          /* [L, R] */

    /* NaN/Inf guard + clamp +-8.0 */
    vcmpordps xmm1, xmm0, xmm0 ; vandps xmm0, xmm0, xmm1
    vbroadcastss xmm1, [rip + fc_8] ; vminps xmm0, xmm0, xmm1
    vxorps xmm1, xmm1, [rip + v_sign_mask] ; vmaxps xmm0, xmm0, xmm1

    /* 1. sub_hp25 */
    lea rdi, [rip + m_sub_hp] ; lea rsi, [rip + svf_sub_hp25] ; call fx_svf_step

    /* 2. M/S imaging: LR4 side_hp165 (2x BW2) -> side_air2k8 */
    vextractps eax, xmm0, 1 ; vmovd xmm1, eax
    vaddss xmm2, xmm0, xmm1 ; vmulss xmm2, xmm2, [rip + v_half] /* M */
    vsubss xmm3, xmm0, xmm1 ; vmulss xmm3, xmm3, [rip + v_half] /* S */
    vmovaps xmm8, xmm2
    vmovaps xmm0, xmm3 ; lea rdi, [rip + m_side_hp] ; lea rsi, [rip + svf_side_hp140] ; call fx_svf_step
    lea rdi, [rip + m_side_hp2] ; call fx_svf_step
    lea rdi, [rip + m_side_air] ; lea rsi, [rip + svf_side_air] ; call fx_svf_step
    vaddss xmm1, xmm8, xmm0             /* L = M + S */
    vsubss xmm2, xmm8, xmm0             /* R = M - S */
    vunpcklps xmm0, xmm1, xmm2

    /* 3. Tonal EQ: mud_350 -> silk_3800 (-0.3dB) -> air_8500 (+2.8dB) */
    lea rdi, [rip + m_mud]  ; lea rsi, [rip + svf_mud_350]   ; call fx_svf_step
    lea rdi, [rip + m_silk] ; lea rsi, [rip + svf_silk_3800] ; call fx_svf_step
    lea rdi, [rip + m_air]  ; lea rsi, [rip + svf_air_9500]  ; call fx_svf_step

    /* 4. Transformer/Tape Saturation + 10 Hz DC servo (vrcpps+1NR exact) */
    vbroadcastss xmm1, [rip + fc_2p5] ; vminps xmm2, xmm0, xmm1
    vxorps xmm1, xmm1, [rip + v_sign_mask] ; vmaxps xmm2, xmm2, xmm1 /* xc */
    vsubps xmm3, xmm0, xmm2             /* x - xc */
    vbroadcastss xmm1, [rip + fc_042] ; vmulps xmm4, xmm2, xmm1 /* u = 0.42*xc */
    vmulps xmm5, xmm4, xmm4
    vbroadcastss xmm1, [rip + fc_27] ; vaddps xmm6, xmm1, xmm5 ; vmulps xmm4, xmm4, xmm6
    vbroadcastss xmm6, [rip + fc_9] ; vfmadd231ps xmm1, xmm5, xmm6
    vrcpps xmm6, xmm1 ; vmovaps xmm7, [rip + v_one] ; vfnmadd213ps xmm1, xmm6, xmm7 ; vfmadd213ps xmm6, xmm1, xmm6
    vmulps xmm4, xmm4, xmm6
    vbroadcastss xmm1, [rip + fc_inv042] ; vmulps xmm4, xmm4, xmm1
    vmulps xmm2, xmm2, xmm2 ; vbroadcastss xmm1, [rip + fc_0015] ; vfmadd231ps xmm4, xmm2, xmm1
    vbroadcastss xmm1, [rip + fc_sat_tl] ; vfmadd231ps xmm4, xmm3, xmm1
    vmovq xmm1, QWORD PTR [rip + m_sat_dc]
    vbroadcastss xmm2, [rip + fc_sat_dc]
    vsubps xmm3, xmm4, xmm1 ; vfmadd231ps xmm1, xmm3, xmm2
    vmovq QWORD PTR [rip + m_sat_dc], xmm1
    vsubps xmm0, xmm4, xmm1

    /* 5. ult_lp19k */
    lea rdi, [rip + m_ult_lp] ; lea rsi, [rip + svf_ult_lp19k] ; call fx_svf_step
    vmovaps xmm9, xmm0                  /* save [L, R] */

    /* 6. Soft-knee log2 glue compressor (-14 dBFS, 2:1, +1.5 dB makeup) */
    vmulps xmm1, xmm9, xmm9
    vshufps xmm2, xmm1, xmm1, 0x01 ; vaddss xmm1, xmm1, xmm2 ; vmulss xmm1, xmm1, [rip + v_half]
    vsubss xmm1, xmm1, xmm15 ; vfmadd231ss xmm15, xmm1, [rip + fc_ms_a]
    vmaxss xmm1, xmm15, [rip + fc_ms_min]
    vmovd eax, xmm1 ; mov ecx, eax ; shr ecx, 23 ; sub ecx, 127
    and eax, 0x007FFFFF ; or eax, 0x3F800000 ; vmovd xmm2, eax /* m in [1,2) */
    vcvtsi2ss xmm3, xmm3, ecx
    vmovss xmm4, [rip + fc_l2_c2] ; vfmadd213ss xmm4, xmm2, [rip + fc_l2_c1]
    vfmadd213ss xmm4, xmm2, [rip + fc_l2_c0] ; vaddss xmm4, xmm4, xmm3 /* log2_ms */
    vaddss xmm4, xmm4, [rip + fc_gl_thr] /* over */
    vmovss xmm5, [rip + fc_gl_hw]
    vxorps xmm6, xmm5, [rip + v_sign_mask]
    vxorps xmm0, xmm0, xmm0             /* tgr = 0 */
    vucomiss xmm4, xmm6 ; jbe .Lgl_done
    vucomiss xmm4, xmm5 ; jae .Lgl_hi
    vaddss xmm0, xmm4, xmm5 ; vmulss xmm0, xmm0, xmm0 ; vmulss xmm0, xmm0, [rip + fc_gl_ksc]
    jmp .Lgl_done
.Lgl_hi:
    vmulss xmm0, xmm4, [rip + fc_gl_n025]
.Lgl_done:
    vmovss xmm1, [rip + m_gl_grf]
    vmovss xmm2, [rip + fc_gl_fr] ; vucomiss xmm0, xmm1 ; jae .Lgl_f1 ; vmovss xmm2, [rip + fc_gl_fa]
.Lgl_f1:
    vsubss xmm3, xmm0, xmm1 ; vfmadd231ss xmm1, xmm3, xmm2 ; vmovss [rip + m_gl_grf], xmm1
    vmovss xmm4, [rip + m_gl_grs]
    vmovss xmm2, [rip + fc_gl_sr] ; vucomiss xmm0, xmm4 ; jae .Lgl_s1 ; vmovss xmm2, [rip + fc_gl_sa]
.Lgl_s1:
    vsubss xmm3, xmm0, xmm4 ; vfmadd231ss xmm4, xmm3, xmm2 ; vmovss [rip + m_gl_grs], xmm4
    vminss xmm0, xmm1, xmm4
    vmaxss xmm0, xmm0, [rip + fc_gl_n6]
    vxorps xmm1, xmm1, xmm1 ; vminss xmm0, xmm0, xmm1
    vroundss xmm1, xmm0, xmm0, 9 ; vcvttss2si eax, xmm1 ; vsubss xmm2, xmm0, xmm1
    vmovss xmm3, [rip + fc_e2_c3] ; vfmadd213ss xmm3, xmm2, [rip + fc_e2_c2]
    vfmadd213ss xmm3, xmm2, [rip + fc_e2_c1] ; vfmadd213ss xmm3, xmm2, [rip + fc_1]
    add eax, 127 ; shl eax, 23 ; vmovd xmm4, eax ; vmulss xmm3, xmm3, xmm4
    vmulss xmm3, xmm3, [rip + fc_gl_mkup]
    vbroadcastss xmm3, xmm3 ; vmulps xmm9, xmm9, xmm3

    /* 7. True-Peak Lookahead Soft Limiter (LA=32, 6-tap Kaiser) + C2 ceiling */
    /* Shift tp_l/r[0..5] right by 1, insert new sample at index 0 */
    lea rdi, [rip + m_tp_l]
    lea rsi, [rip + m_tp_r]
    mov eax, [rdi + 16] ; mov [rdi + 20], eax ; mov eax, [rdi + 12] ; mov [rdi + 16], eax
    mov eax, [rdi + 8]  ; mov [rdi + 12], eax ; mov eax, [rdi + 4]  ; mov [rdi + 8], eax
    mov eax, [rdi]      ; mov [rdi + 4], eax  ; vmovss [rdi], xmm9
    mov eax, [rsi + 16] ; mov [rsi + 20], eax ; mov eax, [rsi + 12] ; mov [rsi + 16], eax
    mov eax, [rsi + 8]  ; mov [rsi + 12], eax ; mov eax, [rsi + 4]  ; mov [rsi + 8], eax
    mov eax, [rsi]      ; mov [rsi + 4], eax  ; vextractps [rsi], xmm9, 1

    call .Lkaiser_pk ; vmovaps xmm7, xmm0
    mov rdi, rsi ; call .Lkaiser_pk ; vmaxss xmm7, xmm7, xmm0

    vmovss xmm1, [rip + fc_1]
    vmovss xmm2, [rip + fc_lim_th]
    vucomiss xmm7, xmm2 ; jbe .Llim_tgt
    vdivss xmm1, xmm2, xmm7
.Llim_tgt:
    vmovss xmm2, [rip + fc_lim_rel]
    vucomiss xmm1, xmm14 ; jae .Llim_st ; vmovss xmm2, [rip + fc_lim_att]
.Llim_st:
    vsubss xmm1, xmm1, xmm14 ; vfmadd231ss xmm14, xmm1, xmm2

    /* Read delayed sample (32 samples ago) & store current sample */
    lea rdi, [rip + lim_buf_l] ; lea rsi, [rip + lim_buf_r]
    vmovss xmm0, [rdi + r8*4] ; vmovss xmm1, [rsi + r8*4]
    vmovss [rdi + r8*4], xmm9 ; vextractps [rsi + r8*4], xmm9, 1
    inc r8d ; and r8d, LIM_MASK
    vunpcklps xmm0, xmm0, xmm1
    vbroadcastss xmm1, xmm14 ; vmulps xmm0, xmm0, xmm1

    /* C2 algebraic soft-ceiling (knee=0.75, ceil=0.870) */
    vandps xmm1, xmm0, [rip + v_abs_mask]
    vandps xmm2, xmm0, [rip + v_sign_mask]
    vbroadcastss xmm3, [rip + fc_c2_knee]
    vcmpps xmm4, xmm1, xmm3, 14         /* |x| > 0.75 */
    vsubps xmm5, xmm1, xmm3 ; vbroadcastss xmm6, [rip + fc_c2_ispan] ; vmulps xmm5, xmm5, xmm6 /* u */
    vmulps xmm6, xmm5, xmm5 ; vbroadcastss xmm7, [rip + fc_1] ; vaddps xmm6, xmm6, xmm7
    vrsqrtps xmm7, xmm6
    vmulps xmm8, xmm7, xmm7 ; vmulps xmm8, xmm8, xmm6
    vbroadcastss xmm1, [rip + fc_half_neg] ; vfmadd213ps xmm8, xmm1, [rip + fc_1p5_v]
    vmulps xmm7, xmm7, xmm8             /* rsqrt_nr(1 + u^2) */
    vmulps xmm5, xmm5, xmm7 ; vbroadcastss xmm6, [rip + fc_c2_span] ; vfmadd213ps xmm5, xmm6, xmm3
    vorps xmm5, xmm5, xmm2
    vblendvps xmm0, xmm0, xmm5, xmm4

    vmovss [r14 + r10*4], xmm0
    vextractps [r14 + 384 + r10*4], xmm0, 1
    inc r10d
    jmp .Lm_lp
.Lm_dn:
    mov [rip + m_lim_w], r8d
    vmovss [rip + m_lim_g], xmm14
    vmovss [rip + m_gl_ms], xmm15

    /* ======== STAGE 4: 8-wide Telemetry + Deterministic AVX2 TPDF Dither -> S16LE ======== */
    vmovq xmm12, QWORD PTR [rip + fx_peak_l]
    vmovdqa ymm13, [rip + fx_dither_l]
    vmovdqa ymm14, [rip + fx_dither_r]
    vmovdqa ymm15, [rip + v_lcg_m]
    vmovdqa ymm11, [rip + v_lcg_a]
    vbroadcastss ymm6, [rip + fc_32767]
    vbroadcastss ymm7, [rip + fc_n32768]
    vbroadcastss ymm8, [rip + fc_i2_24]
    mov r8d, [rip + fx_scope_pos]
    lea r9, [rip + fx_scope_l]
    xor ebx, ebx
.Lout_lp:
    cmp ebx, r13d
    jae .Lout_dn
    vmovups ymm0, [r14 + rbx*4]
    vmovups ymm1, [r14 + 384 + rbx*4]
    /* Final NaN/Inf guard + clamp +-1.0 */
    vcmpordps ymm2, ymm0, ymm0 ; vandps ymm0, ymm0, ymm2
    vcmpordps ymm2, ymm1, ymm1 ; vandps ymm1, ymm1, ymm2
    vbroadcastss ymm4, [rip + fc_1] ; vxorps ymm5, ymm4, [rip + v_sign_mask]
    vminps ymm0, ymm0, ymm4 ; vmaxps ymm0, ymm0, ymm5
    vminps ymm1, ymm1, ymm4 ; vmaxps ymm1, ymm1, ymm5

    /* Peak & scope telemetry (identical ABI to v3!) */
    vunpcklps xmm2, xmm0, xmm1
    vandps xmm3, xmm2, [rip + v_abs_mask]
    vbroadcastss xmm4, [rip + fc_pk_dec] ; vmulps xmm12, xmm12, xmm4 ; vmaxps xmm12, xmm12, xmm3
    vmulss xmm3, xmm2, [rip + fc_32767] ; vcvtss2si eax, xmm3
    mov [r9 + r8*2], ax ; inc r8d ; and r8d, FX_SCOPE_LEN - 1

    /* Scale by 32767.0 + deterministic TPDF dither in [-1.0, +1.0] LSB */
    vpmulld ymm13, ymm13, ymm15 ; vpaddd ymm13, ymm13, ymm11 ; vpsrld ymm2, ymm13, 8
    vpmulld ymm13, ymm13, ymm15 ; vpaddd ymm13, ymm13, ymm11 ; vpsrld ymm3, ymm13, 8
    vpsubd ymm2, ymm2, ymm3 ; vcvtdq2ps ymm2, ymm2 ; vmulps ymm2, ymm2, ymm8
    vmulps ymm0, ymm0, ymm6 ; vaddps ymm0, ymm0, ymm2
    vminps ymm0, ymm0, ymm6 ; vmaxps ymm0, ymm0, ymm7 ; vcvtps2dq ymm0, ymm0

    vpmulld ymm14, ymm14, ymm15 ; vpaddd ymm14, ymm14, ymm11 ; vpsrld ymm2, ymm14, 8
    vpmulld ymm14, ymm14, ymm15 ; vpaddd ymm14, ymm14, ymm11 ; vpsrld ymm3, ymm14, 8
    vpsubd ymm2, ymm2, ymm3 ; vcvtdq2ps ymm2, ymm2 ; vmulps ymm2, ymm2, ymm8
    vmulps ymm1, ymm1, ymm6 ; vaddps ymm1, ymm1, ymm2
    vminps ymm1, ymm1, ymm6 ; vmaxps ymm1, ymm1, ymm7 ; vcvtps2dq ymm1, ymm1

    vpunpckldq ymm2, ymm0, ymm1
    vpunpckhdq ymm3, ymm0, ymm1
    vpackssdw ymm2, ymm2, ymm3
    vmovdqu [r12 + rbx*4], ymm2
    add ebx, 8
    jmp .Lout_lp
.Lout_dn:
    mov [rip + fx_scope_pos], r8d
    vmovq QWORD PTR [rip + fx_peak_l], xmm12
    vmovdqa [rip + fx_dither_l], ymm13
    vmovdqa [rip + fx_dither_r], ymm14
    mov rsp, [rsp + SF_OLDRSP]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* 1-channel DF2T biquad: rdi untouched, rsi=coeffs[b0,b1,b2,a1,a2], xmm0=x, xmm9=[z1,z2] */
.Ldf2t_1:
    vmulss xmm1, xmm0, [rsi] ; vaddss xmm1, xmm1, xmm9       /* y = b0*x + z1 */
    vshufps xmm2, xmm9, xmm9, 0x55                          /* z2 */
    vmulss xmm3, xmm0, [rsi + 4] ; vfnmadd231ss xmm3, xmm1, [rsi + 12] ; vaddss xmm3, xmm3, xmm2
    vmulss xmm2, xmm0, [rsi + 8] ; vfnmadd231ss xmm2, xmm1, [rsi + 16]
    vunpcklps xmm9, xmm3, xmm2
    vmovaps xmm0, xmm1
    ret

/* 6-tap Kaiser true-peak max(|b[2]|,|b[3]|,|p25|,|p50|,|p75|) on rdi=buf[6] (unrolled) */
.Lkaiser_pk:
    lea rcx, [rip + k_h50]
    lea rdx, [rip + k_h25]
    vmovss xmm4, [rdi]      ; vmulss xmm1, xmm4, [rcx]      ; vmulss xmm2, xmm4, [rdx]      ; vmulss xmm3, xmm4, [rdx + 20]
    vmovss xmm4, [rdi + 4]  ; vfmadd231ss xmm1, xmm4, [rcx + 4]  ; vfmadd231ss xmm2, xmm4, [rdx + 4]  ; vfmadd231ss xmm3, xmm4, [rdx + 16]
    vmovss xmm4, [rdi + 8]  ; vfmadd231ss xmm1, xmm4, [rcx + 8]  ; vfmadd231ss xmm2, xmm4, [rdx + 8]  ; vfmadd231ss xmm3, xmm4, [rdx + 12]
    vmovss xmm5, [rdi + 12] ; vfmadd231ss xmm1, xmm5, [rcx + 12] ; vfmadd231ss xmm2, xmm5, [rdx + 12] ; vfmadd231ss xmm3, xmm5, [rdx + 8]
    vmovss xmm6, [rdi + 16] ; vfmadd231ss xmm1, xmm6, [rcx + 16] ; vfmadd231ss xmm2, xmm6, [rdx + 16] ; vfmadd231ss xmm3, xmm6, [rdx + 4]
    vmovss xmm6, [rdi + 20] ; vfmadd231ss xmm1, xmm6, [rcx + 20] ; vfmadd231ss xmm2, xmm6, [rdx + 20] ; vfmadd231ss xmm3, xmm6, [rdx]
    vandps xmm0, xmm1, [rip + v_abs_mask]
    vandps xmm2, xmm2, [rip + v_abs_mask] ; vmaxss xmm0, xmm0, xmm2
    vandps xmm3, xmm3, [rip + v_abs_mask] ; vmaxss xmm0, xmm0, xmm3
    vandps xmm4, xmm4, [rip + v_abs_mask] ; vmaxss xmm0, xmm0, xmm4
    vandps xmm5, xmm5, [rip + v_abs_mask] ; vmaxss xmm0, xmm0, xmm5
    ret

/* Extra aligned constants referenced above */
.section .rodata
.balign 32
v_n1_i:       .long -1, -1, -1, -1, -1, -1, -1, -1
v_1_i:        .long 1, 1, 1, 1, 1, 1, 1, 1
fc_1p5_v:     .float 1.5, 1.5, 1.5, 1.5
fc_half_neg:  .float -0.5
fc_inv96:     .float 0.0104166667
fc_inv_2pi:   .float 0.1591549431
fc_23900:     .float 23900.0

.section .note.GNU-stack,"",@progbits
