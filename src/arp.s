/*
 * CELLULOID 86 — arpeggiator (Chunk 1).
 *
 * While it is on, held keys do not sound at once: their notes play one after another. With the metronome on, the steps
 * sit on its grid, so loops stay in time; without it they run at the metronome's tempo from the first held note.
 * Drums and the second sound are not arpeggiated.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ LB,         384
.equ CK_BEAT,    2880000           /* frames per beat * beats per minute */

.section .bss
.balign 4
.globl arp_mode, arp_div, arp_vel, arp_live
arp_mode:   .zero 4                /* 0 off, 1 up, 2 down, 3 up and down */
arp_div:    .zero 4                /* steps per beat, 1..4; perf_init: 2 */
arp_vel:    .zero 4                /* velocity of the last key */
arp_oct:    .zero 4                /* octaves added above the held notes, 0..2 */
ar_note:    .zero 4                /* sounding note, 0 = none */
arp_live:    .zero 4                /* note of the last step, 0 = start over */
ar_down:    .zero 4                /* up and down: 1 = going down */
ar_left:    .zero 4                /* without metronome: frames to the next step */
ar_gate:    .zero 4                /* frames until the note ends */

.section .text
.globl arp_cycle, arp_speed, arp_octaves, arp_oct, arp_render
/* arp_cycle -> eax = 1: what sounds stops, keys held now have to be pressed again */
arp_cycle:
    mov eax, [rip + arp_mode] ; inc eax ; and eax, 3 ; mov [rip + arp_mode], eax ; cmp eax, 1 ; jne 1f ; xor edi, edi ; call dsp_note_off
1:  cmp DWORD PTR [rip + arp_mode], 0 ; jne .Lone ; call .Loff
.Lone: mov eax, 1 ; ret
/* arp_speed -> eax = 1 */
arp_speed:
    mov eax, [rip + arp_div] ; and eax, 3 ; inc eax ; mov [rip + arp_div], eax ; mov eax, 1 ; ret

/* arp_octaves -> eax = 1: 1, 2 or 3 octaves */
arp_octaves:
    mov eax, [rip + arp_oct] ; inc eax ; cmp eax, 3 ; jb 1f ; xor eax, eax
1:  mov [rip + arp_oct], eax ; mov eax, 1 ; ret

.Loff:
    mov edi, [rip + ar_note] ; test edi, edi ; jz 1f ; mov DWORD PTR [rip + ar_note], 0
    mov esi, edi ; mov edi, 0x80 ; xor edx, edx ; call log_note ; mov edi, esi ; call dsp_note_off
1:  ret

/* .Lheld(edi = pitch) -> ZF clear if a key or the pedal holds it */
/* A pitch also counts when it is held one or two octaves below, as far as arp_oct reaches. */
.Lheld:
    lea rcx, [rip + perf_cnt] ; mov edx, edi ; mov r8d, [rip + arp_oct]
1:  mov al, [rcx + rdx] ; or al, [rcx + rdx + 128] ; jnz 2f ; sub edx, 12 ; js 3f ; dec r8d ; jns 1b
3:  xor eax, eax
2:  ret
/* .Labove(edi = from) -> edi = next held pitch above, 0 = none. .Lbelow likewise */
.Labove: inc edi ; cmp edi, 127 ; ja 1f ; call .Lheld ; jz .Labove ; ret
1:  xor edi, edi ; ret
.Lbelow: dec edi ; jle 1f ; call .Lheld ; jz .Lbelow ; ret
1:  xor edi, edi ; ret
.Llow: xor edi, edi ; jmp .Labove
.Lhigh: mov edi, 128 ; jmp .Lbelow

/* .Lstep: end the sounding note and start the next one */
.Lstep:
    call .Loff ; mov edi, [rip + arp_live] ; mov eax, [rip + arp_mode] ; cmp eax, 2 ; je 3f ; cmp eax, 3 ; je 4f
1:  call .Labove ; test edi, edi ; jnz 9f ; call .Llow ; jmp 9f
3:  test edi, edi ; jz 5f ; call .Lbelow ; test edi, edi ; jnz 9f
5:  call .Lhigh ; jmp 9f
4:  test edi, edi ; jz 6f ; cmp DWORD PTR [rip + ar_down], 0 ; jne 7f
    call .Labove ; test edi, edi ; jnz 9f ; mov DWORD PTR [rip + ar_down], 1 ; mov edi, [rip + arp_live] ; call .Lbelow ; test edi, edi ; jnz 9f ; jmp 6f
7:  call .Lbelow ; test edi, edi ; jnz 9f ; mov edi, [rip + arp_live] ; call .Labove ; mov DWORD PTR [rip + ar_down], 0 ; test edi, edi ; jnz 9f
6:  mov DWORD PTR [rip + ar_down], 0 ; call .Llow
9:  test edi, edi ; jz 8f
    mov [rip + arp_live], edi ; mov [rip + ar_note], edi ; mov esi, edi ; mov edx, [rip + arp_vel] ; mov edi, 0x90 ; call log_note ; call dsp_note_on
8:  ret

/* arp_render(rdi = s16 stereo, LB frames; r12): lay_live, with notes starting and ending inside the block */
arp_render:
    mov esi, LB ; cmp DWORD PTR [rip + arp_mode], 0 ; je lay_live
    push rbx ; push rbp ; push r13 ; push r14 ; push r15 ; mov rbx, rdi ; mov ebp, LB ; mov r13d, LB   /* ebp = frame of the next note, r13 = of the note's end */
    xor edi, edi ; call .Labove ; test edi, edi ; jnz 1f
    mov DWORD PTR [rip + ar_left], 0 ; mov DWORD PTR [rip + arp_live], 0 ; call .Loff ; jmp 6f            /* nothing held */
1:  mov eax, CK_BEAT ; xor edx, edx ; div DWORD PTR [rip + arp_div] ; mov r14d, eax                    /* r14 = step, of CK_BEAT */
    cmp DWORD PTR [rip + click_on], 0 ; je 2f
    mov eax, [rip + ck_acc] ; xor edx, edx ; div r14d ; mov eax, r14d ; sub eax, edx ; test edx, edx ; cmovz eax, edx
    add eax, [rip + click_bpm] ; dec eax ; xor edx, edx ; div DWORD PTR [rip + click_bpm] ; jmp 3f
2:  mov eax, [rip + ar_left]
3:  cmp eax, LB ; jae 4f ; mov ebp, eax
4:  mov eax, r14d ; xor edx, edx ; div DWORD PTR [rip + click_bpm] ; mov r15d, eax                     /* r15 = frames in a step */
    cmp DWORD PTR [rip + click_on], 0 ; jne 6f
    mov eax, [rip + ar_left] ; cmp ebp, LB ; jae 5f ; add eax, r15d
5:  sub eax, LB ; mov [rip + ar_left], eax
6:  cmp DWORD PTR [rip + ar_note], 0 ; je 7f ; mov eax, [rip + ar_gate] ; cmp eax, LB ; jae 8f ; mov r13d, eax
8:  sub eax, LB ; mov [rip + ar_gate], eax
7:  and ebp, -8 ; and r13d, -8 ; cmp ebp, LB ; jae 9f ; cmp r13d, ebp ; jbe 9f ; mov r13d, LB      /* the next note ends this one */
9:  xor r14d, r14d                                                                                     /* r14 = frames done */
.Lar_l:
    mov eax, ebp ; cmp r13d, eax ; cmovb eax, r13d ; sub eax, r14d ; jz 1f
    mov esi, eax ; lea rdi, [rbx + r14*4] ; add r14d, eax ; call lay_live
1:  cmp r14d, LB ; jae .Lar_r
    cmp r14d, r13d ; jne 2f ; mov r13d, LB ; call .Loff
2:  cmp r14d, ebp ; jne .Lar_l ; mov ebp, LB ; call .Lstep
    lea eax, [r15 + r15*2] ; shr eax, 2 ; mov r13d, eax ; add r13d, r14d ; and r13d, -8      /* gate: three quarters of a step */
    sub eax, LB ; add eax, r14d ; mov [rip + ar_gate], eax ; cmp r13d, LB ; jb .Lar_l ; mov r13d, LB ; jmp .Lar_l
.Lar_r: pop r15 ; pop r14 ; pop r13 ; pop rbp ; pop rbx ; ret

.section .note.GNU-stack,"",@progbits
