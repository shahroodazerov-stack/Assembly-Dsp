/*
 * CELLULOID 86 — pure x86-64 stereo effects, master bus and output converter.
 * SSE2 only, no libc, no external data.  See include/celluloid.inc.
 *
 * Signal flow (per 256-frame chunk, all stereo):
 *   voices -> mix_buf -> 3-tap ensemble chorus -> modulated ping-pong delay
 *          -> stereo reverb send (air shelf + octave shimmer + pre-delay
 *             + allpass diffusion + 8-line modulated Hadamard FDN)
 *          -> low-end mono fold -> DC blocker -> soft-knee limiter
 *          -> soft clip -> TPDF dither -> S16LE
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
c_neg_qtr:  .float -0.25
c_half:     .float 0.5
c_qtr:      .float 0.25
c_two:      .float 2.0
c_four:     .float 4.0
c_five:     .float 5.0
c_16:       .float 16.0
c_inv255:   .float 0.003921568627451
c_075:      .float 0.75
c_080_mix:  .float 0.82
c_060:      .float 0.60
c_065:      .float 0.65
c_020:      .float 0.20
c_012:      .float 0.12
c_085:      .float 0.85
c_inv1024:  .float 0.0009765625
c_2_over_1024: .float 0.001953125

/* chorus */
c_ch_main_base:   .float 640.0
c_ch_main_depth:  .float 150.0
c_ch_sec_base_l:  .float 384.0
c_ch_sec_base_r:  .float 430.0
c_ch_sec_depth:   .float 84.0
c_ch_cross_base:  .float 560.0
c_ch_cross_depth: .float 120.0
c_ch_w_main:      .float 0.42
c_ch_w_sec:       .float 0.23
c_ch_w_cross:     .float 0.35
c_ch_wet:         .float 2.15
c_ch_inc_a:       .float 0.00000645833333   /* 0.31 Hz / 48000 */
c_ch_inc_b:       .float 0.00000979166667   /* 0.47 Hz / 48000 */

/* delay */
c_dly_base:  .float 12000.0
c_dly_depth: .float 90.0
c_dly_inc:   .float 0.00000395833333        /* 0.19 Hz / 48000 */
c_dly_lp:    .float 0.35
c_dly_fb:    .float 0.68

/* reverb */
c_rev_pred_l:   .float 840.0
c_rev_pred_r:   .float 966.0
c_ap_g:         .float 0.60
c_fdn_mod:      .float 14.0
c_fdn_hp:       .float 0.0012
c_fdn_fb_base:  .float 0.862
c_fdn_fb_span:  .float 0.034
c_inv_sqrt8:    .float 0.35355339059
c_rev_damp_base: .float 0.30
c_rev_damp_span: .float 0.26
c_send_dry:     .float 0.50
c_air_hp:       .float 0.16
c_air_shelf:    .float 0.16
c_air_send:     .float 0.30
c_shim_in_lp:   .float 0.38
c_shim_send:    .float 0.70
c_shim_rev_gain: .float 0.45
c_fdn_out:      .float 0.80

/* master */
c_bass_lp:   .float 0.0156
c_dc:        .float 0.0008
c_lim_thresh: .float 0.80
c_lim_rel:   .float 0.9998
c_lim_att:   .float 0.08
c_lim_dec:   .float 0.003
c_knee:      .float 0.82
c_ceil:      .float 0.965
c_knee_span: .float 0.145
c_out_scale: .float 32767.0
c_up:        .float 0.000000059604644775390625  /* 1 / 2^24 */

.align 16
fdn_in_wl:  .float  0.36, -0.28,  0.22, -0.30,  0.26, -0.34,  0.20, -0.24
fdn_in_wr:  .float  0.24,  0.34, -0.20,  0.30, -0.26,  0.28, -0.36,  0.22
fdn_lfo_inc: .float 0.0000047917, 0.0000060417, 0.0000064583, 0.0000077083, 0.0000039583, 0.0000085417, 0.0000056250, 0.0000068750

/* ---------------- scalar state (cleared as one block in dsp_fx_init) --- */
.section .bss
.align 16
fx_scalars:
p_reverb_mix: .zero 4
p_delay_mix:  .zero 4
p_chorus_mix: .zero 4
p_shimmer_mix:.zero 4
p_rev_damp:   .zero 4
p_rev_fb:     .zero 4
p_fdn_gk:     .zero 4
chorus_w:     .zero 4
chorus_lfo_ph:.zero 4
chorus_lfo2_ph:.zero 4
delay_w:      .zero 4
delay_lfo_ph: .zero 4
delay_lp_l:   .zero 4
delay_lp_r:   .zero 4
shimmer_lp:   .zero 4
shim_in_lp:   .zero 4
shim_w:       .zero 4
shim_phase:   .zero 4
rev_pre_w:    .zero 4
bass_lp_l:    .zero 4
bass_lp_r:    .zero 4
dc_lp_l:      .zero 4
dc_lp_r:      .zero 4
lim_env:      .zero 4
lim_gain:     .zero 4
dither_rng:   .zero 4
fx_scalars_end:

/* ---------------- circular buffers (cleared as one block) ------------- */
.align 16
fx_pool:
chorus_buf_l: .zero 8192
chorus_buf_r: .zero 8192
.align 16
delay_buf_l:  .zero 65536
delay_buf_r:  .zero 65536
.align 16
rev_pre_l:    .zero 4096
rev_pre_r:    .zero 4096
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
shim_buf_l:   .zero 8192
fx_pool_end:

/* ---------------- descriptor tables ---------------- */
.section .data
.align 8
/* FDN line: ptr(8), len(4), idx(4), lp(4), hp(4), phase(4), ring(4) */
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

/* allpass: ptr(8), len(4), idx(4) */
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
 * rdi=buf, esi=ring, eax=floor index (>= -ring), xmm0=frac -> xmm0.
 * Clobbers eax, ecx, xmm1, xmm2. */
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

/* ================================================================== */
/* dsp_fx_init(rdi=preset ptr): reset FX state, derive FX parameters.  */
/* ================================================================== */
.globl dsp_fx_init
dsp_fx_init:
  push rbx
  push r13
  mov r8, rdi

  /* clear scalar state + all rings */
  lea rdi, [rip + fx_scalars]
  xor eax, eax
  mov ecx, (fx_scalars_end - fx_scalars) / 4
  rep stosd
  lea rdi, [rip + fx_pool]
  mov ecx, (fx_pool_end - fx_pool) / 8
  rep stosq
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
  movzx eax, WORD PTR [r8 + PR_NAME_ID]
  imul eax, eax, 2654435761
  add eax, 0x9E3779B9
  or eax, 1
  mov [rip + dither_rng], eax

  /* FX mixes */
  movzx eax, BYTE PTR [r8 + PR_REVERB]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_080_mix]
  movss [rip + p_reverb_mix], xmm0
  movzx eax, BYTE PTR [r8 + PR_DELAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_060]
  movss [rip + p_delay_mix], xmm0
  movzx eax, BYTE PTR [r8 + PR_CHORUS]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_075]
  movzx eax, BYTE PTR [r8 + PR_ENGINE]
  and eax, 7
  cmp eax, 1
  jne .Lfxi_ch1
  addss xmm0, [rip + c_020]
.Lfxi_ch1:
  cmp eax, 3
  jne .Lfxi_ch2
  addss xmm0, [rip + c_012]
.Lfxi_ch2:
  minss xmm0, [rip + c_085]
  movss [rip + p_chorus_mix], xmm0
  movzx eax, BYTE PTR [r8 + PR_SHIMMER]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_065]
  movss [rip + p_shimmer_mix], xmm0

  /* reverb damping from preset brightness (cutoff) */
  movzx eax, BYTE PTR [r8 + PR_CUTOFF]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_rev_damp_span]
  addss xmm0, [rip + c_rev_damp_base]
  movss [rip + p_rev_damp], xmm0
  /* reverb decay from preset release */
  movzx eax, BYTE PTR [r8 + PR_RELEASE]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + c_inv255]
  mulss xmm0, [rip + c_fdn_fb_span]
  addss xmm0, [rip + c_fdn_fb_base]
  movss [rip + p_rev_fb], xmm0
  mulss xmm0, [rip + c_inv_sqrt8]
  movss [rip + p_fdn_gk], xmm0

  pop r13
  pop rbx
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
.equ F_HP, 24
.equ F_MID, 28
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
.equ F_FDN, 80     /* 8 floats: 80..108 */
.equ F_F, 112      /* 8 floats: 112..140 */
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

  /* LFO A and its quadrature tap */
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

  /* LFO B */
  movss xmm0, [rip + chorus_lfo2_ph]
  addss xmm0, [rip + c_ch_inc_b]
  ucomiss xmm0, [rip + c_one]
  jb .Lch_b_ok
  subss xmm0, [rip + c_one]
.Lch_b_ok:
  movss [rip + chorus_lfo2_ph], xmm0
  call fx_sin_phase
  movss [rsp + F_CC], xmm0

  /* tap 0: main L */
  movss xmm0, [rsp + F_CA]
  mulss xmm0, [rip + c_ch_main_depth]
  addss xmm0, [rip + c_ch_main_base]
  lea rdi, [rip + chorus_buf_l]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T0], xmm0
  /* tap 1: main R */
  movss xmm0, [rsp + F_CB]
  mulss xmm0, [rip + c_ch_main_depth]
  addss xmm0, [rip + c_ch_main_base]
  lea rdi, [rip + chorus_buf_r]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T1], xmm0
  /* tap 2: second L */
  movss xmm0, [rsp + F_CC]
  mulss xmm0, [rip + c_ch_sec_depth]
  addss xmm0, [rip + c_ch_sec_base_l]
  lea rdi, [rip + chorus_buf_l]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T2], xmm0
  /* tap 3: second R (opposite LFO polarity) */
  movss xmm0, [rsp + F_CC]
  mulss xmm0, [rip + c_ch_sec_depth]
  xorps xmm0, [rip + sign_mask]
  addss xmm0, [rip + c_ch_sec_base_r]
  lea rdi, [rip + chorus_buf_r]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T3], xmm0
  /* tap 4: cross L from R */
  movss xmm0, [rsp + F_CA]
  mulss xmm0, [rip + c_ch_cross_depth]
  xorps xmm0, [rip + sign_mask]
  addss xmm0, [rip + c_ch_cross_base]
  lea rdi, [rip + chorus_buf_r]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T4], xmm0
  /* tap 5: cross R from L */
  movss xmm0, [rsp + F_CB]
  mulss xmm0, [rip + c_ch_cross_depth]
  xorps xmm0, [rip + sign_mask]
  addss xmm0, [rip + c_ch_cross_base]
  lea rdi, [rip + chorus_buf_l]
  mov esi, [rip + chorus_w]
  mov edx, 2047
  call fx_read_frac
  movss [rsp + F_T5], xmm0

  /* wet combine */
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

  /* write dry input into chorus rings */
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

  /* blend: in + (wet - in) * mix */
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

  /* -------- modulated ping-pong delay -------- */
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
  addss xmm0, [rip + c_dly_base]
  movss [rsp + F_TMP], xmm0
  lea rdi, [rip + delay_buf_l]
  mov esi, [rip + delay_w]
  mov edx, 16383
  call fx_read_frac
  movss [rsp + F_T0], xmm0
  movss xmm0, [rsp + F_TMP]
  lea rdi, [rip + delay_buf_r]
  mov esi, [rip + delay_w]
  mov edx, 16383
  call fx_read_frac
  movss [rsp + F_T1], xmm0

  /* damped feedback taps */
  movss xmm0, [rip + delay_lp_l]
  movss xmm1, [rsp + F_T0]
  subss xmm1, xmm0
  mulss xmm1, [rip + c_dly_lp]
  addss xmm0, xmm1
  movss [rip + delay_lp_l], xmm0
  movss xmm1, [rip + delay_lp_r]
  movss xmm2, [rsp + F_T1]
  subss xmm2, xmm1
  mulss xmm2, [rip + c_dly_lp]
  addss xmm1, xmm2
  movss [rip + delay_lp_r], xmm1

  /* cross-feedback writes: L = mid + fbR*g, R = fbL*g */
  mov eax, [rip + delay_w]
  lea rdx, [rip + delay_buf_l]
  movss xmm2, [rsp + F_INL]
  addss xmm2, [rsp + F_INR]
  mulss xmm2, [rip + c_half]
  mulss xmm1, [rip + c_dly_fb]
  addss xmm2, xmm1
  movss [rdx + rax*4], xmm2
  lea rdx, [rip + delay_buf_r]
  mulss xmm0, [rip + c_dly_fb]
  movss [rdx + rax*4], xmm0
  inc eax
  and eax, 16383
  mov [rip + delay_w], eax

  /* wet mix */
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

  /* -------- shimmer / air / reverb send -------- */
  movss xmm0, [rip + p_reverb_mix]
  movss xmm1, [rip + p_shimmer_mix]
  movaps xmm2, xmm0
  maxss xmm2, xmm1
  xorps xmm3, xmm3
  ucomiss xmm2, xmm3
  jbe .Lfx_no_rev

  /* mono dry */
  movss xmm4, [rsp + F_INL]
  addss xmm4, [rsp + F_INR]
  mulss xmm4, [rip + c_half]
  movss [rsp + F_MID], xmm4
  /* air high-pass */
  movss xmm5, [rip + shimmer_lp]
  movaps xmm6, xmm4
  subss xmm6, xmm5
  mulss xmm6, [rip + c_air_hp]
  addss xmm5, xmm6
  movss [rip + shimmer_lp], xmm5
  movaps xmm6, xmm4
  subss xmm6, xmm5
  movss [rsp + F_HP], xmm6
  /* dry air shelf */
  movss xmm1, [rip + p_shimmer_mix]
  mulss xmm6, xmm1
  mulss xmm6, [rip + c_air_shelf]
  movss xmm0, [rsp + F_INL]
  addss xmm0, xmm6
  movss [rsp + F_INL], xmm0
  movss xmm0, [rsp + F_INR]
  addss xmm0, xmm6
  movss [rsp + F_INR], xmm0

  /* octave-up shimmer from a two-tap windowed shifter */
  xorps xmm7, xmm7
  movss xmm1, [rip + p_shimmer_mix]
  xorps xmm0, xmm0
  ucomiss xmm1, xmm0
  jbe .Lno_shim
  movss xmm0, [rip + shim_in_lp]
  movss xmm2, [rsp + F_MID]
  subss xmm2, xmm0
  mulss xmm2, [rip + c_shim_in_lp]
  addss xmm0, xmm2
  movss [rip + shim_in_lp], xmm0
  mov eax, [rip + shim_w]
  lea rdx, [rip + shim_buf_l]
  movss [rdx + rax*4], xmm0
  mov ecx, [rip + shim_phase]
  lea rdi, [rip + shim_buf_l]
  /* tap A: index = (w - 1024 + phase) & 2047 */
  mov edx, eax
  sub edx, 1024
  add edx, ecx
  and edx, 2047
  movss xmm2, [rdi + rdx*4]
  /* tap B: index = (w - 1024 + ((phase+512)&1023)) & 2047 */
  lea esi, [ecx + 512]
  and esi, 1023
  mov edx, eax
  sub edx, 1024
  add edx, esi
  and edx, 2047
  movss xmm3, [rdi + rdx*4]
  /* gA = 1 - |2*phase/1024 - 1| */
  cvtsi2ss xmm0, ecx
  mulss xmm0, [rip + c_2_over_1024]
  subss xmm0, [rip + c_one]
  andps xmm0, [rip + abs_mask]
  movss xmm1, [rip + c_one]
  subss xmm1, xmm0
  movaps xmm0, xmm2
  subss xmm0, xmm3
  mulss xmm0, xmm1
  addss xmm0, xmm3
  mulss xmm0, [rip + p_shimmer_mix]
  mulss xmm0, [rip + c_shim_send]
  movaps xmm7, xmm0
  inc ecx
  and ecx, 1023
  mov [rip + shim_phase], ecx
  inc eax
  and eax, 2047
  mov [rip + shim_w], eax
.Lno_shim:
  movss [rsp + F_TMP], xmm7

  /* stereo reverb send */
  movss xmm0, [rsp + F_HP]
  mulss xmm0, [rip + p_shimmer_mix]
  mulss xmm0, [rip + c_air_send]
  addss xmm0, [rsp + F_TMP]
  movss xmm1, [rsp + F_INL]
  mulss xmm1, [rip + c_send_dry]
  addss xmm1, xmm0
  movss [rsp + F_SL], xmm1
  movss xmm1, [rsp + F_INR]
  mulss xmm1, [rip + c_send_dry]
  addss xmm1, xmm0
  movss [rsp + F_SR], xmm1

  /* stereo pre-delay (17.5 ms / 20.1 ms) */
  mov eax, [rip + rev_pre_w]
  lea rdx, [rip + rev_pre_l]
  movss xmm0, [rsp + F_SL]
  movss [rdx + rax*4], xmm0
  lea rdx, [rip + rev_pre_r]
  movss xmm0, [rsp + F_SR]
  movss [rdx + rax*4], xmm0
  lea ecx, [eax - 840]
  and ecx, 1023
  lea rdx, [rip + rev_pre_l]
  movss xmm0, [rdx + rcx*4]
  movss [rsp + F_SL], xmm0
  lea ecx, [eax - 966]
  and ecx, 1023
  lea rdx, [rip + rev_pre_r]
  movss xmm0, [rdx + rcx*4]
  movss [rsp + F_SR], xmm0
  inc eax
  and eax, 1023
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
  /* slow modulation phase -> sin */
  movss xmm0, [rbx + FD_PH]
  addss xmm0, [r9 + r10*4]
  ucomiss xmm0, [rip + c_one]
  jb .Lfdn_ph_ok
  subss xmm0, [rip + c_one]
.Lfdn_ph_ok:
  movss [rbx + FD_PH], xmm0
  /* triangle LFO in [0,1]: 1 - 2*|phase - 0.5| (cheap, smooth) */
  movaps xmm1, xmm0
  subss xmm1, [rip + c_half]
  andps xmm1, [rip + abs_mask]
  mulss xmm1, [rip + c_two]
  movss xmm0, [rip + c_one]
  subss xmm0, xmm1
  mulss xmm0, [rip + c_fdn_mod]
  /* read pos = idx - len - mod (fractional) */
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
  /* frequency-dependent damping + low cut in the feedback path */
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

  /* full 8x8 Walsh-Hadamard feedback mix (3 butterfly stages) */
  movss xmm0, [rsp + F_F + 0]
  movss xmm1, [rsp + F_F + 4]
  movss xmm2, [rsp + F_F + 8]
  movss xmm3, [rsp + F_F + 12]
  movss xmm4, [rsp + F_F + 16]
  movss xmm5, [rsp + F_F + 20]
  movss xmm6, [rsp + F_F + 24]
  movss xmm7, [rsp + F_F + 28]
  /* stage 1: pairs (0,1) (2,3) (4,5) (6,7) */
  movaps xmm8, xmm0
  subss xmm8, xmm1
  addss xmm0, xmm1
  movaps xmm1, xmm8
  movaps xmm8, xmm2
  subss xmm8, xmm3
  addss xmm2, xmm3
  movaps xmm3, xmm8
  movaps xmm8, xmm4
  subss xmm8, xmm5
  addss xmm4, xmm5
  movaps xmm5, xmm8
  movaps xmm8, xmm6
  subss xmm8, xmm7
  addss xmm6, xmm7
  movaps xmm7, xmm8
  /* stage 2: pairs (0,2) (1,3) (4,6) (5,7) */
  movaps xmm8, xmm0
  subss xmm8, xmm2
  addss xmm0, xmm2
  movaps xmm2, xmm8
  movaps xmm8, xmm1
  subss xmm8, xmm3
  addss xmm1, xmm3
  movaps xmm3, xmm8
  movaps xmm8, xmm4
  subss xmm8, xmm6
  addss xmm4, xmm6
  movaps xmm6, xmm8
  movaps xmm8, xmm5
  subss xmm8, xmm7
  addss xmm5, xmm7
  movaps xmm7, xmm8
  /* stage 3: pairs (0,4) (1,5) (2,6) (3,7) */
  movaps xmm8, xmm0
  subss xmm8, xmm4
  addss xmm0, xmm4
  movaps xmm4, xmm8
  movaps xmm8, xmm1
  subss xmm8, xmm5
  addss xmm1, xmm5
  movaps xmm5, xmm8
  movaps xmm8, xmm2
  subss xmm8, xmm6
  addss xmm2, xmm6
  movaps xmm6, xmm8
  movaps xmm8, xmm3
  subss xmm8, xmm7
  addss xmm3, xmm7
  movaps xmm7, xmm8
  /* scale by g / sqrt(8) */
  movss xmm9, [rip + p_fdn_gk]
  mulss xmm0, xmm9
  mulss xmm1, xmm9
  mulss xmm2, xmm9
  mulss xmm3, xmm9
  mulss xmm4, xmm9
  mulss xmm5, xmm9
  mulss xmm6, xmm9
  mulss xmm7, xmm9
  movss [rsp + F_F + 0], xmm0
  movss [rsp + F_F + 4], xmm1
  movss [rsp + F_F + 8], xmm2
  movss [rsp + F_F + 12], xmm3
  movss [rsp + F_F + 16], xmm4
  movss [rsp + F_F + 20], xmm5
  movss [rsp + F_F + 24], xmm6
  movss [rsp + F_F + 28], xmm7

  /* write mixed feedback + dense stereo injection into the lines */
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

  /* decorrelated stereo wet taps from the eight lines */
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
  mulss xmm4, [rip + c_fdn_out]
  mulss xmm5, [rip + c_fdn_out]
  movss xmm1, [rip + p_shimmer_mix]
  mulss xmm1, [rip + c_shim_rev_gain]
  addss xmm1, [rip + p_reverb_mix]
  mulss xmm4, xmm1
  mulss xmm5, xmm1
  addss xmm4, [rsp + F_INL]
  movss [rsp + F_INL], xmm4
  addss xmm5, [rsp + F_INR]
  movss [rsp + F_INR], xmm5
.Lfx_no_rev:

  /* -------- master: mono bass, DC block, limiter, soft clip, dither -------- */
  /* low-end mono fold below ~120 Hz */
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

  /* DC blocker */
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
  /* target gain: 0.80 / env above threshold, else 1.0 */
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

  /* left channel: gain -> soft clip -> scale -> TPDF dither -> round */
  movss xmm0, [rsp + F_INL]
  mulss xmm0, xmm1
  call fx_softclip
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

  /* right channel */
  movss xmm1, [rip + lim_gain]
  movss xmm0, [rsp + F_INR]
  mulss xmm0, xmm1
  call fx_softclip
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
