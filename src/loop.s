/*
 * CELLULOID 86 — looper (Chunk 1): play a phrase, let it repeat, play the next layer over it.
 *
 * It works on the finished sound, so every layer can use another cue, a second sound or the kit. All positions are
 * whole audio blocks. The first phrase starts with its first note. What still rings when a phrase or layer ends runs
 * on into the loop until the next note, so the seam has no gap. Added layers are stored LP_LAG earlier than
 * they are rendered, because the player hears the loop that much later than the engine makes it.
 *
 * With the metronome on, the first phrase closes at the end of a bar. The player hears the beat LP_LAG after it is
 * made, so the repeat starts LP_LAG before the phrase is complete, and the rest is stored behind it like a layer.
 *
 * A saved loop is one WAV per layer, all of the loop's length, as celluloid86-loop-NNN-L.wav in the current folder.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ LB,         384               /* frames in a block of x11.s */
.equ LP_LAYERS,  8                 /* what is played after the eighth goes into the eighth */
.equ LP_BLOCKS,  15000             /* two minutes */
.equ LP_BYTES,   LP_BLOCKS*LB*4
.equ LP_MIN,     30*LB             /* a quarter second: shorter is a double tap */
.equ LP_LAG,     8*LB              /* 64 ms: pipe and player buffer of audio.s */
.equ LP_BEAT,    2880000           /* frames per beat * beats per minute */
.equ LP_QUIET,   64
.equ O_NEW,      193               /* O_WRONLY | O_CREAT | O_EXCL */
.equ NR_access,  21
.equ WAV_HDR,    44

.section .rodata.str,"a",@progbits
.Lfmt_loop: .asciz "celluloid86-loop-%3-%u.wav"

.section .rodata
.balign 4
.Lk_up:   .float 0.0104166667      /* 2 ms in, 8 ms out */
.Lk_down: .float -0.00260416667
.Lk_tail: .float 8.33333333e-5     /* the last 250 ms of a tail that never ends */
.Lk_one:  .float 1
.Lk_half: .float 0.5
.Lk_top:  .float 27000             /* knee of drum_sum */
.Lk_rel:  .float 0.02
.Lk_near: .float 0.999

.section .bss
.balign 16
lp_prev:  .zero LB*4               /* the last block that was played, without the loop */
lp_acc:   .zero LB*8
lp_ptr:   .zero LP_LAYERS*8
.globl loop_grid, loop_due, loop_beats, loop_early, loop_at
loop_grid:  .zero 4                /* 1 = the loop has beats and holds the tempo */
loop_due:   .zero 4                /* length the first phrase will get at the end of its bar, 0 = not closing */
loop_beats: .zero 4                /* 0 until the first phrase is closed */
loop_early: .zero 4                /* the first note came this many frames after its beat (or before: negative) */
loop_at:    .zero 4
.globl loop_comp
loop_comp:  .zero 4                /* how late played notes are: LP_LAG, but 0 for the arpeggiator, which is not */                /* place in the loop of the block that was mixed last, -1 = none */
.balign 8
lp_kept:  .zero 16                 /* grid, due, beats, early of the loop that was emptied */
lp_redo:  .zero 4                  /* layers above loop_layers that can come back */
.balign 8
lp_drop:  .zero 8                  /* undone layer that still has to fade out */
.globl loop_state, loop_layers, loop_pos, loop_len
loop_state:  .zero 4               /* 0 empty, 1 waiting for the first note, 2 first phrase, 3 playing, 4 adding a layer, 5 stopped */
loop_layers: .zero 4
loop_pos:    .zero 4               /* frames */
loop_len:    .zero 4               /* 0 until the first phrase is closed */
lp_wr:    .zero 4                  /* layer being written, 0 = none */
lp_lag:   .zero 4                  /* and how much earlier */
lp_wrote: .zero 4                  /* lp_prev is in it */
lp_new:   .zero 4                  /* 1 = the next note begins a layer */
lp_tail:  .zero 4                  /* frames a finished layer may ring on */
lp_in:    .zero 4                  /* 1 = the layer starts while something sounds */
lp_num:   .zero 4                  /* number of the loop being saved or opened */
.globl loop_save_req, loop_save_pid
loop_save_req: .zero 4             /* 1 = x11.s should start the writer */
loop_save_pid: .zero 4
.globl loop_muted
loop_muted: .zero 4                /* bit per layer */
lp_muted:   .zero 4                /* as heard in the last block */
lp_edge:  .zero 4                  /* 1 = the loop starts, 2 = it stops */
lp_peak:  .zero 4
lp_gain:  .zero 4                  /* limiter, 0 = not running */

.section .text
/* .Lmap(esi = layer) -> SF set on failure */
.Lmap:
    push rbx ; push rsi ; mov ebx, esi ; mov DWORD PTR [rip + lp_redo], 0 ; mov QWORD PTR [rip + lp_drop], 0
2:  cmp ebx, LP_LAYERS ; jae 3f ; lea rcx, [rip + lp_ptr] ; xor edi, edi ; xchg rdi, [rcx + rbx*8] ; inc ebx ; test rdi, rdi ; jz 2b ; call .Lunmap ; jmp 2b
3:  pop rsi ; pop rbx
    push rsi ; xor edi, edi ; mov esi, LP_BYTES ; mov edx, PROT_READ|PROT_WRITE ; mov r10d, MAP_PRIVATE|MAP_ANONYMOUS ; mov r8, -1 ; xor r9d, r9d
    mov eax, NR_mmap ; syscall ; pop rsi ; test rax, rax ; js 1f ; lea rcx, [rip + lp_ptr] ; mov [rcx + rsi*8], rax
1:  ret
.Lunmap: mov esi, LP_BYTES ; mov eax, NR_munmap ; syscall ; ret                /* rdi */

/* .Lmul(rsi = s16 stereo, xmm0 = gain, xmm1 = change per frame, rdi = s16 stereo): rdi += rsi * min(gain, 1). .Lacc: rdi is f32 */
.Lmul:
    shufps xmm0, xmm0, 0 ; shufps xmm1, xmm1, 0 ; movss xmm4, [rip + .Lk_one] ; shufps xmm4, xmm4, 0 ; mov ecx, LB
1:  movaps xmm2, xmm0 ; minps xmm2, xmm4 ; movd xmm3, [rsi] ; pmovsxwd xmm3, xmm3 ; cvtdq2ps xmm3, xmm3 ; mulps xmm3, xmm2 ; cvtps2dq xmm3, xmm3
    packssdw xmm3, xmm3 ; movd xmm2, [rdi] ; paddsw xmm2, xmm3 ; movd [rdi], xmm2 ; addps xmm0, xmm1 ; add rsi, 4 ; add rdi, 4 ; dec ecx ; jnz 1b ; ret
.Lacc:
    shufps xmm0, xmm0, 0 ; shufps xmm1, xmm1, 0 ; movss xmm4, [rip + .Lk_one] ; shufps xmm4, xmm4, 0 ; mov ecx, LB
1:  movaps xmm2, xmm0 ; minps xmm2, xmm4 ; movd xmm3, [rsi] ; pmovsxwd xmm3, xmm3 ; cvtdq2ps xmm3, xmm3 ; mulps xmm3, xmm2
    movq xmm2, QWORD PTR [rdi] ; addps xmm2, xmm3 ; movq QWORD PTR [rdi], xmm2 ; addps xmm0, xmm1 ; add rsi, 4 ; add rdi, 8 ; dec ecx ; jnz 1b ; ret

/* .Lspot(eax = loop position) -> rdi = where the layer being written stores it */
.Lspot:
    sub eax, [rip + lp_lag] ; jns 1f ; add eax, [rip + loop_len]
1:  mov ecx, [rip + lp_wr] ; lea rdi, [rip + lp_ptr] ; mov rdi, [rdi + rcx*8 - 8] ; lea rdi, [rdi + rax*4] ; ret

/* .Lcut: end the layer being written; its last block fades out after the fact, so the next note leaves no trace in it */
.Lcut:
    cmp DWORD PTR [rip + lp_wr], 0 ; je 1f ; cmp DWORD PTR [rip + lp_wrote], 0 ; je 2f
    mov eax, [rip + loop_pos] ; sub eax, LB ; jns 3f ; add eax, [rip + loop_len]
3:  call .Lspot ; lea rsi, [rip + lp_prev] ; xorps xmm0, xmm0 ; movss xmm1, [rip + .Lk_down] ; call .Lmul
2:  mov DWORD PTR [rip + lp_wr], 0
1:  ret

/* .Lbegin(eax = layer from 1): the next block is its first */
.Lbegin:
    lea ecx, [rax - 1] ; btr DWORD PTR [rip + loop_muted], ecx ; btr DWORD PTR [rip + lp_muted], ecx
    mov [rip + lp_wr], eax ; mov DWORD PTR [rip + lp_wrote], 0 ; mov DWORD PTR [rip + lp_new], 0
    xor eax, eax ; cmp DWORD PTR [rip + lp_peak], LP_QUIET ; seta al ; mov [rip + lp_in], eax ; ret

/* loop_mark: a note is about to start */
.globl loop_mark, loop_toggle, loop_stop, loop_undo, loop_runs, loop_mix
loop_mark:
    mov eax, [rip + loop_state] ; cmp eax, 1 ; je .Lmk_1 ; cmp eax, 3 ; je .Lcut ; cmp eax, 4 ; jne .Lmk_r ; cmp DWORD PTR [rip + lp_new], 0 ; je .Lmk_r
    call .Lcut ; mov esi, [rip + loop_layers] ; cmp esi, LP_LAYERS ; jae 1f ; call .Lmap ; js 1f ; inc DWORD PTR [rip + loop_layers]
1:  call .Lcomp ; mov [rip + lp_lag], eax ; mov eax, [rip + loop_layers] ; jmp .Lbegin
.Lcomp: xor eax, eax ; cmp [rip + arp_mode], eax ; jne 2f ; mov eax, LP_LAG
2:  mov [rip + loop_comp], eax ; ret
.Lmk_1: call .Lcomp ; mov DWORD PTR [rip + loop_state], 2 ; mov DWORD PTR [rip + lp_lag], 0 ; mov DWORD PTR [rip + loop_pos], 0 ; mov DWORD PTR [rip + loop_layers], 1 ; call .Lloose
    mov eax, [rip + click_on] ; mov [rip + loop_grid], eax ; test eax, eax ; jz 1f ; call click_mark ; mov [rip + loop_early], eax
1:  mov eax, 1 ; jmp .Lbegin
.Lloose: xor eax, eax ; mov [rip + loop_muted], eax ; mov [rip + lp_muted], eax ; mov [rip + loop_grid], eax ; mov [rip + loop_due], eax ; mov [rip + loop_beats], eax ; mov [rip + loop_early], eax ; ret
.Lmk_r: ret

/* .Lclose: the first phrase ends here and repeats */
.Lclose:
    mov eax, [rip + loop_pos] ; cmp eax, LP_MIN ; jb loop_undo ; cmp DWORD PTR [rip + loop_grid], 0 ; jne .Lbars
    mov [rip + loop_len], eax ; mov [rip + lp_tail], eax ; mov DWORD PTR [rip + loop_pos], 0 ; mov DWORD PTR [rip + loop_state], 3
/* loop_fit -> eax = 1: a loop recorded without the metronome gets the number of beats that fits best */
.globl loop_fit
loop_fit:
    cmp DWORD PTR [rip + click_on], 0 ; je .Lone ; cmp DWORD PTR [rip + loop_grid], 0 ; jne .Lone ; mov eax, [rip + loop_state] ; cmp eax, 3 ; jb .Lone
    push rbx ; mov ebx, [rip + loop_len] ; mov eax, [rip + click_bpm] ; mul ebx ; mov ecx, LP_BEAT ; add eax, LP_BEAT/2 ; adc edx, 0 ; div ecx ; mov ecx, 1 ; test eax, eax ; cmovz eax, ecx
    mov [rip + loop_beats], eax ; mov ecx, LP_BEAT ; mul ecx ; mov ecx, ebx ; shr ecx, 1 ; add eax, ecx ; adc edx, 0 ; div ebx ; mov ecx, 1 ; mov edx, 240 ; call io_clamp ; mov [rip + click_bpm], eax
    mov DWORD PTR [rip + loop_grid], 1 ; pop rbx
.Lone: mov eax, 1 ; ret

/* .Lbars(eax = frames so far): the first phrase will last whole bars; up to half a beat late still means the bar line before */
.Lbars:
    push rbx ; push r12 ; push r13 ; mov ebx, eax ; mov r12d, [rip + click_bpm] ; mov eax, LP_BEAT ; mul DWORD PTR [rip + click_bar] ; div r12d ; mov r13d, eax      /* frames in a bar */
    mov eax, LP_BEAT/2 ; xor edx, edx ; div r12d ; sub ebx, eax ; mov eax, 0 ; cmovs ebx, eax ; lea eax, [rbx + r13 - 1] ; xor edx, edx ; div r13d ; mov ebx, 1 ; test eax, eax ; cmovnz ebx, eax
1:  mov eax, ebx ; imul eax, [rip + click_bar] ; mov [rip + loop_beats], eax ; mov ecx, LP_BEAT/LB ; mul ecx ; mov ecx, r12d ; shr ecx, 1 ; add eax, ecx ; adc edx, 0 ; div r12d
    cmp eax, LP_BLOCKS ; jbe 2f ; dec ebx ; jmp 1b
2:  imul eax, eax, LB ; mov [rip + loop_due], eax ; pop r13 ; pop r12 ; pop rbx ; jmp .Lone

/* .Lfold: the phrase gets the length it was due, and what was played past that goes to its start */
.Lfold:
    push rbx ; push r12 ; push r13 ; mov r13d, [rip + loop_due] ; mov [rip + loop_len], r13d ; mov DWORD PTR [rip + loop_due], 0 ; mov r12d, [rip + loop_pos] ; mov ebx, r13d
1:  cmp ebx, r12d ; jae 2f ; mov rdi, [rip + lp_ptr] ; lea rsi, [rdi + rbx*4] ; mov eax, ebx ; sub eax, r13d ; lea rdi, [rdi + rax*4]
    movss xmm0, [rip + .Lk_one] ; xorps xmm1, xmm1 ; call .Lmul ; add ebx, LB ; jmp 1b
2:  pop r13 ; pop r12 ; pop rbx ; ret

/* loop_toggle -> eax = 1: wait for the first phrase, close it, then begin and end each layer */
loop_toggle:
    mov eax, [rip + loop_state] ; cmp eax, 1 ; jb 1f ; je loop_undo ; cmp eax, 3 ; jb 4f ; je 3f ; cmp eax, 5 ; je .Lplay
    mov DWORD PTR [rip + loop_state], 3 ; xor eax, eax ; xchg eax, [rip + lp_new] ; test eax, eax ; jnz .Lone            /* nothing was played */
    mov eax, [rip + loop_len] ; mov [rip + lp_tail], eax ; jmp .Lone
4:  cmp DWORD PTR [rip + loop_due], 0 ; jne .Lone ; jmp .Lclose
1:  xor esi, esi ; call .Lmap ; js .Lone ; mov DWORD PTR [rip + loop_state], 1 ; jmp .Lone
3:  mov DWORD PTR [rip + loop_state], 4 ; mov DWORD PTR [rip + lp_new], 1 ; jmp .Lone

/* loop_stop -> eax = 1: stop, or start from the top; an empty loop opens the last saved one */
loop_stop:
    mov eax, [rip + loop_state] ; cmp eax, 5 ; je .Lplay ; cmp eax, 1 ; je .Lone ; jb .Lopen ; cmp eax, 2 ; jne 1f
    call .Lclose ; cmp DWORD PTR [rip + loop_due], 0 ; je 2f ; call .Lcut ; call .Lfold ; mov DWORD PTR [rip + loop_state], 5 ; jmp .Lone
2:  cmp DWORD PTR [rip + loop_state], 3 ; jne .Lone
    call .Lcut ; mov DWORD PTR [rip + loop_state], 5 ; jmp .Lone                                                       /* it never played: no fade */
1:  call .Lcut ; mov DWORD PTR [rip + lp_new], 0 ; mov DWORD PTR [rip + loop_state], 5 ; mov DWORD PTR [rip + lp_edge], 2 ; jmp .Lone
.Lplay: mov DWORD PTR [rip + loop_state], 3 ; mov DWORD PTR [rip + loop_pos], 0 ; mov DWORD PTR [rip + lp_edge], 1 ; jmp .Lone

/* loop_undo -> eax = 1: stop waiting, or take the last layer away; without layers the loop is empty.
 * A layer taken from a closed loop stays in memory, so loop_redo can bring it back. */
loop_undo:
    mov eax, [rip + loop_state] ; test eax, eax ; jz .Lone ; cmp eax, 4 ; jne 1f
    mov DWORD PTR [rip + loop_state], 3 ; xor eax, eax ; xchg eax, [rip + lp_new] ; test eax, eax ; jnz .Lone
1:  mov DWORD PTR [rip + lp_wr], 0
    mov ecx, [rip + loop_layers] ; sub ecx, 1 ; adc ecx, 0 ; mov [rip + loop_layers], ecx ; lea rdx, [rip + lp_ptr] ; mov rax, [rdx + rcx*8]
    btr DWORD PTR [rip + lp_muted], ecx ; btr DWORD PTR [rip + loop_muted], ecx ; setc r8b
    cmp DWORD PTR [rip + loop_state], 3 ; jb 4f                                                                       /* never closed: gone */
    inc DWORD PTR [rip + lp_redo] ; cmp DWORD PTR [rip + loop_state], 3 ; jne 3f ; test r8b, r8b ; jnz 3f
    mov [rip + lp_drop], rax ; jmp 3f                                                                                  /* fades out */
4:  mov QWORD PTR [rdx + rcx*8], 0 ; test rax, rax ; jz 3f ; mov rdi, rax ; call .Lunmap
3:  cmp DWORD PTR [rip + loop_layers], 0 ; jne .Lone ; mov DWORD PTR [rip + loop_state], 0
    lea rsi, [rip + loop_grid] ; lea rdi, [rip + lp_kept] ; mov ecx, 4 ; rep movsd ; call .Lloose ; jmp .Lone

/* loop_redo -> eax = 1: the layer taken away last comes back */
.globl loop_redo
loop_redo:
    cmp DWORD PTR [rip + lp_redo], 0 ; je .Lone ; mov eax, [rip + loop_state] ; mov ecx, [rip + loop_layers]
    test eax, eax ; jz 1f ; cmp eax, 3 ; je 2f ; cmp eax, 5 ; jne .Lone
2:  bts DWORD PTR [rip + lp_muted], ecx ; jmp 3f                                                                       /* fades in */
1:  lea rsi, [rip + lp_kept] ; lea rdi, [rip + loop_grid] ; mov ecx, 4 ; rep movsd ; xor ecx, ecx ; call .Lplay
3:  btr DWORD PTR [rip + loop_muted], ecx ; inc DWORD PTR [rip + loop_layers] ; dec DWORD PTR [rip + lp_redo] ; jmp .Lone

/* loop_mute(esi = layer from 0) -> eax = 1 */
.globl loop_mute
loop_mute: cmp esi, [rip + loop_layers] ; jae 1f ; btc DWORD PTR [rip + loop_muted], esi
1:  mov eax, 1 ; ret

/* .Lname(edi = layer from 1, rcx = 48 bytes) -> rdi = file name */
.Lname:
    push rcx ; push rdi ; mov eax, [rip + lp_num] ; push rax ; mov rdi, rcx ; lea rsi, [rip + .Lfmt_loop] ; mov rdx, rsp ; call io_fmt ; pop rax ; pop rax ; pop rdi ; ret
/* .Lthere(edi = layer) -> SF set when the file does not exist */
.Lthere: sub rsp, 56 ; mov rcx, rsp ; call .Lname ; xor esi, esi ; mov eax, NR_access ; syscall ; add rsp, 56 ; test eax, eax ; ret

/* loop_save -> eax = 1: ask x11.s for a child process, so the sound goes on while it writes */
.globl loop_save, loop_number, loop_write, loop_saved
loop_save:
    mov eax, [rip + loop_state] ; cmp eax, 3 ; jb .Lnone ; mov DWORD PTR [rip + loop_save_req], 1 ; jmp .Lone
.Lnone: mov DWORD PTR [rip + perf_msg], 7 ; jmp .Lone

/* loop_number: the first number without any file */
loop_number:
    push rbx ; mov DWORD PTR [rip + lp_num], 0
1:  inc DWORD PTR [rip + lp_num] ; cmp DWORD PTR [rip + lp_num], 999 ; jae 3f ; mov ebx, LP_LAYERS                    /* 999 taken: the writer fails and says so */
2:  mov edi, ebx ; call .Lthere ; jns 1b ; dec ebx ; jnz 2b
3:  pop rbx ; ret

/* loop_write -> eax = 1 when every layer is on disk (in the child) */
loop_write:
    push rbx ; push r12 ; push r13 ; sub rsp, 112 ; xor ebx, ebx ; mov r13d, [rip + loop_len] ; shl r13d, 2
    lea rsi, [rip + main_wav_tpl] ; mov rdi, rsp ; mov ecx, WAV_HDR ; rep movsb ; mov [rsp + 40], r13d ; lea eax, [r13 + 36] ; mov [rsp + 4], eax
1:  lea edi, [rbx + 1] ; lea rcx, [rsp + 48] ; call .Lname ; mov esi, O_NEW ; mov edx, 420 ; mov eax, NR_open ; syscall ; test eax, eax ; js 8f ; mov r12d, eax
    mov edi, r12d ; mov rsi, rsp ; mov edx, WAV_HDR ; call io_write_all ; test rax, rax ; js 8f
    lea rsi, [rip + lp_ptr] ; mov rsi, [rsi + rbx*8] ; mov edi, r12d ; mov edx, r13d ; call io_write_all ; test rax, rax ; js 8f
    mov edi, r12d ; call io_close ; inc ebx ; cmp ebx, [rip + loop_layers] ; jb 1b ; mov eax, 1 ; jmp 9f
8:  xor eax, eax
9:  add rsp, 112 ; pop r13 ; pop r12 ; pop rbx ; ret

/* loop_saved(ecx = 1 good, 2 failed) */
loop_saved:
    mov eax, 6 ; mov edx, 3 ; cmp ecx, 1 ; cmovne eax, edx ; mov [rip + perf_msg], eax ; mov eax, [rip + lp_num] ; mov [rip + perf_take], eax ; ret

/* .Lopen: the saved loop with the highest number. ponytail: reads in the sound thread, so a cold disk can hold up notes played meanwhile */
.Lopen:
    mov DWORD PTR [rip + lp_num], 1000
1:  dec DWORD PTR [rip + lp_num] ; jz .Lnone ; mov edi, 1 ; call .Lthere ; js 1b
    push rbx ; push r12 ; push r13 ; sub rsp, 112 ; xor ebx, ebx ; xor r13d, r13d
2:  lea edi, [rbx + 1] ; lea rcx, [rsp + 48] ; call .Lname ; mov esi, 2048 ; mov eax, NR_open ; syscall ; test eax, eax ; js 5f ; mov r12d, eax     /* O_NONBLOCK */
    mov edi, r12d ; mov rsi, rsp ; mov edx, WAV_HDR ; call io_read_all ; cmp rax, WAV_HDR ; jne 4f
    lea rsi, [rip + main_wav_tpl + 8] ; lea rdi, [rsp + 8] ; mov ecx, 32 ; repe cmpsb ; jne 4f                          /* our own format only */
    mov eax, [rsp + 40] ; cmp eax, LP_BYTES ; ja 4f ; cmp eax, LP_MIN*4 ; jb 4f ; xor edx, edx ; mov ecx, LB*4 ; div ecx ; test edx, edx ; jnz 4f
    mov eax, [rsp + 40] ; test ebx, ebx ; jnz 3f ; mov r13d, eax
3:  cmp eax, r13d ; jne 4f ; mov esi, ebx ; call .Lmap ; js 4f
    lea rsi, [rip + lp_ptr] ; mov rsi, [rsi + rbx*8] ; mov edi, r12d ; mov edx, r13d ; call io_read_all ; cmp rax, r13 ; je 6f
    lea rsi, [rip + lp_ptr] ; mov rdi, [rsi + rbx*8] ; mov QWORD PTR [rsi + rbx*8], 0 ; call .Lunmap
4:  mov edi, r12d ; call io_close
5:  add rsp, 112 ; mov eax, ebx ; shr r13d, 2 ; mov ecx, r13d ; pop r13 ; pop r12 ; pop rbx ; test eax, eax ; jz .Lnone
    mov [rip + loop_layers], eax ; mov [rip + loop_len], ecx ; call .Lloose ; call .Lplay ; jmp loop_fit
6:  mov edi, r12d ; call io_close ; inc ebx ; cmp ebx, LP_LAYERS ; jb 2b ; jmp 5b

/* loop_runs -> eax != 0 while the loop or the metronome needs the player, notes or not */
loop_runs:
    mov eax, [rip + loop_state] ; sub eax, 2 ; cmp eax, 3 ; sbb eax, eax ; or eax, [rip + click_on] ; or eax, [rip + arp_live] ; cmp DWORD PTR [rip + arp_mode], 0 ; je 3f ; or eax, [rip + perf_nheld]
3:  cmp DWORD PTR [rip + lp_edge], 1 ; ja 1f ; cmp QWORD PTR [rip + lp_drop], 0 ; je 2f
1:  or eax, 1                                                       /* one more block to fade out */
2:  ret

/* loop_mix(rdi = s16 stereo, LB frames, about to be played): add the loop, and store what was played */
loop_mix:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; mov rbx, rdi ; mov r12d, [rip + loop_pos] ; xor r15d, r15d
    lea rdi, [rip + lp_acc] ; xor eax, eax ; mov ecx, LB ; rep stosq
    /* layers */
    mov r14d, [rip + lp_edge] ; mov DWORD PTR [rip + lp_edge], 0
    mov eax, [rip + loop_state] ; sub eax, 3 ; cmp eax, 2 ; jb 1f ; mov DWORD PTR [rip + loop_at], -1 ; cmp r14d, 2 ; jne .Lmx_dr ; jmp 5f
1:  mov [rip + loop_at], r12d
5:  xor r13d, r13d
2:  cmp r13d, [rip + loop_layers] ; jae .Lmx_dr
    lea rsi, [rip + lp_ptr] ; mov rsi, [rsi + r13*8] ; lea rsi, [rsi + r12*4] ; mov eax, r13d ; inc r13d
    bt DWORD PTR [rip + loop_muted], eax ; jnc 6f ; bt DWORD PTR [rip + lp_muted], eax ; jc 2b                /* silent */
    inc r15d ; movss xmm0, [rip + .Lk_one] ; movss xmm1, [rip + .Lk_down] ; jmp 4f                            /* fades out */
6:  inc r15d ; bt DWORD PTR [rip + lp_muted], eax ; jnc 7f ; xorps xmm0, xmm0 ; movss xmm1, [rip + .Lk_up] ; jmp 4f
7:
    movss xmm0, [rip + .Lk_one] ; xorps xmm1, xmm1 ; cmp r14d, 1 ; jb 4f ; jne 3f ; xorps xmm0, xmm0 ; movss xmm1, [rip + .Lk_up] ; jmp 4f
3:  movss xmm1, [rip + .Lk_down]
4:  lea rdi, [rip + lp_acc] ; call .Lacc ; jmp 2b
.Lmx_dr:
    mov eax, [rip + loop_muted] ; mov [rip + lp_muted], eax
    mov r13, [rip + lp_drop] ; test r13, r13 ; jz .Lmx_w ; mov QWORD PTR [rip + lp_drop], 0
    inc r15d
    lea rsi, [r13 + r12*4] ; movss xmm0, [rip + .Lk_one] ; movss xmm1, [rip + .Lk_down] ; lea rdi, [rip + lp_acc] ; call .Lacc
    /* store */
.Lmx_w:
    cmp DWORD PTR [rip + lp_wr], 0 ; je .Lmx_p
    mov eax, r12d ; call .Lspot ; mov rsi, rbx ; movss xmm0, [rip + .Lk_one] ; xorps xmm1, xmm1
    cmp DWORD PTR [rip + lp_in], 0 ; je 1f ; mov DWORD PTR [rip + lp_in], 0 ; xorps xmm0, xmm0 ; movss xmm1, [rip + .Lk_up]
1:  mov eax, [rip + loop_state] ; cmp eax, 2 ; je 3f ; cmp eax, 3 ; je 2f ; cmp DWORD PTR [rip + lp_new], 0 ; je 3f
2:  cvtsi2ss xmm0, DWORD PTR [rip + lp_tail] ; mulss xmm0, [rip + .Lk_tail] ; xorps xmm1, xmm1 ; subss xmm1, [rip + .Lk_tail]
    sub DWORD PTR [rip + lp_tail], LB ; jg 3f ; mov DWORD PTR [rip + lp_wr], 0
3:  mov DWORD PTR [rip + lp_wrote], 1 ; call .Lmul
    /* remember this block and its level */
.Lmx_p:
    lea rdi, [rip + lp_prev] ; pxor xmm0, xmm0 ; mov ecx, LB/4
1:  movdqu xmm1, [rbx] ; movdqa [rdi], xmm1 ; pabsw xmm1, xmm1 ; pmaxuw xmm0, xmm1 ; add rbx, 16 ; add rdi, 16 ; dec ecx ; jnz 1b
    movdqa xmm1, xmm0 ; psrldq xmm1, 8 ; pmaxuw xmm0, xmm1 ; pmovzxwd xmm0, xmm0 ; pshufd xmm1, xmm0, 0x4E ; pmaxud xmm0, xmm1 ; pshufd xmm1, xmm0, 0xB1 ; pmaxud xmm0, xmm1
    movd [rip + lp_peak], xmm0 ; sub rbx, LB*4
    /* sum and limit; without a loop the sound stays as it is, bit for bit */
    or r15d, [rip + lp_gain] ; jz .Lmx_a
    mov rsi, rbx ; lea rdi, [rip + lp_acc] ; movss xmm0, [rip + .Lk_one] ; xorps xmm1, xmm1 ; call .Lacc
    lea rsi, [rip + lp_acc] ; pcmpeqd xmm3, xmm3 ; psrld xmm3, 1 ; movss xmm0, [rip + .Lk_top] ; shufps xmm0, xmm0, 0 ; mov ecx, LB/2
1:  movaps xmm1, [rsi] ; andps xmm1, xmm3 ; maxps xmm0, xmm1 ; add rsi, 16 ; dec ecx ; jnz 1b
    movhlps xmm1, xmm0 ; maxps xmm0, xmm1 ; movaps xmm1, xmm0 ; shufps xmm1, xmm1, 1 ; maxss xmm0, xmm1
    movss xmm2, [rip + .Lk_top] ; divss xmm2, xmm0                                                                    /* wanted gain */
    movss xmm0, [rip + lp_gain] ; cmp DWORD PTR [rip + lp_gain], 0 ; jne 2f ; movss xmm0, [rip + .Lk_one]
2:  movaps xmm1, xmm2 ; subss xmm1, xmm0 ; comiss xmm2, xmm0 ; jb 3f ; mulss xmm1, [rip + .Lk_rel]                      /* down within the block, up in 0.4 s */
3:  movaps xmm2, xmm0 ; addss xmm2, xmm1 ; mulss xmm1, [rip + .Lk_down] ; xorps xmm3, xmm3 ; subss xmm3, xmm1            /* per frame */
    movd ecx, xmm2 ; comiss xmm2, [rip + .Lk_near] ; jb 5f
    xor ecx, ecx ; mov edx, [rip + loop_state] ; sub edx, 3 ; cmp edx, 2 ; jae 5f ; mov ecx, 0x3F800000                  /* 1.0 */
5:  mov [rip + lp_gain], ecx
    mulss xmm0, [rip + .Lk_half] ; mulss xmm3, [rip + .Lk_half] ; shufps xmm0, xmm0, 0 ; shufps xmm3, xmm3, 0
    lea rsi, [rip + lp_acc] ; mov rdi, rbx ; mov ecx, LB
6:  movq xmm1, QWORD PTR [rsi] ; mulps xmm1, xmm0 ; cvtps2dq xmm1, xmm1 ; packssdw xmm1, xmm1 ; movd [rdi], xmm1 ; addps xmm0, xmm3
    add rsi, 8 ; add rdi, 4 ; dec ecx ; jnz 6b
    mov rdi, rbx ; mov rsi, rbx ; mov edx, LB ; call drum_sum                                                          /* twice the half, with its soft knee */
    /* advance */
.Lmx_a:
    mov eax, [rip + loop_state] ; sub eax, 2 ; cmp eax, 3 ; jae 2f ; add r12d, LB ; mov [rip + loop_pos], r12d
    test eax, eax ; jz 1f ; cmp r12d, [rip + loop_len] ; jb 2f ; mov DWORD PTR [rip + loop_pos], 0 ; jmp 2f
1:  mov eax, [rip + loop_due] ; test eax, eax ; jnz 3f ; cmp r12d, LP_BLOCKS*LB ; jb 2f ; call .Lclose ; mov eax, [rip + loop_due] ; test eax, eax ; jz 2f
3:  sub eax, [rip + loop_comp] ; mov ebx, r12d ; sub ebx, eax ; js 2f                                                            /* ebx = how late it closes */
    call .Lfold ; mov [rip + loop_pos], ebx ; mov eax, [rip + loop_comp] ; mov [rip + lp_lag], eax ; mov DWORD PTR [rip + loop_state], 3 ; mov eax, [rip + loop_len] ; mov [rip + lp_tail], eax
    test ebx, ebx ; jz 2f ; mov DWORD PTR [rip + lp_edge], 1
2:  pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

.section .note.GNU-stack,"",@progbits
