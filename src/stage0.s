/*
 * CELLULOID 86 v3 — Ultra-Compact Pure x86-64 Assembly Stage-0 NRV-S5 Self-Unpacker.
 * Strictly W^X clean:
 *   mmap(0x480000, 4096, RW, FIXED|PRIV|ANON) -> NRV-S5 unpack -> store payload_vaddr
 *   -> mprotect(0x480000, 4096, RX) -> jmp 0x480000 (loader.s _start)
 * Preserves exact kernel rsp (argc/argv/envp). Zero libc, zero scratch mmap.
 */
.intel_syntax noprefix

.equ NR_mmap,        9
.equ NR_mprotect,    10
.equ PROT_READ,      1
.equ PROT_WRITE,     2
.equ PROT_EXEC,      4
.equ MAP_PRIVATE,    2
.equ MAP_FIXED,      0x10
.equ MAP_ANONYMOUS,  0x20

.equ STAGE1_ADDR,    0x480000
.equ STAGE1_MAPSZ,   4096

.section .text
.globl _start
_start:
    mov edi, STAGE1_ADDR ; mov esi, STAGE1_MAPSZ
    push PROT_READ | PROT_WRITE ; pop rdx
    push MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED ; pop r10
    or r8, -1 ; xor r9d, r9d ; push NR_mmap ; pop rax ; syscall
    push rdi ; push rsi

    mov esi, OFFSET stage0_data ; xor eax, eax ; lodsw ; push rax ; lea r11, [rdi + rax]
    mov edx, OFFSET .Lgb ; mov bl, 0x80 ; push 1 ; pop rbp

.Llp:
    cmp rdi, r11 ; jae .Ldone
    call rdx ; jnc .Lmat
    movsb ; jmp .Llp

.Lmat:
    call .Lss11 ; sub eax, 2 ; jz .Llen
    dec eax ; push 5 ; pop rcx
.Ld_l:
    call rdx ; adc eax, eax ; loop .Ld_l
    inc eax ; xchg ebp, eax

.Llen:
    push 2 ; pop rcx
    call rdx ; jnc .Lcp
    inc ecx
    call rdx ; jnc .Lcp
    call .Lss11 ; lea ecx, [rax + 2]

.Lcp:
    push rsi ; mov esi, edi ; sub esi, ebp ; rep movsb ; pop rsi ; jmp .Llp

.Ldone:
    mov [rdi], esi
    pop rcx ; pop rsi ; pop rdi ; push rdi
    mov al, 0xE8
.Le8:
    repne scasb ; jne .Le8d
    cmp WORD PTR [rdi + 2], 0x48 ; jne .Le8
    sub [rdi], edi ; jmp .Le8
.Le8d:
    pop rdi
    push PROT_READ | PROT_EXEC ; pop rdx ; push NR_mprotect ; pop rax ; syscall
    jmp rdi

.Lss11:
    push 1 ; pop rax
.Ls_l:
    call rdx ; adc eax, eax
    call rdx ; jnc .Ls_l
    ret

.Lgb:
    add bl, bl ; jnz .Lg_ok
    xchg eax, ebx ; lodsb ; xchg eax, ebx ; adc bl, bl
.Lg_ok:
    ret

stage0_data:

.section .note.GNU-stack,"",@progbits
