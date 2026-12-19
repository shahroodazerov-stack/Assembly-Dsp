/* CELLULOID 86 v3 - Ultra-Compact Pure-Integer 4,096-Preset Generator (Chunk 0). */
.intel_syntax noprefix
.include "celluloid.inc"

.section .rodata
/* Rows 0..7: feel-shaped params (CUTOFF,RESO,DRIVE,ATTACK,RELEASE,REVERB,DELAY,SHIMMER)
 * Rows 8..18: archetype-pure params (DETUNE,MIX,SUB,NOISE,DECAY,SUSTAIN,LFO_RATE,LFO_DEPTH,CHORUS,FENV_AMT,FENV_DEC)
 * Row 19: PR_ENGINE; Rows 20..22: WAVE1, WAVE2, FTYPE (2 x 4-bit variants/archetype) */
pr_arch_tbl:
  .byte 45, 46, 59, 57, 27, 47, 49, 53, 49, 48, 47, 46, 49, 35, 42, 51
  .byte 8, 11, 8, 10, 10, 16, 15, 10, 18, 10, 13, 24, 22, 15, 18, 20
  .byte 5, 5, 9, 12, 12, 22, 5, 8, 4, 8, 8, 23, 17, 12, 8, 36
  .byte 1, 19, 1, 1, 4, 15, 24, 1, 10, 5, 11, 15, 1, 5, 22, 1
  .byte 28, 31, 42, 38, 16, 24, 36, 31, 23, 25, 29, 31, 14, 16, 43, 31
  .byte 37, 41, 58, 55, 12, 40, 56, 47, 45, 49, 35, 50, 31, 15, 56, 50
  .byte 12, 12, 29, 35, 3, 10, 17, 24, 19, 9, 18, 22, 37, 3, 15, 21
  .byte 10, 18, 46, 36, 1, 13, 28, 29, 24, 23, 32, 33, 17, 3, 36, 35
  .byte 5, 31, 7, 12, 3, 14, 24, 7, 4, 5, 38, 23, 10, 5, 21, 19
  .byte 31, 9, 50, 60, 15, 35, 29, 40, 15, 13, 8, 27, 36, 17, 23, 43
  .byte 15, 4, 12, 13, 41, 14, 10, 13, 5, 5, 9, 14, 14, 31, 19, 33
  .byte 3, 2, 3, 3, 1, 4, 12, 3, 15, 1, 3, 37, 2, 1, 9, 21
  .byte 57, 45, 63, 61, 32, 40, 48, 56, 36, 31, 40, 44, 33, 33, 53, 47
  .byte 23, 49, 24, 23, 43, 55, 58, 21, 55, 52, 46, 41, 36, 45, 60, 14
  .byte 26, 46, 29, 31, 40, 46, 21, 27, 48, 27, 27, 21, 46, 26, 14, 30
  .byte 5, 9, 7, 9, 13, 8, 19, 5, 14, 9, 14, 31, 17, 7, 28, 21
  .byte 15, 32, 28, 29, 3, 27, 49, 23, 27, 41, 37, 35, 21, 9, 42, 29
  .byte 29, 11, 10, 13, 12, 22, 9, 24, 9, 3, 20, 7, 28, 18, 6, 38
  .byte 27, 41, 30, 32, 19, 32, 46, 20, 31, 22, 36, 43, 18, 22, 56, 23
  /* row 19: PR_ENGINE */
  .byte 4, 1, 2, 2, 5, 0, 3, 4, 0, 6, 1, 7, 4, 5, 6, 7
  /* rows 20..22: WAVE1, WAVE2, FTYPE (2 x 4-bit variants/archetype) */
  .byte 17, 82, 0, 96, 0, 34, 102, 17, 0, 102, 85, 101, 52, 33, 86, 82
  .byte 0, 2, 16, 33, 16, 50, 6, 33, 22, 35, 18, 98, 67, 16, 32, 35
  .byte 16, 16, 1, 16, 16, 16, 1, 1, 1, 16, 16, 49, 16, 16, 64, 16
pr_cat_tbl:
  .byte 43, 101, 180, 106, 73, 182, 185, 185
  .byte 216, 86, 119, 217, 166, 198, 119, 149
  .byte 198, 35, 106, 189, 148, 244, 117, 185
  .byte 153, 154, 120, 104, 153, 90, 108, 122
  .byte 171, 156, 169, 106, 170, 108, 92, 172
  .byte 156, 107, 170, 106, 170, 92, 91, 172
  .byte 169, 138, 171, 185, 219, 91, 172, 166
  .byte 29, 150, 200, 90, 92, 58, 175, 220
pr_param_off:
  .byte 12, 13, 15, 16, 19, 24, 25, 27
  .byte 8, 9, 10, 11, 17, 18, 20, 21, 26, 36, 37
pr_macro_pair:
  .byte 140, 12, 15, 26, 21, 13, 24, 16
  .byte 10, 27, 13, 8, 20, 15, 25, 19
pr_cat_quad:
  .byte 0, 16, 34, 35, 33, 1, 3, 18, 50, 19, 32, 17, 49, 51, 48, 2

.section .bss
.balign 16
pr_cache:     .zero 4 * PRESET_SIZE
pr_cache_idx: .zero 4
pr_c2_ok:     .zero 1

.section .text

.weak loader_load_chunk
loader_load_chunk:
    ret

/* .Lnib(rbp=pr_arch_tbl, r14d=arch, eax=row_off 0..2; shifts r13d right 1) -> al */
.Lnib:
    shl eax, 4 ; add eax, r14d ; movzx eax, BYTE PTR [rbp + 20*16 + rax]
    shr r13d, 1 ; jnc .Lnib_lo ; shr eax, 4
.Lnib_lo: and eax, 15 ; ret

/* .Lmac_rd(eax=off|inv_bit, rbx=preset) -> eax */
.Lmac_rd:
    mov edx, eax ; and edx, 0x7F ; movzx edx, BYTE PTR [rbx + rdx]
    test eax, 0x80 ; jz .Lmr_o ; neg edx ; add edx, 255
.Lmr_o: mov eax, edx ; ret

.globl preset_get
preset_get:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    lea rbp, [rip + pr_arch_tbl]
    xor ecx, ecx ; mov edx, PRESET_COUNT - 1 ; mov eax, edi ; call io_clamp
    mov r12d, eax ; shr r12d, 8 ; mov r13d, eax ; shr r13d, 4 ; and r13d, 15 ; mov r14d, eax ; and r14d, 15
    mov r15d, eax ; imul r15d, r15d, 0x85EBCA6B ; xor r15d, 0x9E3779B9
    mov eax, [rip + pr_cache_idx] ; inc eax ; and eax, 3 ; mov [rip + pr_cache_idx], eax
    imul eax, eax, PRESET_SIZE ; lea rbx, [rip + pr_cache] ; add rbx, rax
    mov [rbx + PR_CAT], r12b ; mov [rbx + PR_SCENE], r13b ; mov [rbx + PR_TEXTURE], r14b
    movzx eax, BYTE PTR [rbp + (pr_cat_quad - pr_arch_tbl) + r12]
    mov ecx, eax ; and ecx, 0xF0 ; and eax, 15 ; shl eax, 4
    lea edx, [r14 + r13] ; and edx, 15 ; or ecx, edx
    lea edx, [r14 + r13*2] ; and edx, 15 ; or eax, edx
    shl eax, 6 ; or eax, ecx ; mov [rbx + PR_NAME_ID], ax
    lea rsi, [rbp + (pr_param_off - pr_arch_tbl)] ; xor r9d, r9d
.Lpg_p:
    imul r15d, r15d, 1664525 ; add r15d, 1013904223
    mov eax, r15d ; sar eax, 24 ; imul eax, eax, 14 ; sar eax, 7
    mov ecx, r9d ; shl ecx, 4 ; add rcx, rbp
    movzx edx, BYTE PTR [rcx + r14] ; lea eax, [rax + rdx*4]
    cmp r9d, 8 ; jae .Lpg_nc
    mov ecx, r12d ; shr ecx, 1 ; lea edx, [r9*8 + rcx]
    movzx edx, BYTE PTR [rbp + (pr_cat_tbl - pr_arch_tbl) + rdx]
    test r12b, 1 ; jz .Lpg_cn ; shr edx, 4
.Lpg_cn: and edx, 15 ; sub edx, 8 ; imul edx, edx, 6 ; add eax, edx
.Lpg_nc:
    xor ecx, ecx ; mov edx, 255 ; call io_clamp
    movzx ecx, BYTE PTR [rsi + r9] ; mov [rbx + rcx], al
    inc r9d ; cmp r9d, 19 ; jb .Lpg_p
    mov al, [rbp + 19*16 + r14] ; mov [rbx + PR_ENGINE], al
    xor eax, eax ; call .Lnib ; mov [rbx + PR_WAVE1], al
    mov eax, 1 ; call .Lnib ; mov [rbx + PR_WAVE2], al
    mov eax, 2 ; call .Lnib ; mov [rbx + PR_FTYPE], al
    mov [rbx + PR_LFO_SHAPE], r13b
    /* Core acoustic guards: reso<=159, percussive attack<=35, pad release>=100, sub/bass cutoff<=195 */
    cmp BYTE PTR [rbx + PR_RESO], 159 ; jbe .Lg1 ; mov BYTE PTR [rbx + PR_RESO], 159
.Lg1: mov eax, 0x908D ; bt eax, r14d ; jnc .Lg2 ; cmp BYTE PTR [rbx + PR_ATTACK], 35 ; jbe .Lg2 ; mov BYTE PTR [rbx + PR_ATTACK], 35
.Lg2: mov eax, 0x4442 ; bt eax, r14d ; jnc .Lg3 ; cmp BYTE PTR [rbx + PR_RELEASE], 100 ; jae .Lg3 ; mov BYTE PTR [rbx + PR_RELEASE], 100
.Lg3: mov eax, 0x2010 ; bt eax, r14d ; jnc .Lg4 ; cmp BYTE PTR [rbx + PR_CUTOFF], 195 ; jbe .Lg4 ; mov BYTE PTR [rbx + PR_CUTOFF], 195
.Lg4:
    lea rsi, [rbp + (pr_macro_pair - pr_arch_tbl)] ; xor r9d, r9d
.Lpg_m:
    movzx eax, BYTE PTR [rsi + r9] ; call .Lmac_rd ; lea r10d, [rax + rax*2]
    movzx eax, BYTE PTR [rsi + r9 + 8] ; call .Lmac_rd ; add eax, r10d ; shr eax, 2
    mov ecx, 18 ; mov edx, 246 ; call io_clamp ; mov [rbx + PR_M_WARMTH + r9], al
    inc r9d ; cmp r9d, 8 ; jb .Lpg_m
    mov rax, rbx ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

.Lget_str:
    mov esi, edi
    cmp BYTE PTR [rip + pr_c2_ok], 0 ; jnz .Lgs_ok
    push rsi ; mov edi, 2 ; call loader_load_chunk ; mov BYTE PTR [rip + pr_c2_ok], 1 ; pop rsi
.Lgs_ok:
    lea rdi, [rip + preset_text_base] ; jmp io_str_idx

.Lcopy_idx:
    push rsi ; call .Lget_str ; pop rdi ; mov rsi, rax ; mov rdx, rdi
.Lcn_lp: lodsb ; stosb ; test al, al ; jnz .Lcn_lp ; lea rax, [rdi - 1] ; sub rax, rdx ; ret

.globl preset_category_name
preset_category_name: and edi, 15 ; jmp .Lget_str
.globl preset_category_sub
preset_category_sub:  and edi, 15 ; add edi, 16 ; jmp .Lget_str
.globl preset_build_scene
preset_build_scene:
    movzx eax, BYTE PTR [rdi + PR_CAT] ; and eax, 15 ; shl eax, 4
    movzx ecx, BYTE PTR [rdi + PR_SCENE] ; and ecx, 15 ; lea edi, [rax + rcx + 160] ; jmp .Lcopy_idx
.globl preset_build_texture
preset_build_texture:
    movzx eax, BYTE PTR [rdi + PR_TEXTURE] ; and eax, 15 ; shl eax, 4
    movzx ecx, BYTE PTR [rdi + PR_CAT] ; and ecx, 15 ; lea edi, [rax + rcx + 416] ; jmp .Lcopy_idx
.globl preset_build_name
preset_build_name:
    push rbx ; push r12 ; push r13 ; movzx ebx, WORD PTR [rdi + PR_NAME_ID] ; mov r12, rsi
    mov edi, ebx ; and edi, 63 ; add edi, 32
    call .Lcopy_idx ; lea r13, [rax + 1] ; mov BYTE PTR [r12 + rax], ' '
    mov edi, ebx ; shr edi, 6 ; and edi, 63 ; add edi, 96
    lea rsi, [r12 + r13] ; call .Lcopy_idx ; add rax, r13 ; pop r13 ; pop r12 ; pop rbx ; ret
.globl preset_build_desc
preset_build_desc:
    push rbx ; push r12 ; push r13 ; mov rbx, rdi ; mov r12, rsi
    call preset_build_scene ; mov r13, rax ; lea rdx, [r12 + r13]
    mov DWORD PTR [rdx], 0x9480E220 ; mov BYTE PTR [rdx + 4], 0x20 ; add r13, 5
    mov rdi, rbx ; lea rsi, [r12 + r13] ; call preset_build_texture ; add r13, rax
    mov WORD PTR [r12 + r13], 0x002E ; lea rax, [r13 + 1] ; pop r13 ; pop r12 ; pop rbx ; ret

.section .note.GNU-stack,"",@progbits
