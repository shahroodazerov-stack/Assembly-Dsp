/*
 * CELLULOID 86 — src/x11.s
 * Pure x86-64 assembly X11 front end.  No libc, no libX11.
 *
 * Speaks the X11 core protocol directly over the local unix socket
 * /tmp/.X11-unix/X<N>:
 *   connection setup (LSBFirst, protocol 11.0, no auth)
 *   CreateWindow 1280x800 InputOutput, CopyFromParent visual/depth
 *   CreateGC, ChangeProperty(WM_NAME), MapWindow
 *   PutImage ZPixmap 24-bit, 1280x16 bands (0x00RRGGBB pixels)
 *   event pump: Expose, KeyPress, ButtonPress, DestroyNotify, errors
 *
 * Exports: x11_run() -> eax (0 clean exit, negative fatal error)
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ X11_PATH_PREFIX_LEN, 16          /* strlen("/tmp/.X11-unix/X") */
.equ X11_SETUP_BUF_SIZE,  32768
.equ X11_INBUF_SIZE,      32768
.equ X11_TITLE_CAP,       192
.equ X11_POLLIN,          0x0001
.equ X11_POLLERR,         0x0008
.equ X11_POLLHUP,         0x0010
.equ X11_POLLNVAL,        0x0020
.equ X11_CW_EVENT_MASK,   0x0002804F     /* Key/Button/Motion/Exposure/Structure */

/* ================================================================== */
.section .rodata
/* ================================================================== */
s_env_display:
    .asciz "DISPLAY"
s_path_prefix:
    .ascii "/tmp/.X11-unix/X"
s_err_nodisplay:
    .asciz "celluloid86: DISPLAY is not set\n"
s_err_baddisplay:
    .asciz "celluloid86: DISPLAY must be a local :N display\n"
s_err_connect:
    .asciz "celluloid86: cannot connect to X display\n"
s_err_handshake:
    .asciz "celluloid86: X11 handshake failed\n"
s_err_setup:
    .asciz "celluloid86: invalid X11 setup reply\n"
s_err_depth:
    .asciz "celluloid86: X11 display must be 24-bit TrueColor (32 bpp)\n"
s_err_lost:
    .asciz "celluloid86: X connection lost\n"
s_err_write:
    .asciz "celluloid86: X write failed\n"
s_err_xerror:
    .asciz "celluloid86: X error code 0x"
s_hex_digits:
    .ascii "0123456789ABCDEF"

s_wm_class:
    .ascii "Celluloid86\0Celluloid86\0"
s_title_prefix:
    .asciz "CELLULOID 86 | cue="
s_title_playing:
    .asciz " | playing="
s_title_note:
    .asciz " | note="
s_title_octave:
    .asciz " | octave="
s_title_audio:
    .asciz " | audio="

/* Standard Xorg evdev keycodes -> keysysms.  Entry = (keysym << 16) | keycode. */
.balign 4
.Lkey_table:
    .long (0x0061 << 16) | 38      /* a */
    .long (0x0077 << 16) | 25      /* w */
    .long (0x0073 << 16) | 39      /* s */
    .long (0x0065 << 16) | 26      /* e */
    .long (0x0064 << 16) | 40      /* d */
    .long (0x0066 << 16) | 41      /* f */
    .long (0x0074 << 16) | 28      /* t */
    .long (0x0067 << 16) | 42      /* g */
    .long (0x0079 << 16) | 29      /* y */
    .long (0x0068 << 16) | 43      /* h */
    .long (0x0075 << 16) | 30      /* u */
    .long (0x006a << 16) | 44      /* j */
    .long (0x006b << 16) | 45      /* k */
    .long (0x007a << 16) | 52      /* z */
    .long (0x0078 << 16) | 53      /* x */
    .long (XK_SPACE << 16)  | 65
    .long (XK_RETURN << 16) | 36
    .long (XK_LEFT << 16)   | 113
    .long (XK_UP << 16)     | 111
    .long (XK_RIGHT << 16)  | 114
    .long (XK_DOWN << 16)   | 116
    .long (XK_HOME << 16)   | 110
    .long (XK_END << 16)    | 115
    .long (0x0072 << 16)    | 27      /* r - reset macros */
    .long (0x0076 << 16)    | 55      /* v - cycle voicing */
    .long (0x0070 << 16)    | 33      /* p - export WAV */
    .long (0x005b << 16)    | 34      /* [ - prev texture filter */
    .long (0x005d << 16)    | 35      /* ] - next texture filter */
    .long 0

/* ================================================================== */
.section .bss
/* ================================================================== */
.balign 64
x11_ctx:
    .zero UI_SIZE
.balign 64
x11_band_buf:
    .zero UI_BAND_BYTES
.balign 64
x11_audio_buf:
    .zero 4096                    /* 1024 stereo frames, s16 */
.balign 64
x11_inbuf:
    .zero X11_INBUF_SIZE
.balign 64
x11_setup_buf:
    .zero X11_SETUP_BUF_SIZE
.balign 64
x11_title_buf:
    .zero X11_TITLE_CAP
.balign 64
x11_title_req:
    .zero 256
.balign 64
x11_sockaddr:
    .zero 112
.balign 16
x11_put_hdr:
    .zero 32
x11_pollfd:
    .zero 8
x11_vnotes:
    .zero 8

.balign 4
x11_fd:               .zero 4
x11_wid:              .zero 4
x11_gc:               .zero 4
x11_root:             .zero 4
x11_white:            .zero 4
x11_black:            .zero 4
x11_root_depth:       .zero 4
x11_max_req:          .zero 4
x11_rows_per_put:     .zero 4
x11_sockaddr_len:     .zero 4
x11_in_len:           .zero 4
x11_dirty:            .zero 4
x11_title_dirty:      .zero 4
x11_gate:             .zero 4
x11_engine_on:        .zero 4
x11_backend_ready:    .zero 4
x11_backend_failed:   .zero 4
x11_last_preset:      .zero 4
x11_last_note:        .zero 4
x11_last_voicing:     .zero 4
x11_btn_down:         .zero 4
x11_blocks_since_draw:.zero 4

/* ================================================================== */
.section .text
/* ================================================================== */

/* ------------------------------------------------------------------ */
/* .Lwrite_x(rdi=buf, rdx=len) -> eax=0 ok, -1 error                   */
/* Raw write loop on x11_fd.  Clobbers rax, rcx, rsi, rdx, r11.        */
/* ------------------------------------------------------------------ */
.Lwrite_x:
    mov rsi, rdi
.Lwx_loop:
    test rdx, rdx
    jz .Lwx_ok
    mov eax, NR_write
    mov edi, DWORD PTR [rip + x11_fd]
    syscall
    cmp rax, -4
    je .Lwx_loop
    test rax, rax
    jle .Lwx_err
    add rsi, rax
    sub rdx, rax
    jmp .Lwx_loop
.Lwx_ok:
    xor eax, eax
    ret
.Lwx_err:
    mov eax, -1
    ret

/* ------------------------------------------------------------------ */
/* .Lprint_err_cstr(rdi=cstr) — write NUL string to stderr.            */
/* Clobbers rax, rcx, rdx, rsi, rdi, r11.                              */
/* ------------------------------------------------------------------ */
.Lprint_err_cstr:
    mov rsi, rdi
    xor edx, edx
.Lpe_len:
    cmp BYTE PTR [rsi + rdx], 0
    je .Lpe_go
    inc rdx
    jmp .Lpe_len
.Lpe_go:
    mov eax, NR_write
    mov edi, 2
    syscall
    ret

/* ------------------------------------------------------------------ */
/* .Lread_exact(rdi=fd, rsi=buf, rdx=count) -> eax=0 ok, -1 fail       */
/* ------------------------------------------------------------------ */
.Lread_exact:
    mov r8, rdi                    /* fd */
.Lre_loop:
    test rdx, rdx
    jz .Lre_ok
    mov eax, NR_read
    mov rdi, r8
    syscall
    cmp rax, -4
    je .Lre_loop
    test rax, rax
    jle .Lre_err
    add rsi, rax
    sub rdx, rax
    jmp .Lre_loop
.Lre_ok:
    xor eax, eax
    ret
.Lre_err:
    mov eax, -1
    ret

/* ------------------------------------------------------------------ */
/* .Lappend_cstr(rdi=dest, rsi=src) -> rax=end (points at new NUL)      */
/* ------------------------------------------------------------------ */
.Lappend_cstr:
    mov al, BYTE PTR [rsi]
    mov BYTE PTR [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz .Lappend_cstr
    lea rax, [rdi - 1]
    ret

/* ------------------------------------------------------------------ */
/* .Lappend_uint(rdi=dest, esi=value) -> rax=end (points at new NUL)    */
/* ------------------------------------------------------------------ */
.Lappend_uint:
    sub rsp, 32
    lea rcx, [rsp + 31]
    mov BYTE PTR [rcx], 0
    mov eax, esi
    mov r8d, 10
.Lau_loop:
    xor edx, edx
    div r8d
    add dl, '0'
    dec rcx
    mov BYTE PTR [rcx], dl
    test eax, eax
    jnz .Lau_loop
.Lau_copy:
    mov al, BYTE PTR [rcx]
    mov BYTE PTR [rdi], al
    inc rcx
    inc rdi
    test al, al
    jnz .Lau_copy
    lea rax, [rdi - 1]
    add rsp, 32
    ret

/* ------------------------------------------------------------------ */
/* .Lparse_display(rdi=DISPLAY string) -> eax=0 ok, -1 fail            */
/* Builds sockaddr_un in x11_sockaddr + length in x11_sockaddr_len.    */
/* No external calls.                                                  */
/* ------------------------------------------------------------------ */
.Lparse_display:
    test rdi, rdi
    jz .Lpd_fail
    mov rsi, rdi
    cmp BYTE PTR [rsi], ':'
    je .Lpd_colon
    /* Accept "unix:" prefix only (e.g. DISPLAY=unix:0). */
    cmp BYTE PTR [rsi], 'u'
    jne .Lpd_fail
    cmp BYTE PTR [rsi + 1], 'n'
    jne .Lpd_fail
    cmp BYTE PTR [rsi + 2], 'i'
    jne .Lpd_fail
    cmp BYTE PTR [rsi + 3], 'x'
    jne .Lpd_fail
    cmp BYTE PTR [rsi + 4], ':'
    jne .Lpd_fail
    add rsi, 4                     /* rsi now points at ':' */
.Lpd_colon:
    inc rsi
    xor eax, eax                   /* display number */
    xor ecx, ecx                   /* digit count */
.Lpd_digits:
    movzx edx, BYTE PTR [rsi]
    sub edx, '0'
    cmp edx, 9
    ja .Lpd_digits_done
    imul eax, eax, 10
    add eax, edx
    inc ecx
    inc rsi
    cmp ecx, 6
    jbe .Lpd_digits
    jmp .Lpd_fail
.Lpd_digits_done:
    test ecx, ecx
    jz .Lpd_fail
    movzx edx, BYTE PTR [rsi]
    test edx, edx
    jz .Lpd_ok
    cmp dl, '.'
    jne .Lpd_fail
    /* optional screen digits after '.' */
    inc rsi
    xor ecx, ecx
.Lpd_screen:
    movzx edx, BYTE PTR [rsi]
    test edx, edx
    jz .Lpd_screen_done
    sub edx, '0'
    cmp edx, 9
    ja .Lpd_fail
    inc rsi
    inc ecx
    jmp .Lpd_screen
.Lpd_screen_done:
    test ecx, ecx
    jz .Lpd_fail
.Lpd_ok:
    mov r9d, eax                   /* preserve display number across helper */
    lea rdi, [rip + x11_sockaddr]
    xor eax, eax
    mov ecx, 112
    rep stosb
    mov WORD PTR [rip + x11_sockaddr], AF_UNIX
    lea rsi, [rip + s_path_prefix]
    lea rdi, [rip + x11_sockaddr + 2]
    mov ecx, X11_PATH_PREFIX_LEN
    rep movsb
    lea rdi, [rip + x11_sockaddr + 2 + X11_PATH_PREFIX_LEN]
    mov esi, r9d
    call .Lappend_uint             /* returns end ptr (at NUL) */
    lea rdx, [rip + x11_sockaddr]
    sub rax, rdx
    inc eax                        /* include terminating NUL */
    mov DWORD PTR [rip + x11_sockaddr_len], eax
    xor eax, eax
    ret
.Lpd_fail:
    mov eax, -1
    ret

/* ------------------------------------------------------------------ */
/* .Lkey_to_keysym(edi=keycode) -> eax=keysym or 0                     */
/* ------------------------------------------------------------------ */
.Lkey_to_keysym:
    lea rcx, [rip + .Lkey_table]
.Lkt_loop:
    mov eax, DWORD PTR [rcx]
    test eax, eax
    jz .Lkt_none
    movzx edx, al
    cmp edx, edi
    je .Lkt_found
    add rcx, 4
    jmp .Lkt_loop
.Lkt_found:
    shr eax, 16
    ret
.Lkt_none:
    xor eax, eax
    ret

/* ------------------------------------------------------------------ */
/* .Lreport_xerror(edi=code) — print "celluloid86: X error code 0xNN\n" */
/* Clobbers caller-saved registers only (r12-r15/rbx preserved).       */
/* ------------------------------------------------------------------ */
.Lreport_xerror:
    mov r8d, edi
    sub rsp, 96
    lea rsi, [rip + s_err_xerror]
    mov rdi, rsp
.Lrx_copy:
    lodsb
    test al, al
    jz .Lrx_digits
    stosb
    jmp .Lrx_copy
.Lrx_digits:
    lea r9, [rip + s_hex_digits]
    mov eax, r8d
    shr eax, 4
    and eax, 15
    mov al, BYTE PTR [r9 + rax]
    stosb
    mov eax, r8d
    and eax, 15
    mov al, BYTE PTR [r9 + rax]
    stosb
    mov al, '\n'
    stosb
    mov rdx, rdi
    sub rdx, rsp
    mov rsi, rsp
    mov eax, NR_write
    mov edi, 2
    syscall
    add rsp, 96
    ret

/* ------------------------------------------------------------------ */
/* .Lconnect_display() -> eax=0 ok, -1 fail                            */
/* Prints its own error.  Leaves fd in x11_fd (closed by cleanup).     */
/* ------------------------------------------------------------------ */
.Lconnect_display:
    push rbx
    push r12
    push r13
    push r14
    push r15                        /* 5 pushes: rsp aligned for calls */
    lea rdi, [rip + s_env_display]
    call io_getenv
    test rax, rax
    jz .Lcd_err_nodisplay
    cmp BYTE PTR [rax], 0
    je .Lcd_err_nodisplay
    mov rdi, rax
    call .Lparse_display
    test eax, eax
    js .Lcd_err_baddisplay
    /* socket(AF_UNIX, SOCK_STREAM, 0) */
    mov eax, NR_socket
    mov edi, AF_UNIX
    mov esi, SOCK_STREAM
    xor edx, edx
    syscall
    test rax, rax
    js .Lcd_err_connect
    mov DWORD PTR [rip + x11_fd], eax
    /* connect(fd, &sockaddr, len) */
    mov eax, NR_connect
    mov edi, DWORD PTR [rip + x11_fd]
    lea rsi, [rip + x11_sockaddr]
    mov edx, DWORD PTR [rip + x11_sockaddr_len]
    syscall
    test rax, rax
    js .Lcd_err_connect
    /* connection setup request: 12 bytes */
    sub rsp, 16
    mov BYTE PTR [rsp], 0x6c        /* 'l' = LSBFirst */
    mov BYTE PTR [rsp + 1], 0
    mov WORD PTR [rsp + 2], 11
    mov WORD PTR [rsp + 4], 0
    mov WORD PTR [rsp + 6], 0
    mov WORD PTR [rsp + 8], 0
    mov WORD PTR [rsp + 10], 0
    mov rdi, rsp
    mov edx, 12
    call .Lwrite_x
    add rsp, 16
    test eax, eax
    js .Lcd_err_handshake
    /* read 8-byte setup header */
    mov edi, DWORD PTR [rip + x11_fd]
    lea rsi, [rip + x11_setup_buf]
    mov edx, 8
    call .Lread_exact
    test eax, eax
    js .Lcd_err_handshake
    lea rbx, [rip + x11_setup_buf]
    cmp BYTE PTR [rbx], 1           /* status Success */
    jne .Lcd_err_handshake
    movzx r12d, WORD PTR [rbx + 6]  /* additional data length in words */
    shl r12d, 2
    mov eax, r12d
    add eax, 8
    cmp eax, X11_SETUP_BUF_SIZE
    ja .Lcd_err_setup
    test r12d, r12d
    jz .Lcd_setup_ok
    mov edi, DWORD PTR [rip + x11_fd]
    lea rsi, [rbx + 8]
    mov edx, r12d
    call .Lread_exact
    test eax, eax
    js .Lcd_err_handshake
.Lcd_setup_ok:
    /* image byte order must be LSBFirst */
    cmp BYTE PTR [rbx + 30], 0
    jne .Lcd_err_depth
    movzx r13d, WORD PTR [rbx + 24] /* vendor length */
    movzx r14d, BYTE PTR [rbx + 29] /* pixmap formats */
    lea r15, [rbx + 40]
    add r13d, 3
    and r13d, -4
    add r15, r13                    /* r15 -> first pixmap format */
    /* locate format {depth=24, bits_per_pixel} */
    xor ecx, ecx
    mov r8d, -1
.Lcd_fmt_loop:
    cmp ecx, r14d
    jae .Lcd_fmt_done
    cmp BYTE PTR [r15], 24
    jne .Lcd_fmt_next
    movzx r8d, BYTE PTR [r15 + 1]
.Lcd_fmt_next:
    add r15, 8
    inc ecx
    jmp .Lcd_fmt_loop
.Lcd_fmt_done:
    cmp r8d, 32
    jne .Lcd_err_depth
    /* r15 -> first SCREEN */
    cmp BYTE PTR [rbx + 28], 0
    je .Lcd_err_setup
    mov eax, DWORD PTR [r15]        /* root window */
    mov DWORD PTR [rip + x11_root], eax
    mov eax, DWORD PTR [r15 + 8]    /* white pixel */
    mov DWORD PTR [rip + x11_white], eax
    mov eax, DWORD PTR [r15 + 12]   /* black pixel */
    mov DWORD PTR [rip + x11_black], eax
    movzx eax, BYTE PTR [r15 + 38]  /* root depth */
    mov DWORD PTR [rip + x11_root_depth], eax
    cmp eax, 24
    jne .Lcd_err_depth
    /* resource ids: base | (mask & 1), base | (mask & 2) */
    mov r8d, DWORD PTR [rbx + 12]
    mov r9d, DWORD PTR [rbx + 16]
    mov eax, r9d
    and eax, 1
    or eax, r8d
    mov DWORD PTR [rip + x11_wid], eax
    mov eax, r9d
    and eax, 2
    or eax, r8d
    mov DWORD PTR [rip + x11_gc], eax
    /* max request length (4-byte units) -> rows per PutImage */
    movzx eax, WORD PTR [rbx + 26]
    mov DWORD PTR [rip + x11_max_req], eax
    cmp eax, 1286                   /* 6 header words + 1 row */
    jb .Lcd_err_setup
    sub eax, 6
    xor edx, edx
    mov ecx, UI_WIDTH
    div ecx
    test eax, eax
    jz .Lcd_err_setup
    cmp eax, UI_BAND_H
    jbe .Lcd_rows_ok
    mov eax, UI_BAND_H
.Lcd_rows_ok:
    mov DWORD PTR [rip + x11_rows_per_put], eax
    xor eax, eax
    jmp .Lcd_done
.Lcd_err_nodisplay:
    lea rdi, [rip + s_err_nodisplay]
    jmp .Lcd_err_print
.Lcd_err_baddisplay:
    lea rdi, [rip + s_err_baddisplay]
    jmp .Lcd_err_print
.Lcd_err_connect:
    lea rdi, [rip + s_err_connect]
    jmp .Lcd_err_print
.Lcd_err_handshake:
    lea rdi, [rip + s_err_handshake]
    jmp .Lcd_err_print
.Lcd_err_setup:
    lea rdi, [rip + s_err_setup]
    jmp .Lcd_err_print
.Lcd_err_depth:
    lea rdi, [rip + s_err_depth]
.Lcd_err_print:
    call .Lprint_err_cstr
    mov eax, -1
.Lcd_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* .Lset_wm_name(rdi=str, esi=len) — send ChangeProperty WM_NAME       */
/* -> eax=0 ok, -1 error                                               */
/* ------------------------------------------------------------------ */
.Lset_wm_name:
    push rbx
    push r12
    push r13                        /* aligned */
    mov r12, rdi
    mov r13d, esi
    test r13d, r13d
    jle .Lswm_ok
    /* padded data bytes */
    mov ebx, r13d
    add ebx, 3
    and ebx, -4
    lea r8d, [rbx + 24]             /* total request bytes */
    /* zero whole request */
    lea rdi, [rip + x11_title_req]
    xor eax, eax
    mov ecx, r8d
    rep stosb
    lea rdi, [rip + x11_title_req]
    mov BYTE PTR [rdi], 18          /* ChangeProperty */
    mov BYTE PTR [rdi + 1], 0       /* mode = Replace */
    mov eax, r8d
    shr eax, 2
    mov WORD PTR [rdi + 2], ax
    mov eax, DWORD PTR [rip + x11_wid]
    mov DWORD PTR [rdi + 4], eax
    mov DWORD PTR [rdi + 8], 39     /* WM_NAME */
    mov DWORD PTR [rdi + 12], 31    /* STRING */
    mov BYTE PTR [rdi + 16], 8      /* format */
    mov DWORD PTR [rdi + 20], r13d  /* nUnits */
    add rdi, 24
    mov rsi, r12
    mov ecx, r13d
    rep movsb
    lea rdi, [rip + x11_title_req]
    mov edx, r8d
    call .Lwrite_x
    test eax, eax
    js .Lswm_err
.Lswm_ok:
    xor eax, eax
    jmp .Lswm_done
.Lswm_err:
    mov eax, -1
.Lswm_done:
    pop r13
    pop r12
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* .Lupdate_title() — build dynamic WM_NAME and send it                */
/* ------------------------------------------------------------------ */
.Lupdate_title:
    push rbx
    push r12
    push r13                        /* aligned */
    lea r12, [rip + x11_ctx]
    lea rbx, [rip + x11_title_buf]
    mov rdi, rbx
    lea rsi, [rip + s_title_prefix]
    call .Lappend_cstr
    mov rdi, rax
    mov esi, DWORD PTR [r12 + UI_CUR_PRESET]
    call .Lappend_uint
    mov rdi, rax
    lea rsi, [rip + s_title_playing]
    call .Lappend_cstr
    mov rdi, rax
    mov esi, DWORD PTR [r12 + UI_PLAYING]
    call .Lappend_uint
    mov rdi, rax
    lea rsi, [rip + s_title_note]
    call .Lappend_cstr
    mov rdi, rax
    mov esi, DWORD PTR [r12 + UI_NOTE]
    call .Lappend_uint
    mov rdi, rax
    lea rsi, [rip + s_title_octave]
    call .Lappend_cstr
    mov rdi, rax
    mov esi, DWORD PTR [r12 + UI_OCTAVE]
    call .Lappend_uint
    mov rdi, rax
    lea rsi, [rip + s_title_audio]
    call .Lappend_cstr
    mov rdi, rax
    mov esi, DWORD PTR [r12 + UI_AUDIO_LIVE]
    call .Lappend_uint
    /* length = end - buffer start */
    lea rdi, [rip + x11_title_buf]
    mov rsi, rax
    sub rsi, rdi
    call .Lset_wm_name
    pop r13
    pop r12
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* .Lcreate_window() -> eax=0 ok, -1 error                             */
/* Sends CreateWindow, CreateGC, ChangeProperty(WM_NAME), MapWindow.   */
/* ------------------------------------------------------------------ */
.Lcreate_window:
    sub rsp, 72                     /* rsp aligned (entry 8 mod 16) */
    /* CreateWindow (40 bytes) */
    mov rdi, rsp
    xor eax, eax
    mov ecx, 40
    rep stosb
    mov BYTE PTR [rsp], 1           /* opcode */
    mov BYTE PTR [rsp + 1], 0       /* depth = CopyFromParent */
    mov WORD PTR [rsp + 2], 10      /* request length: 40 bytes */
    mov eax, DWORD PTR [rip + x11_wid]
    mov DWORD PTR [rsp + 4], eax
    mov eax, DWORD PTR [rip + x11_root]
    mov DWORD PTR [rsp + 8], eax
    mov WORD PTR [rsp + 12], 0      /* x */
    mov WORD PTR [rsp + 14], 0      /* y */
    mov WORD PTR [rsp + 16], UI_WIDTH
    mov WORD PTR [rsp + 18], UI_HEIGHT
    mov WORD PTR [rsp + 20], 0      /* border width */
    mov WORD PTR [rsp + 22], 1      /* InputOutput */
    mov DWORD PTR [rsp + 24], 0     /* visual = CopyFromParent */
    mov DWORD PTR [rsp + 28], 0x00000802  /* background-pixel | event-mask */
    mov eax, DWORD PTR [rip + x11_black]
    mov DWORD PTR [rsp + 32], eax
    mov DWORD PTR [rsp + 36], X11_CW_EVENT_MASK
    mov rdi, rsp
    mov edx, 40
    call .Lwrite_x
    test eax, eax
    js .Lcw_err
    /* CreateGC (16 bytes) */
    mov rdi, rsp
    xor eax, eax
    mov ecx, 16
    rep stosb
    mov BYTE PTR [rsp], 55          /* CreateGC */
    mov BYTE PTR [rsp + 1], 0
    mov WORD PTR [rsp + 2], 4
    mov eax, DWORD PTR [rip + x11_gc]
    mov DWORD PTR [rsp + 4], eax
    mov eax, DWORD PTR [rip + x11_wid]
    mov DWORD PTR [rsp + 8], eax
    mov DWORD PTR [rsp + 12], 0     /* value-mask = none */
    mov rdi, rsp
    mov edx, 16
    call .Lwrite_x
    test eax, eax
    js .Lcw_err
    /* WM_CLASS (predefined atom 67, STRING type 31): instance\0class\0 */
    mov rdi, rsp
    xor eax, eax
    mov ecx, 48
    rep stosb
    mov BYTE PTR [rsp], 18          /* ChangeProperty */
    mov BYTE PTR [rsp + 1], 0       /* Replace */
    mov WORD PTR [rsp + 2], 12      /* 48 bytes */
    mov eax, DWORD PTR [rip + x11_wid]
    mov DWORD PTR [rsp + 4], eax
    mov DWORD PTR [rsp + 8], 67     /* WM_CLASS */
    mov DWORD PTR [rsp + 12], 31    /* STRING */
    mov BYTE PTR [rsp + 16], 8
    mov DWORD PTR [rsp + 20], 24    /* 2 x 12 bytes */
    lea rdi, [rsp + 24]
    lea rsi, [rip + s_wm_class]
    mov ecx, 24
    rep movsb
    mov rdi, rsp
    mov edx, 48
    call .Lwrite_x
    test eax, eax
    js .Lcw_err
    /* initial WM_NAME before mapping */
    call .Lupdate_title
    /* MapWindow (8 bytes) */
    mov rdi, rsp
    xor eax, eax
    mov ecx, 8
    rep stosb
    mov BYTE PTR [rsp], 8
    mov BYTE PTR [rsp + 1], 0
    mov WORD PTR [rsp + 2], 2
    mov eax, DWORD PTR [rip + x11_wid]
    mov DWORD PTR [rsp + 4], eax
    mov rdi, rsp
    mov edx, 8
    call .Lwrite_x
    test eax, eax
    js .Lcw_err
    xor eax, eax
    add rsp, 72
    ret
.Lcw_err:
    mov eax, -1
    add rsp, 72
    ret

/* ------------------------------------------------------------------ */
/* .Lredraw() -> eax=0 ok, -1 write error                              */
/* Renders each 16-row band then sends it via PutImage (split if the   */
/* server's max request length requires it).                           */
/* ------------------------------------------------------------------ */
.Lredraw:
    push rbx
    push r12
    push r13
    push r14
    push r15                        /* 5 pushes: aligned */
    lea r12, [rip + x11_ctx]
    xor r13d, r13d                  /* band_top = 0, 16, ..., 784 */
.Lrd_band_loop:
    cmp r13d, UI_HEIGHT
    jae .Lrd_ok
    mov rdi, r12
    mov esi, r13d
    lea rdx, [rip + x11_band_buf]
    call ui_render_band
    /* clear the optional redraw flag for this frame */
    mov DWORD PTR [r12 + UI_NEED_REDRAW], 0
    xor ebx, ebx                    /* row offset inside band */
.Lrd_chunk_loop:
    cmp ebx, UI_BAND_H
    jae .Lrd_band_done
    mov r14d, DWORD PTR [rip + x11_rows_per_put]
    mov eax, UI_BAND_H
    sub eax, ebx
    cmp r14d, eax
    jbe .Lrd_rows_ok
    mov r14d, eax
.Lrd_rows_ok:
    /* header */
    lea rdi, [rip + x11_put_hdr]
    mov BYTE PTR [rdi], 72          /* PutImage */
    mov BYTE PTR [rdi + 1], 2       /* ZPixmap */
    mov eax, r14d
    imul eax, eax, UI_WIDTH
    add eax, 6                      /* 24-byte header = 6 words */
    mov WORD PTR [rdi + 2], ax
    mov eax, DWORD PTR [rip + x11_wid]
    mov DWORD PTR [rdi + 4], eax
    mov eax, DWORD PTR [rip + x11_gc]
    mov DWORD PTR [rdi + 8], eax
    mov WORD PTR [rdi + 12], UI_WIDTH
    mov WORD PTR [rdi + 14], r14w
    mov WORD PTR [rdi + 16], 0      /* dst-x */
    lea eax, [r13d + ebx]
    mov WORD PTR [rdi + 18], ax     /* dst-y */
    mov BYTE PTR [rdi + 20], 0      /* left-pad */
    mov eax, DWORD PTR [rip + x11_root_depth]
    mov BYTE PTR [rdi + 21], al     /* depth */
    mov WORD PTR [rdi + 22], 0
    mov rsi, rdi
    mov edx, 24
    mov rdi, rsi
    call .Lwrite_x
    test eax, eax
    js .Lrd_err
    /* pixel data: row_offset * UI_WIDTH * 4 bytes */
    lea r15, [rip + x11_band_buf]
    mov eax, ebx
    imul eax, eax, UI_WIDTH * 4
    add r15, rax
    mov edx, r14d
    imul edx, edx, UI_WIDTH * 4
    mov rdi, r15
    call .Lwrite_x
    test eax, eax
    js .Lrd_err
    add ebx, r14d
    jmp .Lrd_chunk_loop
.Lrd_band_done:
    add r13d, UI_BAND_H
    jmp .Lrd_band_loop
.Lrd_ok:
    xor eax, eax
    jmp .Lrd_done
.Lrd_err:
    mov eax, -1
.Lrd_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* .Lpump(edi=timeout_ms) -> eax:                                      */
/*   0 no event / timeout, 1 events processed, 2 quit, -1 fatal        */
/* Handles all complete 32-byte X11 events in the stream buffer.       */
/* ------------------------------------------------------------------ */
.Lpump:
    push rbx
    push r12
    push r13
    push r14
    push r15                        /* aligned */
    mov ebx, edi                    /* poll timeout */
    lea rax, [rip + x11_pollfd]
    mov ecx, DWORD PTR [rip + x11_fd]
    mov DWORD PTR [rax], ecx
    mov WORD PTR [rax + 4], X11_POLLIN
    mov WORD PTR [rax + 6], 0
.Lp_poll_retry:
    mov eax, NR_poll
    lea rdi, [rip + x11_pollfd]
    mov esi, 1
    mov edx, ebx
    syscall
    cmp rax, -4
    je .Lp_poll_retry
    test rax, rax
    js .Lp_fatal
    jz .Lp_none
    movzx eax, WORD PTR [rip + x11_pollfd + 6]
    test eax, (X11_POLLIN | X11_POLLERR | X11_POLLHUP | X11_POLLNVAL)
    jz .Lp_none
    /* read all currently available bytes */
    mov ecx, DWORD PTR [rip + x11_in_len]
    lea rsi, [rip + x11_inbuf]
    add rsi, rcx
    mov edx, X11_INBUF_SIZE
    sub edx, ecx
    jle .Lp_fatal
.Lp_read_retry:
    mov eax, NR_read
    mov edi, DWORD PTR [rip + x11_fd]
    syscall
    cmp rax, -4
    je .Lp_read_retry
    test rax, rax
    jle .Lp_lost
    mov ecx, DWORD PTR [rip + x11_in_len]
    add ecx, eax
    mov DWORD PTR [rip + x11_in_len], ecx

    mov r14d, ecx
    shr r14d, 5                     /* complete 32-byte packets */
    mov r15d, ecx
    and r15d, 31                    /* leftover tail bytes */
    lea r13, [rip + x11_inbuf]
    lea r12, [rip + x11_ctx]
    mov ebx, 1                      /* return: input processed */
    test r14d, r14d
    jz .Lp_leftover

.Lp_packet_loop:
    movzx eax, BYTE PTR [r13]
    and eax, 0x7f
    cmp eax, 0x02
    je .Lp_keypress
    cmp eax, 0x04
    je .Lp_buttonpress
    cmp eax, 0x05
    je .Lp_buttonrelease
    cmp eax, 0x06
    je .Lp_motion
    cmp eax, 0x0c
    je .Lp_redraw_evt
    cmp eax, 0x11
    je .Lp_destroy
    cmp eax, 0x13
    je .Lp_redraw_evt
    cmp eax, 0x16
    je .Lp_redraw_evt
    cmp eax, 0x00
    je .Lp_xerror
    cmp eax, 0x21
    je .Lp_redraw_evt
    jmp .Lp_next

.Lp_keypress:
    movzx edi, BYTE PTR [r13 + 1]
    cmp edi, 9                      /* Escape */
    je .Lp_quit_packets
    cmp edi, 24                     /* q */
    je .Lp_quit_packets
    call .Lkey_to_keysym
    test eax, eax
    jz .Lp_next
    mov rdi, r12
    mov esi, eax
    call ui_key
    test eax, eax
    jz .Lp_after_key
    mov DWORD PTR [rip + x11_dirty], 1
    mov DWORD PTR [rip + x11_title_dirty], 1
.Lp_after_key:
    cmp DWORD PTR [r12 + UI_NEED_REDRAW], 0
    je .Lp_next
    mov DWORD PTR [rip + x11_dirty], 1
    jmp .Lp_next

.Lp_buttonpress:
    cmp BYTE PTR [r13 + 1], 1       /* left button */
    jne .Lp_next
    mov DWORD PTR [rip + x11_btn_down], 1
    mov rdi, r12
    movsx esi, WORD PTR [r13 + 24]  /* event-x */
    movsx edx, WORD PTR [r13 + 26]  /* event-y */
    call ui_click
    test eax, eax
    jz .Lp_after_click
    mov DWORD PTR [rip + x11_dirty], 1
    mov DWORD PTR [rip + x11_title_dirty], 1
.Lp_after_click:
    cmp DWORD PTR [r12 + UI_NEED_REDRAW], 0
    je .Lp_next
    mov DWORD PTR [rip + x11_dirty], 1
    jmp .Lp_next

.Lp_buttonrelease:
    mov DWORD PTR [rip + x11_btn_down], 0
    mov rdi, r12
    call ui_release
    jmp .Lp_next

.Lp_motion:
    cmp DWORD PTR [rip + x11_btn_down], 0
    je .Lp_next
    mov rdi, r12
    movsx esi, WORD PTR [r13 + 24]
    movsx edx, WORD PTR [r13 + 26]
    call ui_drag
    test eax, eax
    jz .Lp_next
    mov DWORD PTR [rip + x11_dirty], 1
    jmp .Lp_next

.Lp_redraw_evt:
    mov DWORD PTR [rip + x11_dirty], 1
    jmp .Lp_next

.Lp_destroy:
    jmp .Lp_quit_packets

.Lp_xerror:
    movzx edi, BYTE PTR [r13 + 1]
    call .Lreport_xerror
    jmp .Lp_next

.Lp_next:
    add r13, 32
    dec r14d
    jnz .Lp_packet_loop
    jmp .Lp_leftover

.Lp_quit_packets:
    mov ebx, 2
    /* no need to preserve input buffer when quitting */
    mov DWORD PTR [rip + x11_in_len], 0
    jmp .Lp_ret

.Lp_leftover:
    test r15d, r15d
    jz .Lp_no_leftover
    lea rdi, [rip + x11_inbuf]
    mov rsi, r13
    mov ecx, r15d
    rep movsb
    mov DWORD PTR [rip + x11_in_len], r15d
    jmp .Lp_ret
.Lp_no_leftover:
    mov DWORD PTR [rip + x11_in_len], 0
    jmp .Lp_ret

.Lp_none:
    xor ebx, ebx
    jmp .Lp_ret
.Lp_lost:
    lea rdi, [rip + s_err_lost]
    call .Lprint_err_cstr
    mov ebx, -1
    jmp .Lp_ret
.Lp_fatal:
    lea rdi, [rip + s_err_write]
    call .Lprint_err_cstr
    mov ebx, -1
.Lp_ret:
    mov eax, ebx
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* .Lsync_audio() — reconcile UI play state, macros, voicing, export.  */
/* ------------------------------------------------------------------ */
.Lsync_audio:
    push rbx
    push r12
    push r13                        /* aligned */
    lea r12, [rip + x11_ctx]

    /* Handle quick WAV export request from EXPORT WAV button / 'p' key */
    cmp DWORD PTR [r12 + UI_EXPORT_REQ], 0
    je .Lsa_no_export
    mov DWORD PTR [r12 + UI_EXPORT_REQ], 0
    mov edi, DWORD PTR [r12 + UI_CUR_PRESET]
    mov esi, DWORD PTR [r12 + UI_NOTE]
    mov edx, DWORD PTR [r12 + UI_VOICING]
    lea rcx, [r12 + UI_MACROS]
    call main_export_cue_wav
    mov DWORD PTR [r12 + UI_EXPORT_OK], eax
    mov DWORD PTR [r12 + UI_EXPORT_FLASH], 18
    /* Restore DSP to current cue if live engine was on */
    cmp DWORD PTR [rip + x11_gate], 0
    je .Lsa_exp_mark
    mov DWORD PTR [rip + x11_last_preset], -1
.Lsa_exp_mark:
    mov DWORD PTR [rip + x11_dirty], 1
.Lsa_no_export:

    /* Handle live macro edits without resetting voices or FX tails */
    cmp DWORD PTR [r12 + UI_MACROS_DIRTY], 0
    je .Lsa_no_macros
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 0
    lea rdi, [r12 + UI_MACROS]
    call dsp_set_macros
    mov DWORD PTR [rip + x11_dirty], 1
.Lsa_no_macros:

    cmp DWORD PTR [r12 + UI_PLAYING], 0
    je .Lsa_not_playing
    /* Playing: need trigger if gate off, or cue/note/voicing changed. */
    cmp DWORD PTR [rip + x11_gate], 0
    je .Lsa_trigger
    mov eax, DWORD PTR [r12 + UI_CUR_PRESET]
    cmp eax, DWORD PTR [rip + x11_last_preset]
    jne .Lsa_trigger
    mov eax, DWORD PTR [r12 + UI_NOTE]
    cmp eax, DWORD PTR [rip + x11_last_note]
    jne .Lsa_trigger
    mov eax, DWORD PTR [r12 + UI_VOICING]
    cmp eax, DWORD PTR [rip + x11_last_voicing]
    jne .Lsa_trigger
    jmp .Lsa_done

.Lsa_trigger:
    mov edi, DWORD PTR [r12 + UI_CUR_PRESET]
    call preset_get
    mov rdi, rax
    call dsp_init
    lea rdi, [r12 + UI_MACROS]
    call dsp_set_macros
    mov edi, DWORD PTR [r12 + UI_NOTE]
    mov esi, DWORD PTR [r12 + UI_VOICING]
    mov edx, DWORD PTR [r12 + UI_CATEGORY]
    lea rcx, [rip + x11_vnotes]
    call dsp_voicing_notes
    mov r13d, eax                   /* note count */
    xor ebx, ebx
.Lsa_vn_loop:
    cmp ebx, r13d
    jge .Lsa_vn_done
    lea rcx, [rip + x11_vnotes]
    movzx esi, BYTE PTR [rcx + rbx]
    mov edx, 106
    call dsp_note_on
    inc ebx
    jmp .Lsa_vn_loop
.Lsa_vn_done:
    mov eax, DWORD PTR [r12 + UI_CUR_PRESET]
    mov DWORD PTR [rip + x11_last_preset], eax
    mov eax, DWORD PTR [r12 + UI_NOTE]
    mov DWORD PTR [rip + x11_last_note], eax
    mov eax, DWORD PTR [r12 + UI_VOICING]
    mov DWORD PTR [rip + x11_last_voicing], eax
    mov DWORD PTR [rip + x11_gate], 1
    mov DWORD PTR [rip + x11_engine_on], 1
    /* Start live backend lazily on first need; never retry a hard failure. */
    cmp DWORD PTR [rip + x11_backend_ready], 0
    jne .Lsa_mark
    cmp DWORD PTR [rip + x11_backend_failed], 0
    jne .Lsa_no_backend
    call audio_live_start
    test eax, eax
    jz .Lsa_backend_fail
    mov DWORD PTR [rip + x11_backend_ready], 1
    mov DWORD PTR [r12 + UI_AUDIO_LIVE], 1
    mov DWORD PTR [r12 + UI_STATUS], 0
    jmp .Lsa_mark
.Lsa_backend_fail:
    mov DWORD PTR [rip + x11_backend_failed], 1
.Lsa_no_backend:
    mov DWORD PTR [r12 + UI_AUDIO_LIVE], 0
    mov DWORD PTR [r12 + UI_STATUS], 1
.Lsa_mark:
    mov DWORD PTR [rip + x11_dirty], 1
    mov DWORD PTR [rip + x11_title_dirty], 1
    jmp .Lsa_done

.Lsa_not_playing:
    cmp DWORD PTR [rip + x11_gate], 0
    je .Lsa_done
    xor edi, edi                    /* 0 = release all */
    call dsp_note_off
    mov DWORD PTR [rip + x11_gate], 0
    mov DWORD PTR [rip + x11_title_dirty], 1
    /* Keep engine + backend alive for the release tail if streaming. */
    cmp DWORD PTR [rip + x11_backend_ready], 0
    jne .Lsa_done
    mov DWORD PTR [rip + x11_engine_on], 0
.Lsa_done:
    pop r13
    pop r12
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* .Laudio_step() — render/write one block, manage tail, or animate.   */
/* ------------------------------------------------------------------ */
.Laudio_step:
    push rbx
    push r12
    push r13                        /* aligned */
    lea r12, [rip + x11_ctx]
    cmp DWORD PTR [rip + x11_backend_ready], 0
    je .Las_anim
    cmp DWORD PTR [rip + x11_engine_on], 0
    je .Las_done
    cmp DWORD PTR [rip + x11_gate], 0
    je .Las_tail_check
    jmp .Las_render

.Las_tail_check:
    call dsp_is_active
    test eax, eax
    jnz .Las_render
    /* Tail is finished: close backend, go idle. */
    call audio_live_stop
    mov DWORD PTR [rip + x11_backend_ready], 0
    mov DWORD PTR [rip + x11_engine_on], 0
    mov DWORD PTR [r12 + UI_AUDIO_LIVE], 0
    mov DWORD PTR [rip + x11_dirty], 1
    mov DWORD PTR [rip + x11_title_dirty], 1
    mov DWORD PTR [rip + x11_blocks_since_draw], 0
    jmp .Las_done

.Las_render:
    lea rdi, [rip + x11_audio_buf]
    mov esi, 1024
    call dsp_render_block
    lea rdi, [rip + x11_audio_buf]
    mov esi, 1024
    call audio_live_write
    test eax, eax
    jz .Las_broken
    /* advance animation clock */
    inc DWORD PTR [r12 + UI_TICK]
    mov eax, DWORD PTR [rip + x11_blocks_since_draw]
    inc eax
    mov DWORD PTR [rip + x11_blocks_since_draw], eax
    /* redraw every 3 blocks while gated, every 4 blocks during tail */
    mov ecx, 3
    cmp DWORD PTR [rip + x11_gate], 0
    jne .Las_cmp
    mov ecx, 4
.Las_cmp:
    cmp eax, ecx
    jb .Las_done
    mov DWORD PTR [rip + x11_blocks_since_draw], 0
    mov DWORD PTR [rip + x11_dirty], 1
    jmp .Las_done

.Las_broken:
    call audio_live_stop
    mov DWORD PTR [rip + x11_backend_ready], 0
    mov DWORD PTR [rip + x11_backend_failed], 1
    mov DWORD PTR [rip + x11_engine_on], 0
    mov DWORD PTR [r12 + UI_AUDIO_LIVE], 0
    mov DWORD PTR [r12 + UI_STATUS], 1
    mov DWORD PTR [rip + x11_dirty], 1
    mov DWORD PTR [rip + x11_title_dirty], 1
    jmp .Las_done

.Las_anim:
    /* No backend: keep the instrument responsive with a silent animation. */
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    je .Las_done
    inc DWORD PTR [r12 + UI_TICK]
    mov eax, DWORD PTR [rip + x11_blocks_since_draw]
    inc eax
    mov DWORD PTR [rip + x11_blocks_since_draw], eax
    cmp eax, 2
    jb .Las_done
    mov DWORD PTR [rip + x11_blocks_since_draw], 0
    mov DWORD PTR [rip + x11_dirty], 1
.Las_done:
    pop r13
    pop r12
    pop rbx
    ret

/* ================================================================== */
/* x11_run() — public entry point                                      */
/* ================================================================== */
.globl x11_run
.type x11_run, @function
x11_run:
    push rbp
    push rbx
    push r12
    push r13
    push r14                        /* 5 pushes: stack aligned for calls */
    /* reset per-run state */
    lea r12, [rip + x11_ctx]
    mov DWORD PTR [rip + x11_fd], -1
    mov DWORD PTR [rip + x11_wid], 0
    mov DWORD PTR [rip + x11_gc], 0
    mov DWORD PTR [rip + x11_root], 0
    mov DWORD PTR [rip + x11_white], 0
    mov DWORD PTR [rip + x11_black], 0
    mov DWORD PTR [rip + x11_root_depth], 24
    mov DWORD PTR [rip + x11_max_req], 65535
    mov DWORD PTR [rip + x11_rows_per_put], UI_BAND_H
    mov DWORD PTR [rip + x11_sockaddr_len], 0
    mov DWORD PTR [rip + x11_in_len], 0
    mov DWORD PTR [rip + x11_dirty], 0
    mov DWORD PTR [rip + x11_title_dirty], 0
    mov DWORD PTR [rip + x11_gate], 0
    mov DWORD PTR [rip + x11_engine_on], 0
    mov DWORD PTR [rip + x11_backend_ready], 0
    mov DWORD PTR [rip + x11_backend_failed], 0
    mov DWORD PTR [rip + x11_last_preset], -1
    mov DWORD PTR [rip + x11_last_note], -1
    mov DWORD PTR [rip + x11_last_voicing], -1
    mov DWORD PTR [rip + x11_btn_down], 0
    mov DWORD PTR [rip + x11_blocks_since_draw], 0

    mov rdi, r12
    call ui_init
    call .Lconnect_display
    test eax, eax
    js .Lxr_fatal
    call .Lcreate_window
    test eax, eax
    js .Lxr_fatal

    mov DWORD PTR [rip + x11_dirty], 1
    /* fall through into the event loop */

.Lxr_loop:
    /* Choose poll timeout: 0 while streaming, 40ms silent animation, 250ms idle. */
    cmp DWORD PTR [rip + x11_backend_ready], 0
    je .Lxr_to_anim
    cmp DWORD PTR [rip + x11_engine_on], 0
    je .Lxr_to_idle
    xor edi, edi
    jmp .Lxr_poll
.Lxr_to_anim:
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    je .Lxr_to_flash
    mov edi, 40
    jmp .Lxr_poll
.Lxr_to_flash:
    cmp DWORD PTR [r12 + UI_EXPORT_FLASH], 0
    jle .Lxr_to_idle
    mov edi, 80
    jmp .Lxr_poll
.Lxr_to_idle:
    mov edi, 250
.Lxr_poll:
    call .Lpump
    cmp eax, 2
    je .Lxr_graceful
    test eax, eax
    js .Lxr_fatal
    call .Lsync_audio
    call .Laudio_step
    /* Count down WAV export toast */
    cmp DWORD PTR [r12 + UI_EXPORT_FLASH], 0
    jle .Lxr_no_flash
    dec DWORD PTR [r12 + UI_EXPORT_FLASH]
    jnz .Lxr_no_flash
    mov DWORD PTR [rip + x11_dirty], 1
.Lxr_no_flash:
    cmp DWORD PTR [rip + x11_title_dirty], 0
    je .Lxr_no_title
    call .Lupdate_title
    mov DWORD PTR [rip + x11_title_dirty], 0
.Lxr_no_title:
    cmp DWORD PTR [rip + x11_dirty], 0
    je .Lxr_loop
    mov DWORD PTR [rip + x11_dirty], 0
    call .Lredraw
    test eax, eax
    js .Lxr_fatal_write
    jmp .Lxr_loop

.Lxr_graceful:
    xor ebx, ebx
    jmp .Lxr_cleanup
.Lxr_fatal_write:
    lea rdi, [rip + s_err_write]
    call .Lprint_err_cstr
.Lxr_fatal:
    mov ebx, -1
.Lxr_cleanup:
    cmp DWORD PTR [rip + x11_backend_ready], 0
    je .Lxr_close
    call audio_live_stop
    mov DWORD PTR [rip + x11_backend_ready], 0
.Lxr_close:
    mov edi, DWORD PTR [rip + x11_fd]
    cmp edi, 0
    jl .Lxr_ret
    mov eax, NR_close
    syscall
    mov DWORD PTR [rip + x11_fd], -1
.Lxr_ret:
    mov eax, ebx
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.size x11_run, .-x11_run

.section .note.GNU-stack,"",@progbits
