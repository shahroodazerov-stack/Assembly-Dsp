/*
 * CELLULOID 86 — pure x86-64 assembly polyphonic synthesizer engine.
 * SSE2 only, no libc, no external data.  See include/celluloid.inc.
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ---------------- voice record (352 bytes) ---------------- */
.equ V_ACTIVE,   0
.equ V_GATE,     4
.equ V_NOTE,     8
.equ V_AGE,      12
.equ V_VEL,      16
.equ V_FREQ,     20
.equ V_INC1,     24
.equ V_INC2,     28
.equ V_INC_SUB,  32
.equ V_INC3,     36   /* companion / aux L */
.equ V_INC4,     40   /* companion R */
.equ V_INC5,     44   /* bass 2nd harmonic / metal partial */
.equ V_INC6,     48   /* bass 3rd harmonic */
.equ V_PH1,      52
.equ V_PH2,      56
.equ V_PH_SUB,   60
.equ V_PH3,      64
.equ V_PH4,      68
.equ V_PH5,      72
.equ V_PH6,      76
.equ V_LFO_PH,   80
.equ V_LFO_SH,   84
.equ V_ENV,      88
.equ V_STAGE,    92
.equ V_NOISE,    96
.equ V_G_LEFT,   100
.equ V_G_RIGHT,  104
.equ V_RES_K,    108
.equ V_F1_I1,    112
.equ V_F1_I2,    116
.equ V_F1_J1,    120
.equ V_F1_J2,    124
.equ V_F2_I1,    128
.equ V_F2_I2,    132
.equ V_F2_J1,    136
.equ V_F2_J2,    140
.equ V_FENV,     144
.equ V_FENV_COEF,148
.equ V_FENV_AMT, 152
.equ V_VEL_OCT,  156
.equ V_PENV_D,   160
.equ V_PENV_COEF,164
.equ V_DRIFT_ST, 168
.equ V_DRIFT_VAL,172
.equ V_DRIFT_AMT,176
.equ V_TENV,     180
.equ V_NOISE2,   184
.equ V_FILT_CUR, 188
.equ V_FILT_STEP,192
.equ V_PLUCK,    196
.equ V_AUX_PH,   200
.equ V_FORM_I1,  204
.equ V_FORM_I2,  208
.equ V_FORM_J1,  212
.equ V_FORM_J2,  216
.equ V_SS1_PH,   220   /* 7 floats: stereo supersaw bank 1 phases */
.equ V_SS1_INC,  248   /* 7 floats */
.equ V_SS2_PH,   276   /* 7 floats: stereo supersaw bank 2 phases */
.equ V_SS2_INC,  304   /* 7 floats */
.equ V_FORM2_I1, 332   /* second vowel formant state (L) */
.equ V_FORM2_I2, 336
.equ V_FORM2_J1, 340   /* second vowel formant state (R) */
.equ V_FORM2_J2, 344
.equ V_PAN_L,    348   /* per-voice stereo pan gain L */
.equ V_PAN_R,    352   /* per-voice stereo pan gain R */
.equ V_ARP_PH,   356   /* chord-safe Arp Pulse phase */
.equ V_ARP_STEP, 360   /* alternating step bit (0/1) for octave ping */
.equ V_TRANS_LP_L, 364 /* LP state for felt hammer / breath chiff L */
.equ V_TRANS_LP_R, 368 /* LP state for felt hammer / breath chiff R */
.equ V_BREATH_HP_L, 372 /* HP state for flute breath-jet band-pass L */
.equ V_BREATH_HP_R, 376 /* HP state for flute breath-jet band-pass R */
.equ V_ARP_ENV,  380   /* decaying pulse envelope for Arp Pulse */
.equ V_SIZE,     384

/* ---------------- rodata constants ---------------- */
.section .rodata
.align 16
abs_mask:   .long 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
sign_mask:  .long 0x80000000, 0x80000000, 0x80000000, 0x80000000
fc_zero:    .float 0.0
fc_one:     .float 1.0
fc_negone:  .float -1.0
fc_two:     .float 2.0
fc_four:    .float 4.0
fc_five:    .float 5.0
fc_16:      .float 16.0
fc_025:     .float 0.25
fc_075:     .float 0.75
fc_05:      .float 0.5
fc_038:     .float 0.38
fc_037:     .float 0.37
fc_041:     .float 0.41
fc_078:     .float 0.78
fc_060:     .float 0.6
fc_040:     .float 0.4
fc_027:     .float 27.0
fc_09:      .float 9.0
fc_neg3:    .float -3.0
fc_pos3:    .float 3.0
fc_32760:   .float 32760.0
fc_inv255:  .float 0.003921568627451
fc_inv127:  .float 0.007874015748031
fc_e1:      .float 0.69314718056
fc_e2:      .float 0.24022650696
fc_e3:      .float 0.05550410866
fc_e4:      .float 0.00961812911
fc_e5:      .float 0.00133335581
fc_neg60:   .float -60.0
fc_40:      .float 40.0
fc_expmax:  .float 1.0e12
fc_105:     .float 105.0
fc_10:      .float 10.0
fc_45:      .float 45.0
fc_145:     .float 1.45
fc_pi:      .float 3.14159265358979
fc_1414:    .float 1.41421356237
fc_115:     .float 1.15
fc_550:     .float 550.0
fc_192:     .float 192.0
fc_576:     .float 576.0
fc_chorus_inc: .float 0.00000729166667   /* 0.35 Hz / 48000 */
fc_035:     .float 0.35
fc_080:     .float 0.82
fc_046:     .float 0.46
fc_088:     .float 0.88
fc_062:     .float 0.62
fc_016:     .float 0.16
fc_25:      .float 0.25
fc_35:      .float 3.5
fc_03:      .float 0.3
fc_22:      .float 2.2
fc_07:      .float 0.7
fc_0001:    .float 0.0001
fc_00008:   .float 0.00008
fc_0004:    .float 0.0004
fc_0008:   .float 0.0008
fc_rng_scale: .float 0.00003051944    /* 2/65535 */
fc_110:     .float 1.10
fc_024:     .float 0.24
fc_014:     .float 0.14
fc_012:     .float 0.12
fc_658:     .float 0.658
fc_11:      .float 1.1
fc_80:      .float 80.0
fc_20:      .float 20.0
fc_008:     .float 0.08
fc_004:     .float 0.04
fc_006:     .float 0.06
fc_007:     .float 0.07
fc_04:      .float 0.4
fc_06:      .float 0.6
fc_08:      .float 0.8
fc_085:     .float 0.85
fc_090:     .float 0.9
fc_010:     .float 0.10
fc_020:     .float 0.20
fc_026:     .float 0.26
fc_028:     .float 0.28
fc_030:     .float 0.30
fc_032:     .float 0.32
fc_034:     .float 0.34
fc_036:     .float 0.36
fc_042:     .float 0.42
fc_048:     .float 0.48
fc_052:     .float 0.52
fc_055:     .float 0.55
fc_065:     .float 0.65
fc_0002:    .float 0.002
fc_0003:    .float 0.003
fc_0006:    .float 0.006
fc_001:     .float 0.01
fc_dectime: .float 0.01
fc_reltime: .float 0.02
fc_002:     .float 0.02
fc_005:     .float 0.05
fc_5:       .float 5.0
fc_6:       .float 6.0
fc_8:       .float 8.0
fc_18:      .float 18.0
fc_30:      .float 30.0
fc_32:      .float 3.2
fc_12d:     .float 12.0
fc_440:     .float 440.0
fc_48000:   .float 48000.0
fc_864:     .float 8.64
fc_935:     .float 9.35
fc_19000:   .float 19000.0
fc_104:     .float 1.04
fc_0020833: .float 0.0208333333
fc_swidth:  .float 0.006
fc_vel_pivot:   .float 0.62
fc_vel_scale:   .float 1.8
fc_fenv_scale:  .float 3.0
fc_fenv_tmin:   .float 0.012
fc_fenv_tspan:  .float 2.5
fc_fenv_k:      .float 5.0
fc_penv_tmin:   .float 0.005
fc_penv_k:      .float 5.0
fc_inv12:       .float 0.0833333333
fc_drift_scale: .float 0.06
fc_drift_smooth:.float 0.0006
fc_tenv_coef:   .float 0.010
fc_ens_main:    .float 0.78
fc_ens_comp:    .float 0.42
fc_neg4:        .float -4.0
fc_ch_b_base:   .float 320.0
fc_ch_b_depth:  .float 96.0
fc_12v:         .float 1.2
fc_022:         .float 0.22
fc_vib:         .float 0.012
fc_trans_0:     .float 0.03
fc_trans_1:     .float 0.0
fc_trans_2:     .float 0.0
fc_trans_3:     .float 0.02
fc_trans_4:     .float 0.10
fc_trans_5:     .float 0.05
fc_trans_6:     .float 0.06
fc_trans_7:     .float 0.22
fc_0625:    .float 0.0625
fc_det_div: .float 0.0416666667
fc_ss1:     .float 0.35
fc_ss2:     .float 0.65
fc_comp7:   .float 0.70
fc_comp4:   .float 0.35
fc_fm_env0: .float 0.12
fc_fm_env1: .float 0.88
fc_fm_vel0: .float 0.55
fc_fm_vel1: .float 0.45
fc_fm_phr:  .float 0.006
fc_pluck_a: .float 0.42
fc_pluck_b: .float 0.58
fc_pluck_t: .float 2.5
fc_pluck_min: .float 1.2
fc_pluck_max: .float 8.0
fc_vel_tr0: .float 0.30
fc_vel_tr1: .float 0.70
fc_form_g:  .float 0.0471588
fc_form_k:  .float 0.32
fc_form_gain: .float 0.80
fc_form2_g: .float 0.0773843
fc_form2_k: .float 0.42
fc_form2_gain: .float 0.45
fc_draw2:   .float 0.30
fc_draw3:   .float 0.20
fc_draw4:   .float 0.12
fc_bass_h2: .float 0.22
fc_bass_h3: .float 0.10
fc_metal:   .float 0.16
fc_metal_ratio: .float 2.76
fc_inv100:  .float 0.01
fc_felt_lp: .float 0.10
fc_breath_lp: .float 0.24
fc_breath_hp: .float 0.045
fc_brass_oct: .float -1.9
fc_vib_delay_off: .float 4800.0
fc_vib_delay_inv: .float 0.00005208333 /* 1 / 19200 (~400 ms bloom) */
fc_arp_base_hz: .float 2.4
fc_arp_span_hz: .float 4.2
fc_arp_dec: .float 0.00024
fc_arp_floor: .float 0.28
fc_arp_span: .float 0.72
fc_arp_filt: .float 1.15
fc_arp_ping: .float 0.20
fc_pan_base: .float 0.16
fc_pan_max:  .float 0.45
fc_pan_div:  .float 32.0
fc_pan_min_n: .long 50
fc_draw2_lo: .float 0.12
fc_draw2_hi: .float 0.34
fc_draw3_lo: .float 0.04
fc_draw3_hi: .float 0.28
fc_draw4_lo: .float 0.01
fc_draw4_hi: .float 0.22
fc_f_r_off:  .float 1.045
fc_f_lfo_mod: .float 0.28
fc_1_8:      .float 1.8
fc_0_8:      .float 0.8
fc_0_35:     .float 0.35
fc_0_18:     .float 0.18
fc_0_32:     .float 0.32
fc_0_50:     .float 0.50
fc_0_15:     .float 0.15
fc_0_12:     .float 0.12
fc_2_2:      .float 2.2
fc_flute_chiff: .float 0.22
fc_bow_puff: .float 0.035
fc_felt_tr:  .float 0.095
fc_harp_tr:  .float 0.085
fc_hit_tr:   .float 0.24
fc_00018:    .float 0.00018
fc_19200:    .float 19200.0
fc_0_45:     .float 0.45
fc_2_6:      .float 2.6

/* per-feel choir formant centers (SVF g = tan(pi*f/48000)) */
.align 16
cat_form1_g:
  .float 0.049, 0.025, 0.030, 0.036, 0.038, 0.046, 0.052, 0.033
  .float 0.042, 0.029, 0.031, 0.056, 0.040, 0.054, 0.035, 0.050
.align 16
cat_form2_g:
  .float 0.082, 0.054, 0.062, 0.072, 0.070, 0.080, 0.088, 0.064
  .float 0.076, 0.058, 0.060, 0.095, 0.075, 0.092, 0.068, 0.086

.align 16
fm_ratios:      .float 1.0, 1.5, 2.0, 2.76, 3.5, 4.0, 1.41421356, 0.5

/* stereo 7-saw supersaw pan gains (L, R) per detuned saw */
.align 16
ss_gain_l: .float 0.26, 0.185, 0.056, 0.145, 0.032, 0.112, 0.0
ss_gain_r: .float 0.26, 0.056, 0.185, 0.032, 0.145, 0.0, 0.112
/* per-engine loudness trims (calibrated) */
engine_trim: .float 0.60, 0.62, 2.12, 0.78, 2.35, 0.49, 0.63, 1.35
/* transient decay coefficient per engine */
trans_coefs: .float 0.01, 0.01, 0.01, 0.01, 0.003, 0.005, 0.004, 0.0025
/* voice phase fields randomised on note-on (word offsets, 0xFFFF terminator) */
ph_rand_offsets:
  .word V_PH1, V_PH2, V_PH3, V_PH4, V_PH5, V_PH6
  .word V_SS1_PH, V_SS1_PH+4, V_SS1_PH+8, V_SS1_PH+12, V_SS1_PH+16, V_SS1_PH+20, V_SS1_PH+24
  .word V_SS2_PH, V_SS2_PH+4, V_SS2_PH+8, V_SS2_PH+12, V_SS2_PH+16, V_SS2_PH+20, V_SS2_PH+24
  .word 0xFFFF

/* ---------------- bss state ---------------- */
.section .bss
.align 16
dsp_preset:   .zero 8
dsp_macro_offs: .zero 8
p_engine:     .zero 4
p_texture:    .zero 4
p_cat:        .zero 4
p_wave1:      .zero 4
p_wave2:      .zero 4
p_ftype:      .zero 4
p_lfo_shape:  .zero 4
p_osc1_gain:  .zero 4
p_osc2_gain:  .zero 4
p_sub_gain:   .zero 4
p_noise_gain: .zero 4
p_ring_gain:  .zero 4
p_fm_index:   .zero 4
p_osc2_ratio: .zero 4
p_osc1_ratio: .zero 4
p_cutoff_hz:  .zero 4
p_res_k:      .zero 4
p_drive_gain: .zero 4
p_drive_norm: .zero 4
p_att_inc:    .zero 4
p_dec_coeff:  .zero 4
p_sustain:    .zero 4
p_rel_coeff:  .zero 4
p_lfo_inc:    .zero 4
p_lfo_depth:  .zero 4
p_vib:        .zero 4
p_lfo_flt:    .zero 4
p_lfo_trem:   .zero 4
p_voice_gain: .zero 4
p_fenv_amt:   .zero 4
p_fenv_coef:  .zero 4
p_vel_sens:   .zero 4
p_penv_ratio: .zero 4
p_penv_coef:  .zero 4
p_drift_amt:  .zero 4
p_transient_gain: .zero 4
p_trans_0:    .zero 4
p_trans_coef: .zero 4
p_det:        .zero 4
p_comp_main:  .zero 4
p_comp_side:  .zero 4
p_pluck_coef: .zero 4
p_draw2:      .zero 4
p_draw3:      .zero 4
p_draw4:      .zero 4
p_form1_g:    .zero 4
p_form2_g:    .zero 4
p_arp_inc:    .zero 4
p_pan_width:  .zero 4
rev_pre_w:    .zero 4
rev_lp:       .zero 8
dsp_tail:     .zero 4
dsp_rng:      .zero 4
.align 16
dsp_voices:   .zero 16*V_SIZE
.align 16
.globl mix_buf
mix_buf:      .zero 2048          /* 256 frames stereo float: L at 0, R at MIX_BUF_R_OFFSET */
.align 16
dsp_zero_preset: .zero PRESET_SIZE


/* ================================================================== */
/* Internal math helpers.  Convention: helpers may clobber             */
/* xmm0-xmm7 and caller-saved GPRs; they preserve xmm8-xmm15.           */
/* ================================================================== */
.section .text

/* 2^x -> xmm0 */
dsp_exp2:
  maxss xmm0, [rip + fc_neg60]
  minss xmm0, [rip + fc_40]
  movaps xmm1, xmm0
  cvttss2si eax, xmm1
  cvtsi2ss xmm2, eax
  subss xmm1, xmm2
  xorps xmm2, xmm2
  ucomiss xmm1, xmm2
  jae .Le2_1
  sub eax, 1
  addss xmm1, [rip + fc_one]
.Le2_1:
  movss xmm2, [rip + fc_e5]
  mulss xmm2, xmm1
  addss xmm2, [rip + fc_e4]
  mulss xmm2, xmm1
  addss xmm2, [rip + fc_e3]
  mulss xmm2, xmm1
  addss xmm2, [rip + fc_e2]
  mulss xmm2, xmm1
  addss xmm2, [rip + fc_e1]
  mulss xmm2, xmm1
  addss xmm2, [rip + fc_one]
  add eax, 127
  cmp eax, 1
  jl .Le2_zero
  cmp eax, 254
  jg .Le2_max
  shl eax, 23
  movd xmm3, eax
  mulss xmm2, xmm3
  movaps xmm0, xmm2
  ret
.Le2_zero:
  xorps xmm0, xmm0
  ret
.Le2_max:
  movss xmm0, [rip + fc_expmax]
  ret

/* sin(2*pi*p), p in [0,1) -> xmm0.  Uses xmm0-xmm4. */
dsp_sin_phase:
  addss xmm0, xmm0
  subss xmm0, [rip + fc_one]        /* u = 2p-1 */
  movaps xmm1, xmm0
  andps xmm1, [rip + abs_mask]      /* a = |u| */
  movss xmm2, [rip + fc_one]
  subss xmm2, xmm1                  /* 1-a */
  mulss xmm0, xmm2                  /* t = u*(1-a) signed */
  mulss xmm1, xmm2                  /* |t| */
  movaps xmm3, xmm1
  mulss xmm3, [rip + fc_four]
  movss xmm4, [rip + fc_five]
  subss xmm4, xmm3
  mulss xmm0, [rip + fc_16]
  divss xmm0, xmm4
  xorps xmm0, [rip + sign_mask]     /* sin(2*pi*p) = -16t/(5-4|t|) */
  ret

/* polyBLEP: t=xmm0, dt=xmm1 -> xmm0; clobbers xmm0-xmm3 */
dsp_blep:
  ucomiss xmm0, xmm1
  jb .Lbl_low
  movss xmm2, [rip + fc_one]
  subss xmm2, xmm1
  ucomiss xmm0, xmm2
  ja .Lbl_high
  xorps xmm0, xmm0
  ret
.Lbl_low:
  divss xmm0, xmm1
  movaps xmm2, xmm0
  addss xmm2, xmm2
  movaps xmm3, xmm0
  mulss xmm3, xmm0
  subss xmm2, xmm3
  subss xmm2, [rip + fc_one]
  movaps xmm0, xmm2
  ret
.Lbl_high:
  subss xmm0, [rip + fc_one]
  divss xmm0, xmm1
  movaps xmm2, xmm0
  mulss xmm2, xmm0
  addss xmm2, xmm0
  addss xmm2, xmm0
  addss xmm2, [rip + fc_one]
  movaps xmm0, xmm2
  ret

/* saw: xmm0=ph, xmm1=inc -> xmm0; preserves xmm4,xmm5 */
dsp_wave_saw:
  movaps xmm6, xmm0
  movaps xmm7, xmm1
  call dsp_blep
  movaps xmm2, xmm6
  addss xmm2, xmm2
  subss xmm2, [rip + fc_one]
  subss xmm2, xmm0
  movaps xmm0, xmm2
  ret

/* square: xmm0=ph, xmm1=inc -> xmm0 */
dsp_wave_square:
  movaps xmm6, xmm0
  movaps xmm7, xmm1
  call dsp_blep
  movaps xmm4, xmm0
  movaps xmm0, xmm6
  addss xmm0, [rip + fc_05]
  ucomiss xmm0, [rip + fc_one]
  jb .Lsq1
  subss xmm0, [rip + fc_one]
.Lsq1:
  movaps xmm1, xmm7
  call dsp_blep
  movss xmm1, [rip + fc_one]
  ucomiss xmm6, [rip + fc_05]
  jb .Lsq2
  movss xmm1, [rip + fc_negone]
.Lsq2:
  addss xmm1, xmm4
  subss xmm1, xmm0
  movaps xmm0, xmm1
  ret

/* pulse 25% */
dsp_wave_pulse:
  movaps xmm6, xmm0
  movaps xmm7, xmm1
  call dsp_blep
  movaps xmm4, xmm0
  movaps xmm0, xmm6
  addss xmm0, [rip + fc_075]
  ucomiss xmm0, [rip + fc_one]
  jb .Lpu1
  subss xmm0, [rip + fc_one]
.Lpu1:
  movaps xmm1, xmm7
  call dsp_blep
  movss xmm1, [rip + fc_one]
  ucomiss xmm6, [rip + fc_025]
  jb .Lpu2
  movss xmm1, [rip + fc_negone]
.Lpu2:
  addss xmm1, xmm4
  subss xmm1, xmm0
  movaps xmm0, xmm1
  ret

/* wave evaluator: eax=wave, xmm0=ph, xmm1=inc -> xmm0 */
dsp_wave_eval:
  movaps xmm6, xmm0
  movaps xmm7, xmm1
  cmp eax, 0
  je .Lwe_sin
  cmp eax, 1
  je .Lwe_tri
  cmp eax, 2
  je .Lwe_saw
  cmp eax, 3
  je .Lwe_sq
  cmp eax, 4
  je .Lwe_pu
  cmp eax, 5
  je .Lwe_saw
  cmp eax, 6
  je .Lwe_hol
  cmp eax, 7
  je .Lwe_hyb
  xorps xmm0, xmm0
  ret
.Lwe_sin:
  movaps xmm0, xmm6
  call dsp_sin_phase
  ret
.Lwe_tri:
  movaps xmm0, xmm6
  ucomiss xmm0, [rip + fc_025]
  jb .Ltri_a
  ucomiss xmm0, [rip + fc_075]
  jb .Ltri_b
  mulss xmm0, [rip + fc_four]
  subss xmm0, [rip + fc_four]
  ret
.Ltri_a:
  mulss xmm0, [rip + fc_four]
  ret
.Ltri_b:
  movaps xmm1, xmm0
  mulss xmm1, [rip + fc_four]
  movss xmm0, [rip + fc_two]
  subss xmm0, xmm1
  ret
.Lwe_saw:
  movaps xmm0, xmm6
  movaps xmm1, xmm7
  call dsp_wave_saw
  ret
.Lwe_sq:
  movaps xmm0, xmm6
  movaps xmm1, xmm7
  call dsp_wave_square
  ret
.Lwe_pu:
  movaps xmm0, xmm6
  movaps xmm1, xmm7
  call dsp_wave_pulse
  ret
.Lwe_hol:
  movaps xmm0, xmm6
  call dsp_sin_phase
  movaps xmm5, xmm0
  movaps xmm0, xmm6
  addss xmm0, xmm0
  ucomiss xmm0, [rip + fc_one]
  jb .Lhol1
  subss xmm0, [rip + fc_one]
.Lhol1:
  call dsp_sin_phase
  mulss xmm0, [rip + fc_038]
  mulss xmm5, [rip + fc_078]
  addss xmm0, xmm5
  ret
.Lwe_hyb:
  sub rsp, 24
  movaps xmm0, xmm6
  movaps xmm1, xmm7
  call dsp_wave_saw
  movss [rsp], xmm0
  movaps xmm0, xmm6
  movaps xmm1, xmm7
  call dsp_wave_square
  mulss xmm0, [rip + fc_040]
  movss xmm1, [rsp]
  mulss xmm1, [rip + fc_060]
  addss xmm0, xmm1
  add rsp, 24
  ret

/* stereo supersaw: rdi=voice, esi=bank(0/1), xmm0=pitch mult
 * returns xmm0=L, xmm1=R.  Seven detuned PolyBLEP saws per bank. */
dsp_supersaw2:
  lea r8, [rdi + V_SS1_PH]
  lea r9, [rdi + V_SS1_INC]
  test esi, esi
  jz .Lss2_go
  lea r8, [rdi + V_SS2_PH]
  lea r9, [rdi + V_SS2_INC]
.Lss2_go:
  lea r10, [rip + ss_gain_l]
  lea r11, [rip + ss_gain_r]
  movaps xmm8, xmm0
  xorps xmm9, xmm9
  xorps xmm10, xmm10
  mov ecx, 7
.Lss2_loop:
  movss xmm0, [r8]
  movss xmm1, [r9]
  mulss xmm1, xmm8
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lss2_wrap
  subss xmm0, [rip + fc_one]
.Lss2_wrap:
  movss [r8], xmm0
  call dsp_wave_saw
  movaps xmm1, xmm0
  mulss xmm0, [r10]
  addss xmm9, xmm0
  movaps xmm0, xmm1
  mulss xmm0, [r11]
  addss xmm10, xmm0
  add r8, 4
  add r9, 4
  add r10, 4
  add r11, 4
  dec ecx
  jnz .Lss2_loop
  movaps xmm0, xmm9
  movaps xmm1, xmm10
  ret

/* LFO value: eax=shape(0..3), xmm0=phase -> xmm0 */
dsp_lfo_value:
  cmp eax, 0
  je .Llfo_sin
  cmp eax, 1
  je .Llfo_tri
  cmp eax, 2
  je .Llfo_saw
  cmp eax, 3
  je .Llfo_sq
  xorps xmm0, xmm0
  ret
.Llfo_sin:
  call dsp_sin_phase
  ret
.Llfo_tri:
  ucomiss xmm0, [rip + fc_025]
  jb .Llt_a
  ucomiss xmm0, [rip + fc_075]
  jb .Llt_b
  mulss xmm0, [rip + fc_four]
  subss xmm0, [rip + fc_four]
  ret
.Llt_a:
  mulss xmm0, [rip + fc_four]
  ret
.Llt_b:
  movaps xmm1, xmm0
  mulss xmm1, [rip + fc_four]
  movss xmm0, [rip + fc_two]
  subss xmm0, xmm1
  ret
.Llfo_saw:
  addss xmm0, xmm0
  subss xmm0, [rip + fc_one]
  ret
.Llfo_sq:
  movss xmm1, [rip + fc_one]
  ucomiss xmm0, [rip + fc_05]
  jb .Llfo_sq2
  movss xmm1, [rip + fc_negone]
.Llfo_sq2:
  movaps xmm0, xmm1
  ret

/* tan approximation (Padé), xmm0=x in radians (|x|<=1.45) -> xmm0 */
dsp_tan_x:
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_145]
  movaps xmm1, xmm0
  mulss xmm1, xmm1                /* x2 */
  movss xmm2, [rip + fc_105]
  movaps xmm3, xmm1
  mulss xmm3, [rip + fc_10]
  subss xmm2, xmm3                /* 105 - 10x2 */
  mulss xmm2, xmm0                /* numerator */
  movaps xmm3, xmm1
  mulss xmm3, [rip + fc_45]
  movss xmm0, [rip + fc_105]
  subss xmm0, xmm3                /* 105 - 45x2 */
  mulss xmm1, xmm1                /* x4 */
  addss xmm0, xmm1
  divss xmm2, xmm0
  movaps xmm0, xmm2
  ret

/* TPT state-variable filter.
 * rdi=state(4 floats: i1,i2,j1,j2), esi=mode, xmm0=in, xmm1=g, xmm2=k -> xmm0 */
dsp_svf:
  sub rsp, 32
  movss [rsp + 0], xmm0
  movss [rsp + 4], xmm1
  movss [rsp + 8], xmm2
  mov [rsp + 12], esi
  movaps xmm3, xmm1
  addss xmm3, xmm2
  mulss xmm3, xmm1
  addss xmm3, [rip + fc_one]
  movss xmm4, [rip + fc_one]
  divss xmm4, xmm3                /* a1 */
  movaps xmm5, xmm1
  mulss xmm5, xmm4                /* a2 */
  movaps xmm6, xmm5
  mulss xmm6, xmm1                /* a3 */
  movss xmm2, [rdi + 4]           /* ic2 */
  movaps xmm3, xmm0
  subss xmm3, xmm2                /* v3 */
  movss xmm0, [rdi]               /* ic1 */
  movaps xmm1, xmm0
  mulss xmm1, xmm4
  movaps xmm7, xmm3
  mulss xmm7, xmm5
  addss xmm1, xmm7                /* v1 = band */
  movaps xmm7, xmm0
  mulss xmm7, xmm5
  addss xmm2, xmm7
  mulss xmm3, xmm6
  addss xmm2, xmm3                /* v2 = low */
  movaps xmm3, xmm1
  addss xmm3, xmm3
  subss xmm3, xmm0
  movss [rdi], xmm3
  movaps xmm3, xmm2
  addss xmm3, xmm3
  movss xmm4, [rdi + 4]
  subss xmm3, xmm4
  movss [rdi + 4], xmm3
  mov eax, [rsp + 12]
  cmp eax, 0
  je .Lsvf_lp24
  cmp eax, 1
  je .Lsvf_low
  cmp eax, 2
  je .Lsvf_bp
  cmp eax, 3
  je .Lsvf_hp
  /* notch = in - k*band */
  movss xmm3, [rsp + 8]
  mulss xmm3, xmm1
  movss xmm0, [rsp + 0]
  subss xmm0, xmm3
  jmp .Lsvf_ret
.Lsvf_bp:
  movaps xmm0, xmm1
  mulss xmm0, [rsp + 8]
  jmp .Lsvf_ret
.Lsvf_hp:
  movss xmm3, [rsp + 8]
  mulss xmm3, xmm1
  movss xmm0, [rsp + 0]
  subss xmm0, xmm3
  subss xmm0, xmm2
  jmp .Lsvf_ret
.Lsvf_low:
  movaps xmm0, xmm2
  jmp .Lsvf_ret
.Lsvf_lp24:
  movaps xmm7, xmm2               /* low input */
  movss xmm1, [rsp + 4]           /* g */
  movss xmm0, [rip + fc_1414]    /* k2 */
  movaps xmm3, xmm1
  addss xmm3, xmm0
  mulss xmm3, xmm1
  addss xmm3, [rip + fc_one]
  movss xmm4, [rip + fc_one]
  divss xmm4, xmm3                /* a1b */
  movaps xmm5, xmm1
  mulss xmm5, xmm4                /* a2b */
  movaps xmm6, xmm5
  mulss xmm6, xmm1                /* a3b */
  movss xmm2, [rdi + 12]          /* ic2b */
  movaps xmm3, xmm7
  subss xmm3, xmm2                /* v3b */
  movss xmm0, [rdi + 8]           /* ic1b */
  movaps xmm1, xmm0
  mulss xmm1, xmm4
  movaps xmm7, xmm3
  mulss xmm7, xmm5
  addss xmm1, xmm7                /* v1b */
  movaps xmm7, xmm0
  mulss xmm7, xmm5
  addss xmm2, xmm7
  mulss xmm3, xmm6
  addss xmm2, xmm3                /* v2b */
  addss xmm1, xmm1
  subss xmm1, xmm0
  movss [rdi + 8], xmm1
  movaps xmm3, xmm2
  addss xmm3, xmm3
  movss xmm4, [rdi + 12]
  subss xmm3, xmm4
  movss [rdi + 12], xmm3
  movaps xmm0, xmm2
  mulss xmm0, [rip + fc_115]
.Lsvf_ret:
  add rsp, 32
  ret

/* soft saturation: xmm0=in -> xmm0; clobbers xmm1,xmm2 */
dsp_drive:
  mulss xmm0, [rip + p_drive_gain]
  maxss xmm0, [rip + fc_neg3]
  minss xmm0, [rip + fc_pos3]
  movaps xmm1, xmm0
  mulss xmm1, xmm1
  movaps xmm2, xmm1
  mulss xmm2, [rip + fc_09]
  addss xmm2, [rip + fc_027]
  addss xmm1, [rip + fc_027]
  mulss xmm0, xmm1
  divss xmm0, xmm2
  mulss xmm0, [rip + p_drive_norm]
  ret

/* ================================================================== */
/* Voice renderer: rdi=voice, esi=frames; accumulates into mix_buf.    */
/* ================================================================== */
.equ S_VIB,    0
.equ S_ENV,    4
.equ S_LFO,    8
.equ S_FILT,   12
.equ S_AMP,    16
.equ S_O1L,    20
.equ S_O1R,    24
.equ S_O2L,    28
.equ S_O2R,    32
.equ S_PREL,   36
.equ S_PRER,   40
.equ S_FLTL,   44
.equ S_FLTR,   48
.equ S_CTRL,   52
.equ S_PITCH,  56
.equ S_TMP1,   60
.equ S_TMP2,   64
.equ S_TMP3,   68
.equ S_TMP4,   72
.equ S_PLUCK,  76
.equ S_FORML,  80
.equ S_FORMR,  84

dsp_render_voice:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 104
  mov r12, rdi
  mov r13d, esi
  lea r14, [rip + mix_buf]
  lea r15, [rip + mix_buf + MIX_BUF_R_OFFSET]
  xor ebx, ebx
  mov dword ptr [rsp + S_CTRL], 0
.Lv_loop:
  /* -------- envelope -------- */
  movss xmm0, [r12 + V_ENV]
  mov eax, [r12 + V_STAGE]
  cmp eax, 1
  je .Lenv_att
  cmp eax, 2
  je .Lenv_dec
  cmp eax, 4
  je .Lenv_rel
  jmp .Lenv_done
.Lenv_att:
  addss xmm0, [rip + p_att_inc]
  ucomiss xmm0, [rip + fc_one]
  jb .Lenv_done
  movss xmm0, [rip + fc_one]
  mov dword ptr [r12 + V_STAGE], 2
  jmp .Lenv_done
.Lenv_dec:
  movss xmm1, [rip + p_sustain]
  movaps xmm2, xmm1
  subss xmm2, xmm0
  mulss xmm2, [rip + p_dec_coeff]
  addss xmm0, xmm2
  movaps xmm3, xmm0
  subss xmm3, xmm1
  andps xmm3, [rip + abs_mask]
  ucomiss xmm3, [rip + fc_0004]
  ja .Lenv_done
  movaps xmm0, xmm1
  mov dword ptr [r12 + V_STAGE], 3
  jmp .Lenv_done
.Lenv_rel:
  movaps xmm1, xmm0
  mulss xmm1, [rip + p_rel_coeff]
  subss xmm0, xmm1
  ucomiss xmm0, [rip + fc_00008]
  ja .Lenv_done
  xorps xmm0, xmm0
  movss [r12 + V_ENV], xmm0
  mov dword ptr [r12 + V_ACTIVE], 0
  jmp .Lv_done
.Lenv_done:
  movss [r12 + V_ENV], xmm0
  movss [rsp + S_ENV], xmm0
  inc dword ptr [r12 + V_AGE]

  /* -------- LFO -------- */
  movss xmm0, [r12 + V_LFO_PH]
  addss xmm0, [rip + p_lfo_inc]
  xor edx, edx
  ucomiss xmm0, [rip + fc_one]
  jb .Llfo_nowrap
  subss xmm0, [rip + fc_one]
  mov edx, 1
.Llfo_nowrap:
  movss [r12 + V_LFO_PH], xmm0
  mov eax, [rip + p_lfo_shape]
  cmp eax, 4
  je .Llfo_sh
  call dsp_lfo_value
  jmp .Llfo_done
.Llfo_sh:
  test edx, edx
  jz .Llfo_shload
  imul eax, [r12 + V_NOISE], 1664525
  add eax, 1013904223
  mov [r12 + V_NOISE], eax
  shr eax, 16
  cvtsi2ss xmm1, eax
  mulss xmm1, [rip + fc_rng_scale]
  subss xmm1, [rip + fc_one]
  movss [r12 + V_LFO_SH], xmm1
.Llfo_shload:
  movss xmm0, [r12 + V_LFO_SH]
.Llfo_done:
  movss [rsp + S_LFO], xmm0

  /* vibrato multiplier (delayed onset for Strings/Brass/Flute) */
  movss xmm1, [rip + p_vib]
  mov eax, [rip + p_texture]
  cmp eax, 1
  je .Lvib_delay
  cmp eax, 5
  je .Lvib_delay
  cmp eax, 8
  jne .Lvib_nodelay
.Lvib_delay:
  cvtsi2ss xmm2, DWORD PTR [r12 + V_AGE]
  subss xmm2, [rip + fc_vib_delay_off]
  mulss xmm2, [rip + fc_vib_delay_inv]
  maxss xmm2, [rip + fc_zero]
  minss xmm2, [rip + fc_one]
  mulss xmm1, xmm2
.Lvib_nodelay:
  mulss xmm0, xmm1
  addss xmm0, [rip + fc_one]
  movss [rsp + S_VIB], xmm0

  /* chord-safe Arp Pulse (tex==12): synced amp/filter gate + alternating octave ping */
  cmp DWORD PTR [rip + p_texture], 12
  jne .Larp_done
  movss xmm0, [r12 + V_ARP_PH]
  addss xmm0, [rip + p_arp_inc]
  ucomiss xmm0, [rip + fc_one]
  jb .Larp_nowrap
  subss xmm0, [rip + fc_one]
  movss xmm1, [rip + fc_one]
  movss [r12 + V_ARP_ENV], xmm1
  xor DWORD PTR [r12 + V_ARP_STEP], 1
  jmp .Larp_store
.Larp_nowrap:
  movss xmm1, [r12 + V_ARP_ENV]
  movaps xmm2, xmm1
  mulss xmm2, [rip + fc_arp_dec]
  subss xmm1, xmm2
  maxss xmm1, [rip + fc_zero]
  movss [r12 + V_ARP_ENV], xmm1
.Larp_store:
  movss [r12 + V_ARP_PH], xmm0
.Larp_done:

  /* pitch envelope decay + slow analog drift (advanced every sample) */
  movss xmm0, [r12 + V_PENV_D]
  movaps xmm1, xmm0
  mulss xmm1, [r12 + V_PENV_COEF]
  subss xmm0, xmm1
  movss [r12 + V_PENV_D], xmm0
  mov eax, [r12 + V_DRIFT_ST]
  imul eax, eax, 1664525
  add eax, 1013904223
  mov [r12 + V_DRIFT_ST], eax
  shr eax, 16
  cvtsi2ss xmm1, eax
  mulss xmm1, [rip + fc_rng_scale]
  subss xmm1, [rip + fc_one]
  movss xmm2, [r12 + V_DRIFT_VAL]
  movaps xmm3, xmm1
  subss xmm3, xmm2
  mulss xmm3, [rip + fc_drift_smooth]
  addss xmm2, xmm3
  movss [r12 + V_DRIFT_VAL], xmm2

  /* filter envelope closure (advanced every sample) */
  movss xmm0, [r12 + V_FENV]
  movaps xmm1, xmm0
  mulss xmm1, [r12 + V_FENV_COEF]
  subss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  movss [r12 + V_FENV], xmm0

  /* pluck two-stage resonance decay (pianos and bells) */
  movss xmm0, [rip + p_pluck_coef]
  xorps xmm1, xmm1
  ucomiss xmm0, xmm1
  jbe .Lno_pluck
  movss xmm1, [r12 + V_PLUCK]
  movaps xmm2, xmm1
  mulss xmm2, xmm0
  subss xmm1, xmm2
  maxss xmm1, [rip + fc_zero]
  movss [r12 + V_PLUCK], xmm1
  mulss xmm1, [rip + fc_pluck_b]
  addss xmm1, [rip + fc_pluck_a]
  movss [rsp + S_PLUCK], xmm1
  jmp .Lpluck_done
.Lno_pluck:
  movss xmm0, [rip + fc_one]
  movss [rsp + S_PLUCK], xmm0
.Lpluck_done:

  /* control-rate update (every 16 samples): pitch + filter target */
  mov eax, [rsp + S_CTRL]
  test eax, eax
  jnz .Lctrl_skip
  mov dword ptr [rsp + S_CTRL], 16
  movss xmm0, [r12 + V_PENV_D]
  addss xmm0, [rip + fc_one]
  movss xmm1, [r12 + V_DRIFT_VAL]
  mulss xmm1, [r12 + V_DRIFT_AMT]
  addss xmm0, xmm1
  movss [rsp + S_PITCH], xmm0
  movss xmm0, [r12 + V_FENV]
  mulss xmm0, [r12 + V_FENV_AMT]
  addss xmm0, [r12 + V_VEL_OCT]
  movss xmm1, [rsp + S_LFO]
  mulss xmm1, [rip + p_lfo_flt]
  addss xmm0, xmm1
  /* Brass Swell (tex==5): filter blooms bright during attack ramp */
  cmp DWORD PTR [rip + p_texture], 5
  jne .Lctrl_nobrass
  cmp DWORD PTR [r12 + V_STAGE], 1
  jne .Lctrl_nobrass
  movss xmm1, [rip + fc_one]
  subss xmm1, [rsp + S_ENV]
  maxss xmm1, [rip + fc_zero]
  mulss xmm1, xmm1
  mulss xmm1, [rip + fc_brass_oct]
  addss xmm0, xmm1
.Lctrl_nobrass:
  /* Arp Pulse (tex==12): rhythmic filter pop per pulse step */
  cmp DWORD PTR [rip + p_texture], 12
  jne .Lctrl_noarp
  movss xmm1, [r12 + V_ARP_ENV]
  mulss xmm1, [rip + fc_arp_filt]
  addss xmm0, xmm1
.Lctrl_noarp:
  maxss xmm0, [rip + fc_neg4]
  minss xmm0, [rip + fc_four]
  call dsp_exp2
  movss xmm1, [r12 + V_FILT_CUR]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + fc_0625]
  movss [r12 + V_FILT_STEP], xmm2
  jmp .Lctrl_done
.Lctrl_skip:
  dec dword ptr [rsp + S_CTRL]
.Lctrl_done:
  /* per-sample linear interpolation of filter modulation (no zipper) */
  movss xmm0, [r12 + V_FILT_CUR]
  addss xmm0, [r12 + V_FILT_STEP]
  movss [r12 + V_FILT_CUR], xmm0
  movss [rsp + S_FILT], xmm0
  /* total pitch multiplier */
  movss xmm0, [rsp + S_VIB]
  mulss xmm0, [rsp + S_PITCH]
  movss [rsp + S_VIB], xmm0

  /* amp */
  movss xmm0, [rsp + S_ENV]
  mulss xmm0, [r12 + V_VEL]
  mulss xmm0, [rip + p_voice_gain]
  movss xmm1, [rsp + S_LFO]
  mulss xmm1, [rip + p_lfo_trem]
  movss xmm2, [rip + fc_one]
  subss xmm2, xmm1
  mulss xmm0, xmm2
  mulss xmm0, [rsp + S_PLUCK]
  cmp DWORD PTR [rip + p_texture], 12
  jne .Lamp_noarp
  movss xmm1, [r12 + V_ARP_ENV]
  mulss xmm1, [rip + fc_arp_span]
  addss xmm1, [rip + fc_arp_floor]
  mulss xmm0, xmm1
.Lamp_noarp:
  movss [rsp + S_AMP], xmm0

  /* -------- osc1 fundamental phase (also drives drawbars / FM) -------- */
  movss xmm0, [r12 + V_PH1]
  movss xmm1, [r12 + V_INC1]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lph1_wrap
  subss xmm0, [rip + fc_one]
.Lph1_wrap:
  movss [r12 + V_PH1], xmm0
  movss xmm1, [r12 + V_INC1]
  mulss xmm1, [rsp + S_VIB]
  mov eax, [rip + p_wave1]
  cmp eax, 5
  je .Losc1_ss
  call dsp_wave_eval
  movss [rsp + S_O1L], xmm0
  movss [rsp + S_O1R], xmm0
  jmp .Losc1_basic_done
.Losc1_ss:
  cmp dword ptr [rip + p_engine], 2
  jne .Losc1_ss_real
  mov eax, 2
  movss xmm0, [r12 + V_PH1]
  call dsp_wave_eval
  movss [rsp + S_O1L], xmm0
  movss [rsp + S_O1R], xmm0
  jmp .Losc1_basic_done
.Losc1_ss_real:
  mov rdi, r12
  xor esi, esi
  movss xmm0, [rsp + S_VIB]
  call dsp_supersaw2
  movss [rsp + S_O1L], xmm0
  movss [rsp + S_O1R], xmm1
.Losc1_basic_done:

  /* detuned stereo companion strings (engines 1/3/4, non-supersaw wave) */
  mov eax, [rip + p_engine]
  cmp eax, 1
  je .Lcomp_chk
  cmp eax, 3
  je .Lcomp_chk
  cmp eax, 4
  jne .Lcomp_done
.Lcomp_chk:
  cmp dword ptr [rip + p_wave1], 5
  je .Lcomp_done
  movss xmm0, [rsp + S_O1L]
  mulss xmm0, [rip + p_comp_main]
  movss [rsp + S_O1L], xmm0
  movss xmm0, [rsp + S_O1R]
  mulss xmm0, [rip + p_comp_main]
  movss [rsp + S_O1R], xmm0
  movss xmm0, [r12 + V_PH3]
  movss xmm1, [r12 + V_INC3]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .LcompL_wrap
  subss xmm0, [rip + fc_one]
.LcompL_wrap:
  movss [r12 + V_PH3], xmm0
  mov eax, [rip + p_wave1]
  call dsp_wave_eval
  mulss xmm0, [rip + p_comp_side]
  addss xmm0, [rsp + S_O1L]
  movss [rsp + S_O1L], xmm0
  movss xmm0, [r12 + V_PH4]
  movss xmm1, [r12 + V_INC4]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .LcompR_wrap
  subss xmm0, [rip + fc_one]
.LcompR_wrap:
  movss [r12 + V_PH4], xmm0
  mov eax, [rip + p_wave1]
  call dsp_wave_eval
  mulss xmm0, [rip + p_comp_side]
  addss xmm0, [rsp + S_O1R]
  movss [rsp + S_O1R], xmm0
.Lcomp_done:

  /* organ drawbar partials (2nd, 3rd, 4th harmonics of osc1) */
  cmp dword ptr [rip + p_engine], 6
  jne .Ldraw_done
  movss xmm3, [r12 + V_PH1]
  movss [rsp + S_TMP1], xmm3
  addss xmm3, xmm3
  ucomiss xmm3, [rip + fc_one]
  jb .Ldr2_w
  subss xmm3, [rip + fc_one]
.Ldr2_w:
  movaps xmm0, xmm3
  call dsp_sin_phase
  mulss xmm0, [rip + p_draw2]
  movss [rsp + S_TMP2], xmm0
  movss xmm0, [rsp + S_TMP1]
  movaps xmm1, xmm0
  addss xmm0, xmm0
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Ldr3_w
  subss xmm0, [rip + fc_one]
  ucomiss xmm0, [rip + fc_one]
  jb .Ldr3_w
  subss xmm0, [rip + fc_one]
.Ldr3_w:
  call dsp_sin_phase
  mulss xmm0, [rip + p_draw3]
  addss xmm0, [rsp + S_TMP2]
  movss [rsp + S_TMP2], xmm0
  movss xmm0, [rsp + S_TMP1]
  addss xmm0, xmm0
  addss xmm0, xmm0
  ucomiss xmm0, [rip + fc_one]
  jb .Ldr4_w
  subss xmm0, [rip + fc_one]
  ucomiss xmm0, [rip + fc_one]
  jb .Ldr4_w
  subss xmm0, [rip + fc_one]
  ucomiss xmm0, [rip + fc_one]
  jb .Ldr4_w
  subss xmm0, [rip + fc_one]
.Ldr4_w:
  call dsp_sin_phase
  mulss xmm0, [rip + p_draw4]
  addss xmm0, [rsp + S_TMP2]
  movss xmm1, [rsp + S_O1L]
  addss xmm1, xmm0
  movss [rsp + S_O1L], xmm1
  movss xmm1, [rsp + S_O1R]
  addss xmm1, xmm0
  movss [rsp + S_O1R], xmm1
.Ldraw_done:

  /* sub-bass harmonic support (2nd + 3rd harmonic) */
  cmp dword ptr [rip + p_engine], 5
  jne .Lbass_done
  movss xmm0, [r12 + V_PH5]
  movss xmm1, [r12 + V_INC5]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lbh2_w
  subss xmm0, [rip + fc_one]
.Lbh2_w:
  movss [r12 + V_PH5], xmm0
  call dsp_sin_phase
  mulss xmm0, [rip + fc_bass_h2]
  movss [rsp + S_TMP1], xmm0
  movss xmm0, [r12 + V_PH6]
  movss xmm1, [r12 + V_INC6]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lbh3_w
  subss xmm0, [rip + fc_one]
.Lbh3_w:
  movss [r12 + V_PH6], xmm0
  call dsp_sin_phase
  mulss xmm0, [rip + fc_bass_h3]
  addss xmm0, [rsp + S_TMP1]
  movss xmm1, [rsp + S_O1L]
  addss xmm1, xmm0
  movss [rsp + S_O1L], xmm1
  movss xmm1, [rsp + S_O1R]
  addss xmm1, xmm0
  movss [rsp + S_O1R], xmm1
.Lbass_done:
  /* hybrid texture inharmonic metallic partial */
  cmp dword ptr [rip + p_engine], 7
  jne .Lmetal_done
  movss xmm0, [r12 + V_PH5]
  movss xmm1, [r12 + V_INC5]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lmtl_w
  subss xmm0, [rip + fc_one]
.Lmtl_w:
  movss [r12 + V_PH5], xmm0
  call dsp_sin_phase
  mulss xmm0, [rip + fc_metal]
  movss xmm1, [rsp + S_O1L]
  addss xmm1, xmm0
  movss [rsp + S_O1L], xmm1
  movss xmm1, [rsp + S_O1R]
  addss xmm1, xmm0
  movss [rsp + S_O1R], xmm1
.Lmetal_done:

  /* -------- osc2 -------- */
  movss xmm0, [r12 + V_PH2]
  movss xmm1, [r12 + V_INC2]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lph2_wrap
  subss xmm0, [rip + fc_one]
.Lph2_wrap:
  movss [r12 + V_PH2], xmm0
  movss xmm1, [r12 + V_INC2]
  mulss xmm1, [rsp + S_VIB]
  mov eax, [rip + p_wave2]
  cmp eax, 5
  je .Losc2_ss
  call dsp_wave_eval
  movss [rsp + S_O2L], xmm0
  movss [rsp + S_O2R], xmm0
  jmp .Losc2_done
.Losc2_ss:
  cmp dword ptr [rip + p_engine], 2
  jne .Losc2_ss_real
  mov eax, 2
  movss xmm0, [r12 + V_PH2]
  call dsp_wave_eval
  movss [rsp + S_O2L], xmm0
  movss [rsp + S_O2R], xmm0
  jmp .Losc2_done
.Losc2_ss_real:
  mov rdi, r12
  mov esi, 1
  movss xmm0, [rsp + S_VIB]
  call dsp_supersaw2
  movss [rsp + S_O2L], xmm0
  movss [rsp + S_O2R], xmm1
.Losc2_done:

  /* -------- FM glass/bell engine -------- */
  cmp dword ptr [rip + p_engine], 2
  jne .Lno_fm
  movss xmm2, [r12 + V_FENV]
  mulss xmm2, [rip + fc_fm_env1]
  addss xmm2, [rip + fc_fm_env0]
  movss xmm3, [r12 + V_VEL]
  mulss xmm3, [rip + fc_fm_vel1]
  addss xmm3, [rip + fc_fm_vel0]
  mulss xmm2, xmm3
  mulss xmm2, [rip + p_fm_index]
  movss xmm1, [rsp + S_O2L]
  mulss xmm1, xmm2
  movss xmm0, [r12 + V_PH1]
  addss xmm0, xmm1
.Lfm_wlo:
  ucomiss xmm0, [rip + fc_zero]
  jae .Lfm_whi
  addss xmm0, [rip + fc_one]
  jmp .Lfm_wlo
.Lfm_whi:
  ucomiss xmm0, [rip + fc_one]
  jb .Lfm_wdone
  subss xmm0, [rip + fc_one]
  jmp .Lfm_whi
.Lfm_wdone:
  movss [rsp + S_TMP1], xmm0
  movss xmm1, [r12 + V_INC1]
  mulss xmm1, [rsp + S_VIB]
  mov eax, [rip + p_wave1]
  call dsp_wave_eval
  movss [rsp + S_O1L], xmm0
  movss xmm0, [rsp + S_TMP1]
  addss xmm0, [rip + fc_fm_phr]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfm_rwrap
  subss xmm0, [rip + fc_one]
.Lfm_rwrap:
  movss xmm1, [r12 + V_INC1]
  mulss xmm1, [rsp + S_VIB]
  mov eax, [rip + p_wave1]
  call dsp_wave_eval
  movss [rsp + S_O1R], xmm0
  mov dword ptr [rsp + S_O2L], 0
  mov dword ptr [rsp + S_O2R], 0
.Lno_fm:

  /* -------- oscillator mix + ring modulation -------- */
  movss xmm0, [rsp + S_O1L]
  mulss xmm0, [rip + p_osc1_gain]
  movss xmm1, [rsp + S_O2L]
  mulss xmm1, [rip + p_osc2_gain]
  addss xmm0, xmm1
  movss xmm2, [rip + p_ring_gain]
  xorps xmm3, xmm3
  ucomiss xmm2, xmm3
  jbe .Lno_ringL
  movaps xmm3, xmm2
  mulss xmm3, [rsp + S_O1L]
  mulss xmm3, [rsp + S_O2L]
  addss xmm0, xmm3
.Lno_ringL:
  movss [rsp + S_PREL], xmm0
  movss xmm0, [rsp + S_O1R]
  mulss xmm0, [rip + p_osc1_gain]
  movss xmm1, [rsp + S_O2R]
  mulss xmm1, [rip + p_osc2_gain]
  addss xmm0, xmm1
  movss xmm2, [rip + p_ring_gain]
  xorps xmm3, xmm3
  ucomiss xmm2, xmm3
  jbe .Lno_ringR
  movaps xmm3, xmm2
  mulss xmm3, [rsp + S_O1R]
  mulss xmm3, [rsp + S_O2R]
  addss xmm0, xmm3
.Lno_ringR:
  movss [rsp + S_PRER], xmm0

  /* -------- sub oscillator (mono centre) -------- */
  movss xmm0, [rip + p_sub_gain]
  xorps xmm1, xmm1
  ucomiss xmm0, xmm1
  jbe .Lno_sub
  movss xmm0, [r12 + V_PH_SUB]
  movss xmm1, [r12 + V_INC_SUB]
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lsub_wrap
  subss xmm0, [rip + fc_one]
.Lsub_wrap:
  movss [r12 + V_PH_SUB], xmm0
  call dsp_sin_phase
  mulss xmm0, [rip + p_sub_gain]
  movss xmm1, [rsp + S_PREL]
  addss xmm1, xmm0
  movss [rsp + S_PREL], xmm1
  movss xmm1, [rsp + S_PRER]
  addss xmm1, xmm0
  movss [rsp + S_PRER], xmm1
.Lno_sub:

  /* -------- Arp Pulse +1 octave ping on alternating steps -------- */
  cmp DWORD PTR [rip + p_texture], 12
  jne .Lno_arp_ping
  cmp DWORD PTR [r12 + V_ARP_STEP], 0
  je .Lno_arp_ping
  movss xmm0, [r12 + V_AUX_PH]
  movss xmm1, [r12 + V_INC1]
  addss xmm1, xmm1
  mulss xmm1, [rsp + S_VIB]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Larp_pw
  subss xmm0, [rip + fc_one]
.Larp_pw:
  movss [r12 + V_AUX_PH], xmm0
  call dsp_sin_phase
  mulss xmm0, [r12 + V_ARP_ENV]
  mulss xmm0, [rip + fc_arp_ping]
  movss xmm1, [rsp + S_PREL]
  addss xmm1, xmm0
  movss [rsp + S_PREL], xmm1
  movss xmm1, [rsp + S_PRER]
  addss xmm1, xmm0
  movss [rsp + S_PRER], xmm1
.Lno_arp_ping:

  /* -------- stereo noise + velocity-aware archetype transient -------- */
  imul eax, [r12 + V_NOISE], 1664525
  add eax, 1013904223
  mov [r12 + V_NOISE], eax
  shr eax, 16
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_rng_scale]
  subss xmm0, [rip + fc_one]
  imul eax, [r12 + V_NOISE2], 1664525
  add eax, 1013904223
  mov [r12 + V_NOISE2], eax
  shr eax, 16
  cvtsi2ss xmm1, eax
  mulss xmm1, [rip + fc_rng_scale]
  subss xmm1, [rip + fc_one]
  movaps xmm2, xmm0
  movaps xmm3, xmm1
  mulss xmm0, [rip + p_noise_gain]
  mulss xmm1, [rip + p_noise_gain]

  /* Breathy Flute (tex==8): band-pass breath noise & chiff */
  cmp DWORD PTR [rip + p_texture], 8
  jne .Lnoise_noflute
  movss xmm4, [r12 + V_TRANS_LP_L]
  movaps xmm5, xmm0
  subss xmm5, xmm4
  mulss xmm5, [rip + fc_breath_lp]
  addss xmm4, xmm5
  movss [r12 + V_TRANS_LP_L], xmm4
  movss xmm5, [r12 + V_BREATH_HP_L]
  movaps xmm6, xmm4
  subss xmm6, xmm5
  mulss xmm6, [rip + fc_breath_hp]
  addss xmm5, xmm6
  movss [r12 + V_BREATH_HP_L], xmm5
  subss xmm4, xmm5
  movaps xmm0, xmm4

  movss xmm4, [r12 + V_TRANS_LP_R]
  movaps xmm5, xmm1
  subss xmm5, xmm4
  mulss xmm5, [rip + fc_breath_lp]
  addss xmm4, xmm5
  movss [r12 + V_TRANS_LP_R], xmm4
  movss xmm5, [r12 + V_BREATH_HP_R]
  movaps xmm6, xmm4
  subss xmm6, xmm5
  mulss xmm6, [rip + fc_breath_hp]
  addss xmm5, xmm6
  movss [r12 + V_BREATH_HP_R], xmm5
  subss xmm4, xmm5
  movaps xmm1, xmm4
  movaps xmm2, xmm0
  movaps xmm3, xmm1
.Lnoise_noflute:

  movss xmm4, [rip + p_transient_gain]
  xorps xmm5, xmm5
  ucomiss xmm4, xmm5
  jbe .Lno_trans
  movss xmm5, [r12 + V_TENV]
  movaps xmm6, xmm5
  mulss xmm6, [rip + p_trans_coef]
  subss xmm5, xmm6
  movss [r12 + V_TENV], xmm5
  /* Felt Piano (tex==0): warm low-passed wool hammer thump */
  cmp DWORD PTR [rip + p_texture], 0
  jne .Ltrans_nofelt
  movss xmm6, [r12 + V_TRANS_LP_L]
  movaps xmm7, xmm2
  subss xmm7, xmm6
  mulss xmm7, [rip + fc_felt_lp]
  addss xmm6, xmm7
  movss [r12 + V_TRANS_LP_L], xmm6
  movaps xmm2, xmm6
  movss xmm6, [r12 + V_TRANS_LP_R]
  movaps xmm7, xmm3
  subss xmm7, xmm6
  mulss xmm7, [rip + fc_felt_lp]
  addss xmm6, xmm7
  movss [r12 + V_TRANS_LP_R], xmm6
  movaps xmm3, xmm6
.Ltrans_nofelt:
  movss xmm6, [r12 + V_VEL]
  mulss xmm6, [rip + fc_vel_tr1]
  addss xmm6, [rip + fc_vel_tr0]
  mulss xmm4, xmm6
  mulss xmm4, xmm5
  mulss xmm2, xmm4
  mulss xmm3, xmm4
  addss xmm0, xmm2
  addss xmm1, xmm3
.Lno_trans:
  addss xmm0, [rsp + S_PREL]
  movss [rsp + S_PREL], xmm0
  addss xmm1, [rsp + S_PRER]
  movss [rsp + S_PRER], xmm1

  /* -------- moving stereo choir vowel formants (counter-sweeping L/R) -------- */
  cmp dword ptr [rip + p_engine], 3
  jne .Lno_formant
  movss xmm3, [rsp + S_LFO]
  mulss xmm3, [rip + fc_f_lfo_mod]
  movss xmm4, [rip + fc_one]
  addss xmm4, xmm3
  mulss xmm4, [rip + p_form1_g]
  movss [rsp + S_TMP1], xmm4          /* f1 L */
  movss xmm5, [rip + fc_one]
  subss xmm5, xmm3
  mulss xmm5, [rip + p_form2_g]
  movss [rsp + S_TMP2], xmm5          /* f2 L */

  lea rdi, [r12 + V_FORM_I1]
  mov esi, 2
  movss xmm0, [rsp + S_PREL]
  movss xmm1, [rsp + S_TMP1]
  movss xmm2, [rip + fc_form_k]
  call dsp_svf
  movss [rsp + S_FORML], xmm0

  lea rdi, [r12 + V_FORM_J1]
  mov esi, 2
  movss xmm0, [rsp + S_PRER]
  movss xmm1, [rsp + S_TMP1]
  mulss xmm1, [rip + fc_f_r_off]
  movss xmm2, [rip + fc_form_k]
  call dsp_svf
  movss [rsp + S_FORMR], xmm0

  lea rdi, [r12 + V_FORM2_I1]
  mov esi, 2
  movss xmm0, [rsp + S_PREL]
  movss xmm1, [rsp + S_TMP2]
  movss xmm2, [rip + fc_form2_k]
  call dsp_svf
  movss [rsp + S_TMP3], xmm0

  lea rdi, [r12 + V_FORM2_J1]
  mov esi, 2
  movss xmm0, [rsp + S_PRER]
  movss xmm1, [rsp + S_TMP2]
  mulss xmm1, [rip + fc_f_r_off]
  movss xmm2, [rip + fc_form2_k]
  call dsp_svf
  movss [rsp + S_TMP4], xmm0
.Lno_formant:

  /* -------- stereo TPT filters -------- */
  movss xmm1, [r12 + V_G_LEFT]
  mulss xmm1, [rsp + S_FILT]
  maxss xmm1, [rip + fc_0001]
  minss xmm1, [rip + fc_35]
  lea rdi, [r12 + V_F1_I1]
  mov esi, [rip + p_ftype]
  movss xmm0, [rsp + S_PREL]
  movss xmm2, [rip + p_res_k]
  call dsp_svf
  movss [rsp + S_FLTL], xmm0
  movss xmm1, [r12 + V_G_RIGHT]
  addss xmm1, [rip + fc_swidth]
  mulss xmm1, [rsp + S_FILT]
  maxss xmm1, [rip + fc_0001]
  minss xmm1, [rip + fc_35]
  lea rdi, [r12 + V_F2_I1]
  mov esi, [rip + p_ftype]
  movss xmm0, [rsp + S_PRER]
  movss xmm2, [rip + p_res_k]
  call dsp_svf
  movss [rsp + S_FLTR], xmm0
  cmp dword ptr [rip + p_engine], 3
  jne .Lno_formix
  movss xmm0, [rsp + S_FORML]
  mulss xmm0, [rip + fc_form_gain]
  addss xmm0, [rsp + S_FLTL]
  movss xmm1, [rsp + S_TMP3]
  mulss xmm1, [rip + fc_form2_gain]
  addss xmm0, xmm1
  movss [rsp + S_FLTL], xmm0
  movss xmm0, [rsp + S_FORMR]
  mulss xmm0, [rip + fc_form_gain]
  addss xmm0, [rsp + S_FLTR]
  movss xmm1, [rsp + S_TMP4]
  mulss xmm1, [rip + fc_form2_gain]
  addss xmm0, xmm1
  movss [rsp + S_FLTR], xmm0
.Lno_formix:

  /* -------- drive + VCA + stereo note pan + accumulate -------- */
  movss xmm0, [rsp + S_FLTL]
  call dsp_drive
  mulss xmm0, [rsp + S_AMP]
  mulss xmm0, [r12 + V_PAN_L]
  movss xmm1, [r14 + rbx*4]
  addss xmm1, xmm0
  movss [r14 + rbx*4], xmm1
  movss xmm0, [rsp + S_FLTR]
  call dsp_drive
  mulss xmm0, [rsp + S_AMP]
  mulss xmm0, [r12 + V_PAN_R]
  movss xmm1, [r15 + rbx*4]
  addss xmm1, xmm0
  movss [r15 + rbx*4], xmm1
  inc ebx
  cmp ebx, r13d
  jb .Lv_loop
.Lv_done:
  add rsp, 104
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret

/* ================================================================== */
/* Public API                                                          */
/* ================================================================== */
.globl dsp_param_count
dsp_param_count:
  xor eax, eax
  ret

.globl dsp_note_off
dsp_note_off:
  lea rcx, [rip + dsp_voices]
  mov r8d, 16
.Lno_loop:
  cmp dword ptr [rcx + V_ACTIVE], 0
  je .Lno_next
  cmp dword ptr [rcx + V_GATE], 0
  je .Lno_next
  test edi, edi
  jz .Lno_kill
  cmp [rcx + V_NOTE], edi
  jne .Lno_next
.Lno_kill:
  mov dword ptr [rcx + V_GATE], 0
  mov dword ptr [rcx + V_STAGE], 4
.Lno_next:
  add rcx, V_SIZE
  dec r8d
  jnz .Lno_loop
  xor eax, eax
  ret

/* dsp_note_on(esi=note, edx=velocity) */
.globl dsp_note_on
dsp_note_on:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 40
  /* clamp note */
  cmp esi, 0
  jge .Lon_n1
  xor esi, esi
.Lon_n1:
  cmp esi, 127
  jle .Lon_n2
  mov esi, 127
.Lon_n2:
  /* clamp velocity */
  cmp edx, 1
  jge .Lon_v1
  mov edx, 1
.Lon_v1:
  cmp edx, 127
  jle .Lon_v2
  mov edx, 127
.Lon_v2:
  mov r13d, esi              /* note */
  mov r14d, edx              /* vel */
  lea rcx, [rip + dsp_voices]
  xor r8d, r8d               /* chosen ptr = 0 */
  /* pass 1: inactive */
  mov r9, rcx
  mov r10d, 16
.Lon_p1:
  cmp dword ptr [r9 + V_ACTIVE], 0
  jne .Lon_p1n
  mov r8, r9
  jmp .Lon_pick
.Lon_p1n:
  add r9, V_SIZE
  dec r10d
  jnz .Lon_p1
  /* pass 2: released, lowest env */
  mov r9, rcx
  mov r10d, 16
  mov r11d, 0
  movss xmm0, [rip + fc_two]
  movaps xmm1, xmm0
.Lon_p2:
  cmp dword ptr [r9 + V_ACTIVE], 0
  je .Lon_p2n
  cmp dword ptr [r9 + V_GATE], 0
  jne .Lon_p2n
  movss xmm2, [r9 + V_ENV]
  ucomiss xmm2, xmm1
  jae .Lon_p2n
  movaps xmm1, xmm2
  mov r8, r9
  mov r11d, 1
.Lon_p2n:
  add r9, V_SIZE
  dec r10d
  jnz .Lon_p2
  test r11d, r11d
  jnz .Lon_pick
  /* pass 3: quietest active voice (min envelope); ties keep lower index */
  mov r9, rcx
  mov r10d, 16
  movss xmm1, [rip + fc_two]
  mov r8, rcx
.Lon_p3:
  cmp dword ptr [r9 + V_ACTIVE], 0
  je .Lon_p3n
  movss xmm2, [r9 + V_ENV]
  ucomiss xmm2, xmm1
  jae .Lon_p3n
  movaps xmm1, xmm2
  mov r8, r9
.Lon_p3n:
  add r9, V_SIZE
  dec r10d
  jnz .Lon_p3
.Lon_pick:
  mov r12, r8
  /* clear voice state */
  mov rdi, r12
  xor eax, eax
  mov ecx, V_SIZE/8
  rep stosq
  mov dword ptr [r12 + V_ACTIVE], 1
  mov dword ptr [r12 + V_GATE], 1
  mov [r12 + V_NOTE], r13d
  mov dword ptr [r12 + V_AGE], 0
  mov dword ptr [r12 + V_STAGE], 1
  cvtsi2ss xmm0, r14d
  mulss xmm0, [rip + fc_inv127]
  movss [r12 + V_VEL], xmm0
  movss xmm0, [rip + fc_one]
  movss [r12 + V_FILT_CUR], xmm0
  movss [r12 + V_PLUCK], xmm0
  mov dword ptr [r12 + V_FILT_STEP], 0
  mov dword ptr [r12 + V_AUX_PH], 0
  /* filter envelope, velocity brightness, pitch envelope, drift, transient */
  movss xmm0, [rip + fc_one]
  movss [r12 + V_FENV], xmm0
  movss [r12 + V_TENV], xmm0
  movss xmm0, [rip + p_fenv_coef]
  movss [r12 + V_FENV_COEF], xmm0
  movss xmm0, [rip + p_fenv_amt]
  movss [r12 + V_FENV_AMT], xmm0
  movss xmm0, [r12 + V_VEL]
  subss xmm0, [rip + fc_vel_pivot]
  mulss xmm0, [rip + p_vel_sens]
  movss [r12 + V_VEL_OCT], xmm0
  movss xmm0, [rip + p_penv_ratio]
  subss xmm0, [rip + fc_one]
  movss [r12 + V_PENV_D], xmm0
  movss xmm0, [rip + p_penv_coef]
  movss [r12 + V_PENV_COEF], xmm0
  movss xmm0, [rip + p_drift_amt]
  movss [r12 + V_DRIFT_AMT], xmm0
  mov dword ptr [r12 + V_DRIFT_VAL], 0
  mov eax, [rip + dsp_rng]
  imul eax, eax, 1664525
  add eax, 1013904223
  mov [rip + dsp_rng], eax
  mov [r12 + V_DRIFT_ST], eax
  /* seed noise rng from global (stereo pair) */
  mov eax, [rip + dsp_rng]
  imul eax, eax, 1664525
  add eax, 1013904223
  mov [rip + dsp_rng], eax
  or eax, 1
  mov [r12 + V_NOISE], eax
  mov eax, [rip + dsp_rng]
  imul eax, eax, 1664525
  add eax, 1013904223
  mov [rip + dsp_rng], eax
  or eax, 1
  mov [r12 + V_NOISE2], eax
  /* phases: pseudo-random offsets for all oscillators + supersaw banks */
  lea r8, [rip + ph_rand_offsets]
.Lon_ph_loop:
  movzx r9d, WORD PTR [r8]
  cmp r9d, 0xFFFF
  je .Lon_ph_done
  mov eax, [rip + dsp_rng]
  imul eax, eax, 1664525
  add eax, 1013904223
  mov [rip + dsp_rng], eax
  shr eax, 16
  and eax, 255
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss [r12 + r9], xmm0
  add r8, 2
  jmp .Lon_ph_loop
.Lon_ph_done:
  mov dword ptr [r12 + V_PH_SUB], 0
  mov eax, [rip + p_engine]
  cmp eax, 2
  jne .Lon_ph_nofm
  /* FM: coherent carrier + modulator phase for a clean strike */
  mov dword ptr [r12 + V_PH1], 0
  mov dword ptr [r12 + V_PH2], 0
  mov dword ptr [r12 + V_PH3], 0
  jmp .Lon_ph_engine_done
.Lon_ph_nofm:
  cmp eax, 5
  jne .Lon_ph_nobass
  mov dword ptr [r12 + V_PH5], 0
  mov dword ptr [r12 + V_PH6], 0
  jmp .Lon_ph_engine_done
.Lon_ph_nobass:
  cmp eax, 7
  jne .Lon_ph_engine_done
  mov dword ptr [r12 + V_PH5], 0
.Lon_ph_engine_done:
  /* pitch: 440 * 2^((note-69)/12) */
  mov eax, r13d
  sub eax, 69
  cvtsi2ss xmm0, eax
  divss xmm0, [rip + fc_12d]
  call dsp_exp2
  mulss xmm0, [rip + fc_440]
  movss [r12 + V_FREQ], xmm0
  divss xmm0, [rip + fc_48000]
  /* symmetric detune: osc1 = base*2^(-d/2), osc2 = base*2^(+d/2);
     the FM carrier stays exactly at the note and uses osc2 as modulator */
  movss [rsp + 0], xmm0
  mov eax, [rip + p_engine]
  cmp eax, 2
  je .Lon_inc_fm
  mulss xmm0, [rip + p_osc1_ratio]
.Lon_inc_fm:
  movss [r12 + V_INC1], xmm0
  movss xmm1, [rsp + 0]
  mulss xmm1, [rip + p_osc2_ratio]
  movss [r12 + V_INC2], xmm1
  movss xmm2, [rsp + 0]
  mulss xmm2, [rip + fc_05]
  movss [r12 + V_INC_SUB], xmm2
  /* supersaw detune ratios: +-0.35, +-0.65, +1.0 of detune (xmm0=inc1, xmm1=inc2) */
  movss xmm4, [rip + p_det]
  movaps xmm5, xmm0
  movaps xmm6, xmm1
  movaps xmm0, xmm4
  mulss xmm0, [rip + fc_ss1]
  call dsp_exp2
  movaps xmm7, xmm0
  movaps xmm0, xmm4
  mulss xmm0, [rip + fc_ss1]
  xorps xmm0, [rip + sign_mask]
  call dsp_exp2
  movaps xmm8, xmm0
  movaps xmm0, xmm4
  mulss xmm0, [rip + fc_ss2]
  call dsp_exp2
  movaps xmm9, xmm0
  movaps xmm0, xmm4
  mulss xmm0, [rip + fc_ss2]
  xorps xmm0, [rip + sign_mask]
  call dsp_exp2
  movaps xmm10, xmm0
  movaps xmm0, xmm4
  call dsp_exp2
  movaps xmm11, xmm0
  movaps xmm0, xmm4
  xorps xmm0, [rip + sign_mask]
  call dsp_exp2
  movaps xmm12, xmm0
  /* bank 1 */
  movss [r12 + V_SS1_INC + 0], xmm5
  movaps xmm0, xmm5
  mulss xmm0, xmm7
  movss [r12 + V_SS1_INC + 4], xmm0
  movaps xmm0, xmm5
  mulss xmm0, xmm8
  movss [r12 + V_SS1_INC + 8], xmm0
  movaps xmm0, xmm5
  mulss xmm0, xmm9
  movss [r12 + V_SS1_INC + 12], xmm0
  movaps xmm0, xmm5
  mulss xmm0, xmm10
  movss [r12 + V_SS1_INC + 16], xmm0
  movaps xmm0, xmm5
  mulss xmm0, xmm11
  movss [r12 + V_SS1_INC + 20], xmm0
  movaps xmm0, xmm5
  mulss xmm0, xmm12
  movss [r12 + V_SS1_INC + 24], xmm0
  /* bank 2 */
  movss [r12 + V_SS2_INC + 0], xmm6
  movaps xmm0, xmm6
  mulss xmm0, xmm7
  movss [r12 + V_SS2_INC + 4], xmm0
  movaps xmm0, xmm6
  mulss xmm0, xmm8
  movss [r12 + V_SS2_INC + 8], xmm0
  movaps xmm0, xmm6
  mulss xmm0, xmm9
  movss [r12 + V_SS2_INC + 12], xmm0
  movaps xmm0, xmm6
  mulss xmm0, xmm10
  movss [r12 + V_SS2_INC + 16], xmm0
  movaps xmm0, xmm6
  mulss xmm0, xmm11
  movss [r12 + V_SS2_INC + 20], xmm0
  movaps xmm0, xmm6
  mulss xmm0, xmm12
  movss [r12 + V_SS2_INC + 24], xmm0
  /* companion strings: +-comp * detune */
  mov eax, [rip + p_engine]
  movss xmm0, [rip + fc_comp7]
  cmp eax, 4
  jne .Lon_cd1
  movss xmm0, [rip + fc_comp4]
.Lon_cd1:
  mulss xmm0, xmm4
  call dsp_exp2
  movaps xmm7, xmm0
  mov eax, [rip + p_engine]
  movss xmm0, [rip + fc_comp7]
  cmp eax, 4
  jne .Lon_cd2
  movss xmm0, [rip + fc_comp4]
.Lon_cd2:
  mulss xmm0, xmm4
  xorps xmm0, [rip + sign_mask]
  call dsp_exp2
  movaps xmm8, xmm0
  movss xmm0, [rsp + 0]
  mulss xmm0, xmm7
  movss [r12 + V_INC3], xmm0
  movss xmm0, [rsp + 0]
  mulss xmm0, xmm8
  movss [r12 + V_INC4], xmm0
  /* engine-specific harmonic partials */
  mov eax, [rip + p_engine]
  cmp eax, 5
  jne .Lon_inc_h
  movaps xmm0, xmm5
  addss xmm0, xmm0
  movss [r12 + V_INC5], xmm0
  movaps xmm0, xmm5
  addss xmm0, xmm0
  addss xmm0, xmm5
  movss [r12 + V_INC6], xmm0
  jmp .Lon_inc_done
.Lon_inc_h:
  cmp eax, 7
  jne .Lon_inc_done
  movaps xmm0, xmm5
  mulss xmm0, [rip + fc_metal_ratio]
  movss [r12 + V_INC5], xmm0
.Lon_inc_done:
  /* filter cutoff with 30% key tracking */
  mov eax, r13d
  sub eax, 60
  cvtsi2ss xmm0, eax
  divss xmm0, [rip + fc_12d]
  mulss xmm0, [rip + fc_03]
  call dsp_exp2
  mulss xmm0, [rip + p_cutoff_hz]
  maxss xmm0, [rip + fc_30]
  minss xmm0, [rip + fc_19000]
  mulss xmm0, [rip + fc_pi]
  divss xmm0, [rip + fc_48000]
  call dsp_tan_x
  maxss xmm0, [rip + fc_0001]
  minss xmm0, [rip + fc_35]
  movaps xmm1, xmm0
  movss [r12 + V_G_LEFT], xmm1
  /* right slightly higher */
  movaps xmm2, xmm0
  mulss xmm2, [rip + fc_104]
  movss [r12 + V_G_RIGHT], xmm2
  movss xmm0, [rip + p_res_k]
  movss [r12 + V_RES_K], xmm0

  /* subtle stereo note panning (mono center below MIDI 50) */
  movss xmm1, [rip + fc_one]
  movss xmm2, [rip + fc_one]
  mov eax, r13d
  cmp eax, [rip + fc_pan_min_n]
  jb .Lon_pan_set
  mov ecx, [rip + p_texture]
  cmp ecx, 4                        /* keep Sub Pulse mono */
  je .Lon_pan_set
  cmp ecx, 13                       /* keep Warm Bass mono */
  je .Lon_pan_set
  sub eax, 64
  cvtsi2ss xmm0, eax
  divss xmm0, [rip + fc_pan_div]
  maxss xmm0, [rip + fc_negone]
  minss xmm0, [rip + fc_one]
  mulss xmm0, [rip + p_pan_width]
  /* gentle equal-ish balance: L = 1 - p, R = 1 + p (clamped) */
  movss xmm1, [rip + fc_one]
  subss xmm1, xmm0
  movss xmm2, [rip + fc_one]
  addss xmm2, xmm0
.Lon_pan_set:
  movss [r12 + V_PAN_L], xmm1
  movss [r12 + V_PAN_R], xmm2

  /* Arp Pulse initial state */
  mov DWORD PTR [r12 + V_ARP_PH], 0
  mov DWORD PTR [r12 + V_ARP_STEP], 0
  movss xmm0, [rip + fc_one]
  movss [r12 + V_ARP_ENV], xmm0

  /* Felt Piano / Plucked Harp: slightly faster brightness decay on higher notes */
  mov eax, [rip + p_texture]
  test eax, eax
  jz .Lon_pdecay
  cmp eax, 7
  jne .Lon_pdecay_done
.Lon_pdecay:
  mov eax, r13d
  sub eax, 48
  test eax, eax
  jle .Lon_pdecay_done
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_001]
  addss xmm0, [rip + fc_one]
  mulss xmm0, [r12 + V_FENV_COEF]
  movss [r12 + V_FENV_COEF], xmm0
.Lon_pdecay_done:

  /* raw LFO phase */
  mov eax, [rip + dsp_rng]
  shr eax, 16
  and eax, 255
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss [r12 + V_LFO_PH], xmm0
  /* tell tail tracker that a voice is active */
  mov dword ptr [rip + dsp_tail], 120000
  add rsp, 40
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  xor eax, eax
  ret

/* dsp_is_active() */
.globl dsp_is_active
dsp_is_active:
  lea rcx, [rip + dsp_voices]
  mov edx, 16
.Lia_loop:
  cmp dword ptr [rcx + V_ACTIVE], 0
  jne .Lia_yes
  add rcx, V_SIZE
  dec edx
  jnz .Lia_loop
  cmp dword ptr [rip + dsp_tail], 0
  jg .Lia_yes
  xor eax, eax
  ret
.Lia_yes:
  mov eax, 1
  ret

/* dsp_render_block(rdi=out s16, esi=frames) -> eax=frames */
.globl dsp_render_block
dsp_render_block:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 24
  mov r12, rdi               /* out */
  mov r13d, esi              /* total */
  test r13d, r13d
  jle .Lrb_zero
  cmp qword ptr [rip + dsp_preset], 0
  je .Lrb_silent
  xor r14d, r14d             /* done */
.Lrb_chunk:
  mov r15d, r13d
  sub r15d, r14d
  cmp r15d, 256
  jle .Lrb_c1
  mov r15d, 256
.Lrb_c1:
  /* zero mix buffer (256 qwords = 2048 bytes) */
  lea rdi, [rip + mix_buf]
  xor eax, eax
  mov ecx, 256
  rep stosq
  /* render active voices */
  lea rbx, [rip + dsp_voices]
  mov dword ptr [rsp + 0], 0
.Lrb_vloop:
  cmp dword ptr [rbx + V_ACTIVE], 0
  je .Lrb_vnext
  mov rdi, rbx
  mov esi, r15d
  call dsp_render_voice
  mov dword ptr [rip + dsp_tail], 120000
.Lrb_vnext:
  add rbx, V_SIZE
  inc dword ptr [rsp + 0]
  cmp dword ptr [rsp + 0], 16
  jb .Lrb_vloop
  /* fx + convert */
  mov rdi, r12
  mov esi, r15d
  call dsp_render_fx
  /* advance out ptr, counters */
  mov eax, r15d
  shl rax, 2
  add r12, rax
  add r14d, r15d
  /* tail countdown when no voices active */
  /* (handled after loop to keep simple) */
  cmp r14d, r13d
  jb .Lrb_chunk
  /* if no voice active, reduce tail by total frames */
  call dsp_any_voice
  test eax, eax
  jnz .Lrb_done
  mov eax, [rip + dsp_tail]
  sub eax, r13d
  jns .Lrb_tailok
  xor eax, eax
.Lrb_tailok:
  mov [rip + dsp_tail], eax
.Lrb_done:
  mov eax, r13d
  jmp .Lrb_ret
.Lrb_silent:
  /* no preset: zero the output */
  mov rdi, r12
  xor eax, eax
  mov ecx, r13d              /* 1 dword = 4 bytes per stereo S16 frame */
  rep stosd
  mov eax, r13d
  jmp .Lrb_ret
.Lrb_zero:
  xor eax, eax
.Lrb_ret:
  add rsp, 24
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret

dsp_any_voice:
  lea rcx, [rip + dsp_voices]
  mov edx, 16
.Lav_loop:
  cmp dword ptr [rcx + V_ACTIVE], 0
  jne .Lav_yes
  add rcx, V_SIZE
  dec edx
  jnz .Lav_loop
  xor eax, eax
  ret
.Lav_yes:
  mov eax, 1
  ret

/* ================================================================== */
/* dsp_init(rdi=preset)                                                */
/* ================================================================== */
.globl dsp_init
dsp_init:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 72
  /* flush-to-zero + denormals-are-zero for the audio thread */
  stmxcsr [rsp + 64]
  mov eax, [rsp + 64]
  or eax, 0x8040
  mov [rsp + 64], eax
  ldmxcsr [rsp + 64]
  mov r12, rdi
  test r12, r12
  jnz .Lini_have
  lea r12, [rip + dsp_zero_preset]
.Lini_have:
  mov [rip + dsp_preset], r12
  /* clear voices, mix, chorus, delay */
  lea rdi, [rip + dsp_voices]
  xor eax, eax
  mov ecx, 16*V_SIZE/8
  rep stosq
  lea rdi, [rip + mix_buf]
  mov ecx, 256
  rep stosq
  mov dword ptr [rip + dsp_tail], 0

  /* rng seed */
  movzx eax, WORD PTR [r12 + PR_NAME_ID]
  imul eax, eax, 2654435761
  add eax, 0x1234567
  or eax, 1
  mov [rip + dsp_rng], eax

  mov rdi, r12
  call dsp_apply_params

  /* effect state + FX mix parameters (full reset) */
  mov rdi, r12
  call dsp_fx_init

  add rsp, 72
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  xor eax, eax
  ret

/* helper: read signed byte macro offset k (edi=0..7) as float [-1, 1] -> xmm0 */
dsp_macro_f:
  lea rax, [rip + dsp_macro_offs]
  movsx eax, BYTE PTR [rax + rdi]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv100]
  ret

/* ================================================================== */
/* dsp_set_macros(rdi=s8[8] ptr or NULL): live update, no reset        */
/* ================================================================== */
.globl dsp_set_macros
dsp_set_macros:
  push rbx
  push r12
  push r13
  lea rax, [rip + dsp_macro_offs]
  test rdi, rdi
  jz .Ldsm_zero
  mov rcx, QWORD PTR [rdi]
  mov QWORD PTR [rax], rcx
  jmp .Ldsm_fwd
.Ldsm_zero:
  mov QWORD PTR [rax], 0
.Ldsm_fwd:
  lea rdi, [rip + dsp_macro_offs]
  call dsp_fx_set_macros
  mov rdi, QWORD PTR [rip + dsp_preset]
  test rdi, rdi
  jz .Ldsm_ret
  mov r12, rdi
  call dsp_apply_params
  mov rdi, r12
  call dsp_fx_update_live
.Ldsm_ret:
  pop r13
  pop r12
  pop rbx
  xor eax, eax
  ret

/* ================================================================== */
/* dsp_apply_params(rdi=preset): compute synthesis params + macros     */
/* ================================================================== */
dsp_apply_params:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 56
  mov r12, rdi

  /* integer fields */
  movzx eax, BYTE PTR [r12 + PR_ENGINE]
  and eax, 7
  mov [rip + p_engine], eax
  movzx eax, BYTE PTR [r12 + PR_TEXTURE]
  and eax, 15
  mov [rip + p_texture], eax
  movzx eax, BYTE PTR [r12 + PR_CAT]
  and eax, 15
  mov [rip + p_cat], eax
  movzx eax, BYTE PTR [r12 + PR_WAVE1]
  and eax, 7
  mov [rip + p_wave1], eax
  movzx eax, BYTE PTR [r12 + PR_WAVE2]
  and eax, 7
  mov [rip + p_wave2], eax
  movzx eax, BYTE PTR [r12 + PR_FTYPE]
  cmp eax, 4
  jbe .Lini_ft
  mov eax, 1
.Lini_ft:
  mov [rip + p_ftype], eax
  movzx eax, BYTE PTR [r12 + PR_LFO_SHAPE]
  cmp eax, 4
  jbe .Lini_ls
  xor eax, eax
.Lini_ls:
  mov [rip + p_lfo_shape], eax

  /* cache live macro offsets on stack (8 floats at [rsp+0..28]) */
  xor ebx, ebx
.Lmac_ld:
  mov edi, ebx
  call dsp_macro_f
  movss [rsp + rbx*4], xmm0
  inc ebx
  cmp ebx, 8
  jb .Lmac_ld

  /* feel-matched choir vowel formant centers */
  mov eax, [rip + p_cat]
  lea rcx, [rip + cat_form1_g]
  movss xmm0, [rcx + rax*4]
  movss [rip + p_form1_g], xmm0
  lea rcx, [rip + cat_form2_g]
  movss xmm0, [rcx + rax*4]
  movss [rip + p_form2_g], xmm0

  /* stereo pan width: base + Width macro */
  movss xmm0, [rip + fc_pan_base]
  movss xmm1, [rsp + 12]           /* Width */
  mulss xmm1, [rip + fc_0_50]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_pan_max]
  movss [rip + p_pan_width], xmm0

  /* normalized floats: xmm12=mix, xmm13=sub, xmm14=noise, xmm15=detune */
  movzx eax, BYTE PTR [r12 + PR_MIX]
  cvtsi2ss xmm12, eax
  mulss xmm12, [rip + fc_inv255]
  movzx eax, BYTE PTR [r12 + PR_SUB]
  cvtsi2ss xmm13, eax
  mulss xmm13, [rip + fc_inv255]
  movss xmm0, [rsp + 0]            /* Warmth -> subtle sub boost */
  mulss xmm0, [rip + fc_0_18]
  addss xmm13, xmm0
  maxss xmm13, [rip + fc_zero]
  minss xmm13, [rip + fc_one]

  movzx eax, BYTE PTR [r12 + PR_NOISE]
  cvtsi2ss xmm14, eax
  mulss xmm14, [rip + fc_inv255]
  movss xmm0, [rsp + 4]            /* Air -> subtle breath/air noise */
  mulss xmm0, [rip + fc_0_12]
  addss xmm14, xmm0
  maxss xmm14, [rip + fc_zero]
  minss xmm14, [rip + fc_one]

  movzx eax, BYTE PTR [r12 + PR_DETUNE]
  cvtsi2ss xmm15, eax
  mulss xmm15, [rip + fc_inv255]
  movss xmm0, [rsp + 12]           /* Width -> detune spread */
  mulss xmm0, [rip + fc_0_35]
  addss xmm15, xmm0
  maxss xmm15, [rip + fc_zero]
  minss xmm15, [rip + fc_one]

  /* default gains */
  movss xmm0, [rip + fc_042]
  movss [rip + p_osc1_gain], xmm0
  movss xmm0, [rip + fc_010]
  movaps xmm1, xmm12
  mulss xmm1, [rip + fc_048]
  addss xmm0, xmm1
  movss [rip + p_osc2_gain], xmm0
  movaps xmm0, xmm13
  mulss xmm0, [rip + fc_030]
  movss [rip + p_sub_gain], xmm0
  movaps xmm0, xmm14
  mulss xmm0, [rip + fc_028]
  movss [rip + p_noise_gain], xmm0
  movss xmm0, [rsp + 8]            /* Grit -> gentle ring edge */
  maxss xmm0, [rip + fc_zero]
  mulss xmm0, [rip + fc_0_12]
  movss [rip + p_ring_gain], xmm0
  mov dword ptr [rip + p_fm_index], 0

  /* engine flavor overrides */
  movss xmm0, [rip + fc_trans_0]
  movss [rip + p_transient_gain], xmm0
  mov eax, [rip + p_engine]
  cmp eax, 1
  je .Lini_e1
  cmp eax, 2
  je .Lini_e2
  cmp eax, 3
  je .Lini_e3
  cmp eax, 4
  je .Lini_e4
  cmp eax, 5
  je .Lini_e5
  cmp eax, 6
  je .Lini_e6
  cmp eax, 7
  je .Lini_e7
  jmp .Lini_edone
.Lini_e1: /* string ensemble */
  movss xmm0, [rip + fc_trans_1]
  movss [rip + p_transient_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_07]
  addss xmm0, [rip + fc_08]
  movss [rip + p_osc2_gain], xmm0
  movss xmm0, [rip + fc_038]
  movss [rip + p_osc1_gain], xmm0
  jmp .Lini_edone
.Lini_e2: /* FM glass */
  movss xmm0, [rip + fc_trans_2]
  movss [rip + p_transient_gain], xmm0
  mov dword ptr [rip + p_osc2_gain], 0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_110]
  addss xmm0, [rip + fc_012]
  movss [rip + p_fm_index], xmm0
  movss xmm0, [rip + fc_052]
  movss [rip + p_osc1_gain], xmm0
  movss xmm0, [rip + p_sub_gain]
  mulss xmm0, [rip + fc_03]
  movss [rip + p_sub_gain], xmm0
  jmp .Lini_edone
.Lini_e3: /* choir / pad */
  movss xmm0, [rip + fc_trans_3]
  movss [rip + p_transient_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_07]
  addss xmm0, [rip + fc_010]
  movss [rip + p_osc2_gain], xmm0
  movss xmm0, [rip + p_noise_gain]
  addss xmm0, [rip + fc_006]
  addss xmm0, xmm14
  mulss xmm0, [rip + fc_05]
  movss [rip + p_noise_gain], xmm0
  movss xmm0, [rip + p_sub_gain]
  addss xmm0, [rip + fc_006]
  movss [rip + p_sub_gain], xmm0
  jmp .Lini_edone
.Lini_e4: /* pluck / keys */
  movss xmm0, [rip + fc_trans_4]
  movss [rip + p_transient_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_07]
  addss xmm0, [rip + fc_012]
  movss [rip + p_osc2_gain], xmm0
  movss xmm0, [rip + fc_046]
  movss [rip + p_osc1_gain], xmm0
  movss xmm0, [rip + p_sub_gain]
  mulss xmm0, [rip + fc_06]
  movss [rip + p_sub_gain], xmm0
  jmp .Lini_edone
.Lini_e5: /* sub bass */
  movss xmm0, [rip + fc_trans_5]
  movss [rip + p_transient_gain], xmm0
  movss xmm0, [rip + fc_034]
  movss [rip + p_osc1_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_05]
  addss xmm0, [rip + fc_006]
  movss [rip + p_osc2_gain], xmm0
  movaps xmm0, xmm13
  mulss xmm0, [rip + fc_06]
  addss xmm0, [rip + fc_040]
  minss xmm0, [rip + fc_085]
  movss [rip + p_sub_gain], xmm0
  jmp .Lini_edone
.Lini_e6: /* organ / drone */
  movss xmm0, [rip + fc_trans_6]
  movss [rip + p_transient_gain], xmm0
  movss xmm0, [rip + fc_036]
  movss [rip + p_osc1_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_06]
  addss xmm0, [rip + fc_025]
  movss [rip + p_osc2_gain], xmm0
  movss xmm0, [rip + p_sub_gain]
  addss xmm0, [rip + fc_010]
  movss [rip + p_sub_gain], xmm0
  movss xmm0, [rip + p_noise_gain]
  mulss xmm0, [rip + fc_04]
  movss [rip + p_noise_gain], xmm0
  jmp .Lini_edone
.Lini_e7: /* hybrid texture */
  movss xmm0, [rip + fc_trans_7]
  movss [rip + p_transient_gain], xmm0
  movss xmm0, [rip + fc_038]
  movss [rip + p_osc1_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_07]
  addss xmm0, [rip + fc_012]
  movss [rip + p_osc2_gain], xmm0
  movss xmm0, [rip + p_noise_gain]
  addss xmm0, xmm14
  mulss xmm0, [rip + fc_06]
  addss xmm0, [rip + fc_008]
  movss [rip + p_noise_gain], xmm0
  movaps xmm0, xmm12
  mulss xmm0, [rip + fc_05]
  addss xmm0, [rip + fc_014]
  addss xmm0, [rip + p_ring_gain]
  movss [rip + p_ring_gain], xmm0
.Lini_edone:

  /* archetype-specific transient gains */
  mov eax, [rip + p_texture]
  cmp eax, 0                       /* Felt Piano: warm LP wool thump */
  jne .Ltr_1
  movss xmm0, [rip + fc_felt_tr]
  movss [rip + p_transient_gain], xmm0
  jmp .Ltr_done
.Ltr_1:
  cmp eax, 1                       /* Strings: soft bow puff */
  jne .Ltr_7
  movss xmm0, [rip + fc_bow_puff]
  movss [rip + p_transient_gain], xmm0
  jmp .Ltr_done
.Ltr_7:
  cmp eax, 7                       /* Plucked Harp */
  jne .Ltr_8
  movss xmm0, [rip + fc_harp_tr]
  movss [rip + p_transient_gain], xmm0
  jmp .Ltr_done
.Ltr_8:
  cmp eax, 8                       /* Breathy Flute chiff */
  jne .Ltr_15
  movss xmm0, [rip + fc_2_2]
  movss [rip + p_transient_gain], xmm0
  jmp .Ltr_done
.Ltr_15:
  cmp eax, 15                      /* Hybrid Hit */
  jne .Ltr_done
  movss xmm0, [rip + fc_hit_tr]
  movss [rip + p_transient_gain], xmm0
.Ltr_done:

  /* dynamic organ drawbar registration from cutoff + drive */
  movzx eax, BYTE PTR [r12 + PR_CUTOFF]
  movzx ecx, BYTE PTR [r12 + PR_DRIVE]
  add eax, ecx
  shr eax, 1
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rip + fc_draw2_hi]
  subss xmm1, [rip + fc_draw2_lo]
  mulss xmm1, xmm0
  addss xmm1, [rip + fc_draw2_lo]
  movss [rip + p_draw2], xmm1
  movss xmm1, [rip + fc_draw3_hi]
  subss xmm1, [rip + fc_draw3_lo]
  mulss xmm1, xmm0
  addss xmm1, [rip + fc_draw3_lo]
  movss [rip + p_draw3], xmm1
  movss xmm1, [rip + fc_draw4_hi]
  subss xmm1, [rip + fc_draw4_lo]
  mulss xmm1, xmm0
  addss xmm1, [rip + fc_draw4_lo]
  movss [rip + p_draw4], xmm1

  /* detune ratios: symmetric +/- half-detune around the note */
  movaps xmm0, xmm15
  mulss xmm0, [rip + fc_0020833]
  call dsp_exp2
  movss [rip + p_osc2_ratio], xmm0
  movaps xmm0, xmm15
  mulss xmm0, [rip + fc_0020833]
  xorps xmm0, [rip + sign_mask]
  call dsp_exp2
  movss [rip + p_osc1_ratio], xmm0
  /* FM engine: use inharmonic modulator ratios selected by wave2 */
  mov eax, [rip + p_engine]
  cmp eax, 2
  jne .Lini_ratio_ok
  mov eax, [rip + p_wave2]
  lea rcx, [rip + fm_ratios]
  movss xmm0, [rcx + rax*4]
  movss [rip + p_osc2_ratio], xmm0
  movss xmm0, [rip + fc_one]
  movss [rip + p_osc1_ratio], xmm0
.Lini_ratio_ok:

  /* cutoff + live Warmth (-1.8 oct) + Air (+0.8 oct) */
  movzx eax, BYTE PTR [r12 + PR_CUTOFF]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_935]
  movss xmm1, [rsp + 0]            /* Warmth */
  mulss xmm1, [rip + fc_1_8]
  subss xmm0, xmm1
  movss xmm1, [rsp + 4]            /* Air */
  mulss xmm1, [rip + fc_0_8]
  addss xmm0, xmm1
  call dsp_exp2
  mulss xmm0, [rip + fc_30]
  mov eax, [rip + p_engine]
  cmp eax, 5
  jne .Lini_c1
  mulss xmm0, [rip + fc_075]
.Lini_c1:
  cmp eax, 2
  jne .Lini_c2
  mulss xmm0, [rip + fc_115]
.Lini_c2:
  cmp eax, 6
  jne .Lini_c3
  mulss xmm0, [rip + fc_11]
.Lini_c3:
  maxss xmm0, [rip + fc_30]
  minss xmm0, [rip + fc_19000]
  movss [rip + p_cutoff_hz], xmm0

  /* resonance k + Tension*0.25 + Grit*0.15 */
  movzx eax, BYTE PTR [r12 + PR_RESO]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 20]           /* Tension */
  mulss xmm1, [rip + fc_0_32]
  addss xmm0, xmm1
  movss xmm1, [rsp + 8]            /* Grit */
  mulss xmm1, [rip + fc_0_15]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_085]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_18]
  addss xmm1, [rip + fc_06]
  movss xmm0, [rip + fc_one]
  divss xmm0, xmm1
  movss [rip + p_res_k], xmm0

  /* drive + Grit*1.8 + Warmth*0.35 */
  movzx eax, BYTE PTR [r12 + PR_DRIVE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_32]
  movss xmm1, [rsp + 8]            /* Grit */
  mulss xmm1, [rip + fc_1_8]
  addss xmm0, xmm1
  movss xmm1, [rsp + 0]            /* Warmth */
  mulss xmm1, [rip + fc_0_35]
  addss xmm0, xmm1
  addss xmm0, [rip + fc_one]
  maxss xmm0, [rip + fc_one]
  minss xmm0, [rip + fc_pos3]
  movss [rip + p_drive_gain], xmm0
  movaps xmm1, xmm0
  mulss xmm1, xmm1
  movaps xmm2, xmm1
  mulss xmm2, [rip + fc_09]
  addss xmm2, [rip + fc_027]
  addss xmm1, [rip + fc_027]
  mulss xmm0, xmm1
  divss xmm0, xmm2
  movss xmm1, [rip + fc_one]
  divss xmm1, xmm0
  movss [rip + p_drive_norm], xmm1

  /* envelope times (+ Bloom macro) */
  movzx eax, BYTE PTR [r12 + PR_ATTACK]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 28]           /* Bloom */
  mulss xmm1, [rip + fc_0_18]
  addss xmm0, xmm1
  movss xmm1, [rsp + 20]           /* Tension tightens attack slightly */
  mulss xmm1, [rip + fc_0_12]
  subss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_8]
  addss xmm1, [rip + fc_0002]
  mulss xmm1, [rip + fc_48000]
  movss xmm0, [rip + fc_one]
  divss xmm0, xmm1
  movss [rip + p_att_inc], xmm0
  /* decay */
  movzx eax, BYTE PTR [r12 + PR_DECAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_6]
  addss xmm1, [rip + fc_dectime]
  mulss xmm1, [rip + fc_48000]
  addss xmm1, [rip + fc_45]
  movss xmm0, [rip + fc_45]
  divss xmm0, xmm1
  movss [rip + p_dec_coeff], xmm0
  /* sustain */
  movzx eax, BYTE PTR [r12 + PR_SUSTAIN]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss [rip + p_sustain], xmm0
  /* release (+ Bloom macro) */
  movzx eax, BYTE PTR [r12 + PR_RELEASE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 28]           /* Bloom */
  mulss xmm1, [rip + fc_0_32]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_10]
  addss xmm1, [rip + fc_reltime]
  mulss xmm1, [rip + fc_48000]
  addss xmm1, [rip + fc_5]
  movss xmm0, [rip + fc_5]
  divss xmm0, xmm1
  movss [rip + p_rel_coeff], xmm0

  /* LFO (+ Motion macro) */
  movzx eax, BYTE PTR [r12 + PR_LFO_RATE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 16]           /* Motion */
  mulss xmm1, [rip + fc_0_18]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  mulss xmm0, [rip + fc_864]
  call dsp_exp2
  mulss xmm0, [rip + fc_005]
  divss xmm0, [rip + fc_48000]
  movss [rip + p_lfo_inc], xmm0
  movzx eax, BYTE PTR [r12 + PR_LFO_DEPTH]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 16]           /* Motion */
  mulss xmm1, [rip + fc_0_32]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  movss [rip + p_lfo_depth], xmm0
  movaps xmm1, xmm0
  mulss xmm1, [rip + fc_vib]
  movss [rip + p_vib], xmm1
  movzx eax, BYTE PTR [r12 + PR_GLIDE]
  cvtsi2ss xmm2, eax
  mulss xmm2, [rip + fc_inv255]
  mulss xmm2, [rip + fc_drift_scale]
  movss [rip + p_drift_amt], xmm2
  movss xmm1, xmm0
  mulss xmm1, [rip + fc_12v]
  movss [rip + p_lfo_flt], xmm1
  movss xmm1, xmm0
  mulss xmm1, [rip + fc_022]
  movss [rip + p_lfo_trem], xmm1

  /* Arp Pulse rate: 2.4..6.6 Hz from PR_LFO_RATE (+ Motion) */
  movzx eax, BYTE PTR [r12 + PR_LFO_RATE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 16]
  mulss xmm1, [rip + fc_0_18]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  mulss xmm0, [rip + fc_arp_span_hz]
  addss xmm0, [rip + fc_arp_base_hz]
  divss xmm0, [rip + fc_48000]
  movss [rip + p_arp_inc], xmm0

  /* per-engine loudness trim */
  mov eax, [rip + p_engine]
  lea rcx, [rip + engine_trim]
  movss xmm0, [rip + fc_052]
  mulss xmm0, [rcx + rax*4]
  movss [rip + p_voice_gain], xmm0
  /* detune in octaves (cents / 1200) */
  movzx eax, BYTE PTR [r12 + PR_DETUNE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 12]           /* Width */
  mulss xmm1, [rip + fc_0_35]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  mulss xmm0, [rip + fc_det_div]
  movss [rip + p_det], xmm0
  /* ensemble / piano companion mix weights */
  movss xmm0, [rip + fc_ens_main]
  movss [rip + p_comp_main], xmm0
  movss xmm0, [rip + fc_ens_comp]
  movss [rip + p_comp_side], xmm0
  mov eax, [rip + p_engine]
  cmp eax, 4
  jne .Lini_comp_ok
  movss xmm0, [rip + fc_08]
  movss [rip + p_comp_main], xmm0
  movss xmm0, [rip + fc_032]
  movss [rip + p_comp_side], xmm0
.Lini_comp_ok:
  /* transient decay coefficient by engine */
  mov eax, [rip + p_engine]
  lea rcx, [rip + trans_coefs]
  movss xmm0, [rcx + rax*4]
  movss [rip + p_trans_coef], xmm0
  /* two-stage pluck/bell decay coefficient */
  mov dword ptr [rip + p_pluck_coef], 0
  mov eax, [rip + p_engine]
  cmp eax, 2
  je .Lini_pluck
  cmp eax, 4
  jne .Lini_pluck_done
.Lini_pluck:
  movzx eax, BYTE PTR [r12 + PR_DECAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_6]
  addss xmm1, [rip + fc_dectime]
  mulss xmm1, [rip + fc_pluck_t]
  maxss xmm1, [rip + fc_pluck_min]
  minss xmm1, [rip + fc_pluck_max]
  mulss xmm1, [rip + fc_48000]
  addss xmm1, [rip + fc_5]
  movss xmm0, [rip + fc_5]
  divss xmm0, xmm1
  movss [rip + p_pluck_coef], xmm0
.Lini_pluck_done:

  /* filter envelope depth (0..3 octaves + Tension*0.8) */
  movzx eax, BYTE PTR [r12 + PR_FENV_AMT]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_fenv_scale]
  movss xmm1, [rsp + 20]
  mulss xmm1, [rip + fc_0_8]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_pos3]
  movss [rip + p_fenv_amt], xmm0
  /* filter envelope decay: 12 ms .. 2.5 s (+ Bloom) */
  movzx eax, BYTE PTR [r12 + PR_FENV_DECAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movss xmm1, [rsp + 28]
  mulss xmm1, [rip + fc_0_18]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_zero]
  minss xmm0, [rip + fc_one]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_fenv_tspan]
  addss xmm1, [rip + fc_fenv_tmin]
  mulss xmm1, [rip + fc_48000]
  addss xmm1, [rip + fc_fenv_k]
  movss xmm0, [rip + fc_fenv_k]
  divss xmm0, xmm1
  movss [rip + p_fenv_coef], xmm0
  /* velocity-to-brightness sensitivity */
  movzx eax, BYTE PTR [r12 + PR_VEL_SENS]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_vel_scale]
  movss [rip + p_vel_sens], xmm0
  /* pitch envelope: hi nibble semitones, lo nibble time = 5 ms * 2^(n/4) */
  movzx eax, BYTE PTR [r12 + PR_PENV]
  mov ecx, eax
  shr ecx, 4
  and ecx, 15
  cvtsi2ss xmm0, ecx
  mulss xmm0, [rip + fc_inv12]
  call dsp_exp2
  movss [rip + p_penv_ratio], xmm0
  movzx eax, BYTE PTR [r12 + PR_PENV]
  and eax, 15
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_025]
  call dsp_exp2
  mulss xmm0, [rip + fc_penv_tmin]
  mulss xmm0, [rip + fc_48000]
  addss xmm0, [rip + fc_penv_k]
  movss xmm1, [rip + fc_penv_k]
  divss xmm1, xmm0
  movss [rip + p_penv_coef], xmm1

  add rsp, 56
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret

.section .note.GNU-stack,"",@progbits
