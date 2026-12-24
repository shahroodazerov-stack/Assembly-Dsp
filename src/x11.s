/*
 * CELLULOID 86 v3 — Ultra-Compact Pure x86-64 X11 Client (Chunk 1).
 * Raw /tmp/.X11-unix/X<N> core protocol, template packets, 1-scanline PutImage.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ X11_IOBUF_SIZE,    4096
.equ X11_AUDIO_FRAMES,  384
.equ X11_CW_EVENT_MASK, 0x0022806F

.equ XS_FD,       0
.equ XS_WID,      4
.equ XS_GC,       8
.equ XS_ROOT,     12
.equ XS_BLACK,    16
.equ XS_DEPTH,    20
.equ XS_INLEN,    24
.equ XS_LASTKEY,  28
.equ XS_DIRTY,    40
.equ XS_TDIRTY,   41
.equ XS_GATE,     42
.equ XS_ENGON,    43
.equ XS_AUDOK,    44
.equ XS_AUDFAIL,  45
.equ XS_BTN,      46

.section .rodata.str,"a",@progbits
s_env_disp:  .asciz "DISPLAY"
s_x_path:    .asciz "/tmp/.X11-unix/X%u"
s_wm_class:  .ascii "c\0Celluloid86\0"
s_t_fmt:     .asciz "CELLULOID 86 | %u %u %u %u %u"

.section .rodata
s_t_offs:    .byte UI_CUR_PRESET, UI_PLAYING, UI_NOTE, UI_OCTAVE, UI_AUDIO_LIVE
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
x11_band_buf:  .zero UI_BAND_BYTES
.balign 16
x11_io_buf:    .zero X11_IOBUF_SIZE
x11_audio_buf: .zero X11_AUDIO_FRAMES * 4
x11_title_req: .zero 192

.section .text

.Lxw: mov edi, [rbp + XS_FD] ; call io_write_all ; sar rax, 63 ; ret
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

.Lconnect_x:
    push rbx ; push r13 ; push r14 ; sub rsp, 136
    lea rdi, [rip + s_env_disp] ; call io_getenv ; test rax, rax ; jz .Lcx_e ; mov rsi, rax
.Lcx_s: mov al, [rsi] ; test al, al ; jz .Lcx_e ; inc rsi ; cmp al, ':' ; jne .Lcx_s
    xor eax, eax ; xor ecx, ecx
.Lcx_d: movzx edx, BYTE PTR [rsi] ; sub edx, '0' ; cmp edx, 9 ; ja .Lcx_dd
    imul eax, eax, 10 ; add eax, edx ; inc ecx ; inc rsi ; jmp .Lcx_d
.Lcx_dd: test ecx, ecx ; jz .Lcx_e ; mov [rsp + 120], rax
    mov WORD PTR [rsp], AF_UNIX ; lea rdi, [rsp + 2] ; lea rsi, [rip + s_x_path] ; lea rdx, [rsp + 120] ; call io_fmt
    lea r13d, [rax + 3]
    mov eax, NR_socket ; mov edi, AF_UNIX ; mov esi, SOCK_STREAM ; xor edx, edx ; syscall ; test rax, rax ; js .Lcx_e
    mov [rbp + XS_FD], eax ; mov edi, eax ; mov eax, NR_connect ; mov rsi, rsp ; mov edx, r13d ; syscall ; test rax, rax ; js .Lcx_e
    mov QWORD PTR [rsp], 0x0000000B006C ; mov DWORD PTR [rsp + 8], 0 ; mov rsi, rsp ; mov edx, 12 ; call .Lxw ; test eax, eax ; js .Lcx_e
    lea rbx, [rip + x11_io_buf] ; mov rsi, rbx ; mov edx, 8 ; call .Lxr ; test eax, eax ; js .Lcx_e
    cmp BYTE PTR [rbx], 1 ; jne .Lcx_e
    movzx r13d, WORD PTR [rbx + 6] ; shl r13d, 2
    mov r14d, r13d ; mov eax, X11_IOBUF_SIZE - 8 ; cmp r14d, eax ; cmova r14d, eax
    lea rsi, [rbx + 8] ; mov edx, r14d ; call .Lxr ; test eax, eax ; js .Lcx_e ; sub r13d, r14d
    movzx eax, WORD PTR [rbx + 24] ; add eax, 3 ; and eax, -4
    movzx ecx, BYTE PTR [rbx + 29] ; shl ecx, 3 ; add eax, ecx ; lea rcx, [rbx + rax + 40]
    mov eax, [rcx] ; mov [rbp + XS_ROOT], eax ; mov eax, [rcx + 12] ; mov [rbp + XS_BLACK], eax
    cmp BYTE PTR [rcx + 38], 24 ; jne .Lcx_e
    mov r8d, [rbx + 12] ; mov r9d, [rbx + 16]
    mov eax, r9d ; and eax, 1 ; or eax, r8d ; mov [rbp + XS_WID], eax
    and r9d, 2 ; or r9d, r8d ; mov [rbp + XS_GC], r9d
.Lcx_dr: test r13d, r13d ; jz .Lcx_cw
    mov edx, r13d ; mov eax, X11_IOBUF_SIZE ; cmp edx, eax ; cmova edx, eax ; mov r14d, edx
    mov rsi, rbx ; call .Lxr ; test eax, eax ; js .Lcx_e ; sub r13d, r14d ; jmp .Lcx_dr
.Lcx_cw:
    mov rdi, rsp ; lea rsi, [rip + .Lcw_tpl] ; mov ecx, 56 ; rep movsb
    mov eax, [rbp + XS_WID] ; mov [rsp + 4], eax ; mov [rsp + 48], eax
    mov eax, [rbp + XS_ROOT] ; mov [rsp + 8], eax ; mov eax, [rbp + XS_BLACK] ; mov [rsp + 32], eax
    mov eax, [rbp + XS_GC] ; mov [rsp + 44], eax
    mov rsi, rsp ; mov edx, 56 ; call .Lxw ; test eax, eax ; js .Lcx_e
    mov edi, 67 ; lea rsi, [rip + s_wm_class] ; mov edx, 14 ; call .Lset_prop2 ; test eax, eax ; js .Lcx_e
    call .Lupd_title ; test eax, eax ; js .Lcx_e
    mov QWORD PTR [rsp], 0x00020008 ; mov eax, [rbp + XS_WID] ; mov [rsp + 4], eax
    mov rsi, rsp ; mov edx, 8 ; call .Lxw ; test eax, eax ; jns .Lcx_ok
.Lcx_e: mov eax, -1 ; jmp .Lcx_r
.Lcx_ok: xor eax, eax
.Lcx_r: add rsp, 136 ; pop r14 ; pop r13 ; pop rbx ; ret

.Lredraw:
    push rbx ; push r13 ; lea rbx, [rip + x11_put_hdr]
    mov DWORD PTR [rbx], 0x05060248 ; mov rax, [rbp + XS_WID] ; mov [rbx + 4], rax
    mov DWORD PTR [rbx + 12], (1 << 16) | UI_WIDTH ; mov DWORD PTR [rbx + 16], 0
    mov DWORD PTR [rbx + 20], 24 << 8 ; xor r13d, r13d
.Lrd_y:
    cmp r13d, UI_HEIGHT ; jae .Lrd_ok
    mov rdi, r12 ; mov esi, r13d ; lea rdx, [rip + x11_band_buf] ; call ui_render_band
    mov [rbx + 18], r13w ; mov rsi, rbx ; mov edx, 24 + UI_BAND_BYTES ; call .Lxw ; test eax, eax ; js .Lrd_e
    inc r13d ; jmp .Lrd_y
.Lrd_ok: xor eax, eax ; jmp .Lrd_r
.Lrd_e: mov eax, -1
.Lrd_r: pop r13 ; pop rbx ; ret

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
    cmp eax, 17 ; je .Lp_q ; mov edx, 0x00481000 ; bt edx, eax ; jc .Lp_d ; cmp eax, 33 ; jne .Lp_nx
.Lp_d: mov BYTE PTR [rbp + XS_DIRTY], 1 ; jmp .Lp_nx
.Lp_k:
    movzx esi, BYTE PTR [r13 + 1] ; mov edx, [r13 + 4] ; call perf_key_down ; test eax, eax ; jns .Lp_ck
    movzx esi, BYTE PTR [r13 + 1] ; mov rdi, r12 ; call ui_key ; cmp eax, 2 ; je .Lp_q ; jmp .Lp_ck
.Lp_ku: movzx esi, BYTE PTR [r13 + 1] ; mov edx, [r13 + 4] ; call perf_key_up ; jmp .Lp_nx
.Lp_fo: call perf_focus_out ; jmp .Lp_d
.Lp_b:
    call .Lp_xy ; movzx ecx, BYTE PTR [r13 + 1] ; cmp ecx, 1 ; je .Lp_b1
    lea ecx, [rcx*2 - 9] ; lea eax, [rcx + 1] ; test eax, -3 ; jnz .Lp_nx     /* 4 = wheel up, 5 = down */
    call ui_wheel ; jmp .Lp_ck
.Lp_b1: mov BYTE PTR [rbp + XS_BTN], 1 ; call ui_click
.Lp_ck: test eax, eax ; jz .Lp_nx ; mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; jmp .Lp_nx
.Lp_rl: cmp BYTE PTR [r13 + 1], 1 ; jne .Lp_nx ; mov BYTE PTR [rbp + XS_BTN], 0 ; mov rdi, r12 ; call ui_release ; xor edi, edi ; call perf_release ; jmp .Lp_d
.Lp_mt: call .Lp_xy ; cmp BYTE PTR [rbp + XS_BTN], 0 ; je .Lp_hv
    call ui_drag ; jmp .Lp_mr
.Lp_hv: call ui_hover
.Lp_mr: test eax, eax ; jnz .Lp_d
.Lp_nx: add r13, 32 ; dec r14d ; jnz .Lp_pk
.Lp_tl:
    mov [rbp + XS_INLEN], r15d ; test r15d, r15d ; jz .Lp_r
    lea rdi, [rip + x11_io_buf] ; mov rsi, r13 ; mov ecx, r15d ; rep movsb ; jmp .Lp_r
.Lp_xy: mov rdi, r12 ; movsx esi, WORD PTR [r13 + 24] ; movsx edx, WORD PTR [r13 + 26] ; ret
.Lp_q:  mov DWORD PTR [rbp + XS_INLEN], 0 ; mov ebx, 2 ; jmp .Lp_r
.Lp_0:  xor ebx, ebx ; jmp .Lp_r
.Lp_er: mov ebx, -1
.Lp_r:  mov eax, ebx ; pop r15 ; pop r14 ; pop r13 ; pop rbx ; ret

.Lstop_aud:
    call audio_live_stop ; xor eax, eax ; mov [rbp + XS_AUDOK], al ; mov [rbp + XS_ENGON], al
    mov [r12 + UI_AUDIO_LIVE], eax ; and DWORD PTR [r12 + UI_PLAYING], 1 ; ret

/* Connect the player if it is not running yet (one failure disables it for the session). */
.Lstart_aud:
    mov BYTE PTR [rbp + XS_ENGON], 1 ; cmp WORD PTR [rbp + XS_AUDOK], 0 ; jne .Lsu_r   /* AUDOK | AUDFAIL */
    call audio_live_start ; mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; test eax, eax ; jz .Lsu_f
    mov BYTE PTR [rbp + XS_AUDOK], 1 ; mov DWORD PTR [r12 + UI_AUDIO_LIVE], 1 ; ret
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
    mov rdi, r12 ; call ui_init ; call perf_init ; call .Lconnect_x ; test eax, eax ; js .Lxr_f
    mov BYTE PTR [rbp + XS_DIRTY], 1
.Lxr_l:
    xor edi, edi ; cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Lxr_t1 ; cmp BYTE PTR [rbp + XS_ENGON], 0 ; jne .Lxr_p
.Lxr_t1: mov edi, 40
.Lxr_p:
    call .Lpump ; cmp eax, 2 ; je .Lxr_ok ; test eax, eax ; js .Lxr_f
    call perf_tick ; test eax, eax ; jz .Lxr_nk ; mov WORD PTR [rbp + XS_DIRTY], 0x0101
.Lxr_nk:

    xor eax, eax ; cmp [r12 + UI_EXPORT_REQ], eax ; je .Lsa_m
    mov [r12 + UI_EXPORT_REQ], eax
    call .Lload_vargs ; call main_export_cue_wav ; mov ecx, 2 ; sub ecx, eax ; mov [r12 + UI_EXPORT_FLASH], ecx ; mov edi, -1 ; call perf_reset ; mov DWORD PTR [rbp + XS_LASTKEY], -1 ; mov BYTE PTR [rbp + XS_DIRTY], 1
.Lsa_m:
    xor eax, eax ; cmp [r12 + UI_MACROS_DIRTY], eax ; je .Lsa_p
    mov [r12 + UI_MACROS_DIRTY], eax ; lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros ; mov BYTE PTR [rbp + XS_DIRTY], 1
.Lsa_p:
    test DWORD PTR [r12 + UI_PLAYING], 1 ; jz .Lsa_st
    mov eax, [r12 + UI_CUR_PRESET] ; shl eax, 16 ; mov ecx, [r12 + UI_NOTE] ; shl ecx, 8 ; or eax, ecx ; or eax, [r12 + UI_VOICING]
    cmp BYTE PTR [rbp + XS_GATE], 0 ; je .Lsa_tr ; cmp eax, [rbp + XS_LASTKEY] ; je .Las_go
.Lsa_tr:
    mov [rbp + XS_LASTKEY], eax ; call .Lload_vargs ; call dsp_trigger_voicing ; mov edi, [r12 + UI_CUR_PRESET] ; call perf_reset
    mov BYTE PTR [rbp + XS_GATE], 1 ; call .Lstart_aud
    mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; jmp .Las_go
.Lsa_st:
    cmp BYTE PTR [rbp + XS_GATE], 0 ; je .Las_go
    xor edi, edi ; call dsp_note_off ; mov BYTE PTR [rbp + XS_GATE], 0 ; mov BYTE PTR [rbp + XS_TDIRTY], 1
    cmp BYTE PTR [rbp + XS_AUDOK], 0 ; jne .Las_go ; mov BYTE PTR [rbp + XS_ENGON], 0
.Las_go:
    mov eax, [r12 + UI_PLAYING] ; and eax, 2 ; or eax, [rip + perf_rec_on] ; jz .Las_ns ; call .Lstart_aud
.Las_ns:
    movzx edi, BYTE PTR [rbp + XS_AUDOK] ; call perf_rec_sync
    cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Las_an
    cmp BYTE PTR [rbp + XS_ENGON], 0 ; je .Las_dn
    cmp BYTE PTR [rbp + XS_GATE], 0 ; jne .Las_rn ; cmp DWORD PTR [rip + perf_rec_on], 0 ; jne .Las_rn
    call dsp_is_active ; test eax, eax ; jnz .Las_rn ; call .Lstop_aud ; jmp .Las_d2
.Las_rn:
    lea rbx, [rip + x11_audio_buf] ; mov rdi, rbx ; mov esi, X11_AUDIO_FRAMES ; call dsp_render_block
    mov rdi, rbx ; mov esi, eax ; call audio_live_write ; test eax, eax ; jz .Las_bk
    mov rdi, rbx ; mov esi, X11_AUDIO_FRAMES ; call perf_rec_write
    inc DWORD PTR [r12 + UI_TICK] ; test DWORD PTR [r12 + UI_TICK], 7 ; jnz .Las_dn ; mov BYTE PTR [rbp + XS_DIRTY], 1 ; jmp .Las_dn
.Las_bk: call .Lstop_aud ; mov BYTE PTR [rbp + XS_AUDFAIL], 1 ; mov DWORD PTR [r12 + UI_STATUS], 1
.Las_d2: mov WORD PTR [rbp + XS_DIRTY], 0x0101 ; jmp .Las_dn
.Las_an:
    cmp DWORD PTR [rip + perf_nheld], 0 ; jne .Las_a1 ; and DWORD PTR [r12 + UI_PLAYING], 1
.Las_a1:
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; je .Las_dn ; inc DWORD PTR [r12 + UI_TICK] ; mov BYTE PTR [rbp + XS_DIRTY], 1
.Las_dn:
    cmp BYTE PTR [rbp + XS_TDIRTY], 0 ; je .Lxr_nt ; call .Lupd_title ; mov BYTE PTR [rbp + XS_TDIRTY], 0
.Lxr_nt: cmp BYTE PTR [rbp + XS_DIRTY], 0 ; je .Lxr_l ; mov BYTE PTR [rbp + XS_DIRTY], 0 ; call .Lredraw ; test eax, eax ; jns .Lxr_l
.Lxr_f:  mov ebx, -1 ; jmp .Lxr_c
.Lxr_ok: xor ebx, ebx
.Lxr_c:  xor edi, edi ; call perf_rec_sync ; cmp BYTE PTR [rbp + XS_AUDOK], 0 ; je .Lxr_cl ; call audio_live_stop
.Lxr_cl: mov edi, [rbp + XS_FD] ; test edi, edi ; js .Lxr_r ; call io_close
.Lxr_r:  mov eax, ebx ; pop r12 ; pop rbx ; pop rbp ; ret

.section .note.GNU-stack,"",@progbits
