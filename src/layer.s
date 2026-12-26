/*
 * CELLULOID 86 — a second sound under or beside the current cue (Chunk 1).
 *
 * The engine keeps its state in static memory, so a second sound is a second private copy of the running
 * image. Code only uses relative addresses, so the copy works as it is: "x + lay_d" is the copy's x. The copy
 * runs its own note layer (perform.s) with its own UI state, so pedals, chords and new cues need nothing here.
 * Everything runs on the thread that renders. In the copy itself perf_second and lay_d stay 0.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ LAY_FRAMES, 384
.equ LAY_AUDITION, 1               /* perform.s key id: 1..7 belong to no key */

.section .rodata.str,"a",@progbits
.Lmaps: .asciz "/proc/self/maps"

.section .rodata
/* Gain per level step, 1/32768. Held sounds outlast a piano note, so they sit 3 dB lower; sub and bass, 4 dB higher. */
.Llay_g: .short 327, 231, 327, 327, 518, 231, 231, 327, 327, 231, 327, 327, 327, 518, 327, 327

.section .bss
.balign 32
lay_buf:      .zero LAY_FRAMES*4
.globl lay_d, perf_second, perf_split, perf_level
lay_d:        .zero 8              /* copy - this image, 0 = no copy yet */
lay_mac:      .zero 8              /* fader offsets the copy has */
lay_ui:       .zero UI_SIZE        /* used in the copy: its UI state */
perf_second:  .zero 4              /* 0 off, else sound 0..15 + 1, in the feel and scene of the current cue */
perf_split:   .zero 4              /* 0 = both on every key, else the lowest note of the main sound */
perf_level:   .zero 4              /* 0..100 */
lay_ctx:      .zero 8              /* UI state during an export */
lay_on:       .zero 4              /* the copy may be sounding */
lay_bad:      .zero 4              /* the system refused a copy */

.section .text
/* Call the copy's version of a function */
.macro LCALL fn
    lea rax, [rip + \fn] ; add rax, [rip + lay_d] ; call rax
.endm

/* .Lay_open -> eax = 1 with a copy in place. Code pages become executable only after they are written. */
.Lay_open:
    mov eax, 1 ; cmp QWORD PTR [rip + lay_d], 0 ; jne .Lao_r0 ; xor eax, eax ; cmp [rip + lay_bad], eax ; jne .Lao_r0
    push rbx ; push rbp ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 4096 + 24
    mov eax, NR_open ; lea rdi, [rip + .Lmaps] ; xor esi, esi ; syscall ; mov ebp, eax ; test eax, eax ; js .Lao_bad
    lea r14, [rip + __ehdr_start] ; lea rsi, [rip + _end] ; sub rsi, r14
    xor edi, edi ; mov edx, PROT_READ|PROT_WRITE ; mov r10d, MAP_PRIVATE|MAP_ANONYMOUS ; mov r8, -1 ; xor r9d, r9d
    mov eax, NR_mmap ; syscall ; test rax, rax ; js .Lao_cl ; mov r15, rax ; sub r15, r14      /* r15 = copy - image */
    xor ebx, ebx ; xor r13d, r13d ; xor r12d, r12d                                         /* field, number, last byte */
.Lao_rd:
    mov edi, ebp ; lea rsi, [rsp + 16] ; mov edx, 4096 ; xor eax, eax ; syscall ; test rax, rax ; jle .Lao_done
    lea r8, [rsp + 16] ; lea r9, [r8 + rax]
.Lao_b:                                                                                    /* "from-to rwxp ...\n" */
    movzx eax, BYTE PTR [r8] ; inc r8 ; cmp ebx, 2 ; jae .Lao_p
    cmp eax, '0' ; jb .Lao_num ; sub eax, '0' ; cmp eax, 9 ; jbe 1f ; sub eax, 'a' - '0' - 10
1:  shl r13, 4 ; or r13, rax ; jmp .Lao_n
.Lao_num: mov [rsp + rbx*8], r13 ; xor r13d, r13d ; inc ebx ; jmp .Lao_n
.Lao_p:
    cmp eax, 10 ; je .Lao_nl ; inc ebx ; cmp ebx, 5 ; ja .Lao_n ; shl r12d, 8 ; or r12d, eax ; cmp ebx, 5 ; jne .Lao_n
    cmp r12d, 'r' << 16 ; jb .Lao_n                                                        /* '-': not readable */
    mov rsi, [rsp] ; cmp rsi, r14 ; cmovb rsi, r14 ; lea rcx, [rip + _end] ; cmp rcx, [rsp + 8] ; cmova rcx, [rsp + 8]
    sub rcx, rsi ; jbe .Lao_n ; lea rdi, [rsi + r15] ; mov r10, rdi ; mov rdx, rcx ; rep movsb
    cmp r12b, 'x' ; jne .Lao_n
    push r8 ; push r9 ; mov rdi, r10 ; mov rsi, rdx ; mov edx, PROT_READ|PROT_EXEC ; mov eax, NR_mprotect ; syscall ; pop r9 ; pop r8
    test eax, eax ; js .Lao_un ; jmp .Lao_n
.Lao_nl: xor ebx, ebx ; xor r12d, r12d ; xor r13d, r13d
.Lao_n: cmp r8, r9 ; jb .Lao_b ; jmp .Lao_rd
.Lao_un: lea rdi, [r14 + r15] ; lea rsi, [rip + _end] ; sub rsi, r14 ; mov eax, NR_munmap ; syscall
.Lao_cl: mov edi, ebp ; call io_close
.Lao_bad: mov DWORD PTR [rip + lay_bad], 1 ; xor eax, eax ; jmp .Lao_r
.Lao_done:
    mov edi, ebp ; call io_close ; mov [rip + lay_d], r15
    lea rax, [rip + log_up] ; mov rcx, r15 ; neg rcx ; mov [rax + r15], rcx ; lea rax, [rip + log_ch] ; mov DWORD PTR [rax + r15], 1
    lea rax, [rip + perf_second] ; mov DWORD PTR [rax + r15], 0 ; lea rax, [rip + arp_mode] ; mov DWORD PTR [rax + r15], 0 ; lea rax, [rip + perf_soft] ; mov DWORD PTR [rax + r15], 0 ; lea rax, [rip + perf_drums] ; mov DWORD PTR [rax + r15], 0
    mov edi, -1 ; LCALL perf_reset ; mov eax, 1
.Lao_r: add rsp, 4096 + 24 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbp ; pop rbx
.Lao_r0: ret

/* lay_press(edi = key id, esi = note, edx = velocity; r12) -> eax = 1 when the key belongs to the second sound alone */
.globl lay_press, lay_audition
lay_audition:                      /* the Play button: the main sound always plays */
    mov edi, LAY_AUDITION ; mov esi, [r12 + UI_NOTE] ; mov edx, 108
lay_press:
    mov eax, [rip + perf_second] ; dec eax ; cmp eax, 15 ; ja .Llp_0
    mov eax, [rip + perf_split] ; test eax, eax ; jz 1f ; cmp esi, eax ; jae .Llp_0
1:  push rdi ; push rsi ; push rdx ; call .Lay_open ; pop rdx ; pop rsi ; pop rdi ; test eax, eax ; jz .Llp_r
    push r12 ; lea rcx, [rip + lay_ui] ; add rcx, [rip + lay_d]
    mov eax, [r12 + UI_CUR_PRESET] ; and eax, -16 ; add eax, [rip + perf_second] ; dec eax ; mov [rcx + UI_CUR_PRESET], eax
    shr eax, 8 ; mov [rcx + UI_CATEGORY], eax ; mov rax, [r12 + UI_MACROS] ; mov [rcx + UI_MACROS], rax ; mov [rip + lay_mac], rax
    mov eax, [r12 + UI_VOICING] ; xor r8d, r8d ; cmp [rip + perf_split], r8d ; cmovne eax, r8d ; mov [rcx + UI_VOICING], eax   /* chords stay in the right hand */
    mov r12, rcx ; mov DWORD PTR [rip + lay_on], 1 ; LCALL perf_press ; pop r12
    xor eax, eax ; cmp [rip + perf_split], eax ; setne al
.Llp_r: ret
.Llp_0: xor eax, eax ; ret

/* lay_release(edi = key id), lay_pedal(edi = bits, esi = down): keep the caller's arguments */
.globl lay_audition_off, lay_release, lay_pedal
lay_audition_off: mov edi, LAY_AUDITION
lay_release:
    cmp QWORD PTR [rip + lay_d], 0 ; je .Llp_0 ; push rdi ; LCALL perf_release ; pop rdi ; ret
lay_pedal:
    cmp QWORD PTR [rip + lay_d], 0 ; je .Llp_0 ; push rdi ; push rsi ; call .Lay_sync ; LCALL perf_pedal_set ; pop rsi ; pop rdi ; ret

/* .Lay_sync: the copy's expression and half pedal follow this image's. Before its pedal moves, so what it lets go knows. */
.Lay_sync:
    push rdi ; mov rcx, [rip + lay_d] ; lea rax, [rip + dsp_expr_tgt] ; mov edx, [rax] ; mov [rax + rcx], edx
    mov edi, [rip + dsp_half_on] ; LCALL dsp_set_half ; pop rdi ; ret

/* lay_quiet: silence. The next key starts the copy's engine afresh. */
.globl lay_quiet
lay_quiet:
    mov DWORD PTR [rip + lay_on], 0 ; mov rcx, [rip + lay_d] ; test rcx, rcx ; jz .Llp_0
    lea rax, [rip + dsp_bend_tgt] ; mov QWORD PTR [rax + rcx], 0 ; lea rax, [rip + dsp_swell_tgt] ; mov QWORD PTR [rax + rcx], 0        /* target and current */
    lea rax, [rip + dsp_expr_tgt] ; mov QWORD PTR [rax + rcx], 0         /* or an export starts turned down */
    mov edi, -1 ; LCALL perf_reset ; ret

/* lay_busy -> eax = 1 while the kit or the second sound is sounding */
.globl lay_busy
lay_busy:
    call drum_busy ; test eax, eax ; jnz .Llp_r
.Lay_act: cmp DWORD PTR [rip + lay_on], 0 ; je .Llp_0 ; LCALL dsp_is_active ; mov [rip + lay_on], eax ; ret

/* lay_live(rdi = s16 stereo out, esi = frames, a multiple of 8 up to 384; r12): cue, kit and second sound */
.globl lay_live
lay_live:
    push rbx ; push rbp ; push r13 ; mov rbx, rdi ; mov ebp, esi ; call drum_live
.Lal_m:
    call .Lay_act ; test eax, eax ; jz .Lal_r
    mov rax, [r12 + UI_MACROS] ; cmp rax, [rip + lay_mac] ; je 1f ; mov [rip + lay_mac], rax ; lea rdi, [rip + lay_mac] ; LCALL dsp_set_macros
1:  call .Lay_sync ; mov r13, [rip + lay_d]
    lea rcx, [rip + dsp_bend_tgt] ; mov eax, [rcx] ; mov [rcx + r13], eax ; lea rcx, [rip + dsp_swell_tgt] ; mov eax, [rcx] ; mov [rcx + r13], eax
    lea rdi, [rip + lay_buf] ; mov esi, ebp ; LCALL dsp_render_block
    lea rcx, [rip + lay_ui] ; mov eax, [rcx + r13 + UI_CUR_PRESET] ; and eax, 15 ; lea rcx, [rip + .Llay_g] ; movzx eax, WORD PTR [rcx + rax*2]
    imul eax, [rip + perf_level] ; mov ecx, 32767 ; cmp eax, ecx ; cmova eax, ecx ; vmovd xmm1, eax ; vpbroadcastw ymm1, xmm1
    lea rsi, [rip + lay_buf] ; xor ecx, ecx
2:  vpmulhrsw ymm0, ymm1, [rsi + rcx] ; vmovdqa [rsi + rcx], ymm0 ; add ecx, 32 ; lea eax, [rbp*4] ; cmp ecx, eax ; jb 2b
    mov rdi, rbx ; mov edx, ebp ; call drum_sum
.Lal_r: pop r13 ; pop rbp ; pop rbx ; ret

/* lay_export_on(r12): in the forked child that writes an export, add the second sound to it */
.globl lay_export_on
lay_export_on:
    cmp DWORD PTR [rip + perf_second], 0 ; je 1f ; mov [rip + lay_ctx], r12 ; lea rax, [rip + .Lay_export] ; mov [rip + main_render], rax
1:  ret
.Lay_export:                       /* (rdi = out, esi = frames, edx = position) */
    push r12 ; mov r12, [rip + lay_ctx] ; call 1f ; pop r12 ; ret
1:  push rbx ; push rbp ; push r13 ; mov rbx, rdi ; mov ebp, esi
    cmp edx, EXPORT_GATE ; je 2f ; test edx, edx ; jnz 3f
    call lay_quiet ; mov edi, -1 ; xor esi, esi ; call lay_pedal ; call lay_audition ; jmp 3f
2:  call lay_audition_off
3:  mov rdi, rbx ; mov esi, ebp ; call dsp_render_block ; jmp .Lal_m

.section .note.GNU-stack,"",@progbits
