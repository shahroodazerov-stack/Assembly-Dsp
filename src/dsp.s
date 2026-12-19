/*
 * CELLULOID 86 v3 — Ultra-Compact AVX2 + FMA Polyphonic Synthesizer Engine (Chunk 0).
 * Zero libc, L1-cache-resident state, 96-sample control rate (500 Hz),
 * disp8-biased bases (rbp=dsp_fc+128, rbx=p_base+112, r15=voice+64, r14=VR),
 * unified 2-lane TPT SVF (cascaded for LP24), 8-wide ADAA, minimax sine.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ V_SIZE,       192
.equ V_BIAS,       64
.equ V_ACTIVE,     0   - V_BIAS
.equ V_STAGE,      1   - V_BIAS
.equ V_GATE,       2   - V_BIAS
.equ V_NOTE,       3   - V_BIAS
.equ V_AGE,        4   - V_BIAS
.equ V_VEL,        8   - V_BIAS
.equ V_ENV,        12  - V_BIAS
.equ V_INC1,       16  - V_BIAS
.equ V_INC2,       20  - V_BIAS
.equ V_PH1,        24  - V_BIAS
.equ V_PH2,        28  - V_BIAS
.equ V_PH_SUB,     32  - V_BIAS
.equ V_PH3,        36  - V_BIAS
.equ V_PH4,        40  - V_BIAS
.equ V_LFO_PH,     44  - V_BIAS
.equ V_FENV,       48  - V_BIAS
.equ V_PENV_D,     52  - V_BIAS
.equ V_TENV,       56  - V_BIAS
.equ V_PLUCK,      60  - V_BIAS
.equ V_SVF1,       64  - V_BIAS
.equ V_SVF2,       80  - V_BIAS
.equ V_G_LR,       96  - V_BIAS
.equ V_PAN_LR,     104 - V_BIAS
.equ V_VEL_OCT,    112 - V_BIAS
.equ V_RNG,        120 - V_BIAS
.equ V_DRIFT_VAL,  124 - V_BIAS
.equ V_AUX,        128 - V_BIAS
.equ V_BODY,       160 - V_BIAS
.equ V_ADAA_X,     176 - V_BIAS

.equ PO_BIAS,       112
.equ PO_ENGINE,     0   - PO_BIAS
.equ PO_TEXTURE,    4   - PO_BIAS
.equ PO_CAT,        8   - PO_BIAS
.equ PO_WAVE1,      12  - PO_BIAS
.equ PO_WAVE2,      16  - PO_BIAS
.equ PO_FTYPE,      20  - PO_BIAS
.equ PO_LFO_SHAPE,  24  - PO_BIAS
.equ PO_OSC1_G,     28  - PO_BIAS
.equ PO_OSC2_G,     32  - PO_BIAS
.equ PO_SUB_G,      36  - PO_BIAS
.equ PO_NOISE_G,    40  - PO_BIAS
.equ PO_FM_IDX,     44  - PO_BIAS
.equ PO_OSC1_RAT,   48  - PO_BIAS
.equ PO_OSC2_RAT,   52  - PO_BIAS
.equ PO_COMPL_RAT,  56  - PO_BIAS
.equ PO_COMPR_RAT,  60  - PO_BIAS
.equ PO_CUTOFF_HZ,  64  - PO_BIAS
.equ PO_RES_K,      68  - PO_BIAS
.equ PO_DRV_G,      72  - PO_BIAS
.equ PO_DRV_NORM,   76  - PO_BIAS
.equ PO_ATT_INC,    80  - PO_BIAS
.equ PO_DEC_COEF,   84  - PO_BIAS
.equ PO_SUSTAIN,    88  - PO_BIAS
.equ PO_REL_COEF,   92  - PO_BIAS
.equ PO_LFO_INC,    96  - PO_BIAS
.equ PO_VIB,        100 - PO_BIAS
.equ PO_LFO_FLT,    104 - PO_BIAS
.equ PO_VOICE_G,    108 - PO_BIAS
.equ PO_FENV_AMT,   112 - PO_BIAS
.equ PO_FENV_COEF,  116 - PO_BIAS
.equ PO_VEL_SENS,   120 - PO_BIAS
.equ PO_PENV_RAT,   124 - PO_BIAS
.equ PO_PENV_COEF,  128 - PO_BIAS
.equ PO_TRANS_G,    132 - PO_BIAS
.equ PO_TRANS_COEF, 136 - PO_BIAS
.equ PO_DET,        140 - PO_BIAS
.equ PO_COMP_SIDE,  144 - PO_BIAS
.equ PO_PLUCK_COEF, 148 - PO_BIAS
.equ PO_OV_CNT,     152 - PO_BIAS
.equ PO_OV_FLAGS,   156 - PO_BIAS
.equ PO_OV_RAT,     160 - PO_BIAS
.equ PO_OV_G,       176 - PO_BIAS
.equ PO_FORM1_G,    192 - PO_BIAS
.equ PO_FORM2_G,    196 - PO_BIAS
.equ PO_ARP_INC,    200 - PO_BIAS
.equ PO_PAN_WIDTH,  204 - PO_BIAS

/* Compact 40-float constant bank (100% disp8 [-128..+28], [0..2]=0.25,0.5,1.0 for .Li_bc!) */
.equ DC_QTR,        0   - 128
.equ DC_HALF,       4   - 128
.equ DC_1,          8   - 128
.equ DC_0,          12  - 128
.equ DC_2,          16  - 128
.equ DC_3,          20  - 128
.equ DC_4,          24  - 128
.equ DC_5,          28  - 128
.equ DC_6,          32  - 128
.equ DC_8,          36  - 128
.equ DC_10,         40  - 128
.equ DC_18,         44  - 128
.equ DC_30,         48  - 128
.equ DC_45,         52  - 128
.equ DC_105,        56  - 128
.equ DC_440,        60  - 128
.equ DC_19K,        64  - 128
.equ DC_1_3,        68  - 128
.equ DC_1_12,       72  - 128
.equ DC_I255,       76  - 128
.equ DC_N4,         80  - 128
.equ DC_104,        84  - 128
.equ DC_0001,       88  - 128
.equ DC_001,        92  - 128
.equ DC_002,        96  - 128
.equ DC_005,        100 - 128
.equ DC_01,         104 - 128
.equ DC_05,         108 - 128
.equ DC_012,        112 - 128
.equ DC_030,        116 - 128
.equ DC_040,        120 - 128
.equ DC_070,        124 - 128
.equ DC_080,        128 - 128
.equ DC_120,        132 - 128
.equ DC_250,        136 - 128
.equ DC_350,        140 - 128
.equ DC_864,        144 - 128
.equ DC_D1,         148 - 128
.equ DC_ARPD,       152 - 128
.equ DC_I32,        156 - 128

.section .rodata
.balign 16
sc_abs:      .long 0x7fffffff
sc_sign:     .long 0x80000000
sc_lcg_m:    .long 1664525
sc_lcg_a:    .long 1013904223
sc_1:        .float  3.141590257
sc_3:        .float -5.167405766
sc_5:        .float  2.544000216
sc_7:        .float -0.559435001
fc_e5:       .float 0.00133336, 0.00961813, 0.05550411, 0.24022651, 0.69314718, 1.0
fc_inv48000: .float 0.00002083333333
fc_pi_48k:   .float 0.00006544984695
fc_inv24:    .float 0.00000011920929

/* 9 x 8 = 72 float16s (144 B): v_ss_det, v_ss_gl, fm_ratios, engine_trim*0.5, dsp_fc[40] */
dsp_f16:
    .word 0x0000, 0x34A4, 0xB47B, 0x391F, 0xB8F6, 0x3C14, 0xBC00, 0x0000
    .word 0x3400, 0x31EC, 0x2B6D, 0x30BC, 0x285A, 0x2F4C, 0x2019, 0x0000
    .word 0x3C00, 0x3E00, 0x4000, 0x4185, 0x4300, 0x4400, 0x3DA8, 0x3800
    .word 0x3652, 0x3548, 0x3D5C, 0x3800, 0x3DE1, 0x351F, 0x368F, 0x3AC3
    .word 0x3400, 0x3800, 0x3C00, 0x0000, 0x4000, 0x4200, 0x4400, 0x4500
    .word 0x4600, 0x4800, 0x4900, 0x4C80, 0x4F80, 0x51A0, 0x5690, 0x5EE0
    .word 0x74A4, 0x3555, 0x2D55, 0x1C04, 0xC400, 0x3C29, 0x068E, 0x1419
    .word 0x1819, 0x1D1F, 0x211F, 0x2A66, 0x2FAE, 0x34CD, 0x3666, 0x399A
    .word 0x3A66, 0x3CCD, 0x4100, 0x4300, 0x4852, 0x2555, 0x0BDD, 0x2800

cat_form1_b:  .byte 49,25,30,36,38,46,52,33, 42,29,31,56,40,54,35,50
trans_coef_b: .byte 100,80,60,90,32,50,45,25
eng_tbl: /* 9 columns x 8 engines (column-major) */
    .byte 42, 38, 52, 42, 46, 34, 36, 38
    .byte 10, 80,  0, 10, 12,  6, 25, 12
    .byte 48, 70,  0, 70, 70, 50, 60, 70
    .byte  4,  6,  2, 12, 22, 10, 11, 48
    .byte 20, 20, 23, 20, 20, 15, 22, 20
    .byte  0,  0,  0,  5,  0, 40, 10,  0
    .byte 30, 30,  9, 30, 18, 60, 30, 30
    .byte  0,  0,  0,  3,  0,  0,  0, 10
    .byte 28, 28, 28, 64, 28, 28, 11, 77
draw_tbl:     .byte 22,42, 8,42, 3,35, 6,24
pr_hdr_tbl:   .byte PR_ENGINE,7, PR_TEXTURE,15, PR_CAT,15, PR_WAVE1,7, PR_WAVE2,7
choir_tbl:    .byte 160, 34, 28,  128, 42, 18
dsp_par_tbl: /* N=12 followed by 10 columns x 12 rows (column-major) */
    .byte 12
    .byte 0, 4, 8, 12, 20, 24, 28, 32, 36, 40, 44, 48
    .byte 0xFF, PR_SUB, PR_NOISE, PR_DETUNE, PR_RESO, PR_DRIVE, PR_ATTACK, PR_RELEASE, PR_LFO_RATE, PR_LFO_DEPTH, PR_FENV_DECAY, PR_FENV_AMT
    .byte 16, 0, 0, 0, 0, 50, 0, 0, 0, 0, 0, 0
    .byte 0, 100, 100, 100, 100, 120, 100, 100, 100, 100, 100, 100
    .byte 3, 0, 1, 3, 5, 2, 7, 7, 4, 4, 7, 5
    .byte 50, 18, 12, 35, 32, 70, 18, 32, 18, 32, 18, 27
    .byte 0, 0, 0, 0, 2, 0, 5, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 16, 16, -12, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 42, 0, 0, 0, 0, 0, 0
    .byte 45, 100, 100, 100, 85, 220, 100, 100, 100, 100, 100, 100

.section .bss
.balign 32
.globl v_ramp07, v_abs_mask, v_sign_mask, v_qtr, v_half, v_one, v_lcg_m, v_lcg_a, v_lcg_s, dsp_fc
v_ramp07:     .zero 32
v_abs_mask:   .zero 32
v_sign_mask:  .zero 32
v_lcg_m:      .zero 32
v_lcg_a:      .zero 32
v_qtr:        .zero 32
v_half:       .zero 32
v_one:        .zero 32
v_lcg_s:      .zero 32
v_ss_gr:      .zero 32
dsp_vfc:
v_ss_det:     .zero 32
v_ss_gl:      .zero 32
fm_ratios:    .zero 32
engine_trim:  .zero 32
dsp_fc:       .zero 40 * 4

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
p_base:         .zero 216
dsp_tail:       .zero 4
dsp_rng:        .zero 4

/* ================================================================== */
/* Shared AVX2 + FMA Math Helpers (rbp = dsp_fc + 128!)                */
/* ================================================================== */
.section .text

.globl dsp_par_eval
dsp_par_eval:
    vmovss xmm4, [rbp + DC_01] ; vmovss xmm5, [rbp + DC_I255] ; xor eax, eax
.Lpe_m:
    movsx r9d, BYTE PTR [r8 + rax] ; vcvtsi2ss xmm0, xmm0, r9d ; vmulss xmm0, xmm0, xmm4
    vmovss [rcx + rax*4], xmm0 ; inc eax ; cmp eax, 8 ; jb .Lpe_m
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

.globl dsp_drv_norm
dsp_drv_norm:
    vmulss xmm0, xmm0, [rbp + DC_HALF] ; vminss xmm0, xmm0, [rbp + DC_1]
    vmulss xmm1, xmm0, xmm0 ; vmulss xmm1, xmm1, xmm0
    vfnmadd231ss xmm0, xmm1, [rbp + DC_1_3] ; vmovss xmm1, [rbp + DC_HALF] ; vdivss xmm0, xmm1, xmm0 ; ret

dsp_phase_ramp8:
    vmovss xmm2, [rdi] ; vbroadcastss ymm1, xmm0 ; vbroadcastss ymm3, xmm2
    vfmadd231ps ymm3, ymm1, [rip + v_ramp07]
    vroundps ymm0, ymm3, 9 ; vsubps ymm0, ymm3, ymm0
    vfmadd231ss xmm2, xmm1, xmm10 ; vroundss xmm3, xmm2, xmm2, 9 ; vsubss xmm2, xmm2, xmm3
    vmovss [rdi], xmm2 ; ret

dsp_tri8_half:
    vaddps ymm0, ymm0, [rip + v_qtr] ; vroundps ymm2, ymm0, 9 ; vsubps ymm0, ymm0, ymm2
    vaddps ymm0, ymm0, ymm0 ; vsubps ymm0, ymm0, [rip + v_one]
    vandps ymm0, ymm0, [rip + v_abs_mask] ; vmovaps ymm1, [rip + v_half] ; vsubps ymm0, ymm1, ymm0 ; ret

dsp_sin_ramp8:
    call dsp_phase_ramp8
.globl dsp_sin8
dsp_sin8:
    call dsp_tri8_half ; vmulps ymm1, ymm0, ymm0
    vbroadcastss ymm2, [rip + sc_7]
    vbroadcastss ymm3, [rip + sc_5] ; vfmadd213ps ymm2, ymm1, ymm3
    vbroadcastss ymm3, [rip + sc_3] ; vfmadd213ps ymm2, ymm1, ymm3
    vbroadcastss ymm3, [rip + sc_1] ; vfmadd213ps ymm2, ymm1, ymm3
    vmulps ymm0, ymm0, ymm2 ; ret

dsp_exp2:
    vroundss xmm2, xmm0, xmm0, 9 ; vcvttss2si eax, xmm2 ; vsubss xmm1, xmm0, xmm2
    lea r10, [rip + fc_e5] ; vmovss xmm2, [r10] ; mov r11d, 1
.Le2_l: vfmadd213ss xmm2, xmm1, [r10 + r11*4] ; inc r11d ; cmp r11d, 6 ; jb .Le2_l
    add eax, 127 ; cmp eax, 1 ; jl .Le2_z
    shl eax, 23 ; vmovd xmm3, eax ; vmulss xmm0, xmm2, xmm3 ; ret
.Le2_z: vxorps xmm0, xmm0, xmm0 ; ret

dsp_tan_x:
    vmaxss xmm0, xmm0, [rbp + DC_0] ; vminss xmm0, xmm0, [rip + fm_ratios + 24] ; vmulss xmm1, xmm0, xmm0
    vmovss xmm2, [rbp + DC_105] ; vfnmadd231ss xmm2, xmm1, [rbp + DC_10] ; vmulss xmm2, xmm2, xmm0
    vmovss xmm3, [rbp + DC_105] ; vfnmadd231ss xmm3, xmm1, [rbp + DC_45] ; vfmadd231ss xmm3, xmm1, xmm1
    vdivss xmm0, xmm2, xmm3 ; ret

dsp_blep8_v:
    vmovaps ymm7, [rip + v_one] ; vcmpps ymm3, ymm0, ymm1, 1
    vmovaps ymm4, ymm0 ; vfmsub213ps ymm4, ymm2, ymm7 ; vmulps ymm4, ymm4, ymm4
    vxorps ymm4, ymm4, [rip + v_sign_mask] ; vandps ymm4, ymm4, ymm3
    vsubps ymm5, ymm7, ymm1 ; vcmpps ymm6, ymm0, ymm5, 14
    vsubps ymm5, ymm0, ymm7 ; vfmadd213ps ymm5, ymm2, ymm7 ; vmulps ymm5, ymm5, ymm5
    vandps ymm5, ymm5, ymm6 ; vorps ymm0, ymm4, ymm5 ; ret

dsp_wave8:
    test eax, eax ; jz dsp_sin8 ; cmp eax, 1 ; je .Lw8_tri ; cmp eax, 3 ; je .Lw8_sq
    cmp eax, 4 ; je .Lw8_pu ; cmp eax, 6 ; je .Lw8_hol ; cmp eax, 7 ; je .Lw8_pu
.Lw8_saw:
    vmovaps ymm8, ymm0 ; call dsp_blep8_v
    vaddps ymm8, ymm8, ymm8 ; vsubps ymm8, ymm8, [rip + v_one] ; vsubps ymm0, ymm8, ymm0 ; ret
.Lw8_tri: call dsp_tri8_half ; vaddps ymm0, ymm0, ymm0 ; ret
.Lw8_sq: vmovaps ymm9, [rip + v_half] ; vmovaps ymm11, ymm9 ; jmp .Lw8_pw
.Lw8_pu: vmovaps ymm9, [rip + v_qtr] ; vmovaps ymm11, [rip + v_one] ; vsubps ymm11, ymm11, ymm9
.Lw8_pw:
    vmovaps ymm8, ymm0 ; vaddps ymm12, ymm0, ymm11 ; vroundps ymm4, ymm12, 9 ; vsubps ymm12, ymm12, ymm4
    call dsp_blep8_v ; vmovaps ymm11, ymm0 ; vmovaps ymm0, ymm12 ; call dsp_blep8_v
    vcmpps ymm4, ymm8, ymm9, 1 ; vmovaps ymm6, [rip + v_one] ; vxorps ymm5, ymm6, [rip + v_sign_mask]
    vblendvps ymm5, ymm5, ymm6, ymm4 ; vaddps ymm5, ymm5, ymm11 ; vsubps ymm0, ymm5, ymm0 ; ret
.Lw8_hol:
    vmovaps ymm8, ymm0 ; call dsp_sin8 ; vmovaps ymm9, ymm0
    vaddps ymm0, ymm8, ymm8 ; call dsp_sin8
    vbroadcastss ymm1, [rbp + DC_040] ; vbroadcastss ymm2, [rbp + DC_080]
    vmulps ymm0, ymm0, ymm1 ; vfmadd231ps ymm0, ymm9, ymm2 ; ret

.Ladaa_f1:
    vandps ymm3, ymm0, [rip + v_abs_mask] ; vcmpps ymm4, ymm3, [rip + v_one], 2
    vmulps ymm1, ymm0, ymm0 ; vmulps ymm2, ymm1, ymm1
    vmulps ymm1, ymm1, [rip + v_half] ; vfnmadd231ps ymm1, ymm2, ymm10
    vmulps ymm2, ymm3, ymm11 ; vsubps ymm2, ymm2, [rip + v_qtr] ; vblendvps ymm2, ymm2, ymm1, ymm4 ; ret

/* In-place symmetric 8-wide ADAA soft-clipper: rdi=&x_prev, rsi=buf, ecx=n, xmm0=drv, xmm3=norm (rbp=dsp_fc+128) */
dsp_adaa_block:
    vbroadcastss ymm6, xmm0 ; vbroadcastss ymm9, xmm3
    vbroadcastss ymm12, [rbp + DC_1_3] ; vaddps ymm11, ymm12, ymm12 ; vmulps ymm10, ymm12, [rip + v_qtr]
    vbroadcastss ymm13, [rbp + DC_002]
    vbroadcastss ymm0, [rdi] ; call .Ladaa_f1 ; vmovaps ymm14, ymm0 ; vmovaps ymm15, ymm2
    xor eax, eax ; shl ecx, 2
.Lab_lp:
    cmp eax, ecx ; jae .Lab_dn
    vmulps ymm0, ymm6, [rsi + rax] ; call .Ladaa_f1
    vperm2f128 ymm3, ymm14, ymm0, 0x21 ; vpalignr ymm3, ymm0, ymm3, 12 ; vmovaps ymm14, ymm0
    vperm2f128 ymm4, ymm15, ymm2, 0x21 ; vpalignr ymm4, ymm2, ymm4, 12 ; vmovaps ymm15, ymm2
    vsubps ymm1, ymm0, ymm3 ; vsubps ymm2, ymm2, ymm4
    vaddps ymm3, ymm0, ymm3 ; vmulps ymm3, ymm3, [rip + v_half]
    vmovaps ymm5, [rip + v_one] ; vminps ymm3, ymm3, ymm5
    vxorps ymm0, ymm5, [rip + v_sign_mask] ; vmaxps ymm3, ymm3, ymm0
    vmulps ymm4, ymm3, ymm3 ; vmulps ymm4, ymm4, ymm12 ; vfnmadd231ps ymm3, ymm3, ymm4
    vandps ymm4, ymm1, [rip + v_abs_mask] ; vcmpps ymm4, ymm4, ymm13, 13 ; vblendvps ymm1, ymm5, ymm1, ymm4
    vrcpps ymm0, ymm1 ; vfnmadd213ps ymm1, ymm0, ymm5 ; vfmadd213ps ymm0, ymm1, ymm0
    vmulps ymm2, ymm2, ymm0 ; vblendvps ymm0, ymm3, ymm2, ymm4
    vmulps ymm0, ymm0, ymm9 ; vmovups [rsi + rax], ymm0
    add eax, 32 ; jmp .Lab_lp
.Lab_dn: vextractf128 xmm0, ymm14, 1 ; vextractps [rdi], xmm0, 3 ; ret

/* ================================================================== */
/* dsp_render_voice(rdi=voice, esi=frames<=96, mult of 32!)            */
/* r14 = rsp + 128 so VR_O2L..VR_OLDRSP are disp8 and VR_PREL is 0!   */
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
.equ VR_PITCH,    -24
.equ VR_LFO,      -20
.equ VR_AMP0,     -16
.equ VR_ASTEP,    -12
.equ VR_OLDRSP,   -8
.equ VR_PREL,     0
.equ VR_PRER,     384
.equ VR_O1L,      768
.equ VR_O1R,      1152
.equ VR_SIZE,     1664

.Ldec_blk:
    vmovss xmm1, [rdi] ; vmulss xmm0, xmm0, xmm10 ; vminss xmm0, xmm0, [rbp + DC_1]
    vfnmadd231ss xmm1, xmm1, xmm0 ; vmaxss xmm0, xmm1, [rbp + DC_0] ; vmovss [rdi], xmm0 ; ret

.Losc8:
    push rax ; vmovss xmm0, [rsi] ; call dsp_phase_ramp8 ; vbroadcastss ymm2, [rsi + 4]
    pop rax ; cmp eax, 5 ; jne .Lo8_g ; mov eax, 2
.Lo8_g: jmp dsp_wave8

/* Unified stereo TPT SVF (reads [r14], writes [r14+VR_O1L]): ecx=0(LP24),1(LP12),2(BP),3(HP),4(Notch),5(Choir-BP-add) */
.Lsvf_lr:
    vunpcklps xmm0, xmm0, xmm1 ; vbroadcastss xmm2, xmm2 ; vbroadcastss xmm12, xmm7
    test ecx, ecx ; jnz .Lsl_1
    vmovlhps xmm0, xmm0, xmm0 ; vbroadcastss xmm3, [rip + fm_ratios + 24] ; vmovlhps xmm2, xmm2, xmm3
.Lsl_1:
    vaddps xmm3, xmm0, xmm2 ; vmovaps xmm4, [rip + v_one] ; vfmadd213ps xmm3, xmm0, xmm4
    vrcpps xmm5, xmm3 ; vfnmadd213ps xmm3, xmm5, xmm4 ; vfmadd213ps xmm5, xmm3, xmm5
    vmulps xmm6, xmm0, xmm5 ; vmulps xmm7, xmm0, xmm6 ; vaddps xmm13, xmm4, xmm4
    vxorps xmm9, xmm9, xmm9 ; vxorps xmm10, xmm10, xmm10 ; vxorps xmm11, xmm11, xmm11
    cmp ecx, 1 ; ja .Lsw2 ; vmovaps xmm11, xmm4 ; jmp .Lswd
.Lsw2: cmp ecx, 2 ; je .Lswb ; cmp ecx, 5 ; je .Lswb
    vmovaps xmm9, xmm4 ; vxorps xmm10, xmm2, [rip + v_sign_mask]
    cmp ecx, 4 ; je .Lswd ; vxorps xmm11, xmm4, [rip + v_sign_mask] ; jmp .Lswd
.Lswb: vmovaps xmm10, xmm12
.Lswd:
    vmovq xmm1, QWORD PTR [rdi] ; vmovq xmm2, QWORD PTR [rdi + 8] ; vxorps xmm8, xmm8, xmm8
    test ecx, ecx ; jnz .Lsl_s
    vmovups xmm1, [rdi] ; vmovups xmm2, [rdi + 16] ; vmovq xmm8, QWORD PTR [r15 + 184 - V_BIAS]
.Lsl_s: xor eax, eax ; lea r8d, [r12*4]
.Lsl_lp:
    cmp eax, r8d ; jae .Lsl_dn
    vmovss xmm0, [r14 + rax] ; vinsertps xmm0, xmm0, [r14 + VR_PRER + rax], 0x10
    test ecx, ecx ; jnz .Lsl_c ; vmovlhps xmm0, xmm0, xmm8
.Lsl_c:
    vmulps xmm4, xmm1, xmm5 ; vmovaps xmm8, xmm2 ; vfmadd231ps xmm8, xmm1, xmm6
    vsubps xmm3, xmm0, xmm2 ; vfmadd231ps xmm4, xmm3, xmm6 ; vfmadd231ps xmm8, xmm3, xmm7
    vfmsub231ps xmm1, xmm4, xmm13 ; vfmsub231ps xmm2, xmm8, xmm13
    vmulps xmm3, xmm0, xmm9 ; vfmadd231ps xmm3, xmm4, xmm10 ; vfmadd231ps xmm3, xmm8, xmm11
    test ecx, ecx ; jnz .Lsl_c2 ; vmovhlps xmm3, xmm3, xmm3 ; jmp .Lsl_st
.Lsl_c2: cmp ecx, 5 ; jne .Lsl_st
    vmovss xmm0, [r14 + VR_O1L + rax] ; vinsertps xmm0, xmm0, [r14 + VR_O1R + rax], 0x10 ; vaddps xmm3, xmm3, xmm0
.Lsl_st: vmovss [r14 + VR_O1L + rax], xmm3 ; vextractps [r14 + VR_O1R + rax], xmm3, 1
    add eax, 4 ; jmp .Lsl_lp
.Lsl_dn:
    test ecx, ecx ; jz .Lsl_d4
    vmovq QWORD PTR [rdi], xmm1 ; vmovq QWORD PTR [rdi + 8], xmm2 ; ret
.Lsl_d4: vmovups [rdi], xmm1 ; vmovups [rdi + 16], xmm2 ; vmovq QWORD PTR [r15 + 184 - V_BIAS], xmm8 ; ret

dsp_render_voice:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov rax, rsp ; and rsp, -32 ; sub rsp, VR_SIZE ; lea r14, [rsp + 128] ; mov [r14 + VR_OLDRSP], rax
    lea r15, [rdi + V_BIAS] ; mov r12d, esi
    lea rbx, [rip + p_base + PO_BIAS] ; lea rbp, [rip + dsp_fc + 128] ; vcvtsi2ss xmm10, xmm10, esi

    vmovss xmm0, [r15 + V_ENV] ; vmovss [r14 + VR_AMP0], xmm0 ; movzx ecx, BYTE PTR [r15 + V_STAGE]
    cmp ecx, 1 ; je .Le_att ; cmp ecx, 2 ; je .Le_dec ; cmp ecx, 4 ; je .Le_rel ; vmovaps xmm1, xmm0 ; jmp .Le_build
.Le_att:
    vmovss xmm1, [rbx + PO_ATT_INC] ; vfmadd213ss xmm1, xmm10, xmm0
    vucomiss xmm1, [rbp + DC_1] ; jb .Le_build ; vmovss xmm1, [rbp + DC_1] ; mov BYTE PTR [r15 + V_STAGE], 2 ; jmp .Le_build
.Le_dec:
    vmovss xmm2, [rbx + PO_SUSTAIN] ; vsubss xmm3, xmm0, xmm2
    vmovss xmm4, [rbx + PO_DEC_COEF] ; vmulss xmm4, xmm4, xmm10 ; vminss xmm4, xmm4, [rbp + DC_1]
    vfnmadd231ss xmm3, xmm3, xmm4 ; vaddss xmm1, xmm2, xmm3
    vandps xmm4, xmm3, [rip + sc_abs] ; vucomiss xmm4, [rbp + DC_0001] ; ja .Le_build
    vmovaps xmm1, xmm2 ; mov BYTE PTR [r15 + V_STAGE], 3 ; jmp .Le_build
.Le_rel:
    lea rdi, [r15 + V_ENV] ; vmovss xmm0, [rbx + PO_REL_COEF] ; call .Ldec_blk ; vmovaps xmm1, xmm0
    vucomiss xmm1, [rbp + DC_0001] ; ja .Le_build
    mov DWORD PTR [r15 + V_ENV], 0 ; mov BYTE PTR [r15 + V_ACTIVE], 0 ; jmp .Lrv_done
.Le_build:
    vmovss [r15 + V_ENV], xmm1 ; add [r15 + V_AGE], r12d

    vmovss xmm0, [r15 + V_LFO_PH] ; vmovss xmm1, [rbx + PO_LFO_INC] ; vfmadd231ss xmm0, xmm1, xmm10
    xor edx, edx ; vucomiss xmm0, [rbp + DC_1] ; jb .Llfo_ok ; vsubss xmm0, xmm0, [rbp + DC_1] ; mov edx, 1
.Llfo_ok:
    vmovss [r15 + V_LFO_PH], xmm0 ; mov eax, [rbx + PO_LFO_SHAPE] ; cmp eax, 4 ; je .Ll_s4
    vbroadcastss ymm0, xmm0 ; vxorps ymm1, ymm1, ymm1 ; vxorps ymm2, ymm2, ymm2 ; call dsp_wave8 ; jmp .Ll_dn
.Ll_s4: test edx, edx ; jz .Ll_sh ; call .Lnext_rng ; vmovss [r15 + V_DRIFT_VAL], xmm0
.Ll_sh: vmovss xmm0, [r15 + V_DRIFT_VAL]
.Ll_dn: vmovss [r14 + VR_LFO], xmm0

    vmovss xmm2, [rbp + DC_1] ; vfmadd231ss xmm2, xmm0, [rbx + PO_VIB] ; vmovss [r14 + VR_PITCH], xmm2

    lea rdi, [r15 + V_FENV] ; vmovss xmm0, [rbx + PO_FENV_COEF] ; call .Ldec_blk
    lea rdi, [r15 + V_TENV] ; vmovss xmm0, [rbx + PO_TRANS_COEF] ; call .Ldec_blk

    vmovss xmm7, [rbp + DC_1] ; vmovaps xmm9, xmm7
    vmovss xmm5, [r15 + V_PLUCK] ; cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; je .Ldo_arp
    vmovss xmm0, [rbx + PO_PLUCK_COEF] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lplk_dn
    lea rdi, [r15 + V_PLUCK] ; call .Ldec_blk ; vmovss xmm2, [rbp + DC_040] ; jmp .Lplk_bl
.Ldo_arp:
    vmovss xmm4, [r15 + V_AUX] ; vmovss xmm2, [rbx + PO_ARP_INC] ; vfmadd231ss xmm4, xmm2, xmm10
    vucomiss xmm4, [rbp + DC_1] ; jb .Larp_nw
    vsubss xmm4, xmm4, [rbp + DC_1] ; cmp BYTE PTR [r15 + V_GATE], 0 ; je .Larp_nw
    vmovss xmm0, [rbp + DC_1] ; vmovss [r15 + V_PLUCK], xmm0 ; jmp .Larp_st
.Larp_nw: lea rdi, [r15 + V_PLUCK] ; vmovss xmm0, [rbp + DC_ARPD] ; call .Ldec_blk
.Larp_st: vmovss [r15 + V_AUX], xmm4 ; vmovss xmm2, [rbp + DC_030]
.Lplk_bl:
    vmovss xmm3, [rbp + DC_1] ; vsubss xmm3, xmm3, xmm2
    vmovaps xmm7, xmm2 ; vfmadd231ss xmm7, xmm5, xmm3
    vmovaps xmm9, xmm2 ; vfmadd231ss xmm9, xmm0, xmm3
.Lplk_dn:
    vmovss xmm0, [r15 + V_VEL] ; vmulss xmm0, xmm0, [rbx + PO_VOICE_G]
    vmovss xmm1, [r14 + VR_AMP0] ; vmulss xmm1, xmm1, xmm0 ; vmulss xmm1, xmm1, xmm7
    vmovss xmm2, [r15 + V_ENV]   ; vmulss xmm2, xmm2, xmm0 ; vmulss xmm2, xmm2, xmm9
    vmovss [r14 + VR_AMP0], xmm1 ; vsubss xmm3, xmm2, xmm1
    vdivss xmm3, xmm3, xmm10 ; vmovss [r14 + VR_ASTEP], xmm3

    /* 4-wide vectorized [dt1, dt2, dtcl, dtcr] and NR reciprocals [idt1..idtcr] */
    vmovq xmm0, QWORD PTR [r15 + V_INC1] ; vbroadcastss xmm2, xmm0
    vmovq xmm3, QWORD PTR [rbx + PO_COMPL_RAT] ; vmulps xmm3, xmm3, xmm2 ; vmovlhps xmm0, xmm0, xmm3
    vbroadcastss xmm1, [r14 + VR_PITCH] ; vmulps xmm0, xmm0, xmm1
    vrcpps xmm1, xmm0 ; vmovaps xmm2, [rip + v_one] ; vmovaps xmm3, xmm0
    vfnmadd213ps xmm3, xmm1, xmm2 ; vfmadd213ps xmm3, xmm1, xmm1
    vunpcklps xmm4, xmm0, xmm3 ; vmovups [r14 + VR_DT1], xmm4
    vunpckhps xmm4, xmm0, xmm3 ; vmovups [r14 + VR_DTCL], xmm4

    vmovss xmm0, [r15 + V_FENV] ; vmulss xmm0, xmm0, [rbx + PO_FENV_AMT]
    vmovss xmm1, [r14 + VR_LFO] ; vfmadd231ss xmm0, xmm1, [rbx + PO_LFO_FLT]
    cmp DWORD PTR [rbx + PO_TEXTURE], 12 ; jne .Lf_na
    vaddss xmm0, xmm0, [r15 + V_PLUCK]
.Lf_na:
    vmaxss xmm0, xmm0, [rbp + DC_N4] ; vminss xmm0, xmm0, [rbp + DC_4] ; call dsp_exp2
    vmovq xmm1, QWORD PTR [r15 + V_G_LR] ; vxorps xmm2, xmm2, xmm2 ; vinsertps xmm2, xmm2, [rbp + DC_005], 0x10
    vaddps xmm1, xmm1, xmm2 ; vbroadcastss xmm0, xmm0 ; vmulps xmm1, xmm1, xmm0
    vbroadcastss xmm2, [rbp + DC_0001] ; vmaxps xmm1, xmm1, xmm2
    vbroadcastss xmm2, [rbp + DC_350]  ; vminps xmm1, xmm1, xmm2 ; vmovq QWORD PTR [r14 + VR_GL], xmm1

    xor r13d, r13d ; vmovss xmm10, [rbp + DC_8]
.Lrv_sub:
    cmp r13d, r12d ; jae .Lrv_filt

    lea rdi, [r15 + V_PH1] ; vmovss xmm0, [r14 + VR_DT1] ; call dsp_phase_ramp8
    vmovaps [r14 + VR_PH1_8], ymm0 ; mov eax, [rbx + PO_WAVE1]
    cmp eax, 5 ; jne .Lo1_gen ; cmp DWORD PTR [rbx + PO_ENGINE], 2 ; jne .Lo1_ss ; mov eax, 2
.Lo1_gen:
    vbroadcastss ymm2, [r14 + VR_IDT1] ; call dsp_wave8
    vmovaps [r14 + VR_O1L + r13*4], ymm0 ; vmovaps [r14 + VR_O1R + r13*4], ymm0 ; jmp .Lo1_dn
.Lo1_ss:
    vbroadcastss ymm8, [r14 + VR_DT1] ; vmulps ymm8, ymm8, [rip + p_ss_ratios]
    vmovaps ymm5, [rip + v_one] ; vrcpps ymm9, ymm8 ; vmovaps ymm6, ymm8
    vfnmadd213ps ymm6, ymm9, ymm5 ; vfmadd213ps ymm9, ymm6, ymm9
    vmovaps ymm11, [r15 + V_AUX] ; xor ecx, ecx
.Lss_lp:
    vaddps ymm11, ymm11, ymm8 ; vroundps ymm3, ymm11, 9 ; vsubps ymm11, ymm11, ymm3
    vmovaps ymm0, ymm11 ; vmovaps ymm1, ymm8 ; vmovaps ymm2, ymm9 ; call dsp_blep8_v
    vaddps ymm3, ymm11, ymm11 ; vsubps ymm3, ymm3, [rip + v_one] ; vsubps ymm3, ymm3, ymm0 ; lea eax, [r13 + rcx]
    vmulps ymm4, ymm3, [rip + v_ss_gl] ; call .Lhsum8 ; vmovss [r14 + VR_O1L + rax*4], xmm4
    vmulps ymm4, ymm3, [rip + v_ss_gr] ; call .Lhsum8 ; vmovss [r14 + VR_O1R + rax*4], xmm4
    inc ecx ; cmp ecx, 8 ; jb .Lss_lp ; vmovaps [r15 + V_AUX], ymm11
.Lo1_dn:

    mov eax, 0x1A ; mov ecx, [rbx + PO_ENGINE] ; bt eax, ecx ; jnc .Lcmp_dn
    cmp DWORD PTR [rbx + PO_WAVE1], 5 ; je .Lcmp_dn ; xor r8d, r8d
.Lcmp_l:
    lea rdi, [r15 + V_PH3 + r8*4] ; lea rsi, [r14 + VR_DTCL + r8*8] ; mov eax, [rbx + PO_WAVE1] ; call .Losc8
    imul r9d, r8d, 384 ; lea r9, [r14 + r9 + VR_O1L] ; lea r9, [r9 + r13*4]
    vbroadcastss ymm1, [rbp + DC_080] ; vmulps ymm1, ymm1, [r9]
    vbroadcastss ymm2, [rbx + PO_COMP_SIDE] ; vfmadd231ps ymm1, ymm0, ymm2 ; vmovaps [r9], ymm1
    inc r8d ; cmp r8d, 2 ; jb .Lcmp_l
.Lcmp_dn:

    mov edx, [rbx + PO_OV_CNT] ; test edx, edx ; jz .Lov_dn
    mov r8d, [rbx + PO_OV_FLAGS] ; vmovss xmm11, [rbp + DC_1]
    test r8d, 2 ; jz .Lov_f1 ; vmovss xmm11, [r15 + V_FENV] ; jmp .Lov_f2
.Lov_f1: test r8d, 4 ; jz .Lov_f2 ; vmovss xmm11, [r15 + V_TENV]
.Lov_f2: vucomiss xmm11, [rbp + DC_0001] ; jbe .Lov_dn
    vxorps ymm8, ymm8, ymm8 ; xor ecx, ecx
.Lov_lp:
    vbroadcastss ymm0, [rbx + PO_OV_RAT + rcx*4] ; vmulps ymm0, ymm0, [r14 + VR_PH1_8] ; call dsp_sin8
    vmovss xmm1, [rbx + PO_OV_G + rcx*4] ; vmulss xmm1, xmm1, xmm11
    vbroadcastss ymm1, xmm1 ; vfmadd231ps ymm8, ymm0, ymm1
    inc ecx ; cmp ecx, edx ; jb .Lov_lp
    vaddps ymm0, ymm8, [r14 + VR_O1L + r13*4] ; vmovaps [r14 + VR_O1L + r13*4], ymm0
    vaddps ymm0, ymm8, [r14 + VR_O1R + r13*4] ; vmovaps [r14 + VR_O1R + r13*4], ymm0
.Lov_dn:

    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; je .Lo2_run
    vmovss xmm0, [rbx + PO_OSC2_G] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lo2_sk
.Lo2_run:
    lea rdi, [r15 + V_PH2] ; lea rsi, [r14 + VR_DT2] ; mov eax, [rbx + PO_WAVE2] ; call .Losc8 ; jmp .Lo2_st
.Lo2_sk: vxorps ymm0, ymm0, ymm0
.Lo2_st: vmovaps [r14 + VR_O2L], ymm0

    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; jne .Lno_fm
    vmovss xmm1, [r15 + V_FENV] ; vmovss xmm2, [rbp + DC_1] ; vsubss xmm2, xmm2, xmm1 ; vfmadd231ss xmm1, xmm2, [rbp + DC_012]
    vmovss xmm3, [r15 + V_VEL]  ; vmovss xmm4, [rbp + DC_HALF] ; vfmadd231ss xmm4, xmm3, xmm4
    vmulss xmm2, xmm1, xmm4 ; vmulss xmm2, xmm2, [rbx + PO_FM_IDX] ; vbroadcastss ymm2, xmm2
    vmovaps ymm0, [r14 + VR_PH1_8] ; vfmadd231ps ymm0, ymm2, [r14 + VR_O2L]
    vmovaps ymm8, ymm0 ; call dsp_sin8 ; vmovaps [r14 + VR_O1L + r13*4], ymm0
    vbroadcastss ymm1, [rbp + DC_005] ; vaddps ymm0, ymm8, ymm1 ; call dsp_sin8 ; vmovaps [r14 + VR_O1R + r13*4], ymm0
    vxorps ymm0, ymm0, ymm0 ; vmovaps [r14 + VR_O2L], ymm0
.Lno_fm:

    vbroadcastss ymm2, [rbx + PO_OSC1_G] ; vbroadcastss ymm3, [rbx + PO_OSC2_G] ; vmovaps ymm6, [r14 + VR_O2L]
    vmulps ymm0, ymm2, [r14 + VR_O1L + r13*4] ; vfmadd231ps ymm0, ymm3, ymm6 ; vmovaps [r14 + r13*4], ymm0
    vmulps ymm1, ymm2, [r14 + VR_O1R + r13*4] ; vfmadd231ps ymm1, ymm3, ymm6 ; vmovaps [r14 + VR_PRER + r13*4], ymm1
    vmovss xmm0, [rbx + PO_SUB_G] ; vucomiss xmm0, [rbp + DC_0] ; jbe .Lno_sb
    vmovss xmm0, [r14 + VR_DT1] ; vmulss xmm0, xmm0, [rbp + DC_HALF]
    lea rdi, [r15 + V_PH_SUB] ; call dsp_sin_ramp8 ; vbroadcastss ymm1, [rbx + PO_SUB_G]
    vmovaps ymm2, [r14 + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovaps [r14 + r13*4], ymm2
    vmovaps ymm2, [r14 + VR_PRER + r13*4] ; vfmadd231ps ymm2, ymm0, ymm1 ; vmovaps [r14 + VR_PRER + r13*4], ymm2
.Lno_sb:

    vmovss xmm0, [rbx + PO_TRANS_G] ; vmulss xmm0, xmm0, [r15 + V_TENV]
    vmovss xmm1, [rbx + PO_NOISE_G] ; vmaxss xmm2, xmm0, xmm1 ; vucomiss xmm2, [rbp + DC_0001] ; jbe .Lno_nt
    vmovss xmm3, [rbp + DC_030] ; vmovss xmm4, [r15 + V_VEL] ; vfmadd231ss xmm3, xmm4, [rbp + DC_070] ; vmulss xmm0, xmm0, xmm3
    vaddss xmm0, xmm0, xmm1 ; vbroadcastss ymm4, xmm0
    mov eax, [r15 + V_RNG] ; imul eax, eax, 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    vmovd xmm2, eax ; vpbroadcastd ymm2, xmm2 ; vpxor ymm2, ymm2, [rip + v_lcg_s]
    vbroadcastss ymm5, [rip + fc_inv24] ; vmovaps ymm6, [rip + v_one]
    mov r8d, [rbx + PO_TEXTURE] ; cmp r8d, 8 ; je .Lnt_sf ; test r8d, r8d ; jnz .Lnt_fw
.Lnt_sf: vmulps ymm4, ymm4, [rip + v_half]
.Lnt_fw: lea rdi, [r14 + r13*4] ; call .Lnt_ch ; lea rdi, [r14 + VR_PRER + r13*4] ; call .Lnt_ch
.Lno_nt: add r13d, 8 ; jmp .Lrv_sub

.Lrv_filt:
    mov ecx, [rbx + PO_FTYPE]
    vmovss xmm0, [r14 + VR_GL] ; vmovss xmm1, [r14 + VR_GR] ; vmovss xmm2, [rbx + PO_RES_K] ; vmovaps xmm7, xmm2
    lea rdi, [r15 + V_SVF1] ; call .Lsvf_lr
    cmp DWORD PTR [rbx + PO_ENGINE], 3 ; jne .Lno_bd
    vmovss xmm0, [r14 + VR_LFO] ; vmulss xmm0, xmm0, [rbp + DC_030] ; vmovss [r14 + VR_O2L], xmm0 ; xor r13d, r13d
.Lch_lp:
    imul eax, r13d, 3 ; lea r8, [rip + choir_tbl] ; add r8, rax
    vmovss xmm0, [r14 + VR_O2L] ; vxorps xmm1, xmm0, [rip + v_sign_mask] ; vmovss [r14 + VR_O2L], xmm1
    vaddss xmm0, xmm0, [rbp + DC_1] ; vmulss xmm0, xmm0, [rbx + PO_FORM1_G + r13*4] ; vmulss xmm1, xmm0, [rbp + DC_104]
    movzx eax, BYTE PTR [r8 + 1] ; vcvtsi2ss xmm2, xmm2, eax ; vmulss xmm2, xmm2, [rbp + DC_01]
    movzx eax, BYTE PTR [r8 + 2] ; vcvtsi2ss xmm7, xmm7, eax ; vmulss xmm7, xmm7, [rbp + DC_01]
    movzx eax, BYTE PTR [r8] ; lea rdi, [r15 + rax - V_BIAS]
    mov ecx, 5 ; call .Lsvf_lr ; inc r13d ; cmp r13d, 2 ; jb .Lch_lp
.Lno_bd:

    xor r13d, r13d
.Ladaa_c:
    lea rdi, [r15 + V_ADAA_X + r13*4] ; imul eax, r13d, 384 ; lea rsi, [r14 + VR_O1L + rax]
    mov ecx, r12d ; vmovss xmm0, [rbx + PO_DRV_G] ; vmovss xmm3, [rbx + PO_DRV_NORM]
    call dsp_adaa_block ; inc r13d ; cmp r13d, 2 ; jb .Ladaa_c

    lea rbx, [rip + mix_buf] ; vmovss xmm10, [r14 + VR_AMP0] ; vmovss xmm11, [r14 + VR_ASTEP]
    vbroadcastss ymm4, [r15 + V_PAN_LR] ; vbroadcastss ymm5, [r15 + V_PAN_LR + 4] ; xor eax, eax ; lea ecx, [r12*4]
.Lmix_b:
    cmp eax, ecx ; jae .Lrv_done
    vbroadcastss ymm12, xmm10 ; vbroadcastss ymm13, xmm11
    vfmadd231ps ymm12, ymm13, [rip + v_ramp07] ; vfmadd231ss xmm10, xmm11, [rbp + DC_8]
    vmulps ymm13, ymm12, [r14 + VR_O1L + rax] ; vmulps ymm13, ymm13, ymm4
    vmulps ymm0,  ymm12, [r14 + VR_O1R + rax] ; vmulps ymm0,  ymm0,  ymm5
    vaddps ymm1, ymm13, [rbx + rax]       ; vmovaps [rbx + rax], ymm1
    vaddps ymm1, ymm0,  [rbx + 384 + rax] ; vmovaps [rbx + 384 + rax], ymm1
    add eax, 32 ; jmp .Lmix_b
.Lrv_done: mov rsp, [r14 + VR_OLDRSP] ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.Lnext_rng:
    imul eax, [r15 + V_RNG], 1664525 ; add eax, 1013904223 ; mov [r15 + V_RNG], eax
    shr eax, 8 ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rip + fc_inv24] ; vsubss xmm0, xmm0, [rbp + DC_1] ; ret
.Lhsum8: vextractf128 xmm5, ymm4, 1 ; vaddps xmm4, xmm4, xmm5 ; vhaddps xmm4, xmm4, xmm4 ; vhaddps xmm4, xmm4, xmm4 ; ret
.Lnt_ch:
    vpmulld ymm2, ymm2, [rip + v_lcg_m] ; vpaddd ymm2, ymm2, [rip + v_lcg_a]
    vpsrld ymm3, ymm2, 8 ; vcvtdq2ps ymm3, ymm3 ; vfmsub213ps ymm3, ymm5, ymm6
    vmovaps ymm7, [rdi] ; vfmadd231ps ymm7, ymm3, ymm4 ; vmovaps [rdi], ymm7 ; ret

.Leng_mac:
    movzx edx, BYTE PTR [r14 + rax] ; vcvtsi2ss xmm0, xmm0, edx
    movzx edx, BYTE PTR [r14 + rax + 8] ; vcvtsi2ss xmm2, xmm2, edx
    vfmadd231ss xmm0, xmm2, xmm1 ; vmulss xmm0, xmm0, [rbp + DC_01] ; ret
.Lpr_f: movzx eax, BYTE PTR [r12 + rax] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I255] ; ret
.Ltc_coef: vmulss xmm0, xmm0, xmm0 ; vfmadd213ss xmm0, xmm2, xmm1
.Ltc_tau:  vdivss xmm0, xmm0, [rip + fc_inv48000] ; vaddss xmm0, xmm0, xmm3 ; vdivss xmm0, xmm3, xmm0 ; ret
.Lepm:
    vmovaps xmm6, xmm0 ; call dsp_exp2 ; vmovss [rdi], xmm0
    vxorps xmm0, xmm6, [rip + v_sign_mask] ; call dsp_exp2 ; vmovss [rdi + 4], xmm0 ; ret

/* ================================================================== */
/* Public DSP API                                                      */
/* ================================================================== */
.globl dsp_note_off
dsp_note_off:
    lea rcx, [rip + dsp_voices] ; mov r8d, 16
.Lno_lp: cmp BYTE PTR [rcx], 0 ; je .Lno_nx ; cmp BYTE PTR [rcx + 2], 0 ; je .Lno_nx
    test edi, edi ; jz .Lno_kl ; movzx eax, BYTE PTR [rcx + 3] ; cmp eax, edi ; jne .Lno_nx
.Lno_kl: mov BYTE PTR [rcx + 2], 0 ; mov BYTE PTR [rcx + 1], 4
.Lno_nx: add rcx, V_SIZE ; dec r8d ; jnz .Lno_lp ; xor eax, eax ; ret

.globl dsp_note_on
dsp_note_on:
    push rbp ; push rbx ; push r13 ; push r14 ; push r15
    mov r14d, edx ; mov eax, esi ; xor ecx, ecx ; mov edx, 127 ; call io_clamp ; mov r13d, eax
    mov eax, r14d ; inc ecx ; call io_clamp ; mov r14d, eax
    lea rbx, [rip + p_base + PO_BIAS] ; lea rbp, [rip + dsp_fc + 128]
    lea r9, [rip + dsp_voices] ; mov r8, r9 ; mov r10d, 16 ; vmovss xmm1, [rbp + DC_10]
.Lon_sc:
    cmp BYTE PTR [r9], 0 ; je .Lon_pk
    vmovss xmm2, [rbp + DC_2] ; cmp BYTE PTR [r9 + 2], 0 ; je .Lon_cm ; vaddss xmm2, xmm2, xmm2
.Lon_cm: vaddss xmm2, xmm2, [r9 + 12] ; vucomiss xmm2, xmm1 ; jae .Lon_nx ; vmovaps xmm1, xmm2 ; mov r8, r9
.Lon_nx: add r9, V_SIZE ; dec r10d ; jnz .Lon_sc ; jmp .Lon_go
.Lon_pk: mov r8, r9
.Lon_go:
    mov rdi, r8 ; lea r15, [r8 + V_BIAS] ; xor eax, eax ; mov ecx, V_SIZE / 8 ; rep stosq
    mov DWORD PTR [r15 + V_ACTIVE], 0x00010101 ; mov [r15 + V_NOTE], r13b
    mov eax, [rip + dsp_rng] ; imul eax, eax, 1664525 ; add eax, 1013904223 ; or eax, 1 ; mov [r15 + V_RNG], eax ; xor ecx, ecx
.Lon_rp:
    imul eax, eax, 1664525 ; add eax, 1013904223 ; mov edx, eax ; shr edx, 16 ; and edx, 255
    vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rbp + DC_I255]
    cmp ecx, 4 ; jae .Lon_r2 ; vmovss [r15 + V_PH1 + rcx*4], xmm0 ; jmp .Lon_rn
.Lon_r2: lea edx, [rcx - 4] ; vmovss [r15 + V_AUX + rdx*4], xmm0
.Lon_rn: inc ecx ; cmp ecx, 11 ; jb .Lon_rp ; mov [rip + dsp_rng], eax
    cmp DWORD PTR [rbx + PO_ENGINE], 2 ; jne .Lon_pd
    mov QWORD PTR [r15 + V_PH1], 0 ; mov DWORD PTR [r15 + V_PH3], 0
.Lon_pd:
    lea eax, [r14 + r14] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I255] ; vmovss [r15 + V_VEL], xmm0
    vbroadcastss xmm0, [rbp + DC_1] ; vmovups [r15 + V_FENV], xmm0

    lea eax, [r13 - 69] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_1_12] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_440] ; vmulss xmm0, xmm0, [rip + fc_inv48000]
    vmulss xmm1, xmm0, [rbx + PO_OSC1_RAT] ; vmovss [r15 + V_INC1], xmm1
    vmulss xmm1, xmm0, [rbx + PO_OSC2_RAT] ; vmovss [r15 + V_INC2], xmm1

    lea eax, [r13 - 60] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_1_12] ; vmulss xmm0, xmm0, [rbp + DC_030]
    call dsp_exp2 ; vmulss xmm0, xmm0, [rbx + PO_CUTOFF_HZ]
    vmaxss xmm0, xmm0, [rbp + DC_30] ; vminss xmm0, xmm0, [rbp + DC_19K]
    vmulss xmm0, xmm0, [rip + fc_pi_48k] ; call dsp_tan_x
    vmaxss xmm0, xmm0, [rbp + DC_0001] ; vminss xmm0, xmm0, [rbp + DC_350]
    vmovss [r15 + V_G_LR], xmm0 ; vmulss xmm0, xmm0, [rbp + DC_104] ; vmovss [r15 + V_G_LR + 4], xmm0

    lea eax, [r13 - 64] ; mov ecx, -32 ; mov edx, 32 ; call io_clamp
    vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_I32] ; vmulss xmm0, xmm0, [rbx + PO_PAN_WIDTH]
    vmovss xmm1, [rbp + DC_1] ; vsubss xmm2, xmm1, xmm0 ; vaddss xmm1, xmm1, xmm0
    vmovss [r15 + V_PAN_LR], xmm2 ; vmovss [r15 + V_PAN_LR + 4], xmm1
    mov DWORD PTR [rip + dsp_tail], 120000 ; pop r15 ; pop r14 ; pop r13 ; pop rbx ; pop rbp ; xor eax, eax ; ret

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
    cmp QWORD PTR [rip + dsp_preset], 0 ; je .Lrb_sil ; xor r14d, r14d
.Lrb_ch:
    mov r15d, r13d ; sub r15d, r14d ; cmp r15d, MIX_BUF_FRAMES ; jle .Lrb_c1 ; mov r15d, MIX_BUF_FRAMES
.Lrb_c1:
    lea ebp, [r15 + 31] ; and ebp, -32
    lea rdi, [rip + mix_buf] ; xor eax, eax ; mov ecx, MIX_BUF_FRAMES * 2 ; rep stosd
    lea rbx, [rip + dsp_voices] ; xor eax, eax ; mov [rsp], eax ; mov DWORD PTR [rsp + 4], 16
.Lrb_vl:
    cmp BYTE PTR [rbx], 0 ; je .Lrb_vn
    mov DWORD PTR [rsp], 1 ; mov rdi, rbx ; mov esi, ebp ; call dsp_render_voice
    mov DWORD PTR [rip + dsp_tail], 120000
.Lrb_vn: add rbx, V_SIZE ; dec DWORD PTR [rsp + 4] ; jnz .Lrb_vl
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
    lea rsi, [rip + dsp_f16] ; lea rdi, [rip + dsp_vfc] ; mov ecx, 9 ; call dsp_f16_unpack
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
    mov DWORD PTR [rip + dsp_tail], 0
    movzx eax, WORD PTR [r12 + PR_NAME_ID] ; imul eax, eax, 2654435761 ; add eax, 0x1234567 ; or eax, 1 ; mov [rip + dsp_rng], eax
    mov rdi, r12 ; call dsp_apply_params ; mov rdi, r12 ; call dsp_fx_init
    vzeroupper ; add rsp, 8 ; pop r12 ; pop rbx ; xor eax, eax ; ret
.globl dsp_f16_unpack
dsp_f16_unpack: vcvtph2ps ymm0, XMMWORD PTR [rsi] ; vmovaps [rdi], ymm0 ; add rsi, 16 ; add rdi, 32 ; dec ecx ; jnz dsp_f16_unpack ; ret
.Li_bc: vbroadcastss ymm0, [rsi] ; vmovaps [rdi], ymm0 ; add rsi, 4 ; add rdi, 32 ; dec ecx ; jnz .Li_bc ; ret

.globl dsp_set_macros
dsp_set_macros:
    push r12 ; xor eax, eax ; test rdi, rdi ; jz .Lsm_s ; mov rax, [rdi]
.Lsm_s: mov [rip + dsp_macro_offs], rax
    lea rdi, [rip + dsp_macro_offs] ; call dsp_fx_set_macros
    mov r12, [rip + dsp_preset] ; test r12, r12 ; jz .Lsm_r
    mov rdi, r12 ; call dsp_apply_params ; mov rdi, r12 ; call dsp_fx_update_live
.Lsm_r: vzeroupper ; pop r12 ; xor eax, eax ; ret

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

    mov rdi, r12 ; lea rsi, [rip + dsp_par_tbl] ; lea rdx, [rsp + 32] ; mov rcx, rsp
    lea r8, [rip + dsp_macro_offs] ; call dsp_par_eval

    mov eax, [rsp + 32] ; mov [rbx + PO_PAN_WIDTH], eax
    mov eax, [rbx + PO_CAT] ; lea rcx, [rip + cat_form1_b] ; movzx edx, BYTE PTR [rcx + rax]
    vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rbp + DC_001] ; vmovss [rbx + PO_FORM1_G], xmm0
    add edx, 34 ; vcvtsi2ss xmm0, xmm0, edx ; vmulss xmm0, xmm0, [rbp + DC_001] ; vmovss [rbx + PO_FORM2_G], xmm0

    mov eax, PR_MIX ; call .Lpr_f ; vmovaps xmm7, xmm0
    lea r14, [rip + eng_tbl] ; add r14, r13
    movzx eax, BYTE PTR [r14]      ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_01] ; vmovss [rbx + PO_OSC1_G], xmm0
    mov eax, 8  ; vmovaps xmm1, xmm7     ; call .Leng_mac ; vmovss [rbx + PO_OSC2_G], xmm0
    movzx eax, BYTE PTR [r14 + 24] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_005] ; vmovss [rbx + PO_TRANS_G], xmm0
    mov eax, 40 ; vmovss xmm1, [rsp + 36] ; call .Leng_mac ; vminss xmm0, xmm0, [rbp + DC_080] ; vmovss [rbx + PO_SUB_G], xmm0
    mov eax, 56 ; vmovss xmm1, [rsp + 40] ; call .Leng_mac ; vmovss [rbx + PO_NOISE_G], xmm0

    vmovss xmm0, [rsp + 44] ; vmulss xmm0, xmm0, [rbp + DC_D1]
    vaddss xmm1, xmm0, xmm0 ; vmovss [rbx + PO_DET], xmm1
    vxorps xmm0, xmm0, [rip + v_sign_mask] ; lea rdi, [rbx + PO_OSC1_RAT] ; call .Lepm
    vmovss xmm0, [rbx + PO_DET] ; vmovss xmm1, [rbp + DC_070] ; vmovss xmm3, [rbp + DC_040]
    cmp r13d, 4 ; jne .La_nc4 ; vmovss xmm1, [rbp + DC_030] ; vmovaps xmm3, xmm1
.La_nc4:
    vmulss xmm0, xmm0, xmm1 ; lea rdi, [rbx + PO_COMPL_RAT] ; call .Lepm
    vmovss [rbx + PO_COMP_SIDE], xmm3

    mov eax, PR_CUTOFF ; call .Lpr_f ; vmovss xmm1, [rbp + DC_864] ; vaddss xmm1, xmm1, [rbp + DC_070] ; vmulss xmm0, xmm0, xmm1
    vmovss xmm1, [rsp] ; vfnmadd231ss xmm0, xmm1, [rbp + DC_2]
    vmovss xmm1, [rsp + 4] ; vfmadd231ss xmm0, xmm1, [rbp + DC_080] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_30] ; movzx eax, BYTE PTR [r14 + 32] ; vcvtsi2ss xmm1, xmm1, eax
    vmulss xmm0, xmm0, xmm1 ; vmulss xmm0, xmm0, [rbp + DC_05]
    vmaxss xmm0, xmm0, [rbp + DC_30] ; vminss xmm0, xmm0, [rbp + DC_19K] ; vmovss [rbx + PO_CUTOFF_HZ], xmm0

    vmovss xmm0, [rsp + 52] ; vmulss xmm0, xmm0, xmm0 ; vmovss xmm1, [rbp + DC_070] ; vfmadd231ss xmm1, xmm0, [rbp + DC_18]
    vmovss xmm0, [rbp + DC_1] ; vdivss xmm0, xmm0, xmm1 ; vmovss [rbx + PO_RES_K], xmm0
    vmovss xmm0, [rsp + 56] ; vmovss [rbx + PO_DRV_G], xmm0 ; call dsp_drv_norm ; vmovss [rbx + PO_DRV_NORM], xmm0

    vmovss xmm0, [rsp + 60] ; vmovss xmm1, [rbp + DC_002] ; vmovss xmm2, [rbp + DC_8] ; vmovss xmm3, [rbp + DC_1] ; call .Ltc_coef ; vmovss [rbx + PO_ATT_INC], xmm0
    mov eax, PR_DECAY ; call .Lpr_f ; vmovaps xmm8, xmm0
    vmovss xmm1, [rbp + DC_01] ; vmovss xmm2, [rbp + DC_6] ; vmovss xmm3, [rbp + DC_45] ; call .Ltc_coef ; vmovss [rbx + PO_DEC_COEF], xmm0
    mov eax, PR_SUSTAIN ; call .Lpr_f ; vmovss [rbx + PO_SUSTAIN], xmm0
    vmovss xmm0, [rsp + 64] ; vmovss xmm1, [rbp + DC_01] ; vmovss xmm2, [rbp + DC_10] ; vmovss xmm3, [rbp + DC_5] ; call .Ltc_coef ; vmovss [rbx + PO_REL_COEF], xmm0

    vmovss xmm0, [rsp + 68] ; vmulss xmm0, xmm0, [rbp + DC_864] ; call dsp_exp2
    vmulss xmm0, xmm0, [rbp + DC_05] ; vmulss xmm0, xmm0, [rip + fc_inv48000] ; vmovss [rbx + PO_LFO_INC], xmm0
    vmovss xmm0, [rbp + DC_250] ; vmovss xmm1, [rsp + 68] ; vfmadd231ss xmm0, xmm1, [rbp + DC_4]
    vmulss xmm0, xmm0, [rip + fc_inv48000] ; vmovss [rbx + PO_ARP_INC], xmm0
    vmovss xmm0, [rsp + 72]
    vmulss xmm1, xmm0, [rbp + DC_120] ; vmovss [rbx + PO_LFO_FLT], xmm1
    vmulss xmm1, xmm1, [rbp + DC_01]  ; vmovss [rbx + PO_VIB], xmm1

    lea rcx, [rip + engine_trim] ; mov eax, [rcx + r13*4] ; mov [rbx + PO_VOICE_G], eax
    lea rcx, [rip + trans_coef_b] ; movzx eax, BYTE PTR [rcx + r13] ; vcvtsi2ss xmm0, xmm0, eax ; vmulss xmm0, xmm0, [rbp + DC_0001] ; vmovss [rbx + PO_TRANS_COEF], xmm0

    vxorps xmm0, xmm0, xmm0 ; cmp r13d, 4 ; je .La_plk ; cmp r13d, 2 ; jne .La_ps
.La_plk:
    vmulss xmm1, xmm8, xmm8 ; vmovss xmm0, [rbp + DC_01] ; vfmadd231ss xmm0, xmm1, [rbp + DC_6]
    vmulss xmm0, xmm0, [rbp + DC_250] ; vmaxss xmm0, xmm0, [rbp + DC_120] ; vminss xmm0, xmm0, [rbp + DC_8]
    vmovss xmm3, [rbp + DC_5] ; call .Ltc_tau
.La_ps: vmovss [rbx + PO_PLUCK_COEF], xmm0

    vmovss xmm0, [rsp + 80] ; vmulss xmm0, xmm0, [rbp + DC_3] ; vmovss [rbx + PO_FENV_AMT], xmm0
    vmovss xmm0, [rsp + 76] ; vmovss xmm1, [rbp + DC_01] ; vmovss xmm2, [rbp + DC_250] ; vmovss xmm3, [rbp + DC_5] ; call .Ltc_coef ; vmovss [rbx + PO_FENV_COEF], xmm0

    mov DWORD PTR [rbx + PO_FM_IDX], 0
    cmp r13d, 2 ; jne .Le_dn
    vmovss xmm0, [rbp + DC_012] ; vmovss xmm1, [rbp + DC_1] ; vaddss xmm1, xmm1, [rbp + DC_012]
    vfmadd231ss xmm0, xmm1, xmm7 ; vmovss [rbx + PO_FM_IDX], xmm0
    mov eax, [rbx + PO_WAVE2] ; lea rcx, [rip + fm_ratios] ; mov eax, [rcx + rax*4] ; mov [rbx + PO_OSC2_RAT], eax
    mov eax, [rbp + DC_1] ; mov [rbx + PO_OSC1_RAT], eax
.Le_dn:
    xor ecx, ecx
.La_ss:
    lea r8, [rip + v_ss_det] ; vmovss xmm0, [r8 + rcx*4] ; vmulss xmm0, xmm0, [rbx + PO_DET]
    call dsp_exp2 ; lea r8, [rip + p_ss_ratios] ; vmovss [r8 + rcx*4], xmm0 ; inc ecx ; cmp ecx, 8 ; jb .La_ss

    mov QWORD PTR [rbx + PO_OV_CNT], 0 ; mov edx, [rbx + PO_TEXTURE]
    cmp r13d, 6 ; jne .Lov_f
    movzx eax, BYTE PTR [r12 + PR_CUTOFF] ; movzx ecx, BYTE PTR [r12 + PR_DRIVE] ; add eax, ecx ; shr eax, 1
    vcvtsi2ss xmm2, xmm2, eax ; vmulss xmm2, xmm2, [rbp + DC_I255] ; lea r8, [rip + draw_tbl] ; xor ecx, ecx
.Ldr_l: movzx eax, BYTE PTR [r8 + rcx*2] ; vcvtsi2ss xmm0, xmm0, eax ; movzx eax, BYTE PTR [r8 + rcx*2 + 1] ; vcvtsi2ss xmm1, xmm1, eax
    vfmadd231ss xmm0, xmm1, xmm2 ; vmulss xmm0, xmm0, [rbp + DC_005] ; vmovss [rbx + PO_OV_G + rcx*4], xmm0
    inc ecx ; cmp ecx, 4 ; jb .Ldr_l
    vmovups xmm0, [rbp + DC_2] ; vmovups [rbx + PO_OV_RAT], xmm0 ; mov eax, [rip + fm_ratios + 4] ; mov [rbx + PO_OV_RAT + 12], eax
    mov DWORD PTR [rbx + PO_OV_CNT], 4 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 1 ; jmp .Lov_sd
.Lov_f:
    mov rax, [rbp + DC_2] ; mov [rbx + PO_OV_RAT], rax
    test edx, edx ; jnz .Lov_fl
    mov DWORD PTR [rbx + PO_OV_CNT], 2 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 2
    mov eax, [rbp + DC_012] ; mov [rbx + PO_OV_G], eax ; mov eax, [rbp + DC_005] ; mov [rbx + PO_OV_G + 4], eax ; jmp .Lov_sd
.Lov_fl:
    cmp edx, 8 ; jne .Lov_sd
    mov DWORD PTR [rbx + PO_OV_CNT], 1 ; mov DWORD PTR [rbx + PO_OV_FLAGS], 4
    mov eax, [rbp + DC_QTR] ; mov [rbx + PO_OV_G], eax
.Lov_sd:
    add rsp, 96 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.section .note.GNU-stack,"",@progbits
