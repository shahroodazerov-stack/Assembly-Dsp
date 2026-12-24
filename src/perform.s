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
.equ PD_MIDI,       0xFFFF         /* pedal bits: one per MIDI channel, then Shift */
.equ PD_SHIFT,      0x10000
.equ PF_NONE,       0xFFFF
.equ PF_VEL,        108            /* velocity of computer keys and mouse */
.equ PF_SLOTS,      8
.equ SL_SIZE,       16             /* u32 preset+1 (0 = empty), u32 voicing, s8 macros[8] */
.equ KC_SHIFT_L,    50
.equ KC_SHIFT_R,    62
.equ KC_RECORD,     54             /* C */
.equ KC_F2,         68
.equ KC_REPEATS,    100            /* cursor keys (>= 100) keep auto-repeat, */
.equ WAV_HDR,       44
.equ NR_pwrite64,   18
.equ NR_lseek,      8
.equ MF_TRACKS,     256
.equ MF_BLOCK,      384
.equ MF_MAX_GAP,    10*60*48000    /* no real song waits 10 min: a damaged delta must not fill the disk */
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
.Lfmt_fav:  .asciz "%s/.celluloid86.fav"
.Lfmt_take: .asciz "celluloid86-take-%3.wav"

.section .bss
.balign 8
perf_kn:        .space PF_KEYS * 2     /* per key: note | voicing << 8, PF_NONE = silent */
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
perf_midi_buf:  .space 64
perf_wav:       .space WAV_HDR
.balign 32
perf_blk:       .space MF_BLOCK * 4
perf_ui:        .space UI_SIZE         /* stand-in UI state for offline renders */
perf_trk:       .space MF_TRACKS * TK_SIZE
.balign 4
perf_up_ms:     .space 4               /* X time of the last key release */
perf_pedal:     .space 4               /* PD_* bits currently down */
perf_engine:    .space 4               /* preset loaded in the engine + 1 */
.globl perf_nheld, perf_midi_fd1, perf_rec_on, perf_msg
perf_nheld:     .space 4               /* keys held */
perf_midi_fd1:  .space 4               /* fd + 1, 0 = closed */
perf_midi_try:  .space 4
perf_midi_st:   .space 4               /* running status */
perf_midi_d1:   .space 4               /* first data byte + 1, 0 = none */
perf_rec_on:    .space 4               /* user wants to record */
perf_rec_fd1:   .space 4
perf_msg:       .space 4               /* note until the next key or click: 1 slot saved, 2 take saved, 3 take failed */
perf_take:      .space 4               /* number of the last take */

.section .text

/* perf_reset(edi = preset in the engine, -1 = unknown): forget all notes after dsp_init. */
.globl perf_reset
perf_reset:
    inc edi ; mov [rip + perf_engine], edi
    lea rdi, [rip + perf_kn] ; mov eax, -1 ; mov ecx, PF_KEYS / 2 ; rep stosd
    lea rdi, [rip + perf_cnt] ; xor eax, eax ; mov ecx, 64 ; rep stosd
    mov [rip + perf_nheld], eax ; ret

/* perf_init(r12): load the user slots. */
.globl perf_init
perf_init:
    push rbx ; sub rsp, 16
    mov edi, -1 ; call perf_reset
    lea rdi, [rip + .Lenv_home] ; call io_getenv ; test rax, rax ; jz .Lpi_r
    mov [rsp], rax ; mov rdi, rax ; call io_strlen ; cmp rax, 200 ; ja .Lpi_r
    lea rdi, [rip + perf_slot_path] ; lea rsi, [rip + .Lfmt_slot] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rip + perf_fav_path] ; lea rsi, [rip + .Lfmt_fav] ; mov rdx, rsp ; call io_fmt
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
    push rbx ; push r13 ; push r14 ; push r15 ; sub rsp, 24
    mov r13d, edi ; mov r14d, esi ; mov r15d, edx
    call perf_release
    mov ebx, [r12 + UI_CUR_PRESET] ; lea eax, [rbx + 1] ; cmp eax, [rip + perf_engine] ; je .Lpp_go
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
    mov BYTE PTR [rcx + 128 + rdi], 0 ; call dsp_note_off
.Lpp_on:
    movzx esi, BYTE PTR [rsp + r13] ; mov edx, r15d ; call dsp_note_on
    inc r13d ; cmp r13d, ebx ; jb .Lpp_l
    test DWORD PTR [r12 + UI_PLAYING], 1 ; jnz .Lpp_r   /* play over a latched audition without moving it */
    mov [r12 + UI_NOTE], r14d
.Lpp_r:
    or DWORD PTR [r12 + UI_PLAYING], 2 ; mov eax, 1
    add rsp, 24 ; pop r15 ; pop r14 ; pop r13 ; pop rbx ; ret

/* perf_release(edi = key id) */
.globl perf_release
perf_release:
    lea rcx, [rip + perf_kn] ; movzx eax, WORD PTR [rcx + rdi*2] ; cmp eax, PF_NONE ; je .Lpl_0
    mov WORD PTR [rcx + rdi*2], PF_NONE ; dec DWORD PTR [rip + perf_nheld]
    push rbx ; push r13 ; sub rsp, 24
    movzx edi, al ; movzx esi, ah ; mov rcx, rsp ; call .Lexpand ; mov ebx, eax ; xor r13d, r13d
.Lpl_l:
    movzx edi, BYTE PTR [rsp + r13] ; lea rcx, [rip + perf_cnt]
    dec BYTE PTR [rcx + rdi] ; jnz .Lpl_n
    cmp DWORD PTR [rip + perf_pedal], 0 ; je .Lpl_off
    mov BYTE PTR [rcx + 128 + rdi], 1 ; jmp .Lpl_n
.Lpl_off: call .Lnote_off
.Lpl_n: inc r13d ; cmp r13d, ebx ; jb .Lpl_l
    add rsp, 24 ; pop r13 ; pop rbx
.Lpl_0: ret

/* dsp_note_off(0) means "all notes", so pitch 0 must never reach it (voicings clamp to >= 12). */
.Lnote_off: test edi, edi ; jz .Lpl_0 ; jmp dsp_note_off

/* .Lpedal(edi = bit mask, esi = 0/1) */
.Lpedal:
    mov eax, [rip + perf_pedal] ; or eax, edi ; test esi, esi ; jnz .Lpd_s ; xor eax, edi
.Lpd_s: mov [rip + perf_pedal], eax ; test eax, eax ; jnz .Lpl_0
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
    cmp esi, KC_RECORD ; je perf_rec_toggle
    lea eax, [rsi - KC_F2] ; cmp eax, PF_SLOTS ; jae .Lkd_ui
    mov dl, [rcx + KC_SHIFT_L] ; or dl, [rcx + KC_SHIFT_R] ; jz .Lrecall ; jmp .Lstore
.Lkd_ped: mov edi, PD_SHIFT ; mov esi, 1 ; call .Lpedal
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
    mov edi, PD_SHIFT ; xor esi, esi ; jmp .Lpedal

/* perf_tick(r12): once per main-loop pass. Returns eax = 1 when the UI should redraw. */
.globl perf_tick
perf_tick:
    push rbx ; push r13 ; xor ebx, ebx ; xor r13d, r13d
.Ltk_l:
    lea rcx, [rip + perf_kst] ; cmp BYTE PTR [rcx + rbx], 2 ; jb .Ltk_n
    inc BYTE PTR [rcx + rbx] ; cmp BYTE PTR [rcx + rbx], 4 ; jb .Ltk_n
    mov BYTE PTR [rcx + rbx], 0 ; mov r13d, 1
    cmp ebx, KC_SHIFT_L ; je .Ltk_p ; cmp ebx, KC_SHIFT_R ; je .Ltk_p
    mov edi, ebx ; call perf_release ; jmp .Ltk_n
.Ltk_p: mov edi, PD_SHIFT ; xor esi, esi ; call .Lpedal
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
    mov edi, 8192 ; call dsp_set_bend
    mov edi, PF_MIDI ; mov esi, PF_KEYS ; call .Lrelease_range
    mov edi, PD_MIDI ; xor esi, esi ; jmp .Lpedal

/* .Lmidi_byte(eax = byte): every channel plays, running status; the caller drops real-time bytes */
.Lmidi_byte:
    test al, 0x80 ; jz .Lmb_d
    cmp eax, 0xF0 ; jb .Lmb_s ; xor eax, eax            /* SysEx and system common: skip their data */
.Lmb_s: mov [rip + perf_midi_st], eax ; mov DWORD PTR [rip + perf_midi_d1], 0
.Lmb_r: ret
.Lmb_d:
    mov edx, [rip + perf_midi_st] ; and edx, 0xF0 ; jz .Lmb_r
    cmp edx, 0xC0 ; je .Lmb_r ; cmp edx, 0xD0 ; je .Lmb_r
    mov ecx, [rip + perf_midi_d1] ; test ecx, ecx ; jnz .Lmb_2
    inc eax ; mov [rip + perf_midi_d1], eax ; ret
.Lmb_2:
    mov DWORD PTR [rip + perf_midi_d1], 0 ; dec ecx ; mov r8d, [rip + perf_midi_st] ; and r8d, 15
    mov edi, r8d ; shl edi, 7 ; lea edi, [rdi + rcx + PF_MIDI]
    cmp edx, 0x80 ; je perf_release
    cmp edx, 0x90 ; jne .Lmb_cc ; test eax, eax ; jz perf_release
    mov esi, ecx ; mov edx, eax ; jmp perf_press
.Lmb_cc:
    cmp edx, 0xE0 ; jne .Lmb_ct ; shl eax, 7 ; lea edi, [rax + rcx] ; jmp dsp_set_bend   /* pitch bend */
.Lmb_ct:
    cmp edx, 0xB0 ; jne .Lmb_r
    cmp ecx, 64 ; jne .Lmb_c1 ; xor edi, edi ; bts edi, r8d ; xor esi, esi ; cmp eax, 64 ; setae sil ; jmp .Lpedal
.Lmb_c1:
    cmp ecx, 1 ; jne .Lmb_c2                            /* mod wheel -> Motion macro 0..+100 */
    imul eax, eax, 100 ; xor edx, edx ; mov ecx, 127 ; div ecx
    mov [r12 + UI_MACROS + 4], al ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1 ; ret
.Lmb_c2: cmp ecx, 120 ; je .Lmb_off ; cmp ecx, 123 ; jne .Lmb_r
.Lmb_off:                                               /* this channel's notes and pedal only */
    push r8 ; mov edi, r8d ; shl edi, 7 ; add edi, PF_MIDI ; lea esi, [rdi + 128] ; call .Lrelease_range
    pop r8 ; xor edi, edi ; bts edi, r8d ; xor esi, esi ; jmp .Lpedal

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
    inc ebx ; cmp ebx, 999 ; ja .Lrs_f
    mov [rsp], rbx ; lea rdi, [rsp + 8] ; lea rsi, [rip + .Lfmt_take] ; mov rdx, rsp ; call io_fmt
    lea rdi, [rsp + 8] ; mov esi, O_TAKE ; mov edx, 420 ; mov eax, NR_open ; syscall
    cmp eax, -17 ; je .Lrs_l ; test eax, eax ; js .Lrs_f
    mov [rip + perf_take], ebx ; call .Lwav_begin ; jns .Lrs_d
.Lrs_f: mov DWORD PTR [rip + perf_rec_on], 0 ; mov DWORD PTR [rip + perf_msg], 3
.Lrs_d: add rsp, 48 ; pop rbx
.Lrs_r: ret
.Lrs_cl: test edi, edi ; jz .Lrs_r ; mov DWORD PTR [rip + perf_rec_fd1], 0 ; mov DWORD PTR [rip + perf_msg], 2 ; dec edi ; jmp io_close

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

/* .Lsong_render(r13 = frames, multiple of 8): synthesize and append to the WAV */
.Lsong_render:
    push rbx ; push r15
.Lsr_l:
    test r13, r13 ; jz .Lsr_d ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsr_d
    cmp DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; je .Lsr_m
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros
.Lsr_m:
    mov ebx, MF_BLOCK ; cmp r13, rbx ; cmovb rbx, r13 ; sub r13, rbx
    lea r15, [rip + perf_blk] ; mov rdi, r15 ; mov esi, ebx ; call dsp_render_block
    mov rdi, r15 ; mov esi, ebx ; call perf_rec_write ; jmp .Lsr_l
.Lsr_d: pop r15 ; pop rbx ; ret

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
    mov ecx, r13d ; and ecx, 0xE0 ; cmp ecx, 0xC0 ; je .Lse_ok     /* program and channel pressure: one byte, unused */
    cmp ecx, 0x80 ; jne .Lse_go ; mov ecx, r13d ; and ecx, 15 ; cmp ecx, 9 ; jne .Lse_go
    call .Ltk_byte ; jc .Lse_x ; jmp .Lse_ok                       /* channel 10 is a drum map, not pitches */
.Lse_go:
    call .Ltk_byte ; jc .Lse_x ; and eax, 0x7F
    /* The engine bends all voices at once: ignore a bend while another channel holds notes (centring always counts) */
    mov ecx, r13d ; and ecx, 0xF0 ; cmp ecx, 0xE0 ; jne .Lse_two ; mov ecx, eax ; shl ecx, 7 ; add ecx, r14d ; cmp ecx, 8192 ; je .Lse_two
    mov ecx, r13d ; and ecx, 15 ; shl ecx, 8 ; lea rdx, [rip + perf_kn + PF_MIDI*2] ; add rdx, rcx
    xor ecx, ecx ; mov r8d, [rip + perf_nheld]
.Lse_own: cmp WORD PTR [rdx + rcx*2], PF_NONE ; je .Lse_on ; dec r8d
.Lse_on: inc ecx ; cmp ecx, 128 ; jb .Lse_own ; test r8d, r8d ; jnz .Lse_ok
.Lse_two:
    xchg eax, r14d ; call .Lmidi_byte ; mov eax, r14d ; call .Lmidi_byte
.Lse_ok: pop r14 ; pop r13 ; jmp .Ltk_delta
.Lse_x:  pop r14 ; pop r13 ; jmp .Ltk_stop
.Lmidi_byte_st: mov eax, r13d ; jmp .Lmidi_byte

/* perf_render_midi(rdi = song path, rsi = WAV path, edx = cue, ecx = voicing, r8 = macros)
 * -> eax = frames written, 0 on any error. The song is parsed before the WAV is created. */
.equ SG_TEMPO,  0                  /* us per quarter note */
.equ SG_SMPTE,  4
.equ SG_ACC,    8                  /* time not yet turned into frames, in frames * SG_DEN */
.equ SG_DEN,    16
.equ SG_TICK,   24
.equ SG_FRAC,   32                 /* frames held back so blocks stay multiples of 8 */
.equ SG_OUT,    40
.equ SG_SIZE,   56
.globl perf_render_midi
perf_render_midi:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, SG_SIZE ; mov rbp, rsp
    lea r12, [rip + perf_ui] ; mov [r12 + UI_CUR_PRESET], edx ; shr edx, 8 ; mov [r12 + UI_CATEGORY], edx
    and ecx, 3 ; mov [r12 + UI_VOICING], ecx ; mov rax, [r8] ; mov [r12 + UI_MACROS], rax
    mov [rbp + SG_OUT], rsi ; xor eax, eax ; mov [rbp + SG_ACC], rax ; mov [rbp + SG_TICK], rax ; mov [rbp + SG_FRAC], rax
    mov [rbp + SG_SMPTE], eax ; mov DWORD PTR [rbp + SG_TEMPO], 500000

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
.Lsg_fp: imul eax, edx ; test eax, eax ; jz .Lsg_e ; mov DWORD PTR [rbp + SG_TEMPO], 1000000 ; mov DWORD PTR [rbp + SG_SMPTE], 1
.Lsg_dv: imul eax, eax, 125 ; mov [rbp + SG_DEN], rax                      /* frames = ticks * tempo * 6 / (div * 125) */
    lea r14, [r14 + rcx + 8]

    /* Collect tracks */
    xor r15d, r15d ; lea rbx, [rip + perf_trk]
.Lsg_t:
    lea rax, [r14 + 8] ; cmp rax, r13 ; ja .Lsg_go
    mov ecx, [r14 + 4] ; bswap ecx ; mov edx, [r14] ; mov r14, rax ; add r14, rcx
    cmp edx, 0x6B72544D ; jne .Lsg_t                                       /* "MTrk"; skip foreign chunks */
    cmp r15d, MF_TRACKS ; jae .Lsg_e
    mov rdx, r14 ; cmp rdx, r13 ; cmova rdx, r13                           /* truncated file: play what is there */
    mov [rbx + TK_PTR], rax ; mov [rbx + TK_END], rdx ; mov QWORD PTR [rbx + TK_TICK], 0 ; mov DWORD PTR [rbx + TK_ST], 0
    call .Ltk_delta ; add rbx, TK_SIZE ; inc r15d ; jmp .Lsg_t
.Lsg_go:
    test r15d, r15d ; jz .Lsg_e
    mov edi, -1 ; call perf_reset
    mov rdi, [rbp + SG_OUT] ; call io_open_write ; test eax, eax ; js .Lsg_e
    mov DWORD PTR [rip + perf_rec_on], 1 ; call .Lwav_begin ; js .Lsg_x

.Lsg_l:                                                                    /* earliest track plays next */
    cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsg_x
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
    cmp r13, MF_MAX_GAP ; ja .Lsg_x ; call .Lsong_render
    call .Lsong_event ; jmp .Lsg_l

.Lsg_end:                                                                  /* let go of everything, then ring out */
    call .Lmidi_panic ; xor r14d, r14d
.Lsg_tl:
    mov r13d, MF_BLOCK ; call .Lsong_render ; cmp DWORD PTR [rip + perf_rec_on], 0 ; je .Lsg_x
    add r14d, MF_BLOCK ; lea rdi, [rip + perf_blk] ; xor eax, eax ; mov ecx, MF_BLOCK ; repe scasd ; je .Lsg_q ; xor r14d, r14d
.Lsg_q: cmp r14d, MF_QUIET ; jae .Lsg_ok ; call dsp_is_active ; test eax, eax ; jnz .Lsg_tl
.Lsg_ok: mov ebx, [rip + perf_wav + 40] ; shr ebx, 2 ; jmp .Lsg_c
.Lsg_x: xor ebx, ebx
.Lsg_c: xor edi, edi ; call perf_rec_sync ; mov eax, ebx ; jmp .Lsg_r
.Lsg_ec: mov edi, ebx ; call io_close
.Lsg_e: xor eax, eax
.Lsg_r: add rsp, SG_SIZE ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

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
    call .Lslot
    mov eax, [r12 + UI_CUR_PRESET] ; inc eax ; mov [rdx], eax
    mov eax, [r12 + UI_VOICING] ; mov [rdx + 4], eax ; mov rax, [r12 + UI_MACROS] ; mov [rdx + 8], rax
    lea rdi, [rip + perf_slot_path] ; cmp BYTE PTR [rdi], 0 ; je .Lst_r
    call io_open_write ; test eax, eax ; js .Lst_r
    push rbx ; mov ebx, eax
    mov edi, eax ; lea rsi, [rip + perf_slots] ; mov edx, PF_SLOTS * SL_SIZE ; call io_write_all
    test rax, rax ; js .Lst_c ; mov DWORD PTR [rip + perf_msg], 1
.Lst_c: mov edi, ebx ; call io_close ; pop rbx
.Lst_r: mov eax, 1 ; ret

.Lrecall:
    call .Lslot ; mov esi, [rdx] ; dec esi ; cmp esi, PRESET_COUNT ; jae .Lrc_0   /* empty or corrupt */
    mov eax, [rdx + 4] ; and eax, 3 ; mov [r12 + UI_VOICING], eax
    push rbx ; push r13 ; mov rbx, rdx ; mov r13d, esi ; xor esi, esi
.Lrc_l:
    movsx eax, BYTE PTR [rbx + 8 + rsi] ; mov ecx, -100 ; mov edx, 100 ; call io_clamp
    mov [r12 + UI_MACROS + rsi], al ; inc esi ; cmp esi, 8 ; jb .Lrc_l
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1
    mov eax, r13d ; call ui_set_cue
    pop r13 ; pop rbx ; mov eax, 1 ; ret
.Lrc_0: xor eax, eax ; ret

.section .note.GNU-stack,"",@progbits
