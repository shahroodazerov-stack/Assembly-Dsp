/*
 * CELLULOID 86 v3 — Ultra-Compact live audio backend (pipe to aplay, else pacat; raw syscalls).
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ NR_access, 21
.equ WNOHANG,   1
.equ NR_fcntl,  72
.equ F_SETPIPE_SZ, 1031
.equ PIPE_BYTES, 4096   /* 21 ms; the 64 KiB default adds 341 ms of key-to-ear delay */

.section .rodata.str,"a",@progbits
.Lenv_ap:  .asciz "CELLULOID_APLAY"
.Ldef_p:   .asciz "/usr/bin/aplay","/bin/aplay","/usr/local/bin/aplay" ; .byte 0
.Lap_args: .asciz "aplay","-q","-t","raw","-f","S16_LE","-r","48000","-c","2","-B","40000" ; .byte 0
.Lpc_p:    .asciz "/usr/bin/pacat"                 /* PulseAudio and PipeWire desktops without alsa-utils */
.Lpc_args: .asciz "pacat","--raw","--format=s16le","--rate=48000","--channels=2","--latency-msec=40","--client-name=Celluloid 86" ; .byte 0

.section .bss
.balign 4
audio_st:
audio_fd_p1: .zero 4
audio_pid:   .zero 4

.section .text

.Lwait_pid:
    mov eax, NR_wait4 ; mov edi, ebx ; lea rsi, [rsp + 8] ; xor r10d, r10d ; syscall ; cmp rax, -4 ; je .Lwait_pid ; ret

.Lspawn: /* (rdi = program, r13 = arguments) -> eax = 1 when started */
    push r12 ; sub rsp, 120 ; mov r12, rdi
    mov eax, NR_access ; mov esi, 1 ; syscall ; test rax, rax ; js .Ls_f
    mov eax, NR_pipe ; mov rdi, rsp ; syscall ; test rax, rax ; js .Ls_f
    mov eax, NR_fcntl ; mov edi, [rsp + 4] ; mov esi, F_SETPIPE_SZ ; mov edx, PIPE_BYTES ; syscall
    mov eax, NR_fork ; syscall ; test rax, rax ; js .Ls_cl ; jz .Ls_ch
    mov [rip + audio_pid], eax ; mov edi, [rsp] ; call io_close
    mov eax, [rsp + 4] ; inc eax ; mov [rip + audio_fd_p1], eax ; mov eax, 1 ; jmp .Ls_r
.Ls_ch:
    mov edi, [rsp + 4] ; call io_close
    mov edi, [rsp] ; xor esi, esi ; mov eax, NR_dup2 ; syscall ; call io_close
    mov rsi, r13 ; lea rdi, [rsp + 8]
.Ls_av: cmp BYTE PTR [rsi], 0 ; je .Ls_ex ; mov [rdi], rsi ; add rdi, 8
.Ls_as: cmp BYTE PTR [rsi], 0 ; lea rsi, [rsi + 1] ; jne .Ls_as ; jmp .Ls_av
.Ls_ex: mov QWORD PTR [rdi], 0
    mov eax, NR_execve ; mov rdi, r12 ; lea rsi, [rsp + 8] ; mov rdx, [rip + io_environ] ; syscall
    mov eax, NR_exit_group ; mov edi, 127 ; syscall
.Ls_cl: mov edi, [rsp + 4] ; call io_close ; mov edi, [rsp] ; call io_close
.Ls_f:  xor eax, eax
.Ls_r:  add rsp, 120 ; pop r12 ; ret

.globl audio_live_start
audio_live_start:
    push rbx ; push r13 ; lea r13, [rip + .Lap_args] ; cmp DWORD PTR [rip + audio_fd_p1], 0 ; jnz .Lal_1
    lea rdi, [rip + .Lenv_ap] ; call io_getenv ; test rax, rax ; jz .Lal_d
    mov rdi, rax ; call .Lspawn ; test eax, eax ; jnz .Lal_1
.Lal_d: lea rbx, [rip + .Ldef_p]
.Lal_l: cmp BYTE PTR [rbx], 0 ; je .Lal_p ; mov rdi, rbx ; call .Lspawn ; test eax, eax ; jnz .Lal_1
.Lal_s: cmp BYTE PTR [rbx], 0 ; lea rbx, [rbx + 1] ; jne .Lal_s ; jmp .Lal_l
.Lal_p: lea rdi, [rip + .Lpc_p] ; lea r13, [rip + .Lpc_args] ; call .Lspawn ; jmp .Lal_r
.Lal_1: mov eax, 1
.Lal_r: pop r13 ; pop rbx ; ret

.globl audio_live_write
audio_live_write:
    push rbx ; push r12 ; mov eax, [rip + audio_fd_p1] ; dec eax ; js .Law_0
    mov ebx, eax ; mov r12d, esi ; mov edx, esi ; shl rdx, 2 ; mov rsi, rdi ; mov edi, ebx ; call io_write_all
    test rax, rax ; jnz .Law_b ; mov eax, r12d ; pop r12 ; pop rbx ; ret
.Law_b: mov DWORD PTR [rip + audio_fd_p1], 0 ; mov edi, ebx ; call io_close
.Law_0: xor eax, eax ; pop r12 ; pop rbx ; ret

.globl audio_live_stop
audio_live_stop:
    push rbx ; push r12 ; sub rsp, 24
    mov eax, [rip + audio_fd_p1] ; dec eax ; mov ebx, [rip + audio_pid]
    mov QWORD PTR [rip + audio_st], 0
    test eax, eax ; js .Lst_nf ; mov edi, eax ; call io_close
.Lst_nf: test ebx, ebx ; jle .Lst_d ; mov r12d, 40
.Lst_w: mov edx, WNOHANG ; call .Lwait_pid ; test rax, rax ; jnz .Lst_d ; dec r12d ; jz .Lst_k
    xor eax, eax ; mov [rsp], rax ; mov QWORD PTR [rsp + 8], 5000000
    mov eax, NR_nanosleep ; mov rdi, rsp ; xor esi, esi ; syscall ; jmp .Lst_w
.Lst_k: mov eax, NR_kill ; mov edi, ebx ; mov esi, 15 ; syscall ; xor edx, edx ; call .Lwait_pid
.Lst_d: add rsp, 24 ; pop r12 ; pop rbx ; ret

.section .note.GNU-stack,"",@progbits
