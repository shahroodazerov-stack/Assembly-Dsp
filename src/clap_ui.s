/*
 * CELLULOID 86 — the plugin's window (clap.gui, X11 embedded; build/celluloid86.clap only).
 *
 * The window is a second private copy of the library image, with its own thread and X connection. It
 * draws with src/ui.s and src/x11.s and never touches the engine: it writes into one ring in the
 * plugin's own image and reads the plugin's settings and meter from there. Entries are one u64:
 *     kind, index, note, velocity (u8 each), f32 value
 *
 * The thread has no libc state, so it must not call the host, and it blocks all signals.
 */
.set PLUG, 1
.include "src/x11.s"

.equ CL_PARAMS,  16
.equ CL_MACRO0,  4
.equ CG_RING,    256
.equ CG_VALUE,   0
.equ CG_BEGIN,   1                 /* gestures: one undo step per drag */
.equ CG_END,     2
.equ CG_ON,      3
.equ CG_OFF,     4
.equ CG_STACK,   65536
.equ CG_ENV,     65536
.equ CG_ENVN,    1024
.equ CG_KEYS,    0x3               /* key press and release in the event mask */
.equ CG_CLONE,   0x350F00          /* VM FS FILES SIGHAND THREAD SYSVSEM PARENT_SETTID CHILD_CLEARTID */
.equ NR_clone,   56
.equ NR_sigmask, 14
.equ NR_futex,   202
.equ HOST_REQ_PROCESS, 72

.section .rodata
.Lcg_x11:    .asciz "x11"
.Lcg_environ: .asciz "/proc/self/environ"
.balign 4
.Lcg_cw:     .byte 1, 24 ; .word 12 ; .long 0, 0 ; .word 0, 0, 0, 0, 0, 1 ; .long 0, 0x280A, 0, 0, X11_CW_EVENT_MASK - CG_KEYS, 0
             .byte 55, 0 ; .word 4 ; .long 0, 0, 0                       /* graphics context */
             .byte 8, 0 ; .word 2 ; .long 0                              /* map */
.equ CG_CW,  . - .Lcg_cw

.section .bss
.balign 8
/* used in the plugin's own image */
cg_q:        .zero CG_RING*8
cg_head:     .zero 4               /* written by the window */
cg_tail:     .zero 4               /* written by the plugin */
.globl cg_host, cg_open, cg_busy, cg_beat
cg_host:     .zero 8               /* clap_host */
cg_win:      .zero 8               /* image of the window, 0 = none */
cg_open:     .zero 4
cg_busy:     .zero 4               /* sound is coming out */
cg_beat:     .zero 4               /* counts processed blocks */
cg_skip:     .zero 4               /* a loaded state overrules values queued before this position */
cg_mn:       .zero 4               /* frames in cg_mb */
cg_mb:       .zero X11_AUDIO_FRAMES*4
/* used in the window's image */
cg_d:        .zero 8               /* plugin image - window image */
cg_lh:       .zero 4               /* ring head, not yet published */
cg_grip:     .zero 4               /* parameters inside a gesture */
cg_seen:     .zero CL_PARAMS*4     /* parameter values both sides know */
cg_now:      .zero CL_PARAMS*4
cg_aud:      .zero 4               /* what the Play button sounds: cue, note, voicing; 0 = nothing */
cg_last:     .zero 4               /* last cg_beat, and passes since it moved */
cg_still:    .zero 4
cg_size:     .zero 4               /* width | height << 16: now, and wanted by the host */
cg_want:     .zero 4
cg_parent:   .zero 4
cg_kbd:      .zero 4               /* 1 = the search box has the keyboard */
cg_tid:      .zero 4               /* the kernel clears it when the thread is gone */
cg_quit:     .zero 4
cg_cmap:     .zero 4
cg_visual:   .zero 4
.balign 8
cg_envp:     .zero (CG_ENVN + 1)*8
cg_env:      .zero CG_ENV + 1
.balign 16
             .zero CG_STACK
cg_stack:

.section .text
/* ------------------------------------------------------------------ */
/* Plugin side                                                         */
/* ------------------------------------------------------------------ */
/* cg_drain(rsi = host's output events or 0, r12 = UI state): apply what the window sent */
.globl cg_drain
cg_drain:
    push rbx ; push rbp ; push r13 ; sub rsp, 64 ; mov rbp, rsi
.Ldr_l:
    mov ebx, [rip + cg_tail] ; cmp ebx, [rip + cg_head] ; je .Ldr_r
    lea rcx, [rip + cg_q] ; movzx eax, bl ; mov r13, [rcx + rax*8]
    movzx ecx, r13b ; mov eax, r13d ; movzx edi, ah ; mov esi, r13d ; shr esi, 16 ; movzx esi, sil ; mov edx, r13d ; shr edx, 24
    cmp ecx, CG_ON ; je .Ldr_on ; ja .Ldr_off
    test ecx, ecx ; jnz 1f ; mov eax, ebx ; sub eax, [rip + cg_skip] ; js .Ldr_n ; mov rax, r13 ; shr rax, 32 ; movd xmm0, eax ; cvtss2sd xmm0, xmm0 ; movsd [rsp + 48], xmm0 ; call cl_set ; xor ecx, ecx
1:  test rbp, rbp ; jz .Ldr_n
    mov eax, r13d ; movzx eax, ah ; mov [rsp + 16], rax ; and QWORD PTR [rsp + 24], 0 ; or QWORD PTR [rsp + 32], -1 ; or QWORD PTR [rsp + 40], -1
    mov eax, 56 ; mov edx, 5 ; test ecx, ecx ; jz 2f ; mov eax, 20 ; lea edx, [rcx + 6]
2:  mov [rsp], rax ; shl edx, 16 ; mov [rsp + 8], rdx ; mov rdi, rbp ; mov rsi, rsp ; call [rbp + 8]
.Ldr_n: inc ebx ; mov [rip + cg_tail], ebx ; jmp .Ldr_l
.Ldr_on: call perf_press ; jmp .Ldr_n
.Ldr_off: call perf_release ; jmp .Ldr_n
.Ldr_r: add rsp, 64 ; pop r13 ; pop rbp ; pop rbx ; ret

/* cg_view(rdi = f64[CL_PARAMS]): the settings, with those still in the ring. Hosts with stopped audio may
 * ask for the values and save them without ever calling process or flush. */
.globl cg_view
cg_view:
    mov r8, rdi ; lea rsi, [rip + cl_val] ; mov ecx, CL_PARAMS ; mov edx, [rip + cg_tail] ; rep movsq ; lea rsi, [rip + cg_q]
1:  cmp edx, [rip + cg_head] ; je 3f ; movzx eax, dl ; mov rax, [rsi + rax*8] ; test al, al ; jnz 2f
    mov ecx, edx ; sub ecx, [rip + cg_skip] ; js 2f ; movzx ecx, ah ; shr rax, 32 ; movd xmm0, eax ; cvtss2sd xmm0, xmm0 ; movsd [r8 + rcx*8], xmm0
2:  inc edx ; jmp 1b
3:  ret

/* cg_forget: a state is about to replace the settings */
.globl cg_forget
cg_forget: mov eax, [rip + cg_head] ; mov [rip + cg_skip], eax ; ret

/* cg_meter(rsi = s16 stereo, ecx = frames): ui_meter wants whole blocks */
.globl cg_meter
cg_meter:
    cmp DWORD PTR [rip + cg_open], 0 ; je 2f
1:  mov edx, [rip + cg_mn] ; lea rdi, [rip + cg_mb] ; mov eax, [rsi] ; mov [rdi + rdx*4], eax ; add rsi, 4 ; inc edx ; mov [rip + cg_mn], edx
    cmp edx, X11_AUDIO_FRAMES ; jne 3f ; and DWORD PTR [rip + cg_mn], 0 ; push rsi ; push rcx ; mov esi, edx ; call ui_meter ; pop rcx ; pop rsi
3:  dec ecx ; jnz 1b
2:  ret

/* Call function rax of the window's image */
.Lwin:
    lea r10, [rip + __ehdr_start] ; sub rax, r10 ; add rax, [rip + cg_win] ; jmp rax

.Lcg_is: /* ZF = (rsi = API name, edx = floating) is what we offer */
    test dl, dl ; jnz 1f ; test rsi, rsi ; jz 2f ; cmp DWORD PTR [rsi], 0x313178       /* "x11" */
1:  ret
2:  inc esi ; ret

.globl cg_f_is, cg_f_pref, cg_f_create, cg_f_destroy, cg_f_scale, cg_f_get, cg_f_can, cg_f_hints, cg_f_adjust, cg_f_set, cg_f_parent, cg_f_trans, cg_f_title, cg_f_show, cg_f_hide
cg_f_is: call .Lcg_is ; sete al ; movzx eax, al ; ret
cg_f_pref: lea rax, [rip + .Lcg_x11] ; mov [rsi], rax ; mov BYTE PTR [rdx], 0
cg_f_can: cg_f_hide: mov eax, 1
cg_f_title: ret
cg_f_scale: cg_f_trans: xor eax, eax ; ret

cg_f_create:
    call .Lcg_is ; jne cg_f_scale ; cmp QWORD PTR [rip + cg_win], 0 ; jne cg_f_scale
    push r14 ; call cl_lib ; mov r14, rax ; call cl_image ; pop r14 ; test rax, rax ; jz 1f ; mov [rip + cg_win], rax
    and DWORD PTR [rip + cg_mn], 0 ; mov esi, [rip + cg_head] ; lea rdi, [rip + __ehdr_start] ; lea rax, [rip + .Lw_open] ; call .Lwin
    test eax, eax ; jz .Lcg_unmap ; mov eax, 1
1:  ret
.Lcg_unmap:
    mov rdi, [rip + cg_win] ; lea rsi, [rip + _end] ; lea rax, [rip + __ehdr_start] ; sub rsi, rax ; mov eax, NR_munmap ; syscall
    and QWORD PTR [rip + cg_win], 0 ; xor eax, eax ; ret

.globl cg_f_destroy
cg_f_destroy:
    cmp QWORD PTR [rip + cg_win], 0 ; je cg_f_title
    lea rax, [rip + .Lw_stop] ; call .Lwin ; and DWORD PTR [rip + cg_open], 0 ; jmp .Lcg_unmap

cg_f_get: /* (plugin, u32 *w, u32 *h) */
    cmp QWORD PTR [rip + cg_win], 0 ; je cg_f_scale
    lea rcx, [rip + cg_want] ; lea rax, [rip + __ehdr_start] ; sub rcx, rax ; add rcx, [rip + cg_win] ; mov eax, [rcx]
    movzx ecx, ax ; shr eax, 16 ; mov [rsi], ecx ; mov [rdx], eax ; mov eax, 1 ; ret
cg_f_hints: mov DWORD PTR [rsi], 0x010101 ; mov DWORD PTR [rsi + 4], 8 ; mov DWORD PTR [rsi + 8], 5 ; mov eax, 1 ; ret
cg_f_adjust: /* the nearest 8:5 size inside the one asked for */
    mov r8, rdx ; imul eax, [rdx], 8 ; mov ecx, 5 ; xor edx, edx ; div ecx ; mov ecx, [rsi] ; cmp eax, ecx ; cmova eax, ecx
    mov ecx, UI_WIDTH/2 ; mov edx, FIT_MAX_W ; call io_clamp ; and eax, -8
    mov [rsi], eax ; imul eax, eax, 5 ; shr eax, 3 ; mov [r8], eax ; mov eax, 1 ; ret
cg_f_set: /* (plugin, w, h) */
    cmp QWORD PTR [rip + cg_win], 0 ; je cg_f_scale
    lea eax, [rsi - 64] ; cmp eax, 32767 - 64 ; ja cg_f_scale ; lea eax, [rdx - 64] ; cmp eax, 32767 - 64 ; ja cg_f_scale
    shl edx, 16 ; or edx, esi ; lea rcx, [rip + cg_want] ; lea rax, [rip + __ehdr_start] ; sub rcx, rax ; add rcx, [rip + cg_win] ; mov [rcx], edx ; mov eax, 1 ; ret
cg_f_parent: /* (plugin, clap_window *) */
    cmp QWORD PTR [rip + cg_win], 0 ; je cg_f_scale
    mov rdi, [rsi + 8] ; lea rax, [rip + .Lw_start] ; call .Lwin ; test eax, eax ; jz 1f ; mov DWORD PTR [rip + cg_open], 1
cg_f_show: /* a plugin that sleeps would not hear the window */
    mov rdi, [rip + cg_host] ; test rdi, rdi ; jz 2f ; mov rax, [rdi + HOST_REQ_PROCESS] ; test rax, rax ; jz 2f ; sub rsp, 8 ; call rax ; add rsp, 8
2:  mov eax, 1
1:  ret

/* ------------------------------------------------------------------ */
/* Window side: these three run on the host's main thread              */
/* ------------------------------------------------------------------ */
.macro WENTER
    push rbx ; push rbp ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 152 ; lea rbp, [rip + x11_st] ; lea r12, [rip + x11_ctx]
.endm
.macro WLEAVE
    add rsp, 152 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbp ; pop rbx ; ret
.endm

/* .Lw_open(rdi = plugin image, esi = ring position): connect to the X server -> eax = 1 */
.Lw_open:
    WENTER
    lea rax, [rip + __ehdr_start] ; sub rdi, rax ; mov [rip + cg_d], rdi ; mov [rip + cg_lh], esi
    /* the image has no process entry, so fetch HOME and DISPLAY the other way */
    mov eax, NR_open ; lea rdi, [rip + .Lcg_environ] ; xor esi, esi ; syscall ; test eax, eax ; js .Lwo_e ; mov ebx, eax
    mov edi, eax ; lea rsi, [rip + cg_env] ; mov edx, CG_ENV ; call io_read_all ; mov r13, rax ; mov edi, ebx ; call io_close
    test r13, r13 ; jle .Lwo_e
    lea rsi, [rip + cg_env] ; add r13, rsi ; lea rdi, [rip + cg_envp] ; mov ecx, CG_ENVN
1:  cmp rsi, r13 ; jae 3f ; mov [rdi], rsi ; add rdi, 8
2:  inc rsi ; cmp BYTE PTR [rsi - 1], 0 ; jne 2b ; dec ecx ; jnz 1b
3:  lea rdi, [rip + cg_envp] ; call io_init_environ
    mov rdi, r12 ; call ui_init ; call perf_init ; mov DWORD PTR [rbp + XS_FD], -1 ; call .Lconnect_x ; test eax, eax ; js .Lwo_x
    mov eax, 1 ; jmp .Lwo_r
.Lwo_x: mov edi, [rbp + XS_FD] ; test edi, edi ; js .Lwo_e ; call io_close
.Lwo_e: xor eax, eax
.Lwo_r: WLEAVE

/* .Lw_start(edi = the host's window): create ours in it and let the thread run -> eax = 1 */
.Lw_start:
    WENTER
    xor eax, eax ; cmp [rip + cg_tid], eax ; jne .Lws_r ; mov [rip + cg_parent], edi
    mov rdi, rsp ; lea rsi, [rip + .Lcg_cw] ; mov ecx, CG_CW ; rep movsb
    mov eax, [rbp + XS_WID] ; mov [rsp + 4], eax ; mov [rsp + 56], eax ; mov [rsp + 68], eax ; mov ecx, [rbp + XS_GC] ; mov [rsp + 52], ecx
    mov eax, [rip + cg_parent] ; mov [rsp + 8], eax ; mov eax, [rip + cg_want] ; mov [rip + cg_size], eax ; mov [rsp + 16], eax
    movzx edi, ax ; mov esi, eax ; shr esi, 16 ; call .Lfit
    mov eax, [rip + cg_visual] ; mov [rsp + 24], eax ; mov eax, [rbp + XS_BLACK] ; mov [rsp + 32], eax ; mov eax, [rip + cg_cmap] ; mov [rsp + 44], eax
    mov rsi, rsp ; mov edx, CG_CW ; call .Lxw ; test eax, eax ; js .Lws_f
    mov WORD PTR [rbp + XS_DIRTY], 1 ; mov BYTE PTR [rbp + XS_FULL], 1
    /* all signals blocked: the host's handlers expect one of its own threads */
    mov QWORD PTR [rsp], -1 ; xor edi, edi ; mov rsi, rsp ; lea rdx, [rsp + 8] ; mov r10d, 8 ; mov eax, NR_sigmask ; syscall
    mov edi, CG_CLONE ; lea rsi, [rip + cg_stack] ; lea rdx, [rip + cg_tid] ; mov r10, rdx ; xor r8d, r8d ; mov eax, NR_clone ; syscall
    test eax, eax ; jz .Lw_run ; mov ebx, eax
    mov edi, 2 ; lea rsi, [rsp + 8] ; xor edx, edx ; mov r10d, 8 ; mov eax, NR_sigmask ; syscall
    mov eax, 1 ; test ebx, ebx ; jg .Lws_r
.Lws_f: xor eax, eax
.Lws_r: WLEAVE

/* .Lw_stop: end the thread, then let go of any note the window still holds */
.Lw_stop:
    WENTER
    mov DWORD PTR [rip + cg_quit], 1
1:  mov edx, [rip + cg_tid] ; test edx, edx ; jz 2f ; lea rdi, [rip + cg_tid] ; xor esi, esi ; xor r10d, r10d ; mov eax, NR_futex ; syscall ; jmp 1b
2:  mov edi, [rbp + XS_FD] ; call io_close
    mov rdi, [rip + ui_st + 40] ; test rdi, rdi ; jz 5f                      /* the canvas, if one was drawn yet */
    mov esi, UI_WIDTH*UI_HEIGHT*4 ; mov eax, NR_munmap ; syscall
5:
    mov eax, CG_OFF ; call .Lpush ; mov eax, CG_OFF | 1 << 8 ; call .Lpush
    xor ebx, ebx                                                              /* and of any gesture */
3:  btr DWORD PTR [rip + cg_grip], ebx ; jnc 4f ; mov eax, ebx ; shl eax, 8 ; or eax, CG_END ; call .Lpush
4:  inc ebx ; cmp ebx, CL_PARAMS ; jb 3b ; call .Lpublish ; WLEAVE

/* ------------------------------------------------------------------ */
/* The window's thread                                                 */
/* ------------------------------------------------------------------ */
.Lw_run:
    mov edi, 45 ; call .Lpump ; cmp eax, 2 ; je .Lwr_x ; test eax, eax ; js .Lwr_x
    cmp DWORD PTR [rip + cg_quit], 0 ; jne .Lwr_x
    mov eax, [rip + cg_want] ; cmp eax, [rip + cg_size] ; je 1f ; mov [rip + cg_size], eax
    sub rsp, 24 ; mov DWORD PTR [rsp], 5 << 16 | 12 ; mov ecx, [rbp + XS_WID] ; mov [rsp + 4], ecx ; mov DWORD PTR [rsp + 8], 0xC
    movzx ecx, ax ; mov [rsp + 12], ecx ; shr eax, 16 ; mov [rsp + 16], eax ; mov rsi, rsp ; mov edx, 20 ; call .Lxw ; add rsp, 24 ; test eax, eax ; js .Lwr_x
1:  movzx edi, BYTE PTR [rip + ui_smode] ; cmp edi, [rip + cg_kbd] ; je 2f ; call .Lkeyboard ; test eax, eax ; js .Lwr_x
2:  call .Lsync_all ; call ui_tip_tick ; or [rbp + XS_DIRTY], al
    cmp BYTE PTR [rbp + XS_DIRTY], 0 ; je .Lw_run ; mov BYTE PTR [rbp + XS_DIRTY], 0 ; call .Lredraw ; test eax, eax ; jns .Lw_run
.Lwr_x: xor edi, edi ; mov eax, NR_exit ; syscall

/* .Lkeyboard(edi = 1 take it, 0 give it back): typing goes to the search box only while it is open,
 * so the host keeps its own shortcuts */
.Lkeyboard:
    mov [rip + cg_kbd], edi ; push rdi ; call .Lkeymask ; pop rdi ; test eax, eax ; js 1f
    sub rsp, 24 ; mov DWORD PTR [rsp], 3 << 16 | 2 << 8 | 42 ; mov eax, [rbp + XS_WID] ; test edi, edi ; cmovz eax, [rip + cg_parent]
    mov [rsp + 4], eax ; and QWORD PTR [rsp + 8], 0 ; mov rsi, rsp ; mov edx, 12 ; call .Lxw ; add rsp, 24
1:  ret
.Lkeymask:
    sub rsp, 24 ; mov DWORD PTR [rsp], 4 << 16 | 2 ; mov eax, [rbp + XS_WID] ; mov [rsp + 4], eax ; mov DWORD PTR [rsp + 8], 0x800
    imul eax, edi, CG_KEYS ; or eax, X11_CW_EVENT_MASK - CG_KEYS ; mov [rsp + 12], eax ; mov rsi, rsp ; mov edx, 16 ; call .Lxw ; add rsp, 24 ; ret
/* The user went elsewhere: stop typing, and leave the keyboard where it is now */
.Lfocus_out:
    cmp BYTE PTR [r13 + 8], 0 ; jne 1f ; cmp BYTE PTR [r13 + 1], 5 ; jae 1f          /* a grab, or only the pointer's focus */
    mov BYTE PTR [rip + ui_smode], 0 ; and DWORD PTR [rip + cg_kbd], 0 ; xor edi, edi ; jmp .Lkeymask
1:  ret

/* .Lpush(rax = entry): queue it if there is room */
.Lpush:
    mov ecx, [rip + cg_lh] ; lea rdx, [rip + cg_q] ; add rdx, [rip + cg_d] ; mov r8d, ecx ; sub r8d, [rdx + CG_RING*8 + 4] ; cmp r8d, CG_RING ; jae 1f
    movzx r8d, cl ; mov [rdx + r8*8], rax ; inc ecx ; mov [rip + cg_lh], ecx
1:  ret
.Lpublish: mov ecx, [rip + cg_lh] ; lea rdx, [rip + cg_head] ; add rdx, [rip + cg_d] ; mov [rdx], ecx ; ret

/* Stand-ins for perform.s: the on-screen piano sounds in the plugin */
plug_press: /* (edi = 0, esi = note, edx = velocity) */
    push rsi ; push rdx ; call .Lsend ; pop rdx ; pop rsi
    test DWORD PTR [r12 + UI_PLAYING], 1 ; jnz 1f ; mov [r12 + UI_NOTE], esi
1:  mov eax, edx ; shl eax, 8 ; or eax, esi ; shl eax, 16 ; or eax, CG_ON ; call .Lpush ; jmp .Lpublish
.globl plug_press, plug_release
plug_release: mov eax, CG_OFF ; call .Lpush ; jmp .Lpublish

/* Window state -> cg_now */
.Lgather:
    lea r8, [rip + cg_now] ; mov eax, [r12 + UI_CUR_PRESET] ; mov ecx, eax ; shr ecx, 8 ; mov [r8], ecx ; mov ecx, eax ; shr ecx, 4 ; and ecx, 15 ; mov [r8 + 4], ecx
    and eax, 15 ; mov [r8 + 8], eax ; mov eax, [r12 + UI_VOICING] ; mov [r8 + 12], eax ; xor ecx, ecx
1:  movsx eax, BYTE PTR [r12 + UI_MACROS + rcx] ; mov [r8 + rcx*4 + CL_MACRO0*4], eax ; inc ecx ; cmp ecx, 8 ; jb 1b
    mov eax, [rip + perf_drums] ; mov [r8 + 12*4], eax ; mov eax, [rip + perf_second] ; mov [r8 + 13*4], eax
    mov eax, [rip + perf_split] ; mov [r8 + 14*4], eax ; mov eax, [rip + perf_level] ; mov [r8 + 15*4], eax ; ret

/* Tell the plugin what changed here */
.Lsend:
    push rbx ; push r13 ; call .Lgather ; xor ebx, ebx
.Lse_l:
    mov eax, [rip + cg_lh] ; lea rdx, [rip + cg_tail] ; add rdx, [rip + cg_d] ; sub eax, [rdx] ; cmp eax, CG_RING - 8 ; ja .Lse_r     /* nobody listens: try again later */
    mov r13d, ebx ; shl r13d, 8 ; lea r8, [rip + cg_now] ; mov eax, [r8 + rbx*4] ; lea r8, [rip + cg_seen] ; cmp eax, [r8 + rbx*4] ; je .Lse_e
    mov [r8 + rbx*4], eax ; bts DWORD PTR [rip + cg_grip], ebx ; jc 1f ; lea eax, [r13 + CG_BEGIN] ; call .Lpush
1:  lea r8, [rip + cg_now] ; cvtsi2ss xmm0, DWORD PTR [r8 + rbx*4] ; movd eax, xmm0 ; shl rax, 32 ; or rax, r13 ; call .Lpush ; jmp .Lse_n
.Lse_e: /* unchanged: the gesture ends unless its slider is still held */
    lea eax, [rbx - CL_MACRO0] ; test eax, eax ; js 1f ; cmp eax, [r12 + UI_DRAG_KNOB] ; je .Lse_n
1:  btr DWORD PTR [rip + cg_grip], ebx ; jnc .Lse_n ; lea eax, [r13 + CG_END] ; call .Lpush
.Lse_n: inc ebx ; cmp ebx, CL_PARAMS ; jb .Lse_l
.Lse_r: call .Lpublish ; pop r13 ; pop rbx ; ret

/* Once per pass: take over what the host changed, send what was changed here, follow the sound */
.Lsync_all:
    push rbx ; push r13 ; push r14 ; mov r14, [rip + cg_d]
    lea rcx, [rip + cg_tail] ; mov eax, [rcx + r14] ; cmp eax, [rip + cg_lh] ; je 1f             /* else our own changes are still under way, */
    lea rcx, [rip + cg_skip] ; mov eax, [rcx + r14] ; cmp eax, [rip + cg_lh] ; jne .Lsy_s                     /* unless a loaded state overruled them */
1:
    call .Lgather ; xor ebx, ebx ; xor r13d, r13d ; lea rdx, [rip + cl_val] ; add rdx, r14 ; lea r8, [rip + cg_now] ; lea r9, [rip + cg_seen]
1:  cvtsd2si eax, [rdx + rbx*8] ; cmp eax, [r9 + rbx*4] ; je 2f ; mov [r9 + rbx*4], eax ; mov [r8 + rbx*4], eax ; bts r13d, ebx
2:  inc ebx ; cmp ebx, CL_PARAMS ; jb 1b
    test r13d, r13d ; jz .Lsy_s ; mov BYTE PTR [rbp + XS_DIRTY], 1
    mov eax, [r8 + 12] ; mov [r12 + UI_VOICING], eax ; mov eax, [r8 + 12*4] ; mov [rip + perf_drums], eax ; xor ecx, ecx
    mov eax, [r8 + 13*4] ; mov [rip + perf_second], eax ; mov eax, [r8 + 14*4] ; mov [rip + perf_split], eax ; mov eax, [r8 + 15*4] ; mov [rip + perf_level], eax
3:  mov eax, [r8 + rcx*4 + CL_MACRO0*4] ; mov [r12 + UI_MACROS + rcx], al ; inc ecx ; cmp ecx, 8 ; jb 3b
    test r13d, 7 ; jz .Lsy_s ; mov eax, [r8] ; shl eax, 4 ; or eax, [r8 + 4] ; shl eax, 4 ; or eax, [r8 + 8] ; call ui_set_cue
.Lsy_s:
    call .Lsend
    /* the Play button holds a note, struck again when the cue, octave or chord changes */
    xor ebx, ebx ; test DWORD PTR [r12 + UI_PLAYING], 1 ; jz 1f
    mov ebx, [r12 + UI_CUR_PRESET] ; shl ebx, 8 ; or ebx, [r12 + UI_NOTE] ; shl ebx, 2 ; or ebx, [r12 + UI_VOICING] ; bts ebx, 31
1:  cmp ebx, [rip + cg_aud] ; je 3f ; mov [rip + cg_aud], ebx ; mov eax, CG_OFF | 1 << 8 ; call .Lpush
    test ebx, ebx ; jz 2f ; mov eax, [r12 + UI_NOTE] ; shl eax, 16 ; or eax, 100 << 24 | 1 << 8 | CG_ON ; call .Lpush
2:  call .Lpublish
3:  /* keys that sound, whoever plays them */
    lea rsi, [rip + perf_cnt] ; lea rdi, [rsi] ; add rsi, r14 ; xor ecx, ecx ; xor edx, edx
4:  mov rax, [rsi + rcx] ; cmp rax, [rdi + rcx] ; je 5f ; mov [rdi + rcx], rax ; mov BYTE PTR [rbp + XS_DIRTY], 1
5:  add ecx, 8 ; cmp ecx, 128 ; jb 4b
    /* audio counts as live while the host keeps asking for blocks */
    lea rcx, [rip + cg_beat] ; mov eax, [rcx + r14] ; inc DWORD PTR [rip + cg_still] ; cmp eax, [rip + cg_last] ; je 6f
    mov [rip + cg_last], eax ; and DWORD PTR [rip + cg_still], 0
6:  xor eax, eax ; cmp DWORD PTR [rip + cg_still], 10 ; setb al ; lea rcx, [rip + cg_busy] ; mov edx, [rcx + r14] ; test edx, edx ; setnz dl ; and dl, al ; add dl, dl
    cmp eax, [r12 + UI_AUDIO_LIVE] ; je 7f ; mov [r12 + UI_AUDIO_LIVE], eax ; mov BYTE PTR [rbp + XS_DIRTY], 1
7:  movzx edx, dl ; mov eax, [r12 + UI_PLAYING] ; mov ecx, eax ; and eax, 1 ; or eax, edx ; mov [r12 + UI_PLAYING], eax ; or ecx, eax ; and ecx, 2 ; jz 8f
    inc DWORD PTR [r12 + UI_TICK] ; mov BYTE PTR [rbp + XS_DIRTY], 1
    lea rdi, [rip + ui_scope] ; lea rsi, [rdi + r14] ; mov ecx, 256 + 8 + 4 ; rep movsb
8:  pop r14 ; pop r13 ; pop rbx ; ret

.section .note.GNU-stack,"",@progbits
