/*
 * CELLULOID 86 — what was played, as a standard MIDI file (Chunk 1).
 *
 * Every note, pedal, bend and wheel move goes into a log, timed in frames of rendered sound, so a file lines up
 * with the WAV take beside it. The log starts over with the first note after silence: it always holds the last
 * phrase. The cue is channel 1, the second sound channel 2 and the kit channel 10, each with the General MIDI
 * instrument that --parts turns back into the same sound.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ LOG_MAX,    16384             /* a full log keeps its beginning */
.equ LOG_SAFE,   LOG_MAX - 16
.equ TICK,       25                /* frames per tick: 960 per beat at 120 bpm, or at the metronome's tempo */
.equ DRUM_LEN,   2880              /* a drum has no end of its own: write 60 ms */
.equ O_NEW,      193               /* O_WRONLY | O_CREAT | O_EXCL */
.equ NR_pwrite64, 18
.equ NR_access,  21
.equ HDR_LEN,    MF_NAME - .Lmf_hdr
/* writer frame (rbp) */
.equ WF_LAST,    0                 /* last tick written */
.equ WF_FD,      4
.equ WF_DN,      8                 /* drums waiting for their end, and when they were hit */
.equ WF_DT,      12
.equ WF_BAD,     16
.equ WF_SIZE,    20                /* bytes in the track */
.equ WF_BPM,     24
.equ WF_TEX,     32                /* u8[16]: sound + 1 announced on each channel */
.equ WF_HELD,    48                /* bit per note, channels 1 and 2 */
.equ WF_DRUM,    80                /* u8[32] */
.equ WF_BUF,     128
.equ WF_BUFN,    4096
.equ WF_TOTAL,   WF_BUF + WF_BUFN + 128 + 8

.section .rodata.str,"a",@progbits
.Lfmt_idea: .asciz "celluloid86-idea-%3.mid"
.Lfmt_tmid: .asciz "celluloid86-take-%3.mid"
.Lfmt_name: .asciz "Celluloid 86 cue %4"
.section .rodata
.Lmf_hdr:   .ascii "MThd" ; .byte 0, 0, 0, 6, 0, 0, 0, 1, 960 >> 8, 960 & 255
            .ascii "MTrk" ; .byte 0, 0, 0, 0, 0, 0xFF, 0x51, 3, 0x07, 0xA1, 0x20, 0, 0xFF, 3, 21
MF_NAME:
.Lgm_of:    .byte 0, 48, 11, 14, 38, 61, 52, 46, 73, 19, 81, 122, 80, 33, 89, 47         /* the 16 sounds */

.section .bss
.balign 8
log_buf:    .zero LOG_MAX*8        /* u32 frame, u8 status, two data bytes, sound */
.globl log_up, log_ch, log_take
log_up:     .zero 8                /* in the second sound's copy: main image - copy */
log_ch:     .zero 4                /* and its channel, 1 */
log_n:      .zero 4
log_t0:     .zero 4
log_now:    .zero 4                /* frames rendered so far */
log_take:   .zero 4                /* 1 = a WAV take is running */
log_ctl:    .zero 16               /* last bend, wheel, pressure and expression: status | data */

.section .text
/* log_note(edi = status without channel, esi, edx = data): keeps every register but rax */
.globl log_note, log_drum, log_ctrl, log_time, log_first, log_start, log_take_free, log_take_save, perf_idea
log_note:
    push rcx ; push r8 ; push r9 ; or edi, [rip + log_ch]
.Llg_go:
    mov r8, [rip + log_up] ; lea r9, [rip + log_n] ; mov ecx, [r9 + r8] ; cmp ecx, LOG_SAFE ; jae .Llg_r ; inc DWORD PTR [r9 + r8]
    lea r9, [rip + log_buf] ; add r9, r8 ; lea r9, [r9 + rcx*8] ; lea rax, [rip + log_now] ; mov eax, [rax + r8] ; mov [r9], eax
    mov [r9 + 4], dil ; mov [r9 + 5], sil ; mov [r9 + 6], dl ; mov eax, [rip + perf_engine] ; dec eax ; and eax, 15 ; mov [r9 + 7], al
.Llg_r: and edi, 0xF0 ; pop r9 ; pop r8 ; pop rcx ; ret
log_drum: push rcx ; push r8 ; push r9 ; mov edi, 0x99 ; jmp .Llg_go         /* (esi = note, edx = velocity) */

/* log_ctrl(edi = index into log_ctl, esi = status, data << 8, data << 16): bend, wheel and pressure move both sounds */
log_ctrl:
    lea rax, [rip + log_ctl] ; mov [rax + rdi*4], esi
.Llc_go:
    push rdi ; push rsi ; push rdx ; mov edi, esi ; mov edx, esi ; shr edx, 16 ; shr esi, 8 ; and esi, 127 ; and edi, 0xF0 ; call log_note
    cmp DWORD PTR [rip + perf_second], 0 ; je 1f ; inc DWORD PTR [rip + log_ch] ; call log_note ; dec DWORD PTR [rip + log_ch]
1:  pop rdx ; pop rsi ; pop rdi ; ret

/* log_time(esi = frames): called for every block that was rendered */
log_time: add [rip + log_now], esi ; ret

/* log_first: before a new note. Out of silence, and not recording, a new phrase begins. */
log_first:
    cmp QWORD PTR [rip + log_up], 0 ; jne .Llf_r
    push rdi ; push rsi ; push rdx ; call loop_mark ; cmp DWORD PTR [rip + log_take], 0 ; jne 1f ; call dsp_is_active ; test eax, eax ; jnz 1f ; call lay_busy ; test eax, eax ; jnz 1f ; call log_start
    cmp DWORD PTR [rip + click_on], 0 ; je 1f ; call click_since ; sub [rip + log_t0], eax                                    /* begin on the bar line */
1:  pop rdx ; pop rsi ; pop rdi
.Llf_r: ret

/* log_start: empty log, then the pedal and wheels as they stand */
log_start:
    push rbx ; mov DWORD PTR [rip + log_n], 0 ; mov eax, [rip + log_now] ; mov [rip + log_t0], eax
    cmp DWORD PTR [rip + perf_pedal], 0 ; je 1f ; mov esi, 0xB0 | 64 << 8 | 127 << 16 ; call .Llc_go
1:  xor ebx, ebx
2:  lea rcx, [rip + log_ctl] ; mov esi, [rcx + rbx*4] ; test esi, esi ; jz 3f ; call .Llc_go
3:  inc ebx ; cmp ebx, 4 ; jb 2b ; pop rbx ; ret

/* .Lout(eax = message, edx = bytes, ecx = frame since the start): rbp = writer, r12 = output pointer; keeps ecx */
.Lout:
    push rcx ; push rax ; push rdx
    lea rax, [rbp + WF_BUF + WF_BUFN] ; cmp r12, rax ; jb 1f ; push rcx ; call .Lflush ; pop rcx
1:  mov eax, ecx ; mul DWORD PTR [rbp + WF_BPM] ; mov ecx, TICK*120 ; div ecx ; mov ecx, eax ; sub eax, [rbp + WF_LAST] ; jbe 2f ; mov [rbp + WF_LAST], ecx ; jmp 3f
2:  xor eax, eax
3:  mov ecx, 21
4:  mov edx, eax ; shr edx, cl ; jz 5f ; or edx, 0x80 ; mov [r12], dl ; inc r12                              /* variable length, highest 7 bits first */
5:  sub ecx, 7 ; jnz 4b ; and eax, 127 ; mov [r12], al ; inc r12
    pop rdx ; pop rax ; mov [r12], eax ; add r12, rdx ; pop rcx ; ret
.Lflush:
    lea rsi, [rbp + WF_BUF] ; mov rdx, r12 ; sub rdx, rsi ; add [rbp + WF_SIZE], edx ; mov r12, rsi
    mov edi, [rbp + WF_FD] ; call io_write_all ; test rax, rax ; jns 1f ; mov DWORD PTR [rbp + WF_BAD], 1
1:  ret

/* .Loff(ecx = frame, edi = channel 0..1): end what is held there */
.Loff:
    push rbx ; xor ebx, ebx ; mov r8d, edi ; shl r8d, 7
1:  lea eax, [r8 + rbx] ; btr DWORD PTR [rbp + WF_HELD], eax ; jnc 2f
    push r8 ; mov eax, ebx ; shl eax, 8 ; lea eax, [rax + rdi + 0x80] ; mov edx, 3 ; call .Lout ; pop r8
2:  inc ebx ; cmp ebx, 128 ; jb 1b ; pop rbx ; ret

/* .Ldrums(ecx = frame): end the drums hit before it */
.Ldrums:
    mov eax, [rbp + WF_DT] ; cmp ecx, eax ; jbe 2f ; push rcx ; add eax, DRUM_LEN ; cmp ecx, eax ; cmova ecx, eax
1:  mov edx, [rbp + WF_DN] ; dec edx ; js 3f ; mov [rbp + WF_DN], edx ; movzx eax, BYTE PTR [rbp + WF_DRUM + rdx] ; shl eax, 8 ; or eax, 0x89
    mov edx, 3 ; call .Lout ; jmp 1b
3:  pop rcx
2:  ret

/* .Lsave(edi = new file, r12) -> eax = 1 when all of it was written */
.Lsave:
    push rbx ; push rbp ; push r12 ; push r13 ; push r14 ; sub rsp, WF_TOTAL ; mov ebx, edi ; mov r13, r12
    mov rdi, rsp ; mov rbp, rsp ; xor eax, eax ; mov ecx, WF_BUF/8 ; rep stosq ; mov [rbp + WF_FD], ebx
    lea rdi, [rbp + WF_BUF] ; lea rsi, [rip + .Lmf_hdr] ; mov ecx, HDR_LEN ; rep movsb
    mov ecx, 120 ; cmp DWORD PTR [rip + click_on], 0 ; cmovne ecx, [rip + click_bpm] ; mov [rbp + WF_BPM], ecx ; mov eax, 60000000 ; xor edx, edx ; div ecx
    bswap eax ; shr eax, 8 ; mov [rbp + WF_BUF + 26], ax ; shr eax, 16 ; mov [rbp + WF_BUF + 28], al
    push rdi ; mov eax, [r13 + UI_CUR_PRESET] ; push rax ; lea rsi, [rip + .Lfmt_name] ; mov rdx, rsp ; call io_fmt ; pop rax ; pop r12 ; add r12, 21
    xor r13d, r13d
.Lsv_l:
    cmp r13d, [rip + log_n] ; jae .Lsv_e
    lea r14, [rip + log_buf] ; lea r14, [r14 + r13*8] ; inc r13d ; mov ecx, [r14] ; sub ecx, [rip + log_t0] ; call .Ldrums
    mov eax, [r14 + 4] ; and eax, 0xFFFFFF ; movzx edi, al ; cmp edi, 0x99 ; je .Lsv_d
    mov esi, edi ; and edi, 15 ; and esi, 0xF0 ; mov edx, 3
    movzx r8d, BYTE PTR [r14 + 5] ; mov r9d, edi ; shl r9d, 7 ; add r8d, r9d
    cmp esi, 0x90 ; je .Lsv_on ; cmp esi, 0x80 ; je .Lsv_of ; cmp esi, 0xD0 ; jne 1f ; mov edx, 2
1:  cmp ax, 0x7BB0 ; je 2f ; cmp ax, 0x7BB1 ; je 2f ; call .Lout ; jmp .Lsv_l
2:  call .Loff ; jmp .Lsv_l                                                   /* a new cue cut the old one's notes */
.Lsv_of: btr DWORD PTR [rbp + WF_HELD], r8d ; jnc .Lsv_l ; call .Lout ; jmp .Lsv_l
.Lsv_on:
    movzx r9d, BYTE PTR [r14 + 7] ; lea r10d, [r9 + 1] ; cmp [rbp + WF_TEX + rdi], r10b ; je 1f ; mov [rbp + WF_TEX + rdi], r10b
    push rax ; push r8 ; lea rax, [rip + .Lgm_of] ; movzx eax, BYTE PTR [rax + r9] ; shl eax, 8 ; lea eax, [rax + rdi + 0xC0] ; mov edx, 2 ; call .Lout ; pop r8 ; pop rax ; mov edx, 3
1:  bts DWORD PTR [rbp + WF_HELD], r8d ; jnc 2f ; push rax ; and eax, 0xFFEF ; call .Lout ; pop rax             /* struck again: end the first */
2:  call .Lout ; jmp .Lsv_l
.Lsv_d: mov edx, 3 ; call .Lout ; mov [rbp + WF_DT], ecx ; mov edx, [rbp + WF_DN] ; and edx, 31 ; mov al, [r14 + 5] ; mov [rbp + WF_DRUM + rdx], al
    inc edx ; mov [rbp + WF_DN], edx ; jmp .Lsv_l
.Lsv_e:
    mov ecx, [rip + log_now] ; sub ecx, [rip + log_t0] ; call .Ldrums ; xor edi, edi ; call .Loff ; inc edi ; call .Loff
    mov eax, 0x002FFF ; mov edx, 3 ; call .Lout ; call .Lflush
    mov eax, [rbp + WF_SIZE] ; sub eax, 22 ; bswap eax ; push rax ; mov rsi, rsp ; mov edi, ebx ; mov edx, 4 ; mov r10d, 18 ; mov eax, NR_pwrite64 ; syscall ; pop rcx
    cmp eax, 4 ; setne al ; movzx eax, al ; or [rbp + WF_BAD], eax ; mov edi, ebx ; call io_close
    mov eax, [rbp + WF_BAD] ; xor eax, 1
    add rsp, WF_TOTAL ; pop r14 ; pop r13 ; pop r12 ; pop rbp ; pop rbx ; ret

/* .Lname(rsi = format, edi = number, rcx = buffer): file name -> rdi */
.Lname: push rcx ; push rdi ; mov rdi, rcx ; mov rdx, rsp ; call io_fmt ; pop rcx ; pop rdi ; ret

/* log_take_free(ebx = take number) -> eax = 0 when a MIDI file with this number is in the way */
log_take_free:
    sub rsp, 40 ; mov edi, ebx ; lea rsi, [rip + .Lfmt_tmid] ; mov rcx, rsp ; call .Lname ; xor esi, esi ; mov eax, NR_access ; syscall ; add rsp, 40 ; ret

/* log_take_save(r12): the MIDI file of the take that just ended; none for a take without notes */
log_take_save:
    xor eax, eax ; xchg eax, [rip + log_take] ; test eax, eax ; jz 1f ; cmp DWORD PTR [rip + log_n], 0 ; je 1f
    sub rsp, 40 ; mov edi, [rip + perf_take] ; lea rsi, [rip + .Lfmt_tmid] ; mov rcx, rsp ; call .Lname
    mov esi, O_NEW ; mov edx, 420 ; mov eax, NR_open ; syscall ; add rsp, 40 ; mov edi, eax ; test eax, eax ; js 2f ; call .Lsave ; test eax, eax ; jnz 1f
2:  mov DWORD PTR [rip + perf_msg], 3
1:  ret

/* perf_idea(r12) -> eax = 1: save the last phrase as celluloid86-idea-NNN.mid */
perf_idea:
    mov DWORD PTR [rip + perf_msg], 5 ; mov eax, [rip + log_now] ; cmp eax, [rip + log_t0] ; je 3f ; cmp DWORD PTR [rip + log_n], 0 ; je 3f
    push rbx ; sub rsp, 32 ; xor ebx, ebx
1:  inc ebx ; cmp ebx, 999 ; ja 4f ; mov edi, ebx ; lea rsi, [rip + .Lfmt_idea] ; mov rcx, rsp ; call .Lname
    mov esi, O_NEW ; mov edx, 420 ; mov eax, NR_open ; syscall ; cmp eax, -17 ; je 1b ; test eax, eax ; js 4f
    mov edi, eax ; call .Lsave ; test eax, eax ; jz 4f ; mov [rip + perf_take], ebx ; mov eax, 4 ; jmp 5f
4:  mov eax, 3
5:  mov [rip + perf_msg], eax ; add rsp, 32 ; pop rbx
3:  mov eax, 1 ; ret

.section .note.GNU-stack,"",@progbits
