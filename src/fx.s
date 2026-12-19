/*
 * CELLULOID 86 v3 — Ultra-Compact 750x-RT AVX2 + FMA Multi-Rate FX & Master Bus (Chunk 0).
 * L1-cache-resident (~22 KB BSS, 100% 16-bit int16 = 96 dB SNR).
 * 8-sample batched 12 kHz wet bus (Stereo BBD Chorus + Ping-Pong Delay + Shimmer + ER + 1-ymm FDN),
 * 100% disp8-addressed fx_fc bank, shared stereo ring helpers.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ CH_LEN,      176
.equ CH_STRIDE,   192
.equ DLY_LEN,     5392
.equ DLY_STRIDE,  5408
.equ PRE_LEN,     384
.equ PRE_STRIDE,  400
.equ SHIM_LEN,    512
.equ SHIM_STRIDE, 528
.equ SHIM_MASK,   511
.equ SHIM_GRAIN,  256
.equ SHIM_GMASK,  255

.equ FS_FDN_PH,   -128
.equ FS_FDN_LP,   -96
.equ FS_FDN_HP,   -64
.equ FS_LFO_PH4,  -32
.equ FS_FDN_W,    -8
.equ FS_REV_MIX,  0
.equ FS_DLY_MIX,  4
.equ FS_CH_MIX,   8
.equ FS_SH_MIX,   12
.equ FS_REV_DAMP, 16
.equ FS_FDN_GK,   20
.equ FS_DLY_BASE, 24
.equ FS_DLY_FB,   28
.equ FS_DLY_LP,   32
.equ FS_PRED_L,   36
.equ FS_PRED_R,   40
.equ FS_CH_W,     60
.equ FS_DLY_W,    64
.equ FS_DLY_LPR,  68
.equ FS_W12_PL,   72
.equ FS_W12_PR,   76
.equ FS_SH_LP,    88
.equ FS_SH_HP,    92
.equ FS_SH_W,     96
.equ FS_SH_PH,    100
.equ FS_PRE_W,    104
.equ FS_BASS_LP,  108
.equ FS_DC_L,     112
.equ FS_DC_R,     116
.equ FS_LIM_ENV,  120
.equ FS_LIM_G,    124

/* 100% disp8-addressed 36-float constant bank ([-128..+12])! */
.equ FC_0,       0   - 128
.equ FC_1,       4   - 128
.equ FC_HALF,    8   - 128
.equ FC_QTR,     12  - 128
.equ FC_075,     16  - 128
.equ FC_I128,    20  - 128
.equ FC_116,     24  - 128
.equ FC_SI16,    28  - 128
.equ FC_II16,    32  - 128
.equ FC_LI16,    36  - 128
.equ FC_012,     40  - 128
.equ FC_035,     44  - 128
.equ FC_040,     48  - 128
.equ FC_052,     52  - 128
.equ FC_066,     56  - 128
.equ FC_080,     60  - 128
.equ FC_098,     64  - 128
.equ FC_CH_MB,   68  - 128
.equ FC_CH_MD,   72  - 128
.equ FC_DDEP,    76  - 128
.equ FC_PRB,     80  - 128
.equ FC_PRS,     84  - 128
.equ FC_PRMX,    88  - 128
.equ FC_FMOD,    92  - 128
.equ FC_FHP,     96  - 128
.equ FC_IS8,     100 - 128
.equ FC_BA8,     104 - 128
.equ FC_BD8,     108 - 128
.equ FC_DC,      112 - 128
.equ FC_DCD,     116 - 128
.equ FC_LR8,     120 - 128
.equ FC_LA8,     124 - 128
.equ FC_LD8,     128 - 128
.equ FC_I8,      132 - 128
.equ FC_PR8,     136 - 128

.section .rodata
.balign 16
/* 7 x 8 = 56 float16s (112 B): v_fdn_wl[8], v_fdn_linc24[8], v_lfo_inc4[4], fx_fc[36] */
fx_f16:
    .word 0x35C3, 0xB47B, 0x330A, 0xB4CD, 0x3429, 0xB571, 0x3266, 0xB3AE
    .word 0x0EE2, 0x106C, 0x10EA, 0x11E6, 0x0DE6, 0x128E, 0x1019, 0x113E
    .word 0x1114, 0x1114, 0x13B3, 0x0DE6, 0x0000, 0x3C00, 0x3800, 0x3400
    .word 0x3A00, 0x2000, 0x3CA4, 0x7400, 0x0400, 0x77FC, 0x2FAE, 0x359A
    .word 0x3666, 0x3829, 0x3948, 0x3A66, 0x3BD7, 0x5690, 0x5040, 0x4C80
    .word 0x5600, 0x5C20, 0x5D90, 0x43CD, 0x1DBC, 0x35A8, 0x2392, 0x3B0E
    .word 0x128E, 0x3BF3, 0x3BFD, 0x37AE, 0x2611, 0x3000, 0x3BF7, 0x0000

fx_fdn_del16: .word 233, 263, 293, 331, 373, 409, 449, 499
tex_delay_b:  .byte 19,33,29,24,4,27,38,17, 26,35,23,41,0,2,44,21
fx_par_tbl: /* N=9 followed by 10 columns x 9 rows (sorted column-major) */
    .byte 9
    .byte 0, 4, 8, 12, 16, 20, 28, 32, 36
    .byte PR_REVERB, PR_DELAY, PR_CHORUS, PR_SHIMMER, PR_CUTOFF, PR_RELEASE, PR_DELAY, PR_CUTOFF, PR_REVERB
    .byte 0, 0, 0, 0, 26, 80, 32, 28, 0
    .byte 82, 56, 80, 65, 36, 8, 32, 44, 100
    .byte 6, 6, 3, 1, 1, 6, 6, 1, 6
    .byte 30, 20, 30, 38, 15, 6, 12, 12, 30
    .byte 0, 4, 0, 0, 0, 7, 0, 0, 0
    .byte 0, 12, 0, 0, -15, 6, 0, -10, 0
    .byte 0, 0, 0, 0, 15, 74, 20, 18, 0
    .byte 92, 65, 85, 85, 64, 92, 65, 75, 100

.section .bss
.balign 32
fx_vfc:
v_fdn_wl:     .zero 32
v_fdn_linc24: .zero 32
v_lfo_inc4:   .zero 16
fx_fc:        .zero 36 * 4
.balign 32
v_fdn_wr:     .zero 32
v_up12_w:     .zero 32
v_fdn_del_f:  .zero 32
v_sgn_cc:     .zero 32
v_sgn_f0:     .zero 32
v_i_07:       .zero 32
fx_macro_offs:.zero 8

.balign 32
fx_zero_start:
.globl fx_scope_l, fx_scope_pos, fx_peak_l, fx_peak_r
fx_scope_l:   .zero FX_SCOPE_LEN * 2
fx_scope_pos: .zero 4
fx_peak_l:    .zero 4
fx_peak_r:    .zero 4
.balign 32
fx_scalars:
fdn_ph:       .zero 32
fdn_lp:       .zero 32
fdn_hp:       .zero 32
lfo_ph4:      .zero 16
              .zero 8
fdn_w:        .zero 4
              .zero 4
fx_p_base:    .zero 128
.balign 32
fx_pool:
chorus_l:     .zero CH_STRIDE * 2
chorus_r:     .zero CH_STRIDE * 2
delay_buf:    .zero DLY_STRIDE * 2
rev_pre_l:    .zero PRE_STRIDE * 2
rev_pre_r:    .zero PRE_STRIDE * 2
.balign 32
fdn_pool:     .zero 8 * 528 * 2
shim_buf:     .zero SHIM_STRIDE * 2
fx_pool_end:

.section .text

fx_ring_idx:
    vcvtsi2ss xmm1, xmm1, esi ; vsubss xmm1, xmm1, xmm0
    vroundss xmm2, xmm1, xmm1, 9 ; vsubss xmm3, xmm1, xmm2 ; vcvttss2si eax, xmm2
    test eax, eax ; jns .Lri1 ; add eax, edx ; jns .Lri1 ; add eax, edx
.Lri1: cmp eax, edx ; jb .Lri2 ; sub eax, edx
.Lri2: ret

fx_read8_fast:
    vpmovsxwd ymm0, XMMWORD PTR [rdi + rax*2] ; vpmovsxwd ymm1, XMMWORD PTR [rdi + rax*2 + 2]
    vcvtdq2ps ymm0, ymm0 ; vcvtdq2ps ymm1, ymm1
    vsubps ymm1, ymm1, ymm0 ; vfmadd231ps ymm0, ymm1, ymm2 ; vmulps ymm0, ymm0, ymm4
    add eax, 8 ; cmp eax, edx ; jb .Lrf_ok ; sub eax, edx
.Lrf_ok: ret

fx_tr8x8:
    xor ecx, ecx
.Ltr1:
    lea rdi, [rbx + rcx]
    vmovaps ymm0, [rdi] ; vmovaps ymm1, [rdi + 32] ; vmovaps ymm2, [rdi + 64] ; vmovaps ymm3, [rdi + 96]
    vunpcklps ymm4, ymm0, ymm1 ; vunpckhps ymm5, ymm0, ymm1
    vunpcklps ymm6, ymm2, ymm3 ; vunpckhps ymm7, ymm2, ymm3
    vshufps ymm0, ymm4, ymm6, 0x44 ; vmovaps [rdi], ymm0
    vshufps ymm1, ymm4, ymm6, 0xEE ; vmovaps [rdi + 32], ymm1
    vshufps ymm2, ymm5, ymm7, 0x44 ; vmovaps [rdi + 64], ymm2
    vshufps ymm3, ymm5, ymm7, 0xEE ; vmovaps [rdi + 96], ymm3
    add ecx, 128 ; cmp ecx, 256 ; jb .Ltr1
    lea rsi, [rbx + 128] ; xor ecx, ecx
.Ltr2:
    vmovaps ymm0, [rbx + rcx] ; vmovaps ymm1, [rsi + rcx]
    vperm2f128 ymm2, ymm0, ymm1, 0x20 ; vmovaps [rbx + rcx], ymm2
    vperm2f128 ymm3, ymm0, ymm1, 0x31 ; vmovaps [rsi + rcx], ymm3
    add ecx, 32 ; cmp ecx, 128 ; jb .Ltr2 ; ret

/* Write ecx (multiple of 8!) float samples to int16 ring buffer with wrap mirror */
fx_write_block_ring: mov r9d, 32
fx_write_ring_strided:
    vbroadcastss ymm2, [rbp + FC_SI16] ; vbroadcastss ymm4, [rbp + FC_LI16]
    vxorps ymm3, ymm4, [rip + v_sign_mask] ; xor r11d, r11d
.Lwb_lp:
    vmovups ymm0, [rsi] ; add rsi, r9
    vmulps ymm0, ymm0, ymm2 ; vmaxps ymm0, ymm0, ymm3 ; vminps ymm0, ymm0, ymm4
    vcvtps2dq ymm0, ymm0 ; vextracti128 xmm1, ymm0, 1 ; vpackssdw xmm0, xmm0, xmm1
    vmovdqu XMMWORD PTR [rdi + r8*2], xmm0
    add r8d, 8 ; cmp r8d, edx ; jb .Lwb_nx
    sub r8d, edx ; jz .Lwb_nx
    push rdi ; push rsi ; push rcx ; lea rsi, [rdi + rdx*2] ; mov ecx, r8d ; rep movsw ; pop rcx ; pop rsi ; pop rdi
.Lwb_nx: add r11d, 8 ; cmp r11d, ecx ; jb .Lwb_lp
    vmovdqu ymm0, [rdi] ; vmovdqu [rdi + rdx*2], ymm0 ; mov eax, r8d ; ret

.globl dsp_fx_set_macros
dsp_fx_set_macros:
    xor eax, eax ; test rdi, rdi ; jz .Lfsm_s ; mov rax, [rdi]
.Lfsm_s: mov [rip + fx_macro_offs], rax ; xor eax, eax ; ret

.globl dsp_fx_update_live
dsp_fx_update_live:
    push rbp ; push rbx ; push r12 ; sub rsp, 32
    mov r12, rdi ; test r12, r12 ; jz .Lfxu_r
    lea rbx, [rip + fx_p_base] ; lea rbp, [rip + dsp_fc + 128]
    mov rdi, r12 ; lea rsi, [rip + fx_par_tbl] ; mov rdx, rbx ; mov rcx, rsp
    lea r8, [rip + fx_macro_offs] ; call dsp_par_eval

    lea rbp, [rip + fx_fc + 128]
    vmovss xmm1, [rbp + FC_PRB] ; vmovss xmm0, [rbx + FS_PRED_L] ; vfmadd231ss xmm1, xmm0, [rbp + FC_PRS]
    vminss xmm1, xmm1, [rbp + FC_PRMX] ; vmovss [rbx + FS_PRED_L], xmm1
    vmulss xmm1, xmm1, [rbp + FC_116] ; vminss xmm1, xmm1, [rbp + FC_PRMX] ; vmovss [rbx + FS_PRED_R], xmm1

    movzx eax, BYTE PTR [r12 + PR_TEXTURE] ; and eax, 15 ; lea rcx, [rip + tex_delay_b]
    movzx eax, BYTE PTR [rcx + rax] ; imul eax, eax, 60 ; add eax, 2340
    vcvtsi2ss xmm1, xmm1, eax ; vmovss [rbx + FS_DLY_BASE], xmm1

    vmovss xmm0, [rbx + FS_FDN_GK] ; vmulss xmm0, xmm0, [rbp + FC_IS8] ; vmovss [rbx + FS_FDN_GK], xmm0
.Lfxu_r: add rsp, 32 ; pop r12 ; pop rbx ; pop rbp ; xor eax, eax ; ret

.globl dsp_fx_init
dsp_fx_init:
    push r12 ; mov r12, rdi
    lea rsi, [rip + fx_f16] ; lea rdi, [rip + fx_vfc] ; mov ecx, 7 ; call dsp_f16_unpack
    vpmovzxwd ymm0, XMMWORD PTR [rip + fx_fdn_del16] ; vcvtdq2ps ymm0, ymm0 ; vmovaps [rip + v_fdn_del_f], ymm0
    lea r10, [rip + v_i_07] ; xor ecx, ecx
.Li_fd:
    mov [r10 + rcx*4], ecx
    mov edx, ecx ; shl edx, 30 ; and edx, 0x80000000 ; mov [r10 - 64 + rcx*4], edx
    mov edx, ecx ; shl edx, 29 ; and edx, 0x80000000 ; mov [r10 - 32 + rcx*4], edx
    inc ecx ; cmp ecx, 8 ; jb .Li_fd
    vmovaps ymm0, [rip + v_fdn_wl] ; vperm2f128 ymm1, ymm0, ymm0, 1
    vpermilps ymm1, ymm1, 0x1B ; vxorps ymm1, ymm1, [rip + v_sgn_f0] ; vmovaps [rip + v_fdn_wr], ymm1
    vcvtdq2ps xmm0, [rip + v_i_07] ; vaddps xmm0, xmm0, [rip + v_one] ; vmulps xmm0, xmm0, [rip + v_qtr]
    vinsertf128 ymm0, ymm0, xmm0, 1 ; vmovaps [rip + v_up12_w], ymm0
    lea rdi, [rip + fx_zero_start] ; xor eax, eax ; mov ecx, (fx_pool_end - fx_zero_start) / 4 ; rep stosd
    mov eax, [rip + fx_fc + FC_QTR + 128] ; mov [rip + lfo_ph4 + 4], eax
    mov eax, [rip + fx_fc + FC_1 + 128]   ; mov [rip + fx_p_base + FS_LIM_G], eax
    mov rdi, r12 ; call dsp_fx_update_live ; pop r12 ; xor eax, eax ; ret

/* ================================================================== */
/* Turbo 24-Tick (3x8) Power-of-2 8-Line FDN Reverb @ 12 kHz           */
/* ================================================================== */
.equ F24_DEL,    0
.equ F24_SL,     32
.equ F24_SR,     40
.equ F24_OUTL,   48
.equ F24_OUTR,   56
.equ F24_OLDRSP, 64
.equ F24_M0,     96
.equ F24_SIZE,   864

fx_fdn_block24:
    push rbx ; push r12 ; push r13 ; push r14
    mov rax, rsp ; and rsp, -32 ; sub rsp, F24_SIZE ; mov [rsp + F24_OLDRSP], rax
    mov [rsp + F24_SL], rdi ; mov [rsp + F24_SR], rsi ; mov [rsp + F24_OUTL], rdx ; mov [rsp + F24_OUTR], rcx ; mov r13d, r8d

    vmovaps ymm0, [r15 + FS_FDN_PH] ; vaddps ymm0, ymm0, [rip + v_fdn_linc24]
    vroundps ymm1, ymm0, 9 ; vsubps ymm0, ymm0, ymm1 ; vmovaps [r15 + FS_FDN_PH], ymm0
    vsubps ymm0, ymm0, [rip + v_half] ; vandps ymm0, ymm0, [rip + v_abs_mask] ; vaddps ymm0, ymm0, ymm0
    vmovaps ymm1, [rip + v_one] ; vsubps ymm0, ymm1, ymm0 ; vbroadcastss ymm1, [rbp + FC_FMOD] ; vmulps ymm0, ymm0, ymm1
    vaddps ymm0, ymm0, [rip + v_fdn_del_f] ; vmovaps [rsp + F24_DEL], ymm0

    vbroadcastss ymm4, [rbp + FC_II16] ; lea rbx, [rip + fdn_pool] ; mov esi, [r15 + FS_FDN_W] ; mov edx, 512 ; xor r12d, r12d
.Lf2_rd:
    mov rdi, rbx ; vmovss xmm0, [rsp + F24_DEL + r12*4] ; call fx_ring_idx ; vbroadcastss ymm2, xmm3
    mov r14d, r12d ; shl r14d, 5 ; xor ecx, ecx
.Lf2_r8:
    call fx_read8_fast ; vmovaps [rsp + F24_M0 + r14], ymm0
    add r14d, 256 ; add ecx, 8 ; cmp ecx, r13d ; jb .Lf2_r8
    add rbx, 1056 ; inc r12d ; cmp r12d, 8 ; jb .Lf2_rd

    vmovss xmm0, [r15 + FS_REV_DAMP] ; vbroadcastss ymm11, xmm0
    vmovss xmm1, [rbp + FC_1] ; vsubss xmm1, xmm1, xmm0 ; vbroadcastss ymm12, xmm1
    vbroadcastss ymm13, [rbp + FC_FHP] ; vbroadcastss ymm14, [r15 + FS_FDN_GK]
    lea rbx, [rsp + F24_M0] ; xor r12d, r12d
.Lf2_chk:
    vxorps ymm8, ymm8, ymm8 ; vxorps ymm9, ymm9, ymm9 ; xor ecx, ecx
.Lf2_sm:
    mov eax, ecx ; shl eax, 6 ; vmovaps ymm0, [rbx + rax] ; vmovaps ymm1, [rbx + rax + 32]
    vsubps ymm2, ymm0, ymm1 ; vaddps ymm8, ymm8, ymm2 ; vaddps ymm2, ymm0, ymm1
    test cl, 1 ; jnz .Lf2_sr ; vaddps ymm9, ymm9, ymm2 ; jmp .Lf2_sn
.Lf2_sr: vsubps ymm9, ymm9, ymm2
.Lf2_sn: inc ecx ; cmp ecx, 4 ; jb .Lf2_sm
    mov rax, [rsp + F24_OUTL] ; vmovups [rax + r12*4], ymm8
    mov rax, [rsp + F24_OUTR] ; vmovups [rax + r12*4], ymm9
    call fx_tr8x8
    vmovaps ymm8, [r15 + FS_FDN_LP] ; vmovaps ymm10, [r15 + FS_FDN_HP]
    vmovaps ymm9, [rip + v_one] ; vsubps ymm9, ymm9, ymm13
    vmovaps ymm6, [rip + v_sgn_cc] ; vmovaps ymm7, [rip + v_sgn_f0]
    vmovaps ymm4, [rip + v_fdn_wl] ; vmovaps ymm5, [rip + v_fdn_wr]
    mov r9, [rsp + F24_SL] ; lea r9, [r9 + r12*4] ; mov r10, [rsp + F24_SR] ; lea r10, [r10 + r12*4] ; xor ecx, ecx
.Lf2_tk:
    mov eax, ecx ; shl eax, 5
    vmulps ymm0, ymm11, [rbx + rax] ; vfmadd213ps ymm8, ymm12, ymm0
    vmulps ymm1, ymm8, ymm13 ; vfmadd213ps ymm10, ymm9, ymm1 ; vsubps ymm0, ymm8, ymm10
    vpermilps ymm1, ymm0, 0xB1 ; vaddsubps ymm0, ymm1, ymm0
    vpermilps ymm1, ymm0, 0x4E ; vxorps ymm0, ymm0, ymm6 ; vaddps ymm0, ymm0, ymm1
    vperm2f128 ymm1, ymm0, ymm0, 0x01 ; vxorps ymm0, ymm0, ymm7 ; vaddps ymm0, ymm0, ymm1
    vmulps ymm0, ymm0, ymm14
    vbroadcastss ymm1, [r9  + rcx*4] ; vfmadd231ps ymm0, ymm1, ymm4
    vbroadcastss ymm2, [r10 + rcx*4] ; vfmadd231ps ymm0, ymm2, ymm5
    vmovaps [rbx + rax], ymm0 ; inc ecx ; cmp ecx, 8 ; jb .Lf2_tk
    vmovaps [r15 + FS_FDN_LP], ymm8 ; vmovaps [r15 + FS_FDN_HP], ymm10
    call fx_tr8x8 ; add rbx, 256 ; add r12d, 8 ; cmp r12d, r13d ; jb .Lf2_chk

    lea rbx, [rip + fdn_pool] ; xor r12d, r12d
.Lf2_wl:
    mov rdi, rbx ; mov r8d, [r15 + FS_FDN_W] ; mov edx, 512 ; mov r14d, r12d ; shl r14d, 5 ; lea rsi, [rsp + F24_M0 + r14]
    mov ecx, r13d ; mov r9d, 256 ; call fx_write_ring_strided
    add rbx, 1056 ; inc r12d ; cmp r12d, 8 ; jb .Lf2_wl
    mov [r15 + FS_FDN_W], eax
    mov rsp, [rsp + F24_OLDRSP] ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* ================================================================== */
/* dsp_render_fx(rdi=out s16 stereo, esi=frames<=96 mult of 32!)       */
/* ================================================================== */
.equ S_LFO,    0
.equ S_TMP,    32
.equ S_OLDRSP, 40
.equ S_W1L,    64
.equ S_W1R,    192
.equ S_W2L,    320
.equ S_W2R,    448
.equ S_DLYL,   576
.equ S_DLYR,   704
.equ S_ERL,    832
.equ S_SIZE,   960

.Lfx_1p8:
    vextractf128 xmm4, ymm0, 1 ; vaddps xmm4, xmm4, xmm0 ; vhaddps xmm4, xmm4, xmm4 ; vhaddps xmm4, xmm4, xmm4
    vmulss xmm1, xmm1, xmm13 ; vfmadd231ss xmm1, xmm4, xmm14 ; vbroadcastss ymm4, xmm1 ; ret

/* Stereo ring read(W2L/R) + write(W1L/R): rdi=buf_l, edx=len, eax=FS_*_W off, xmm0=del_l, xmm1=del_r */
.Lfx_rw2:
    push rax ; lea r10, [rdi + rdx*2 + 32] ; mov esi, [r15 + rax] ; lea r11, [rsp + 16 + S_W2L] ; call .Lfx_rd2
    mov rax, [rsp] ; mov r8d, [r15 + rax] ; push r8 ; lea rsi, [rsp + 24 + S_W1L] ; mov ecx, ebx ; call fx_write_block_ring
    pop r8 ; mov rdi, r10 ; lea rsi, [rsp + 16 + S_W1R] ; mov ecx, ebx ; call fx_write_block_ring
    pop rcx ; mov [r15 + rcx], eax ; ret

.Lfx_rd2:
    push rdi ; vmovaps xmm7, xmm1 ; call fx_ring_idx ; mov r8d, eax ; vbroadcastss ymm5, xmm3
    vmovaps xmm0, xmm7 ; call fx_ring_idx ; mov r9d, eax ; vbroadcastss ymm6, xmm3
    vbroadcastss ymm4, [rbp + FC_II16] ; pop rdi ; xor ecx, ecx
.Lrd2_l:
    mov eax, r8d ; vmovaps ymm2, ymm5 ; call fx_read8_fast ; mov r8d, eax ; vmovups [r11 + rcx*4], ymm0
    push rdi ; mov rdi, r10 ; mov eax, r9d ; vmovaps ymm2, ymm6 ; call fx_read8_fast ; mov r9d, eax ; pop rdi
    vmovups [r11 + 128 + rcx*4], ymm0 ; add ecx, 8 ; cmp ecx, ebx ; jb .Lrd2_l ; ret

/* Shared 12 kHz stereo wet mix: r8d=1 subtracts W1 before scaling (chorus), ymm13=mix */
.Lfx_wmix:
    xor ecx, ecx
.Lwmx_l:
    vmovups ymm0, [rsp + 8 + S_W1L + rcx] ; vmovups ymm1, [rsp + 8 + S_W2L + rcx]
    test r8d, r8d ; jz .Lwmx_a ; vsubps ymm1, ymm1, ymm0
.Lwmx_a:
    vmulps ymm1, ymm1, ymm13
    vaddps ymm2, ymm1, [rsp + 8 + S_DLYL + 4 + rcx] ; vmovups [rsp + 8 + S_DLYL + 4 + rcx], ymm2
    vaddps ymm0, ymm0, ymm1 ; vmovups [rsp + 8 + S_W1L + rcx], ymm0
    add ecx, 32 ; cmp ecx, 256 ; jb .Lwmx_l ; ret

.globl dsp_render_fx
dsp_render_fx:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, S_SIZE ; mov [rsp + S_OLDRSP], rax
    mov r12, rdi ; mov r13d, esi ; lea r14, [rip + mix_buf] ; lea r15, [rip + fx_p_base] ; lea rbp, [rip + fx_fc + 128]

    vmovaps xmm0, [r15 + FS_LFO_PH4] ; vaddps xmm0, xmm0, [rip + v_lfo_inc4]
    vroundps xmm1, xmm0, 9 ; vsubps xmm0, xmm0, xmm1 ; vmovaps [r15 + FS_LFO_PH4], xmm0
    call dsp_sin8 ; vmovaps [rsp + S_LFO], ymm0

    vmovss xmm0, [r15 + FS_CH_MIX] ; vmaxss xmm0, xmm0, [r15 + FS_DLY_MIX]
    vmaxss xmm0, xmm0, [r15 + FS_REV_MIX] ; vmaxss xmm0, xmm0, [r15 + FS_SH_MIX]
    vucomiss xmm0, [rbp + FC_0] ; jbe .Lno_wet12

    mov ebx, r13d ; shr ebx, 2 ; vbroadcastss xmm7, [rbp + FC_QTR] ; xor r10d, r10d
.Ldec_c:
    imul eax, r10d, 384 ; lea r8, [r14 + rax] ; mov eax, r10d ; shl eax, 7 ; lea r9, [rsp + S_W1L + rax] ; xor ecx, ecx
.Ldec_l:
    mov eax, ecx ; shl eax, 2 ; vmovups ymm0, [r8 + rax*4] ; vmovups ymm1, [r8 + rax*4 + 32]
    vhaddps ymm2, ymm0, ymm1 ; vhaddps ymm2, ymm2, ymm2 ; vextractf128 xmm3, ymm2, 1
    vunpcklps xmm2, xmm2, xmm3 ; vmulps xmm2, xmm2, xmm7 ; vmovups [r9 + rcx*4], xmm2
    add ecx, 4 ; cmp ecx, ebx ; jb .Ldec_l ; inc r10d ; cmp r10d, 2 ; jb .Ldec_c

    lea rdi, [rsp + S_DLYL + 4] ; xor eax, eax ; mov ecx, 64 ; rep stosd

    /* ---- 12 kHz Stereo BBD Chorus ---- */
    vmovss xmm0, [r15 + FS_CH_MIX] ; vucomiss xmm0, [rbp + FC_0] ; jbe .Lno_ch
    vbroadcastss ymm13, xmm0
    vmovss xmm0, [rsp + S_LFO] ; vmulss xmm0, xmm0, [rbp + FC_CH_MD] ; vaddss xmm0, xmm0, [rbp + FC_CH_MB]
    vmovss xmm1, [rsp + S_LFO + 4] ; vmulss xmm1, xmm1, [rbp + FC_CH_MD] ; vaddss xmm1, xmm1, [rbp + FC_CH_MB]
    lea rdi, [rip + chorus_l] ; mov edx, CH_LEN ; mov eax, FS_CH_W ; call .Lfx_rw2
    mov r8d, 1 ; call .Lfx_wmix
.Lno_ch:

    /* ---- 12 kHz Tape Ping-Pong Delay ---- */
    vmovss xmm0, [r15 + FS_DLY_MIX] ; vucomiss xmm0, [rbp + FC_0] ; jbe .Lno_dly
    vmovss xmm1, [rsp + S_LFO + 12] ; vmulss xmm1, xmm1, [rbp + FC_DDEP] ; vaddss xmm1, xmm1, [r15 + FS_DLY_BASE]
    vmulss xmm0, xmm1, [rbp + FC_075] ; lea rdi, [rip + delay_buf] ; mov r10, rdi
    mov esi, [r15 + FS_DLY_W] ; mov edx, DLY_LEN ; lea r11, [rsp + S_W2L] ; call .Lfx_rd2
    vmovss xmm3, [r15 + FS_DLY_LPR] ; vmovss xmm4, [r15 + FS_DLY_LP] ; xor ecx, ecx
.Ldly_lp:
    vmovss xmm0, [rsp + S_W2R + rcx*4] ; vsubss xmm1, xmm0, xmm3 ; vfmadd231ss xmm3, xmm1, xmm4 ; vmovss [rsp + S_ERL + rcx*4], xmm3
    inc ecx ; cmp ecx, ebx ; jb .Ldly_lp ; vmovss [r15 + FS_DLY_LPR], xmm3
    vmovaps ymm5, [rip + v_one] ; vbroadcastss ymm6, [rbp + FC_035] ; vbroadcastss ymm7, [r15 + FS_DLY_FB]
    vbroadcastss ymm8, [rbp + FC_066] ; vbroadcastss ymm13, [r15 + FS_DLY_MIX] ; xor ecx, ecx
.Ldly_sat:
    vmovups ymm0, [rsp + S_ERL + rcx*4] ; vandps ymm1, ymm0, [rip + v_abs_mask]
    vmovaps ymm2, ymm5 ; vfmadd231ps ymm2, ymm1, ymm6 ; vrcpps ymm2, ymm2 ; vmulps ymm0, ymm0, ymm2 ; vmulps ymm0, ymm0, ymm7
    vmovups ymm1, [rsp + S_W1L + rcx*4] ; vfmadd231ps ymm0, ymm1, ymm8
    vmovups ymm2, [rsp + S_W1R + rcx*4] ; vfmadd231ps ymm0, ymm2, ymm6 ; vmovups [rsp + S_ERL + rcx*4], ymm0
    add ecx, 8 ; cmp ecx, ebx ; jb .Ldly_sat
    xor r8d, r8d ; call .Lfx_wmix
    lea rdi, [rip + delay_buf] ; lea rsi, [rsp + S_ERL] ; mov r8d, [r15 + FS_DLY_W] ; mov edx, DLY_LEN ; mov ecx, ebx
    call fx_write_block_ring ; mov [r15 + FS_DLY_W], eax
.Lno_dly:

    /* ---- 12 kHz Shimmer + ER + 8-Line Hadamard FDN ---- */
    vmovss xmm0, [r15 + FS_REV_MIX] ; vmaxss xmm0, xmm0, [r15 + FS_SH_MIX] ; vucomiss xmm0, [rbp + FC_0] ; jbe .Lwet12_up
    vmovaps ymm5, [rip + v_half] ; xor ecx, ecx
.Lrs_na:
    vmovups ymm0, [rsp + S_W1L + rcx] ; vmulps ymm0, ymm0, ymm5 ; vmovups [rsp + S_W1L + rcx], ymm0
    add ecx, 32 ; cmp ecx, 256 ; jb .Lrs_na

    vmovss xmm0, [r15 + FS_SH_MIX] ; vucomiss xmm0, [rbp + FC_0] ; jbe .Lno_shim12
    vmovss xmm2, [r15 + FS_SH_LP] ; vmovss xmm3, [r15 + FS_SH_HP]
    vmovss xmm4, [rbp + FC_080] ; vmovss xmm5, [rbp + FC_012] ; xor ecx, ecx
.Lsh_bp:
    vmovss xmm0, [rsp + S_W1L + rcx*4] ; vaddss xmm0, xmm0, [rsp + S_W1R + rcx*4]
    vsubss xmm1, xmm0, xmm2 ; vfmadd231ss xmm2, xmm1, xmm4
    vsubss xmm1, xmm2, xmm3 ; vfmadd231ss xmm3, xmm1, xmm5
    vsubss xmm0, xmm2, xmm3 ; vmovss [rsp + S_ERL + rcx*4], xmm0 ; inc ecx ; cmp ecx, ebx ; jb .Lsh_bp
    vmovss [r15 + FS_SH_LP], xmm2 ; vmovss [r15 + FS_SH_HP], xmm3
    mov r8d, [r15 + FS_SH_W] ; mov [rsp + S_TMP], r8d
    lea rdi, [rip + shim_buf] ; lea rsi, [rsp + S_ERL] ; mov edx, SHIM_LEN ; mov ecx, ebx ; call fx_write_block_ring ; mov [r15 + FS_SH_W], eax
    mov r8d, [rsp + S_TMP] ; mov r9d, [r15 + FS_SH_PH]
    vmovss xmm0, [r15 + FS_SH_MIX] ; vmulss xmm0, xmm0, [rbp + FC_052] ; vmulss xmm0, xmm0, [rbp + FC_II16]
    vbroadcastss ymm10, xmm0 ; vbroadcastss ymm11, [rbp + FC_I128]
    mov eax, SHIM_GMASK ; vmovd xmm12, eax ; vpbroadcastd ymm12, xmm12
    mov eax, 128 ; vmovd xmm13, eax ; vpbroadcastd ymm13, xmm13 ; lea rdi, [rip + shim_buf] ; xor ecx, ecx
.Lsh_gr:
    xor r10d, r10d
.Lsh_gc:
    mov eax, r10d ; shl eax, 6 ; lea esi, [r9 + rax] ; and esi, SHIM_GMASK ; call .Lsh_ld ; vmovaps ymm1, ymm0
    add esi, 128 ; and esi, SHIM_GMASK ; call .Lsh_ld
    vmovd xmm2, esi ; vpbroadcastd ymm2, xmm2 ; vpaddd ymm2, ymm2, [rip + v_i_07]
    vpand ymm2, ymm2, ymm12 ; vpsubd ymm2, ymm2, ymm13 ; vpabsd ymm2, ymm2 ; vcvtdq2ps ymm2, ymm2 ; vmulps ymm2, ymm2, ymm11
    vsubps ymm1, ymm1, ymm0 ; vfmadd231ps ymm0, ymm1, ymm2
    mov eax, r10d ; shl eax, 7 ; lea r11, [rsp + S_W1L + rax]
    vmovups ymm4, [r11 + rcx*4] ; vfmadd231ps ymm4, ymm0, ymm10 ; vmovups [r11 + rcx*4], ymm4
    inc r10d ; cmp r10d, 2 ; jb .Lsh_gc
    add r8d, 8 ; and r8d, SHIM_MASK ; add r9d, 8 ; and r9d, SHIM_GMASK ; add ecx, 8 ; cmp ecx, ebx ; jb .Lsh_gr
    mov [r15 + FS_SH_PH], r9d
.Lno_shim12:

    vmovss xmm0, [r15 + FS_PRED_L] ; vmovss xmm1, [r15 + FS_PRED_R]
    lea rdi, [rip + rev_pre_l] ; mov edx, PRE_LEN ; mov eax, FS_PRE_W ; call .Lfx_rw2

    lea rdi, [rsp + S_W2L] ; lea rsi, [rsp + S_W2R] ; lea rdx, [rsp + S_W1L] ; lea rcx, [rsp + S_W1R] ; mov r8d, ebx ; call fx_fdn_block24

    vbroadcastss ymm5, [rbp + FC_066] ; vbroadcastss ymm6, [rbp + FC_035] ; vbroadcastss ymm7, [rbp + FC_080]
    vmovss xmm0, [r15 + FS_SH_MIX] ; vmulss xmm0, xmm0, [rbp + FC_040] ; vaddss xmm0, xmm0, [r15 + FS_REV_MIX]
    vbroadcastss ymm8, xmm0 ; xor ecx, ecx
.Lfb_mix:
    vmovups ymm0, [rsp + S_W1L + rcx*4] ; vmovups ymm1, [rsp + S_W1R + rcx*4]
    lea r9, [rsp + S_DLYL + rcx*4 + 4] ; call .Lfb_1
    vmovaps ymm2, ymm0 ; vmovaps ymm0, ymm1 ; vmovaps ymm1, ymm2
    lea r9, [rsp + S_DLYR + rcx*4 + 4] ; call .Lfb_1
    add ecx, 8 ; cmp ecx, ebx ; jb .Lfb_mix

.Lwet12_up:
    vmovaps ymm7, [rip + v_up12_w] ; xor r10d, r10d
.Lw12_c:
    mov eax, r10d ; shl eax, 7 ; lea r8, [rsp + S_DLYL + rax]
    imul eax, r10d, 384 ; lea r9, [r14 + rax]
    mov edx, [r15 + FS_W12_PL + r10*4] ; mov [r8], edx ; mov edx, [r8 + rbx*4] ; mov [r15 + FS_W12_PL + r10*4], edx ; xor ecx, ecx
.Lw12_l:
    mov eax, ecx ; shl eax, 2 ; vmovups xmm0, [r8 + rcx*4] ; vmovups xmm1, [r8 + rcx*4 + 4] ; vsubps xmm1, xmm1, xmm0
    vpermilps xmm2, xmm0, 0x00 ; vpermilps xmm3, xmm0, 0x55 ; vinsertf128 ymm2, ymm2, xmm3, 1
    vpermilps xmm4, xmm1, 0x00 ; vpermilps xmm5, xmm1, 0x55 ; vinsertf128 ymm4, ymm4, xmm5, 1
    vfmadd231ps ymm2, ymm4, ymm7 ; vaddps ymm2, ymm2, [r9 + rax*4] ; vmovups [r9 + rax*4], ymm2
    add ecx, 2 ; cmp ecx, ebx ; jb .Lw12_l ; inc r10d ; cmp r10d, 2 ; jb .Lw12_c
.Lno_wet12:

    /* ======== STAGE 4: 6 kHz Mono-Bass + DC Block ======== */
    vmovss xmm9,  [r15 + FS_BASS_LP] ; vmovaps ymm10, [rip + v_half]
    vmovss xmm11, [r15 + FS_DC_L]    ; vmovss xmm12, [r15 + FS_DC_R] ; xor ecx, ecx
.Lmbl_1:
    vmovups ymm2, [r14 + rcx*4] ; vmovups ymm3, [r14 + 384 + rcx*4]
    vsubps ymm0, ymm3, ymm2 ; vmulps ymm0, ymm0, ymm10
    vmovss xmm13, [rbp + FC_BD8] ; vmovss xmm14, [rbp + FC_BA8] ; vmovaps xmm1, xmm9 ; call .Lfx_1p8 ; vmovaps xmm9, xmm1 ; vmovaps ymm15, ymm4
    vmovss xmm13, [rbp + FC_DCD] ; vmovss xmm14, [rbp + FC_DC]
    vaddps ymm0, ymm2, ymm15 ; vmovaps xmm1, xmm11 ; call .Lfx_1p8 ; vmovaps xmm11, xmm1 ; vsubps ymm0, ymm0, ymm4 ; vmovups [r14 + rcx*4], ymm0
    vsubps ymm0, ymm3, ymm15 ; vmovaps xmm1, xmm12 ; call .Lfx_1p8 ; vmovaps xmm12, xmm1 ; vsubps ymm0, ymm0, ymm4 ; vmovups [r14 + 384 + rcx*4], ymm0
    add ecx, 8 ; cmp ecx, r13d ; jb .Lmbl_1
    vmovss [r15 + FS_BASS_LP], xmm9 ; vmovss [r15 + FS_DC_L], xmm11 ; vmovss [r15 + FS_DC_R], xmm12

    /* ======== STAGE 5: Limiter + Clamp + Telemetry -> S16LE ======== */
    vmovss xmm8,  [r15 + FS_LIM_ENV] ; vmovss xmm9, [r15 + FS_LIM_G]
    vmovq  xmm12, QWORD PTR [rip + fx_peak_l] ; vbroadcastss ymm6, [rbp + FC_LI16]
    vbroadcastss ymm4, [rbp + FC_098] ; vxorps ymm7, ymm4, [rip + v_sign_mask]
    mov r8d, [rip + fx_scope_pos] ; lea r9, [rip + fx_scope_l] ; xor ebx, ebx
.Lout_blk:
    cmp ebx, r13d ; jae .Lout_done
    vmovups ymm0, [r14 + rbx*4] ; vmovups ymm1, [r14 + 384 + rbx*4]
    vandps ymm2, ymm0, [rip + v_abs_mask] ; vandps ymm3, ymm1, [rip + v_abs_mask] ; vmaxps ymm2, ymm2, ymm3
    vextractf128 xmm3, ymm2, 1 ; vmaxps xmm2, xmm2, xmm3 ; vshufps xmm3, xmm2, xmm2, 0x4E ; vmaxps xmm2, xmm2, xmm3
    vshufps xmm3, xmm2, xmm2, 0xB1 ; vmaxss xmm2, xmm2, xmm3
    vmulss xmm8, xmm8, [rbp + FC_LR8] ; vmaxss xmm8, xmm8, xmm2
    vmovss xmm5, [rbp + FC_080] ; vmovss xmm3, [rbp + FC_1] ; vucomiss xmm8, xmm5 ; jbe .Llim_t
    vrcpss xmm3, xmm3, xmm8 ; vmulss xmm3, xmm3, xmm5
.Llim_t:
    vsubss xmm5, xmm3, xmm9 ; vmovss xmm15, [rbp + FC_LD8] ; vucomiss xmm3, xmm9 ; jae .Llim_g ; vmovss xmm15, [rbp + FC_LA8]
.Llim_g:
    vmulss xmm5, xmm5, xmm15 ; vaddss xmm3, xmm9, xmm5 ; vmulss xmm5, xmm5, [rbp + FC_I8]
    vbroadcastss ymm2, xmm9 ; vbroadcastss ymm5, xmm5 ; vfmadd231ps ymm2, ymm5, [rip + v_ramp07] ; vmovaps xmm9, xmm3
    vmulps ymm0, ymm0, ymm2 ; vminps ymm0, ymm0, ymm4 ; vmaxps ymm0, ymm0, ymm7
    vmulps ymm1, ymm1, ymm2 ; vminps ymm1, ymm1, ymm4 ; vmaxps ymm1, ymm1, ymm7

    vunpcklps xmm2, xmm0, xmm1
    vandps xmm3, xmm2, [rip + v_abs_mask] ; vbroadcastss xmm5, [rbp + FC_PR8] ; vmulps xmm12, xmm12, xmm5 ; vmaxps xmm12, xmm12, xmm3
    vmulss xmm3, xmm2, [rbp + FC_LI16] ; vcvtss2si eax, xmm3 ; mov [r9 + r8*2], ax ; inc r8d ; and r8d, FX_SCOPE_LEN - 1

    vmulps ymm0, ymm0, ymm6 ; vcvtps2dq ymm0, ymm0
    vmulps ymm1, ymm1, ymm6 ; vcvtps2dq ymm1, ymm1
    vpunpckldq ymm2, ymm0, ymm1 ; vpunpckhdq ymm3, ymm0, ymm1 ; vpackssdw ymm2, ymm2, ymm3
    vmovdqu [r12 + rbx*4], ymm2 ; add ebx, 8 ; jmp .Lout_blk
.Lout_done:
    mov [rip + fx_scope_pos], r8d
    vmovss [r15 + FS_LIM_ENV], xmm8 ; vmovss [r15 + FS_LIM_G], xmm9
    vmovq QWORD PTR [rip + fx_peak_l], xmm12
    mov rsp, [rsp + S_OLDRSP] ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret
.Lsh_ld:
    lea edx, [r8 - SHIM_GRAIN] ; add edx, esi ; and edx, SHIM_MASK
    vmovdqu ymm0, [rdi + rdx*2] ; vpslld ymm0, ymm0, 16 ; vpsrad ymm0, ymm0, 16 ; vcvtdq2ps ymm0, ymm0 ; ret
.Lfb_1:
    vmulps ymm2, ymm0, ymm5 ; vfmadd231ps ymm2, ymm1, ymm6 ; vmulps ymm2, ymm2, ymm7
    vmovups ymm4, [r9] ; vfmadd231ps ymm4, ymm2, ymm8 ; vmovups [r9], ymm4 ; ret

.section .note.GNU-stack,"",@progbits
