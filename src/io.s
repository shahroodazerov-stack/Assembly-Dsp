/*
 * CELLULOID 86 — OS + text helpers (pure x86-64, raw Linux syscalls).
 * Implements the io_* / main-facing contract in include/celluloid.inc.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.section .rodata
.Lnewline:
    .byte 10
.Lspace_chars:
    .byte 0x20

.section .bss
.balign 8
.globl io_environ
io_environ:
    .quad 0

.section .text

/* io_init_environ(rdi=envp) */
.globl io_init_environ
.type io_init_environ, @function
io_init_environ:
    mov QWORD PTR [rip + io_environ], rdi
    ret
.size io_init_environ, .-io_init_environ

/* io_write_all(rdi=fd, rsi=buf, rdx=len) -> rax=0 ok, negative errno */
.globl io_write_all
.type io_write_all, @function
io_write_all:
    test rdx, rdx
    jz .Lwa_ok
.Lwa_loop:
    mov eax, NR_write
    syscall
    test rax, rax
    jg .Lwa_adv
    cmp rax, -4                 /* EINTR */
    je .Lwa_loop
    test rax, rax
    jz .Lwa_eio
    ret                         /* neg errno */
.Lwa_adv:
    add rsi, rax
    sub rdx, rax
    jnz .Lwa_loop
.Lwa_ok:
    xor eax, eax
    ret
.Lwa_eio:
    mov rax, -5                 /* -EIO */
    ret
.size io_write_all, .-io_write_all

/* io_read_all(rdi=fd, rsi=buf, rdx=len) -> rax=bytes read (0..len) or neg errno */
.globl io_read_all
.type io_read_all, @function
io_read_all:
    push rbx
    mov r10, rsi                /* base buffer (syscall preserves r10) */
    mov rbx, rdx                /* requested length */
    xor r8d, r8d                /* total */
    test rdx, rdx
    jz .Lra_done
.Lra_loop:
    mov r9, rbx                 /* remaining */
    sub r9, r8
    jz .Lra_done
    mov eax, NR_read
    lea rsi, [r10 + r8]
    mov rdx, r9
    syscall
    test rax, rax
    jg .Lra_got
    cmp rax, -4                 /* EINTR */
    je .Lra_loop
    test rax, rax
    jz .Lra_done                /* EOF */
    pop rbx
    ret                         /* neg errno */
.Lra_got:
    add r8, rax
    jmp .Lra_loop
.Lra_done:
    mov rax, r8
    pop rbx
    ret
.size io_read_all, .-io_read_all

/* io_open_write(rdi=path) -> rax=fd or neg errno (O_WRONLY|O_CREAT|O_TRUNC, 0644) */
.globl io_open_write
.type io_open_write, @function
io_open_write:
    mov esi, 577                /* O_WRONLY(1)|O_CREAT(64)|O_TRUNC(512) */
    mov edx, 420                /* 0644 */
    mov eax, NR_open
    syscall
    ret
.size io_open_write, .-io_open_write

/* io_close(edi=fd) */
.globl io_close
.type io_close, @function
io_close:
    mov eax, NR_close
    syscall
    ret
.size io_close, .-io_close

/* io_strlen(rdi=s) -> rax */
.globl io_strlen
.type io_strlen, @function
io_strlen:
    xor eax, eax
.Lsl_loop:
    cmp BYTE PTR [rdi + rax], 0
    je .Lsl_done
    inc rax
    jmp .Lsl_loop
.Lsl_done:
    ret
.size io_strlen, .-io_strlen

/* io_print(rdi=s) */
.globl io_print
.type io_print, @function
io_print:
    push rbx
    mov rbx, rdi
    call io_strlen
    mov rdx, rax
    mov rsi, rbx
    mov edi, 1
    call io_write_all
    pop rbx
    ret
.size io_print, .-io_print

/* io_println(rdi=s) */
.globl io_println
.type io_println, @function
io_println:
    push rbx
    mov rbx, rdi
    call io_print
    mov edi, 1
    lea rsi, [rip + .Lnewline]
    mov edx, 1
    call io_write_all
    pop rbx
    ret
.size io_println, .-io_println

/* io_print_err(rdi=s) */
.globl io_print_err
.type io_print_err, @function
io_print_err:
    push rbx
    mov rbx, rdi
    call io_strlen
    mov rdx, rax
    mov rsi, rbx
    mov edi, 2
    call io_write_all
    pop rbx
    ret
.size io_print_err, .-io_print_err

/* io_u32_to_dec(edi=val, rsi=buf) -> eax=len, NUL terminated */
.globl io_u32_to_dec
.type io_u32_to_dec, @function
io_u32_to_dec:
    push rbx
    sub rsp, 40
    mov eax, edi
    lea r8, [rsp + 39]
    mov BYTE PTR [r8], 0
    xor ebx, ebx                /* digit count */
    test eax, eax
    jnz .Lud_loop
    dec r8
    mov BYTE PTR [r8], '0'
    mov ebx, 1
    jmp .Lud_copy
.Lud_loop:
    xor edx, edx
    mov ecx, 10
    div ecx                     /* eax=quot, edx=rem */
    add dl, '0'
    dec r8
    mov BYTE PTR [r8], dl
    inc ebx
    test eax, eax
    jnz .Lud_loop
.Lud_copy:
    xor ecx, ecx
.Lud_copy_loop:
    cmp ecx, ebx
    jae .Lud_copy_done
    mov al, BYTE PTR [r8 + rcx]
    mov BYTE PTR [rsi + rcx], al
    inc ecx
    jmp .Lud_copy_loop
.Lud_copy_done:
    mov BYTE PTR [rsi + rbx], 0
    mov eax, ebx
    add rsp, 40
    pop rbx
    ret
.size io_u32_to_dec, .-io_u32_to_dec

/* io_print_uint(edi=val) */
.globl io_print_uint
.type io_print_uint, @function
io_print_uint:
    sub rsp, 24                 /* aligned before calls */
    mov rsi, rsp
    call io_u32_to_dec
    mov edx, eax
    mov rsi, rsp
    mov edi, 1
    call io_write_all
    add rsp, 24
    ret
.size io_print_uint, .-io_print_uint

/* io_atoi(rdi=s) -> eax signed 32-bit, -1 on error. Rejects trailing garbage. */
.globl io_atoi
.type io_atoi, @function
io_atoi:
    xor r8d, r8d                /* accumulator */
    mov r10, 2147483648         /* magnitude limit (negative min) */
    xor r9d, r9d                /* negative flag */
    xor r11d, r11d              /* digit seen */
.Lai_skip:
    movzx edx, BYTE PTR [rdi]
    cmp dl, ' '
    je .Lai_skip_one
    cmp dl, 9
    je .Lai_skip_one
    jmp .Lai_sign
.Lai_skip_one:
    inc rdi
    jmp .Lai_skip
.Lai_sign:
    cmp dl, '-'
    jne .Lai_plus
    mov r9d, 1
    inc rdi
    jmp .Lai_digits
.Lai_plus:
    cmp dl, '+'
    jne .Lai_digits
    inc rdi
.Lai_digits:
    movzx edx, BYTE PTR [rdi]
    cmp dl, '0'
    jb .Lai_end
    cmp dl, '9'
    ja .Lai_end
    mov r11d, 1
    imul r8, r8, 10
    movzx ecx, dl
    sub ecx, '0'
    add r8, rcx
    cmp r8, r10
    ja .Lai_err
    inc rdi
    jmp .Lai_digits
.Lai_end:
    test r11d, r11d
    jz .Lai_err
    /* allow trailing spaces/tabs only */
.Lai_trail:
    movzx edx, BYTE PTR [rdi]
    test dl, dl
    jz .Lai_apply
    cmp dl, ' '
    je .Lai_trail_one
    cmp dl, 9
    je .Lai_trail_one
    jmp .Lai_err
.Lai_trail_one:
    inc rdi
    jmp .Lai_trail
.Lai_apply:
    test r9d, r9d
    jz .Lai_pos
    cmp r8, r10
    ja .Lai_err
    mov rax, r8
    neg rax
    movsxd rax, eax
    ret
.Lai_pos:
    cmp r8, 2147483647
    ja .Lai_err
    mov eax, r8d
    ret
.Lai_err:
    mov eax, -1
    ret
.size io_atoi, .-io_atoi

/* io_parse_ms(rdi=s) -> eax milliseconds ("6.5" -> 6500), -1 error */
.globl io_parse_ms
.type io_parse_ms, @function
io_parse_ms:
    xor r8d, r8d                /* seconds */
    xor r9d, r9d                /* milliseconds fraction */
    xor r10d, r10d              /* fraction digits taken (max 3) */
    xor r11d, r11d              /* any digit seen */
.Lpm_skip:
    movzx edx, BYTE PTR [rdi]
    cmp dl, ' '
    je .Lpm_skip_one
    cmp dl, 9
    je .Lpm_skip_one
    jmp .Lpm_int
.Lpm_skip_one:
    inc rdi
    jmp .Lpm_skip
.Lpm_int:
    movzx edx, BYTE PTR [rdi]
    cmp dl, '.'
    je .Lpm_dot
    cmp dl, '0'
    jb .Lpm_after
    cmp dl, '9'
    ja .Lpm_after
    mov r11d, 1
    imul r8, r8, 10
    movzx ecx, dl
    sub ecx, '0'
    add r8, rcx
    cmp r8, 2000000             /* avoid overflow; callers cap at 60 s */
    ja .Lpm_err
    inc rdi
    jmp .Lpm_int
.Lpm_dot:
    inc rdi
.Lpm_frac:
    movzx edx, BYTE PTR [rdi]
    cmp dl, '0'
    jb .Lpm_after
    cmp dl, '9'
    ja .Lpm_after
    mov r11d, 1
    cmp r10d, 3
    jae .Lpm_frac_next
    imul r9, r9, 10
    movzx ecx, dl
    sub ecx, '0'
    add r9, rcx
    inc r10d
.Lpm_frac_next:
    inc rdi
    jmp .Lpm_frac
.Lpm_after:
    /* trailing spaces/tabs only */
.Lpm_trail:
    movzx edx, BYTE PTR [rdi]
    test dl, dl
    jz .Lpm_finish
    cmp dl, ' '
    je .Lpm_trail_one
    cmp dl, 9
    je .Lpm_trail_one
    jmp .Lpm_err
.Lpm_trail_one:
    inc rdi
    jmp .Lpm_trail
.Lpm_finish:
    test r11d, r11d
    jz .Lpm_err
.Lpm_pad:
    cmp r10d, 3
    jae .Lpm_total
    imul r9, r9, 10
    inc r10d
    jmp .Lpm_pad
.Lpm_total:
    imul r8, r8, 1000
    add r8, r9
    cmp r8, 2147483647
    ja .Lpm_err
    mov eax, r8d
    ret
.Lpm_err:
    mov eax, -1
    ret
.size io_parse_ms, .-io_parse_ms

/* io_sleep_ms(edi=ms) */
.globl io_sleep_ms
.type io_sleep_ms, @function
io_sleep_ms:
    test edi, edi
    jle .Lsm_ret
    mov r8d, edi
    sub rsp, 24
.Lsm_again:
    mov eax, r8d
    xor edx, edx
    mov ecx, 1000
    div ecx                     /* eax=sec, edx=rem ms */
    mov QWORD PTR [rsp], rax
    mov eax, edx
    imul rax, rax, 1000000
    mov QWORD PTR [rsp + 8], rax
    mov eax, NR_nanosleep
    mov rdi, rsp
    xor esi, esi
    syscall
    cmp rax, -4                 /* EINTR: retry */
    je .Lsm_again
    add rsp, 24
.Lsm_ret:
    ret
.size io_sleep_ms, .-io_sleep_ms

/* io_clock_us() -> rax microseconds (CLOCK_MONOTONIC) */
.globl io_clock_us
.type io_clock_us, @function
io_clock_us:
    sub rsp, 24
    mov eax, NR_clock_gettime
    mov edi, CLOCK_MONOTONIC
    mov rsi, rsp
    syscall
    test rax, rax
    js .Lcu_zero
    mov rax, QWORD PTR [rsp]    /* tv_sec */
    imul rax, rax, 1000000
    mov rcx, QWORD PTR [rsp + 8] /* tv_nsec */
    mov r8, rcx
    mov r9, rax
    mov rax, r8
    xor edx, edx
    mov r10d, 1000
    div r10
    add rax, r9
    add rsp, 24
    ret
.Lcu_zero:
    xor eax, eax
    add rsp, 24
    ret
.size io_clock_us, .-io_clock_us

/* io_getenv(rdi=name) -> rax=value ptr or 0 */
.globl io_getenv
.type io_getenv, @function
io_getenv:
    mov r8, QWORD PTR [rip + io_environ]
    test r8, r8
    jz .Lge_nf
.Lge_entry:
    mov rsi, QWORD PTR [r8]
    test rsi, rsi
    jz .Lge_nf
    xor ecx, ecx
.Lge_cmp:
    mov al, BYTE PTR [rdi + rcx]
    test al, al
    jz .Lge_name_end
    cmp al, BYTE PTR [rsi + rcx]
    jne .Lge_next
    inc rcx
    jmp .Lge_cmp
.Lge_name_end:
    cmp BYTE PTR [rsi + rcx], '='
    jne .Lge_next
    lea rax, [rsi + rcx + 1]
    ret
.Lge_next:
    add r8, 8
    jmp .Lge_entry
.Lge_nf:
    xor eax, eax
    ret
.size io_getenv, .-io_getenv

.section .note.GNU-stack,"",@progbits
