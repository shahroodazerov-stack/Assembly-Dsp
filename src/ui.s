/* CELLULOID 86 — pure x86-64 software UI renderer.
 * 1280x800 pixels, rendered in 50 independent 16-row bands (81,920 B buffer).
 * No libc, no external graphics library. Pixel format: 0x00RRGGBB.
 * Uses the shared ABI in include/celluloid.inc and the generated font atlas
 * in src/font.s.
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ------------------------------------------------------------------ */
/* Palette                                                             */
/* ------------------------------------------------------------------ */
.equ C_INK,        0x070A0E
.equ C_INK2,       0x0B1016
.equ C_IVORY,      0xF3EBDD
.equ C_IVORY_DIM,  0xD8CEBE
.equ C_SECONDARY,  0xB3AA9C
.equ C_MUTED,      0x7C7D7C
.equ C_FAINT,      0x565B62
.equ C_GOLD,       0xE9B86B
.equ C_GOLD_LIGHT, 0xF7D79C
.equ C_GOLD_DEEP,  0xB48344
.equ C_ROSE,       0xDD8B73
.equ C_PANEL,      0x0D1218
.equ C_BORDER,     0x2A3038
.equ C_DARKTXT,    0x1C150B

/* ------------------------------------------------------------------ */
/* Layout constants (shared by renderer and hit-testing)               */
/* ------------------------------------------------------------------ */
.equ SIDEBAR_W,    288
.equ CAT_X,        14
.equ CAT_Y,        172
.equ CAT_PITCH,    32
.equ CAT_W,        260
.equ CAT_H,        29
.equ HERO_X,       320
.equ PLAY_X,       956
.equ PLAY_Y,       64
.equ PLAY_W,       168
.equ PLAY_H,       44
.equ PREV_CX,      1160
.equ NEXT_CX,      1212
.equ CTRL_CY,      86
.equ CTRL_R,       20
.equ CUE_X,        956
.equ CUE_Y,        150
.equ CUE_W,        300
.equ CUE_H,        474
.equ CUE_ROW_X,    964
.equ CUE_ROW_Y,    160
.equ CUE_ROW_W,    284
.equ CUE_ROW_H,    52
.equ CUE_ROW_PITCH, 57
.equ VIS_X,        320
.equ VIS_Y,        292
.equ VIS_W,        610
.equ VIS_H,        194
.equ KNOB_X0,      358
.equ KNOB_DX,      76
.equ KNOB_CY,      581
.equ KBD_X,        320
.equ KBD_Y,        660
.equ KBD_W,        936
.equ KBD_H,        128
.equ KEY_X0,       490
.equ KEY_Y0,       676
.equ KEY_W,        54
.equ KEY_H,        96
.equ BLACK_W,      34
.equ BLACK_H,      61
.equ OCT_M_CX,     354
.equ OCT_P_CX,     452
.equ OCT_CY,       716
.equ OCT_R,        14

/* UI internal font ids */
.equ FONT_DISPLAY, 0
.equ FONT_ITALIC,  1
.equ FONT_UI,      2
.equ FONT_LABEL,   3
.equ FONT_CUE,     4

/* ------------------------------------------------------------------ */
/* Read-only data                                                      */
/* ------------------------------------------------------------------ */
.section .rodata
.balign 16
.Labsmask:  .long 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
.Lf_half:   .float 0.5, 0.0, 0.0, 0.0
.Lf_zero:   .float 0.0, 0.0, 0.0, 0.0
.Lf_one:    .float 1.0, 0.0, 0.0, 0.0
.balign 4
.Lf_0_9:    .float 0.9
.Lf_1_2:    .float 1.2
.Lf_1_5:    .float 1.5
.Lf_1_6:    .float 1.6
.Lf_1_7:    .float 1.7
.Lf_1_9:    .float 1.9
.Lf_2_0:    .float 2.0
.Lf_2_1:    .float 2.1
.Lf_2_2:    .float 2.2
.Lf_2_5:    .float 2.5
.Lf_2_8:    .float 2.8
.Lf_5_0:    .float 5.0
.Lf_12_0:   .float 12.0
.Lf_25_5:   .float 25.5
.Lf_3_0:    .float 3.0
.Lf_6_0:    .float 6.0
.Lf_14_5:   .float 14.5
.Lf_15_5:   .float 15.5
.Lf_16_0:   .float 16.0
.Lf_20_0:   .float 20.0
.Lf_21_0:   .float 21.0

/* 16 curated feel accents */
.globl ui_accents
ui_accents:
    .long 0xE8B566, 0xD4525A, 0x7E9BBF, 0xE59A9B
    .long 0xD2A060, 0xD7D68A, 0xC98352, 0xA8B36B
    .long 0xC46A78, 0x6FA3A6, 0x8C9BAD, 0xE26448
    .long 0xC29BD6, 0xE8B27F, 0xCDA857, 0xEBD3A0

/* Knob labels */
.Lknob_ptrs:
    .quad .Lk_warmth, .Lk_air, .Lk_grit, .Lk_width
    .quad .Lk_motion, .Lk_tension, .Lk_space, .Lk_bloom
.Lk_warmth:  .asciz "WARMTH"
.Lk_air:     .asciz "AIR"
.Lk_grit:    .asciz "GRIT"
.Lk_width:   .asciz "WIDTH"
.Lk_motion:  .asciz "MOTION"
.Lk_tension: .asciz "TENSION"
.Lk_space:   .asciz "SPACE"
.Lk_bloom:   .asciz "BLOOM"

.Ls_brand:      .asciz "Celluloid"
.Ls_86:         .asciz "86"
.Ls_tagline:    .asciz "/ FEEL-FIRST FILM SYNTH"
.Ls_feelib:     .asciz "FEEL LIBRARY"
.Ls_16feels:    .asciz "16 FEELS"
.Ls_scoreeng:   .asciz "SCORE ENGINE"
.Ls_engineinfo: .asciz "48 kHz  /  16 voices  /  SSE2"
.Ls_cues4096:   .asciz "4096 CUES"
.Ls_live:       .asciz "LIVE AUDIO"
.Ls_offline:    .asciz "WAV EXPORT READY"
.Ls_pure:       .asciz "PURE x86-64 ASSEMBLY"
.Ls_zero:       .asciz "ZERO LIBC  /  48 kHz  /  4096 CUES"
.Ls_edition:    .asciz "v1.0  /  SCORE EDITION"
.Ls_feel:       .asciz "FEEL "
.Ls_slash:      .asciz " / "
.Ls_cue:        .asciz "CUE "
.Ls_cueof:      .asciz " / 256"
.Ls_audition:   .asciz "AUDITION"
.Ls_playing:    .asciz "NOW PLAYING"
.Ls_space:      .asciz "SPACE"
.Ls_sigreel:    .asciz "SIGNAL REEL"
.Ls_stereo:     .asciz "TRUE STEREO"
.Ls_sse:        .asciz "48 kHz / SSE2"
.Ls_reel:       .asciz "REEL "
.Ls_scene:      .asciz "  /  SCENE "
.Ls_tcprefix:   .asciz "  /  00:"
.Ls_timbre:     .asciz "TIMBRE DNA"
.Ls_macros:     .asciz "8 MACROS  /  PRESET PROFILE"
.Ls_cueshead:   .asciz "CUES IN THIS FEEL"
.Ls_playsurf:   .asciz "PLAY SURFACE"
.Ls_octave:     .asciz "OCTAVE"
.Ls_zx:         .asciz "Z / X  CHANGE OCTAVE"
.Ls_ak:         .asciz "A-K  PLAY NOTES"
.Ls_c:          .asciz "C"
.Ls_ellipsis:   .asciz "..."
.Ls_dotdot:     .asciz "..."
.Ls_arrow_l:    .asciz "\xe2\x86\x90"
.Ls_arrow_r:    .asciz "\xe2\x86\x92"
.Ls_minus:      .asciz "-"
.Ls_plus:       .asciz "+"
.Ls_dash:       .asciz "  /  "
.Ls_dot:        .asciz "  \xc2\xb7  "
.Ls_shortdash:  .asciz " / "
.Ls_C4:         .asciz "C"
.Ls_white_semi: .byte 0,2,4,5,7,9,11
.Ls_black_semi: .byte 1,3,6,8,10
.Ls_black_pos:  .byte 0,1,3,4,5
.Ls_digits:     .ascii "0123456789"
/* ASCII keysym -> semitone offset relative to C; 255 = not a note key */
ui_keymap:
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,0,255,255,4,3,5,7,9,255,11,12,255,255,255,255
    .byte 255,255,255,2,6,10,255,1,255,8,255,255,255,255,255,255
    .byte 255,0,255,255,4,3,5,7,9,255,11,12,255,255,255,255
    .byte 255,255,255,2,6,10,255,1,255,8,255,255,255,255,255,255

/* Knob unit-circle table: 240 steps (1.5 deg), pairs of signed short (cos,sin) * 4096.
 * 0 deg points right, 90 deg points down.  135 deg = index 90, 405 deg = index 30.
 */
.balign 16
.globl ui_sin_tab
ui_sin_tab:
    .short 4096,0,4095,107,4090,214,4083,321,4074,428,4061,535,4046,641,4027,746
    .short 4006,852,3983,956,3956,1060,3927,1163,3896,1266,3861,1367,3824,1468,3784,1567
    .short 3742,1666,3697,1763,3650,1860,3600,1954,3547,2048,3492,2140,3435,2231,3376,2320
    .short 3314,2408,3252,2494,3186,2580,3119,2664,3050,2747,2978,2828,2905,2907,2831,2984
    .short 2755,3060,2678,3134,2599,3207,2519,3277,2438,3346,2355,3413,2272,3477,2187,3540
    .short 2101,3601,2014,3659,1927,3716,1838,3770,1749,3822,1660,3872,1569,3919,1478,3964
    .short 1386,4006,1294,4046,1202,4083,1109,4118,1016,4150,923,4179,829,4206,736,4229
    .short 642,4250,548,4268,454,4283,360,4295,267,4303,173,4309,79,4312,0,4313
    .short -79,4312,-173,4309,-267,4303,-360,4295,-454,4283,-548,4268,-642,4250,-736,4229
    .short -829,4206,-923,4179,-1016,4150,-1109,4118,-1202,4083,-1294,4046,-1386,4006,-1478,3964
    .short -1569,3919,-1660,3872,-1749,3822,-1838,3770,-1927,3716,-2014,3659,-2101,3601,-2187,3540
    .short -2272,3477,-2355,3413,-2438,3346,-2519,3277,-2599,3207,-2678,3134,-2755,3060,-2831,2984
    .short -2905,2907,-2978,2828,-3050,2747,-3119,2664,-3186,2580,-3252,2494,-3314,2408,-3376,2320
    .short -3435,2231,-3492,2140,-3547,2048,-3600,1954,-3650,1860,-3697,1763,-3742,1666,-3784,1567
    .short -3824,1468,-3861,1367,-3896,1266,-3927,1163,-3956,1060,-3983,956,-4006,852,-4027,746
    .short -4046,641,-4061,535,-4074,428,-4083,321,-4090,214,-4095,107,-4096,0,-4095,-107
    .short -4090,-214,-4083,-321,-4074,-428,-4061,-535,-4046,-641,-4027,-746,-4006,-852,-3983,-956
    .short -3956,-1060,-3927,-1163,-3896,-1266,-3861,-1367,-3824,-1468,-3784,-1567,-3742,-1666,-3697,-1763
    .short -3650,-1860,-3600,-1954,-3547,-2048,-3492,-2140,-3435,-2231,-3376,-2320,-3314,-2408,-3252,-2494
    .short -3186,-2580,-3119,-2664,-3050,-2747,-2978,-2828,-2905,-2907,-2831,-2984,-2755,-3060,-2678,-3134
    .short -2599,-3207,-2519,-3277,-2438,-3346,-2355,-3413,-2272,-3477,-2187,-3540,-2101,-3601,-2014,-3659
    .short -1927,-3716,-1838,-3770,-1749,-3822,-1660,-3872,-1569,-3919,-1478,-3964,-1386,-4006,-1294,-4046
    .short -1202,-4083,-1109,-4118,-1016,-4150,-923,-4179,-829,-4206,-736,-4229,-642,-4250,-548,-4268
    .short -454,-4283,-360,-4295,-267,-4303,-173,-4309,-79,-4312,0,-4313,79,-4312,173,-4309
    .short 267,-4303,360,-4295,454,-4283,548,-4268,642,-4250,736,-4229,829,-4206,923,-4179
    .short 1016,-4150,1109,-4118,1202,-4083,1294,-4046,1386,-4006,1478,-3964,1569,-3919,1660,-3872
    .short 1749,-3822,1838,-3770,1927,-3716,2014,-3659,2101,-3601,2187,-3540,2272,-3477,2355,-3413
    .short 2438,-3346,2519,-3277,2599,-3207,2678,-3134,2755,-3060,2831,-2984,2905,-2907,2978,-2828
    .short 3050,-2747,3119,-2664,3186,-2580,3252,-2494,3314,-2408,3376,-2320,3435,-2231,3492,-2140
    .short 3547,-2048,3600,-1954,3650,-1860,3697,-1763,3742,-1666,3784,-1567,3824,-1468,3861,-1367
    .short 3896,-1266,3927,-1163,3956,-1060,3983,-956,4006,-852,4027,-746,4046,-641,4061,-535
    .short 4074,-428,4083,-321,4090,-214,4095,-107

/* ------------------------------------------------------------------ */
/* BSS                                                                 */
/* ------------------------------------------------------------------ */
.section .bss
.balign 16
ui_fb:       .quad 0
ui_ctxp:     .quad 0
ui_y0:       .long 0
ui_y1:       .long 0
ui_gcol1:    .long 0
ui_gcol2:    .long 0
ui_gorigy:   .long 0
ui_gorigh:   .space 4
ui_num_tmp:  .space 32
ui_fmt1:     .space 512
ui_fmt2:     .space 512
ui_fmt3:     .space 512
ui_wrap_buf: .space 256
ui_tmp_str:  .space 512

/* ================================================================== */
/* TEXT and low-level drawing primitives                               */
/* ================================================================== */
.section .text

/* ------------------------------------------------------------------ */
/* ui_px(edi=x, esi=y, edx=color, ecx=alpha 0..255)                    */
/* Blend one pixel.  Clips against the screen and the active band.     */
/* ------------------------------------------------------------------ */
ui_px:
    cmp edi, 0
    jl .Lpx_ret
    cmp edi, UI_WIDTH
    jge .Lpx_ret
    mov eax, DWORD PTR [rip + ui_y0]
    cmp esi, eax
    jl .Lpx_ret
    mov eax, DWORD PTR [rip + ui_y1]
    cmp esi, eax
    jge .Lpx_ret
    test ecx, ecx
    jle .Lpx_ret
    cmp ecx, 255
    jle .Lpx_aok
    mov ecx, 255
.Lpx_aok:
    mov r8, QWORD PTR [rip + ui_fb]
    sub esi, DWORD PTR [rip + ui_y0]
    imul esi, esi, 5120
    movsxd rdi, edi
    add r8, rsi
    lea r8, [r8 + rdi*4]
    cmp ecx, 255
    jne .Lpx_blend
    mov DWORD PTR [r8], edx
.Lpx_ret:
    ret
.Lpx_blend:
    push rbx
    push r10
    push r11
    mov ebx, DWORD PTR [r8]
    mov r9d, 255
    sub r9d, ecx
    /* red */
    mov r10d, edx
    shr r10d, 16
    and r10d, 255
    imul r10d, ecx
    mov r11d, ebx
    shr r11d, 16
    and r11d, 255
    imul r11d, r9d
    add r10d, r11d
    add r10d, 128
    imul r10d, r10d, 257
    shr r10d, 16
    shl r10d, 16
    /* green */
    mov eax, edx
    shr eax, 8
    and eax, 255
    imul eax, ecx
    mov r11d, ebx
    shr r11d, 8
    and r11d, 255
    imul r11d, r9d
    add eax, r11d
    add eax, 128
    imul eax, eax, 257
    shr eax, 16
    shl eax, 8
    or r10d, eax
    /* blue */
    mov eax, edx
    and eax, 255
    imul eax, ecx
    mov r11d, ebx
    and r11d, 255
    imul r11d, r9d
    add eax, r11d
    add eax, 128
    imul eax, eax, 257
    shr eax, 16
    or r10d, eax
    mov DWORD PTR [r8], r10d
    pop r11
    pop r10
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* ui_lerp_color(edi=c1, esi=c2, edx=t 0..255) -> eax                  */
/* ------------------------------------------------------------------ */
ui_lerp_color:
    mov r8d, edi
    shr r8d, 16
    and r8d, 255
    mov ecx, esi
    shr ecx, 16
    and ecx, 255
    sub ecx, r8d
    imul ecx, edx
    sar ecx, 8
    add r8d, ecx
    shl r8d, 16
    mov r9d, edi
    shr r9d, 8
    and r9d, 255
    mov ecx, esi
    shr ecx, 8
    and ecx, 255
    sub ecx, r9d
    imul ecx, edx
    sar ecx, 8
    add r9d, ecx
    shl r9d, 8
    or r8d, r9d
    mov r9d, edi
    and r9d, 255
    mov ecx, esi
    and ecx, 255
    sub ecx, r9d
    imul ecx, edx
    sar ecx, 8
    add r9d, ecx
    or r8d, r9d
    mov eax, r8d
    ret

/* ------------------------------------------------------------------ */
/* ui_fill_rect(edi=x0, esi=y0, edx=x1, ecx=y1, r8d=color, r9d=alpha)  */
/* x1/y1 exclusive.                                                    */
/* ------------------------------------------------------------------ */
.globl ui_fill_rect
ui_fill_rect:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi
    mov r13d, edx
    mov r14d, esi
    mov r15d, ecx
    mov ebx, r8d
    mov ebp, r9d
    test ebp, ebp
    jle .Lfr_done
    cmp r12d, 0
    jge .Lfr_x0ok
    xor r12d, r12d
.Lfr_x0ok:
    cmp r13d, UI_WIDTH
    jle .Lfr_x1ok
    mov r13d, UI_WIDTH
.Lfr_x1ok:
    mov eax, DWORD PTR [rip + ui_y0]
    cmp r14d, eax
    jge .Lfr_y0ok
    mov r14d, eax
.Lfr_y0ok:
    mov eax, DWORD PTR [rip + ui_y1]
    cmp r15d, eax
    jle .Lfr_y1ok
    mov r15d, eax
.Lfr_y1ok:
    cmp r12d, r13d
    jge .Lfr_done
    cmp r14d, r15d
    jge .Lfr_done
    cmp ebp, 255
    jl .Lfr_alpha_loop
    /* opaque fast path with rep stosd */
    mov r10d, r13d
    sub r10d, r12d
    mov rsi, QWORD PTR [rip + ui_fb]
    mov eax, r14d
    sub eax, DWORD PTR [rip + ui_y0]
    imul eax, eax, 5120
    movsxd rdx, r12d
    add rsi, rax
    lea rsi, [rsi + rdx*4]
    mov eax, ebx
.Lfr_row:
    mov rdi, rsi
    mov ecx, r10d
    rep stosd
    add rsi, 5120
    inc r14d
    cmp r14d, r15d
    jl .Lfr_row
    jmp .Lfr_done
.Lfr_alpha_loop:
    mov r10d, r12d
.Lfr_col:
    mov edi, r10d
    mov esi, r14d
    mov edx, ebx
    mov ecx, ebp
    call ui_px
    inc r10d
    cmp r10d, r13d
    jl .Lfr_col
    inc r14d
    cmp r14d, r15d
    jl .Lfr_alpha_loop
.Lfr_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* ui_rrect(edi=x, esi=y, edx=w, ecx=h, r8d=rad, r9d=color, r10d=alpha)*/
/* Antialiased rounded rectangle, solid color.                         */
/* ------------------------------------------------------------------ */
.globl ui_rrect
ui_rrect:
    cmp r8d, 0
    jg .Lrr_go
    /* tail-call flat fill */
    mov eax, r10d
    mov r10d, r9d
    mov r9d, eax
    mov eax, edi
    add edx, edi
    add ecx, esi
    mov edi, eax
    jmp ui_fill_rect
.Lrr_go:
    test edx, edx
    jle .Lrr_early
    test ecx, ecx
    jle .Lrr_early
    test r10d, r10d
    jle .Lrr_early
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov ebx, r9d                    /* color */
    mov ebp, r10d                   /* alpha */
    /* clipped pixel bounds */
    lea eax, [rdi + rdx]
    mov r12d, edi
    mov r14d, eax
    cmp r12d, 0
    jge .Lrr_x0
    xor r12d, r12d
.Lrr_x0:
    cmp r14d, UI_WIDTH
    jle .Lrr_x1
    mov r14d, UI_WIDTH
.Lrr_x1:
    lea eax, [rsi + rcx]
    mov r13d, esi
    mov r15d, eax
    mov eax, DWORD PTR [rip + ui_y0]
    cmp r13d, eax
    jge .Lrr_y0
    mov r13d, eax
.Lrr_y0:
    mov eax, DWORD PTR [rip + ui_y1]
    cmp r15d, eax
    jle .Lrr_y1
    mov r15d, eax
.Lrr_y1:
    cmp r12d, r14d
    jge .Lrr_exit
    cmp r13d, r15d
    jge .Lrr_exit
    /* SDF float constants: xmm4=cx xmm5=hw-r xmm6=cy xmm7=hh-r xmm8=r
       xmm9=0.5 xmm10=0.0 xmm11=1.0 */
    cvtsi2ss xmm4, edi
    cvtsi2ss xmm0, edx
    mulss xmm0, DWORD PTR [rip + .Lf_half]
    addss xmm4, xmm0
    cvtsi2ss xmm6, esi
    cvtsi2ss xmm0, ecx
    mulss xmm0, DWORD PTR [rip + .Lf_half]
    addss xmm6, xmm0
    cvtsi2ss xmm8, r8d
    cvtsi2ss xmm5, edx
    mulss xmm5, DWORD PTR [rip + .Lf_half]
    subss xmm5, xmm8
    cvtsi2ss xmm7, ecx
    mulss xmm7, DWORD PTR [rip + .Lf_half]
    subss xmm7, xmm8
    movss xmm9, DWORD PTR [rip + .Lf_half]
    movss xmm10, DWORD PTR [rip + .Lf_zero]
    movss xmm11, DWORD PTR [rip + .Lf_one]
.Lrr_row:
    mov r10d, r12d
    cvtsi2ss xmm1, r13d
    addss xmm1, xmm9
    subss xmm1, xmm6
    andps xmm1, XMMWORD PTR [rip + .Labsmask]
    subss xmm1, xmm7
.Lrr_col:
    cvtsi2ss xmm0, r10d
    addss xmm0, xmm9
    subss xmm0, xmm4
    andps xmm0, XMMWORD PTR [rip + .Labsmask]
    subss xmm0, xmm5
    movaps xmm2, xmm0
    maxss xmm2, xmm10
    movaps xmm3, xmm1
    maxss xmm3, xmm10
    mulss xmm2, xmm2
    mulss xmm3, xmm3
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    maxss xmm0, xmm1
    minss xmm0, xmm10
    addss xmm2, xmm0
    subss xmm2, xmm8
    movaps xmm0, xmm9
    subss xmm0, xmm2
    maxss xmm0, xmm10
    minss xmm0, xmm11
    cvtsi2ss xmm3, ebp
    mulss xmm0, xmm3
    cvtss2si eax, xmm0
    test eax, eax
    jle .Lrr_skip
    mov edi, r10d
    mov esi, r13d
    mov edx, ebx
    mov ecx, eax
    call ui_px
.Lrr_skip:
    inc r10d
    cmp r10d, r14d
    jl .Lrr_col
    inc r13d
    cmp r13d, r15d
    jl .Lrr_row
.Lrr_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.Lrr_early:
    ret

/* ------------------------------------------------------------------ */
/* ui_rrect_grad(edi=x, esi=y, edx=w, ecx=h, r8d=rad, r9d=alpha)       */
/* Vertical gradient using ui_gcol1 (top) -> ui_gcol2 (bottom).        */
/* ------------------------------------------------------------------ */
.globl ui_rrect_grad
ui_rrect_grad:
    test edx, edx
    jle .Lrg_early
    test ecx, ecx
    jle .Lrg_early
    test r9d, r9d
    jle .Lrg_early
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov ebp, r9d                    /* alpha */
    mov DWORD PTR [rip + ui_gorigy], esi
    mov DWORD PTR [rip + ui_gorigh], ecx
    test ecx, ecx
    jnz .Lrg_hok
    mov DWORD PTR [rip + ui_gorigh], 1
.Lrg_hok:
    lea eax, [rdi + rdx]
    mov r12d, edi
    mov r14d, eax
    cmp r12d, 0
    jge .Lrg_x0
    xor r12d, r12d
.Lrg_x0:
    cmp r14d, UI_WIDTH
    jle .Lrg_x1
    mov r14d, UI_WIDTH
.Lrg_x1:
    lea eax, [rsi + rcx]
    mov r13d, esi
    mov r15d, eax
    mov eax, DWORD PTR [rip + ui_y0]
    cmp r13d, eax
    jge .Lrg_y0
    mov r13d, eax
.Lrg_y0:
    mov eax, DWORD PTR [rip + ui_y1]
    cmp r15d, eax
    jle .Lrg_y1
    mov r15d, eax
.Lrg_y1:
    cmp r12d, r14d
    jge .Lrg_exit
    cmp r13d, r15d
    jge .Lrg_exit
    cvtsi2ss xmm4, edi
    cvtsi2ss xmm0, edx
    mulss xmm0, DWORD PTR [rip + .Lf_half]
    addss xmm4, xmm0
    cvtsi2ss xmm6, esi
    cvtsi2ss xmm0, ecx
    mulss xmm0, DWORD PTR [rip + .Lf_half]
    addss xmm6, xmm0
    cvtsi2ss xmm8, r8d
    cvtsi2ss xmm5, edx
    mulss xmm5, DWORD PTR [rip + .Lf_half]
    subss xmm5, xmm8
    cvtsi2ss xmm7, ecx
    mulss xmm7, DWORD PTR [rip + .Lf_half]
    subss xmm7, xmm8
    movss xmm9, DWORD PTR [rip + .Lf_half]
    movss xmm10, DWORD PTR [rip + .Lf_zero]
    movss xmm11, DWORD PTR [rip + .Lf_one]
.Lrg_row:
    /* row color */
    mov eax, r13d
    sub eax, DWORD PTR [rip + ui_gorigy]
    imul eax, eax, 255
    xor edx, edx
    div DWORD PTR [rip + ui_gorigh]
    cmp eax, 255
    jle .Lrg_tok
    mov eax, 255
.Lrg_tok:
    mov edx, eax
    mov edi, DWORD PTR [rip + ui_gcol1]
    mov esi, DWORD PTR [rip + ui_gcol2]
    call ui_lerp_color
    mov ebx, eax                    /* row color */
    mov r10d, r12d
    cvtsi2ss xmm1, r13d
    addss xmm1, xmm9
    subss xmm1, xmm6
    andps xmm1, XMMWORD PTR [rip + .Labsmask]
    subss xmm1, xmm7
.Lrg_col:
    cvtsi2ss xmm0, r10d
    addss xmm0, xmm9
    subss xmm0, xmm4
    andps xmm0, XMMWORD PTR [rip + .Labsmask]
    subss xmm0, xmm5
    movaps xmm2, xmm0
    maxss xmm2, xmm10
    movaps xmm3, xmm1
    maxss xmm3, xmm10
    mulss xmm2, xmm2
    mulss xmm3, xmm3
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    maxss xmm0, xmm1
    minss xmm0, xmm10
    addss xmm2, xmm0
    subss xmm2, xmm8
    movaps xmm0, xmm9
    subss xmm0, xmm2
    maxss xmm0, xmm10
    minss xmm0, xmm11
    cvtsi2ss xmm3, ebp
    mulss xmm0, xmm3
    cvtss2si eax, xmm0
    test eax, eax
    jle .Lrg_skip
    mov edi, r10d
    mov esi, r13d
    mov edx, ebx
    mov ecx, eax
    call ui_px
.Lrg_skip:
    inc r10d
    cmp r10d, r14d
    jl .Lrg_col
    inc r13d
    cmp r13d, r15d
    jl .Lrg_row
.Lrg_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.Lrg_early:
    ret

/* ------------------------------------------------------------------ */
/* ui_rrect_stroke(edi=x,esi=y,edx=w,ecx=h,r8d=rad,r9d=color,r10d=alpha)*/
/* 1px antialiased inner stroke of a rounded rectangle.                 */
/* ------------------------------------------------------------------ */
.globl ui_rrect_stroke
ui_rrect_stroke:
    test edx, edx
    jle .Lrs_early
    test ecx, ecx
    jle .Lrs_early
    test r10d, r10d
    jle .Lrs_early
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov ebx, r9d
    mov ebp, r10d
    lea eax, [rdi + rdx]
    mov r12d, edi
    mov r14d, eax
    cmp r12d, 0
    jge .Lrs_x0
    xor r12d, r12d
.Lrs_x0:
    cmp r14d, UI_WIDTH
    jle .Lrs_x1
    mov r14d, UI_WIDTH
.Lrs_x1:
    lea eax, [rsi + rcx]
    mov r13d, esi
    mov r15d, eax
    mov eax, DWORD PTR [rip + ui_y0]
    cmp r13d, eax
    jge .Lrs_y0
    mov r13d, eax
.Lrs_y0:
    mov eax, DWORD PTR [rip + ui_y1]
    cmp r15d, eax
    jle .Lrs_y1
    mov r15d, eax
.Lrs_y1:
    cmp r12d, r14d
    jge .Lrs_exit
    cmp r13d, r15d
    jge .Lrs_exit
    cvtsi2ss xmm4, edi
    cvtsi2ss xmm0, edx
    mulss xmm0, DWORD PTR [rip + .Lf_half]
    addss xmm4, xmm0
    cvtsi2ss xmm6, esi
    cvtsi2ss xmm0, ecx
    mulss xmm0, DWORD PTR [rip + .Lf_half]
    addss xmm6, xmm0
    cvtsi2ss xmm8, r8d
    cvtsi2ss xmm5, edx
    mulss xmm5, DWORD PTR [rip + .Lf_half]
    subss xmm5, xmm8
    cvtsi2ss xmm7, ecx
    mulss xmm7, DWORD PTR [rip + .Lf_half]
    subss xmm7, xmm8
    movss xmm9, DWORD PTR [rip + .Lf_half]
    movss xmm10, DWORD PTR [rip + .Lf_zero]
    movss xmm11, DWORD PTR [rip + .Lf_one]
.Lrs_row:
    mov r10d, r12d
    cvtsi2ss xmm1, r13d
    addss xmm1, xmm9
    subss xmm1, xmm6
    andps xmm1, XMMWORD PTR [rip + .Labsmask]
    subss xmm1, xmm7
.Lrs_col:
    cvtsi2ss xmm0, r10d
    addss xmm0, xmm9
    subss xmm0, xmm4
    andps xmm0, XMMWORD PTR [rip + .Labsmask]
    subss xmm0, xmm5
    movaps xmm2, xmm0
    maxss xmm2, xmm10
    movaps xmm3, xmm1
    maxss xmm3, xmm10
    mulss xmm2, xmm2
    mulss xmm3, xmm3
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    maxss xmm0, xmm1
    minss xmm0, xmm10
    addss xmm2, xmm0
    subss xmm2, xmm8
    /* stroke coverage = clamp(0.5 - abs(d + 0.5), 0, 1) */
    addss xmm2, xmm9
    andps xmm2, XMMWORD PTR [rip + .Labsmask]
    movaps xmm0, xmm9
    subss xmm0, xmm2
    maxss xmm0, xmm10
    minss xmm0, xmm11
    cvtsi2ss xmm3, ebp
    mulss xmm0, xmm3
    cvtss2si eax, xmm0
    test eax, eax
    jle .Lrs_skip
    mov edi, r10d
    mov esi, r13d
    mov edx, ebx
    mov ecx, eax
    call ui_px
.Lrs_skip:
    inc r10d
    cmp r10d, r14d
    jl .Lrs_col
    inc r13d
    cmp r13d, r15d
    jl .Lrs_row
.Lrs_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.Lrs_early:
    ret

/* ------------------------------------------------------------------ */
/* ui_disc(edi=cx, esi=cy, xmm0=radius, r8d=color, r9d=alpha)          */
/* Antialiased filled circle.  Preserves xmm14, xmm15.                 */
/* ------------------------------------------------------------------ */
.globl ui_disc
ui_disc:
    test r9d, r9d
    jle .Ldc_early
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov ebx, r8d
    mov ebp, r9d
    /* ext = trunc(radius) + 2 */
    cvttss2si eax, xmm0
    add eax, 2
    mov r10d, edi
    sub r10d, eax
    mov r11d, edi
    add r11d, eax
    inc r11d
    mov r12d, r10d
    mov r14d, r11d
    cmp r12d, 0
    jge .Ldc_x0
    xor r12d, r12d
.Ldc_x0:
    cmp r14d, UI_WIDTH
    jle .Ldc_x1
    mov r14d, UI_WIDTH
.Ldc_x1:
    mov r10d, esi
    sub r10d, eax
    mov r11d, esi
    add r11d, eax
    inc r11d
    mov r13d, r10d
    mov r15d, r11d
    mov r10d, DWORD PTR [rip + ui_y0]
    cmp r13d, r10d
    jge .Ldc_y0
    mov r13d, r10d
.Ldc_y0:
    mov r10d, DWORD PTR [rip + ui_y1]
    cmp r15d, r10d
    jle .Ldc_y1
    mov r15d, r10d
.Ldc_y1:
    cmp r12d, r14d
    jge .Ldc_exit
    cmp r13d, r15d
    jge .Ldc_exit
    movaps xmm8, xmm0                /* radius */
    cvtsi2ss xmm4, edi
    cvtsi2ss xmm5, esi
    movss xmm9, DWORD PTR [rip + .Lf_half]
    movss xmm10, DWORD PTR [rip + .Lf_zero]
    movss xmm11, DWORD PTR [rip + .Lf_one]
.Ldc_row:
    mov r10d, r12d
    cvtsi2ss xmm1, r13d
    addss xmm1, xmm9
    subss xmm1, xmm5
.Ldc_col:
    cvtsi2ss xmm0, r10d
    addss xmm0, xmm9
    subss xmm0, xmm4
    movaps xmm2, xmm0
    mulss xmm2, xmm2
    movaps xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    subss xmm2, xmm8
    movaps xmm0, xmm9
    subss xmm0, xmm2
    maxss xmm0, xmm10
    minss xmm0, xmm11
    cvtsi2ss xmm3, ebp
    mulss xmm0, xmm3
    cvtss2si eax, xmm0
    test eax, eax
    jle .Ldc_skip
    mov edi, r10d
    mov esi, r13d
    mov edx, ebx
    mov ecx, eax
    call ui_px
.Ldc_skip:
    inc r10d
    cmp r10d, r14d
    jl .Ldc_col
    inc r13d
    cmp r13d, r15d
    jl .Ldc_row
.Ldc_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.Ldc_early:
    ret

/* ------------------------------------------------------------------ */
/* ui_glow(edi=cx, esi=cy, edx=rx, ecx=ry, r8d=color, r9d=alpha)       */
/* Soft elliptical glow: alpha * (1 - r^2)^2.                          */
/* ------------------------------------------------------------------ */
.globl ui_glow
ui_glow:
    test edx, edx
    jle .Lgl_early
    test ecx, ecx
    jle .Lgl_early
    test r9d, r9d
    jle .Lgl_early
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov ebx, r8d
    mov ebp, r9d
    mov r10d, edi
    sub r10d, edx
    mov r11d, edi
    add r11d, edx
    inc r11d
    mov r12d, r10d
    mov r14d, r11d
    cmp r12d, 0
    jge .Lgl_x0
    xor r12d, r12d
.Lgl_x0:
    cmp r14d, UI_WIDTH
    jle .Lgl_x1
    mov r14d, UI_WIDTH
.Lgl_x1:
    mov r10d, esi
    sub r10d, ecx
    mov r11d, esi
    add r11d, ecx
    inc r11d
    mov r13d, r10d
    mov r15d, r11d
    mov r10d, DWORD PTR [rip + ui_y0]
    cmp r13d, r10d
    jge .Lgl_y0
    mov r13d, r10d
.Lgl_y0:
    mov r10d, DWORD PTR [rip + ui_y1]
    cmp r15d, r10d
    jle .Lgl_y1
    mov r15d, r10d
.Lgl_y1:
    cmp r12d, r14d
    jge .Lgl_exit
    cmp r13d, r15d
    jge .Lgl_exit
    cvtsi2ss xmm4, edi
    cvtsi2ss xmm5, esi
    cvtsi2ss xmm0, edx
    movss xmm6, DWORD PTR [rip + .Lf_one]
    divss xmm6, xmm0                /* inv rx */
    cvtsi2ss xmm0, ecx
    movss xmm7, DWORD PTR [rip + .Lf_one]
    divss xmm7, xmm0                /* inv ry */
    movss xmm8, DWORD PTR [rip + .Lf_half]
    movss xmm9, DWORD PTR [rip + .Lf_zero]
    movss xmm10, DWORD PTR [rip + .Lf_one]
.Lgl_row:
    mov r10d, r12d
    cvtsi2ss xmm1, r13d
    addss xmm1, xmm8
    subss xmm1, xmm5
    mulss xmm1, xmm7
.Lgl_col:
    cvtsi2ss xmm0, r10d
    addss xmm0, xmm8
    subss xmm0, xmm4
    mulss xmm0, xmm6
    movaps xmm2, xmm0
    mulss xmm2, xmm2
    movaps xmm3, xmm1
    mulss xmm3, xmm3
    addss xmm2, xmm3                /* d2 */
    movss xmm0, DWORD PTR [rip + .Lf_one]
    subss xmm0, xmm2
    maxss xmm0, xmm9
    mulss xmm0, xmm0
    cvtsi2ss xmm3, ebp
    mulss xmm0, xmm3
    cvtss2si eax, xmm0
    test eax, eax
    jle .Lgl_skip
    mov edi, r10d
    mov esi, r13d
    mov edx, ebx
    mov ecx, eax
    call ui_px
.Lgl_skip:
    inc r10d
    cmp r10d, r14d
    jl .Lgl_col
    inc r13d
    cmp r13d, r15d
    jl .Lgl_row
.Lgl_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.Lgl_early:
    ret

/* ------------------------------------------------------------------ */
/* ui_arc(edi=cx, esi=cy, edx=start_idx, ecx=end_idx, r8d=radius_px,   */
/*        r9d=color, r10d=alpha, xmm0=dot_radius)                      */
/* Draws overlapping dots along the sin table.  Indices 0..270.         */
/* ------------------------------------------------------------------ */
.globl ui_arc
ui_arc:
    cmp edx, ecx
    jg .Lar_early
    test r10d, r10d
    jle .Lar_early
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12d, edx                   /* idx */
    mov r13d, ecx                   /* end */
    mov r14d, edi                   /* cx */
    mov r15d, esi                   /* cy */
    mov ebx, r8d                    /* radius */
    mov ebp, r9d                    /* color */
    mov DWORD PTR [rsp], r10d       /* alpha */
    movaps xmm15, xmm0              /* dot radius */
.Lar_loop:
    mov eax, r12d
    cmp eax, 240
    jl .Lar_idxok
    sub eax, 240
.Lar_idxok:
    lea rcx, [rip + ui_sin_tab]
    movsx edx, word ptr [rcx + rax*4]
    movsx esi, word ptr [rcx + rax*4 + 2]
    imul edx, ebx
    sar edx, 12
    add edx, r14d                   /* px */
    imul esi, ebx
    sar esi, 12
    add esi, r15d                   /* py */
    mov edi, edx
    movaps xmm0, xmm15
    mov r8d, ebp
    mov r9d, DWORD PTR [rsp]
    call ui_disc
    inc r12d
    cmp r12d, r13d
    jle .Lar_loop
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.Lar_early:
    ret

/* ================================================================== */
/* TEXT engine                                                         */
/* ================================================================== */

/* ui_utf8_next(rdi=ptr) -> eax=gid 0..101, edx=bytes consumed */
ui_utf8_next:
    movzx eax, byte ptr [rdi]
    cmp eax, 0x20
    jb .Lu8_zero
    cmp eax, 0x7f
    jb .Lu8_ascii
    cmp eax, 0xC2
    je .Lu8_two
    cmp eax, 0xE2
    jne .Lu8_unknown
    movzx ecx, byte ptr [rdi+1]
    movzx r8d, byte ptr [rdi+2]
    cmp ecx, 0x80
    jne .Lu8_arrowcheck
    cmp r8d, 0x94
    je .Lu8_emdash
    cmp r8d, 0xA2
    je .Lu8_bullet
    jmp .Lu8_unknown
.Lu8_arrowcheck:
    cmp ecx, 0x86
    jne .Lu8_unknown
    cmp r8d, 0x90
    jb .Lu8_unknown
    cmp r8d, 0x93
    ja .Lu8_unknown
    lea eax, [r8d - 46]
    mov edx, 3
    ret
.Lu8_emdash:
    mov eax, 95
    mov edx, 3
    ret
.Lu8_bullet:
    mov eax, 97
    mov edx, 3
    ret
.Lu8_two:
    cmp byte ptr [rdi+1], 0xB7
    jne .Lu8_unknown
    mov eax, 96
    mov edx, 2
    ret
.Lu8_ascii:
    sub eax, 32
    mov edx, 1
    ret
.Lu8_unknown:
.Lu8_zero:
    xor eax, eax
    mov edx, 1
    ret

/* ui_text_width(rdi=str, esi=font_id, edx=tracking) -> eax */
.globl ui_text_width
ui_text_width:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov eax, esi
    shl eax, 4
    lea rcx, [rip + font_desc]
    mov r13, QWORD PTR [rcx + rax + 8]
    mov ebx, edx
    xor r14d, r14d
.Ltw_loop:
    movzx eax, byte ptr [r12]
    test eax, eax
    jz .Ltw_done
    mov rdi, r12
    call ui_utf8_next
    add r12, rdx
    shl eax, 4
    movzx ecx, byte ptr [r13 + rax + 4]
    add ecx, ebx
    add r14d, ecx
    jmp .Ltw_loop
.Ltw_done:
    mov eax, r14d
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* ui_text(rdi=str, esi=pen_x, edx=baseline, ecx=font_id, r8d=color, r9d=tracking) -> eax=end_x */
.globl ui_text
ui_text:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 128
    mov r12, rdi                    /* string cursor */
    mov r13d, esi                   /* pen_x */
    mov r15d, edx                   /* baseline */
    mov eax, ecx                    /* font id */
    shl eax, 4
    lea rbx, [rip + font_desc]
    mov r14, QWORD PTR [rbx + rax + 8]
    mov DWORD PTR [rbp - 44], r8d   /* color */
    mov DWORD PTR [rbp - 48], r9d   /* tracking */
    mov eax, DWORD PTR [rip + ui_y0]
    mov DWORD PTR [rbp - 52], eax
    mov eax, DWORD PTR [rip + ui_y1]
    mov DWORD PTR [rbp - 56], eax

.Ltx_loop:
    movzx eax, byte ptr [r12]
    test eax, eax
    jz .Ltx_done
    mov rdi, r12
    call ui_utf8_next
    add r12, rdx
    /* record ptr; r14 is glyph table */
    mov ecx, eax
    shl ecx, 4
    lea rcx, [r14 + rcx]
    movzx r8d, byte ptr [rcx]       /* w */
    movzx r9d, byte ptr [rcx + 1]   /* h */
    movsx r10d, byte ptr [rcx + 2]  /* bx */
    movsx r11d, byte ptr [rcx + 3]  /* by */
    movzx edx, byte ptr [rcx + 4]   /* adv */
    add edx, DWORD PTR [rbp - 48]
    lea edi, [r13d + r10d]          /* glyph_x */
    add r11d, r15d                  /* glyph_y */
    add r13d, edx                   /* pen advance */
    test r8d, r8d
    jz .Ltx_loop
    test r9d, r9d
    jz .Ltx_loop
    mov rax, QWORD PTR [rcx + 8]
    test rax, rax
    jz .Ltx_loop
    /* locals: -60 gx, -64 gy, -68 w, -72 h, -76 col_start, -80 col_end,
       -84 row_start, -88 row_end, -96 bitmap, -100 row_i, -104 total_rows */
    mov DWORD PTR [rbp - 60], edi
    mov DWORD PTR [rbp - 64], r11d
    mov DWORD PTR [rbp - 68], r8d
    mov DWORD PTR [rbp - 72], r9d
    mov QWORD PTR [rbp - 96], rax
    /* row_start = max(0, y0 - gy) */
    mov eax, DWORD PTR [rbp - 52]
    sub eax, r11d
    test eax, eax
    jns .Ltx_rs
    xor eax, eax
.Ltx_rs:
    /* row_end = min(h, y1 - gy) */
    mov ecx, DWORD PTR [rbp - 56]
    sub ecx, r11d
    cmp ecx, r9d
    jle .Ltx_re
    mov ecx, r9d
.Ltx_re:
    cmp eax, ecx
    jge .Ltx_loop
    mov DWORD PTR [rbp - 84], eax
    mov DWORD PTR [rbp - 88], ecx
    mov edx, ecx
    sub edx, eax
    mov DWORD PTR [rbp - 104], edx
    /* col_start = max(0, -gx) */
    mov eax, edi
    neg eax
    test eax, eax
    jns .Ltx_cs
    xor eax, eax
.Ltx_cs:
    /* col_end = min(w, 1280 - gx) */
    mov ecx, UI_WIDTH
    sub ecx, edi
    cmp ecx, r8d
    jle .Ltx_ce
    mov ecx, r8d
.Ltx_ce:
    cmp eax, ecx
    jge .Ltx_loop
    mov DWORD PTR [rbp - 76], eax
    mov DWORD PTR [rbp - 80], ecx
    mov DWORD PTR [rbp - 100], 0
.Ltx_rowloop:
    /* src = bitmap + (row_start + i) * w + col_start */
    mov eax, DWORD PTR [rbp - 84]
    add eax, DWORD PTR [rbp - 100]
    imul eax, DWORD PTR [rbp - 68]
    add eax, DWORD PTR [rbp - 76]
    mov rsi, QWORD PTR [rbp - 96]
    add rsi, rax
    /* dest y = gy + row_start + i - y0 */
    mov eax, DWORD PTR [rbp - 64]
    add eax, DWORD PTR [rbp - 84]
    add eax, DWORD PTR [rbp - 100]
    sub eax, DWORD PTR [rbp - 52]
    imul eax, eax, 5120
    mov edi, DWORD PTR [rbp - 60]
    add edi, DWORD PTR [rbp - 76]
    movsxd rdi, edi
    shl rdi, 2
    mov rdx, QWORD PTR [rip + ui_fb]
    add rdx, rax
    add rdi, rdx
    mov ecx, DWORD PTR [rbp - 80]
    sub ecx, DWORD PTR [rbp - 76]
    mov edx, DWORD PTR [rbp - 44]   /* color */
.Ltx_colloop:
    movzx r8d, byte ptr [rsi]
    test r8d, r8d
    jz .Ltx_pxskip
    mov r9d, 255
    sub r9d, r8d
    mov eax, DWORD PTR [rdi]
    /* red */
    mov r10d, edx
    shr r10d, 16
    and r10d, 255
    imul r10d, r8d
    mov r11d, eax
    shr r11d, 16
    and r11d, 255
    imul r11d, r9d
    add r10d, r11d
    add r10d, 128
    imul r10d, r10d, 257
    shr r10d, 16
    shl r10d, 16
    /* green */
    mov ebx, edx
    shr ebx, 8
    and ebx, 255
    imul ebx, r8d
    mov r11d, eax
    shr r11d, 8
    and r11d, 255
    imul r11d, r9d
    add ebx, r11d
    add ebx, 128
    imul ebx, ebx, 257
    shr ebx, 16
    shl ebx, 8
    or r10d, ebx
    /* blue */
    mov ebx, edx
    and ebx, 255
    imul ebx, r8d
    mov r11d, eax
    and r11d, 255
    imul r11d, r9d
    add ebx, r11d
    add ebx, 128
    imul ebx, ebx, 257
    shr ebx, 16
    or r10d, ebx
    mov DWORD PTR [rdi], r10d
.Ltx_pxskip:
    inc rsi
    add rdi, 4
    dec ecx
    jnz .Ltx_colloop
    inc DWORD PTR [rbp - 100]
    mov eax, DWORD PTR [rbp - 100]
    cmp eax, DWORD PTR [rbp - 104]
    jl .Ltx_rowloop
    jmp .Ltx_loop
.Ltx_done:
    mov eax, r13d
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ui_text_center(rdi=str, esi=cx, edx=baseline, ecx=font, r8d=color, r9d=tracking) */
.globl ui_text_center
ui_text_center:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rdi                    /* str */
    mov r12d, esi                   /* cx */
    mov r13d, edx                   /* baseline */
    mov r14d, ecx                   /* font */
    mov r15d, r8d                   /* color */
    mov ebx, r9d                    /* tracking */
    mov esi, ecx
    mov edx, r9d
    call ui_text_width
    sar eax, 1
    sub r12d, eax
    mov rdi, rbp
    mov esi, r12d
    mov edx, r13d
    mov ecx, r14d
    mov r8d, r15d
    mov r9d, ebx
    call ui_text
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ui_text_right(rdi=str, esi=right_x, edx=baseline, ecx=font, r8d=color, r9d=tracking) */
.globl ui_text_right
ui_text_right:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rdi
    mov r12d, esi
    mov r13d, edx
    mov r14d, ecx
    mov r15d, r8d
    mov ebx, r9d
    mov esi, ecx
    mov edx, r9d
    call ui_text_width
    sub r12d, eax
    mov rdi, rbp
    mov esi, r12d
    mov edx, r13d
    mov ecx, r14d
    mov r8d, r15d
    mov r9d, ebx
    call ui_text
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ui_stpcpy(rdi=dst, rsi=src) -> rax=end (points at NUL) */
ui_stpcpy:
    mov rax, rdi
.Lsp_loop:
    mov dl, byte ptr [rsi]
    mov byte ptr [rax], dl
    inc rsi
    inc rax
    test dl, dl
    jnz .Lsp_loop
    dec rax
    ret

/* ui_itoa(edi=value, rsi=buf, ecx=min_width 0=none) -> eax=len */
ui_itoa:
    push rbx
    mov r8d, ecx                    /* width */
    mov rbx, rsi                    /* buf */
    lea r10, [rip + ui_num_tmp + 31]
    mov byte ptr [r10], 0
    mov eax, edi
    xor r11d, r11d
    test eax, eax
    jnz .Lit_digits
    dec r10
    mov byte ptr [r10], '0'
    mov r11d, 1
    jmp .Lit_pad
.Lit_digits:
    xor edx, edx
    mov ecx, 10
    div ecx
    add dl, '0'
    dec r10
    mov byte ptr [r10], dl
    inc r11d
    test eax, eax
    jnz .Lit_digits
.Lit_pad:
    cmp r11d, r8d
    jge .Lit_copy
    dec r10
    mov byte ptr [r10], '0'
    inc r11d
    jmp .Lit_pad
.Lit_copy:
    mov rsi, r10
    mov rdi, rbx
    mov ecx, r11d
    inc ecx
    rep movsb
    mov eax, r11d
    pop rbx
    ret

/* ------------------------------------------------------------------ */
/* Wrap / clip draw helpers                                             */
/* ------------------------------------------------------------------ */
/* ui_text_clip(rdi=str, esi=x0, edx=baseline, ecx=font, r8d=color, r9d=tracking,
 *              [rsp+8]=x_limit) -> draws clipped string with "..." if needed */
.globl ui_text_clip
ui_text_clip:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    mov r12, rdi                    /* src */
    mov r13d, esi                   /* pen */
    mov r15d, ecx                   /* font */
    mov ebx, r9d                    /* tracking */
    mov r14d, DWORD PTR [rbp + 16]  /* x_limit */
    mov DWORD PTR [rbp - 44], edx   /* baseline */
    mov DWORD PTR [rbp - 48], r8d   /* color */
    mov DWORD PTR [rbp - 52], esi   /* x0 */
    mov eax, ecx
    shl eax, 4
    lea rcx, [rip + font_desc]
    mov rdx, QWORD PTR [rcx + rax + 8]
    mov QWORD PTR [rbp - 64], rdx   /* glyph table */
    lea rdi, [rip + .Ls_ellipsis]
    mov esi, r15d
    mov edx, ebx
    call ui_text_width
    mov DWORD PTR [rbp - 56], eax   /* ellipsis width */
    lea rax, [rip + ui_tmp_str]
    mov QWORD PTR [rbp - 72], rax   /* buf base */
    mov QWORD PTR [rbp - 80], rax   /* buf write ptr */
.Ltc_loop:
    movzx eax, byte ptr [r12]
    test eax, eax
    jz .Ltc_finish
    mov rdi, r12
    call ui_utf8_next
    /* preserve gid & nbytes */
    mov DWORD PTR [rbp - 84], eax   /* gid */
    mov DWORD PTR [rbp - 88], edx   /* nbytes */
    mov ecx, eax
    shl ecx, 4
    mov rdx, QWORD PTR [rbp - 64]
    movzx r8d, byte ptr [rdx + rcx + 4] /* adv */
    add r8d, ebx
    mov eax, r13d
    add eax, r8d                    /* new pen */
    mov ecx, r14d
    sub ecx, DWORD PTR [rbp - 56]   /* limit - ellipsis */
    cmp eax, ecx
    jg .Ltc_ellipsis
    /* copy bytes */
    mov rdx, QWORD PTR [rbp - 80]
    mov rcx, QWORD PTR [rbp - 72]
    sub rdx, rcx
    cmp rdx, 480
    jae .Ltc_ellipsis
    mov ecx, DWORD PTR [rbp - 88]
    mov rdi, QWORD PTR [rbp - 80]
.Ltc_copy:
    mov al, byte ptr [r12]
    mov byte ptr [rdi], al
    inc r12
    inc rdi
    dec ecx
    jnz .Ltc_copy
    mov QWORD PTR [rbp - 80], rdi
    add r13d, r8d
    jmp .Ltc_loop
.Ltc_ellipsis:
    mov rdi, QWORD PTR [rbp - 80]
    mov byte ptr [rdi], '.'
    mov byte ptr [rdi+1], '.'
    mov byte ptr [rdi+2], '.'
    add QWORD PTR [rbp - 80], 3
.Ltc_finish:
    mov rdi, QWORD PTR [rbp - 80]
    mov byte ptr [rdi], 0
    mov rdi, QWORD PTR [rbp - 72]
    mov esi, DWORD PTR [rbp - 52]
    mov edx, DWORD PTR [rbp - 44]
    mov ecx, r15d
    mov r8d, DWORD PTR [rbp - 48]
    mov r9d, ebx
    call ui_text
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ui_wrap_text(rdi=str, esi=x, edx=baseline_first, ecx=font, r8d=color,
 *              r9d=width; stack: line_height, max_lines, tracking)
 * -> eax = number of lines used */
.globl ui_wrap_text
ui_wrap_text:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    mov QWORD PTR [rbp - 48], rdi   /* src cursor */
    mov DWORD PTR [rbp - 52], esi   /* x */
    mov DWORD PTR [rbp - 56], edx   /* cur y */
    mov DWORD PTR [rbp - 60], ecx   /* font */
    mov DWORD PTR [rbp - 64], r8d   /* color */
    mov DWORD PTR [rbp - 68], r9d   /* width */
    mov DWORD PTR [rbp - 72], esi   /* pen x */
    mov DWORD PTR [rbp - 76], 0     /* line index */
    mov DWORD PTR [rbp - 80], 0     /* has content */
    mov eax, DWORD PTR [rbp + 16]   /* line_height */
    mov DWORD PTR [rbp - 84], eax
    mov eax, DWORD PTR [rbp + 24]   /* max_lines */
    mov DWORD PTR [rbp - 88], eax
    mov eax, DWORD PTR [rbp + 32]   /* tracking */
    mov DWORD PTR [rbp - 92], eax
    /* space width */
    lea rdi, [rip + .Ls_spacechar]
    mov esi, DWORD PTR [rbp - 60]
    mov edx, DWORD PTR [rbp - 92]
    call ui_text_width
    mov DWORD PTR [rbp - 96], eax
.Lwr_next:
    mov rsi, QWORD PTR [rbp - 48]
.Lwr_skipspaces:
    movzx eax, byte ptr [rsi]
    cmp eax, ' '
    jne .Lwr_checkspace
    inc rsi
    jmp .Lwr_skipspaces
.Lwr_checkspace:
    test eax, eax
    jz .Lwr_done
    mov QWORD PTR [rbp - 48], rsi
    /* copy word to ui_wrap_buf */
    lea rdi, [rip + ui_wrap_buf]
    xor ecx, ecx
.Lwr_copy:
    movzx eax, byte ptr [rsi]
    test eax, eax
    jz .Lwr_copyend
    cmp eax, ' '
    je .Lwr_copyend
    mov byte ptr [rdi + rcx], al
    inc rsi
    inc ecx
    cmp ecx, 250
    jb .Lwr_copy
.Lwr_copyend:
    mov byte ptr [rdi + rcx], 0
    mov QWORD PTR [rbp - 48], rsi   /* points at space or NUL */
    /* measure word */
    lea rdi, [rip + ui_wrap_buf]
    mov esi, DWORD PTR [rbp - 60]
    mov edx, DWORD PTR [rbp - 92]
    call ui_text_width
    mov DWORD PTR [rbp - 100], eax  /* word width */
    /* wrap? */
    cmp DWORD PTR [rbp - 80], 0
    je .Lwr_nowrap
    mov ecx, DWORD PTR [rbp - 72]
    add ecx, eax
    mov edx, DWORD PTR [rbp - 52]
    add edx, DWORD PTR [rbp - 68]
    cmp ecx, edx
    jle .Lwr_nowrap
    /* new line */
    mov ecx, DWORD PTR [rbp - 76]
    inc ecx
    cmp ecx, DWORD PTR [rbp - 88]
    jge .Lwr_done
    mov DWORD PTR [rbp - 76], ecx
    mov eax, DWORD PTR [rbp - 52]
    mov DWORD PTR [rbp - 72], eax
    mov eax, DWORD PTR [rbp - 84]
    add DWORD PTR [rbp - 56], eax
.Lwr_nowrap:
    lea rdi, [rip + ui_wrap_buf]
    mov esi, DWORD PTR [rbp - 72]
    mov edx, DWORD PTR [rbp - 56]
    mov ecx, DWORD PTR [rbp - 60]
    mov r8d, DWORD PTR [rbp - 64]
    mov r9d, DWORD PTR [rbp - 92]
    call ui_text
    mov DWORD PTR [rbp - 80], 1
    mov eax, DWORD PTR [rbp - 100]
    add eax, DWORD PTR [rbp - 96]
    add eax, DWORD PTR [rbp - 72]
    mov DWORD PTR [rbp - 72], eax
    jmp .Lwr_next
.Lwr_done:
    cmp DWORD PTR [rbp - 80], 0
    je .Lwr_zero
    mov eax, DWORD PTR [rbp - 76]
    inc eax
    jmp .Lwr_ret
.Lwr_zero:
    xor eax, eax
.Lwr_ret:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.Ls_spacechar: .asciz " "

/* ------------------------------------------------------------------ */
/* Entry points (render/draw routines added below)                     */
/* ------------------------------------------------------------------ */
.globl ui_init
ui_init:
    /* memset 64 bytes to zero */
    xor eax, eax
    mov ecx, 8
.Lui_zero:
    mov QWORD PTR [rdi + rcx*8 - 8], rax
    dec ecx
    jnz .Lui_zero
    mov DWORD PTR [rdi + UI_CUR_PRESET], 0
    mov DWORD PTR [rdi + UI_CATEGORY], 0
    mov DWORD PTR [rdi + UI_LIST_SCROLL], 0
    mov DWORD PTR [rdi + UI_PLAYING], 0
    mov DWORD PTR [rdi + UI_NOTE], 60
    mov DWORD PTR [rdi + UI_OCTAVE], 4
    mov DWORD PTR [rdi + UI_TICK], 0
    mov DWORD PTR [rdi + UI_AUDIO_LIVE], 0
    mov DWORD PTR [rdi + UI_STATUS], 0
    ret

/* ================================================================== */
/* DRAWING LAYERS                                                      */
/* ================================================================== */

/* ------------------------------------------------------------------ */
/* Background: ink gradient, category glow, vignette grain             */
/* ------------------------------------------------------------------ */
.section .bss
.balign 16
ui_lut: .space 4*160
.section .text

draw_background:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    /* accent color -> ebx */
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov eax, DWORD PTR [rax + UI_CATEGORY]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + rax*4]
    mov r12d, DWORD PTR [rip + ui_y0]
    mov r13d, DWORD PTR [rip + ui_y1]
.Lbg_row:
    /* ---- sidebar base color in r14d, main base in r15d ---- */
    mov eax, r12d
    imul eax, eax, 255
    xor edx, edx
    mov ecx, 799
    div ecx
    mov r14d, eax                   /* t */
    mov edx, r14d
    mov edi, 0x0A0E13
    mov esi, 0x0D121A
    call ui_lerp_color
    mov r15d, eax                   /* sidebar color */
    mov edx, r14d
    mov edi, C_INK
    mov esi, C_INK2
    call ui_lerp_color
    mov r14d, eax                   /* main base color */
    /* build glow LUT from main base */
    lea r11, [rip + ui_lut]
    xor r8d, r8d                    /* s */
.Lbg_lut:
    mov eax, ebx
    shr eax, 16
    and eax, 255
    imul eax, r8d
    shr eax, 10
    mov edx, r14d
    shr edx, 16
    and edx, 255
    add eax, edx
    shl eax, 16
    mov ecx, ebx
    shr ecx, 8
    and ecx, 255
    imul ecx, r8d
    shr ecx, 10
    mov edx, r14d
    shr edx, 8
    and edx, 255
    add ecx, edx
    shl ecx, 8
    or eax, ecx
    mov ecx, ebx
    and ecx, 255
    imul ecx, r8d
    shr ecx, 10
    mov edx, r14d
    and edx, 255
    add ecx, edx
    or eax, ecx
    mov DWORD PTR [r11 + r8*4], eax
    inc r8d
    cmp r8d, 132
    jl .Lbg_lut
    /* base pointers for this row */
    mov eax, r12d
    sub eax, DWORD PTR [rip + ui_y0]
    imul eax, eax, 5120
    mov rdi, QWORD PTR [rip + ui_fb]
    add rdi, rax
    /* sidebar x=0..286 */
    mov r8d, r15d                   /* color */
    mov ecx, r12d
    and ecx, 1
    xor ecx, 1
    test ecx, ecx
    jz .Lbg_side_go
    add r8d, 0x010101
.Lbg_side_go:
    xor r9d, r9d
.Lbg_side_col:
    mov edx, r8d
    test r9d, 1
    jz .Lbg_side_plain
    add edx, 0x010101
.Lbg_side_plain:
    mov DWORD PTR [rdi + r9*4], edx
    inc r9d
    cmp r9d, 287
    jl .Lbg_side_col
    mov DWORD PTR [rdi + 287*4], 0x242A32
    /* main x=288..1279 */
    mov eax, r12d
    sub eax, 340
    sar eax, 3
    imul eax, eax                  /* dy^2 */
    mov r10d, eax
    mov r9d, 288
.Lbg_main_col:
    mov eax, r9d
    sub eax, 700
    sar eax, 3
    imul eax, eax
    add eax, r10d                  /* d2 */
    xor r8d, r8d
    cmp eax, 4200
    jge .Lbg_noglow
    mov ecx, 4200
    sub ecx, eax
    shr ecx, 5
    mov r8d, ecx
.Lbg_noglow:
    lea r11, [rip + ui_lut]
    mov edx, DWORD PTR [r11 + r8*4]
    mov eax, r9d
    add eax, r12d
    test eax, 1
    jz .Lbg_main_plain
    add edx, 0x010101
.Lbg_main_plain:
    mov DWORD PTR [rdi + r9*4], edx
    inc r9d
    cmp r9d, UI_WIDTH
    jl .Lbg_main_col
    inc r12d
    cmp r12d, r13d
    jl .Lbg_row
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* Sidebar                                                             */
/* ------------------------------------------------------------------ */
draw_sidebar:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 122
    jge .Lsb_cats
    /* wordmark */
    lea rdi, [rip + .Ls_brand]
    mov esi, 30
    mov edx, 84
    mov ecx, FONT_DISPLAY
    mov r8d, 0xF3EBDD
    xor r9d, r9d
    call ui_text
    lea rdi, [rip + .Ls_86]
    mov esi, 32
    mov edx, 110
    mov ecx, FONT_LABEL
    mov r8d, 0xE9B86B
    mov r9d, 1
    call ui_text
    lea rdi, [rip + .Ls_86]
    mov esi, FONT_LABEL
    mov edx, 1
    call ui_text_width
    lea esi, [rax + 42]
    lea rdi, [rip + .Ls_tagline]
    mov edx, 110
    mov ecx, FONT_LABEL
    mov r8d, 0x8F8B84
    mov r9d, 1
    call ui_text
    /* divider */
    mov edi, 32
    mov esi, 130
    mov edx, 257
    mov ecx, 131
    mov r8d, 0x262C34
    mov r9d, 255
    call ui_fill_rect
    /* FEEL LIBRARY */
    lea rdi, [rip + .Ls_feelib]
    mov esi, 32
    mov edx, 159
    mov ecx, FONT_LABEL
    mov r8d, 0x84837F
    mov r9d, 2
    call ui_text
    lea rdi, [rip + .Ls_16feels]
    mov esi, 257
    mov edx, 159
    mov ecx, FONT_LABEL
    mov r8d, 0xB99C6F
    mov r9d, 1
    call ui_text_right
.Lsb_cats:
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 684
    jge .Lsb_foot
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 172
    jle .Lsb_foot
    mov r12d, 0
.Lsb_catloop:
    mov r13d, r12d
    shl r13d, 5
    add r13d, CAT_Y                   /* row top */
    lea eax, [r13d + 30]
    cmp eax, DWORD PTR [rip + ui_y0]
    jle .Lsb_nextcat
    cmp r13d, DWORD PTR [rip + ui_y1]
    jge .Lsb_nextcat
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov r14d, DWORD PTR [rax + UI_CATEGORY]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + r14*4]
    xor r15d, r15d                    /* active flag */
    cmp r12d, r14d
    sete r15b
    test r15d, r15d
    jz .Lsb_noactive
    mov edi, CAT_X
    mov esi, r13d
    mov edx, CAT_W
    mov ecx, CAT_H
    mov r8d, 6
    mov r9d, ebx
    mov r10d, 24
    call ui_rrect
    mov edi, CAT_X
    mov esi, r13d
    mov edx, CAT_W
    mov ecx, CAT_H
    mov r8d, 6
    mov r9d, ebx
    mov r10d, 62
    call ui_rrect_stroke
    mov edi, 19
    lea esi, [r13d + 7]
    mov edx, 3
    mov ecx, 15
    mov r8d, 1
    mov r9d, ebx
    mov r10d, 255
    call ui_rrect
    movss xmm0, DWORD PTR [rip + .Lf_2_2]
    mov edi, 251
    lea esi, [r13d + 14]
    mov r8d, ebx
    mov r9d, 255
    call ui_disc
.Lsb_noactive:
    /* number */
    lea rdi, [rip + ui_fmt3]
    lea edi, [r12d + 1]
    lea rsi, [rip + ui_fmt3]
    mov ecx, 2
    call ui_itoa
    lea rdi, [rip + ui_fmt3]
    mov esi, 34
    lea edx, [r13d + 19]
    mov ecx, FONT_LABEL
    mov r8d, ebx
    test r15d, r15d
    jnz .Lsb_numcol
    mov r8d, 0x62666D
.Lsb_numcol:
    mov r9d, 1
    call ui_text
    /* category name */
    mov edi, r12d
    call preset_category_name
    mov rdi, rax
    mov esi, 64
    lea edx, [r13d + 20]
    mov ecx, FONT_CUE
    mov r8d, 0xC4B9AA
    test r15d, r15d
    jz .Lsb_namecol
    mov r8d, 0xF3EBDD
.Lsb_namecol:
    mov r9d, 1
    call ui_text
.Lsb_nextcat:
    inc r12d
    cmp r12d, 16
    jl .Lsb_catloop
.Lsb_foot:
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 788
    jge .Lsb_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 704
    jle .Lsb_done
    mov edi, 32
    mov esi, 706
    mov edx, 257
    mov ecx, 707
    mov r8d, 0x232931
    mov r9d, 255
    call ui_fill_rect
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov eax, DWORD PTR [rax + UI_CATEGORY]
    lea rdx, [rip + ui_accents]
    mov r8d, DWORD PTR [rdx + rax*4]
    movss xmm0, DWORD PTR [rip + .Lf_3_0]
    mov edi, 36
    mov esi, 734
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_pure]
    mov esi, 47
    mov edx, 738
    mov ecx, FONT_LABEL
    mov r8d, 0xA39C90
    mov r9d, 1
    call ui_text
    lea rdi, [rip + .Ls_zero]
    mov esi, 32
    mov edx, 759
    mov ecx, FONT_LABEL
    mov r8d, 0x5F646C
    xor r9d, r9d
    call ui_text
    lea rdi, [rip + .Ls_edition]
    mov esi, 32
    mov edx, 776
    mov ecx, FONT_LABEL
    mov r8d, 0x4D535B
    xor r9d, r9d
    call ui_text
.Lsb_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* Top bar                                                             */
/* ------------------------------------------------------------------ */
draw_topbar:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 50
    jge .Ltb_done
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov r12d, DWORD PTR [rax + UI_CATEGORY]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + r12*4]
    /* accent dot + label */
    movss xmm0, DWORD PTR [rip + .Lf_3_0]
    mov edi, 322
    mov esi, 25
    mov r8d, ebx
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_scoreeng]
    mov esi, 336
    mov edx, 29
    mov ecx, FONT_LABEL
    mov r8d, 0xD3C8B6
    mov r9d, 2
    call ui_text
    lea rdi, [rip + .Ls_engineinfo]
    mov esi, 472
    mov edx, 29
    mov ecx, FONT_LABEL
    mov r8d, 0x6E737A
    mov r9d, 1
    call ui_text
    lea rdi, [rip + .Ls_cues4096]
    mov esi, 1071
    mov edx, 29
    mov ecx, FONT_LABEL
    mov r8d, 0x7C7D7C
    mov r9d, 1
    call ui_text_right
    /* status pill */
    mov edi, 1090
    mov esi, 11
    mov edx, 166
    mov ecx, 26
    mov r8d, 13
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov r13d, DWORD PTR [rax + UI_AUDIO_LIVE]
    test r13d, r13d
    jz .Ltb_offline
    mov r9d, ebx
    mov r10d, 30
    call ui_rrect
    mov edi, 1090
    mov esi, 11
    mov edx, 166
    mov ecx, 26
    mov r8d, 13
    mov r9d, ebx
    mov r10d, 130
    call ui_rrect_stroke
    movss xmm0, DWORD PTR [rip + .Lf_3_0]
    mov edi, 1108
    mov esi, 24
    mov r8d, ebx
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_live]
    mov esi, 1120
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, 0xF7D79C
    mov r9d, 1
    call ui_text
    jmp .Ltb_line
.Ltb_offline:
    mov r9d, 0x10161D
    mov r10d, 220
    call ui_rrect
    mov edi, 1090
    mov esi, 11
    mov edx, 166
    mov ecx, 26
    mov r8d, 13
    mov r9d, 0x2D343D
    mov r10d, 255
    call ui_rrect_stroke
    movss xmm0, DWORD PTR [rip + .Lf_2_5]
    mov edi, 1108
    mov esi, 24
    mov r8d, 0x7F8080
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_offline]
    mov esi, 1120
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, 0x9D978D
    mov r9d, 1
    call ui_text
.Ltb_line:
    mov edi, 288
    mov esi, 47
    mov edx, UI_WIDTH
    mov ecx, 48
    mov r8d, 0x151B22
    mov r9d, 255
    call ui_fill_rect
.Ltb_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* Hero: breadcrumb, preset name, scene description                    */
/* ------------------------------------------------------------------ */
draw_hero:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 288
    jge .Lhe_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 64
    jle .Lhe_done
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov r12d, DWORD PTR [rax + UI_CUR_PRESET]
    mov r13d, DWORD PTR [rax + UI_CATEGORY]
    mov edi, r12d
    call preset_get
    mov r14, rax                      /* preset ptr */
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + r13*4]
    /* FEEL xx / NAME */
    lea rdi, [rip + ui_fmt1]
    lea rsi, [rip + .Ls_feel]
    call ui_stpcpy
    mov r15, rax
    lea edi, [r13d + 1]
    mov rsi, r15
    mov ecx, 2
    call ui_itoa
    add r15, rax
    mov rdi, r15
    lea rsi, [rip + .Ls_slash]
    call ui_stpcpy
    mov r15, rax
    mov edi, r13d
    call preset_category_name
    mov rdi, r15
    mov rsi, rax
    call ui_stpcpy
    lea rdi, [rip + ui_fmt1]
    mov esi, HERO_X
    mov edx, 83
    mov ecx, FONT_LABEL
    mov r8d, ebx
    mov r9d, 2
    call ui_text
    /* breadcrumb continue */
    lea rdi, [rip + ui_fmt1]
    mov esi, FONT_LABEL
    mov edx, 2
    call ui_text_width
    lea r15d, [eax + HERO_X + 22]
    mov r13d, r12d
    and r13d, 255
    lea rdi, [rip + ui_fmt2]
    lea rsi, [rip + .Ls_cue]
    call ui_stpcpy
    mov r12, rax
    lea edi, [r13d + 1]
    mov rsi, r12
    mov ecx, 3
    call ui_itoa
    add r12, rax
    mov rdi, r12
    lea rsi, [rip + .Ls_cueof]
    call ui_stpcpy
    lea rdi, [rip + ui_fmt2]
    mov esi, r15d
    mov edx, 83
    mov ecx, FONT_LABEL
    mov r8d, 0x767A80
    mov r9d, 1
    call ui_text
    /* preset name */
    mov rdi, r14
    lea rsi, [rip + ui_fmt2]
    call preset_build_name
    lea rdi, [rip + ui_fmt2]
    mov esi, 321
    mov edx, 144
    mov ecx, FONT_DISPLAY
    mov r8d, 0x04060A
    xor r9d, r9d
    call ui_text
    lea rdi, [rip + ui_fmt2]
    mov esi, FONT_DISPLAY
    xor edx, edx
    call ui_text_width
    xor r15d, r15d
    cmp eax, 606
    jle .Lhe_trackok
    mov r15d, -2
.Lhe_trackok:
    lea rdi, [rip + ui_fmt2]
    mov esi, HERO_X
    mov edx, 142
    mov ecx, FONT_DISPLAY
    mov r8d, C_IVORY
    mov r9d, r15d
    call ui_text
    /* description */
    mov rdi, r14
    lea rsi, [rip + ui_fmt3]
    call preset_build_desc
    push 0
    push 4
    push 28
    lea rdi, [rip + ui_fmt3]
    mov esi, 340
    mov edx, 188
    mov ecx, FONT_ITALIC
    mov r8d, 0xE4DAC9
    mov r9d, 576
    call ui_wrap_text
    add rsp, 24
    test eax, eax
    jle .Lhe_done
    dec eax
    imul eax, eax, 28
    add eax, 20
    mov r12d, eax
    mov edi, HERO_X
    mov esi, 178
    mov edx, 3
    mov ecx, r12d
    mov r8d, 1
    mov r9d, ebx
    mov r10d, 235
    call ui_rrect
.Lhe_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* remaining layers are defined in the next block */
/* ------------------------------------------------------------------ */
/* Play pill, prev / next round buttons                                */
/* ------------------------------------------------------------------ */
draw_controls:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 110
    jge .Lct_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 62
    jle .Lct_done
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov r12d, DWORD PTR [rax + UI_PLAYING]
    mov r13d, DWORD PTR [rax + UI_CATEGORY]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + r13*4]
    mov edi, 1040
    mov esi, 86
    mov edx, 120
    mov ecx, 36
    mov r8d, C_GOLD
    mov r9d, 26
    call ui_glow
    test r12d, r12d
    jz .Lct_nohalo
    mov edi, 950
    mov esi, 58
    mov edx, 180
    mov ecx, 56
    mov r8d, 28
    mov r9d, ebx
    mov r10d, 30
    call ui_rrect
    mov edi, 950
    mov esi, 58
    mov edx, 180
    mov ecx, 56
    mov r8d, 28
    mov r9d, ebx
    mov r10d, 90
    call ui_rrect_stroke
.Lct_nohalo:
    mov DWORD PTR [rip + ui_gcol1], 0xF4CD87
    mov DWORD PTR [rip + ui_gcol2], 0xDBA255
    mov edi, PLAY_X
    mov esi, PLAY_Y
    mov edx, PLAY_W
    mov ecx, PLAY_H
    mov r8d, 22
    mov r9d, 255
    call ui_rrect_grad
    mov edi, PLAY_X
    mov esi, PLAY_Y
    mov edx, PLAY_W
    mov ecx, PLAY_H
    mov r8d, 22
    mov r9d, 0xFFE6B4
    mov r10d, 90
    call ui_rrect_stroke
    test r12d, r12d
    jnz .Lct_stop
    xor r14d, r14d
.Lct_tri:
    lea esi, [r14d + 80]
    cmp r14d, 5
    jg .Lct_tri2
    lea r15d, [r14d + 1]
    shl r15d, 1
    jmp .Lct_tri3
.Lct_tri2:
    mov r15d, 12
    sub r15d, r14d
    shl r15d, 1
.Lct_tri3:
    mov edi, 974
    mov edx, edi
    add edx, r15d
    lea ecx, [esi + 1]
    mov r8d, C_DARKTXT
    mov r9d, 255
    call ui_fill_rect
    inc r14d
    cmp r14d, 12
    jl .Lct_tri
    lea rdi, [rip + .Ls_audition]
    mov esi, 992
    mov edx, 91
    mov ecx, FONT_CUE
    mov r8d, C_DARKTXT
    xor r9d, r9d
    call ui_text
    lea rdi, [rip + .Ls_space]
    mov esi, 1114
    mov edx, 90
    mov ecx, FONT_LABEL
    mov r8d, 0x5B431F
    xor r9d, r9d
    call ui_text_right
    jmp .Lct_rounds
.Lct_stop:
    mov edi, 973
    mov esi, 80
    mov edx, 12
    mov ecx, 12
    mov r8d, 2
    mov r9d, C_DARKTXT
    mov r10d, 255
    call ui_rrect
    lea rdi, [rip + .Ls_playing]
    mov esi, 992
    mov edx, 91
    mov ecx, FONT_CUE
    mov r8d, C_DARKTXT
    xor r9d, r9d
    call ui_text
.Lct_rounds:
    /* previous */
    movss xmm0, DWORD PTR [rip + .Lf_20_0]
    mov edi, PREV_CX
    mov esi, CTRL_CY
    mov r8d, 0x3B434D
    mov r9d, 255
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_1_9]
    mov edi, PREV_CX
    mov esi, CTRL_CY
    mov r8d, 0x10161D
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_arrow_l]
    mov esi, PREV_CX
    mov edx, 92
    mov ecx, FONT_UI
    mov r8d, 0xD9CEBC
    xor r9d, r9d
    call ui_text_center
    /* next */
    movss xmm0, DWORD PTR [rip + .Lf_20_0]
    mov edi, NEXT_CX
    mov esi, CTRL_CY
    mov r8d, 0x3B434D
    mov r9d, 255
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_1_9]
    mov edi, NEXT_CX
    mov esi, CTRL_CY
    mov r8d, 0x10161D
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_arrow_r]
    mov esi, NEXT_CX
    mov edx, 92
    mov ecx, FONT_UI
    mov r8d, 0xD9CEBC
    xor r9d, r9d
    call ui_text_center
.Lct_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* SIGNAL REEL visualizer                                             */
/* ------------------------------------------------------------------ */
draw_visualizer:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 144
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 492
    jge .Lvz_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 288
    jle .Lvz_done
    /* context, record */
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov QWORD PTR [rbp - 72], rax
    mov ecx, DWORD PTR [rax + UI_CUR_PRESET]
    mov DWORD PTR [rbp - 56], ecx
    mov edi, ecx
    call preset_get
    mov QWORD PTR [rbp - 64], rax
    movzx ecx, byte ptr [rax + PR_CAT]
    mov DWORD PTR [rbp - 52], ecx
    movzx edx, byte ptr [rax + PR_SCENE]
    mov DWORD PTR [rbp - 76], edx
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + rcx*4]
    mov DWORD PTR [rbp - 44], ebx
    /* tick */
    mov r8, QWORD PTR [rbp - 72]
    mov eax, DWORD PTR [r8 + UI_TICK]
    mov DWORD PTR [rbp - 80], eax
    xor edx, edx
    mov ecx, 240
    div ecx
    mov DWORD PTR [rbp - 88], edx       /* tick mod 240 */
    /* seed from timbre bytes */
    mov r9, QWORD PTR [rbp - 64]
    movzx eax, byte ptr [r9 + PR_CUTOFF]
    imul eax, eax, 3
    movzx ecx, byte ptr [r9 + PR_RESO]
    imul ecx, ecx, 5
    add eax, ecx
    movzx ecx, byte ptr [r9 + PR_MIX]
    imul ecx, ecx, 7
    add eax, ecx
    movzx ecx, byte ptr [r9 + PR_ENGINE]
    imul ecx, ecx, 11
    add eax, ecx
    movzx ecx, byte ptr [r9 + PR_DRIVE]
    imul ecx, ecx, 13
    add eax, ecx
    mov ecx, DWORD PTR [rbp - 56]
    and ecx, 63
    imul ecx, ecx, 3
    add eax, ecx
    and eax, 255
    mov DWORD PTR [rbp - 48], eax
    /* accent light */
    mov edi, ebx
    mov esi, 0xFFF1DA
    mov edx, 95
    call ui_lerp_color
    mov DWORD PTR [rbp - 92], eax
    /* panel shadow + fill */
    mov edi, 318
    mov esi, 290
    mov edx, 614
    mov ecx, 198
    mov r8d, 22
    mov r9d, 0x000000
    mov r10d, 100
    call ui_rrect
    mov DWORD PTR [rip + ui_gcol1], 0x0F151D
    mov DWORD PTR [rip + ui_gcol2], 0x090D12
    mov edi, VIS_X
    mov esi, VIS_Y
    mov edx, VIS_W
    mov ecx, VIS_H
    mov r8d, 18
    mov r9d, 246
    call ui_rrect_grad
    mov edi, 625
    mov esi, 466
    mov edx, 270
    mov ecx, 66
    mov r8d, ebx
    mov r9d, 34
    call ui_glow
    mov edi, VIS_X
    mov esi, VIS_Y
    mov edx, VIS_W
    mov ecx, VIS_H
    mov r8d, 18
    mov r9d, 0x2D343E
    mov r10d, 255
    call ui_rrect_stroke
    /* film sprocket rail */
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 484
    jge .Lvz_header
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 476
    jle .Lvz_header
    mov r12d, 0
.Lvz_sprocket:
    imul edi, r12d, 24
    add edi, 344
    mov esi, 479
    mov edx, 12
    mov ecx, 3
    mov r8d, 1
    mov r9d, 0xD9C8AA
    mov r10d, 30
    call ui_rrect
    inc r12d
    cmp r12d, 24
    jl .Lvz_sprocket
.Lvz_header:
    /* header left */
    movss xmm0, DWORD PTR [rip + .Lf_2_5]
    mov edi, 344
    mov esi, 313
    mov r8d, ebx
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_sigreel]
    mov esi, 355
    mov edx, 318
    mov ecx, FONT_LABEL
    mov r8d, 0xE6DCCB
    mov r9d, 2
    call ui_text
    /* header right: REEL xx / SCENE yy / 00:mm:ss:ff */
    lea rdi, [rip + ui_fmt2]
    lea rsi, [rip + .Ls_reel]
    call ui_stpcpy
    mov r12, rax
    mov edi, DWORD PTR [rbp - 52]
    inc edi
    mov rsi, r12
    mov ecx, 2
    call ui_itoa
    add r12, rax
    mov rdi, r12
    lea rsi, [rip + .Ls_scene]
    call ui_stpcpy
    mov r12, rax
    mov edi, DWORD PTR [rbp - 76]
    inc edi
    mov rsi, r12
    mov ecx, 2
    call ui_itoa
    add r12, rax
    mov rdi, r12
    lea rsi, [rip + .Ls_tcprefix]
    call ui_stpcpy
    mov r12, rax
    /* total frames = tick*3 + local*29 */
    mov eax, DWORD PTR [rbp - 80]
    imul eax, eax, 3
    mov ecx, DWORD PTR [rbp - 56]
    and ecx, 255
    imul ecx, ecx, 29
    add eax, ecx
    /* ff = total % 24; rest = total / 24 */
    xor edx, edx
    mov ecx, 24
    div ecx
    mov r13d, edx                      /* ff */
    /* ss = rest % 60; mm = (rest / 60) % 60 */
    xor edx, edx
    mov ecx, 60
    div ecx
    mov r14d, edx                      /* ss */
    xor edx, edx
    mov ecx, 60
    div ecx
    mov r15d, edx                      /* mm */
    mov edi, r15d
    mov rsi, r12
    mov ecx, 2
    call ui_itoa
    add r12, rax
    mov byte ptr [r12], ':'
    inc r12
    mov edi, r14d
    mov rsi, r12
    mov ecx, 2
    call ui_itoa
    add r12, rax
    mov byte ptr [r12], ':'
    inc r12
    mov edi, r13d
    mov rsi, r12
    mov ecx, 2
    call ui_itoa
    lea rdi, [rip + ui_fmt2]
    mov esi, 908
    mov edx, 318
    mov ecx, FONT_LABEL
    mov r8d, 0x8C8C88
    mov r9d, 1
    call ui_text_right
    /* footer micro labels */
    lea rdi, [rip + .Ls_stereo]
    mov esi, 344
    mov edx, 469
    mov ecx, FONT_LABEL
    mov r8d, 0x60656D
    mov r9d, 1
    call ui_text
    lea rdi, [rip + .Ls_sse]
    mov esi, 908
    mov edx, 469
    mov ecx, FONT_LABEL
    mov r8d, 0x60656D
    mov r9d, 1
    call ui_text_right
    /* grid + horizon */
    mov r12d, 0
.Lvz_vgrid:
    imul edi, r12d, 47
    add edi, 344
    lea edx, [rdi + 1]
    mov esi, 340
    mov ecx, 456
    mov r8d, 0x8EA2B8
    mov r9d, 12
    call ui_fill_rect
    inc r12d
    cmp r12d, 13
    jl .Lvz_vgrid
    mov edi, 344
    mov esi, 362
    mov edx, 908
    mov ecx, 363
    mov r8d, 0x8EA2B8
    mov r9d, 11
    call ui_fill_rect
    mov edi, 344
    mov esi, 434
    mov edx, 908
    mov ecx, 435
    mov r8d, 0x8EA2B8
    mov r9d, 11
    call ui_fill_rect
    mov edi, 344
    mov esi, 398
    mov edx, 908
    mov ecx, 399
    mov r8d, 0x9A968E
    mov r9d, 34
    call ui_fill_rect
    /* waveform bars */
    mov DWORD PTR [rbp - 84], 0
.Lvz_bar:
    mov r12d, DWORD PTR [rbp - 84]
    imul r13d, r12d, 35
    sar r13d, 2
    add r13d, 348                    /* bar x */
    lea r11, [rip + ui_sin_tab]
    /* idx1 = (i*4 + seed*3) % 240 */
    mov eax, r12d
    shl eax, 2
    mov ecx, DWORD PTR [rbp - 48]
    imul ecx, ecx, 3
    add eax, ecx
    xor edx, edx
    mov ecx, 240
    div ecx
    mov eax, edx
    movsx eax, word ptr [r11 + rax*4 + 2]
    mov ecx, eax
    sar ecx, 31
    xor eax, ecx
    sub eax, ecx
    mov DWORD PTR [rbp - 96], eax
    /* idx2 = (i*9 + seed*7 + tickm) % 240 */
    mov eax, r12d
    imul eax, eax, 9
    mov ecx, DWORD PTR [rbp - 48]
    imul ecx, ecx, 7
    add eax, ecx
    add eax, DWORD PTR [rbp - 88]
    xor edx, edx
    mov ecx, 240
    div ecx
    mov eax, edx
    movsx eax, word ptr [r11 + rax*4 + 2]
    mov ecx, eax
    sar ecx, 31
    xor eax, ecx
    sub eax, ecx
    mov DWORD PTR [rbp - 100], eax
    /* idx3 = (i*17 + seed*5 + tickm*2) % 240 */
    mov eax, r12d
    imul eax, eax, 17
    mov ecx, DWORD PTR [rbp - 48]
    imul ecx, ecx, 5
    add eax, ecx
    mov ecx, DWORD PTR [rbp - 88]
    shl ecx, 1
    add eax, ecx
    xor edx, edx
    mov ecx, 240
    div ecx
    mov eax, edx
    movsx eax, word ptr [r11 + rax*4 + 2]
    mov ecx, eax
    sar ecx, 31
    xor eax, ecx
    sub eax, ecx
    mov DWORD PTR [rbp - 104], eax
    /* idx4 = (i*5 + seed*9 + tickm*3) % 240 */
    mov eax, r12d
    imul eax, eax, 5
    mov ecx, DWORD PTR [rbp - 48]
    imul ecx, ecx, 9
    add eax, ecx
    mov ecx, DWORD PTR [rbp - 88]
    imul ecx, ecx, 3
    add eax, ecx
    xor edx, edx
    mov ecx, 240
    div ecx
    mov eax, edx
    movsx eax, word ptr [r11 + rax*4 + 2]
    mov ecx, eax
    sar ecx, 31
    xor eax, ecx
    sub eax, ecx
    mov DWORD PTR [rbp - 108], eax
    /* envL (abs-sine mix, squared for theatrical dynamics) */
    mov eax, DWORD PTR [rbp - 96]
    imul eax, eax, 112
    shr eax, 12
    mov ecx, DWORD PTR [rbp - 100]
    imul ecx, ecx, 62
    shr ecx, 12
    add eax, ecx
    mov ecx, DWORD PTR [rbp - 104]
    imul ecx, ecx, 28
    shr ecx, 12
    add eax, ecx
    add eax, 4
    /* jitter L */
    mov ecx, r12d
    imul ecx, ecx, 73
    mov edx, DWORD PTR [rbp - 48]
    imul edx, edx, 151
    add ecx, edx
    mov edx, DWORD PTR [rbp - 80]
    imul edx, edx, 37
    add ecx, edx
    imul ecx, ecx, 0x9E3779B1
    shr ecx, 28
    and ecx, 7
    sub ecx, 4
    add eax, ecx
    test eax, eax
    jns .Lvz_elpos
    xor eax, eax
.Lvz_elpos:
    imul eax, eax
    shr eax, 8
    imul eax, eax, 88
    shr eax, 8
    add eax, 2
    mov DWORD PTR [rbp - 112], eax    /* hL */
    /* envR */
    mov eax, DWORD PTR [rbp - 108]
    imul eax, eax, 106
    shr eax, 12
    mov ecx, DWORD PTR [rbp - 100]
    imul ecx, ecx, 58
    shr ecx, 12
    add eax, ecx
    mov ecx, DWORD PTR [rbp - 104]
    imul ecx, ecx, 30
    shr ecx, 12
    add eax, ecx
    add eax, 4
    /* jitter R */
    mov ecx, r12d
    imul ecx, ecx, 131
    mov edx, DWORD PTR [rbp - 48]
    imul edx, edx, 59
    add ecx, edx
    mov edx, DWORD PTR [rbp - 80]
    imul edx, edx, 23
    add ecx, edx
    imul ecx, ecx, 0x85EBCA6B
    shr ecx, 28
    and ecx, 7
    sub ecx, 4
    add eax, ecx
    test eax, eax
    jns .Lvz_erpos
    xor eax, eax
.Lvz_erpos:
    imul eax, eax
    shr eax, 8
    imul eax, eax, 88
    shr eax, 8
    add eax, 2
    mov DWORD PTR [rbp - 116], eax    /* hR */
    /* visible rows */
    mov ecx, 398
    sub ecx, DWORD PTR [rbp - 112]    /* top */
    mov edx, 398
    add edx, DWORD PTR [rbp - 116]    /* bottom */
    mov eax, DWORD PTR [rip + ui_y0]
    cmp ecx, eax
    jge .Lvz_topok
    mov ecx, eax
.Lvz_topok:
    mov eax, DWORD PTR [rip + ui_y1]
    dec eax
    cmp edx, eax
    jle .Lvz_botok
    mov edx, eax
.Lvz_botok:
    cmp ecx, edx
    jg .Lvz_nextbar
    mov r14d, ecx
    mov r15d, edx
.Lvz_row:
    mov eax, r14d
    sub eax, 398
    test eax, eax
    jns .Lvz_absok
    neg eax
.Lvz_absok:
    imul eax, eax, 255
    xor edx, edx
    mov ecx, 58
    div ecx
    cmp eax, 255
    jle .Lvz_tok
    mov eax, 255
.Lvz_tok:
    mov DWORD PTR [rbp - 120], eax
    mov edi, DWORD PTR [rbp - 92]
    mov esi, C_ROSE
    mov edx, eax
    call ui_lerp_color
    mov DWORD PTR [rbp - 124], eax
    mov eax, DWORD PTR [rbp - 120]
    imul eax, eax, 150
    shr eax, 8
    mov ecx, 236
    sub ecx, eax
    mov DWORD PTR [rbp - 128], ecx
    /* centre column */
    mov edi, r13d
    mov esi, r14d
    mov edx, DWORD PTR [rbp - 124]
    mov ecx, DWORD PTR [rbp - 128]
    call ui_px
    /* soft edge columns */
    mov ecx, DWORD PTR [rbp - 128]
    imul ecx, ecx, 3
    shr ecx, 2
    mov DWORD PTR [rbp - 132], ecx
    lea edi, [r13d + 1]
    mov esi, r14d
    mov edx, DWORD PTR [rbp - 124]
    mov ecx, DWORD PTR [rbp - 132]
    call ui_px
    lea edi, [r13d + 2]
    mov esi, r14d
    mov edx, DWORD PTR [rbp - 124]
    mov ecx, DWORD PTR [rbp - 132]
    call ui_px
    inc r14d
    cmp r14d, r15d
    jle .Lvz_row
.Lvz_nextbar:
    inc DWORD PTR [rbp - 84]
    cmp DWORD PTR [rbp - 84], 64
    jl .Lvz_bar
.Lvz_done:
    add rsp, 144
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* TIMBRE DNA — eight rotary macro knobs                               */
/* ------------------------------------------------------------------ */
draw_macros:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 80
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 652
    jge .Lma_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 498
    jle .Lma_done
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov ecx, DWORD PTR [rax + UI_CUR_PRESET]
    mov DWORD PTR [rbp - 44], ecx
    mov edi, ecx
    call preset_get
    mov QWORD PTR [rbp - 56], rax         /* record */
    movzx ecx, byte ptr [rax + PR_CAT]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + rcx*4]      /* accent */
    mov DWORD PTR [rbp - 48], ebx
    /* header */
    movss xmm0, DWORD PTR [rip + .Lf_2_5]
    mov edi, 344
    mov esi, 514
    mov r8d, ebx
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_timbre]
    mov esi, 355
    mov edx, 519
    mov ecx, FONT_LABEL
    mov r8d, 0xE6DCCB
    mov r9d, 2
    call ui_text
    lea rdi, [rip + .Ls_macros]
    mov esi, 930
    mov edx, 519
    mov ecx, FONT_LABEL
    mov r8d, 0x5F646C
    mov r9d, 1
    call ui_text_right
    /* knobs */
    mov DWORD PTR [rbp - 60], 0           /* i */
.Lma_knob:
    mov r12d, DWORD PTR [rbp - 60]
    imul r13d, r12d, KNOB_DX
    add r13d, KNOB_X0                     /* cx */
    mov r14d, KNOB_CY                     /* cy */
    mov eax, r12d
    add eax, PR_M_WARMTH
    mov rcx, QWORD PTR [rbp - 56]
    movzx r15d, byte ptr [rcx + rax]     /* macro value 0..255 */
    mov DWORD PTR [rbp - 64], r15d
    /* idx_end = 90 + v*180/255 */
    mov eax, r15d
    imul eax, eax, 180
    xor edx, edx
    mov ecx, 255
    div ecx
    add eax, 90
    mov DWORD PTR [rbp - 68], eax
    /* tick marks at 90 / 180 / 270 */
    mov DWORD PTR [rbp - 76], 0
.Lma_tick:
    mov eax, DWORD PTR [rbp - 76]
    imul eax, eax, 90
    add eax, 90
    cmp eax, 240
    jl .Lma_tick_idx
    sub eax, 240
.Lma_tick_idx:
    lea rcx, [rip + ui_sin_tab]
    movsx edx, word ptr [rcx + rax*4]
    imul edx, edx, 26
    sar edx, 12
    add edx, r13d
    movsx esi, word ptr [rcx + rax*4 + 2]
    imul esi, esi, 26
    sar esi, 12
    add esi, r14d
    mov edi, edx
    movss xmm0, DWORD PTR [rip + .Lf_0_9]
    mov r8d, 0x4D545E
    mov r9d, 220
    call ui_disc
    inc DWORD PTR [rbp - 76]
    cmp DWORD PTR [rbp - 76], 3
    jl .Lma_tick
    /* track arc */
    mov edi, r13d
    mov esi, r14d
    mov edx, 90
    mov ecx, 270
    mov r8d, 21
    mov r9d, 0x2C343E
    mov r10d, 255
    movss xmm0, DWORD PTR [rip + .Lf_1_7]
    call ui_arc
    /* value glow arc + core arc */
    cmp DWORD PTR [rbp - 64], 0
    je .Lma_body
    mov edi, r13d
    mov esi, r14d
    mov edx, 90
    mov ecx, DWORD PTR [rbp - 68]
    mov r8d, 21
    mov r9d, DWORD PTR [rbp - 48]
    mov r10d, 46
    movss xmm0, DWORD PTR [rip + .Lf_2_8]
    call ui_arc
    mov edi, r13d
    mov esi, r14d
    mov edx, 90
    mov ecx, DWORD PTR [rbp - 68]
    mov r8d, 21
    mov r9d, DWORD PTR [rbp - 48]
    mov r10d, 255
    movss xmm0, DWORD PTR [rip + .Lf_1_9]
    call ui_arc
.Lma_body:
    /* rim, body, inner depth, accent core */
    movss xmm0, DWORD PTR [rip + .Lf_16_0]
    mov edi, r13d
    mov esi, r14d
    mov r8d, 0x303842
    mov r9d, 255
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_14_5]
    mov edi, r13d
    mov esi, r14d
    mov r8d, 0x0D1319
    mov r9d, 255
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_12_0]
    lea edi, [r13d - 1]
    lea esi, [r14d - 1]
    mov r8d, 0x19222C
    mov r9d, 190
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_5_0]
    mov edi, r13d
    mov esi, r14d
    mov r8d, DWORD PTR [rbp - 48]
    mov r9d, 34
    call ui_disc
    /* pointer line */
    mov r15d, DWORD PTR [rbp - 68]
    cmp r15d, 240
    jl .Lma_pidx
    sub r15d, 240
.Lma_pidx:
    lea rcx, [rip + ui_sin_tab]
    movsx r12d, word ptr [rcx + r15*4]     /* cos */
    movsx r15d, word ptr [rcx + r15*4 + 2] /* sin */
    mov DWORD PTR [rbp - 72], 5
.Lma_pline:
    mov eax, DWORD PTR [rbp - 72]
    imul edx, r12d, 1
    imul edx, eax
    sar edx, 12
    add edx, r13d
    mov edi, edx
    imul esi, r15d, 1
    imul esi, eax
    sar esi, 12
    add esi, r14d
    movss xmm0, DWORD PTR [rip + .Lf_1_2]
    mov r8d, 0xF4EAD7
    mov r9d, 255
    call ui_disc
    inc DWORD PTR [rbp - 72]
    cmp DWORD PTR [rbp - 72], 11
    jle .Lma_pline
    /* accent tip at radius 12.5 */
    mov eax, 25
    imul edx, r12d, 25
    sar edx, 13
    add edx, r13d
    mov edi, edx
    imul esi, r15d, 25
    sar esi, 13
    add esi, r14d
    movss xmm0, DWORD PTR [rip + .Lf_2_1]
    mov r8d, DWORD PTR [rbp - 48]
    mov r9d, 255
    call ui_disc
    /* label */
    mov rax, QWORD PTR [rip + .Lknob_ptrs]
    mov eax, DWORD PTR [rbp - 60]
    lea rcx, [rip + .Lknob_ptrs]
    mov rdi, QWORD PTR [rcx + rax*8]
    mov esi, r13d
    mov edx, 627
    mov ecx, FONT_LABEL
    mov r8d, 0x9B968D
    mov r9d, 1
    call ui_text_center
    /* value 0..100 */
    mov eax, DWORD PTR [rbp - 64]
    imul eax, eax, 100
    add eax, 127
    xor edx, edx
    mov ecx, 255
    div ecx
    lea rsi, [rip + ui_fmt3]
    mov edi, eax
    xor ecx, ecx
    call ui_itoa
    lea rdi, [rip + ui_fmt3]
    mov esi, r13d
    mov edx, 643
    mov ecx, FONT_LABEL
    mov r8d, DWORD PTR [rbp - 48]
    mov r9d, 1
    call ui_text_center
    inc DWORD PTR [rbp - 60]
    cmp DWORD PTR [rbp - 60], 8
    jl .Lma_knob
.Lma_done:
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* Cue browser panel                                                   */
/* ------------------------------------------------------------------ */
draw_cues:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 628
    jge .Lcu_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 132
    jle .Lcu_done
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov r12d, DWORD PTR [rax + UI_CUR_PRESET]
    mov r13d, DWORD PTR [rax + UI_CATEGORY]
    mov r14d, DWORD PTR [rax + UI_LIST_SCROLL]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + r13*4]     /* accent */
    /* shadow + panel */
    mov edi, 954
    mov esi, 152
    mov edx, 304
    mov ecx, 476
    mov r8d, 20
    mov r9d, 0x000000
    mov r10d, 90
    call ui_rrect
    mov DWORD PTR [rip + ui_gcol1], 0x0D131A
    mov DWORD PTR [rip + ui_gcol2], 0x0A0E14
    mov edi, CUE_X
    mov esi, CUE_Y
    mov edx, CUE_W
    mov ecx, CUE_H
    mov r8d, 18
    mov r9d, 240
    call ui_rrect_grad
    /* glow under active row */
    mov eax, r12d
    and eax, 255
    sub eax, r14d
    cmp eax, 0
    jl .Lcu_noglow
    cmp eax, 7
    jg .Lcu_noglow
    imul eax, eax, CUE_ROW_PITCH
    add eax, CUE_ROW_Y + 26
    mov edi, 1106
    mov esi, eax
    mov edx, 150
    mov ecx, 40
    mov r8d, ebx
    mov r9d, 26
    call ui_glow
.Lcu_noglow:
    mov edi, CUE_X
    mov esi, CUE_Y
    mov edx, CUE_W
    mov ecx, CUE_H
    mov r8d, 18
    mov r9d, 0x2C333C
    mov r10d, 255
    call ui_rrect_stroke
    /* header row (drawn above the panel) */
    lea rdi, [rip + .Ls_cueshead]
    mov esi, 960
    mov edx, 140
    mov ecx, FONT_LABEL
    mov r8d, 0x9A968E
    mov r9d, 2
    call ui_text
    lea rdi, [rip + ui_fmt2]
    mov eax, r12d
    and eax, 255
    lea edi, [eax + 1]
    lea rsi, [rip + ui_fmt2]
    mov ecx, 3
    call ui_itoa
    lea rsi, [rip + ui_fmt2]
    add rsi, rax
    mov rdi, rsi
    lea rsi, [rip + .Ls_cueof]
    call ui_stpcpy
    lea rdi, [rip + ui_fmt2]
    mov esi, CUE_X + CUE_W
    mov edx, 140
    mov ecx, FONT_LABEL
    mov r8d, ebx
    mov r9d, 1
    call ui_text_right
    /* rows */
    mov DWORD PTR [rbp - 44], 0          /* row i */
.Lcu_rowloop:
    mov r12d, DWORD PTR [rbp - 44]
    mov eax, r14d
    add eax, r12d                         /* local index */
    cmp eax, 255
    jg .Lcu_done
    mov DWORD PTR [rbp - 48], eax        /* local idx */
    imul r15d, r12d, CUE_ROW_PITCH
    add r15d, CUE_ROW_Y                  /* row y */
    lea ecx, [r15d + 53]
    cmp ecx, DWORD PTR [rip + ui_y0]
    jle .Lcu_nextrow
    cmp r15d, DWORD PTR [rip + ui_y1]
    jge .Lcu_nextrow
    /* preset record */
    mov eax, r13d
    shl eax, 8
    add eax, DWORD PTR [rbp - 48]
    mov edi, eax
    call preset_get
    mov QWORD PTR [rbp - 64], rax        /* record */
    /* active? */
    xor r12d, r12d
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov ecx, DWORD PTR [rax + UI_CUR_PRESET]
    and ecx, 255
    cmp ecx, DWORD PTR [rbp - 48]
    sete r12b
    mov DWORD PTR [rbp - 52], r12d       /* active */
    test r12d, r12d
    jz .Lcu_inactive
    mov edi, CUE_ROW_X
    mov esi, r15d
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 10
    mov r9d, ebx
    mov r10d, 26
    call ui_rrect
    mov edi, CUE_ROW_X
    mov esi, r15d
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 10
    mov r9d, ebx
    mov r10d, 110
    call ui_rrect_stroke
    mov edi, CUE_ROW_X
    lea esi, [r15d + 11]
    mov edx, 3
    mov ecx, 30
    mov r8d, 1
    mov r9d, ebx
    mov r10d, 255
    call ui_rrect
    jmp .Lcu_rowtext
.Lcu_inactive:
    mov edi, 982
    lea esi, [r15d + 55]
    mov edx, 1238
    lea ecx, [r15d + 56]
    mov r8d, 0x1A2028
    mov r9d, 255
    call ui_fill_rect
    /* subtle hover-less row field */
    mov edi, CUE_ROW_X
    mov esi, r15d
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 10
    mov r9d, 0x10161D
    mov r10d, 90
    call ui_rrect
.Lcu_rowtext:
    /* cue number */
    mov edi, DWORD PTR [rbp - 48]
    inc edi
    lea rsi, [rip + ui_fmt2]
    mov ecx, 3
    call ui_itoa
    lea rdi, [rip + ui_fmt2]
    mov esi, 980
    lea edx, [r15d + 22]
    mov ecx, FONT_LABEL
    mov r8d, 0x626770
    cmp DWORD PTR [rbp - 52], 0
    je .Lcu_numok
    mov r8d, ebx
.Lcu_numok:
    mov r9d, 1
    call ui_text
    /* cue name */
    mov rdi, QWORD PTR [rbp - 64]
    lea rsi, [rip + ui_fmt2]
    call preset_build_name
    lea rdi, [rip + ui_fmt2]
    mov esi, 1006
    lea edx, [r15d + 24]
    mov ecx, FONT_CUE
    mov r8d, 0xC9C0B2
    cmp DWORD PTR [rbp - 52], 0
    je .Lcu_nameok
    mov r8d, C_IVORY
.Lcu_nameok:
    xor r9d, r9d
    call ui_text
    /* texture hint, clipped with ellipsis */
    mov rdi, QWORD PTR [rbp - 64]
    lea rsi, [rip + ui_fmt3]
    call preset_build_texture
    push 1238
    lea rdi, [rip + ui_fmt3]
    mov esi, 1006
    lea edx, [r15d + 42]
    mov ecx, FONT_LABEL
    mov r8d, 0x6D7078
    cmp DWORD PTR [rbp - 52], 0
    je .Lcu_texok
    mov r8d, 0xD8B783
.Lcu_texok:
    xor r9d, r9d
    call ui_text_clip
    add rsp, 8
.Lcu_nextrow:
    inc DWORD PTR [rbp - 44]
    cmp DWORD PTR [rbp - 44], 8
    jl .Lcu_rowloop
.Lcu_done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* Bottom play surface: octave controls + two-octave piano             */
/* ------------------------------------------------------------------ */
draw_keyboard:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    mov eax, DWORD PTR [rip + ui_y0]
    cmp eax, 790
    jge .Lkb_done
    mov eax, DWORD PTR [rip + ui_y1]
    cmp eax, 658
    jle .Lkb_done
    mov rax, QWORD PTR [rip + ui_ctxp]
    mov ecx, DWORD PTR [rax + UI_OCTAVE]
    mov DWORD PTR [rbp - 44], ecx       /* octave */
    mov ecx, DWORD PTR [rax + UI_NOTE]
    mov DWORD PTR [rbp - 48], ecx       /* note */
    mov ecx, DWORD PTR [rax + UI_PLAYING]
    mov DWORD PTR [rbp - 52], ecx       /* playing */
    mov ecx, DWORD PTR [rax + UI_CATEGORY]
    lea rdx, [rip + ui_accents]
    mov ebx, DWORD PTR [rdx + rcx*4]    /* accent */
    mov DWORD PTR [rbp - 56], ebx
    mov eax, DWORD PTR [rbp - 44]
    inc eax
    imul eax, eax, 12
    mov DWORD PTR [rbp - 60], eax       /* base midi */
    /* panel */
    mov edi, 318
    mov esi, 662
    mov edx, 940
    mov ecx, 128
    mov r8d, 20
    mov r9d, 0x000000
    mov r10d, 90
    call ui_rrect
    mov DWORD PTR [rip + ui_gcol1], 0x0D131A
    mov DWORD PTR [rip + ui_gcol2], 0x090D12
    mov edi, KBD_X
    mov esi, KBD_Y
    mov edx, KBD_W
    mov ecx, KBD_H
    mov r8d, 18
    mov r9d, 240
    call ui_rrect_grad
    mov edi, KBD_X
    mov esi, KBD_Y
    mov edx, KBD_W
    mov ecx, KBD_H
    mov r8d, 18
    mov r9d, 0x272E37
    mov r10d, 255
    call ui_rrect_stroke
    /* left controls */
    lea rdi, [rip + .Ls_playsurf]
    mov esi, 340
    mov edx, 688
    mov ecx, FONT_LABEL
    mov r8d, 0x9A968E
    mov r9d, 2
    call ui_text
    /* octave - button */
    movss xmm0, DWORD PTR [rip + .Lf_16_0]
    mov edi, OCT_M_CX
    mov esi, OCT_CY
    mov r8d, 0x3C454F
    mov r9d, 255
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_14_5]
    mov edi, OCT_M_CX
    mov esi, OCT_CY
    mov r8d, 0x121922
    mov r9d, 255
    call ui_disc
    mov edi, OCT_M_CX - 5
    mov esi, OCT_CY - 1
    mov edx, OCT_M_CX + 5
    mov ecx, OCT_CY + 1
    mov r8d, 0xE7DCC9
    mov r9d, 255
    call ui_fill_rect
    /* octave + button */
    movss xmm0, DWORD PTR [rip + .Lf_16_0]
    mov edi, OCT_P_CX
    mov esi, OCT_CY
    mov r8d, 0x3C454F
    mov r9d, 255
    call ui_disc
    movss xmm0, DWORD PTR [rip + .Lf_14_5]
    mov edi, OCT_P_CX
    mov esi, OCT_CY
    mov r8d, 0x121922
    mov r9d, 255
    call ui_disc
    mov edi, OCT_P_CX - 5
    mov esi, OCT_CY - 1
    mov edx, OCT_P_CX + 5
    mov ecx, OCT_CY + 1
    mov r8d, 0xE7DCC9
    mov r9d, 255
    call ui_fill_rect
    mov edi, OCT_P_CX - 1
    mov esi, OCT_CY - 5
    mov edx, OCT_P_CX + 1
    mov ecx, OCT_CY + 5
    mov r8d, 0xE7DCC9
    mov r9d, 255
    call ui_fill_rect
    /* octave label + value */
    lea rdi, [rip + .Ls_octave]
    mov esi, 403
    mov edx, 712
    mov ecx, FONT_LABEL
    mov r8d, 0x7C7D7C
    mov r9d, 1
    call ui_text_center
    lea rsi, [rip + ui_fmt3]
    mov edi, DWORD PTR [rbp - 44]
    mov ecx, 2
    call ui_itoa
    lea rdi, [rip + ui_fmt3]
    mov esi, 403
    mov edx, 729
    mov ecx, FONT_CUE
    mov r8d, 0xE9B86B
    mov r9d, 1
    call ui_text_center
    lea rdi, [rip + .Ls_zx]
    mov esi, 340
    mov edx, 752
    mov ecx, FONT_LABEL
    mov r8d, 0x656A72
    xor r9d, r9d
    call ui_text
    lea rdi, [rip + .Ls_ak]
    mov esi, 340
    mov edx, 768
    mov ecx, FONT_LABEL
    mov r8d, 0x656A72
    xor r9d, r9d
    call ui_text
    /* white keys */
    mov DWORD PTR [rbp - 64], 0          /* j */
.Lkb_white:
    mov r12d, DWORD PTR [rbp - 64]
    mov r13d, r12d
    cmp r13d, 7
    jl .Lkb_wpos_ok
    sub r13d, 7
.Lkb_wpos_ok:
    /* r13d = position 0..6, octave bit = j>=7 */
    lea rdx, [rip + .Ls_white_semi]
    movzx eax, byte ptr [rdx + r13]
    xor ecx, ecx
    cmp r12d, 7
    jl .Lkb_woct_ok
    add eax, 12
.Lkb_woct_ok:
    add eax, DWORD PTR [rbp - 60]
    mov DWORD PTR [rbp - 68], eax        /* note value */
    mov r14d, eax
    /* active & selected flags -> r15d bits: 1 active, 2 selected */
    xor r15d, r15d
    cmp r14d, DWORD PTR [rbp - 48]
    jne .Lkb_wflags
    cmp DWORD PTR [rbp - 52], 0
    je .Lkb_wsel
    or r15d, 1
    jmp .Lkb_wflags
.Lkb_wsel:
    or r15d, 2
.Lkb_wflags:
    mov DWORD PTR [rbp - 72], r15d
    /* x = 490 + j*54 */
    imul r14d, r12d, KEY_W
    add r14d, KEY_X0
    mov DWORD PTR [rbp - 76], r14d
    /* glow for active key */
    test r15d, 1
    jz .Lkb_wnoglow
    lea edi, [r14d - 3]
    mov esi, KEY_Y0 - 1
    mov edx, KEY_W + 6
    mov ecx, KEY_H + 1
    mov r8d, 8
    mov r9d, DWORD PTR [rbp - 56]
    mov r10d, 48
    call ui_rrect
.Lkb_wnoglow:
    /* colors */
    test r15d, 1
    jz .Lkb_wnormal
    mov edi, DWORD PTR [rbp - 56]
    mov esi, 0xF7EBD2
    mov edx, 130
    call ui_lerp_color
    mov DWORD PTR [rip + ui_gcol1], eax
    mov eax, DWORD PTR [rbp - 56]
    mov DWORD PTR [rip + ui_gcol2], eax
    jmp .Lkb_wfill
.Lkb_wnormal:
    mov DWORD PTR [rip + ui_gcol1], 0xE9E0D0
    mov DWORD PTR [rip + ui_gcol2], 0xCBBFAB
.Lkb_wfill:
    mov edi, r14d
    mov esi, KEY_Y0
    mov edx, KEY_W
    mov ecx, KEY_H
    mov r8d, 6
    mov r9d, 255
    call ui_rrect_grad
    /* stroke: dark outline, or accent for selected, accent for active */
    mov edi, r14d
    mov esi, KEY_Y0
    mov edx, KEY_W
    mov ecx, KEY_H
    mov r8d, 6
    mov r9d, 0x2F2922
    mov r10d, 120
    call ui_rrect_stroke
    test r15d, 2
    jz .Lkb_wlabel
    mov edi, r14d
    mov esi, KEY_Y0
    mov edx, KEY_W
    mov ecx, KEY_H
    mov r8d, 6
    mov r9d, DWORD PTR [rbp - 56]
    mov r10d, 255
    call ui_rrect_stroke
.Lkb_wlabel:
    test r13d, r13d
    jnz .Lkb_wnext
    /* C label */
    mov byte ptr [rip + ui_fmt3], 'C'
    mov edi, DWORD PTR [rbp - 44]
    cmp r12d, 7
    jl .Lkb_coct
    inc edi
.Lkb_coct:
    lea rsi, [rip + ui_fmt3 + 1]
    mov ecx, 1
    call ui_itoa
    lea rdi, [rip + ui_fmt3]
    mov esi, DWORD PTR [rbp - 76]
    add esi, 8
    mov edx, KEY_Y0 + 86
    mov ecx, FONT_LABEL
    mov r8d, 0x8B7E6B
    test DWORD PTR [rbp - 72], 1
    jz .Lkb_clabel
    mov r8d, 0x3B2A11
.Lkb_clabel:
    xor r9d, r9d
    call ui_text
.Lkb_wnext:
    inc DWORD PTR [rbp - 64]
    cmp DWORD PTR [rbp - 64], 14
    jl .Lkb_white
    /* black keys: outer loop o=0..1 stored rbp-64, k loop rbp-80 */
    mov DWORD PTR [rbp - 64], 0          /* octave */
.Lkb_boct:
    mov DWORD PTR [rbp - 80], 0          /* k */
.Lkb_bkey:
    mov r12d, DWORD PTR [rbp - 64]
    mov r13d, DWORD PTR [rbp - 80]
    lea rdx, [rip + .Ls_black_pos]
    movzx eax, byte ptr [rdx + r13]
    mov ecx, r12d
    imul ecx, ecx, 7
    add eax, ecx
    inc eax                              /* boundary white index */
    imul eax, eax, KEY_W
    add eax, KEY_X0
    sub eax, BLACK_W / 2
    mov DWORD PTR [rbp - 76], eax        /* black x */
    lea rdx, [rip + .Ls_black_semi]
    movzx eax, byte ptr [rdx + r13]
    imul ecx, r12d, 12
    add eax, ecx
    add eax, DWORD PTR [rbp - 60]        /* note value */
    mov r14d, eax
    xor r15d, r15d
    cmp eax, DWORD PTR [rbp - 48]
    jne .Lkb_bflags
    cmp DWORD PTR [rbp - 52], 0
    je .Lkb_bflags
    or r15d, 1
.Lkb_bflags:
    mov DWORD PTR [rbp - 72], r15d
    mov r12d, DWORD PTR [rbp - 76]
    test r15d, r15d
    jz .Lkb_bnoglow
    lea edi, [r12d - 3]
    mov esi, KEY_Y0 - 1
    mov edx, BLACK_W + 6
    mov ecx, BLACK_H + 2
    mov r8d, 8
    mov r9d, DWORD PTR [rbp - 56]
    mov r10d, 60
    call ui_rrect
.Lkb_bnoglow:
    test r15d, r15d
    jz .Lkb_bnormal
    mov edi, DWORD PTR [rbp - 56]
    mov esi, 0xFFFFFF
    mov edx, 80
    call ui_lerp_color
    mov DWORD PTR [rip + ui_gcol1], eax
    mov eax, DWORD PTR [rbp - 56]
    mov DWORD PTR [rip + ui_gcol2], eax
    jmp .Lkb_bfill
.Lkb_bnormal:
    mov DWORD PTR [rip + ui_gcol1], 0x252E39
    mov DWORD PTR [rip + ui_gcol2], 0x080B0E
.Lkb_bfill:
    mov edi, r12d
    mov esi, KEY_Y0
    mov edx, BLACK_W
    mov ecx, BLACK_H
    mov r8d, 5
    mov r9d, 255
    call ui_rrect_grad
    mov edi, r12d
    mov esi, KEY_Y0
    mov edx, BLACK_W
    mov ecx, BLACK_H
    mov r8d, 5
    mov r9d, 0x3C4652
    mov r10d, 150
    call ui_rrect_stroke
    inc DWORD PTR [rbp - 80]
    cmp DWORD PTR [rbp - 80], 5
    jl .Lkb_bkey
    inc DWORD PTR [rbp - 64]
    cmp DWORD PTR [rbp - 64], 2
    jl .Lkb_boct
.Lkb_done:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.globl ui_render_band
ui_render_band:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov QWORD PTR [rip + ui_ctxp], rdi
    mov QWORD PTR [rip + ui_fb], rdx
    mov eax, esi
    mov DWORD PTR [rip + ui_y0], eax
    add eax, UI_BAND_H
    mov DWORD PTR [rip + ui_y1], eax
    call draw_background
    call draw_sidebar
    call draw_topbar
    call draw_hero
    call draw_controls
    call draw_visualizer
    call draw_macros
    call draw_cues
    call draw_keyboard
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* Input helpers                                                       */
/* ------------------------------------------------------------------ */
/* ui_scroll_fix(rdi=ctx): keep selected cue visible in the 8-row list */
ui_scroll_fix:
    mov eax, DWORD PTR [rdi + UI_CUR_PRESET]
    and eax, 255
    mov ecx, DWORD PTR [rdi + UI_LIST_SCROLL]
    cmp eax, ecx
    jge .Lsf_hi
    mov DWORD PTR [rdi + UI_LIST_SCROLL], eax
    ret
.Lsf_hi:
    lea edx, [ecx + 7]
    cmp eax, edx
    jle .Lsf_ok
    lea edx, [eax - 7]
    mov DWORD PTR [rdi + UI_LIST_SCROLL], edx
.Lsf_ok:
    ret

/* ui_octave_shift(rdi=ctx, esi=delta) -> eax=changed; transposes note */
ui_octave_shift:
    mov eax, DWORD PTR [rdi + UI_OCTAVE]
    add eax, esi
    cmp eax, 2
    jl .Los_no
    cmp eax, 6
    jg .Los_no
    mov ecx, DWORD PTR [rdi + UI_OCTAVE]
    inc ecx
    imul ecx, ecx, 12
    mov DWORD PTR [rdi + UI_OCTAVE], eax
    inc eax
    imul eax, eax, 12
    mov edx, DWORD PTR [rdi + UI_NOTE]
    sub edx, ecx
    test edx, edx
    jns .Los_rel
    xor edx, edx
.Los_rel:
    cmp edx, 23
    jle .Los_relok
    mov edx, 23
.Los_relok:
    add eax, edx
    mov DWORD PTR [rdi + UI_NOTE], eax
    mov eax, 1
    ret
.Los_no:
    xor eax, eax
    ret

/* ------------------------------------------------------------------ */
/* ui_click(ctx, x, y) -> eax changed                                  */
/* ------------------------------------------------------------------ */
.globl ui_click
ui_click:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13d, esi
    mov r14d, edx
    /* 1. feel rows */
    cmp r13d, CAT_X
    jl .Lck_controls
    cmp r13d, CAT_X + CAT_W
    jg .Lck_controls
    cmp r14d, CAT_Y
    jl .Lck_controls
    cmp r14d, CAT_Y + 16*CAT_PITCH
    jge .Lck_controls
    mov eax, r14d
    sub eax, CAT_Y
    shr eax, 5
    mov ebx, eax                    /* new category */
    mov edx, DWORD PTR [r12 + UI_CUR_PRESET]
    mov r15d, DWORD PTR [r12 + UI_LIST_SCROLL]
    shl eax, 8
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_CATEGORY], ebx
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
    cmp edx, eax
    jne .Lck_ret1
    test r15d, r15d
    jnz .Lck_ret1
    jmp .Lck_ret0
.Lck_controls:
    /* 2. play pill */
    cmp r13d, PLAY_X
    jl .Lck_rounds
    cmp r13d, PLAY_X + PLAY_W
    jge .Lck_rounds
    cmp r14d, PLAY_Y
    jl .Lck_rounds
    cmp r14d, PLAY_Y + PLAY_H
    jge .Lck_rounds
    xor DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Lck_ret1
.Lck_rounds:
    mov eax, r13d
    sub eax, PREV_CX
    imul eax, eax
    mov ecx, r14d
    sub ecx, CTRL_CY
    imul ecx, ecx
    add eax, ecx
    cmp eax, 484
    jle .Lck_prev
    mov eax, r13d
    sub eax, NEXT_CX
    imul eax, eax
    add eax, ecx
    cmp eax, 484
    jle .Lck_next
    jmp .Lck_cues
.Lck_prev:
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_CUR_PRESET]
    and ecx, 255
    dec ecx
    and ecx, 255
    add eax, ecx
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov rdi, r12
    call ui_scroll_fix
    jmp .Lck_ret1
.Lck_next:
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_CUR_PRESET]
    and ecx, 255
    inc ecx
    and ecx, 255
    add eax, ecx
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov rdi, r12
    call ui_scroll_fix
    jmp .Lck_ret1
.Lck_cues:
    /* 3. cue rows */
    cmp r13d, CUE_ROW_X
    jl .Lck_keyboard
    cmp r13d, CUE_ROW_X + CUE_ROW_W
    jge .Lck_keyboard
    cmp r14d, CUE_ROW_Y
    jl .Lck_keyboard
    cmp r14d, CUE_ROW_Y + 8*CUE_ROW_PITCH
    jge .Lck_keyboard
    mov eax, r14d
    sub eax, CUE_ROW_Y
    xor edx, edx
    mov ecx, CUE_ROW_PITCH
    div ecx
    cmp edx, CUE_ROW_H + 1
    jg .Lck_ret0
    mov ebx, eax
    mov eax, DWORD PTR [r12 + UI_LIST_SCROLL]
    add eax, ebx
    cmp eax, 255
    jg .Lck_ret0
    mov ecx, DWORD PTR [r12 + UI_CUR_PRESET]
    and ecx, 255
    cmp ecx, eax
    je .Lck_ret0
    mov edx, DWORD PTR [r12 + UI_CATEGORY]
    shl edx, 8
    add eax, edx
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    jmp .Lck_ret1
.Lck_keyboard:
    /* 4. octave controls */
    mov eax, r13d
    sub eax, OCT_M_CX
    imul eax, eax
    mov ecx, r14d
    sub ecx, OCT_CY
    imul ecx, ecx
    add eax, ecx
    cmp eax, 289
    jle .Lck_octdown
    mov eax, r13d
    sub eax, OCT_P_CX
    imul eax, eax
    add eax, ecx
    cmp eax, 289
    jle .Lck_octup
    jmp .Lck_keys
.Lck_octdown:
    mov rdi, r12
    mov esi, -1
    call ui_octave_shift
    jmp .Lck_ret
.Lck_octup:
    mov rdi, r12
    mov esi, 1
    call ui_octave_shift
    jmp .Lck_ret
.Lck_keys:
    /* 5. piano keys */
    cmp r14d, KEY_Y0
    jl .Lck_ret0
    cmp r14d, KEY_Y0 + KEY_H
    jge .Lck_ret0
    /* black keys first */
    xor r15d, r15d
.Lck_boct:
    xor ebx, ebx
.Lck_bk:
    lea rdx, [rip + .Ls_black_pos]
    movzx eax, byte ptr [rdx + rbx]
    mov ecx, r15d
    imul ecx, ecx, 7
    add eax, ecx
    inc eax
    imul eax, eax, KEY_W
    add eax, KEY_X0
    sub eax, BLACK_W / 2
    cmp r13d, eax
    jl .Lck_bnext
    lea ecx, [eax + BLACK_W]
    cmp r13d, ecx
    jge .Lck_bnext
    cmp r14d, KEY_Y0 + BLACK_H
    jge .Lck_bnext
    lea rdx, [rip + .Ls_black_semi]
    movzx eax, byte ptr [rdx + rbx]
    mov ecx, r15d
    imul ecx, ecx, 12
    add eax, ecx
    mov ecx, DWORD PTR [r12 + UI_OCTAVE]
    inc ecx
    imul ecx, ecx, 12
    add eax, ecx
    mov DWORD PTR [r12 + UI_NOTE], eax
    mov DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Lck_ret1
.Lck_bnext:
    inc ebx
    cmp ebx, 5
    jl .Lck_bk
    inc r15d
    cmp r15d, 2
    jl .Lck_boct
    /* white keys */
    cmp r13d, KEY_X0
    jl .Lck_ret0
    cmp r13d, KEY_X0 + 14*KEY_W
    jge .Lck_ret0
    mov eax, r13d
    sub eax, KEY_X0
    xor edx, edx
    mov ecx, KEY_W
    div ecx
    mov ebx, eax
    xor r15d, r15d
    cmp ebx, 7
    jl .Lck_wpos
    sub ebx, 7
    mov r15d, 1
.Lck_wpos:
    lea rdx, [rip + .Ls_white_semi]
    movzx eax, byte ptr [rdx + rbx]
    mov ecx, r15d
    imul ecx, ecx, 12
    add eax, ecx
    mov ecx, DWORD PTR [r12 + UI_OCTAVE]
    inc ecx
    imul ecx, ecx, 12
    add eax, ecx
    mov DWORD PTR [r12 + UI_NOTE], eax
    mov DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Lck_ret1
.Lck_ret0:
    xor eax, eax
    jmp .Lck_ret
.Lck_ret1:
    mov eax, 1
.Lck_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ------------------------------------------------------------------ */
/* ui_key(ctx, keysym) -> eax changed                                  */
/* ------------------------------------------------------------------ */
.globl ui_key
ui_key:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13d, esi
    cmp r13d, XK_LEFT
    je .Luk_prev
    cmp r13d, XK_RIGHT
    je .Luk_next
    cmp r13d, XK_UP
    je .Luk_catprev
    cmp r13d, XK_DOWN
    je .Luk_catnext
    cmp r13d, XK_SPACE
    je .Luk_toggle
    cmp r13d, XK_RETURN
    je .Luk_toggle
    cmp r13d, 'z'
    je .Luk_octdown
    cmp r13d, 'Z'
    je .Luk_octdown
    cmp r13d, 'x'
    je .Luk_octup
    cmp r13d, 'X'
    je .Luk_octup
    /* note keys */
    cmp r13d, 127
    ja .Luk_ret0
    lea rdx, [rip + ui_keymap]
    movzx eax, byte ptr [rdx + r13]
    cmp eax, 255
    je .Luk_ret0
    mov ecx, DWORD PTR [r12 + UI_OCTAVE]
    inc ecx
    imul ecx, ecx, 12
    add eax, ecx
    mov DWORD PTR [r12 + UI_NOTE], eax
    mov DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Luk_ret1
.Luk_prev:
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_CUR_PRESET]
    and ecx, 255
    dec ecx
    and ecx, 255
    add eax, ecx
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov rdi, r12
    call ui_scroll_fix
    jmp .Luk_ret1
.Luk_next:
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_CUR_PRESET]
    and ecx, 255
    inc ecx
    and ecx, 255
    add eax, ecx
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov rdi, r12
    call ui_scroll_fix
    jmp .Luk_ret1
.Luk_catprev:
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    dec eax
    and eax, 15
    jmp .Luk_setcat
.Luk_catnext:
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    inc eax
    and eax, 15
.Luk_setcat:
    mov DWORD PTR [r12 + UI_CATEGORY], eax
    shl eax, 8
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
    jmp .Luk_ret1
.Luk_toggle:
    xor DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Luk_ret1
.Luk_octdown:
    mov rdi, r12
    mov esi, -1
    call ui_octave_shift
    jmp .Luk_ret
.Luk_octup:
    mov rdi, r12
    mov esi, 1
    call ui_octave_shift
    jmp .Luk_ret
.Luk_ret0:
    xor eax, eax
    jmp .Luk_ret
.Luk_ret1:
    mov eax, 1
.Luk_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .note.GNU-stack,"",@progbits
