/*
 * CELLULOID 86 — live audio backend.
 * Pipes raw S16_LE stereo 48 kHz PCM into aplay (ALSA command line player).
 * Pure x86-64 assembly, raw syscalls.  Optionally CELLULOID_APLAY overrides
 * the player path (used by tests and custom setups).
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ O_CLOEXEC,         0x80000
.equ NR_dup2,           33
.equ WNOHANG,           1

.section .rodata
.Lenv_aplay:    .asciz "CELLULOID_APLAY"
.Lpath_usr:     .asciz "/usr/bin/aplay"
.Lpath_bin:     .asciz "/bin/aplay"
.Lpath_local:   .asciz "/usr/local/bin/aplay"

.Lap_aplay:     .asciz "aplay"
.Lap_q:         .asciz "-q"
.Lap_t:         .asciz "-t"
.Lap_raw:       .asciz "raw"
.Lap_f:         .asciz "-f"
.Lap_s16:       .asciz "S16_LE"
.Lap_r:         .asciz "-r"
.Lap_rate:      .asciz "48000"
.Lap_c:         .asciz "-c"
.Lap_ch:        .asciz "2"

.balign 8
.Laplay_argv:
    .quad .Lap_aplay, .Lap_q, .Lap_t, .Lap_raw, .Lap_f, .Lap_s16
    .quad .Lap_r, .Lap_rate, .Lap_c, .Lap_ch, 0

.balign 8
.Ldefault_paths:
    .quad .Lpath_usr, .Lpath_bin, .Lpath_local, 0

.section .data
.balign 4
audio_fd:
    .long -1
audio_pid:
    .long 0

.section .text

/*
 * .Lspawn_aplay(rdi=path) -> eax=1 ok, 0 fail.  (internal)
 * Stack locals (rsp-relative after frame setup):
 *   [rsp+0]  data_pipe[0] read   [rsp+4]  data_pipe[1] write
 *   [rsp+8]  err_pipe[0]  read   [rsp+12] err_pipe[1]  write (CLOEXEC)
 *   [rsp+16] handshake / errno scratch
 *   [rsp+24] wait status scratch
 */
.Lspawn_aplay:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 80
    mov r12, rdi                /* path */

    /* pipe2(data_pipe, 0) */
    mov eax, NR_pipe2
    lea rdi, [rsp]
    xor esi, esi
    syscall
    test rax, rax
    js .Ls_fail

    /* pipe2(err_pipe, O_CLOEXEC) */
    mov eax, NR_pipe2
    lea rdi, [rsp + 8]
    mov esi, O_CLOEXEC
    syscall
    test rax, rax
    js .Ls_close_data

    /* fork */
    mov eax, NR_fork
    syscall
    test rax, rax
    js .Ls_close_both
    jz .Ls_child

    /* ---------------- parent ---------------- */
    mov ebx, eax                /* child pid */
    mov edi, DWORD PTR [rsp]    /* close data read */
    mov eax, NR_close
    syscall
    mov edi, DWORD PTR [rsp + 12] /* close err write */
    mov eax, NR_close
    syscall

.Ls_read_hs:
    mov eax, NR_read
    mov edi, DWORD PTR [rsp + 8]
    lea rsi, [rsp + 16]
    mov edx, 8
    syscall
    cmp rax, -4                 /* EINTR */
    je .Ls_read_hs
    test rax, rax
    jnz .Ls_exec_failed         /* >0: exec failed; <0: read error */

    /* EOF on handshake: exec succeeded */
    mov edi, DWORD PTR [rsp + 8]
    mov eax, NR_close
    syscall
    mov eax, DWORD PTR [rsp + 4]
    mov DWORD PTR [rip + audio_fd], eax
    mov DWORD PTR [rip + audio_pid], ebx
    mov eax, 1
    jmp .Ls_epilogue

.Ls_exec_failed:
    mov edi, DWORD PTR [rsp + 8]
    mov eax, NR_close
    syscall
    mov edi, DWORD PTR [rsp + 4]
    mov eax, NR_close
    syscall
.Ls_reap:
    mov eax, NR_wait4
    mov edi, ebx
    lea rsi, [rsp + 24]
    xor edx, edx
    xor r10d, r10d
    syscall
    cmp rax, -4
    je .Ls_reap
    xor eax, eax
    jmp .Ls_epilogue

    /* ---------------- child ----------------- */
.Ls_child:
    mov edi, DWORD PTR [rsp + 4] /* close data write */
    mov eax, NR_close
    syscall
    mov edi, DWORD PTR [rsp + 8] /* close err read */
    mov eax, NR_close
    syscall

    /* dup2(data_read, 0) */
    mov edi, DWORD PTR [rsp]
    xor esi, esi
    mov eax, NR_dup2
    syscall
    test rax, rax
    js .Ls_child_fail
    /* close original data_read unless it is fd 0 */
    mov edi, DWORD PTR [rsp]
    test edi, edi
    jz .Ls_child_exec
    mov eax, NR_close
    syscall

.Ls_child_exec:
    mov eax, NR_execve
    mov rdi, r12
    lea rsi, [rip + .Laplay_argv]
    mov rdx, QWORD PTR [rip + io_environ]
    syscall
    /* execve returned: report failure through handshake pipe */
.Ls_child_fail:
    mov DWORD PTR [rsp + 16], eax
    mov eax, NR_write
    mov edi, DWORD PTR [rsp + 12]
    lea rsi, [rsp + 16]
    mov edx, 4
    syscall
    mov eax, NR_exit_group
    mov edi, 127
    syscall

    /* pipe failure cleanup */
.Ls_close_both:
    mov edi, DWORD PTR [rsp + 4]
    mov eax, NR_close
    syscall
.Ls_close_data:
    mov edi, DWORD PTR [rsp]
    mov eax, NR_close
    syscall
.Ls_fail:
    xor eax, eax
.Ls_epilogue:
    add rsp, 80
    pop r12
    pop rbx
    pop rbp
    ret

/* audio_live_start() -> eax=1 ok, 0 unavailable */
.globl audio_live_start
.type audio_live_start, @function
audio_live_start:
    push rbx
    mov eax, DWORD PTR [rip + audio_fd]
    test eax, eax
    jns .Lal_ok

    lea rdi, [rip + .Lenv_aplay]
    call io_getenv
    test rax, rax
    jz .Lal_defaults
    cmp BYTE PTR [rax], 0
    je .Lal_defaults
    mov rdi, rax
    call .Lspawn_aplay
    test eax, eax
    jnz .Lal_ok

.Lal_defaults:
    lea rbx, [rip + .Ldefault_paths]
.Lal_loop:
    mov rdi, QWORD PTR [rbx]
    test rdi, rdi
    jz .Lal_no
    call .Lspawn_aplay
    test eax, eax
    jnz .Lal_ok
    add rbx, 8
    jmp .Lal_loop

.Lal_ok:
    mov eax, 1
    pop rbx
    ret
.Lal_no:
    xor eax, eax
    pop rbx
    ret
.size audio_live_start, .-audio_live_start

/* audio_live_write(rdi=s16_ptr, esi=frames) -> eax=frames or 0 */
.globl audio_live_write
.type audio_live_write, @function
audio_live_write:
    push rbx
    push r12
    push r13
    push r14
    mov eax, DWORD PTR [rip + audio_fd]
    test eax, eax
    js .Law_fail
    mov r14d, esi
    test r14d, r14d
    jle .Law_fail
    mov ebx, eax                /* fd */
    mov r12, rdi                /* ptr */
    mov r13d, r14d
    shl r13, 2                  /* bytes remaining */
.Law_loop:
    mov eax, NR_write
    mov edi, ebx
    mov rsi, r12
    mov rdx, r13
    syscall
    test rax, rax
    jg .Law_adv
    cmp rax, -4                 /* EINTR */
    je .Law_loop
    jmp .Law_broken
.Law_adv:
    add r12, rax
    sub r13, rax
    jnz .Law_loop
    mov eax, r14d
    jmp .Law_ret
.Law_broken:
    mov DWORD PTR [rip + audio_fd], -1
    mov edi, ebx
    mov eax, NR_close
    syscall
.Law_fail:
    xor eax, eax
.Law_ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size audio_live_write, .-audio_live_write

/* audio_live_stop(): close pipe, reap player (kill after 200 ms) */
.globl audio_live_stop
.type audio_live_stop, @function
audio_live_stop:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov eax, DWORD PTR [rip + audio_fd]
    mov ecx, DWORD PTR [rip + audio_pid]
    mov DWORD PTR [rip + audio_fd], -1
    mov DWORD PTR [rip + audio_pid], 0
    mov DWORD PTR [rbp - 4], ecx   /* pid */
    test eax, eax
    js .Lst_no_fd
    mov edi, eax
    call io_close
.Lst_no_fd:
    mov eax, DWORD PTR [rbp - 4]
    test eax, eax
    jle .Lst_done
    mov DWORD PTR [rbp - 8], 40    /* x 5 ms = 200 ms grace */
.Lst_wait:
    mov eax, NR_wait4
    mov edi, DWORD PTR [rbp - 4]
    lea rsi, [rbp - 16]
    mov edx, WNOHANG
    xor r10d, r10d
    syscall
    test rax, rax
    jg .Lst_done                 /* reaped */
    js .Lst_done                 /* ECHILD and friends */
    dec DWORD PTR [rbp - 8]
    jz .Lst_kill
    mov edi, 5
    call io_sleep_ms
    jmp .Lst_wait
.Lst_kill:
    mov eax, NR_kill
    mov edi, DWORD PTR [rbp - 4]
    mov esi, 15                  /* SIGTERM */
    syscall
.Lst_reap_kill:
    mov eax, NR_wait4
    mov edi, DWORD PTR [rbp - 4]
    lea rsi, [rbp - 16]
    xor edx, edx
    xor r10d, r10d
    syscall
    cmp rax, -4
    je .Lst_reap_kill
.Lst_done:
    add rsp, 32
    pop rbp
    ret
.size audio_live_stop, .-audio_live_stop

/* audio_live_active() -> eax=1 if backend connected */
.globl audio_live_active
.type audio_live_active, @function
audio_live_active:
    xor eax, eax
    cmp DWORD PTR [rip + audio_fd], 0
    setge al
    ret
.size audio_live_active, .-audio_live_active

.section .note.GNU-stack,"",@progbits
