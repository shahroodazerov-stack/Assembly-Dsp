/*
 * CELLULOID 86 v3 — Ultra-Compact Pure x86-64 X11 Client (Chunk 1).
 * Raw /tmp/.X11-unix/X<N> core protocol, template packets, 1-scanline PutImage.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ X11_IOBUF_SIZE,    4096
.equ X11_AUDIO_FRAMES,  384
.equ X11_CW_EVENT_MASK, 0x0022806F

.equ SOCK_CLOEXEC, 0x80000
.equ NR_sendto,  44
.equ NR_uname,   63
.equ NR_unlink,  87
.equ NR_setpriority, 141
.equ MAP_SHARED, 1
.equ XS_FD,       0
.equ XS_WID,      4
.equ XS_GC,       8
.equ XS_ROOT,     12
.equ XS_BLACK,    16
.equ XS_SCREEN,   20              /* root width | height << 16 */
.equ XS_INLEN,    24
.equ XS_LASTKEY,  28
.equ XS_DIRTY,    40
.equ XS_TDIRTY,   41
.equ XS_GATE,     42
.equ XS_ENGON,    43
.equ XS_AUDOK,    44
.equ XS_AUDFAIL,  45
.equ XS_BTN,      46
.equ XS_FULL,     47              /* window contents lost: send every row */

.ifdef PLUG
.set MOUSE_UP, plug_release
.else
.set MOUSE_UP, perf_release
.endif
.equ FIT_MAX_W,   2560            /* 2x: a larger frame would outlast the 40 ms audio buffer */

.section .rodata.str,"a",@progbits
s_env_disp:  .asciz "DISPLAY"
s_x_path:    .asciz "/tmp/.X11-unix/X%u"
s_env_auth:  .asciz "XAUTHORITY"
s_env_home:  .asciz "HOME"
s_auth_path: .asciz "%s/.Xauthority"
s_auth_name: .ascii "MIT-MAGIC-COOKIE-1"
.equ AUTH_NAME, . - s_auth_name
s_e_disp:    .asciz "celluloid86: no display. DISPLAY must name a local X screen, such as :0\n"
s_e_conn:    .asciz "celluloid86: cannot reach the X server that DISPLAY names\n"
s_e_auth:    .asciz "celluloid86: the X server refused the connection: %s\n"
s_e_depth:   .asciz "celluloid86: the screen must use 24-bit color\n"
s_wm_class:  .ascii "c\0Celluloid86\0"
s_t_fmt:     .asciz "CELLULOID 86 | %u %u %u %u %u"

.section .rodata
s_t_offs:    .byte UI_CUR_PRESET, UI_PLAYING, UI_NOTE, UI_OCTAVE, UI_AUDIO_LIVE
.balign 16
.Lsc_shuf: .byte 0,4,1,5,2,6,3,7, 0,4,1,5,2,6,3,7
.Lsc_rnd:  .word 32,32,32,32,32,32,32,32
.Lcw_tpl:
    .byte 1, 0 ; .word 10 ; .long 0, 0 ; .word 0, 0, UI_WIDTH, UI_HEIGHT, 0, 1
    .long 0, 0x802, 0, X11_CW_EVENT_MASK
    .byte 55, 0 ; .word 4 ; .long 0, 0, 0

.section .bss
.balign 16
x11_st:        .zero 48
x11_ctx:       .zero UI_SIZE
x11_pfd:       .zero 16               /* pollfd[2]: X socket, MIDI port */
.balign 16
x11_put_hdr:   .zero 24
x11_band_buf:  .zero FIT_MAX_W * 4
.balign 16
x11_row:       .zero UI_BAND_BYTES + 16      /* one canvas row after the vertical blend */
x11_crc:       .zero UI_HEIGHT * 4        /* checksum of each canvas row as last sent */
x11_chg:       .zero UI_HEIGHT + 1        /* row differs from the window */
.balign 4
x11_fit:       .zero 24               /* frame width, height, x, y in the window; 16.16 canvas step per pixel in x, y */
.balign 16
x11_io_buf:    .zero X11_IOBUF_SIZE
x11_audio_buf: .zero X11_AUDIO_FRAMES * 4
x11_title_req: .zero 192
.balign 4
.balign 8
x11_err:       .zero 8                /* why no window could be opened */
x11_exp_pid:   .zero 4                /* running export child, 0 = none */
x11_song_pid:  .zero 4                /* running song render, 0 = none */

.section .text

/* .Lxw(rsi = data, edx = bytes) -> eax < 0 on error. A busy X server never starves the audio:
 * while its socket is full, keep rendering sound instead of waiting. */
.Lxw:
    push rbx ; push r13 ; mov rbx, rsi ; mov r13d, edx
.Lxs_l:
    mov eax, NR_sendto ; mov edi, [rbp + XS_FD] ; mov rsi, rbx ; mov edx, r13d ; mov r10d, 0x4040     /* DONTWAIT | NOSIGNAL */
    xor r8d, r8d ; xor r9d, r9d ; syscall ; test rax, rax ; js .Lxs_e
    add rbx, rax ; sub r13d, eax ; jnz .Lxs_l ; xor eax, eax ; jmp .Lxs_r
.Lxs_e:
    cmp rax, -4 ; je .Lxs_l ; cmp rax, -11 ; jne .Lxs_f
    cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Lxs_w ; cmp BYTE PTR [rbp + XS_ENGON], 0 ; je .Lxs_w
    call .Laud_block ; test eax, eax ; jnz .Lxs_l        /* paced by the player; a dead one falls through */
.Lxs_w:
.ifdef PLUG
    cmp DWORD PTR [rip + cg_quit], 0 ; jne .Lxs_f
.endif
    push 0 ; mov eax, [rbp + XS_FD] ; mov [rsp], eax ; mov BYTE PTR [rsp + 4], 4       /* POLLOUT */
    mov eax, NR_poll ; mov rdi, rsp ; mov esi, 1 ; mov edx, 100 ; syscall ; pop rax ; jmp .Lxs_l
.Lxs_f: mov eax, -1
.Lxs_r: pop r13 ; pop rbx ; ret

/* Render one block to the player and the running take -> eax = 0 when the player is gone */
.Laud_block:
    push rbx ; lea rbx, [rip + x11_audio_buf] ; mov rdi, rbx ; mov esi, X11_AUDIO_FRAMES ; call lay_live ; mov rdi, rbx ; call loop_mix
    mov rdi, rbx ; mov esi, X11_AUDIO_FRAMES ; call perf_rec_write ; mov rdi, rbx ; call click_mix           /* heard, not recorded */
    mov rdi, rbx ; mov esi, X11_AUDIO_FRAMES ; call ui_meter ; mov esi, X11_AUDIO_FRAMES
    mov rdi, rbx ; call audio_live_write ; test eax, eax ; jz .Lab_r
    inc DWORD PTR [r12 + UI_TICK] ; mov eax, 1
.Lab_r: pop rbx ; ret

/* Export in a child process: it owns a copy of the engine, so live notes keep sounding */
.Lexport:
    cmp DWORD PTR [rip + x11_exp_pid], 0 ; jne .Lex_r
    mov eax, [r12 + UI_CUR_PRESET] ; mov [r12 + UI_EXPORT_CUE], eax
    mov eax, NR_fork ; syscall ; test eax, eax ; js .Lex_f ; jz .Lex_c ; mov [rip + x11_exp_pid], eax
.Lex_r: ret
.Lex_f: mov DWORD PTR [r12 + UI_EXPORT_FLASH], 2 ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; ret
.Lex_c: call .Lchild ; call lay_export_on ; call .Lload_vargs ; call main_export_cue_wav ; mov edi, 2 ; sub edi, eax ; mov eax, NR_exit_group ; syscall

/* Forked child: let go of the window, player and MIDI port, and leave the CPU to the live sound */
.Lchild:
    push rbx ; mov ebx, 255
.Lch_l: mov edi, ebx ; call io_close ; dec ebx ; cmp ebx, 2 ; ja .Lch_l ; pop rbx
    mov eax, NR_setpriority ; xor edi, edi ; xor esi, esi ; mov edx, 10 ; syscall ; ret

/* .Lreap(rdi = pid variable) -> ecx = 0 none or still running, 1 finished well (exit code 1), 2 failed */
.Lreap:
    xor ecx, ecx ; push rdi ; push rcx ; mov edi, [rdi] ; test edi, edi ; jz .Lre_n
    mov rsi, rsp ; mov eax, NR_wait4 ; mov edx, 1 ; xor r10d, r10d ; syscall ; test eax, eax ; jz .Lre_n
    movzx eax, WORD PTR [rsp] ; xor ecx, ecx ; cmp eax, 0x100 ; setne cl ; inc ecx
    pop rax ; pop rdi ; mov DWORD PTR [rdi], 0 ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; ret
.Lre_n: pop rcx ; pop rdi ; ret

.Lexport_poll:
    lea rdi, [rip + x11_exp_pid] ; call .Lreap ; test ecx, ecx ; jz .Lex_r ; mov [r12 + UI_EXPORT_FLASH], ecx ; ret

/* Save the loop in a child as well */
.Lloop_poll:
    lea rdi, [rip + loop_save_pid] ; call .Lreap ; test ecx, ecx ; jnz loop_saved
    xor eax, eax ; cmp [rip + loop_save_req], eax ; je .Lex_r ; cmp [rip + loop_save_pid], eax ; jne .Lex_r ; mov [rip + loop_save_req], eax
    call loop_number ; mov eax, NR_fork ; syscall ; test eax, eax ; jz 1f ; mov ecx, 2 ; js loop_saved ; mov [rip + loop_save_pid], eax ; ret
1:  call .Lchild ; call loop_write ; mov edi, 2 ; sub edi, eax ; mov eax, NR_exit_group ; syscall

/* Render the song chosen in the panel in a child, like the command line does. It keeps
 * running if the window closes. */
.Lsong:
    mov edi, [rip + x11_song_pid] ; xor eax, eax ; xchg eax, [r12 + UI_SONG_REQ]
    cmp eax, 1 ; jb .Lsn_p ; je .Lsn_go
    test edi, edi ; jz .Lsn_p ; mov DWORD PTR [r12 + UI_SONG_MSG], 3 ; mov esi, 9 ; mov eax, NR_kill ; syscall ; jmp .Lsn_p
.Lsn_go:
    test edi, edi ; jnz .Lsn_p ; mov rax, [rip + perf_prog] ; test rax, rax ; jnz .Lsn_z
    xor edi, edi ; mov esi, 4096 ; mov edx, PROT_READ|PROT_WRITE ; mov r10d, MAP_SHARED|MAP_ANONYMOUS
    mov r8, -1 ; xor r9d, r9d ; mov eax, NR_mmap ; syscall ; test rax, rax ; js .Lsn_f ; mov [rip + perf_prog], rax
.Lsn_z: and QWORD PTR [rax], 0 ; and QWORD PTR [rax + 8], 0
    mov eax, NR_fork ; syscall ; test eax, eax ; js .Lsn_f ; jz .Lsn_c
    mov [rip + x11_song_pid], eax ; mov DWORD PTR [r12 + UI_SONG_MSG], 0 ; mov DWORD PTR [r12 + UI_SONG_PCT], 1 ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; ret
.Lsn_c:
    call .Lchild ; call perf_quiet ; xor r9d, r9d ; lea rax, [rip + ui_sparts] ; cmp [rax], r9b ; cmovne r9, rax
    lea rdi, [rip + ui_spath] ; lea rsi, [rip + ui_sout] ; mov edx, [r12 + UI_CUR_PRESET] ; mov ecx, [r12 + UI_VOICING] ; lea r8, [r12 + UI_MACROS]
    call perf_render_midi ; xor edi, edi ; test eax, eax ; sete dil ; inc edi ; mov eax, NR_exit_group ; syscall
.Lsn_f: mov DWORD PTR [r12 + UI_SONG_MSG], 2 ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; ret
.Lsn_p:
    lea rdi, [rip + x11_song_pid] ; call .Lreap ; test ecx, ecx ; jnz .Lsn_d ; cmp [rip + x11_song_pid], ecx ; je .Lex_r
    mov r8, [rip + perf_prog] ; mov rcx, [r8 + 8] ; test rcx, rcx ; jz .Lex_r
    imul rax, [r8], 100 ; xor edx, edx ; div rcx ; mov ecx, 99 ; cmp rax, rcx ; cmova rax, rcx ; inc eax     /* ring-out is not in the total */
    cmp eax, [r12 + UI_SONG_PCT] ; je .Lex_r ; mov [r12 + UI_SONG_PCT], eax ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; ret
.Lsn_d:
    mov DWORD PTR [r12 + UI_SONG_PCT], 0 ; cmp ecx, 1 ; je .Lsn_k ; push rcx
    lea rdi, [rip + ui_sout] ; mov eax, NR_unlink ; syscall ; pop rcx                /* ours: the name was free at the start */
    cmp DWORD PTR [r12 + UI_SONG_MSG], 3 ; je .Lex_r
.Lsn_k: mov [r12 + UI_SONG_MSG], ecx ; ret

.Lxr: mov edi, [rbp + XS_FD] ; mov r8, rdx ; call io_read_all ; cmp rax, r8 ; sete al ; movzx eax, al ; dec eax ; ret

.Lset_prop2:
    lea r8, [rip + x11_title_req] ; lea ecx, [rdx + 3] ; and ecx, -4 ; add ecx, 24
    mov DWORD PTR [r8 + rcx - 4], 0 ; mov BYTE PTR [r8], 18 ; mov eax, ecx ; shr eax, 2 ; mov [r8 + 2], ax
    mov eax, [rbp + XS_WID] ; mov [r8 + 4], eax ; mov [r8 + 8], edi
    mov DWORD PTR [r8 + 12], 31 ; mov DWORD PTR [r8 + 16], 8 ; mov [r8 + 20], edx
    push rcx ; lea rdi, [r8 + 24] ; mov ecx, edx ; rep movsb ; pop rdx
    mov rsi, r8 ; jmp .Lxw

.Lupd_title:
    sub rsp, 120 ; xor ecx, ecx ; lea rdx, [rip + s_t_offs]
.Lut_l: movzx eax, BYTE PTR [rdx + rcx] ; mov eax, [r12 + rax] ; mov [rsp + rcx*8], rax ; inc ecx ; cmp ecx, 5 ; jb .Lut_l
    lea rdi, [rsp + 40] ; lea rsi, [rip + s_t_fmt] ; mov rdx, rsp ; call io_fmt
    mov edi, 39 ; lea rsi, [rsp + 40] ; mov edx, eax ; call .Lset_prop2 ; add rsp, 120 ; ret

/* Tell ui.s which character every key types, from the first two core keymap columns.
 * ponytail: read once, first layout group only; re-read on MappingNotify if live switching matters. */
.Lread_keymap:
    push rbx ; push r13 ; push r14 ; lea rbx, [rip + x11_io_buf]
    mov DWORD PTR [rbx], 101 | (2 << 16) ; mov DWORD PTR [rbx + 4], 8 | (248 << 8)
    mov rsi, rbx ; mov edx, 8 ; call .Lxw ; test eax, eax ; js .Lrk_r
    mov rsi, rbx ; mov edx, 32 ; call .Lxr ; test eax, eax ; js .Lrk_r
    movzx r13d, BYTE PTR [rbx + 1] ; mov eax, -1 ; cmp BYTE PTR [rbx], 1 ; jne .Lrk_r ; cmp r13d, 1 ; jb .Lrk_r ; mov r14d, 8
.Lrk_l:
    mov DWORD PTR [rbx + 4], 0 ; mov rsi, rbx ; lea edx, [r13*4] ; call .Lxr ; test eax, eax ; js .Lrk_r
    mov edi, r14d ; mov esi, [rbx] ; mov edx, [rbx + 4] ; call ui_keymap
    inc r14d ; cmp r14d, 256 ; jb .Lrk_l ; xor eax, eax
.Lrk_r: pop r14 ; pop r13 ; pop rbx ; ret

/* .Lcookie(rdi = 36 bytes, r13d = display number) -> eax = 1 with the user's password for that display in them:
 * the protocol name, 2 zero bytes, 16 bytes of data. An entry for this machine's name wins; else the display's
 * first one, because a machine may be renamed after login. ponytail: reads the first 10 KB of the file only. */
.Lcookie:
    push rbx ; push r14 ; push r15 ; sub rsp, 400 ; mov rbx, rdi ; xor r14d, r14d
    lea rdi, [rip + s_env_auth] ; call io_getenv ; test rax, rax ; jnz .Lck_o
    lea rdi, [rip + s_env_home] ; call io_getenv ; test rax, rax ; jz .Lck_r ; mov [rsp], rax ; mov rdi, rax ; call io_strlen ; cmp rax, 200 ; ja .Lck_r
    lea rdi, [rsp + 8] ; lea rsi, [rip + s_auth_path] ; mov rdx, rsp ; call io_fmt ; lea rax, [rsp + 8]
.Lck_o:
    mov rdi, rax ; xor esi, esi ; mov eax, NR_open ; syscall ; test eax, eax ; js .Lck_r ; mov r15d, eax
    mov edi, eax ; lea rsi, [rip + x11_band_buf] ; mov edx, FIT_MAX_W*4 ; call io_read_all ; xchg r15d, eax ; mov edi, eax ; call io_close
    test r15d, r15d ; jle .Lck_r ; mov rdi, rsp ; mov eax, NR_uname ; syscall
    lea r8, [rip + x11_band_buf] ; add r15, r8                          /* family, then address, number, name, data: u16 length each, big-endian */
.Lck_l:
    lea rax, [r8 + 2] ; cmp rax, r15 ; ja .Lck_r ; movzx r11d, WORD PTR [r8] ; mov r8, rax ; xor ecx, ecx
.Lck_f: /* the four fields: pointers to rsp + 400 - 64, lengths to - 32 */
    lea rax, [r8 + 2] ; cmp rax, r15 ; ja .Lck_r ; movzx edx, WORD PTR [r8] ; xchg dl, dh ; mov [rsp + rcx*8 + 336], rax ; mov [rsp + rcx*8 + 368], rdx
    lea r8, [rax + rdx] ; cmp r8, r15 ; ja .Lck_r ; inc ecx ; cmp ecx, 4 ; jb .Lck_f
    cmp DWORD PTR [rsp + 384], AUTH_NAME ; jne .Lck_l ; cmp DWORD PTR [rsp + 392], 16 ; jne .Lck_l
    mov rsi, [rsp + 352] ; lea rdi, [rip + s_auth_name] ; mov ecx, AUTH_NAME ; repe cmpsb ; jne .Lck_l
    mov rsi, [rsp + 344] ; mov ecx, [rsp + 376] ; test ecx, ecx ; jz .Lck_n ; xor eax, eax      /* no number = any display */
1:  movzx edx, BYTE PTR [rsi] ; inc rsi ; lea eax, [rax + rax*4] ; lea eax, [rdx + rax*2 - '0'] ; dec ecx ; jnz 1b ; cmp eax, r13d ; jne .Lck_l
.Lck_n:
    xor r9d, r9d ; cmp r11d, 0xFFFF ; je 2f ; cmp r11d, 1 ; jne .Lck_l                          /* wild, or local (256): not a network address */
    mov rsi, [rsp + 336] ; mov ecx, [rsp + 368] ; cmp ecx, 64 ; ja .Lck_l ; lea rdi, [rsp + 65] ; cmp BYTE PTR [rdi + rcx], 0 ; jne 1f ; repe cmpsb ; je 2f
1:  inc r9d ; test r14d, r14d ; jnz .Lck_l                               /* another name: keep only the first such entry */
2:  mov r14d, 1 ; mov rdi, rbx ; lea rsi, [rip + s_auth_name] ; mov ecx, AUTH_NAME ; rep movsb ; xor eax, eax ; stosw
    mov rsi, [rsp + 360] ; mov ecx, 16 ; rep movsb ; test r9d, r9d ; jnz .Lck_l
.Lck_r: mov eax, r14d ; add rsp, 400 ; pop r15 ; pop r14 ; pop rbx ; ret

.Lconnect_x:
    push rbx ; push r13 ; push r14 ; sub rsp, 136
    lea rax, [rip + s_e_disp] ; mov [rip + x11_err], rax
    lea rdi, [rip + s_env_disp] ; call io_getenv ; test rax, rax ; jz .Lcx_e ; mov rsi, rax
.Lcx_s: mov al, [rsi] ; test al, al ; jz .Lcx_e ; inc rsi ; cmp al, ':' ; jne .Lcx_s
    xor eax, eax ; xor ecx, ecx
.Lcx_d: movzx edx, BYTE PTR [rsi] ; sub edx, '0' ; cmp edx, 9 ; ja .Lcx_dd
    imul eax, eax, 10 ; add eax, edx ; inc ecx ; inc rsi ; jmp .Lcx_d
.Lcx_dd: test ecx, ecx ; jz .Lcx_e ; mov [rsp + 120], rax ; lea rcx, [rip + s_e_conn] ; mov [rip + x11_err], rcx
    mov WORD PTR [rsp], AF_UNIX ; lea rdi, [rsp + 2] ; lea rsi, [rip + s_x_path] ; lea rdx, [rsp + 120] ; call io_fmt
    lea r13d, [rax + 3]
    mov eax, NR_socket ; mov edi, AF_UNIX ; mov esi, SOCK_STREAM | SOCK_CLOEXEC ; xor edx, edx ; syscall ; test rax, rax ; js .Lcx_e
    mov [rbp + XS_FD], eax ; mov edi, eax ; mov eax, NR_connect ; mov rsi, rsp ; mov edx, r13d ; syscall ; test rax, rax ; js .Lcx_e
    mov r13d, [rsp + 120] ; lea rdi, [rsp + 12] ; call .Lcookie ; mov edx, 12 ; imul ecx, eax, 36 ; add edx, ecx
    imul ecx, eax, 16 ; mov [rsp + 8], ecx ; imul ecx, eax, AUTH_NAME << 16 ; mov [rsp + 4], ecx ; mov DWORD PTR [rsp], 0xB006C
    mov rsi, rsp ; call .Lxw ; test eax, eax ; js .Lcx_e
    lea rbx, [rip + x11_io_buf] ; mov rsi, rbx ; mov edx, 8 ; call .Lxr ; test eax, eax ; js .Lcx_e
    cmp BYTE PTR [rbx], 1 ; jne .Lcx_no
    movzx r13d, WORD PTR [rbx + 6] ; shl r13d, 2
    mov r14d, r13d ; mov eax, X11_IOBUF_SIZE - 8 ; cmp r14d, eax ; cmova r14d, eax
    lea rsi, [rbx + 8] ; mov edx, r14d ; call .Lxr ; test eax, eax ; js .Lcx_e ; sub r13d, r14d
    movzx eax, WORD PTR [rbx + 24] ; add eax, 3 ; and eax, -4
    movzx ecx, BYTE PTR [rbx + 29] ; shl ecx, 3 ; add eax, ecx ; lea rcx, [rbx + rax + 40]
    mov eax, [rcx] ; mov [rbp + XS_ROOT], eax ; mov eax, [rcx + 12] ; mov [rbp + XS_BLACK], eax
    lea rax, [rip + s_e_depth] ; mov [rip + x11_err], rax ; cmp BYTE PTR [rcx + 38], 24 ; jne .Lcx_e ; mov eax, [rcx + 20] ; mov [rbp + XS_SCREEN], eax
.ifdef PLUG
    mov eax, [rcx + 4] ; mov [rip + cg_cmap], eax ; mov eax, [rcx + 32] ; mov [rip + cg_visual], eax
.endif
    mov r8d, [rbx + 12] ; mov r9d, [rbx + 16]
    mov eax, r9d ; and eax, 1 ; or eax, r8d ; mov [rbp + XS_WID], eax
    and r9d, 2 ; or r9d, r8d ; mov [rbp + XS_GC], r9d
.Lcx_dr: test r13d, r13d ; jz .Lcx_cw
    mov edx, r13d ; mov eax, X11_IOBUF_SIZE ; cmp edx, eax ; cmova edx, eax ; mov r14d, edx
    mov rsi, rbx ; call .Lxr ; test eax, eax ; js .Lcx_e ; sub r13d, r14d ; jmp .Lcx_dr
.Lcx_cw:
    call .Lread_keymap ; test eax, eax ; js .Lcx_e
.ifdef PLUG                            /* clap_ui.s creates the window; here only its first size, with room for the host's own frame */
    mov edi, UI_WIDTH ; mov esi, UI_HEIGHT ; movzx eax, WORD PTR [rbp + XS_SCREEN + 2] ; cmp eax, UI_HEIGHT + 160 ; jae .Lcx_ps
    lea esi, [rax - 160] ; lea eax, [rsi*8] ; mov ecx, 5 ; xor edx, edx ; div ecx ; mov edi, eax
.Lcx_ps: shl esi, 16 ; or esi, edi ; mov [rip + cg_want], esi ; jmp .Lcx_ok
.endif
    mov rdi, rsp ; lea rsi, [rip + .Lcw_tpl] ; mov ecx, 56 ; rep movsb
    /* start smaller on a screen that cannot hold 1280x800, leaving room for panels */
    mov edi, UI_WIDTH ; mov esi, UI_HEIGHT ; movzx eax, WORD PTR [rbp + XS_SCREEN] ; movzx ecx, WORD PTR [rbp + XS_SCREEN + 2]
    cmp ecx, esi ; jae .Lcx_w ; lea esi, [rcx - 80] ; lea edx, [rsi*8] ; push rax ; mov eax, edx ; mov ecx, 5 ; xor edx, edx ; div ecx ; mov edi, eax ; pop rax
.Lcx_w: cmp edi, eax ; cmova edi, eax ; mov [rsp + 16], di ; mov [rsp + 18], si ; call .Lfit
    mov eax, [rbp + XS_WID] ; mov [rsp + 4], eax ; mov [rsp + 48], eax
    mov eax, [rbp + XS_ROOT] ; mov [rsp + 8], eax ; mov eax, [rbp + XS_BLACK] ; mov [rsp + 32], eax
    mov eax, [rbp + XS_GC] ; mov [rsp + 44], eax
    mov rsi, rsp ; mov edx, 56 ; call .Lxw ; test eax, eax ; js .Lcx_e
    mov edi, 67 ; lea rsi, [rip + s_wm_class] ; mov edx, 14 ; call .Lset_prop2 ; test eax, eax ; js .Lcx_e
    call .Lupd_title ; test eax, eax ; js .Lcx_e
    mov QWORD PTR [rsp], 0x00020008 ; mov eax, [rbp + XS_WID] ; mov [rsp + 4], eax
    mov rsi, rsp ; mov edx, 8 ; call .Lxw ; test eax, eax ; jns .Lcx_ok
.Lcx_no: /* the server says why */
    movzx edx, BYTE PTR [rbx + 1] ; lea rsi, [rbx + 8] ; mov BYTE PTR [rsi + rdx], 0 ; mov [rsp], rsi ; call .Lxr
    lea rdi, [rip + x11_audio_buf] ; mov [rip + x11_err], rdi ; lea rsi, [rip + s_e_auth] ; mov rdx, rsp ; call io_fmt
.Lcx_e: mov eax, -1 ; jmp .Lcx_r
.Lcx_ok: xor eax, eax
.Lcx_r: add rsp, 136 ; pop r14 ; pop r13 ; pop rbx ; ret

/* .Lfit(edi = window width, esi = height): largest centred 8:5 frame, up to 2x */
.Lfit:
    lea r8, [rip + x11_fit]
    lea eax, [rsi*8] ; mov ecx, 5 ; xor edx, edx ; div ecx ; cmp eax, edi ; cmova eax, edi
    mov ecx, 64 ; mov edx, FIT_MAX_W ; call io_clamp ; mov [r8], eax
    lea ecx, [rax + rax*4] ; shr ecx, 3 ; mov [r8 + 4], ecx
    sub edi, eax ; sar edi, 1 ; mov [r8 + 8], edi ; sub esi, ecx ; sar esi, 1 ; mov [r8 + 12], esi
    lea esi, [rax - 1] ; mov eax, (UI_WIDTH - 1) << 16 ; xor edx, edx ; div esi ; mov [r8 + 16], eax
    dec ecx ; mov eax, (UI_HEIGHT - 1) << 16 ; xor edx, edx ; div ecx ; mov [r8 + 20], eax ; ret

/* .Lscale(r13d = frame row): bilinear row of the canvas -> x11_band_buf */
.Lscale:
    mov eax, r13d ; imul eax, [rip + x11_fit + 20] ; mov ecx, eax ; shr ecx, 16 ; shr eax, 9 ; and eax, 127
    movd xmm4, eax ; pshuflw xmm4, xmm4, 0 ; punpcklqdq xmm4, xmm4
    neg eax ; add eax, 128 ; movd xmm5, eax ; pshuflw xmm5, xmm5, 0 ; punpcklqdq xmm5, xmm5 ; pxor xmm6, xmm6
    imul esi, ecx, UI_BAND_BYTES ; add rsi, [rip + ui_st + 40] ; lea rdi, [rsi + UI_BAND_BYTES]
    cmp ecx, UI_HEIGHT - 1 ; cmovae rdi, rsi ; lea r8, [rip + x11_row] ; xor ecx, ecx
.Lsc_v:
    movdqu xmm0, [rsi + rcx] ; movdqu xmm1, [rdi + rcx] ; movdqa xmm2, xmm0 ; movdqa xmm3, xmm1
    punpcklbw xmm0, xmm6 ; punpckhbw xmm2, xmm6 ; punpcklbw xmm1, xmm6 ; punpckhbw xmm3, xmm6
    pmullw xmm0, xmm5 ; pmullw xmm2, xmm5 ; pmullw xmm1, xmm4 ; pmullw xmm3, xmm4
    paddw xmm0, xmm1 ; paddw xmm2, xmm3 ; psrlw xmm0, 7 ; psrlw xmm2, 7 ; packuswb xmm0, xmm2 ; movdqa [r8 + rcx], xmm0
    add ecx, 16 ; cmp ecx, UI_BAND_BYTES ; jb .Lsc_v
    lea rdi, [rip + x11_band_buf] ; xor edx, edx ; mov r9d, [rip + x11_fit] ; mov r10d, [rip + x11_fit + 16]
    movdqa xmm2, [rip + .Lsc_shuf] ; movdqa xmm3, [rip + .Lsc_rnd]
.Lsc_h:
    mov eax, edx ; shr eax, 16 ; movq xmm0, QWORD PTR [r8 + rax*4] ; pshufb xmm0, xmm2
    mov eax, edx ; shr eax, 10 ; and eax, 63 ; mov ecx, eax ; shl ecx, 8 ; sub ecx, eax ; add ecx, 64    /* weights 64-f, f */
    movd xmm1, ecx ; pshuflw xmm1, xmm1, 0 ; pmaddubsw xmm0, xmm1 ; paddw xmm0, xmm3 ; psrlw xmm0, 6 ; packuswb xmm0, xmm0
    movd [rdi], xmm0 ; add rdi, 4 ; add edx, r10d ; dec r9d ; jnz .Lsc_h ; ret

.Lredraw:
    push rbx ; push r13 ; push r14 ; push r15 ; lea rbx, [rip + x11_put_hdr] ; lea r14, [rip + x11_fit]
    mov rdi, r12 ; xor esi, esi ; lea rdx, [rip + x11_band_buf] ; call ui_render_band      /* row 0 draws the canvas */
    /* only rows that changed are scaled and sent, so a playing frame costs little more than the scope */
    lea r8, [rip + x11_crc] ; lea r9, [rip + x11_chg] ; mov rsi, [rip + ui_st + 40] ; xor ecx, ecx ; movzx r10d, BYTE PTR [rbp + XS_FULL]
    mov BYTE PTR [rbp + XS_FULL], 0
.Lrd_c:
    xor eax, eax ; mov edx, UI_BAND_BYTES / 8
.Lrd_h: crc32 rax, QWORD PTR [rsi] ; add rsi, 8 ; dec edx ; jnz .Lrd_h
    cmp eax, [r8 + rcx*4] ; mov [r8 + rcx*4], eax ; setne al ; or eax, r10d ; mov [r9 + rcx], al
    inc ecx ; cmp ecx, UI_HEIGHT ; jb .Lrd_c
    mov r15d, [r14] ; lea eax, [r15 + 6] ; shl eax, 16 ; or eax, 0x0248 ; mov [rbx], eax
    mov rax, [rbp + XS_WID] ; mov [rbx + 4], rax ; lea eax, [r15 + 0x10000] ; mov [rbx + 12], eax
    mov eax, [r14 + 8] ; mov [rbx + 16], ax ; mov DWORD PTR [rbx + 20], 24 << 8 ; xor r13d, r13d
.Lrd_y:
    cmp r13d, [r14 + 4] ; jae .Lrd_ok
    lea r9, [rip + x11_chg] ; mov eax, r13d ; cmp r15d, UI_WIDTH ; je .Lrd_1
    imul eax, [r14 + 20] ; shr eax, 16 ; cmp WORD PTR [r9 + rax], 0 ; je .Lrd_n ; call .Lscale ; jmp .Lrd_w
.Lrd_1: cmp BYTE PTR [r9 + rax], 0 ; je .Lrd_n ; mov rdi, r12 ; mov esi, r13d ; lea rdx, [rip + x11_band_buf] ; test esi, esi ; jz .Lrd_w ; call ui_render_band
.Lrd_w:
    mov eax, [r14 + 12] ; add eax, r13d ; mov [rbx + 18], ax ; mov rsi, rbx ; lea edx, [r15*4 + 24] ; call .Lxw ; test eax, eax ; js .Lrd_e
.Lrd_n: inc r13d ; jmp .Lrd_y
.Lrd_ok: xor eax, eax ; jmp .Lrd_r
.Lrd_e: mov eax, -1
.Lrd_r: pop r15 ; pop r14 ; pop r13 ; pop rbx ; ret

.Lpump:
    push rbx ; push r13 ; push r14 ; push r15 ; mov ebx, edi
    lea r13, [rip + x11_pfd] ; mov ecx, [rbp + XS_FD] ; mov [r13], ecx ; mov DWORD PTR [r13 + 4], 1
    mov ecx, [rip + perf_midi_fd1] ; dec ecx ; mov [r13 + 8], ecx ; mov DWORD PTR [r13 + 12], 1
.Lp_pr: mov eax, NR_poll ; mov rdi, r13 ; mov esi, 2 ; mov edx, ebx ; syscall
    cmp rax, -4 ; je .Lp_pr ; test rax, rax ; js .Lp_er ; jz .Lp_0
    test WORD PTR [r13 + 6], 0x39 ; jz .Lp_0
    mov ecx, [rbp + XS_INLEN] ; lea rsi, [rip + x11_io_buf] ; add rsi, rcx ; mov edx, X11_IOBUF_SIZE ; sub edx, ecx ; jle .Lp_er
.Lp_rr: xor eax, eax ; mov edi, [rbp + XS_FD] ; syscall ; cmp rax, -4 ; je .Lp_rr ; test rax, rax ; jle .Lp_er
    add eax, [rbp + XS_INLEN] ; mov [rbp + XS_INLEN], eax
    mov r14d, eax ; shr r14d, 5 ; mov r15d, eax ; and r15d, 31
    lea r13, [rip + x11_io_buf] ; mov ebx, 1 ; test r14d, r14d ; jz .Lp_tl
.Lp_pk:
    movzx eax, BYTE PTR [r13] ; and eax, 0x7f
    cmp eax, 2 ; je .Lp_k ; cmp eax, 3 ; je .Lp_ku ; cmp eax, 10 ; je .Lp_fo ; cmp eax, 4 ; je .Lp_b ; cmp eax, 5 ; je .Lp_rl ; cmp eax, 6 ; je .Lp_mt ; cmp eax, 8 ; je .Lp_mt
    cmp eax, 17 ; je .Lp_q ; cmp eax, 22 ; je .Lp_sz ; mov edx, 0x00081000 ; bt edx, eax ; jc .Lp_ex ; cmp eax, 33 ; jne .Lp_nx
.Lp_sz: movzx edi, WORD PTR [r13 + 20] ; movzx esi, WORD PTR [r13 + 22] ; call .Lfit
.Lp_ex: mov BYTE PTR [rbp + XS_FULL], 1
.Lp_d: mov BYTE PTR [rbp + XS_DIRTY], 1 ; jmp .Lp_nx
.ifdef PLUG
.Lp_k: cmp BYTE PTR [rip + ui_smode], 0 ; je .Lp_nx ; movzx esi, BYTE PTR [r13 + 1] ; mov rdi, r12 ; call ui_key ; jmp .Lp_ck
.Lp_ku: jmp .Lp_nx
.Lp_fo: call .Lfocus_out ; jmp .Lp_d
.else
.Lp_k:
    movzx esi, BYTE PTR [r13 + 1] ; mov edx, [r13 + 4] ; call perf_key_down ; test eax, eax ; jns .Lp_ck
    movzx esi, BYTE PTR [r13 + 1] ; mov rdi, r12 ; call ui_key ; cmp eax, 2 ; je .Lp_q ; jmp .Lp_ck
.Lp_ku: movzx esi, BYTE PTR [r13 + 1] ; mov edx, [r13 + 4] ; call perf_key_up ; jmp .Lp_nx
.Lp_fo: call perf_focus_out ; jmp .Lp_d
.endif
.Lp_b:
    call .Lp_xy ; movzx ecx, BYTE PTR [r13 + 1] ; cmp ecx, 1 ; je .Lp_b1 ; cmp ecx, 3 ; je .Lp_b3
    lea ecx, [rcx*2 - 9] ; lea eax, [rcx + 1] ; test eax, -3 ; jnz .Lp_nx     /* 4 = wheel up, 5 = down */
    call ui_wheel ; jmp .Lp_ck
.Lp_b3: call ui_rclick ; jmp .Lp_ck
.Lp_b1: mov BYTE PTR [rbp + XS_BTN], 1 ; call ui_click
.Lp_ck: mov BYTE PTR [rip + ui_tip], 2 ; test eax, eax ; jz .Lp_nx ; mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; jmp .Lp_nx
.Lp_rl: cmp BYTE PTR [r13 + 1], 1 ; jne .Lp_nx ; mov BYTE PTR [rbp + XS_BTN], 0 ; mov rdi, r12 ; call ui_release ; xor edi, edi ; call MOUSE_UP ; jmp .Lp_d
.Lp_mt: call .Lp_xy ; cmp BYTE PTR [rbp + XS_BTN], 0 ; je .Lp_hv
    call ui_drag ; jmp .Lp_mr
.Lp_hv: call ui_hover
.Lp_mr: test eax, eax ; jnz .Lp_d
.Lp_nx: add r13, 32 ; dec r14d ; jnz .Lp_pk
.Lp_tl:
    mov [rbp + XS_INLEN], r15d ; test r15d, r15d ; jz .Lp_r
    lea rdi, [rip + x11_io_buf] ; mov rsi, r13 ; mov ecx, r15d ; rep movsb ; jmp .Lp_r
.Lp_xy: /* window -> canvas coordinates */
    lea rdi, [rip + x11_fit]
    movsx eax, WORD PTR [r13 + 24] ; sub eax, [rdi + 8] ; imul eax, eax, UI_WIDTH ; cdq ; idiv DWORD PTR [rdi] ; mov esi, eax
    movsx eax, WORD PTR [r13 + 26] ; sub eax, [rdi + 12] ; imul eax, eax, UI_HEIGHT ; cdq ; idiv DWORD PTR [rdi + 4] ; mov edx, eax
    mov rdi, r12 ; ret
.Lp_q:  mov DWORD PTR [rbp + XS_INLEN], 0 ; mov ebx, 2 ; jmp .Lp_r
.Lp_0:  xor ebx, ebx ; jmp .Lp_r
.Lp_er: mov ebx, -1
.Lp_r:  mov eax, ebx ; pop r15 ; pop r14 ; pop r13 ; pop rbx ; ret

.Lstop_aud:
    call audio_live_stop ; xor eax, eax ; mov [rbp + XS_AUDOK], al ; mov [rbp + XS_ENGON], al
    mov [r12 + UI_AUDIO_LIVE], eax ; and DWORD PTR [r12 + UI_PLAYING], 1 ; ret

/* Connect the player if it is not running yet (after a failure, the next note or Play tries again). */
.Lstart_aud:
    mov BYTE PTR [rbp + XS_ENGON], 1 ; cmp WORD PTR [rbp + XS_AUDOK], 0 ; jne .Lsu_r   /* AUDOK | AUDFAIL */
    call audio_live_start ; mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; test eax, eax ; jz .Lsu_f
    mov BYTE PTR [rbp + XS_AUDOK], 1 ; mov DWORD PTR [r12 + UI_AUDIO_LIVE], 1 ; and DWORD PTR [r12 + UI_STATUS], 0 ; ret
.Lsu_f: mov BYTE PTR [rbp + XS_AUDFAIL], 1 ; mov DWORD PTR [r12 + UI_STATUS], 1
.Lsu_r: ret

.Lload_vargs:
    mov edi, [r12 + UI_CUR_PRESET] ; mov esi, [r12 + UI_NOTE]
    mov edx, [r12 + UI_VOICING] ; lea rcx, [r12 + UI_MACROS] ; ret

.globl x11_run
x11_run:
    push rbp ; push rbx ; push r12
    lea rbp, [rip + x11_st] ; lea r12, [rip + x11_ctx]
    mov rdi, rbp ; xor eax, eax ; mov ecx, 12 ; rep stosd
    mov DWORD PTR [rbp + XS_FD], -1 ; mov DWORD PTR [rbp + XS_LASTKEY], -1
    mov rdi, r12 ; call ui_init ; call perf_init ; call perf_last_load ; call .Lconnect_x ; test eax, eax ; jns 1f ; mov rdi, [rip + x11_err] ; call io_print_err ; jmp .Lxr_f
1:  mov BYTE PTR [rbp + XS_DIRTY], 1 ; mov BYTE PTR [rbp + XS_FULL], 1
.Lxr_l:
    xor edi, edi ; cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Lxr_t1 ; cmp BYTE PTR [rbp + XS_ENGON], 0 ; jne .Lxr_p
.Lxr_t1: mov edi, 40
.Lxr_p:
    call .Lpump ; cmp eax, 2 ; je .Lxr_ok ; test eax, eax ; js .Lxr_f
    call perf_tick ; test eax, eax ; jz .Lxr_nk ; mov WORD PTR [rbp + XS_DIRTY], 0x0101
.Lxr_nk: call ui_tip_tick ; or [rbp + XS_DIRTY], al ; call .Lexport_poll ; call .Lloop_poll ; call .Lsong

    xor eax, eax ; cmp [r12 + UI_EXPORT_REQ], eax ; je .Lsa_m
    mov [r12 + UI_EXPORT_REQ], eax
    call .Lexport
.Lsa_m:
    xor eax, eax ; cmp [r12 + UI_MACROS_DIRTY], eax ; je .Lsa_p
    mov [r12 + UI_MACROS_DIRTY], eax ; lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros ; mov BYTE PTR [rbp + XS_DIRTY], 1
.Lsa_p:
    test DWORD PTR [r12 + UI_PLAYING], 1 ; jz .Lsa_st
    mov eax, [r12 + UI_CUR_PRESET] ; shl eax, 16 ; mov ecx, [r12 + UI_NOTE] ; shl ecx, 8 ; or eax, ecx ; or eax, [r12 + UI_VOICING]
    cmp BYTE PTR [rbp + XS_GATE], 0 ; je .Lsa_tr ; cmp eax, [rbp + XS_LASTKEY] ; je .Las_go
.Lsa_tr:
    mov [rbp + XS_LASTKEY], eax ; call .Lload_vargs ; call dsp_trigger_voicing ; mov edi, [r12 + UI_CUR_PRESET] ; call perf_reset ; call lay_audition
    mov BYTE PTR [rbp + XS_GATE], 1 ; call .Lstart_aud
    mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; jmp .Las_go
.Lsa_st:
    cmp BYTE PTR [rbp + XS_GATE], 0 ; je .Las_go
    call lay_audition_off ; xor edi, edi ; call dsp_note_off ; mov BYTE PTR [rbp + XS_GATE], 0 ; mov BYTE PTR [rbp + XS_TDIRTY], 1
    cmp BYTE PTR [rbp + XS_AUDOK], 0 ; jne .Las_go ; mov BYTE PTR [rbp + XS_ENGON], 0
.Las_go:
    call loop_runs ; mov ecx, [r12 + UI_PLAYING] ; and ecx, 2 ; or eax, ecx ; or eax, [rip + perf_rec_on] ; jz .Las_ns ; call .Lstart_aud
.Las_ns:
    movzx edi, BYTE PTR [rbp + XS_AUDOK] ; call perf_rec_sync
    cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Las_an
    cmp BYTE PTR [rbp + XS_ENGON], 0 ; je .Las_dn
    cmp BYTE PTR [rbp + XS_GATE], 0 ; jne .Las_rn ; cmp DWORD PTR [rip + perf_rec_on], 0 ; jne .Las_rn ; call loop_runs ; test eax, eax ; jnz .Las_rn
    call dsp_is_active ; test eax, eax ; jnz .Las_rn ; call lay_busy ; test eax, eax ; jnz .Las_rn ; call .Lstop_aud ; jmp .Las_d2
.Las_rn:
    call .Laud_block ; test eax, eax ; jz .Las_bk ; test DWORD PTR [r12 + UI_TICK], 7 ; jnz .Las_dn ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; jmp .Las_dn
.Las_bk: call .Lstop_aud ; mov BYTE PTR [rbp + XS_AUDFAIL], 1 ; mov DWORD PTR [r12 + UI_STATUS], 2 ; and DWORD PTR [r12 + UI_PLAYING], 0
.Las_d2: mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; jmp .Las_dn
.Las_an:
    cmp DWORD PTR [rip + perf_nheld], 0 ; jne .Las_a1 ; and DWORD PTR [r12 + UI_PLAYING], 1
.Las_a1:
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; jne 1f ; mov BYTE PTR [rbp + XS_AUDFAIL], 0 ; jmp .Las_dn
1:   inc DWORD PTR [r12 + UI_TICK] ; mov BYTE PTR [rbp + XS_DIRTY], 1
.Las_dn:
    cmp BYTE PTR [rbp + XS_TDIRTY], 0 ; je .Lxr_nt ; call .Lupd_title ; mov BYTE PTR [rbp + XS_TDIRTY], 0
.Lxr_nt: cmp BYTE PTR [rbp + XS_DIRTY], 0 ; je .Lxr_l ; mov BYTE PTR [rbp + XS_DIRTY], 0 ; call .Lredraw ; test eax, eax ; jns .Lxr_l
.Lxr_f:  mov ebx, -1 ; jmp .Lxr_c
.Lxr_ok: xor ebx, ebx
.Lxr_c:  call perf_last_save ; xor edi, edi ; call perf_rec_sync ; cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Lxr_cl ; call audio_live_stop
.Lxr_cl: mov edi, [rbp + XS_FD] ; test edi, edi ; js .Lxr_r ; call io_close
.Lxr_r:  mov eax, ebx ; pop r12 ; pop rbx ; pop rbp ; ret

.section .note.GNU-stack,"",@progbits
