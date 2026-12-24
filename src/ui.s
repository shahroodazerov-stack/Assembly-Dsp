/*
 * CELLULOID 86 v3 — Ultra-Compact Studio Console UI (Chunk 1).
 * 1px-chamfered hardware-rack rects, crisp Bresenham small-caps vector typography,
 * 8 vertical macro faders, live scope & stereo meter, 1280x800 lazy canvas.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ C_INK2,        0x0A0E14
.equ C_SIDEBAR,     0x090C11
.equ C_PANEL,       0x0C1118
.equ C_PANEL_HI,    0x121821
.equ C_WELL,        0x05080B
.equ C_WELLB,       0x1A212C
.equ C_BORDER,      0x222933
.equ C_BORDER_HI,   0x313B48
.equ C_IVORY,       0xF5EFE3
.equ C_IVORY_DIM,   0xD8CFC0
.equ C_SECONDARY,   0xAAA397
.equ C_MUTED,       0x828992
.equ C_FAINT,       0x636B76
.equ C_GOLD,        0xEBB966
.equ C_DARKTXT,     0x15110B
.equ C_FELT_RED,    0x5A1E22
.equ C_OK,          0x6AD986
.equ C_HOT,         0xE86A54

.equ SIDEBAR_W,     236
.equ CAT_X,         12
.equ CAT_Y,         122
.equ CAT_PITCH,     34
.equ CAT_W,         212
.equ CAT_H,         30
.equ TOPBAR_H,      48
.equ EXP_X,         916
.equ EXP_Y,         10
.equ EXP_W,         118
.equ EXP_H,         28
.equ STAT_X,        1044
.equ STAT_Y,        10
.equ STAT_W,        212
.equ STAT_H,        28
.equ HERO_X,        260
.equ PLAY_X,        762
.equ PLAY_Y,        66
.equ PLAY_W,        154
.equ PLAY_H,        42
.equ PREV_CX,       780
.equ NEXT_CX,       824
.equ CTRL_CY,       136
.equ CTRL_R,        18
.equ RESET_X,       850
.equ RESET_Y,       118
.equ RESET_W,       66
.equ RESET_H,       36
.equ CUE_X,         936
.equ CUE_Y,         60
.equ CUE_W,         322
.equ CUE_H,         590
.equ CUE_ROW_X,     946
.equ CUE_ROW_Y,     98
.equ CUE_ROW_W,     302
.equ CUE_ROW_H,     60
.equ CUE_ROW_PITCH, 67
.equ VIS_X,         260
.equ VIS_Y,         204
.equ VIS_W,         656
.equ VIS_H,         240
.equ SCOPE_X,       274
.equ SCOPE_Y,       238
.equ SCOPE_W,       580
.equ SCOPE_H,       140
.equ METER_X,       866
.equ METER_Y,       238
.equ METER_W,       34
.equ METER_H,       140
.equ RACK_X,        260
.equ RACK_Y,        456
.equ RACK_W,        656
.equ RACK_H,        194
.equ KNOB_X0,       301
.equ KNOB_DX,       82
.equ KNOB_CY,       550
.equ KBD_X,         260
.equ KBD_Y,         664
.equ KBD_W,         1000
.equ KBD_H,         124
.equ OCT_M_CX,      294
.equ OCT_P_CX,      458
.equ OCT_CY,        710
.equ OCT_R,         15
.equ VOICE_X0,      278
.equ VOICE_Y,       736
.equ VOICE_W,       45
.equ VOICE_H,       26
.equ VOICE_PITCH,   49
.equ KEY_X0,        504
.equ KEY_Y0,        678
.equ KEY_W,         53
.equ KEY_H,         96
.equ BLACK_W,       31
.equ BLACK_H,       58

.equ F_DISP,  0
.equ F_ITAL,  1
.equ F_UI,    2
.equ F_LBL,   3
.equ F_CUE,   4
.equ F_BRND,  5
.equ F_VAL,   6

.equ P_NONE,   0
.equ P_SIDE,   1
.equ P_INK2,   2
.equ P_PAN,    3
.equ P_PANHI,  4
.equ P_WELL,   5
.equ P_BDR,    6
.equ P_BDRHI,  7
.equ P_IVORY,  8
.equ P_IDIM,   9
.equ P_MUTED,  10
.equ P_FAINT,  11
.equ P_GOLD,   12
.equ P_WELLB,  13
.equ P_86BG,   14
.equ P_FELT,   15
.equ P_SEC,    16
.equ P_DARK,   17
.equ P_OK,     18
.equ P_HOT,    19
.equ P_ACC,    20

/* Packed box attribute: (chamfer<<10) | (border<<5) | fill */
.equ BX_CH,    1024
/* Packed text attribute: (pal_color<<8) | style_flags */

.equ SP_KNOBS, 29
.equ SP_TEX,   37
.equ SP_ENG,   53
.equ SP_FLT,   61
.equ SP_VOICE, 66
.equ SP_REC,   70
.equ SP_SAVED, 71

.equ US_CURPR,  -40
.equ US_FB,     0
.equ US_ACC,    8
.equ US_VCNT,   12
.equ US_EFFM,   16
.equ US_VNOTES, 24

.section .rodata.str,"a",@progbits
.Lui_strs:
    .asciz "Celluloid","86","SCORE SYNTH","FEELS","48K 16V AVX2 4096","EXPORT"
    .asciz "L/R","ADSR","FLT","MACROS","CUES","<",">","RESET","KEYS","OCT","-","+"
    .asciz "LIVE","IDLE","> PLAY","* STOP","SCOPE","PREVIEW"
    .asciz "F%2 %s / %3 %s","%s / %s / R%d D%d S%d","%3 %s","C%d","%3/256"
    .asciz "WARMTH","AIR","GRIT","WIDTH","MOTION","TENSION","SPACE","BLOOM"
    .asciz "FELT PIANO","STRINGS","GLASS","FM BELL","SUB","BRASS","CHOIR","HARP","FLUTE","ORGAN","SUPERSAW","NOISE","ARP","BASS","DRONE","HIT"
    .asciz "ANALOG","ENSEMBLE","FM BELL","FORMANT","PLUCK","SUB BASS","DRAWBAR","HYBRID"
    .asciz "LP24","LP12","BP","HP","NOTCH"
    .asciz "1","5TH","TRI","OPEN","REC","SAVED"

.macro rgb3 v
    .byte (\v) & 0xFF, ((\v) >> 8) & 0xFF, ((\v) >> 16) & 0xFF
.endm

.section .rodata
.Lpal:
    rgb3 0          ; rgb3 C_SIDEBAR  ; rgb3 C_INK2     ; rgb3 C_PANEL
    rgb3 C_PANEL_HI ; rgb3 C_WELL     ; rgb3 C_BORDER   ; rgb3 C_BORDER_HI
    rgb3 C_IVORY    ; rgb3 C_IVORY_DIM; rgb3 C_MUTED    ; rgb3 C_FAINT
    rgb3 C_GOLD     ; rgb3 C_WELLB    ; rgb3 0x1E1810   ; rgb3 C_FELT_RED
    rgb3 C_SECONDARY; rgb3 C_DARKTXT  ; rgb3 C_OK       ; rgb3 C_HOT
.globl ui_accents
ui_accents:
    rgb3 0xEBB966 ; rgb3 0xD95858 ; rgb3 0x7FA2C8 ; rgb3 0xE6A1A3
    rgb3 0xD8A366 ; rgb3 0xD5D985 ; rgb3 0xDF8E54 ; rgb3 0xA9BA6E
    rgb3 0xCE7082 ; rgb3 0x6FB1B5 ; rgb3 0x90A3B8 ; rgb3 0xEC6246
    rgb3 0xC49EE0 ; rgb3 0xF0BA72 ; rgb3 0xD9B462 ; rgb3 0xF2D49B
    .byte 0

/* Column-major static scene + 5 extra hitbox rects (24 drawn boxes + 5 hit-only rects = 29) */
.equ N_SB, 24
.equ N_HB, 29
.Lsc_bx: .word 0, SIDEBAR_W-1, SIDEBAR_W, SIDEBAR_W, 186, EXP_X, STAT_X, HERO_X+2, PLAY_X, PREV_CX-CTRL_R, NEXT_CX-CTRL_R, RESET_X, VIS_X, SCOPE_X, SCOPE_X+2, METER_X, 274, 392, RACK_X, CUE_X, KBD_X, OCT_M_CX-OCT_R, OCT_P_CX-OCT_R, KEY_X0,  CAT_X, CUE_ROW_X, KNOB_X0-34, VOICE_X0, KEY_X0
.Lsc_by: .word 0, 0, 0, TOPBAR_H-1, 24, EXP_Y, STAT_Y, 141, PLAY_Y, CTRL_CY-CTRL_R, CTRL_CY-CTRL_R, RESET_Y, VIS_Y, SCOPE_Y, SCOPE_Y+SCOPE_H/2, METER_Y, 388, 388, RACK_Y, CUE_Y, KBD_Y, OCT_CY-OCT_R, OCT_CY-OCT_R, KEY_Y0-2,  CAT_Y, CUE_ROW_Y, KNOB_CY-34, VOICE_Y, KEY_Y0
.Lsc_bw: .word SIDEBAR_W, 1, UI_WIDTH-SIDEBAR_W, UI_WIDTH-SIDEBAR_W, 30, EXP_W, STAT_W, 2, PLAY_W, 2*CTRL_R, 2*CTRL_R, RESET_W, VIS_W, SCOPE_W, SCOPE_W-4, METER_W, 108, 108, RACK_W, CUE_W, KBD_W, 2*OCT_R, 2*OCT_R, 14*KEY_W,  CAT_W, CUE_ROW_W, 8*KNOB_DX, 4*VOICE_PITCH, 14*KEY_W
.Lsc_bh: .word UI_HEIGHT, UI_HEIGHT, TOPBAR_H-1, 1, 22, EXP_H, STAT_H, 42, PLAY_H, 2*CTRL_R, 2*CTRL_R, RESET_H, VIS_H, SCOPE_H, 1, METER_H, 46, 46, RACK_H, CUE_H, KBD_H, 2*OCT_R, 2*OCT_R, 2,  CATEGORY_COUNT*CAT_PITCH, 8*CUE_ROW_PITCH, 68, VOICE_H, KEY_H
.Lsc_bc:
    .word P_SIDE, P_BDR, P_INK2, P_BDR, BX_CH|(P_GOLD<<5)|P_86BG, BX_CH|(P_BDRHI<<5)|P_PANHI, BX_CH|(P_BDR<<5)|P_PAN, P_ACC
    .word BX_CH|(P_BDRHI<<5)|P_ACC, BX_CH|(P_BDRHI<<5)|P_PANHI, BX_CH|(P_BDRHI<<5)|P_PANHI, BX_CH|(P_BDRHI<<5)|P_PANHI
    .word BX_CH|(P_BDR<<5)|P_PAN, BX_CH|(P_WELLB<<5)|P_WELL, P_WELLB, BX_CH|(P_WELLB<<5)|P_WELL, BX_CH|(P_WELLB<<5)|P_WELL
    .word BX_CH|(P_WELLB<<5)|P_WELL, BX_CH|(P_BDR<<5)|P_PAN, BX_CH|(P_BDR<<5)|P_PAN, BX_CH|(P_BDR<<5)|P_PAN
    .word BX_CH|(P_BDRHI<<5)|P_PANHI, BX_CH|(P_BDRHI<<5)|P_PANHI, P_FELT

.equ N_ST, 18
.Lsc_tx: .word 18, 201, 19, 18, HERO_X+16, EXP_X+EXP_W/2, METER_X+METER_W/2, 281, 399, RACK_X+16, CUE_X+14, PREV_CX, NEXT_CX, RESET_X+RESET_W/2, 278, 376, OCT_M_CX, OCT_P_CX
.Lsc_ty: .word 52, 39, 72, 108, 28, 28, VIS_Y+22, 401, 401, RACK_Y+24, 80, CTRL_CY+5, CTRL_CY+5, RESET_Y+22, 684, 704, OCT_CY+5, OCT_CY+5
.Lsc_ta:
    .word (P_IVORY<<8)|F_BRND, (P_GOLD<<8)|F_LBL|16, (P_MUTED<<8)|F_LBL, (P_MUTED<<8)|F_LBL, (P_MUTED<<8)|F_LBL
    .word (P_IDIM<<8)|F_LBL|16, (P_MUTED<<8)|F_LBL|16, (P_FAINT<<8)|F_LBL, (P_FAINT<<8)|F_LBL, (P_IDIM<<8)|F_LBL
    .word (P_IDIM<<8)|F_LBL, (P_IDIM<<8)|F_UI|16, (P_IDIM<<8)|F_UI|16, (P_MUTED<<8)|F_LBL|16, (P_MUTED<<8)|F_LBL
    .word (P_MUTED<<8)|F_LBL|16, (P_IDIM<<8)|F_CUE|16, (P_IDIM<<8)|F_CUE|16

.Lact_jt:
    .word .La0-.La0, .La1-.La0, .La2-.La0, .La3-.La0, .La4-.La0, .La5-.La0
    .word .La6-.La0, .La7-.La0, .La8-.La0, .La9-.La0, .La10-.La0, .La11-.La0, .La12-.La0

.Lmini_par:  .byte PR_ATTACK, PR_DECAY, PR_SUSTAIN, PR_RELEASE, PR_CUTOFF, PR_RESO
.Lmini_x:    .word 286, 308, 330, 352, 412, 456
.Ls_white_semi: .byte 0,2,4,5,7,9,11
.Ls_black_semi: .byte 1,3,6,8,10
.Ls_black_pos:  .byte 0,1,3,4,5

/* Column-major N_HIT-entry hitbox index table into .Lsc_bx/by/bw/bh */
.equ N_HIT, 13
.Lhit_idx: .byte 5, 24, 8, 9, 10, 11, 25, 26, 21, 22, 27, 28, 6
.Lhit_act: .byte 6,  7, 2, 0,  0,  4,  8,  9,  3,  3, 10, 11, 12
.Lhit_dir: .byte 0,  0, 0,-1,  1,  0,  0,  0, -1,  1,  0,  0,  0

/* Column-major X11 keycode -> piano semitone (0..12) or command (0x80 | act<<1 | dir_pos) */
.equ N_KC, 24
.Lkc_k: .byte 38,25,39,26,40,41,28,42,29,43,30,44,45, 113,114,111,116,65,36, 52,53,27,55,33
.Lkc_v: .byte 0,1,2,3,4,5,6,7,8,9,10,11,12, 0x80,0x81,0x82,0x83,0x84,0x84, 0x86,0x87,0x88,0x8A,0x8C

.section .bss
.balign 16
ui_st:          .space 80
ui_glyph_off:   .space 60 * 2
ui_tmp:         .space 208
ui_tmp2:        .space 208

.section .text

/* ------------------------------------------------------------------ */
/* Core Primitives (rbp = &ui_st + 40)                                 */
/* ------------------------------------------------------------------ */
.Lui_str: lea rdi, [rip + .Lui_strs] ; jmp io_str_idx
.Ldiv_u:  xor edx, edx ; div ecx ; ret
.Labs:    cdq ; xor eax, edx ; sub eax, edx ; ret
.Lscl8:   movzx eax, al ; imul eax, ecx ; shr eax, 8 ; ret
.Lisin:
    mov ecx, eax ; and eax, 127 ; mov edx, 128 ; sub edx, eax ; imul eax, edx ; sar eax, 4
    test cl, 128 ; jz .Lis_r ; neg eax
.Lis_r: ret

.Lfmt:
    push rsi ; mov esi, edi ; call .Lui_str ; pop rdx ; mov rsi, rax
    lea rdi, [rip + ui_tmp] ; jmp io_fmt

/* .Lpal_col(eax = 0..20) -> eax = 0x00RRGGBB (clobbers r10) */
.Lpal_col:
    cmp eax, P_ACC ; je .Lpc_a
.Lpal_raw:
    lea eax, [rax + rax*2] ; lea r10, [rip + .Lpal] ; mov eax, [r10 + rax] ; and eax, 0xFFFFFF ; ret
.Lpc_a: mov eax, [rbp + US_ACC] ; ret

/* Crisp 1px-chamfered hardware-rack rectangle via rep stosd: edi=x, esi=y, edx=w, ecx=h, r8d=(ch<<10)|(bdr<<5)|fill */
.Lbox:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov r13d, edx ; mov r14d, ecx ; mov r9d, r8d ; shr r9d, 10
    imul esi, esi, UI_WIDTH ; add esi, edi ; mov r15, [rbp + US_FB] ; lea r15, [r15 + rsi*4]
    mov eax, r8d ; and eax, 31 ; call .Lpal_col ; mov ebx, eax
    mov eax, r8d ; shr eax, 5 ; and eax, 31 ; call .Lpal_col ; mov r12d, eax ; xor r11d, r11d
.Lbx_y:
    cmp r11d, r14d ; jge .Lbx_dn
    mov eax, ebx ; mov rdi, r15 ; mov ecx, r13d ; lea edx, [r14 - 1]
    test r11d, r11d ; jz .Lbx_tb ; cmp r11d, edx ; jne .Lbx_fl
.Lbx_tb:
    test r9d, r9d ; jz .Lbx_nb ; add rdi, 4 ; sub ecx, 2 ; jle .Lbx_ny
.Lbx_nb: test r12d, r12d ; jz .Lbx_fl ; mov eax, r12d
.Lbx_fl:
    mov r8, rdi ; rep stosd
    test r12d, r12d ; jz .Lbx_ny ; mov [r8], r12d ; mov [rdi - 4], r12d
.Lbx_ny: add r15, UI_WIDTH * 4 ; inc r11d ; jmp .Lbx_y
.Lbx_dn: pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* Crisp 1px integer DDA line (coords 12.4 fp): edi=x0, esi=y0, edx=x1, ecx=y1, r8d=rgb. Preserves rdi,rsi,rdx,rcx,r8! */
.Lline:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; push rdx ; push rcx
    sub edx, edi ; sub ecx, esi ; mov r14d, edx ; mov r15d, ecx
    mov eax, edx ; call .Labs ; mov ebx, eax ; mov eax, ecx ; call .Labs ; cmp eax, ebx ; cmovg ebx, eax
    shr ebx, 4 ; inc ebx ; mov r12d, edi ; shl r12d, 8 ; mov r13d, esi ; shl r13d, 8
    mov eax, r14d ; shl eax, 8 ; cdq ; idiv ebx ; mov r14d, eax
    mov eax, r15d ; shl eax, 8 ; cdq ; idiv ebx ; mov r15d, eax ; mov r10, [rbp + US_FB]
.Lln_l:
    mov eax, r12d ; sar eax, 12 ; mov edx, r13d ; sar edx, 12
    cmp eax, UI_WIDTH ; jae .Lln_n ; cmp edx, UI_HEIGHT ; jae .Lln_n
    imul edx, edx, UI_WIDTH ; add edx, eax ; mov [r10 + rdx*4], r8d
.Lln_n: add r12d, r14d ; add r13d, r15d ; dec ebx ; jns .Lln_l
    pop rcx ; pop rdx ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* ------------------------------------------------------------------ */
/* Small-Caps Vector Typography: ecx = (pal_color << 8) | align_style */
/* ------------------------------------------------------------------ */
.Lg_char:
    movzx eax, al ; mov ecx, r15d
    cmp al, 'a' ; jb .Lgc_u ; cmp al, 'z' ; ja .Lgc_u
    sub eax, 32 ; mov edx, ecx ; shr edx, 2 ; sub ecx, edx
.Lgc_u:
    sub eax, 32 ; cmp eax, 58 ; jbe .Lgc_ok ; xor eax, eax
.Lgc_ok:
    lea r9, [rip + ui_glyph_off] ; movzx eax, WORD PTR [r9 + rax*2]
    lea r9, [rip + font_strokes] ; add rax, r9 ; ret

.Ltxt_s:  push rsi ; mov esi, edi ; call .Lui_str ; mov rdi, rax ; pop rsi ; jmp ui_text_ex
.Ltxt_u2: push rsi ; push rdx ; push rcx ; mov esi, edi ; lea rdi, [rip + ui_tmp] ; mov edx, 2 ; call io_u64_pad ; pop rcx ; pop rdx ; pop rsi ; jmp .Ltxt_t
.Lcue_t:  mov esi, CUE_ROW_X+12 ; mov r9d, CUE_ROW_X+CUE_ROW_W-12 ; jmp .Ltxt_t
.Lhero_t: mov r9d, PLAY_X-18 ; or ecx, 48
.Ltxt_t:  lea rdi, [rip + ui_tmp]
ui_text_ex:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 48
    mov rbx, rdi ; mov eax, ecx ; shr eax, 8 ; call .Lpal_col ; mov [rsp+16], eax ; mov [rsp+20], r9d
    shl esi, 4 ; mov r14d, esi ; shl edx, 4 ; mov [rsp+24], edx
    mov eax, ecx ; and eax, 15 ; lea r10, [rip + font_styles] ; movzx eax, BYTE PTR [r10 + rax]
    mov r15d, eax ; and r15d, 63 ; mov [rsp+12], eax
    mov eax, ecx ; shr eax, 4 ; and eax, 15 ; mov [rsp+28], eax ; cmp eax, 1 ; jne .Lut_ch
    mov r12, rbx ; xor r13d, r13d
.Ltw_l:
    mov al, [r12] ; test al, al ; jz .Ltw_d ; inc r12 ; call .Lg_char
    movzx eax, BYTE PTR [rax] ; imul eax, ecx ; add eax, 4 ; add r13d, eax ; jmp .Ltw_l
.Ltw_d: sar r13d, 1 ; sub r14d, r13d
.Lut_ch:
    mov al, [rbx] ; test al, al ; jz .Lut_dn ; inc rbx ; call .Lg_char
    mov r12, rax ; mov [rsp+8], ecx ; movzx eax, BYTE PTR [r12] ; inc r12 ; imul eax, ecx ; mov [rsp+32], eax
    cmp DWORD PTR [rsp+28], 3 ; jne .Lut_nc
    mov ecx, [rsp+20] ; shl ecx, 4 ; lea edx, [r14+rax] ; cmp edx, ecx ; jg .Lut_dn
.Lut_nc: mov r13d, 1
.Lut_op:
    movzx eax, BYTE PTR [r12] ; inc r12 ; cmp eax, 0xFF ; je .Lut_av ; cmp eax, 0xFE ; je .Lut_mv
    mov ecx, eax ; shr ecx, 4 ; and eax, 15 ; sub eax, 12
    imul ecx, [rsp+8] ; imul eax, [rsp+8]
    test BYTE PTR [rsp+12], 64 ; jz .Ldp_ni ; imul edx, eax, 7 ; sar edx, 5 ; sub ecx, edx
.Ldp_ni:
    add ecx, r14d ; add eax, [rsp+24] ; test r13d, r13d ; jnz .Lut_mt
    mov edi, [rsp+36] ; mov esi, [rsp+40] ; mov edx, ecx ; mov ecx, eax ; mov r8d, [rsp+16] ; call .Lline
    mov [rsp+36], edx ; mov [rsp+40], ecx
    test BYTE PTR [rsp+12], 128 ; jz .Lut_op
    add edi, 16 ; add edx, 16 ; call .Lline ; jmp .Lut_op
.Lut_mt: mov [rsp+36], ecx ; mov [rsp+40], eax ; xor r13d, r13d ; jmp .Lut_op
.Lut_mv: mov r13d, 1 ; jmp .Lut_op
.Lut_av: add r14d, [rsp+32] ; add r14d, 4 ; jmp .Lut_ch
.Lut_dn: add rsp, 48 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* ------------------------------------------------------------------ */
/* Whole-Frame Console Renderer                                        */
/* ------------------------------------------------------------------ */
.Ldraw_frame:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 64
    mov r12, rdi
    lea rdi, [rip + ui_glyph_off] ; lea rsi, [rip + font_strokes] ; mov rdx, rsi ; xor ecx, ecx
.Lgo_l: mov rax, rsi ; sub rax, rdx ; mov [rdi + rcx*2], ax
.Lgo_s: lodsb ; cmp al, 0xFF ; jne .Lgo_s ; inc ecx ; cmp ecx, 59 ; jb .Lgo_l

    mov edi, [r12 + UI_CUR_PRESET] ; call preset_get ; mov rsi, rax
    lea rdi, [rbp + US_CURPR] ; mov ecx, PRESET_SIZE ; rep movsb
    mov eax, [r12 + UI_CATEGORY] ; and eax, 15 ; add eax, 20 ; call .Lpal_raw ; mov r13d, eax ; mov [rbp + US_ACC], r13d

    /* 1. Clear BG + Static chrome boxes (includes PLAY button) */
    mov rdi, [rbp + US_FB] ; mov eax, C_WELL ; mov ecx, UI_WIDTH*UI_HEIGHT ; rep stosd
    xor ebx, ebx ; lea r14, [rip + .Lsc_bx]
.Lrs_b:
    movzx edi, WORD PTR [r14 + rbx*2] ; movzx esi, WORD PTR [r14 + 2*N_HB + rbx*2]
    movzx edx, WORD PTR [r14 + 4*N_HB + rbx*2] ; movzx ecx, WORD PTR [r14 + 6*N_HB + rbx*2]
    movzx r8d, WORD PTR [r14 + 8*N_HB + rbx*2] ; call .Lbox ; inc ebx ; cmp ebx, N_SB ; jb .Lrs_b

    /* 2. Static labels */
    xor ebx, ebx ; lea r14, [rip + .Lsc_tx]
.Lrs_t:
    mov edi, ebx ; movzx esi, WORD PTR [r14 + rbx*2] ; movzx edx, WORD PTR [r14 + 2*N_ST + rbx*2]
    movzx ecx, WORD PTR [r14 + 4*N_ST + rbx*2] ; call .Ltxt_s ; inc ebx ; cmp ebx, N_ST ; jb .Lrs_t

    /* 3. Dynamic Status + Hero + Play label + Telemetry */
    mov r14d, P_MUTED ; mov ebx, 19 ; cmp DWORD PTR [r12 + UI_AUDIO_LIVE], 0 ; je .Ld_st ; mov r14d, P_OK ; dec ebx
.Ld_st: cmp DWORD PTR [rip + perf_msg], 0 ; je .Ld_sv ; mov ebx, SP_SAVED
.Ld_sv:
    mov edi, STAT_X+14 ; mov esi, 21 ; mov edx, 6 ; mov ecx, 6 ; lea r8d, [r14 + BX_CH] ; call .Lbox
    mov edi, ebx ; mov esi, STAT_X+28 ; mov edx, 28 ; mov ecx, r14d ; shl ecx, 8 ; or ecx, F_LBL ; call .Ltxt_s
    mov ecx, (P_MUTED<<8)|F_LBL ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Ld_rc ; mov ecx, (P_HOT<<8)|F_LBL
.Ld_rc: mov edi, SP_REC ; mov esi, STAT_X+STAT_W-44 ; mov edx, 28 ; call .Ltxt_s

    mov eax, [r12 + UI_CATEGORY] ; lea ecx, [rax+1] ; mov [rsp], rcx ; mov edi, eax ; call preset_category_name ; mov [rsp+8], rax
    mov eax, [r12 + UI_CUR_PRESET] ; and eax, 255 ; inc eax ; mov [rsp+16], rax
    movzx esi, BYTE PTR [rbp + US_CURPR + PR_TEXTURE] ; add esi, SP_TEX ; call .Lui_str ; mov [rsp+24], rax
    mov edi, 24 ; mov rsi, rsp ; call .Lfmt ; mov esi, HERO_X ; mov edx, 75 ; mov ecx, (P_ACC<<8)|F_LBL ; call .Lhero_t
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp] ; call preset_build_name
    mov esi, HERO_X ; mov edx, 126 ; mov ecx, (P_IVORY<<8)|F_DISP ; call .Lhero_t
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp] ; call preset_build_scene
    mov esi, HERO_X+14 ; mov edx, 155 ; mov ecx, (P_IDIM<<8)|F_ITAL ; call .Lhero_t
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp] ; call preset_build_texture
    mov esi, HERO_X+14 ; mov edx, 178 ; mov ecx, (P_ACC<<8)|F_UI ; call .Lhero_t

    mov edi, 20 ; test DWORD PTR [r12 + UI_PLAYING], 1 ; jz .Ld_pl ; inc edi
.Ld_pl: mov esi, PLAY_X+PLAY_W/2 ; mov edx, PLAY_Y+PLAY_H/2+4 ; mov ecx, (P_DARK<<8)|F_CUE|16 ; call .Ltxt_s

    movzx esi, BYTE PTR [rbp + US_CURPR + PR_ENGINE] ; and esi, 7 ; add esi, SP_ENG ; call .Lui_str ; mov [rsp], rax
    movzx esi, BYTE PTR [rbp + US_CURPR + PR_FTYPE] ; cmp esi, 4 ; jbe .Lt_f ; xor esi, esi
.Lt_f: add esi, SP_FLT ; call .Lui_str ; mov [rsp+8], rax
    mov r14d, (PR_SHIMMER<<16)|(PR_DELAY<<8)|PR_REVERB ; xor ebx, ebx
.Ltl_2: mov eax, r14d ; and eax, 255 ; mov al, [rbp + US_CURPR + rax] ; mov ecx, 100 ; call .Lscl8 ; mov [rsp+16+rbx*8], rax
    shr r14d, 8 ; inc ebx ; cmp ebx, 3 ; jb .Ltl_2
    mov edi, 25 ; mov rsi, rsp ; call .Lfmt ; mov esi, 514 ; mov edx, 417 ; mov ecx, (P_IDIM<<8)|F_LBL ; call .Ltxt_t

    /* Effective macros + Voicing notes */
    xor ebx, ebx
.Lfp_m:
    movzx r9d, BYTE PTR [rbp + US_CURPR + PR_M_WARMTH + rbx]
    movsx eax, BYTE PTR [r12 + UI_MACROS + rbx] ; imul eax, eax, 255 ; cdq ; mov ecx, 100 ; idiv ecx
    add eax, r9d ; xor ecx, ecx ; mov edx, 255 ; call io_clamp
    mov [rbp + US_EFFM + rbx], al ; inc ebx ; cmp ebx, 8 ; jb .Lfp_m
    mov edi, [r12 + UI_NOTE] ; mov esi, [r12 + UI_VOICING] ; mov edx, [r12 + UI_CATEGORY]
    lea rcx, [rbp + US_VNOTES] ; call dsp_voicing_notes ; mov [rbp + US_VCNT], eax

    /* 4. Sidebar 16 Feel Rows */
    xor ebx, ebx
.Ld_sb:
    imul r15d, ebx, CAT_PITCH ; add r15d, CAT_Y
    mov DWORD PTR [rsp+4], (((P_SEC<<8)|F_UI)<<16) | ((P_FAINT<<8)|F_LBL)
    cmp ebx, [r12 + UI_CATEGORY] ; jne .Ld_sbi
    mov edi, CAT_X ; mov esi, r15d ; mov edx, CAT_W ; mov ecx, CAT_H ; mov r8d, BX_CH|(P_ACC<<5)|P_PANHI ; call .Lbox
    mov DWORD PTR [rsp+4], (((P_IVORY<<8)|F_UI)<<16) | ((P_ACC<<8)|F_LBL)
.Ld_sbi:
    lea edi, [rbx+1] ; mov esi, CAT_X+12 ; lea edx, [r15+19] ; movzx ecx, WORD PTR [rsp+4] ; call .Ltxt_u2
    mov edi, ebx ; call preset_category_name ; mov rdi, rax ; mov esi, CAT_X+36 ; lea edx, [r15+20] ; movzx ecx, WORD PTR [rsp+6] ; call ui_text_ex
    inc ebx ; cmp ebx, CATEGORY_COUNT ; jb .Ld_sb

    /* 5. Oscilloscope + Stereo Bar Meter + 6-Bar ADSR/FLT Meters */
    mov edi, 23 ; cmp DWORD PTR [r12 + UI_PLAYING], 0 ; je .Ld_vt ; dec edi
.Ld_vt: mov esi, VIS_X+16 ; mov edx, VIS_Y+22 ; mov ecx, (P_IDIM<<8)|F_LBL ; call .Ltxt_s

    xor ebx, ebx
.Ld_wl:
    imul r14d, ebx, 73 ; add r14d, (SCOPE_X+2)<<4
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; je .Ld_wp
    mov eax, ebx ; add eax, [rip + fx_scope_pos] ; and eax, 127
    lea r8, [rip + fx_scope_l] ; movsx eax, WORD PTR [r8 + rax*2] ; jmp .Ld_wy
.Ld_wp:
    mov eax, ebx ; call .Lisin ; mov r15d, eax
    movzx ecx, BYTE PTR [rbp + US_CURPR + PR_WAVE1] ; and ecx, 3 ; add ecx, 4 ; add ecx, ecx
    mov eax, ebx ; imul eax, ecx ; mov ecx, [r12 + UI_TICK] ; shl ecx, 4 ; add eax, ecx
    call .Lisin ; imul eax, r15d ; sar eax, 3
.Ld_wy:
    imul eax, eax, 896 ; sar eax, 15 ; mov r15d, 308<<4 ; sub r15d, eax
    test ebx, ebx ; jz .Ld_w0
    mov edi, [rsp] ; mov esi, [rsp+4] ; mov edx, r14d ; mov ecx, r15d ; mov r8d, r13d ; call .Lline
.Ld_w0: mov [rsp], r14d ; mov [rsp+4], r15d ; inc ebx ; cmp ebx, 127 ; jb .Ld_wl

    xor r14d, r14d
.Ld_mc:
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; je .Ld_mn
    lea r8, [rip + fx_peak_l] ; movss xmm0, [r8 + r14*4] ; sqrtss xmm0, xmm0
    mov eax, 0x43000000 ; movd xmm1, eax ; mulss xmm0, xmm1
    cvttss2si ecx, xmm0 ; mov eax, 128 ; cmp ecx, eax ; cmovg ecx, eax ; test ecx, ecx ; jle .Ld_mn
    mov r8d, P_ACC ; cmp ecx, 108 ; jl .Ld_mb ; mov r8d, P_HOT
.Ld_mb: imul edi, r14d, 14 ; add edi, METER_X+4 ; mov esi, METER_Y+134 ; sub esi, ecx
    mov edx, 12 ; call .Lbox
.Ld_mn: inc r14d ; cmp r14d, 2 ; jb .Ld_mc

    xor ebx, ebx
.Ld_mb2:
    lea r8, [rip + .Lmini_par] ; movzx eax, BYTE PTR [r8 + rbx] ; mov al, [rbp + US_CURPR + rax]
    mov ecx, 24 ; call .Lscl8 ; add eax, 2 ; mov ecx, eax
    lea r8, [rip + .Lmini_x] ; movzx edi, WORD PTR [r8 + rbx*2] ; mov esi, 431 ; sub esi, ecx
    mov edx, 14 ; mov r8d, P_ACC ; call .Lbox
    inc ebx ; cmp ebx, 6 ; jb .Ld_mb2

    /* 6. 8 Studio Vertical Macro Faders */
    xor ebx, ebx
.Ld_kl:
    imul r15d, ebx, KNOB_DX ; add r15d, KNOB_X0
    lea edi, [r15-6] ; mov esi, KNOB_CY-32 ; mov edx, 12 ; mov ecx, 64 ; mov r8d, BX_CH|(P_WELLB<<5)|P_WELL ; call .Lbox
    mov al, [rbp + US_EFFM + rbx] ; mov ecx, 58 ; call .Lscl8 ; add eax, 2 ; mov r14d, eax
    lea edi, [r15-4] ; mov esi, KNOB_CY+31 ; sub esi, r14d ; mov edx, 8 ; mov ecx, r14d ; mov r8d, P_ACC ; call .Lbox
    lea edi, [r15-10] ; mov esi, KNOB_CY+29 ; sub esi, r14d ; mov edx, 20 ; mov ecx, 4 ; mov r8d, BX_CH|P_IVORY ; call .Lbox
    lea edi, [rbx + SP_KNOBS] ; mov esi, r15d ; mov edx, 604 ; mov ecx, (P_MUTED<<8)|F_LBL|16 ; call .Ltxt_s
    movzx edi, BYTE PTR [rbp + US_EFFM + rbx] ; imul edi, edi, 99 ; add edi, 127 ; shr edi, 8
    mov esi, r15d ; mov edx, 624 ; mov ecx, (P_IVORY<<8)|F_VAL|16 ; call .Ltxt_u2
    inc ebx ; cmp ebx, 8 ; jb .Ld_kl

    /* 7. Cue Library Header + 8 Cards + Scrollbar */
    mov eax, [r12 + UI_CUR_PRESET] ; and eax, 255 ; inc eax ; mov [rsp], rax
    mov edi, 28 ; mov rsi, rsp ; call .Lfmt ; mov esi, CUE_X+CUE_W-76 ; mov edx, 80 ; mov ecx, (P_ACC<<8)|F_LBL ; call .Ltxt_t

    xor ebx, ebx
.Ld_c1:
    mov r14d, [r12 + UI_CATEGORY] ; shl r14d, 8 ; add r14d, [r12 + UI_LIST_SCROLL] ; add r14d, ebx
    imul r15d, ebx, CUE_ROW_PITCH ; add r15d, CUE_ROW_Y
    mov edi, r14d ; call preset_get ; mov [rsp+8], rax
    mov r8d, BX_CH|(P_BDR<<5)|P_WELL ; mov DWORD PTR [rsp], (((P_MUTED<<8)|F_UI|48)<<16) | ((P_IDIM<<8)|F_CUE|48)
    cmp r14d, [r12 + UI_CUR_PRESET] ; jne .Ld_ci
    mov r8d, BX_CH|(P_ACC<<5)|P_PANHI ; mov DWORD PTR [rsp], (((P_ACC<<8)|F_UI|48)<<16) | ((P_IVORY<<8)|F_CUE|48)
.Ld_ci: mov edi, CUE_ROW_X ; mov esi, r15d ; mov edx, CUE_ROW_W ; mov ecx, CUE_ROW_H ; call .Lbox
    mov rdi, [rsp+8] ; lea rsi, [rip + ui_tmp2] ; call preset_build_name
    mov eax, r14d ; and eax, 255 ; inc eax ; mov [rsp+16], rax ; lea rax, [rip + ui_tmp2] ; mov [rsp+24], rax
    mov edi, 26 ; lea rsi, [rsp+16] ; call .Lfmt
    lea edx, [r15+24] ; movzx ecx, WORD PTR [rsp] ; call .Lcue_t
    mov rdi, [rsp+8] ; lea rsi, [rip + ui_tmp] ; call preset_build_texture
    lea edx, [r15+46] ; movzx ecx, WORD PTR [rsp+2] ; call .Lcue_t
    inc ebx ; cmp ebx, 8 ; jb .Ld_c1

    mov eax, [r12 + UI_LIST_SCROLL] ; imul eax, eax, CUE_ROW_W-24 ; mov ecx, 248 ; call .Ldiv_u
    lea edi, [rax+CUE_ROW_X] ; mov esi, 639 ; mov edx, 24 ; mov ecx, 4 ; mov r8d, P_ACC ; call .Lbox

    /* 8. Octave + 4 Voicing Buttons + 2-Octave Keyboard */
    mov edi, [r12 + UI_OCTAVE] ; mov esi, 376 ; mov edx, 722 ; mov ecx, (P_IVORY<<8)|F_VAL|16 ; call .Ltxt_u2
    xor ebx, ebx
.Ld_vl:
    imul r15d, ebx, VOICE_PITCH ; add r15d, VOICE_X0
    mov r8d, BX_CH|(P_BDR<<5)|P_WELL ; mov DWORD PTR [rsp], (P_MUTED<<8)|F_LBL|16
    cmp ebx, [r12 + UI_VOICING] ; jne .Ld_vd
    mov r8d, BX_CH|(P_ACC<<5)|P_PANHI ; mov DWORD PTR [rsp], (P_ACC<<8)|F_LBL|16
.Ld_vd:
    mov edi, r15d ; mov esi, VOICE_Y ; mov edx, VOICE_W ; mov ecx, VOICE_H ; call .Lbox
    lea edi, [rbx + SP_VOICE] ; lea esi, [r15 + VOICE_W/2] ; mov edx, VOICE_Y+VOICE_H/2+4 ; mov ecx, [rsp] ; call .Ltxt_s
    inc ebx ; cmp ebx, 4 ; jb .Ld_vl

    xor ebx, ebx
.Ld_wk:
    mov eax, ebx ; mov ecx, 7 ; call .Ldiv_u ; mov [rsp], eax ; mov [rsp+4], edx
    lea r8, [rip + .Ls_white_semi] ; movzx esi, BYTE PTR [r8 + rdx] ; call .Lkey_midi ; call .Lnote_act
    imul r15d, ebx, KEY_W ; add r15d, KEY_X0
    mov r8d, BX_CH|(P_BDR<<5)|P_IVORY ; test eax, eax ; jz .Ld_wd ; mov r8d, BX_CH|(P_BDR<<5)|P_ACC
.Ld_wd:
    mov edi, r15d ; mov esi, KEY_Y0 ; mov edx, KEY_W-2 ; mov ecx, KEY_H ; call .Lbox
    cmp DWORD PTR [rsp+4], 0 ; jne .Ld_wkn
    mov eax, [r12 + UI_OCTAVE] ; add eax, [rsp] ; mov [rsp+16], rax ; mov edi, 27 ; lea rsi, [rsp+16] ; call .Lfmt
    lea esi, [r15+10] ; mov edx, KEY_Y0+KEY_H-10 ; mov ecx, (P_DARK<<8)|F_LBL ; call .Ltxt_t
.Ld_wkn: inc ebx ; cmp ebx, 14 ; jb .Ld_wk

    xor ebx, ebx
.Ld_bk:
    call .Lbk_geom ; call .Lnote_act
    mov r8d, BX_CH|(P_BDRHI<<5)|P_INK2 ; test eax, eax ; jz .Ld_bd ; mov r8d, BX_CH|(P_IVORY<<5)|P_ACC
.Ld_bd: mov edi, r15d ; mov esi, KEY_Y0 ; mov edx, BLACK_W ; mov ecx, BLACK_H ; call .Lbox
    inc ebx ; cmp ebx, 10 ; jb .Ld_bk
    add rsp, 64 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

.Lkey_midi: add eax, [r12 + UI_OCTAVE] ; inc eax ; imul eax, eax, 12 ; add eax, esi ; ret
.Lbk_geom:
    mov eax, ebx ; mov ecx, 5 ; call .Ldiv_u
    lea r8, [rip + .Ls_black_pos] ; movzx r15d, BYTE PTR [r8 + rdx] ; imul ecx, eax, 7 ; add r15d, ecx
    imul r15d, r15d, KEY_W ; add r15d, KEY_X0+KEY_W-BLACK_W/2-1
    lea r8, [rip + .Ls_black_semi] ; movzx esi, BYTE PTR [r8 + rdx] ; jmp .Lkey_midi
.Lnote_act:
    lea r8, [rip + perf_cnt] ; cmp BYTE PTR [r8 + rax], 0 ; jne .Lna_1
    mov ecx, eax ; xor eax, eax ; cmp DWORD PTR [r12 + UI_PLAYING], 2 ; je .Lna_r ; mov r8d, [rbp + US_VCNT] ; lea r9, [rbp + US_VNOTES] ; xor r10d, r10d
.Lna_l: cmp r10d, r8d ; jge .Lna_r ; cmp [r9+r10], cl ; je .Lna_1 ; inc r10d ; jmp .Lna_l
.Lna_1: mov eax, 1
.Lna_r: ret

/* ================================================================== */
/* Public Entry Points & Unified 12-Action Dispatcher                  */
/* ================================================================== */
.globl ui_init
ui_init:
    xor eax, eax ; mov ecx, UI_SIZE/8 ; push rdi ; rep stosq ; pop rdi
    mov DWORD PTR [rdi + UI_NOTE], 60 ; mov DWORD PTR [rdi + UI_OCTAVE], 4
    mov DWORD PTR [rdi + UI_DRAG_KNOB], -1 ; ret

.globl ui_render_band
ui_render_band:
    push rbp ; push rsi ; push rdx ; lea rbp, [rip + ui_st + 40]
    test esi, esi ; jnz .Lrb_cp
    cmp QWORD PTR [rbp + US_FB], 0 ; jne .Lrb_dr
    push rdi ; mov eax, NR_mmap ; xor edi, edi ; mov esi, UI_WIDTH*UI_HEIGHT*4 ; mov edx, PROT_READ|PROT_WRITE
    mov r10d, MAP_PRIVATE|MAP_ANONYMOUS ; mov r8, -1 ; xor r9d, r9d ; syscall ; mov [rbp + US_FB], rax ; pop rdi
.Lrb_dr: call .Ldraw_frame
.Lrb_cp:
    pop rdi ; pop rax ; imul eax, eax, UI_BAND_BYTES ; mov rsi, [rbp + US_FB] ; add rsi, rax
    mov ecx, UI_WIDTH ; rep movsd ; pop rbp ; ret

.globl ui_set_cue
ui_set_cue:
.Lset_li:
    and esi, 255 ; mov ecx, [r12 + UI_CATEGORY] ; shl ecx, 8 ; add ecx, esi ; mov [r12 + UI_CUR_PRESET], ecx
    mov eax, [r12 + UI_LIST_SCROLL] ; cmp esi, eax ; cmovl eax, esi
    lea ecx, [rax+7] ; cmp esi, ecx ; jle .Lsl_c ; lea eax, [rsi-7]
.Lsl_c: xor ecx, ecx ; mov edx, 248 ; call io_clamp ; mov [r12 + UI_LIST_SCROLL], eax ; ret

.Lset_cat:
    and eax, 15 ; mov [r12 + UI_CATEGORY], eax ; shl eax, 8 ; mov [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0 ; ret

.Lrow_hit: call .Ldiv_u ; cmp edx, r8d ; cmc ; ret

.Ldo_act:
    lea rcx, [rip + .Lact_jt] ; movzx edx, WORD PTR [rcx + rax*2] ; lea rcx, [rip + .La0] ; add rcx, rdx ; jmp rcx
.La0: add esi, [r12 + UI_CUR_PRESET] ; call .Lset_li ; jmp .La_y
.La1: mov eax, [r12 + UI_CATEGORY] ; add eax, esi ; call .Lset_cat ; jmp .La_y
.La2: xor DWORD PTR [r12 + UI_PLAYING], 1 ; jmp .La_y
.La3:
    mov eax, [r12 + UI_OCTAVE] ; add eax, esi ; cmp eax, 2 ; jl .La_n ; cmp eax, 6 ; jg .La_n
    mov [r12 + UI_OCTAVE], eax ; imul eax, esi, 12 ; add eax, [r12 + UI_NOTE] ; mov ecx, 24 ; mov edx, 96 ; call io_clamp
    mov [r12 + UI_NOTE], eax ; jmp .La_y
.La4: mov QWORD PTR [r12 + UI_MACROS], 0 ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1 ; jmp .La_y
.La5: inc DWORD PTR [r12 + UI_VOICING] ; and DWORD PTR [r12 + UI_VOICING], 3 ; jmp .La_y
.La6: mov DWORD PTR [r12 + UI_EXPORT_REQ], 1
.La_y: mov DWORD PTR [r12 + UI_NEED_REDRAW], 1 ; mov eax, 1 ; ret
.La_n: xor eax, eax ; ret
.La7: mov eax, r10d ; mov ecx, CAT_PITCH ; mov r8d, CAT_H ; call .Lrow_hit ; jc .La_n ; call .Lset_cat ; jmp .La_y
.La8: mov eax, r10d ; mov ecx, CUE_ROW_PITCH ; mov r8d, CUE_ROW_H ; call .Lrow_hit ; jc .La_n ; mov esi, eax ; add esi, [r12 + UI_LIST_SCROLL] ; call .Lset_li ; jmp .La_y
.La9:
    mov eax, r9d ; mov ecx, KNOB_DX ; mov r8d, 69 ; call .Lrow_hit ; jc .La_n ; cmp eax, 8 ; jae .La_n
    mov [r12 + UI_DRAG_KNOB], eax ; mov [r12 + UI_DRAG_START_Y], r14d
    movsx ecx, BYTE PTR [r12 + UI_MACROS + rax] ; mov [r12 + UI_DRAG_START_VAL], ecx ; jmp .La_y
.La10: mov eax, r9d ; mov ecx, VOICE_PITCH ; mov r8d, VOICE_W ; call .Lrow_hit ; jc .La_n ; mov [r12 + UI_VOICING], eax ; jmp .La_y
.La11:
    cmp r10d, BLACK_H ; jge .Lkw ; xor ebx, ebx
.Lkb_l: call .Lbk_geom ; mov r8d, r13d ; sub r8d, r15d ; cmp r8d, BLACK_W ; jb .Lkn_set ; inc ebx ; cmp ebx, 10 ; jb .Lkb_l
.Lkw: mov eax, r9d ; mov ecx, KEY_W ; call .Ldiv_u ; mov ecx, 7 ; call .Ldiv_u
    lea r8, [rip + .Ls_white_semi] ; movzx esi, BYTE PTR [r8 + rdx] ; call .Lkey_midi
.Lkn_set: xor edi, edi
.Lkn_go: mov esi, eax ; mov edx, 108 ; call perf_press ; jmp .La_y
.La12: call perf_rec_toggle ; jmp .La_y

.globl ui_click
ui_click:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov r12, rdi ; mov r13d, esi ; mov r14d, edx ; lea r11, [rip + .Lsc_bx] ; lea rbx, [rip + .Lhit_idx] ; xor ecx, ecx
.Lht_l:
    cmp ecx, N_HIT ; jae .Lck_no
    movzx eax, BYTE PTR [rbx + rcx]
    movzx r9d, WORD PTR [r11 + rax*2] ; sub r9d, r13d ; neg r9d
    movzx r10d, WORD PTR [r11 + 2*N_HB + rax*2] ; sub r10d, r14d ; neg r10d
    movzx edx, WORD PTR [r11 + 4*N_HB + rax*2] ; movzx r8d, WORD PTR [r11 + 6*N_HB + rax*2]
    cmp r9d, edx ; jae .Lht_n ; cmp r10d, r8d ; jb .Lht_hit
.Lht_n: inc ecx ; jmp .Lht_l
.Lht_hit: movzx eax, BYTE PTR [rbx + N_HIT + rcx] ; movsx esi, BYTE PTR [rbx + 2*N_HIT + rcx] ; call .Ldo_act ; jmp .Lck_r
.Lck_no: xor eax, eax
.Lck_r: pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

.globl ui_drag
ui_drag:
    mov r8d, [rdi + UI_DRAG_KNOB] ; cmp r8d, 7 ; ja .Ldn
    mov eax, [rdi + UI_DRAG_START_Y] ; sub eax, edx ; add eax, eax ; cdq ; mov ecx, 3 ; idiv ecx ; add eax, [rdi + UI_DRAG_START_VAL]
    mov ecx, -100 ; mov edx, 100 ; call io_clamp
    movsx ecx, BYTE PTR [rdi + UI_MACROS + r8] ; cmp eax, ecx ; je .Ldn
    mov [rdi + UI_MACROS + r8], al ; mov DWORD PTR [rdi + UI_MACROS_DIRTY], 1 ; mov DWORD PTR [rdi + UI_NEED_REDRAW], 1 ; mov eax, 1 ; ret
.Ldn: xor eax, eax ; ret

.globl ui_release
ui_release: mov DWORD PTR [rdi + UI_DRAG_KNOB], -1 ; xor eax, eax ; ret

.globl ui_key
ui_key:
    push r12 ; mov r12, rdi ; mov edi, esi ; lea r8, [rip + .Lkc_k] ; xor ecx, ecx
.Lk_l: cmp ecx, N_KC ; jae .Lkn ; cmp [r8 + rcx], sil ; je .Lk_h ; inc ecx ; jmp .Lk_l
.Lk_h:
    movzx eax, BYTE PTR [r8 + N_KC + rcx] ; test al, 0x80 ; jnz .Lk_cmd
    mov esi, eax ; xor eax, eax ; call .Lkey_midi ; call .Lkn_go ; jmp .Lkr
.Lk_cmd:
    and eax, 0x7F ; mov esi, eax ; and esi, 1 ; lea esi, [rsi*2 - 1] ; shr eax, 1 ; call .Ldo_act ; jmp .Lkr
.Lkn: xor eax, eax
.Lkr: pop r12 ; ret

.section .note.GNU-stack,"",@progbits
