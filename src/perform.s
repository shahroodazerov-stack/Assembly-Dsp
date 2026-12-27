/*
 * CELLULOID 86 — live performance layer (Chunk 1).
 * Polyphonic key/mouse/MIDI notes, sustain pedal, raw ALSA MIDI input,
 * live WAV takes and eight user sound slots.
 *
 * Convention shared with ui.s / x11.s: r12 = UI state (UI_* offsets).
 * Everything runs on the single UI/audio thread, so no locking is needed.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ PF_MIDI,       256            /* key ids: 0 mouse, 8..255 X keycodes, 256 + channel*128 + note MIDI */
.equ PF_KEYS,       256 + 16*128
.equ PF_DRUMS,      PF_MIDI + 9*128
.equ PD_MIDI,       0xFFFF         /* pedal bits: one per MIDI channel, then Shift */
.equ PD_SHIFT,      0x10000
.equ PF_NONE,       0xFFFF
.equ PF_VEL,        108            /* velocity of computer keys and mouse */
.equ PF_SLOTS,      8
.equ SL_SIZE,       16             /* u32 preset+1 (0 = empty), u8 voicing, second sound, split, level, s8 macros[8] */
.equ KC_SHIFT_L,    50
.equ KC_SHIFT_R,    62
.equ KC_RECORD,     54             /* C */
.equ KC_ARP,        49             /* grave accent */
.equ KC_BACKSPACE,  22
.equ KC_1,          10             /* 1..8 are 10..17 */
.equ KC_CTRL_L,     37
.equ KC_F2,         68
.equ KC_REPEATS,    100            /* cursor keys (>= 100) keep auto-repeat, */
.equ WAV_HDR,       44
.equ NR_pwrite64,   18
.equ NR_lseek,      8
.equ MF_TRACKS,     256
.equ MF_BLOCK,      384
.equ MF_MAX_GAP,    10*60*48000    /* no real song waits 10 min: a damaged delta must not fill the disk */
/* song state (rbp) */
.equ SM_WAV,    0
.equ SM_SCAN,   1
.equ SM_MIX,    2
.equ SG_TEMPO,  0                  /* us per quarter note */
.equ SG_SMPTE,  4
.equ SG_ACC,    8                  /* time not yet turned into frames, in frames * SG_DEN */
.equ SG_DEN,    16
.equ SG_TICK,   24
.equ SG_FRAC,   32                 /* frames held back so blocks stay multiples of 8 */
.equ SG_OUT,    40
.equ SG_BODY,   48                 /* first chunk after the header */
.equ SG_FEND,   56                 /* end of the file */
.equ SG_MACROS, 64
.equ SG_PARTS,  72
.equ SG_LEN,    80                 /* song length in frames */
.equ SG_MIX,    88                 /* f32 stereo mix */
.equ SG_CAP,    96                 /* mix size in frames */
.equ SG_POS,    104
.equ SG_GCUR,   112                /* f32 left, right */
.equ SG_GTGT,   120
.equ SG_PROG,   128                /* u8[16] instrument per channel */
.equ SG_CUES,   144                /* u16[16] */
.equ SG_CUE,    176
.equ SG_MODE,   180
.equ SG_MASK,   184                /* channels that sound */
.equ SG_USED,   188                /* channels that play notes */
.equ SG_VOL,    192                /* u8 CC7, CC11, CC10 */
.equ SG_EXPR,   193
.equ SG_PAN,    194
.equ SG_SEAT,   195                /* this part's place until the song sends CC10 */
.equ SG_TRIM,   196                /* u32, 16 = unity */
.equ SG_NOW,    200                /* song frames played in this pass */
.equ SG_LASTOFF, 208
.equ SG_LASTON, 216
.equ SG_LEAD,   224                /* frames this part starts early, as it speaks that late */
.equ SG_LMAX,   228                /* the most any part of the band does */
.equ SG_HELD,   232
.equ SG_ONDLY,  236                /* delay of the last note-on: chord notes share it */
.equ SG_COUNT,  240
.equ SG_QN,     244                /* events waiting in perf_q */
.equ SG_SIZE,   248
.equ Q_MAX,     512
.equ PV,        4                  /* sounds one channel can take in a song */
.equ PB_N,      240                /* 5 ms */
.equ PB_BLOCKS, 240                /* 1.2 s probe */
.equ PB_MAX,    19200              /* slow parts lead by at most 400 ms */
.equ MF_TAIL,       60*48000       /* room for the last part's release and reverb */
.equ MF_MAX_MIX,    2*3600*48000   /* part mixes live in memory: 8 bytes per frame */
.equ MAP_NORESERVE, 0x4000
.equ MF_QUIET,      48000          /* a song ends after 1 s of digital silence */
.equ TK_PTR,        0              /* next byte; 0 = track finished */
.equ TK_END,        8
.equ TK_TICK,       16             /* absolute tick of the next event */
.equ TK_ST,         24             /* running status */
.equ TK_SIZE,       32
.equ O_NONBLOCK,    2048
.equ O_TAKE,        193            /* O_WRONLY | O_CREAT | O_EXCL: never overwrite a take */

.section .rodata.str,"a",@progbits
.Lenv_midi: .asciz "CELLULOID_MIDI"
.Lenv_home: .asciz "HOME"
.Lfmt_midi: .asciz "/dev/snd/midiC%uD%u"
.Lfmt_slot: .asciz "%s/.celluloid86"
.Lmsg_drums: .asciz "Channel 10: drum kit\n"
.Lfmt_part: .asciz "Channel %u: %4 %s\n"
.Lfmt_last: .asciz "%s/.celluloid86.last"
.Lfmt_fav:  .asciz "%s/.celluloid86.fav"
.Lfmt_take: .asciz "celluloid86-take-%3.wav"

.section .rodata
.balign 8
.Lmx_k:     .float 0.002, 0.002    /* 10 ms gain glide */
.Lmx_unity: .float 12700
.Lmx_16:    .float 0.0625
.Lmx_pan:   .float 63
.Lmx_one:   .float 1
.Lmx_zero:  .float 0
.Lmx_top:   .float 29000           /* -1.06 dBFS */
.macro tex n, t
    .fill \n, 1, \t
.endm
/* General MIDI instrument -> sound texture */
.Lgm_tex:
    tex 4, 0  ; tex 2, 2 ; tex 2, 0  ; tex 6, 2  ; tex 1, 3 ; tex 1, 7      /* pianos; mallets and music box, tubular bells, dulcimer */
    tex 5, 9  ; tex 2, 8 ; tex 1, 9 ; tex 5, 7 ; tex 2, 0 ; tex 1, 7 ; tex 8, 13  /* organs, guitars (overdrive and distortion on the sustaining saw voice), basses */
    tex 5, 1  ; tex 2, 7  ; tex 1, 15                /* bowed strings, pizzicato and harp, timpani */
    tex 4, 1  ; tex 3, 6  ; tex 1, 15 ; tex 2, 5 ; tex 1, 8 ; tex 5, 5     /* string ensembles, voices, orchestra hit, brass */
    tex 16, 8 ; tex 8, 10 ; tex 3, 14 ; tex 1, 6 ; tex 4, 14   /* reeds and flutes, leads, pads with a choir pad */
    tex 8, 14 ; tex 8, 7  ; tex 8, 15 ; tex 8, 11    /* effects, plucked world, percussive, noises */
.if . - .Lgm_tex != 128 ; .error "GM table must cover 128 instruments" ; .endif
.macro seat n, pan, trim
    .rept \n ; .byte 64 + \pan, \trim ; .endr
.endm
/* General MIDI instrument -> seat on stage (CC10 units from the centre, minus = left) and level (16 = as is).
 * The levels even out how loud the textures are in each instrument's own register. */
.Lgm_seat:
    seat 4, -18, 19 ; seat 2, -18, 9 ; seat 2, -18, 19 ; seat 4, -29, 16 ; seat 1, -29, 56 ; seat 3, -29, 16 ; seat 5, 0, 11 ; seat 2, 0, 16 ; seat 1, 0, 11               /* piano, mallets, organ */
    seat 4, 25, 34  ; seat 1, 25, 42  ; seat 3, 25, 16  ; seat 1, 0, 23 ; seat 5, 0, 29 ; seat 2, 0, 23  /* guitars (mellow pluck, so turned up), basses; basses sit 3 dB under even (songs were far heavier below 60 Hz than orchestras) */
    seat 1, -47, 14 ; seat 1, 18, 18 ; seat 1, 40, 18 ; seat 1, 28, 40   /* violin, viola, cello, contrabass */
    seat 2, -14, 18  ; seat 1, -50, 19 ; seat 1, -25, 16             /* tremolo and pizzicato strings, harp, timpani */
    seat 4, -14, 16  ; seat 3, 0, 14 ; seat 1, 0, 16                 /* string ensembles, voices, orchestra hit */
    seat 1, 25, 20  ; seat 1, 43, 28 ; seat 1, 28, 23 ; seat 1, 25, 20   /* trumpet, trombone, tuba, muted trumpet */
    seat 1, -36, 28 ; seat 3, 29, 28                                /* horn, brass sections */
    seat 4, 22, 32  ; seat 2, -14, 23 ; seat 1, 29, 16 ; seat 1, 18, 19   /* saxophones, oboes, bassoon, clarinet */
    seat 8, -22, 21 ; seat 48, 0, 16                                /* flutes; synths, world, percussion, noises */
.if . - .Lgm_seat != 256 ; .error "GM seats must cover 128 instruments" ; .endif

.section .bss
.balign 8
perf_kn:        .space PF_KEYS * 2     /* per key: note | voicing << 8, PF_NONE = silent */
perf_mute:      .space 16             /* the muted trumpet filter's last inputs */
perf_kst:       .space 256             /* X keys: 0 up, 1 down, 2/3 release pending */
.globl perf_cnt
perf_cnt:       .space 128             /* keys currently holding each pitch */
perf_sus:       .space 128             /* pitches ringing only because of the pedal */
.globl perf_slots, perf_wav, perf_take
perf_slots:     .space PF_SLOTS * SL_SIZE
perf_slot_path: .space 256             /* empty = HOME unusable, slots last for the session */
.globl perf_favs
perf_favs:      .space PRESET_COUNT / 8 /* favourite cues, one bit each */
perf_fav_path:  .space 256
perf_last_path: .space 256
.globl perf_last
perf_last:      .space SL_SIZE         /* the sound in use when the program was closed, stored like a slot */
perf_midi_buf:  .space 64
perf_wav:       .space WAV_HDR
.balign 32
perf_blk:       .space MF_BLOCK * 4
perf_q:         .space Q_MAX * 16      /* delayed song events: due frame, message */
perf_env:       .space PB_BLOCKS * 8    /* probe note loudness per 5 ms */
perf_lead:      .space PV * 16 * 4      /* frames each part starts early */
perf_note:      .space 16               /* first note of each channel's part in this round */
perf_vnote:     .space PV * 16
perf_vprog:     .space PV * 16          /* [round][channel] instrument */
perf_vused:     .space PV * 4           /* channels with a part in that round */
perf_cur:       .space 16               /* instrument each channel is on as the song plays */
perf_lrow:      .space 8                /* this round's leads */
perf_k:         .space 4                /* round being played */
perf_nv:        .space 4                /* rounds: most instruments any channel takes */
perf_ui:        .space UI_SIZE         /* stand-in UI state for offline renders */
perf_trk:       .space MF_TRACKS * TK_SIZE
.balign 4
perf_up_ms:     .space 4               /* X time of the last key release */
.globl perf_soft, perf_pedal, perf_engine
perf_soft:      .space 4               /* MIDI channels with CC67 down, bit 16 = Left Ctrl */
perf_pedal:     .space 4               /* PD_* bits currently down */
perf_engine:    .space 4               /* preset loaded in the engine + 1 */
.globl perf_drums
perf_drums:     .space 4               /* 1 = every key, click and MIDI channel plays the drum kit */
.globl perf_nheld, perf_midi_fd1, perf_rec_on, perf_msg
perf_nheld:     .space 4               /* keys held */
perf_midi_fd1:  .space 4               /* fd + 1, 0 = closed */
perf_midi_try:  .space 4
perf_midi_st:   .space 4               /* running status */
perf_swell:     .space 4               /* mod wheel, key pressure: 0..127 */
perf_midi_d1:   .space 4               /* first data byte + 1, 0 = none */
perf_rec_on:    .space 4               /* user wants to record */
perf_rec_fd1:   .space 4
perf_msg:       .space 4               /* note until the next key or click: 1 slot saved, 2 take saved, 3 take failed, 4 phrase saved, 5 no phrase, 6 loop saved, 7 no loop */
perf_take:      .space 4               /* number of the last take */
.balign 8
.globl perf_prog
perf_prog:      .space 8               /* 0, or where a song render counts: u64 frames done, frames expected */

.section .text

/* perf_reset(edi = preset in the engine, -1 = unknown): forget all notes after dsp_init. */
.globl perf_reset
perf_reset:
    inc edi ; mov [rip + perf_engine], edi
    lea rdi, [rip + perf_kn] ; mov eax, -1 ; mov ecx, PF_KEYS / 2 ; rep stosd
    lea rdi, [rip + perf_cnt] ; xor eax, eax ; mov ecx, 64 ; rep stosd
    mov [rip + perf_nheld], eax ; ret

/* perf_quiet(r12): drop held keys, pedals and pitch bend, so an offline render starts clean. */
.globl perf_quiet
perf_quiet:
    call drum_init ; call .Lmidi_panic ; and QWORD PTR [rip + dsp_bend_tgt], 0 ; and QWORD PTR [rip + dsp_swell_tgt], 0 ; mov edi, -1 ; xor esi, esi ; call perf_pedal_set ; jmp lay_quiet

/* perf_init(r12): load the user slots. */
.globl perf_init
perf_init:
    push rbx ; sub rsp, 16
    call drum_init ; mov edi, -1 ; call perf_reset ; mov DWORD PTR [rip + perf_level], 70 ; mov DWORD PTR [rip + arp_div], 2
    lea rdi, [rip + .Lenv_home] ; call io_getenv ; test rax, rax ; jz .Lpi_r
    mov [rsp], rax ; mov rdi, rax ; call io_strlen ; cmp rax, 200 ; ja .Lpi_r
    lea rdi, [rip + perf_slot_path] ; lea rsi, [rip + .Lfmt_slot] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rip + perf_fav_path] ; lea rsi, [rip + .Lfmt_fav] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rip + perf_last_path] ; lea rsi, [rip + .Lfmt_last] ; mov rdx, rsp ; call io_fmt
    mov eax, NR_open ; lea rdi, [rip + perf_fav_path] ; xor esi, esi ; syscall ; test eax, eax ; js .Lpi_s ; mov ebx, eax
    mov edi, ebx ; lea rsi, [rip + perf_favs] ; mov edx, PRESET_COUNT / 8 ; call io_read_all ; mov edi, ebx ; call io_close
.Lpi_s:
    mov eax, NR_open ; lea rdi, [rip + perf_slot_path] ; xor esi, esi ; syscall
    test eax, eax ; js .Lpi_r ; mov ebx, eax
    mov edi, ebx ; lea rsi, [rip + perf_slots] ; mov edx, PF_SLOTS * SL_SIZE ; call io_read_all
    mov edi, ebx ; call io_close
.Lpi_r: add rsp, 16 ; pop rbx ; ret

/* .Lexpand(edi = note, esi = voicing, rcx = dst) -> eax = count */
.Lexpand: mov edx, [r12 + UI_CATEGORY]
    mov eax, [rip + perf_engine] ; dec eax ; js .Lex_go ; mov edx, eax ; shr edx, 8
.Lex_go: jmp dsp_voicing_notes

/* perf_press(edi = key id, esi = note, edx = velocity) -> eax = 1 */
.globl perf_press
perf_press:
    cmp DWORD PTR [rip + perf_soft], 0 ; je 1f ; lea edx, [rdx + rdx*4] ; add edx, 7 ; shr edx, 3           /* soft pedal: 5/8 */
1:
    lea eax, [rdi - PF_DRUMS] ; cmp eax, 128 ; jb .Lpp_dr                  /* MIDI channel 10 */
    cmp DWORD PTR [rip + perf_drums], 0 ; je .Lpp_nt ; cmp edi, PF_MIDI ; jae .Lpp_dr ; sub esi, 24   /* C4 of the computer keys = kick */
.Lpp_dr: call log_first ; call log_drum ; mov edi, esi ; mov esi, edx ; call drum_hit ; or DWORD PTR [r12 + UI_PLAYING], 2 ; mov eax, 1 ; ret
.Lpp_nt:
    push rbx ; push r13 ; push r14 ; push r15 ; sub rsp, 24
    mov r13d, edi ; mov r14d, esi ; mov r15d, edx ; mov [rip + arp_vel], edx
    call log_first ; call perf_release
    mov edi, r13d ; mov esi, r14d ; mov edx, r15d ; call lay_press ; test eax, eax ; jnz .Lpp_n
    mov ebx, [r12 + UI_CUR_PRESET] ; lea eax, [rbx + 1] ; cmp eax, [rip + perf_engine] ; je .Lpp_go
    mov edi, 0xB0 ; mov esi, 123 ; xor edx, edx ; call log_note
    mov edi, ebx ; call preset_get ; mov rdi, rax ; call dsp_init
    lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros
    mov edi, ebx ; call perf_reset
.Lpp_go:
    mov esi, [r12 + UI_VOICING] ; mov eax, esi ; shl eax, 8 ; or eax, r14d
    lea rcx, [rip + perf_kn] ; mov [rcx + r13*2], ax ; inc DWORD PTR [rip + perf_nheld]
    mov edi, r14d ; mov rcx, rsp ; call .Lexpand ; mov ebx, eax ; xor r13d, r13d
.Lpp_l:
    movzx edi, BYTE PTR [rsp + r13]
    lea rcx, [rip + perf_cnt] ; inc BYTE PTR [rcx + rdi]
    cmp BYTE PTR [rcx + 128 + rdi], 0 ; je .Lpp_on      /* re-strike of a pedalled pitch: damp it first */
    mov BYTE PTR [rcx + 128 + rdi], 0 ; cmp DWORD PTR [rip + arp_mode], 0 ; jne .Lpp_on ; call dsp_note_off
.Lpp_on:
    cmp DWORD PTR [rip + arp_mode], 0 ; jne 1f
    movzx esi, BYTE PTR [rsp + r13] ; mov edx, r15d ; mov edi, 0x90 ; call log_note ; call dsp_note_on
1:  inc r13d ; cmp r13d, ebx ; jb .Lpp_l

.Lpp_n:
    test DWORD PTR [r12 + UI_PLAYING], 1 ; jnz .Lpp_r   /* play over a latched audition without moving it */
    mov [r12 + UI_NOTE], r14d
.Lpp_r:
    or DWORD PTR [r12 + UI_PLAYING], 2 ; mov eax, 1
    add rsp, 24 ; pop r15 ; pop r14 ; pop r13 ; pop rbx ; ret

/* perf_release(edi = key id) */
.globl perf_release
perf_release:
    call lay_release
    lea rcx, [rip + perf_kn] ; movzx eax, WORD PTR [rcx + rdi*2] ; cmp eax, PF_NONE ; je .Lpl_0
    mov WORD PTR [rcx + rdi*2], PF_NONE ; dec DWORD PTR [rip + perf_nheld]
    push rbx ; push r13 ; sub rsp, 24
    movzx edi, al ; movzx esi, ah ; mov rcx, rsp ; call .Lexpand ; mov ebx, eax ; xor r13d, r13d
.Lpl_l:
    movzx edi, BYTE PTR [rsp + r13] ; lea rcx, [rip + perf_cnt]
    dec BYTE PTR [rcx + rdi] ; jnz .Lpl_n ; cmp DWORD PTR [rip + arp_mode], 0 ; jne 2f ; mov esi, edi ; mov edi, 0x80 ; xor edx, edx ; call log_note ; mov edi, esi
2:
    cmp DWORD PTR [rip + perf_pedal], 0 ; je .Lpl_off
    mov BYTE PTR [rcx + 128 + rdi], 1 ; jmp .Lpl_n
.Lpl_off: cmp DWORD PTR [rip + arp_mode], 0 ; jne .Lpl_n ; call .Lnote_off
.Lpl_n: inc r13d ; cmp r13d, ebx ; jb .Lpl_l
    add rsp, 24 ; pop r13 ; pop rbx
.Lpl_0: ret

/* dsp_note_off(0) means "all notes", so pitch 0 must never reach it (voicings clamp to >= 12). */
.Lnote_off: test edi, edi ; jz .Lpl_0 ; jmp dsp_note_off

/* perf_pedal_set(edi = bit mask, esi = 0/1) */
.globl perf_pedal_set
perf_pedal_set:
    call lay_pedal
    mov eax, [rip + perf_pedal] ; mov ecx, eax ; or eax, edi ; test esi, esi ; jnz .Lpd_s ; xor eax, edi
.Lpd_s: mov [rip + perf_pedal], eax ; test eax, eax ; setnz al ; test ecx, ecx ; setnz cl ; cmp al, cl ; je 1f
    movzx edx, al ; neg edx ; and edx, 127 ; mov esi, 64 ; mov edi, 0xB0 ; call log_note
1:  mov eax, [rip + perf_pedal] ; test eax, eax ; jnz .Lpl_0
    push rbx ; xor ebx, ebx
.Lpd_l:
    lea rcx, [rip + perf_sus] ; cmp BYTE PTR [rcx + rbx], 0 ; je .Lpd_n
    mov BYTE PTR [rcx + rbx], 0 ; cmp BYTE PTR [rcx + rbx - 128], 0 ; jne .Lpd_n
    mov edi, ebx ; call .Lnote_off
.Lpd_n: inc ebx ; cmp ebx, 128 ; jb .Lpd_l
    pop rbx ; ret

/* .Lrelease_range(edi = first id, esi = end id) */
.Lrelease_range:
    push rbx ; push r13 ; mov ebx, edi ; mov r13d, esi
.Lrr_l: mov edi, ebx ; call perf_release ; inc ebx ; cmp ebx, r13d ; jb .Lrr_l
    pop r13 ; pop rbx ; ret

/* perf_key_down(esi = X keycode, edx = X time) -> eax = 1 redraw, 0 handled silently, -1 not ours */
.globl perf_key_down
perf_key_down:
    mov DWORD PTR [rip + perf_msg], 0
    lea rcx, [rip + perf_kst] ; movzx eax, BYTE PTR [rcx + rsi] ; mov BYTE PTR [rcx + rsi], 1
    cmp eax, 2 ; jb .Lkd_m ; sub edx, [rip + perf_up_ms] ; cmp edx, 2 ; jbe .Lkd_m ; xor eax, eax
.Lkd_m:
    cmp WORD PTR [rip + ui_smode], 0 ; jne .Lkd_ui         /* ui_smode or ui_help: typing, not playing */
    test eax, eax ; jz .Lkd_new ; cmp esi, KC_REPEATS ; jae .Lkd_ui
    lea eax, [rsi - 20] ; cmp eax, 2 ; jb .Lkd_ui           /* and so do - = [ ] */
    lea eax, [rsi - 34] ; cmp eax, 2 ; jae .Lkd_0
.Lkd_ui: mov eax, -1 ; ret
.Lkd_new:
    cmp esi, KC_SHIFT_L ; je .Lkd_ped ; cmp esi, KC_SHIFT_R ; je .Lkd_ped
    cmp esi, KC_CTRL_L ; jne 1f ; bts DWORD PTR [rip + perf_soft], 16 ; jmp .Lkd_r1
1:
    cmp esi, KC_RECORD ; je perf_rec_toggle
    cmp esi, KC_BACKSPACE ; jne 1f ; mov al, [rcx + KC_SHIFT_L] ; or al, [rcx + KC_SHIFT_R] ; jnz loop_redo
1:  lea eax, [rsi - KC_1] ; cmp eax, 8 ; jae 1f ; cmp eax, [rip + loop_layers] ; jae 1f
    mov dl, [rcx + KC_SHIFT_L] ; or dl, [rcx + KC_SHIFT_R] ; jz 1f ; mov esi, eax ; jmp loop_mute
1:  cmp esi, KC_ARP ; jne 1f ; test DWORD PTR [rip + perf_soft], PD_SHIFT ; jnz arp_octaves ; mov al, [rcx + KC_SHIFT_L] ; or al, [rcx + KC_SHIFT_R] ; jz arp_cycle ; jmp arp_speed
1:
    lea eax, [rsi - KC_F2] ; cmp eax, PF_SLOTS ; jae .Lkd_ui
    mov dl, [rcx + KC_SHIFT_L] ; or dl, [rcx + KC_SHIFT_R] ; jz .Lrecall ; jmp .Lstore
.Lkd_ped: mov edi, PD_SHIFT ; mov esi, 1 ; call perf_pedal_set
.Lkd_r1: mov eax, 1 ; ret                /* a pedal: redraw, to show it */
.Lkd_0: xor eax, eax ; ret

/* perf_key_up(esi = X keycode, edx = X time): only marks it. Auto-repeat sends release+press pairs,
 * with one timestamp, so perf_tick releases the note once a full loop pass brought no
 * press, and perf_key_down tells a quick second tap from a repeat by its later time. */
.globl perf_key_up
perf_key_up:
    lea rcx, [rip + perf_kst] ; cmp BYTE PTR [rcx + rsi], 0 ; je .Lku_r ; mov BYTE PTR [rcx + rsi], 2 ; mov [rip + perf_up_ms], edx
.Lku_r: ret

/* perf_focus_out: key releases now go to another window, so let go of everything. */
.globl perf_focus_out
perf_focus_out:
    lea rdi, [rip + perf_kst] ; xor eax, eax ; mov ecx, 64 ; rep stosd
    xor edi, edi ; mov esi, PF_MIDI ; call .Lrelease_range
    btr DWORD PTR [rip + perf_soft], 16 ; mov edi, PD_SHIFT ; xor esi, esi ; jmp perf_pedal_set

/* perf_tick(r12): once per main-loop pass. Returns eax = 1 when the UI should redraw. */
.globl perf_tick
perf_tick:
    push rbx ; push r13 ; xor ebx, ebx ; xor r13d, r13d
.Ltk_l:
    lea rcx, [rip + perf_kst] ; cmp BYTE PTR [rcx + rbx], 2 ; jb .Ltk_n
    inc BYTE PTR [rcx + rbx] ; cmp BYTE PTR [rcx + rbx], 4 ; jb .Ltk_n
    mov BYTE PTR [rcx + rbx], 0 ; mov r13d, 1
    cmp ebx, KC_CTRL_L ; jne 1f ; btr DWORD PTR [rip + perf_soft], 16 ; jmp .Ltk_n
1:  cmp ebx, KC_SHIFT_L ; je .Ltk_p ; cmp ebx, KC_SHIFT_R ; je .Ltk_p
    mov edi, ebx ; call perf_release ; jmp .Ltk_n
.Ltk_p: mov edi, PD_SHIFT ; xor esi, esi ; call perf_pedal_set
.Ltk_n: inc ebx ; cmp ebx, 256 ; jb .Ltk_l
    call .Lmidi_poll ; or eax, r13d ; pop r13 ; pop rbx ; ret

/* ------------------------------------------------------------------ */
/* Raw ALSA MIDI input                                                 */
/* ------------------------------------------------------------------ */
.Lmidi_open1: mov esi, O_NONBLOCK ; mov eax, NR_open ; syscall ; test eax, eax ; js .Lmo_r
    inc eax ; mov [rip + perf_midi_fd1], eax ; mov QWORD PTR [rip + perf_midi_st], 0
.Lmo_r: ret

/* First readable port wins; CELLULOID_MIDI names another. Unplugged ports are retried. */
.Lmidi_open:
    mov eax, [rip + perf_midi_try] ; inc DWORD PTR [rip + perf_midi_try] ; test eax, 127 ; jnz .Lmo_r
    lea rdi, [rip + .Lenv_midi] ; call io_getenv ; mov rdi, rax ; test rax, rax ; jnz .Lmidi_open1
    push rbx ; sub rsp, 64 ; xor ebx, ebx
.Lmo_l:
    mov eax, ebx ; shr eax, 2 ; mov [rsp], rax ; mov eax, ebx ; and eax, 3 ; mov [rsp + 8], rax
    lea rdi, [rsp + 16] ; lea rsi, [rip + .Lfmt_midi] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rsp + 16] ; call .Lmidi_open1 ; jns .Lmo_d
    inc ebx ; cmp ebx, 64 ; jb .Lmo_l
.Lmo_d: add rsp, 64 ; pop rbx ; ret

.Lmidi_poll:
    push rbx ; push r13 ; push r14 ; xor r14d, r14d
    cmp DWORD PTR [rip + perf_midi_fd1], 0 ; jne .Lmp_rd ; call .Lmidi_open ; mov r14d, [rip + perf_midi_fd1]   /* connected: redraw */
.Lmp_rd:
    mov edi, [rip + perf_midi_fd1] ; dec edi ; js .Lmp_r
    lea rsi, [rip + perf_midi_buf] ; mov edx, 64 ; xor eax, eax ; syscall
    cmp rax, -11 ; je .Lmp_r ; cmp rax, -4 ; je .Lmp_r ; test rax, rax ; jle .Lmp_cl
    mov r13d, eax ; xor ebx, ebx
.Lmp_b: lea rcx, [rip + perf_midi_buf] ; movzx eax, BYTE PTR [rcx + rbx]
    cmp eax, 0xF8 ; jae .Lmp_n ; mov r14d, 1 ; call .Lmidi_byte   /* clock / active sensing: no redraw */
.Lmp_n: inc ebx ; cmp ebx, r13d ; jb .Lmp_b ; jmp .Lmp_rd
.Lmp_cl:                                               /* unplugged: no stuck notes */
    mov edi, [rip + perf_midi_fd1] ; dec edi ; call io_close ; mov DWORD PTR [rip + perf_midi_fd1], 0 ; mov r14d, 1
    call .Lmidi_panic
.Lmp_r: mov eax, r14d ; pop r14 ; pop r13 ; pop rbx ; ret

.Lmidi_panic:
    mov edi, 8192 ; call dsp_set_bend ; xor edi, edi ; mov [rip + perf_swell], di ; call dsp_set_swell ; mov edi, 127 ; call dsp_set_expr ; xor edi, edi ; call dsp_set_half
    mov edi, PF_MIDI ; mov esi, PF_KEYS ; call .Lrelease_range
    and DWORD PTR [rip + perf_soft], PD_SHIFT ; mov edi, PD_MIDI ; xor esi, esi ; jmp perf_pedal_set

/* .Lmidi_byte(eax = byte): every channel plays, running status; the caller drops real-time bytes */
/* perf_midi_msg(edi, esi, edx = status and two data bytes; r12): one whole message, for the plugin */
.globl perf_midi_msg
perf_midi_msg:
    push rdx ; push rsi ; mov eax, edi ; call .Lmidi_byte ; pop rax ; call .Lmidi_byte ; pop rax
.Lmidi_byte:
    test al, 0x80 ; jz .Lmb_d
    cmp eax, 0xF0 ; jb .Lmb_s ; xor eax, eax            /* SysEx and system common: skip their data */
.Lmb_s: mov [rip + perf_midi_st], eax ; mov DWORD PTR [rip + perf_midi_d1], 0
.Lmb_r: ret
.Lmb_d:
    mov edx, [rip + perf_midi_st] ; and edx, 0xF0 ; jz .Lmb_r
    cmp edx, 0xC0 ; je .Lmb_pc ; cmp edx, 0xD0 ; je .Lmb_at
    mov ecx, [rip + perf_midi_d1] ; test ecx, ecx ; jnz .Lmb_2
    inc eax ; mov [rip + perf_midi_d1], eax ; ret
.Lmb_pc:                                               /* program change 1..8 recalls My sounds; not from the kit */
    cmp eax, PF_SLOTS ; jae .Lmb_r ; cmp BYTE PTR [rip + perf_midi_st], 0xC9 ; je .Lmb_r ; call .Lslot ; jmp .Lrecall_d
.Lmb_2:
    mov DWORD PTR [rip + perf_midi_d1], 0 ; dec ecx ; mov r8d, [rip + perf_midi_st] ; and r8d, 15
    mov edi, r8d ; shl edi, 7 ; lea edi, [rdi + rcx + PF_MIDI]
    cmp edx, 0x80 ; je perf_release
    cmp edx, 0x90 ; jne .Lmb_cc ; test eax, eax ; jz perf_release
    mov esi, ecx ; mov edx, eax ; jmp perf_press
.Lmb_cc:
    cmp edx, 0xE0 ; jne .Lmb_ct
    mov esi, eax ; shl esi, 8 ; or esi, ecx ; shl esi, 8 ; or esi, 0xE0 ; xor edi, edi ; push rax ; call log_ctrl ; pop rax ; shl eax, 7 ; lea edi, [rax + rcx] ; jmp dsp_set_bend   /* pitch bend */
.Lmb_ct:
    cmp edx, 0xA0 ; je .Lmb_at ; cmp edx, 0xB0 ; jne .Lmb_r
    cmp ecx, 67 ; jne 1f ; btr DWORD PTR [rip + perf_soft], r8d ; cmp eax, 64 ; jb .Lmb_r ; bts DWORD PTR [rip + perf_soft], r8d ; ret
1:  cmp ecx, 64 ; jne .Lmb_c1 ; xor edi, edi ; bts edi, r8d ; push rdi ; push rax ; lea edi, [rax - 32] ; cmp edi, 64 ; setb dil ; movzx edi, dil ; call dsp_set_half ; pop rax ; pop rdi
    xor esi, esi ; cmp eax, 96 ; setae sil ; jmp perf_pedal_set               /* 32..95 = half pedal */
.Lmb_c1:
    cmp ecx, 1 ; jne .Lmb_c2                            /* mod wheel -> Motion macro 0..+100 */
    mov esi, eax ; shl esi, 16 ; or esi, 0x01B0 ; mov edi, 1 ; push rax ; call log_ctrl ; pop rax
    mov [rip + perf_swell], al ; call .Lswell
    imul eax, eax, 100 ; xor edx, edx ; mov ecx, 127 ; div ecx
    mov [r12 + UI_MACROS + 4], al ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1 ; ret
.Lmb_at: mov esi, eax ; shl esi, 8 ; or esi, 0xD0 ; mov edi, 2 ; push rax ; call log_ctrl ; pop rax
    mov [rip + perf_swell + 1], al                 /* key pressure, channel or per key */
.Lswell:                                                /* the stronger of wheel and pressure; keeps eax */
    movzx edi, BYTE PTR [rip + perf_swell] ; movzx ecx, BYTE PTR [rip + perf_swell + 1]
    cmp edi, ecx ; cmovb edi, ecx ; jmp dsp_set_swell
.Lmb_c2: cmp ecx, 11 ; jne .Lmb_c3                     /* expression */
    mov esi, eax ; shl esi, 16 ; or esi, 0x0BB0 ; mov edi, 3 ; push rax ; call log_ctrl ; pop rax ; mov edi, eax ; jmp dsp_set_expr
.Lmb_c3: cmp ecx, 121 ; jne .Lmb_c4 ; mov edi, 127 ; jmp dsp_set_expr   /* reset all controllers */
.Lmb_c4: cmp ecx, 120 ; je .Lmb_off ; cmp ecx, 123 ; jne .Lmb_r
.Lmb_off:                                               /* this channel's notes and pedal only */
    btr DWORD PTR [rip + perf_soft], r8d ; push r8 ; mov edi, r8d ; shl edi, 7 ; add edi, PF_MIDI ; lea esi, [rdi + 128] ; call .Lrelease_range
    pop r8 ; xor edi, edi ; bts edi, r8d ; xor esi, esi ; jmp perf_pedal_set

/* ------------------------------------------------------------------ */
/* Live WAV takes                                                      */
/* ------------------------------------------------------------------ */
.globl perf_rec_toggle
perf_rec_toggle: xor DWORD PTR [rip + perf_rec_on], 1 ; mov eax, 1 ; ret

/* perf_rec_sync(edi = live output running): open or close the file to match perf_rec_on. */
.globl perf_rec_sync
perf_rec_sync:
    test edi, edi ; jnz .Lrs_ok ; mov [rip + perf_rec_on], edi
.Lrs_ok:
    mov edi, [rip + perf_rec_fd1]
    cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lrs_cl
    test edi, edi ; jnz .Lrs_r
    push rbx ; sub rsp, 48 ; xor ebx, ebx
.Lrs_l:
    inc ebx ; cmp ebx, 999 ; ja .Lrs_f ; call log_take_free ; test eax, eax ; jz .Lrs_l
    mov [rsp], rbx ; lea rdi, [rsp + 8] ; lea rsi, [rip + .Lfmt_take] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rsp + 8] ; mov esi, O_TAKE ; mov edx, 420 ; mov eax, NR_open ; syscall
    cmp eax, -17 ; je .Lrs_l ; test eax, eax ; js .Lrs_f
    mov [rip + perf_take], ebx ; call .Lwav_begin ; js .Lrs_f ; call log_start ; mov DWORD PTR [rip + log_take], 1 ; jmp .Lrs_d
.Lrs_f: mov DWORD PTR [rip + perf_rec_on], 0 ; mov DWORD PTR [rip + perf_msg], 3
.Lrs_d: add rsp, 48 ; pop rbx
.Lrs_r: ret
.Lrs_cl: test edi, edi ; jz .Lrs_r ; mov DWORD PTR [rip + perf_rec_fd1], 0 ; mov DWORD PTR [rip + perf_msg], 2 ; dec edi ; call io_close ; jmp log_take_save

/* .Lwav_begin(eax = new file) -> SF set on write error */
.Lwav_begin:
    lea edx, [rax + 1] ; mov [rip + perf_rec_fd1], edx
    lea rsi, [rip + main_wav_tpl] ; lea rdi, [rip + perf_wav] ; mov ecx, WAV_HDR ; rep movsb
    mov DWORD PTR [rip + perf_wav + 4], 36
    mov edi, eax ; lea rsi, [rip + perf_wav] ; mov edx, WAV_HDR ; call io_write_all
    test rax, rax ; ret

/* perf_rec_write(rdi = s16 stereo, esi = frames). The header is refreshed with every
 * block, so a take stays playable even if the program is killed. */
.globl perf_rec_write
perf_rec_write:
    call log_time
    mov ecx, [rip + perf_rec_fd1] ; test ecx, ecx ; jz .Lrs_r
    push rbx ; push r13 ; lea ebx, [rcx - 1] ; lea r13d, [rsi*4]
    mov rsi, rdi ; mov edx, r13d ; mov edi, ebx ; call io_write_all ; test rax, rax ; js .Lrw_f
    add [rip + perf_wav + 4], r13d ; add [rip + perf_wav + 40], r13d
    mov eax, NR_pwrite64 ; mov edi, ebx ; lea rsi, [rip + perf_wav] ; mov edx, WAV_HDR ; xor r10d, r10d ; syscall
    cmp DWORD PTR [rip + perf_wav + 40], 0xFFF00000 ; jb .Lrw_d   /* RIFF sizes are 32-bit (6.2 h) */
.Lrw_f: mov DWORD PTR [rip + perf_rec_on], 0
.Lrw_d: pop r13 ; pop rbx ; ret

/* ------------------------------------------------------------------ */
/* Standard MIDI file -> WAV                                           */
/* ------------------------------------------------------------------ */
/* Track readers: rbx = track. .Ltk_byte -> eax, CF = past the end. .Ltk_var -> eax (<= 28 bit). */
.Ltk_byte:
    mov rcx, [rbx + TK_PTR] ; cmp rcx, [rbx + TK_END] ; jae .Ltb_e
    movzx eax, BYTE PTR [rcx] ; inc rcx ; mov [rbx + TK_PTR], rcx ; clc ; ret
.Ltb_e: stc ; ret
.Ltk_var:
    xor edx, edx ; mov r8d, 4
.Ltv_l: call .Ltk_byte ; jc .Ltb_e ; shl edx, 7 ; mov ecx, eax ; and ecx, 0x7F ; or edx, ecx
    test al, 0x80 ; jz .Ltv_d ; dec r8d ; jnz .Ltv_l ; stc ; ret
.Ltv_d: mov eax, edx ; clc ; ret
.Ltk_delta:
    call .Ltk_var ; jc .Ltk_stop ; add [rbx + TK_TICK], rax ; ret
.Ltk_stop: mov QWORD PTR [rbx + TK_PTR], 0 ; ret

/* .Lsong_render(r13 = frames, multiple of 8; rbp = song state): synthesize into the WAV or the mix, or only measure */
.Lsong_render:
    cmp DWORD PTR [rbp + SG_MODE], SM_SCAN ; jne .Lsr_go ; add [rbp + SG_LEN], r13 ; ret
.Lsr_go:
    push rbx ; push r15
.Lsr_l:
    test r13, r13 ; jz .Lsr_d ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsr_d
    cmp DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; je .Lsr_m
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros
.Lsr_m:
    mov ebx, MF_BLOCK ; cmp r13, rbx ; cmovb rbx, r13 ; sub r13, rbx
    mov rax, [rip + perf_prog] ; test rax, rax ; jz .Lsr_p ; add [rax], rbx
.Lsr_p:
    lea r15, [rip + perf_blk] ; mov rdi, r15 ; mov esi, ebx
    bt DWORD PTR [rbp + SG_MASK], 9 ; jc .Lsr_dr ; call dsp_render_block ; jmp .Lsr_o
.Lsr_dr: call drum_render ; mov rdi, r15 ; mov esi, ebx ; call dsp_fx_add_hall            /* the kit answers from the band's hall */
.Lsr_o: mov rdi, r15 ; mov esi, ebx ; cmp DWORD PTR [rbp + SG_MODE], SM_MIX ; je .Lsr_x ; call perf_rec_write ; jmp .Lsr_l
.Lsr_x: call .Lmix_add ; jmp .Lsr_l
.Lsr_d: pop r15 ; pop rbx ; ret

.balign 16
.Lmx_mute: .float .95, .95, .95, .95, 55, 55, 55, 55     /* corner; makeup */
.balign 16
.Lmx_bass: .float .035, .035, .035, .035, 1.8, 1.8, 1.8, 1.8     /* contrabass low-pass near 270 Hz; makeup */
/* .Lmix_add(rdi = s16 stereo, esi = frames): add one part to the float mix with its channel volume and pan */
.Lmix_add:
    mov rax, [rbp + SG_POS] ; mov rdx, [rbp + SG_MIX] ; lea rdx, [rdx + rax*8]
    movq xmm2, QWORD PTR [rbp + SG_GTGT] ; movq xmm3, QWORD PTR [rbp + SG_GCUR] ; movsd xmm4, [rip + .Lmx_k]
    test rax, rax ; jnz .Lma_g ; movaps xmm3, xmm2
.Lma_g:
    mov rcx, [rbp + SG_CAP] ; sub rcx, rax ; cmp rsi, rcx ; cmova rsi, rcx
    add rax, rsi ; mov [rbp + SG_POS], rax ; cmp rax, [rbp + SG_LEN] ; jbe .Lma_t ; mov [rbp + SG_LEN], rax
.Lma_t: test esi, esi ; jz .Lma_d
    xorps xmm5, xmm5 ; xorps xmm6, xmm6 ; cmp DWORD PTR [rip + dsp_reed], 14 ; je 1f ; cmp DWORD PTR [rip + dsp_reed], 12 ; jne .Lma_l
1:
    test rax, rax ; jz .Lma_l ; movq xmm5, QWORD PTR [rip + perf_mute] ; movq xmm6, QWORD PTR [rip + perf_mute + 8]
.Lma_l:
    movaps xmm1, xmm2 ; subps xmm1, xmm3 ; mulps xmm1, xmm4 ; addps xmm3, xmm1
    movd xmm0, [rdi] ; pmovsxwd xmm0, xmm0 ; cvtdq2ps xmm0, xmm0
    cmp DWORD PTR [rip + dsp_reed], 14 ; jne .Lma_nb
    subps xmm0, xmm5 ; mulps xmm0, [rip + .Lmx_bass] ; addps xmm5, xmm0 ; movaps xmm0, xmm5 ; mulps xmm0, [rip + .Lmx_bass + 16]   /* a big wooden body: little bow hiss on top */
.Lma_nb:
    cmp DWORD PTR [rip + dsp_reed], 12 ; jne .Lma_om
    /* a mute in the bell: two one-pole high-passes take the body out and leave a nasal top */
    movaps xmm1, xmm0 ; mulps xmm5, [rip + .Lmx_mute] ; subps xmm0, xmm5 ; movaps xmm5, xmm1
    movaps xmm1, xmm0 ; mulps xmm6, [rip + .Lmx_mute] ; subps xmm0, xmm6 ; movaps xmm6, xmm1
    mulps xmm0, [rip + .Lmx_mute + 16]
.Lma_om: mulps xmm0, xmm3
    movq xmm1, QWORD PTR [rdx] ; addps xmm0, xmm1 ; movq QWORD PTR [rdx], xmm0
    add rdi, 4 ; add rdx, 8 ; dec esi ; jnz .Lma_l
.Lma_d: movq QWORD PTR [rbp + SG_GCUR], xmm3 ; movq QWORD PTR [rip + perf_mute], xmm5 ; movq QWORD PTR [rip + perf_mute + 8], xmm6 ; ret

/* .Lmix_gain: volume and expression of the current part -> target gains (GM square law, unity at the default
 * volume 100); pan turns the player's far side down in front of the effects, so the shared room stays centred. */
.Lmix_gain:
    push rax ; movzx eax, BYTE PTR [rbp + SG_VOL] ; movzx ecx, BYTE PTR [rbp + SG_EXPR] ; imul eax, ecx
    cvtsi2ss xmm0, eax ; divss xmm0, [rip + .Lmx_unity] ; mulss xmm0, xmm0
    cvtsi2ss xmm1, DWORD PTR [rbp + SG_TRIM] ; mulss xmm1, [rip + .Lmx_16] ; mulss xmm0, xmm1
    movss [rbp + SG_GTGT], xmm0 ; movss [rbp + SG_GTGT + 4], xmm0
    movzx eax, BYTE PTR [rbp + SG_PAN] ; sub eax, 64 ; cvtsi2ss xmm1, eax ; divss xmm1, [rip + .Lmx_pan]
    movss xmm0, [rip + .Lmx_one] ; movaps xmm2, xmm0 ; subss xmm0, xmm1 ; minss xmm0, xmm2
    addss xmm1, xmm2 ; minss xmm1, xmm2 ; maxss xmm1, [rip + .Lmx_zero] ; call dsp_fx_set_pan ; pop rax ; ret

/* .Lsong_event(rbx = track, rbp = song state): run one event, then read the next delta */
.Lsong_event:
    call .Ltk_byte ; jc .Ltk_stop
    test al, 0x80 ; jnz .Lse_st
    dec QWORD PTR [rbx + TK_PTR] ; mov eax, [rbx + TK_ST] ; test eax, eax ; jz .Ltk_stop ; jmp .Lse_ch
.Lse_st:
    cmp eax, 0xF0 ; jb .Lse_ns ; je .Lse_sx ; cmp eax, 0xF7 ; je .Lse_sx ; cmp eax, 0xFF ; jne .Ltk_stop
    call .Ltk_byte ; jc .Ltk_stop ; cmp eax, 0x2F ; je .Ltk_stop ; push rax ; call .Ltk_var ; pop rdx ; jc .Ltk_stop
    cmp edx, 0x51 ; jne .Lse_sk ; cmp eax, 3 ; jne .Lse_sk
    mov rcx, [rbx + TK_PTR] ; lea rdx, [rcx + 3] ; cmp rdx, [rbx + TK_END] ; ja .Ltk_stop
    movzx edx, WORD PTR [rcx] ; xchg dl, dh ; shl edx, 8 ; mov dl, [rcx + 2]
    test edx, edx ; jz .Lse_sk ; cmp DWORD PTR [rbp + SG_SMPTE], 0 ; jne .Lse_sk ; mov [rbp + SG_TEMPO], edx ; jmp .Lse_sk
.Lse_sx: call .Ltk_var ; jc .Ltk_stop
.Lse_sk:                                                /* skip eax payload bytes */
    mov rcx, [rbx + TK_END] ; sub rcx, [rbx + TK_PTR] ; cmp rax, rcx ; ja .Ltk_stop ; add [rbx + TK_PTR], rax ; jmp .Ltk_delta
.Lse_ns: mov [rbx + TK_ST], eax
.Lse_ch:
    push r13 ; push r14 ; mov r13d, eax
    call .Lmidi_byte_st ; call .Ltk_byte ; jc .Lse_x ; and eax, 0x7F ; mov r14d, eax
    mov ecx, r13d ; and ecx, 0xE0 ; cmp ecx, 0xC0 ; jne .Lse_two_b ; test r13b, 0x10 ; jnz .Lse_at
    mov ecx, r13d ; and ecx, 15 ; cmp ecx, 9 ; je .Lse_ok ; lea rdx, [rip + perf_cur] ; mov [rdx + rcx], r14b ; jmp .Lse_ok
.Lse_at:                                                /* channel pressure */
    mov ecx, r13d ; and ecx, 15 ; cmp DWORD PTR [rbp + SG_MODE], SM_SCAN ; je .Lse_ok ; bt [rbp + SG_MASK], ecx ; jnc .Lse_ok
    call .Lmidi_byte ; jmp .Lse_ok
.Lse_two_b:
    call .Ltk_byte ; jc .Lse_x ; and eax, 0x7F ; mov ecx, r13d ; and ecx, 15
    cmp DWORD PTR [rbp + SG_MODE], SM_SCAN ; je .Lse_scn
    bt [rbp + SG_MASK], ecx ; jnc .Lse_ok
    cmp DWORD PTR [rbp + SG_MODE], SM_MIX ; jne .Lse_all ; cmp DWORD PTR [rip + perf_nv], 1 ; je .Lse_all
    mov edx, r13d ; and edx, 0xF0 ; cmp edx, 0x90 ; jne .Lse_all ; test eax, eax ; jz .Lse_all
    call .Lpart_of ; cmp edx, [rip + perf_k] ; jne .Lse_ok            /* another pass plays this note */
.Lse_all:
    mov ecx, r13d ; and ecx, 0xF0 ; cmp ecx, 0xB0 ; jne .Lse_nmx ; cmp DWORD PTR [rbp + SG_MODE], SM_MIX ; jne .Lse_nmx
    lea rdx, [rbp + SG_VOL] ; cmp r14d, 7 ; je .Lse_mx ; inc rdx ; cmp r14d, 11 ; je .Lse_mx ; inc rdx ; cmp r14d, 10 ; jne .Lse_nmx
.Lse_mx: mov [rdx], al ; call .Lmix_gain ; jmp .Lse_ok
.Lse_nmx:
    mov ecx, r13d ; cmp ecx, 0x99 ; jne .Lse_nd ; test eax, eax ; jz .Lse_ok                             /* drums ring; note ends mean nothing */
    mov edi, r14d ; mov esi, eax ; call drum_hit ; jmp .Lse_ok
.Lse_nd: and ecx, 15 ; cmp ecx, 9 ; je .Lse_ok
    /* The engine bends all voices at once: ignore a bend while another channel holds notes (centring always counts) */
    mov ecx, r13d ; and ecx, 0xF0 ; cmp ecx, 0xE0 ; jne .Lse_two ; mov ecx, eax ; shl ecx, 7 ; add ecx, r14d ; cmp ecx, 8192 ; je .Lse_two
    mov ecx, r13d ; and ecx, 15 ; shl ecx, 8 ; lea rdx, [rip + perf_kn + PF_MIDI*2] ; add rdx, rcx
    xor ecx, ecx ; mov r8d, [rip + perf_nheld]
.Lse_own: cmp WORD PTR [rdx + rcx*2], PF_NONE ; je .Lse_on ; dec r8d
.Lse_on: inc ecx ; cmp ecx, 128 ; jb .Lse_own ; test r8d, r8d ; jnz .Lse_ok
.Lse_two:
    /* A flute is much the same loudness soft or hard (about 5 dB in recordings): narrow its velocities around 90 */
    mov ecx, r13d ; and ecx, 0xF0 ; cmp ecx, 0x90 ; jne .Lse_nfl ; test eax, eax ; jz .Lse_nfl
    mov ecx, r13d ; and ecx, 15 ; movzx ecx, BYTE PTR [rbp + SG_PROG + rcx] ; cmp ecx, 43 ; jne 1f ; lea ecx, [rax + rax + 90] ; imul ecx, ecx, 21846 ; shr ecx, 16 ; mov eax, ecx ; jmp .Lse_nfl   /* contrabass: two thirds */
1:  sub ecx, 72 ; cmp ecx, 7 ; ja .Lse_nfl
    lea ecx, [rax + rax*2 + 450] ; shr ecx, 3 ; mov eax, ecx
.Lse_nfl:
    cmp DWORD PTR [rbp + SG_MODE], SM_MIX ; jne .Lse_now
    call .Lq_put ; jnc .Lse_ok
.Lse_now:
    xchg eax, r14d ; call .Lmidi_byte ; mov eax, r14d ; call .Lmidi_byte
.Lse_ok: pop r14 ; pop r13 ; jmp .Ltk_delta
.Lse_x:  pop r14 ; pop r13 ; jmp .Ltk_stop
.Lse_scn:                                                          /* scan: which channels play notes? */
    bt [rbp + SG_MASK], ecx ; jnc .Lse_ok ; mov edx, r13d ; and edx, 0xF0 ; cmp edx, 0x90 ; jne .Lse_ok
    test eax, eax ; jz .Lse_ok ; bts [rbp + SG_USED], ecx
    call .Lpart_of ; bts [r8], ecx ; jc .Lse_ok
    lea r8, [rip + perf_cur] ; mov r9b, [r8 + rcx] ; shl edx, 4 ; add edx, ecx
    lea r8, [rip + perf_vprog] ; mov [r8 + rdx], r9b ; lea r8, [rip + perf_vnote] ; mov [r8 + rdx], r14b ; jmp .Lse_ok   /* first note: the probe's pitch */
.Lmidi_byte_st: mov eax, r13d ; jmp .Lmidi_byte

/* .Lpart_of(ecx = channel) -> edx = the round that plays its current instrument, or the first still free for it,
 * r8 -> that round's channel mask; round 0 when a channel takes more than PV. Keeps eax, ecx. */
.Lpart_of:
    xor edx, edx
.Lpo_l: lea r8, [rip + perf_vused] ; lea r8, [r8 + rdx*4] ; bt [r8], ecx ; jnc .Lpo_d
    mov r9d, edx ; shl r9d, 4 ; add r9d, ecx ; lea r8, [rip + perf_vprog] ; mov r9b, [r8 + r9]
    lea r8, [rip + perf_cur] ; cmp r9b, [r8 + rcx] ; je .Lpo_h
    inc edx ; cmp edx, PV ; jb .Lpo_l
    xor edx, edx
.Lpo_h: lea r8, [rip + perf_vused] ; lea r8, [r8 + rdx*4]
.Lpo_d: ret

/* .Lround(edi = k): parts, instruments, first notes, cues and lead table of one round -> CF = bad part list */
.Lround:
    mov [rip + perf_k], edi ; lea rax, [rip + perf_vused] ; mov eax, [rax + rdi*4] ; mov [rbp + SG_USED], eax
    mov eax, edi ; shl eax, 6 ; lea rdx, [rip + perf_lead] ; add rdx, rax ; mov [rip + perf_lrow], rdx
    shl edi, 4 ; lea rsi, [rip + perf_vprog] ; lea rax, [rsi + rdi] ; vmovdqu xmm0, [rax] ; vmovdqu [rbp + SG_PROG], xmm0
    lea rsi, [rip + perf_vnote] ; vmovdqu xmm0, [rsi + rdi] ; vmovdqu [rip + perf_note], xmm0 ; jmp .Lpick_parts

/* .Lslow(edi = cue) -> ZF clear if it speaks late: bowed (not pizzicato), brass, choir, flute, organ; keeps rcx */
.Lslow:
    mov eax, edi ; and eax, 15 ; shr edi, 8 ; cmp eax, 1 ; jne 1f ; cmp edi, 13 ; je 2f ; test eax, eax ; ret
1:  mov edx, 0x360 ; bt edx, eax ; jnc 2f ; test eax, eax ; ret                /* textures 5, 6, 8, 9 */
2:  xor eax, eax ; ret

/* .Lprobe(rbp = song state, rbx = channel, its cue just loaded) -> SG_LEAD: play the part's first note unheard and see
 * when it gets within 10 dB of its loudest, at most PB_MAX. The cue must be loaded again before playing.
 * ponytail: one pitch per part; probe per register if a wide-ranging line sounds early or late at one end. */
.Lprobe:
    push rbx ; push r13 ; push r15
    mov eax, 0x90 ; call .Lmidi_byte ; lea rax, [rip + perf_note] ; movzx eax, BYTE PTR [rax + rbx] ; call .Lmidi_byte ; mov eax, 100 ; call .Lmidi_byte
    xor ebx, ebx ; xor r13d, r13d                          /* r13 = loudest 5 ms so far */
.Lpb_r:
    lea rdi, [rip + perf_blk] ; mov esi, PB_N ; call dsp_render_block
    lea rsi, [rip + perf_blk] ; mov ecx, PB_N * 2 ; xor r15d, r15d
.Lpb_s: movsx rax, WORD PTR [rsi] ; imul rax, rax ; add r15, rax ; add rsi, 2 ; dec ecx ; jnz .Lpb_s
    lea rax, [rip + perf_env] ; mov [rax + rbx*8], r15 ; cmp r15, r13 ; cmova r13, r15
    inc ebx ; cmp ebx, PB_BLOCKS ; jb .Lpb_r
    mov rax, r13 ; xor edx, edx ; mov ecx, 10 ; div rcx ; lea rsi, [rip + perf_env] ; xor ebx, ebx
.Lpb_f: cmp [rsi + rbx*8], rax ; jae .Lpb_d ; inc ebx ; cmp ebx, PB_BLOCKS - 1 ; jb .Lpb_f
.Lpb_d: imul eax, ebx, PB_N ; mov ecx, PB_MAX ; cmp eax, ecx ; cmova eax, ecx ; mov [rbp + SG_LEAD], eax
    pop r15 ; pop r13 ; pop rbx ; ret

/* .Lq_put(r13d = status, r14d = first data byte, eax = second): hold a note or pedal event back so that all parts
 * are heard with the beat -> CF = not held, send it now; keeps eax, r13, r14.
 * A note from silence goes at once (the whole part sits SG_LEAD early), a connected one speaks sooner and waits,
 * note ends and pedal wait the full lead. Note starts also vary by up to 15 ms, the same on every render. */
.Lq_put:
    cmp DWORD PTR [rbp + SG_QN], Q_MAX ; jae .Lqp_no
    push rax ; push rbx
    mov ecx, r13d ; and ecx, 0xF0 ; cmp ecx, 0x90 ; jne 1f ; test eax, eax ; jnz .Lqp_on ; jmp .Lqp_off
1:  cmp ecx, 0x80 ; je .Lqp_off ; cmp ecx, 0xB0 ; jne .Lqp_pass ; cmp r14d, 64 ; jne .Lqp_pass
    mov esi, [rbp + SG_LEAD] ; add rsi, [rbp + SG_NOW] ; jmp .Lqp_store
.Lqp_pass: pop rbx ; pop rax
.Lqp_no: stc ; ret
.Lqp_on:
    mov rdx, [rbp + SG_NOW] ; mov rcx, rdx ; sub rcx, [rbp + SG_LASTON] ; cmp rcx, 1440 ; jb .Lqp_ch
    xor ecx, ecx ; cmp DWORD PTR [rbp + SG_HELD], 0 ; jg 1f ; mov rcx, rdx ; sub rcx, [rbp + SG_LASTOFF]
1:  mov esi, [rbp + SG_LEAD] ; mov edi, esi ; sub edi, 2880 ; jns 2f ; xor edi, edi       /* connected: speaks in ~60 ms */
2:  sub rsi, rcx ; jns 3f ; xor esi, esi
3:  cmp rsi, rdi ; cmova rsi, rdi ; mov [rbp + SG_ONDLY], esi
.Lqp_ch:
    mov [rbp + SG_LASTON], rdx ; inc DWORD PTR [rbp + SG_HELD]
    inc DWORD PTR [rbp + SG_COUNT] ; mov eax, [rbp + SG_COUNT] ; imul eax, eax, 0x9E3779B1 ; shr eax, 16 ; imul eax, eax, 720 ; shr eax, 16
    mov esi, [rbp + SG_ONDLY] ; add rsi, rax ; add rsi, rdx
    lea rbx, [rip + perf_q] ; mov ecx, [rbp + SG_QN]                                      /* starts keep their order, ends written before this start stay before it */
.Lqp_cap: sub ecx, 1 ; jc .Lqp_store ; mov eax, [rbx + 8] ; mov edx, eax ; and eax, 0xF0 ; cmp eax, 0x80 ; je 4f ; cmp eax, 0x90 ; jne 5f ; test edx, 0xFF0000 ; jz 4f ; cmp rsi, [rbx] ; cmovb rsi, [rbx] ; jmp 5f
4:  cmp [rbx], rsi ; jbe 5f ; mov [rbx], rsi
5:  add rbx, 16 ; jmp .Lqp_cap
.Lqp_off:
    dec DWORD PTR [rbp + SG_HELD] ; jns 1f ; mov DWORD PTR [rbp + SG_HELD], 0
1:  mov rsi, [rbp + SG_NOW] ; mov [rbp + SG_LASTOFF], rsi ; mov eax, [rbp + SG_LEAD] ; add rsi, rax
    lea rbx, [rip + perf_q] ; mov ecx, [rbp + SG_QN]                                      /* never before its own start */
.Lqo_l: sub ecx, 1 ; jc .Lqp_store ; mov eax, [rbx + 8] ; test eax, 0xFF0000 ; jz 2f ; mov edx, eax ; and edx, 0xF0 ; cmp edx, 0x90 ; jne 2f
    movzx edx, ah ; cmp edx, r14d ; jne 2f ; cmp [rbx], rsi ; jbe 2f ; mov rsi, [rbx]
2:  add rbx, 16 ; jmp .Lqo_l
.Lqp_store:
    pop rbx ; pop rax
    mov ecx, [rbp + SG_QN] ; inc DWORD PTR [rbp + SG_QN] ; shl ecx, 4 ; lea rdx, [rip + perf_q] ; add rdx, rcx
    mov [rdx], rsi
    mov ecx, eax ; shl ecx, 16 ; mov esi, r14d ; shl esi, 8 ; or ecx, esi ; or ecx, r13d ; mov [rdx + 8], ecx
    clc ; ret

/* .Lq_run(r13 = frames to the next song event): render them, sending held events as they fall due */
.Lq_run:
    cmp DWORD PTR [rbp + SG_MODE], SM_MIX ; jne .Lsong_render
    push rbx
.Lqr_l:
    mov rdx, [rbp + SG_NOW] ; add rdx, r13 ; xor ebx, ebx ; xor ecx, ecx ; lea rsi, [rip + perf_q]
.Lqr_s: cmp ecx, [rbp + SG_QN] ; jae .Lqr_f ; mov eax, ecx ; shl eax, 4 ; mov rdi, [rsi + rax] ; cmp rdi, rdx ; jae 1f ; mov rdx, rdi ; lea rbx, [rsi + rax]
1:  inc ecx ; jmp .Lqr_s
.Lqr_f: test rbx, rbx ; jz .Lqr_e
    sub rdx, [rbp + SG_NOW] ; jns 2f ; xor edx, edx
2:  and rdx, -8 ; mov rax, r13 ; sub rax, rdx ; push rax ; add [rbp + SG_NOW], rdx ; mov r13, rdx ; call .Lsong_render ; pop r13
    mov eax, [rbx + 8] ; push rax
    /* take it out of the queue, keeping the order of the others */
    mov rdi, rbx ; lea rsi, [rbx + 16] ; mov ecx, [rbp + SG_QN] ; shl ecx, 4 ; lea rax, [rip + perf_q] ; add rcx, rax ; sub rcx, rsi ; jbe 3f ; rep movsb
3:  dec DWORD PTR [rbp + SG_QN]
    pop rax ; push rax ; movzx eax, al ; call .Lmidi_byte ; pop rax ; push rax ; movzx eax, ah ; call .Lmidi_byte ; pop rax ; shr eax, 16 ; call .Lmidi_byte
    jmp .Lqr_l
.Lqr_e: add [rbp + SG_NOW], r13 ; call .Lsong_render ; pop rbx ; ret

/* .Lsong_load(edx = cue): fresh engine with one cue and the requested macros */
.Lsong_load:
    mov DWORD PTR [rip + dsp_reed], 0
    mov [r12 + UI_CUR_PRESET], edx ; mov edi, edx ; shr edx, 8 ; mov [r12 + UI_CATEGORY], edx
    mov rax, [rbp + SG_MACROS] ; mov [r12 + UI_MACROS], rax ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 0
    call preset_get ; cmp BYTE PTR [rip + dsp_guitar], 2 ; jb .Lsl_rec ; cmp BYTE PTR [rip + dsp_guitar], 4 ; je .Lsl_rec ; mov BYTE PTR [rax + PR_SUSTAIN], 0      /* an electric bass is plucked, a timpani struck */
.Lsl_rec: mov rdi, rax ; call dsp_init ; lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros
    mov edi, [r12 + UI_CUR_PRESET] ; jmp perf_reset

/* .Lreed(rbx = channel): oboe, english horn and bassoon (GM 68-70) and clarinet (71) get a reed's partials; marimba (12) gets wooden bars */
.Lreed:
    cmp ebx, 9 ; je 2f ; movzx edx, BYTE PTR [rbp + SG_PROG + rbx]
    mov eax, 11 ; lea ecx, [rdx - 80] ; cmp ecx, 7 ; jbe 3f
    mov eax, 9 ; cmp edx, 13 ; je 3f
    mov eax, 10 ; cmp edx, 14 ; je 3f
    mov eax, 12 ; cmp edx, 59 ; je 3f
    mov eax, 13 ; cmp edx, 57 ; je 3f
    mov eax, 14 ; cmp edx, 43 ; je 3f
    mov eax, 15 ; cmp edx, 40 ; je 3f
    mov eax, 7 ; cmp edx, 12 ; je 3f
    mov eax, 4 ; cmp edx, 58 ; je 3f
    mov eax, 5 ; cmp edx, 21 ; je 3f
    mov eax, 6 ; cmp edx, 22 ; je 3f
    mov eax, 8 ; lea ecx, [rdx - 4] ; cmp ecx, 1 ; jbe 3f
    mov eax, 3 ; lea ecx, [rdx - 64] ; cmp ecx, 3 ; jbe 3f
    mov eax, 2 ; cmp edx, 71 ; je 3f
    mov eax, 1 ; lea ecx, [rdx - 68] ; cmp ecx, 2 ; ja 2f
3:  mov [rip + dsp_reed], eax
2:  ret

/* .Lsong_play(rbp = song state): one pass over the song from its start, then the ring-out -> CF = failed */
.Lsong_play:
    push rbx ; push r13 ; push r14 ; push r15
    xor eax, eax ; mov [rbp + SG_ACC], rax ; mov [rbp + SG_TICK], rax ; mov [rbp + SG_FRAC], rax ; mov [rbp + SG_POS], rax
    mov [rip + perf_cur], rax ; mov [rip + perf_cur + 8], rax
    mov eax, 500000 ; cmp DWORD PTR [rbp + SG_SMPTE], 0 ; je .Lsp_tp ; add eax, eax
.Lsp_tp: mov [rbp + SG_TEMPO], eax
    mov WORD PTR [rbp + SG_VOL], 100 | 127 << 8 ; mov al, [rbp + SG_SEAT] ; mov [rbp + SG_PAN], al
    xor eax, eax ; mov [rbp + SG_NOW], rax ; mov [rbp + SG_HELD], eax ; mov [rbp + SG_COUNT], eax ; mov [rbp + SG_QN], eax
    mov rax, -100000000 ; mov [rbp + SG_LASTOFF], rax ; mov [rbp + SG_LASTON], rax
    cmp DWORD PTR [rbp + SG_MODE], SM_MIX ; jne .Lsp_nm ; call .Lmix_gain
    mov rax, [rbp + SG_GTGT] ; mov [rbp + SG_GCUR], rax
    mov eax, [rbp + SG_LMAX] ; sub eax, [rbp + SG_LEAD] ; mov [rbp + SG_POS], rax      /* slow parts sit earlier in the mix */
.Lsp_nm:

    /* Collect tracks */
    mov r14, [rbp + SG_BODY] ; mov r13, [rbp + SG_FEND] ; xor r15d, r15d ; lea rbx, [rip + perf_trk]
.Lsg_t:
    lea rax, [r14 + 8] ; cmp rax, r13 ; ja .Lsg_go
    mov ecx, [r14 + 4] ; bswap ecx ; mov edx, [r14] ; mov r14, rax ; add r14, rcx
    cmp edx, 0x6B72544D ; jne .Lsg_t                                       /* "MTrk"; skip foreign chunks */
    cmp r15d, MF_TRACKS ; jae .Lsp_x
    mov rdx, r14 ; cmp rdx, r13 ; cmova rdx, r13                           /* truncated file: play what is there */
    mov [rbx + TK_PTR], rax ; mov [rbx + TK_END], rdx ; mov QWORD PTR [rbx + TK_TICK], 0 ; mov DWORD PTR [rbx + TK_ST], 0
    call .Ltk_delta ; add rbx, TK_SIZE ; inc r15d ; jmp .Lsg_t
.Lsg_go: test r15d, r15d ; jz .Lsp_x

.Lsg_l:                                                                    /* earliest track plays next */
    cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsp_x
    lea rcx, [rip + perf_trk] ; mov edx, r15d ; xor ebx, ebx
.Lsg_m:
    cmp QWORD PTR [rcx + TK_PTR], 0 ; je .Lsg_mn
    test rbx, rbx ; jz .Lsg_mt ; mov rax, [rcx + TK_TICK] ; cmp rax, [rbx + TK_TICK] ; jae .Lsg_mn
.Lsg_mt: mov rbx, rcx
.Lsg_mn: add rcx, TK_SIZE ; dec edx ; jnz .Lsg_m
    test rbx, rbx ; jz .Lsg_end
    mov rax, [rbx + TK_TICK] ; mov rcx, rax ; sub rax, [rbp + SG_TICK] ; mov [rbp + SG_TICK], rcx
    mov ecx, [rbp + SG_TEMPO] ; imul rax, rcx ; lea rax, [rax + rax*2] ; add rax, rax
    add rax, [rbp + SG_ACC] ; xor edx, edx ; div QWORD PTR [rbp + SG_DEN] ; mov [rbp + SG_ACC], rdx
    add rax, [rbp + SG_FRAC] ; mov r13, rax ; and eax, 7 ; mov [rbp + SG_FRAC], rax ; and r13, -8
    cmp r13, MF_MAX_GAP ; ja .Lsp_x ; call .Lq_run
    call .Lsong_event ; jmp .Lsg_l


.Lsg_end:                                                                  /* let go of everything, then ring out */
    cmp DWORD PTR [rbp + SG_MODE], SM_SCAN ; je .Lsp_ok
.Lsg_dr: cmp DWORD PTR [rbp + SG_QN], 0 ; je .Lsg_dd ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsp_x ; mov r13d, MF_BLOCK ; call .Lq_run ; jmp .Lsg_dr
.Lsg_dd:
    call .Lmidi_panic ; xor r14d, r14d
.Lsg_tl:
    mov r13d, MF_BLOCK ; call .Lsong_render ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsp_x
    add r14d, MF_BLOCK ; lea rdi, [rip + perf_blk] ; xor eax, eax ; mov ecx, MF_BLOCK ; repe scasd ; je .Lsg_q ; xor r14d, r14d
.Lsg_q: cmp r14d, MF_QUIET ; jae .Lsp_ok ; call dsp_is_active ; mov r13d, eax ; call drum_busy ; or eax, r13d ; jnz .Lsg_tl
.Lsp_ok: clc ; jmp .Lsp_r
.Lsp_x:  stc
.Lsp_r:  pop r15 ; pop r14 ; pop r13 ; pop rbx ; ret

/* .Lpick_parts: SG_CUES for every used channel -> CF = bad list. The n-th entry belongs to the n-th
 * channel that plays notes; "auto", an empty entry or a short list follows the song's instrument,
 * inside the feel and scene of the base cue. */
.Lpick_parts:
    mov rsi, [rbp + SG_PARTS] ; xor ecx, ecx
.Lpk_c:
    bt [rbp + SG_USED], ecx ; jnc .Lpk_n ; cmp ecx, 9 ; je .Lpk_n          /* drums need no cue */
    movzx eax, BYTE PTR [rbp + SG_PROG + rcx] ; lea rdx, [rip + .Lgm_tex] ; movzx edi, BYTE PTR [rdx + rax]
    mov eax, [rbp + SG_CUE] ; and eax, -16 ; or edi, eax
    movzx eax, BYTE PTR [rsi] ; sub eax, '0' ; cmp eax, 9 ; ja .Lpk_a ; xor edi, edi
.Lpk_d: imul edi, edi, 10 ; add edi, eax ; cmp edi, PRESET_COUNT ; jae .Lpk_x
    inc rsi ; movzx eax, BYTE PTR [rsi] ; sub eax, '0' ; cmp eax, 9 ; jbe .Lpk_d ; jmp .Lpk_e
.Lpk_a: cmp DWORD PTR [rsi], 0x6F747561 ; jne .Lpk_e ; add rsi, 4          /* "auto" */
.Lpk_e: mov [rbp + SG_CUES + rcx*2], di
    mov al, [rsi] ; test al, al ; jz .Lpk_n ; cmp al, ',' ; jne .Lpk_x ; inc rsi
.Lpk_n: inc ecx ; cmp ecx, 16 ; jb .Lpk_c ; clc ; ret
.Lpk_x: stc ; ret

/* perf_render_midi(rdi = song path, rsi = WAV path, edx = cue, ecx = voicing, r8 = macros, r9 = part list or 0)
 * -> eax = frames written, 0 on any error. The song is read and checked before the WAV is created.
 *
 * With a part list, the engine (one cue at a time) plays the song once per channel and the passes are
 * summed in float, so every part also gets all 16 voices and its own room. */
.globl perf_render_midi
perf_render_midi:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, SG_SIZE ; mov rbp, rsp
    mov r10, rdi ; mov r11d, ecx ; mov rdi, rbp ; xor eax, eax ; mov ecx, SG_SIZE / 8 ; rep stosq ; mov rdi, r10
    and DWORD PTR [rip + log_take], 0 ; and DWORD PTR [rip + perf_second], 0                                    /* the parts are the whole band */
    lea r12, [rip + perf_ui] ; and r11d, 3 ; mov [r12 + UI_VOICING], r11d ; mov rax, [r8] ; mov [rbp + SG_MACROS], rax
    mov [rbp + SG_OUT], rsi ; mov [rbp + SG_CUE], edx ; mov [rbp + SG_PARTS], r9
    mov DWORD PTR [rbp + SG_MASK], 0xFDFF                                  /* channel 10 is a drum map: only an ensemble plays it */
    test r9, r9 ; jz 1f ; mov DWORD PTR [rbp + SG_MASK], 0xFFFF
1:

    /* Read the whole file (a copy, so writing the WAV over the song cannot fault) */
    xor esi, esi ; mov eax, NR_open ; syscall ; test eax, eax ; js .Lsg_e ; mov ebx, eax
    mov edi, ebx ; xor esi, esi ; mov edx, 2 ; mov eax, NR_lseek ; syscall ; mov r13, rax
    mov edi, ebx ; xor esi, esi ; xor edx, edx ; mov eax, NR_lseek ; syscall
    lea rax, [r13 - 14] ; cmp rax, 0x10000000 ; ja .Lsg_ec                 /* 14 B header .. 256 MiB */
    xor edi, edi ; mov rsi, r13 ; mov edx, PROT_READ|PROT_WRITE ; mov r10d, MAP_PRIVATE|MAP_ANONYMOUS
    mov r8, -1 ; xor r9d, r9d ; mov eax, NR_mmap ; syscall ; test rax, rax ; js .Lsg_ec ; mov r14, rax
    mov edi, ebx ; mov rsi, r14 ; mov rdx, r13 ; call io_read_all ; push rax ; mov edi, ebx ; call io_close ; pop rax
    cmp rax, r13 ; jne .Lsg_e ; add r13, r14                               /* r14 = cursor, r13 = end */

    /* Header: ticks per quarter, or SMPTE frames/s * ticks per frame */
    cmp DWORD PTR [r14], 0x6468544D ; jne .Lsg_e                           /* "MThd" */
    mov eax, [r14 + 4] ; bswap eax ; cmp eax, 6 ; jb .Lsg_e ; mov ecx, eax
    movzx eax, WORD PTR [r14 + 12] ; xchg al, ah ; test ax, ax ; jz .Lsg_e ; jns .Lsg_dv
    movzx edx, al ; movsx eax, ah ; neg eax ; cmp eax, 29 ; jne .Lsg_fp ; inc eax   /* 29.97 as 30 */
.Lsg_fp: imul eax, edx ; test eax, eax ; jz .Lsg_e ; mov DWORD PTR [rbp + SG_SMPTE], 1
.Lsg_dv: imul eax, eax, 125 ; mov [rbp + SG_DEN], rax                      /* frames = ticks * tempo * 6 / (div * 125) */
    lea r14, [r14 + rcx + 8] ; mov [rbp + SG_BODY], r14 ; mov [rbp + SG_FEND], r13

    /* Dry run: finds damaged files, the length and the channels in use */
    xor eax, eax ; mov [rip + perf_vused], rax ; mov [rip + perf_vused + 8], rax
    mov DWORD PTR [rip + perf_rec_on], 1 ; mov DWORD PTR [rbp + SG_MODE], SM_SCAN ; call .Lsong_play ; jc .Lsg_e
    cmp QWORD PTR [rbp + SG_PARTS], 0 ; je .Lsg_o
    /* A later instrument gets a round of its own, unless the list names the cues */
    mov rsi, [rbp + SG_PARTS] ; mov ecx, 1 ; cmp DWORD PTR [rsi], 0x6F747561 ; jne .Lsg_nv ; cmp BYTE PTR [rsi + 4], 0 ; jne .Lsg_nv
    mov ecx, PV ; lea rax, [rip + perf_vused]
.Lsg_cv: cmp DWORD PTR [rax + rcx*4 - 4], 0 ; jne .Lsg_nv ; dec ecx ; cmp ecx, 1 ; ja .Lsg_cv
.Lsg_nv: mov [rip + perf_nv], ecx
    xor edi, edi ; call .Lround ; jc .Lsg_e
    mov rsi, [rbp + SG_LEN] ; add rsi, MF_TAIL ; cmp rsi, MF_MAX_MIX ; ja .Lsg_e ; mov [rbp + SG_CAP], rsi
    shl rsi, 3 ; xor edi, edi ; mov edx, PROT_READ|PROT_WRITE ; mov r10d, MAP_PRIVATE|MAP_ANONYMOUS|MAP_NORESERVE
    mov r8, -1 ; xor r9d, r9d ; mov eax, NR_mmap ; syscall ; test rax, rax ; js .Lsg_e ; mov [rbp + SG_MIX], rax
.Lsg_o:
    mov rcx, [rip + perf_prog] ; test rcx, rcx ; jz .Lsg_np
    mov eax, 1 ; cmp QWORD PTR [rbp + SG_PARTS], 0 ; je .Lsg_n1
    xor eax, eax ; xor edx, edx ; lea rsi, [rip + perf_vused]
.Lsg_pc_n: popcnt edi, DWORD PTR [rsi + rdx*4] ; add eax, edi ; inc edx ; cmp edx, [rip + perf_nv] ; jb .Lsg_pc_n
.Lsg_n1: imul rax, [rbp + SG_LEN] ; mov [rcx + 8], rax
.Lsg_np:
    mov rdi, [rbp + SG_OUT] ; call io_open_write ; test eax, eax ; js .Lsg_e
    call .Lwav_begin ; js .Lsg_x ; cmp QWORD PTR [rbp + SG_PARTS], 0 ; jne .Lsg_en
    mov DWORD PTR [rbp + SG_MODE], SM_WAV ; mov edx, [rbp + SG_CUE] ; call .Lsong_load ; call .Lsong_play ; jc .Lsg_x ; jmp .Lsg_ok

.Lsg_en:
    mov DWORD PTR [rbp + SG_MODE], SM_MIX ; xor ebx, ebx
    mov edx, [rbp + SG_CUE] ; and edx, -16 ; inc edx ; call .Lsong_load    /* everybody plays in the strings' hall */
    mov edi, 1 ; call dsp_fx_lock_room
    mov DWORD PTR [rbp + SG_LMAX], 0                                      /* how late does each part speak? */
    xor r15d, r15d
.Lsg_lr:
    mov edi, r15d ; call .Lround
    xor ebx, ebx
.Lsg_lm:
    mov rax, [rip + perf_lrow] ; mov DWORD PTR [rax + rbx*4], 0
    bt [rbp + SG_USED], ebx ; jnc .Lsg_ln ; cmp ebx, 9 ; je .Lsg_ln
    movzx edi, WORD PTR [rbp + SG_CUES + rbx*2] ; call .Lslow ; jz .Lsg_ln
    movzx edx, WORD PTR [rbp + SG_CUES + rbx*2] ; call .Lsong_load ; call .Lreed ; call .Lprobe
    mov eax, [rbp + SG_LEAD] ; mov rcx, [rip + perf_lrow] ; mov [rcx + rbx*4], eax
    cmp eax, [rbp + SG_LMAX] ; jbe .Lsg_ln ; mov [rbp + SG_LMAX], eax
.Lsg_ln: inc ebx ; cmp ebx, 16 ; jb .Lsg_lm
    inc r15d ; cmp r15d, [rip + perf_nv] ; jb .Lsg_lr
    xor r15d, r15d
.Lsg_pr:
    mov edi, r15d ; call .Lround
    xor ebx, ebx
.Lsg_pt:
    bt [rbp + SG_USED], ebx ; jnc .Lsg_pn
    cmp ebx, 9 ; jne .Lsg_pc
    lea rdi, [rip + .Lmsg_drums] ; call io_print ; call drum_init ; mov r14d, [rbp + SG_CUE] ; and r14d, -16   /* hall send of the scene's piano */
    mov BYTE PTR [rbp + SG_SEAT], 64 ; mov DWORD PTR [rbp + SG_TRIM], 16 ; jmp .Lsg_pp
.Lsg_pc:
    movzx r14d, WORD PTR [rbp + SG_CUES + rbx*2]
    cmp BYTE PTR [rbp + SG_PROG + rbx], 59 ; jne .Lsg_nm ; mov eax, r14d ; and eax, 15 ; cmp eax, 5 ; jne .Lsg_nm
    and r14d, 255 ; or r14d, 3 * 256    /* muted trumpet: this brass speaks fast and keeps its upper partials, the closest to recordings */
.Lsg_nm:
    sub rsp, 160 ; lea eax, [rbx + 1] ; mov [rsp], rax ; mov [rsp + 8], r14 ; lea rax, [rsp + 24] ; mov [rsp + 16], rax
    mov edi, r14d ; call preset_get ; mov rdi, rax ; lea rsi, [rsp + 24] ; call preset_build_name
    lea rdi, [rsp + 80] ; lea rsi, [rip + .Lfmt_part] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rsp + 80] ; call io_print ; add rsp, 160
    movzx eax, BYTE PTR [rbp + SG_PROG + rbx] ; sub eax, 24 ; cmp eax, 5 ; setb BYTE PTR [rip + dsp_guitar]     /* overdriven and distortion guitars stay bright */
    movzx eax, BYTE PTR [rbp + SG_PROG + rbx] ; sub eax, 33 ; cmp eax, 5 ; jae .Lsg_noeb ; mov BYTE PTR [rip + dsp_guitar], 2     /* electric bass, 33 to 37 */
.Lsg_noeb:
    cmp BYTE PTR [rbp + SG_PROG + rbx], 47 ; jne .Lsg_notp ; mov BYTE PTR [rip + dsp_guitar], 3     /* timpani */
.Lsg_notp:
    cmp BYTE PTR [rbp + SG_PROG + rbx], 28 ; jne .Lsg_notm ; mov BYTE PTR [rip + dsp_guitar], 4     /* muted guitar */
.Lsg_notm:
    movzx eax, BYTE PTR [rbp + SG_PROG + rbx] ; lea rdx, [rip + .Lgm_seat] ; movzx ecx, BYTE PTR [rdx + rax*2]
    mov [rbp + SG_SEAT], cl ; movzx ecx, BYTE PTR [rdx + rax*2 + 1] ; lea rdx, [rip + .Lgm_tex] ; movzx eax, BYTE PTR [rdx + rax]
    xor eax, r14d ; test al, 15 ; mov eax, 16 ; cmovnz ecx, eax ; mov [rbp + SG_TRIM], ecx   /* level only fits its own texture */
.Lsg_pp: xor eax, eax ; bts eax, ebx ; mov [rbp + SG_MASK], eax
    mov edx, r14d ; call .Lsong_load ; call .Lreed ; mov rax, [rip + perf_lrow] ; mov eax, [rax + rbx*4] ; mov [rbp + SG_LEAD], eax
    call .Lsong_play ; jc .Lsg_x
.Lsg_pn: inc ebx ; cmp ebx, 16 ; jb .Lsg_pt
    inc r15d ; cmp r15d, [rip + perf_nv] ; jb .Lsg_pr

    /* Turn the whole mix down only if its peak needs it, so nothing clips or pumps */
    mov rsi, [rbp + SG_MIX] ; mov r13, [rbp + SG_LEN] ; mov rcx, r13 ; xorps xmm0, xmm0 ; movss xmm3, [rip + .Lmx_top]
    movaps xmm4, xmm3
.Lsg_pk: test rcx, rcx ; jz .Lsg_pd
    movq xmm1, QWORD PTR [rsi] ; xorps xmm2, xmm2 ; subps xmm2, xmm1 ; maxps xmm1, xmm2 ; maxps xmm0, xmm1
    add rsi, 8 ; dec rcx ; jmp .Lsg_pk
.Lsg_pd: movshdup xmm1, xmm0 ; maxss xmm0, xmm1 ; maxss xmm0, xmm3 ; divss xmm4, xmm0 ; movss [rbp + SG_GCUR], xmm4
    mov r14, [rbp + SG_MIX]
.Lsg_w:
    test r13, r13 ; jz .Lsg_ok ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsg_x
    mov ebx, MF_BLOCK ; cmp r13, rbx ; cmovb rbx, r13 ; sub r13, rbx
    lea rdi, [rip + perf_blk] ; movss xmm4, [rbp + SG_GCUR] ; shufps xmm4, xmm4, 0 ; xor ecx, ecx
.Lsg_wl: movq xmm0, QWORD PTR [r14] ; mulps xmm0, xmm4 ; cvtps2dq xmm0, xmm0 ; packssdw xmm0, xmm0 ; movd [rdi + rcx*4], xmm0
    add r14, 8 ; inc ecx ; cmp ecx, ebx ; jb .Lsg_wl
    mov esi, ebx ; call perf_rec_write ; jmp .Lsg_w

.Lsg_ok: cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsg_x ; mov ebx, [rip + perf_wav + 40] ; shr ebx, 2 ; jmp .Lsg_c
.Lsg_x: xor ebx, ebx
.Lsg_c: xor edi, edi ; call perf_rec_sync ; mov eax, ebx ; jmp .Lsg_r
.Lsg_ec: mov edi, ebx ; call io_close
.Lsg_e: xor eax, eax
.Lsg_r: mov DWORD PTR [rip + dsp_reed], 0 ; add rsp, SG_SIZE ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

/* ------------------------------------------------------------------ */
/* User sound slots: F2..F9 recall, with Shift store (cue + voicing + DNA)  */
/* ------------------------------------------------------------------ */
.Lslot: shl eax, 4 ; lea rdx, [rip + perf_slots] ; add rdx, rax ; ret

/* perf_fav_toggle(eax = cue): flip its favourite mark and save the set */
.globl perf_fav_toggle
perf_fav_toggle:
    lea rsi, [rip + perf_favs] ; btc DWORD PTR [rsi], eax
    lea rdi, [rip + perf_fav_path] ; cmp BYTE PTR [rdi], 0 ; je .Lft_r
    push rbx ; call io_open_write ; mov ebx, eax ; test eax, eax ; js .Lft_e
    mov edi, ebx ; lea rsi, [rip + perf_favs] ; mov edx, PRESET_COUNT / 8 ; call io_write_all
    push rax ; mov edi, ebx ; call io_close ; pop rax ; test rax, rax ; jns .Lft_p
.Lft_e: mov DWORD PTR [rip + perf_msg], 3
.Lft_p: pop rbx
.Lft_r: mov eax, 1 ; ret

/* perf_slot(eax = slot, esi = 1 to replace): recall it, or save into it when empty or Shift is held */
.globl perf_slot
perf_slot:
    lea rcx, [rip + perf_kst] ; or sil, [rcx + KC_SHIFT_L] ; or sil, [rcx + KC_SHIFT_R] ; jnz .Lstore
    mov ecx, eax ; shl ecx, 4 ; lea rdx, [rip + perf_slots] ; cmp DWORD PTR [rdx + rcx], 0 ; jne .Lrecall
.Lstore:
    call .Lslot ; call .Lfill
    lea rdi, [rip + perf_slot_path] ; cmp BYTE PTR [rdi], 0 ; je .Lst_r
    call io_open_write ; test eax, eax ; js .Lst_r
    push rbx ; mov ebx, eax
    mov edi, eax ; lea rsi, [rip + perf_slots] ; mov edx, PF_SLOTS * SL_SIZE ; call io_write_all
    test rax, rax ; js .Lst_c ; mov DWORD PTR [rip + perf_msg], 1
.Lst_c: mov edi, ebx ; call io_close ; pop rbx
.Lst_r: mov eax, 1 ; ret

/* perf_slot_is(eax = slot, r12) -> ZF set if that slot holds the sound as it is now */
.globl perf_slot_is
perf_slot_is:
    sub rsp, 24 ; call .Lslot ; mov rcx, rdx ; mov rdx, rsp ; call .Lfill
    mov eax, [rcx] ; cmp eax, [rsp] ; jne 2f ; mov ax, [rcx + 4] ; cmp ax, [rsp + 4] ; jne 2f
    cmp BYTE PTR [rsp + 5], 0 ; je 1f ; mov ax, [rcx + 6] ; cmp ax, [rsp + 6] ; jne 2f   /* split and level count with a second sound */
1:  mov rax, [rcx + 8] ; cmp rax, [rsp + 8]
2:  lea rsp, [rsp + 24] ; ret

/* perf_last_save(r12) and perf_last_load(r12): the program opens with the sound it was closed with */
.globl perf_last_save, perf_last_load
perf_last_save:
    lea rdx, [rip + perf_last] ; call .Lfill
    lea rdi, [rip + perf_last_path] ; cmp BYTE PTR [rdi], 0 ; je .Lst_r
    call io_open_write ; test eax, eax ; js .Lst_r
    push rbx ; mov ebx, eax ; mov edi, eax ; lea rsi, [rip + perf_last] ; mov edx, SL_SIZE ; call io_write_all ; jmp .Lst_c
perf_last_load:
    lea rdi, [rip + perf_last_path] ; cmp BYTE PTR [rdi], 0 ; je .Lst_r
    xor esi, esi ; mov eax, NR_open ; syscall ; test eax, eax ; js .Lst_r
    push rbx ; mov ebx, eax ; mov edi, eax ; lea rsi, [rip + perf_last] ; mov edx, SL_SIZE ; call io_read_all
    mov edi, ebx ; call io_close ; pop rbx ; lea rdx, [rip + perf_last] ; jmp .Lrecall_d

.Lfill: /* the current sound -> slot at rdx */
    mov eax, [r12 + UI_CUR_PRESET] ; inc eax ; mov [rdx], eax
    mov eax, [r12 + UI_VOICING] ; mov ah, [rip + perf_second] ; mov [rdx + 4], ax ; mov al, [rip + perf_split] ; mov ah, [rip + perf_level] ; mov [rdx + 6], ax ; mov rax, [r12 + UI_MACROS] ; mov [rdx + 8], rax ; ret

.Lrecall:
    call .Lslot
.Lrecall_d: /* rdx = slot */
    mov esi, [rdx] ; dec esi ; cmp esi, PRESET_COUNT ; jae .Lrc_0   /* empty or corrupt */
    mov eax, [rdx + 4] ; and eax, 3 ; mov [r12 + UI_VOICING], eax
    movzx eax, BYTE PTR [rdx + 5] ; mov [rip + perf_second], eax ; test eax, eax ; jz 1f                       /* old slots: no second sound */
    movzx eax, BYTE PTR [rdx + 6] ; and eax, 127 ; mov [rip + perf_split], eax
    movzx eax, BYTE PTR [rdx + 7] ; mov ecx, 100 ; cmp eax, ecx ; cmova eax, ecx ; mov [rip + perf_level], eax
1:
    push rbx ; push r13 ; mov rbx, rdx ; mov r13d, esi ; xor esi, esi
.Lrc_l:
    movsx eax, BYTE PTR [rbx + 8 + rsi] ; mov ecx, -100 ; mov edx, 100 ; call io_clamp
    mov [r12 + UI_MACROS + rsi], al ; inc esi ; cmp esi, 8 ; jb .Lrc_l
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1
    mov eax, r13d ; call ui_set_cue
    pop r13 ; pop rbx ; mov eax, 1 ; ret
.Lrc_0: xor eax, eax ; ret

.section .note.GNU-stack,"",@progbits
