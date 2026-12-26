/*
 * CELLULOID 86 — metronome (Chunk 1).
 *
 * It is added on the way to the player only, so takes and loop layers never hold it. On its own it counts tempo; while a
 * loop with a known number of beats plays, it counts the loop instead, so both stay together for good.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ LB,         384
.equ CK_LAG,     8*LB              /* LP_LAG of loop.s: the player hears a beat this much later than it is made */
.equ CK_BEAT,    2880000           /* frames per beat * beats per minute */
.equ CK_MIN,     40
.equ CK_MAX,     240

.section .rodata
.balign 16
/* a decaying sine: rotation per frame (cos, sin), * exp(-1/384); then its level */
.Lck_v:  .float 0.988866, 0.130187, 5500, 0          /* 1000 Hz */
         .float 0.978234, 0.194583, 9000, 0          /* 1500 Hz, first beat of the bar */

.section .bss
.balign 8
.globl click_on, click_bpm, click_bar, click_beat
click_bpm:  .zero 4                /* ui_init: 100 */
click_bar:  .zero 4                /* beats, 4 */
ck_tap0:    .zero 8                /* time of the first and the last tap, us */
ck_tap1:    .zero 8
ck_taps:    .zero 4
click_on:   .zero 4
click_beat: .zero 4                /* beat of the bar that sounded last, from 0 */
ck_acc:     .zero 4                /* how far into the beat, of CK_BEAT */
ck_y:       .zero 8                /* f32 cos, sin of the sounding click */
ck_rot:     .zero 8

.section .text
.globl ck_acc
.globl click_toggle, click_tap, click_tempo, click_meter, click_mix, click_mark, click_since
/* click_toggle -> eax = 1: starts at once, with the first beat */
click_toggle:
    xor DWORD PTR [rip + click_on], 1 ; jz .Lone
.Lstart: mov DWORD PTR [rip + ck_acc], CK_BEAT ; mov DWORD PTR [rip + click_beat], -1 ; call loop_fit
.Lone: mov eax, 1 ; ret

/* click_tempo(esi = change) -> eax = 1. A loop with beats keeps its tempo. */
click_tempo:
    mov eax, [rip + click_bpm] ; add eax, esi
.Lset: cmp DWORD PTR [rip + loop_grid], 0 ; jne .Lone ; mov ecx, CK_MIN ; mov edx, CK_MAX ; call io_clamp ; mov [rip + click_bpm], eax ; jmp .Lone

/* click_meter -> eax = 1: 2 to 7 beats per bar */
click_meter:
    cmp DWORD PTR [rip + loop_grid], 0 ; jne .Lone ; mov eax, [rip + click_bar] ; inc eax ; mov ecx, 2 ; cmp eax, 7 ; cmova eax, ecx ; mov [rip + click_bar], eax ; jmp .Lone

/* click_tap -> eax = 1: the average of all taps; more than 2 s apart starts over */
click_tap:
    call io_clock_us ; mov rcx, rax ; xchg rcx, [rip + ck_tap1] ; mov rdx, rax ; sub rdx, rcx ; cmp rdx, 2000000 ; jbe 1f
    mov [rip + ck_tap0], rax ; mov DWORD PTR [rip + ck_taps], 0 ; jmp .Lone
1:  inc DWORD PTR [rip + ck_taps] ; mov rcx, rax ; sub rcx, [rip + ck_tap0] ; jz .Lone
    mov eax, [rip + ck_taps] ; imul rax, rax, 60000000 ; mov rdx, rcx ; shr rdx, 1 ; add rax, rdx ; xor edx, edx ; div rcx ; mov ecx, CK_MAX ; cmp rax, rcx ; cmova rax, rcx ; call .Lset
    cmp DWORD PTR [rip + click_on], 0 ; jne 2f ; mov DWORD PTR [rip + click_on], 1 ; mov DWORD PTR [rip + click_beat], 0 ; call loop_fit
2:  cmp DWORD PTR [rip + loop_grid], 0 ; jne .Lone ; imul eax, [rip + click_bpm], CK_LAG ; mov [rip + ck_acc], eax ; jmp .Lone       /* the next one is heard with the next tap */

/* click_since -> eax = frames since the bar line that the player last heard */
click_since:
    mov eax, [rip + click_beat] ; test eax, eax ; jns 1f ; xor eax, eax
1:  imul rax, rax, CK_BEAT ; mov ecx, [rip + ck_acc] ; add rax, rcx ; xor edx, edx ; mov ecx, [rip + click_bpm] ; div rcx ; cmp DWORD PTR [rip + arp_mode], 0 ; jne 2f ; sub eax, CK_LAG ; jns 2f
    push rax ; imul eax, [rip + click_bar], CK_BEAT ; xor edx, edx ; div DWORD PTR [rip + click_bpm] ; pop rdx ; add eax, edx
2:  ret

/* click_mark -> eax = frames from the beat the player meant to the note that starts now; that beat becomes the first of a bar */
click_mark:
    mov eax, [rip + ck_acc] ; xor edx, edx ; mov ecx, [rip + click_bpm] ; div ecx ; mov r8d, eax ; sub r8d, [rip + loop_comp]
    mov eax, CK_BEAT ; xor edx, edx ; div ecx ; mov ecx, eax ; shr ecx, 1 ; xor edx, edx
    cmp r8d, ecx ; jl 1f ; sub r8d, eax ; mov edx, [rip + click_bar] ; dec edx ; jmp 2f
1:  neg ecx ; cmp r8d, ecx ; jge 2f ; add r8d, eax ; mov edx, 1
2:  mov [rip + click_beat], edx ; mov eax, r8d ; ret

/* click_mix(rdi = s16 stereo, LB frames, on its way to the player) */
click_mix:
    push rbx ; mov ebx, LB                                                        /* ebx = frame of the next beat in this block */
    cmp DWORD PTR [rip + click_on], 0 ; je .Lcm_go
    mov r8d, [rip + loop_at] ; test r8d, r8d ; js .Lcm_free ; mov r9d, [rip + loop_beats] ; test r9d, r9d ; jz .Lcm_free
    mov r10d, [rip + loop_len] ; add r8d, [rip + loop_early] ; jns 1f ; add r8d, r10d
1:  cmp r8d, r10d ; jb 2f ; sub r8d, r10d                                         /* r8 = place in the loop, r9 = beats, r10 = length */
2:  mov eax, r8d ; imul rax, r9 ; lea rax, [rax + r10 - 1] ; xor edx, edx ; div r10 ; mov r11d, eax
    imul rax, r10 ; xor edx, edx ; div r9 ; sub eax, r8d ; cmp eax, LB ; jae 3f ; mov ebx, eax
    mov eax, r11d ; xor edx, edx ; div r9d ; mov eax, edx ; xor edx, edx ; div DWORD PTR [rip + click_bar] ; mov [rip + click_beat], edx
3:  lea eax, [r8 + LB] ; imul rax, r9 ; xor edx, edx ; div r10 ; mov eax, edx ; imul rax, rax, CK_BEAT ; xor edx, edx ; div r10 ; mov [rip + ck_acc], eax ; jmp .Lcm_go
.Lcm_free:
    mov ecx, [rip + click_bpm] ; mov eax, CK_BEAT ; sub eax, [rip + ck_acc] ; lea eax, [rax + rcx - 1] ; xor edx, edx ; div ecx ; imul ecx, ecx, LB ; add [rip + ck_acc], ecx
    cmp eax, LB ; jae .Lcm_go ; mov ebx, eax ; sub DWORD PTR [rip + ck_acc], CK_BEAT
    mov eax, [rip + click_beat] ; inc eax ; xor edx, edx ; cmp eax, [rip + click_bar] ; cmovae eax, edx ; mov [rip + click_beat], eax
.Lcm_go:
    movss xmm0, [rip + ck_y] ; movss xmm1, [rip + ck_y + 4] ; movss xmm2, [rip + ck_rot] ; movss xmm3, [rip + ck_rot + 4] ; xor ecx, ecx
1:  cmp ecx, ebx ; jne 2f
    lea rax, [rip + .Lck_v] ; lea rdx, [rax + 16] ; cmp DWORD PTR [rip + click_beat], 0 ; cmove rax, rdx ; movss xmm2, [rax] ; movss xmm3, [rax + 4] ; movss xmm0, [rax + 8] ; xorps xmm1, xmm1
2:  movaps xmm4, xmm0 ; mulss xmm4, xmm2 ; movaps xmm5, xmm1 ; mulss xmm5, xmm3 ; subss xmm4, xmm5
    mulss xmm0, xmm3 ; mulss xmm1, xmm2 ; addss xmm1, xmm0 ; movaps xmm0, xmm4
    cvtps2dq xmm4, xmm1 ; packssdw xmm4, xmm4 ; pshuflw xmm4, xmm4, 0 ; movd xmm5, [rdi] ; paddsw xmm5, xmm4 ; movd [rdi], xmm5
    add rdi, 4 ; inc ecx ; cmp ecx, LB ; jb 1b
    movaps xmm4, xmm0 ; mulss xmm4, xmm4 ; movaps xmm5, xmm1 ; mulss xmm5, xmm5 ; addss xmm4, xmm5 ; comiss xmm4, [rip + .Lck_v] ; jae 3f ; xorps xmm0, xmm0 ; xorps xmm1, xmm1      /* no denormals */
3:  movss [rip + ck_y], xmm0 ; movss [rip + ck_y + 4], xmm1 ; movss [rip + ck_rot], xmm2 ; movss [rip + ck_rot + 4], xmm3 ; pop rbx ; ret

.section .note.GNU-stack,"",@progbits
