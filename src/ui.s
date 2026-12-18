/* CELLULOID 86 — Luxury Scoring-Stage Console (pure x86-64 software renderer).
 * 1280x800 pixels, rendered in 50 independent 16-row bands (81,920 B buffer).
 * Zero libc, zero external graphics library. Pixel format: 0x00RRGGBB.
 */
.intel_syntax noprefix
.include "celluloid.inc"

/* ------------------------------------------------------------------ */
/* Palette (brushed obsidian, warm champagne ivory, unified feel LEDs) */
/* ------------------------------------------------------------------ */
.equ C_INK,         0x06080C
.equ C_INK2,        0x0A0E14
.equ C_SIDEBAR,     0x090C11
.equ C_PANEL,       0x0C1118
.equ C_PANEL_HI,    0x121821
.equ C_WELL,        0x05080B
.equ C_BORDER,      0x222933
.equ C_BORDER_HI,   0x313B48
.equ C_SPECULAR,    0xFFFFFF
.equ C_IVORY,       0xF5EFE3
.equ C_IVORY_DIM,   0xD8CFC0
.equ C_SECONDARY,   0xAAA397
.equ C_MUTED,       0x828992
.equ C_FAINT,       0x636B76
.equ C_GOLD,        0xEBB966
.equ C_GOLD_LIGHT,  0xF8DDA6
.equ C_DARKTXT,     0x15110B
.equ C_FELT_RED,    0x5A1E22
.equ C_METER_HOT,   0xE86A54
.equ C_METER_WARN,  0xEBB966

/* ------------------------------------------------------------------ */
/* Master Layout Constants (shared by renderer & hit-testing)          */
/* ------------------------------------------------------------------ */
.equ SIDEBAR_W,     236
.equ CAT_X,         12
.equ CAT_Y,         122
.equ CAT_PITCH,     34
.equ CAT_W,         212
.equ CAT_H,         30

.equ TOPBAR_H,      48
.equ SHUF_X,        818
.equ SHUF_Y,        10
.equ SHUF_W,        88
.equ SHUF_H,        28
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
.equ FLT_X,         946
.equ FLT_Y,         92
.equ FLT_W,         302
.equ FLT_H,         26
.equ CUE_ROW_X,     946
.equ CUE_ROW_Y,     128
.equ CUE_ROW_W,     302
.equ CUE_ROW_H,     58
.equ CUE_ROW_PITCH, 64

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
.equ KNOB_R,        26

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

/* UI internal font ids (matches tools/gen_fonts.py) */
.equ FONT_DISPLAY,  0
.equ FONT_ITALIC,   1
.equ FONT_UI,       2
.equ FONT_LABEL,    3
.equ FONT_CUE,      4
.equ FONT_BRAND,    5
.equ FONT_VAL,      6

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
.Lf_24_0:   .float 24.0
.Lf_26_0:   .float 26.0
.Lf_28_0:   .float 28.0
.Lf_18_0:   .float 18.0
.Lf_18_5:   .float 18.5
.Lf_19_0:   .float 19.0
.Lf_22_0:   .float 22.0
.Lf_2_6:    .float 2.6
.Lf_1_8:    .float 1.8
.Lf_1_4:    .float 1.4
.Lf_3_5:    .float 3.5

/* 16 curated cinema-grade unified feel accents */
.globl ui_accents
ui_accents:
    .long 0xEBB966, 0xD95858, 0x7FA2C8, 0xE6A1A3
    .long 0xD8A366, 0xD5D985, 0xDF8E54, 0xA9BA6E
    .long 0xCE7082, 0x6FB1B5, 0x90A3B8, 0xEC6246
    .long 0xC49EE0, 0xF0BA72, 0xD9B462, 0xF2D49B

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

/* Archetype full & short badge names (0..15) */
.Ltex_full_ptrs:
    .quad .Ltf_0,.Ltf_1,.Ltf_2,.Ltf_3,.Ltf_4,.Ltf_5,.Ltf_6,.Ltf_7
    .quad .Ltf_8,.Ltf_9,.Ltf_10,.Ltf_11,.Ltf_12,.Ltf_13,.Ltf_14,.Ltf_15
.Ltf_0:  .asciz "FELT PIANO"
.Ltf_1:  .asciz "STRINGS"
.Ltf_2:  .asciz "GLASS BELLS"
.Ltf_3:  .asciz "FM BELLS"
.Ltf_4:  .asciz "SUB PULSE"
.Ltf_5:  .asciz "BRASS SWELL"
.Ltf_6:  .asciz "CHOIR PAD"
.Ltf_7:  .asciz "HARP"
.Ltf_8:  .asciz "BREATHY FLUTE"
.Ltf_9:  .asciz "ORGAN"
.Ltf_10: .asciz "SUPERSAW"
.Ltf_11: .asciz "NOISE BED"
.Ltf_12: .asciz "ARP PULSE"
.Ltf_13: .asciz "WARM BASS"
.Ltf_14: .asciz "DRONE"
.Ltf_15: .asciz "HYBRID HIT"

.Ltex_tag_ptrs:
    .quad .Ltt_0,.Ltt_1,.Ltt_2,.Ltt_3,.Ltt_4,.Ltt_5,.Ltt_6,.Ltt_7
    .quad .Ltt_8,.Ltt_9,.Ltt_10,.Ltt_11,.Ltt_12,.Ltt_13,.Ltt_14,.Ltt_15
.Ltt_0:  .asciz "PIANO"
.Ltt_1:  .asciz "STR"
.Ltt_2:  .asciz "GLASS"
.Ltt_3:  .asciz "FM"
.Ltt_4:  .asciz "SUB"
.Ltt_5:  .asciz "BRASS"
.Ltt_6:  .asciz "CHOIR"
.Ltt_7:  .asciz "HARP"
.Ltt_8:  .asciz "FLUTE"
.Ltt_9:  .asciz "ORGAN"
.Ltt_10: .asciz "SAW"
.Ltt_11: .asciz "NOISE"
.Ltt_12: .asciz "ARP"
.Ltt_13: .asciz "BASS"
.Ltt_14: .asciz "DRONE"
.Ltt_15: .asciz "HIT"

.Leng_ptrs:
    .quad .Le_0,.Le_1,.Le_2,.Le_3,.Le_4,.Le_5,.Le_6,.Le_7
.Le_0: .asciz "ANALOG"
.Le_1: .asciz "ENSEMBLE"
.Le_2: .asciz "FM BELL"
.Le_3: .asciz "FORMANT"
.Le_4: .asciz "PLUCK"
.Le_5: .asciz "SUB BASS"
.Le_6: .asciz "DRAWBAR"
.Le_7: .asciz "HYBRID"

.Lflt_ptrs:
    .quad .Lf_0,.Lf_1,.Lf_2,.Lf_3,.Lf_4
.Lf_0: .asciz "LP24"
.Lf_1: .asciz "LP12"
.Lf_2: .asciz "BP"
.Lf_3: .asciz "HP"
.Lf_4: .asciz "NOTCH"

.Lwave_ptrs:
    .quad .Lw_0,.Lw_1,.Lw_2,.Lw_3,.Lw_4,.Lw_5,.Lw_6,.Lw_7
.Lw_0: .asciz "SIN"
.Lw_1: .asciz "TRI"
.Lw_2: .asciz "SAW"
.Lw_3: .asciz "SQR"
.Lw_4: .asciz "PLS"
.Lw_5: .asciz "SSAW"
.Lw_6: .asciz "HOL"
.Lw_7: .asciz "HYB"

.Llfo_ptrs:
    .quad .Ll_0,.Ll_1,.Ll_2,.Ll_3,.Ll_4
.Ll_0: .asciz "SIN"
.Ll_1: .asciz "TRI"
.Ll_2: .asciz "SAW"
.Ll_3: .asciz "SQR"
.Ll_4: .asciz "S&H"

.Lvoice_ptrs:
    .quad .Lv_0,.Lv_1,.Lv_2,.Lv_3
.Lv_0: .asciz "1"
.Lv_1: .asciz "5TH"
.Lv_2: .asciz "TRI"
.Lv_3: .asciz "OPEN"

.Ls_brand:      .asciz "Celluloid"
.Ls_86:         .asciz "86"
.Ls_tagline:    .asciz "FILM SCORE SYNTH"
.Ls_feelib:     .asciz "FEEL LIBRARY"
.Ls_16feels:    .asciz "16"
.Ls_scoreeng:   .asciz "SCORING CONSOLE"
.Ls_engineinfo: .asciz "48 kHz \xc2\xb7 16V \xc2\xb7 SSE2 \xc2\xb7 4096 CUES"
.Ls_random:     .asciz "RANDOM"
.Ls_export:     .asciz "EXPORT WAV"
.Ls_saved:      .asciz "SAVED WAV"
.Ls_expfail:    .asciz "EXP FAIL"
.Ls_live:       .asciz "LIVE AUDIO"
.Ls_offline:    .asciz "OFFLINE \xc2\xb7 WAV READY"
.Ls_pure:       .asciz "PURE x86-64 ASSEMBLY"
.Ls_zero:       .asciz "48 kHz \xc2\xb7 16V \xc2\xb7 SSE2"
.Ls_edition:    .asciz "ZERO LIBC \xc2\xb7 v2.0"
.Ls_feel:       .asciz "FEEL "
.Ls_dotsep:     .asciz " \xc2\xb7 "
.Ls_slash:      .asciz " / "
.Ls_cue:        .asciz "CUE "
.Ls_of:         .asciz " OF "
.Ls_audition:   .asciz "AUDITION"
.Ls_playing:    .asciz "PLAYING"
.Ls_reset:      .asciz "RESET"
.Ls_sigscope:   .asciz "SIGNAL SCOPE"
.Ls_sigprev:    .asciz "SIGNAL PREVIEW"
.Ls_lr_lbl:     .asciz "L / R"
.Ls_l_ch:       .asciz "L"
.Ls_r_ch:       .asciz "R"
.Ls_adsr_lbl:   .asciz "ADSR"
.Ls_flt_lbl:    .asciz "FILTER"
.Ls_eng_k:      .asciz "ENG "
.Ls_osc_k:      .asciz "OSC "
.Ls_flt_k:      .asciz "FLT "
.Ls_rev_k:      .asciz "REV "
.Ls_dly_k:      .asciz "DLY "
.Ls_shm_k:      .asciz "SHM "
.Ls_env_k:      .asciz "A "
.Ls_rel_k:      .asciz " R "
.Ls_lfo_k:      .asciz "LFO "
.Ls_hz:         .asciz "Hz"
.Ls_khz:        .asciz "k"
.Ls_pct:        .asciz "%"
.Ls_ms:         .asciz "ms"
.Ls_sec:        .asciz "s"
.Ls_timbre:     .asciz "TIMBRE DNA"
.Ls_macros_h:   .asciz "DRAG KNOBS \xc2\xb7 DBL-CLICK / R RESET"
.Ls_modified:   .asciz "MODIFIED"
.Ls_cueshead:   .asciz "CUE LIBRARY"
.Ls_all_tex:    .asciz "ALL TEXTURES"
.Ls_playsurf:   .asciz "PLAY SURFACE"
.Ls_octave:     .asciz "OCTAVE"
.Ls_hint:       .asciz "Z/X OCT \xc2\xb7 A-K PLAY \xc2\xb7 V VOICE"
.Ls_c:          .asciz "C"
.Ls_ellipsis:   .asciz "..."
.Ls_dotdot:     .asciz "..."
.Ls_minus:      .asciz "-"
.Ls_plus:       .asciz "+"
.Ls_colon:      .asciz ":"
.Ls_emdash:     .asciz "\xe2\x80\x94 "
.Ls_white_semi: .byte 0,2,4,5,7,9,11
.Ls_black_semi: .byte 1,3,6,8,10
.Ls_black_pos:  .byte 0,1,3,4,5
.Ls_digits:     .ascii "0123456789"
.Ls_note_names:
    .ascii "C \0C#\0D \0D#\0E \0F \0F#\0G \0G#\0A \0A#\0B \0"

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

/* Exact circular unit-circle table: 240 steps (1.5 deg), (cos,sin)*4096 */
.balign 16
.globl ui_sin_tab
ui_sin_tab:
    .short 4096,0,4095,107,4090,214,4083,321,4074,428,4061,535,4046,641,4027,746
    .short 4006,852,3983,956,3956,1060,3927,1163,3896,1266,3861,1367,3824,1468,3784,1567
    .short 3742,1666,3697,1763,3650,1860,3600,1954,3547,2048,3492,2140,3435,2231,3376,2320
    .short 3314,2408,3250,2493,3183,2578,3115,2660,3044,2741,2971,2820,2896,2896,2820,2971
    .short 2741,3044,2660,3115,2578,3183,2493,3250,2408,3314,2320,3376,2231,3435,2140,3492
    .short 2048,3547,1954,3600,1860,3650,1763,3697,1666,3742,1567,3784,1468,3824,1367,3861
    .short 1266,3896,1163,3927,1060,3956,956,3983,852,4006,746,4027,641,4046,535,4061
    .short 428,4074,321,4083,214,4090,107,4095,0,4096,-107,4095,-214,4090,-321,4083
    .short -428,4074,-535,4061,-641,4046,-746,4027,-852,4006,-956,3983,-1060,3956,-1163,3927
    .short -1266,3896,-1367,3861,-1468,3824,-1567,3784,-1666,3742,-1763,3697,-1860,3650,-1954,3600
    .short -2048,3547,-2140,3492,-2231,3435,-2320,3376,-2408,3314,-2493,3250,-2578,3183,-2660,3115
    .short -2741,3044,-2820,2971,-2896,2896,-2971,2820,-3044,2741,-3115,2660,-3183,2578,-3250,2493
    .short -3314,2408,-3376,2320,-3435,2231,-3492,2140,-3547,2048,-3600,1954,-3650,1860,-3697,1763
    .short -3742,1666,-3784,1567,-3824,1468,-3861,1367,-3896,1266,-3927,1163,-3956,1060,-3983,956
    .short -4006,852,-4027,746,-4046,641,-4061,535,-4074,428,-4083,321,-4090,214,-4095,107
    .short -4096,0,-4095,-107,-4090,-214,-4083,-321,-4074,-428,-4061,-535,-4046,-641,-4027,-746
    .short -4006,-852,-3983,-956,-3956,-1060,-3927,-1163,-3896,-1266,-3861,-1367,-3824,-1468,-3784,-1567
    .short -3742,-1666,-3697,-1763,-3650,-1860,-3600,-1954,-3547,-2048,-3492,-2140,-3435,-2231,-3376,-2320
    .short -3314,-2408,-3250,-2493,-3183,-2578,-3115,-2660,-3044,-2741,-2971,-2820,-2896,-2896,-2820,-2971
    .short -2741,-3044,-2660,-3115,-2578,-3183,-2493,-3250,-2408,-3314,-2320,-3376,-2231,-3435,-2140,-3492
    .short -2048,-3547,-1954,-3600,-1860,-3650,-1763,-3697,-1666,-3742,-1567,-3784,-1468,-3824,-1367,-3861
    .short -1266,-3896,-1163,-3927,-1060,-3956,-956,-3983,-852,-4006,-746,-4027,-641,-4046,-535,-4061
    .short -428,-4074,-321,-4083,-214,-4090,-107,-4095,0,-4096,107,-4095,214,-4090,321,-4083
    .short 428,-4074,535,-4061,641,-4046,746,-4027,852,-4006,956,-3983,1060,-3956,1163,-3927
    .short 1266,-3896,1367,-3861,1468,-3824,1567,-3784,1666,-3742,1763,-3697,1860,-3650,1954,-3600
    .short 2048,-3547,2140,-3492,2231,-3435,2320,-3376,2408,-3314,2493,-3250,2578,-3183,2660,-3115
    .short 2741,-3044,2820,-2971,2896,-2896,2971,-2820,3044,-2741,3115,-2660,3183,-2578,3250,-2493
    .short 3314,-2408,3376,-2320,3435,-2231,3492,-2140,3547,-2048,3600,-1954,3650,-1860,3697,-1763
    .short 3742,-1666,3784,-1567,3824,-1468,3861,-1367,3896,-1266,3927,-1163,3956,-1060,3983,-956
    .short 4006,-852,4027,-746,4046,-641,4061,-535,4074,-428,4083,-321,4090,-214,4095,-107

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
ui_rng_s:    .space 4
ui_scope_pts:   .space 4*600
ui_scope_pts_r: .space 4*600
ui_curve_pts:   .space 4*120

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
/* ================================================================== */
/*  LUXURY SCORING-STAGE CONSOLE — layers, telemetry & interaction     */
/* ================================================================== */

/* ---------------- tiny local string & color helpers ---------------- */
/* .Lu_copy(rdi=dst, rsi=src) -> rax=end (pointing at NUL) */
.Lu_copy:
    mov al, BYTE PTR [rsi]
    mov BYTE PTR [rdi], al
    inc rsi
    inc rdi
    test al, al
    jnz .Lu_copy
    lea rax, [rdi - 1]
    ret

/* .Lu_pad(rdi=dst, esi=val, edx=min_digits) -> rax=end */
.Lu_pad:
    push rbx
    sub rsp, 32
    mov eax, esi
    mov ebx, edx
    lea rcx, [rsp + 31]
    mov BYTE PTR [rcx], 0
    mov r8d, 10
    xor r9d, r9d
.Lupd_d:
    xor edx, edx
    div r8d
    add dl, '0'
    dec rcx
    mov BYTE PTR [rcx], dl
    inc r9d
    test eax, eax
    jnz .Lupd_d
.Lupd_z:
    cmp r9d, ebx
    jge .Lupd_cp
    dec rcx
    mov BYTE PTR [rcx], '0'
    inc r9d
    jmp .Lupd_z
.Lupd_cp:
    mov al, BYTE PTR [rcx]
    mov BYTE PTR [rdi], al
    inc rcx
    inc rdi
    test al, al
    jnz .Lupd_cp
    lea rax, [rdi - 1]
    add rsp, 32
    pop rbx
    ret

/* .Lu_signed(rdi=dst, esi=val) -> rax=end ("+12" / "-5") */
.Lu_signed:
    test esi, esi
    jns .Lus_pos
    mov BYTE PTR [rdi], '-'
    inc rdi
    neg esi
    jmp .Lus_num
.Lus_pos:
    mov BYTE PTR [rdi], '+'
    inc rdi
.Lus_num:
    xor edx, edx
    jmp .Lu_pad

/* .Lu_accent(edi=cat) -> eax=0xRRGGBB */
.Lu_accent:
    and edi, 15
    lea rax, [rip + ui_accents]
    mov eax, DWORD PTR [rax + rdi*4]
    ret

/* .Lu_ink_for(edi=0xRRGGBB) -> eax=dark obsidian or bright ivory */
.Lu_ink_for:
    mov eax, edi
    shr eax, 16
    and eax, 255
    imul eax, eax, 299
    mov ecx, edi
    shr ecx, 8
    and ecx, 255
    imul ecx, ecx, 587
    add eax, ecx
    mov ecx, edi
    and ecx, 255
    imul ecx, ecx, 114
    add eax, ecx
    cmp eax, 128000
    jg .Linf_dark
    mov eax, C_IVORY
    ret
.Linf_dark:
    mov eax, C_DARKTXT
    ret

/* .Lu_eff_macro(rdi=ctx, rsi=preset, edx=k 0..7) -> eax=0..255 effective byte */
.Lu_eff_macro:
    movzx eax, BYTE PTR [rsi + PR_M_WARMTH + rdx]
    movsx ecx, BYTE PTR [rdi + UI_MACROS + rdx]
    imul ecx, ecx, 255
    /* divide by 100 approx: add offset*2.5 -> scale ecx/100 */
    push rdx
    mov r8d, eax
    mov eax, ecx
    cdq
    mov ecx, 100
    idiv ecx
    add eax, r8d
    pop rdx
    test eax, eax
    jns .Lem_lo
    xor eax, eax
.Lem_lo:
    cmp eax, 255
    jle .Lem_ok
    mov eax, 255
.Lem_ok:
    ret

/* .Lu_any_mod(rdi=ctx) -> eax=1 if any UI_MACROS byte != 0 */
.Lu_any_mod:
    mov rax, QWORD PTR [rdi + UI_MACROS]
    test rax, rax
    jz .Lam_no
    mov eax, 1
    ret
.Lam_no:
    xor eax, eax
    ret

/* .Lu_filt_count(rdi=ctx) -> eax = 256 if all, else 16 */
.Lu_filt_count:
    cmp DWORD PTR [rdi + UI_TEX_FILTER], 0
    jl .Lfc_all
    mov eax, 16
    ret
.Lfc_all:
    mov eax, 256
    ret

/* .Lu_filt_local(rdi=ctx, esi=row_idx) -> eax = local cue 0..255 */
.Lu_filt_local:
    mov ecx, DWORD PTR [rdi + UI_TEX_FILTER]
    test ecx, ecx
    js .Lfl_raw
    shl esi, 4
    and ecx, 15
    lea eax, [rsi + rcx]
    and eax, 255
    ret
.Lfl_raw:
    mov eax, esi
    and eax, 255
    ret

/* .Lu_local_to_pos(rdi=ctx, esi=local) -> eax = filtered row pos 0..255/15 */
.Lu_local_to_pos:
    cmp DWORD PTR [rdi + UI_TEX_FILTER], 0
    jl .Llp_raw
    mov eax, esi
    shr eax, 4
    and eax, 15
    ret
.Llp_raw:
    mov eax, esi
    and eax, 255
    ret

/* .Lu_set_grad(edi=top_col, esi=bot_col, edx=y0, ecx=h) */
.Lu_set_grad:
    mov DWORD PTR [rip + ui_gcol1], edi
    mov DWORD PTR [rip + ui_gcol2], esi
    mov DWORD PTR [rip + ui_gorigy], edx
    mov DWORD PTR [rip + ui_gorigh], ecx
    ret

/* .Lu_line2(edi=x0, esi=y0, edx=x1, ecx=y1, r8d=col, r9d=alpha) */
.Lu_line2:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov r12d, edi                   /* x0 */
    mov r13d, esi                   /* y0 */
    mov r14d, edx                   /* x1 */
    mov r15d, ecx                   /* y1 */
    mov DWORD PTR [rsp + 0], r8d    /* col */
    mov DWORD PTR [rsp + 4], r9d    /* alpha */
    /* band reject */
    mov eax, r13d
    mov ecx, r15d
    cmp eax, ecx
    jle .Lll_mm
    xchg eax, ecx
.Lll_mm:
    cmp ecx, DWORD PTR [rip + ui_y0]
    jl .Lll_ret
    cmp eax, DWORD PTR [rip + ui_y1]
    jge .Lll_ret
    /* dx = abs(x1-x0), sx = x0<x1 ? 1 : -1 */
    mov eax, r14d
    sub eax, r12d
    mov ebx, 1
    jns .Lll_dxok
    neg eax
    mov ebx, -1
.Lll_dxok:
    mov DWORD PTR [rsp + 8], eax    /* dx */
    mov DWORD PTR [rsp + 12], ebx   /* sx */
    /* dy = -abs(y1-y0), sy = y0<y1 ? 1 : -1 */
    mov eax, r15d
    sub eax, r13d
    mov ebx, 1
    jns .Lll_dyok
    neg eax
    mov ebx, -1
.Lll_dyok:
    neg eax
    mov DWORD PTR [rsp + 16], eax   /* -dy */
    mov DWORD PTR [rsp + 20], ebx   /* sy */
    /* err = dx + (-dy) */
    mov ebx, DWORD PTR [rsp + 8]
    add ebx, eax
    mov DWORD PTR [rsp + 24], ebx   /* err */
    mov DWORD PTR [rsp + 28], 0     /* guard */
.Lll_loop:
    mov edi, r12d
    mov esi, r13d
    mov edx, DWORD PTR [rsp + 0]
    mov ecx, DWORD PTR [rsp + 4]
    call ui_px
    cmp r12d, r14d
    jne .Lll_step
    cmp r13d, r15d
    je .Lll_ret
.Lll_step:
    inc DWORD PTR [rsp + 28]
    cmp DWORD PTR [rsp + 28], 1600
    jg .Lll_ret
    mov eax, DWORD PTR [rsp + 24]
    add eax, eax                    /* e2 */
    mov ecx, DWORD PTR [rsp + 16]   /* -dy */
    cmp eax, ecx
    jl .Lll_cy
    add DWORD PTR [rsp + 24], ecx
    add r12d, DWORD PTR [rsp + 12]
.Lll_cy:
    mov ecx, DWORD PTR [rsp + 8]    /* dx */
    cmp eax, ecx
    jg .Lll_loop
    add DWORD PTR [rsp + 24], ecx
    add r13d, DWORD PTR [rsp + 20]
    jmp .Lll_loop
.Lll_ret:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  ui_init(rdi=ctx)                                                   */
/* ================================================================== */
.globl ui_init
ui_init:
    xor eax, eax
    mov ecx, UI_SIZE / 8
.Lui_z:
    mov QWORD PTR [rdi + rcx*8 - 8], rax
    dec ecx
    jnz .Lui_z
    mov DWORD PTR [rdi + UI_NOTE], 60
    mov DWORD PTR [rdi + UI_OCTAVE], 4
    mov DWORD PTR [rdi + UI_TEX_FILTER], -1
    mov DWORD PTR [rdi + UI_DRAG_KNOB], -1
    mov DWORD PTR [rdi + UI_LAST_KNOB], -1
    ret

/* ================================================================== */
/*  LAYER 1: Background (obsidian stage + ambient feel aura + grain)   */
/* ================================================================== */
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
    sub rsp, 16
    mov r12, QWORD PTR [rip + ui_ctxp]
    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax                   /* feel accent */

    /* base deep gradient fill row by row in this band */
    mov r13d, DWORD PTR [rip + ui_y0]
.Lbg_row:
    cmp r13d, DWORD PTR [rip + ui_y1]
    jge .Lbg_glows
    mov eax, r13d
    imul eax, eax, 255
    xor edx, edx
    mov ecx, UI_HEIGHT
    div ecx
    mov edx, eax
    mov edi, 0x0A0E15
    mov esi, 0x05070B
    call ui_lerp_color
    mov r8d, eax
    xor edi, edi
    mov esi, r13d
    mov edx, UI_WIDTH
    lea ecx, [r13d + 1]
    mov r9d, 255
    call ui_fill_rect
    inc r13d
    jmp .Lbg_row

.Lbg_glows:
    /* subtle architectural ambient glow behind hero & scope */
    mov edi, 520
    mov esi, 130
    mov edx, 480
    mov ecx, 240
    mov r8d, r14d
    mov r9d, 22
    call ui_glow

    mov edi, 580
    mov esi, 320
    mov edx, 380
    mov ecx, 180
    mov r8d, r14d
    mov r9d, 10
    call ui_glow

    /* subtle film grain on band pixels (deterministic hash per x,y) */
    mov r15, QWORD PTR [rip + ui_fb]
    mov r13d, DWORD PTR [rip + ui_y0]
.Lbg_gy:
    cmp r13d, DWORD PTR [rip + ui_y1]
    jge .Lbg_done
    mov ebx, r13d
    sub ebx, DWORD PTR [rip + ui_y0]
    imul rbx, rbx, UI_WIDTH * 4
    add rbx, r15
    xor r10d, r10d
.Lbg_gx:
    mov eax, r10d
    imul eax, eax, 374761393
    mov ecx, r13d
    imul ecx, ecx, 668265263
    xor eax, ecx
    imul eax, eax, 1274126177
    shr eax, 29                     /* 0..7 -> center around 3 */
    cmp eax, 3
    je .Lbg_gn
    mov r11d, DWORD PTR [rbx + r10*4]
    mov r8d, eax
    sub r8d, 3                      /* -3..+4 -> keep subtle -1..+1 */
    sar r8d, 1
    /* R,G,B clamp */
    mov edx, r11d
    shr edx, 16
    and edx, 255
    add edx, r8d
    test edx, edx
    jns .Lbg_r1
    xor edx, edx
.Lbg_r1:
    cmp edx, 255
    jle .Lbg_r2
    mov edx, 255
.Lbg_r2:
    mov esi, r11d
    shr esi, 8
    and esi, 255
    add esi, r8d
    test esi, esi
    jns .Lbg_g1
    xor esi, esi
.Lbg_g1:
    cmp esi, 255
    jle .Lbg_g2
    mov esi, 255
.Lbg_g2:
    mov edi, r11d
    and edi, 255
    add edi, r8d
    test edi, edi
    jns .Lbg_b1
    xor edi, edi
.Lbg_b1:
    cmp edi, 255
    jle .Lbg_b2
    mov edi, 255
.Lbg_b2:
    shl edx, 16
    shl esi, 8
    or edx, esi
    or edx, edi
    mov DWORD PTR [rbx + r10*4], edx
.Lbg_gn:
    inc r10d
    cmp r10d, UI_WIDTH
    jl .Lbg_gx
    inc r13d
    jmp .Lbg_gy

.Lbg_done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 2: Left Sidebar (Brand, 16 Feel Rows w/ dots, footer)        */
/* ================================================================== */
draw_sidebar:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov r12, QWORD PTR [rip + ui_ctxp]
    mov r15d, DWORD PTR [r12 + UI_CATEGORY]
    mov edi, r15d
    call .Lu_accent
    mov r14d, eax

    /* obsidian sidebar panel + vertical divider */
    xor edi, edi
    xor esi, esi
    mov edx, SIDEBAR_W
    mov ecx, UI_HEIGHT
    mov r8d, C_SIDEBAR
    mov r9d, 238
    call ui_fill_rect
    mov edi, SIDEBAR_W
    xor esi, esi
    lea edx, [edi + 1]
    mov ecx, UI_HEIGHT
    mov r8d, C_BORDER
    mov r9d, 255
    call ui_fill_rect
    /* subtle inner specular line on right edge of sidebar */
    mov edi, SIDEBAR_W - 1
    xor esi, esi
    mov edx, SIDEBAR_W
    mov ecx, UI_HEIGHT
    mov r8d, C_SPECULAR
    mov r9d, 10
    call ui_fill_rect

    /* Brand wordmark */
    lea rdi, [rip + .Ls_brand]
    mov esi, 20
    mov edx, 52
    mov ecx, FONT_BRAND
    mov r8d, C_IVORY
    xor r9d, r9d
    call ui_text

    /* "86" pill badge in feel accent */
    mov edi, 182
    mov esi, 28
    mov edx, 32
    mov ecx, 20
    mov r8d, 5
    mov r9d, r14d
    mov r10d, 38
    call ui_rrect
    mov edi, 182
    mov esi, 28
    mov edx, 32
    mov ecx, 20
    mov r8d, 5
    mov r9d, r14d
    mov r10d, 140
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_86]
    mov esi, 198
    mov edx, 42
    mov ecx, FONT_VAL
    mov r8d, r14d
    mov r9d, 1
    call ui_text_center

    lea rdi, [rip + .Ls_tagline]
    mov esi, 22
    mov edx, 72
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    mov r9d, 2
    call ui_text

    /* divider under brand */
    mov edi, 20
    mov esi, 86
    mov edx, SIDEBAR_W - 20
    mov ecx, 87
    mov r8d, C_BORDER
    mov r9d, 220
    call ui_fill_rect

    /* FEEL LIBRARY header */
    lea rdi, [rip + .Ls_feelib]
    mov esi, 20
    mov edx, 108
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov r9d, 2
    call ui_text
    lea rdi, [rip + .Ls_16feels]
    mov esi, SIDEBAR_W - 20
    mov edx, 108
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov r9d, 1
    call ui_text_right

    /* 16 feel rows */
    xor ebx, ebx
.Lsb_loop:
    cmp ebx, CATEGORY_COUNT
    jge .Lsb_footer
    mov eax, ebx
    imul eax, eax, CAT_PITCH
    add eax, CAT_Y
    mov DWORD PTR [rsp + 0], eax    /* row_y */
    /* band skip */
    lea ecx, [eax + CAT_H + 4]
    cmp ecx, DWORD PTR [rip + ui_y0]
    jl .Lsb_next
    lea ecx, [eax - 4]
    cmp ecx, DWORD PTR [rip + ui_y1]
    jge .Lsb_next

    mov edi, ebx
    call .Lu_accent
    mov DWORD PTR [rsp + 4], eax    /* row accent */

    cmp ebx, r15d
    jne .Lsb_inactive
    /* active row: subtle feel-tinted pill + glow + 3px accent rail */
    mov edi, CAT_X
    mov esi, DWORD PTR [rsp + 0]
    mov edx, CAT_W
    mov ecx, CAT_H
    mov r8d, 6
    mov r9d, r14d
    mov r10d, 26
    call ui_rrect
    mov edi, CAT_X
    mov esi, DWORD PTR [rsp + 0]
    mov edx, CAT_W
    mov ecx, CAT_H
    mov r8d, 6
    mov r9d, r14d
    mov r10d, 120
    call ui_rrect_stroke
    /* left glowing rail */
    mov edi, CAT_X + 1
    mov esi, DWORD PTR [rsp + 0]
    add esi, 6
    lea edx, [edi + 3]
    mov ecx, DWORD PTR [rsp + 0]
    add ecx, CAT_H - 6
    mov r8d, r14d
    mov r9d, 255
    call ui_fill_rect
    /* right indicator dot */
    mov edi, CAT_X + CAT_W - 14
    mov esi, DWORD PTR [rsp + 0]
    add esi, CAT_H / 2
    movss xmm0, [rip + .Lf_2_6]
    mov r8d, r14d
    mov r9d, 255
    call ui_disc
    jmp .Lsb_text

.Lsb_inactive:
    /* subtle colored dot showing each feel's hue */
    mov edi, CAT_X + 12
    mov esi, DWORD PTR [rsp + 0]
    add esi, CAT_H / 2
    movss xmm0, [rip + .Lf_2_2]
    mov r8d, DWORD PTR [rsp + 4]
    mov r9d, 150
    call ui_disc

.Lsb_text:
    /* two-digit index 01..16 */
    lea rdi, [rip + ui_fmt1]
    lea esi, [ebx + 1]
    mov edx, 2
    call .Lu_pad
    mov eax, DWORD PTR [rsp + 0]
    add eax, 20
    lea rdi, [rip + ui_fmt1]
    mov esi, CAT_X + 24
    mov edx, eax
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    cmp ebx, r15d
    jne .Lsb_idx_c
    mov r8d, r14d
.Lsb_idx_c:
    mov r9d, 1
    call ui_text

    /* feel name */
    mov edi, ebx
    call preset_category_name
    mov rdi, rax
    mov eax, DWORD PTR [rsp + 0]
    add eax, 20
    mov esi, CAT_X + 48
    mov edx, eax
    mov ecx, FONT_CUE
    mov r8d, C_SECONDARY
    cmp ebx, r15d
    jne .Lsb_nm_c
    mov r8d, C_IVORY
.Lsb_nm_c:
    mov r9d, 1
    call ui_text

.Lsb_next:
    inc ebx
    jmp .Lsb_loop

.Lsb_footer:
    mov edi, 20
    mov esi, 700
    mov edx, SIDEBAR_W - 20
    mov ecx, 701
    mov r8d, C_BORDER
    mov r9d, 200
    call ui_fill_rect
    mov edi, 24
    mov esi, 721
    movss xmm0, [rip + .Lf_2_2]
    mov r8d, r14d
    mov r9d, 230
    call ui_disc
    lea rdi, [rip + .Ls_pure]
    mov esi, 34
    mov edx, 725
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY_DIM
    mov r9d, 1
    call ui_text
    lea rdi, [rip + .Ls_zero]
    mov esi, 20
    mov edx, 746
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    xor r9d, r9d
    call ui_text
    lea rdi, [rip + .Ls_edition]
    mov esi, 20
    mov edx, 764
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    xor r9d, r9d
    call ui_text

    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 3: Top Console Bar (status, RANDOM, EXPORT WAV, audio pill)  */
/* ================================================================== */
draw_topbar:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], TOPBAR_H + 2
    jg .Ltb_done
    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax

    /* translucent glass bar + bottom hairline */
    mov edi, SIDEBAR_W + 1
    xor esi, esi
    mov edx, UI_WIDTH
    mov ecx, TOPBAR_H
    mov r8d, 0x0B0F15
    mov r9d, 215
    call ui_fill_rect
    mov edi, SIDEBAR_W + 1
    mov esi, TOPBAR_H
    mov edx, UI_WIDTH
    mov ecx, TOPBAR_H + 1
    mov r8d, C_BORDER
    mov r9d, 255
    call ui_fill_rect

    /* Status LED */
    mov edi, HERO_X + 6
    mov esi, 24
    movss xmm0, [rip + .Lf_3_0]
    mov r8d, C_MUTED
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    je .Ltb_led_c
    mov r8d, r14d
.Ltb_led_c:
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_scoreeng]
    mov esi, HERO_X + 18
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY
    mov r9d, 2
    call ui_text
    /* vertical divider between console title and engine spec */
    mov edi, HERO_X + 180
    mov esi, 17
    mov edx, HERO_X + 181
    mov ecx, 31
    mov r8d, C_BORDER_HI
    mov r9d, 190
    call ui_fill_rect
    lea rdi, [rip + .Ls_engineinfo]
    mov esi, HERO_X + 196
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    mov r9d, 1
    call ui_text

    /* RANDOM button */
    mov edi, SHUF_X
    mov esi, SHUF_Y
    mov edx, SHUF_W
    mov ecx, SHUF_H
    mov r8d, 6
    mov r9d, C_PANEL_HI
    mov r10d, 225
    call ui_rrect
    mov edi, SHUF_X
    mov esi, SHUF_Y
    mov edx, SHUF_W
    mov ecx, SHUF_H
    mov r8d, 6
    mov r9d, C_BORDER_HI
    mov r10d, 200
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_random]
    mov esi, SHUF_X + SHUF_W / 2
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY_DIM
    mov r9d, 1
    call ui_text_center

    /* EXPORT WAV button (flashes accent/coral on save) */
    mov r15d, C_PANEL_HI
    mov ebx, C_BORDER_HI
    lea r13, [rip + .Ls_export]
    mov DWORD PTR [rsp + 0], C_IVORY_DIM
    cmp DWORD PTR [r12 + UI_EXPORT_FLASH], 0
    jle .Ltb_exp_draw
    cmp DWORD PTR [r12 + UI_EXPORT_OK], 0
    je .Ltb_exp_bad
    mov r15d, r14d
    mov ebx, r14d
    lea r13, [rip + .Ls_saved]
    mov DWORD PTR [rsp + 0], r14d
    jmp .Ltb_exp_draw
.Ltb_exp_bad:
    mov r15d, C_METER_HOT
    mov ebx, C_METER_HOT
    lea r13, [rip + .Ls_expfail]
    mov DWORD PTR [rsp + 0], C_METER_HOT
.Ltb_exp_draw:
    mov r10d, 225
    cmp DWORD PTR [r12 + UI_EXPORT_FLASH], 0
    jle .Ltb_exp_a
    mov r10d, 48
.Ltb_exp_a:
    mov edi, EXP_X
    mov esi, EXP_Y
    mov edx, EXP_W
    mov ecx, EXP_H
    mov r8d, 6
    mov r9d, r15d
    call ui_rrect
    mov edi, EXP_X
    mov esi, EXP_Y
    mov edx, EXP_W
    mov ecx, EXP_H
    mov r8d, 6
    mov r9d, ebx
    mov r10d, 220
    call ui_rrect_stroke
    mov rdi, r13
    mov esi, EXP_X + EXP_W / 2
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, DWORD PTR [rsp + 0]
    mov r9d, 1
    call ui_text_center

    /* Audio status pill */
    cmp DWORD PTR [r12 + UI_AUDIO_LIVE], 0
    je .Ltb_offline
    mov edi, STAT_X
    mov esi, STAT_Y
    mov edx, STAT_W
    mov ecx, STAT_H
    mov r8d, 14
    mov r9d, r14d
    mov r10d, 30
    call ui_rrect
    mov edi, STAT_X
    mov esi, STAT_Y
    mov edx, STAT_W
    mov ecx, STAT_H
    mov r8d, 14
    mov r9d, r14d
    mov r10d, 170
    call ui_rrect_stroke
    mov edi, STAT_X + 20
    mov esi, 24
    movss xmm0, [rip + .Lf_3_0]
    mov r8d, r14d
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_live]
    mov esi, STAT_X + 34
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, r14d
    mov r9d, 2
    call ui_text
    jmp .Ltb_done

.Ltb_offline:
    mov edi, STAT_X
    mov esi, STAT_Y
    mov edx, STAT_W
    mov ecx, STAT_H
    mov r8d, 14
    mov r9d, C_PANEL_HI
    mov r10d, 210
    call ui_rrect
    mov edi, STAT_X
    mov esi, STAT_Y
    mov edx, STAT_W
    mov ecx, STAT_H
    mov r8d, 14
    mov r9d, C_BORDER_HI
    mov r10d, 180
    call ui_rrect_stroke
    mov edi, STAT_X + 18
    mov esi, 24
    movss xmm0, [rip + .Lf_2_6]
    mov r8d, C_MUTED
    mov r9d, 255
    call ui_disc
    lea rdi, [rip + .Ls_offline]
    mov esi, STAT_X + 30
    mov edx, 28
    mov ecx, FONT_LABEL
    mov r8d, C_SECONDARY
    mov r9d, 1
    call ui_text

.Ltb_done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 4: Hero (breadcrumb, archetype badge, 52px title, quote)     */
/* ================================================================== */
draw_hero:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], 208
    jge .Lhr_done
    cmp DWORD PTR [rip + ui_y1], 48
    jle .Lhr_done
    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax
    mov edi, DWORD PTR [r12 + UI_CUR_PRESET]
    call preset_get
    mov r13, rax                    /* preset record* */

    /* breadcrumb: FEEL 01 · AWE  /  CUE 001 OF 256 */
    lea rdi, [rip + ui_fmt1]
    lea rsi, [rip + .Ls_feel]
    call .Lu_copy
    mov rdi, rax
    mov esi, DWORD PTR [r12 + UI_CATEGORY]
    inc esi
    mov edx, 2
    call .Lu_pad
    mov rdi, rax
    lea rsi, [rip + .Ls_dotsep]
    call .Lu_copy
    mov rbx, rax
    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call preset_category_name
    mov rdi, rbx
    mov rsi, rax
    call .Lu_copy
    lea rdi, [rip + ui_fmt1]
    mov esi, HERO_X
    mov edx, 74
    mov ecx, FONT_LABEL
    mov r8d, r14d
    mov r9d, 1
    call ui_text
    mov ebx, eax                    /* end_x */

    lea rdi, [rip + ui_fmt2]
    lea rsi, [rip + .Ls_slash]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_cue]
    call .Lu_copy
    mov rdi, rax
    mov eax, DWORD PTR [r12 + UI_CUR_PRESET]
    and eax, 255
    inc eax
    mov esi, eax
    mov edx, 3
    call .Lu_pad
    mov rdi, rax
    lea rsi, [rip + .Ls_of]
    call .Lu_copy
    mov rdi, rax
    mov esi, 256
    mov edx, 3
    call .Lu_pad
    lea rdi, [rip + ui_fmt2]
    lea esi, [ebx + 4]
    mov edx, 74
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    mov r9d, 1
    call ui_text
    mov ebx, eax

    /* Archetype badge pill */
    movzx eax, BYTE PTR [r13 + PR_TEXTURE]
    and eax, 15
    lea rcx, [rip + .Ltex_full_ptrs]
    mov r15, QWORD PTR [rcx + rax*8]
    mov rdi, r15
    mov esi, FONT_LABEL
    mov edx, 1
    call ui_text_width
    add eax, 18
    lea ebx, [ebx + 14]
    mov DWORD PTR [rsp + 0], ebx
    mov DWORD PTR [rsp + 4], eax
    mov edi, ebx
    mov esi, 61
    mov edx, eax
    mov ecx, 18
    mov r8d, 4
    mov r9d, r14d
    mov r10d, 26
    call ui_rrect
    mov edi, DWORD PTR [rsp + 0]
    mov esi, 61
    mov edx, DWORD PTR [rsp + 4]
    mov ecx, 18
    mov r8d, 4
    mov r9d, r14d
    mov r10d, 110
    call ui_rrect_stroke
    mov rdi, r15
    mov esi, DWORD PTR [rsp + 0]
    mov eax, DWORD PTR [rsp + 4]
    shr eax, 1
    add esi, eax
    mov edx, 74
    mov ecx, FONT_LABEL
    mov r8d, r14d
    mov r9d, 1
    call ui_text_center

    /* Large Cormorant Garamond 52px cue title */
    mov rdi, r13
    lea rsi, [rip + ui_fmt1]
    call preset_build_name
    lea rdi, [rip + ui_fmt1]
    mov esi, HERO_X
    mov edx, 124
    mov ecx, FONT_DISPLAY
    mov r8d, C_IVORY
    xor r9d, r9d
    sub rsp, 16
    mov QWORD PTR [rsp], 748
    call ui_text_clip
    add rsp, 16

    /* Scene sentence wrapped italic 21px */
    mov rdi, r13
    lea rsi, [rip + ui_fmt2]
    call preset_build_scene
    lea rdi, [rip + ui_fmt2]
    mov esi, HERO_X + 14
    mov edx, 152
    mov ecx, FONT_ITALIC
    mov r8d, C_IVORY_DIM
    mov r9d, 472
    sub rsp, 32
    mov QWORD PTR [rsp + 0], 21     /* line_height */
    mov QWORD PTR [rsp + 8], 2      /* max_lines */
    mov QWORD PTR [rsp + 16], 0     /* tracking */
    call ui_wrap_text
    add rsp, 32
    mov ebx, 174
    cmp eax, 2
    jl .Lhr_tex_y
    mov ebx, 193
.Lhr_tex_y:
    /* Left accent quote rule sized to 1 or 2 wrapped lines + signature */
    mov edi, HERO_X + 2
    mov esi, 138
    mov edx, HERO_X + 4
    lea ecx, [ebx + 3]
    mov r8d, r14d
    mov r9d, 225
    call ui_fill_rect
    /* Texture signature directly underneath in softened accent */
    mov rdi, r13
    lea rsi, [rip + ui_fmt3]
    call preset_build_texture
    lea rdi, [rip + ui_fmt1]
    lea rsi, [rip + .Ls_emdash]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + ui_fmt3]
    call .Lu_copy
    mov edi, r14d
    mov esi, C_IVORY_DIM
    mov edx, 115
    call ui_lerp_color
    mov r8d, eax
    lea rdi, [rip + ui_fmt1]
    mov esi, HERO_X + 14
    mov edx, ebx
    mov ecx, FONT_UI
    mov r9d, 0
    sub rsp, 16
    mov QWORD PTR [rsp], 750
    call ui_text_clip
    add rsp, 16

.Lhr_done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 5: Transport Controls (unified feel accent Play + < > RST)   */
/* ================================================================== */
draw_controls:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], 164
    jg .Lct_done
    cmp DWORD PTR [rip + ui_y1], 56
    jl .Lct_done
    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax
    mov edi, r14d
    call .Lu_ink_for
    mov r15d, eax                   /* high-contrast text/icon ink */

    /* Soft glow when playing */
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    je .Lct_btn
    mov edi, PLAY_X + PLAY_W / 2
    mov esi, PLAY_Y + PLAY_H / 2
    mov edx, 108
    mov ecx, 42
    mov r8d, r14d
    mov r9d, 68
    call ui_glow

.Lct_btn:
    /* Unified feel accent pill with brushed top-to-bottom bevel */
    mov edi, r14d
    mov esi, 0xFFFFFF
    mov edx, 36
    call ui_lerp_color
    mov ebx, eax
    mov edi, r14d
    mov esi, 0x000000
    mov edx, 48
    call ui_lerp_color
    mov edi, ebx
    mov esi, eax
    mov edx, PLAY_Y
    mov ecx, PLAY_H
    call .Lu_set_grad
    mov edi, PLAY_X
    mov esi, PLAY_Y
    mov edx, PLAY_W
    mov ecx, PLAY_H
    mov r8d, 21
    mov r9d, 255
    call ui_rrect_grad
    mov edi, PLAY_X
    mov esi, PLAY_Y
    mov edx, PLAY_W
    mov ecx, PLAY_H
    mov r8d, 21
    mov r9d, 0xFFFFFF
    mov r10d, 68
    call ui_rrect_stroke

    /* Crisp vector Play triangle or Stop square inside pill */
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    je .Lct_play_tri
    mov edi, PLAY_X + 34
    mov esi, PLAY_Y + 15
    mov edx, PLAY_X + 46
    mov ecx, PLAY_Y + 27
    mov r8d, r15d
    mov r9d, 240
    call ui_fill_rect
    lea rdi, [rip + .Ls_playing]
    mov esi, PLAY_X + 90
    mov edx, PLAY_Y + 26
    mov ecx, FONT_CUE
    mov r8d, r15d
    mov r9d, 1
    call ui_text_center
    jmp .Lct_prevnext

.Lct_play_tri:
    /* Filled triangle (height 12, width 10) at x=PLAY_X+28, cy=PLAY_Y+21 */
    xor ebx, ebx
.Lct_tri:
    cmp ebx, 10
    jge .Lct_tri_done
    mov eax, ebx
    imul eax, eax, 6
    xor edx, edx
    mov ecx, 10
    div ecx                         /* 0..5 half height */
    mov edi, PLAY_X + 28
    add edi, ebx
    mov esi, PLAY_Y + 15
    add esi, eax
    lea edx, [edi + 1]
    mov ecx, PLAY_Y + 27
    sub ecx, eax
    mov r8d, r15d
    mov r9d, 240
    call ui_fill_rect
    inc ebx
    jmp .Lct_tri
.Lct_tri_done:
    lea rdi, [rip + .Ls_audition]
    mov esi, PLAY_X + 89
    mov edx, PLAY_Y + 26
    mov ecx, FONT_CUE
    mov r8d, r15d
    mov r9d, 1
    call ui_text_center

.Lct_prevnext:
    /* Prev circular button */
    mov edi, PREV_CX
    mov esi, CTRL_CY
    movss xmm0, [rip + .Lf_18_0]
    mov r8d, C_PANEL_HI
    mov r9d, 235
    call ui_disc
    mov edi, PREV_CX - CTRL_R
    mov esi, CTRL_CY - CTRL_R
    mov edx, CTRL_R * 2
    mov ecx, CTRL_R * 2
    mov r8d, CTRL_R
    mov r9d, C_BORDER_HI
    mov r10d, 210
    call ui_rrect_stroke
    /* chevron left */
    mov edi, PREV_CX + 2
    mov esi, CTRL_CY - 5
    mov edx, PREV_CX - 3
    mov ecx, CTRL_CY
    mov r8d, C_IVORY_DIM
    mov r9d, 235
    call .Lu_line2
    mov edi, PREV_CX - 3
    mov esi, CTRL_CY
    mov edx, PREV_CX + 2
    mov ecx, CTRL_CY + 5
    mov r8d, C_IVORY_DIM
    mov r9d, 235
    call .Lu_line2

    /* Next circular button */
    mov edi, NEXT_CX
    mov esi, CTRL_CY
    movss xmm0, [rip + .Lf_18_0]
    mov r8d, C_PANEL_HI
    mov r9d, 235
    call ui_disc
    mov edi, NEXT_CX - CTRL_R
    mov esi, CTRL_CY - CTRL_R
    mov edx, CTRL_R * 2
    mov ecx, CTRL_R * 2
    mov r8d, CTRL_R
    mov r9d, C_BORDER_HI
    mov r10d, 210
    call ui_rrect_stroke
    /* chevron right */
    mov edi, NEXT_CX - 2
    mov esi, CTRL_CY - 5
    mov edx, NEXT_CX + 3
    mov ecx, CTRL_CY
    mov r8d, C_IVORY_DIM
    mov r9d, 235
    call .Lu_line2
    mov edi, NEXT_CX + 3
    mov esi, CTRL_CY
    mov edx, NEXT_CX - 2
    mov ecx, CTRL_CY + 5
    mov r8d, C_IVORY_DIM
    mov r9d, 235
    call .Lu_line2

    /* RESET macros button */
    mov rdi, r12
    call .Lu_any_mod
    mov ebx, eax
    mov edi, RESET_X
    mov esi, RESET_Y
    mov edx, RESET_W
    mov ecx, RESET_H
    mov r8d, 10
    mov r9d, C_PANEL_HI
    mov r10d, 225
    test ebx, ebx
    jz .Lct_rst_bg
    mov r9d, r14d
    mov r10d, 38
.Lct_rst_bg:
    call ui_rrect
    mov edi, RESET_X
    mov esi, RESET_Y
    mov edx, RESET_W
    mov ecx, RESET_H
    mov r8d, 10
    mov r9d, C_BORDER_HI
    mov r10d, 190
    test ebx, ebx
    jz .Lct_rst_st
    mov r9d, r14d
    mov r10d, 190
.Lct_rst_st:
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_reset]
    mov esi, RESET_X + RESET_W / 2
    mov edx, CTRL_CY + 4
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    test ebx, ebx
    jz .Lct_rst_tx
    mov r8d, r14d
.Lct_rst_tx:
    mov r9d, 1
    call ui_text_center

.Lct_done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 6: Signal Console (Real DSP Scope, Meters, ADSR, Filter)     */
/* ================================================================== */
draw_visualizer:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], VIS_Y + VIS_H + 2
    jg .Lvs_done
    cmp DWORD PTR [rip + ui_y1], VIS_Y - 2
    jl .Lvs_done

    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax
    mov edi, DWORD PTR [r12 + UI_CUR_PRESET]
    call preset_get
    mov r13, rax

    /* Outer beveled chassis */
    mov edi, 0x0E131B
    mov esi, 0x090D12
    mov edx, VIS_Y
    mov ecx, VIS_H
    call .Lu_set_grad
    mov edi, VIS_X
    mov esi, VIS_Y
    mov edx, VIS_W
    mov ecx, VIS_H
    mov r8d, 12
    mov r9d, 245
    call ui_rrect_grad
    mov edi, VIS_X
    mov esi, VIS_Y
    mov edx, VIS_W
    mov ecx, VIS_H
    mov r8d, 12
    mov r9d, C_BORDER
    mov r10d, 255
    call ui_rrect_stroke
    /* top inner specular line */
    mov edi, VIS_X + 16
    mov esi, VIS_Y + 1
    mov edx, VIS_X + VIS_W - 16
    mov ecx, VIS_Y + 2
    mov r8d, C_SPECULAR
    mov r9d, 18
    call ui_fill_rect

    /* Check whether live telemetry has real audio energy */
    movss xmm0, [rip + fx_peak_l]
    maxss xmm0, [rip + fx_peak_r]
    xorps xmm1, xmm1
    ucomiss xmm0, xmm1
    seta al
    movzx eax, al
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    jne .Lvs_live_ok
    xor eax, eax
.Lvs_live_ok:
    mov DWORD PTR [rsp + 0], eax    /* is_live_scope */

    /* Header row */
    mov edi, VIS_X + 20
    mov esi, VIS_Y + 18
    movss xmm0, [rip + .Lf_2_6]
    mov r8d, r14d
    mov r9d, 220
    call ui_disc
    lea rdi, [rip + .Ls_sigprev]
    cmp DWORD PTR [rsp + 0], 0
    je .Lvs_hdr_lbl
    lea rdi, [rip + .Ls_sigscope]
.Lvs_hdr_lbl:
    mov esi, VIS_X + 32
    mov edx, VIS_Y + 22
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY
    mov r9d, 2
    call ui_text

    /* right header: timecode & L/R */
    lea rdi, [rip + .Ls_lr_lbl]
    mov esi, METER_X + METER_W / 2
    mov edx, VIS_Y + 22
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    mov r9d, 1
    call ui_text_center

    /* Recessed scope glass well */
    mov edi, SCOPE_X
    mov esi, SCOPE_Y
    mov edx, SCOPE_W
    mov ecx, SCOPE_H
    mov r8d, 8
    mov r9d, C_WELL
    mov r10d, 255
    call ui_rrect
    mov edi, SCOPE_X
    mov esi, SCOPE_Y
    mov edx, SCOPE_W
    mov ecx, SCOPE_H
    mov r8d, 8
    mov r9d, C_BORDER
    mov r10d, 200
    call ui_rrect_stroke

    /* Subtle oscilloscope graticule grid */
    mov ebx, 1
.Lvs_vg:
    cmp ebx, 10
    jge .Lvs_hg
    mov eax, ebx
    imul eax, eax, SCOPE_W
    xor edx, edx
    mov ecx, 10
    div ecx
    add eax, SCOPE_X
    mov edi, eax
    mov esi, SCOPE_Y + 4
    lea edx, [eax + 1]
    mov ecx, SCOPE_Y + SCOPE_H - 4
    mov r8d, C_BORDER
    mov r9d, 48
    call ui_fill_rect
    inc ebx
    jmp .Lvs_vg
.Lvs_hg:
    mov ebx, 1
.Lvs_hgl:
    cmp ebx, 4
    jge .Lvs_center
    mov eax, ebx
    imul eax, eax, SCOPE_H
    xor edx, edx
    mov ecx, 4
    div ecx
    add eax, SCOPE_Y
    mov edi, SCOPE_X + 4
    mov esi, eax
    mov edx, SCOPE_X + SCOPE_W - 4
    lea ecx, [eax + 1]
    mov r8d, C_BORDER
    mov r9d, 48
    cmp ebx, 2
    jne .Lvs_hga
    mov r9d, 110
.Lvs_hga:
    call ui_fill_rect
    inc ebx
    jmp .Lvs_hgl
.Lvs_center:
    /* Build 256 stereo scope Y positions (or harmonic preview) into ui_scope_pts/_r */
    mov r15d, SCOPE_Y + SCOPE_H / 2
    cmp DWORD PTR [rsp + 0], 0
    je .Lvs_preview_trace

    /* LIVE TRACE: read real fx_scope_l/r ring buffers starting at fx_scope_pos */
    mov ebx, DWORD PTR [rip + fx_scope_pos]
    xor r10d, r10d
.Lvs_lv_pts:
    cmp r10d, 256
    jge .Lvs_draw_traces
    lea eax, [ebx + r10d]
    and eax, 255
    /* Left channel */
    lea rcx, [rip + fx_scope_l]
    movss xmm0, [rcx + rax*4]
    mulss xmm0, [rip + .Lf_28_0]
    addss xmm0, xmm0
    cvttss2si edx, xmm0
    neg edx
    cmp edx, -62
    jge .Lvs_lvc1
    mov edx, -62
.Lvs_lvc1:
    cmp edx, 62
    jle .Lvs_lvc2
    mov edx, 62
.Lvs_lvc2:
    add edx, r15d
    lea rcx, [rip + ui_scope_pts]
    mov DWORD PTR [rcx + r10*4], edx
    /* Right channel */
    lea rcx, [rip + fx_scope_r]
    movss xmm0, [rcx + rax*4]
    mulss xmm0, [rip + .Lf_28_0]
    addss xmm0, xmm0
    cvttss2si edx, xmm0
    neg edx
    cmp edx, -62
    jge .Lvs_lvr1
    mov edx, -62
.Lvs_lvr1:
    cmp edx, 62
    jle .Lvs_lvr2
    mov edx, 62
.Lvs_lvr2:
    add edx, r15d
    lea rcx, [rip + ui_scope_pts_r]
    mov DWORD PTR [rcx + r10*4], edx
    inc r10d
    jmp .Lvs_lv_pts

.Lvs_preview_trace:
    /* ELEGANT STEREO HARMONIC PREVIEW derived from actual preset bytes */
    movzx eax, BYTE PTR [r13 + PR_ATTACK]
    mov DWORD PTR [rsp + 8], eax    /* 0..255 */
    movzx eax, BYTE PTR [r13 + PR_REVERB]
    shr eax, 4                      /* 0..15 stereo spread offset */
    add eax, 8
    mov DWORD PTR [rsp + 12], eax   /* R phase shift */
    movzx eax, BYTE PTR [r13 + PR_CUTOFF]
    mov DWORD PTR [rsp + 16], eax
    movzx eax, BYTE PTR [r13 + PR_DETUNE]
    mov DWORD PTR [rsp + 20], eax
    mov eax, DWORD PTR [r12 + UI_TICK]
    imul eax, eax, 3
    mov DWORD PTR [rsp + 24], eax   /* subtle animation phase */

    xor r10d, r10d
.Lvs_pv_pts:
    cmp r10d, 256
    jge .Lvs_draw_traces
    /* clean envelope weight 0..255 in r8d */
    mov ecx, DWORD PTR [rsp + 8]
    shr ecx, 2
    add ecx, 16
    cmp r10d, ecx
    jge .Lvs_pv_s2
    mov eax, r10d
    shl eax, 8
    xor edx, edx
    div ecx
    mov r8d, eax
    jmp .Lvs_pv_envok
.Lvs_pv_s2:
    cmp r10d, 185
    jle .Lvs_pv_s3
    mov eax, 256
    sub eax, r10d
    imul eax, eax, 256
    xor edx, edx
    mov ecx, 71
    div ecx
    mov r8d, eax
    jmp .Lvs_pv_envok
.Lvs_pv_s3:
    mov r8d, 255
.Lvs_pv_envok:
    /* Left carrier wave from ui_sin_tab + harmonic from cutoff */
    mov eax, r10d
    imul eax, eax, 5
    add eax, DWORD PTR [rsp + 24]
    xor edx, edx
    mov ecx, 240
    div ecx                         /* edx = idx 0..239 */
    lea rcx, [rip + ui_sin_tab]
    movsx r9d, WORD PTR [rcx + rdx*4 + 2]  /* sin * 4096 */
    /* 2nd harmonic modulated by cutoff */
    mov eax, r10d
    imul eax, eax, 11
    add eax, DWORD PTR [rsp + 24]
    xor edx, edx
    mov ecx, 240
    div ecx
    lea rcx, [rip + ui_sin_tab]
    movsx eax, WORD PTR [rcx + rdx*4 + 2]
    imul eax, DWORD PTR [rsp + 16]
    sar eax, 9                      /* brightness-scaled overtone */
    add r9d, eax
    /* slow stereo beat envelope from detune */
    mov eax, r10d
    imul eax, eax, 2
    add eax, DWORD PTR [rsp + 20]
    xor edx, edx
    mov ecx, 240
    div ecx
    lea rcx, [rip + ui_sin_tab]
    movsx eax, WORD PTR [rcx + rdx*4]
    sar eax, 3                      /* -512..512 */
    add eax, 3600                   /* 3088..4112 */
    imul r9d, eax
    sar r9d, 12
    imul r9d, r8d
    sar r9d, 8                      /* scaled by envelope */
    imul r9d, 46
    sar r9d, 12                     /* +/- 46 px */
    add r9d, r15d
    lea rcx, [rip + ui_scope_pts]
    mov DWORD PTR [rcx + r10*4], r9d

    /* Right preview wave (subtle phase/detune spread) */
    mov eax, r10d
    imul eax, eax, 5
    add eax, DWORD PTR [rsp + 24]
    add eax, DWORD PTR [rsp + 12]
    xor edx, edx
    mov ecx, 240
    div ecx
    lea rcx, [rip + ui_sin_tab]
    movsx r9d, WORD PTR [rcx + rdx*4 + 2]
    mov eax, r10d
    imul eax, eax, 11
    add eax, DWORD PTR [rsp + 24]
    add eax, DWORD PTR [rsp + 12]
    add eax, 11
    xor edx, edx
    mov ecx, 240
    div ecx
    lea rcx, [rip + ui_sin_tab]
    movsx eax, WORD PTR [rcx + rdx*4 + 2]
    imul eax, DWORD PTR [rsp + 16]
    sar eax, 9
    add r9d, eax
    mov eax, r10d
    imul eax, eax, 2
    add eax, DWORD PTR [rsp + 20]
    add eax, 24
    xor edx, edx
    mov ecx, 240
    div ecx
    lea rcx, [rip + ui_sin_tab]
    movsx eax, WORD PTR [rcx + rdx*4]
    sar eax, 3
    add eax, 3550
    imul r9d, eax
    sar r9d, 12
    imul r9d, r8d
    sar r9d, 8
    imul r9d, 40
    sar r9d, 12                     /* slightly gentler R ribbon */
    add r9d, r15d
    lea rcx, [rip + ui_scope_pts_r]
    mov DWORD PTR [rcx + r10*4], r9d

    inc r10d
    jmp .Lvs_pv_pts

.Lvs_draw_traces:
    /* Compute secondary R trace color: muted ivory blended toward feel accent */
    mov edi, r14d
    mov esi, C_IVORY_DIM
    mov edx, 165
    call ui_lerp_color
    mov DWORD PTR [rsp + 48], eax   /* R trace color */

    /* Draw translucent L fill curtain + R stereo trace + crisp L trace */
    mov DWORD PTR [rsp + 44], 0     /* loop index i (safe from call clobbers) */
.Lvs_tr_loop:
    mov ebx, DWORD PTR [rsp + 44]
    cmp ebx, 255
    jge .Lvs_meters
    /* x0, x1 across SCOPE_W-12 */
    mov eax, ebx
    imul eax, eax, SCOPE_W - 12
    shr eax, 8
    add eax, SCOPE_X + 6
    mov DWORD PTR [rsp + 28], eax   /* x0 */
    lea ecx, [ebx + 1]
    imul ecx, ecx, SCOPE_W - 12
    shr ecx, 8
    add ecx, SCOPE_X + 6
    mov DWORD PTR [rsp + 32], ecx   /* x1 */

    /* L y0, y1 */
    lea rcx, [rip + ui_scope_pts]
    mov esi, DWORD PTR [rcx + rbx*4]      /* L y0 */
    mov eax, DWORD PTR [rcx + rbx*4 + 4]  /* L y1 */
    mov DWORD PTR [rsp + 36], esi
    mov DWORD PTR [rsp + 40], eax

    /* subtle fill curtain toward centerline under L trace */
    mov ecx, r15d
    cmp esi, ecx
    jle .Lvs_f1
    xchg esi, ecx
.Lvs_f1:
    mov edi, DWORD PTR [rsp + 28]
    mov edx, DWORD PTR [rsp + 32]
    cmp edx, edi
    jg .Lvs_fw
    lea edx, [edi + 1]
.Lvs_fw:
    mov r8d, r14d
    mov r9d, 22
    call ui_fill_rect

    /* secondary R stereo trace */
    mov ebx, DWORD PTR [rsp + 44]
    lea rcx, [rip + ui_scope_pts_r]
    mov esi, DWORD PTR [rcx + rbx*4]      /* R y0 */
    mov ecx, DWORD PTR [rcx + rbx*4 + 4]  /* R y1 */
    mov edi, DWORD PTR [rsp + 28]
    mov edx, DWORD PTR [rsp + 32]
    mov r8d, DWORD PTR [rsp + 48]
    mov r9d, 108
    call .Lu_line2

    /* primary L waveform halo (y+1 and subtle y-1) + razor-sharp core */
    mov edi, DWORD PTR [rsp + 28]
    mov esi, DWORD PTR [rsp + 36]
    inc esi
    mov edx, DWORD PTR [rsp + 32]
    mov ecx, DWORD PTR [rsp + 40]
    inc ecx
    mov r8d, r14d
    mov r9d, 88
    call .Lu_line2

    mov edi, DWORD PTR [rsp + 28]
    mov esi, DWORD PTR [rsp + 36]
    dec esi
    mov edx, DWORD PTR [rsp + 32]
    mov ecx, DWORD PTR [rsp + 40]
    dec ecx
    mov r8d, r14d
    mov r9d, 46
    call .Lu_line2

    mov edi, DWORD PTR [rsp + 28]
    mov esi, DWORD PTR [rsp + 36]
    mov edx, DWORD PTR [rsp + 32]
    mov ecx, DWORD PTR [rsp + 40]
    mov r8d, r14d
    mov r9d, 250
    call .Lu_line2

    inc DWORD PTR [rsp + 44]
    jmp .Lvs_tr_loop

.Lvs_meters:
    /* Integrated Stereo Peak/RMS LED ladder bridge (L & R, 16 segments) */
    mov edi, METER_X
    mov esi, METER_Y
    mov edx, METER_W
    mov ecx, METER_H
    mov r8d, 6
    mov r9d, C_WELL
    mov r10d, 255
    call ui_rrect
    mov edi, METER_X
    mov esi, METER_Y
    mov edx, METER_W
    mov ecx, METER_H
    mov r8d, 6
    mov r9d, C_BORDER
    mov r10d, 190
    call ui_rrect_stroke

    /* Compute lit segment counts 0..16 for L & R from fx_peak_l/r (1.0 = FS) */
    movss xmm0, [rip + fx_peak_l]
    mulss xmm0, [rip + .Lf_16_0]
    cvttss2si eax, xmm0
    cmp eax, 16
    jle .Lvm_lc
    mov eax, 16
.Lvm_lc:
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    jne .Lvm_lset
    mov eax, 0
.Lvm_lset:
    mov DWORD PTR [rsp + 8], eax    /* lit L */

    movss xmm0, [rip + fx_peak_r]
    mulss xmm0, [rip + .Lf_16_0]
    cvttss2si eax, xmm0
    cmp eax, 16
    jle .Lvm_rc
    mov eax, 16
.Lvm_rc:
    cmp DWORD PTR [r12 + UI_PLAYING], 0
    jne .Lvm_rset
    mov eax, 0
.Lvm_rset:
    mov DWORD PTR [rsp + 12], eax   /* lit R */

    xor ebx, ebx
.Lvm_seg:
    cmp ebx, 16
    jge .Lvs_telemetry
    /* y from bottom upward */
    mov eax, 15
    sub eax, ebx
    imul eax, eax, 8
    add eax, METER_Y + 6
    mov DWORD PTR [rsp + 16], eax
    /* color: hot coral top 2, warn next 3, feel accent rest */
    mov r8d, r14d
    cmp ebx, 14
    jl .Lvm_c1
    mov r8d, C_METER_HOT
    jmp .Lvm_cok
.Lvm_c1:
    cmp ebx, 11
    jl .Lvm_cok
    mov r8d, C_METER_WARN
.Lvm_cok:
    mov DWORD PTR [rsp + 20], r8d
    /* Left bar */
    mov r9d, 225
    cmp ebx, DWORD PTR [rsp + 8]
    jl .Lvm_la
    mov r8d, C_PANEL_HI
    mov r9d, 130
.Lvm_la:
    mov edi, METER_X + 5
    mov esi, DWORD PTR [rsp + 16]
    mov edx, METER_X + 15
    lea ecx, [esi + 5]
    call ui_fill_rect
    /* Center-rail dB tick pips at key thresholds (0/-6/-12/-24 dB) */
    cmp ebx, 14
    je .Lvm_tick
    cmp ebx, 11
    je .Lvm_tick
    cmp ebx, 7
    je .Lvm_tick
    cmp ebx, 3
    je .Lvm_tick
    jmp .Lvm_rb
.Lvm_tick:
    mov edi, METER_X + 16
    mov esi, DWORD PTR [rsp + 16]
    add esi, 2
    mov edx, METER_X + 18
    lea ecx, [esi + 1]
    mov r8d, C_FAINT
    mov r9d, 210
    call ui_fill_rect
.Lvm_rb:
    /* Right bar */
    mov r8d, DWORD PTR [rsp + 20]
    mov r9d, 225
    cmp ebx, DWORD PTR [rsp + 12]
    jl .Lvm_ra
    mov r8d, C_PANEL_HI
    mov r9d, 130
.Lvm_ra:
    mov edi, METER_X + 19
    mov esi, DWORD PTR [rsp + 16]
    mov edx, METER_X + 29
    lea ecx, [esi + 5]
    call ui_fill_rect
    inc ebx
    jmp .Lvm_seg

.Lvs_telemetry:
    /* Sub-bay: Mini ADSR curve, Mini Filter curve, Patch Telemetry specs */
    cmp DWORD PTR [rip + ui_y1], 386
    jl .Lvs_done
    /* divider above telemetry */
    mov edi, VIS_X + 14
    mov esi, 384
    mov edx, VIS_X + VIS_W - 14
    mov ecx, 385
    mov r8d, C_BORDER
    mov r9d, 160
    call ui_fill_rect

    /* --- Mini ADSR Curve (x=274..384, y=393..433) --- */
    mov edi, 274
    mov esi, 393
    mov edx, 110
    mov ecx, 40
    mov r8d, 6
    mov r9d, C_WELL
    mov r10d, 255
    call ui_rrect
    mov edi, 274
    mov esi, 393
    mov edx, 110
    mov ecx, 40
    mov r8d, 6
    mov r9d, C_BORDER
    mov r10d, 170
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_adsr_lbl]
    mov esi, 281
    mov edx, 404
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov r9d, 1
    call ui_text

    /* Compute ADSR vertices */
    movzx eax, BYTE PTR [r13 + PR_ATTACK]
    shr eax, 3                      /* 0..31 */
    add eax, 282
    mov DWORD PTR [rsp + 0], eax    /* xA */
    movzx eax, BYTE PTR [r13 + PR_DECAY]
    shr eax, 3
    add eax, DWORD PTR [rsp + 0]
    add eax, 6
    cmp eax, 344
    jle .Lta_dx
    mov eax, 344
.Lta_dx:
    mov DWORD PTR [rsp + 4], eax    /* xD */
    movzx eax, BYTE PTR [r13 + PR_SUSTAIN]
    imul eax, eax, 22
    shr eax, 8
    mov ecx, 427
    sub ecx, eax
    mov DWORD PTR [rsp + 8], ecx    /* yS */
    movzx eax, BYTE PTR [r13 + PR_RELEASE]
    shr eax, 3
    add eax, 354
    cmp eax, 378
    jle .Lta_rx
    mov eax, 378
.Lta_rx:
    mov DWORD PTR [rsp + 12], eax   /* xR */

    /* A segment */
    mov edi, 280
    mov esi, 427
    mov edx, DWORD PTR [rsp + 0]
    mov ecx, 405
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    /* D segment */
    mov edi, DWORD PTR [rsp + 0]
    mov esi, 405
    mov edx, DWORD PTR [rsp + 4]
    mov ecx, DWORD PTR [rsp + 8]
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    /* S segment */
    mov edi, DWORD PTR [rsp + 4]
    mov esi, DWORD PTR [rsp + 8]
    mov edx, 354
    mov ecx, DWORD PTR [rsp + 8]
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    /* R segment */
    mov edi, 354
    mov esi, DWORD PTR [rsp + 8]
    mov edx, DWORD PTR [rsp + 12]
    mov ecx, 427
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2

    /* --- Mini Filter Response Curve (x=394..494, y=393..433) --- */
    mov edi, 394
    mov esi, 393
    mov edx, 100
    mov ecx, 40
    mov r8d, 6
    mov r9d, C_WELL
    mov r10d, 255
    call ui_rrect
    mov edi, 394
    mov esi, 393
    mov edx, 100
    mov ecx, 40
    mov r8d, 6
    mov r9d, C_BORDER
    mov r10d, 170
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_flt_lbl]
    mov esi, 401
    mov edx, 404
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov r9d, 1
    call ui_text

    movzx eax, BYTE PTR [r13 + PR_CUTOFF]
    imul eax, eax, 76
    shr eax, 8
    add eax, 406
    mov DWORD PTR [rsp + 0], eax    /* fc x */
    movzx eax, BYTE PTR [r13 + PR_RESO]
    imul eax, eax, 10
    shr eax, 8
    mov DWORD PTR [rsp + 4], eax    /* reso peak px */
    movzx eax, BYTE PTR [r13 + PR_FTYPE]
    cmp eax, 3                      /* HP */
    je .Ltf_hp
    cmp eax, 2                      /* BP */
    je .Ltf_bp
    /* LP24/LP12/Notch visual curve */
    mov edi, 400
    mov esi, 416
    mov edx, DWORD PTR [rsp + 0]
    sub edx, 6
    mov ecx, 416
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    mov edi, DWORD PTR [rsp + 0]
    sub edi, 6
    mov esi, 416
    mov edx, DWORD PTR [rsp + 0]
    mov ecx, 414
    sub ecx, DWORD PTR [rsp + 4]
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    mov edi, DWORD PTR [rsp + 0]
    mov esi, 414
    sub esi, DWORD PTR [rsp + 4]
    mov edx, DWORD PTR [rsp + 0]
    add edx, 14
    cmp edx, 488
    jle .Ltf_ex
    mov edx, 488
.Ltf_ex:
    mov ecx, 428
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    jmp .Ltf_specs
.Ltf_hp:
    mov edi, 400
    mov esi, 428
    mov edx, DWORD PTR [rsp + 0]
    mov ecx, 414
    sub ecx, DWORD PTR [rsp + 4]
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    mov edi, DWORD PTR [rsp + 0]
    mov esi, 414
    sub esi, DWORD PTR [rsp + 4]
    mov edx, 488
    mov ecx, 416
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    jmp .Ltf_specs
.Ltf_bp:
    mov edi, 400
    mov esi, 428
    mov edx, DWORD PTR [rsp + 0]
    mov ecx, 410
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2
    mov edi, DWORD PTR [rsp + 0]
    mov esi, 410
    mov edx, 488
    mov ecx, 428
    mov r8d, r14d
    mov r9d, 235
    call .Lu_line2

.Ltf_specs:
    /* --- Row 1 telemetry (x=508, y=408): ENG + FLT + OSC --- */
    lea rdi, [rip + ui_fmt1]
    lea rsi, [rip + .Ls_eng_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_ENGINE]
    and eax, 7
    lea rcx, [rip + .Leng_ptrs]
    mov rsi, QWORD PTR [rcx + rax*8]
    mov rdi, rbx
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_dotsep]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_flt_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_FTYPE]
    cmp eax, 4
    jbe .Lts_ft
    xor eax, eax
.Lts_ft:
    lea rcx, [rip + .Lflt_ptrs]
    mov rsi, QWORD PTR [rcx + rax*8]
    mov rdi, rbx
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_dotsep]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_osc_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_WAVE1]
    and eax, 7
    lea rcx, [rip + .Lwave_ptrs]
    mov rsi, QWORD PTR [rcx + rax*8]
    mov rdi, rbx
    call .Lu_copy
    mov rdi, rax
    mov BYTE PTR [rdi], '+'
    inc rdi
    mov rbx, rdi
    movzx eax, BYTE PTR [r13 + PR_WAVE2]
    and eax, 7
    lea rcx, [rip + .Lwave_ptrs]
    mov rsi, QWORD PTR [rcx + rax*8]
    mov rdi, rbx
    call .Lu_copy
    lea rdi, [rip + ui_fmt1]
    mov esi, 508
    mov edx, 408
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY_DIM
    mov r9d, 1
    call ui_text

    /* --- Row 2 telemetry (x=508, y=426): REV% · DLY% · SHM% · LFO --- */
    lea rdi, [rip + ui_fmt2]
    lea rsi, [rip + .Ls_rev_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_REVERB]
    imul eax, eax, 100
    xor edx, edx
    mov ecx, 255
    div ecx
    mov rdi, rbx
    mov esi, eax
    xor edx, edx
    call .Lu_pad
    mov rdi, rax
    lea rsi, [rip + .Ls_pct]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_dotsep]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_dly_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_DELAY]
    imul eax, eax, 100
    xor edx, edx
    mov ecx, 255
    div ecx
    mov rdi, rbx
    mov esi, eax
    xor edx, edx
    call .Lu_pad
    mov rdi, rax
    lea rsi, [rip + .Ls_pct]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_dotsep]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_shm_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_SHIMMER]
    imul eax, eax, 100
    xor edx, edx
    mov ecx, 255
    div ecx
    mov rdi, rbx
    mov esi, eax
    xor edx, edx
    call .Lu_pad
    mov rdi, rax
    lea rsi, [rip + .Ls_pct]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_dotsep]
    call .Lu_copy
    mov rdi, rax
    lea rsi, [rip + .Ls_lfo_k]
    call .Lu_copy
    mov rbx, rax
    movzx eax, BYTE PTR [r13 + PR_LFO_SHAPE]
    cmp eax, 4
    jbe .Lts_ls
    xor eax, eax
.Lts_ls:
    lea rcx, [rip + .Llfo_ptrs]
    mov rsi, QWORD PTR [rcx + rax*8]
    mov rdi, rbx
    call .Lu_copy
    lea rdi, [rip + ui_fmt2]
    mov esi, 508
    mov edx, 426
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    mov r9d, 1
    call ui_text

.Lvs_done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 7: Interactive Timbre DNA Hardware Rack (8 Machined Knobs)   */
/* ================================================================== */
draw_macros:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], RACK_Y + RACK_H + 2
    jg .Lmc_done
    cmp DWORD PTR [rip + ui_y1], RACK_Y - 2
    jl .Lmc_done

    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax
    mov edi, DWORD PTR [r12 + UI_CUR_PRESET]
    call preset_get
    mov r13, rax

    /* Hardware rack chassis */
    mov edi, 0x0E131B
    mov esi, 0x090D12
    mov edx, RACK_Y
    mov ecx, RACK_H
    call .Lu_set_grad
    mov edi, RACK_X
    mov esi, RACK_Y
    mov edx, RACK_W
    mov ecx, RACK_H
    mov r8d, 12
    mov r9d, 245
    call ui_rrect_grad
    mov edi, RACK_X
    mov esi, RACK_Y
    mov edx, RACK_W
    mov ecx, RACK_H
    mov r8d, 12
    mov r9d, C_BORDER
    mov r10d, 255
    call ui_rrect_stroke
    /* subtle corner screw dots */
    mov edi, RACK_X + 10
    mov esi, RACK_Y + 10
    movss xmm0, [rip + .Lf_1_8]
    mov r8d, C_BORDER_HI
    mov r9d, 190
    call ui_disc
    mov edi, RACK_X + RACK_W - 10
    mov esi, RACK_Y + 10
    movss xmm0, [rip + .Lf_1_8]
    mov r8d, C_BORDER_HI
    mov r9d, 190
    call ui_disc
    mov edi, RACK_X + 10
    mov esi, RACK_Y + RACK_H - 10
    movss xmm0, [rip + .Lf_1_8]
    mov r8d, C_BORDER_HI
    mov r9d, 190
    call ui_disc
    mov edi, RACK_X + RACK_W - 10
    mov esi, RACK_Y + RACK_H - 10
    movss xmm0, [rip + .Lf_1_8]
    mov r8d, C_BORDER_HI
    mov r9d, 190
    call ui_disc

    /* Header row */
    mov edi, RACK_X + 24
    mov esi, RACK_Y + 20
    movss xmm0, [rip + .Lf_2_6]
    mov r8d, r14d
    mov r9d, 220
    call ui_disc
    lea rdi, [rip + .Ls_timbre]
    mov esi, RACK_X + 36
    mov edx, RACK_Y + 24
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY
    mov r9d, 2
    call ui_text

    mov rdi, r12
    call .Lu_any_mod
    test eax, eax
    jz .Lmc_hint
    lea rdi, [rip + .Ls_modified]
    mov esi, RACK_X + RACK_W - 24
    mov edx, RACK_Y + 24
    mov ecx, FONT_LABEL
    mov r8d, r14d
    mov r9d, 2
    call ui_text_right
    jmp .Lmc_knobs
.Lmc_hint:
    lea rdi, [rip + .Ls_macros_h]
    mov esi, RACK_X + RACK_W - 24
    mov edx, RACK_Y + 24
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov r9d, 1
    call ui_text_right

.Lmc_knobs:
    xor ebx, ebx
.Lmc_loop:
    cmp ebx, 8
    jge .Lmc_done
    mov eax, ebx
    imul eax, eax, KNOB_DX
    add eax, KNOB_X0
    mov r15d, eax                   /* cx */
    mov DWORD PTR [rsp + 0], eax

    /* effective value 0..255 + signed offset */
    mov rdi, r12
    mov rsi, r13
    mov edx, ebx
    call .Lu_eff_macro
    mov DWORD PTR [rsp + 4], eax    /* eff 0..255 */
    movsx ecx, BYTE PTR [r12 + UI_MACROS + rbx]
    mov DWORD PTR [rsp + 8], ecx    /* signed live offset */

    /* Soft accent halo behind active/modified knob */
    cmp ecx, 0
    je .Lmc_ticks
    mov edi, r15d
    mov esi, KNOB_CY
    mov edx, 36
    mov ecx, 36
    mov r8d, r14d
    mov r9d, 40
    call ui_glow

.Lmc_ticks:
    /* 11 subtle outer radial tick dots (indices 90..270 step 18) */
    mov DWORD PTR [rsp + 12], 90
.Lmc_tk:
    mov eax, DWORD PTR [rsp + 12]
    cmp eax, 270
    jg .Lmc_track
    mov ecx, eax
    cmp ecx, 240
    jl .Lmc_tkok
    sub ecx, 240
.Lmc_tkok:
    lea rdx, [rip + ui_sin_tab]
    movsx edi, WORD PTR [rdx + rcx*4]
    movsx esi, WORD PTR [rdx + rcx*4 + 2]
    imul edi, edi, 32
    sar edi, 12
    add edi, r15d
    imul esi, esi, 32
    sar esi, 12
    add esi, KNOB_CY
    movss xmm0, [rip + .Lf_1_4]
    mov r8d, C_BORDER_HI
    mov r9d, 190
    cmp DWORD PTR [rsp + 12], 180
    jne .Lmc_tkd
    movss xmm0, [rip + .Lf_1_8]
    mov r8d, C_SECONDARY
    mov r9d, 220
.Lmc_tkd:
    call ui_disc
    add DWORD PTR [rsp + 12], 18
    jmp .Lmc_tk

.Lmc_track:
    /* Background arc track (90..270 at r=27) */
    mov edi, r15d
    mov esi, KNOB_CY
    mov edx, 90
    mov ecx, 270
    mov r8d, 27
    mov r9d, C_WELL
    mov r10d, 235
    movss xmm0, [rip + .Lf_2_2]
    call ui_arc

    /* Illuminated LED value arc in unified feel accent */
    mov eax, DWORD PTR [rsp + 4]
    imul eax, eax, 180
    shr eax, 8                      /* 0..180 steps */
    add eax, 90
    mov DWORD PTR [rsp + 16], eax   /* end idx */
    mov edi, r15d
    mov esi, KNOB_CY
    mov edx, 90
    mov ecx, eax
    mov r8d, 27
    mov r9d, r14d
    mov r10d, 248
    movss xmm0, [rip + .Lf_2_2]
    call ui_arc

    /* Machined metallic knob cap: shadow + top-left bevel + dark brushed face */
    mov edi, r15d
    mov esi, KNOB_CY + 2
    movss xmm0, [rip + .Lf_22_0]
    mov r8d, 0x000000
    mov r9d, 150
    call ui_disc

    lea edi, [r15d - 1]
    mov esi, KNOB_CY - 1
    movss xmm0, [rip + .Lf_21_0]
    mov r8d, 0x3A4350
    mov r9d, 220
    call ui_disc

    mov edi, r15d
    mov esi, KNOB_CY
    movss xmm0, [rip + .Lf_21_0]
    mov r8d, 0x202731
    mov r9d, 255
    call ui_disc

    mov edi, r15d
    mov esi, KNOB_CY + 1
    movss xmm0, [rip + .Lf_19_0]
    mov r8d, 0x10151C
    mov r9d, 255
    call ui_disc

    /* Machined indicator needle from r=6 to r=17 along end idx + glowing tip */
    mov eax, DWORD PTR [rsp + 16]
    cmp eax, 240
    jl .Lmc_ndok
    sub eax, 240
.Lmc_ndok:
    lea rcx, [rip + ui_sin_tab]
    movsx r8d, WORD PTR [rcx + rax*4]
    movsx r9d, WORD PTR [rcx + rax*4 + 2]
    mov edi, r8d
    imul edi, edi, 6
    sar edi, 12
    add edi, r15d
    mov esi, r9d
    imul esi, esi, 6
    sar esi, 12
    add esi, KNOB_CY
    mov edx, r8d
    imul edx, edx, 17
    sar edx, 12
    add edx, r15d
    mov ecx, r9d
    imul ecx, ecx, 17
    sar ecx, 12
    add ecx, KNOB_CY
    mov DWORD PTR [rsp + 20], edx   /* tip x */
    mov DWORD PTR [rsp + 24], ecx   /* tip y */
    mov r8d, C_IVORY
    cmp DWORD PTR [rsp + 8], 0
    je .Lmc_ndcol
    mov r8d, r14d
.Lmc_ndcol:
    mov DWORD PTR [rsp + 28], r8d   /* tip color */
    mov r9d, 255
    call .Lu_line2

    mov edi, DWORD PTR [rsp + 20]
    mov esi, DWORD PTR [rsp + 24]
    movss xmm0, [rip + .Lf_1_6]
    mov r8d, DWORD PTR [rsp + 28]
    mov r9d, 255
    call ui_disc

    /* Center cap rivet */
    mov edi, r15d
    mov esi, KNOB_CY
    movss xmm0, [rip + .Lf_2_6]
    mov r8d, 0x2B333E
    mov r9d, 255
    call ui_disc

    /* Label */
    lea rcx, [rip + .Lknob_ptrs]
    mov rdi, QWORD PTR [rcx + rbx*8]
    mov esi, r15d
    mov edx, 598
    mov ecx, FONT_LABEL
    mov r8d, C_SECONDARY
    mov r9d, 1
    call ui_text_center

    /* Value readout (0..99 or signed offset badge if tweaked!) */
    mov ecx, DWORD PTR [rsp + 8]
    test ecx, ecx
    jz .Lmc_val_base
    lea rdi, [rip + ui_fmt1]
    mov esi, ecx
    call .Lu_signed
    mov r8d, r14d
    jmp .Lmc_val_draw
.Lmc_val_base:
    mov eax, DWORD PTR [rsp + 4]
    imul eax, eax, 99
    xor edx, edx
    mov ecx, 255
    div ecx
    lea rdi, [rip + ui_fmt1]
    mov esi, eax
    mov edx, 2
    call .Lu_pad
    mov r8d, C_IVORY_DIM
.Lmc_val_draw:
    lea rdi, [rip + ui_fmt1]
    mov esi, r15d
    mov edx, 617
    mov ecx, FONT_VAL
    mov r9d, 1
    call ui_text_center

    inc ebx
    jmp .Lmc_loop

.Lmc_done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 8: Right Cue Shelf + Texture Filter Strip + 8 Generous Cards */
/* ================================================================== */
draw_cues:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], CUE_Y + CUE_H + 2
    jg .Lcq_done
    cmp DWORD PTR [rip + ui_y1], CUE_Y - 2
    jl .Lcq_done

    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax

    /* Shelf glass panel */
    mov edi, 0x0E131B
    mov esi, 0x090D12
    mov edx, CUE_Y
    mov ecx, CUE_H
    call .Lu_set_grad
    mov edi, CUE_X
    mov esi, CUE_Y
    mov edx, CUE_W
    mov ecx, CUE_H
    mov r8d, 12
    mov r9d, 245
    call ui_rrect_grad
    mov edi, CUE_X
    mov esi, CUE_Y
    mov edx, CUE_W
    mov ecx, CUE_H
    mov r8d, 12
    mov r9d, C_BORDER
    mov r10d, 255
    call ui_rrect_stroke

    /* Header: CUE LIBRARY + pos / total */
    lea rdi, [rip + .Ls_cueshead]
    mov esi, CUE_X + 16
    mov edx, CUE_Y + 21
    mov ecx, FONT_LABEL
    mov r8d, C_IVORY
    mov r9d, 2
    call ui_text

    mov rdi, r12
    call .Lu_filt_count
    mov DWORD PTR [rsp + 0], eax    /* total 16 or 256 */
    mov rdi, r12
    mov esi, DWORD PTR [r12 + UI_CUR_PRESET]
    and esi, 255
    call .Lu_local_to_pos
    lea rbx, [rax + 1]
    lea rdi, [rip + ui_fmt1]
    mov esi, ebx
    mov edx, 3
    call .Lu_pad
    mov rdi, rax
    lea rsi, [rip + .Ls_slash]
    call .Lu_copy
    mov rdi, rax
    mov esi, DWORD PTR [rsp + 0]
    mov edx, 2
    call .Lu_pad
    lea rdi, [rip + ui_fmt1]
    mov esi, CUE_X + CUE_W - 16
    mov edx, CUE_Y + 21
    mov ecx, FONT_LABEL
    mov r8d, r14d
    mov r9d, 1
    call ui_text_right

    /* Archetype Filter Strip: [ < ]  ALL TEXTURES / NAME  [ > ] */
    mov edi, FLT_X
    mov esi, FLT_Y
    mov edx, FLT_W
    mov ecx, FLT_H
    mov r8d, 6
    mov r9d, C_WELL
    mov r10d, 255
    call ui_rrect
    mov edi, FLT_X
    mov esi, FLT_Y
    mov edx, FLT_W
    mov ecx, FLT_H
    mov r8d, 6
    mov r9d, C_BORDER_HI
    cmp DWORD PTR [r12 + UI_TEX_FILTER], 0
    jl .Lcq_fltst
    mov r9d, r14d
.Lcq_fltst:
    mov r10d, 180
    call ui_rrect_stroke
    /* chevrons */
    mov edi, FLT_X + 16
    mov esi, FLT_Y + 9
    mov edx, FLT_X + 12
    mov ecx, FLT_Y + 13
    mov r8d, C_SECONDARY
    mov r9d, 220
    call .Lu_line2
    mov edi, FLT_X + 12
    mov esi, FLT_Y + 13
    mov edx, FLT_X + 16
    mov ecx, FLT_Y + 17
    mov r8d, C_SECONDARY
    mov r9d, 220
    call .Lu_line2
    mov edi, FLT_X + FLT_W - 16
    mov esi, FLT_Y + 9
    mov edx, FLT_X + FLT_W - 12
    mov ecx, FLT_Y + 13
    mov r8d, C_SECONDARY
    mov r9d, 220
    call .Lu_line2
    mov edi, FLT_X + FLT_W - 12
    mov esi, FLT_Y + 13
    mov edx, FLT_X + FLT_W - 16
    mov ecx, FLT_Y + 17
    mov r8d, C_SECONDARY
    mov r9d, 220
    call .Lu_line2

    mov eax, DWORD PTR [r12 + UI_TEX_FILTER]
    test eax, eax
    js .Lcq_all_lbl
    and eax, 15
    lea rcx, [rip + .Ltex_full_ptrs]
    mov rdi, QWORD PTR [rcx + rax*8]
    mov r8d, r14d
    jmp .Lcq_flt_tx
.Lcq_all_lbl:
    lea rdi, [rip + .Ls_all_tex]
    mov r8d, C_SECONDARY
.Lcq_flt_tx:
    mov esi, FLT_X + FLT_W / 2
    mov edx, FLT_Y + 17
    mov ecx, FONT_LABEL
    mov r9d, 2
    call ui_text_center

    /* 8 Cue Cards */
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    shl eax, 8
    mov DWORD PTR [rsp + 4], eax    /* cat base */
    xor ebx, ebx
.Lcq_loop:
    cmp ebx, 8
    jge .Lcq_scroll
    mov eax, DWORD PTR [r12 + UI_LIST_SCROLL]
    add eax, ebx
    cmp eax, DWORD PTR [rsp + 0]    /* past filtered count? */
    jge .Lcq_scroll
    mov DWORD PTR [rsp + 8], eax    /* filtered row idx */
    mov rdi, r12
    mov esi, eax
    call .Lu_filt_local
    mov r15d, eax                   /* local cue 0..255 */
    add eax, DWORD PTR [rsp + 4]    /* abs preset idx */
    mov DWORD PTR [rsp + 12], eax

    mov eax, ebx
    imul eax, eax, CUE_ROW_PITCH
    add eax, CUE_ROW_Y
    mov DWORD PTR [rsp + 16], eax   /* card_y */
    /* band cull */
    lea ecx, [eax + CUE_ROW_H + 2]
    cmp ecx, DWORD PTR [rip + ui_y0]
    jl .Lcq_next
    lea ecx, [eax - 2]
    cmp ecx, DWORD PTR [rip + ui_y1]
    jge .Lcq_next

    mov edi, DWORD PTR [rsp + 12]
    call preset_get
    mov r13, rax

    mov eax, DWORD PTR [rsp + 12]
    cmp eax, DWORD PTR [r12 + UI_CUR_PRESET]
    jne .Lcq_card_inact

    /* Active cue card */
    mov edi, CUE_ROW_X
    mov esi, DWORD PTR [rsp + 16]
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 7
    mov r9d, r14d
    mov r10d, 30
    call ui_rrect
    mov edi, CUE_ROW_X
    mov esi, DWORD PTR [rsp + 16]
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 7
    mov r9d, r14d
    mov r10d, 175
    call ui_rrect_stroke
    mov edi, CUE_ROW_X + 1
    mov esi, DWORD PTR [rsp + 16]
    add esi, 9
    lea edx, [edi + 3]
    mov ecx, DWORD PTR [rsp + 16]
    add ecx, CUE_ROW_H - 9
    mov r8d, r14d
    mov r9d, 255
    call ui_fill_rect
    jmp .Lcq_card_tx

.Lcq_card_inact:
    mov edi, CUE_ROW_X
    mov esi, DWORD PTR [rsp + 16]
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 7
    mov r9d, C_PANEL_HI
    mov r10d, 140
    call ui_rrect
    mov edi, CUE_ROW_X
    mov esi, DWORD PTR [rsp + 16]
    mov edx, CUE_ROW_W
    mov ecx, CUE_ROW_H
    mov r8d, 7
    mov r9d, C_BORDER
    mov r10d, 95
    call ui_rrect_stroke

.Lcq_card_tx:
    /* index 001..256 */
    lea rdi, [rip + ui_fmt1]
    lea esi, [r15d + 1]
    mov edx, 3
    call .Lu_pad
    mov eax, DWORD PTR [rsp + 12]
    mov r8d, C_FAINT
    cmp eax, DWORD PTR [r12 + UI_CUR_PRESET]
    jne .Lcq_ic
    mov r8d, r14d
.Lcq_ic:
    lea rdi, [rip + ui_fmt1]
    mov esi, CUE_ROW_X + 12
    mov edx, DWORD PTR [rsp + 16]
    add edx, 23
    mov ecx, FONT_LABEL
    mov r9d, 1
    call ui_text

    /* archetype mini tag right-aligned */
    movzx eax, BYTE PTR [r13 + PR_TEXTURE]
    and eax, 15
    lea rcx, [rip + .Ltex_tag_ptrs]
    mov rdi, QWORD PTR [rcx + rax*8]
    mov esi, CUE_ROW_X + CUE_ROW_W - 10
    mov edx, DWORD PTR [rsp + 16]
    add edx, 22
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov eax, DWORD PTR [rsp + 12]
    cmp eax, DWORD PTR [r12 + UI_CUR_PRESET]
    jne .Lcq_tc
    mov r8d, r14d
.Lcq_tc:
    mov r9d, 1
    call ui_text_right

    /* Cue Name */
    mov rdi, r13
    lea rsi, [rip + ui_fmt2]
    call preset_build_name
    mov eax, DWORD PTR [rsp + 12]
    mov r8d, C_IVORY_DIM
    cmp eax, DWORD PTR [r12 + UI_CUR_PRESET]
    jne .Lcq_nc
    mov r8d, C_IVORY
.Lcq_nc:
    lea rdi, [rip + ui_fmt2]
    mov esi, CUE_ROW_X + 42
    mov edx, DWORD PTR [rsp + 16]
    add edx, 23
    mov ecx, FONT_CUE
    xor r9d, r9d
    sub rsp, 16
    mov QWORD PTR [rsp], CUE_ROW_X + CUE_ROW_W - 58
    call ui_text_clip
    add rsp, 16

    /* Texture phrase excerpt (13px clean) */
    mov rdi, r13
    lea rsi, [rip + ui_fmt3]
    call preset_build_texture
    mov eax, DWORD PTR [rsp + 12]
    mov r8d, C_MUTED
    cmp eax, DWORD PTR [r12 + UI_CUR_PRESET]
    jne .Lcq_dc
    mov edi, r14d
    mov esi, C_IVORY_DIM
    mov edx, 100
    call ui_lerp_color
    mov r8d, eax
.Lcq_dc:
    lea rdi, [rip + ui_fmt3]
    mov esi, CUE_ROW_X + 12
    mov edx, DWORD PTR [rsp + 16]
    add edx, 44
    mov ecx, FONT_UI
    xor r9d, r9d
    sub rsp, 16
    mov QWORD PTR [rsp], CUE_ROW_X + CUE_ROW_W - 12
    call ui_text_clip
    add rsp, 16

.Lcq_next:
    inc ebx
    jmp .Lcq_loop

.Lcq_scroll:
    /* Bottom mini scrollbar track */
    mov edi, CUE_ROW_X
    mov esi, 642
    mov edx, CUE_ROW_X + CUE_ROW_W
    mov ecx, 645
    mov r8d, C_WELL
    mov r9d, 255
    call ui_fill_rect
    mov ecx, DWORD PTR [rsp + 0]    /* total */
    test ecx, ecx
    jz .Lcq_done
    mov eax, 8
    imul eax, eax, CUE_ROW_W
    xor edx, edx
    div ecx
    cmp eax, 28
    jge .Lcq_thw
    mov eax, 28
.Lcq_thw:
    cmp eax, CUE_ROW_W
    jle .Lcq_thw2
    mov eax, CUE_ROW_W
.Lcq_thw2:
    mov ebx, eax                    /* thumb w */
    mov ecx, DWORD PTR [rsp + 0]
    sub ecx, 8
    jle .Lcq_thx0
    mov eax, CUE_ROW_W
    sub eax, ebx
    imul eax, DWORD PTR [r12 + UI_LIST_SCROLL]
    xor edx, edx
    div ecx
    add eax, CUE_ROW_X
    jmp .Lcq_thdraw
.Lcq_thx0:
    mov eax, CUE_ROW_X
.Lcq_thdraw:
    mov edi, eax
    mov esi, 642
    lea edx, [eax + ebx]
    mov ecx, 645
    mov r8d, r14d
    mov r9d, 190
    call ui_fill_rect

.Lcq_done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  LAYER 9: Luxury Play Surface (Octave, Voicing, Sculpted Keybed)    */
/* ================================================================== */
draw_keyboard:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov r12, QWORD PTR [rip + ui_ctxp]
    cmp DWORD PTR [rip + ui_y0], KBD_Y + KBD_H + 2
    jg .Lkb_done
    cmp DWORD PTR [rip + ui_y1], KBD_Y - 2
    jl .Lkb_done

    mov edi, DWORD PTR [r12 + UI_CATEGORY]
    call .Lu_accent
    mov r14d, eax

    /* Console tray chassis */
    mov edi, 0x0E131B
    mov esi, 0x080B10
    mov edx, KBD_Y
    mov ecx, KBD_H
    call .Lu_set_grad
    mov edi, KBD_X
    mov esi, KBD_Y
    mov edx, KBD_W
    mov ecx, KBD_H
    mov r8d, 12
    mov r9d, 250
    call ui_rrect_grad
    mov edi, KBD_X
    mov esi, KBD_Y
    mov edx, KBD_W
    mov ecx, KBD_H
    mov r8d, 12
    mov r9d, C_BORDER
    mov r10d, 255
    call ui_rrect_stroke

    /* Left control well header */
    lea rdi, [rip + .Ls_playsurf]
    mov esi, 278
    mov edx, 682
    mov ecx, FONT_LABEL
    mov r8d, C_MUTED
    mov r9d, 2
    call ui_text

    /* Octave -/+ buttons + numeric readout */
    mov edi, OCT_M_CX
    mov esi, OCT_CY
    movss xmm0, [rip + .Lf_14_5]
    mov r8d, C_PANEL_HI
    mov r9d, 240
    call ui_disc
    mov edi, OCT_M_CX - OCT_R
    mov esi, OCT_CY - OCT_R
    mov edx, OCT_R * 2
    mov ecx, OCT_R * 2
    mov r8d, OCT_R
    mov r9d, C_BORDER_HI
    mov r10d, 220
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_minus]
    mov esi, OCT_M_CX
    mov edx, OCT_CY + 5
    mov ecx, FONT_CUE
    mov r8d, C_IVORY_DIM
    xor r9d, r9d
    call ui_text_center

    mov edi, OCT_P_CX
    mov esi, OCT_CY
    movss xmm0, [rip + .Lf_14_5]
    mov r8d, C_PANEL_HI
    mov r9d, 240
    call ui_disc
    mov edi, OCT_P_CX - OCT_R
    mov esi, OCT_CY - OCT_R
    mov edx, OCT_R * 2
    mov ecx, OCT_R * 2
    mov r8d, OCT_R
    mov r9d, C_BORDER_HI
    mov r10d, 220
    call ui_rrect_stroke
    lea rdi, [rip + .Ls_plus]
    mov esi, OCT_P_CX
    mov edx, OCT_CY + 5
    mov ecx, FONT_CUE
    mov r8d, C_IVORY_DIM
    xor r9d, r9d
    call ui_text_center

    lea rdi, [rip + .Ls_octave]
    mov esi, 376
    mov edx, 705
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    mov r9d, 2
    call ui_text_center
    lea rdi, [rip + ui_fmt1]
    mov esi, DWORD PTR [r12 + UI_OCTAVE]
    mov edx, 2
    call .Lu_pad
    lea rdi, [rip + ui_fmt1]
    mov esi, 376
    mov edx, 722
    mov ecx, FONT_VAL
    mov r8d, C_IVORY
    mov r9d, 2
    call ui_text_center

    /* 4 Voicing Pills: 1 / 5TH / TRI / OPEN */
    xor ebx, ebx
.Lkb_vloop:
    cmp ebx, 4
    jge .Lkb_hint
    mov eax, ebx
    imul eax, eax, VOICE_PITCH
    add eax, VOICE_X0
    mov DWORD PTR [rsp + 0], eax
    cmp ebx, DWORD PTR [r12 + UI_VOICING]
    jne .Lkb_vi
    mov edi, eax
    mov esi, VOICE_Y
    mov edx, VOICE_W
    mov ecx, VOICE_H
    mov r8d, 5
    mov r9d, r14d
    mov r10d, 42
    call ui_rrect
    mov edi, DWORD PTR [rsp + 0]
    mov esi, VOICE_Y
    mov edx, VOICE_W
    mov ecx, VOICE_H
    mov r8d, 5
    mov r9d, r14d
    mov r10d, 200
    call ui_rrect_stroke
    mov r8d, r14d
    jmp .Lkb_vtx
.Lkb_vi:
    mov edi, eax
    mov esi, VOICE_Y
    mov edx, VOICE_W
    mov ecx, VOICE_H
    mov r8d, 5
    mov r9d, C_WELL
    mov r10d, 255
    call ui_rrect
    mov edi, DWORD PTR [rsp + 0]
    mov esi, VOICE_Y
    mov edx, VOICE_W
    mov ecx, VOICE_H
    mov r8d, 5
    mov r9d, C_BORDER
    mov r10d, 190
    call ui_rrect_stroke
    mov r8d, C_MUTED
.Lkb_vtx:
    lea rcx, [rip + .Lvoice_ptrs]
    mov rdi, QWORD PTR [rcx + rbx*8]
    mov esi, DWORD PTR [rsp + 0]
    add esi, VOICE_W / 2
    mov edx, VOICE_Y + 17
    mov ecx, FONT_LABEL
    mov r9d, 1
    call ui_text_center
    inc ebx
    jmp .Lkb_vloop

.Lkb_hint:
    lea rdi, [rip + .Ls_hint]
    mov esi, 278
    mov edx, 777
    mov ecx, FONT_LABEL
    mov r8d, C_FAINT
    xor r9d, r9d
    call ui_text

    /* Luxury Grand-Piano Red Felt keybed strip above keys */
    mov edi, KEY_X0
    mov esi, KEY_Y0 - 4
    mov edx, KEY_X0 + 14 * KEY_W - 1
    mov ecx, KEY_Y0
    mov r8d, C_FELT_RED
    mov r9d, 230
    call ui_fill_rect
    mov edi, KEY_X0
    mov esi, KEY_Y0 - 1
    mov edx, KEY_X0 + 14 * KEY_W - 1
    mov ecx, KEY_Y0
    mov r8d, 0x000000
    mov r9d, 140
    call ui_fill_rect

    /* Base MIDI note = (octave + 1) * 12 */
    mov eax, DWORD PTR [r12 + UI_OCTAVE]
    inc eax
    imul eax, eax, 12
    mov DWORD PTR [rsp + 4], eax    /* base_note */
    mov eax, DWORD PTR [r12 + UI_NOTE]
    mov DWORD PTR [rsp + 8], eax    /* active_note */

    /* 14 Ivory White Keys */
    xor ebx, ebx
.Lkb_wloop:
    cmp ebx, 14
    jge .Lkb_blacks
    mov eax, ebx
    imul eax, eax, KEY_W
    add eax, KEY_X0
    mov DWORD PTR [rsp + 12], eax   /* kx */
    mov eax, ebx
    mov ecx, 7
    xor edx, edx
    div ecx                         /* eax=oct_off, edx=deg */
    lea rcx, [rip + .Ls_white_semi]
    movzx esi, BYTE PTR [rcx + rdx]
    imul eax, eax, 12
    add eax, esi
    add eax, DWORD PTR [rsp + 4]
    mov r15d, eax                   /* midi note */

    cmp r15d, DWORD PTR [rsp + 8]
    jne .Lkb_w_idle
    /* Active key: unified feel accent illuminated ivory */
    mov edi, r14d
    mov esi, 0xFFFFFF
    mov edx, 90
    call ui_lerp_color
    mov DWORD PTR [rsp + 16], eax
    mov edi, r14d
    mov esi, 0x101010
    mov edx, 45
    call ui_lerp_color
    mov edi, DWORD PTR [rsp + 16]
    mov esi, eax
    mov edx, KEY_Y0
    mov ecx, KEY_H
    call .Lu_set_grad
    jmp .Lkb_w_draw
.Lkb_w_idle:
    mov edi, 0xF4EEE2
    mov esi, 0xC9BFAD
    mov edx, KEY_Y0
    mov ecx, KEY_H
    call .Lu_set_grad
.Lkb_w_draw:
    mov edi, DWORD PTR [rsp + 12]
    mov esi, KEY_Y0
    mov edx, KEY_W - 2
    mov ecx, KEY_H
    mov r8d, 5
    mov r9d, 255
    call ui_rrect_grad
    /* top shadow under felt lip */
    mov edi, DWORD PTR [rsp + 12]
    mov esi, KEY_Y0
    mov edx, DWORD PTR [rsp + 12]
    add edx, KEY_W - 2
    mov ecx, KEY_Y0 + 5
    mov r8d, 0x000000
    mov r9d, 55
    call ui_fill_rect
    /* lower sculpted ivory lip edge */
    mov edi, DWORD PTR [rsp + 12]
    add edi, 2
    mov esi, KEY_Y0 + KEY_H - 4
    mov edx, DWORD PTR [rsp + 12]
    add edx, KEY_W - 4
    mov ecx, KEY_Y0 + KEY_H - 2
    mov r8d, 0x000000
    mov r9d, 48
    call ui_fill_rect

    /* Label C4 / C5 on octave roots */
    mov eax, ebx
    mov ecx, 7
    xor edx, edx
    div ecx
    test edx, edx
    jnz .Lkb_wnext
    lea rdi, [rip + ui_fmt1]
    mov BYTE PTR [rdi], 'C'
    inc rdi
    mov esi, DWORD PTR [r12 + UI_OCTAVE]
    add esi, eax
    xor edx, edx
    call .Lu_pad
    mov edi, r14d
    call .Lu_ink_for
    mov r8d, 0x625B50
    cmp r15d, DWORD PTR [rsp + 8]
    jne .Lkb_wlbc
    mov r8d, eax
.Lkb_wlbc:
    lea rdi, [rip + ui_fmt1]
    mov esi, DWORD PTR [rsp + 12]
    add esi, 9
    mov edx, KEY_Y0 + KEY_H - 11
    mov ecx, FONT_LABEL
    xor r9d, r9d
    call ui_text
.Lkb_wnext:
    inc ebx
    jmp .Lkb_wloop

.Lkb_blacks:
    /* 10 Sculpted Ebony Black Keys across 2 octaves */
    xor r13d, r13d                  /* oct 0..1 */
.Lkb_boct:
    cmp r13d, 2
    jge .Lkb_done
    xor ebx, ebx                    /* 0..4 */
.Lkb_bloop:
    cmp ebx, 5
    jge .Lkb_bnext_oct
    lea rcx, [rip + .Ls_black_pos]
    movzx eax, BYTE PTR [rcx + rbx]
    mov ecx, r13d
    imul ecx, ecx, 7
    add eax, ecx
    imul eax, eax, KEY_W
    add eax, KEY_X0 + KEY_W - BLACK_W / 2 - 1
    mov DWORD PTR [rsp + 12], eax   /* bx */

    lea rcx, [rip + .Ls_black_semi]
    movzx esi, BYTE PTR [rcx + rbx]
    mov eax, r13d
    imul eax, eax, 12
    add eax, esi
    add eax, DWORD PTR [rsp + 4]
    mov r15d, eax

    /* soft cast shadow on neighboring ivory keys */
    mov edi, DWORD PTR [rsp + 12]
    add edi, 2
    mov esi, KEY_Y0
    mov edx, BLACK_W + 2
    mov ecx, BLACK_H + 5
    mov r8d, 5
    mov r9d, 0x000000
    mov r10d, 105
    call ui_rrect

    cmp r15d, DWORD PTR [rsp + 8]
    jne .Lkb_b_idle
    mov edi, r14d
    mov esi, 0xFFFFFF
    mov edx, 55
    call ui_lerp_color
    mov DWORD PTR [rsp + 16], eax
    mov edi, r14d
    mov esi, 0x0A0E14
    mov edx, 130
    call ui_lerp_color
    mov edi, DWORD PTR [rsp + 16]
    mov esi, eax
    mov edx, KEY_Y0
    mov ecx, BLACK_H
    call .Lu_set_grad
    jmp .Lkb_b_draw
.Lkb_b_idle:
    mov edi, 0x252B34
    mov esi, 0x0B0E13
    mov edx, KEY_Y0
    mov ecx, BLACK_H
    call .Lu_set_grad
.Lkb_b_draw:
    mov edi, DWORD PTR [rsp + 12]
    mov esi, KEY_Y0
    mov edx, BLACK_W
    mov ecx, BLACK_H
    mov r8d, 4
    mov r9d, 255
    call ui_rrect_grad
    /* glossy top facet bevel */
    mov edi, DWORD PTR [rsp + 12]
    add edi, 5
    mov esi, KEY_Y0 + 3
    mov edx, DWORD PTR [rsp + 12]
    add edx, BLACK_W - 5
    mov ecx, KEY_Y0 + 4
    mov r8d, C_SPECULAR
    mov r9d, 38
    call ui_fill_rect
    /* lower angled lip */
    mov edi, DWORD PTR [rsp + 12]
    add edi, 3
    mov esi, KEY_Y0 + BLACK_H - 9
    mov edx, DWORD PTR [rsp + 12]
    add edx, BLACK_W - 3
    mov ecx, KEY_Y0 + BLACK_H - 3
    mov r8d, 0x000000
    mov r9d, 85
    call ui_fill_rect

    inc ebx
    jmp .Lkb_bloop
.Lkb_bnext_oct:
    inc r13d
    jmp .Lkb_boct

.Lkb_done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ================================================================== */
/*  Band Entry Point                                                   */
/* ================================================================== */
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

/* ================================================================== */
/*  Input helpers & callbacks (click, drag, release, key)              */
/* ================================================================== */
ui_scroll_fix:
    push r12
    mov r12, rdi
    call .Lu_filt_count
    mov r8d, eax                    /* total (16 or 256) */
    mov rdi, r12
    mov esi, DWORD PTR [r12 + UI_CUR_PRESET]
    and esi, 255
    call .Lu_local_to_pos
    mov ecx, eax                    /* row pos */
    mov edx, DWORD PTR [r12 + UI_LIST_SCROLL]
    cmp ecx, edx
    jge .Lsf_hi
    mov edx, ecx
.Lsf_hi:
    lea eax, [edx + 7]
    cmp ecx, eax
    jle .Lsf_clamp
    lea edx, [ecx - 7]
.Lsf_clamp:
    test edx, edx
    jns .Lsf_ok1
    xor edx, edx
.Lsf_ok1:
    mov eax, r8d
    sub eax, 8
    jns .Lsf_max
    xor eax, eax
.Lsf_max:
    cmp edx, eax
    jle .Lsf_ok2
    mov edx, eax
.Lsf_ok2:
    mov DWORD PTR [r12 + UI_LIST_SCROLL], edx
    pop r12
    ret

ui_octave_shift:
    mov eax, DWORD PTR [rdi + UI_OCTAVE]
    add eax, esi
    cmp eax, 2
    jl .Los_no
    cmp eax, 6
    jg .Los_no
    mov DWORD PTR [rdi + UI_OCTAVE], eax
    mov ecx, DWORD PTR [rdi + UI_NOTE]
    mov r8d, esi
    imul r8d, r8d, 12
    add ecx, r8d
    cmp ecx, 24
    jge .Los_c1
    mov ecx, 24
.Los_c1:
    cmp ecx, 96
    jle .Los_c2
    mov ecx, 96
.Los_c2:
    mov DWORD PTR [rdi + UI_NOTE], ecx
    mov DWORD PTR [rdi + UI_NEED_REDRAW], 1
    mov eax, 1
    ret
.Los_no:
    xor eax, eax
    ret

/* ui_step_cue(rdi=ctx, esi=delta +1/-1) */
ui_step_cue:
    push rbx
    push r12
    mov r12, rdi
    mov ebx, esi
    call .Lu_filt_count
    mov r8d, eax                    /* total */
    mov rdi, r12
    mov esi, DWORD PTR [r12 + UI_CUR_PRESET]
    and esi, 255
    call .Lu_local_to_pos
    add eax, ebx
    test eax, eax
    jns .Lsc_p1
    lea eax, [r8d - 1]
.Lsc_p1:
    cmp eax, r8d
    jl .Lsc_p2
    xor eax, eax
.Lsc_p2:
    mov rdi, r12
    mov esi, eax
    call .Lu_filt_local
    mov ecx, DWORD PTR [r12 + UI_CATEGORY]
    shl ecx, 8
    add ecx, eax
    mov DWORD PTR [r12 + UI_CUR_PRESET], ecx
    mov rdi, r12
    call ui_scroll_fix
    mov DWORD PTR [r12 + UI_NEED_REDRAW], 1
    mov eax, 1
    pop r12
    pop rbx
    ret

/* ui_cycle_tex_filter(rdi=ctx, esi=delta) */
ui_cycle_tex_filter:
    push r12
    mov r12, rdi
    mov eax, DWORD PTR [r12 + UI_TEX_FILTER]
    add eax, esi
    cmp eax, -1
    jge .Lcf_lo
    mov eax, 15
.Lcf_lo:
    cmp eax, 15
    jle .Lcf_hi
    mov eax, -1
.Lcf_hi:
    mov DWORD PTR [r12 + UI_TEX_FILTER], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
    test eax, eax
    js .Lcf_done
    mov ecx, DWORD PTR [r12 + UI_CATEGORY]
    shl ecx, 8
    add ecx, eax
    mov DWORD PTR [r12 + UI_CUR_PRESET], ecx
.Lcf_done:
    mov rdi, r12
    call ui_scroll_fix
    mov DWORD PTR [r12 + UI_NEED_REDRAW], 1
    mov eax, 1
    pop r12
    ret

/* ui_click(rdi=ctx, esi=x, edx=y) -> eax=changed */
.globl ui_click
ui_click:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, rdi
    mov r13d, esi                   /* x */
    mov r14d, edx                   /* y */

    /* 1. Topbar RANDOM button */
    cmp r13d, SHUF_X
    jl .Lck_exp
    cmp r13d, SHUF_X + SHUF_W
    jge .Lck_exp
    cmp r14d, SHUF_Y
    jl .Lck_exp
    cmp r14d, SHUF_Y + SHUF_H
    jge .Lck_exp
    /* Deterministic pseudo-random cue inside feel/filter */
    mov eax, DWORD PTR [rip + ui_rng_s]
    imul eax, eax, 1664525
    add eax, 1013904223
    xor eax, DWORD PTR [r12 + UI_TICK]
    mov DWORD PTR [rip + ui_rng_s], eax
    mov rdi, r12
    call .Lu_filt_count
    mov ecx, eax
    mov eax, DWORD PTR [rip + ui_rng_s]
    shr eax, 8
    xor edx, edx
    div ecx
    mov rdi, r12
    mov esi, edx
    call .Lu_filt_local
    mov ecx, DWORD PTR [r12 + UI_CATEGORY]
    shl ecx, 8
    add ecx, eax
    mov DWORD PTR [r12 + UI_CUR_PRESET], ecx
    mov rdi, r12
    call ui_scroll_fix
    jmp .Lck_yes

.Lck_exp:
    /* 2. Topbar EXPORT WAV button */
    cmp r13d, EXP_X
    jl .Lck_cats
    cmp r13d, EXP_X + EXP_W
    jge .Lck_cats
    cmp r14d, EXP_Y
    jl .Lck_cats
    cmp r14d, EXP_Y + EXP_H
    jge .Lck_cats
    mov DWORD PTR [r12 + UI_EXPORT_REQ], 1
    jmp .Lck_yes

.Lck_cats:
    /* 3. Feel Sidebar rows */
    cmp r13d, CAT_X
    jl .Lck_play
    cmp r13d, CAT_X + CAT_W
    jge .Lck_play
    mov eax, r14d
    sub eax, CAT_Y
    jl .Lck_play
    xor edx, edx
    mov ecx, CAT_PITCH
    div ecx
    cmp eax, CATEGORY_COUNT
    jge .Lck_play
    cmp edx, CAT_H
    jge .Lck_play
    mov DWORD PTR [r12 + UI_CATEGORY], eax
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_TEX_FILTER]
    test ecx, ecx
    js .Lck_cfok
    add eax, ecx
.Lck_cfok:
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
    jmp .Lck_yes

.Lck_play:
    /* 4. Audition / Play pill */
    cmp r13d, PLAY_X
    jl .Lck_pn
    cmp r13d, PLAY_X + PLAY_W
    jge .Lck_pn
    cmp r14d, PLAY_Y
    jl .Lck_pn
    cmp r14d, PLAY_Y + PLAY_H
    jge .Lck_pn
    xor DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Lck_yes

.Lck_pn:
    /* 5. Prev / Next cue circles */
    mov eax, r13d
    sub eax, PREV_CX
    imul eax, eax
    mov ecx, r14d
    sub ecx, CTRL_CY
    imul ecx, ecx
    add eax, ecx
    cmp eax, CTRL_R * CTRL_R
    jg .Lck_next
    mov rdi, r12
    mov esi, -1
    call ui_step_cue
    jmp .Lck_ret
.Lck_next:
    mov eax, r13d
    sub eax, NEXT_CX
    imul eax, eax
    mov ecx, r14d
    sub ecx, CTRL_CY
    imul ecx, ecx
    add eax, ecx
    cmp eax, CTRL_R * CTRL_R
    jg .Lck_reset
    mov rdi, r12
    mov esi, 1
    call ui_step_cue
    jmp .Lck_ret

.Lck_reset:
    /* 6. RESET live macros pill */
    cmp r13d, RESET_X
    jl .Lck_flt
    cmp r13d, RESET_X + RESET_W
    jge .Lck_flt
    cmp r14d, RESET_Y
    jl .Lck_flt
    cmp r14d, RESET_Y + RESET_H
    jge .Lck_flt
    mov QWORD PTR [r12 + UI_MACROS], 0
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1
    jmp .Lck_yes

.Lck_flt:
    /* 7. Texture Filter Strip < / > */
    cmp r14d, FLT_Y
    jl .Lck_cues
    cmp r14d, FLT_Y + FLT_H
    jge .Lck_cues
    cmp r13d, FLT_X
    jl .Lck_cues
    cmp r13d, FLT_X + FLT_W
    jge .Lck_cues
    mov esi, 1
    cmp r13d, FLT_X + FLT_W / 2
    jge .Lck_flt_go
    mov esi, -1
.Lck_flt_go:
    mov rdi, r12
    call ui_cycle_tex_filter
    jmp .Lck_ret

.Lck_cues:
    /* 8. Cue Cards */
    cmp r13d, CUE_ROW_X
    jl .Lck_knobs
    cmp r13d, CUE_ROW_X + CUE_ROW_W
    jge .Lck_knobs
    mov eax, r14d
    sub eax, CUE_ROW_Y
    jl .Lck_knobs
    xor edx, edx
    mov ecx, CUE_ROW_PITCH
    div ecx
    cmp eax, 8
    jge .Lck_knobs
    cmp edx, CUE_ROW_H
    jge .Lck_knobs
    mov ebx, eax
    add ebx, DWORD PTR [r12 + UI_LIST_SCROLL]
    mov rdi, r12
    call .Lu_filt_count
    cmp ebx, eax
    jge .Lck_knobs
    mov rdi, r12
    mov esi, ebx
    call .Lu_filt_local
    mov ecx, DWORD PTR [r12 + UI_CATEGORY]
    shl ecx, 8
    add ecx, eax
    mov DWORD PTR [r12 + UI_CUR_PRESET], ecx
    jmp .Lck_yes

.Lck_knobs:
    /* 9. Timbre DNA Rotary Knobs (click-drag + double-click reset) */
    cmp r14d, KNOB_CY - 34
    jl .Lck_oct
    cmp r14d, KNOB_CY + 34
    jg .Lck_oct
    xor ebx, ebx
.Lck_kloop:
    cmp ebx, 8
    jge .Lck_oct
    mov eax, ebx
    imul eax, eax, KNOB_DX
    add eax, KNOB_X0
    mov ecx, r13d
    sub ecx, eax
    cmp ecx, -34
    jl .Lck_knext
    cmp ecx, 34
    jg .Lck_knext
    /* Double-click detection (within 350 ms on same knob) */
    call io_clock_us
    xor edx, edx
    mov rcx, 1000
    div rcx                         /* rax = ms */
    mov r15, rax
    cmp ebx, DWORD PTR [r12 + UI_LAST_KNOB]
    jne .Lck_kstart
    mov rdx, rax
    sub rdx, QWORD PTR [r12 + UI_LAST_CLICK_MS]
    cmp rdx, 350
    jg .Lck_kstart
    /* double-click -> reset this knob! */
    mov BYTE PTR [r12 + UI_MACROS + rbx], 0
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1
    mov DWORD PTR [r12 + UI_LAST_KNOB], -1
    mov DWORD PTR [r12 + UI_DRAG_KNOB], -1
    jmp .Lck_yes
.Lck_kstart:
    mov DWORD PTR [r12 + UI_LAST_KNOB], ebx
    mov QWORD PTR [r12 + UI_LAST_CLICK_MS], r15
    mov DWORD PTR [r12 + UI_DRAG_KNOB], ebx
    mov DWORD PTR [r12 + UI_DRAG_START_Y], r14d
    movsx eax, BYTE PTR [r12 + UI_MACROS + rbx]
    mov DWORD PTR [r12 + UI_DRAG_START_VAL], eax
    jmp .Lck_yes
.Lck_knext:
    inc ebx
    jmp .Lck_kloop

.Lck_oct:
    /* 10. Octave -/+ buttons */
    mov eax, r13d
    sub eax, OCT_M_CX
    imul eax, eax
    mov ecx, r14d
    sub ecx, OCT_CY
    imul ecx, ecx
    add eax, ecx
    cmp eax, OCT_R * OCT_R
    jg .Lck_octp
    mov rdi, r12
    mov esi, -1
    call ui_octave_shift
    jmp .Lck_ret
.Lck_octp:
    mov eax, r13d
    sub eax, OCT_P_CX
    imul eax, eax
    mov ecx, r14d
    sub ecx, OCT_CY
    imul ecx, ecx
    add eax, ecx
    cmp eax, OCT_R * OCT_R
    jg .Lck_voice
    mov rdi, r12
    mov esi, 1
    call ui_octave_shift
    jmp .Lck_ret

.Lck_voice:
    /* 11. Voicing selector pills (1 / 5TH / TRI / OPEN) */
    cmp r14d, VOICE_Y
    jl .Lck_keys
    cmp r14d, VOICE_Y + VOICE_H
    jge .Lck_keys
    mov eax, r13d
    sub eax, VOICE_X0
    jl .Lck_keys
    xor edx, edx
    mov ecx, VOICE_PITCH
    div ecx
    cmp eax, 4
    jge .Lck_keys
    cmp edx, VOICE_W
    jge .Lck_keys
    mov DWORD PTR [r12 + UI_VOICING], eax
    jmp .Lck_yes

.Lck_keys:
    /* 12. Piano keys: black keys checked first */
    cmp r14d, KEY_Y0
    jl .Lck_no
    cmp r14d, KEY_Y0 + KEY_H
    jge .Lck_no
    cmp r14d, KEY_Y0 + BLACK_H
    jge .Lck_white
    xor r15d, r15d
.Lck_boct:
    cmp r15d, 2
    jge .Lck_white
    xor ebx, ebx
.Lck_bl:
    cmp ebx, 5
    jge .Lck_boctn
    lea rcx, [rip + .Ls_black_pos]
    movzx eax, BYTE PTR [rcx + rbx]
    mov ecx, r15d
    imul ecx, ecx, 7
    add eax, ecx
    imul eax, eax, KEY_W
    add eax, KEY_X0 + KEY_W - BLACK_W / 2 - 1
    cmp r13d, eax
    jl .Lck_bln
    add eax, BLACK_W
    cmp r13d, eax
    jge .Lck_bln
    lea rcx, [rip + .Ls_black_semi]
    movzx esi, BYTE PTR [rcx + rbx]
    mov eax, DWORD PTR [r12 + UI_OCTAVE]
    inc eax
    add eax, r15d
    imul eax, eax, 12
    add eax, esi
    mov DWORD PTR [r12 + UI_NOTE], eax
    mov DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Lck_yes
.Lck_bln:
    inc ebx
    jmp .Lck_bl
.Lck_boctn:
    inc r15d
    jmp .Lck_boct

.Lck_white:
    mov eax, r13d
    sub eax, KEY_X0
    jl .Lck_no
    xor edx, edx
    mov ecx, KEY_W
    div ecx
    cmp eax, 14
    jge .Lck_no
    xor edx, edx
    mov ecx, 7
    div ecx                         /* eax=oct, edx=deg */
    lea rcx, [rip + .Ls_white_semi]
    movzx esi, BYTE PTR [rcx + rdx]
    mov ecx, DWORD PTR [r12 + UI_OCTAVE]
    inc ecx
    add ecx, eax
    imul ecx, ecx, 12
    add ecx, esi
    mov DWORD PTR [r12 + UI_NOTE], ecx
    mov DWORD PTR [r12 + UI_PLAYING], 1

.Lck_yes:
    mov DWORD PTR [r12 + UI_NEED_REDRAW], 1
    mov eax, 1
    jmp .Lck_ret
.Lck_no:
    xor eax, eax
.Lck_ret:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ui_drag(rdi=ctx, esi=x, edx=y) -> eax=changed */
.globl ui_drag
ui_drag:
    mov eax, DWORD PTR [rdi + UI_DRAG_KNOB]
    cmp eax, 0
    jl .Lud_no
    cmp eax, 7
    jg .Lud_no
    /* delta = (start_y - y) / 1.5 ~ *2 / 3 */
    mov ecx, DWORD PTR [rdi + UI_DRAG_START_Y]
    sub ecx, edx
    imul ecx, ecx, 2
    mov r8d, eax
    mov eax, ecx
    cdq
    mov ecx, 3
    idiv ecx
    add eax, DWORD PTR [rdi + UI_DRAG_START_VAL]
    cmp eax, -100
    jge .Lud_lo
    mov eax, -100
.Lud_lo:
    cmp eax, 100
    jle .Lud_hi
    mov eax, 100
.Lud_hi:
    movsx ecx, BYTE PTR [rdi + UI_MACROS + r8]
    cmp eax, ecx
    je .Lud_no
    mov BYTE PTR [rdi + UI_MACROS + r8], al
    mov DWORD PTR [rdi + UI_MACROS_DIRTY], 1
    mov DWORD PTR [rdi + UI_NEED_REDRAW], 1
    mov eax, 1
    ret
.Lud_no:
    xor eax, eax
    ret

/* ui_release(rdi=ctx) -> eax=changed */
.globl ui_release
ui_release:
    mov DWORD PTR [rdi + UI_DRAG_KNOB], -1
    xor eax, eax
    ret

/* ui_key(rdi=ctx, esi=keysym) -> eax=changed */
.globl ui_key
ui_key:
    push rbx
    push r12
    mov r12, rdi
    mov ebx, esi

    cmp ebx, XK_LEFT
    jne .Luk_r
    mov rdi, r12
    mov esi, -1
    call ui_step_cue
    jmp .Luk_ret
.Luk_r:
    cmp ebx, XK_RIGHT
    jne .Luk_u
    mov rdi, r12
    mov esi, 1
    call ui_step_cue
    jmp .Luk_ret
.Luk_u:
    cmp ebx, XK_UP
    jne .Luk_d
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    dec eax
    and eax, 15
    mov DWORD PTR [r12 + UI_CATEGORY], eax
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_TEX_FILTER]
    test ecx, ecx
    js .Luk_uok
    add eax, ecx
.Luk_uok:
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
    jmp .Luk_yes
.Luk_d:
    cmp ebx, XK_DOWN
    jne .Luk_sp
    mov eax, DWORD PTR [r12 + UI_CATEGORY]
    inc eax
    and eax, 15
    mov DWORD PTR [r12 + UI_CATEGORY], eax
    shl eax, 8
    mov ecx, DWORD PTR [r12 + UI_TEX_FILTER]
    test ecx, ecx
    js .Luk_dok
    add eax, ecx
.Luk_dok:
    mov DWORD PTR [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
    jmp .Luk_yes
.Luk_sp:
    cmp ebx, XK_SPACE
    je .Luk_tog
    cmp ebx, XK_RETURN
    jne .Luk_z
.Luk_tog:
    xor DWORD PTR [r12 + UI_PLAYING], 1
    jmp .Luk_yes
.Luk_z:
    cmp ebx, 'z'
    je .Luk_od
    cmp ebx, 'Z'
    jne .Luk_x
.Luk_od:
    mov rdi, r12
    mov esi, -1
    call ui_octave_shift
    jmp .Luk_ret
.Luk_x:
    cmp ebx, 'x'
    je .Luk_ou
    cmp ebx, 'X'
    jne .Luk_rst
.Luk_ou:
    mov rdi, r12
    mov esi, 1
    call ui_octave_shift
    jmp .Luk_ret
.Luk_rst:
    cmp ebx, 'r'
    je .Luk_do_rst
    cmp ebx, 'R'
    jne .Luk_v
.Luk_do_rst:
    mov QWORD PTR [r12 + UI_MACROS], 0
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1
    jmp .Luk_yes
.Luk_v:
    cmp ebx, 'v'
    je .Luk_do_v
    cmp ebx, 'V'
    jne .Luk_br
.Luk_do_v:
    mov eax, DWORD PTR [r12 + UI_VOICING]
    inc eax
    and eax, 3
    mov DWORD PTR [r12 + UI_VOICING], eax
    jmp .Luk_yes
.Luk_br:
    cmp ebx, '['
    jne .Luk_br2
    mov rdi, r12
    mov esi, -1
    call ui_cycle_tex_filter
    jmp .Luk_ret
.Luk_br2:
    cmp ebx, ']'
    jne .Luk_p
    mov rdi, r12
    mov esi, 1
    call ui_cycle_tex_filter
    jmp .Luk_ret
.Luk_p:
    cmp ebx, 'p'
    je .Luk_do_p
    cmp ebx, 'P'
    jne .Luk_note
.Luk_do_p:
    mov DWORD PTR [r12 + UI_EXPORT_REQ], 1
    jmp .Luk_yes
.Luk_note:
    cmp ebx, 128
    jae .Luk_no
    lea rax, [rip + ui_keymap]
    movzx eax, BYTE PTR [rax + rbx]
    cmp eax, 255
    je .Luk_no
    mov ecx, DWORD PTR [r12 + UI_OCTAVE]
    inc ecx
    imul ecx, ecx, 12
    add eax, ecx
    mov DWORD PTR [r12 + UI_NOTE], eax
    mov DWORD PTR [r12 + UI_PLAYING], 1
.Luk_yes:
    mov DWORD PTR [r12 + UI_NEED_REDRAW], 1
    mov eax, 1
    jmp .Luk_ret
.Luk_no:
    xor eax, eax
.Luk_ret:
    pop r12
    pop rbx
    ret

.section .note.GNU-stack,"",@progbits
