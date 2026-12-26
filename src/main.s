/*
 * CELLULOID 86 v3 — Ultra-Compact CLI, WAV/BMP Writers & Benchmark (Chunk 0).
 * Pure x86-64 assembly, raw Linux syscalls, zero libc.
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
.equ MAIN_BLK_FR,   384

/* Slots in main_opts (u32[18], addressed via rbp; 4..8 mirror UI_PLAYING..UI_AUDIO_LIVE!) */
.equ O_PRESET,   0
.equ O_CAT,      1
.equ O_TRACK,    2
.equ O_SHOW,     3
.equ O_PLAY,     4
.equ O_NOTE,     5
.equ O_OCTAVE,   6
.equ O_TICK,     7
.equ O_LIVE,     8
.equ O_VEL,      9
.equ O_DUR,      10
.equ O_GATE,     11
.equ O_SEC,      12
.equ O_LIMIT,    13
.equ O_STRUM,    14
.equ O_VOICE,    15
.equ O_NCNT,     16
.equ O_MODE,     17
.equ O_PARTS,    30      /* not slots: these two keep their strings in main_midi / main_parts */
.equ O_MIDI,     31

.section .rodata.str,"a",@progbits
.Lopt_strs:
    .asciz "ui","shot","list","show","render","bench","version","help"
    .asciz "preset","category","track","note","octave","tick"
    .asciz "playing","audio-live","velocity","duration","gate-ms"
    .asciz "seconds","limit","notes","strum-ms","voicing","macros","midi","parts"
    .byte 0
.Lerr_msg:  .asciz "err\n"
.Lstr_ver:  .asciz "CELLULOID 86 v3\n"
.Lhelp_txt: .asciz "CELLULOID 86 --ui --shot --list --show --render --notes --strum-ms --midi --parts --bench --version\n"
.Lfmt_lhdr: .asciz "ID | FEEL | NAME | SCENE\n"
.Lfmt_list: .asciz "%4 | %s | %s | %s\n"
.Lfmt_bmp:  .asciz "BMP %s\n"
.Lfmt_ren:  .asciz "WAV %u %s\n"
.Lfmt_show: .asciz "Cue %4: %s\nFeel: %s - %s\nScene: %s\n"
.Lfmt_ben:  .asciz "preset: %u\nframes: %u\nwall: %u.%3 ms\nspeed: %u.%2x RT\nmaxrss: %u kB\n"
.Lfmt_exp:  .asciz "celluloid86-%4.wav"

.section .rodata
.Lopt_meta:
    .byte 0|0, 32|1, 0|2, 64|3, 32|4, 0|5, 0|6, 0|7
    .byte 128|O_PRESET, 128|O_CAT, 128|O_TRACK, 128|O_NOTE, 128|O_OCTAVE, 128|O_TICK
    .byte 96|O_PLAY, 96|O_LIVE, 128|O_VEL, 160|O_DUR, 128|O_GATE
    .byte 128|O_SEC, 128|O_LIMIT, 192|O_NCNT, 128|O_STRUM, 128|O_VOICE, 224|18, 32|O_MIDI, 32|O_PARTS

.Lopt_defs:
    .word 0, -1, 0, 0, 0, 60, 4, 0, 0, 110, 6000, -1, 5, 4096, 0, 0, 0, 0

.balign 2
.Lmode_jt:
    .word .Lh_ui-.Lh_ui, .Lh_shot-.Lh_ui, .Lh_list-.Lh_ui, .Lh_show-.Lh_ui
    .word .Lh_render-.Lh_ui, .Lh_bench-.Lh_ui, .Lh_ver-.Lh_ui, .Lh_help-.Lh_ui

.balign 4
.Lbmp_hdr:
    .ascii "BM" ; .long 4096054, 0, 54, 40, 1280, -800 ; .word 1, 32
    .long 0, 4096000, 0, 0, 0, 0
.globl main_wav_tpl
main_wav_tpl:
    .ascii "RIFF" ; .long 0 ; .ascii "WAVEfmt " ; .long 16
    .word 1, 2 ; .long 48000, 192000 ; .word 4, 16 ; .ascii "data" ; .long 0
.Lfade_c:
    .float 3.0, 2.0
.Lvc_tbl:
    .byte 1, 0, 0, 0, 0
    .byte 2, 0, 7, 0, 0
    .byte 3, 0, 127, 7, 0
    .byte 4, -12, 0, 7, 126

.section .bss
.balign 8
.globl main_render
main_render: .zero 8                /* 0, or what renders an export instead of dsp_render_block; edx = position */
.balign 16
main_blk:       .space MAIN_BLK_FR * 4
main_name:      .space 64
main_desc:      .space 256
main_notes:     .space 16
main_macros:    .space 8
main_exp_path:  .space 32
.balign 8
main_path:      .quad 0
main_parts:     .quad 0                /* must precede main_midi */
main_midi:      .quad 0
main_opts:      .space 19 * 4

.section .text

.Lpr:
    sub rsp, 520 ; lea rdx, [rsp + 528] ; mov rsi, rdi ; mov rdi, rsp ; call io_fmt
    mov rdx, rax ; mov rsi, rsp ; mov edi, 1 ; call io_write_all ; add rsp, 520 ; ret

.Lfind_opt:
    cmp WORD PTR [rdi], 0x682D ; jne .Lfo_dd ; cmp BYTE PTR [rdi + 2], 0 ; jne .Lfo_no ; mov eax, 7 ; ret
.Lfo_dd:
    cmp WORD PTR [rdi], 0x2D2D ; jne .Lfo_no ; add rdi, 2 ; lea rsi, [rip + .Lopt_strs] ; xor eax, eax
.Lfo_n: cmp BYTE PTR [rsi], 0 ; je .Lfo_no ; xor ecx, ecx
.Lfo_c: mov dl, [rdi + rcx] ; cmp dl, [rsi + rcx] ; jne .Lfo_s ; test dl, dl ; jz .Lfo_r ; inc rcx ; jmp .Lfo_c
.Lfo_s: cmp BYTE PTR [rsi], 0 ; lea rsi, [rsi + 1] ; jne .Lfo_s ; inc eax ; jmp .Lfo_n
.Lfo_no: mov eax, -1
.Lfo_r: ret

.Lresolve_pr:
    mov eax, [rbp + O_CAT*4] ; test eax, eax ; js .Lrp_p
    shl eax, 8 ; add eax, [rbp + O_TRACK*4] ; jmp .Lrp_c
.Lrp_p: mov eax, [rbp + O_PRESET*4]
.Lrp_c: and eax, 4095 ; ret

.Lcsv:
    push rbx ; xor ecx, ecx
.Lcs_n:
    mov ebx, 1 ; movzx eax, BYTE PTR [rsi] ; test al, al ; jz .Lcs_ok
    cmp ecx, r8d ; jae .Lcs_er
    cmp al, '-' ; jne .Lcs_d0 ; mov ebx, -1 ; inc rsi
.Lcs_d0: xor edx, edx
.Lcs_dl:
    movzx eax, BYTE PTR [rsi] ; sub eax, '0' ; cmp eax, 9 ; ja .Lcs_de
    imul edx, edx, 10 ; add edx, eax ; inc rsi ; jmp .Lcs_dl
.Lcs_de:
    imul edx, ebx ; mov [rdi + rcx], dl ; inc ecx
    mov al, [rsi] ; test al, al ; jz .Lcs_ok ; cmp al, ',' ; jne .Lcs_er ; inc rsi ; jmp .Lcs_n
.Lcs_er: mov ecx, -1
.Lcs_ok: mov eax, ecx ; pop rbx ; ret

/* .Lrender_wav(rdi=path, esi=preset, edx=total, ecx=gate, r8d=strum, r9d=vel, [rsp+8]=ncnt) */
.Lrender_wav:
    push rbp ; push rbx ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 72
    mov [rsp], edx ; mov [rsp + 4], ecx ; mov [rsp + 8], r8d ; mov [rsp + 12], r9d
    mov DWORD PTR [rsp + 16], 0 ; mov eax, [rsp + 128] ; mov [rsp + 20], eax ; mov ebp, esi
    call io_open_write ; test rax, rax ; js .Lrw_fail ; mov r14d, eax
    lea rsi, [rip + main_wav_tpl] ; lea rdi, [rsp + 24] ; mov ecx, 44 ; rep movsb
    mov eax, [rsp] ; shl eax, 2 ; mov [rsp + 64], eax ; add eax, 36 ; mov [rsp + 28], eax
    mov edi, r14d ; lea rsi, [rsp + 24] ; mov edx, 44 ; call io_write_all ; test rax, rax ; js .Lrw_cf
    /* Reuse header scratch [rsp+24..31] for C1 smoothstep EOF fade-out: min(2880=60ms, total>>3) */
    mov eax, [rsp] ; mov ecx, eax ; shr ecx, 3 ; cmp ecx, 2880 ; jbe .Lrw_fl ; mov ecx, 2880
.Lrw_fl:
    sub eax, ecx ; mov [rsp + 24], eax ; mov [rsp + 28], ecx
    mov edi, ebp ; call preset_get ; mov rdi, rax ; call dsp_init
    lea rdi, [rip + main_macros] ; call dsp_set_macros
    lea rbp, [rip + main_blk] ; xor r12d, r12d ; xor r13d, r13d ; xor r15d, r15d
.Lrw_lp:
    cmp r12d, [rsp] ; jae .Lrw_ok
.Lrw_on:
    cmp r13d, [rsp + 20] ; jae .Lrw_rl ; cmp [rsp + 16], r12d ; ja .Lrw_rl
    lea rdx, [rip + main_notes] ; movzx esi, BYTE PTR [rdx + r13] ; mov edx, [rsp + 12] ; call dsp_note_on
    mov eax, [rsp + 8] ; add [rsp + 16], eax ; inc r13d ; jmp .Lrw_on
.Lrw_rl:
    cmp r15d, [rsp + 20] ; jae .Lrw_st ; cmp r15d, r13d ; jae .Lrw_st ; cmp [rsp + 4], r12d ; ja .Lrw_st
    lea rdx, [rip + main_notes] ; movzx edi, BYTE PTR [rdx + r15] ; call dsp_note_off
    mov eax, [rsp + 8] ; add [rsp + 4], eax ; inc r15d ; jmp .Lrw_rl
.Lrw_st:
    mov ebx, [rsp] ; sub ebx, r12d ; cmp ebx, MAIN_BLK_FR ; jbe .Lrw_c1 ; mov ebx, MAIN_BLK_FR
.Lrw_c1:
    cmp r13d, [rsp + 20] ; jae .Lrw_c2 ; mov edx, [rsp + 16] ; sub edx, r12d ; cmp edx, ebx ; cmovb ebx, edx
.Lrw_c2:
    cmp r15d, [rsp + 20] ; jae .Lrw_go ; cmp r15d, r13d ; jae .Lrw_go ; mov edx, [rsp + 4] ; sub edx, r12d ; cmp edx, ebx ; cmovb ebx, edx
.Lrw_go:
    lea rax, [rip + dsp_render_block] ; mov rcx, [rip + main_render] ; test rcx, rcx ; cmovnz rax, rcx
    mov rdi, rbp ; mov esi, ebx ; mov edx, r12d ; call rax
    mov edx, [rsp + 28] ; test edx, edx ; jz .Lrw_wr
    lea eax, [r12 + rbx] ; cmp eax, [rsp + 24] ; jbe .Lrw_wr
    cvtsi2ss xmm3, edx ; movss xmm4, [rip + .Lfade_c] ; movss xmm5, [rip + .Lfade_c + 4]
    mov r8d, [rsp] ; dec r8d ; mov r9d, [rsp + 24] ; xor ecx, ecx
.Lrw_fd:
    lea eax, [r12 + rcx] ; cmp eax, r9d ; jb .Lrw_fn
    mov edx, r8d ; sub edx, eax ; cvtsi2ss xmm0, edx ; divss xmm0, xmm3
    movaps xmm1, xmm4 ; movaps xmm2, xmm0 ; mulss xmm2, xmm5 ; subss xmm1, xmm2
    mulss xmm0, xmm0 ; mulss xmm0, xmm1
    movsx eax, WORD PTR [rbp + rcx*4] ; cvtsi2ss xmm1, eax ; mulss xmm1, xmm0 ; cvtss2si eax, xmm1 ; mov [rbp + rcx*4], ax
    movsx eax, WORD PTR [rbp + rcx*4 + 2] ; cvtsi2ss xmm1, eax ; mulss xmm1, xmm0 ; cvtss2si eax, xmm1 ; mov [rbp + rcx*4 + 2], ax
.Lrw_fn:
    inc ecx ; cmp ecx, ebx ; jb .Lrw_fd
.Lrw_wr:
    mov edi, r14d ; mov rsi, rbp ; lea edx, [rbx*4] ; call io_write_all ; test rax, rax ; js .Lrw_cf
    add r12d, ebx ; jmp .Lrw_lp
.Lrw_ok: mov ebx, 1 ; jmp .Lrw_cl
.Lrw_cf: xor ebx, ebx
.Lrw_cl: mov edi, r14d ; call io_close ; mov eax, ebx ; jmp .Lrw_r
.Lrw_fail: xor eax, eax
.Lrw_r: add rsp, 72 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; pop rbp ; ret

/* ================================================================== */
/* _start + CLI                                                        */
/* ================================================================== */
.section .text.start,"ax",@progbits
.globl _start
_start:
    mov r12d, DWORD PTR [rsp] ; lea r13, [rsp + 8]
    lea rdi, [r13 + r12*8 + 8] ; call io_init_environ
    sub rsp, 160 ; xor eax, eax ; mov [rsp + 8], rax ; mov [rsp + 16], rax ; mov [rsp + 24], rax ; inc eax ; mov [rsp], rax
    mov eax, NR_rt_sigaction ; mov edi, 13 ; mov rsi, rsp ; xor edx, edx ; mov r10d, 8 ; syscall

    lea rbp, [rip + main_opts] ; lea rsi, [rip + .Lopt_defs] ; xor ecx, ecx
.Linit_o: movsx eax, WORD PTR [rsi + rcx*2] ; mov [rbp + rcx*4], eax ; inc ecx ; cmp ecx, 18 ; jb .Linit_o
    mov r14d, 1

.Larg_l:
    cmp r14d, r12d ; jge .Lparse_ok
    mov rdi, [r13 + r14*8] ; inc r14d ; call .Lfind_opt ; test eax, eax ; js .Lerr
    lea rcx, [rip + .Lopt_meta] ; movzx ebx, BYTE PTR [rcx + rax]
    mov edx, ebx ; shr edx, 5 ; and ebx, 31
    test edx, edx ; jnz .Lo_f3 ; mov [rbp + O_MODE*4], ebx ; jmp .Larg_l
.Lo_f3:
    cmp edx, 3 ; jne .Lo_arg ; mov DWORD PTR [rbp + rbx*4], 1 ; jmp .Larg_l
.Lo_arg:
    cmp r14d, r12d ; jge .Lerr ; mov rdi, [r13 + r14*8] ; inc r14d
    cmp edx, 3 ; ja .Lo_val
    cmp ebx, O_PARTS ; jb .Lo_md ; lea rcx, [rip + main_parts - O_PARTS*8] ; mov [rcx + rbx*8], rdi ; jmp .Larg_l
.Lo_md:
    mov [rbp + O_MODE*4], ebx
    cmp edx, 1 ; jne .Lo_shw ; mov [rip + main_path], rdi ; jmp .Larg_l
.Lo_shw: mov ebx, O_SHOW ; jmp .Lo_int
.Lo_val:
    cmp edx, 4 ; je .Lo_int ; cmp edx, 5 ; je .Lo_ms
    mov rsi, rdi ; lea rdi, [rip + main_notes] ; mov r8d, 16 ; cmp edx, 6 ; je .Lo_csv
    lea rdi, [rip + main_macros] ; mov r8d, 8
.Lo_csv: call .Lcsv ; jmp .Lo_st
.Lo_int: call io_atoi ; jmp .Lo_st
.Lo_ms:  call io_parse_ms
.Lo_st:  test eax, eax ; js .Lerr ; mov [rbp + rbx*4], eax ; jmp .Larg_l

.Lparse_ok:
    mov eax, [rbp + O_MODE*4] ; mov rcx, [rip + main_midi] ; test rcx, rcx ; jnz .Lpo_md
    cmp [rip + main_parts], rcx ; je .Lpo_go ; jmp .Lerr               /* --parts needs --midi, --midi needs --render */
.Lpo_md: cmp eax, MODE_RENDER ; jne .Lerr
.Lpo_go: lea rdx, [rip + .Lmode_jt] ; movzx eax, WORD PTR [rdx + rax*2]
    lea rdx, [rip + .Lh_ui] ; add rdx, rax ; jmp rdx

.Lh_ui:
    mov edi, 1 ; call loader_load_chunk ; call x11_run ; jmp .Lexit
.Lh_ver:  lea rdi, [rip + .Lstr_ver] ; call io_print ; jmp .Lexit0
.Lh_help: lea rdi, [rip + .Lhelp_txt] ; call io_print ; jmp .Lexit0

.Lh_shot:
    call .Lresolve_pr ; mov ebx, eax
    mov edi, 1 ; call loader_load_chunk
    sub rsp, UI_SIZE ; mov r12, rsp ; mov rdi, r12 ; call ui_init
    mov [r12 + UI_CUR_PRESET], ebx ; mov ecx, ebx ; shr ecx, 8 ; mov [r12 + UI_CATEGORY], ecx
    mov eax, ebx ; and eax, 255 ; sub eax, 2 ; xor ecx, ecx ; mov edx, 248 ; call io_clamp ; mov [r12 + UI_LIST_SCROLL], eax
    lea rsi, [rbp + O_PLAY*4] ; lea rdi, [r12 + UI_PLAYING] ; mov ecx, 5 ; rep movsd
    mov eax, [rbp + O_VOICE*4] ; mov [r12 + UI_VOICING], eax
    mov rax, [rip + main_macros] ; mov [r12 + UI_MACROS], rax
    cmp DWORD PTR [r12 + UI_PLAYING], 0 ; je .Ls_op
    mov edi, ebx ; mov esi, [r12 + UI_NOTE] ; mov edx, [r12 + UI_VOICING] ; lea rcx, [r12 + UI_MACROS]
    call dsp_trigger_voicing ; mov r13d, 48
.Ls_pb: lea rdi, [rip + main_blk] ; mov esi, MAIN_BLK_FR ; call dsp_render_block
    lea rdi, [rip + main_blk] ; mov esi, MAIN_BLK_FR ; call ui_meter ; dec r13d ; jnz .Ls_pb
.Ls_op:
    mov r15, [rip + main_path] ; mov rdi, r15 ; call io_open_write ; test rax, rax ; js .Lerr ; mov r14d, eax
    mov edi, r14d ; lea rsi, [rip + .Lbmp_hdr] ; mov edx, 54 ; call io_write_all ; test rax, rax ; js .Ls_wf
    sub rsp, UI_BAND_BYTES ; xor ebx, ebx
.Ls_lp:
    mov rdi, r12 ; mov esi, ebx ; mov rdx, rsp ; call ui_render_band
    mov edi, r14d ; mov rsi, rsp ; mov edx, UI_BAND_BYTES ; call io_write_all ; test rax, rax ; js .Ls_wf
    inc ebx ; cmp ebx, UI_BANDS ; jb .Ls_lp
    mov edi, r14d ; call io_close
    mov [rsp], r15 ; lea rdi, [rip + .Lfmt_bmp] ; jmp .Lpr_e
.Ls_wf: mov edi, r14d ; call io_close ; jmp .Lerr

.Lh_list:
    xor r12d, r12d ; mov r13d, 4096 ; mov eax, [rbp + O_CAT*4] ; test eax, eax ; js .Lli_lm
    and eax, 15 ; mov r12d, eax ; shl r12d, 8 ; mov r13d, 256
.Lli_lm:
    mov eax, [rbp + O_LIMIT*4] ; cmp eax, r13d ; cmovb r13d, eax
    lea rdi, [rip + .Lfmt_lhdr] ; call io_print
.Lli_l:
    test r13d, r13d ; jz .Lexit0
    mov edi, r12d ; call preset_get ; mov rbx, rax ; mov [rsp], r12
    movzx edi, BYTE PTR [rbx + PR_CAT] ; call preset_category_name ; mov [rsp + 8], rax
    mov rdi, rbx ; lea rsi, [rip + main_name] ; mov [rsp + 16], rsi ; call preset_build_name
    mov rdi, rbx ; lea rsi, [rip + main_desc] ; mov [rsp + 24], rsi ; call preset_build_desc
    lea rdi, [rip + .Lfmt_list] ; call .Lpr ; inc r12d ; dec r13d ; jmp .Lli_l

.Lh_show:
    mov eax, [rbp + O_SHOW*4] ; and eax, 4095 ; mov [rsp], rax
    mov edi, eax ; call preset_get ; mov r12, rax
    mov rdi, r12 ; lea rsi, [rip + main_name] ; mov [rsp + 8], rsi ; call preset_build_name
    movzx ebx, BYTE PTR [r12 + PR_CAT]
    mov edi, ebx ; call preset_category_name ; mov [rsp + 16], rax
    mov edi, ebx ; call preset_category_sub  ; mov [rsp + 24], rax
    mov rdi, r12 ; lea rsi, [rip + main_desc] ; mov [rsp + 32], rsi ; call preset_build_desc
    lea rdi, [rip + .Lfmt_show] ; jmp .Lpr_e

.Lh_render:
    call .Lresolve_pr ; mov ebx, eax ; mov r15, [rip + main_path]
    cmp QWORD PTR [rip + main_midi], 0 ; je .Lrg_n
    mov edi, 1 ; call loader_load_chunk
    mov rdi, [rip + main_midi] ; mov rsi, r15 ; mov edx, ebx ; mov ecx, [rbp + O_VOICE*4] ; lea r8, [rip + main_macros] ; mov r9, [rip + main_parts]
    call perf_render_midi ; test eax, eax ; jz .Lerr ; mov [rsp], rax ; jmp .Lrg_ok
.Lrg_n:
    mov r13d, [rbp + O_DUR*4] ; mov eax, [rbp + O_GATE*4] ; test eax, eax ; jns .Lrg_c
    imul eax, r13d, 7 ; xor edx, edx ; mov ecx, 10 ; div ecx
.Lrg_c: mov r14d, eax ; mov r8d, [rbp + O_STRUM*4]
    cmp DWORD PTR [rbp + O_NCNT*4], 0 ; jnz .Lrg_go
    mov edi, [rbp + O_NOTE*4] ; mov esi, [rbp + O_VOICE*4] ; mov edx, ebx ; shr edx, 8
    lea rcx, [rip + main_notes] ; call dsp_voicing_notes ; mov [rbp + O_NCNT*4], eax
.Lrg_go:
    imul edx, r13d, 48 ; imul ecx, r14d, 48 ; imul r8d, r8d, 48 ; mov r9d, [rbp + O_VEL*4] ; mov [rsp], rdx
    mov eax, [rbp + O_NCNT*4] ; push rax ; push rax
    mov rdi, r15 ; mov esi, ebx ; call .Lrender_wav
    add rsp, 16 ; test eax, eax ; jz .Lerr
.Lrg_ok:
    mov [rsp + 8], r15 ; lea rdi, [rip + .Lfmt_ren] ; jmp .Lpr_e

.Lh_bench:
    mov ebx, [rbp + O_PRESET*4] ; and ebx, 4095 ; mov r14d, [rbp + O_SEC*4]
    mov edi, ebx ; call preset_get ; mov rdi, rax ; call dsp_init
    mov esi, 60 ; mov edx, 110 ; call dsp_note_on
    imul r12d, r14d, 48000 ; mov r13d, r12d ; call io_clock_us ; mov r15, rax
.Lb_l:
    test r13d, r13d ; jz .Lb_d ; mov ebp, r13d ; cmp ebp, MAIN_BLK_FR ; jbe .Lb_f ; mov ebp, MAIN_BLK_FR
.Lb_f: lea rdi, [rip + main_blk] ; mov esi, ebp ; call dsp_render_block ; sub r13d, ebp ; jmp .Lb_l
.Lb_d:
    call io_clock_us ; sub rax, r15 ; mov r13, rax
    xor edi, edi ; mov rsi, rsp ; mov eax, NR_getrusage ; syscall
    mov rax, [rsp + 32] ; mov [rsp + 48], rax
    mov [rsp], rbx ; mov [rsp + 8], r12
    mov rax, r13 ; xor edx, edx ; mov ecx, 1000 ; div rcx ; mov [rsp + 16], rax ; mov [rsp + 24], rdx
    mov rcx, r13 ; test rcx, rcx ; jnz .Lb_ok ; mov ecx, 1
.Lb_ok:
    imul rcx, rcx, 48000 ; mov eax, r12d ; imul rax, rax, 100000000 ; xor edx, edx ; div rcx
    xor edx, edx ; mov ecx, 100 ; div rcx ; mov [rsp + 32], rax ; mov [rsp + 40], rdx
    lea rdi, [rip + .Lfmt_ben]
.Lpr_e:  call .Lpr
.Lexit0: xor eax, eax ; jmp .Lexit
.Lerr:   lea rdi, [rip + .Lerr_msg] ; call io_print_err ; mov eax, 2
.Lexit:  mov edi, eax ; mov eax, NR_exit_group ; syscall

.globl dsp_voicing_notes
dsp_voicing_notes:
    mov eax, 12 ; cmp edi, eax ; cmovl edi, eax ; mov eax, 108 ; cmp edi, eax ; cmovg edi, eax
    and edx, 15 ; mov r8d, 0x0E86 ; bt r8d, edx ; setc r9b ; movzx r9d, r9b
    and esi, 3 ; imul esi, esi, 5 ; lea r10, [rip + .Lvc_tbl] ; add r10, rsi
    movzx eax, BYTE PTR [r10] ; xor r11d, r11d
.Lvn_l:
    movsx edx, BYTE PTR [r10 + r11 + 1]
    cmp edx, 127 ; jne .Lvn_1 ; mov edx, 4 ; sub edx, r9d
.Lvn_1: cmp edx, 126 ; jne .Lvn_2 ; mov edx, 14 ; add edx, r9d
.Lvn_2: add edx, edi
    cmp edx, 12 ; cmovl edx, edi ; mov r8d, 120 ; cmp edx, r8d ; cmovg edx, r8d
    mov [rcx + r11], dl ; inc r11d ; cmp r11d, eax ; jb .Lvn_l ; ret

.equ TV_FADE, MAIN_BLK_FR
.globl dsp_trigger_voicing
dsp_trigger_voicing:
    push rbx ; push r12 ; push r13 ; push r14 ; sub rsp, 24
    mov ebx, edi ; mov r12d, esi ; mov r13d, edx ; mov r14, rcx
    call preset_get ; mov rdi, rax
    /* Same cue still loaded: keep reverb, release tails & RNG, so repeats overlap and never sound identical */
    mov rsi, rax ; lea rdi, [rip + dsp_cur_preset] ; mov ecx, PRESET_SIZE ; repe cmpsb ; jne .Ltv_new
    xor edi, edi ; call dsp_note_off ; jmp .Ltv_set
.Ltv_new:
    /* New cue: fade the old one out over 8 ms (no-op when no live audio) */
    push rax ; push rax
    lea rdi, [rip + main_blk] ; mov esi, TV_FADE ; call dsp_render_block
    lea rdi, [rip + main_blk] ; mov ecx, TV_FADE * 2
.Ltv_fd:
    movsx eax, WORD PTR [rdi] ; imul eax, ecx ; cdq ; mov esi, TV_FADE * 2 ; idiv esi ; stosw ; dec ecx ; jnz .Ltv_fd
    lea rdi, [rip + main_blk] ; mov esi, TV_FADE ; call audio_live_write
    pop rdi ; pop rdi ; call dsp_init
.Ltv_set:
    mov rdi, r14 ; call dsp_set_macros
    mov edi, r12d ; mov esi, r13d ; mov edx, ebx ; shr edx, 8 ; mov rcx, rsp
    call dsp_voicing_notes ; mov ebx, eax ; xor r12d, r12d
.Ltv_l: cmp r12d, ebx ; jge .Ltv_d
    movzx esi, BYTE PTR [rsp + r12] ; mov edx, 108 ; call dsp_note_on ; inc r12d ; jmp .Ltv_l
.Ltv_d: add rsp, 24 ; pop r14 ; pop r13 ; pop r12 ; pop rbx ; ret

.globl main_export_cue_wav
main_export_cue_wav:
    push rbp ; push rbx ; push r12 ; sub rsp, 16 ; mov ebx, edi ; mov rax, [rcx] ; mov [rip + main_macros], rax
    mov edi, esi ; mov esi, edx ; mov edx, ebx ; shr edx, 8 ; lea rcx, [rip + main_notes] ; call dsp_voicing_notes ; mov r12d, eax
    mov [rsp], rbx ; lea rdi, [rip + main_exp_path] ; lea rsi, [rip + .Lfmt_exp] ; mov rdx, rsp ; call io_fmt
    push r12 ; push r12
    lea rdi, [rip + main_exp_path] ; mov esi, ebx ; mov edx, 288000 ; mov ecx, EXPORT_GATE ; xor r8d, r8d ; mov r9d, 108
    mov rbp, [rip + dsp_bend_tgt] ; and QWORD PTR [rip + dsp_bend_tgt], 0   /* pitch wheel, swell and expression (target + current) stay out of exports */
    mov rax, [rip + dsp_expr_tgt] ; mov [rsp + 16], rax ; and QWORD PTR [rip + dsp_expr_tgt], 0
    mov rax, [rip + dsp_swell_tgt] ; mov [rsp + 24], rax ; and QWORD PTR [rip + dsp_swell_tgt], 0
    call .Lrender_wav ; mov rcx, [rsp + 16] ; mov [rip + dsp_expr_tgt], rcx ; mov [rip + dsp_bend_tgt], rbp ; mov rcx, [rsp + 24] ; mov [rip + dsp_swell_tgt], rcx ; mov WORD PTR [rip + dsp_cur_preset], -1 ; add rsp, 32 ; pop r12 ; pop rbx ; pop rbp ; ret

.section .note.GNU-stack,"",@progbits
