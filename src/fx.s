/*
 * CELLULOID 86 — pure x86-64 stereo effects, master bus and output converter.
 * SSE2 only, no libc, no external data.  See include/celluloid.inc.
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ---------------- rodata constants ---------------- */
.section .rodata
.align 16
abs_mask:   .long 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
sign_mask:  .long 0x80000000, 0x80000000, 0x80000000, 0x80000000
fc_012:     .float 0.12
fc_020:     .float 0.20
fc_060:     .float 0.6
fc_065:     .float 0.65
fc_085:     .float 0.85
fc_16:      .float 16.0
fc_five:    .float 5.0
fc_four:    .float 4.0
fc_inv255:  .float 0.003921568627451
fc_0008:   .float 0.0008
fc_016:     .float 0.16
fc_025:     .float 0.25
fc_027:     .float 27.0
fc_035:     .float 0.35
fc_046:     .float 0.46
fc_05:      .float 0.5
fc_055:     .float 0.55
fc_062:     .float 0.62
fc_075:     .float 0.75
fc_080:     .float 0.82
fc_088:     .float 0.88
fc_09:      .float 9.0
fc_090:     .float 0.9
fc_11:      .float 1.1
fc_192:     .float 192.0
fc_25:      .float 0.25
fc_32760:   .float 32760.0
fc_576:     .float 576.0
fc_ch_b_base:   .float 320.0
fc_ch_b_depth:  .float 96.0
fc_chorus_inc: .float 0.00000729166667   /* 0.35 Hz / 48000 */
fc_neg3:    .float -3.0
fc_one:     .float 1.0
fc_pos3:    .float 3.0

/* ---------------- bss state ---------------- */
.section .bss
.align 16
p_reverb_mix: .zero 4
p_delay_mix:  .zero 4
p_chorus_mix: .zero 4
p_shimmer_mix:.zero 4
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
rev_pre_w:    .zero 4
rev_lp:       .zero 8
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
/* pre-diffusion allpasses (stereo send, before the comb bank) */
rev_preaps:
  .quad rev_p0 ; .long 113, 0, 0, 0
  .quad rev_p1 ; .long 233, 0, 0, 0

.section .text

/* sin(2*pi*p), p in [0,1) -> xmm0.  Uses xmm0-xmm4. */
fx_sin_phase:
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


/* chorus fractional delay read: rdi=buf, xmm0=delay, esi=write idx -> xmm0 */
fx_chorus_read:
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
/* dsp_fx_init(rdi=preset ptr): reset FX state, derive FX mix params.  */
/* ================================================================== */
.globl dsp_fx_init
dsp_fx_init:
  push rbx
  push r13
  mov r8, rdi
  /* clear delay/chorus rings */
  lea rdi, [rip + chorus_buf]
  xor eax, eax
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
  /* reverb tables */
  lea rbx, [rip + rev_combs]
  mov r13d, 8
.Lfxi_rc:
  mov rdi, [rbx]
  mov ecx, [rbx + 8]
  xor eax, eax
  rep stosd
  mov dword ptr [rbx + 12], 0
  mov dword ptr [rbx + 16], 0
  add rbx, 24
  dec r13d
  jnz .Lfxi_rc
  lea rbx, [rip + rev_aps]
  mov r13d, 4
.Lfxi_ra:
  mov rdi, [rbx]
  mov ecx, [rbx + 8]
  xor eax, eax
  rep stosd
  mov dword ptr [rbx + 12], 0
  add rbx, 24
  dec r13d
  jnz .Lfxi_ra
  lea rbx, [rip + rev_preaps]
  mov r13d, 2
.Lfxi_rpa:
  mov rdi, [rbx]
  mov ecx, [rbx + 8]
  xor eax, eax
  rep stosd
  mov dword ptr [rbx + 12], 0
  add rbx, 24
  dec r13d
  jnz .Lfxi_rpa
  /* FX mix parameters from preset bytes */
  movzx eax, BYTE PTR [r8 + PR_REVERB]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_080]
  movss [rip + p_reverb_mix], xmm0
  movzx eax, BYTE PTR [r8 + PR_DELAY]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_060]
  movss [rip + p_delay_mix], xmm0
  movzx eax, BYTE PTR [r8 + PR_CHORUS]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_075]
  movzx eax, BYTE PTR [r8 + PR_ENGINE]
  and eax, 7
  cmp eax, 1
  jne .Lfxi_ch1
  addss xmm0, [rip + fc_020]
.Lfxi_ch1:
  cmp eax, 3
  jne .Lfxi_ch2
  addss xmm0, [rip + fc_012]
.Lfxi_ch2:
  minss xmm0, [rip + fc_085]
  movss [rip + p_chorus_mix], xmm0
  movzx eax, BYTE PTR [r8 + PR_SHIMMER]
  cvtsi2ss xmm0, eax
  mulss xmm0, [rip + fc_inv255]
  mulss xmm0, [rip + fc_065]
  movss [rip + p_shimmer_mix], xmm0
  pop r13
  pop rbx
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

.globl dsp_render_fx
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
  call fx_sin_phase
  mulss xmm0, [rip + fc_192]
  addss xmm0, [rip + fc_576]
  movss [rsp + F_DL], xmm0
  movaps xmm0, xmm5
  addss xmm0, [rip + fc_025]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfx_ch2
  subss xmm0, [rip + fc_one]
.Lfx_ch2:
  call fx_sin_phase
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
  call fx_sin_phase
  mulss xmm0, [rip + fc_ch_b_depth]
  addss xmm0, [rip + fc_ch_b_base]
  lea rdi, [rip + chorus_buf]
  mov esi, [rip + chorus_w]
  call fx_chorus_read
  movss [rsp + 40], xmm0
  movaps xmm0, xmm5
  addss xmm0, [rip + fc_075]
  ucomiss xmm0, [rip + fc_one]
  jb .Lfx_ch2c
  subss xmm0, [rip + fc_one]
.Lfx_ch2c:
  call fx_sin_phase
  mulss xmm0, [rip + fc_ch_b_depth]
  addss xmm0, [rip + fc_ch_b_base]
  lea rdi, [rip + chorus_buf + 8192]
  mov esi, [rip + chorus_w]
  call fx_chorus_read
  movss [rsp + 44], xmm0
  lea rdi, [rip + chorus_buf]
  mov esi, [rip + chorus_w]
  movss xmm0, [rsp + F_DL]
  call fx_chorus_read
  movss [rsp + F_WETL], xmm0
  lea rdi, [rip + chorus_buf + 8192]
  mov esi, [rip + chorus_w]
  movss xmm0, [rsp + F_DR]
  call fx_chorus_read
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

.section .note.GNU-stack,"",@progbits
