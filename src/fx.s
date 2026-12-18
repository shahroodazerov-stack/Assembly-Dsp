/*
 * CELLULOID 86 — pure x86-64 stereo effects, master bus, telemetry & output.
 * SSE2 only, no libc, no external data.  See include/celluloid.inc.
 *
 * Signal flow (per 256-frame chunk, all stereo):
 *   voices -> mix_buf -> 3-tap stereo ensemble chorus
 *          -> per-cue modulated ping-pong delay (32k ring, up to ~620 ms)
 *          -> stereo reverb send (stereo air shelf + raised-cosine 42 ms
 *             stereo octave shimmer + dynamic pre-delay + 4 allpass diffusers
 *             + 8-line modulated Walsh-Hadamard FDN)
 *          -> low-end mono fold -> DC blocker -> gentle analog bus warmth
 *          -> soft-knee limiter -> soft clip -> live scope/meter telemetry
 *          -> TPDF dither -> S16LE
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ---------------- rodata constants ---------------- */
.section .rodata
.align 16
abs_mask:   .long 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
sign_mask:  .long 0x80000000, 0x80000000, 0x80000000, 0x80000000

c_zero:     .float 0.0
c_one:      .float 1.0
c_half:     .float 0.5
c_qtr:      .float 0.25
c_two:      .float 2.0
c_four:     .float 4.0
c_five:     .float 5.0
c_16:       .float 16.0
c_inv255:   .float 0.003921568627451
c_inv100:   .float 0.01
c_075:      .float 0.75
c_082:      .float 0.82
c_060:      .float 0.60
c_065:      .float 0.65
c_020:      .float 0.20
c_012:      .float 0.12
c_085:      .float 0.85
c_092:      .float 0.92
c_094:      .float 0.942
c_045:      .float 0.45
c_038:      .float 0.38
c_030:      .float 0.30
c_018:      .float 0.18
c_055:      .float 0.55
c_056:      .float 0.56
c_028:      .float 0.28
c_010:      .float 0.10
c_006:      .float 0.06
c_48_0:     .float 48.0
c_inv2048:  .float 0.00048828125
c_1_16:     .float 1.16

/* chorus */
c_ch_main_base:   .float 640.0
c_ch_main_depth:  .float 156.0
c_ch_sec_base_l:  .float 384.0
c_ch_sec_base_r:  .float 432.0
c_ch_sec_depth:   .float 86.0
c_ch_cross_base:  .float 560.0
c_ch_cross_depth: .float 124.0
c_ch_w_main:      .float 0.42
c_ch_w_sec:       .float 0.23
c_ch_w_cross:     .float 0.35
c_ch_wet:         .float 2.15
c_ch_inc_a:       .float 0.00000645833333   /* 0.31 Hz / 48000 */
c_ch_inc_b:       .float 0.00000979166667   /* 0.47 Hz / 48000 */

/* delay */
c_dly_min:    .float 8640.0                  /* 180 ms */
c_dly_max:    .float 29760.0                 /* 620 ms */
c_dly_depth:  .float 82.0
c_dly_inc:    .float 0.00000375              /* 0.18 Hz / 48000 */
c_dly_fb_min: .float 0.32
c_dly_fb_spn: .float 0.32
c_dly_lp_min: .float 0.18
c_dly_lp_spn: .float 0.36
c_dly_pan:    .float 0.78

/* per-texture base delay time in ms (0..15) */
.align 16
tex_delay_ms:
  .float 330.0, 420.0, 390.0, 360.0, 240.0, 380.0, 460.0, 315.0
  .float 370.0, 440.0, 355.0, 480.0, 215.0, 225.0, 520.0, 340.0

/* per-feel delay scale (0..15): tighter for Fury/Mirth/Suspense, grander for Awe/Reverie */
.align 16
cat_delay_scale:
  .float 1.18, 1.06, 1.14, 0.94, 1.08, 1.04, 0.98, 0.84
  .float 1.10, 1.12, 1.22, 0.76, 1.24, 0.78, 1.20, 1.02

/* per-feel reverb decay bias (0..15) */
.align 16
cat_rev_bias:
  .float  0.022,  0.006,  0.018, -0.014,  0.006,  0.010,  0.004, -0.022
  .float  0.010,  0.014,  0.024, -0.028,  0.028, -0.028,  0.026,  0.008

/* reverb */
c_pred_base:      .float 432.0               /* 9 ms */
c_pred_span:      .float 1488.0              /* +31 ms -> up to 40 ms */
c_pred_min:       .float 384.0
c_pred_max:       .float 3200.0
c_ap_g:           .float 0.62
c_fdn_mod:        .float 16.0
c_fdn_hp:         .float 0.0014
c_fdn_fb_base:    .float 0.815
c_fdn_fb_span:    .float 0.082
c_fdn_fb_min:     .float 0.76
c_inv_sqrt8:      .float 0.35355339059
c_rev_damp_base:  .float 0.22
c_rev_damp_span:  .float 0.34
c_send_dry:       .float 0.50
c_air_hp:         .float 0.17
c_air_shelf:      .float 0.16
c_air_send:       .float 0.28
c_shim_in_lp:     .float 0.42
c_shim_in_hp:     .float 0.032               /* ~240 Hz high-pass inside shimmer loop */
c_shim_send:      .float 0.52
c_shim_rev_gain:  .float 0.40
c_fdn_out:        .float 0.70
c_wet_main:       .float 0.66
c_wet_cross:      .float 0.34

/* master & telemetry */
c_bass_lp:    .float 0.0156
c_dc:         .float 0.0008
c_lim_thresh: .float 0.80
c_lim_rel:    .float 0.9998
c_lim_att:    .float 0.08
c_lim_dec:    .float 0.003
c_knee:       .float 0.82
c_ceil:       .float 0.965
c_knee_span:  .float 0.145
c_out_scale:  .float 32767.0
c_up:         .float 0.000000059604644775390625  /* 1 / 2^24 */
c_peak_rel:   .float 0.99945
c_rms_alpha:  .float 0.0022
c_bus_warmth: .float 0.42
c_neg3:       .float -3.0
c_pos3:       .float 3.0
c_27:         .float 27.0
c_9:          .float 9.0

.align 16
fdn_in_wl:   .float  0.36, -0.28,  0.22, -0.30,  0.26, -0.34,  0.20, -0.24
fdn_in_wr:   .float  0.24,  0.34, -0.20,  0.30, -0.26,  0.28, -0.36,  0.22
fdn_lfo_inc: .float 0.0000043750, 0.0000056250, 0.0000062500, 0.0000075000, 0.0000037500, 0.0000083333, 0.0000052083, 0.0000066667

/* ---------------- telemetry (read by ui.s) ---------------- */
.section .bss
.align 16
.globl fx_scope_l
fx_scope_l:   .zero 1024           /* 256 floats post-master L */
.globl fx_scope_r
fx_scope_r:   .zero 1024           /* 256 floats post-master R */
.globl fx_scope_pos
fx_scope_pos: .zero 4
.globl fx_peak_l
fx_peak_l:    .zero 4
.globl fx_peak_r
fx_peak_r:    .zero 4
.globl fx_rms_l
fx_rms_l:     .zero 4
.globl fx_rms_r
fx_rms_r:     .zero 4
fx_rms_acc_l: .zero 4
fx_rms_acc_r: .zero 4
fx_scope_div: .zero 4
fx_macro_offs:.zero 8              /* copied 8 signed bytes from dsp_set_macros */

/* ---------------- scalar state (cleared as one block in dsp_fx_init) --- */
.align 16
fx_scalars:
p_reverb_mix:  .zero 4
p_delay_mix:   .zero 4
p_chorus_mix:  .zero 4
p_shimmer_mix: .zero 4
p_rev_damp:    .zero 4
p_rev_fb:      .zero 4
p_fdn_gk:      .zero 4
p_delay_base:  .zero 4
p_delay_fb:    .zero 4
p_delay_lp:    .zero 4
p_pred_l:      .zero 4
p_pred_r:      .zero 4
p_bus_drive:   .zero 4
p_bus_norm:    .zero 4
chorus_w:      .zero 4
chorus_lfo_ph: .zero 4
chorus_lfo2_ph:.zero 4
delay_w:       .zero 4
delay_lfo_ph:  .zero 4
delay_lp_l:    .zero 4
delay_lp_r:    .zero 4
air_lp_l:      .zero 4
air_lp_r:      .zero 4
shim_in_lp:    .zero 4
shim_in_hp:    .zero 4
shim_w:        .zero 4
shim_phase:    .zero 4
rev_pre_w:     .zero 4
bass_lp_l:     .zero 4
bass_lp_r:     .zero 4
dc_lp_l:       .zero 4
dc_lp_r:       .zero 4
lim_env:       .zero 4
lim_gain:      .zero 4
dither_rng:    .zero 4
fx_scalars_end:

/* ---------------- circular buffers (cleared as one block) ------------- */
.align 16
fx_pool:
chorus_buf_l: .zero 8192           /* 2048 floats */
chorus_buf_r: .zero 8192
.align 16
delay_buf_l:  .zero 131072         /* 32768 floats (~682 ms) */
delay_buf_r:  .zero 131072
.align 16
rev_pre_l:    .zero 16384          /* 4096 floats (~85 ms) */
rev_pre_r:    .zero 16384
.align 16
ap_buf0:      .zero 113*4
ap_buf1:      .zero 251*4
ap_buf2:      .zero 173*4
ap_buf3:      .zero 307*4
.align 16
fdn_buf0:     .zero 1409*4
fdn_buf1:     .zero 1591*4
fdn_buf2:     .zero 1825*4
fdn_buf3:     .zero 2047*4
fdn_buf4:     .zero 2287*4
fdn_buf5:     .zero 2551*4
fdn_buf6:     .zero 2849*4
fdn_buf7:     .zero 3157*4
.align 16
shim_buf_l:   .zero 16384          /* 4096 floats (2048-sample grain) */
fx_pool_end:

/* ---------------- descriptor tables ---------------- */
.section .data
.align 8
.equ FD_PTR, 0
.equ FD_LEN, 8
.equ FD_IDX, 12
.equ FD_LP, 16
.equ FD_HP, 20
.equ FD_PH, 24
.equ FD_RING, 28
.equ FD_SIZE, 32
fdn_descs:
  .quad fdn_buf0 ; .long 1361, 0 ; .long 0, 0, 0 ; .long 1409
  .quad fdn_buf1 ; .long 1543, 0 ; .long 0, 0, 0 ; .long 1591
  .quad fdn_buf2 ; .long 1777, 0 ; .long 0, 0, 0 ; .long 1825
  .quad fdn_buf3 ; .long 1999, 0 ; .long 0, 0, 0 ; .long 2047
  .quad fdn_buf4 ; .long 2239, 0 ; .long 0, 0, 0 ; .long 2287
  .quad fdn_buf5 ; .long 2503, 0 ; .long 0, 0, 0 ; .long 2551
  .quad fdn_buf6 ; .long 2801, 0 ; .long 0, 0, 0 ; .long 2849
  .quad fdn_buf7 ; .long 3109, 0 ; .long 0, 0, 0 ; .long 3157

.equ AP_PTR, 0
.equ AP_LEN, 8
.equ AP_IDX, 12
.equ AP_SIZE, 16
ap_descs:
  .quad ap_buf0 ; .long 113, 0
  .quad ap_buf1 ; .long 251, 0
  .quad ap_buf2 ; .long 173, 0
  .quad ap_buf3 ; .long 307, 0

/* ---------------- text ---------------- */
.section .text

/* sin(2*pi*p), p in [0,1) -> xmm0.  Uses xmm0-xmm4. */
fx_sin_phase:
  addss xmm0, xmm0
  subss xmm0, [rip + c_one]
  movaps xmm1, xmm0
  andps xmm1, [rip + abs_mask]
  movss xmm2, [rip + c_one]
  subss xmm2, xmm1
  mulss xmm0, xmm2
  mulss xmm1, xmm2
  movaps xmm3, xmm1
  mulss xmm3, [rip + c_four]
  movss xmm4, [rip + c_five]
  subss xmm4, xmm3
  mulss xmm0, [rip + c_16]
  divss xmm0, xmm4
  xorps xmm0, [rip + sign_mask]
  ret

/* fractional ring read (power-of-two ring).
 * rdi=buf, esi=write idx, edx=mask, xmm0=delay -> xmm0.  Clobbers eax, ecx. */
fx_read_frac:
  cvtsi2ss xmm1, esi
  subss xmm1, xmm0
  cvttss2si eax, xmm1
  cvtsi2ss xmm2, eax
  movaps xmm3, xmm1
  subss xmm3, xmm2
  xorps xmm2, xmm2
  ucomiss xmm3, xmm2
  jae .Lrf_1
  dec eax
  addss xmm3, [rip + c_one]
.Lrf_1:
  and eax, edx
  movss xmm0, [rdi + rax*4]
  lea ecx, [rax + 1]
  and ecx, edx
  movss xmm1, [rdi + rcx*4]
  subss xmm1, xmm0
  mulss xmm1, xmm3
  addss xmm0, xmm1
  ret

/* fractional ring read with explicit ring length (non power-of-two).
 * rdi=buf, esi=ring, eax=floor index (>= -ring), xmm0=frac -> xmm0. */
fx_read_lin:
  test eax, eax
  jns .Lrl_0
  add eax, esi
.Lrl_0:
  movss xmm1, [rdi + rax*4]
  lea ecx, [rax + 1]
  cmp ecx, esi
  jb .Lrl_1
  xor ecx, ecx
.Lrl_1:
  movss xmm2, [rdi + rcx*4]
  subss xmm2, xmm1
  mulss xmm2, xmm0
  addss xmm1, xmm2
  movaps xmm0, xmm1
  ret

/* soft clip: linear below 0.82, sqrt-saturating to 0.965.
 * xmm0 in/out; clobbers xmm1, xmm2. */
fx_softclip:
  movaps xmm1, xmm0
  andps xmm1, [rip + abs_mask]
  ucomiss xmm1, [rip + c_knee]
  jbe .Lsc_ret
  subss xmm1, [rip + c_knee]
  divss xmm1, [rip + c_knee_span]
  movaps xmm2, xmm1
  mulss xmm2, xmm1
  addss xmm2, [rip + c_one]
  sqrtss xmm2, xmm2
  divss xmm1, xmm2
  mulss xmm1, [rip + c_knee_span]
  addss xmm1, [rip + c_knee]
  movaps xmm2, xmm0
  andps xmm2, [rip + sign_mask]
  orps xmm1, xmm2
  movaps xmm0, xmm1
.Lsc_ret:
  ret

/* helper: load signed byte macro offset k in [-1, 1] float -> xmm0 */
fx_macro_f:
  lea rax, [rip + fx_macro_offs]
  movsx eax, BYTE PTR [rax + rdi]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv100]
  ret

/* dsp_fx_set_macros(rdi=s8[8] ptr or NULL): copy macro offsets into fx state. */
.globl dsp_fx_set_macros
dsp_fx_set_macros:
  lea rax, [rip + fx_macro_offs]
  test rdi, rdi
  jz .Lfsm_zero
  mov rcx, QWORD PTR [rdi]
  mov QWORD PTR [rax], rcx
  xor eax, eax
  ret
.Lfsm_zero:
  mov QWORD PTR [rax], 0
  xor eax, eax
  ret

/* ================================================================== */
/* dsp_fx_update_live(rdi=preset ptr): map FX parameters without reset */
/* ================================================================== */
.globl dsp_fx_update_live
dsp_fx_update_live:
  push rbx
  push r12
  push r13
  mov r12, rdi
  test r12, r12
  jz .Lfxu_ret

  /* macro offsets into xmm10..xmm15 where needed */
  mov edi, 6                         /* Space */
  call fx_macro_f
  movaps xmm10, xmm0
  mov edi, 1                         /* Air */
  call fx_macro_f
  movaps xmm11, xmm0
  mov edi, 3                         /* Width */
  call fx_macro_f
  movaps xmm12, xmm0
  mov edi, 0                         /* Warmth */
  call fx_macro_f
  movaps xmm13, xmm0
  mov edi, 7                         /* Bloom */
  call fx_macro_f
  movaps xmm14, xmm0
  mov edi, 4                         /* Motion */
  call fx_macro_f
  movaps xmm15, xmm0

  /* reverb mix: preset + Space*0.30, clamped 0..0.92 */
  movzx eax, BYTE PTR [r12 + PR_REVERB]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_082]
  movaps xmm1, xmm10
  mulss xmm1, [rip + c_030]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_zero]
  minss xmm0, [rip + c_092]
  movss [rip + p_reverb_mix], xmm0

  /* dynamic pre-delay from PR_REVERB (9..40 ms L, *1.16 R) */
  movzx eax, BYTE PTR [r12 + PR_REVERB]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  movaps xmm1, xmm10
  mulss xmm1, [rip + c_030]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_zero]
  minss xmm0, [rip + c_one]
  mulss xmm0, [rip + c_pred_span]
  addss xmm0, [rip + c_pred_base]
  maxss xmm0, [rip + c_pred_min]
  minss xmm0, [rip + c_pred_max]
  movss [rip + p_pred_l], xmm0
  mulss xmm0, [rip + c_1_16]
  minss xmm0, [rip + c_pred_max]
  movss [rip + p_pred_r], xmm0

  /* delay mix: preset + Space*0.20 + Motion*0.12 */
  movzx eax, BYTE PTR [r12 + PR_DELAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_056]
  movaps xmm1, xmm10
  mulss xmm1, [rip + c_020]
  addss xmm0, xmm1
  movaps xmm1, xmm15
  mulss xmm1, [rip + c_012]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_zero]
  minss xmm0, [rip + c_065]
  movss [rip + p_delay_mix], xmm0

  /* per-cue delay time: tex_delay_ms[tex] * cat_delay_scale[cat] * 48 */
  movzx eax, BYTE PTR [r12 + PR_TEXTURE]
  and eax, 15
  lea rcx, [rip + tex_delay_ms]
  movss xmm0, [rcx + rax*4]
  movzx eax, BYTE PTR [r12 + PR_CAT]
  and eax, 15
  lea rcx, [rip + cat_delay_scale]
  mulss xmm0, [rcx + rax*4]
  mulss xmm0, [rip + c_48_0]
  maxss xmm0, [rip + c_dly_min]
  minss xmm0, [rip + c_dly_max]
  movss [rip + p_delay_base], xmm0

  /* delay feedback: 0.32..0.64 from PR_DELAY + Space*0.12 */
  movzx eax, BYTE PTR [r12 + PR_DELAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_dly_fb_spn]
  addss xmm0, [rip + c_dly_fb_min]
  movaps xmm1, xmm10
  mulss xmm1, [rip + c_012]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_020]
  minss xmm0, [rip + c_065]
  movss [rip + p_delay_fb], xmm0

  /* delay LP damping from PR_CUTOFF + Air*0.12 - Warmth*0.10 */
  movzx eax, BYTE PTR [r12 + PR_CUTOFF]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_dly_lp_spn]
  addss xmm0, [rip + c_dly_lp_min]
  movaps xmm1, xmm11
  mulss xmm1, [rip + c_012]
  addss xmm0, xmm1
  movaps xmm1, xmm13
  mulss xmm1, [rip + c_010]
  subss xmm0, xmm1
  maxss xmm0, [rip + c_012]
  minss xmm0, [rip + c_060]
  movss [rip + p_delay_lp], xmm0

  /* chorus mix: preset + engine bonus + Width*0.30 */
  movzx eax, BYTE PTR [r12 + PR_CHORUS]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_075]
  movzx eax, BYTE PTR [r12 + PR_ENGINE]
  and eax, 7
  cmp eax, 1
  jne .Lfxi_ch1
  addss xmm0, [rip + c_020]
.Lfxi_ch1:
  cmp eax, 3
  jne .Lfxi_ch2
  addss xmm0, [rip + c_012]
.Lfxi_ch2:
  movaps xmm1, xmm12
  mulss xmm1, [rip + c_030]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_zero]
  minss xmm0, [rip + c_085]
  movss [rip + p_chorus_mix], xmm0

  /* shimmer mix: preset + Air*0.38 */
  movzx eax, BYTE PTR [r12 + PR_SHIMMER]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_065]
  movaps xmm1, xmm11
  mulss xmm1, [rip + c_038]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_zero]
  minss xmm0, [rip + c_085]
  movss [rip + p_shimmer_mix], xmm0

  /* reverb damping from cutoff + Air*0.18 - Warmth*0.18 */
  movzx eax, BYTE PTR [r12 + PR_CUTOFF]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_rev_damp_span]
  addss xmm0, [rip + c_rev_damp_base]
  movaps xmm1, xmm11
  mulss xmm1, [rip + c_018]
  addss xmm0, xmm1
  movaps xmm1, xmm13
  mulss xmm1, [rip + c_018]
  subss xmm0, xmm1
  maxss xmm0, [rip + c_012]
  minss xmm0, [rip + c_065]
  movss [rip + p_rev_damp], xmm0

  /* reverb decay from release + feel bias + Space*0.06 + Bloom*0.06 */
  movzx eax, BYTE PTR [r12 + PR_RELEASE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_fdn_fb_span]
  addss xmm0, [rip + c_fdn_fb_base]
  movzx eax, BYTE PTR [r12 + PR_CAT]
  and eax, 15
  lea rcx, [rip + cat_rev_bias]
  addss xmm0, [rcx + rax*4]
  movaps xmm1, xmm10
  mulss xmm1, [rip + c_006]
  addss xmm0, xmm1
  movaps xmm1, xmm14
  mulss xmm1, [rip + c_006]
  addss xmm0, xmm1
  maxss xmm0, [rip + c_fdn_fb_min]
  minss xmm0, [rip + c_094]
  movss [rip + p_rev_fb], xmm0
  mulss xmm0, [rip + c_inv_sqrt8]
  movss [rip + p_fdn_gk], xmm0

  /* gentle analog bus warmth from live Grit macro (only active when Grit > 0) */
  mov edi, 2
  call fx_macro_f
  maxss xmm0, [rip + c_zero]
  mulss xmm0, [rip + c_bus_warmth]
  addss xmm0, [rip + c_one]
  movss [rip + p_bus_drive], xmm0
  minss xmm0, [rip + c_pos3]
  movaps xmm1, xmm0
  mulss xmm1, xmm1
  movaps xmm2, xmm1
  mulss xmm2, [rip + c_9]
  addss xmm2, [rip + c_27]
  addss xmm1, [rip + c_27]
  mulss xmm0, xmm1
  divss xmm0, xmm2
  movss xmm1, [rip + c_one]
  divss xmm1, xmm0
  movss [rip + p_bus_norm], xmm1

.Lfxu_ret:
  pop r13
  pop r12
  pop rbx
  xor eax, eax
  ret

/* ================================================================== */
/* dsp_fx_init(rdi=preset ptr): reset FX state & telemetry, map params */
/* ================================================================== */
.globl dsp_fx_init
dsp_fx_init:
  push rbx
  push r12
  push r13
  mov r12, rdi

  /* clear scalar state + all rings + telemetry */
  lea rdi, [rip + fx_scalars]
  xor eax, eax
  mov ecx, (fx_scalars_end - fx_scalars) / 4
  rep stosd
  lea rdi, [rip + fx_pool]
  mov ecx, (fx_pool_end - fx_pool) / 8
  rep stosq
  lea rdi, [rip + fx_scope_l]
  mov ecx, 256
  rep stosq
  lea rdi, [rip + fx_scope_r]
  mov ecx, 256
  rep stosq
  mov DWORD PTR [rip + fx_scope_pos], 0
  mov DWORD PTR [rip + fx_peak_l], 0
  mov DWORD PTR [rip + fx_peak_r], 0
  mov DWORD PTR [rip + fx_rms_l], 0
  mov DWORD PTR [rip + fx_rms_r], 0
  mov DWORD PTR [rip + fx_rms_acc_l], 0
  mov DWORD PTR [rip + fx_rms_acc_r], 0
  mov DWORD PTR [rip + fx_scope_div], 0

  movss xmm0, [rip + c_one]
  movss [rip + lim_gain], xmm0

  /* reset descriptors */
  lea rbx, [rip + fdn_descs]
  mov ecx, 8
.Lfxi_fd:
  mov dword ptr [rbx + FD_IDX], 0
  mov dword ptr [rbx + FD_LP], 0
  mov dword ptr [rbx + FD_HP], 0
  mov dword ptr [rbx + FD_PH], 0
  add rbx, FD_SIZE
  dec ecx
  jnz .Lfxi_fd
  lea rbx, [rip + ap_descs]
  mov ecx, 4
.Lfxi_ap:
  mov dword ptr [rbx + AP_IDX], 0
  add rbx, AP_SIZE
  dec ecx
  jnz .Lfxi_ap

  /* deterministic dither seed from preset name id */
  movzx eax, WORD PTR [r12 + PR_NAME_ID]
  imul eax, eax, 2654435761
  add eax, 0x9E3779B9
  or eax, 1
  mov [rip + dither_rng], eax

  mov rdi, r12
  call dsp_fx_update_live

  pop r13
  pop r12
  pop rbx
  xor eax, eax
  ret

/* ================================================================== */
/* dsp_render_fx(rdi=out s16 stereo, esi=frames<=256)                 */
/* ================================================================== */
.equ F_INL, 0
.equ F_INR, 4
.equ F_SL, 8
.equ F_SR, 12
.equ F_WL, 16
.equ F_WR, 20
.equ F_HPL, 24
.equ F_HPR, 28
.equ F_CA, 32
.equ F_CB, 36
.equ F_CC, 40
.equ F_T0, 44
.equ F_T1, 48
.equ F_T2, 52
.equ F_T3, 56
.equ F_T4, 60
.equ F_T5, 64
.equ F_TMP, 68
.equ F_SHL, 72
.equ F_SHR, 76
.equ F_FDN, 80     /* 8 floats: 80..108 */
.equ F_F, 112      /* 8 floats: 112..140 */
.equ F_MID, 144
.equ F_SIZE, 184

.globl dsp_render_fx
dsp_render_fx:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  sub rsp, F_SIZE
  mov r12, rdi
  mov r13d, esi
  test r13d, r13d
  jle .Lfx_ret
  xor r14d, r14d
  lea r15, [rip + mix_buf]
.Lfx_loop:
  movss xmm0, [r15 + r14*4]
  movss [rsp + F_INL], xmm0
  movss xmm0, [r15 + r14*4 + MIX_BUF_R_OFFSET]
  movss [rsp + F_INR], xmm0

  /* -------- 3-tap stereo ensemble chorus -------- */
  movss xmm0, [rip + p_chorus_mix]
  xorps xmm1, xmm1
  ucomiss xmm0, xmm1
  jbe .Lfx_no_ch

  movss xmm0, [rip + chorus_lfo_ph]
  addss xmm0, [rip + c_ch_inc_a]
  ucomiss xmm0, [rip + c_one]
  jb .Lch_a_ok
  subss xmm0, [rip + c_one]
.Lch_a_ok:
  movss [rip + chorus_lfo_ph], xmm0
  call fx_sin_phase
  movss [rsp + F_CA], xmm0
  movss xmm0, [rip + chorus_lfo_ph]
  addss xmm0, [rip + c_qtr]
  ucomiss xmm0, [rip + c_one]
  jb .Lch_a2_ok
  subss xmm0, [rip + c_one]
.Lch_a2_ok:
  call fx_sin_phase
  movss [rsp + F_CB], xmm0

  movss xmm0, [rip + chorus_lfo2_ph]
  addss xmm0, [rip + c_ch_inc_b]
  ucomiss xmm0, [rip + c_one]
  jb .Lch_b_ok
  subss xmm0, [rip + c_one]
.Lch_b_ok:
  movss [rip + chorus_lfo2_ph], xmm0
  call fx_sin_phase
  movss [rsp + F_CC], xmm0

  movss xmm0, [rsp + F_CA]
  mulss xmm0, [rip + c_ch_main_depth]
  addss xmm0, [rip + c_ch_main_base]
  lea rdi, [rip + chorus_buf_l]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T0], xmm0
  movss xmm0, [rsp + F_CB]
  mulss xmm0, [rip + c_ch_main_depth]
  addss xmm0, [rip + c_ch_main_base]
  lea rdi, [rip + chorus_buf_r]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T1], xmm0
  movss xmm0, [rsp + F_CC]
  mulss xmm0, [rip + c_ch_sec_depth]
  addss xmm0, [rip + c_ch_sec_base_l]
  lea rdi, [rip + chorus_buf_l]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T2], xmm0
  movss xmm0, [rsp + F_CC]
  mulss xmm0, [rip + c_ch_sec_depth]
  xorps xmm0, [rip + sign_mask]
  addss xmm0, [rip + c_ch_sec_base_r]
  lea rdi, [rip + chorus_buf_r]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T3], xmm0
  movss xmm0, [rsp + F_CA]
  mulss xmm0, [rip + c_ch_cross_depth]
  xorps xmm0, [rip + sign_mask]
  addss xmm0, [rip + c_ch_cross_base]
  lea rdi, [rip + chorus_buf_r]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T4], xmm0
  movss xmm0, [rsp + F_CB]
  mulss xmm0, [rip + c_ch_cross_depth]
  xorps xmm0, [rip + sign_mask]
  addss xmm0, [rip + c_ch_cross_base]
  lea rdi, [rip + chorus_buf_l]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T5], xmm0

  movss xmm0, [rsp + F_T0]
  mulss xmm0, [rip + c_ch_w_main]
  movss xmm1, [rsp + F_T2]
  mulss xmm1, [rip + c_ch_w_sec]
  addss xmm0, xmm1
  movss xmm1, [rsp + F_T4]
  mulss xmm1, [rip + c_ch_w_cross]
  addss xmm0, xmm1
  mulss xmm0, [rip + c_ch_wet]
  movss [rsp + F_WL], xmm0
  movss xmm0, [rsp + F_T1]
  mulss xmm0, [rip + c_ch_w_main]
  movss xmm1, [rsp + F_T3]
  mulss xmm1, [rip + c_ch_w_sec]
  addss xmm0, xmm1
  movss xmm1, [rsp + F_T5]
  mulss xmm1, [rip + c_ch_w_cross]
  addss xmm0, xmm1
  mulss xmm0, [rip + c_ch_wet]
  movss [rsp + F_WR], xmm0

  mov eax, [rip + chorus_w]
  lea rdx, [rip + chorus_buf_l]
  movss xmm1, [rsp + F_INL]
  movss [rdx + rax*4], xmm1
  lea rdx, [rip + chorus_buf_r]
  movss xmm1, [rsp + F_INR]
  movss [rdx + rax*4], xmm1
  inc eax
  and eax, 2047
  mov [rip + chorus_w], eax

  movss xmm3, [rip + p_chorus_mix]
  movss xmm0, [rsp + F_WL]
  movss xmm1, [rsp + F_INL]
  subss xmm0, xmm1
  mulss xmm0, xmm3
  addss xmm1, xmm0
  movss [rsp + F_INL], xmm1
  movss xmm0, [rsp + F_WR]
  movss xmm1, [rsp + F_INR]
  subss xmm0, xmm1
  mulss xmm0, xmm3
  addss xmm1, xmm0
  movss [rsp + F_INR], xmm1
.Lfx_no_ch:

  /* -------- per-cue modulated ping-pong delay (32k ring) -------- */
  movss xmm0, [rip + p_delay_mix]
  xorps xmm1, xmm1
  ucomiss xmm0, xmm1
  jbe .Lfx_no_delay
  movss xmm0, [rip + delay_lfo_ph]
  addss xmm0, [rip + c_dly_inc]
  ucomiss xmm0, [rip + c_one]
  jb .Ldly_lfo_ok
  subss xmm0, [rip + c_one]
.Ldly_lfo_ok:
  movss [rip + delay_lfo_ph], xmm0
  call fx_sin_phase
  mulss xmm0, [rip + c_dly_depth]
  addss xmm0, [rip + p_delay_base]
  movss [rsp + F_TMP], xmm0
  lea rdi, [rip + delay_buf_l]
  mov esi, [rip + delay_w]
  mov edx, 32767
  call fx_read_frac
  movss [rsp + F_T0], xmm0
  movss xmm0, [rsp + F_TMP]
  lea rdi, [rip + delay_buf_r]
  mov esi, [rip + delay_w]
  mov edx, 32767
  call fx_read_frac
  movss [rsp + F_T1], xmm0

  /* damped feedback taps (per-cue damping) */
  movss xmm3, [rip + p_delay_lp]
  movss xmm0, [rip + delay_lp_l]
  movss xmm1, [rsp + F_T0]
  subss xmm1, xmm0
  mulss xmm1, xmm3
  addss xmm0, xmm1
  movss [rip + delay_lp_l], xmm0
  movss xmm1, [rip + delay_lp_r]
  movss xmm2, [rsp + F_T1]
  subss xmm2, xmm1
  mulss xmm2, xmm3
  addss xmm1, xmm2
  movss [rip + delay_lp_r], xmm1

  /* gentle cross-feedback: L = 0.78*inL + 0.22*inR + fbR*g, R = 0.22*inL + 0.78*inR*0 + fbL*g */
  movss xmm3, [rip + p_delay_fb]
  mov eax, [rip + delay_w]
  lea rdx, [rip + delay_buf_l]
  movss xmm2, [rsp + F_INL]
  addss xmm2, [rsp + F_INR]
  mulss xmm2, [rip + c_half]
  mulss xmm1, xmm3
  addss xmm2, xmm1
  movss [rdx + rax*4], xmm2
  lea rdx, [rip + delay_buf_r]
  mulss xmm0, xmm3
  movss [rdx + rax*4], xmm0
  inc eax
  and eax, 32767
  mov [rip + delay_w], eax

  movss xmm3, [rip + p_delay_mix]
  movss xmm0, [rsp + F_T0]
  mulss xmm0, xmm3
  addss xmm0, [rsp + F_INL]
  movss [rsp + F_INL], xmm0
  movss xmm0, [rsp + F_T1]
  mulss xmm0, xmm3
  addss xmm0, [rsp + F_INR]
  movss [rsp + F_INR], xmm0
.Lfx_no_delay:

  /* -------- stereo air shelf / smooth stereo shimmer / reverb send -------- */
  movss xmm0, [rip + p_reverb_mix]
  movss xmm1, [rip + p_shimmer_mix]
  movaps xmm2, xmm0
  maxss xmm2, xmm1
  xorps xmm3, xmm3
  ucomiss xmm2, xmm3
  jbe .Lfx_no_rev

  /* true stereo air high-pass & dry air shelf */
  movss xmm4, [rsp + F_INL]
  movss xmm5, [rip + air_lp_l]
  movaps xmm6, xmm4
  subss xmm6, xmm5
  mulss xmm6, [rip + c_air_hp]
  addss xmm5, xmm6
  movss [rip + air_lp_l], xmm5
  subss xmm4, xmm5
  movss [rsp + F_HPL], xmm4

  movss xmm4, [rsp + F_INR]
  movss xmm5, [rip + air_lp_r]
  movaps xmm6, xmm4
  subss xmm6, xmm5
  mulss xmm6, [rip + c_air_hp]
  addss xmm5, xmm6
  movss [rip + air_lp_r], xmm5
  subss xmm4, xmm5
  movss [rsp + F_HPR], xmm4

  movss xmm1, [rip + p_shimmer_mix]
  mulss xmm1, [rip + c_air_shelf]
  movss xmm0, [rsp + F_HPL]
  mulss xmm0, xmm1
  addss xmm0, [rsp + F_INL]
  movss [rsp + F_INL], xmm0
  movss xmm0, [rsp + F_HPR]
  mulss xmm0, xmm1
  addss xmm0, [rsp + F_INR]
  movss [rsp + F_INR], xmm0

  /* mono mid for shimmer grain input */
  movss xmm4, [rsp + F_INL]
  addss xmm4, [rsp + F_INR]
  mulss xmm4, [rip + c_half]
  movss [rsp + F_MID], xmm4

  /* smooth 2048-sample raised-cosine stereo octave-up shimmer */
  xorps xmm6, xmm6
  xorps xmm7, xmm7
  movss [rsp + F_SHL], xmm6
  movss [rsp + F_SHR], xmm7
  movss xmm1, [rip + p_shimmer_mix]
  xorps xmm0, xmm0
  ucomiss xmm1, xmm0
  jbe .Lno_shim

  /* band-limit input (LP ~7.5 kHz, HP ~240 Hz) */
  movss xmm0, [rip + shim_in_lp]
  movss xmm2, [rsp + F_MID]
  subss xmm2, xmm0
  mulss xmm2, [rip + c_shim_in_lp]
  addss xmm0, xmm2
  movss [rip + shim_in_lp], xmm0
  movss xmm2, [rip + shim_in_hp]
  movaps xmm3, xmm0
  subss xmm3, xmm2
  mulss xmm3, [rip + c_shim_in_hp]
  addss xmm2, xmm3
  movss [rip + shim_in_hp], xmm2
  subss xmm0, xmm2

  mov eax, [rip + shim_w]
  lea rdx, [rip + shim_buf_l]
  movss [rdx + rax*4], xmm0
  mov ecx, [rip + shim_phase]
  lea rdi, [rip + shim_buf_l]

  /* tap A: (w - 2048 + phase) & 4095 */
  mov edx, eax
  sub edx, 2048
  add edx, ecx
  and edx, 4095
  movss xmm2, [rdi + rdx*4]
  /* tap B: (w - 2048 + ((phase+1024)&2047)) & 4095 */
  lea esi, [ecx + 1024]
  and esi, 2047
  mov edx, eax
  sub edx, 2048
  add edx, esi
  and edx, 4095
  movss xmm3, [rdi + rdx*4]
  movss [rsp + F_T0], xmm2
  movss [rsp + F_T1], xmm3

  /* raised-cosine weight wA = 0.5 + 0.5*sin(2*pi*(p - 0.25)) where p = phase/2048 */
  cvtsi2ss xmm0, ecx
  mulss xmm0, [rip + c_inv2048]
  subss xmm0, [rip + c_qtr]
  ucomiss xmm0, [rip + c_zero]
  jae .Lsh_p_ok
  addss xmm0, [rip + c_one]
.Lsh_p_ok:
  call fx_sin_phase
  mulss xmm0, [rip + c_half]
  addss xmm0, [rip + c_half]         /* wA in [0,1], zero-slope endpoints */
  movss xmm2, [rsp + F_T0]
  movss xmm3, [rsp + F_T1]
  movaps xmm1, xmm2
  subss xmm1, xmm3
  mulss xmm1, xmm0
  addss xmm1, xmm3                   /* L shimmer */
  movss xmm4, [rip + p_shimmer_mix]
  mulss xmm4, [rip + c_shim_send]
  mulss xmm1, xmm4
  movss [rsp + F_SHL], xmm1

  /* stereo right tap: quadrature phase offset (+512 samples) */
  lea esi, [ecx + 512]
  and esi, 2047
  mov edx, eax
  sub edx, 2048
  add edx, esi
  and edx, 4095
  movss xmm2, [rdi + rdx*4]
  lea esi, [ecx + 1536]
  and esi, 2047
  mov edx, eax
  sub edx, 2048
  add edx, esi
  and edx, 4095
  movss xmm3, [rdi + rdx*4]
  movss [rsp + F_T0], xmm2
  movss [rsp + F_T1], xmm3
  cvtsi2ss xmm0, ecx
  mulss xmm0, [rip + c_inv2048]
  call fx_sin_phase
  mulss xmm0, [rip + c_half]
  addss xmm0, [rip + c_half]
  movss xmm2, [rsp + F_T0]
  movss xmm3, [rsp + F_T1]
  movaps xmm1, xmm2
  subss xmm1, xmm3
  mulss xmm1, xmm0
  addss xmm1, xmm3
  movss xmm4, [rip + p_shimmer_mix]
  mulss xmm4, [rip + c_shim_send]
  mulss xmm1, xmm4
  movss [rsp + F_SHR], xmm1

  inc ecx
  and ecx, 2047
  mov [rip + shim_phase], ecx
  inc eax
  and eax, 4095
  mov [rip + shim_w], eax
.Lno_shim:

  /* stereo reverb send */
  movss xmm2, [rip + p_shimmer_mix]
  mulss xmm2, [rip + c_air_send]
  movss xmm0, [rsp + F_HPL]
  mulss xmm0, xmm2
  addss xmm0, [rsp + F_SHL]
  movss xmm1, [rsp + F_INL]
  mulss xmm1, [rip + c_send_dry]
  addss xmm1, xmm0
  movss [rsp + F_SL], xmm1

  movss xmm0, [rsp + F_HPR]
  mulss xmm0, xmm2
  addss xmm0, [rsp + F_SHR]
  movss xmm1, [rsp + F_INR]
  mulss xmm1, [rip + c_send_dry]
  addss xmm1, xmm0
  movss [rsp + F_SR], xmm1

  /* dynamic stereo pre-delay (9..40 ms) */
  mov eax, [rip + rev_pre_w]
  lea rdx, [rip + rev_pre_l]
  movss xmm0, [rsp + F_SL]
  movss [rdx + rax*4], xmm0
  lea rdx, [rip + rev_pre_r]
  movss xmm0, [rsp + F_SR]
  movss [rdx + rax*4], xmm0

  movss xmm0, [rip + p_pred_l]
  lea rdi, [rip + rev_pre_l]
  mov esi, eax
  mov edx, 4095
  call fx_read_frac
  movss [rsp + F_SL], xmm0

  movss xmm0, [rip + p_pred_r]
  lea rdi, [rip + rev_pre_r]
  mov esi, [rip + rev_pre_w]
  mov edx, 4095
  call fx_read_frac
  movss [rsp + F_SR], xmm0

  mov eax, [rip + rev_pre_w]
  inc eax
  and eax, 4095
  mov [rip + rev_pre_w], eax

  /* input diffusion: 2 allpasses per channel */
  lea rbx, [rip + ap_descs]
  xor ecx, ecx
.Lap_loop:
  cmp ecx, 2
  jb .Lap_ch_l
  movss xmm4, [rsp + F_SR]
  jmp .Lap_go
.Lap_ch_l:
  movss xmm4, [rsp + F_SL]
.Lap_go:
  mov rdx, [rbx + AP_PTR]
  mov eax, [rbx + AP_LEN]
  mov r8d, [rbx + AP_IDX]
  movss xmm0, [rdx + r8*4]
  movaps xmm1, xmm4
  mulss xmm1, [rip + c_ap_g]
  subss xmm0, xmm1
  movaps xmm2, xmm0
  mulss xmm2, [rip + c_ap_g]
  addss xmm2, xmm4
  movss [rdx + r8*4], xmm2
  cmp ecx, 2
  jb .Lap_st_l
  movss [rsp + F_SR], xmm0
  jmp .Lap_next
.Lap_st_l:
  movss [rsp + F_SL], xmm0
.Lap_next:
  inc r8d
  cmp r8d, eax
  jb .Lap_nowrap
  xor r8d, r8d
.Lap_nowrap:
  mov [rbx + AP_IDX], r8d
  add rbx, AP_SIZE
  inc ecx
  cmp ecx, 4
  jb .Lap_loop

  /* -------- 8-line modulated Walsh-Hadamard FDN -------- */
  lea rbx, [rip + fdn_descs]
  lea r9, [rip + fdn_lfo_inc]
  xor r10d, r10d
.Lfdn_read_loop:
  movss xmm0, [rbx + FD_PH]
  addss xmm0, [r9 + r10*4]
  ucomiss xmm0, [rip + c_one]
  jb .Lfdn_ph_ok
  subss xmm0, [rip + c_one]
.Lfdn_ph_ok:
  movss [rbx + FD_PH], xmm0
  movaps xmm1, xmm0
  subss xmm1, [rip + c_half]
  andps xmm1, [rip + abs_mask]
  mulss xmm1, [rip + c_two]
  movss xmm0, [rip + c_one]
  subss xmm0, xmm1
  mulss xmm0, [rip + c_fdn_mod]
  cvtsi2ss xmm1, DWORD PTR [rbx + FD_IDX]
  cvtsi2ss xmm2, DWORD PTR [rbx + FD_LEN]
  subss xmm1, xmm2
  subss xmm1, xmm0
  cvttss2si eax, xmm1
  cvtsi2ss xmm2, eax
  movaps xmm3, xmm1
  subss xmm3, xmm2
  xorps xmm2, xmm2
  ucomiss xmm3, xmm2
  jae .Lfdn_pos
  dec eax
  addss xmm3, [rip + c_one]
.Lfdn_pos:
  test eax, eax
  jns .Lfdn_idx_ok
  add eax, [rbx + FD_RING]
.Lfdn_idx_ok:
  mov rdi, [rbx + FD_PTR]
  mov esi, [rbx + FD_RING]
  movaps xmm0, xmm3
  call fx_read_lin
  movss [rsp + r10*4 + F_FDN], xmm0
  movss xmm1, [rbx + FD_LP]
  movaps xmm2, xmm0
  subss xmm2, xmm1
  mulss xmm2, [rip + p_rev_damp]
  addss xmm1, xmm2
  movss [rbx + FD_LP], xmm1
  movss xmm3, [rbx + FD_HP]
  movaps xmm2, xmm1
  subss xmm2, xmm3
  mulss xmm2, [rip + c_fdn_hp]
  addss xmm3, xmm2
  movss [rbx + FD_HP], xmm3
  subss xmm1, xmm3
  movss [rsp + r10*4 + F_F], xmm1
  add rbx, FD_SIZE
  inc r10d
  cmp r10d, 8
  jb .Lfdn_read_loop

  /* 8x8 Walsh-Hadamard feedback mix */
  movss xmm0, [rsp + F_F + 0]
  movss xmm1, [rsp + F_F + 4]
  movss xmm2, [rsp + F_F + 8]
  movss xmm3, [rsp + F_F + 12]
  movss xmm4, [rsp + F_F + 16]
  movss xmm5, [rsp + F_F + 20]
  movss xmm6, [rsp + F_F + 24]
  movss xmm7, [rsp + F_F + 28]
  movaps xmm8, xmm0 ; subss xmm8, xmm1 ; addss xmm0, xmm1 ; movaps xmm1, xmm8
  movaps xmm8, xmm2 ; subss xmm8, xmm3 ; addss xmm2, xmm3 ; movaps xmm3, xmm8
  movaps xmm8, xmm4 ; subss xmm8, xmm5 ; addss xmm4, xmm5 ; movaps xmm5, xmm8
  movaps xmm8, xmm6 ; subss xmm8, xmm7 ; addss xmm6, xmm7 ; movaps xmm7, xmm8
  movaps xmm8, xmm0 ; subss xmm8, xmm2 ; addss xmm0, xmm2 ; movaps xmm2, xmm8
  movaps xmm8, xmm1 ; subss xmm8, xmm3 ; addss xmm1, xmm3 ; movaps xmm3, xmm8
  movaps xmm8, xmm4 ; subss xmm8, xmm6 ; addss xmm4, xmm6 ; movaps xmm6, xmm8
  movaps xmm8, xmm5 ; subss xmm8, xmm7 ; addss xmm5, xmm7 ; movaps xmm7, xmm8
  movaps xmm8, xmm0 ; subss xmm8, xmm4 ; addss xmm0, xmm4 ; movaps xmm4, xmm8
  movaps xmm8, xmm1 ; subss xmm8, xmm5 ; addss xmm1, xmm5 ; movaps xmm5, xmm8
  movaps xmm8, xmm2 ; subss xmm8, xmm6 ; addss xmm2, xmm6 ; movaps xmm6, xmm8
  movaps xmm8, xmm3 ; subss xmm8, xmm7 ; addss xmm3, xmm7 ; movaps xmm7, xmm8
  movss xmm9, [rip + p_fdn_gk]
  mulss xmm0, xmm9 ; mulss xmm1, xmm9 ; mulss xmm2, xmm9 ; mulss xmm3, xmm9
  mulss xmm4, xmm9 ; mulss xmm5, xmm9 ; mulss xmm6, xmm9 ; mulss xmm7, xmm9
  movss [rsp + F_F + 0], xmm0 ; movss [rsp + F_F + 4], xmm1
  movss [rsp + F_F + 8], xmm2 ; movss [rsp + F_F + 12], xmm3
  movss [rsp + F_F + 16], xmm4 ; movss [rsp + F_F + 20], xmm5
  movss [rsp + F_F + 24], xmm6 ; movss [rsp + F_F + 28], xmm7

  lea rbx, [rip + fdn_descs]
  lea r9, [rip + fdn_in_wl]
  lea r11, [rip + fdn_in_wr]
  xor r10d, r10d
.Lfdn_write_loop:
  movss xmm0, [rsp + r10*4 + F_F]
  movss xmm1, [rsp + F_SL]
  mulss xmm1, [r9 + r10*4]
  movss xmm2, [rsp + F_SR]
  mulss xmm2, [r11 + r10*4]
  addss xmm0, xmm1
  addss xmm0, xmm2
  mov rdi, [rbx + FD_PTR]
  mov eax, [rbx + FD_IDX]
  movss [rdi + rax*4], xmm0
  inc eax
  cmp eax, [rbx + FD_RING]
  jb .Lfdn_w_ok
  xor eax, eax
.Lfdn_w_ok:
  mov [rbx + FD_IDX], eax
  add rbx, FD_SIZE
  inc r10d
  cmp r10d, 8
  jb .Lfdn_write_loop

  xorps xmm4, xmm4
  xorps xmm5, xmm5
  xor r10d, r10d
.Lfdn_out:
  movss xmm0, [rsp + r10*4 + F_FDN]
  movaps xmm1, xmm0
  test r10d, 1
  jz .Lfdn_out_l
  xorps xmm1, [rip + sign_mask]
.Lfdn_out_l:
  addss xmm4, xmm1
  movaps xmm1, xmm0
  test r10d, 2
  jz .Lfdn_out_r
  xorps xmm1, [rip + sign_mask]
.Lfdn_out_r:
  addss xmm5, xmm1
  inc r10d
  cmp r10d, 8
  jb .Lfdn_out
  /* gentle cross-blend for lush, mono-compatible hall width */
  movaps xmm2, xmm4
  mulss xmm2, [rip + c_wet_main]
  movaps xmm3, xmm5
  mulss xmm3, [rip + c_wet_cross]
  addss xmm2, xmm3
  movaps xmm3, xmm5
  mulss xmm3, [rip + c_wet_main]
  movaps xmm0, xmm4
  mulss xmm0, [rip + c_wet_cross]
  addss xmm3, xmm0
  mulss xmm2, [rip + c_fdn_out]
  mulss xmm3, [rip + c_fdn_out]
  movss xmm1, [rip + p_shimmer_mix]
  mulss xmm1, [rip + c_shim_rev_gain]
  addss xmm1, [rip + p_reverb_mix]
  mulss xmm2, xmm1
  mulss xmm3, xmm1
  addss xmm2, [rsp + F_INL]
  movss [rsp + F_INL], xmm2
  addss xmm3, [rsp + F_INR]
  movss [rsp + F_INR], xmm3
.Lfx_no_rev:

  /* -------- master: mono bass, DC block, bus warmth, limiter, clip, telemetry -------- */
  movss xmm0, [rip + bass_lp_l]
  movss xmm1, [rsp + F_INL]
  subss xmm1, xmm0
  mulss xmm1, [rip + c_bass_lp]
  addss xmm0, xmm1
  movss [rip + bass_lp_l], xmm0
  movss xmm2, [rip + bass_lp_r]
  movss xmm3, [rsp + F_INR]
  subss xmm3, xmm2
  mulss xmm3, [rip + c_bass_lp]
  addss xmm2, xmm3
  movss [rip + bass_lp_r], xmm2
  subss xmm2, xmm0
  mulss xmm2, [rip + c_half]
  movss xmm0, [rsp + F_INL]
  addss xmm0, xmm2
  movss [rsp + F_INL], xmm0
  movss xmm1, [rsp + F_INR]
  subss xmm1, xmm2
  movss [rsp + F_INR], xmm1

  movss xmm0, [rip + dc_lp_l]
  movss xmm1, [rsp + F_INL]
  movaps xmm2, xmm1
  subss xmm2, xmm0
  mulss xmm2, [rip + c_dc]
  addss xmm0, xmm2
  movss [rip + dc_lp_l], xmm0
  subss xmm1, xmm0
  movss [rsp + F_INL], xmm1
  movss xmm0, [rip + dc_lp_r]
  movss xmm1, [rsp + F_INR]
  movaps xmm2, xmm1
  subss xmm2, xmm0
  mulss xmm2, [rip + c_dc]
  addss xmm0, xmm2
  movss [rip + dc_lp_r], xmm0
  subss xmm1, xmm0
  movss [rsp + F_INR], xmm1

  /* optional analog bus warmth from live Grit macro */
  movss xmm3, [rip + p_bus_drive]
  ucomiss xmm3, [rip + c_one]
  jbe .Lno_bus_drv
  movss xmm0, [rsp + F_INL]
  mulss xmm0, xmm3
  maxss xmm0, [rip + c_neg3]
  minss xmm0, [rip + c_pos3]
  movaps xmm1, xmm0 ; mulss xmm1, xmm1
  movaps xmm2, xmm1 ; mulss xmm2, [rip + c_9] ; addss xmm2, [rip + c_27]
  addss xmm1, [rip + c_27] ; mulss xmm0, xmm1 ; divss xmm0, xmm2
  mulss xmm0, [rip + p_bus_norm]
  movss [rsp + F_INL], xmm0
  movss xmm0, [rsp + F_INR]
  mulss xmm0, xmm3
  maxss xmm0, [rip + c_neg3]
  minss xmm0, [rip + c_pos3]
  movaps xmm1, xmm0 ; mulss xmm1, xmm1
  movaps xmm2, xmm1 ; mulss xmm2, [rip + c_9] ; addss xmm2, [rip + c_27]
  addss xmm1, [rip + c_27] ; mulss xmm0, xmm1 ; divss xmm0, xmm2
  mulss xmm0, [rip + p_bus_norm]
  movss [rsp + F_INR], xmm0
.Lno_bus_drv:

  /* peak envelope follower (instant attack, slow release) */
  movss xmm0, [rsp + F_INL]
  andps xmm0, [rip + abs_mask]
  movss xmm1, [rsp + F_INR]
  andps xmm1, [rip + abs_mask]
  maxss xmm0, xmm1
  movss xmm1, [rip + lim_env]
  ucomiss xmm1, xmm0
  jae .Llim_decay
  movaps xmm1, xmm0
  jmp .Llim_env_done
.Llim_decay:
  mulss xmm1, [rip + c_lim_rel]
.Llim_env_done:
  movss [rip + lim_env], xmm1
  movss xmm2, [rip + c_one]
  movss xmm3, [rip + c_lim_thresh]
  ucomiss xmm1, xmm3
  jbe .Llim_target_done
  divss xmm3, xmm1
  movaps xmm2, xmm3
.Llim_target_done:
  movss xmm1, [rip + lim_gain]
  movaps xmm0, xmm2
  subss xmm0, xmm1
  ucomiss xmm2, xmm1
  jb .Llim_attack
  mulss xmm0, [rip + c_lim_dec]
  jmp .Llim_gain_ok
.Llim_attack:
  mulss xmm0, [rip + c_lim_att]
.Llim_gain_ok:
  addss xmm1, xmm0
  movss [rip + lim_gain], xmm1

  /* left channel: gain -> soft clip -> telemetry -> dither -> S16 */
  movss xmm0, [rsp + F_INL]
  mulss xmm0, xmm1
  call fx_softclip
  movss [rsp + F_WL], xmm0

  /* right channel */
  movss xmm1, [rip + lim_gain]
  movss xmm0, [rsp + F_INR]
  mulss xmm0, xmm1
  call fx_softclip
  movss [rsp + F_WR], xmm0

  /* live telemetry: peak + RMS EMA + downsampled 12 kHz scope ring */
  movss xmm0, [rsp + F_WL]
  movaps xmm2, xmm0
  mulss xmm2, xmm2
  movss xmm3, [rip + fx_rms_acc_l]
  subss xmm2, xmm3
  mulss xmm2, [rip + c_rms_alpha]
  addss xmm3, xmm2
  movss [rip + fx_rms_acc_l], xmm3
  andps xmm0, [rip + abs_mask]
  movss xmm1, [rip + fx_peak_l]
  mulss xmm1, [rip + c_peak_rel]
  maxss xmm0, xmm1
  movss [rip + fx_peak_l], xmm0

  movss xmm0, [rsp + F_WR]
  movaps xmm2, xmm0
  mulss xmm2, xmm2
  movss xmm3, [rip + fx_rms_acc_r]
  subss xmm2, xmm3
  mulss xmm2, [rip + c_rms_alpha]
  addss xmm3, xmm2
  movss [rip + fx_rms_acc_r], xmm3
  andps xmm0, [rip + abs_mask]
  movss xmm1, [rip + fx_peak_r]
  mulss xmm1, [rip + c_peak_rel]
  maxss xmm0, xmm1
  movss [rip + fx_peak_r], xmm0

  mov eax, [rip + fx_scope_div]
  inc eax
  mov [rip + fx_scope_div], eax
  test eax, 3
  jnz .Lno_scope_wr
  mov ecx, [rip + fx_scope_pos]
  lea rdx, [rip + fx_scope_l]
  movss xmm0, [rsp + F_WL]
  movss [rdx + rcx*4], xmm0
  lea rdx, [rip + fx_scope_r]
  movss xmm0, [rsp + F_WR]
  movss [rdx + rcx*4], xmm0
  inc ecx
  and ecx, 255
  mov [rip + fx_scope_pos], ecx
.Lno_scope_wr:

  /* left output: scale -> TPDF dither -> clamp */
  movss xmm0, [rsp + F_WL]
  mulss xmm0, [rip + c_out_scale]
  mov edx, [rip + dither_rng]
  imul edx, edx, 1664525
  add edx, 1013904223
  mov eax, edx
  shr eax, 8
  cvtsi2ss xmm1, eax
  imul edx, edx, 1664525
  add edx, 1013904223
  mov eax, edx
  shr eax, 8
  cvtsi2ss xmm2, eax
  addss xmm1, xmm2
  mulss xmm1, [rip + c_up]
  subss xmm1, [rip + c_one]
  addss xmm0, xmm1
  cvtss2si eax, xmm0
  mov ecx, 32700
  cmp eax, ecx
  jle .Lfx_cl_l1
  mov eax, ecx
.Lfx_cl_l1:
  neg ecx
  cmp eax, ecx
  jge .Lfx_cl_l2
  mov eax, ecx
.Lfx_cl_l2:
  mov word ptr [r12], ax

  /* right output */
  movss xmm0, [rsp + F_WR]
  mulss xmm0, [rip + c_out_scale]
  imul edx, edx, 1664525
  add edx, 1013904223
  mov eax, edx
  shr eax, 8
  cvtsi2ss xmm1, eax
  imul edx, edx, 1664525
  add edx, 1013904223
  mov eax, edx
  shr eax, 8
  cvtsi2ss xmm2, eax
  addss xmm1, xmm2
  mulss xmm1, [rip + c_up]
  subss xmm1, [rip + c_one]
  addss xmm0, xmm1
  cvtss2si eax, xmm0
  mov ecx, 32700
  cmp eax, ecx
  jle .Lfx_cl_r1
  mov eax, ecx
.Lfx_cl_r1:
  neg ecx
  cmp eax, ecx
  jge .Lfx_cl_r2
  mov eax, ecx
.Lfx_cl_r2:
  mov word ptr [r12 + 2], ax
  mov [rip + dither_rng], edx

  add r12, 4
  inc r14d
  cmp r14d, r13d
  jb .Lfx_loop

  /* update RMS readout once per block */
  movss xmm0, [rip + fx_rms_acc_l]
  maxss xmm0, [rip + c_zero]
  sqrtss xmm0, xmm0
  movss [rip + fx_rms_l], xmm0
  movss xmm0, [rip + fx_rms_acc_r]
  maxss xmm0, [rip + c_zero]
  sqrtss xmm0, xmm0
  movss [rip + fx_rms_r], xmm0

.Lfx_ret:
  add rsp, F_SIZE
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret

.section .note.GNU-stack,"",@progbits
