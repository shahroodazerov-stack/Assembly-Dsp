/*
 * CELLULOID 86 — pure x86-64 assembly polyphonic synthesizer engine.
 * SSE2 only, no libc, no external data.  See include/celluloid.inc.
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ---------------- voice record (160 bytes) ---------------- */
.equ V_ACTIVE,   0
.equ V_GATE,     4
.equ V_NOTE,     8
.equ V_AGE,      12
.equ V_VEL,      16
.equ V_FREQ,     20
.equ V_INC1,     24
.equ V_INC2,     28
.equ V_INC_SUB,  32
.equ V_INC3,     36
.equ V_INC4,     40
.equ V_INC5,     44
.equ V_INC6,     48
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
.equ V_SIZE,     192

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
fc_0041667: .float 0.0416666667
fc_0020833: .float 0.0208333333
fc_neg0020833: .float -0.0208333333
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
.align 16
fm_ratios:      .float 1.0, 1.5, 2.0, 2.76, 3.5, 4.0, 1.41421356, 0.5

/* supersaw phase/inc offsets for osc1 (0..2) and osc2 (3..5) */
ss_ph_off:  .byte V_PH1, V_PH3, V_PH4, V_PH2, V_PH5, V_PH6
ss_inc_off: .byte V_INC1, V_INC3, V_INC4, V_INC2, V_INC5, V_INC6

/* ---------------- bss state ---------------- */
.section .bss
.align 16
dsp_preset:   .zero 8
p_engine:     .zero 4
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
p_stack_hi:   .zero 4
p_stack_lo:   .zero 4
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
p_reverb_mix: .zero 4
p_delay_mix:  .zero 4
p_chorus_mix: .zero 4
p_shimmer_mix:.zero 4
p_voice_gain: .zero 4
p_fenv_amt:   .zero 4
p_fenv_coef:  .zero 4
p_vel_sens:   .zero 4
p_penv_ratio: .zero 4
p_penv_coef:  .zero 4
p_drift_amt:  .zero 4
p_transient_gain: .zero 4
p_trans_0:    .zero 4
rev_pre_w:    .zero 4
rev_lp:       .zero 8
dsp_tail:     .zero 4
dsp_rng:      .zero 4
.align 16
dsp_voices:   .zero 16*V_SIZE
.align 16
mix_buf:      .zero 2048          /* 256 frames stereo float: L at 0, R at 1024 */
.align 16
chorus_buf:   .zero 16384         /* 2 * 2048 floats */
chorus_w:     .zero 4
chorus_lfo_ph:.zero 4
.align 16
delay_buf:    .zero 131072        /* 2 * 16384 floats */
delay_w:      .zero 4
delay_lp:     .zero 8
shimmer_lp:   .zero 4
dc_lp:        .zero 8
.align 16
rev_pre:      .zero 1024*4
rev_p0:       .zero 113*4
rev_p1:       .zero 233*4
.align 16
rev_c0:       .zero 1215*4
rev_c1:       .zero 1293*4
rev_c2:       .zero 1390*4
rev_c3:       .zero 1476*4
rev_c4:       .zero 1548*4
rev_c5:       .zero 1623*4
rev_c6:       .zero 1695*4
rev_c7:       .zero 1760*4
rev_a0:       .zero 605*4
rev_a1:       .zero 480*4
rev_a2:       .zero 613*4
rev_a3:       .zero 491*4
.align 16
dsp_zero_preset: .zero PRESET_SIZE

.section .data
.align 8
/* comb descriptors: ptr(8), len(4), idx(4), store(4), pad(4) */
rev_combs:
  .quad rev_c0 ; .long 1215, 0, 0, 0
  .quad rev_c1 ; .long 1293, 0, 0, 0
  .quad rev_c2 ; .long 1390, 0, 0, 0
  .quad rev_c3 ; .long 1476, 0, 0, 0
  .quad rev_c4 ; .long 1548, 0, 0, 0
  .quad rev_c5 ; .long 1623, 0, 0, 0
  .quad rev_c6 ; .long 1695, 0, 0, 0
  .quad rev_c7 ; .long 1760, 0, 0, 0
/* allpass descriptors: ptr(8), len(4), idx(4), pad(8) */
rev_aps:
  .quad rev_a0 ; .long 605, 0, 0, 0
  .quad rev_a1 ; .long 480, 0, 0, 0
  .quad rev_a2 ; .long 613, 0, 0, 0
  .quad rev_a3 ; .long 491, 0, 0, 0
/* pre-diffusion allpasses (mono send, before the comb bank) */
rev_preaps:
  .quad rev_p0 ; .long 113, 0, 0, 0
  .quad rev_p1 ; .long 233, 0, 0, 0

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

/* supersaw: rdi=voice, esi=which(0/1), xmm0=vib -> xmm0 */
dsp_supersaw:
  sub rsp, 48
  movss [rsp + 0], xmm0
  mov [rsp + 8], rdi
  lea eax, [rsi + rsi*2]
  mov [rsp + 28], eax
  mov dword ptr [rsp + 24], 0
  mov dword ptr [rsp + 32], 0
.Lss_loop:
  mov rdx, [rsp + 8]
  mov eax, [rsp + 28]
  add eax, [rsp + 32]
  lea r8, [rip + ss_ph_off]
  movzx r9d, BYTE PTR [r8 + rax]
  lea r8, [rip + ss_inc_off]
  movzx r10d, BYTE PTR [r8 + rax]
  movss xmm0, [rdx + r9]
  movss xmm1, [rdx + r10]
  mulss xmm1, [rsp + 0]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lss_wrap
  subss xmm0, [rip + fc_one]
.Lss_wrap:
  movss [rdx + r9], xmm0
  mov eax, 2
  call dsp_wave_eval
  addss xmm0, [rsp + 24]
  movss [rsp + 24], xmm0
  mov eax, [rsp + 32]
  inc eax
  mov [rsp + 32], eax
  cmp eax, 3
  jb .Lss_loop
  movss xmm0, [rsp + 24]
  mulss xmm0, [rip + fc_024]
  add rsp, 48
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

/* chorus fractional delay read: rdi=buf, xmm0=delay, esi=write idx -> xmm0 */
dsp_chorus_read:
  cvtsi2ss xmm1, esi
  subss xmm1, xmm0
  cvttss2si eax, xmm1
  cvtsi2ss xmm2, eax
  movaps xmm3, xmm1
  subss xmm3, xmm2
  xorps xmm2, xmm2
  ucomiss xmm3, xmm2
  jae .Lchr1
  sub eax, 1
  addss xmm3, [rip + fc_one]
.Lchr1:
  mov ecx, eax
  and ecx, 2047
  movss xmm0, [rdi + rcx*4]
  inc ecx
  and ecx, 2047
  movss xmm1, [rdi + rcx*4]
  subss xmm1, xmm0
  mulss xmm1, xmm3
  addss xmm0, xmm1
  ret

/* ================================================================== */
/* Voice renderer: rdi=voice, esi=frames; accumulates into mix_buf.    */
/* ================================================================== */
dsp_render_voice:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 72
  mov r12, rdi
  mov r13d, esi
  lea r14, [rip + mix_buf]
  lea r15, [rip + mix_buf + 1024]
  xor ebx, ebx
  mov dword ptr [rsp + 52], 0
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
  movss [rsp + 4], xmm0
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
  movss [rsp + 8], xmm0

  /* vibrato multiplier */
  mulss xmm0, [rip + p_vib]
  addss xmm0, [rip + fc_one]
  movss [rsp + 56], xmm0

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

  /* control-rate update (every 16 samples): pitch + filter factors */
  mov eax, [rsp + 52]
  test eax, eax
  jnz .Lctrl_skip
  mov dword ptr [rsp + 52], 16
  movss xmm0, [r12 + V_PENV_D]
  addss xmm0, [rip + fc_one]
  movss xmm1, [r12 + V_DRIFT_VAL]
  mulss xmm1, [r12 + V_DRIFT_AMT]
  addss xmm0, xmm1
  movss [rsp + 64], xmm0
  movss xmm0, [r12 + V_FENV]
  mulss xmm0, [r12 + V_FENV_AMT]
  addss xmm0, [r12 + V_VEL_OCT]
  movss xmm1, [rsp + 8]
  mulss xmm1, [rip + p_lfo_flt]
  addss xmm0, xmm1
  maxss xmm0, [rip + fc_neg4]
  minss xmm0, [rip + fc_four]
  call dsp_exp2
  movss [rsp + 12], xmm0
  jmp .Lctrl_done
.Lctrl_skip:
  dec dword ptr [rsp + 52]
.Lctrl_done:
  movss xmm0, [rsp + 56]
  mulss xmm0, [rsp + 64]
  movss [rsp + 0], xmm0

  /* amp */
  movss xmm0, [rsp + 4]
  mulss xmm0, [r12 + V_VEL]
  mulss xmm0, [rip + p_voice_gain]
  movss xmm1, [rsp + 8]
  mulss xmm1, [rip + p_lfo_trem]
  movss xmm2, [rip + fc_one]
  subss xmm2, xmm1
  mulss xmm0, xmm2
  movss [rsp + 16], xmm0

  /* -------- osc1 -------- */
  mov eax, [rip + p_wave1]
  cmp eax, 5
  je .Losc1_ss
  movss xmm0, [r12 + V_PH1]
  movss xmm1, [r12 + V_INC1]
  mulss xmm1, [rsp + 0]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Losc1_wrap
  subss xmm0, [rip + fc_one]
.Losc1_wrap:
  movss [r12 + V_PH1], xmm0
  call dsp_wave_eval
  jmp .Losc1_done
.Losc1_ss:
  mov rdi, r12
  xor esi, esi
  movss xmm0, [rsp + 0]
  call dsp_supersaw
.Losc1_done:
  /* string/choir engines: add a detuned companion voice for ensemble width */
  mov eax, [rip + p_engine]
  cmp eax, 1
  je .Lens_chk
  cmp eax, 3
  jne .Losc1_store
.Lens_chk:
  mov eax, [rip + p_wave1]
  cmp eax, 5
  je .Losc1_store
  movss [rsp + 48], xmm0
  movss xmm0, [r12 + V_PH3]
  movss xmm1, [r12 + V_INC3]
  mulss xmm1, [rsp + 0]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lens_wrap
  subss xmm0, [rip + fc_one]
.Lens_wrap:
  movss [r12 + V_PH3], xmm0
  mov eax, [rip + p_wave1]
  call dsp_wave_eval
  mulss xmm0, [rip + fc_ens_comp]
  movss xmm1, [rsp + 48]
  mulss xmm1, [rip + fc_ens_main]
  addss xmm0, xmm1
.Losc1_store:
  movss [rsp + 20], xmm0

  /* -------- osc2 -------- */
  mov eax, [rip + p_wave2]
  cmp eax, 5
  je .Losc2_ss
  movss xmm0, [r12 + V_PH2]
  movss xmm1, [r12 + V_INC2]
  mulss xmm1, [rsp + 0]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Losc2_wrap
  subss xmm0, [rip + fc_one]
.Losc2_wrap:
  movss [r12 + V_PH2], xmm0
  call dsp_wave_eval
  jmp .Losc2_done
.Losc2_ss:
  mov rdi, r12
  mov esi, 1
  movss xmm0, [rsp + 0]
  call dsp_supersaw
.Losc2_done:
  movss [rsp + 24], xmm0

  /* -------- FM glass engine -------- */
  cmp dword ptr [rip + p_engine], 2
  jne .Lno_fm
  movss xmm1, [rsp + 24]
  mulss xmm1, [rip + p_fm_index]
  movss xmm2, [rsp + 4]
  mulss xmm2, [rip + fc_07]
  addss xmm2, [rip + fc_03]
  mulss xmm1, xmm2
  movss xmm0, [r12 + V_PH1]
  addss xmm0, xmm1
  xorps xmm2, xmm2
  ucomiss xmm0, xmm2
  jae .Lfm_pos
  addss xmm0, [rip + fc_one]
  ucomiss xmm0, xmm2
  jae .Lfm_pos
  addss xmm0, [rip + fc_one]
.Lfm_pos:
  ucomiss xmm0, [rip + fc_one]
  jb .Lfm_wrapped
  subss xmm0, [rip + fc_one]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfm_wrapped
  subss xmm0, [rip + fc_one]
.Lfm_wrapped:
  movss xmm1, [r12 + V_INC1]
  mulss xmm1, [rsp + 0]
  mov eax, [rip + p_wave1]
  call dsp_wave_eval
  movss [rsp + 20], xmm0
  mov dword ptr [rsp + 24], 0
.Lno_fm:
  movss xmm0, [rsp + 20]
  mulss xmm0, [rip + p_osc1_gain]
  movss xmm1, [rsp + 24]
  mulss xmm1, [rip + p_osc2_gain]
  addss xmm0, xmm1
  movss xmm2, [rip + p_ring_gain]
  xorps xmm3, xmm3
  ucomiss xmm2, xmm3
  jbe .Lno_ring
  mulss xmm2, [rsp + 20]
  mulss xmm2, [rsp + 24]
  addss xmm0, xmm2
.Lno_ring:
  movss [rsp + 28], xmm0

  /* -------- sub -------- */
  movss xmm0, [rip + p_sub_gain]
  xorps xmm3, xmm3
  ucomiss xmm0, xmm3
  jbe .Lno_sub
  movss xmm0, [r12 + V_PH_SUB]
  movss xmm1, [r12 + V_INC_SUB]
  mulss xmm1, [rsp + 0]
  addss xmm0, xmm1
  ucomiss xmm0, [rip + fc_one]
  jb .Lsub_wrap
  subss xmm0, [rip + fc_one]
.Lsub_wrap:
  movss [r12 + V_PH_SUB], xmm0
  xor eax, eax
  call dsp_wave_eval
  mulss xmm0, [rip + p_sub_gain]
  addss xmm0, [rsp + 28]
  movss [rsp + 28], xmm0
.Lno_sub:

  /* -------- noise + attack transient -------- */
  imul eax, [r12 + V_NOISE], 1664525
  add eax, 1013904223
  mov [r12 + V_NOISE], eax
  shr eax, 16
  cvtsi2ss xmm1, eax
  mulss xmm1, [rip + fc_rng_scale]
  subss xmm1, [rip + fc_one]
  movaps xmm2, xmm1
  mulss xmm1, [rip + p_noise_gain]
  movss xmm3, [rip + p_transient_gain]
  xorps xmm4, xmm4
  ucomiss xmm3, xmm4
  jbe .Lno_trans
  movss xmm4, [r12 + V_TENV]
  movaps xmm5, xmm4
  mulss xmm5, [rip + fc_tenv_coef]
  subss xmm4, xmm5
  movss [r12 + V_TENV], xmm4
  mulss xmm2, xmm4
  mulss xmm2, xmm3
  addss xmm1, xmm2
.Lno_trans:
  addss xmm1, [rsp + 28]
  movss [rsp + 28], xmm1
.Lno_noise:

  /* -------- filter -------- */
  movss xmm1, [r12 + V_G_LEFT]
  mulss xmm1, [rsp + 12]
  maxss xmm1, [rip + fc_0001]
  minss xmm1, [rip + fc_35]
  movss [rsp + 32], xmm1
  movss xmm1, [r12 + V_G_RIGHT]
  mulss xmm1, [rsp + 12]
  maxss xmm1, [rip + fc_0001]
  minss xmm1, [rip + fc_35]
  movss [rsp + 36], xmm1
  lea rdi, [r12 + V_F1_I1]
  mov esi, [rip + p_ftype]
  movss xmm0, [rsp + 28]
  movss xmm1, [rsp + 32]
  movss xmm2, [rip + p_res_k]
  call dsp_svf
  movss [rsp + 40], xmm0
  lea rdi, [r12 + V_F2_I1]
  mov esi, [rip + p_ftype]
  movss xmm0, [rip + fc_swidth]
  mulss xmm0, [rsp + 12]
  addss xmm0, [rsp + 36]
  movss xmm1, xmm0
  movss xmm0, [rsp + 28]
  movss xmm2, [rip + p_res_k]
  call dsp_svf
  movss [rsp + 44], xmm0
  movss xmm0, [rsp + 40]
  call dsp_drive
  mulss xmm0, [rsp + 16]
  movss xmm1, [r14 + rbx*4]
  addss xmm1, xmm0
  movss [r14 + rbx*4], xmm1
  movss xmm0, [rsp + 44]
  call dsp_drive
  mulss xmm0, [rsp + 16]
  movss xmm1, [r15 + rbx*4]
  addss xmm1, xmm0
  movss [r15 + rbx*4], xmm1
  inc ebx
  cmp ebx, r13d
  jb .Lv_loop
.Lv_done:
  add rsp, 72
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret

/* ================================================================== */
/* FX + output converter: rdi=out s16 ptr, esi=frames (<=256).          */
/* ================================================================== */
.equ F_INL, 0
.equ F_INR, 4
.equ F_WETL, 8
.equ F_WETR, 12
.equ F_MID, 16
.equ F_HP, 20
.equ F_SEND, 24
.equ F_DL, 28
.equ F_DR, 32
.equ F_TMP, 36
.equ F_SIZE, 64

dsp_render_fx:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, 80
  mov r12, rdi
  mov r13d, esi
  xor r14d, r14d
  lea r15, [rip + mix_buf]
.Lfx_loop:
  movss xmm0, [r15 + r14*4]
  movss [rsp + F_INL], xmm0
  movss xmm0, [r15 + r14*4 + 1024]
  movss [rsp + F_INR], xmm0

  /* -------- chorus -------- */
  movss xmm0, [rip + p_chorus_mix]
  xorps xmm1, xmm1
  ucomiss xmm0, xmm1
  jbe .Lfx_no_ch
  movss xmm0, [rip + chorus_lfo_ph]
  addss xmm0, [rip + fc_chorus_inc]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfx_ch1
  subss xmm0, [rip + fc_one]
.Lfx_ch1:
  movss [rip + chorus_lfo_ph], xmm0
  movaps xmm5, xmm0
  call dsp_sin_phase
  mulss xmm0, [rip + fc_192]
  addss xmm0, [rip + fc_576]
  movss [rsp + F_DL], xmm0
  movaps xmm0, xmm5
  addss xmm0, [rip + fc_025]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfx_ch2
  subss xmm0, [rip + fc_one]
.Lfx_ch2:
  call dsp_sin_phase
  mulss xmm0, [rip + fc_192]
  addss xmm0, [rip + fc_576]
  movss [rsp + F_DR], xmm0
  /* second, shorter ensemble tap (offset quarter cycle) */
  movaps xmm0, xmm5
  addss xmm0, [rip + fc_05]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfx_ch2b
  subss xmm0, [rip + fc_one]
.Lfx_ch2b:
  call dsp_sin_phase
  mulss xmm0, [rip + fc_ch_b_depth]
  addss xmm0, [rip + fc_ch_b_base]
  lea rdi, [rip + chorus_buf]
  mov esi, [rip + chorus_w]
  call dsp_chorus_read
  movss [rsp + 40], xmm0
  movaps xmm0, xmm5
  addss xmm0, [rip + fc_075]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfx_ch2c
  subss xmm0, [rip + fc_one]
.Lfx_ch2c:
  call dsp_sin_phase
  mulss xmm0, [rip + fc_ch_b_depth]
  addss xmm0, [rip + fc_ch_b_base]
  lea rdi, [rip + chorus_buf + 8192]
  mov esi, [rip + chorus_w]
  call dsp_chorus_read
  movss [rsp + 44], xmm0
  lea rdi, [rip + chorus_buf]
  mov esi, [rip + chorus_w]
  movss xmm0, [rsp + F_DL]
  call dsp_chorus_read
  movss [rsp + F_WETL], xmm0
  lea rdi, [rip + chorus_buf + 8192]
  mov esi, [rip + chorus_w]
  movss xmm0, [rsp + F_DR]
  call dsp_chorus_read
  movss [rsp + F_WETR], xmm0
  movss xmm0, [rsp + F_WETL]
  mulss xmm0, [rip + fc_11]
  movss xmm1, [rsp + 40]
  mulss xmm1, [rip + fc_055]
  addss xmm0, xmm1
  movss [rsp + F_WETL], xmm0
  movss xmm0, [rsp + F_WETR]
  mulss xmm0, [rip + fc_11]
  movss xmm1, [rsp + 44]
  mulss xmm1, [rip + fc_055]
  addss xmm0, xmm1
  movss [rsp + F_WETR], xmm0
  mov eax, [rip + chorus_w]
  lea rdi, [rip + chorus_buf]
  movss xmm1, [rsp + F_INL]
  movss [rdi + rax*4], xmm1
  movss xmm1, [rsp + F_INR]
  movss [rdi + rax*4 + 8192], xmm1
  inc eax
  and eax, 2047
  mov [rip + chorus_w], eax
  movss xmm3, [rip + p_chorus_mix]
  /* L: in + (wet - in)*m */
  movss xmm0, [rsp + F_WETL]
  movss xmm1, [rsp + F_INL]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, xmm3
  addss xmm1, xmm2
  movss [rsp + F_INL], xmm1
  movss xmm0, [rsp + F_WETR]
  movss xmm1, [rsp + F_INR]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, xmm3
  addss xmm1, xmm2
  movss [rsp + F_INR], xmm1
.Lfx_no_ch:

  /* -------- delay -------- */
  movss xmm0, [rip + p_delay_mix]
  xorps xmm1, xmm1
  ucomiss xmm0, xmm1
  jbe .Lfx_no_delay
  mov eax, [rip + delay_w]
  lea ecx, [eax - 12000]
  and ecx, 16383
  lea rdx, [rip + delay_buf]
  movss xmm6, [rdx + rcx*4]           /* dl */
  movss xmm7, [rdx + rcx*4 + 65536]   /* dr */
  /* lowpass feedback states */
  movss xmm0, [rip + delay_lp]
  movaps xmm1, xmm6
  subss xmm1, xmm0
  mulss xmm1, [rip + fc_062]
  addss xmm0, xmm1
  movss [rip + delay_lp], xmm0        /* dl_lp */
  movss xmm2, [rip + delay_lp + 4]
  movaps xmm3, xmm7
  subss xmm3, xmm2
  mulss xmm3, [rip + fc_062]
  addss xmm2, xmm3
  movss [rip + delay_lp + 4], xmm2    /* dr_lp */
  /* mono = 0.5*(L+R) */
  movss xmm4, [rsp + F_INL]
  addss xmm4, [rsp + F_INR]
  mulss xmm4, [rip + fc_05]
  /* newL = mono + dr_lp*0.46 */
  movaps xmm5, xmm2
  mulss xmm5, [rip + fc_046]
  addss xmm5, xmm4
  movss [rdx + rax*4], xmm5
  /* newR = dl_lp*0.88 */
  movaps xmm5, xmm0
  mulss xmm5, [rip + fc_088]
  movss [rdx + rax*4 + 65536], xmm5
  /* mix out */
  movss xmm3, [rip + p_delay_mix]
  mulss xmm6, xmm3
  addss xmm6, [rsp + F_INL]
  movss [rsp + F_INL], xmm6
  mulss xmm7, xmm3
  addss xmm7, [rsp + F_INR]
  movss [rsp + F_INR], xmm7
  inc eax
  and eax, 16383
  mov [rip + delay_w], eax
.Lfx_no_delay:

  /* -------- shimmer / reverb -------- */
  movss xmm0, [rip + p_reverb_mix]
  movss xmm1, [rip + p_shimmer_mix]
  movaps xmm2, xmm0
  maxss xmm2, xmm1
  xorps xmm3, xmm3
  ucomiss xmm2, xmm3
  jbe .Lfx_no_rev
  movss xmm4, [rsp + F_INL]
  addss xmm4, [rsp + F_INR]
  mulss xmm4, [rip + fc_05]
  movss [rsp + F_MID], xmm4
  movss xmm5, [rip + shimmer_lp]
  movaps xmm6, xmm4
  subss xmm6, xmm5
  mulss xmm6, [rip + fc_016]
  addss xmm5, xmm6
  movss [rip + shimmer_lp], xmm5
  movaps xmm6, xmm4
  subss xmm6, xmm5                    /* hp */
  movss [rsp + F_HP], xmm6
  /* air shelf on dry */
  movss xmm1, [rip + p_shimmer_mix]
  mulss xmm6, xmm1
  mulss xmm6, [rip + fc_25]
  movss xmm0, [rsp + F_INL]
  addss xmm0, xmm6
  movss [rsp + F_INL], xmm0
  movss xmm0, [rsp + F_INR]
  addss xmm0, xmm6
  movss [rsp + F_INR], xmm0
  /* reverb send = mid*0.25 + hp*shimmer*0.9 */
  mulss xmm4, [rip + fc_25]
  movss xmm6, [rsp + F_HP]
  mulss xmm6, [rip + p_shimmer_mix]
  mulss xmm6, [rip + fc_090]
  addss xmm4, xmm6
  /* pre-delay (~18.75 ms) for direct/reverb separation */
  mov eax, [rip + rev_pre_w]
  lea rcx, [rip + rev_pre]
  movss [rcx + rax*4], xmm4
  lea edx, [eax - 900]
  and edx, 1023
  movss xmm4, [rcx + rdx*4]
  inc eax
  and eax, 1023
  mov [rip + rev_pre_w], eax
  movss [rsp + F_SEND], xmm4
  /* input diffusion: two allpasses before the comb bank */
  lea rbx, [rip + rev_preaps]
  mov ecx, 2
.Lpreap_loop:
  mov rdx, [rbx]
  mov eax, [rbx + 8]
  mov r8d, [rbx + 12]
  movss xmm0, [rdx + r8*4]
  movss xmm4, [rsp + F_SEND]
  movaps xmm1, xmm0
  subss xmm1, xmm4
  mulss xmm0, [rip + fc_05]
  addss xmm0, xmm4
  movss [rdx + r8*4], xmm0
  movss [rsp + F_SEND], xmm1
  inc r8d
  cmp r8d, eax
  jb .Lpreap_nw
  xor r8d, r8d
.Lpreap_nw:
  mov [rbx + 12], r8d
  add rbx, 24
  dec ecx
  jnz .Lpreap_loop
  /* combs */
  lea rbx, [rip + rev_combs]
  mov ecx, 8
  xorps xmm6, xmm6
  xorps xmm7, xmm7
.Lcomb_loop:
  mov rdx, [rbx]
  mov eax, [rbx + 8]
  mov r8d, [rbx + 12]
  movss xmm0, [rdx + r8*4]
  movss xmm1, [rbx + 16]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + fc_035]
  addss xmm1, xmm2
  movss [rbx + 16], xmm1
  mulss xmm1, [rip + fc_080]
  addss xmm1, [rsp + F_SEND]
  movss [rdx + r8*4], xmm1
  cmp ecx, 4
  jle .Lcomb_r
  addss xmm6, xmm0
  jmp .Lcomb_next
.Lcomb_r:
  addss xmm7, xmm0
.Lcomb_next:
  inc r8d
  cmp r8d, eax
  jb .Lcomb_nw
  xor r8d, r8d
.Lcomb_nw:
  mov [rbx + 12], r8d
  add rbx, 24
  dec ecx
  jnz .Lcomb_loop
  mulss xmm6, [rip + fc_025]
  mulss xmm7, [rip + fc_025]
  movss [rsp + F_WETL], xmm6
  movss [rsp + F_WETR], xmm7
  /* allpasses */
  lea rbx, [rip + rev_aps]
  mov ecx, 4
.Lap_loop:
  cmp ecx, 2
  jg .Lap_l
  movss xmm4, [rsp + F_WETR]
  jmp .Lap_go
.Lap_l:
  movss xmm4, [rsp + F_WETL]
.Lap_go:
  mov rdx, [rbx]
  mov eax, [rbx + 8]
  mov r8d, [rbx + 12]
  movss xmm0, [rdx + r8*4]
  movaps xmm1, xmm0
  subss xmm1, xmm4
  mulss xmm0, [rip + fc_05]
  addss xmm0, xmm4
  movss [rdx + r8*4], xmm0
  inc r8d
  cmp r8d, eax
  jb .Lap_nw
  xor r8d, r8d
.Lap_nw:
  mov [rbx + 12], r8d
  cmp ecx, 2
  jg .Lap_stl
  movss [rsp + F_WETR], xmm1
  jmp .Lap_next
.Lap_stl:
  movss [rsp + F_WETL], xmm1
.Lap_next:
  add rbx, 24
  dec ecx
  jnz .Lap_loop
  /* gentle return lowpass keeps the tail smooth and avoids metallic fizz */
  movss xmm0, [rsp + F_WETL]
  movss xmm1, [rip + rev_lp]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + fc_035]
  addss xmm1, xmm2
  movss [rip + rev_lp], xmm1
  movss [rsp + F_WETL], xmm1
  movss xmm0, [rsp + F_WETR]
  movss xmm1, [rip + rev_lp + 4]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + fc_035]
  addss xmm1, xmm2
  movss [rip + rev_lp + 4], xmm1
  movss [rsp + F_WETR], xmm1
  movss xmm3, [rip + p_reverb_mix]
  mulss xmm3, [rip + fc_05]
  movss xmm0, [rsp + F_WETL]
  mulss xmm0, xmm3
  addss xmm0, [rsp + F_INL]
  movss [rsp + F_INL], xmm0
  movss xmm0, [rsp + F_WETR]
  mulss xmm0, xmm3
  addss xmm0, [rsp + F_INR]
  movss [rsp + F_INR], xmm0
.Lfx_no_rev:

  /* -------- DC block + soft limiter + int16 -------- */
  movss xmm0, [rsp + F_INL]
  movss xmm1, [rip + dc_lp]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + fc_0008]
  addss xmm1, xmm2
  movss [rip + dc_lp], xmm1
  subss xmm0, xmm1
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
  mulss xmm0, [rip + fc_32760]
  cvttss2si eax, xmm0
  mov word ptr [r12], ax

  movss xmm0, [rsp + F_INR]
  movss xmm1, [rip + dc_lp + 4]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + fc_0008]
  addss xmm1, xmm2
  movss [rip + dc_lp + 4], xmm1
  subss xmm0, xmm1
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
  mulss xmm0, [rip + fc_32760]
  cvttss2si eax, xmm0
  mov word ptr [r12 + 2], ax

  add r12, 4
  inc r14d
  cmp r14d, r13d
  jb .Lfx_loop
  add rsp, 80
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
  /* pass 3: oldest (max age) */
  mov r9, rcx
  mov r10d, 16
  mov eax, -1
.Lon_p3:
  mov edx, [r9 + V_AGE]
  cmp edx, eax
  jle .Lon_p3n
  mov eax, edx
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
  /* seed noise rng from global */
  mov eax, [rip + dsp_rng]
  imul eax, eax, 1664525
  add eax, 1013904223
  mov [rip + dsp_rng], eax
  or eax, 1
  mov [r12 + V_NOISE], eax
  /* phases: pseudo-random offsets for richness */
  mov eax, [rip + dsp_rng]
  shr eax, 8
  mov ecx, eax
  and ecx, 255
  cvtsi2ss xmm0, ecx
  mulss xmm0, [rip + fc_inv255]
  movss [r12 + V_PH2], xmm0
  mov ecx, eax
  shr ecx, 8
  and ecx, 255
  cvtsi2ss xmm0, ecx
  mulss xmm0, [rip + fc_inv255]
  movss [r12 + V_PH3], xmm0
  addss xmm0, [rip + fc_037]
  ucomiss xmm0, [rip + fc_one]
  jb .Lon_ph4
  subss xmm0, [rip + fc_one]
.Lon_ph4:
  movss [r12 + V_PH4], xmm0
  movss xmm0, [r12 + V_PH2]
  mulss xmm0, [rip + fc_05]
  movss [r12 + V_PH5], xmm0
  addss xmm0, [rip + fc_041]
  ucomiss xmm0, [rip + fc_one]
  jb .Lon_ph6
  subss xmm0, [rip + fc_one]
.Lon_ph6:
  movss [r12 + V_PH6], xmm0
  /* pitch: 440 * 2^((note-69)/12) */
  mov eax, r13d
  sub eax, 69
  cvtsi2ss xmm0, eax
  divss xmm0, [rip + fc_12d]
  call dsp_exp2
  mulss xmm0, [rip + fc_440]
  movss [r12 + V_FREQ], xmm0
  divss xmm0, [rip + fc_48000]
  movss [r12 + V_INC1], xmm0
  movss xmm1, xmm0
  mulss xmm1, [rip + p_osc2_ratio]
  movss [r12 + V_INC2], xmm1
  movaps xmm2, xmm0
  mulss xmm2, [rip + fc_05]
  movss [r12 + V_INC_SUB], xmm2
  movaps xmm2, xmm0
  mulss xmm2, [rip + p_stack_hi]
  movss [r12 + V_INC3], xmm2
  movaps xmm2, xmm0
  mulss xmm2, [rip + p_stack_lo]
  movss [r12 + V_INC4], xmm2
  movaps xmm2, xmm1
  mulss xmm2, [rip + p_stack_hi]
  movss [r12 + V_INC5], xmm2
  movaps xmm2, xmm1
  mulss xmm2, [rip + p_stack_lo]
  movss [r12 + V_INC6], xmm2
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
  lea rdi, [rip + chorus_buf]
  mov ecx, 2048
  rep stosq
  lea rdi, [rip + delay_buf]
  mov ecx, 16384
  rep stosq
  mov dword ptr [rip + chorus_w], 0
  mov dword ptr [rip + chorus_lfo_ph], 0
  mov dword ptr [rip + delay_w], 0
  mov dword ptr [rip + delay_lp], 0
  mov dword ptr [rip + delay_lp + 4], 0
  mov dword ptr [rip + shimmer_lp], 0
  mov dword ptr [rip + dc_lp], 0
  mov dword ptr [rip + dc_lp + 4], 0
  mov dword ptr [rip + rev_pre_w], 0
  mov dword ptr [rip + rev_lp], 0
  mov dword ptr [rip + rev_lp + 4], 0
  lea rdi, [rip + rev_pre]
  xor eax, eax
  mov ecx, 1024
  rep stosd
  mov dword ptr [rip + dsp_tail], 0
  /* reverb tables */
  lea rbx, [rip + rev_combs]
  mov r13d, 8
.Lini_rc:
  mov rdi, [rbx]
  mov ecx, [rbx + 8]
  xor eax, eax
  rep stosd
  mov dword ptr [rbx + 12], 0
  mov dword ptr [rbx + 16], 0
  add rbx, 24
  dec r13d
  jnz .Lini_rc
  lea rbx, [rip + rev_aps]
  mov r13d, 4
.Lini_ra:
  mov rdi, [rbx]
  mov ecx, [rbx + 8]
  xor eax, eax
  rep stosd
  mov dword ptr [rbx + 12], 0
  add rbx, 24
  dec r13d
  jnz .Lini_ra
  lea rbx, [rip + rev_preaps]
  mov r13d, 2
.Lini_rpa:
  mov rdi, [rbx]
  mov ecx, [rbx + 8]
  xor eax, eax
  rep stosd
  mov dword ptr [rbx + 12], 0
  add rbx, 24
  dec r13d
  jnz .Lini_rpa

  /* rng seed */
  movzx eax, WORD PTR [r12 + PR_NAME_ID]
  imul eax, eax, 2654435761
  add eax, 0x1234567
  or eax, 1
  mov [rip + dsp_rng], eax

  /* integer fields */
  movzx eax, BYTE PTR [r12 + PR_ENGINE]
  and eax, 7
  mov [rip + p_engine], eax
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

  /* normalized floats: xmm12=mix, xmm13=sub, xmm14=noise, xmm15=detune */
  movzx eax, BYTE PTR [r12 + PR_MIX]
  cvtsi2ss xmm12, eax
  mulss xmm12, [rip + fc_inv255]
  movzx eax, BYTE PTR [r12 + PR_SUB]
  cvtsi2ss xmm13, eax
  mulss xmm13, [rip + fc_inv255]
  movzx eax, BYTE PTR [r12 + PR_NOISE]
  cvtsi2ss xmm14, eax
  mulss xmm14, [rip + fc_inv255]
  movzx eax, BYTE PTR [r12 + PR_DETUNE]
  cvtsi2ss xmm15, eax
  mulss xmm15, [rip + fc_inv255]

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
  mov dword ptr [rip + p_ring_gain], 0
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
  movss [rip + p_ring_gain], xmm0
.Lini_edone:

  /* detune ratios */
  movaps xmm0, xmm15
  mulss xmm0, [rip + fc_0041667]
  call dsp_exp2
  movss [rip + p_osc2_ratio], xmm0
  /* FM engine: use inharmonic modulator ratios selected by wave2 */
  mov eax, [rip + p_engine]
  cmp eax, 2
  jne .Lini_ratio_ok
  mov eax, [rip + p_wave2]
  lea rcx, [rip + fm_ratios]
  movss xmm0, [rcx + rax*4]
  movss [rip + p_osc2_ratio], xmm0
.Lini_ratio_ok:
  movaps xmm0, xmm15
  mulss xmm0, [rip + fc_0020833]
  call dsp_exp2
  movss [rip + p_stack_hi], xmm0
  movaps xmm0, xmm15
  mulss xmm0, [rip + fc_neg0020833]
  call dsp_exp2
  movss [rip + p_stack_lo], xmm0

  /* cutoff */
  movzx eax, BYTE PTR [r12 + PR_CUTOFF]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_935]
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

  /* resonance k */
  movzx eax, BYTE PTR [r12 + PR_RESO]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_18]
  addss xmm1, [rip + fc_06]
  movss xmm0, [rip + fc_one]
  divss xmm0, xmm1
  movss [rip + p_res_k], xmm0

  /* drive */
  movzx eax, BYTE PTR [r12 + PR_DRIVE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_32]
  addss xmm0, [rip + fc_one]
  movss [rip + p_drive_gain], xmm0
  minss xmm0, [rip + fc_pos3]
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

  /* envelope times */
  movzx eax, BYTE PTR [r12 + PR_ATTACK]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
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
  /* release */
  movzx eax, BYTE PTR [r12 + PR_RELEASE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  movaps xmm1, xmm0
  mulss xmm1, xmm0
  mulss xmm1, [rip + fc_10]
  addss xmm1, [rip + fc_reltime]
  mulss xmm1, [rip + fc_48000]
  addss xmm1, [rip + fc_5]
  movss xmm0, [rip + fc_5]
  divss xmm0, xmm1
  movss [rip + p_rel_coeff], xmm0

  /* LFO */
  movzx eax, BYTE PTR [r12 + PR_LFO_RATE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_864]
  call dsp_exp2
  mulss xmm0, [rip + fc_005]
  divss xmm0, [rip + fc_48000]
  movss [rip + p_lfo_inc], xmm0
  movzx eax, BYTE PTR [r12 + PR_LFO_DEPTH]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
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

  /* FX mixes */
  movzx eax, BYTE PTR [r12 + PR_REVERB]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_080]
  movss [rip + p_reverb_mix], xmm0
  movzx eax, BYTE PTR [r12 + PR_DELAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_060]
  movss [rip + p_delay_mix], xmm0
  movzx eax, BYTE PTR [r12 + PR_CHORUS]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_075]
  mov eax, [rip + p_engine]
  cmp eax, 1
  jne .Lini_ch1
  addss xmm0, [rip + fc_020]
.Lini_ch1:
  cmp eax, 3
  jne .Lini_ch2
  addss xmm0, [rip + fc_012]
.Lini_ch2:
  minss xmm0, [rip + fc_085]
  movss [rip + p_chorus_mix], xmm0
  movzx eax, BYTE PTR [r12 + PR_SHIMMER]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_065]
  movss [rip + p_shimmer_mix], xmm0
  movss xmm0, [rip + fc_052]
  movss [rip + p_voice_gain], xmm0

  /* filter envelope depth (0..3 octaves) */
  movzx eax, BYTE PTR [r12 + PR_FENV_AMT]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_fenv_scale]
  movss [rip + p_fenv_amt], xmm0
  /* filter envelope decay: 12 ms .. 2.5 s */
  movzx eax, BYTE PTR [r12 + PR_FENV_DECAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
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

  add rsp, 72
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  xor eax, eax
  ret

.section .note.GNU-stack,"",@progbits
