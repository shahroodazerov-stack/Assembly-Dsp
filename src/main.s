/*
 * CELLULOID 86 — command line front end, WAV/BMP writers, benchmark.
 * Pure x86-64 assembly, raw Linux syscalls, no libc.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ MODE_UI,       0
.equ MODE_SHOT,     1
.equ MODE_LIST,     2
.equ MODE_SHOW,     3
.equ MODE_RENDER,   4
.equ MODE_BENCH,    5
.equ MODE_VERSION,  6
.equ MODE_HELP,     7

.equ O_WRONLY_CREAT_TRUNC, 577
.equ MODE_0644,     420
.equ RUSAGE_SELF,   0

/* ================================================================== */
/*  Read-only data                                                     */
/* ================================================================== */
.section .rodata

.Lo_ui:         .asciz "--ui"
.Lo_shot:       .asciz "--shot"
.Lo_list:       .asciz "--list"
.Lo_show:       .asciz "--show"
.Lo_render:     .asciz "--render"
.Lo_bench:      .asciz "--bench"
.Lo_version:    .asciz "--version"
.Lo_help:       .asciz "--help"
.Lo_h:          .asciz "-h"
.Lo_preset:     .asciz "--preset"
.Lo_category:   .asciz "--category"
.Lo_track:      .asciz "--track"
.Lo_note:       .asciz "--note"
.Lo_octave:     .asciz "--octave"
.Lo_tick:       .asciz "--tick"
.Lo_playing:    .asciz "--playing"
.Lo_audiolive:  .asciz "--audio-live"
.Lo_velocity:   .asciz "--velocity"
.Lo_duration:   .asciz "--duration"
.Lo_gatems:     .asciz "--gate-ms"
.Lo_notes:      .asciz "--notes"
.Lo_strumms:    .asciz "--strum-ms"
.Lo_seconds:    .asciz "--seconds"
.Lo_limit:      .asciz "--limit"
.Lo_voicing:    .asciz "--voicing"
.Lo_macros:     .asciz "--macros"

.Lerr_unknown:      .asciz "celluloid86: unknown option: "
.Lerr_bad_value_1:  .asciz "celluloid86: invalid value for "
.Lerr_bad_value_2:  .asciz ": "
.Lerr_missing_1:    .asciz "celluloid86: missing value for "
.Lerr_range:        .asciz "celluloid86: option value out of range\n"
.Lerr_track_req:    .asciz "celluloid86: --track requires --category\n"
.Lerr_strum_req:    .asciz "celluloid86: --strum-ms requires --notes\n"
.Lerr_chord_fit:    .asciz "celluloid86: --strum-ms and --gate-ms must finish inside --duration\n"
.Lerr_open:         .asciz "celluloid86: cannot open output file: "
.Lerr_write:        .asciz "celluloid86: write failed\n"
.Lerr_try_help:     .asciz "Try 'celluloid86 --help' for usage.\n"
.Lnl:               .asciz "\n"
.Ldot:              .asciz "."

.Lstr_version:      .asciz "CELLULOID 86 2.0.0 - feel-first film score synthesizer | 4096 presets | pure x86-64 assembly"
.Lstr_ver_presets:  .asciz "presets: "
.Lstr_list_header:  .asciz "INDEX | FEEL | NAME | SCENE FEEL / SONIC TEXTURE"
.Lstr_sep1:         .asciz " | "
.Lstr_sep2:         .asciz " | "
.Lstr_sep3:         .asciz " | "
.Lstr_wrote_bmp:    .asciz "wrote 1280x800 BMP: "
.Lstr_rendered:     .asciz "Rendered "
.Lstr_frames_mid:   .asciz " frames ("
.Lstr_wav_tail:     .asciz " ms, 48 kHz stereo 16-bit WAV) -> "

.Lstr_preset_lbl:   .asciz "Preset "
.Lstr_name_lbl:     .asciz "Name:    "
.Lstr_feel_lbl:     .asciz "Feel:    "
.Lstr_scene_lbl:    .asciz "Scene:   "
.Lstr_macros_lbl:   .asciz "Macros:  "
.Lstr_engine_lbl:   .asciz "Engine:  "
.Lstr_filter_lbl:   .asciz "Filter:  "
.Lstr_env_lbl:      .asciz "Envelope:"
.Lstr_fx_lbl:       .asciz "FX:      "
.Lstr_dash:         .asciz " - "
.Lstr_engine:       .asciz "engine "
.Lstr_wave1:        .asciz "wave1 "
.Lstr_wave2:        .asciz "wave2 "
.Lstr_detune:       .asciz "detune "
.Lstr_mix:          .asciz "mix "
.Lstr_sub:          .asciz "sub "
.Lstr_noise:        .asciz "noise "
.Lstr_cutoff:       .asciz "cutoff "
.Lstr_reso:         .asciz "reso "
.Lstr_ftype:        .asciz "type "
.Lstr_drive:        .asciz "drive "
.Lstr_fenv:         .asciz " fenv "
.Lstr_fdec:         .asciz " fdec "
.Lstr_velsens:      .asciz " velsens "
.Lstr_penv:         .asciz " penv "
.Lstr_attack:       .asciz " A "
.Lstr_decay:        .asciz "D "
.Lstr_sustain:      .asciz "S "
.Lstr_release:      .asciz "R "
.Lstr_lforate:      .asciz "LFO rate "
.Lstr_lfoshape:     .asciz "shape "
.Lstr_lfodepth:     .asciz "depth "
.Lstr_glide:        .asciz "glide "
.Lstr_reverb:       .asciz "reverb "
.Lstr_delay:        .asciz "delay "
.Lstr_chorus:       .asciz "chorus "
.Lstr_shimmer:      .asciz "shimmer "
.Lstr_warmth:       .asciz "Warmth "
.Lstr_air:          .asciz "Air "
.Lstr_grit:         .asciz "Grit "
.Lstr_width:        .asciz "Width "
.Lstr_motion:       .asciz "Motion "
.Lstr_tension:      .asciz "Tension "
.Lstr_space:        .asciz "Space "
.Lstr_bloom:        .asciz "Bloom "
.Lstr_space_only:   .asciz " "

.Lstr_bench_title:  .asciz "CELLULOID 86 benchmark"
.Lstr_bench_preset: .asciz "preset: "
.Lstr_bench_frames: .asciz "frames: "
.Lstr_bench_frames2:.asciz " ("
.Lstr_bench_frames3:.asciz " s at 48 kHz)"
.Lstr_bench_wall:   .asciz "wall:   "
.Lstr_ms_nl:        .asciz " ms\n"
.Lstr_bench_speed:  .asciz "speed:  "
.Lstr_realtime_tail:.asciz "x realtime\n"
.Lstr_bench_rss:    .asciz "maxrss: "
.Lstr_kb_nl:        .asciz " kB\n"
.Lproc_status:      .asciz "/proc/self/status"
.Lexp_prefix:       .ascii "celluloid86-"
.Lexp_suffix:       .asciz ".wav"

.Lhelp_text:
    .ascii "CELLULOID 86 - feel-first film score synthesizer (pure x86-64 assembly)\n\n"
    .ascii "USAGE\n"
    .ascii "  celluloid86 [--ui]\n"
    .ascii "  celluloid86 --shot FILE.bmp [--preset N | --category C --track T]\n"
    .ascii "              [--note N] [--octave O] [--tick N] [--voicing V]\n"
    .ascii "              [--macros M1..M8] [--playing] [--audio-live]\n"
    .ascii "  celluloid86 --list [--category C] [--limit N]\n"
    .ascii "  celluloid86 --show N\n"
    .ascii "  celluloid86 --render FILE.wav [--preset N | --category C --track T]\n"
    .ascii "              [--note N | --notes LIST] [--voicing V] [--macros M1..M8]\n"
    .ascii "              [--strum-ms MS] [--velocity V] [--duration SEC] [--gate-ms MS]\n"
    .ascii "  celluloid86 --bench [--preset N] [--seconds S]\n"
    .ascii "  celluloid86 --version | --help\n\n"
    .ascii "MODES\n"
    .ascii "  --ui             Launch the X11 interface (default when no arguments)\n"
    .ascii "  --shot FILE.bmp  Render one 1280x800 UI frame to a top-down 32-bit BMP\n"
    .ascii "  --list           List presets: index | feel | name | scene description\n"
    .ascii "                   (--category C limits to that feel's 256 cues; --limit N caps)\n"
    .ascii "  --show N         Show one preset and all of its parameters\n"
    .ascii "  --render FILE    Render a note or chord to a 48 kHz stereo 16-bit WAV\n"
    .ascii "  --bench          Measure render speed (realtime factor) and max RSS\n"
    .ascii "  --version        Print version and preset count\n"
    .ascii "  --help           Print this help\n\n"
    .ascii "OPTIONS\n"
    .ascii "  --preset N       Absolute preset index 0..4095 (index = feel*256 + cue)\n"
    .ascii "  --category C     Feel index 0..15\n"
    .ascii "  --track T        Cue index inside the selected feel, 0..255\n"
    .ascii "  --note N         MIDI note 0..127 (default 60 = C4)\n"
    .ascii "  --notes LIST     Render a chord: comma-separated MIDI notes 0..127\n"
    .ascii "                   (1..16 notes; overrides --note; notes must be distinct)\n"
    .ascii "  --voicing V      Chord voicing 0=single, 1=5th, 2=triad, 3=open (default 0)\n"
    .ascii "  --macros LIST    8 comma-separated signed macro offsets (-100..100)\n"
    .ascii "  --strum-ms MS    Delay between note onsets in ms, 0..1000 (default 0)\n"
    .ascii "  --velocity V     MIDI velocity 1..127 (default 110)\n"
    .ascii "  --duration SEC   Render length in seconds, 0.05..60 (default 6.0)\n"
    .ascii "  --gate-ms MS     Note-off time in ms (default 70% of duration); with\n"
    .ascii "                   --notes each note releases gate-ms after its onset;\n"
    .ascii "                   the final onset + gate-ms must finish inside --duration\n"
    .ascii "  --octave O       UI keyboard base octave 2..6 (default 4)\n"
    .ascii "  --tick N         UI animation tick for screenshots (default 0)\n"
    .ascii "  --playing        UI screenshot shows the auditioning state\n"
    .ascii "  --audio-live     UI screenshot shows the live-audio indicator\n"
    .ascii "  --seconds S      Benchmark duration 1..60 seconds (default 5)\n"
    .ascii "  --limit N        Maximum lines for --list (1..4096)\n\n"
    .ascii "EXAMPLES\n"
    .ascii "  celluloid86 --ui\n"
    .ascii "  celluloid86 --render score_cue.wav --category 2 --track 17 --note 57 --duration 8\n"
    .ascii "  celluloid86 --render chord.wav --preset 4095 --voicing 3 --note 60 --duration 8\n"
    .ascii "  celluloid86 --render strum.wav --preset 0 --notes 60,64,67 --strum-ms 90\n"
    .ascii "  celluloid86 --shot cover.bmp --preset 173 --playing --audio-live\n"
    .ascii "  celluloid86 --list --category 0 --limit 8\n"
    .ascii "  celluloid86 --bench --preset 173 --seconds 10\n"
    .byte 0

/* Constant 1280x800 top-down 32bpp BI_RGB BMP header (54 bytes). */
.balign 4
.Lbmp_header:
    .ascii "BM"
    .long 4096054               /* 54 + 1280*800*4 */
    .long 0
    .long 54
    .long 40                    /* BITMAPINFOHEADER */
    .long 1280
    .long -800                  /* top-down */
    .word 1
    .word 32
    .long 0                     /* BI_RGB */
    .long 4096000               /* pixel bytes */
    .long 2835
    .long 2835
    .long 0
    .long 0

/* 44-byte PCM WAV template; [4] and [40] are patched with data size. */
.balign 4
.Lwav_template:
    .ascii "RIFF"
    .long 0
    .ascii "WAVE"
    .ascii "fmt "
    .long 16
    .word 1                     /* PCM */
    .word 2                     /* stereo */
    .long 48000
    .long 192000                /* byte rate */
    .word 4                     /* block align */
    .word 16                    /* bits */
    .ascii "data"
    .long 0

/* ================================================================== */
/*  Writable state                                                     */
/* ================================================================== */
.section .bss
.balign 16
main_ui_ctx:        .space UI_SIZE
main_band_buf:      .space UI_BAND_BYTES
main_block_buf:     .space 8192
main_name_buf:      .space 64
main_desc_buf:      .space 256
main_file_hdr:      .space 64
main_rusage:        .space 256
main_status_buf:    .space 4224
main_notes:         .space 16
main_opt_macros:    .space 8
main_exp_path:      .space 48
main_exp_notes:     .space 8

.balign 8
main_argv:          .quad 0
main_cur_opt:       .quad 0
main_opt_shot:      .quad 0
main_opt_render:    .quad 0
main_v_t0:          .quad 0
main_v_elapsed:     .quad 0
main_v_data:        .quad 0

main_argc:          .long 0
main_mode:          .long 0
main_opt_preset:    .long 0
main_opt_category:  .long 0
main_opt_track:     .long 0
main_opt_show:      .long 0
main_opt_note:      .long 0
main_opt_octave:    .long 0
main_opt_tick:      .long 0
main_opt_velocity:  .long 0
main_opt_duration:  .long 0
main_opt_gate_ms:   .long 0
main_opt_seconds:   .long 0
main_opt_limit:     .long 0
main_opt_notes_count: .long 0
main_opt_strum_ms:  .long 0
main_opt_playing:   .long 0
main_opt_audiolive: .long 0
main_opt_voicing:   .long 0
main_v_cur:         .long 0
main_v_note:        .long 0
main_v_vel:         .long 0
main_v_dur:         .long 0
main_v_gate:        .long 0
main_v_sec:         .long 0
main_v_total:       .long 0
main_v_frames:      .long 0
main_v_on_idx:      .long 0
main_v_rel_idx:     .long 0
main_v_elapsed_f:   .long 0
main_v_strum_f:     .long 0
main_v_gate_f:      .long 0

/* ================================================================== */
/*  Code                                                               */
/* ================================================================== */
.section .text

/* Match-suffix macro: compares rbx against .Lo_<suffix>, sets ZF accordingly. */
.macro OPT_IS suffix
    lea rsi, [rip + .Lo_\suffix]
    mov rdi, rbx
    call .Lstreq
    test eax, eax
.endm

.globl _start
.type _start, @function
_start:
    /* Stack at entry: [rsp]=argc, [rsp+8]=argv[0] ... NULL, envp ... */
    mov r15, rsp
    mov edi, DWORD PTR [r15]            /* argc */
    lea rsi, [r15 + 8]                  /* argv */
    mov DWORD PTR [rip + main_argc], edi
    mov QWORD PTR [rip + main_argv], rsi
    lea rdx, [rsi + rdi*8 + 8]          /* envp = argv + (argc+1)*8 */
    mov rdi, rdx
    call io_init_environ
    call .Lignore_sigpipe
    mov edi, DWORD PTR [rip + main_argc]
    mov rsi, QWORD PTR [rip + main_argv]
    call main_cli
    mov edi, eax
    mov eax, NR_exit_group
    syscall
.size _start, .-_start

/* Ignore SIGPIPE so writes to a dead aplay return EPIPE instead of killing us. */
.Lignore_sigpipe:
    sub rsp, 40
    mov QWORD PTR [rsp], 1              /* SIG_IGN */
    mov QWORD PTR [rsp + 8], 0
    mov QWORD PTR [rsp + 16], 0
    mov QWORD PTR [rsp + 24], 0
    mov eax, NR_rt_sigaction
    mov edi, 13                         /* SIGPIPE */
    mov rsi, rsp
    xor edx, edx
    mov r10d, 8                         /* sigsetsize */
    syscall
    add rsp, 40
    ret

/* .Lstreq(rdi=a, rsi=b) -> eax=1 equal, 0 not equal */
.Lstreq:
    xor ecx, ecx
.Lstreq_loop:
    mov al, BYTE PTR [rdi + rcx]
    cmp al, BYTE PTR [rsi + rcx]
    jne .Lstreq_ne
    test al, al
    jz .Lstreq_eq
    inc rcx
    jmp .Lstreq_loop
.Lstreq_eq:
    mov eax, 1
    ret
.Lstreq_ne:
    xor eax, eax
    ret

/* Print "celluloid86: invalid value for <opt>: <val>\n" and return -1. */
.Lprint_bad_value:
    /* rdi=opt, rsi=val; entry rsp%16=8, align with sub 8 */
    sub rsp, 8
    push rdi
    push rsi
    lea rdi, [rip + .Lerr_bad_value_1]
    call io_print_err
    mov rdi, QWORD PTR [rsp + 8]
    call io_print_err
    lea rdi, [rip + .Lerr_bad_value_2]
    call io_print_err
    mov rdi, QWORD PTR [rsp]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    pop rsi
    pop rdi
    add rsp, 8
    mov eax, -1
    ret

/* .Ltake_int(rdi=dest dword ptr): parse next argv word as int. Uses rbx as
   current option name. Returns eax=0 ok, -1 error (message already printed). */
.Ltake_int:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov QWORD PTR [rbp - 8], rdi        /* dest */
    mov QWORD PTR [rip + main_cur_opt], rbx
    cmp r14d, r12d
    jge .Lti_missing
    mov rax, QWORD PTR [r13 + r14*8]
    inc r14d
    mov QWORD PTR [rbp - 16], rax
    mov rdi, rax
    call io_atoi
    test eax, eax
    js .Lti_bad
    mov rcx, QWORD PTR [rbp - 8]
    mov DWORD PTR [rcx], eax
    xor eax, eax
    leave
    ret
.Lti_bad:
    mov rdi, QWORD PTR [rip + main_cur_opt]
    mov rsi, QWORD PTR [rbp - 16]
    call .Lprint_bad_value
    mov eax, -1
    leave
    ret
.Lti_missing:
    lea rdi, [rip + .Lerr_missing_1]
    call io_print_err
    mov rdi, QWORD PTR [rip + main_cur_opt]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    mov eax, -1
    leave
    ret

/* .Ltake_ms(rdi=dest dword ptr): parse next argv word with io_parse_ms. */
.Ltake_ms:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    mov QWORD PTR [rbp - 8], rdi
    mov QWORD PTR [rip + main_cur_opt], rbx
    cmp r14d, r12d
    jge .Ltm_missing
    mov rax, QWORD PTR [r13 + r14*8]
    inc r14d
    mov QWORD PTR [rbp - 16], rax
    mov rdi, rax
    call io_parse_ms
    test eax, eax
    js .Ltm_bad
    mov rcx, QWORD PTR [rbp - 8]
    mov DWORD PTR [rcx], eax
    xor eax, eax
    leave
    ret
.Ltm_bad:
    mov rdi, QWORD PTR [rip + main_cur_opt]
    mov rsi, QWORD PTR [rbp - 16]
    call .Lprint_bad_value
    mov eax, -1
    leave
    ret
.Ltm_missing:
    lea rdi, [rip + .Lerr_missing_1]
    call io_print_err
    mov rdi, QWORD PTR [rip + main_cur_opt]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    mov eax, -1
    leave
    ret

/* .Ltake_notes(rdi=dest byte array >=16): parse next argv word as a
   comma-separated MIDI note list (1..16 values, each 0..127, optional
   spaces/tabs around values).  Sets main_opt_notes_count and advances the
   argv cursor r14d.  Uses rbx as current option name.  Returns eax=0 ok,
   -1 error (message printed).  Preserves r12/r13/r15/rbx. */
.Ltake_notes:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r15
    sub rsp, 32
    mov QWORD PTR [rsp], rdi            /* dest */
    mov QWORD PTR [rip + main_cur_opt], rbx
    cmp r14d, r12d
    jge .Ltn_missing
    mov r15, QWORD PTR [r13 + r14*8]
    inc r14d                            /* caller's argv cursor advances */
    mov QWORD PTR [rsp + 8], r15        /* token for error message */
    mov r12, r15                        /* cursor */
    xor r13d, r13d                      /* count */
.Ltn_next:
.Ltn_ws1:
    movzx eax, BYTE PTR [r12]
    cmp al, ' '
    je .Ltn_ws1_inc
    cmp al, 9
    jne .Ltn_num_start
.Ltn_ws1_inc:
    inc r12
    jmp .Ltn_ws1
.Ltn_num_start:
    cmp al, '0'
    jb .Ltn_bad
    cmp al, '9'
    ja .Ltn_bad
    xor r8d, r8d
.Ltn_digits:
    movzx eax, BYTE PTR [r12]
    cmp al, '0'
    jb .Ltn_digits_done
    cmp al, '9'
    ja .Ltn_digits_done
    cmp r8d, 12
    ja .Ltn_bad
    imul r8d, r8d, 10
    sub eax, '0'
    add r8d, eax
    cmp r8d, 127
    ja .Ltn_bad
    inc r12
    jmp .Ltn_digits
.Ltn_digits_done:
    cmp r13d, 16
    jae .Ltn_bad
    mov rax, QWORD PTR [rsp]
    mov BYTE PTR [rax + r13], r8b
    inc r13d
.Ltn_ws2:
    movzx eax, BYTE PTR [r12]
    cmp al, ' '
    je .Ltn_ws2_inc
    cmp al, 9
    jne .Ltn_after_ws
.Ltn_ws2_inc:
    inc r12
    jmp .Ltn_ws2
.Ltn_after_ws:
    test al, al
    jz .Ltn_ok
    cmp al, ','
    jne .Ltn_bad
    inc r12
    jmp .Ltn_next
.Ltn_ok:
    /* reject duplicate pitches: note-off is matched by MIDI note */
    xor ecx, ecx
.Ltn_dup_outer:
    cmp ecx, r13d
    jae .Ltn_dup_ok
    mov r8, QWORD PTR [rsp]
    movzx eax, BYTE PTR [r8 + rcx]
    lea edx, [ecx + 1]
.Ltn_dup_inner:
    cmp edx, r13d
    jae .Ltn_dup_next
    cmp al, BYTE PTR [r8 + rdx]
    je .Ltn_bad
    inc edx
    jmp .Ltn_dup_inner
.Ltn_dup_next:
    inc ecx
    jmp .Ltn_dup_outer
.Ltn_dup_ok:
    mov DWORD PTR [rip + main_opt_notes_count], r13d
    xor eax, eax
    jmp .Ltn_ret
.Ltn_bad:
    mov rdi, QWORD PTR [rip + main_cur_opt]
    mov rsi, QWORD PTR [rsp + 8]
    call .Lprint_bad_value
    mov eax, -1
    jmp .Ltn_ret
.Ltn_missing:
    lea rdi, [rip + .Lerr_missing_1]
    call io_print_err
    mov rdi, QWORD PTR [rip + main_cur_opt]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    mov eax, -1
.Ltn_ret:
    add rsp, 32
    pop r15
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* Print unsigned 64-bit rdi in decimal to stdout. */
.Lprint_u64:
    sub rsp, 40
    mov rax, rdi
    lea r8, [rsp + 39]
    mov BYTE PTR [r8], 0
    xor ecx, ecx
    test rax, rax
    jnz .Lpu_loop
    dec r8
    mov BYTE PTR [r8], '0'
    mov ecx, 1
    jmp .Lpu_out
.Lpu_loop:
    xor edx, edx
    mov r9d, 10
    div r9
    add dl, '0'
    dec r8
    mov BYTE PTR [r8], dl
    inc ecx
    test rax, rax
    jnz .Lpu_loop
.Lpu_out:
    mov rsi, r8
    mov edx, ecx
    mov edi, 1
    call io_write_all
    add rsp, 40
    ret

/* Print 3-digit zero-padded value edi (0..999) to stdout. */
.Lprint_pad3:
    sub rsp, 24
    mov eax, edi
    xor edx, edx
    mov ecx, 100
    div ecx
    add al, '0'
    mov BYTE PTR [rsp], al
    mov eax, edx
    xor edx, edx
    mov ecx, 10
    div ecx
    add al, '0'
    add dl, '0'
    mov BYTE PTR [rsp + 1], al
    mov BYTE PTR [rsp + 2], dl
    mov edi, 1
    mov rsi, rsp
    mov edx, 3
    call io_write_all
    add rsp, 24
    ret

/* Print 2-digit zero-padded value edi (0..99) to stdout. */
.Lprint_pad2:
    sub rsp, 24
    mov eax, edi
    xor edx, edx
    mov ecx, 10
    div ecx
    add al, '0'
    add dl, '0'
    mov BYTE PTR [rsp], al
    mov BYTE PTR [rsp + 1], dl
    mov edi, 1
    mov rsi, rsp
    mov edx, 2
    call io_write_all
    add rsp, 24
    ret

/* Print 4-digit zero-padded value edi (0..9999) to stdout. */
.Lprint_pad4:
    sub rsp, 24
    mov eax, edi
    xor edx, edx
    mov ecx, 1000
    div ecx
    add al, '0'
    mov BYTE PTR [rsp], al
    mov eax, edx
    xor edx, edx
    mov ecx, 100
    div ecx
    add al, '0'
    mov BYTE PTR [rsp + 1], al
    mov eax, edx
    xor edx, edx
    mov ecx, 10
    div ecx
    add al, '0'
    add dl, '0'
    mov BYTE PTR [rsp + 2], al
    mov BYTE PTR [rsp + 3], dl
    mov edi, 1
    mov rsi, rsp
    mov edx, 4
    call io_write_all
    add rsp, 24
    ret

/* .Lkv(rdi=label incl trailing space, esi=value): print label + uint. */
.Lkv:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi
    mov r12d, esi
    call io_print
    mov edi, r12d
    call io_print_uint
    lea rdi, [rip + .Lstr_space_only]
    call io_print
    add rsp, 8
    pop r12
    pop rbx
    ret

/*
 * .Lresolve_preset_index() -> eax = preset index, or -1 on error (printed).
 * Uses --category/--track if --category is set, else --preset (default 0).
 */
.Lresolve_preset_index:
    sub rsp, 8
    mov eax, DWORD PTR [rip + main_opt_category]
    test eax, eax
    js .Lrpi_preset
    cmp eax, 15
    ja .Lrpi_err_range
    mov ecx, eax
    shl ecx, 8
    mov edx, DWORD PTR [rip + main_opt_track]
    test edx, edx
    jns .Lrpi_have_track
    xor edx, edx
.Lrpi_have_track:
    cmp edx, 255
    ja .Lrpi_err_range
    lea eax, [rcx + rdx]
    add rsp, 8
    ret
.Lrpi_preset:
    cmp DWORD PTR [rip + main_opt_track], 0
    jge .Lrpi_err_track
    mov eax, DWORD PTR [rip + main_opt_preset]
    test eax, eax
    jns .Lrpi_have_preset
    xor eax, eax
.Lrpi_have_preset:
    cmp eax, 4095
    ja .Lrpi_err_range
    add rsp, 8
    ret
.Lrpi_err_track:
    lea rdi, [rip + .Lerr_track_req]
    call io_print_err
    mov eax, -1
    add rsp, 8
    ret
.Lrpi_err_range:
    lea rdi, [rip + .Lerr_range]
    call io_print_err
    mov eax, -1
    add rsp, 8
    ret

/* ================================================================== */
/*  main_cli(edi=argc, rsi=argv) -> eax exit code                       */
/* ================================================================== */
.type main_cli, @function
main_cli:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8                          /* align stack for calls */

    /* defaults */
    mov DWORD PTR [rip + main_mode], MODE_UI
    mov QWORD PTR [rip + main_opt_shot], 0
    mov QWORD PTR [rip + main_opt_render], 0
    mov QWORD PTR [rip + main_cur_opt], 0
    mov DWORD PTR [rip + main_opt_preset], -1
    mov DWORD PTR [rip + main_opt_category], -1
    mov DWORD PTR [rip + main_opt_track], -1
    mov DWORD PTR [rip + main_opt_show], -1
    mov DWORD PTR [rip + main_opt_note], -1
    mov DWORD PTR [rip + main_opt_octave], -1
    mov DWORD PTR [rip + main_opt_tick], -1
    mov DWORD PTR [rip + main_opt_velocity], -1
    mov DWORD PTR [rip + main_opt_duration], -1
    mov DWORD PTR [rip + main_opt_gate_ms], -1
    mov DWORD PTR [rip + main_opt_seconds], -1
    mov DWORD PTR [rip + main_opt_limit], -1
    mov DWORD PTR [rip + main_opt_notes_count], 0
    mov DWORD PTR [rip + main_opt_strum_ms], 0
    mov DWORD PTR [rip + main_opt_playing], 0
    mov DWORD PTR [rip + main_opt_audiolive], 0
    mov DWORD PTR [rip + main_opt_voicing], 0
    mov QWORD PTR [rip + main_opt_macros], 0
    mov DWORD PTR [rip + main_v_cur], 0
    mov DWORD PTR [rip + main_v_note], 60
    mov DWORD PTR [rip + main_v_vel], 110
    mov DWORD PTR [rip + main_v_dur], 6000
    mov DWORD PTR [rip + main_v_sec], 5
    mov QWORD PTR [rip + main_v_elapsed], 0
    mov QWORD PTR [rip + main_v_data], 0

    mov r12d, DWORD PTR [rip + main_argc]
    mov r13, QWORD PTR [rip + main_argv]
    mov r14d, 1

.Larg_loop:
    cmp r14d, r12d
    jge .Lparse_done
    mov rbx, QWORD PTR [r13 + r14*8]
    inc r14d

    OPT_IS ui
    jnz .A_ui
    OPT_IS shot
    jnz .A_shot
    OPT_IS list
    jnz .A_list
    OPT_IS show
    jnz .A_show
    OPT_IS render
    jnz .A_render
    OPT_IS bench
    jnz .A_bench
    OPT_IS version
    jnz .A_version
    OPT_IS help
    jnz .A_help
    OPT_IS h
    jnz .A_help
    OPT_IS preset
    jnz .A_preset_val
    OPT_IS category
    jnz .A_category_val
    OPT_IS track
    jnz .A_track_val
    OPT_IS note
    jnz .A_note_val
    OPT_IS octave
    jnz .A_octave_val
    OPT_IS tick
    jnz .A_tick_val
    OPT_IS playing
    jnz .A_playing
    OPT_IS audiolive
    jnz .A_audiolive
    OPT_IS velocity
    jnz .A_velocity_val
    OPT_IS duration
    jnz .A_duration_val
    OPT_IS gatems
    jnz .A_gatems_val
    OPT_IS seconds
    jnz .A_seconds_val
    OPT_IS limit
    jnz .A_limit_val
    OPT_IS notes
    jnz .A_notes_val
    OPT_IS strumms
    jnz .A_strumms_val
    OPT_IS voicing
    jnz .A_voicing_val
    OPT_IS macros
    jnz .A_macros_val

    /* unknown option */
    lea rdi, [rip + .Lerr_unknown]
    call io_print_err
    mov rdi, rbx
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    lea rdi, [rip + .Lerr_try_help]
    call io_print_err
    jmp .Lcli_exit_2

.A_ui:
    mov DWORD PTR [rip + main_mode], MODE_UI
    jmp .Larg_loop
.A_shot:
    mov QWORD PTR [rip + main_cur_opt], rbx
    cmp r14d, r12d
    jge .Lmissing_path
    mov rax, QWORD PTR [r13 + r14*8]
    inc r14d
    mov QWORD PTR [rip + main_opt_shot], rax
    mov DWORD PTR [rip + main_mode], MODE_SHOT
    jmp .Larg_loop
.A_list:
    mov DWORD PTR [rip + main_mode], MODE_LIST
    jmp .Larg_loop
.A_show:
    lea rdi, [rip + main_opt_show]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    mov DWORD PTR [rip + main_mode], MODE_SHOW
    jmp .Larg_loop
.A_render:
    mov QWORD PTR [rip + main_cur_opt], rbx
    cmp r14d, r12d
    jge .Lmissing_path
    mov rax, QWORD PTR [r13 + r14*8]
    inc r14d
    mov QWORD PTR [rip + main_opt_render], rax
    mov DWORD PTR [rip + main_mode], MODE_RENDER
    jmp .Larg_loop
.A_bench:
    mov DWORD PTR [rip + main_mode], MODE_BENCH
    jmp .Larg_loop
.A_version:
    mov DWORD PTR [rip + main_mode], MODE_VERSION
    jmp .Larg_loop
.A_help:
    mov DWORD PTR [rip + main_mode], MODE_HELP
    jmp .Larg_loop
.A_preset_val:
    lea rdi, [rip + main_opt_preset]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_category_val:
    lea rdi, [rip + main_opt_category]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_track_val:
    lea rdi, [rip + main_opt_track]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_note_val:
    lea rdi, [rip + main_opt_note]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_octave_val:
    lea rdi, [rip + main_opt_octave]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_tick_val:
    lea rdi, [rip + main_opt_tick]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_playing:
    mov DWORD PTR [rip + main_opt_playing], 1
    jmp .Larg_loop
.A_audiolive:
    mov DWORD PTR [rip + main_opt_audiolive], 1
    jmp .Larg_loop
.A_velocity_val:
    lea rdi, [rip + main_opt_velocity]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_duration_val:
    lea rdi, [rip + main_opt_duration]
    call .Ltake_ms
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_gatems_val:
    lea rdi, [rip + main_opt_gate_ms]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_seconds_val:
    lea rdi, [rip + main_opt_seconds]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_limit_val:
    lea rdi, [rip + main_opt_limit]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_notes_val:
    lea rdi, [rip + main_notes]
    call .Ltake_notes
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_strumms_val:
    lea rdi, [rip + main_opt_strum_ms]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    jmp .Larg_loop
.A_voicing_val:
    lea rdi, [rip + main_opt_voicing]
    call .Ltake_int
    test eax, eax
    js .Lcli_exit_2
    mov eax, DWORD PTR [rip + main_opt_voicing]
    cmp eax, 3
    ja .Lrange_error
    jmp .Larg_loop
.A_macros_val:
    mov QWORD PTR [rip + main_cur_opt], rbx
    cmp r14d, r12d
    jge .Lmissing_path
    mov rsi, QWORD PTR [r13 + r14*8]
    inc r14d
    /* Parse up to 8 comma-separated signed ints (-100..100) into main_opt_macros */
    lea rdi, [rip + main_opt_macros]
    mov QWORD PTR [rdi], 0
    xor ecx, ecx                    /* macro idx 0..7 */
.Lmcsv_next:
    cmp ecx, 8
    jge .Larg_loop
    movzx eax, BYTE PTR [rsi]
    test al, al
    jz .Larg_loop
    mov r8d, 1                      /* sign */
    cmp al, '-'
    jne .Lmcsv_pos
    mov r8d, -1
    inc rsi
    jmp .Lmcsv_dig
.Lmcsv_pos:
    cmp al, '+'
    jne .Lmcsv_dig
    inc rsi
.Lmcsv_dig:
    xor edx, edx                    /* accum */
    xor r9d, r9d                    /* digit count */
.Lmcsv_dl:
    movzx eax, BYTE PTR [rsi]
    sub eax, '0'
    cmp eax, 9
    ja .Lmcsv_dend
    imul edx, edx, 10
    add edx, eax
    inc r9d
    inc rsi
    jmp .Lmcsv_dl
.Lmcsv_dend:
    test r9d, r9d
    jz .Lrange_error
    imul edx, r8d
    cmp edx, -100
    jl .Lrange_error
    cmp edx, 100
    jg .Lrange_error
    mov BYTE PTR [rdi + rcx], dl
    inc rcx
    movzx eax, BYTE PTR [rsi]
    test al, al
    jz .Larg_loop
    cmp al, ','
    jne .Lrange_error
    inc rsi
    jmp .Lmcsv_next

.Lmissing_path:
    lea rdi, [rip + .Lerr_missing_1]
    call io_print_err
    mov rdi, QWORD PTR [rip + main_cur_opt]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    jmp .Lcli_exit_2

/* ---------------- dispatch ---------------- */
.Lparse_done:
    mov eax, DWORD PTR [rip + main_mode]
    cmp eax, MODE_SHOT
    je .Lh_shot
    cmp eax, MODE_LIST
    je .Lh_list
    cmp eax, MODE_SHOW
    je .Lh_show
    cmp eax, MODE_RENDER
    je .Lh_render
    cmp eax, MODE_BENCH
    je .Lh_bench
    cmp eax, MODE_VERSION
    je .Lh_version
    cmp eax, MODE_HELP
    je .Lh_help
    /* MODE_UI */
    call x11_run
    jmp .Lcli_ret

.Lh_version:
    lea rdi, [rip + .Lstr_version]
    call io_println
    lea rdi, [rip + .Lstr_ver_presets]
    call io_print
    call preset_count
    mov edi, eax
    call io_print_uint
    lea rdi, [rip + .Lnl]
    call io_print
    xor eax, eax
    jmp .Lcli_ret

.Lh_help:
    lea rdi, [rip + .Lhelp_text]
    call io_print
    xor eax, eax
    jmp .Lcli_ret

/* ---------------- --shot ---------------- */
.Lh_shot:
    mov rdi, QWORD PTR [rip + main_opt_shot]
    test rdi, rdi
    jz .Lrange_error
    call .Lresolve_preset_index
    test eax, eax
    js .Lcli_exit_2
    mov DWORD PTR [rip + main_v_cur], eax

    mov eax, DWORD PTR [rip + main_opt_note]
    test eax, eax
    js .Ls_note_ok
    cmp eax, 127
    ja .Lrange_error
.Ls_note_ok:
    mov eax, DWORD PTR [rip + main_opt_octave]
    test eax, eax
    js .Ls_oct_ok
    cmp eax, 2
    jb .Lrange_error
    cmp eax, 6
    ja .Lrange_error
.Ls_oct_ok:
    mov eax, DWORD PTR [rip + main_opt_tick]
    test eax, eax
    js .Ls_tick_ok
    cmp eax, 1000000
    ja .Lrange_error
.Ls_tick_ok:

    lea rdi, [rip + main_ui_ctx]
    call ui_init
    mov eax, DWORD PTR [rip + main_v_cur]
    mov DWORD PTR [rip + main_ui_ctx + UI_CUR_PRESET], eax
    mov ecx, eax
    shr ecx, 8
    mov DWORD PTR [rip + main_ui_ctx + UI_CATEGORY], ecx
    and eax, 255
    sub eax, 2
    jns .Ls_scr_pos
    xor eax, eax
.Ls_scr_pos:
    cmp eax, 248
    jbe .Ls_scr_ok
    mov eax, 248
.Ls_scr_ok:
    mov DWORD PTR [rip + main_ui_ctx + UI_LIST_SCROLL], eax
    mov eax, DWORD PTR [rip + main_opt_note]
    test eax, eax
    js .Ls_note_skip
    mov DWORD PTR [rip + main_ui_ctx + UI_NOTE], eax
.Ls_note_skip:
    mov eax, DWORD PTR [rip + main_opt_octave]
    test eax, eax
    js .Ls_oct_skip
    mov DWORD PTR [rip + main_ui_ctx + UI_OCTAVE], eax
.Ls_oct_skip:
    mov eax, DWORD PTR [rip + main_opt_tick]
    test eax, eax
    js .Ls_tick_skip
    mov DWORD PTR [rip + main_ui_ctx + UI_TICK], eax
.Ls_tick_skip:
    mov eax, DWORD PTR [rip + main_opt_playing]
    mov DWORD PTR [rip + main_ui_ctx + UI_PLAYING], eax
    mov eax, DWORD PTR [rip + main_opt_audiolive]
    mov DWORD PTR [rip + main_ui_ctx + UI_AUDIO_LIVE], eax
    mov eax, DWORD PTR [rip + main_opt_voicing]
    mov DWORD PTR [rip + main_ui_ctx + UI_VOICING], eax
    mov rax, QWORD PTR [rip + main_opt_macros]
    mov QWORD PTR [rip + main_ui_ctx + UI_MACROS], rax

    /* If --playing, pre-render real audio so scope & stereo meters show genuine DSP signal */
    cmp DWORD PTR [rip + main_ui_ctx + UI_PLAYING], 0
    je .Ls_no_prerender
    mov edi, DWORD PTR [rip + main_v_cur]
    call preset_get
    mov rdi, rax
    call dsp_init
    lea rdi, [rip + main_ui_ctx + UI_MACROS]
    call dsp_set_macros
    mov edi, DWORD PTR [rip + main_ui_ctx + UI_NOTE]
    mov esi, DWORD PTR [rip + main_ui_ctx + UI_VOICING]
    mov edx, DWORD PTR [rip + main_ui_ctx + UI_CATEGORY]
    lea rcx, [rip + main_exp_notes]
    call dsp_voicing_notes
    mov r13d, eax                   /* note count */
    xor r15d, r15d
.Ls_pr_on:
    cmp r15d, r13d
    jge .Ls_pr_render
    lea rcx, [rip + main_exp_notes]
    movzx esi, BYTE PTR [rcx + r15]
    mov edx, 108
    call dsp_note_on
    inc r15d
    jmp .Ls_pr_on
.Ls_pr_render:
    mov r13d, 9                     /* 9 * 2048 = 18,432 frames (~0.38s into note) */
.Ls_pr_blk:
    test r13d, r13d
    jz .Ls_no_prerender
    lea rdi, [rip + main_block_buf]
    mov esi, 2048
    call dsp_render_block
    dec r13d
    jmp .Ls_pr_blk
.Ls_no_prerender:

    mov rdi, QWORD PTR [rip + main_opt_shot]
    call io_open_write
    test rax, rax
    js .Lshot_open_err
    mov r14d, eax                       /* fd */

    mov edi, r14d
    lea rsi, [rip + .Lbmp_header]
    mov edx, 54
    call io_write_all
    test rax, rax
    js .Lshot_write_err

    xor r12d, r12d
.Lshot_loop:
    lea rdi, [rip + main_ui_ctx]
    mov esi, r12d
    shl esi, 4                          /* band_top = band * 16 */
    lea rdx, [rip + main_band_buf]
    call ui_render_band
    mov edi, r14d
    lea rsi, [rip + main_band_buf]
    mov edx, UI_BAND_BYTES
    call io_write_all
    test rax, rax
    js .Lshot_write_err
    inc r12d
    cmp r12d, UI_BANDS
    jb .Lshot_loop

    mov edi, r14d
    call io_close
    lea rdi, [rip + .Lstr_wrote_bmp]
    call io_print
    mov rdi, QWORD PTR [rip + main_opt_shot]
    call io_println
    xor eax, eax
    jmp .Lcli_ret
.Lshot_write_err:
    mov edi, r14d
    call io_close
    jmp .Lwrite_error
.Lshot_open_err:
    lea rdi, [rip + .Lerr_open]
    call io_print_err
    mov rdi, QWORD PTR [rip + main_opt_shot]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    jmp .Lcli_exit_2

/* ---------------- --list ---------------- */
.Lh_list:
    mov eax, DWORD PTR [rip + main_opt_category]
    test eax, eax
    js .Llist_nocat
    cmp eax, 15
    ja .Lrange_error
    mov r12d, eax
    shl r12d, 8                         /* start = cat*256 */
    mov r13d, 256                       /* default count for one feel */
    mov eax, DWORD PTR [rip + main_opt_limit]
    test eax, eax
    js .Llist_go
    cmp eax, 1
    jb .Lrange_error
    cmp eax, 4096
    ja .Lrange_error
    cmp eax, 256
    jbe .Llist_cat_lim
    mov eax, 256
.Llist_cat_lim:
    mov r13d, eax
    jmp .Llist_go
.Llist_nocat:
    xor r12d, r12d
    mov r13d, 4096
    mov eax, DWORD PTR [rip + main_opt_limit]
    test eax, eax
    js .Llist_go
    cmp eax, 1
    jb .Lrange_error
    cmp eax, 4096
    ja .Lrange_error
    mov r13d, eax
.Llist_go:
    lea rdi, [rip + .Lstr_list_header]
    call io_println
.Llist_loop:
    test r13d, r13d
    jz .Llist_done
    mov edi, r12d
    call .Lprint_pad4
    lea rdi, [rip + .Lstr_sep1]
    call io_print
    mov edi, r12d
    call preset_get
    mov r15, rax                        /* record */
    movzx edi, BYTE PTR [r15 + PR_CAT]
    call preset_category_name
    mov rdi, rax
    call io_print
    lea rdi, [rip + .Lstr_sep2]
    call io_print
    mov rdi, r15
    lea rsi, [rip + main_name_buf]
    call preset_build_name
    lea rdi, [rip + main_name_buf]
    call io_print
    lea rdi, [rip + .Lstr_sep3]
    call io_print
    mov rdi, r15
    lea rsi, [rip + main_desc_buf]
    call preset_build_desc
    lea rdi, [rip + main_desc_buf]
    call io_println
    inc r12d
    dec r13d
    jmp .Llist_loop
.Llist_done:
    xor eax, eax
    jmp .Lcli_ret

/* ---------------- --show ---------------- */
.Lh_show:
    mov eax, DWORD PTR [rip + main_opt_show]
    test eax, eax
    js .Lrange_error
    cmp eax, 4095
    ja .Lrange_error
    mov DWORD PTR [rip + main_v_cur], eax
    mov edi, eax
    call preset_get
    mov r15, rax                        /* record */

    lea rdi, [rip + .Lstr_preset_lbl]
    call io_print
    mov edi, DWORD PTR [rip + main_v_cur]
    call .Lprint_pad4
    lea rdi, [rip + .Lnl]
    call io_print

    mov rdi, r15
    lea rsi, [rip + main_name_buf]
    call preset_build_name
    lea rdi, [rip + .Lstr_name_lbl]
    call io_print
    lea rdi, [rip + main_name_buf]
    call io_println

    movzx r14d, BYTE PTR [r15 + PR_CAT]
    mov edi, r14d
    call preset_category_name
    mov r13, rax
    mov edi, r14d
    call preset_category_sub
    mov r12, rax
    lea rdi, [rip + .Lstr_feel_lbl]
    call io_print
    mov rdi, r13
    call io_print
    lea rdi, [rip + .Lstr_dash]
    call io_print
    mov rdi, r12
    call io_println

    mov rdi, r15
    lea rsi, [rip + main_desc_buf]
    call preset_build_desc
    lea rdi, [rip + .Lstr_scene_lbl]
    call io_print
    lea rdi, [rip + main_desc_buf]
    call io_println

    /* macros */
    lea rdi, [rip + .Lstr_macros_lbl]
    call io_print
    lea rdi, [rip + .Lstr_warmth]
    movzx esi, BYTE PTR [r15 + PR_M_WARMTH]
    call .Lkv
    lea rdi, [rip + .Lstr_air]
    movzx esi, BYTE PTR [r15 + PR_M_AIR]
    call .Lkv
    lea rdi, [rip + .Lstr_grit]
    movzx esi, BYTE PTR [r15 + PR_M_GRIT]
    call .Lkv
    lea rdi, [rip + .Lstr_width]
    movzx esi, BYTE PTR [r15 + PR_M_WIDTH]
    call .Lkv
    lea rdi, [rip + .Lstr_motion]
    movzx esi, BYTE PTR [r15 + PR_M_MOTION]
    call .Lkv
    lea rdi, [rip + .Lstr_tension]
    movzx esi, BYTE PTR [r15 + PR_M_TENSION]
    call .Lkv
    lea rdi, [rip + .Lstr_space]
    movzx esi, BYTE PTR [r15 + PR_M_SPACE]
    call .Lkv
    lea rdi, [rip + .Lstr_bloom]
    movzx esi, BYTE PTR [r15 + PR_M_BLOOM]
    call .Lkv
    lea rdi, [rip + .Lnl]
    call io_print

    /* engine + oscillators */
    lea rdi, [rip + .Lstr_engine_lbl]
    call io_print
    lea rdi, [rip + .Lstr_engine]
    movzx esi, BYTE PTR [r15 + PR_ENGINE]
    call .Lkv
    lea rdi, [rip + .Lstr_wave1]
    movzx esi, BYTE PTR [r15 + PR_WAVE1]
    call .Lkv
    lea rdi, [rip + .Lstr_wave2]
    movzx esi, BYTE PTR [r15 + PR_WAVE2]
    call .Lkv
    lea rdi, [rip + .Lstr_detune]
    movzx esi, BYTE PTR [r15 + PR_DETUNE]
    call .Lkv
    lea rdi, [rip + .Lstr_mix]
    movzx esi, BYTE PTR [r15 + PR_MIX]
    call .Lkv
    lea rdi, [rip + .Lstr_sub]
    movzx esi, BYTE PTR [r15 + PR_SUB]
    call .Lkv
    lea rdi, [rip + .Lstr_noise]
    movzx esi, BYTE PTR [r15 + PR_NOISE]
    call .Lkv
    lea rdi, [rip + .Lnl]
    call io_print

    /* filter */
    lea rdi, [rip + .Lstr_filter_lbl]
    call io_print
    lea rdi, [rip + .Lstr_cutoff]
    movzx esi, BYTE PTR [r15 + PR_CUTOFF]
    call .Lkv
    lea rdi, [rip + .Lstr_reso]
    movzx esi, BYTE PTR [r15 + PR_RESO]
    call .Lkv
    lea rdi, [rip + .Lstr_ftype]
    movzx esi, BYTE PTR [r15 + PR_FTYPE]
    call .Lkv
    lea rdi, [rip + .Lstr_drive]
    movzx esi, BYTE PTR [r15 + PR_DRIVE]
    call .Lkv
    lea rdi, [rip + .Lstr_fenv]
    movzx esi, BYTE PTR [r15 + PR_FENV_AMT]
    call .Lkv
    lea rdi, [rip + .Lstr_fdec]
    movzx esi, BYTE PTR [r15 + PR_FENV_DECAY]
    call .Lkv
    lea rdi, [rip + .Lstr_velsens]
    movzx esi, BYTE PTR [r15 + PR_VEL_SENS]
    call .Lkv
    lea rdi, [rip + .Lstr_penv]
    movzx esi, BYTE PTR [r15 + PR_PENV]
    call .Lkv
    lea rdi, [rip + .Lnl]
    call io_print

    /* envelope + LFO */
    lea rdi, [rip + .Lstr_env_lbl]
    call io_print
    lea rdi, [rip + .Lstr_attack]
    movzx esi, BYTE PTR [r15 + PR_ATTACK]
    call .Lkv
    lea rdi, [rip + .Lstr_decay]
    movzx esi, BYTE PTR [r15 + PR_DECAY]
    call .Lkv
    lea rdi, [rip + .Lstr_sustain]
    movzx esi, BYTE PTR [r15 + PR_SUSTAIN]
    call .Lkv
    lea rdi, [rip + .Lstr_release]
    movzx esi, BYTE PTR [r15 + PR_RELEASE]
    call .Lkv
    lea rdi, [rip + .Lstr_lforate]
    movzx esi, BYTE PTR [r15 + PR_LFO_RATE]
    call .Lkv
    lea rdi, [rip + .Lstr_lfoshape]
    movzx esi, BYTE PTR [r15 + PR_LFO_SHAPE]
    call .Lkv
    lea rdi, [rip + .Lstr_lfodepth]
    movzx esi, BYTE PTR [r15 + PR_LFO_DEPTH]
    call .Lkv
    lea rdi, [rip + .Lstr_glide]
    movzx esi, BYTE PTR [r15 + PR_GLIDE]
    call .Lkv
    lea rdi, [rip + .Lnl]
    call io_print

    /* FX */
    lea rdi, [rip + .Lstr_fx_lbl]
    call io_print
    lea rdi, [rip + .Lstr_reverb]
    movzx esi, BYTE PTR [r15 + PR_REVERB]
    call .Lkv
    lea rdi, [rip + .Lstr_delay]
    movzx esi, BYTE PTR [r15 + PR_DELAY]
    call .Lkv
    lea rdi, [rip + .Lstr_chorus]
    movzx esi, BYTE PTR [r15 + PR_CHORUS]
    call .Lkv
    lea rdi, [rip + .Lstr_shimmer]
    movzx esi, BYTE PTR [r15 + PR_SHIMMER]
    call .Lkv
    lea rdi, [rip + .Lnl]
    call io_print

    xor eax, eax
    jmp .Lcli_ret

/* ---------------- --render ---------------- */
.Lh_render:
    mov rdi, QWORD PTR [rip + main_opt_render]
    test rdi, rdi
    jz .Lrange_error
    call .Lresolve_preset_index
    test eax, eax
    js .Lcli_exit_2
    mov DWORD PTR [rip + main_v_cur], eax

    /* note */
    mov eax, DWORD PTR [rip + main_opt_note]
    test eax, eax
    jns .Lrn_check
    mov eax, 60
    jmp .Lrn_store
.Lrn_check:
    cmp eax, 127
    ja .Lrange_error
.Lrn_store:
    mov DWORD PTR [rip + main_v_note], eax
    /* velocity */
    mov eax, DWORD PTR [rip + main_opt_velocity]
    test eax, eax
    jns .Lrv_check
    mov eax, 110
    jmp .Lrv_store
.Lrv_check:
    cmp eax, 1
    jb .Lrange_error
    cmp eax, 127
    ja .Lrange_error
.Lrv_store:
    mov DWORD PTR [rip + main_v_vel], eax
    /* duration */
    mov eax, DWORD PTR [rip + main_opt_duration]
    test eax, eax
    jns .Lrd_check
    mov eax, 6000
    jmp .Lrd_store
.Lrd_check:
    cmp eax, 50
    jb .Lrange_error
    cmp eax, 60000
    ja .Lrange_error
.Lrd_store:
    mov DWORD PTR [rip + main_v_dur], eax
    /* gate */
    mov ecx, DWORD PTR [rip + main_opt_gate_ms]
    test ecx, ecx
    jns .Lrg_check
    imul ecx, eax, 7
    mov eax, ecx
    xor edx, edx
    mov r8d, 10
    div r8d
    mov ecx, eax
.Lrg_check:
    cmp ecx, 1
    jb .Lrange_error
    cmp ecx, DWORD PTR [rip + main_v_dur]
    ja .Lrange_error
    mov DWORD PTR [rip + main_v_gate], ecx
    /* strum */
    mov eax, DWORD PTR [rip + main_opt_strum_ms]
    cmp eax, 1000
    ja .Lrange_error
    test eax, eax
    jz .Lrg_strum_ok
    cmp DWORD PTR [rip + main_opt_notes_count], 0
    jne .Lrg_strum_ok
    lea rdi, [rip + .Lerr_strum_req]
    call io_print_err
    jmp .Lcli_exit_2
.Lrg_strum_ok:
    /* every chord note must finish its gate before the render ends */
    mov eax, DWORD PTR [rip + main_opt_notes_count]
    test eax, eax
    jz .Lrg_fit_ok
    dec eax
    mov ecx, DWORD PTR [rip + main_opt_strum_ms]
    imul eax, ecx
    add eax, DWORD PTR [rip + main_v_gate]
    cmp eax, DWORD PTR [rip + main_v_dur]
    jbe .Lrg_fit_ok
    lea rdi, [rip + .Lerr_chord_fit]
    call io_print_err
    jmp .Lcli_exit_2
.Lrg_fit_ok:

    /* total frames and data size */
    mov eax, DWORD PTR [rip + main_v_dur]
    imul eax, eax, 48
    mov DWORD PTR [rip + main_v_total], eax
    mov edx, eax
    shl rdx, 2
    mov QWORD PTR [rip + main_v_data], rdx

    /* WAV header */
    lea rsi, [rip + .Lwav_template]
    lea rdi, [rip + main_file_hdr]
    mov ecx, 44
    cld
    rep movsb
    mov rax, QWORD PTR [rip + main_v_data]
    lea ecx, [rax + 36]
    mov DWORD PTR [rip + main_file_hdr + 4], ecx
    mov DWORD PTR [rip + main_file_hdr + 40], eax

    mov rdi, QWORD PTR [rip + main_opt_render]
    call io_open_write
    test rax, rax
    js .Lrender_open_err
    mov r14d, eax                       /* fd */

    mov edi, r14d
    lea rsi, [rip + main_file_hdr]
    mov edx, 44
    call io_write_all
    test rax, rax
    js .Lrender_write_err

    mov edi, DWORD PTR [rip + main_v_cur]
    call preset_get
    mov rdi, rax
    call dsp_init
    lea rdi, [rip + main_opt_macros]
    call dsp_set_macros
    /* One event loop renders both single notes and chords.  If --notes was
       not supplied, expand --note using --voicing (0=single, 1..3=chord). */
    cmp DWORD PTR [rip + main_opt_notes_count], 0
    jne .Lrender_events
    mov edi, DWORD PTR [rip + main_v_note]
    mov esi, DWORD PTR [rip + main_opt_voicing]
    mov edx, DWORD PTR [rip + main_v_cur]
    shr edx, 8
    lea rcx, [rip + main_notes]
    call dsp_voicing_notes
    mov DWORD PTR [rip + main_opt_notes_count], eax
    mov DWORD PTR [rip + main_opt_strum_ms], 0
.Lrender_events:
    mov eax, DWORD PTR [rip + main_opt_strum_ms]
    imul eax, eax, 48
    mov DWORD PTR [rip + main_v_strum_f], eax
    mov eax, DWORD PTR [rip + main_v_gate]
    imul eax, eax, 48
    mov DWORD PTR [rip + main_v_gate_f], eax
    mov DWORD PTR [rip + main_v_elapsed_f], 0
    mov DWORD PTR [rip + main_v_on_idx], 0
    mov DWORD PTR [rip + main_v_rel_idx], 0

.Lpr_loop:
    mov r12d, DWORD PTR [rip + main_v_elapsed_f]
    cmp r12d, DWORD PTR [rip + main_v_total]
    jae .Lrender_done

    /* releases due at this frame (fired before new onsets) */
.Lpr_rel_loop:
    mov ecx, DWORD PTR [rip + main_v_rel_idx]
    cmp ecx, DWORD PTR [rip + main_opt_notes_count]
    jae .Lpr_rel_done
    mov eax, DWORD PTR [rip + main_v_strum_f]
    imul eax, ecx
    add eax, DWORD PTR [rip + main_v_gate_f]
    cmp eax, r12d
    ja .Lpr_rel_done
    lea rdx, [rip + main_notes]
    movzx edi, BYTE PTR [rdx + rcx]
    call dsp_note_off
    inc DWORD PTR [rip + main_v_rel_idx]
    jmp .Lpr_rel_loop
.Lpr_rel_done:

    /* onsets due at this frame */
.Lpr_on_loop:
    mov ecx, DWORD PTR [rip + main_v_on_idx]
    cmp ecx, DWORD PTR [rip + main_opt_notes_count]
    jae .Lpr_on_done
    mov eax, DWORD PTR [rip + main_v_strum_f]
    imul eax, ecx
    cmp eax, r12d
    ja .Lpr_on_done
    lea rdx, [rip + main_notes]
    movzx esi, BYTE PTR [rdx + rcx]
    mov edx, DWORD PTR [rip + main_v_vel]
    call dsp_note_on
    inc DWORD PTR [rip + main_v_on_idx]
    jmp .Lpr_on_loop
.Lpr_on_done:

    /* frames until next event or end, capped at 2048 */
    mov eax, DWORD PTR [rip + main_v_total]
    sub eax, r12d
    cmp eax, 2048
    jbe .Lpr_cap
    mov eax, 2048
.Lpr_cap:
    mov ecx, DWORD PTR [rip + main_v_on_idx]
    cmp ecx, DWORD PTR [rip + main_opt_notes_count]
    jae .Lpr_next_rel
    mov edx, DWORD PTR [rip + main_v_strum_f]
    imul edx, ecx
    sub edx, r12d
    jle .Lpr_next_rel
    cmp edx, eax
    jae .Lpr_next_rel
    mov eax, edx
.Lpr_next_rel:
    mov ecx, DWORD PTR [rip + main_v_rel_idx]
    cmp ecx, DWORD PTR [rip + main_opt_notes_count]
    jae .Lpr_frames_ok
    mov edx, DWORD PTR [rip + main_v_strum_f]
    imul edx, ecx
    add edx, DWORD PTR [rip + main_v_gate_f]
    sub edx, r12d
    jle .Lpr_frames_ok
    cmp edx, eax
    jae .Lpr_frames_ok
    mov eax, edx
.Lpr_frames_ok:
    test eax, eax
    jnz .Lpr_frames_pos
    mov eax, 1
.Lpr_frames_pos:
    call .Lrender_write_block
    test eax, eax
    js .Lrender_write_err
    add DWORD PTR [rip + main_v_elapsed_f], eax
    jmp .Lpr_loop

/* Render eax frames from the DSP into main_block_buf and write them to
   fd r14d.  Returns eax = frames written, or -1 on write failure. */
.Lrender_write_block:
    sub rsp, 8
    mov DWORD PTR [rip + main_v_frames], eax
    lea rdi, [rip + main_block_buf]
    mov esi, eax
    call dsp_render_block
    mov edx, DWORD PTR [rip + main_v_frames]
    shl edx, 2
    mov edi, r14d
    lea rsi, [rip + main_block_buf]
    call io_write_all
    test rax, rax
    js .Lrwb_err
    mov eax, DWORD PTR [rip + main_v_frames]
    add rsp, 8
    ret
.Lrwb_err:
    mov eax, -1
    add rsp, 8
    ret

.Lrender_done:
    mov edi, r14d
    call io_close
    lea rdi, [rip + .Lstr_rendered]
    call io_print
    mov edi, DWORD PTR [rip + main_v_total]
    call io_print_uint
    lea rdi, [rip + .Lstr_frames_mid]
    call io_print
    mov edi, DWORD PTR [rip + main_v_dur]
    call io_print_uint
    lea rdi, [rip + .Lstr_wav_tail]
    call io_print
    mov rdi, QWORD PTR [rip + main_opt_render]
    call io_println
    xor eax, eax
    jmp .Lcli_ret
.Lrender_write_err:
    mov edi, r14d
    call io_close
    jmp .Lwrite_error
.Lrender_open_err:
    lea rdi, [rip + .Lerr_open]
    call io_print_err
    mov rdi, QWORD PTR [rip + main_opt_render]
    call io_print_err
    lea rdi, [rip + .Lnl]
    call io_print_err
    jmp .Lcli_exit_2

/* ---------------- --bench ---------------- */
.Lh_bench:
    mov eax, DWORD PTR [rip + main_opt_preset]
    test eax, eax
    jns .Lb_preset_check
    xor eax, eax
    jmp .Lb_preset_store
.Lb_preset_check:
    cmp eax, 4095
    ja .Lrange_error
.Lb_preset_store:
    mov DWORD PTR [rip + main_v_cur], eax
    mov eax, DWORD PTR [rip + main_opt_seconds]
    test eax, eax
    jns .Lb_sec_check
    mov eax, 5
    jmp .Lb_sec_store
.Lb_sec_check:
    cmp eax, 1
    jb .Lrange_error
    cmp eax, 60
    ja .Lrange_error
.Lb_sec_store:
    mov DWORD PTR [rip + main_v_sec], eax

    mov edi, DWORD PTR [rip + main_v_cur]
    call preset_get
    mov rdi, rax
    call dsp_init
    mov esi, 60
    mov edx, 110
    call dsp_note_on

    mov eax, DWORD PTR [rip + main_v_sec]
    imul eax, eax, 48000
    mov DWORD PTR [rip + main_v_total], eax
    mov r13d, eax
    call io_clock_us
    mov QWORD PTR [rip + main_v_t0], rax

.Lb_loop:
    test r13d, r13d
    jz .Lb_done
    mov eax, r13d
    cmp eax, 512
    jbe .Lb_frames
    mov eax, 512
.Lb_frames:
    mov DWORD PTR [rip + main_v_frames], eax
    lea rdi, [rip + main_block_buf]
    mov esi, eax
    call dsp_render_block
    mov eax, DWORD PTR [rip + main_v_frames]
    sub r13d, eax
    jmp .Lb_loop

.Lb_done:
    call io_clock_us
    sub rax, QWORD PTR [rip + main_v_t0]
    mov QWORD PTR [rip + main_v_elapsed], rax

    mov eax, NR_getrusage
    mov edi, RUSAGE_SELF
    lea rsi, [rip + main_rusage]
    syscall

    /* title / preset / frames */
    lea rdi, [rip + .Lstr_bench_title]
    call io_println
    lea rdi, [rip + .Lstr_bench_preset]
    call io_print
    mov edi, DWORD PTR [rip + main_v_cur]
    call io_print_uint
    lea rdi, [rip + .Lnl]
    call io_print
    lea rdi, [rip + .Lstr_bench_frames]
    call io_print
    mov edi, DWORD PTR [rip + main_v_total]
    call io_print_uint
    lea rdi, [rip + .Lstr_bench_frames2]
    call io_print
    mov edi, DWORD PTR [rip + main_v_sec]
    call io_print_uint
    lea rdi, [rip + .Lstr_bench_frames3]
    call io_println

    /* wall: us/1000 . us%1000 ms */
    lea rdi, [rip + .Lstr_bench_wall]
    call io_print
    mov rax, QWORD PTR [rip + main_v_elapsed]
    xor edx, edx
    mov ecx, 1000
    div rcx                             /* rax = ms, rdx = us remainder */
    mov r12d, edx
    mov rdi, rax
    call .Lprint_u64
    lea rdi, [rip + .Ldot]
    call io_print
    mov edi, r12d
    call .Lprint_pad3
    lea rdi, [rip + .Lstr_ms_nl]
    call io_print

    /* speed: frames * 1e8 / (elapsed_us * 48000) = speed*100 */
    lea rdi, [rip + .Lstr_bench_speed]
    call io_print
    mov rcx, QWORD PTR [rip + main_v_elapsed]
    test rcx, rcx
    jnz .Lb_elapsed_ok
    mov ecx, 1
.Lb_elapsed_ok:
    imul rcx, rcx, 48000
    mov eax, DWORD PTR [rip + main_v_total]     /* zero-extends to rax */
    imul rax, rax, 100000000
    xor edx, edx
    div rcx                             /* rax = speed*100 */
    mov rbx, rax
    xor edx, edx
    mov ecx, 100
    mov rax, rbx
    div rcx                             /* rax = integer, rdx = hundredths */
    mov r12d, edx
    mov rdi, rax
    call .Lprint_u64
    lea rdi, [rip + .Ldot]
    call io_print
    mov edi, r12d
    call .Lprint_pad2
    lea rdi, [rip + .Lstr_realtime_tail]
    call io_print

    /* peak RSS: prefer VmHWM from /proc/self/status.  Some sandbox    */
    /* kernels report an inflated ru_maxrss, so fall back only if the   */
    /* proc file cannot be read.                                        */
    call .Lread_vmhwm
    test rax, rax
    jns .Lb_rss_ok
    mov rax, QWORD PTR [rip + main_rusage + 32]
.Lb_rss_ok:
    mov QWORD PTR [rip + main_v_elapsed], rax
    lea rdi, [rip + .Lstr_bench_rss]
    call io_print
    mov rdi, QWORD PTR [rip + main_v_elapsed]
    call .Lprint_u64
    lea rdi, [rip + .Lstr_kb_nl]
    call io_print

    xor eax, eax
    jmp .Lcli_ret

/* Read VmHWM (peak resident set, kB) from /proc/self/status.            */
/* Returns rax = kB, or -1 if the file/label/field cannot be read.       */
.Lread_vmhwm:
    push rbx
    push r12
    mov eax, NR_open
    lea rdi, [rip + .Lproc_status]
    xor esi, esi
    xor edx, edx
    syscall
    test rax, rax
    js .Lvm_fail
    mov r12d, eax
    xor ebx, ebx
.Lvm_read:
    mov eax, NR_read
    mov edi, r12d
    lea rsi, [rip + main_status_buf]
    add rsi, rbx
    mov edx, 4096
    sub edx, ebx
    jle .Lvm_close
    syscall
    test rax, rax
    jle .Lvm_close
    add ebx, eax
    cmp ebx, 4096
    jb .Lvm_read
.Lvm_close:
    mov eax, NR_close
    mov edi, r12d
    syscall
    lea r8, [rip + main_status_buf]
    mov ecx, ebx
    lea r9, [r8 + rcx]
    xor edx, edx
.Lvm_scan:
    lea eax, [edx + 6]
    cmp eax, ecx
    ja .Lvm_fail2
    cmp BYTE PTR [r8 + rdx], 'V'
    jne .Lvm_next
    cmp BYTE PTR [r8 + rdx + 1], 'm'
    jne .Lvm_next
    cmp BYTE PTR [r8 + rdx + 2], 'H'
    jne .Lvm_next
    cmp BYTE PTR [r8 + rdx + 3], 'W'
    jne .Lvm_next
    cmp BYTE PTR [r8 + rdx + 4], 'M'
    jne .Lvm_next
    cmp BYTE PTR [r8 + rdx + 5], ':'
    jne .Lvm_next
    lea rsi, [r8 + rdx + 6]
.Lvm_ws:
    cmp rsi, r9
    jae .Lvm_fail2
    movzx eax, BYTE PTR [rsi]
    cmp al, ' '
    je .Lvm_ws_inc
    cmp al, 9
    jne .Lvm_digits
.Lvm_ws_inc:
    inc rsi
    jmp .Lvm_ws
.Lvm_digits:
    xor eax, eax
    xor r10d, r10d
.Lvm_dloop:
    cmp rsi, r9
    jae .Lvm_dend
    movzx edi, BYTE PTR [rsi]
    sub edi, '0'
    cmp edi, 9
    ja .Lvm_dend
    imul rax, rax, 10
    add rax, rdi
    inc r10d
    inc rsi
    jmp .Lvm_dloop
.Lvm_dend:
    test r10d, r10d
    jz .Lvm_fail2
    pop r12
    pop rbx
    ret
.Lvm_next:
    inc edx
    jmp .Lvm_scan
.Lvm_fail2:
    mov rax, -1
    pop r12
    pop rbx
    ret
.Lvm_fail:
    mov rax, -1
    pop r12
    pop rbx
    ret

/* ---------------- shared errors / exit ---------------- */
.Lrange_error:
    lea rdi, [rip + .Lerr_range]
    call io_print_err
.Lcli_exit_2:
    mov eax, 2
    jmp .Lcli_ret
.Lwrite_error:
    lea rdi, [rip + .Lerr_write]
    call io_print_err
    mov eax, 2
.Lcli_ret:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.size main_cli, .-main_cli

/* ================================================================== */
/* dsp_voicing_notes(edi=root, esi=voicing 0..3, edx=cat 0..15,       */
/*                   rcx=out_u8[8]) -> eax=note_count                  */
/* Dark feels (1,2,7,9,10,11) pick minor 3rds; others major / add9.   */
/* ================================================================== */
.globl dsp_voicing_notes
dsp_voicing_notes:
    /* clamp root into 12..108 */
    cmp edi, 12
    jge .Lvn_r1
    mov edi, 12
.Lvn_r1:
    cmp edi, 108
    jle .Lvn_r2
    mov edi, 108
.Lvn_r2:
    /* minor mask for cats {1,2,7,9,10,11} = (1<<1)|(1<<2)|(1<<7)|(1<<9)|(1<<10)|(1<<11) = 0x0E86 */
    and edx, 15
    mov r8d, 0x0E86
    bt r8d, edx
    mov r9d, 4                      /* major 3rd */
    mov r10d, 14                    /* add9 for open voicing */
    jnc .Lvn_maj
    mov r9d, 3                      /* minor 3rd */
    mov r10d, 15                    /* minor 3rd + oct */
.Lvn_maj:
    and esi, 3
    test esi, esi
    jnz .Lvn_v1
    mov BYTE PTR [rcx + 0], dil
    mov eax, 1
    ret
.Lvn_v1:
    cmp esi, 1
    jne .Lvn_v2
    mov BYTE PTR [rcx + 0], dil
    lea eax, [edi + 7]
    cmp eax, 120
    jle .Lvn_v1o
    mov eax, 120
.Lvn_v1o:
    mov BYTE PTR [rcx + 1], al
    mov eax, 2
    ret
.Lvn_v2:
    cmp esi, 2
    jne .Lvn_v3
    mov BYTE PTR [rcx + 0], dil
    lea eax, [edi + r9d]
    cmp eax, 120
    jle .Lvn_v2a
    mov eax, 120
.Lvn_v2a:
    mov BYTE PTR [rcx + 1], al
    lea eax, [edi + 7]
    cmp eax, 120
    jle .Lvn_v2b
    mov eax, 120
.Lvn_v2b:
    mov BYTE PTR [rcx + 2], al
    mov eax, 3
    ret
.Lvn_v3:
    /* Cinematic Open: [root-12, root, root+7, root+12, root+14/15] */
    lea eax, [edi - 12]
    cmp eax, 12
    jge .Lvn_v3a
    mov eax, edi
.Lvn_v3a:
    mov BYTE PTR [rcx + 0], al
    mov BYTE PTR [rcx + 1], dil
    lea eax, [edi + 7]
    cmp eax, 120
    jle .Lvn_v3b
    mov eax, 120
.Lvn_v3b:
    mov BYTE PTR [rcx + 2], al
    lea eax, [edi + r10d]
    cmp eax, 120
    jle .Lvn_v3c
    mov eax, 120
.Lvn_v3c:
    mov BYTE PTR [rcx + 3], al
    mov eax, 4
    ret

/* ================================================================== */
/* main_export_cue_wav(edi=preset, esi=note, edx=voicing, rcx=s8[8])  */
/* Writes ./celluloid86-XXXX.wav (6 s, 48 kHz stereo S16).            */
/* Returns eax=1 ok, 0 error.                                         */
/* ================================================================== */
.globl main_export_cue_wav
main_export_cue_wav:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov r12d, edi                   /* preset */
    mov r13d, esi                   /* note */
    mov DWORD PTR [rsp + 0], edx    /* voicing */
    mov QWORD PTR [rsp + 8], rcx    /* macros ptr */

    /* Build filename: celluloid86-XXXX.wav */
    lea rdi, [rip + main_exp_path]
    lea rsi, [rip + .Lexp_prefix]
    mov ecx, 12
    rep movsb
    mov eax, r12d
    mov r8d, 1000
    xor edx, edx
    div r8d
    add al, '0'
    mov BYTE PTR [rdi], al
    mov eax, edx
    mov r8d, 100
    xor edx, edx
    div r8d
    add al, '0'
    mov BYTE PTR [rdi + 1], al
    mov eax, edx
    mov r8d, 10
    xor edx, edx
    div r8d
    add al, '0'
    mov BYTE PTR [rdi + 2], al
    add dl, '0'
    mov BYTE PTR [rdi + 3], dl
    add rdi, 4
    lea rsi, [rip + .Lexp_suffix]
    mov ecx, 5
    rep movsb

    /* Open file */
    lea rdi, [rip + main_exp_path]
    call io_open_write
    test rax, rax
    js .Lmx_fail
    mov r14d, eax                   /* fd */

    /* Write 6 s WAV header (288,000 frames = 1,152,000 bytes) */
    lea rsi, [rip + .Lwav_template]
    lea rdi, [rip + main_file_hdr]
    mov ecx, 44
    cld
    rep movsb
    mov DWORD PTR [rip + main_file_hdr + 4], 1152036
    mov DWORD PTR [rip + main_file_hdr + 40], 1152000
    mov edi, r14d
    lea rsi, [rip + main_file_hdr]
    mov edx, 44
    call io_write_all
    test rax, rax
    js .Lmx_close_fail

    /* Init DSP with live macros & voicing notes */
    mov edi, r12d
    call preset_get
    mov rdi, rax
    call dsp_init
    mov rdi, QWORD PTR [rsp + 8]
    call dsp_set_macros
    mov edi, r13d
    mov esi, DWORD PTR [rsp + 0]
    mov edx, r12d
    shr edx, 8
    lea rcx, [rip + main_exp_notes]
    call dsp_voicing_notes
    mov r15d, eax
    xor ebx, ebx
.Lmx_on:
    cmp ebx, r15d
    jge .Lmx_render
    lea rcx, [rip + main_exp_notes]
    movzx esi, BYTE PTR [rcx + rbx]
    mov edx, 108
    call dsp_note_on
    inc ebx
    jmp .Lmx_on

.Lmx_render:
    xor ebx, ebx                    /* frames done */
    mov DWORD PTR [rsp + 16], 0     /* gate_off_sent */
.Lmx_loop:
    cmp ebx, 288000
    jae .Lmx_ok
    cmp DWORD PTR [rsp + 16], 0
    jne .Lmx_blk
    cmp ebx, 201600                 /* 4.2 s gate off -> 1.8 s natural tail */
    jb .Lmx_blk
    xor edi, edi
    call dsp_note_off
    mov DWORD PTR [rsp + 16], 1
.Lmx_blk:
    mov eax, 288000
    sub eax, ebx
    cmp eax, 2048
    jbe .Lmx_go
    mov eax, 2048
.Lmx_go:
    mov r13d, eax
    lea rdi, [rip + main_block_buf]
    mov esi, r13d
    call dsp_render_block
    mov edi, r14d
    lea rsi, [rip + main_block_buf]
    mov edx, r13d
    shl edx, 2
    call io_write_all
    test rax, rax
    js .Lmx_close_fail
    add ebx, r13d
    jmp .Lmx_loop

.Lmx_ok:
    mov edi, r14d
    call io_close
    mov eax, 1
    jmp .Lmx_ret
.Lmx_close_fail:
    mov edi, r14d
    call io_close
.Lmx_fail:
    xor eax, eax
.Lmx_ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .note.GNU-stack,"",@progbits
