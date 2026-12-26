/*
 * CELLULOID 86 — Studio Console UI (Chunk 1).
 * Antialiased stroke typography, 1280x800 lazy canvas, cue search + sound filter,
 * and one hit table shared by click, hover and wheel.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ C_INK2,        0x0C1017
.equ C_SIDEBAR,     0x0A0D13
.equ C_PANEL,       0x10151D
.equ C_PANEL_HI,    0x1C2430
.equ C_WELL,        0x07090D
.equ C_WELLB,       0x202834
.equ C_BORDER,      0x28303C
.equ C_BORDER_HI,   0x3E4A5A
.equ C_IVORY,       0xF7F2E8
.equ C_IVORY_DIM,   0xDDD5C8
.equ C_SECONDARY,   0xBCB6AB
.equ C_MUTED,       0xA0A7B0      /* >= 4.5:1 on every panel colour */
.equ C_FAINT,       0x858E9A      /* >= 4.5:1 on every panel colour */
.equ C_GOLD,        0xEBB966
.equ C_DARKTXT,     0x15110B
.equ C_FELT_RED,    0x5A1E22
.equ C_OK,          0x6AD986
.equ C_HOT,         0xF0806C

.equ SIDEBAR_W,     236
.equ CAT_X,         12
.equ CAT_Y,         122
.equ CAT_PITCH,     34
.equ CAT_W,         212
.equ CAT_H,         31
.equ HELP_X,        12
.equ HELP_Y,        756
.equ SLOT_Y,        696
.equ SLOT_W,        50
.equ SLOT_H,        25
.equ SLOT_PX,       54
.equ SLOT_PY,       28
.equ HELP_W,        212
.equ HELP_H,        32
.equ TOPBAR_H,      48
.equ EXP_X,         894
.equ EXP_Y,         10
.equ EXP_W,         70
.equ EXP_H,         28
.equ IDEA_X,        800
.equ IDEA_W,        86
.equ REC_X,         722
.equ REC_W,         70
.equ SONG_X,        622
.equ SONG_W,        92
.equ STAT_X,        974
.ifdef PLUG                            /* clap_ui.s: the host has its own recorder, export and shortcuts */
.equ HINT_R,        STAT_X-14
.set MOUSE_DOWN,    plug_press
.set MOUSE_UP,      plug_release
.else
.equ HINT_R,        SONG_X-8
.set MOUSE_DOWN,    perf_press
.set MOUSE_UP,      perf_release
.endif
.equ STAT_Y,        10
.equ STAT_W,        284
.equ STAT_H,        28
.equ HERO_X,        260
.equ PLAY_X,        762
.equ PLAY_Y,        58
.equ PLAY_W,        154
.equ PLAY_H,        40
.equ PREV_X,        762
.equ NEXT_X,        798
.equ RAND_X,        834
.equ RAND_W,        82
.equ CTRL_Y,        106
.equ CTRL_W,        30
.equ CTRL_H,        30
.equ CUE_X,         936
.equ CUE_Y,         60
.equ CUE_W,         322
.equ CUE_H,         590
.equ FIND_X,        946
.equ FIND_Y,        70
.equ FIND_W,        194
.equ VFAV_X,        1146
.equ VFAV_W,        34
.equ VSIM_X,        1184
.equ VSIM_W,        64
.equ STAR_X,        1202
.equ STAR_S,        28
.equ FIND_H,        30
.equ FILT_Y,        106
.equ FILT_H,        24
.equ FILT_L,        946
.equ FILT_R,        1130
.equ FILT_B,        24
.equ CUE_ROW_X,     946
.equ CUE_ROW_Y,     138
.equ CUE_ROW_W,     288
.equ CUE_ROW_H,     57
.equ CUE_ROW_PITCH, 63
.equ BAR_X,         1240
.equ BAR_W,         8
.equ BAR_H,         498
.equ BAR_THUMB,     32
.equ VIS_X,         260
.equ VIS_Y,         204
.equ VIS_W,         656
.equ VIS_H,         240
.equ SCOPE_X,       274
.equ SCOPE_Y,       238
.equ SCOPE_W,       580
.equ SCOPE_H,       140
.equ LOOP_Y,        210               /* looper, beside the scope's title */
.equ LOOP_H,        22
.equ LOOP_X,        538
.equ LOOP_W,        112
.equ LSTOP_X,       656
.equ LUNDO_X,       724
.equ LSAVE_X,       792
.equ MET_X,         514               /* metronome, below the scope */
.equ MET_Y,         389
.equ MET_W,         100
.equ MET_H,         26
.equ TEMPO_X,       622
.equ TEMPO_W,       76
.equ TAP_X,         758
.equ TAP_W,         48
.equ BEATS_X,       814
.equ BEATS_W,       86
.equ ARP_X,         274               /* arpeggiator, left of the metronome */
.equ ARP_W,         122
.equ ADIV_X,        400
.equ ADIV_W,        58
.equ AOCT_X,        462               /* arpeggiator range in octaves */
.equ AOCT_W,        46
.equ LMUTE_X,       SCOPE_X+8         /* a mute button per loop layer, along the top of the scope */
.equ LMUTE_W,       22
.equ LMUTE_DX,      26
.equ LBTN_W,        62
.equ LTXT_X,        388
.equ LTXT_W,        138
.equ METER_X,       866
.equ METER_Y,       238
.equ METER_W,       34
.equ METER_H,       140
.equ RACK_X,        260
.equ RACK_Y,        456
.equ RACK_W,        656
.equ RACK_H,        194
.equ RESET_X,       816
.equ RESET_Y,       464
.equ RESET_W,       90
.equ RESET_H,       26
.equ SEC_X,         428               /* second sound: arrows around its name */
.equ SEC_W,         120
.equ SPL_X,         610               /* split point: arrows around it */
.equ SPL_W,         82
.equ SEC_B,         24
.equ SEC_H,         26
.equ LEV_X,         750               /* its level */
.equ LEV_W,         54
.equ KEY_DRAG,      12                /* a piano key is held by the mouse: sliding plays the next */
.equ LEV_DRAG,      11                /* UI_DRAG_KNOB while held: plugin parameter - 4, like the faders */
.equ KNOB_X0,       301
.equ KNOB_DX,       82
.equ KNOB_CELL_Y,   496
.equ KNOB_CELL_W,   74
.equ KNOB_CELL_H,   148
.equ FADER_Y,       504
.equ FADER_H,       94            /* 90 px of travel inside a 2 px margin */
.equ KBD_X,         260
.equ KBD_Y,         664
.equ KBD_W,         998
.equ KBD_H,         124
.equ OCT_M_X,       279
.equ OCT_P_X,       343
.equ OCT_TX,        326
.equ DRUM_X,        386
.equ DRUM_W,        88
.equ OCT_Y,         694
.equ OCT_S,         30
.equ VOICE_X0,      278
.equ VOICE_Y,       736
.equ VOICE_W,       46
.equ VOICE_H,       30
.equ VOICE_PITCH,   50
.equ KEY_X0,        504
.equ KEY_Y0,        678
.equ KEY_W,         53
.equ KEY_H,         100
.equ BLACK_W,       38
.equ BLACK_H,       60
.equ HB_X,          330
.equ HB_Y,          80
.equ HB_W,          620
.equ HB_H,          640
.equ KS_X,          170               /* shortcut sheet */
.equ KS_Y,          76
.equ KS_W,          940
.equ KS_H,          700
.equ KS_COL,        460
.equ KS_LEFT,       23                /* rows in the left column */
.equ SG_X,          HB_X+32
.equ SG_W,          HB_W-64
.equ SG_Y,          166
.equ SG_ROWS,       11
.equ SG_PITCH,      30
.equ SG_MY,         530
.equ SG_MW,         180
.equ SG_MP,         188
.equ SG_BY,         662
.equ SG_BH,         36
.equ SG_GOW,        150
.equ SG_CLW,        100
.equ NR_getcwd,     79
.equ NR_access,     21
.equ NR_getdents64, 217
.equ NR_newfstatat, 262
.equ O_DIRECTORY,   0x10000
.equ F_BUF,         131072             /* ponytail: directory entries beyond 128 KB or 512 rows are not listed */
.equ F_MAX,         512
.equ P_MAX,         1024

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

/* Packed box attribute: (chamfer+shade<<10) | (border<<5) | fill */
.equ BX_CH,    1024
.equ B_PANEL,  BX_CH|(P_BDR<<5)|P_PAN
.equ B_BTN,    BX_CH|(P_BDRHI<<5)|P_PANHI
.equ B_WELL,   BX_CH|(P_WELLB<<5)|P_WELL
.equ B_SEL,    BX_CH|(P_ACC<<5)|P_PANHI
/* Packed text attribute: (pal_color<<8) | (align<<4) | style */
.equ T_CTR,    16
.equ T_SIZE,   32                      /* draw nothing, return the width (x = 0) */
.equ T_CLIP,   48

.equ US_CURPR,  -40
.equ US_FB,     0
.equ US_ACC,    8
.equ US_VCNT,   12
.equ US_EFFM,   16
.equ US_VNOTES, 24
.equ US_COL,    40
.equ US_RAD,    44
.equ US_SCL,    48
.equ US_OX,     52
.equ US_OY,     56
.equ US_SHR,    60

.equ QUERY_MAX, 20
.equ SIM_MAX,   64

.section .rodata.str,"a",@progbits
.set SN, 0
.macro str id, text
    .equ \id, SN
    .asciz "\text"
    .set SN, SN+1
.endm
.Lui_strs:
    str S_BRAND "Celluloid" ; str S_86 "86" ; str S_SUB "Score synth" ; str S_FEELS "Feels"
    str S_EXPORT "Export" ; str S_LR "Level" ; str S_FDB "-%u dB" ; str S_CLIP "Clip" ; str S_SILENT "Silent" ; str S_ADSR "Envelope" ; str S_FLT "Filter"
    str S_MACROS "Shape the sound" ; str S_LT "<" ; str S_GT ">" ; str S_RANDOM "Random" ; str S_RESET "Reset all"
    str S_OCT "Octave" ; str S_MINUS "-" ; str S_PLUS "+"
    str S_HELP "Shortcuts" ; str S_F1 "F1"
    str S_LIVE "Live audio" ; str S_IDLE "Ready" ; str S_NOAUD "No sound: install alsa-utils" ; str S_AUDEND "Sound stopped. Press Play"
    str S_EXPBAD "Export failed" ; str S_SAVED "Saved celluloid86-%4.wav"
    str S_PLAY "Play" ; str S_STOP "Stop" ; str S_SCOPE "Scope" ; str S_PREVIEW "Preview"
    str S_FHERO "%s / Cue %u / %s" ; str S_FTEL "%s / %s   Reverb %u  Delay %u  Air %u"
    str S_FCUE "%3 %s" ; str S_FKEY "C%u" ; str S_FCNT "%u/%u"
    str S_FIND "Search all cues" ; str S_ALLTEX "All sounds"
    str S_STAR "`" ; str S_SIM "Similar" ; str S_NOFAV1 "No favourites yet" ; str S_NOFAV2 "Click a star to keep a cue here"
    str S_NONE1 "No cues match" ; str S_NONE2 "Esc goes back"
    str SP_KNOBS "Warmth" ; str S_K1 "Air" ; str S_K2 "Grit" ; str S_K3 "Width"
    str S_K4 "Motion" ; str S_K5 "Tension" ; str S_K6 "Space" ; str S_K7 "Bloom"
    str SP_TEX "Felt piano" ; str S_T1 "Strings" ; str S_T2 "Glass" ; str S_T3 "FM bell"
    str S_T4 "Sub" ; str S_T5 "Brass" ; str S_T6 "Choir" ; str S_T7 "Harp"
    str S_T8 "Flute" ; str S_T9 "Organ" ; str S_TA "Supersaw" ; str S_TB "Noise"
    str S_TC "Arp" ; str S_TD "Bass" ; str S_TE "Drone" ; str S_TF "Hit"
    str SP_ENG "Analog" ; str S_E1 "Ensemble" ; str S_E2 "FM bell" ; str S_E3 "Formant"
    str S_E4 "Pluck" ; str S_E5 "Sub bass" ; str S_E6 "Drawbar" ; str S_E7 "Hybrid"
    str SP_FLT "LP24" ; str S_F1T "LP12" ; str S_F2 "BP" ; str S_F3 "HP" ; str S_F4 "Notch"
    str SP_VOICE "Note" ; str S_V1 "5th" ; str S_V2 "Triad" ; str S_V3 "Open"
    str SP_HELP "Play" ; str S_y0 ""
    str S_x1 "Space" ; str S_y1 "Play or stop this cue"
    str S_x2 "A to K" ; str S_y2 "Play notes (letters are on the keys)"
    str S_x3 "Z or X" ; str S_y3 "Octave down or up"
    str S_x4 "V" ; str S_y4 "One note, fifth, triad or open chord"
    str S_x5 "Shift" ; str S_y5 "Hold to sustain notes"
    str S_xd "Tab" ; str S_yd "Switch the keys to drums and back"
    str S_xl1 "Comma" ; str S_yl1 "Loop a phrase, then add layers to it"
    str S_xl2 "Period" ; str S_yl2 "Stop the loop, or start it again"
    str S_xl3 "Backspace" ; str S_yl3 "Remove the last layer"
    str S_xl6 "Shift + Bksp" ; str S_yl6 "Bring that layer back"
    str S_xl4 "Semicolon" ; str S_yl4 "Save the loop, one WAV per layer"
    str S_xl5 "Shift + 1 to 8" ; str S_yl5 "Mute or unmute that loop layer"
    str S_x6 "Find sounds" ; str S_y6 ""
    str S_x7 "Left or Right" ; str S_y7 "Previous or next cue"
    str S_x8 "Up or Down" ; str S_y8 "Previous or next feel"
    str S_x9 "PgUp or PgDn" ; str S_y9 "Jump 8 cues"
    str S_x10 "Home or End" ; str S_y10 "First or last cue"
    str S_x11 "N" ; str S_y11 "Random cue"
    str S_x12 "/" ; str S_y12 "Search names, scenes and sounds"
    str S_x13 "[ or ]" ; str S_y13 "Show one kind of sound only"
    str S_x14 "B" ; str S_y14 "Favourite this cue (or click its star)"
    str S_x15 "M" ; str S_y15 "Show the 64 most similar sounds"
    str S_x16 "Shape the sound" ; str S_y16 ""
    str S_x17 "1 to 8" ; str S_y17 "Select a slider"
    str S_x18 "- or =" ; str S_y18 "Lower or raise it (0 resets it)"
    str S_x19 "Mouse wheel" ; str S_y19 "Move the slider under the pointer"
    str S_x20 "Double-click" ; str S_y20 "Reset one slider"
    str S_x21 "R" ; str S_y21 "Reset all sliders"
    str S_xs "L" ; str S_ys "Add or change a second sound"
    str S_x22 "Save it" ; str S_y22 ""
    str S_x23 "F2 to F9" ; str S_y23 "Recall one of my sounds (or click it)"
    str S_x24 "Shift + F2 to F9" ; str S_y24 "Save there (or right-click it)"
    str S_x25 "C" ; str S_y25 "Record what you play to a WAV"
    str S_xi "I" ; str S_yi "Save what you just played as MIDI"
    str S_x26 "P" ; str S_y26 "Save 6 seconds of this cue as a WAV"
    str S_x27 "O" ; str S_y27 "Turn a MIDI song into a WAV"
    str S_xm0 "Keep time" ; str S_ym0 ""
    str S_xm1 "Apostrophe" ; str S_ym1 "Switch the metronome on or off"
    str S_xm2 "Backslash" ; str S_ym2 "Tap the tempo you want"
    str S_xa1 "Backquote" ; str S_ya1 "Arpeggiator: off, up, down, both"
    str S_xa2 "Shift with it" ; str S_ya2 "Arpeggio notes per beat"
    str S_xa3 "Ctrl with it" ; str S_ya3 "Arpeggio over 1, 2 or 3 octaves"
    str S_x28 "Leave" ; str S_y28 ""
    str S_x29 "Esc" ; str S_y29 "Leave a search or list, then quit"
.equ N_HELP, 45
    /* Hover hints. Sliders and chords have one each, in their own order */
    str SP_KHINT "Warmth: darker and fuller, with more low end" ; str S_j1 "Air: brighter, with more breath" ; str S_j2 "Grit: more drive and bite"
    str S_j3 "Width: wider and more detuned" ; str S_j4 "Motion: deeper, faster movement" ; str S_j5 "Tension: a sharper, more ringing tone"
    str S_j6 "Space: more reverb" ; str S_j7 "Bloom: swells in and fades out slower"
    str SP_VHINT "Each key plays one note" ; str S_j8 "Each key plays a note and its fifth" ; str S_j9 "Each key plays a three-note chord" ; str S_ja "Each key plays a wide chord"
    str S_JRESET "Set every slider back to this cue's own sound"
.ifdef PLUG
    str S_JDRUMS "Notes play a drum kit: C kick, D snare, F# hat"
.else
    str S_START "Pick one feel and one cue, then play A to K" ; str S_JDRUMS "Keys play a drum kit: C kick, D snare, F# hat"
.endif
    str S_DRUMS "Drums"
    str S_SEC "+ Second sound" ; str S_ALLKEYS "All keys" ; str S_BELOW "Below %s%u"
    str S_JSEC "Play a second sound together with this cue" ; str S_JSPL "Second sound: all keys, or the low ones" ; str S_JLEV "How loud the second sound is"
    str S_NOTE0 "C" ; str S_n1 "C#" ; str S_n2 "D" ; str S_n3 "D#" ; str S_n4 "E" ; str S_n5 "F" ; str S_n6 "F#" ; str S_n7 "G" ; str S_n8 "G#" ; str S_n9 "A" ; str S_na "A#" ; str S_nb "B"
    str S_JFAVS "Show your favourites" ; str S_JHELP "Show all keyboard shortcuts"
    str S_REC "Rec" ; str S_RECT "%u:%2" ; str S_SLOT "Sound saved" ; str S_TAKE "Saved celluloid86-take-%3.wav" ; str S_TAKEBAD "Cannot write here"
    str S_LP0 "+ Loop" ; str S_LP1 "Cancel" ; str S_LP2 "Close loop" ; str S_LP3 "+ Layer" ; str S_LP4 "End layer" ; str S_LP5 "Play loop"
    str S_LPUNDO "Undo" ; str S_LPSAVE "Save" ; str S_LPOPEN "Open" ; str S_LPOK "Saved celluloid86-loop-%3" ; str S_LPNONE "No loop found here" ; str S_LPWAIT "Play your first note" ; str S_LPTIME "Recording %u:%2" ; str S_LPLAY "Layer %u of 8" ; str S_LPNEW "Recording a layer"
    str S_JLPS "Stop the loop, or start it again" ; str S_JLPU "Remove the last layer. Shift+Bksp brings it back"
    str S_ARP0 "Arp off" ; str S_ARP1 "Arp up" ; str S_ARP2 "Arp down" ; str S_ARP3 "Arp up and down" ; str S_ADIV "%u/beat" ; str S_AOCT "%u oct"
    str S_JARP "Arpeggiator: held keys play one after another" ; str S_JADIV "Arpeggiator: notes per beat, 1 to 4" ; str S_JAOCT "Arpeggiator: range, 1 to 3 octaves"
    str S_UNUM "%u" ; str S_JMUTE "Loop layer: mute or unmute"
    str S_LPDUE "Closing on the bar" ; str S_MET "Metronome" ; str S_BPM "%u BPM" ; str S_TAP "Tap" ; str S_BEATS "%u beats"
    str S_JMET "Click a steady beat. It is heard, not recorded" ; str S_JBPM "Tempo: arrows change it by 1, the wheel by 5" ; str S_JTAP "Tap the tempo you want" ; str S_JBTS "Beats in each bar, 2 to 7"
    str S_JLPO "Open the last loop saved in this folder"
    str S_IDEAB "Save idea" ; str S_IDEA "Saved celluloid86-idea-%3.mid" ; str S_NOIDEA "Play something first"
    str S_SLOTS "My sounds" ; str S_FSLOT "F%u" ; str S_HFULL "F%u: %s / right-click replaces"
    str S_HEMPTY "F%u is empty / click to save this sound" ; str S_MIDI "MIDI on" ; str S_NOMIDI "No MIDI" ; str S_SUS "Sustain" ; str S_SOFT "Soft" ; str S_SUSSOFT "Sus+Soft"
    str S_SONG "MIDI song" ; str S_STITLE "Turn a MIDI song into a WAV" ; str S_SSOUND "Sounds" ; str S_SM0 "This cue" ; str S_SM1 "One per instrument" ; str S_SM2 "My sounds"
    str S_SD0 "Every instrument plays %s" ; str S_SD1 "Each channel gets a fitting sound from this cue's feel and scene"
    str S_SD2 "F2 plays the first channel, F3 the next. Empty slots are chosen for you"
    str S_SGO "Make WAV" ; str S_SCAN "Cancel" ; str S_SCLOSE "Close" ; str S_SPCT "Making WAV %u%%" ; str S_SOK "Saved %s" ; str S_SBAD "Cannot read or save this song" ; str S_SCXL "Cancelled"
    str S_SNONE "No MIDI files here. Open a folder that has some" ; str S_SHINT "The WAV is saved beside the song"
.Lellip: .asciz "..."
.Lkeycap_w: .byte 38,39,40,41,42,43,44,45        /* X keycodes */
.Lkeycap_b: .byte 25,26,28,29,30
.Lus: .ascii "1234567890-=\0\0qwertyuiop[]\0\0asdfghjkl;'\0\0\0zxcvbnm,./\0\0\0 "   /* keycodes 10..65 */
.equ N_US, . - .Lus
.Lfold: .ascii "AAAAAAACEEEEIIIIDNOOOOOxOUUUUYTsaaaaaaaceeeeiiiidnooooo-ouuuuyty"    /* U+00C0..U+00FF without accents */

.macro rgb3 v
    .byte (\v) & 0xFF, ((\v) >> 8) & 0xFF, ((\v) >> 16) & 0xFF
.endm

.section .rodata
.balign 16
.Lf_ramp: .float 0, 1, 2, 3
.Lf_one:  .float 1, 1, 1, 1
.Lf_fall: .float -6.1035e-5           /* 1/16384 per frame, about 25 dB a second */
.Lf_fs:   .float 32767
.Lf_db:   .float -6.0206               /* dB below full scale per halving */
.Lf_oct:  .float 16.5                  /* meter pixels per halving */
.Lf_128:  .float 128, 128, 128, 128
.Li_max:  .long UI_WIDTH-1, UI_HEIGHT-1, 0, 0
.Lf_16th: .float 0.0625
.Lf_half: .float 0.5
.Lf_eps:  .float 0.0001
.Lf_shr:  .float 0.21875
.Lf_srad: .float 0.8
/* Hermite weights (end, tangent0, tangent1) at t = 1/4, 1/2, 3/4, 1 */
.Lherm:   .float 0.15625, 0.140625, -0.046875, 0.5, 0.125, -0.125, 0.84375, 0.046875, -0.140625, 1, 0, 0
.Lpal:
    rgb3 0          ; rgb3 C_SIDEBAR  ; rgb3 C_INK2     ; rgb3 C_PANEL
    rgb3 C_PANEL_HI ; rgb3 C_WELL     ; rgb3 C_BORDER   ; rgb3 C_BORDER_HI
    rgb3 C_IVORY    ; rgb3 C_IVORY_DIM; rgb3 C_MUTED    ; rgb3 C_FAINT
    rgb3 C_GOLD     ; rgb3 C_WELLB    ; rgb3 0x2A2114   ; rgb3 C_FELT_RED
    rgb3 C_SECONDARY; rgb3 C_DARKTXT  ; rgb3 C_OK       ; rgb3 C_HOT
.globl ui_accents
ui_accents:
    rgb3 0xEBB966 ; rgb3 0xE06C6C ; rgb3 0x7FA2C8 ; rgb3 0xE6A1A3
    rgb3 0xD8A366 ; rgb3 0xD5D985 ; rgb3 0xDF8E54 ; rgb3 0xA9BA6E
    rgb3 0xD87F90 ; rgb3 0x6FB1B5 ; rgb3 0x90A3B8 ; rgb3 0xEC6246
    rgb3 0xC49EE0 ; rgb3 0xF0BA72 ; rgb3 0xD9B462 ; rgb3 0xF2D49B
    .byte 0

.balign 2
/* Static scene boxes: x, y, w, h, attr */
.Lboxes:
    .word 0, 0, SIDEBAR_W, UI_HEIGHT, P_SIDE
    .word SIDEBAR_W-1, 0, 1, UI_HEIGHT, P_BDR
    .word SIDEBAR_W, 0, UI_WIDTH-SIDEBAR_W, TOPBAR_H-1, P_INK2
    .word SIDEBAR_W, TOPBAR_H-1, UI_WIDTH-SIDEBAR_W, 1, P_BDR
.ifndef PLUG
    .word HELP_X, HELP_Y, HELP_W, HELP_H, B_BTN
    .word SONG_X, EXP_Y, SONG_W, EXP_H, B_BTN
    .word REC_X, EXP_Y, REC_W, EXP_H, B_BTN
    .word IDEA_X, EXP_Y, IDEA_W, EXP_H, B_BTN
    .word EXP_X, EXP_Y, EXP_W, EXP_H, B_BTN
.endif
    .word STAT_X, STAT_Y, STAT_W, STAT_H, B_PANEL
    .word HERO_X+2, 144, 2, 42, P_ACC
    .word PLAY_X, PLAY_Y, PLAY_W, PLAY_H, BX_CH|(P_BDRHI<<5)|P_ACC
    .word PREV_X, CTRL_Y, CTRL_W, CTRL_H, B_BTN
    .word NEXT_X, CTRL_Y, CTRL_W, CTRL_H, B_BTN
    .word RAND_X, CTRL_Y, RAND_W, CTRL_H, B_BTN
    .word VIS_X, VIS_Y, VIS_W, VIS_H, B_PANEL
    .word SCOPE_X, SCOPE_Y, SCOPE_W, SCOPE_H, B_WELL
    .word SCOPE_X+2, SCOPE_Y+35, SCOPE_W-4, 1, P_INK2
    .word SCOPE_X+2, SCOPE_Y+70, SCOPE_W-4, 1, P_WELLB
    .word SCOPE_X+2, SCOPE_Y+105, SCOPE_W-4, 1, P_INK2
    .word METER_X, METER_Y, METER_W, METER_H, B_WELL
    .word METER_X+2, METER_Y+36, METER_W-4, 1, P_WELLB        /* -12, -24 and -36 dB */
    .word METER_X+2, METER_Y+69, METER_W-4, 1, P_WELLB
    .word METER_X+2, METER_Y+102, METER_W-4, 1, P_WELLB
.ifdef PLUG
    .word 274, 388, 108, 46, B_WELL
    .word 392, 388, 108, 46, B_WELL
.endif
    .word RACK_X, RACK_Y, RACK_W, RACK_H, B_PANEL
    .word RESET_X, RESET_Y, RESET_W, RESET_H, B_BTN
    .word SEC_X, RESET_Y, SEC_B, SEC_H, B_BTN
    .word SEC_X+SEC_B+2, RESET_Y, SEC_W, SEC_H, B_WELL
    .word SEC_X+SEC_B+SEC_W+4, RESET_Y, SEC_B, SEC_H, B_BTN
    .word CUE_X, CUE_Y, CUE_W, CUE_H, B_PANEL
    .word FILT_L, FILT_Y, FILT_B, FILT_H, B_BTN
    .word FILT_R, FILT_Y, FILT_B, FILT_H, B_BTN
    .word FILT_L+FILT_B+2, FILT_Y, FILT_R-FILT_L-FILT_B-4, FILT_H, B_WELL
    .word KBD_X, KBD_Y, KBD_W, KBD_H, B_PANEL
    .word OCT_M_X, OCT_Y, OCT_S, OCT_S, B_BTN
    .word OCT_P_X, OCT_Y, OCT_S, OCT_S, B_BTN
    .word KEY_X0, KEY_Y0-3, 14*KEY_W-2, 3, P_FELT
.equ N_BOX, (. - .Lboxes) / 10

/* Static labels: string, x, baseline, attr */
.Llabels:
    .word S_SUB, 19, 74, (P_MUTED<<8)|F_LBL
    .word S_FEELS, 19, 110, (P_MUTED<<8)|F_LBL
    .word S_SLOTS, 19, SLOT_Y-9, (P_MUTED<<8)|F_LBL
.ifndef PLUG
    .word S_HELP, HELP_X+14, HELP_Y+21, (P_IDIM<<8)|F_UI
    .word S_F1, HELP_X+HELP_W-26, HELP_Y+21, (P_MUTED<<8)|F_LBL
    .word S_SONG, SONG_X+SONG_W/2, 29, (P_IDIM<<8)|F_UI|T_CTR
    .word S_IDEAB, IDEA_X+IDEA_W/2, 29, (P_IDIM<<8)|F_UI|T_CTR
    .word S_EXPORT, EXP_X+EXP_W/2, 29, (P_IDIM<<8)|F_UI|T_CTR
.endif
.ifdef PLUG
    .word S_ADSR, 280, 402, (P_FAINT<<8)|F_LBL
    .word S_FLT, 398, 402, (P_FAINT<<8)|F_LBL
.endif
    .word S_MACROS, RACK_X+16, RACK_Y+25, (P_IDIM<<8)|F_UI
    .word S_RESET, RESET_X+RESET_W/2, RESET_Y+18, (P_IDIM<<8)|F_LBL|T_CTR
    .word S_LT, SEC_X+SEC_B/2, RESET_Y+18, (P_IDIM<<8)|F_UI|T_CTR
    .word S_GT, SEC_X+SEC_B+SEC_W+4+SEC_B/2, RESET_Y+18, (P_IDIM<<8)|F_UI|T_CTR
    .word S_LT, PREV_X+CTRL_W/2, CTRL_Y+20, (P_IDIM<<8)|F_CUE|T_CTR
    .word S_GT, NEXT_X+CTRL_W/2, CTRL_Y+20, (P_IDIM<<8)|F_CUE|T_CTR
    .word S_RANDOM, RAND_X+RAND_W/2, CTRL_Y+20, (P_IDIM<<8)|F_UI|T_CTR
    .word S_LT, FILT_L+FILT_B/2, FILT_Y+17, (P_IDIM<<8)|F_UI|T_CTR
    .word S_GT, FILT_R+FILT_B/2, FILT_Y+17, (P_IDIM<<8)|F_UI|T_CTR
    .word S_OCT, 278, 685, (P_MUTED<<8)|F_LBL
    .word S_MINUS, OCT_M_X+OCT_S/2, OCT_Y+20, (P_IDIM<<8)|F_CUE|T_CTR
    .word S_PLUS, OCT_P_X+OCT_S/2, OCT_Y+20, (P_IDIM<<8)|F_CUE|T_CTR
.equ N_LBL, (. - .Llabels) / 8

/* Hit grid shared by click, hover and wheel: x, y, cell w, cell h, pitch x, pitch y, cols, rows, action, dir */
.equ ONE, 4096
.Lhits:
.ifndef PLUG
    .word SONG_X, EXP_Y, SONG_W, EXP_H, ONE, ONE, 1, 1, 27, 0
    .word REC_X, EXP_Y, REC_W, EXP_H, ONE, ONE, 1, 1, 21, 0
    .word LOOP_X, LOOP_Y, LOOP_W, LOOP_H, ONE, ONE, 1, 1, 38, 0
    .word LSTOP_X, LOOP_Y, LBTN_W, LOOP_H, ONE, ONE, 1, 1, 39, 0
    .word LUNDO_X, LOOP_Y, LBTN_W, LOOP_H, ONE, ONE, 1, 1, 40, 0
    .word LSAVE_X, LOOP_Y, LBTN_W, LOOP_H, ONE, ONE, 1, 1, 41, 0
    .word MET_X, MET_Y, MET_W, MET_H, ONE, ONE, 1, 1, 42, 0
    .word TEMPO_X, MET_Y, SEC_B, MET_H, ONE, ONE, 1, 1, 43, -1
    .word TEMPO_X+SEC_B+2, MET_Y, TEMPO_W, MET_H, ONE, ONE, 1, 1, 43, 0
    .word TEMPO_X+SEC_B+TEMPO_W+4, MET_Y, SEC_B, MET_H, ONE, ONE, 1, 1, 43, 1
    .word TAP_X, MET_Y, TAP_W, MET_H, ONE, ONE, 1, 1, 44, 0
    .word BEATS_X, MET_Y, BEATS_W, MET_H, ONE, ONE, 1, 1, 45, 0
    .word ARP_X, MET_Y, ARP_W, MET_H, ONE, ONE, 1, 1, 46, 0
    .word ADIV_X, MET_Y, ADIV_W, MET_H, ONE, ONE, 1, 1, 47, 0
    .word AOCT_X, MET_Y, AOCT_W, MET_H, ONE, ONE, 1, 1, 49, 0
    .word LMUTE_X, SCOPE_Y+6, LMUTE_W, 18, LMUTE_DX, ONE, 8, 1, 48, 0
    .word IDEA_X, EXP_Y, IDEA_W, EXP_H, ONE, ONE, 1, 1, 37, 0
    .word EXP_X, EXP_Y, EXP_W, EXP_H, ONE, ONE, 1, 1, 6, 0
    .word HELP_X, HELP_Y, HELP_W, HELP_H, ONE, ONE, 1, 1, 17, 0
.endif
    .word CAT_X, SLOT_Y, SLOT_W, SLOT_H, SLOT_PX, SLOT_PY, 4, 2, 22, 0
    .word CAT_X, CAT_Y, CAT_W, CAT_H, ONE, CAT_PITCH, 1, CATEGORY_COUNT, 7, 0
    .word PLAY_X, PLAY_Y, PLAY_W, PLAY_H, ONE, ONE, 1, 1, 2, 0
    .word PREV_X, CTRL_Y, CTRL_W, CTRL_H, ONE, ONE, 1, 1, 0, -1
    .word NEXT_X, CTRL_Y, CTRL_W, CTRL_H, ONE, ONE, 1, 1, 0, 1
    .word RAND_X, CTRL_Y, RAND_W, CTRL_H, ONE, ONE, 1, 1, 14, 0
    .word RESET_X, RESET_Y, RESET_W, RESET_H, ONE, ONE, 1, 1, 4, 0
    .word SEC_X, RESET_Y, SEC_B, SEC_H, ONE, ONE, 1, 1, 33, -1
    .word SEC_X+SEC_B+2, RESET_Y, SEC_W+SEC_B+2, SEC_H, ONE, ONE, 1, 1, 33, 1
    .word SPL_X, RESET_Y, SEC_B, SEC_H, ONE, ONE, 1, 1, 35, -1
    .word SPL_X+SEC_B+2, RESET_Y, SPL_W, SEC_H, ONE, ONE, 1, 1, 34, 0
    .word SPL_X+SEC_B+SPL_W+4, RESET_Y, SEC_B, SEC_H, ONE, ONE, 1, 1, 35, 1
    .word LEV_X-4, RESET_Y, LEV_W+8, SEC_H, ONE, ONE, 1, 1, 36, 0
    .word FIND_X, FIND_Y, FIND_W, FIND_H, ONE, ONE, 1, 1, 16, 0
    .word VFAV_X, FIND_Y, VFAV_W, FIND_H, ONE, ONE, 1, 1, 25, 0
    .word VSIM_X, FIND_Y, VSIM_W, FIND_H, ONE, ONE, 1, 1, 26, 0
    .word FILT_L, FILT_Y, FILT_B, FILT_H, ONE, ONE, 1, 1, 15, -1
    .word FILT_L+FILT_B+2, FILT_Y, FILT_R-FILT_L-FILT_B-4, FILT_H, ONE, ONE, 1, 1, 15, 1
    .word FILT_R, FILT_Y, FILT_B, FILT_H, ONE, ONE, 1, 1, 15, 1
    .word STAR_X, CUE_ROW_Y+3, STAR_S, STAR_S, ONE, CUE_ROW_PITCH, 1, 8, 23, 0
    .word CUE_ROW_X, CUE_ROW_Y, CUE_ROW_W, CUE_ROW_H, ONE, CUE_ROW_PITCH, 1, 8, 8, 0
    .word BAR_X-2, CUE_ROW_Y, BAR_W+6, BAR_H, ONE, ONE, 1, 1, 20, 0
    .word KNOB_X0-KNOB_CELL_W/2, KNOB_CELL_Y, KNOB_CELL_W, KNOB_CELL_H, KNOB_DX, ONE, 8, 1, 9, 0
    .word OCT_M_X, OCT_Y, OCT_S, OCT_S, ONE, ONE, 1, 1, 3, -1
    .word OCT_P_X, OCT_Y, OCT_S, OCT_S, ONE, ONE, 1, 1, 3, 1
    .word DRUM_X, OCT_Y, DRUM_W, OCT_S, ONE, ONE, 1, 1, 32, 0
    .word VOICE_X0, VOICE_Y, VOICE_W, VOICE_H, VOICE_PITCH, ONE, 4, 1, 10, 0
    .word KEY_X0, KEY_Y0, 14*KEY_W, KEY_H, ONE, ONE, 1, 1, 11, 0
.equ N_HIT, (. - .Lhits) / 20
.Lshits:                               /* the song panel's own controls */
    .word SG_X, SG_Y, SG_W, SG_PITCH, ONE, SG_PITCH, 1, SG_ROWS, 28, 0
    .word SG_X, SG_MY, SG_MW, SG_BH, SG_MP, ONE, 3, 1, 29, 0
    .word SG_X, SG_BY, SG_GOW, SG_BH, ONE, ONE, 1, 1, 30, 0
    .word SG_X+SG_W-SG_CLW, SG_BY, SG_CLW, SG_BH, ONE, ONE, 1, 1, 31, 0
.equ N_SHIT, (. - .Lshits) / 20

.Lact_jt:
    .word .La0-.La0, .La1-.La0, .La2-.La0, .La3-.La0, .La4-.La0, .La5-.La0
    .word .La6-.La0, .La7-.La0, .La8-.La0, .La9-.La0, .La10-.La0, .La11-.La0
    .word .La12-.La0, .La13-.La0, .La14-.La0, .La15-.La0, .La16-.La0, .La17-.La0
    .word .La18-.La0, .La19-.La0, .La20-.La0, .La21-.La0, .La22-.La0, .La23-.La0
    .word .La24-.La0, .La25-.La0, .La26-.La0, .La27-.La0, .La28-.La0, .La29-.La0
    .word .La30-.La0, .La31-.La0, .La32-.La0, .La33-.La0, .La34-.La0, .La35-.La0, .La36-.La0, .La37-.La0, .La38-.La0, .La39-.La0, .La40-.La0, .La41-.La0, .La42-.La0, .La43-.La0, .La44-.La0, .La45-.La0, .La46-.La0, .La47-.La0, .La48-.La0, .La49-.La0

.Ldrum_t: /* GM notes 35 to 81, 7 bytes each: black keys have room for 4 letters */
    .irp n Kick, Kick, Rim, Snare, Clap, Snare, Tom, Hat, Tom, Foot, Tom, Open, Tom, Tom, Cym, Tom, Ride, China, Bell, Tamb, Splash, Bell, Crash, Vibe, Ride, Bongo, Bong, Conga, Cong, Conga, Timbal, Timb, Agogo, Agog, Shaker, Mara, Whistl, Whistl, Guir, Guiro, Clav, Block, Block, Cuic, Cuica, Tri, Triang
    1: .asciz "\n" ; .org 1b + 7, 0
    .endr
.Lhints: .word S_y7, 0, S_y1, S_y3, S_JRESET, 0, S_y26, 0, 0, 0, 0, 0, 0, 0, S_y11, S_y13, S_y12, S_JHELP, 0, 0, 0, S_y25, 0, S_y14, S_y14, S_JFAVS, S_y15, S_y27, 0, 0, 0, 0, S_JDRUMS, S_JSEC, S_JSPL, S_JSPL, S_JLEV, S_yi, S_yl1, S_JLPS, S_JLPU, S_yl4, S_JMET, S_JBPM, S_JTAP, S_JBTS, S_JARP, S_JADIV, S_JMUTE, S_JAOCT     /* action -> hover hint, 0 = the feel's subtitle */
.equ N_HINT, (. - .Lhints) / 2

.Lmini_x:    .word 286, 308, 330, 352, 412, 456
.Lmini_par:  .byte PR_ATTACK, PR_DECAY, PR_SUSTAIN, PR_RELEASE, PR_CUTOFF, PR_RESO
.Ls_white_semi: .byte 0,2,4,5,7,9,11
.Ls_black_semi: .byte 1,3,6,8,10
.Ls_black_pos:  .byte 0,1,3,4,5

/* X11 keycode -> piano semitone (0..12) or command (0x80 | act<<1 | dir_pos) */
.macro kc act, dir
    .byte 0x80 | (\act<<1) | \dir
.endm
.equ N_KC, 48
.Lkc_k: .byte 38,25,39,26,40,41,28,42,29,43,30,44,45
        .byte 113,114,111,116,65,36,52,53,27,55,33
        .byte 112,117,110,115,57,34,35,61,67,20,21,19,56,58,32,23,46,31,59,60,22,47,48,51
.Lkc_v: .byte 0,1,2,3,4,5,6,7,8,9,10,11,12
        kc 0,0 ; kc 0,1 ; kc 1,0 ; kc 1,1 ; kc 2,0 ; kc 2,0 ; kc 3,0 ; kc 3,1 ; kc 4,0 ; kc 5,0 ; kc 6,0
        kc 12,0 ; kc 12,1 ; kc 13,0 ; kc 13,1 ; kc 14,0 ; kc 15,0 ; kc 15,1 ; kc 16,0 ; kc 17,0 ; kc 18,0 ; kc 18,1 ; kc 19,0 ; kc 24,0 ; kc 26,0 ; kc 27,0 ; kc 32,0 ; kc 33,1 ; kc 37,0 ; kc 38,0 ; kc 39,0 ; kc 40,0 ; kc 41,0 ; kc 42,0 ; kc 44,0

.section .bss
.balign 16
.globl ui_st
ui_st:          .space 112            /* ui_st + 40 = canvas pointer */
ui_pts:         .space 64 * 8
ui_mstr:        .space 6 * 8
ui_hov:         .space 8              /* hovered rect: x, y, w, h (u16 each; 0 = none) */
ui_glyph_off:   .space 95 * 2
ui_soff:        .space 672 * 2        /* preset_text string offsets */
ui_list:        .space PRESET_COUNT * 2
.balign 4
ui_sim:         .space SIM_MAX * 4    /* distance << 12 | cue, ascending */
ui_anchor:      .space PRESET_SIZE    /* the sound others are compared with */
ui_count:       .space 4
ui_lkey:        .space 4              /* what ui_list was built from */
ui_qgen:        .space 4
ui_qlen:        .space 4
ui_query:       .space QUERY_MAX + 4
.globl ui_smode, ui_help, ui_scope
ui_smode:       .space 1              /* 1 = typing in the search box */
ui_help:        .space 1              /* 1 = shortcut sheet open, 2 = song panel */
ui_view:        .space 1              /* cue list: 0 feel or search, 1 favourites, 2 similar sounds */
ui_hact:        .space 1              /* hovered control: action + 1, 0 = none */
ui_hidx:        .space 1              /* and its index in that group */
.globl ui_tip
ui_tip:         .space 1              /* label of the hovered control: 0 waits, 1 shown, 2 not until the pointer moves on */
.balign 8
ui_hovt:        .space 8              /* when the pointer came to it, us */
ui_ktxt:        .space 256            /* keycode -> search character, 0 = none */
ui_kcap:        .space 256            /* keycode -> printed key cap */
ui_scope:       .space 256            /* s16 left channel of the last block, every third frame */
ui_lvl:         .space 8              /* f32 left, right: falling peak level of the output */
ui_pk:          .space 4              /* f32 highest recent peak */
ui_pkt:         .space 4              /* frames until it may drop */
ui_tmp:         .space 256
ui_tmp2:        .space 208
.globl ui_spath, ui_sout, ui_sparts
ui_fdir:        .space P_MAX          /* folder shown in the song panel */
ui_spath:       .space P_MAX + 256    /* song to render, its WAV, its part list ("" = one cue) */
ui_sout:        .space P_MAX + 256
ui_sparts:      .space 64
ui_stat:        .space 144
.balign 4
ui_home:        .space 4              /* cue + 1 to return to when a search or list is left without a pick, 0 = none */
ui_fent:        .space F_MAX * 4      /* offsets of names in ui_fbuf; the byte before a name is 1 for folders */
ui_fcnt:        .space 4
ui_fsel:        .space 4
ui_ftop:        .space 4
ui_fmode:       .space 4              /* 0 this cue, 1 one per instrument, 2 the sound slots */
ui_fbuf:        .space F_BUF

.section .text

/* ------------------------------------------------------------------ */
/* Core Primitives (rbp = &ui_st + 40)                                 */
/* ------------------------------------------------------------------ */
.Lui_str: lea rdi, [rip + .Lui_strs] ; jmp io_str_idx
.Ldiv_u:  xor edx, edx ; div ecx ; ret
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

/* Chamfered rack rectangle: edi=x, esi=y, edx=w, ecx=h, r8d=(ch<<10)|(bdr<<5)|fill.
 * Chamfered boxes get a soft vertical shade (100% at the top, 86% at the bottom). */
.Lbox:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15
    mov r13d, edx ; mov r14d, ecx ; mov r9d, r8d ; shr r9d, 10
    imul esi, esi, UI_WIDTH ; add esi, edi ; mov r15, [rbp + US_FB] ; lea r15, [r15 + rsi*4]
    mov eax, r8d ; and eax, 31 ; call .Lpal_col ; mov ebx, eax
    mov eax, r8d ; shr eax, 5 ; and eax, 31 ; call .Lpal_col ; mov r12d, eax ; xor r11d, r11d
    pxor xmm2, xmm2 ; movd xmm3, ebx ; punpcklbw xmm3, xmm2
.Lbx_y:
    cmp r11d, r14d ; jge .Lbx_dn
    test r9d, r9d ; jz .Lbx_ns
    imul eax, r11d, 36 ; cdq ; idiv r14d ; neg eax ; add eax, 256
    movd xmm0, eax ; pshuflw xmm0, xmm0, 0 ; pmullw xmm0, xmm3 ; psrlw xmm0, 8 ; packuswb xmm0, xmm0 ; movd ebx, xmm0
.Lbx_ns:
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

/* 1px outline: ebx=x, r13d=y, r14d=w, r15d=h, r8d=pal */
.Lframe:
    push r8 ; mov edi, ebx ; mov esi, r13d ; mov edx, r14d ; mov ecx, 1 ; call .Lbox
    mov r8, [rsp] ; mov edi, ebx ; lea esi, [r13 + r15 - 1] ; mov edx, r14d ; mov ecx, 1 ; call .Lbox
    mov r8, [rsp] ; mov edi, ebx ; mov esi, r13d ; mov edx, 1 ; mov ecx, r15d ; call .Lbox
    pop r8 ; lea edi, [rbx + r14 - 1] ; mov esi, r13d ; mov edx, 1 ; mov ecx, r15d ; jmp .Lbox

/* Antialiased round-cap line: xmm0=(x0,y0), xmm1=(x1,y1) in pixels; US_RAD, US_COL.
 * Four pixels per step, so callers keep lines at least 6 px from the right edge. */
.Laa:
    movaps xmm8, xmm1 ; subps xmm8, xmm0
    movaps xmm10, xmm8 ; mulps xmm10, xmm10 ; movshdup xmm2, xmm10 ; addss xmm10, xmm2 ; maxss xmm10, [rip + .Lf_eps]
    movss xmm3, [rip + .Lf_one] ; divss xmm3, xmm10 ; movaps xmm10, xmm3 ; shufps xmm10, xmm10, 0
    movss xmm11, [rbp + US_RAD] ; addss xmm11, [rip + .Lf_half] ; shufps xmm11, xmm11, 0
    movaps xmm4, xmm0 ; minps xmm4, xmm1 ; subps xmm4, xmm11 ; cvttps2dq xmm4, xmm4
    movaps xmm5, xmm0 ; maxps xmm5, xmm1 ; addps xmm5, xmm11 ; cvttps2dq xmm5, xmm5
    pxor xmm13, xmm13 ; pmaxsd xmm4, xmm13 ; pminsd xmm5, [rip + .Li_max]
    movd esi, xmm4 ; pextrd r8d, xmm4, 1 ; movd r10d, xmm5 ; pextrd r11d, xmm5, 1
    movaps xmm6, xmm0 ; movaps xmm7, xmm0 ; shufps xmm6, xmm6, 0 ; shufps xmm7, xmm7, 0x55
    movaps xmm9, xmm8 ; shufps xmm8, xmm8, 0 ; shufps xmm9, xmm9, 0x55
    movd xmm15, DWORD PTR [rbp + US_COL] ; punpcklbw xmm15, xmm13 ; punpcklqdq xmm15, xmm15
.Lal_y:
    cmp r8d, r11d ; jg .Lal_r
    cvtsi2ss xmm12, r8d ; shufps xmm12, xmm12, 0 ; subps xmm12, xmm7
    imul edi, r8d, UI_WIDTH ; add edi, esi ; shl rdi, 2 ; add rdi, [rbp + US_FB] ; mov ecx, esi
.Lal_x:
    cmp ecx, r10d ; jg .Lal_n
    cvtsi2ss xmm0, ecx ; shufps xmm0, xmm0, 0 ; addps xmm0, [rip + .Lf_ramp] ; subps xmm0, xmm6
    movaps xmm1, xmm0 ; mulps xmm1, xmm8 ; movaps xmm2, xmm12 ; mulps xmm2, xmm9 ; addps xmm1, xmm2 ; mulps xmm1, xmm10
    maxps xmm1, xmm13 ; minps xmm1, [rip + .Lf_one]
    movaps xmm2, xmm1 ; mulps xmm1, xmm8 ; subps xmm0, xmm1 ; mulps xmm2, xmm9 ; movaps xmm3, xmm12 ; subps xmm3, xmm2
    mulps xmm0, xmm0 ; mulps xmm3, xmm3 ; addps xmm0, xmm3 ; sqrtps xmm0, xmm0
    movaps xmm1, xmm11 ; subps xmm1, xmm0 ; maxps xmm1, xmm13 ; minps xmm1, [rip + .Lf_one] ; mulps xmm1, [rip + .Lf_128]
    cvtps2dq xmm0, xmm1 ; ptest xmm0, xmm0 ; jz .Lal_s
    packssdw xmm0, xmm0 ; punpcklwd xmm0, xmm0 ; movdqa xmm1, xmm0 ; punpckldq xmm1, xmm1 ; punpckhdq xmm0, xmm0
    movdqu xmm2, [rdi] ; movdqa xmm3, xmm2 ; punpcklbw xmm2, xmm13 ; punpckhbw xmm3, xmm13
    movdqa xmm4, xmm15 ; psubw xmm4, xmm2 ; pmullw xmm4, xmm1 ; psraw xmm4, 7 ; paddw xmm2, xmm4
    movdqa xmm4, xmm15 ; psubw xmm4, xmm3 ; pmullw xmm4, xmm0 ; psraw xmm4, 7 ; paddw xmm3, xmm4
    packuswb xmm2, xmm3 ; movdqu [rdi], xmm2
.Lal_s: add rdi, 16 ; add ecx, 4 ; jmp .Lal_x
.Lal_n: inc r8d ; jmp .Lal_y
.Lal_r: ret

/* ------------------------------------------------------------------ */
/* Vector Typography: ecx = (pal_color << 8) | align | style           */
/* ------------------------------------------------------------------ */
/* Unit tangent at glyph point eax -> xmm0, CF=1 at a corner. r13=points, r12d=count, r11d=closed.
 * Turns under 60 degrees are curve points; straight horizontal/vertical runs keep their direction. */
.Ltan:
    lea edx, [rax - 1] ; test eax, eax ; jnz .Ltn_p ; test r11d, r11d ; jz .Ltn_c ; lea edx, [r12 - 2]
.Ltn_p: lea ecx, [rax + 1] ; cmp ecx, r12d ; jb .Ltn_n ; test r11d, r11d ; jz .Ltn_c ; mov ecx, 1
.Ltn_n:
    movq xmm3, QWORD PTR [r13 + rcx*8] ; movq xmm4, QWORD PTR [r13 + rax*8] ; movq xmm2, QWORD PTR [r13 + rdx*8]
    subps xmm3, xmm4 ; subps xmm4, xmm2
    movaps xmm5, xmm4 ; mulps xmm5, xmm3 ; movshdup xmm6, xmm5 ; addss xmm5, xmm6
    movaps xmm6, xmm4 ; mulps xmm6, xmm6 ; movshdup xmm7, xmm6 ; addss xmm6, xmm7
    movaps xmm7, xmm3 ; mulps xmm7, xmm7 ; movshdup xmm0, xmm7 ; addss xmm7, xmm0
    xorps xmm1, xmm1 ; comiss xmm5, xmm1 ; jbe .Ltn_c
    addss xmm5, xmm5 ; mulss xmm5, xmm5 ; mulss xmm6, xmm7 ; comiss xmm5, xmm6 ; jbe .Ltn_c
    movaps xmm0, xmm4 ; movshdup xmm5, xmm4 ; mulss xmm5, xmm4 ; ucomiss xmm5, xmm1 ; je .Ltn_u
    movaps xmm0, xmm3 ; movshdup xmm5, xmm3 ; mulss xmm5, xmm3 ; ucomiss xmm5, xmm1 ; je .Ltn_u
    addps xmm0, xmm4
.Ltn_u:
    movaps xmm5, xmm0 ; mulps xmm5, xmm5 ; movshdup xmm6, xmm5 ; addss xmm5, xmm6 ; sqrtss xmm5, xmm5
    shufps xmm5, xmm5, 0xE0 ; movlhps xmm5, xmm5 ; divps xmm0, xmm5 ; clc ; ret
.Ltn_c: stc ; ret

/* Glyph grid point xmm0 -> pixels */
.Lxf:
    movshdup xmm1, xmm0 ; movaps xmm2, xmm1 ; mulss xmm2, [rbp + US_SHR] ; subss xmm0, xmm2
    mulss xmm0, [rbp + US_SCL] ; addss xmm0, [rbp + US_OX]
    mulss xmm1, [rbp + US_SCL] ; addss xmm1, [rbp + US_OY] ; unpcklps xmm0, xmm1 ; ret

/* Draw ui_pts[0..esi) as one stroke, bending through its curve points */
.Lpoly:
    cmp esi, 2 ; jb .Lpy_z
    push rbx ; push r12 ; push r13 ; sub rsp, 64
    mov r12d, esi ; lea r13, [rip + ui_pts] ; xor ebx, ebx
    movq xmm0, QWORD PTR [r13] ; call .Lxf ; movq QWORD PTR [rsp + 32], xmm0
.Lpy_s:
    xor r11d, r11d ; mov rax, [r13] ; cmp rax, [r13 + r12*8 - 8] ; sete r11b
    movq xmm8, QWORD PTR [r13 + rbx*8] ; movq xmm10, QWORD PTR [r13 + rbx*8 + 8] ; subps xmm10, xmm8
    movaps xmm11, xmm10 ; mulps xmm11, xmm11 ; movshdup xmm0, xmm11 ; addss xmm11, xmm0 ; sqrtss xmm11, xmm11 ; shufps xmm11, xmm11, 0
    movaps xmm12, xmm10 ; movaps xmm13, xmm10 ; mov r9d, 36
    mov eax, ebx ; call .Ltan ; jc .Lpy_1 ; movaps xmm12, xmm0 ; mulps xmm12, xmm11 ; xor r9d, r9d
.Lpy_1: lea eax, [rbx + 1] ; call .Ltan ; jc .Lpy_2 ; movaps xmm13, xmm0 ; mulps xmm13, xmm11 ; xor r9d, r9d
.Lpy_2:
    movq QWORD PTR [rsp], xmm8 ; movq QWORD PTR [rsp + 8], xmm10 ; movq QWORD PTR [rsp + 16], xmm12 ; movq QWORD PTR [rsp + 24], xmm13
    mov [rsp + 40], r9d
.Lpy_k:
    mov eax, [rsp + 40] ; lea rcx, [rip + .Lherm] ; add rcx, rax ; movq xmm0, QWORD PTR [rsp] ; xor edx, edx
.Lpy_w:
    movss xmm1, [rcx + rdx*4] ; shufps xmm1, xmm1, 0 ; movq xmm2, QWORD PTR [rsp + 8 + rdx*8] ; mulps xmm2, xmm1 ; addps xmm0, xmm2
    inc edx ; cmp edx, 3 ; jb .Lpy_w
    call .Lxf ; movaps xmm1, xmm0 ; movq xmm0, QWORD PTR [rsp + 32] ; movq QWORD PTR [rsp + 32], xmm1 ; call .Laa
    add DWORD PTR [rsp + 40], 12 ; cmp DWORD PTR [rsp + 40], 48 ; jb .Lpy_k
    inc ebx ; lea eax, [rbx + 1] ; cmp eax, r12d ; jb .Lpy_s
    add rsp, 64 ; pop r13 ; pop r12 ; pop rbx
.Lpy_z: ret

.Lg_char:
    movzx eax, al ; sub eax, 32 ; cmp eax, 94 ; jbe .Lgc_ok ; xor eax, eax
.Lgc_ok:
    lea r9, [rip + ui_glyph_off] ; movzx eax, WORD PTR [r9 + rax*2]
    lea r9, [rip + font_strokes] ; add rax, r9 ; ret

.Ltxt_s:  push rsi ; mov esi, edi ; call .Lui_str ; mov rdi, rax ; pop rsi ; jmp ui_text_ex
.Ltxt_u2: push rsi ; push rdx ; push rcx ; mov esi, edi ; lea rdi, [rip + ui_tmp] ; mov edx, 2 ; call io_u64_pad ; pop rcx ; pop rdx ; pop rsi ; jmp .Ltxt_t
.Lcue_t:  mov esi, CUE_ROW_X+14 ; mov r9d, CUE_ROW_X+CUE_ROW_W-8 ; jmp .Ltxt_t
.Lwide_t: mov r9d, VIS_X+VIS_W ; or ecx, T_CLIP ; jmp .Ltxt_t      /* below the buttons */
.Lhero_t: mov r9d, PLAY_X-14 ; or ecx, T_CLIP
.Ltxt_t:  lea rdi, [rip + ui_tmp]
/* ui_text_ex(rdi=str, esi=x, edx=baseline, ecx=attr, r9d=clip x when T_CLIP) -> eax = end x */
ui_text_ex:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 32
    mov rbx, rdi ; mov eax, ecx ; shr eax, 8 ; call .Lpal_col ; mov [rbp + US_COL], eax
    mov r14d, esi ; shl r14d, 4 ; cvtsi2ss xmm0, edx ; movss [rbp + US_OY], xmm0
    mov eax, ecx ; and eax, 15 ; lea r10, [rip + font_styles] ; movzx r15d, BYTE PTR [r10 + rax*2] ; movzx edx, BYTE PTR [r10 + rax*2 + 1]
    movss xmm2, [rip + .Lf_16th]
    cvtsi2ss xmm0, r15d ; mulss xmm0, xmm2 ; movss [rbp + US_SCL], xmm0
    cvtsi2ss xmm0, edx ; mulss xmm0, xmm2 ; movss [rbp + US_RAD], xmm0
    xorps xmm0, xmm0 ; cmp eax, F_ITAL ; jne .Lut_ni ; movss xmm0, [rip + .Lf_shr]
.Lut_ni: movss [rbp + US_SHR], xmm0
    shl r9d, 4 ; imul eax, r15d, 12 ; sub r9d, eax ; sub r9d, 12 ; mov [rsp + 8], r9d
    shr ecx, 4 ; and ecx, 15 ; mov [rsp + 4], ecx ; dec ecx ; cmp ecx, 1 ; ja .Lut_ch
    mov r12, rbx ; xor r13d, r13d
.Ltw_l:
    mov al, [r12] ; test al, al ; jz .Ltw_d ; inc r12 ; call .Lg_char
    movzx eax, BYTE PTR [rax] ; imul eax, r15d ; lea r13d, [r13 + rax + 4] ; jmp .Ltw_l
.Ltw_d: cmp DWORD PTR [rsp + 4], 2 ; jne 1f ; mov r14d, r13d ; jmp .Lut_dn
1:  sar r13d, 1 ; sub r14d, r13d
.Lut_ch:
    mov al, [rbx] ; test al, al ; jz .Lut_dn ; inc rbx ; call .Lg_char
    mov r12, rax ; movzx eax, BYTE PTR [r12] ; inc r12 ; imul eax, r15d ; add eax, 4 ; mov [rsp], eax
    cmp DWORD PTR [rsp + 4], 3 ; jne .Lut_nc
    add eax, r14d ; cmp eax, [rsp + 8] ; jle .Lut_nc
    lea rbx, [rip + .Lellip] ; mov DWORD PTR [rsp + 4], 0 ; jmp .Lut_ch
.Lut_nc:
    cvtsi2ss xmm0, r14d ; mulss xmm0, [rip + .Lf_16th] ; movss [rbp + US_OX], xmm0
.Lut_st: xor r13d, r13d
.Lut_op:
    movzx eax, BYTE PTR [r12] ; inc r12 ; cmp eax, 0xFE ; jae .Lut_fl
    mov ecx, eax ; shr ecx, 4 ; and eax, 15 ; sub eax, 12 ; lea rdx, [rip + ui_pts]
    cvtsi2ss xmm0, ecx ; movss [rdx + r13*8], xmm0 ; cvtsi2ss xmm0, eax ; movss [rdx + r13*8 + 4], xmm0
    inc r13d ; jmp .Lut_op
.Lut_fl:
    mov esi, r13d ; call .Lpoly ; cmp BYTE PTR [r12 - 1], 0xFF ; jne .Lut_st
    add r14d, [rsp] ; jmp .Lut_ch
.Lut_dn: mov eax, r14d ; sar eax, 4 ; add rsp, 32 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* ------------------------------------------------------------------ */
/* Visible cue list: one feel, or a search, favourites or similar sounds */
/* ------------------------------------------------------------------ */
/* Position of the current cue in ui_list -> eax (-1 = absent) */
.Lpos:
    lea rdi, [rip + ui_list] ; mov edx, [rip + ui_count] ; mov ecx, edx ; mov eax, [r12 + UI_CUR_PRESET]
    jrcxz .Lps_n ; repne scasw ; jne .Lps_n ; lea eax, [rdx - 1] ; sub eax, ecx ; ret
.Lps_n: mov eax, -1 ; ret

/* Scroll just enough to show the current cue */
.Lreveal:
    call .Lpos ; test eax, eax ; jns .Lrv_p ; xor eax, eax
.Lrv_p:
    mov ecx, [r12 + UI_LIST_SCROLL] ; cmp eax, ecx ; cmovl ecx, eax ; sub eax, 7 ; cmp eax, ecx ; cmovl eax, ecx
/* Store eax as the scroll position, clamped */
.Lscroll:
    mov edx, [rip + ui_count] ; xor ecx, ecx ; sub edx, 8 ; cmovs edx, ecx ; call io_clamp
    mov [r12 + UI_LIST_SCROLL], eax ; ret

/* CF=0 if every word of the query occurs in the feel, name, scene, texture or sound of preset r15 */
.Lmatch:
    movzx esi, BYTE PTR [r15 + PR_TEXTURE] ; add esi, SP_TEX ; call .Lui_str ; lea rdi, [rip + ui_mstr] ; stosq
    lea r8, [rip + ui_soff]
    movzx ecx, BYTE PTR [r15 + PR_CAT] ; mov eax, ecx ; call .Lmt_a
    shl eax, 4 ; movzx edx, BYTE PTR [r15 + PR_SCENE] ; lea eax, [rax + rdx + 160] ; call .Lmt_a
    movzx eax, BYTE PTR [r15 + PR_TEXTURE] ; shl eax, 4 ; lea eax, [rax + rcx + 416] ; call .Lmt_a
    movzx edx, WORD PTR [r15 + PR_NAME_ID] ; mov eax, edx ; and eax, 63 ; add eax, 32 ; call .Lmt_a
    mov eax, edx ; shr eax, 6 ; add eax, 96 ; call .Lmt_a
    lea r8, [rip + ui_query]
.Lmt_t:
    mov al, [r8] ; test al, al ; jz .Lmt_y ; inc r8 ; cmp al, ' ' ; je .Lmt_t ; dec r8 ; lea rsi, [rip + ui_mstr] ; mov edi, 6
.Lmt_s: mov r9, [rsi]
.Lmt_p: xor ecx, ecx
.Lmt_c:
    mov al, [r8 + rcx] ; cmp al, ' ' ; jbe .Lmt_f ; mov dl, [r9 + rcx] ; or dl, 32 ; cmp al, dl ; jne .Lmt_m ; inc ecx ; jmp .Lmt_c
.Lmt_m: cmp BYTE PTR [r9], 0 ; lea r9, [r9 + 1] ; jne .Lmt_p ; add rsi, 8 ; dec edi ; jnz .Lmt_s ; stc ; ret
.Lmt_f: add r8, rcx ; jmp .Lmt_t
.Lmt_y: clc ; ret
.Lmt_a: push rax ; movzx eax, WORD PTR [r8 + rax*2] ; lea r9, [rip + preset_text_base] ; add rax, r9 ; stosq ; pop rax ; ret

/* Insert cue ebx (record r15) into ui_sim by its distance to ui_anchor: the summed difference of
 * its 32 sound parameters, plus a step when it is another instrument. */
.Lsimilar:
    movdqu xmm0, [r15 + 8] ; movdqu xmm1, [rip + ui_anchor + 8] ; psadbw xmm0, xmm1
    movdqu xmm2, [r15 + 24] ; movdqu xmm1, [rip + ui_anchor + 24] ; psadbw xmm2, xmm1 ; paddq xmm0, xmm2
    pshufd xmm1, xmm0, 0xEE ; paddq xmm0, xmm1 ; movd eax, xmm0
    mov cl, [r15 + PR_TEXTURE] ; cmp cl, [rip + ui_anchor + PR_TEXTURE] ; je .Lsm_k ; add eax, 300
.Lsm_k:
    shl eax, 12 ; or eax, ebx ; lea r8, [rip + ui_sim] ; mov ecx, SIM_MAX - 1 ; cmp eax, [r8 + rcx*4] ; jae .Lsm_r
.Lsm_l: test ecx, ecx ; jz .Lsm_p ; mov edx, [r8 + rcx*4 - 4] ; cmp edx, eax ; jbe .Lsm_p ; mov [r8 + rcx*4], edx ; dec ecx ; jmp .Lsm_l
.Lsm_p: mov [r8 + rcx*4], eax
.Lsm_r: ret

/* Rebuild ui_list when the feel, sound filter or query changed; keep the selection inside it */
.Lsync:
    mov eax, [r12 + UI_CATEGORY] ; movzx ecx, BYTE PTR [rip + ui_view] ; or ecx, [rip + ui_qlen] ; jz .Lsy_k ; mov eax, [rip + ui_qgen] ; add eax, 256
.Lsy_k: shl eax, 8 ; mov al, [r12 + UI_TEX_FILTER] ; cmp eax, [rip + ui_lkey] ; je .Lsy_r
    push rbx ; push r13 ; push r14 ; push r15 ; mov [rip + ui_lkey], eax
    lea rbx, [rip + ui_soff] ; cmp WORD PTR [rbx + 2], 0 ; jne .Lsy_o
    xor edi, edi ; call preset_category_name        /* loads the text chunk */
    lea rsi, [rip + preset_text_base] ; mov rdx, rsi ; xor ecx, ecx
.Lsy_t: mov rax, rsi ; sub rax, rdx ; mov [rbx + rcx*2], ax
.Lsy_u: lodsb ; test al, al ; jnz .Lsy_u ; inc ecx ; cmp ecx, 672 ; jb .Lsy_t
.Lsy_o:
    mov ebx, [r12 + UI_CATEGORY] ; shl ebx, 8 ; lea r13d, [rbx + 256] ; xor r14d, r14d
    movzx ecx, BYTE PTR [rip + ui_view] ; or ecx, [rip + ui_qlen] ; jz .Lsy_l ; xor ebx, ebx ; mov r13d, PRESET_COUNT
    lea rdi, [rip + ui_sim] ; mov eax, -1 ; mov ecx, SIM_MAX ; rep stosd
.Lsy_l:
    mov edi, ebx ; call preset_get ; mov r15, rax
    mov ecx, [r12 + UI_TEX_FILTER] ; test ecx, ecx ; js .Lsy_f ; cmp [r15 + PR_TEXTURE], cl ; jne .Lsy_n
.Lsy_f: cmp BYTE PTR [rip + ui_view], 1 ; jb .Lsy_q ; ja .Lsy_s ; lea rcx, [rip + perf_favs] ; bt DWORD PTR [rcx], ebx ; jnc .Lsy_n ; jmp .Lsy_q
.Lsy_s: call .Lsimilar ; jmp .Lsy_n
.Lsy_q: cmp DWORD PTR [rip + ui_qlen], 0 ; je .Lsy_a ; call .Lmatch ; jc .Lsy_n
.Lsy_a: lea rcx, [rip + ui_list] ; mov [rcx + r14*2], bx ; inc r14d
.Lsy_n: inc ebx ; cmp ebx, r13d ; jb .Lsy_l
    cmp BYTE PTR [rip + ui_view], 2 ; jne .Lsy_c
.Lsy_g: lea rcx, [rip + ui_sim] ; mov eax, [rcx + r14*4] ; cmp eax, -1 ; je .Lsy_c      /* nearest first */
    and eax, PRESET_COUNT - 1 ; lea rcx, [rip + ui_list] ; mov [rcx + r14*2], ax ; inc r14d ; cmp r14d, SIM_MAX ; jb .Lsy_g
.Lsy_c:
    mov [rip + ui_count], r14d ; test r14d, r14d ; jz .Lsy_v
    call .Lpos ; test eax, eax ; jns .Lsy_v
    movzx eax, WORD PTR [rip + ui_list] ; mov [r12 + UI_CUR_PRESET], eax ; shr eax, 8 ; mov [r12 + UI_CATEGORY], eax
.Lsy_v: call .Lreveal ; pop r15 ; pop r14 ; pop r13 ; pop rbx
.Lsy_r: ret

/* ------------------------------------------------------------------ */
/* Whole-Frame Console Renderer                                        */
/* ------------------------------------------------------------------ */
.Ldraw_frame:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 64
    mov r12, rdi ; call .Lsync
    lea rdi, [rip + ui_glyph_off] ; lea rsi, [rip + font_strokes] ; mov rdx, rsi ; xor ecx, ecx
.Lgo_l: mov rax, rsi ; sub rax, rdx ; mov [rdi + rcx*2], ax
.Lgo_s: lodsb ; cmp al, 0xFF ; jne .Lgo_s ; inc ecx ; cmp ecx, 95 ; jb .Lgo_l

    mov edi, [r12 + UI_CUR_PRESET] ; call preset_get ; mov rsi, rax
    lea rdi, [rbp + US_CURPR] ; mov ecx, PRESET_SIZE ; rep movsb
    mov eax, [r12 + UI_CATEGORY] ; call .Laccent

    /* 1. Clear BG + static boxes + static labels */
    mov rdi, [rbp + US_FB] ; mov eax, C_WELL ; mov ecx, UI_WIDTH*UI_HEIGHT ; rep stosd
    mov ebx, N_BOX ; lea r14, [rip + .Lboxes]
.Lrs_b:
    movzx edi, WORD PTR [r14] ; movzx esi, WORD PTR [r14 + 2] ; movzx edx, WORD PTR [r14 + 4] ; movzx ecx, WORD PTR [r14 + 6]
    movzx r8d, WORD PTR [r14 + 8] ; call .Lbox ; add r14, 10 ; dec ebx ; jnz .Lrs_b
    mov ebx, N_LBL ; lea r14, [rip + .Llabels]
.Lrs_t:
    movzx edi, WORD PTR [r14] ; movzx esi, WORD PTR [r14 + 2] ; movzx edx, WORD PTR [r14 + 4] ; movzx ecx, WORD PTR [r14 + 6]
    call .Ltxt_s ; add r14, 8 ; dec ebx ; jnz .Lrs_t

    /* 2. Brand + badge, feel subtitle, status */
    mov edi, S_BRAND ; mov esi, 16 ; mov edx, 50 ; mov ecx, (P_IVORY<<8)|F_BRND ; call .Ltxt_s ; mov ebx, eax
    lea edi, [rbx + 6] ; mov esi, 27 ; mov edx, 30 ; mov ecx, 24 ; mov r8d, BX_CH|(P_GOLD<<5)|P_86BG ; call .Lbox
    mov edi, S_86 ; lea esi, [rbx + 21] ; mov edx, 44 ; mov ecx, (P_GOLD<<8)|F_UI|T_CTR ; call .Ltxt_s
    /* Top line: how to begin, until the program has been used once; then the feel's subtitle */
.ifndef PLUG
    cmp DWORD PTR [rip + perf_last], 0 ; jne 1f ; mov esi, S_START ; call .Lkeys ; lea rdi, [rip + ui_tmp] ; jmp 2f
.endif
1:  mov edi, [r12 + UI_CATEGORY] ; call preset_category_sub ; mov rdi, rax
2:  mov esi, HERO_X ; mov edx, 30 ; mov ecx, (P_MUTED<<8)|F_UI|T_CLIP ; mov r9d, HINT_R ; call ui_text_ex

    mov eax, [r12 + UI_EXPORT_CUE] ; mov ebx, S_SAVED ; mov ecx, [rip + perf_msg] ; mov edx, S_TAKE ; cmp ecx, 2 ; je 1f ; mov edx, S_IDEA ; cmp ecx, 4 ; je 1f ; mov edx, S_LPOK ; cmp ecx, 6 ; jne .Ld_sf
1:  mov ebx, edx ; mov eax, [rip + perf_take]
.Ld_sf: mov [rsp], rax ; mov edi, ebx ; mov rsi, rsp ; call .Lfmt
    mov eax, [r12 + UI_SONG_MSG] ; or eax, [r12 + UI_SONG_PCT] ; jz .Ld_ss ; mov eax, [rip + perf_msg] ; or eax, [r12 + UI_EXPORT_FLASH] ; jnz .Ld_ss
    call .Lsong_text ; mov ebx, S_SAVED ; jmp .Ld_st
.Ld_ss:
    mov ebx, S_TAKEBAD ; mov r14d, P_HOT ; mov eax, [rip + perf_msg] ; cmp eax, 3 ; je .Ld_st
    mov ebx, S_SAVED ; mov r14d, P_OK ; cmp eax, 2 ; je .Ld_st ; cmp eax, 4 ; je .Ld_st ; cmp eax, 6 ; je .Ld_st ; mov ebx, S_SLOT ; cmp eax, 1 ; je .Ld_st
    mov ebx, S_NOIDEA ; mov r14d, P_MUTED ; cmp eax, 5 ; je .Ld_st ; mov ebx, S_LPNONE ; cmp eax, 7 ; je .Ld_st ; mov r14d, P_OK
    mov ebx, S_SAVED ; mov eax, [r12 + UI_EXPORT_FLASH] ; cmp eax, 1 ; je .Ld_st
    mov ebx, S_EXPBAD ; mov r14d, P_HOT ; cmp eax, 2 ; je .Ld_st
    mov ebx, S_LIVE ; mov r14d, P_OK ; cmp DWORD PTR [r12 + UI_AUDIO_LIVE], 0 ; jne .Ld_st
    mov ebx, S_NOAUD ; mov r14d, P_HOT ; mov eax, [r12 + UI_STATUS] ; cmp eax, 1 ; je .Ld_st ; mov ebx, S_AUDEND ; ja .Ld_st
    mov ebx, S_IDLE ; mov r14d, P_MUTED
.Ld_st:
    mov edi, STAT_X+14 ; mov esi, 21 ; mov edx, 6 ; mov ecx, 6 ; lea r8d, [r14 + BX_CH] ; call .Lbox
    lea rdi, [rip + ui_tmp] ; cmp ebx, S_SAVED ; je .Ld_s2 ; mov esi, ebx ; call .Lui_str ; mov rdi, rax
.Ld_s2: mov esi, STAT_X+26 ; mov edx, 29 ; mov ecx, r14d ; shl ecx, 8 ; or ecx, F_UI|T_CLIP ; mov r9d, STAT_X+STAT_W-2 ; call ui_text_ex
.ifndef PLUG
    mov r14d, P_MUTED ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Ld_rc ; mov r14d, P_HOT
.Ld_rc:
    mov edi, REC_X+14 ; mov esi, 21 ; mov edx, 6 ; mov ecx, 6 ; lea r8d, [r14 + BX_CH] ; call .Lbox
    mov edi, S_REC ; cmp r14d, P_HOT ; jne .Ld_rl
    mov eax, [rip + perf_wav + 40] ; xor edx, edx ; mov ecx, SAMPLE_RATE*4*60 ; div ecx ; mov [rsp], rax
    mov eax, edx ; xor edx, edx ; mov ecx, SAMPLE_RATE*4 ; div ecx ; mov [rsp+8], rax ; mov edi, S_RECT
.Ld_rl: mov rsi, rsp ; call .Lfmt ; mov esi, REC_X+28 ; mov edx, 29 ; mov ecx, (P_IDIM<<8)|F_UI ; call .Ltxt_t
.endif

    /* 3. Hero + play label + telemetry */
    mov edi, [r12 + UI_CATEGORY] ; call preset_category_name ; mov [rsp], rax
    mov eax, [r12 + UI_CUR_PRESET] ; and eax, 255 ; inc eax ; mov [rsp+8], rax
    movzx esi, BYTE PTR [rbp + US_CURPR + PR_TEXTURE] ; add esi, SP_TEX ; call .Lui_str ; mov [rsp+16], rax
    mov edi, S_FHERO ; mov rsi, rsp ; call .Lfmt ; mov esi, HERO_X ; mov edx, 75 ; mov ecx, (P_ACC<<8)|F_UI ; call .Lhero_t
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp] ; call preset_build_name
    mov esi, HERO_X-4 ; mov edx, 123 ; mov ecx, (P_IVORY<<8)|F_DISP ; call .Lhero_t
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp] ; call preset_build_scene
    mov esi, HERO_X+14 ; mov edx, 159 ; mov ecx, (P_IDIM<<8)|F_ITAL ; call .Lwide_t
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp] ; call preset_build_texture
    mov esi, HERO_X+14 ; mov edx, 182 ; mov ecx, (P_ACC<<8)|F_UI ; call .Lwide_t

    mov edi, S_PLAY ; mov ebx, S_PREVIEW ; mov eax, [r12 + UI_PLAYING] ; test eax, eax ; jz .Ld_pl ; mov ebx, S_SCOPE
    test al, 1 ; jz .Ld_pl ; mov edi, S_STOP
.Ld_pl: mov esi, PLAY_X+PLAY_W/2 ; mov edx, PLAY_Y+26 ; mov ecx, (P_DARK<<8)|F_CUE|T_CTR ; call .Ltxt_s
    mov edi, ebx ; mov esi, VIS_X+16 ; mov edx, VIS_Y+23 ; mov ecx, (P_IDIM<<8)|F_UI ; call .Ltxt_s
.macro lpbtn x, text
    mov edi, \x ; mov esi, LOOP_Y ; mov edx, LBTN_W ; mov ecx, LOOP_H ; mov r8d, B_BTN ; call .Lbox
    mov edi, \text ; mov esi, \x+LBTN_W/2 ; mov edx, LOOP_Y+16 ; mov ecx, (P_IDIM<<8)|F_LBL|T_CTR ; call .Ltxt_s
.endm
.ifndef PLUG
    /* Looper: what it does now, how far it is, and what can be done next */
    mov ebx, [rip + loop_state]
    mov edi, LOOP_X ; mov esi, LOOP_Y ; mov edx, LOOP_W ; mov ecx, LOOP_H ; mov r8d, B_BTN ; call .Lbox
    lea edi, [rbx + S_LP0] ; mov esi, LOOP_X+LOOP_W/2 ; mov edx, LOOP_Y+16 ; mov ecx, (P_IDIM<<8)|F_LBL|T_CTR ; call .Ltxt_s
    test ebx, ebx ; jnz 1f ; lpbtn LSTOP_X, S_LPOPEN ; jmp .Llp_r
1:  mov edi, S_LPWAIT ; mov r14d, P_IVORY ; cmp ebx, 1 ; je .Llp_t
    lpbtn LUNDO_X, S_LPUNDO
    cmp ebx, 2 ; je 1f ; lpbtn LSAVE_X, S_LPSAVE
1:  cmp ebx, 5 ; je .Llp_n ; lpbtn LSTOP_X, S_STOP
    mov r14d, P_HOT ; mov edi, S_LPNEW ; cmp ebx, 4 ; je .Llp_b ; cmp ebx, 2 ; jne .Llp_n ; mov edi, S_LPDUE ; cmp DWORD PTR [rip + loop_due], 0 ; jne .Llp_t
    mov eax, [rip + loop_pos] ; xor edx, edx ; mov ecx, SAMPLE_RATE ; div ecx ; xor edx, edx ; mov ecx, 60 ; div ecx ; mov [rsp], rax ; mov [rsp+8], rdx
    mov edi, S_LPTIME ; mov rsi, rsp ; call .Lfmt ; jmp .Llp_f
.Llp_n: mov r14d, P_ACC ; mov eax, [rip + loop_layers] ; mov [rsp], rax ; mov edi, S_LPLAY ; mov rsi, rsp ; call .Lfmt ; xor edi, edi
.Llp_b: push rdi ; push rdi
    mov edi, LTXT_X ; mov esi, LOOP_Y+19 ; mov edx, LTXT_W ; mov ecx, 3 ; mov r8d, P_BDR ; call .Lbox
    mov eax, [rip + loop_pos] ; mov ecx, LTXT_W ; mul ecx ; mov ecx, [rip + loop_len] ; test ecx, ecx ; jz 1f ; cmp ebx, 5 ; je 1f ; div ecx ; mov edx, eax ; test eax, eax ; jz 1f
    mov edi, LTXT_X ; mov esi, LOOP_Y+19 ; mov ecx, 3 ; mov r8d, r14d ; call .Lbox
1:  pop rdi ; pop rdi ; mov r14d, P_IVORY ; test edi, edi ; jz .Llp_f
.Llp_t: mov esi, edi ; call .Lui_str ; mov rdi, rax ; jmp .Llp_d
.Llp_f: lea rdi, [rip + ui_tmp]
.Llp_d: mov esi, LTXT_X ; mov edx, LOOP_Y+14 ; mov ecx, r14d ; shl ecx, 8 ; or ecx, F_LBL ; call ui_text_ex
.Llp_r:
.endif

.ifndef PLUG
    /* Metronome: a segment per beat, the one that sounded last is lit */
    mov r8d, B_BTN ; mov r14d, (P_IDIM<<8)|F_LBL|T_CTR ; cmp DWORD PTR [rip + click_on], 0 ; je 1f ; mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_LBL|T_CTR
1:  mov edi, MET_X ; mov esi, MET_Y ; mov edx, MET_W ; mov ecx, MET_H ; call .Lbox
    mov edi, S_MET ; mov esi, MET_X+MET_W/2 ; mov edx, MET_Y+17 ; mov ecx, r14d ; call .Ltxt_s
    mov edi, TEMPO_X ; mov esi, MET_Y ; mov edx, SEC_B ; mov ecx, MET_H ; mov r8d, B_BTN ; call .Lbox
    mov edi, TEMPO_X+SEC_B+2 ; mov esi, MET_Y ; mov edx, TEMPO_W ; mov ecx, MET_H ; mov r8d, B_WELL ; call .Lbox
    mov edi, TEMPO_X+SEC_B+TEMPO_W+4 ; mov esi, MET_Y ; mov edx, SEC_B ; mov ecx, MET_H ; mov r8d, B_BTN ; call .Lbox
    mov edi, TAP_X ; mov esi, MET_Y ; mov edx, TAP_W ; mov ecx, MET_H ; mov r8d, B_BTN ; call .Lbox
    mov edi, BEATS_X ; mov esi, MET_Y ; mov edx, BEATS_W ; mov ecx, MET_H ; mov r8d, B_BTN ; call .Lbox
    mov r14d, (P_IDIM<<8)|F_LBL|T_CTR ; mov ebx, (P_IVORY<<8)|F_LBL|T_CTR ; cmp DWORD PTR [rip + loop_grid], 0 ; je 1f
    mov r14d, (P_FAINT<<8)|F_LBL|T_CTR ; mov ebx, (P_MUTED<<8)|F_LBL|T_CTR                  /* the loop holds the tempo */
1:  mov edi, S_LT ; mov esi, TEMPO_X+SEC_B/2 ; mov edx, MET_Y+17 ; mov ecx, r14d ; call .Ltxt_s
    mov edi, S_GT ; mov esi, TEMPO_X+SEC_B+TEMPO_W+4+SEC_B/2 ; mov edx, MET_Y+17 ; mov ecx, r14d ; call .Ltxt_s
    mov edi, S_TAP ; mov esi, TAP_X+TAP_W/2 ; mov edx, MET_Y+17 ; mov ecx, r14d ; call .Ltxt_s
    mov eax, [rip + click_bar] ; mov [rsp], rax ; mov edi, S_BEATS ; mov rsi, rsp ; call .Lfmt ; mov esi, BEATS_X+BEATS_W/2 ; mov edx, MET_Y+17 ; mov ecx, r14d ; call .Ltxt_t
    mov eax, [rip + click_bpm] ; mov [rsp], rax ; mov edi, S_BPM ; mov rsi, rsp ; call .Lfmt ; mov esi, TEMPO_X+SEC_B+2+TEMPO_W/2 ; mov edx, MET_Y+17 ; mov ecx, ebx ; call .Ltxt_t
    xor ebx, ebx ; mov eax, BEATS_X+BEATS_W-MET_X+4 ; xor edx, edx ; div DWORD PTR [rip + click_bar] ; mov r14d, eax
1:  mov r8d, P_BDR ; cmp DWORD PTR [rip + click_on], 0 ; je 2f ; cmp ebx, [rip + click_beat] ; jne 2f ; mov r8d, P_ACC ; test ebx, ebx ; jnz 2f ; mov r8d, P_IVORY
2:  mov edi, ebx ; imul edi, r14d ; add edi, MET_X ; mov esi, MET_Y+MET_H+7 ; lea edx, [r14 - 4] ; mov ecx, 4 ; call .Lbox
    inc ebx ; cmp ebx, [rip + click_bar] ; jb 1b
.else
    movzx esi, BYTE PTR [rbp + US_CURPR + PR_ENGINE] ; and esi, 7 ; add esi, SP_ENG ; call .Lui_str ; mov [rsp], rax
    movzx esi, BYTE PTR [rbp + US_CURPR + PR_FTYPE] ; cmp esi, 4 ; jbe .Lt_f ; xor esi, esi
.Lt_f: add esi, SP_FLT ; call .Lui_str ; mov [rsp+8], rax
    mov r14d, (PR_SHIMMER<<16)|(PR_DELAY<<8)|PR_REVERB ; xor ebx, ebx
.Ltl_2: mov eax, r14d ; and eax, 255 ; mov al, [rbp + US_CURPR + rax] ; mov ecx, 100 ; call .Lscl8 ; mov [rsp+16+rbx*8], rax
    shr r14d, 8 ; inc ebx ; cmp ebx, 3 ; jb .Ltl_2
    mov edi, S_FTEL ; mov rsi, rsp ; call .Lfmt ; mov esi, 514 ; mov edx, 416 ; mov ecx, (P_IDIM<<8)|F_LBL|T_CLIP ; mov r9d, 908 ; call .Ltxt_t
.endif

    /* Effective macros + voicing notes */
    xor ebx, ebx
.Lfp_m:
    movzx r9d, BYTE PTR [rbp + US_CURPR + PR_M_WARMTH + rbx]
    movsx eax, BYTE PTR [r12 + UI_MACROS + rbx] ; imul eax, eax, 255 ; cdq ; mov ecx, 100 ; idiv ecx
    add eax, r9d ; xor ecx, ecx ; mov edx, 255 ; call io_clamp
    mov [rbp + US_EFFM + rbx], al ; inc ebx ; cmp ebx, 8 ; jb .Lfp_m
    mov edi, [r12 + UI_NOTE] ; mov esi, [r12 + UI_VOICING] ; mov edx, [r12 + UI_CATEGORY]
    lea rcx, [rbp + US_VNOTES] ; call dsp_voicing_notes ; mov [rbp + US_VCNT], eax

    /* 4. Sidebar: 16 feels, each with its own colour */
    xor ebx, ebx
.Ld_sb:
    imul r15d, ebx, CAT_PITCH ; add r15d, CAT_Y ; mov eax, ebx ; call .Laccent
    mov DWORD PTR [rsp+4], (((P_SEC<<8)|F_UI)<<16) | ((P_FAINT<<8)|F_LBL)
    cmp ebx, [r12 + UI_CATEGORY] ; jne .Ld_sbi
    mov edi, CAT_X ; mov esi, r15d ; mov edx, CAT_W ; mov ecx, CAT_H ; mov r8d, B_SEL ; call .Lbox
    mov DWORD PTR [rsp+4], (((P_IVORY<<8)|F_UI)<<16) | ((P_ACC<<8)|F_LBL)
.Ld_sbi:
    mov edi, CAT_X+3 ; lea esi, [r15+8] ; mov edx, 3 ; mov ecx, CAT_H-16 ; mov r8d, P_ACC ; call .Lbox
    lea edi, [rbx+1] ; mov esi, CAT_X+16 ; lea edx, [r15+21] ; movzx ecx, WORD PTR [rsp+4] ; call .Ltxt_u2
    mov edi, ebx ; call preset_category_name ; mov rdi, rax ; mov esi, CAT_X+42 ; lea edx, [r15+21] ; movzx ecx, WORD PTR [rsp+6] ; call ui_text_ex
    inc ebx ; cmp ebx, CATEGORY_COUNT ; jb .Ld_sb
    /* 8 sound slots, coloured by the feel of the saved cue */
    xor ebx, ebx
.Ld_ul:
    mov eax, ebx ; and eax, 3 ; imul r14d, eax, SLOT_PX ; add r14d, CAT_X
    mov eax, ebx ; shr eax, 2 ; imul r15d, eax, SLOT_PY ; add r15d, SLOT_Y
    mov eax, ebx ; shl eax, 4 ; lea rcx, [rip + perf_slots] ; mov eax, [rcx + rax]
    mov r8d, B_WELL ; mov DWORD PTR [rsp+4], (P_FAINT<<8)|F_LBL|T_CTR ; dec eax ; cmp eax, PRESET_COUNT ; jae .Ld_ue
    shr eax, 8 ; call .Laccent ; mov r8d, B_SEL ; mov DWORD PTR [rsp+4], (P_IVORY<<8)|F_LBL|T_CTR
    push r8 ; push r8 ; mov eax, ebx ; call perf_slot_is ; pop r8 ; pop r8 ; jne .Ld_ue      /* the one that sounds now is filled in */
    mov r8d, BX_CH|P_ACC ; mov DWORD PTR [rsp+4], (P_DARK<<8)|F_LBL|T_CTR
.Ld_ue: mov edi, r14d ; mov esi, r15d ; mov edx, SLOT_W ; mov ecx, SLOT_H ; call .Lbox
    lea eax, [rbx + 2] ; mov [rsp+8], rax ; mov edi, S_FSLOT ; lea rsi, [rsp+8] ; call .Lfmt
    lea esi, [r14 + SLOT_W/2] ; lea edx, [r15 + 17] ; mov ecx, [rsp+4] ; call .Ltxt_t
    inc ebx ; cmp ebx, 8 ; jb .Ld_ul
    mov eax, [r12 + UI_CATEGORY] ; call .Laccent

    /* 5. Oscilloscope + stereo meter + ADSR/filter bars */
    mov eax, [rbp + US_ACC] ; mov [rbp + US_COL], eax ; mov eax, [rip + .Lf_srad] ; mov [rbp + US_RAD], eax
    xor ebx, ebx
.Ld_wl:
    imul r14d, ebx, 73 ; add r14d, (SCOPE_X+2)<<4
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; je .Ld_wp
    mov eax, ebx ; lea r8, [rip + ui_scope] ; movsx eax, WORD PTR [r8 + rax*2] ; jmp .Ld_wy
.Ld_wp:
    mov eax, ebx ; call .Lisin ; mov r15d, eax
    movzx ecx, BYTE PTR [rbp + US_CURPR + PR_WAVE1] ; and ecx, 3 ; add ecx, 4 ; add ecx, ecx
    mov eax, ebx ; imul eax, ecx ; mov ecx, [r12 + UI_TICK] ; shl ecx, 4 ; add eax, ecx
    call .Lisin ; imul eax, r15d ; sar eax, 3
.Ld_wy:
    imul eax, eax, 1024 ; sar eax, 15 ; mov r15d, (SCOPE_Y+SCOPE_H/2)<<4 ; sub r15d, eax
    cvtsi2ss xmm1, r14d ; cvtsi2ss xmm2, r15d ; unpcklps xmm1, xmm2
    movss xmm2, [rip + .Lf_16th] ; shufps xmm2, xmm2, 0 ; mulps xmm1, xmm2
    movq xmm0, QWORD PTR [rsp] ; movq QWORD PTR [rsp], xmm1
    test ebx, ebx ; jz .Ld_w0 ; call .Laa
.Ld_w0: inc ebx ; cmp ebx, 127 ; jb .Ld_wl

    /* Level: bars fall slowly, the line and the number hold the highest peak; red past -1 dB, above the synth's own limiter */
    mov ebx, S_LR ; mov r15d, (P_MUTED<<8)|F_LBL|T_CTR
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; jne .Ld_mp ; mov QWORD PTR [rip + ui_lvl], 0 ; mov QWORD PTR [rip + ui_pk], 0 ; jmp .Ld_mt
.Ld_mp:
    xor r14d, r14d
.Ld_mc:
    lea r8, [rip + ui_lvl] ; movss xmm0, [r8 + r14*4] ; call .Lmpx ; jle .Ld_mn
    mov r8d, P_ACC ; cmp ecx, 130 ; jl .Ld_mb ; mov r8d, P_HOT
.Ld_mb: imul edi, r14d, 14 ; add edi, METER_X+4 ; mov esi, METER_Y+136 ; sub esi, ecx
    mov edx, 12 ; call .Lbox
.Ld_mn: inc r14d ; cmp r14d, 2 ; jb .Ld_mc
    mov ebx, S_SILENT ; movss xmm0, [rip + ui_pk] ; call .Lmpx ; jle .Ld_mt
    cmp ecx, 130 ; jl .Ld_mh ; mov r15d, (P_HOT<<8)|F_LBL|T_CTR
.Ld_mh: mov edi, METER_X+4 ; mov esi, METER_Y+136 ; sub esi, ecx ; mov edx, 26 ; mov ecx, 2 ; mov r8d, P_IVORY ; call .Lbox
    movss xmm0, [rip + ui_pk] ; call .Llog2 ; mulss xmm0, [rip + .Lf_db] ; roundss xmm0, xmm0, 2 ; cvttss2si eax, xmm0      /* 0 only at full scale */
    mov ebx, S_CLIP ; test eax, eax ; jle .Ld_mt
    mov [rsp+16], rax ; mov edi, S_FDB ; lea rsi, [rsp+16] ; call .Lfmt ; lea rdi, [rip + ui_tmp] ; jmp .Ld_mu
.Ld_mt: mov esi, ebx ; call .Lui_str ; mov rdi, rax
.Ld_mu: mov esi, METER_X+METER_W/2 ; mov edx, VIS_Y+23 ; mov ecx, r15d ; call ui_text_ex

.ifndef PLUG
    /* Arpeggiator, where the plugin draws the envelope and filter */
    mov r8d, B_BTN ; mov r14d, (P_IDIM<<8)|F_LBL|T_CTR ; mov ebx, (P_FAINT<<8)|F_LBL|T_CTR ; cmp DWORD PTR [rip + arp_mode], 0 ; je 1f
    mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_LBL|T_CTR ; mov ebx, (P_IVORY<<8)|F_LBL|T_CTR
1:  mov edi, ARP_X ; mov esi, MET_Y ; mov edx, ARP_W ; mov ecx, MET_H ; call .Lbox
    mov edi, [rip + arp_mode] ; add edi, S_ARP0 ; mov esi, ARP_X+ARP_W/2 ; mov edx, MET_Y+17 ; mov ecx, r14d ; call .Ltxt_s
    mov edi, ADIV_X ; mov esi, MET_Y ; mov edx, ADIV_W ; mov ecx, MET_H ; mov r8d, B_BTN ; call .Lbox
    mov eax, [rip + arp_div] ; mov [rsp], rax ; mov edi, S_ADIV ; mov rsi, rsp ; call .Lfmt ; mov esi, ADIV_X+ADIV_W/2 ; mov edx, MET_Y+17 ; mov ecx, ebx ; call .Ltxt_t
    mov edi, AOCT_X ; mov esi, MET_Y ; mov edx, AOCT_W ; mov ecx, MET_H ; mov r8d, B_BTN ; call .Lbox
    mov eax, [rip + arp_oct] ; inc eax ; mov [rsp], rax ; mov edi, S_AOCT ; mov rsi, rsp ; call .Lfmt ; mov esi, AOCT_X+AOCT_W/2 ; mov edx, MET_Y+17 ; mov ecx, ebx ; call .Ltxt_t
    /* Loop layers: lit while heard, dim while muted */
    xor ebx, ebx
.Ld_lm: cmp ebx, [rip + loop_layers] ; jae .Ld_lme
    mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_LBL|T_CTR ; bt DWORD PTR [rip + loop_muted], ebx ; jnc 1f ; mov r8d, B_BTN ; mov r14d, (P_FAINT<<8)|F_LBL|T_CTR
1:  imul edi, ebx, LMUTE_DX ; add edi, LMUTE_X ; mov esi, SCOPE_Y+6 ; mov edx, LMUTE_W ; mov ecx, 18 ; call .Lbox
    lea eax, [rbx + 1] ; mov [rsp], rax ; mov edi, S_UNUM ; mov rsi, rsp ; call .Lfmt ; imul esi, ebx, LMUTE_DX ; add esi, LMUTE_X+LMUTE_W/2 ; mov edx, SCOPE_Y+20 ; mov ecx, r14d ; call .Ltxt_t
    inc ebx ; jmp .Ld_lm
.Ld_lme:
.else
    xor ebx, ebx
.Ld_mb2:
    lea r8, [rip + .Lmini_par] ; movzx eax, BYTE PTR [r8 + rbx] ; mov al, [rbp + US_CURPR + rax]
    mov ecx, 22 ; call .Lscl8 ; add eax, 2 ; mov ecx, eax
    lea r8, [rip + .Lmini_x] ; movzx edi, WORD PTR [r8 + rbx*2] ; mov esi, 431 ; sub esi, ecx
    mov edx, 14 ; mov r8d, P_ACC ; call .Lbox
    inc ebx ; cmp ebx, 6 ; jb .Ld_mb2
.endif

    /* 6. Macro faders: accent fill = live value, tick = the preset's own value */
    xor ebx, ebx
.Ld_kl:
    imul r15d, ebx, KNOB_DX ; add r15d, KNOB_X0
    cmp ebx, [r12 + UI_LAST_KNOB] ; jne .Ld_kf
    lea edi, [r15-KNOB_CELL_W/2] ; mov esi, KNOB_CELL_Y ; mov edx, KNOB_CELL_W ; mov ecx, KNOB_CELL_H ; mov r8d, B_SEL ; call .Lbox
.Ld_kf:
    lea edi, [r15-7] ; mov esi, FADER_Y ; mov edx, 14 ; mov ecx, FADER_H ; mov r8d, B_WELL ; call .Lbox
    mov al, [rbp + US_EFFM + rbx] ; mov ecx, 90 ; call .Lscl8 ; mov r14d, eax
    lea edi, [r15-5] ; mov esi, FADER_Y+FADER_H-2 ; sub esi, r14d ; mov edx, 10 ; mov ecx, r14d ; mov r8d, P_ACC ; call .Lbox
    mov al, [rbp + US_CURPR + PR_M_WARMTH + rbx] ; mov ecx, 90 ; call .Lscl8
    lea edi, [r15+11] ; mov esi, FADER_Y+FADER_H-2 ; sub esi, eax ; mov edx, 6 ; mov ecx, 2 ; mov r8d, P_FAINT ; call .Lbox
    lea edi, [r15-13] ; mov esi, FADER_Y+FADER_H-6 ; sub esi, r14d ; mov edx, 26 ; mov ecx, 8 ; mov r8d, BX_CH|(P_DARK<<5)|P_IVORY ; call .Lbox
    lea edi, [rbx + SP_KNOBS] ; mov esi, r15d ; mov edx, 616 ; mov ecx, (P_MUTED<<8)|F_LBL|T_CTR ; call .Ltxt_s
    movzx edi, BYTE PTR [rbp + US_EFFM + rbx] ; imul edi, edi, 99 ; add edi, 127 ; shr edi, 8
    mov ecx, (P_IVORY<<8)|F_VAL|T_CTR ; cmp BYTE PTR [r12 + UI_MACROS + rbx], 0 ; je .Ld_kv ; mov ecx, (P_ACC<<8)|F_VAL|T_CTR
.Ld_kv: mov esi, r15d ; mov edx, 636 ; call .Ltxt_u2
    inc ebx ; cmp ebx, 8 ; jb .Ld_kl

    /* second sound */
    mov edi, S_SEC ; mov ecx, (P_MUTED<<8)|F_LBL|T_CTR ; mov eax, [rip + perf_second] ; test eax, eax ; jz .Ld_se
    lea edi, [rax + SP_TEX - 1] ; mov ecx, (P_ACC<<8)|F_LBL|T_CTR
.Ld_se: mov esi, SEC_X+SEC_B+2+SEC_W/2 ; mov edx, RESET_Y+18 ; call .Ltxt_s
    cmp DWORD PTR [rip + perf_second], 0 ; je .Ld_sx
    mov edi, SPL_X ; mov esi, RESET_Y ; mov edx, SEC_B ; mov ecx, SEC_H ; mov r8d, B_BTN ; call .Lbox
    mov edi, SPL_X+SEC_B+2 ; mov esi, RESET_Y ; mov edx, SPL_W ; mov ecx, SEC_H ; mov r8d, B_WELL ; call .Lbox
    mov edi, SPL_X+SEC_B+SPL_W+4 ; mov esi, RESET_Y ; mov edx, SEC_B ; mov ecx, SEC_H ; mov r8d, B_BTN ; call .Lbox
    mov edi, S_LT ; mov esi, SPL_X+SEC_B/2 ; mov edx, RESET_Y+18 ; mov ecx, (P_IDIM<<8)|F_UI|T_CTR ; call .Ltxt_s
    mov edi, S_GT ; mov esi, SPL_X+SEC_B+SPL_W+4+SEC_B/2 ; mov edx, RESET_Y+18 ; mov ecx, (P_IDIM<<8)|F_UI|T_CTR ; call .Ltxt_s
    mov eax, [rip + perf_split] ; mov esi, S_ALLKEYS ; test eax, eax ; jz .Ld_sa
    mov ecx, 12 ; cmp eax, ecx ; cmovb eax, ecx ; call .Ldiv_u ; dec eax ; mov [rsp+8], rax ; lea esi, [rdx + S_NOTE0] ; call .Lui_str ; mov [rsp], rax
    mov edi, S_BELOW ; mov rsi, rsp ; call .Lfmt ; lea rdi, [rip + ui_tmp] ; jmp .Ld_sb2
.Ld_sa: call .Lui_str ; mov rdi, rax
.Ld_sb2: mov esi, SPL_X+SEC_B+2+SPL_W/2 ; mov edx, RESET_Y+18 ; mov ecx, (P_IVORY<<8)|F_LBL|T_CTR ; call ui_text_ex
    mov edi, LEV_X-2 ; mov esi, RESET_Y+9 ; mov edx, LEV_W+4 ; mov ecx, 8 ; mov r8d, B_WELL ; call .Lbox
    imul eax, [rip + perf_level], LEV_W ; mov ecx, 100 ; call .Ldiv_u ; mov ebx, eax
    mov edi, LEV_X ; mov esi, RESET_Y+11 ; mov edx, ebx ; mov ecx, 4 ; mov r8d, P_ACC ; call .Lbox
    lea edi, [rbx + LEV_X-4] ; mov esi, RESET_Y+4 ; mov edx, 8 ; mov ecx, 18 ; mov r8d, BX_CH|(P_DARK<<5)|P_IVORY ; call .Lbox
.Ld_sx:

    /* 7. Search box, sound filter, cue cards, scrollbar */
    mov r8d, B_WELL ; cmp BYTE PTR [rip + ui_smode], 0 ; je .Ld_f0 ; mov r8d, BX_CH|(P_ACC<<5)|P_WELL
.Ld_f0: mov edi, FIND_X ; mov esi, FIND_Y ; mov edx, FIND_W ; mov ecx, FIND_H ; call .Lbox
    lea rdi, [rip + ui_query] ; mov esi, FIND_X+12 ; mov edx, FIND_Y+20 ; mov ecx, (P_IVORY<<8)|F_UI ; call ui_text_ex
    cmp BYTE PTR [rip + ui_smode], 0 ; je .Ld_f1
    lea edi, [rax+2] ; mov esi, FIND_Y+7 ; mov edx, 2 ; mov ecx, 16 ; mov r8d, P_ACC ; call .Lbox ; jmp .Ld_f2
.Ld_f1: cmp DWORD PTR [rip + ui_qlen], 0 ; jne .Ld_f2
    mov edi, S_FIND ; mov esi, FIND_X+12 ; mov edx, FIND_Y+20 ; mov ecx, (P_FAINT<<8)|F_UI ; call .Ltxt_s
.ifndef PLUG
    movzx eax, BYTE PTR [rip + ui_kcap + 61] ; mov [rip + ui_tmp], ax ; mov esi, FIND_X+FIND_W-18 ; mov edx, FIND_Y+20 ; mov ecx, (P_FAINT<<8)|F_UI ; call .Ltxt_t
.endif
.Ld_f2:
    mov ebx, 2
.Ld_vb: /* favourites and similar buttons, lit while their list is shown */
    mov r8d, B_BTN ; mov r14d, (P_IDIM<<8)|F_LBL|T_CTR ; cmp [rip + ui_view], bl ; jne .Ld_v0 ; mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_LBL|T_CTR
.Ld_v0: mov edi, VSIM_X ; mov edx, VSIM_W ; cmp ebx, 2 ; je .Ld_v1 ; mov edi, VFAV_X ; mov edx, VFAV_W
.Ld_v1: mov esi, edx ; shr esi, 1 ; add esi, edi ; push rsi ; mov esi, FIND_Y ; mov ecx, FIND_H ; call .Lbox ; pop rsi
    lea edi, [rbx + S_STAR - 1] ; mov edx, FIND_Y+20 ; mov ecx, r14d ; call .Ltxt_s ; dec ebx ; jnz .Ld_vb
    mov edi, [r12 + UI_TEX_FILTER] ; mov ecx, (P_ACC<<8)|F_LBL|T_CTR ; add edi, SP_TEX ; cmp edi, SP_TEX ; jge .Ld_f3
    mov edi, S_ALLTEX ; mov ecx, (P_IDIM<<8)|F_LBL|T_CTR
.Ld_f3: mov esi, (FILT_L+FILT_R+FILT_B)/2 ; mov edx, FILT_Y+17 ; call .Ltxt_s
    call .Lpos ; inc eax ; mov [rsp], rax ; mov eax, [rip + ui_count] ; mov [rsp+8], rax
    mov edi, S_FCNT ; mov rsi, rsp ; call .Lfmt ; mov esi, 1203 ; mov edx, FILT_Y+17 ; mov ecx, (P_ACC<<8)|F_LBL|T_CTR ; call .Ltxt_t

    cmp DWORD PTR [rip + ui_count], 0 ; jne .Ld_c0
    mov ebx, S_NONE1 ; mov eax, [rip + ui_qlen] ; test eax, eax ; jnz .Ld_nf ; cmp DWORD PTR [r12 + UI_TEX_FILTER], 0 ; jge .Ld_nf ; mov ebx, S_NOFAV1
.Ld_nf: mov edi, ebx ; mov esi, CUE_X+CUE_W/2 ; mov edx, 340 ; mov ecx, (P_IDIM<<8)|F_CUE|T_CTR ; call .Ltxt_s
    lea edi, [rbx + 1] ; mov esi, CUE_X+CUE_W/2 ; mov edx, 366 ; mov ecx, (P_MUTED<<8)|F_UI|T_CTR ; call .Ltxt_s
.Ld_c0:
    xor ebx, ebx
.Ld_c1:
    mov eax, [r12 + UI_LIST_SCROLL] ; add eax, ebx ; cmp eax, [rip + ui_count] ; jae .Ld_c9
    lea rcx, [rip + ui_list] ; movzx r14d, WORD PTR [rcx + rax*2]
    imul r15d, ebx, CUE_ROW_PITCH ; add r15d, CUE_ROW_Y ; mov eax, r14d ; shr eax, 8 ; call .Laccent
    mov edi, r14d ; call preset_get ; mov [rsp+8], rax
    mov r8d, BX_CH|(P_BDR<<5)|P_WELL ; mov DWORD PTR [rsp], (((P_MUTED<<8)|F_LBL|T_CLIP)<<16) | ((P_IDIM<<8)|F_CUE|T_CLIP)
    cmp r14d, [r12 + UI_CUR_PRESET] ; jne .Ld_ci
    mov r8d, B_SEL ; mov DWORD PTR [rsp], (((P_ACC<<8)|F_LBL|T_CLIP)<<16) | ((P_IVORY<<8)|F_CUE|T_CLIP)
.Ld_ci: mov edi, CUE_ROW_X ; mov esi, r15d ; mov edx, CUE_ROW_W ; mov ecx, CUE_ROW_H ; call .Lbox
    mov edi, CUE_ROW_X+3 ; lea esi, [r15+10] ; mov edx, 3 ; mov ecx, CUE_ROW_H-20 ; mov r8d, P_ACC ; call .Lbox
    mov ecx, (P_FAINT<<8)|F_LBL|T_CTR ; lea rax, [rip + perf_favs] ; bt DWORD PTR [rax], r14d ; jnc .Ld_cs ; mov ecx, (P_GOLD<<8)|F_CUE|T_CTR
.Ld_cs: mov edi, S_STAR ; mov esi, STAR_X+STAR_S/2 ; lea edx, [r15+22] ; call .Ltxt_s
    mov rdi, [rsp+8] ; lea rsi, [rip + ui_tmp2] ; call preset_build_name
    mov eax, r14d ; and eax, 255 ; inc eax ; mov [rsp+16], rax ; lea rax, [rip + ui_tmp2] ; mov [rsp+24], rax
    mov edi, S_FCUE ; lea rsi, [rsp+16] ; call .Lfmt
    lea edx, [r15+24] ; movzx ecx, WORD PTR [rsp] ; mov esi, CUE_ROW_X+14 ; mov r9d, STAR_X ; call .Ltxt_t
    mov rdi, [rsp+8] ; lea rsi, [rip + ui_tmp] ; lea rax, [rip + preset_build_texture]
    cmp DWORD PTR [r12 + UI_TEX_FILTER], 0 ; jl .Ld_ct ; lea rax, [rip + preset_build_scene]   /* one sound: scenes tell cues apart */
.Ld_ct: call rax
    lea edx, [r15+45] ; movzx ecx, WORD PTR [rsp+2] ; call .Lcue_t
    inc ebx ; cmp ebx, 8 ; jb .Ld_c1
.Ld_c9:
    mov eax, [r12 + UI_CATEGORY] ; call .Laccent
    mov ecx, [rip + ui_count] ; sub ecx, 8 ; jle .Ld_ns
    push rcx ; mov edi, BAR_X ; mov esi, CUE_ROW_Y ; mov edx, BAR_W ; mov ecx, BAR_H ; mov r8d, B_WELL ; call .Lbox ; pop rcx
    imul eax, [r12 + UI_LIST_SCROLL], BAR_H-BAR_THUMB ; call .Ldiv_u
    lea esi, [rax + CUE_ROW_Y] ; mov edi, BAR_X+1 ; mov edx, BAR_W-2 ; mov ecx, BAR_THUMB ; mov r8d, BX_CH|P_ACC ; call .Lbox
.Ld_ns:

    /* 8. MIDI state, octave, voicing buttons, 2-octave keyboard with computer-key letters */
.ifndef PLUG
    mov edi, S_NOMIDI ; mov ecx, (P_FAINT<<8)|F_LBL ; cmp DWORD PTR [rip + perf_midi_fd1], 0 ; je .Ld_mi ; mov edi, S_MIDI ; mov ecx, (P_OK<<8)|F_LBL
.Ld_mi: /* a pedal that is down takes the MIDI line: the player hears it and should see why */
    mov eax, S_SUS ; cmp DWORD PTR [rip + perf_soft], 0 ; je 1f ; mov eax, S_SOFT ; cmp DWORD PTR [rip + perf_pedal], 0 ; je 2f ; mov eax, S_SUSSOFT ; jmp 2f
1:  cmp DWORD PTR [rip + perf_pedal], 0 ; je 3f
2:  mov edi, eax ; mov ecx, (P_ACC<<8)|F_LBL
3: mov esi, 424 ; mov edx, 685 ; call .Ltxt_s
.endif
    mov r8d, B_BTN ; mov r14d, (P_IDIM<<8)|F_UI|T_CTR ; cmp DWORD PTR [rip + perf_drums], 0 ; je .Ld_dr ; mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_UI|T_CTR
.Ld_dr: mov edi, DRUM_X ; mov esi, OCT_Y ; mov edx, DRUM_W ; mov ecx, OCT_S ; call .Lbox
    mov edi, S_DRUMS ; mov esi, DRUM_X+DRUM_W/2 ; mov edx, OCT_Y+20 ; mov ecx, r14d ; call .Ltxt_s
    mov edi, [r12 + UI_OCTAVE] ; mov esi, OCT_TX ; mov edx, OCT_Y+20 ; mov ecx, (P_IVORY<<8)|F_VAL|T_CTR ; call .Ltxt_u2
    xor ebx, ebx
.Ld_vl:
    imul r15d, ebx, VOICE_PITCH ; add r15d, VOICE_X0
    mov r8d, B_BTN ; mov DWORD PTR [rsp], (P_IDIM<<8)|F_LBL|T_CTR
    cmp ebx, [r12 + UI_VOICING] ; jne .Ld_vd
    mov r8d, BX_CH|P_ACC ; mov DWORD PTR [rsp], (P_DARK<<8)|F_LBL|T_CTR
.Ld_vd:
    mov edi, r15d ; mov esi, VOICE_Y ; mov edx, VOICE_W ; mov ecx, VOICE_H ; call .Lbox
    lea edi, [rbx + SP_VOICE] ; lea esi, [r15 + VOICE_W/2] ; mov edx, VOICE_Y+20 ; mov ecx, [rsp] ; call .Ltxt_s
    inc ebx ; cmp ebx, 4 ; jb .Ld_vl

    xor ebx, ebx
.Ld_wk:
    mov eax, ebx ; mov ecx, 7 ; call .Ldiv_u ; mov [rsp], eax ; mov [rsp+4], edx
    lea r8, [rip + .Ls_white_semi] ; movzx esi, BYTE PTR [r8 + rdx] ; call .Lkey_midi ; mov [rsp+24], eax ; call .Lnote_act
    imul r15d, ebx, KEY_W ; add r15d, KEY_X0
    cmp DWORD PTR [rip + perf_second], 0 ; je .Ld_wp2 ; mov ecx, [rip + perf_split] ; cmp [rsp+24], ecx ; jae .Ld_wp2      /* the second sound's side */
    mov [rsp+32], eax ; mov edi, r15d ; mov esi, KEY_Y0-3 ; mov edx, KEY_W ; mov ecx, 3 ; mov r8d, P_ACC ; call .Lbox ; mov eax, [rsp+32]
.Ld_wp2:
    mov r8d, BX_CH|(P_BDR<<5)|P_IVORY ; test eax, eax ; jz .Ld_wd ; mov r8d, BX_CH|(P_BDR<<5)|P_ACC
.Ld_wd:
    mov edi, r15d ; mov esi, KEY_Y0 ; mov edx, KEY_W-2 ; mov ecx, KEY_H ; call .Lbox
.ifdef PLUG
    jmp .Ld_wc
.endif
    cmp ebx, 8 ; jae .Ld_wc
    lea r8, [rip + .Lkeycap_w] ; movzx eax, BYTE PTR [r8 + rbx] ; lea r8, [rip + ui_kcap] ; movzx eax, BYTE PTR [r8 + rax] ; mov [rip + ui_tmp], ax
    lea esi, [r15+KEY_W/2-1] ; mov edx, KEY_Y0+KEY_H-10 ; mov ecx, (P_DARK<<8)|F_LBL|T_CTR ; call .Ltxt_t
.Ld_wc:
    mov edi, [rsp+24] ; call .Ldrum_nm ; jc .Ld_wo
    lea esi, [r15+KEY_W/2-1] ; mov edx, KEY_Y0+KEY_H-26 ; mov ecx, (P_DARK<<8)|F_LBL|T_CTR ; call ui_text_ex
.Ld_wo: cmp DWORD PTR [rip + perf_drums], 0 ; jne .Ld_wkn
    cmp DWORD PTR [rsp+4], 0 ; jne .Ld_wkn
    mov eax, [r12 + UI_OCTAVE] ; add eax, [rsp] ; mov [rsp+16], rax ; mov edi, S_FKEY ; lea rsi, [rsp+16] ; call .Lfmt
    lea esi, [r15+KEY_W/2-1] ; mov edx, KEY_Y0+KEY_H-26 ; mov ecx, (P_DARK<<8)|F_VAL|T_CTR ; call .Ltxt_t
.Ld_wkn: inc ebx ; cmp ebx, 14 ; jb .Ld_wk

    xor ebx, ebx
.Ld_bk:
    call .Lbk_geom ; mov [rsp+24], eax ; call .Lnote_act
    mov r8d, BX_CH|(P_BDRHI<<5)|P_INK2 ; mov DWORD PTR [rsp], (P_MUTED<<8)|F_LBL|T_CTR
    test eax, eax ; jz .Ld_bd ; mov r8d, BX_CH|(P_IVORY<<5)|P_ACC ; mov DWORD PTR [rsp], (P_DARK<<8)|F_LBL|T_CTR
.Ld_bd: mov edi, r15d ; mov esi, KEY_Y0 ; mov edx, BLACK_W ; mov ecx, BLACK_H ; call .Lbox
    mov edi, [rsp+24] ; call .Ldrum_nm ; jc .Ld_bo
    lea esi, [r15+BLACK_W/2] ; mov edx, KEY_Y0+BLACK_H-27 ; mov ecx, [rsp] ; call ui_text_ex
.Ld_bo:
.ifdef PLUG
    jmp .Ld_bn
.endif
    cmp ebx, 5 ; jae .Ld_bn
    lea r8, [rip + .Lkeycap_b] ; movzx eax, BYTE PTR [r8 + rbx] ; lea r8, [rip + ui_kcap] ; movzx eax, BYTE PTR [r8 + rax] ; mov [rip + ui_tmp], ax
    lea esi, [r15+BLACK_W/2] ; mov edx, KEY_Y0+BLACK_H-9 ; mov ecx, [rsp] ; call .Ltxt_t
.Ld_bn: inc ebx ; cmp ebx, 10 ; jb .Ld_bk

    /* 9. Hover outline, then the shortcut sheet on top */
    cmp BYTE PTR [rip + ui_help], 0 ; jne .Ld_hp
.Ld_ho:
    lea r8, [rip + ui_hov] ; movzx r15d, WORD PTR [r8+6] ; test r15d, r15d ; jz .Ld_end
    movzx ebx, WORD PTR [r8] ; movzx r13d, WORD PTR [r8+2] ; movzx r14d, WORD PTR [r8+4] ; mov r8d, P_IDIM ; call .Lframe
    /* and, once the pointer has rested there, a label that says what the control does */
    cmp BYTE PTR [rip + ui_tip], 1 ; jne .Ld_end
    movzx eax, BYTE PTR [rip + ui_hact] ; movzx ebx, BYTE PTR [rip + ui_hidx] ; dec eax ; mov edi, ebx ; cmp eax, 7 ; je .Ld_hf
    cmp eax, 22 ; je .Ld_hk ; lea esi, [rbx + SP_KHINT] ; cmp eax, 9 ; je .Ld_ht ; lea esi, [rbx + SP_VHINT] ; cmp eax, 10 ; je .Ld_ht
    cmp eax, N_HINT ; jae .Ld_end ; lea rcx, [rip + .Lhints] ; movzx esi, WORD PTR [rcx + rax*2] ; test esi, esi ; jz .Ld_end
    cmp eax, 39 ; jne .Ld_ht ; cmp DWORD PTR [rip + loop_state], 0 ; jne .Ld_ht ; mov esi, S_JLPO
.Ld_ht: call .Lui_str ; mov r15, rax ; jmp .Ld_hs
.Ld_hf: call preset_category_sub ; mov r15, rax ; jmp .Ld_hs
.Ld_hk:
    lea eax, [rbx + 2] ; mov [rsp], rax ; shl ebx, 4 ; lea rcx, [rip + perf_slots] ; mov edi, [rcx + rbx] ; mov ebx, S_HEMPTY
    dec edi ; cmp edi, PRESET_COUNT ; jae .Ld_he
    call preset_get ; mov rdi, rax ; lea rsi, [rip + ui_tmp2] ; mov [rsp+8], rsi ; call preset_build_name ; mov ebx, S_HFULL
.Ld_he: mov edi, ebx ; mov rsi, rsp ; call .Lfmt ; lea r15, [rip + ui_tmp]
.Ld_hs:
    mov rdi, r15 ; xor esi, esi ; xor edx, edx ; mov ecx, F_LBL|T_SIZE ; call ui_text_ex ; lea r14d, [rax + 20]
    lea r8, [rip + ui_hov] ; movzx ebx, WORD PTR [r8] ; mov eax, UI_WIDTH-8 ; sub eax, r14d ; cmp ebx, eax ; cmovg ebx, eax
    movzx eax, WORD PTR [r8+2] ; movzx r13d, WORD PTR [r8+6] ; lea r13d, [r13 + rax + 5] ; cmp r13d, UI_HEIGHT-30 ; jle 1f ; lea r13d, [rax - 31]
1:  cmp BYTE PTR [rip + ui_hact], 8 ; jne 1f ; movzx ebx, WORD PTR [r8] ; movzx ecx, WORD PTR [r8+4] ; lea ebx, [rbx + rcx + 5] ; lea r13d, [rax + 1]     /* a feel: beside it, not over the next one */
1:  mov edi, ebx ; mov esi, r13d ; mov edx, r14d ; mov ecx, 26 ; mov r8d, BX_CH|(P_ACC<<5)|P_PAN ; call .Lbox
    mov rdi, r15 ; lea esi, [rbx + 10] ; lea edx, [r13 + 18] ; mov ecx, (P_IVORY<<8)|F_LBL ; call ui_text_ex ; jmp .Ld_end
.Ld_hp:
    mov rdi, [rbp + US_FB] ; mov ecx, UI_WIDTH*UI_HEIGHT
.Ld_dm: mov eax, [rdi] ; shr eax, 2 ; and eax, 0x3F3F3F ; stosd ; dec ecx ; jnz .Ld_dm
    cmp BYTE PTR [rip + ui_help], 2 ; jne .Ld_hs1
    mov edi, HB_X ; mov esi, HB_Y ; mov edx, HB_W ; mov ecx, HB_H ; mov r8d, BX_CH|(P_BDRHI<<5)|P_PAN ; call .Lbox ; call .Ldraw_song ; jmp .Ld_ho
.Ld_hs1:
    mov edi, KS_X ; mov esi, KS_Y ; mov edx, KS_W ; mov ecx, KS_H ; mov r8d, BX_CH|(P_BDRHI<<5)|P_PAN ; call .Lbox
    mov edi, S_HELP ; mov esi, KS_X+32 ; mov edx, KS_Y+44 ; mov ecx, (P_IVORY<<8)|F_ITAL ; call .Ltxt_s
    xor ebx, ebx ; mov r14d, KS_X+32 ; mov r15d, KS_Y+52
.Ld_hl:
    cmp ebx, KS_LEFT ; jne .Ld_h1 ; add r14d, KS_COL ; mov r15d, KS_Y+52
.Ld_h1:
    add r15d, 26 ; lea esi, [rbx*2 + SP_HELP+1] ; call .Lui_str ; mov r13d, (P_ACC<<8)|F_UI
    cmp BYTE PTR [rax], 0 ; jne .Ld_h2 ; add r15d, 10 ; mov r13d, (P_IVORY<<8)|F_CUE                 /* no text: a heading */
.Ld_h2: push rax ; push rax ; lea esi, [rbx*2 + SP_HELP] ; call .Lkeys ; mov esi, r14d ; mov edx, r15d ; mov ecx, r13d ; call .Ltxt_t ; pop rdi ; pop rax
    lea esi, [r14 + 138] ; mov edx, r15d ; mov ecx, (P_IDIM<<8)|F_UI ; call ui_text_ex
    inc ebx ; cmp ebx, N_HELP ; jb .Ld_hl
.Ld_end: add rsp, 64 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* Song panel: folder, files, sound choice, progress */
.Ldraw_song:
    push rbx ; push r14 ; push r15 ; sub rsp, 16
    mov edi, S_STITLE ; mov esi, SG_X ; mov edx, HB_Y+46 ; mov ecx, (P_IVORY<<8)|F_ITAL ; call .Ltxt_s
    lea rdi, [rip + ui_fdir] ; call io_strlen ; lea rsi, [rip + ui_fdir] ; lea rcx, [rax - 70] ; test rcx, rcx ; jle .Lds_p ; add rsi, rcx   /* the end of a long path matters most */
.Lds_p: call .Lplain ; mov esi, SG_X ; mov edx, HB_Y+73 ; mov ecx, (P_MUTED<<8)|F_UI|T_CLIP ; mov r9d, SG_X+SG_W ; call .Ltxt_t
    mov edi, SG_X ; mov esi, SG_Y ; mov edx, SG_W ; mov ecx, SG_ROWS*SG_PITCH ; mov r8d, B_WELL ; call .Lbox
    xor ebx, ebx
.Lds_l:
    mov eax, [rip + ui_ftop] ; add eax, ebx ; cmp eax, [rip + ui_fcnt] ; jae .Lds_e
    imul r15d, ebx, SG_PITCH ; add r15d, SG_Y ; mov r14d, (P_IDIM<<8)|F_UI|T_CLIP
    push rax ; push rax ; cmp eax, [rip + ui_fsel] ; jne .Lds_n ; mov r14d, (P_IVORY<<8)|F_UI|T_CLIP
    mov edi, SG_X ; mov esi, r15d ; mov edx, SG_W ; mov ecx, SG_PITCH ; mov r8d, B_SEL ; call .Lbox
.Lds_n: pop rax ; pop rax ; call .Lfname ; push rsi ; push rsi ; call .Lplain ; pop rsi ; pop rsi
    cmp BYTE PTR [rsi - 1], 0 ; je .Lds_f ; mov WORD PTR [rdi], '/' ; and r14d, 0xFF ; or r14d, P_ACC<<8
.Lds_f: mov esi, SG_X+14 ; lea edx, [r15 + 20] ; mov ecx, r14d ; mov r9d, SG_X+SG_W-10 ; call .Ltxt_t
    inc ebx ; cmp ebx, SG_ROWS ; jb .Lds_l
.Lds_e:
    mov ecx, [rip + ui_fcnt] ; mov ebx, ecx ; sub ecx, SG_ROWS ; jle .Lds_b                   /* scroll position */
    imul eax, [rip + ui_ftop], SG_ROWS*SG_PITCH-BAR_THUMB-4 ; call .Ldiv_u
    lea esi, [rax + SG_Y+2] ; mov edi, SG_X+SG_W-6 ; mov edx, 4 ; mov ecx, BAR_THUMB ; mov r8d, P_ACC ; call .Lbox ; jmp .Lds_s
.Lds_b: test ebx, ebx ; jz .Lds_m ; lea eax, [rbx - 1] ; call .Lfname ; cmp BYTE PTR [rsi - 1], 0 ; je .Lds_s       /* folders sort first */
.Lds_m: imul edx, ebx, SG_PITCH ; add edx, SG_Y+30 ; cmp edx, SG_Y+SG_ROWS*SG_PITCH-6 ; ja .Lds_s
    mov edi, S_SNONE ; mov esi, HB_X+HB_W/2 ; mov ecx, (P_MUTED<<8)|F_UI|T_CTR ; call .Ltxt_s
.Lds_s:
    mov edi, S_SSOUND ; mov esi, SG_X ; mov edx, SG_MY-10 ; mov ecx, (P_MUTED<<8)|F_LBL ; call .Ltxt_s
    xor ebx, ebx
.Lds_o:
    imul r15d, ebx, SG_MP ; add r15d, SG_X ; mov r8d, B_BTN ; mov r14d, (P_IDIM<<8)|F_UI|T_CTR
    cmp ebx, [rip + ui_fmode] ; jne .Lds_o1 ; mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_UI|T_CTR
.Lds_o1: mov edi, r15d ; mov esi, SG_MY ; mov edx, SG_MW ; mov ecx, SG_BH ; call .Lbox
    lea edi, [rbx + S_SM0] ; lea esi, [r15 + SG_MW/2] ; mov edx, SG_MY+23 ; mov ecx, r14d ; call .Ltxt_s
    inc ebx ; cmp ebx, 3 ; jb .Lds_o
    lea rdi, [rbp + US_CURPR] ; lea rsi, [rip + ui_tmp2] ; mov [rsp], rsi ; call preset_build_name
    mov edi, [rip + ui_fmode] ; add edi, S_SD0 ; mov rsi, rsp ; call .Lfmt ; mov esi, SG_X ; mov edx, SG_MY+60 ; mov ecx, (P_MUTED<<8)|F_UI ; call .Ltxt_t

    mov ebx, [r12 + UI_SONG_PCT] ; mov edi, S_SHINT ; mov ecx, (P_FAINT<<8)|F_UI ; mov eax, ebx ; or eax, [r12 + UI_SONG_MSG] ; jnz .Lds_t
    mov esi, SG_X ; mov edx, SG_MY+90 ; call .Ltxt_s ; jmp .Lds_g
.Lds_t: call .Lsong_text ; mov ecx, r14d ; shl ecx, 8 ; or ecx, F_UI|T_CLIP ; mov esi, SG_X ; mov edx, SG_MY+90 ; mov r9d, SG_X+SG_W ; call .Ltxt_t
    test ebx, ebx ; jz .Lds_g
    mov edi, SG_X ; mov esi, SG_MY+104 ; mov edx, SG_W ; mov ecx, 8 ; mov r8d, B_WELL ; call .Lbox
    imul eax, ebx, SG_W-4 ; mov ecx, 100 ; call .Ldiv_u ; mov edx, eax ; mov edi, SG_X+2 ; mov esi, SG_MY+106 ; mov ecx, 4 ; mov r8d, P_ACC ; call .Lbox
.Lds_g:
    mov edi, S_SCAN ; mov r8d, B_BTN ; mov r14d, (P_IDIM<<8)|F_CUE|T_CTR ; test ebx, ebx ; jnz .Lds_g2
    mov edi, S_SGO ; mov r14d, (P_FAINT<<8)|F_CUE|T_CTR ; push rdi ; push rdi ; call .Lfsong ; pop rdi ; pop rdi ; mov r8d, B_BTN ; jc .Lds_g2      /* dim until a song is selected */
    mov r8d, BX_CH|P_ACC ; mov r14d, (P_DARK<<8)|F_CUE|T_CTR
.Lds_g2: mov ebx, edi ; mov edi, SG_X ; mov esi, SG_BY ; mov edx, SG_GOW ; mov ecx, SG_BH ; call .Lbox
    mov edi, ebx ; mov esi, SG_X+SG_GOW/2 ; mov edx, SG_BY+24 ; mov ecx, r14d ; call .Ltxt_s
    mov edi, SG_X+SG_W-SG_CLW ; mov esi, SG_BY ; mov edx, SG_CLW ; mov ecx, SG_BH ; mov r8d, B_BTN ; call .Lbox
    mov edi, S_SCLOSE ; mov esi, SG_X+SG_W-SG_CLW/2 ; mov edx, SG_BY+23 ; mov ecx, (P_IDIM<<8)|F_UI|T_CTR ; call .Ltxt_s
    add rsp, 16 ; pop r15 ; pop r14 ; pop rbx ; ret

/* .Lsong_text: progress or result of the song render -> ui_tmp, r14d = colour */
.Lsong_text:
    sub rsp, 16 ; mov r14d, P_ACC ; mov edi, S_SPCT ; mov eax, [r12 + UI_SONG_PCT] ; dec eax ; mov [rsp], rax ; jns .Lsx_f
    mov eax, [r12 + UI_SONG_MSG] ; mov r14d, P_MUTED ; mov edi, S_SCXL ; cmp eax, 2 ; ja .Lsx_f
    mov r14d, P_HOT ; mov edi, S_SBAD ; je .Lsx_f ; mov r14d, P_OK ; mov edi, S_SOK
    lea rcx, [rip + ui_sout] ; mov rax, rcx
.Lsx_b: mov dl, [rcx] ; inc rcx ; cmp dl, '/' ; cmove rax, rcx ; test dl, dl ; jnz .Lsx_b ; mov [rsp], rax
.Lsx_f: mov rsi, rsp ; call .Lfmt ; add rsp, 16 ; lea rsi, [rip + ui_tmp]
/* .Lplain(rsi = UTF-8 name) -> ui_tmp in characters the font has, rdi = its end */
.Lplain:
    lea rdi, [rip + ui_tmp] ; lea rcx, [rdi + 200]
.Lpn_l: lodsb ; cmp al, 0x80 ; jb .Lpn_a ; cmp al, 0xC0 ; jb .Lpn_l ; mov dl, al ; mov al, '?' ; cmp dl, 0xC3 ; jne .Lpn_a
    movzx edx, BYTE PTR [rsi] ; sub edx, 0x80 ; cmp edx, 64 ; jae .Lpn_a ; lea r8, [rip + .Lfold] ; mov al, [r8 + rdx]
.Lpn_a: mov [rdi], al ; test al, al ; jz .Lpn_r ; inc rdi ; cmp rdi, rcx ; jb .Lpn_l ; mov BYTE PTR [rdi], 0
.Lpn_r: ret

/* .Lfname(eax = row) -> rsi = name. .Lfsong -> rsi = selected song, CF = none selected */
.Lfsong: mov eax, [rip + ui_fsel] ; cmp eax, [rip + ui_fcnt] ; jae .Lfs_n ; call .Lfname ; cmp BYTE PTR [rsi - 1], 0 ; jne .Lfs_n ; clc ; ret
.Lfs_n: stc ; ret
.Lfname: lea rcx, [rip + ui_fent] ; mov eax, [rcx + rax*4] ; lea rsi, [rip + ui_fbuf] ; add rsi, rax ; ret

/* .Lfscan: list ui_fdir: "..", folders, then MIDI files, each sorted without case */
.Lfscan:
    push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; lea r15, [rip + ui_fbuf] ; xor r13d, r13d ; xor ebx, ebx
    mov [rip + ui_fsel], ebx ; mov [rip + ui_ftop], ebx ; mov [rip + ui_fcnt], ebx
    mov DWORD PTR [r15], 0x2E2E01 ; cmp BYTE PTR [rip + ui_fdir + 1], 0 ; je .Lfn_o         /* row "..", not at "/" */
    mov DWORD PTR [rip + ui_fent], 1 ; inc r13d
.Lfn_o:
    lea rdi, [rip + ui_fdir] ; mov esi, O_DIRECTORY ; mov eax, NR_open ; syscall ; test eax, eax ; js .Lfn_x ; mov r12d, eax ; mov ebx, 8
.Lfn_r:
    lea rsi, [r15 + rbx] ; mov edx, F_BUF ; sub edx, ebx ; mov edi, r12d ; mov eax, NR_getdents64 ; syscall
    test rax, rax ; jle .Lfn_s ; add ebx, eax ; jmp .Lfn_r
.Lfn_s: mov r14d, 8
.Lfn_l:
    cmp r14d, ebx ; jae .Lfn_c ; cmp r13d, F_MAX ; jae .Lfn_c
    lea rsi, [r15 + r14 + 19] ; movzx eax, WORD PTR [r15 + r14 + 16] ; push rax ; push rax ; cmp BYTE PTR [rsi], '.' ; je .Lfn_n
    mov edi, r12d ; lea rdx, [rip + ui_stat] ; xor r10d, r10d ; mov eax, NR_newfstatat ; syscall ; test eax, eax ; js .Lfn_n
    mov ecx, [rip + ui_stat + 24] ; and ecx, 0xF000 ; lea rdi, [r15 + r14 + 19] ; mov BYTE PTR [rdi - 1], 1 ; cmp ecx, 0x4000 ; je .Lfn_k
    mov BYTE PTR [rdi - 1], 0 ; cmp ecx, 0x8000 ; jne .Lfn_n ; call io_strlen ; cmp eax, 5 ; jb .Lfn_n
    mov ecx, [rdi + rax - 4] ; or ecx, 0x20202020 ; cmp ecx, 0x64696D2E ; je .Lfn_k                              /* ".mid" */
    cmp ecx, 0x6964696D ; jne .Lfn_n ; cmp BYTE PTR [rdi + rax - 5], '.' ; jne .Lfn_n                              /* ".midi" */
.Lfn_k: /* insertion sort */
    lea r8, [rip + ui_fent] ; mov r9d, r13d ; inc r13d ; lea r10d, [r14 + 19]
.Lfn_i: test r9d, r9d ; jz .Lfn_p ; mov r11d, [r8 + r9*4 - 4] ; cmp r11d, 1 ; je .Lfn_p
    lea rsi, [r15 + r11] ; lea rdi, [r15 + r10] ; mov al, [rdi - 1] ; cmp al, [rsi - 1] ; jne .Lfn_t
.Lfn_q: movzx eax, BYTE PTR [rsi] ; movzx ecx, BYTE PTR [rdi] ; lea edx, [rax - 'A'] ; cmp edx, 26 ; jae .Lfn_1 ; or eax, 32
.Lfn_1: lea edx, [rcx - 'A'] ; cmp edx, 26 ; jae .Lfn_2 ; or ecx, 32
.Lfn_2: inc rsi ; inc rdi ; test eax, eax ; jz .Lfn_p ; cmp eax, ecx ; je .Lfn_q
.Lfn_t: jbe .Lfn_p ; mov [r8 + r9*4], r11d ; dec r9d ; jmp .Lfn_i
.Lfn_p: mov [r8 + r9*4], r10d
.Lfn_n: pop rax ; pop rax ; add r14d, eax ; jmp .Lfn_l
.Lfn_c: mov edi, r12d ; call io_close
.Lfn_x: mov [rip + ui_fcnt], r13d ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

/* Append "/" + name rsi to the folder and store it at rdi -> CF = too long, rdi = end */
.Lfjoin:
    push rsi ; push rdi ; mov rdi, rsi ; call io_strlen ; mov ecx, eax ; lea rdi, [rip + ui_fdir] ; call io_strlen ; pop rdi
    lea edx, [rax + rcx + 2] ; cmp edx, P_MAX ; ja .Lfj_x
    lea rsi, [rip + ui_fdir] ; cmp eax, 1 ; je .Lfj_c ; cmp rdi, rsi ; je .Lfj_a
.Lfj_c: push rcx ; mov ecx, eax ; rep movsb ; pop rcx ; cmp eax, 1 ; je .Lfj_n ; jmp .Lfj_s
.Lfj_a: add rdi, rax
.Lfj_s: mov BYTE PTR [rdi], '/' ; inc rdi
.Lfj_n: pop rsi ; rep movsb ; mov BYTE PTR [rdi], 0 ; clc ; ret
.Lfj_x: pop rsi ; stc ; ret

/* Copy string esi to ui_tmp, replacing each lone US character by the cap printed on that key */
.Lkeys:
    call .Lui_str ; mov rsi, rax ; lea rdi, [rip + ui_tmp] ; mov r8d, ' '
.Lks_l:
    movzx eax, BYTE PTR [rsi] ; test eax, eax ; jz .Lks_p
    cmp r8d, ' ' ; jne .Lks_p ; test BYTE PTR [rsi + 1], 0xDF ; jnz .Lks_p      /* neighbours must be blank or end */
    mov edx, eax ; lea ecx, [rax - 'A'] ; cmp ecx, 26 ; jae .Lks_f ; or edx, 32
.Lks_f: lea r9, [rip + .Lus] ; xor ecx, ecx
.Lks_s: cmp [r9 + rcx], dl ; je .Lks_h ; inc ecx ; cmp ecx, N_US ; jb .Lks_s ; jmp .Lks_p
.Lks_h: lea r9, [rip + ui_kcap + 10] ; movzx r8d, BYTE PTR [r9 + rcx] ; mov [rdi], r8b ; mov r8d, eax ; jmp .Lks_n
.Lks_p: mov [rdi], al ; mov r8d, eax
.Lks_n: inc rsi ; inc rdi ; test eax, eax ; jnz .Lks_l ; ret

/* Make feel eax the accent colour */
.Laccent: and eax, 15 ; add eax, 20 ; call .Lpal_raw ; mov [rbp + US_ACC], eax ; ret
/* xmm0 = level, 32767 = full scale -> xmm0 = log2 of it (0 or below) */
.Llog2:
    sub rsp, 8 ; divss xmm0, [rip + .Lf_fs] ; movss [rsp], xmm0 ; fld1 ; fld DWORD PTR [rsp] ; fyl2x ; fstp DWORD PTR [rsp] ; movss xmm0, [rsp] ; add rsp, 8 ; ret
/* xmm0 = level -> ecx = meter height, 11 px for each 4 dB down to -48; flags compare it with 0 */
.Lmpx:
    xor ecx, ecx ; comiss xmm0, [rip + .Lf_one] ; jbe 1f
    call .Llog2 ; mulss xmm0, [rip + .Lf_oct] ; cvtss2si ecx, xmm0 ; add ecx, 132 ; mov eax, 132 ; cmp ecx, eax ; cmovg ecx, eax
1:  test ecx, ecx ; ret

/* edi = key's MIDI note -> CF clear and its drum name in rdi while the keys play the kit */
.Ldrum_nm:
    sub edi, 24+35 ; cmp DWORD PTR [rip + perf_drums], 0 ; je 1f ; cmp edi, 47 ; jae 1f
    imul edi, edi, 7 ; lea rax, [rip + .Ldrum_t] ; add rdi, rax ; clc ; ret
1:  stc ; ret
.Lkey_midi: add eax, [r12 + UI_OCTAVE] ; inc eax ; imul eax, eax, 12 ; add eax, esi ; ret
.Lbk_geom:
    mov eax, ebx ; mov ecx, 5 ; call .Ldiv_u
    lea r8, [rip + .Ls_black_pos] ; movzx r15d, BYTE PTR [r8 + rdx] ; imul ecx, eax, 7 ; add r15d, ecx
    imul r15d, r15d, KEY_W ; add r15d, KEY_X0+KEY_W-BLACK_W/2-1
    lea r8, [rip + .Ls_black_semi] ; movzx esi, BYTE PTR [r8 + rdx] ; jmp .Lkey_midi
.Lnote_act:
    lea r8, [rip + perf_cnt] ; cmp BYTE PTR [r8 + rax], 0 ; jne .Lna_1
    add r8, [rip + lay_d] ; cmp BYTE PTR [r8 + rax], 0 ; jne .Lna_1                /* keys of the second sound */
    mov ecx, eax ; xor eax, eax ; cmp DWORD PTR [rip + perf_drums], 0 ; jne .Lna_r ; cmp DWORD PTR [r12 + UI_PLAYING], 2 ; je .Lna_r ; mov r8d, [rbp + US_VCNT] ; lea r9, [rbp + US_VNOTES] ; xor r10d, r10d
.Lna_l: cmp r10d, r8d ; jge .Lna_r ; cmp [r9+r10], cl ; je .Lna_1 ; inc r10d ; jmp .Lna_l
.Lna_1: mov eax, 1
.Lna_r: ret

/* ================================================================== */
/* Public Entry Points & Unified Action Dispatcher                     */
/* ================================================================== */
/* ui_meter(rdi = s16 stereo as sent to the player, esi = frames, 384 or more): feed the scope and the level display */
.globl ui_meter
ui_meter:
    lea rdx, [rip + ui_scope] ; xor ecx, ecx
4:  imul eax, ecx, 12 ; mov ax, [rdi + rax] ; mov [rdx + rcx*2], ax ; inc ecx ; cmp ecx, 128 ; jb 4b
    cvtsi2ss xmm3, esi ; pxor xmm0, xmm0 ; mov ecx, esi
1:  pmovsxwd xmm1, QWORD PTR [rdi] ; pabsd xmm1, xmm1 ; pmaxsd xmm0, xmm1 ; add rdi, 8 ; sub ecx, 2 ; ja 1b
    movhlps xmm1, xmm0 ; pmaxsd xmm0, xmm1 ; cvtdq2ps xmm0, xmm0
    mulss xmm3, [rip + .Lf_fall] ; addss xmm3, [rip + .Lf_one] ; shufps xmm3, xmm3, 0
    movq xmm1, QWORD PTR [rip + ui_lvl] ; mulps xmm1, xmm3 ; maxps xmm0, xmm1 ; movq QWORD PTR [rip + ui_lvl], xmm0
    movshdup xmm1, xmm0 ; maxss xmm0, xmm1
    sub [rip + ui_pkt], esi ; jle 2f ; comiss xmm0, [rip + ui_pk] ; jb 3f
2:  movss [rip + ui_pk], xmm0 ; mov DWORD PTR [rip + ui_pkt], 72000      /* hold for 1.5 s */
3:  ret

.globl ui_init
ui_init:
    xor eax, eax ; mov ecx, UI_SIZE/8 ; push rdi ; rep stosq ; pop rdi
    mov DWORD PTR [rip + click_bpm], 100 ; mov DWORD PTR [rip + click_bar], 4      /* here, because --shot draws them too */
    mov DWORD PTR [rdi + UI_NOTE], 60 ; mov DWORD PTR [rdi + UI_OCTAVE], 4
    dec eax ; mov [rdi + UI_DRAG_KNOB], eax ; mov [rdi + UI_TEX_FILTER], eax ; mov [rdi + UI_LAST_KNOB], eax
    push rbx ; xor ebx, ebx                        /* US QWERTY until x11.s reads the real layout */
.Lin_k: lea rcx, [rip + .Lus] ; movzx esi, BYTE PTR [rcx + rbx] ; lea edi, [rbx + 10] ; xor edx, edx ; call ui_keymap
    inc ebx ; cmp ebx, N_US ; jb .Lin_k ; pop rbx ; ret

/* ui_keymap(edi=keycode, esi=plain keysym, edx=shifted keysym): non-Latin keysyms keep the US character */
.globl ui_keymap
ui_keymap:
    lea r8, [rip + ui_ktxt] ; lea eax, [rsi - 1] ; cmp eax, 255 ; jae .Lkm_r
    lea ecx, [rsi - 'A'] ; cmp ecx, 26 ; jae .Lkm_l ; or esi, 32
.Lkm_l: lea ecx, [rsi - 'a'] ; cmp ecx, 26 ; jae .Lkm_d
    mov [r8 + rdi], sil ; sub esi, 32 ; mov [r8 + 256 + rdi], sil ; ret
.Lkm_d: lea ecx, [rsi - '0'] ; cmp ecx, 10 ; jb .Lkm_b
    lea ecx, [rdx - '0'] ; cmp ecx, 10 ; jae .Lkm_p ; mov esi, edx       /* AZERTY: digits are shifted */
.Lkm_b: mov [r8 + rdi], sil ; mov [r8 + 256 + rdi], sil ; ret
.Lkm_p: xor eax, eax ; cmp esi, ' ' ; je .Lkm_b ; cmp esi, '-' ; je .Lkm_b ; cmp esi, 39 ; je .Lkm_b
    mov [r8 + rdi], al ; cmp esi, 126 ; ja .Lkm_r ; mov [r8 + 256 + rdi], sil
.Lkm_r: ret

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

/* Run action eax (esi=dir, r9d=col, r10d=row, r13d/r14d=pointer) on an up-to-date list */
.Ldo_act:
    push rax ; push rsi ; push r9 ; push r10 ; call .Lsync ; pop r10 ; pop r9 ; pop rsi ; pop rax
    mov DWORD PTR [r12 + UI_EXPORT_FLASH], 0 ; mov DWORD PTR [rip + perf_msg], 0 ; mov DWORD PTR [r12 + UI_SONG_MSG], 0
    lea rcx, [rip + .Lact_jt] ; movzx edx, WORD PTR [rcx + rax*2] ; lea rcx, [rip + .La0] ; add rcx, rdx ; call rcx
.Lapply: push rax ; call .Lsync ; pop rax ; ret

/* Step one cue, wrapping */
.La0:
    call .Lpos ; add eax, esi ; mov ecx, [rip + ui_count] ; lea edx, [rcx-1] ; test eax, eax ; cmovs eax, edx ; cmp eax, ecx ; jl .Lgo ; xor eax, eax
.Lgo: /* select list position eax, clamped */
    mov DWORD PTR [rip + ui_home], 0
    mov edx, [rip + ui_count] ; dec edx ; js .La_n ; xor ecx, ecx ; call io_clamp
    lea rcx, [rip + ui_list] ; movzx eax, WORD PTR [rcx + rax*2] ; mov [r12 + UI_CUR_PRESET], eax
    shr eax, 8 ; mov [r12 + UI_CATEGORY], eax ; call .Lsync ; call .Lreveal ; jmp .La_y
.La1: mov eax, [r12 + UI_CATEGORY] ; add eax, esi
.Lset_cat:
    mov DWORD PTR [rip + ui_home], 0
    and eax, 15 ; mov [r12 + UI_CATEGORY], eax ; shl eax, 8 ; mov [r12 + UI_CUR_PRESET], eax
    mov DWORD PTR [r12 + UI_LIST_SCROLL], 0
.Lq_clear:
    xor eax, eax ; mov [rip + ui_qlen], eax ; mov [rip + ui_query], al ; mov [rip + ui_smode], al ; mov [rip + ui_view], al ; jmp .La_y
.La2: xor DWORD PTR [r12 + UI_PLAYING], 1 ; jmp .La_y
.La3:
    mov eax, [r12 + UI_OCTAVE] ; add eax, esi ; cmp eax, 2 ; jl .La_n ; cmp eax, 6 ; jg .La_n
    mov [r12 + UI_OCTAVE], eax ; imul eax, esi, 12 ; add eax, [r12 + UI_NOTE] ; mov ecx, 24 ; mov edx, 96 ; call io_clamp
    mov [r12 + UI_NOTE], eax ; jmp .La_y
.La4: mov QWORD PTR [r12 + UI_MACROS], 0
.La_m: mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1 ; jmp .La_y
.La5: inc DWORD PTR [r12 + UI_VOICING] ; and DWORD PTR [r12 + UI_VOICING], 3 ; jmp .La_y
.La6: mov DWORD PTR [r12 + UI_EXPORT_REQ], 1
.La_y: mov DWORD PTR [r12 + UI_NEED_REDRAW], 1 ; mov eax, 1 ; ret
.La_n: xor eax, eax ; ret
.La7: mov eax, r10d ; jmp .Lset_cat
.La8: mov eax, r10d ; add eax, [r12 + UI_LIST_SCROLL] ; cmp eax, [rip + ui_count] ; jae .La_n ; jmp .Lgo
.La9: /* grab a fader; a second press within 350 ms resets it */
    mov [r12 + UI_DRAG_START_Y], r14d ; call io_clock_us ; mov rcx, rax ; xchg rcx, [r12 + UI_LAST_CLICK_MS] ; sub rax, rcx
    mov ecx, r9d ; mov [r12 + UI_DRAG_KNOB], ecx ; xchg ecx, [r12 + UI_LAST_KNOB]
    cmp ecx, r9d ; jne .La9_g ; cmp rax, 350000 ; ja .La9_g
    mov BYTE PTR [r12 + UI_MACROS + r9], 0 ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1
.La9_g: movsx ecx, BYTE PTR [r12 + UI_MACROS + r9] ; mov [r12 + UI_DRAG_START_VAL], ecx ; jmp .La_y
.La10: mov [r12 + UI_VOICING], r9d ; jmp .La_y
.La11: call .Lpiano ; mov DWORD PTR [r12 + UI_DRAG_KNOB], KEY_DRAG ; mov [r12 + UI_DRAG_START_VAL], eax
    xor edi, edi ; jmp .Lkn_v                               /* mouse = key id 0 */
.Lkn_go: mov edx, 108
.Lkn_v: mov esi, eax ; call MOUSE_DOWN ; jmp .La_y
.Lpiano: /* piano key under (r13d, r14d) -> eax = note, edx = velocity: the lower on the key, the louder */
    mov ecx, KEY_H ; lea r9d, [r13 - KEY_X0] ; cmp r14d, KEY_Y0+BLACK_H ; jge .Lkw ; push rbx ; push r15 ; xor ebx, ebx
.Lkb_l: call .Lbk_geom ; mov r8d, r13d ; sub r8d, r15d ; cmp r8d, BLACK_W ; jb .Lkb_h ; inc ebx ; cmp ebx, 10 ; jb .Lkb_l
.Lkb_h: cmp ebx, 10 ; pop r15 ; pop rbx ; mov ecx, KEY_H ; jae .Lkw ; mov ecx, BLACK_H ; jmp .Lkv
.Lkw: push rcx ; mov eax, r9d ; mov ecx, KEY_W ; call .Ldiv_u ; mov ecx, 7 ; call .Ldiv_u
    lea r8, [rip + .Ls_white_semi] ; movzx esi, BYTE PTR [r8 + rdx] ; call .Lkey_midi ; pop rcx
.Lkv: push rax ; mov eax, r14d ; sub eax, KEY_Y0 ; imul eax, eax, 87 ; cdq ; idiv ecx ; lea edx, [rax + 40] ; pop rax ; ret
.La12: call .Lpos ; lea eax, [rax + rsi*8] ; jmp .Lgo
.La13: mov eax, esi ; shl eax, 12 ; jmp .Lgo
.La14: call io_clock_us ; mov ecx, [rip + ui_count] ; test ecx, ecx ; jz .La_n ; xor edx, edx ; div rcx ; mov eax, edx ; jmp .Lgo
.La15: /* -1 (all) .. 15, wrapping */
    mov eax, [r12 + UI_TEX_FILTER] ; lea eax, [rax + rsi + 18] ; mov ecx, 17 ; call .Ldiv_u ; dec edx ; mov [r12 + UI_TEX_FILTER], edx ; jmp .La_y
.La16: call .Lmark ; mov BYTE PTR [rip + ui_smode], 1 ; cmp BYTE PTR [rip + ui_view], 2 ; jne .La_y ; mov BYTE PTR [rip + ui_view], 0 ; jmp .La_y
.La23: lea eax, [r10] ; add eax, [r12 + UI_LIST_SCROLL] ; cmp eax, [rip + ui_count] ; jae .La_n
    lea rcx, [rip + ui_list] ; movzx eax, WORD PTR [rcx + rax*2] ; jmp .Lfav
.La24: mov eax, [r12 + UI_CUR_PRESET]                  /* the favourites list keeps an unmarked cue until reopened */
.Lfav: call perf_fav_toggle ; jmp .La_y
.Lmark: /* remember where a search or list started */
    cmp DWORD PTR [rip + ui_home], 0 ; jne .Lmk_r ; mov eax, [r12 + UI_CUR_PRESET] ; inc eax ; mov [rip + ui_home], eax
.Lmk_r: ret
.Lleave: call .Lq_clear
.Lback: /* nothing was picked: return there */
    xor eax, eax ; xchg eax, [rip + ui_home] ; dec eax ; js .La_y ; mov [r12 + UI_CUR_PRESET], eax ; shr eax, 8 ; mov [r12 + UI_CATEGORY], eax ; jmp .La_y
.La25: mov ecx, 1 ; jmp .Lview
.La26: mov edi, [r12 + UI_CUR_PRESET] ; call preset_get ; mov rsi, rax ; lea rdi, [rip + ui_anchor] ; mov ecx, PRESET_SIZE ; rep movsb ; mov ecx, 2
.Lview: /* open list ecx, or leave it */
    movzx edx, BYTE PTR [rip + ui_view] ; push rcx ; push rdx ; call .Lmark ; call .Lq_clear ; pop rdx ; pop rcx ; cmp ecx, edx ; je .Lback
    mov [rip + ui_view], cl ; inc DWORD PTR [rip + ui_qgen] ; mov DWORD PTR [r12 + UI_LIST_SCROLL], 0 ; jmp .La_y
.La17: xor BYTE PTR [rip + ui_help], 1 ; jmp .La_y
.La18: /* move the selected macro by 5 * dir */
    mov r8d, [r12 + UI_LAST_KNOB] ; cmp r8d, 7 ; ja .La_n
    movsx eax, BYTE PTR [r12 + UI_MACROS + r8] ; lea ecx, [rsi + rsi*4] ; add eax, ecx ; mov ecx, -100 ; mov edx, 100 ; call io_clamp
    mov [r12 + UI_MACROS + r8], al ; jmp .La_m
.La19: mov r8d, [r12 + UI_LAST_KNOB] ; cmp r8d, 7 ; ja .La_n ; mov BYTE PTR [r12 + UI_MACROS + r8], 0 ; jmp .La_m
.La20: mov DWORD PTR [r12 + UI_DRAG_KNOB], 8 ; mov edx, r14d
.Lbar: /* pointer y edx -> scroll */
    mov ecx, [rip + ui_count] ; sub ecx, 8 ; jle .La_n
    lea eax, [rdx - CUE_ROW_Y - BAR_THUMB/2] ; imul eax, ecx ; cdq ; mov ecx, BAR_H-BAR_THUMB ; idiv ecx ; call .Lscroll ; jmp .La_y

.La21: call perf_rec_toggle ; jmp .La_y
.La22: lea eax, [r9 + r10*4] ; jmp perf_slot
.La38: jmp loop_toggle
.La39: and QWORD PTR [rip + ui_hov], 0 ; jmp loop_stop                  /* the button under the pointer may go */
.La40: and QWORD PTR [rip + ui_hov], 0 ; jmp loop_undo
.La41: jmp loop_save
.La42: jmp click_toggle
.La43: jmp click_tempo
.La44: jmp click_tap
.La45: jmp click_meter
.La46: jmp arp_cycle
.La47: jmp arp_speed
.La49: jmp arp_octaves
.La48: mov esi, r9d ; jmp loop_mute
.La37: jmp perf_idea                             /* rax = 1 */
.La32: xor DWORD PTR [rip + perf_drums], 1 ; jmp .La_y
.La33: /* second sound: off, then the 16 sounds */
    mov eax, [rip + perf_second] ; lea eax, [rax + rsi + 17] ; mov ecx, 17 ; call .Ldiv_u ; mov [rip + perf_second], edx ; jmp .La_y
.La34: xor eax, eax ; cmp [rip + perf_split], eax ; jne .La34s ; mov eax, 60
.La34s: mov [rip + perf_split], eax ; jmp .La_y
.La35: mov eax, [rip + perf_split] ; test eax, eax ; jz .La34 ; add eax, esi ; mov ecx, 24 ; mov edx, 96 ; call io_clamp ; jmp .La34s
.La36: mov DWORD PTR [r12 + UI_DRAG_KNOB], LEV_DRAG ; mov esi, r13d
.Llev: /* pointer x esi -> level */
    lea eax, [rsi - LEV_X] ; imul eax, eax, 100 ; cdq ; mov ecx, LEV_W ; idiv ecx
.Llev_s: xor ecx, ecx ; mov edx, 100 ; call io_clamp ; mov [rip + perf_level], eax ; jmp .La_y
.La27: /* open the song panel in the last folder used, at first the one the app started in */
    mov BYTE PTR [rip + ui_help], 2 ; mov QWORD PTR [rip + ui_hov], 0 ; lea rdi, [rip + ui_fdir] ; cmp BYTE PTR [rdi], 0 ; jne .Lrescan
    mov esi, P_MAX ; mov eax, NR_getcwd ; syscall ; cmp BYTE PTR [rip + ui_fdir], '/' ; je .Lrescan ; mov WORD PTR [rip + ui_fdir], '/'
.Lrescan: /* list the folder and select its first song, if any */
    call .Lfscan ; xor edi, edi
.Lrs_f: cmp edi, [rip + ui_fcnt] ; jae .La_y ; mov eax, edi ; call .Lfname ; mov eax, edi ; cmp BYTE PTR [rsi - 1], 0 ; je .Lfmove ; inc edi ; jmp .Lrs_f
.La28: mov eax, r10d ; add eax, [rip + ui_ftop] ; cmp eax, [rip + ui_fcnt] ; jae .La_n ; mov [rip + ui_fsel], eax
    call .Lfsong ; jnc .La_y
.Lfenter: /* open the selected folder */
    mov eax, [rip + ui_fsel] ; cmp eax, [rip + ui_fcnt] ; jae .La_n ; call .Lfname ; cmp BYTE PTR [rsi], '.' ; je .Lfup
    lea rdi, [rip + ui_fdir] ; call .Lfjoin ; jmp .Lrescan
.Lfup: lea rdi, [rip + ui_fdir] ; call io_strlen
.Lfu_l: dec eax ; jle .Lfu_r ; cmp BYTE PTR [rdi + rax], '/' ; jne .Lfu_l ; mov BYTE PTR [rdi + rax], 0 ; jmp .Lrescan
.Lfu_r: mov BYTE PTR [rdi + 1], 0 ; jmp .Lrescan
.La29: mov [rip + ui_fmode], r9d ; jmp .La_y
.La30: /* start the selected song, or stop the running one */
    cmp DWORD PTR [r12 + UI_SONG_PCT], 0 ; je .Lsgo ; mov DWORD PTR [r12 + UI_SONG_REQ], 2 ; jmp .La_y
.La31: mov BYTE PTR [rip + ui_help], 0 ; mov QWORD PTR [rip + ui_hov], 0 ; jmp .La_y
.Lsgo:
    cmp DWORD PTR [r12 + UI_SONG_PCT], 0 ; jne .La_n ; call .Lfsong ; jc .La_n
    push rbx ; sub rsp, 16 ; lea rdi, [rip + ui_spath] ; call .Lfjoin ; jc .Lsg_bad
    lea rdi, [rip + ui_sparts] ; mov BYTE PTR [rdi], 0                       /* part list */
    mov eax, [rip + ui_fmode] ; dec eax ; js .Lsg_o ; jnz .Lsg_sl ; mov DWORD PTR [rdi], 0x6F747561 ; mov BYTE PTR [rdi + 4], 0 ; jmp .Lsg_o
.Lsg_sl: xor ebx, ebx
.Lsg_sn: mov eax, ebx ; shl eax, 4 ; lea rcx, [rip + perf_slots] ; mov esi, [rcx + rax] ; dec esi ; cmp esi, PRESET_COUNT ; jae .Lsg_sc
    mov edx, 1 ; call io_u64_pad ; mov rdi, rax
.Lsg_sc: mov WORD PTR [rdi], ',' ; inc rdi ; inc ebx ; cmp ebx, 8 ; jb .Lsg_sn
.Lsg_o: /* SONG-001.wav beside the song, never an existing file */
    xor ebx, ebx
.Lsg_on:
    inc ebx ; cmp ebx, 999 ; ja .Lsg_bad ; lea rsi, [rip + ui_spath] ; lea rdi, [rip + ui_sout]
.Lsg_cp: lodsb ; stosb ; test al, al ; jnz .Lsg_cp
.Lsg_ex: dec rdi ; cmp BYTE PTR [rdi], '.' ; jne .Lsg_ex
    mov BYTE PTR [rdi], '-' ; inc rdi ; mov esi, ebx ; mov edx, 3 ; call io_u64_pad ; mov DWORD PTR [rax], 0x7661772E ; mov BYTE PTR [rax + 4], 0
    lea rdi, [rip + ui_sout] ; xor esi, esi ; mov eax, NR_access ; syscall ; test eax, eax ; jz .Lsg_on ; cmp eax, -2 ; jne .Lsg_bad
    mov DWORD PTR [r12 + UI_SONG_REQ], 1 ; add rsp, 16 ; pop rbx ; jmp .La_y
.Lsg_bad: mov DWORD PTR [r12 + UI_SONG_MSG], 2 ; add rsp, 16 ; pop rbx ; jmp .La_y

/* Move the file selection to eax, clamped, and keep it in view */
.Lfmove:
    mov edx, [rip + ui_fcnt] ; dec edx ; js .La_n ; xor ecx, ecx ; call io_clamp ; mov [rip + ui_fsel], eax
    mov ecx, eax ; lea eax, [rcx - SG_ROWS + 1] ; mov edx, ecx ; mov ecx, eax ; mov eax, [rip + ui_ftop] ; call io_clamp ; xor ecx, ecx ; cmp eax, ecx ; cmovl eax, ecx
    mov [rip + ui_ftop], eax ; jmp .La_y

/* ui_set_cue(r12, eax=cue): show any cue, dropping a search or sound filter that could hide it */
.globl ui_set_cue
ui_set_cue:
    mov DWORD PTR [rip + ui_home], 0
    mov [r12 + UI_CUR_PRESET], eax ; shr eax, 8 ; mov [r12 + UI_CATEGORY], eax ; mov DWORD PTR [r12 + UI_TEX_FILTER], -1
    call .Lq_clear ; call .Lsync ; jmp .Lreveal

/* Find the control under (r13d, r14d): CF=1 none, else eax=action, esi=dir, r9d=col, r10d=row, r8=rect */
.Lhit:
    lea r11, [rip + .Lhits] ; mov edi, N_HIT ; cmp BYTE PTR [rip + ui_help], 2 ; jne .Lht_l ; lea r11, [rip + .Lshits] ; mov edi, N_SHIT
.Lht_l:
    movzx ecx, WORD PTR [r11] ; mov eax, r13d ; sub eax, ecx ; js .Lht_n ; movzx ecx, WORD PTR [r11 + 8] ; call .Ldiv_u
    cmp ax, [r11 + 12] ; jae .Lht_n ; cmp dx, [r11 + 4] ; jae .Lht_n ; mov r9d, eax
    movzx ecx, WORD PTR [r11 + 2] ; mov eax, r14d ; sub eax, ecx ; js .Lht_n ; movzx ecx, WORD PTR [r11 + 10] ; call .Ldiv_u
    cmp ax, [r11 + 14] ; jae .Lht_n ; cmp dx, [r11 + 6] ; jae .Lht_n ; mov r10d, eax
    movzx eax, WORD PTR [r11 + 10] ; imul eax, r10d ; shl eax, 16 ; movzx ecx, WORD PTR [r11 + 8] ; imul ecx, r9d ; or eax, ecx
    mov r8, [r11] ; add r8, rax ; movzx eax, WORD PTR [r11 + 16] ; movsx esi, WORD PTR [r11 + 18]
    lea ecx, [rax - 34] ; cmp ecx, 3 ; jae .Lht_y ; cmp DWORD PTR [rip + perf_second], 0 ; je .Lht_n      /* hidden without a second sound */
.Lht_y:
.ifndef PLUG
    cmp eax, 48 ; jne 1f ; cmp r9d, [rip + loop_layers] ; jae .Lht_n              /* only the layers there are */
1:
.endif
    lea ecx, [rax - 39] ; cmp ecx, 3 ; jae .Lht_k ; imul ecx, ecx, 6 ; add ecx, [rip + loop_state]                      /* and the looper's buttons as drawn: */
    mov edx, 0b111000111100011101 ; bt edx, ecx ; jnc .Lht_n               /* a bit per loop_state, 0 first, for Stop, Undo and Save */
.Lht_k: clc ; ret
.Lht_n: add r11, 20 ; dec edi ; jnz .Lht_l ; stc ; ret

/* ui_click(rdi=ctx, esi=x, edx=y) / ui_wheel(+ ecx=-1 up, 1 down) / ui_hover -> eax=1 if redraw needed */
.globl ui_click
ui_click:
    push r12 ; push r13 ; push r14 ; mov r12, rdi ; mov r13d, esi ; mov r14d, edx
    cmp BYTE PTR [rip + ui_help], 1 ; je .Lck_h
    call .Lhit ; jc .Lck_o ; cmp eax, 16 ; je .Lck_a ; mov BYTE PTR [rip + ui_smode], 0
.Lck_a: call .Ldo_act ; jmp .Lck_r
.Lck_o: movzx eax, BYTE PTR [rip + ui_smode] ; mov BYTE PTR [rip + ui_smode], 0 ; jmp .Lck_r
.Lck_h: call .La17
.Lck_r: pop r14 ; pop r13 ; pop r12 ; ret

/* right button: replace the sound slot under the pointer */
.globl ui_rclick
ui_rclick:
    push r12 ; push r13 ; push r14 ; mov r12, rdi ; mov r13d, esi ; mov r14d, edx
    xor eax, eax ; cmp [rip + ui_help], al ; jne .Lck_r ; call .Lhit ; jc .Lrc_0 ; cmp eax, 22 ; jne .Lrc_0 ; mov esi, 1 ; jmp .Lck_a
.Lrc_0: xor eax, eax ; jmp .Lck_r

.globl ui_wheel
ui_wheel:
    push r12 ; push r13 ; push r14 ; push rbx ; mov r12, rdi ; mov r13d, esi ; mov r14d, edx ; mov ebx, ecx
    xor eax, eax ; cmp BYTE PTR [rip + ui_help], 1 ; je .Lwh_r ; jb .Lwh_u
    lea eax, [rbx + rbx*2] ; add eax, [rip + ui_ftop] ; mov edx, [rip + ui_fcnt] ; xor ecx, ecx ; sub edx, SG_ROWS ; cmovl edx, ecx ; call io_clamp
    mov [rip + ui_ftop], eax ; call .La_y ; jmp .Lwh_r
.Lwh_u:
    cmp r13d, CUE_X ; jl .Lwh_m ; cmp r14d, CUE_Y ; jl .Lwh_r ; cmp r14d, CUE_Y+CUE_H ; jge .Lwh_r
    call .Lsync ; lea eax, [rbx + rbx*2] ; add eax, [r12 + UI_LIST_SCROLL] ; call .Lscroll ; call .La_y ; jmp .Lwh_r
.Lwh_m: call .Lhit ; mov ecx, 0 ; jc .Lwh_0 ; cmp eax, 9 ; jne .Lwh_s
    mov [r12 + UI_LAST_KNOB], r9d ; mov esi, ebx ; neg esi ; mov eax, 18 ; call .Ldo_act ; jmp .Lwh_r
.Lwh_s: /* second sound's row: wheel up = higher, later in the list */
    mov esi, ebx ; neg esi ; cmp eax, 43 ; je .Lwh_t ; cmp eax, 36 ; je .Lwh_l ; ja .Lwh_0 ; cmp eax, 33 ; jb .Lwh_0 ; ja .Lwh_p ; mov esi, ebx ; jmp .Lwh_d
.Lwh_p: mov eax, 35
.Lwh_d: call .Ldo_act ; jmp .Lwh_r
.Lwh_t: lea esi, [rsi + rsi*4] ; jmp .Lwh_d
.Lwh_l: lea eax, [rsi + rsi*4] ; add eax, [rip + perf_level] ; call .Llev_s ; jmp .Lwh_r
.Lwh_0: xor eax, eax
.Lwh_r: pop rbx ; pop r14 ; pop r13 ; pop r12 ; ret

/* ui_tip_tick -> eax = 1 when the hovered control's label is due */
.globl ui_tip_tick
ui_tip_tick:
    cmp BYTE PTR [rip + ui_tip], 0 ; jne 1f ; cmp BYTE PTR [rip + ui_hact], 0 ; je 1f
    call io_clock_us ; sub rax, [rip + ui_hovt] ; cmp rax, 500000 ; jb 1f ; mov BYTE PTR [rip + ui_tip], 1 ; mov eax, 1 ; ret
1:  xor eax, eax ; ret

.globl ui_hover
ui_hover:
    push r13 ; push r14 ; mov r13d, esi ; mov r14d, edx
    call .Lhit ; jc .Lhv_0 ; imul ecx, r10d, 4 ; cmp eax, 22 ; je .Lhv_1 ; mov ecx, r10d
.Lhv_1: add ecx, r9d ; mov ch, cl ; lea edx, [rax + 1] ; mov cl, dl ; cmp eax, 11 ; jne .Lhv_s ; mov ch, 0       /* piano keys have no single rect */
    xor r8d, r8d ; jmp .Lhv_s
.Lhv_0: xor ecx, ecx ; xor r8d, r8d
.Lhv_s: xor eax, eax ; cmp r8, [rip + ui_hov] ; jne .Lhv_c ; cmp cx, [rip + ui_hact] ; je .Lhv_r
.Lhv_c: mov [rip + ui_hov], r8 ; mov [rip + ui_hact], cx
    cmp BYTE PTR [rip + ui_tip], 1 ; je 1f ; mov BYTE PTR [rip + ui_tip], 0                              /* a shown label follows the pointer at once */
1:  test cl, cl ; jnz 2f ; mov BYTE PTR [rip + ui_tip], 0
2:  call io_clock_us ; mov [rip + ui_hovt], rax ; mov eax, 1
.Lhv_r: pop r14 ; pop r13 ; ret

.globl ui_drag
ui_drag:
    push r12 ; mov r12, rdi ; mov r8d, [r12 + UI_DRAG_KNOB] ; cmp r8d, LEV_DRAG ; je .Ldg_l ; cmp r8d, KEY_DRAG ; je .Ldg_k ; cmp r8d, 8 ; ja .Ldn ; je .Ldg_b
    mov eax, [r12 + UI_DRAG_START_Y] ; sub eax, edx ; imul eax, eax, 10 ; cdq ; mov ecx, 9 ; idiv ecx ; add eax, [r12 + UI_DRAG_START_VAL]
    mov ecx, -100 ; mov edx, 100 ; call io_clamp
    cmp [r12 + UI_MACROS + r8], al ; je .Ldn
    mov [r12 + UI_MACROS + r8], al ; call .La_m ; pop r12 ; ret
.Ldg_l: call .Llev ; pop r12 ; ret
.Ldg_k: push r13 ; push r14 ; mov r13d, esi ; mov r14d, edx
    lea eax, [r13 - KEY_X0] ; cmp eax, 14*KEY_W ; jae 1f ; lea eax, [r14 - KEY_Y0] ; cmp eax, KEY_H ; jae 1f
    call .Lpiano ; cmp eax, [r12 + UI_DRAG_START_VAL] ; je 1f ; mov [r12 + UI_DRAG_START_VAL], eax
    push rax ; push rdx ; xor edi, edi ; call MOUSE_UP ; pop rdx ; pop rsi ; xor edi, edi ; call MOUSE_DOWN ; mov eax, 1 ; jmp 2f
1:  xor eax, eax
2:  pop r14 ; pop r13 ; pop r12 ; ret
.Ldg_b: call .Lbar ; pop r12 ; ret
.Ldn: xor eax, eax ; pop r12 ; ret

.globl ui_release
ui_release: mov DWORD PTR [rdi + UI_DRAG_KNOB], -1 ; xor eax, eax ; ret

/* ui_key(rdi=ctx, esi=keycode) -> eax: 0 ignored, 1 redraw, 2 quit */
.globl ui_key
ui_key:
    push r12 ; mov r12, rdi ; mov edi, esi
    cmp BYTE PTR [rip + ui_help], 1 ; jb .Lk_s ; ja .Lk_g ; call .La17 ; jmp .Lkr
.Lk_g: /* song panel */
    mov DWORD PTR [r12 + UI_SONG_MSG], 0 ; lea rcx, [rip + .Lkr] ; push rcx ; mov eax, [rip + ui_fsel]
    cmp esi, 9 ; je .La31 ; cmp esi, 32 ; je .La31 ; cmp esi, 22 ; je .Lfup
    cmp esi, 36 ; jne .Lk_g1 ; call .Lfsong ; jc .Lfenter ; jmp .Lsgo
.Lk_g1: dec eax ; cmp esi, 111 ; je .Lfmove ; add eax, 2 ; cmp esi, 116 ; je .Lfmove
    add eax, SG_ROWS-2 ; cmp esi, 117 ; je .Lfmove ; sub eax, 2*SG_ROWS-2 ; cmp esi, 112 ; je .Lfmove
    xor eax, eax ; cmp esi, 110 ; je .Lfmove ; mov eax, F_MAX ; cmp esi, 115 ; je .Lfmove
    mov eax, [rip + ui_fmode] ; inc eax ; cmp esi, 114 ; je .Lk_g2 ; inc eax ; cmp esi, 113 ; jne .La_n       /* Left, Right: sound choice */
.Lk_g2: mov ecx, 3 ; call .Ldiv_u ; mov [rip + ui_fmode], edx ; jmp .La_y
.Lk_s:
    lea r8, [rip + ui_query] ; mov ecx, [rip + ui_qlen]
    cmp BYTE PTR [rip + ui_smode], 0 ; je .Lk_n
    cmp esi, 9 ; je .Lk_cl ; cmp esi, 36 ; je .Lk_en ; cmp esi, 22 ; je .Lk_bs
    lea rdx, [rip + ui_ktxt] ; mov al, [rdx + rsi] ; test al, al ; jz .Lk_t
    cmp ecx, QUERY_MAX ; jae .Lk_0 ; mov [r8 + rcx], al ; inc ecx ; jmp .Lk_q
.Lk_bs: dec ecx ; js .Lk_0
.Lk_q:  mov BYTE PTR [r8 + rcx], 0 ; mov [rip + ui_qlen], ecx ; inc DWORD PTR [rip + ui_qgen] ; jmp .Lk_y
.Lk_en: mov BYTE PTR [rip + ui_smode], 0 ; mov DWORD PTR [rip + ui_home], 0 ; jmp .Lk_y
.Lk_cl: call .Lleave
.Lk_y:  call .La_y ; call .Lapply ; jmp .Lkr
.Lk_n:
    cmp esi, 24 ; je .Lk_x ; cmp esi, 9 ; jne .Lk_d ; or cl, [rip + ui_view] ; jnz .Lk_cl
.Lk_x:  mov eax, 2 ; jmp .Lkr
.Lk_d:  lea eax, [rsi - 10] ; cmp eax, 8 ; jae .Lk_t ; mov [r12 + UI_LAST_KNOB], eax ; jmp .Lk_y
.Lk_t:  lea r8, [rip + .Lkc_k] ; xor ecx, ecx
.Lk_l:  cmp ecx, N_KC ; jae .Lk_0 ; cmp [r8 + rcx], sil ; je .Lk_h ; inc ecx ; jmp .Lk_l
.Lk_h:
    movzx eax, BYTE PTR [r8 + N_KC + rcx] ; test al, 0x80 ; jnz .Lk_cmd
    mov esi, eax ; xor eax, eax ; call .Lkey_midi ; call .Lkn_go ; jmp .Lkr
.Lk_cmd:
    and eax, 0x7F ; mov esi, eax ; and esi, 1 ; lea esi, [rsi*2 - 1] ; shr eax, 1 ; call .Ldo_act ; jmp .Lkr
.Lk_0:  xor eax, eax
.Lkr:   pop r12 ; ret

.section .note.GNU-stack,"",@progbits
