/*
 * CELLULOID 86 v3 — Ultra-Compact OS + shared text/math helpers (zero libc).
 */
.intel_syntax noprefix
.include "celluloid.inc"

.section .bss
.balign 8
.globl io_environ
io_environ: .quad 0

.section .text

.globl io_init_environ
io_init_environ: mov [rip + io_environ], rdi ; ret

.globl io_open_write
io_open_write: mov esi, 577 ; mov edx, 420 ; mov eax, NR_open ; syscall ; ret

.globl io_close
io_close: mov eax, NR_close ; syscall ; ret

.globl io_clamp
io_clamp: cmp eax, ecx ; cmovl eax, ecx ; cmp eax, edx ; cmovg eax, edx ; ret

.globl io_str_idx
io_str_idx:
    mov rax, rdi ; test esi, esi ; jz .Lsi_r
.Lsi_l: cmp BYTE PTR [rax], 0 ; lea rax, [rax + 1] ; jne .Lsi_l ; dec esi ; jnz .Lsi_l
.Lsi_r: ret

.globl io_strlen
io_strlen:
    xor eax, eax
.Lsl: cmp BYTE PTR [rdi + rax], 0 ; je .Lsld ; inc rax ; jmp .Lsl
.Lsld: ret

.globl io_write_all
io_write_all:
    push 1 ; pop r9 ; jmp .Lrw_go
.globl io_read_all
io_read_all:
    xor r9d, r9d
.Lrw_go:
    mov r8, rdx
.Lrw_l:
    test rdx, rdx ; jz .Lrw_ok
    mov eax, r9d ; syscall
    test rax, rax ; jg .Lrw_a ; cmp rax, -4 ; je .Lrw_l
    test rax, rax ; jnz .Lrw_r
    test r9d, r9d ; jz .Lrw_ok ; mov rax, -5 ; ret
.Lrw_a: add rsi, rax ; sub rdx, rax ; jmp .Lrw_l
.Lrw_ok: xor eax, eax ; test r9d, r9d ; jnz .Lrw_r ; mov rax, r8 ; sub rax, rdx
.Lrw_r: ret

.globl io_print
io_print: mov ecx, 1 ; jmp .Lpr_fd
.globl io_print_err
io_print_err: mov ecx, 2
.Lpr_fd: push rcx ; push rdi ; call io_strlen ; mov rdx, rax ; pop rsi ; pop rdi ; jmp io_write_all

/* Shared zero-padded u64->decimal: io_u64_pad(rdi=dst, rsi=val, edx=min_dig) -> rax=end_nul_ptr, r10d=len */
.globl io_u64_pad
io_u64_pad:
    sub rsp, 32 ; mov rax, rsi ; mov r9d, edx ; lea r8, [rsp + 31] ; mov BYTE PTR [r8], 0 ; xor r10d, r10d ; mov ecx, 10
.Lup1: xor edx, edx ; div rcx ; add dl, '0' ; dec r8 ; mov [r8], dl ; inc r10d ; test rax, rax ; jnz .Lup1
.Lup2: cmp r10d, r9d ; jge .Lup3 ; dec r8 ; mov BYTE PTR [r8], '0' ; inc r10d ; jmp .Lup2
.Lup3: mov rsi, r8 ; lea ecx, [r10 + 1] ; rep movsb ; lea rax, [rdi - 1] ; add rsp, 32 ; ret

/* Shared sprintf: io_fmt(rdi=dst, rsi=fmt, rdx=args) -> rax=len (NUL-terminated) */
.globl io_fmt
io_fmt:
    push rbx ; push r12 ; push r13 ; push rdi ; mov rbx, rsi ; mov r12, rdx ; mov r13, rdi
.Lfm_l:
    movzx eax, BYTE PTR [rbx] ; inc rbx ; test al, al ; jz .Lfm_d
    cmp al, '%' ; jne .Lfm_ch ; movzx eax, BYTE PTR [rbx] ; inc rbx
    cmp al, '%' ; je .Lfm_ch ; mov rsi, [r12] ; add r12, 8 ; cmp al, 's' ; je .Lfm_s
    mov edx, 1 ; cmp al, '9' ; ja .Lfm_n ; lea edx, [rax - '0']
.Lfm_n: mov rdi, r13 ; call io_u64_pad ; mov r13, rax ; jmp .Lfm_l
.Lfm_s: mov al, [rsi] ; inc rsi ; test al, al ; jz .Lfm_l ; mov [r13], al ; inc r13 ; jmp .Lfm_s
.Lfm_ch: mov [r13], al ; inc r13 ; jmp .Lfm_l
.Lfm_d: mov BYTE PTR [r13], 0 ; pop rax ; sub r13, rax ; mov rax, r13 ; pop r13 ; pop r12 ; pop rbx ; ret

/* Unified non-negative decimal parser: io_atoi (allow_dot=0) & io_parse_ms (allow_dot=1) */
.globl io_atoi
io_atoi: xor r11d, r11d ; jmp .Lnum_go
.globl io_parse_ms
io_parse_ms: mov r11d, 1
.Lnum_go:
    xor r8d, r8d ; xor r9d, r9d ; xor ecx, ecx ; xor r10d, r10d
.Ln_l:
    movzx eax, BYTE PTR [rdi] ; test al, al ; jz .Ln_f
    inc rdi ; cmp al, '.' ; jne .Ln_d
    dec r11d ; jnz .Ln_e ; mov r11d, 2 ; jmp .Ln_l
.Ln_d:
    sub eax, '0' ; cmp eax, 9 ; ja .Ln_e ; inc r10d
    cmp r11d, 2 ; je .Ln_fr
    imul r8, r8, 10 ; add r8, rax ; cmp r8, 2147483647 ; ja .Ln_e ; jmp .Ln_l
.Ln_fr:
    cmp ecx, 3 ; jae .Ln_l ; imul r9, r9, 10 ; add r9, rax ; inc ecx ; jmp .Ln_l
.Ln_f:
    test r10d, r10d ; jz .Ln_e ; test r11d, r11d ; jz .Ln_ok
.Ln_p: cmp ecx, 3 ; jae .Ln_m ; imul r9, r9, 10 ; inc ecx ; jmp .Ln_p
.Ln_m: imul r8, r8, 1000 ; add r8, r9 ; cmp r8, 2147483647 ; ja .Ln_e
.Ln_ok: mov eax, r8d ; ret
.Ln_e:  mov eax, -1 ; ret

.globl io_clock_us
io_clock_us:
    sub rsp, 24 ; mov eax, NR_clock_gettime ; mov edi, CLOCK_MONOTONIC ; mov rsi, rsp ; syscall
    mov rax, [rsp + 8] ; xor edx, edx ; mov ecx, 1000 ; div rcx
    imul rcx, [rsp], 1000000 ; add rax, rcx ; add rsp, 24 ; ret

.globl io_getenv
io_getenv:
    mov r8, [rip + io_environ] ; test r8, r8 ; jz .Lge_0
.Lge_e: mov rsi, [r8] ; test rsi, rsi ; jz .Lge_0 ; xor ecx, ecx
.Lge_c: mov al, [rdi + rcx] ; test al, al ; jz .Lge_eq ; cmp al, [rsi + rcx] ; jne .Lge_n ; inc rcx ; jmp .Lge_c
.Lge_eq: cmp BYTE PTR [rsi + rcx], '=' ; jne .Lge_n ; lea rax, [rsi + rcx + 1] ; ret
.Lge_n: add r8, 8 ; jmp .Lge_e
.Lge_0: xor eax, eax ; ret

.section .note.GNU-stack,"",@progbits
