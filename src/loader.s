/*
 * CELLULOID 86 v3 — Ultra-Compact Pure x86-64 Assembly 1-Stage Split Lazy Self-Unpacker (StateMap-PAQ v3-Lean).
 * Strictly W^X clean: PT_LOAD R E + PT_GNU_STACK RW; mmap(RW) -> decode -> inverse x86 BCJ -> mprotect(RX/R).
 * Zero libc, zero static .bss, raw Linux syscalls, scalar IEEE-754 SSE + x87 exact tables.
 *
 * Linked flat at 0x4000B0 directly inside ELF64 PT_LOAD R E:
 *   0x4000B0: loader_load_chunk(edi=0|1|2)  (called by C0/C1 for lazy unpack)
 *   _start:   ELF e_entry (unpacks Chunk 0 preserving kernel rsp -> jmp 0x500000)
 *   loader_hdr: 10 x u16 (20 B) metadata patched by tools/pack.py immediately before payload_data
 */
.intel_syntax noprefix

.equ NR_mmap,        9
.equ NR_mprotect,    10
.equ NR_munmap,      11
.equ PROT_READ,      1
.equ PROT_WRITE,     2
.equ PROT_EXEC,      4
.equ MAP_PRIVATE,    2
.equ MAP_FIXED,      0x10
.equ MAP_ANONYMOUS,  0x20

/* Fixed work arena layout (base in r15, zero-initialized by anonymous mmap) */
.equ W_SMAP,         0x000000   /* {float p,n}[64][256]   131,072 B  */
.equ W_ST_TAB,       0x020000   /* float[4096]             16,384 B  */
.equ W_SQ_TAB,       0x024000   /* float[4096]             16,384 B  */
.equ W_ICTAB,        0x028000   /* u8[1<<18]              262,144 B  */
.equ W_MS_ALL,       0x080000   /* W[3][16][256][64]    3,145,728 B  */
.equ W_BH,           0x680000   /* Bh[1<<21]           16,777,216 B  */
.equ W_TMP,          0x1680000  /* C0 + C1 warm tmp       262,144 B  */
.equ W_TOTAL,        0x16C0000  /* Total arena         23,855,104 B  */
.equ GM_G,           0x300000   /* offset of G[3][16][256][64] from W */

/* X86St byte offsets (28 B, stored at [rbp + S_XS]; b[0] immediately follows at +28!) */
.equ XS_STATE,       0
.equ XS_REM,         1
.equ XS_IMM,         2
.equ XS_REX,         3
.equ XS_VEX,         4
.equ XS_VMAP,        5
.equ XS_OP,          6
.equ XS_OP2,         7
.equ XS_MODRM,       8
.equ XS_P66,         9
.equ XS_POP0,        10
.equ XS_POP1,        11
.equ XS_POP2,        12
.equ XS_PST,         13
.equ XS_MODRM_M,     14
.equ XS_PREVST,      16

/* Single merged stack frame: [rsp+0..255]=x[64], rbp=rsp+384.
 * ALL scalars, XS, B, CM[6], MV[12], SE[6], BUF, ICH[8], and CTX base fit in [-128..+127] disp8! */
.equ S_XS,           -128       /* X86St   (28 B: -128..-101) */
.equ S_B,            -100       /* u8[9]+3 (12 B: -100..-89, == S_XS+28!) */
.equ S_CM,           -88        /* u32[6]  (24 B: -88..-65)   */
.equ S_MV,           -60        /* f32[12] (-64=1.0f, -60..-13=mv[0..11]) */
.equ S_WARM,         -12        /* u32 */
.equ S_BUF,          -8         /* u8*     (8 B:  -8..-1)     */
.equ S_I,            0          /* u32 */
.equ S_N,            4          /* u32 */
.equ S_WCUR,         8          /* u32 */
.equ S_WPREV,        12         /* u32 */
.equ S_STRIDX,       16         /* u32 */
.equ S_COL,          20         /* u32 */
.equ S_C0,           24         /* u32 */
.equ S_RC_LO,        28         /* u32 */
.equ S_RC_HI,        32         /* u32 */
.equ S_RC_CODE,      36         /* u32 */
.equ S_SEG,          40         /* u8  */
.equ S_MODE,         41         /* u8  */
.equ S_USENC,        42         /* u8  */
.equ S_SG,           43         /* u8  (holds sec after .Lgd_m2) */
.equ S_CB,           44         /* u8  */
.equ S_BIT,          45         /* i8  */
.equ S_CUR,          46         /* u8  */
.equ S_ID,           47         /* u8  */
.equ S_NS,           48         /* u8  */
.equ S_PROT,         49         /* u8  */
.equ S_SE,           52         /* u32[6]  (24 B: 52..75, disp8!) */
.equ S_ICH,          76         /* u32[8]  (32 B: 76..107, disp8!) */
.equ S_CTX,          108        /* u32[64] (256 B: 108..363, disp8 base!) */
.equ S_STP,          364        /* u8*[64] (512 B: 364..875) */
.equ S_FRAME_SZ,     1272       /* 6 pushes + ret = 56; 56+1272=1328 (16B aligned) */

/* Known constant disp8 offsets relative to rbx = OFFSET .Ltbl_mid (checked at EOF!) */
.equ F_0_5,          -117
.equ F_1_0,          -113
.equ F_1_6,          -109
.equ F_0_11,         -105
.equ F_3_0,          -101
.equ F_256,          -97
.equ F_4096,         -93
.equ F_0_007,        -89
.equ T_NC,           -85
.equ T_BMASK,        -82
.equ T_PACK3,        -72
.equ H_HDR,          81
.equ H_C1T,          87
.equ H_C2N,          93
.equ H_Z,            95
.equ H_PAY,          101

.section .text

/* ================================================================== */
/* 0x480000: _start (Stage-1 entry from Stage-0) + loader_load_chunk  */
/* ================================================================== */
.globl _start
_start:
    xor edi, edi ; call loader_load_chunk
    xor edx, edx ; push 0x500000 ; ret

.globl loader_load_chunk
loader_load_chunk:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15
    sub rsp, S_FRAME_SZ ; lea rbp, [rsp + 384]
    mov [rbp + S_ID], dil ; mov ebx, OFFSET .Ltbl_mid
    lea r12d, [rdi + 5] ; shl r12d, 20            /* vaddr = 0x500000 + (id<<20) */
    mov al, PROT_READ | PROT_EXEC
    cmp dil, 2 ; jne .Llc_p0 ; mov al, PROT_READ
.Llc_p0:
    mov [rbp + S_PROT], al
    test dil, dil ; jz .Llc_go
    push 1 ; pop rsi ; call .Lsys_mp ; test rax, rax ; jz .Llc_ret

.Llc_go:
    /* Allocate zeroed work arena (r15) and map fixed 768 KB RW target chunk (r12; untouched pages cost 0 RSS) */
    xor edi, edi ; mov esi, W_TOTAL ; push MAP_PRIVATE | MAP_ANONYMOUS ; pop r10 ; call .Lsys_mmap
    mov r15, rax
    mov rdi, r12 ; mov esi, 0xC0000 ; push MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED ; pop r10 ; call .Lsys_mmap

    /* Init x87 bit-exact stretch[4096] & squash[4096] tables */
    lea rdi, [r15 + W_ST_TAB] ; xor ecx, ecx
.Lit_lp:
    lea eax, [rcx + rcx + 1] ; mov [rsp], eax
    xor edx, edx ; mov dh, 32 ; sub edx, eax ; mov [rsp + 4], edx
    fldln2 ; fild DWORD PTR [rsp] ; fidiv DWORD PTR [rsp + 4] ; fyl2x ; fstp DWORD PTR [rdi + rcx*4]

    xor eax, eax ; mov ah, 8 ; sub eax, ecx ; mov [rsp], eax
    fild DWORD PTR [rsp] ; fdiv DWORD PTR [rbx + F_256] ; fldl2e ; fmulp
    fld st(0) ; frndint ; fsub st(1), st(0) ; fxch ; f2xm1 ; fld1 ; faddp ; fscale ; fstp st(1)
    fld1 ; faddp ; fld1 ; fdivrp ; fstp DWORD PTR [rdi + rcx*4 + 0x4000]
    inc ecx ; cmp ch, 16 ; jb .Lit_lp

    /* Init interleaved smap[64][256] = {0.5f, 1.0f} at [r15 + W_SMAP(=0)] */
    mov rdi, r15 ; mov rax, [rbx + F_0_5] ; xor ecx, ecx ; mov ch, 64 ; rep stosq

    /* Locate compressed payload stream in r13 (written by Stage-0 at [rbx+H_PAY]) */
    mov r13d, [rbx + H_PAY] ; movzx ecx, BYTE PTR [rbp + S_ID] ; jecxz .Llc_s0
.Llc_po:
    movzx eax, WORD PTR [rbx + rcx*2 + H_Z - 2] ; add r13, rax ; loop .Llc_po
.Llc_s0:
    /* Prefix sums se[0..5] for C0(t,r,s) + C1(t,r,s) */
    mov eax, [rbx + H_Z + 2] ; xor ax, ax ; xor ecx, ecx     /* c0_t bits 16..31 (word after z1) */
.Llc_se:
    movzx edx, WORD PTR [rbx + rcx*2 + H_HDR]
    add eax, edx ; mov [rbp + rcx*4 + S_SE], eax ; inc ecx ; cmp cl, 6 ; jb .Llc_se

    /* Configure chunk decode params: buf, n, warm, ns (cl=ns, eax=n) */
    mov [rbp + S_BUF], r12 ; and DWORD PTR [rbp + S_WARM], 0
    mov al, [rbp + S_ID] ; test al, al ; jnz .Llc_n0
    mov eax, [rbp + S_SE + 8] ; mov cl, 3 ; jmp .Llc_dec
.Llc_n0:
    cmp al, 2 ; jne .Llc_m1
    movzx eax, WORD PTR [rbx + H_C2N] ; mov [rbp + S_SE], eax ; mov cl, 1 ; jmp .Llc_dec
.Llc_m1:
    lea rdi, [r15 + W_TMP] ; mov [rbp + S_BUF], rdi ; push rdi
    mov edx, 0x500000 ; mov esi, edx ; mov ecx, [rbp + S_SE + 8] ; mov [rbp + S_WARM], ecx ; rep movsb
    pop rdi ; mov esi, [rbp + S_SE] ; xor ecx, ecx ; call cm_asm_x86_bcj
    mov eax, [rbp + S_SE + 20] ; mov cl, 6

.Llc_dec:
    mov [rbp + S_N], eax ; mov [rbp + S_NS], cl
    /* Init range coder + decoder state (r13 = rc_p) */
    xor eax, eax ; mov [rbp + S_RC_LO], eax ; mov [rbp + S_I], eax ; mov [rbp + S_SEG], al
    dec eax ; mov [rbp + S_RC_HI], eax
    mov eax, [r13] ; bswap eax ; add r13, 4 ; mov [rbp + S_RC_CODE], eax
    call .Lgd_rst

    /* ==================== BYTE LOOP ==================== */
.Lgd_byte:
    mov eax, [rbp + S_I] ; cmp eax, [rbp + S_N] ; jge .Lgd_done
.Lgd_seg:
    movzx ecx, BYTE PTR [rbp + S_SEG] ; cmp cl, [rbp + S_NS] ; jae .Lgd_sgok
    cmp eax, [rbp + rcx*4 + S_SE] ; jl .Lgd_sgok
    inc BYTE PTR [rbp + S_SEG] ; call .Lgd_rst ; mov eax, [rbp + S_I] ; jmp .Lgd_seg
.Lgd_sgok:
    push 2 ; pop rax ; cmp BYTE PTR [rbp + S_ID], al ; je .Lgd_mset
    mov eax, ecx ; cmp al, 3 ; jb .Lgd_mset ; sub al, 3
.Lgd_mset:
    mov [rbp + S_MODE], al ; mov r14d, eax
    mov cl, [rbx + rax + T_NC] ; mov [rbp + S_USENC], cl

    /* b[0..8] */
    mov esi, [rbp + S_I] ; mov rdi, [rbp + S_BUF] ; xor ecx, ecx
.Lgd_b:
    xor eax, eax ; test esi, esi ; jz .Lgd_b0 ; dec esi ; mov al, [rdi + rsi]
.Lgd_b0: mov [rbp + S_B + rcx], al ; inc ecx ; cmp cl, 9 ; jb .Lgd_b

    /* 20 B_MASKS -> ctx[0..19], leaving rdi = &ctx[20] (r14d = mode) */
    lea rdi, [rbp + S_CTX] ; xor esi, esi ; xor r8d, r8d
.Lgd_gm:
    imul eax, r14d, 17 ; imul edx, esi, 127 ; lea eax, [rax + rdx + 1]
    cmp sil, 10 ; jb .Lgd_gmo
    movzx r8d, BYTE PTR [rbx + rsi + T_BMASK - 10]
.Lgd_gmo:
    xor ecx, ecx
.Lgd_gmj:
    bt r8d, ecx ; jnc .Lgd_gmn ; xor edx, edx
    cmp r14b, 2 ; jne .Lgd_gmv ; cmp ecx, [rbp + S_COL] ; jge .Lgd_gmh
.Lgd_gmv: movzx edx, BYTE PTR [rbp + S_B + rcx]
.Lgd_gmh: imul eax, eax, 127 ; lea eax, [rax + rdx + 1] ; call .Lh32
.Lgd_gmn: inc ecx ; cmp cl, 9 ; jb .Lgd_gmj
    stosd ; stc ; adc r8d, r8d ; inc esi ; cmp sil, 20 ; jb .Lgd_gm

    cmp r14b, 2 ; je .Lgd_m2 ; test r14b, r14b ; jz .Lgd_m0
    /* ---------- MODE 1 (i&1 parity xk -> ctx[20..24]) ---------- */
    mov esi, [rbp + S_I] ; and esi, 1 ; call .Lgd_xk ; jmp .Lgd_ic

    /* ---------- MODE 0 (sr+rv xk + 24 X86_PACK3 -> ctx[20..53]) ---------- */
.Lgd_m0:
    movzx esi, WORD PTR [rbp + S_XS] ; call .Lgd_xk
    movzx eax, WORD PTR [rbp + S_XS + XS_REX] ; shl eax, 8 ; mov al, [rbp + S_XS]
    xchg eax, esi ; call .Lgd_xk
    movzx eax, BYTE PTR [rbp + S_XS] ; mov al, [rbp + S_XS + XS_PREVST + rax] ; mov [rbp + S_XS + XS_PST], al
    mov al, [rbp + S_XS + XS_MODRM] ; and al, 0xC7 ; mov [rbp + S_XS + XS_MODRM_M], al
    lea esi, [rbx + T_PACK3] ; push 24 ; pop rcx
.Lgd_m0p:
    movzx edx, BYTE PTR [rbp + S_XS] ; push 3 ; pop r8 ; xor eax, eax
.Lgd_m0b: lodsb ; shl edx, 8 ; mov dl, [rbp + S_XS + rax] ; dec r8d ; jnz .Lgd_m0b
    xchg eax, edx ; call .Lh32 ; stosd ; loop .Lgd_m0p
    jmp .Lgd_ic

    /* ---------- MODE 2 (pure 6-key xk -> ctx[20..49]) ---------- */
.Lgd_m2:
    mov eax, [rbp + S_STRIDX] ; shr eax, 4 ; push rax
    xor edx, edx
    cmp al, 1  ; sbb dl, -1
    cmp al, 2  ; sbb dl, -1
    cmp al, 10 ; sbb dl, -1
    cmp al, 26 ; sbb dl, -1
    mov [rbp + S_SG], dl
    mov eax, [rbp + S_COL] ; cmp eax, 4 ; jb .Lgd_cb
    shr eax, 2 ; add al, 4 ; cmp al, 8 ; jbe .Lgd_cb ; mov al, 8
.Lgd_cb: mov [rbp + S_CB], al
    mov esi, edx ; call .Lgd_xk
    mov esi, [rsp] ; call .Lgd_xk
    movzx esi, BYTE PTR [rbp + S_SG] ; shl esi, 8 ; or esi, [rbp + S_COL] ; call .Lgd_xk
    pop rax ; shl eax, 8 ; mov al, [rbp + S_CB] ; xchg eax, esi ; call .Lgd_xk
    mov esi, [rbp + S_WCUR]  ; call .Lgd_xk
    mov esi, [rbp + S_WPREV] ; call .Lgd_xk

    /* ---------- 8 Indirect Byte Contexts -> ctx[base_nc..base_nc+7] ---------- */
.Lgd_ic:
    movzx r8d, BYTE PTR [rbp + S_USENC] ; push 8 ; pop rcx
.Lgd_icl:
    dec r8d ; mov eax, [rbp + r8*4 + S_CTX] ; and eax, 0x3FFFF ; mov [rbp + rcx*4 + S_ICH - 4], eax
    movzx eax, BYTE PTR [r15 + rax + W_ICTAB]
    cmp cl, 4 ; ja .Lic_h ; mov ah, [rbp + S_B]
.Lic_h:
    imul edx, ecx, 97 ; xor eax, edx ; call .Lh32 ; stosd ; loop .Lgd_icl
    add BYTE PTR [rbp + S_USENC], 8

    /* ==================== BIT LOOP ==================== */
.Lgd_bl:
    xor eax, eax ; mov [rbp + S_CUR], al ; inc eax ; mov [rbp + S_C0], eax
    mov al, 7 ; cmp BYTE PTR [rbp + S_MODE], 2 ; jne .Lgd_bs ; dec eax
.Lgd_bs: mov [rbp + S_BIT], al

.Lgd_bit:
    mov rdi, rsp ; xor eax, eax ; push 64 ; pop rcx ; rep stosd

    /* StateMap features x[0..use_nc-1] (inlined bh_get, bh_bits=21; edi = m) */
    xor edi, edi
.Lgd_bh:
    mov eax, [rbp + rdi*4 + S_CTX] ; imul eax, eax, 31 ; add eax, [rbp + S_C0]
    imul edx, edi, 97 ; add eax, edx
    call .Lh32 ; mov ecx, eax ; shr ecx, 24 ; jnz .Lbg_t ; inc ecx
.Lbg_t:
    mov edx, eax ; and edx, 0x1FFFFF ; lea rsi, [r15 + rdx*8 + W_BH]
    shr eax, 20 ; and eax, 3 ; push 3 ; pop rdx
.Lbg_1:
    cmp [rsi + rdx], cl ; je .Lbg_ret
    cmp BYTE PTR [rsi + rdx], 0 ; jne .Lbg_n ; mov eax, edx
.Lbg_n: dec edx ; jns .Lbg_1
    xchg eax, edx ; mov [rsi + rdx], cl ; mov BYTE PTR [rsi + rdx + 4], 0
.Lbg_ret:
    lea rax, [rsi + rdx + 4] ; mov [rbp + rdi*8 + S_STP], rax
    mov edx, edi ; shl edx, 8 ; mov dl, [rax]
    movss xmm0, [r15 + rdx*8] ; call .Lstretch ; movss [rsp + rdi*4], xmm0
    inc edi ; cmp dil, [rbp + S_USENC] ; jb .Lgd_bh
    movss xmm0, [rbx + F_1_0] ; movss [rsp + 63*4], xmm0 ; movss [rbp + S_MV - 4], xmm0

    /* 6 x 256-row mixer contexts cm[0..5] (meta mixers k=6..11 reuse cm[k-6]) */
    mov al, [rbp + S_MODE] ; movzx esi, BYTE PTR [rbp + S_BIT] ; movzx edi, BYTE PTR [rbp + S_B]
    mov ecx, edi ; shr ecx, 5 ; mov edx, edi ; shr edx, 3
    test al, al ; jnz .Lcm_n0
    movzx ecx, BYTE PTR [rbp + S_XS] ; and cl, 7 ; mov edx, ecx ; shl edx, 2
    movzx eax, BYTE PTR [rbp + S_XS + XS_REM] ; and al, 3 ; or edx, eax ; jmp .Lcm_d
.Lcm_n0:
    cmp al, 2 ; jne .Lcm_d
    movzx ecx, BYTE PTR [rbp + S_CB] ; and cl, 7
    movzx edx, BYTE PTR [rbp + S_SG] ; shl edx, 3 ; mov eax, edi ; shr eax, 4 ; and al, 7 ; or edx, eax
.Lcm_d:
    mov eax, edi ; shr eax, 6 ; shl ecx, 2 ; or ecx, eax ; shl ecx, 3 ; or ecx, esi
    mov [rbp + S_CM], ecx ; mov [rbp + S_CM + 8], edx
    movzx eax, BYTE PTR [rbp + S_C0] ; mov [rbp + S_CM + 4], eax
    movzx edx, BYTE PTR [rbp + S_B + 1] ; mov eax, edx ; and al, 0xF8 ; or eax, esi ; mov [rbp + S_CM + 12], eax
    mov eax, edi ; and al, 31 ; shl eax, 3 ; or eax, esi ; mov [rbp + S_CM + 16], eax
    and edi, 0xE0 ; shr edx, 3 ; and dl, 0x1C ; or edi, edx
    movzx eax, BYTE PTR [rbp + S_B + 2] ; shr eax, 6 ; or eax, edi ; mov [rbp + S_CM + 20], eax

    /* Unified 6-base + 6-cascaded residual meta-mixer dot products (k = 0..11) */
    xorps xmm5, xmm5 ; xor ecx, ecx ; mov r8, rsp ; push 64 ; pop r9
.Lgd_dot:
    cmp cl, 6 ; jne .Lgd_d0
    mulss xmm5, [rbx + F_1_6] ; lea r8, [rbp + S_MV - 4] ; push 7 ; pop r9
.Lgd_d0:
    call .Lmix_ptr ; xorps xmm0, xmm0 ; xor eax, eax
.Lgd_d64:
    movss xmm1, [rsi + rax*4] ; mulss xmm1, [r8 + rax*4] ; addss xmm0, xmm1
    inc eax ; cmp al, r9b ; jb .Lgd_d64
    addss xmm5, xmm0
    cmp cl, 6 ; jb .Lgd_dn
    movaps xmm0, xmm5
.Lgd_dn:
    movss [rbp + S_MV + rcx*4], xmm0 ; inc ecx ; cmp cl, 12 ; jb .Lgd_dot

    movaps xmm0, xmm5 ; call .Lsquash
    mulss xmm0, [rbx + F_4096] ; addss xmm0, [rbx + F_0_5] ; cvttss2si eax, xmm0

    mov ecx, [rbp + S_I] ; cmp ecx, [rbp + S_WARM] ; jge .Lgd_rc
    mov rdx, [rbp + S_BUF] ; movzx eax, BYTE PTR [rdx + rcx] ; mov cl, [rbp + S_BIT] ; shr eax, cl ; and al, 1 ; jmp .Lgd_upd

    /* Inlined range decoder (r13 = rc_p) */
.Lgd_rc:
    test eax, eax ; jnz .Lrc_c1 ; inc eax
.Lrc_c1: mov ecx, 4095 ; cmp eax, ecx ; cmova eax, ecx
    mov edi, [rbp + S_RC_LO] ; mov esi, [rbp + S_RC_HI] ; mov ecx, esi ; sub ecx, edi
    imul rcx, rax ; shr rcx, 12 ; add ecx, edi
    mov edx, [rbp + S_RC_CODE] ; xor eax, eax ; cmp edx, ecx ; ja .Lrc_0
    inc eax ; mov esi, ecx ; jmp .Lrc_lp
.Lrc_0: lea edi, [rcx + 1]
.Lrc_lp:
    mov ecx, edi ; xor ecx, esi ; shr ecx, 24 ; jnz .Lrc_dn
    shl edx, 8 ; mov dl, [r13] ; inc r13
    shl edi, 8 ; shl esi, 8 ; mov sil, 0xFF ; jmp .Lrc_lp
.Lrc_dn:
    mov [rbp + S_RC_LO], edi ; mov [rbp + S_RC_HI], esi ; mov [rbp + S_RC_CODE], edx
    shl BYTE PTR [rbp + S_CUR], 1 ; or [rbp + S_CUR], al

    /* Unified 12-mixer Scalar IEEE-754 float32 Adagrad update (r14d = y, xmm5 = yf) */
.Lgd_upd:
    mov r14d, eax ; cvtsi2ss xmm5, r14d ; push 11 ; pop rcx
    lea r8, [rbp + S_MV - 4] ; push 6 ; pop r9 ; movss xmm3, [rbx + F_0_007]
.Lgd_au:
    cmp cl, 5 ; jne .Lgd_a0
    mov r8, rsp ; push 63 ; pop r9 ; movss xmm3, [rbx + F_0_11]
.Lgd_a0:
    movss xmm0, [rbp + S_MV + rcx*4] ; call .Lsquash ; movaps xmm4, xmm5 ; subss xmm4, xmm0
    call .Lmix_ptr ; lea rdx, [rsi + GM_G] ; mov eax, r9d
.Lgd_a64:
    movss xmm0, [r8 + rax*4] ; mulss xmm0, xmm4
    movaps xmm1, xmm0 ; mulss xmm1, xmm1 ; addss xmm1, [rdx + rax*4] ; movss [rdx + rax*4], xmm1
    addss xmm1, [rbx + F_3_0] ; sqrtss xmm1, xmm1 ; divss xmm0, xmm1
    mulss xmm0, xmm3 ; addss xmm0, [rsi + rax*4] ; movss [rsi + rax*4], xmm0
    dec eax ; jns .Lgd_a64
    dec ecx ; jns .Lgd_au

    /* Uncapped StateMap + aggressive symmetric BH nibble update (r14d = y, xmm5 = yf) */
    xor ecx, ecx
.Lgd_bhu:
    mov r8, [rbp + rcx*8 + S_STP] ; movzx eax, BYTE PTR [r8]
    mov edx, eax ; mov dh, cl ; lea rdi, [r15 + rdx*8]
    movss xmm0, [rdi + 4] ; addss xmm0, [rbx + F_1_0] ; movss [rdi + 4], xmm0
    movss xmm1, [rdi] ; movaps xmm2, xmm5 ; subss xmm2, xmm1 ; divss xmm2, xmm0 ; addss xmm1, xmm2 ; movss [rdi], xmm1

    mov edx, eax ; and dl, 15 ; shr eax, 4
    test r14b, r14b ; jnz .Lbh_u1 ; xchg eax, edx
.Lbh_u1:
    cmp al, 15 ; jge .Lbh_u2 ; inc eax ; jmp .Lbh_u3
.Lbh_u2: cmp dl, 1 ; jle .Lbh_u3 ; shr edx, 1
.Lbh_u3: cmp dl, 2 ; jle .Lbh_u4 ; inc edx ; shr edx, 1
.Lbh_u4: test r14b, r14b ; jnz .Lbh_u5 ; xchg eax, edx
.Lbh_u5: shl eax, 4 ; or eax, edx ; mov [r8], al ; inc ecx ; cmp cl, [rbp + S_USENC] ; jb .Lgd_bhu

    shl DWORD PTR [rbp + S_C0], 1 ; or [rbp + S_C0], r14d
    dec BYTE PTR [rbp + S_BIT] ; jns .Lgd_bit

    /* Store decoded byte + update ictab + x86_feed (Mode 0) or word/str state (Mode 1/2) */
    mov ecx, [rbp + S_I] ; mov rdx, [rbp + S_BUF]
    cmp ecx, [rbp + S_WARM] ; jl .Lgd_sb ; mov al, [rbp + S_CUR] ; mov [rdx + rcx], al
.Lgd_sb: movzx esi, BYTE PTR [rdx + rcx]
    push 8 ; pop rcx
.Lgd_icu:
    mov eax, [rbp + rcx*4 + S_ICH - 4] ; mov [r15 + rax + W_ICTAB], sil ; loop .Lgd_icu

    cmp BYTE PTR [rbp + S_MODE], 0 ; jne .Lgd_wupd
    lea rdi, [rbp + S_XS] ; call cm_asm_x86_feed ; jmp .Lgd_nxt
.Lgd_wupd:
    test esi, esi ; jnz .Lgd_wnz
    inc DWORD PTR [rbp + S_STRIDX] ; and DWORD PTR [rbp + S_COL], 0 ; jmp .Lgd_wfl
.Lgd_wnz:
    inc DWORD PTR [rbp + S_COL] ; mov eax, esi ; or al, 32 ; lea edx, [rax - 'a'] ; cmp edx, 25 ; ja .Lgd_wfl
    mov edx, [rbp + S_WCUR] ; imul edx, edx, 31 ; add edx, eax ; mov [rbp + S_WCUR], edx ; jmp .Lgd_nxt
.Lgd_wfl:
    mov eax, [rbp + S_WCUR] ; test eax, eax ; jz .Lgd_nxt
    mov [rbp + S_WPREV], eax ; and DWORD PTR [rbp + S_WCUR], 0
.Lgd_nxt:
    inc DWORD PTR [rbp + S_I] ; jmp .Lgd_byte

.Lgd_done:
    /* Copy decoded Chunk 1 out of W_TMP; inverse x86 BCJ on C0/C1; W^X mprotect; munmap arena */
    mov esi, [rbp + S_N] ; mov eax, [rbp + S_WARM] ; sub esi, eax
    cmp BYTE PTR [rbp + S_ID], 1 ; jne .Llc_bcj
    mov rdi, r12 ; mov rcx, rsi ; mov rsi, [rbp + S_BUF] ; add rsi, rax ; push rcx ; rep movsb ; pop rsi
.Llc_bcj:
    push rsi
    mov al, [rbp + S_ID] ; cmp al, 2 ; je .Llc_pr2
    mov esi, [rbp + S_SE] ; test al, al ; jz .Llc_b0 ; movzx esi, WORD PTR [rbx + H_C1T]
.Llc_b0:
    mov rdi, r12 ; mov edx, r12d ; push 1 ; pop rcx ; call cm_asm_x86_bcj
.Llc_pr2:
    pop rsi ; call .Lsys_mp
    mov rdi, r15 ; mov esi, W_TOTAL ; push NR_munmap ; pop rax ; syscall
.Llc_ret:
    add rsp, S_FRAME_SZ ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

/* ================================================================== */
/* Small Helpers                                                      */
/* ================================================================== */
.Lgd_xk:
    mov edx, edi ; sub edx, ebp ; xor esi, edx ; xor ecx, ecx
.Lxk_l:
    mov eax, [rbp + rcx*4 + S_CTX] ; xor eax, esi ; call .Lh32 ; stosd
    inc ecx ; cmp cl, 5 ; jb .Lxk_l ; ret
.Lgd_rst:
    xor eax, eax ; mov [rbp + S_WCUR], rax ; mov [rbp + S_STRIDX], rax
    lea rdi, [rbp + S_XS] ; push 7 ; pop rcx ; rep stosd ; ret
.Lsys_mp:
    mov rdi, r12 ; movzx edx, BYTE PTR [rbp + S_PROT] ; push NR_mprotect ; pop rax ; syscall ; ret
.Lsys_mmap:
    push PROT_READ | PROT_WRITE ; pop rdx ; or r8, -1 ; xor r9d, r9d ; push NR_mmap ; pop rax ; syscall ; ret

.Lsquash:
    mulss xmm0, [rbx + F_256] ; cvttss2si eax, xmm0 ; add eax, 2048
    xor edx, edx ; mov dh, 64 ; jmp .Ltab_lk
.Lstretch:
    mulss xmm0, [rbx + F_4096] ; cvttss2si eax, xmm0 ; xor edx, edx
.Ltab_lk:
    test eax, eax ; jns .Ltl1 ; xor eax, eax
.Ltl1: mov esi, 4095 ; cmp eax, esi ; cmovg eax, esi
    lea eax, [rdx + rax*4] ; movss xmm0, [r15 + rax + W_ST_TAB] ; ret

.Lmix_ptr:
    mov edx, ecx ; cmp dl, 6 ; jb .Lmp_0 ; sub dl, 6
.Lmp_0:
    movzx eax, BYTE PTR [rbp + S_MODE] ; shl eax, 4 ; or eax, ecx
    shl eax, 8 ; add eax, [rbp + S_CM + rdx*4] ; shl eax, 8
    lea rsi, [r15 + rax + W_MS_ALL] ; ret

.Lh32:
    mov edx, eax ; shr edx, 16 ; xor eax, edx ; imul eax, eax, 0x85ebca6b
    mov edx, eax ; shr edx, 13 ; xor eax, edx ; imul eax, eax, 0xc2b2ae35
    mov edx, eax ; shr edx, 16 ; xor eax, edx ; ret

.Lmop:
    push 1 ; pop rdx
.Lmop_l:
    lodsb ; test al, al ; jnz .Lmop_1
    inc edx ; cmp BYTE PTR [rsi], 0 ; jne .Lmop_l ; ret
.Lmop_1:
    cmp al, 1 ; jne .Lmop_e
    lodsb ; and al, cl ; cmp al, [rsi] ; lodsb ; jne .Lmop_l ; jmp .Lmop_h
.Lmop_e:
    cmp al, cl ; jne .Lmop_l
.Lmop_h:
    xchg eax, edx ; ret

/* ================================================================== */
/* cm_asm_x86_feed(rdi = X86St*, esi = b) — 100% short-jcc layout!    */
/* ================================================================== */
cm_asm_x86_feed:
    movzx eax, BYTE PTR [rdi] ; mov [rdi + XS_PREVST + rax], sil ; mov ecx, esi
    test al, al ; jnz .Lxf_ns0

    mov esi, OFFSET .Lxop1_tbl ; call .Lmop
    cmp al, 8 ; jb .Lxf_op1 ; je .Lxf_pre
    cmp al, 9 ; jne .Lxf_n9 ; mov BYTE PTR [rdi + XS_P66], 1
.Lxf_pre:
    mov [rdi + XS_REX], cl ; ret
.Lxf_n9:
    mov BYTE PTR [rdi + XS_VMAP], 1 ; cmp al, 10 ; jne .Lxf_0f
    mov [rdi + XS_VEX], cl ; mov al, 8 ; cmp cl, 0xC4 ; jne .Lxf_st ; mov al, 6 ; jmp .Lxf_st
.Lxf_0f:
    mov [rdi + XS_OP], cl ; mov al, 7 ; jmp .Lxf_st

.Lxf_ns0:
    cmp al, 6 ; jne .Lxf_ns6 ; and cl, 31 ; mov [rdi + XS_VMAP], cl ; mov al, 8 ; jmp .Lxf_st
.Lxf_ns6:
    cmp al, 8 ; jne .Lxf_ns8 ; mov [rdi + XS_REX], cl ; mov al, 7 ; jmp .Lxf_st
.Lxf_ns8:
    cmp al, 7 ; jne .Lxf_ns7
    mov [rdi + XS_OP2], cl ; mov BYTE PTR [rdi + XS_IMM], 0 ; call .Lxf_pop
    mov dl, [rdi + XS_VMAP] ; cmp dl, 1 ; jne .Lxf_7i
    cmp BYTE PTR [rdi + XS_VEX], 0 ; jne .Lxf_7n80
    mov al, cl ; and al, 0xF0 ; cmp al, 0x80 ; je .Lxf_r4
.Lxf_7n80:
    mov esi, OFFSET .Lxop2_tbl ; call .Lmop
    test al, al ; jz .Lxf_s2 ; dec al ; jz .Lxf_clr ; jmp .Lxf_m1
.Lxf_7i:
    cmp dl, 3 ; je .Lxf_m1 ; jmp .Lxf_s2

.Lxf_r4:   mov WORD PTR [rdi], 0x0404 ; ret
.Lxf_m1:   mov dl, 1
.Lxf_s2d:  mov [rdi + XS_IMM], dl
.Lxf_s2:   mov al, 2
.Lxf_st:   mov [rdi], al ; ret

.Lxf_op1:
    movzx ecx, cl ; mov [rdi + XS_OP], cx ; xor edx, edx ; mov [rdi + XS_VMAP], dl ; mov [rdi + XS_IMM], dl
    call .Lxf_pop ; call .Lxf_gi4
    test al, al ; jz .Lxf_s2
    dec al ; jz .Lxf_r4
    dec al ; jz .Lxf_i1
    dec al ; jnz .Lxf_n3
    test BYTE PTR [rdi + XS_REX], 8 ; jz .Lxf_s5d ; mov dl, 8 ; jmp .Lxf_s5d
.Lxf_n3:
    dec al ; jz .Lxf_s5d
    dec al ; jz .Lxf_clr
    dec al ; jz .Lxf_m1
    jmp .Lxf_s2d

.Lxf_i1:   mov dl, 1
.Lxf_s5d:  mov al, 5
.Lxf_srem: mov [rdi], al ; mov [rdi + XS_REM], dl ; ret
.Lxf_chk:  movzx edx, BYTE PTR [rdi + XS_IMM] ; test dl, dl ; jnz .Lxf_s5d
.Lxf_clr:  xor eax, eax ; mov [rdi], al ; mov [rdi + XS_REX], ax ; mov [rdi + XS_P66], al
.Lxf_ret2: ret

.Lxf_ns7:
    cmp al, 2 ; jne .Lxf_ns2
    mov [rdi + XS_MODRM], cl
    cmp BYTE PTR [rdi + XS_VMAP], 0 ; jne .Lxf_2d
    mov al, [rdi + XS_OP] ; xor al, 0xF6 ; cmp al, 1 ; ja .Lxf_2d
    test cl, 0x38 ; jnz .Lxf_2d
    mov dl, 1 ; test al, al ; jz .Lxf_2i ; call .Lxf_gi4
.Lxf_2i: mov [rdi + XS_IMM], dl
.Lxf_2d:
    mov al, cl ; shr al, 6 ; cmp al, 3 ; je .Lxf_chk
    and cl, 7 ; xor edx, edx ; dec al ; jz .Lxf_d1 ; jns .Lxf_d4
    cmp cl, 5 ; jne .Lxf_2sb
.Lxf_d4: mov dl, 3
.Lxf_d1: inc edx
.Lxf_2sb:
    cmp cl, 4 ; jne .Lxf_disp ; mov al, 3 ; jmp .Lxf_srem

.Lxf_ns2:
    cmp al, 3 ; jne .Lxf_ns3
    movzx edx, BYTE PTR [rdi + XS_REM]
.Lxf_disp:
    test dl, dl ; jz .Lxf_chk ; mov al, 4 ; jmp .Lxf_srem
.Lxf_ns3:
    dec BYTE PTR [rdi + XS_REM] ; jnz .Lxf_ret2
    cmp al, 4 ; je .Lxf_chk ; jmp .Lxf_clr

.Lxf_pop:  mov dx, [rdi + XS_POP0] ; mov [rdi + XS_POP1], dx ; mov [rdi + XS_POP0], cl ; ret
.Lxf_gi4:  mov dl, 4 ; cmp BYTE PTR [rdi + XS_P66], 0 ; je .Lxf_ret2 ; mov dl, 2 ; ret

/* ================================================================== */
/* cm_asm_x86_bcj(rdi=buf, esi=n, edx=base_vaddr, ecx=inv)            */
/* ================================================================== */
cm_asm_x86_bcj:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14
    mov rbx, rdi ; mov r12d, esi ; mov r13d, edx ; mov r14d, ecx
    xor eax, eax ; push rax ; push rax ; push rax ; push rax ; mov rdi, rsp ; xor ebp, ebp
.Lbc_lp:
    cmp ebp, r12d ; jge .Lbc_dn
    cmp WORD PTR [rdi], 0x0404 ; jne .Lbc_fd
    lea eax, [rbp + 4] ; cmp eax, r12d ; jg .Lbc_fd
    cmp BYTE PTR [rdi + XS_VMAP], 0 ; jne .Lbc_c2
    mov al, [rdi + XS_OP] ; and al, 0xFE ; cmp al, 0xE8 ; je .Lbc_do
.Lbc_c2:
    cmp WORD PTR [rdi + XS_VEX], 0x0100 ; jne .Lbc_c3
    mov al, [rdi + XS_OP2] ; and al, 0xF0 ; cmp al, 0x80 ; je .Lbc_do
.Lbc_c3:
    mov al, [rdi + XS_MODRM] ; and al, 0xC7 ; cmp al, 0x05 ; jne .Lbc_fd
.Lbc_do:
    movzx edx, BYTE PTR [rdi + XS_IMM] ; lea edx, [rdx + rbp + 4] ; add edx, r13d
    mov eax, [rbx + rbp] ; test r14d, r14d ; jnz .Lbc_inv
    add eax, edx ; bswap eax ; jmp .Lbc_wr
.Lbc_inv: bswap eax ; sub eax, edx
.Lbc_wr:  mov [rbx + rbp], eax
.Lbc_fd:
    movzx esi, BYTE PTR [rbx + rbp] ; call cm_asm_x86_feed
    inc ebp ; jmp .Lbc_lp
.Lbc_dn: add rsp, 32 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

/* ================================================================== */
/* Compact Constant Pool (centered at .Ltbl_mid for 100% disp8!)      */
/* ================================================================== */
.Lfl:
    .float 0.5, 1.0 ; .long 0x3E2AAAAB ; .float 0.11, 3.0, 256.0, 4096.0, 0.007
.Lnc_tbl:
    .byte 54, 25, 50
.Lb_masks:
    .byte 0x02,0x04,0x05,0x06,0x09,0x0A,0x0B,0x0D,0x15,0x13
.Lx86_pack3:
    .byte 5,6,7, 10,11,12, 6,8,1, 4,3,10, 13,14,6
    .byte 7,8,1, 1,28,13, 1,5,28, 6,28,10, 13,28,10
    .byte 7,3,5, 7,14,10, 4,7,28, 8,28,10, 10,11,28, 3,5,28
    .byte 7,8,28, 3,7,14, 14,28,29, 2,7,28, 5,7,14, 3,8,1, 4,5,7, 6,7,28
.Ltbl_mid:
/* Group-encoded x86 opcode classifier tables (0=next group, 0,0=end, 1,m,v=masked, v=exact) */
.Lxop1_tbl:
    .byte 1,0xFE,0xE8, 0
    .byte 1,0xF0,0x70, 0xEB, 0xE2, 1,0xC7,0x04, 0xA8, 0
    .byte 1,0xF8,0xB8, 0
    .byte 1,0xC7,0x05, 0xA9, 0
    .byte 1,0xF0,0x50, 0xC3, 0x99, 0xFC, 0xF5, 1,0xFC,0xA4, 1,0xF8,0xA8, 0
    .byte 0x83, 0x6B, 1,0xFE,0xC0, 0xC6, 0x80, 0
    .byte 0x81, 0x69, 0xC7, 0
    .byte 1,0xF0,0x40, 1,0xFE,0xF2, 0
    .byte 0x66, 0
    .byte 1,0xFE,0xC4, 0
    .byte 0x0F, 0, 0
.Lxop2_tbl:
    .byte 0x05, 0x77, 1,0xF8,0xC8, 0
    .byte 0xC2, 0xC6, 1,0xFC,0x70, 0xBA, 0xA4, 0xAC, 0, 0

/* Chunk metadata table (10 x u16 = 20 B, patched by tools/pack.py) immediately before payload_data */
.globl loader_hdr
loader_hdr:
    .word 0, 0, 0             /* +0:  c0_t, c0_r, c0_s */
    .word 0, 0, 0             /* +6:  c1_t, c1_r, c1_s */
    .word 0, 0, 0, 0          /* +12: c2_n, z0, z1, c0_t >> 16 */
payload_data:

/* Compile-time assertions guaranteeing disp8 table offsets stay exact */
.if (.Lfl - .Ltbl_mid) != F_0_5 ; .error "F_0_5 mismatch" ; .endif
.if (.Lnc_tbl - .Ltbl_mid) != T_NC ; .error "T_NC mismatch" ; .endif
.if (.Lb_masks - .Ltbl_mid) != T_BMASK ; .error "T_BMASK mismatch" ; .endif
.if (.Lx86_pack3 - .Ltbl_mid) != T_PACK3 ; .error "T_PACK3 mismatch" ; .endif
.if (loader_hdr - .Ltbl_mid) != H_HDR ; .error "H_HDR mismatch" ; .endif
.if (payload_data - .Ltbl_mid) != H_PAY ; .error "H_PAY mismatch" ; .endif

.section .note.GNU-stack,"",@progbits
