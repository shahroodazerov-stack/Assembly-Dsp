/*
 * CELLULOID 86 — CLAP instrument plugin (build/celluloid86.clap, https://cleveraudio.org).
 *
 * The engine keeps its state in fixed variables, reached relative to the code. So every plugin
 * instance runs in its own private copy of this whole library: create_plugin copies the image,
 * and from then on no instance shares a byte with another. Hosts may run them on any threads.
 *
 * The engine runs at 48 kHz. Other host rates pass through a 64-tap windowed-sinc resampler
 * (0.7 ms late). Events land on the engine's 8-frame grid.
 */
.intel_syntax noprefix
.include "celluloid.inc"

.equ CL_PARAMS,  16                /* feel, scene, sound, voicing, 8 faders, drum kit, second sound, split, level */
.equ CL_MACRO0,  4
.equ CL_DRUMS,   12
.equ CL_SECOND,  13
.equ CL_SPLIT,   14
.equ CL_LEVEL,   15
.equ CL_BLOCK,   384               /* the most the engine renders at once */
.equ CL_HIST,    1024              /* resampler input, frames */
.equ CL_TAPS,    64
.equ CL_PHASES,  256
.equ CL_MAGIC,   0x0136384C4C4543  /* "CELL86", version 1 */
.equ MAP_ANON_PRIVATE, 0x22

/* clap_process, clap_event_* */
.equ CP_FRAMES,  8
.equ CP_OUT,     32
.equ CP_NOUT,    44
.equ CP_IN_EV,   48
.equ CP_OUT_EV,  56
.equ CE_TIME,    4
.equ CE_SPACE,   8
.equ CE_TYPE,    10
.equ CE_CHAN,    22                /* notes */
.equ CE_KEY,     24
.equ CE_VEL,     32
.equ CE_PARAM,   16                /* parameters */
.equ CE_VALUE,   48
.equ CE_MIDI,    18

/* ------------------------------------------------------------------ */
.section .rodata
.balign 32
.Lcl_scale:  .float 3.0517578125e-5
.Lcl_127:    .double 127
.Lcl_rate:   .double 48000
.Lcl_rmin:   .double 16000
.Lcl_rmax:   .double 768000
.Lcl_2p32:   .float 4294967296
.Lcl_frac:   .float 5.9604644775390625e-8     /* 2^-24: the frac bits below the table phase */
.Lcl_guard:  .double 0.029                    /* half the filter's transition band, cycles per input frame */
.Lcl_top:    .double 0.46
.Lcl_half:   .double 0.5
.Lcl_i32:    .double 0.03125
.Lcl_i256:   .double 0.00390625
.Lcl_bw0:    .double 0.42
.Lcl_bw2:    .double 0.08
.Lcl_max:    .double 15, 15, 15, 3, 100, 100, 100, 100, 100, 100, 100, 100, 1, 16, 96, 100
.Lcl_min:    .double 0, 0, 0, 0, -100, -100, -100, -100, -100, -100, -100, -100, 0, 0, 0, 0
.Lcl_70:     .double 70
.balign 4
.Lcl_plug:   .long .Lcl_init - .Lcl_plug, 0, .Lcl_activate - .Lcl_plug, .Lcl_nop - .Lcl_plug      /* 0: filled by the caller */
             .long .Lcl_yes - .Lcl_plug, .Lcl_nop - .Lcl_plug, .Lcl_reset - .Lcl_plug, .Lcl_process - .Lcl_plug
             .long .Lcl_get_ext - .Lcl_plug, .Lcl_nop - .Lcl_plug
.Lcl_exts:   .long .Lcl_p_count - .Lcl_exts, .Lcl_p_info - .Lcl_exts, .Lcl_p_get - .Lcl_exts      /* params */
             .long .Lcl_p_text - .Lcl_exts, .Lcl_p_parse - .Lcl_exts, .Lcl_p_flush - .Lcl_exts
             .long .Lcl_save - .Lcl_exts, .Lcl_load - .Lcl_exts                                    /* state */
             .long .Lcl_a_count - .Lcl_exts, .Lcl_a_get - .Lcl_exts                                /* audio ports */
             .long .Lcl_n_count - .Lcl_exts, .Lcl_n_get - .Lcl_exts                                /* note ports */
             .long cg_f_is - .Lcl_exts, cg_f_pref - .Lcl_exts, cg_f_create - .Lcl_exts, cg_f_destroy - .Lcl_exts, cg_f_scale - .Lcl_exts    /* gui: src/clap_ui.s */
             .long cg_f_get - .Lcl_exts, cg_f_can - .Lcl_exts, cg_f_hints - .Lcl_exts, cg_f_adjust - .Lcl_exts, cg_f_set - .Lcl_exts
             .long cg_f_parent - .Lcl_exts, cg_f_trans - .Lcl_exts, cg_f_title - .Lcl_exts, cg_f_show - .Lcl_exts, cg_f_hide - .Lcl_exts
.equ CL_NEXTS, 27
.Lcl_ext_ids: .asciz "clap.params" ; .byte 0
              .asciz "clap.state" ; .byte 6
              .asciz "clap.audio-ports" ; .byte 8
              .asciz "clap.note-ports" ; .byte 10
              .asciz "clap.gui" ; .byte 12
              .byte 0
.Lcl_factory_id: .asciz "clap.plugin-factory"
.Lcl_id:     .asciz "org.celluloid86.celluloid86"
.Lcl_name:   .asciz "Celluloid 86"
.Lcl_vendor: .asciz "Celluloid"
.Lcl_ver:    .asciz "3.0.0"
.Lcl_desc_s: .asciz "Film score synthesizer: 4,096 cues, chords, eight tone faders and a drum kit"
.Lcl_f0:     .asciz "instrument"
.Lcl_f1:     .asciz "synthesizer"
.Lcl_f2:     .asciz "stereo"
.Lcl_empty = . - 1
.Lcl_names:  .asciz "Feel", "Scene", "Sound", "Each key plays", "Warmth", "Air", "Grit", "Width"
             .asciz "Motion", "Tension", "Space", "Bloom", "Drum kit", "Second sound", "Split below", "Second level"
.Lcl_second: .asciz "Off"          /* runs on */
.Lcl_sounds: .asciz "Felt piano", "Strings", "Glass", "FM bell", "Sub", "Brass", "Choir", "Harp"
             .asciz "Flute", "Organ", "Supersaw", "Noise", "Arp", "Bass", "Drone", "Hit"
.Lcl_voices: .asciz "Note", "5th", "Triad", "Open"
.Lcl_offon:  .asciz "Off", "On"
.Lcl_all:    .asciz "All keys"
.Lcl_keys:   .asciz "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"
.Lcl_fmt_k:  .asciz "%s%u"
.Lcl_fmt_p:  .asciz "+%u"
.Lcl_fmt_m:  .asciz "-%u"
.Lcl_fmt_0:  .asciz "%u"
.Lcl_mod0:   .asciz "Sound"
.Lcl_mod1:   .asciz "Shape the sound"
.Lcl_mod2:   .asciz "Second sound"
.Lcl_out:    .asciz "Main"
.Lcl_in:     .asciz "Notes"
.Lcl_stereo: .asciz "stereo"

/* These hold addresses, so only the loaded library itself uses them, never a copy. */
.section .data.rel.ro,"aw"
.balign 8
.globl clap_entry
.type clap_entry, @object
clap_entry:  .long 1, 2, 2, 0
             .quad .Lcl_e_init, .Lcl_nop, .Lcl_e_factory
.size clap_entry, . - clap_entry
.Lcl_factory: .quad .Lcl_f_count, .Lcl_f_desc, .Lcl_f_create
.Lcl_desc:   .long 1, 2, 2, 0
             .quad .Lcl_id, .Lcl_name, .Lcl_vendor, .Lcl_empty, .Lcl_empty, .Lcl_empty, .Lcl_ver, .Lcl_desc_s, .Lcl_feat
.Lcl_feat:   .quad .Lcl_f0, .Lcl_f1, .Lcl_f2, 0

.section .bss
.balign 32
cl_ui:       .zero UI_SIZE
cl_hl:       .zero CL_HIST*4       /* resampler history, left and right */
cl_hr:       .zero CL_HIST*4
cl_kern:     .zero (CL_PHASES + 1)*CL_TAPS*4
cl_blk:      .zero CL_BLOCK*4      /* engine output, s16 stereo */
cl_text:     .zero 128
.globl cl_val
cl_val:      .zero CL_PARAMS*8     /* what the host set, f64 */
cl_plugin:   .zero 12*8            /* clap_plugin */
cl_fn:       .zero CL_NEXTS*8
cl_step:     .zero 8               /* input frames per output frame, 32.32; 0 = host runs at 48 kHz */
cl_pos:      .zero 8               /* read position in the history, 32.32 */
cl_hn:       .zero 4               /* frames in the history */
cl_have:     .zero 4               /* unread frames in cl_blk */
cl_rd:       .zero 4
cl_sync:     .zero 4               /* 1 = a saved state came in: apply it before the next block */
cl_mxcsr:    .zero 4
cl_end:

.section .text
.macro ENTER
    push rbx ; push rbp ; push r12 ; push r13 ; push r14 ; push r15 ; sub rsp, 24 ; lea r12, [rip + cl_ui]
.endm
.macro LEAVE_
    add rsp, 24 ; pop r15 ; pop r14 ; pop r13 ; pop r12 ; pop rbp ; pop rbx ; ret
.endm

/* ------------------------------------------------------------------ */
/* Library entry and factory (run in the loaded library)               */
/* ------------------------------------------------------------------ */
.Lcl_e_init:                       /* the engine needs AVX2, FMA and F16C, enabled by the OS */
    push rbx ; mov eax, 1 ; xor ecx, ecx ; cpuid ; and ecx, 0x38001000 ; cmp ecx, 0x38001000 ; jne 1f
    xor ecx, ecx ; xgetbv ; and eax, 6 ; cmp eax, 6 ; jne 1f
    mov eax, 7 ; xor ecx, ecx ; cpuid ; bt ebx, 5 ; jnc 1f ; mov eax, 1 ; pop rbx ; ret
1:  xor eax, eax ; pop rbx ; ret
.Lcl_yes: mov eax, 1 ; ret
.Lcl_nop: ret
.Lcl_e_factory:
    lea rsi, [rip + .Lcl_factory_id] ; call .Lstreq ; jne .Lcl_null ; lea rax, [rip + .Lcl_factory] ; ret
.Lcl_null: xor eax, eax ; ret
.Lcl_f_count: mov eax, 1 ; ret
.Lcl_f_desc: test esi, esi ; jnz .Lcl_null ; lea rax, [rip + .Lcl_desc] ; ret

/* ZF = strings rdi and rsi are equal */
.Lstreq: mov al, [rdi] ; cmp al, [rsi] ; jne 1f ; inc rdi ; inc rsi ; test al, al ; jnz .Lstreq
1:  ret

/* cl_image(r14 = the loaded library) -> rax = base of a private copy of it, 0 = refused */
.globl cl_image
cl_image:
    push rbx ; push rbp ; push r13 ; push r15 ; lea r13, [rip + _end] ; lea rax, [rip + __ehdr_start] ; sub r13, rax
    xor edi, edi ; mov rsi, r13 ; mov edx, PROT_READ|PROT_WRITE ; mov r10d, MAP_ANON_PRIVATE ; mov r8, -1 ; xor r9d, r9d
    mov eax, NR_mmap ; syscall ; test rax, rax ; js .Lcc_f ; mov rbx, rax
    movzx r15d, WORD PTR [r14 + 56] ; mov rbp, [r14 + 32] ; add rbp, r14                      /* program headers */
.Lcc_s:
    cmp DWORD PTR [rbp], 1 ; jne .Lcc_n
    mov rsi, [rbp + 16] ; lea rdi, [rbx + rsi] ; add rsi, r14 ; mov rcx, [rbp + 32] ; rep movsb /* the rest is zeroed memory */
    mov eax, [rbp + 4] ; test eax, 2 ; jnz .Lcc_n ; mov edx, PROT_READ ; test eax, 1 ; jz 1f ; mov edx, PROT_READ|PROT_EXEC
1:  mov rdi, [rbp + 16] ; mov rsi, rdi ; add rsi, [rbp + 40] ; and rdi, -4096 ; sub rsi, rdi ; add rdi, rbx
    mov eax, NR_mprotect ; syscall ; test eax, eax ; js .Lcc_u
.Lcc_n: add rbp, 56 ; dec r15d ; jnz .Lcc_s ; mov rax, rbx ; jmp .Lcc_r
.Lcc_u: mov rdi, rbx ; mov rsi, r13 ; mov eax, NR_munmap ; syscall
.Lcc_f: xor eax, eax
.Lcc_r: pop r15 ; pop r13 ; pop rbp ; pop rbx ; ret

/* cl_lib() -> rax = the loaded library this copy came from */
.globl cl_lib
cl_lib: lea rcx, [rip + .Lcl_desc] ; lea rdx, [rip + __ehdr_start] ; sub rcx, rdx ; mov rax, [rip + cl_plugin] ; sub rax, rcx ; ret

/* create_plugin(factory, host, id) */
.Lcl_f_create:
    ENTER
    mov rbp, rsi ; mov rdi, rdx ; lea rsi, [rip + .Lcl_id] ; call .Lstreq ; jne .Lcr_f
    lea r14, [rip + __ehdr_start] ; call cl_image ; test rax, rax ; jz .Lcr_f
    lea rdi, [rip + .Lcl_desc] ; lea rsi, [rip + .Lcl_destroy] ; mov rdx, rax ; mov rcx, rbp
    lea rax, [rip + .Lcl_wire] ; sub rax, r14 ; add rax, rdx ; call rax ; LEAVE_
.Lcr_f: xor eax, eax ; LEAVE_

.Lcl_destroy:                      /* stays in the library: the copy cannot unmap itself */
    push rbx ; mov rbx, [rdi + 8] ; lea rdx, [rip + __ehdr_start] ; lea rax, [rip + cg_f_destroy] ; sub rax, rdx ; add rax, rbx ; call rax    /* a window left open */
    lea rdx, [rip + __ehdr_start] ; lea rax, [rip + lay_d] ; sub rax, rdx ; mov rdi, [rax + rbx] ; test rdi, rdi ; jz 1f                          /* the second sound's copy */
    add rdi, rbx ; lea rsi, [rip + _end] ; sub rsi, rdx ; mov eax, NR_munmap ; syscall
1:  mov rdi, rbx ; pop rbx ; lea rsi, [rip + _end] ; lea rax, [rip + __ehdr_start] ; sub rsi, rax ; mov eax, NR_munmap ; syscall ; ret

/* ------------------------------------------------------------------ */
/* Everything below runs in an instance's own copy                     */
/* ------------------------------------------------------------------ */

/* .Lcl_wire(rdi = descriptor, rsi = destroy, rdx = image base, rcx = host) -> rax = clap_plugin */
.Lcl_wire:
    mov [rip + cg_host], rcx
    lea r8, [rip + cl_plugin] ; mov [r8], rdi ; mov [r8 + 8], rdx
    lea r9, [rip + .Lcl_plug] ; xor ecx, ecx
1:  movsxd rax, DWORD PTR [r9 + rcx*4] ; add rax, r9 ; mov [r8 + rcx*8 + 16], rax ; inc ecx ; cmp ecx, 10 ; jb 1b
    mov [r8 + 24], rsi
    lea r9, [rip + .Lcl_exts] ; lea rdx, [rip + cl_fn] ; xor ecx, ecx
1:  movsxd rax, DWORD PTR [r9 + rcx*4] ; add rax, r9 ; mov [rdx + rcx*8], rax ; inc ecx ; cmp ecx, CL_NEXTS ; jb 1b
    mov rax, r8 ; ret

.Lcl_init:
    ENTER
    mov edi, -1 ; call perf_reset ; mov DWORD PTR [r12 + UI_NOTE], 60 ; mov rax, [rip + .Lcl_70] ; mov [rip + cl_val + CL_LEVEL*8], rax ; call .Lapply_all ; mov eax, 1 ; LEAVE_

.Lcl_get_ext:                      /* (plugin, id) */
    lea rdx, [rip + .Lcl_ext_ids]
.Lgx_l: cmp BYTE PTR [rdx], 0 ; je .Lcl_null ; mov rdi, rsi ; xor ecx, ecx ; mov r8d, 1
.Lgx_c: mov al, [rdx] ; test ecx, ecx ; jnz 1f ; cmp al, [rdi] ; je 1f ; mov ecx, 1
1:  inc rdx ; test ecx, ecx ; jnz 2f ; inc rdi
2:  test al, al ; jnz .Lgx_c ; movzx eax, BYTE PTR [rdx] ; inc rdx ; test ecx, ecx ; jnz .Lgx_l
    lea rcx, [rip + cl_fn] ; lea rax, [rcx + rax*8] ; ret

/* Engine float mode on, host's own back afterwards */
.Lfp_on: stmxcsr [rip + cl_mxcsr] ; push 0x9FC0 ; ldmxcsr [rsp] ; pop rax ; ret
.Lfp_off: vzeroupper ; ldmxcsr [rip + cl_mxcsr] ; ret

/* activate(plugin, xmm0 = sample rate, ...) */
.Lcl_activate:
    comisd xmm0, [rip + .Lcl_rmin] ; jb .Lcl_null ; comisd xmm0, [rip + .Lcl_rmax] ; ja .Lcl_null
    ENTER
    xor eax, eax ; comisd xmm0, [rip + .Lcl_rate] ; je .Lac_s
    movsd [rsp], xmm0 ; call .Lkernel                                       /* rate is at rsp + 8 in there */
    fld QWORD PTR [rip + .Lcl_rate] ; fdiv QWORD PTR [rsp] ; fmul DWORD PTR [rip + .Lcl_2p32] ; fistp QWORD PTR [rsp + 8] ; mov rax, [rsp + 8]
.Lac_s: mov [rip + cl_step], rax ; call .Lcl_fresh ; mov eax, 1 ; LEAVE_

.Lcl_reset: ENTER ; call .Lcl_fresh ; LEAVE_

/* Silence, no held notes, current cue loaded */
.Lcl_fresh:
    push rbx ; call .Lfp_on ; call perf_quiet
    mov ebx, [r12 + UI_CUR_PRESET] ; mov edi, ebx ; call preset_get ; mov rdi, rax ; call dsp_init
    lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; mov edi, ebx ; call perf_reset
    lea rdi, [rip + cl_hl] ; xor eax, eax ; mov ecx, CL_HIST*2 ; rep stosd
    mov [rip + cl_pos], rax ; mov [rip + cl_have], eax ; mov DWORD PTR [rip + cl_hn], CL_TAPS/2 ; pop rbx ; jmp .Lfp_off

/* .Lkernel([rsp + 8] = host rate, f64): (CL_PHASES + 1) x CL_TAPS low-pass filters, one per fractional position.
 * Blackman window. The cutoff keeps the transition band below the lower Nyquist frequency. */
.Lkernel:
    fld QWORD PTR [rsp + 8] ; fdiv QWORD PTR [rip + .Lcl_rate] ; fmul QWORD PTR [rip + .Lcl_half] ; fsub QWORD PTR [rip + .Lcl_guard]
    fld QWORD PTR [rip + .Lcl_top] ; fcomi st, st(1) ; fcmovnb st, st(1) ; fstp st(1) ; fadd st, st(0)   /* st0 = cutoff, 1 = Nyquist */
    lea rdi, [rip + cl_kern] ; xor ecx, ecx ; sub rsp, 8
.Lkn_p: xor edx, edx
.Lkn_t:
    mov [rsp], ecx ; fild DWORD PTR [rsp] ; fmul QWORD PTR [rip + .Lcl_i256] ; lea eax, [rdx - (CL_TAPS/2 - 1)] ; mov [rsp], eax ; fild DWORD PTR [rsp] ; fsubrp
    fldpi ; fmulp                                                             /* pi x, cutoff */
    fld st(0) ; fmul QWORD PTR [rip + .Lcl_i32] ; fcos ; fld st(0) ; fmul st, st(0) ; fadd st, st(0) ; fld1 ; fsubp      /* cos 2a, cos a */
    fmul QWORD PTR [rip + .Lcl_bw2] ; fxch ; fmul QWORD PTR [rip + .Lcl_half] ; faddp ; fadd QWORD PTR [rip + .Lcl_bw0]  /* window, pi x, cutoff */
    fxch ; ftst ; fnstsw ax ; test ah, 0x40 ; jnz .Lkn_0
    fld st(0) ; fmul st, st(3) ; fsin ; fdivrp ; jmp .Lkn_s                                                              /* sin(pi x fc) / (pi x) */
.Lkn_0: fstp st(0) ; fld st(1)
.Lkn_s: fmulp ; fstp DWORD PTR [rdi] ; add rdi, 4
    inc edx ; cmp edx, CL_TAPS ; jb .Lkn_t ; inc ecx ; cmp ecx, CL_PHASES ; jbe .Lkn_p
    fstp st(0) ; add rsp, 8 ; ret

/* ------------------------------------------------------------------ */
/* Audio                                                               */
/* ------------------------------------------------------------------ */
/* .Lfill(ecx = frames wanted): render them into cl_blk, rounded up to the engine's grid */
.Lfill:
    add ecx, 7 ; and ecx, -8 ; mov eax, CL_BLOCK ; cmp ecx, eax ; cmova ecx, eax
    mov [rip + cl_have], ecx ; mov DWORD PTR [rip + cl_rd], 0 ; push rbx ; mov ebx, ecx
    cmp DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; je 1f
    mov DWORD PTR [r12 + UI_MACROS_DIRTY], 0 ; lea rdi, [r12 + UI_MACROS] ; call dsp_set_macros
1:  call dsp_is_active ; test eax, eax ; jnz 2f ; call lay_busy ; test eax, eax ; jnz 2f
    lea rdi, [rip + cl_blk] ; mov ecx, ebx ; rep stosd ; pop rbx ; ret
2:  lea rdi, [rip + cl_blk] ; mov esi, ebx ; call lay_live ; lea rsi, [rip + cl_blk] ; mov ecx, ebx ; pop rbx ; jmp cg_meter

/* .Lrender(ebp = up to frame, r13d = from frame; r14, r15 = left, right): moves r13d */
.Lrender:
    cmp QWORD PTR [rip + cl_step], 0 ; jne .Lrs
.Lrd_l:
    mov ecx, ebp ; sub ecx, r13d ; jbe .Lrd_r
    cmp DWORD PTR [rip + cl_have], 0 ; jne 1f ; call .Lfill ; jmp .Lrd_l
1:  cmp ecx, [rip + cl_have] ; cmova ecx, [rip + cl_have] ; sub [rip + cl_have], ecx
    mov eax, [rip + cl_rd] ; add [rip + cl_rd], ecx ; lea rsi, [rip + cl_blk] ; lea rsi, [rsi + rax*4] ; movss xmm2, [rip + .Lcl_scale]
2:  movsx eax, WORD PTR [rsi] ; cvtsi2ss xmm0, eax ; mulss xmm0, xmm2 ; movss [r14 + r13*4], xmm0
    movsx eax, WORD PTR [rsi + 2] ; cvtsi2ss xmm0, eax ; mulss xmm0, xmm2 ; movss [r15 + r13*4], xmm0
    add rsi, 4 ; inc r13d ; dec ecx ; jnz 2b ; jmp .Lrd_l
.Lrd_r: ret

.Lrs:                              /* other host rates */
    cmp r13d, ebp ; jae .Lrd_r
    mov eax, [rip + cl_pos + 4] ; lea ecx, [rax + CL_TAPS] ; cmp ecx, [rip + cl_hn] ; jbe .Lrs_go
    /* move what is still needed to the front, then append exactly what the rest of this stretch takes */
    lea rdi, [rip + cl_hl] ; lea rsi, [rdi + rax*4] ; mov ecx, [rip + cl_hn] ; sub ecx, eax ; mov [rip + cl_hn], ecx ; mov edx, ecx ; rep movsd
    lea rdi, [rip + cl_hr] ; lea rsi, [rdi + rax*4] ; mov ecx, edx ; rep movsd ; mov DWORD PTR [rip + cl_pos + 4], 0
    mov ecx, ebp ; sub ecx, r13d ; mov eax, 4096 ; cmp ecx, eax ; cmova ecx, eax ; dec ecx
    imul rcx, [rip + cl_step] ; add rcx, [rip + cl_pos] ; shr rcx, 32 ; add ecx, CL_TAPS ; sub ecx, [rip + cl_hn] ; call .Lfill
    lea rsi, [rip + cl_blk] ; mov edx, [rip + cl_hn] ; lea rdi, [rip + cl_hl] ; lea rdi, [rdi + rdx*4] ; mov ecx, [rip + cl_have] ; add [rip + cl_hn], ecx
    movss xmm2, [rip + .Lcl_scale]
1:  movsx eax, WORD PTR [rsi] ; cvtsi2ss xmm0, eax ; mulss xmm0, xmm2 ; movss [rdi], xmm0
    movsx eax, WORD PTR [rsi + 2] ; cvtsi2ss xmm0, eax ; mulss xmm0, xmm2 ; movss [rdi + CL_HIST*4], xmm0
    add rsi, 4 ; add rdi, 4 ; dec ecx ; jnz 1b ; jmp .Lrs
.Lrs_go:
    lea rsi, [rip + cl_hl] ; lea rsi, [rsi + rax*4] ; mov eax, [rip + cl_pos] ; mov ecx, eax ; shr ecx, 24 ; and eax, 0xFFFFFF
    imul ecx, ecx, CL_TAPS*4 ; lea rdi, [rip + cl_kern] ; add rdi, rcx
    vcvtsi2ss xmm7, xmm7, eax ; vmulss xmm7, xmm7, [rip + .Lcl_frac] ; vbroadcastss ymm7, xmm7
    vxorps ymm0, ymm0, ymm0 ; vxorps ymm1, ymm1, ymm1 ; xor ecx, ecx
2:  vmovups ymm2, [rdi + rcx] ; vmovups ymm3, [rdi + rcx + CL_TAPS*4] ; vsubps ymm3, ymm3, ymm2 ; vfmadd231ps ymm2, ymm3, ymm7
    vfmadd231ps ymm0, ymm2, [rsi + rcx] ; vfmadd231ps ymm1, ymm2, [rsi + rcx + CL_HIST*4] ; add ecx, 32 ; cmp ecx, CL_TAPS*4 ; jb 2b
    vhaddps ymm0, ymm0, ymm1 ; vextractf128 xmm1, ymm0, 1 ; vaddps xmm0, xmm0, xmm1 ; vhaddps xmm0, xmm0, xmm0
    vmovss [r14 + r13*4], xmm0 ; vextractps [r15 + r13*4], xmm0, 1
    mov rax, [rip + cl_step] ; add [rip + cl_pos], rax ; inc r13d ; jmp .Lrs

/* process(plugin, clap_process) -> 1 keep going, 4 sleep until the next event, 0 error */
.Lcl_process:
    ENTER
    mov rbx, rsi ; cmp DWORD PTR [rbx + CP_NOUT], 0 ; je .Lpr_err
    mov rax, [rbx + CP_OUT] ; mov QWORD PTR [rax + 24], 0 ; cmp DWORD PTR [rax + 16], 2 ; jb .Lpr_err ; mov rax, [rax] ; test rax, rax ; jz .Lpr_err
    mov r14, [rax] ; mov r15, [rax + 8] ; xor r13d, r13d ; mov [rsp], r13 ; mov [rsp + 8], r13
    call .Lfp_on ; xor eax, eax ; xchg eax, [rip + cl_sync] ; test eax, eax ; jz 1f ; call .Lapply_all
1:  mov rsi, [rbx + CP_OUT_EV] ; call cg_drain
    mov rdi, [rbx + CP_IN_EV] ; test rdi, rdi ; jz .Lpr_end ; call [rdi + 8] ; mov [rsp], eax
.Lpr_e:
    mov esi, [rsp + 8] ; cmp esi, [rsp] ; jae .Lpr_end ; inc DWORD PTR [rsp + 8]
    mov rdi, [rbx + CP_IN_EV] ; call [rdi + 16] ; test rax, rax ; jz .Lpr_e ; mov [rsp + 16], rax
    mov ebp, [rax + CE_TIME] ; cmp ebp, [rbx + CP_FRAMES] ; cmova ebp, [rbx + CP_FRAMES] ; call .Lrender
    mov rax, [rsp + 16] ; call .Levent ; jmp .Lpr_e
.Lpr_end:
    mov ebp, [rbx + CP_FRAMES] ; call .Lrender
    call dsp_is_active ; mov ebx, eax ; call lay_busy ; or ebx, eax ; call .Lfp_off
    mov [rip + cg_busy], ebx ; inc DWORD PTR [rip + cg_beat] ; or ebx, [rip + cg_open]                 /* an open window may start a note any time */
    mov eax, 4 ; mov ecx, 1 ; test ebx, ebx ; cmovnz eax, ecx ; LEAVE_
.Lpr_err: xor eax, eax ; LEAVE_

/* .Levent(rax = event header): notes and MIDI go through the same path as a live MIDI port */
.Levent:
    cmp WORD PTR [rax + CE_SPACE], 0 ; jne .Lev_r ; movzx ecx, WORD PTR [rax + CE_TYPE]
    cmp ecx, 5 ; je .Lev_p ; cmp ecx, 10 ; je .Lev_m ; cmp ecx, 2 ; ja .Lev_r
    movsx esi, WORD PTR [rax + CE_KEY] ; movsx edi, WORD PTR [rax + CE_CHAN] ; xor edx, edx
    test edi, edi ; jns 1f ; xor edi, edi
1:  and edi, 15 ; test ecx, ecx ; jnz .Lev_off
    test esi, esi ; js .Lev_r ; or edi, 0x90 ; movsd xmm0, [rax + CE_VEL] ; mulsd xmm0, [rip + .Lcl_127] ; cvtsd2si edx, xmm0
    mov eax, 1 ; cmp edx, eax ; cmovl edx, eax ; mov eax, 127 ; cmp edx, eax ; cmovg edx, eax ; jmp .Lev_go
.Lev_off:
    test esi, esi ; js 2f ; or edi, 0x80 ; jmp .Lev_go
2:  or edi, 0xB0 ; mov esi, 123 ; jmp .Lev_go                               /* every key: all notes off */
.Lev_m: movzx edi, BYTE PTR [rax + CE_MIDI] ; movzx esi, BYTE PTR [rax + CE_MIDI + 1] ; movzx edx, BYTE PTR [rax + CE_MIDI + 2]
    test edi, 0x80 ; jz .Lev_r ; cmp edi, 0xF0 ; jae .Lev_r ; and edx, 127
.Lev_go: and esi, 127 ; jmp perf_midi_msg
.Lev_p: mov edi, [rax + CE_PARAM] ; movsd xmm0, [rax + CE_VALUE]            /* runs on */

/* cl_set(edi = parameter, xmm0 = value) */
.globl cl_set
cl_set:
    cmp edi, CL_PARAMS ; jae .Lev_r
    lea rcx, [rip + .Lcl_min] ; maxsd xmm0, [rcx + rdi*8] ; lea rcx, [rip + .Lcl_max] ; minsd xmm0, [rcx + rdi*8]      /* not a number -> lowest */
    lea ecx, [rdi - CL_MACRO0] ; cmp ecx, 8 ; jb 1f ; cvtsd2si eax, xmm0 ; cvtsi2sd xmm0, eax
1:  lea rcx, [rip + cl_val] ; movsd [rcx + rdi*8], xmm0                     /* runs on */

/* .Lapply(edi = parameter): hand it to the engine. A new cue sounds from the next note. */
.Lapply:
    lea rsi, [rip + cl_val] ; cvtsd2si eax, [rsi + rdi*8]
    cmp edi, 3 ; ja .Lap_m ; je .Lap_v
    cvtsd2si eax, [rsi] ; mov [r12 + UI_CATEGORY], eax ; shl eax, 4 ; cvtsd2si ecx, [rsi + 8] ; add eax, ecx ; shl eax, 4 ; cvtsd2si ecx, [rsi + 16]
    add eax, ecx ; mov [r12 + UI_CUR_PRESET], eax ; ret
.Lap_v: mov [r12 + UI_VOICING], eax ; ret
.Lap_m: cmp edi, CL_DRUMS ; je .Lap_d ; ja .Lap_2 ; mov [r12 + rdi + UI_MACROS - CL_MACRO0], al ; mov DWORD PTR [r12 + UI_MACROS_DIRTY], 1 ; ret
.Lap_2: lea rcx, [rip + perf_second] ; mov [rcx + rdi*4 - CL_SECOND*4], eax ; ret      /* these three lie in a row */
.Lap_d: mov [rip + perf_drums], eax
.Lev_r: ret
.Lapply_all: xor edi, edi
1:  push rdi ; call .Lapply ; pop rdi ; inc edi ; cmp edi, CL_PARAMS ; jb 1b ; ret

/* ------------------------------------------------------------------ */
/* Parameters                                                          */
/* ------------------------------------------------------------------ */
.Lcl_p_count: mov eax, CL_PARAMS ; ret

/* get_info(plugin, index, clap_param_info *) */
.Lcl_p_info:
    cmp esi, CL_PARAMS ; jae .Lcl_null ; push rbx ; push rbp ; mov ebx, esi ; mov rbp, rdx
    mov rdi, rdx ; xor eax, eax ; mov ecx, 1320/8 ; rep stosq
    mov [rbp], ebx ; lea ecx, [rbx - CL_MACRO0] ; mov eax, 1 << 5 ; cmp ecx, 8 ; jb 1f ; or eax, 1 | 1 << 16    /* automatable; the choices are stepped lists */
1:  mov [rbp + 4], eax ; setb al ; movzx eax, al ; lea rsi, [rip + .Lcl_mod0] ; lea rdx, [rip + .Lcl_mod1] ; cmp ecx, 8 ; cmovb rsi, rdx
    lea rdx, [rip + .Lcl_mod2] ; cmp ebx, CL_SECOND ; cmovae rsi, rdx ; cmp ebx, CL_LEVEL ; jne 1f                /* a plain fader that starts at 70 */
    mov DWORD PTR [rbp + 4], 1 << 5 ; mov rax, [rip + .Lcl_70] ; mov [rbp + 1312], rax
1:
    lea rdi, [rbp + 272] ; call .Lcopy
    lea rdi, [rip + .Lcl_names] ; mov esi, ebx ; call io_str_idx ; mov rsi, rax ; lea rdi, [rbp + 16] ; call .Lcopy
    lea rcx, [rip + .Lcl_min] ; mov rax, [rcx + rbx*8] ; mov [rbp + 1296], rax
    lea rcx, [rip + .Lcl_max] ; mov rax, [rcx + rbx*8] ; mov [rbp + 1304], rax ; mov eax, 1 ; pop rbp ; pop rbx ; ret
.Lcopy: lodsb ; stosb ; test al, al ; jnz .Lcopy ; ret

/* get_value(plugin, id, f64 *) */
.Lcl_p_get:
    cmp esi, CL_PARAMS ; jae .Lcl_null
    push rdx ; push rsi ; sub rsp, CL_PARAMS*8 ; mov rdi, rsp ; call cg_view ; mov rsi, [rsp + CL_PARAMS*8] ; mov rax, [rsp + rsi*8]
    add rsp, CL_PARAMS*8 + 8 ; pop rdx ; mov [rdx], rax ; mov eax, 1 ; ret

/* .Ltext(edi = parameter, esi = value): writes at most 100 bytes to rsp-independent rbp */
.Ltext:
    lea eax, [rdi - CL_MACRO0] ; cmp eax, 8 ; jb .Ltx_m
    cmp edi, CL_LEVEL ; je .Ltx_n ; cmp edi, CL_SPLIT ; je .Ltx_k ; cmp edi, CL_SECOND ; jne 1f ; lea rdi, [rip + .Lcl_second] ; jmp .Ltx_i
1:
    cmp edi, 1 ; ja .Ltx_c ; je .Ltx_s ; lea rdi, [rip + preset_text_base] ; jmp .Ltx_i
.Ltx_s: cvtsd2si eax, [rip + cl_val] ; shl eax, 4 ; lea esi, [rsi + rax + 160] ; lea rdi, [rip + preset_text_base] ; jmp .Ltx_i   /* scenes belong to a feel */
.Ltx_c: cmp edi, 3 ; lea rdi, [rip + .Lcl_sounds] ; jb .Ltx_i ; lea rdi, [rip + .Lcl_voices] ; je .Ltx_i ; lea rdi, [rip + .Lcl_offon]
.Ltx_i: call io_str_idx ; mov rsi, rax ; mov rdi, rbp ; jmp .Lcopy
.Ltx_k: test esi, esi ; lea rdi, [rip + .Lcl_all] ; jz .Ltx_i ; cmp esi, 12 ; jb .Ltx_n                      /* note name, C4 = 60 */
    mov eax, esi ; xor edx, edx ; mov ecx, 12 ; div ecx ; dec eax ; push rax ; mov esi, edx ; lea rdi, [rip + .Lcl_keys] ; call io_str_idx
    push rax ; lea rsi, [rip + .Lcl_fmt_k] ; mov rdx, rsp ; mov rdi, rbp ; call io_fmt ; pop rax ; pop rax ; ret
.Ltx_n: mov eax, esi ; lea rsi, [rip + .Lcl_fmt_0] ; jmp 1f
.Ltx_m: mov eax, esi ; test esi, esi ; lea rsi, [rip + .Lcl_fmt_0] ; jz 1f ; lea rsi, [rip + .Lcl_fmt_p] ; jns 1f ; lea rsi, [rip + .Lcl_fmt_m] ; neg eax
1:  push rax ; mov rdx, rsp ; mov rdi, rbp ; call io_fmt ; pop rax ; ret

/* value_to_text(plugin, id, xmm0, char *, u32 size) */
.Lcl_p_text:
    cmp esi, CL_PARAMS ; jae .Lcl_null ; test ecx, ecx ; jz .Lcl_null
    push rbx ; push rbp ; push r12 ; sub rsp, 112 ; mov rbx, rdx ; mov r12d, ecx ; mov rbp, rsp ; mov edi, esi
    lea rcx, [rip + .Lcl_min] ; maxsd xmm0, [rcx + rdi*8] ; lea rcx, [rip + .Lcl_max] ; minsd xmm0, [rcx + rdi*8] ; cvtsd2si esi, xmm0 ; call .Ltext
    mov rsi, rbp ; mov rdi, rbx
1:  dec r12d ; jz 2f ; lodsb ; stosb ; test al, al ; jnz 1b ; jmp 3f
2:  mov BYTE PTR [rdi], 0
3:  mov eax, 1 ; add rsp, 112 ; pop r12 ; pop rbp ; pop rbx ; ret

/* text_to_value(plugin, id, const char *, f64 *): the value whose text matches; faders also take "25" for "+25" */
.Lcl_p_parse:
    cmp esi, CL_PARAMS ; jae .Lcl_null
    ENTER
    sub rsp, 112 ; mov rbp, rsp ; mov r13d, esi ; mov r14, rdx ; mov r15, rcx
    lea rcx, [rip + .Lcl_min] ; cvtsd2si ebx, [rcx + r13*8]
.Lpp_t:
    mov edi, r13d ; mov esi, ebx ; call .Ltext ; mov rdi, r14 ; mov rsi, rbp ; call .Lstreq ; je .Lpp_y
    cmp BYTE PTR [rbp], '+' ; jne 1f ; mov rdi, r14 ; lea rsi, [rbp + 1] ; call .Lstreq ; je .Lpp_y
1:  inc ebx ; lea rcx, [rip + .Lcl_max] ; cvtsd2si eax, [rcx + r13*8] ; cmp ebx, eax ; jle .Lpp_t ; xor eax, eax ; jmp .Lpp_d
.Lpp_y: cvtsi2sd xmm0, ebx ; movsd [r15], xmm0 ; mov eax, 1
.Lpp_d: add rsp, 112 ; LEAVE_

/* flush(plugin, in events, out events): parameter changes while no audio runs */
.Lcl_p_flush:
    ENTER
    mov [rsp], rdx ; mov rbx, rsi ; mov rdi, rsi ; test rsi, rsi ; jz 3f ; call [rdi + 8] ; mov r14d, eax ; xor r13d, r13d
1:  cmp r13d, r14d ; jae 3f ; mov rdi, rbx ; mov esi, r13d ; call [rdi + 16] ; inc r13d
    test rax, rax ; jz 1b ; cmp DWORD PTR [rax + CE_SPACE], 5 << 16 ; jne 1b ; call .Levent ; jmp 1b
3:  mov rsi, [rsp] ; call .Lfp_on ; call cg_drain ; call .Lfp_off ; LEAVE_

/* ------------------------------------------------------------------ */
/* State: magic, then every parameter as f64                           */
/* ------------------------------------------------------------------ */
.equ CL_STATE, 8 + CL_PARAMS*8
.Lcl_save:                         /* (plugin, ostream) */
    ENTER
    sub rsp, 160 ; mov rbx, rsi ; movabs rax, CL_MAGIC ; mov [rsp], rax
    lea rdi, [rsp + 8] ; call cg_view ; call .Lstream ; add rsp, 160 ; LEAVE_
.Lcl_load:                         /* (plugin, istream): all or nothing */
    ENTER
    sub rsp, 160 ; mov rbx, rsi ; xor eax, eax ; mov [rsp + CL_SECOND*8 + 8], rax ; mov [rsp + CL_SPLIT*8 + 8], rax
    mov rax, [rip + .Lcl_70] ; mov [rsp + CL_LEVEL*8 + 8], rax ; call .Lstream ; test eax, eax ; jnz 1f
    cmp ecx, (CL_PARAMS - CL_SECOND)*8 ; mov eax, 0 ; jne 2f                /* projects from before the second sound end here */
1:
    movabs rax, CL_MAGIC ; cmp [rsp], rax ; mov eax, 0 ; jne 2f ; call cg_forget ; xor ecx, ecx ; lea rdx, [rip + cl_val]
1:  lea rax, [rip + .Lcl_min] ; movsd xmm0, [rsp + rcx*8 + 8] ; maxsd xmm0, [rax + rcx*8] ; lea rax, [rip + .Lcl_max] ; minsd xmm0, [rax + rcx*8]
    movsd [rdx + rcx*8], xmm0 ; inc ecx ; cmp ecx, CL_PARAMS ; jb 1b
    mov DWORD PTR [rip + cl_sync], 1 ; mov eax, 1
2:  add rsp, 160 ; LEAVE_
/* .Lstream(rbx = stream, buffer above the return address) -> eax = 1 when all bytes went through */
.Lstream:
    push r13 ; lea rbp, [rsp + 16] ; mov r13d, CL_STATE
1:  mov rdi, rbx ; mov rsi, rbp ; mov edx, r13d ; call [rbx + 8] ; test rax, rax ; jle 2f ; cmp rax, r13 ; ja 2f ; add rbp, rax ; sub r13, rax ; jnz 1b
    mov eax, 1 ; pop r13 ; ret
2:  xor eax, eax ; mov ecx, r13d ; pop r13 ; ret                          /* ecx = bytes missing */

/* ------------------------------------------------------------------ */
/* Ports: one stereo output, one note input                            */
/* ------------------------------------------------------------------ */
.Lcl_a_count: movzx eax, sil ; xor eax, 1 ; ret
.Lcl_a_get:                        /* (plugin, index, is_input, info) */
    test esi, esi ; jnz .Lcl_null ; test dl, dl ; jnz .Lcl_null
    mov rdx, rcx ; mov rdi, rcx ; xor eax, eax ; mov ecx, 288/8 ; rep stosq
    mov DWORD PTR [rdx + 260], 1 ; mov DWORD PTR [rdx + 264], 2 ; lea rax, [rip + .Lcl_stereo] ; mov [rdx + 272], rax ; mov DWORD PTR [rdx + 280], -1
    lea rsi, [rip + .Lcl_out] ; lea rdi, [rdx + 4] ; call .Lcopy ; mov eax, 1 ; ret
.Lcl_n_count: movzx eax, sil ; ret
.Lcl_n_get:
    test esi, esi ; jnz .Lcl_null ; test dl, dl ; jz .Lcl_null
    mov rdx, rcx ; mov rdi, rcx ; xor eax, eax ; mov ecx, 268/4 ; rep stosd
    mov DWORD PTR [rdx + 4], 3 ; mov DWORD PTR [rdx + 8], 2                 /* CLAP and MIDI notes; MIDI preferred: it carries pedal, wheel and bend */
    lea rsi, [rip + .Lcl_in] ; lea rdi, [rdx + 12] ; call .Lcopy ; mov eax, 1 ; ret

.section .note.GNU-stack,"",@progbits
