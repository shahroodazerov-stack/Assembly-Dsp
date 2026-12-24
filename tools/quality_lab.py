#!/usr/bin/env python3
"""quality_lab.py — objective sound-realism and quality analysis for CELLULOID 86.

Standard library only (no numpy).  Modes:

  quality_lab.py FILE.wav [options]
      Full quality report for one render: loudness/dynamics (RMS, active RMS,
      ITU-R BS.1770-4 LUFS, 4x true peak), stereo field & low-end coherence,
      spectral balance, pitch accuracy, harmonic vs inharmonic energy (incl.
      sub-octave-aware HNR & sub-f0 aliasing proxy), attack, release decay
      shape, click/zipper/96-frame block boundary guards, reverb tail (with
      optional --full-reverb 4-band RT60, FFT ISO-3382 IACC, Abel-Huang NED),
      and noise floor.

  quality_lab.py --batch FILE1.wav ... [options]
      Analyze multiple WAV files in parallel and enforce threshold guards.

  quality_lab.py --sweep [options]
      Render a representative set of presets with build/celluloid86 and print
      a compact aggregate table (min/median/max) plus per-cue outliers.

  quality_lab.py --reverb-probe [options]
      Render 3 short-gate impulse probes (pure FDN + stage hit) and print a
      4-band RT60, metallic ringing, stereo IACC, and echo-density table.

  quality_lab.py --hyperrealism-suite [options]
      Run the 5-part hyperrealism verification battery (reverb IR, high-note
      aliasing, velocity bloom, low-end coherence, Arp click/zipper stress).

  quality_lab.py --selftest
      Synthesize known-good and known-bad WAVs in a temp directory and assert
      that the analyzer detects each condition (guards the analyzer itself).

Exit status is 0 when all active checks pass, 1 when a check fails, 2 on
usage / I/O errors.
"""
from __future__ import annotations

import argparse
import array
import cmath
import concurrent.futures
import json
import math
import os
import random
import stat
import statistics
import subprocess
import sys
import tempfile
import time
import wave
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wav_common import (EXPECTED_SAMPLE_RATE, biquad_lp_coeffs, db, load_wav,
                        low_band_correlation, true_peak_dbtp)

FS = EXPECTED_SAMPLE_RATE
EPS = 1e-12


# ---------------------------------------------------------------------------
# small helpers
# ---------------------------------------------------------------------------

def pct(values, q: float):
    if not values:
        return None
    s = sorted(values)
    if len(s) == 1:
        return s[0]
    pos = (len(s) - 1) * (q / 100.0)
    lo = int(math.floor(pos))
    hi = int(math.ceil(pos))
    if lo == hi:
        return s[lo]
    frac = pos - lo
    return s[lo] * (1.0 - frac) + s[hi] * frac


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def hz_to_cents(f: float, ref: float) -> float:
    if f <= 0 or ref <= 0:
        return 999.0
    return 1200.0 * math.log2(f / ref)


NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def nearest_note(f: float) -> tuple[str, float]:
    if f <= 0:
        return ("-", 0.0)
    m = 69.0 + 12.0 * math.log2(f / 440.0)
    r = int(round(m))
    cents = (m - r) * 100.0
    name = f"{NOTE_NAMES[r % 12]}{r // 12 - 1}"
    return name, cents


# ---------------------------------------------------------------------------
# filter & DSP helpers (stdlib only)
# ---------------------------------------------------------------------------

def biquad_hp_coeffs(fc: float, sr: int, q: float = 0.7071067811865476):
    """Normalized DF2T biquad HPF coefficients (b0, b1, b2, a1, a2)."""
    w0 = 2.0 * math.pi * fc / sr
    cw = math.cos(w0)
    sw = math.sin(w0)
    alpha = sw / (2.0 * q)
    a0 = 1.0 + alpha
    b0 = ((1.0 + cw) * 0.5) / a0
    b1 = -(1.0 + cw) / a0
    return b0, b1, b0, (-2.0 * cw) / a0, (1.0 - alpha) / a0


def apply_biquad(samples, b0: float, b1: float, b2: float, a1: float, a2: float) -> list[float]:
    """Direct-Form II Transposed biquad filter."""
    out = [0.0] * len(samples)
    z1 = 0.0
    z2 = 0.0
    for i, x in enumerate(samples):
        y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        out[i] = y
    return out


def bandpass_octave(samples: list[float], fc: float, sr: int) -> list[float]:
    """1-octave flat-passband filter: 2nd-order BW HPF @ fc/sqrt(2) + LPF @ fc*sqrt(2)."""
    f_lo = max(20.0, fc / math.sqrt(2.0))
    f_hi = min(sr * 0.48, fc * math.sqrt(2.0))
    y = apply_biquad(samples, *biquad_hp_coeffs(f_lo, sr))
    return apply_biquad(y, *biquad_lp_coeffs(f_hi, sr))


def _bs1770_k_coeffs(sr: int):
    """Return ITU-R BS.1770-4 K-weighting stage 1 & stage 2 biquad coefficients."""
    if sr == 48000:
        return (
            (1.53512485958697, -2.69169618940638, 1.19839281085285,
             -1.69065929318241, 0.73248077421585),
            (1.0, -2.0, 1.0, -1.99004745483398, 0.99007225036621),
        )
    # Bilinear transform of ITU-R BS.1770-4 analog prototypes for arbitrary sr.
    db_g = 3.999843853973347
    f0 = 1681.974450955533
    q = 0.7071752369554196
    k = math.tan(math.pi * f0 / sr)
    vh = 10.0 ** (db_g / 20.0)
    vb = vh ** 0.4996667741545416
    a0 = 1.0 + k / q + k * k
    s1 = (
        (vh + vb * k / q + k * k) / a0,
        2.0 * (k * k - vh) / a0,
        (vh - vb * k / q + k * k) / a0,
        2.0 * (k * k - 1.0) / a0,
        (1.0 - k / q + k * k) / a0,
    )
    f0_hp = 38.13547087602444
    q_hp = 0.5003270373238773
    k_hp = math.tan(math.pi * f0_hp / sr)
    a0_hp = 1.0 + k_hp / q_hp + k_hp * k_hp
    s2 = (
        1.0,
        -2.0,
        1.0,
        2.0 * (k_hp * k_hp - 1.0) / a0_hp,
        (1.0 - k_hp / q_hp + k_hp * k_hp) / a0_hp,
    )
    return s1, s2


# ---------------------------------------------------------------------------
# iterative radix-2 FFT
# ---------------------------------------------------------------------------
def fft(a: list[complex], invert: bool = False) -> None:
    n = len(a)
    j = 0
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j ^= bit
        if i < j:
            a[i], a[j] = a[j], a[i]
    length = 2
    sign = 1.0 if invert else -1.0
    while length <= n:
        ang = sign * 2.0 * math.pi / length
        wlen = complex(math.cos(ang), math.sin(ang))
        half = length >> 1
        for i in range(0, n, length):
            w = 1.0 + 0.0j
            end = i + half
            k = i
            while k < end:
                u = a[k]
                v = a[k + half] * w
                a[k] = u + v
                a[k + half] = u - v
                w *= wlen
                k += 1
        length <<= 1
    if invert:
        inv = 1.0 / n
        for i in range(n):
            a[i] *= inv


def hann(n: int) -> list[float]:
    return [0.5 - 0.5 * math.cos(2.0 * math.pi * i / (n - 1)) for i in range(n)]


# ---------------------------------------------------------------------------
# reverb IR metrology helpers (Schroeder RT60, FFT ISO-3382 IACC, NED)
# ---------------------------------------------------------------------------

def _schroeder_rt60(samples: list[float], sr: int, start_idx: int) -> dict:
    """Compute Schroeder backward-integration T20 RT60 with +5 dB noise-floor truncation."""
    n = len(samples)
    thop = max(1, int(round(0.020 * sr)))
    if n - start_idx < thop * 10:
        return {"rt60_t20_s": None, "rt60_t30_s": None, "snr_db": None}
    env = []
    for i in range(start_idx, n - thop + 1, thop):
        s2 = 0.0
        for j in range(i, i + thop):
            x = samples[j]
            s2 += x * x
        env.append(s2 / thop)

    e_max = max(env) if env else 0.0
    if e_max <= 1e-13:
        return {"rt60_t20_s": None, "rt60_t30_s": None, "snr_db": 0.0}

    tail_half = sorted(env[len(env) // 2:])
    nf_n = max(1, len(tail_half) // 5)
    noise_floor = max(1e-12, sum(tail_half[:nf_n]) / nf_n)
    # Auto-black gate guard: if the second half was gated to exact digital
    # silence (< -114 dBFS), estimate the active noise/dither floor from the
    # quietest active non-zero frames (excluding the initial decay & ramp-down)
    # so 16-bit noise-shaped dither plateaus (~-106 dBFS @ 8 kHz) truncate cleanly.
    if noise_floor < 4e-12:
        active_env = [e for e in env if e > 4e-12]
        if len(active_env) >= 12:
            nz = sorted(active_env[max(6, len(active_env) // 3):])
            if len(nz) >= 6:
                lo_k = max(1, len(nz) // 10)
                hi_k = max(lo_k + 1, len(nz) // 4)
                noise_floor = max(noise_floor, sum(nz[lo_k:hi_k]) / (hi_k - lo_k))
    snr_db = 10.0 * math.log10((e_max + EPS) / (noise_floor + EPS))

    trunc_thr = noise_floor * (10.0 ** (5.0 / 10.0))
    trunc = len(env)
    below_run = 0
    for i in range(6, len(env)):
        if env[i] <= trunc_thr:
            below_run += 1
            if below_run >= 4:
                trunc = i - 3
                break
        else:
            below_run = 0
    trunc = max(8, min(len(env), trunc))

    edc = [0.0] * trunc
    acc = 0.0
    for i in range(trunc - 1, -1, -1):
        acc += max(0.0, env[i] - noise_floor * 0.5)
        edc[i] = acc
    e0 = edc[0]
    if e0 <= 1e-14:
        return {"rt60_t20_s": None, "rt60_t30_s": None, "snr_db": round(snr_db, 1)}
    edc_db = [10.0 * math.log10(v / e0 + EPS) for v in edc]

    def fit_range(hi_db: float, lo_db: float):
        pts = [(i * 0.020, d) for i, d in enumerate(edc_db) if lo_db <= d <= hi_db]
        if len(pts) < 4:
            return None
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        mx = sum(xs) / len(xs)
        my = sum(ys) / len(ys)
        sxx = sum((x - mx) ** 2 for x in xs)
        sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
        if sxx <= 0.0 or sxy >= 0.0:
            return None
        return -60.0 / (sxy / sxx)

    rt20 = fit_range(-5.0, -25.0)
    if rt20 is None:
        rt20 = fit_range(-3.0, -18.0)
    rt30 = fit_range(-5.0, -35.0)
    return {
        "rt60_t20_s": round(rt20, 3) if rt20 is not None else None,
        "rt60_t30_s": round(rt30, 3) if rt30 is not None else None,
        "snr_db": round(snr_db, 1),
    }


def compute_iacc(left_f: list[float], right_f: list[float], sr: int,
                 start_s: float, end_s: float) -> dict:
    """Exact ISO 3382-1 IACC over tau in [-1 ms, +1 ms] via chunked real-packed FFT."""
    n = min(len(left_f), len(right_f))
    max_lag = max(1, int(round(0.001 * sr)))  # 48 samples @ 48 kHz
    i0 = max(max_lag, int(round(start_s * sr)))
    i1 = min(n - max_lag, int(round(end_s * sr)))
    win_len = i1 - i0
    if win_len <= 64:
        return {"iacc": None, "corr0": None, "lag_ms": None}

    sum_l2 = 0.0
    for i in range(i0, i1):
        v = left_f[i]
        sum_l2 += v * v
    if sum_l2 <= 1e-14:
        return {"iacc": None, "corr0": None, "lag_ms": None}

    fft_n = 4096
    while fft_n < 8 * max_lag:
        fft_n <<= 1
    blk = fft_n - 2 * max_lag
    half = fft_n >> 1
    acc = [0.0j] * fft_n

    pos = i0
    while pos < i1:
        llen = min(blk, i1 - pos)
        rlen = llen + 2 * max_lag
        r_base = pos - max_lag
        z = [0.0j] * fft_n
        for m in range(llen):
            z[m] = complex(left_f[pos + m], right_f[r_base + m])
        for m in range(llen, rlen):
            z[m] = complex(0.0, right_f[r_base + m])
        fft(z)
        acc[0] += complex(z[0].real * z[0].imag, 0.0)
        acc[half] += complex(z[half].real * z[half].imag, 0.0)
        for k in range(1, half):
            zk = z[k]
            zn = z[fft_n - k].conjugate()
            xk = 0.5 * (zk + zn)
            yk = -0.5j * (zk - zn)
            p = xk.conjugate() * yk
            acc[k] += p
            acc[fft_n - k] += p.conjugate()
        pos += llen

    fft(acc, invert=True)

    r_base0 = i0 - max_lag
    r_tot = win_len + 2 * max_lag
    prefix_r = [0.0] * (r_tot + 1)
    for k in range(r_tot):
        v = right_f[r_base0 + k]
        prefix_r[k + 1] = prefix_r[k] + v * v

    best_abs = -1.0
    best_lag = 0
    corr0 = 0.0
    for tau in range(-max_lag, max_lag + 1):
        off = tau + max_lag
        sum_r2 = prefix_r[off + win_len] - prefix_r[off]
        if sum_r2 <= 1e-14:
            continue
        c = acc[off].real / math.sqrt(sum_l2 * sum_r2)
        if tau == 0:
            corr0 = c
        ac = -c if c < 0.0 else c
        if ac > best_abs:
            best_abs = ac
            best_lag = tau

    return {
        "iacc": round(max(0.0, min(1.0, best_abs)), 4) if best_abs >= 0.0 else None,
        "corr0": round(max(-1.0, min(1.0, corr0)), 4),
        "lag_ms": round(best_lag * 1000.0 / sr, 3),
    }


def _compute_ned(mono: list[float], sr: int, gate_s: float, t_ms: float) -> float | None:
    """Abel & Huang (2006) Normalized Echo Density in 20 ms window at gate_s + t_ms."""
    n = len(mono)
    win_n = max(64, int(round(0.020 * sr)))
    erfc_1 = 0.31731050786291415  # erfc(1/sqrt(2)) for Gaussian noise
    c_idx = int(round((gate_s + t_ms / 1000.0) * sr))
    lo = max(0, c_idx - win_n // 2)
    hi = min(n, lo + win_n)
    seg_w = mono[lo:hi]
    if len(seg_w) < 64:
        return None
    sigma = math.sqrt(sum(x * x for x in seg_w) / len(seg_w))
    if sigma <= 1e-7:
        return None
    frac = sum(1 for x in seg_w if (x if x >= 0.0 else -x) > sigma) / len(seg_w)
    return round(frac / erfc_1, 3)


# ---------------------------------------------------------------------------
# core waveform analysis
# ---------------------------------------------------------------------------
def analyze_samples(left, right, sr: int, gate_s: float | None,
                    expected_note: float | None = None,
                    full_reverb: bool = False,
                    strum_end_ms: float = 0.0) -> dict:
    n = min(len(left), len(right))
    if n == 0:
        return {"frames": 0, "duration_s": 0.0, "silent": True, "failures": ["no audio frames"]}
    duration = n / float(sr)

    peak_abs = 0
    clip_samples = 0
    silent_samples = 0
    sum_l = 0
    sum_r = 0
    sum_l2 = 0.0
    sum_r2 = 0.0
    sum_lr = 0.0
    sum_mono2 = 0.0
    sum_side2 = 0.0

    # envelope hop windows (10 ms)
    hop = max(1, int(round(0.010 * sr)))
    env_sq = []
    env_max = []
    env_d2_max = []
    acc_sq = 0.0
    acc_max = 0
    acc_d2_max = 0
    acc_n = 0

    # discontinuity trackers
    max_delta = 0
    max_d2 = 0
    sum_d2_2 = 0.0
    d2_count = 0
    prev_l = left[0]
    prev_r = right[0]
    prev_dl = 0
    prev_dr = 0

    # gate window (click guard around note-off)
    if gate_s is None or gate_s <= 0:
        gate_s = 0.70 * duration
    gate_idx = int(round(gate_s * sr))
    gate_pre_lo = max(0, gate_idx - int(0.080 * sr))
    gate_lo = max(0, gate_idx - int(0.005 * sr))
    gate_hi = min(n, gate_idx + int(0.015 * sr))
    pre_delta_max = 0
    gate_delta_max = 0
    gate_delta_max_abs = 0

    # fused BS.1770-4 K-weighting, active RMS, <150 Hz & <80 Hz LPF, sustain d2 / block96
    (s1_b0, s1_b1, s1_b2, s1_a1, s1_a2), (s2_b0, s2_b1, s2_b2, s2_a1, s2_a2) = _bs1770_k_coeffs(sr)
    b150_0, b150_1, b150_2, a150_1, a150_2 = biquad_lp_coeffs(150.0, sr)
    b80_0, b80_1, b80_2, a80_1, a80_2 = biquad_lp_coeffs(80.0, sr)
    inv_fs = 1.0 / 32768.0
    act_thresh = (10.0 ** (-45.0 / 20.0)) * 32768.0
    lufs_hop = max(1, int(round(0.100 * sr)))

    s_lo_blk = min(n - 2, max(96, int(round(max(0.080, strum_end_ms / 1000.0 + 0.080) * sr))))
    s_hi_blk = min(n - 1, max(s_lo_blk + 192, int(round((gate_s - 0.030) * sr))))
    if s_hi_blk <= s_lo_blk + 96:
        s_lo_blk = min(96, max(2, n - 2))
        s_hi_blk = max(s_lo_blk, n - 1)

    act_sq = 0.0
    act_cnt = 0
    hop_z = []
    lufs_acc_z = 0.0
    lufs_acc_n = 0
    l1z1 = l1z2 = l2z1 = l2z2 = 0.0
    r1z1 = r1z2 = r2z1 = r2z2 = 0.0

    z150_l1 = z150_l2 = z150_r1 = z150_r2 = 0.0
    z80_l1 = z80_l2 = z80_r1 = z80_r2 = 0.0
    sum150_l2 = sum150_r2 = sum150_lr = sum150_m2 = sum150_s2 = 0.0
    sum80_l2 = sum80_r2 = sum80_lr = 0.0

    all_d2_sq = bnd_d2_sq = int_d2_sq = 0.0
    all_d2_cnt = bnd_cnt = int_cnt = 0
    sus_d2_abs = []
    rem96 = 0

    for i in range(n):
        l = left[i]
        r = right[i]
        al = -l if l < 0 else l
        ar = -r if r < 0 else r
        if al > peak_abs:
            peak_abs = al
        if ar > peak_abs:
            peak_abs = ar
        if al >= 32767 or ar >= 32767:
            clip_samples += 1
        if al < 2 and ar < 2:
            silent_samples += 1
        sum_l += l
        sum_r += r
        fl = float(l)
        fr = float(r)
        l2 = fl * fl
        r2 = fr * fr
        sum_l2 += l2
        sum_r2 += r2
        sum_lr += fl * fr
        m = (fl + fr) * 0.5
        sd = (fl - fr) * 0.5
        sum_mono2 += m * m
        sum_side2 += sd * sd
        acc_sq += (l2 + r2) * 0.5
        if al > acc_max:
            acc_max = al
        if ar > acc_max:
            acc_max = ar
        acc_n += 1

        if al >= act_thresh or ar >= act_thresh:
            act_sq += l2 + r2
            act_cnt += 2

        # ITU-R BS.1770-4 K-weighting (L & R)
        xl = fl * inv_fs
        yl1 = s1_b0 * xl + l1z1
        l1z1 = s1_b1 * xl - s1_a1 * yl1 + l1z2
        l1z2 = s1_b2 * xl - s1_a2 * yl1
        yl2 = s2_b0 * yl1 + l2z1
        l2z1 = s2_b1 * yl1 - s2_a1 * yl2 + l2z2
        l2z2 = s2_b2 * yl1 - s2_a2 * yl2

        xr = fr * inv_fs
        yr1 = s1_b0 * xr + r1z1
        r1z1 = s1_b1 * xr - s1_a1 * yr1 + r1z2
        r1z2 = s1_b2 * xr - s1_a2 * yr1
        yr2 = s2_b0 * yr1 + r2z1
        r2z1 = s2_b1 * yr1 - s2_a1 * yr2 + r2z2
        r2z2 = s2_b2 * yr1 - s2_a2 * yr2

        lufs_acc_z += yl2 * yl2 + yr2 * yr2
        lufs_acc_n += 1
        if lufs_acc_n >= lufs_hop:
            hop_z.append(lufs_acc_z / lufs_acc_n)
            lufs_acc_z = 0.0
            lufs_acc_n = 0

        # <150 Hz LPF (matches wav_common.low_band_correlation bit-for-bit)
        y150_l = b150_0 * fl + z150_l1
        z150_l1 = b150_1 * fl - a150_1 * y150_l + z150_l2
        z150_l2 = b150_2 * fl - a150_2 * y150_l
        y150_r = b150_0 * fr + z150_r1
        z150_r1 = b150_1 * fr - a150_1 * y150_r + z150_r2
        z150_r2 = b150_2 * fr - a150_2 * y150_r
        sum150_l2 += y150_l * y150_l
        sum150_r2 += y150_r * y150_r
        sum150_lr += y150_l * y150_r
        m150 = 0.5 * (y150_l + y150_r)
        s150 = 0.5 * (y150_l - y150_r)
        sum150_m2 += m150 * m150
        sum150_s2 += s150 * s150

        # <80 Hz LPF
        y80_l = b80_0 * fl + z80_l1
        z80_l1 = b80_1 * fl - a80_1 * y80_l + z80_l2
        z80_l2 = b80_2 * fl - a80_2 * y80_l
        y80_r = b80_0 * fr + z80_r1
        z80_r1 = b80_1 * fr - a80_1 * y80_r + z80_r2
        z80_r2 = b80_2 * fr - a80_2 * y80_r
        sum80_l2 += y80_l * y80_l
        sum80_r2 += y80_r * y80_r
        sum80_lr += y80_l * y80_r

        # deltas (max over L/R) & 2nd differences
        if i:
            dl = l - prev_l
            dr = r - prev_r
            adl = -dl if dl < 0 else dl
            adr = -dr if dr < 0 else dr
            ad = adl if adl > adr else adr
            if ad > max_delta:
                max_delta = ad
            if gate_pre_lo <= i < gate_lo:
                if ad > pre_delta_max:
                    pre_delta_max = ad
            d2l = dl - prev_dl
            d2r = dr - prev_dr
            ad2l = -d2l if d2l < 0 else d2l
            ad2r = -d2r if d2r < 0 else d2r
            a2 = ad2l if ad2l > ad2r else ad2r
            if gate_lo <= i < gate_hi:
                if ad > gate_delta_max_abs:
                    gate_delta_max_abs = ad
                if a2 > gate_delta_max:
                    gate_delta_max = a2
            if i >= 2:
                if a2 > max_d2:
                    max_d2 = a2
                if a2 > acc_d2_max:
                    acc_d2_max = a2
                d2_sq_pair = float(d2l) * d2l + float(d2r) * d2r
                sum_d2_2 += d2_sq_pair
                d2_count += 2
                if s_lo_blk <= i < s_hi_blk:
                    sq = 0.5 * d2_sq_pair
                    sus_d2_abs.append(a2)
                    all_d2_sq += sq
                    all_d2_cnt += 1
                    if rem96 <= 1:
                        bnd_d2_sq += sq
                        bnd_cnt += 1
                    elif 4 <= rem96 <= 92:
                        int_d2_sq += sq
                        int_cnt += 1
            prev_dl = dl
            prev_dr = dr
        prev_l = l
        prev_r = r
        rem96 += 1
        if rem96 == 96:
            rem96 = 0
        if acc_n >= hop:
            env_sq.append(acc_sq / acc_n)
            env_max.append(acc_max)
            env_d2_max.append(acc_d2_max)
            acc_sq = 0.0
            acc_max = 0
            acc_d2_max = 0
            acc_n = 0
    if acc_n > 0:
        env_sq.append(acc_sq / acc_n)
        env_max.append(acc_max)
        env_d2_max.append(acc_d2_max)

    peak_lin = peak_abs / 32768.0
    peak_dbfs = db(peak_lin)
    tp_dbtp = true_peak_dbtp(left, right, peak_abs)
    rms_l = math.sqrt(sum_l2 / n) / 32768.0
    rms_r = math.sqrt(sum_r2 / n) / 32768.0
    rms = math.sqrt((sum_l2 + sum_r2) / (2.0 * n)) / 32768.0
    rms_dbfs = db(rms)
    active_rms = math.sqrt(act_sq / act_cnt) / 32768.0 if act_cnt > 0 else 0.0
    active_rms_dbfs = db(active_rms)
    active_ratio = (act_cnt * 0.5) / n

    # BS.1770-4 integrated LUFS with -70 LUFS absolute & -10 LU relative gates
    if len(hop_z) >= 4:
        lufs_blocks = [0.25 * (hop_z[k] + hop_z[k + 1] + hop_z[k + 2] + hop_z[k + 3])
                       for k in range(len(hop_z) - 3)]
    elif hop_z:
        lufs_blocks = [sum(hop_z) / len(hop_z)]
    elif lufs_acc_n > 0:
        lufs_blocks = [lufs_acc_z / lufs_acc_n]
    else:
        lufs_blocks = []
    lufs_integrated = -999.0
    if lufs_blocks:
        abs_thr = 10.0 ** ((-70.0 + 0.691) / 10.0)
        abs_pass = [z for z in lufs_blocks if z > abs_thr]
        if abs_pass:
            mean_abs = sum(abs_pass) / len(abs_pass)
            rel_thr = mean_abs * 0.1
            rel_pass = [z for z in abs_pass if z > rel_thr]
            val = (sum(rel_pass) / len(rel_pass)) if rel_pass else mean_abs
            lufs_integrated = -0.691 + 10.0 * math.log10(val + EPS)

    mono_rms = math.sqrt(sum_mono2 / n) / 32768.0
    side_mid_db = 10.0 * math.log10((sum_side2 / sum_mono2) + 1e-18) if sum_mono2 > 0 else -999.0
    dc_l = (sum_l / n) / 32768.0
    dc_r = (sum_r / n) / 32768.0
    denom = math.sqrt(sum_l2 * sum_r2)
    corr = (sum_lr / denom) if denom > 0 else 0.0
    corr = max(-1.0, min(1.0, corr))

    denom150 = math.sqrt(sum150_l2 * sum150_r2)
    low_corr = max(-1.0, min(1.0, sum150_lr / denom150)) if denom150 > 1e-12 else 1.0
    denom80 = math.sqrt(sum80_l2 * sum80_r2)
    low_corr_80 = max(-1.0, min(1.0, sum80_lr / denom80)) if denom80 > 1e-12 else 1.0
    total_e = 0.5 * (sum_l2 + sum_r2)
    low_e150 = 0.5 * (sum150_l2 + sum150_r2)
    low_energy_pct_150 = (100.0 * low_e150 / total_e) if total_e > 1e-12 else 0.0
    low_side_mid_db_150 = (10.0 * math.log10((sum150_s2 / sum150_m2) + 1e-18)
                           if sum150_m2 > 1e-12 else -999.0)
    low_mono_fold_db_150 = (10.0 * math.log10((sum150_m2 / low_e150) + 1e-18)
                            if low_e150 > 1e-12 else 0.0)

    width = max(0.0, 1.0 - corr)
    mono_fold_db = db(mono_rms / rms) if rms > 0 else 0.0
    crest_db = peak_dbfs - rms_dbfs
    silent_ratio = silent_samples / n
    silent = (peak_abs < 3) or (rms < 1e-5)

    # ---- envelope metrics (10 ms hop windows) ----
    fs16_sq = 32768.0 * 32768.0
    env_db = [10.0 * math.log10(v / fs16_sq + EPS) for v in env_sq[: n // hop]]
    # 50 ms smoothing of the 10 ms RMS envelope for stable attack/tail reads
    win = 5
    sm = []
    for i in range(len(env_sq)):
        lo = max(0, i - win // 2)
        hi = min(len(env_sq), i + win // 2 + 1)
        sm.append(sum(env_sq[lo:hi]) / (hi - lo))
    sm_db = [10.0 * math.log10(v / fs16_sq + EPS) for v in sm]
    peak_env_i = 0
    for i, v in enumerate(sm):
        if v > sm[peak_env_i]:
            peak_env_i = i
    peak_env_db = sm_db[peak_env_i] if sm_db else -999.0
    time_to_peak_ms = peak_env_i * (hop / float(sr)) * 1000.0
    # attack 10% -> 90% of peak envelope amplitude (in linear terms, up to peak)
    peak_env_amp = math.sqrt(sm[peak_env_i]) if sm else 0.0
    att_lo_idx = None
    att_hi_idx = None
    for i in range(peak_env_i, -1, -1):
        if math.sqrt(sm[i]) <= 0.9 * peak_env_amp and att_hi_idx is None:
            att_hi_idx = i
        if math.sqrt(sm[i]) <= 0.1 * peak_env_amp:
            att_lo_idx = i
            break
    if att_lo_idx is not None and att_hi_idx is not None and att_hi_idx >= att_lo_idx:
        attack_ms = (att_hi_idx - att_lo_idx) * (hop / float(sr)) * 1000.0
    else:
        attack_ms = 0.0
    # short-term RMS distribution (50 ms windows)
    st_win = max(1, int(0.050 * sr / hop))
    st_db = []
    for i in range(0, len(env_sq), st_win):
        chunk = env_sq[i:i + st_win]
        st_db.append(10.0 * math.log10((sum(chunk) / len(chunk)) / fs16_sq + EPS))
    st_median = pct(st_db, 50) or -999.0
    st_p95 = pct(st_db, 95) or -999.0
    st_p5 = pct(st_db, 5) or -999.0
    noise_floor_db = pct(env_db, 5) or -999.0

    # modulation depth (20..80% of gate window) on 10ms RMS
    g_start = int(round(0.15 * gate_s / 0.010))
    g_end = max(g_start + 1, int(round((gate_s - 0.02) / 0.010)))
    sustain_db = env_db[g_start:g_end]
    if len(sustain_db) >= 4:
        env_mod_db = statistics.pstdev(sustain_db)
    else:
        env_mod_db = 0.0

    # tail / release decay after gate
    gate_win = max(1, int(round(gate_s / 0.010)))
    tail_pairs = []
    gate_level_db = None
    idx_g = min(len(sm_db) - 1, gate_win)
    gate_level_db = sm_db[idx_g] if sm_db else -999.0
    for i in range(idx_g, len(sm)):
        if sm[i] > 1e-9:
            tail_pairs.append(((i - idx_g) * 0.010, sm_db[i]))
    release_slope = None
    release_r2 = None
    if len(tail_pairs) >= 4:
        # only consider frames within 60 dB of the gate level and above -90 dBFS
        pts = [(t, y) for (t, y) in tail_pairs if y > max(-90.0, gate_level_db - 60.0)]
        if len(pts) >= 4:
            xs = [p[0] for p in pts]
            ys = [p[1] for p in pts]
            mx = sum(xs) / len(xs)
            my = sum(ys) / len(ys)
            sxx = sum((x - mx) ** 2 for x in xs)
            sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
            if sxx > 0:
                slope = sxy / sxx
                release_slope = slope
                ss_tot = sum((y - my) ** 2 for y in ys)
                if ss_tot > 0:
                    a = my - slope * mx
                    ss_res = sum((y - (a + slope * x)) ** 2 for x, y in zip(xs, ys))
                    release_r2 = 1.0 - ss_res / ss_tot

    # time from gate until envelope is 40 dB below gate level
    t40 = None
    if gate_level_db is not None and gate_level_db > -90:
        target = gate_level_db - 40.0
        for i in range(idx_g, len(sm_db)):
            if sm_db[i] <= target:
                t40 = (i - idx_g) * 10.0
                break

    # last 50 ms RMS / peak
    tail_n = min(n, int(0.050 * sr))
    tl2 = tr2 = 0.0
    tail_peak = 0
    for i in range(n - tail_n, n):
        l = left[i]
        r = right[i]
        tl2 += float(l) * l
        tr2 += float(r) * r
        al = -l if l < 0 else l
        ar = -r if r < 0 else r
        if al > tail_peak:
            tail_peak = al
        if ar > tail_peak:
            tail_peak = ar
    tail_rms_db = db(math.sqrt((tl2 + tr2) / (2.0 * tail_n)) / 32768.0) if tail_n else -999.0

    # discontinuity / click metrics
    d2_rms = math.sqrt(sum_d2_2 / d2_count) if d2_count else 0.0
    max_step_db = db(max_delta / max(1, peak_abs + 1)) if peak_abs else -999.0
    max_d2_ratio = (max_d2 / d2_rms) if d2_rms > 0 else 0.0
    gate_delta_ratio = None
    if pre_delta_max > 0:
        gate_delta_ratio = gate_delta_max_abs / float(pre_delta_max)
    gate_step_db = None
    if peak_abs > 0:
        gate_step_db = db(gate_delta_max_abs / float(peak_abs))
    gate_d2_ratio = None
    if gate_delta_max > 0:
        med_d2 = d2_rms if d2_rms > 0 else 1.0
        gate_d2_ratio = gate_delta_max / max(1.0, med_d2)

    # Sustain d2 & 96-frame control-rate block-boundary zipper ratio
    d2_rms_lsb = math.sqrt(all_d2_sq / all_d2_cnt) if all_d2_cnt else 0.0
    d2_rms_dbfs = db(d2_rms_lsb / 32768.0)
    bnd_rms = math.sqrt(bnd_d2_sq / bnd_cnt) if bnd_cnt else 0.0
    int_rms = math.sqrt(int_d2_sq / int_cnt) if int_cnt else 0.0
    block96_boundary_ratio = (bnd_rms / int_rms) if int_rms > 1e-9 else 1.0
    if sus_d2_abs:
        sus_d2_abs.sort()
        d2_p999_lsb = int(sus_d2_abs[min(len(sus_d2_abs) - 1, int(0.999 * len(sus_d2_abs)))])
    else:
        d2_p999_lsb = 0

    # Isolated click/zipper detector (original, preserved for backwards compatibility):
    # 10 ms sustain windows (excluding attack & gate) whose max |d2| spikes well above
    # the sustain median max |d2|.
    s_lo = min(len(env_d2_max), max(3, int(round(0.050 / 0.010))))
    s_hi = max(s_lo, min(len(env_d2_max), int(round((gate_s - 0.020) / 0.010))))
    zipper_spike_count = 0
    if s_hi - s_lo >= 6:
        sus_d2 = env_d2_max[s_lo:s_hi]
        med_d2_win = statistics.median(sus_d2)
        thresh_d2 = max(400.0, 4.0 * med_d2_win)
        for v in sus_d2:
            if v > thresh_d2:
                zipper_spike_count += 1

    # Improved local-neighborhood zipper detector: immune to decaying percussive
    # attacks & strummed chord entries, 100% sensitive to isolated mid-sustain glitches.
    ls_lo = min(len(env_d2_max),
                max(12, int(round(max(0.120, strum_end_ms / 1000.0 + 0.080) / 0.010))))
    ls_hi = max(ls_lo, min(len(env_d2_max), int(round((gate_s - 0.020) / 0.010))))
    local_zipper_spike_count = 0
    if ls_hi - ls_lo >= 4:
        for idx in range(ls_lo, ls_hi):
            nb_lo = max(0, idx - 5)
            nb_hi = min(ls_hi, idx + 6)
            neigh = [env_d2_max[j] for j in range(nb_lo, nb_hi) if j != idx]
            if neigh:
                loc_med = statistics.median(neigh)
                if env_d2_max[idx] > max(400.0, 4.0 * loc_med):
                    local_zipper_spike_count += 1

    # ---- spectral analysis + pitch on an 8192-point sustain segment ----
    N = 8192
    seg_start = int(0.15 * n)
    if seg_start + N > n:
        seg_start = max(0, n - N)
    seg = []
    for i in range(N):
        idx = seg_start + i
        if idx < n:
            seg.append((left[idx] + right[idx]) * 0.5 / 32768.0)
        else:
            seg.append(0.0)
    mean_seg = sum(seg) / N
    seg = [x - mean_seg for x in seg]
    hw = hann(N)
    wseg = [seg[i] * hw[i] for i in range(N)]
    spec = [complex(x, 0.0) for x in wseg]
    fft(spec)
    bin_hz = sr / float(N)
    mags = [0.0] * (N // 2 + 1)
    for k in range(N // 2 + 1):
        mags[k] = abs(spec[k])
    power = [m * m for m in mags]

    # spectral centroid + band balance (power)
    band_edges = [(0, 60, "sub"), (60, 250, "low"), (250, 500, "lowmid"),
                  (500, 2000, "mid"), (2000, 6000, "highmid"),
                  (6000, 12000, "high"), (12000, 24000, "air")]
    pct_edges = [(0, 60, "sub"), (60, 200, "bass"), (200, 500, "lowmid"),
                 (500, 2000, "mid"), (2000, 6000, "highmid"), (6000, 20000, "air")]
    band_power = {name: 0.0 for _, _, name in band_edges}
    pct_power = {name: 0.0 for _, _, name in pct_edges}
    pct_total_p = 0.0
    total_p = 0.0
    num = 0.0
    den = 0.0
    for k in range(1, N // 2 + 1):
        f = k * bin_hz
        p = power[k]
        total_p += p
        num += f * p
        den += p
        for lo, hi, name in band_edges:
            if lo <= f < hi:
                band_power[name] += p
                break
        if f < 20000.0:
            pct_total_p += p
            for lo, hi, name in pct_edges:
                if lo <= f < hi:
                    pct_power[name] += p
                    break
    centroid_hz = (num / den) if den > 0 else 0.0
    band_db = {name: (10.0 * math.log10(v / total_p + EPS) if total_p > 0 else -999.0)
               for name, v in band_power.items()}
    bands_pct = {name: (100.0 * v / pct_total_p if pct_total_p > 0 else 0.0)
                 for name, v in pct_power.items()}

    # spectral rolloff (85% / 95% power below 20 kHz)
    rolloff_85_hz = 0.0
    rolloff_95_hz = 0.0
    cum_p = 0.0
    got85 = got95 = False
    for k in range(1, N // 2 + 1):
        f = k * bin_hz
        if f >= 20000.0:
            break
        cum_p += power[k]
        if not got85 and pct_total_p > 0 and cum_p >= 0.85 * pct_total_p:
            rolloff_85_hz = f
            got85 = True
        if not got95 and pct_total_p > 0 and cum_p >= 0.95 * pct_total_p:
            rolloff_95_hz = f
            got95 = True

    # spectral tilt / warmth (dB/octave slope, 100 Hz..12 kHz)
    tilt_db_oct = None
    tilt_pts = []
    for k in range(1, N // 2 + 1):
        f = k * bin_hz
        if 100.0 <= f <= 12000.0 and total_p > 0 and power[k] > total_p * 1e-10:
            tilt_pts.append((math.log2(f / 1000.0), 10.0 * math.log10(power[k] + EPS)))
    if len(tilt_pts) >= 10:
        tx = [pt[0] for pt in tilt_pts]
        ty = [pt[1] for pt in tilt_pts]
        tmx = sum(tx) / len(tx)
        tmy = sum(ty) / len(ty)
        tsxx = sum((x - tmx) ** 2 for x in tx)
        tsxy = sum((x - tmx) * (y - tmy) for x, y in zip(tx, ty))
        if tsxx > 0:
            tilt_db_oct = tsxy / tsxx

    # spectral flatness (power, 60 Hz..16 kHz)
    fl_bins = []
    for k in range(1, N // 2 + 1):
        f = k * bin_hz
        if 60.0 <= f <= 16000.0:
            fl_bins.append(power[k] + 1e-20)
    if fl_bins:
        geo = math.exp(sum(math.log(v) for v in fl_bins) / len(fl_bins))
        arith = sum(fl_bins) / len(fl_bins)
        spectral_flatness = geo / arith if arith > 0 else 0.0
    else:
        spectral_flatness = 0.0

    # ---- pitch estimation ----
    # 1) FFT autocorrelation (periodicity estimate; octave-ambiguous on
    #    sub-heavy or multi-voice patches).
    ac_spec = [complex(abs(spec[k]) ** 2, 0.0) for k in range(N)]
    fft(ac_spec, invert=True)
    ac = [v.real for v in ac_spec]
    r0 = ac[0] if ac else 0.0
    ac_hz = None
    ac_conf = 0.0
    if r0 > 1e-9 and not silent:
        max_lag = min(N // 2 - 2, int(sr / 30.0))
        seg_ac = [ac[l] / r0 for l in range(max_lag + 2)]

        def _refine_lag(chosen: int) -> float:
            y0 = seg_ac[chosen - 1]
            y1 = seg_ac[chosen]
            y2 = seg_ac[chosen + 1]
            denom_p = y0 - 2.0 * y1 + y2
            shift = 0.5 * (y0 - y2) / denom_p if abs(denom_p) > 1e-12 else 0.0
            shift = max(-0.5, min(0.5, shift))
            return chosen + shift

        if expected_note is not None:
            exp_lag = sr / midi_to_hz(expected_note)
            lo = max(2, int(math.floor(exp_lag * (2.0 ** (-90.0 / 1200.0)))) - 1)
            hi = min(max_lag, int(math.ceil(exp_lag * (2.0 ** (90.0 / 1200.0)))) + 1)
            chosen, best = None, -1.0
            for l in range(lo, hi + 1):
                if seg_ac[l] > best:
                    best = seg_ac[l]
                    chosen = l
            if chosen is not None and best > 0.15:
                ac_hz = sr / _refine_lag(chosen)
                ac_conf = max(0.0, min(1.0, best))
        else:
            min_lag = max(2, int(sr / 4000.0))
            # Skip the initial high-correlation lobe (lag 0 vicinity).
            search_start = min_lag
            while search_start < max_lag and seg_ac[search_start] > 0.0:
                search_start += 1
            if search_start >= max_lag - 2:
                search_start = min_lag + 1
                while search_start < max_lag - 2 and not (
                        seg_ac[search_start] < seg_ac[search_start - 1]
                        and seg_ac[search_start] <= seg_ac[search_start + 1]):
                    search_start += 1
            global_max = 0.0
            global_lag = None
            for l in range(search_start, max_lag + 1):
                if seg_ac[l] > global_max:
                    global_max = seg_ac[l]
                    global_lag = l
            chosen = global_lag
            if global_lag is not None:
                for l in range(search_start + 1, global_lag + 1):
                    if seg_ac[l] > seg_ac[l - 1] and seg_ac[l] >= seg_ac[l + 1]:
                        if seg_ac[l] >= 0.88 * global_max:
                            chosen = l
                            break
            if chosen is not None and global_max > 0.15:
                ac_hz = sr / _refine_lag(chosen)
                ac_conf = max(0.0, min(1.0, seg_ac[chosen]))

    # 2) Expected-note mode: high-resolution spectral peak around the expected
    #    fundamental (adaptive N2=32768 for bass notes < MIDI 55, 16384 otherwise).
    pitch_hz = None
    pitch_conf = 0.0
    pitch_method = "autocorr"
    spectral_hz = None
    spec_prom = 0.0
    mags2 = None
    power2 = None
    bin2 = 0.0
    N2 = 0
    if expected_note is not None and not silent:
        N2 = 32768 if expected_note < 55 else 16384
        st2 = int(0.20 * n)
        if st2 + N2 > n:
            st2 = max(0, n - N2)
        take2 = min(N2, n - st2)
        seg2 = [((left[st2 + i] + right[st2 + i]) * (0.5 / 32768.0)) for i in range(take2)]
        mean2 = sum(seg2) / max(1, take2)
        hw2 = hann(take2) if take2 > 1 else [1.0]
        spec2 = [0.0j] * N2
        for i in range(take2):
            spec2[i] = complex((seg2[i] - mean2) * hw2[i], 0.0)
        fft(spec2)
        mags2 = [abs(spec2[k]) for k in range(N2 // 2 + 1)]
        power2 = [m * m for m in mags2]
        bin2 = sr / float(N2)
        exp_hz = midi_to_hz(expected_note)
        f_lo = exp_hz * (2.0 ** (-70.0 / 1200.0))
        f_hi = exp_hz * (2.0 ** (70.0 / 1200.0))
        klo = max(2, int(math.floor(f_lo / bin2)))
        khi = min(N2 // 2 - 1, int(math.ceil(f_hi / bin2)))
        if khi > klo:
            kmax = max(range(klo, khi + 1), key=lambda k: mags2[k])
            m0 = mags2[kmax - 1] + 1e-20
            m1 = mags2[kmax] + 1e-20
            m2 = mags2[kmax + 1] + 1e-20
            y0, y1, y2 = math.log(m0), math.log(m1), math.log(m2)
            denom_m = y0 - 2.0 * y1 + y2
            d = 0.5 * (y0 - y2) / denom_m if abs(denom_m) > 1e-12 else 0.0
            d = max(-0.5, min(0.5, d))
            spectral_hz = (kmax + d) * bin2
            band_lo = max(1, int(40.0 / bin2))
            band_hi = min(N2 // 2, int(8000.0 / bin2))
            band = sorted(mags2[band_lo:band_hi])
            median_m = band[len(band) // 2] + 1e-20
            spec_prom = m1 / median_m
            # ~100x above the band median -> confidence 1.0; 5x -> ~0.35
            pitch_conf = max(0.0, min(1.0, math.log10(max(spec_prom, 1.0)) / 2.0))
    if spectral_hz is not None and pitch_conf >= 0.15:
        pitch_hz = spectral_hz
        pitch_method = "spectral_peak"
    elif ac_hz is not None:
        pitch_hz = ac_hz
        pitch_conf = ac_conf
        pitch_method = "autocorr"

    pitch_info = {
        "hz": round(pitch_hz, 3) if pitch_hz else None,
        "confidence": round(pitch_conf, 3),
        "confident": bool(pitch_hz and pitch_conf >= 0.35),
        "method": pitch_method,
        "periodicity_hz": round(ac_hz, 3) if ac_hz else None,
        "periodicity_confidence": round(ac_conf, 3),
        "spectral_hz": round(spectral_hz, 3) if spectral_hz else None,
        "spectral_prominence": round(spec_prom, 1) if spec_prom else None,
    }
    if pitch_hz:
        nn, cents_from_note = nearest_note(pitch_hz)
        pitch_info["nearest_note"] = nn
        pitch_info["cents_from_nearest"] = round(cents_from_note, 2)
    if expected_note is not None:
        exp = midi_to_hz(expected_note)
        pitch_info["expected_note"] = expected_note
        pitch_info["expected_hz"] = round(exp, 3)
        if pitch_hz:
            pitch_info["cents_error"] = round(hz_to_cents(pitch_hz, exp), 2)

    # harmonic vs inharmonic energy + Nyquist-folded aliasing proxy (original)
    inharmonic_db = None
    harmonic_ratio = None
    hnr_db = None
    alias_foldback_dbc = None
    if pitch_hz and pitch_info["confident"] and total_p > 0:
        f0 = pitch_hz
        harm_p = 0.0
        mask = [False] * (N // 2 + 1)
        max_k = int((sr * 0.5 - 1) / f0)
        for k in range(1, min(max_k, 80) + 1):
            f = k * f0
            tol = 2.5 * bin_hz + 0.002 * f
            klo = max(1, int(math.floor((f - tol) / bin_hz)))
            khi = min(N // 2, int(math.ceil((f + tol) / bin_hz)))
            for b in range(klo, khi + 1):
                mask[b] = True
        for k in range(1, N // 2 + 1):
            if k * bin_hz < 40.0:
                continue
            if mask[k]:
                harm_p += power[k]
        tonal_p = sum(power[k] for k in range(1, N // 2 + 1) if k * bin_hz >= 40.0)
        other_p = max(0.0, tonal_p - harm_p)
        harmonic_ratio = harm_p / tonal_p if tonal_p > 0 else 0.0
        inharmonic_db = 10.0 * math.log10((other_p + EPS) / (harm_p + EPS))
        hnr_db = -inharmonic_db

        # Predicted foldback bins for harmonics k*f0 > fs/2 (excluding true harmonics).
        k40 = max(1, int(40.0 / bin_hz))
        alias_mask = [False] * (N // 2 + 1)
        for k in range(max_k + 1, min(max_k + 50, 120)):
            fh = k * f0
            folded = abs(fh - round(fh / sr) * sr)
            if 40.0 <= folded <= sr * 0.5 - 20.0:
                klo = max(k40, int(math.floor((folded - 2.5 * bin_hz) / bin_hz)))
                khi = min(N // 2, int(math.ceil((folded + 2.5 * bin_hz) / bin_hz)))
                for b in range(klo, khi + 1):
                    if not mask[b]:
                        alias_mask[b] = True
        if harm_p > 0 and any(alias_mask):
            alias_p = sum(power[b] for b in range(k40, N // 2 + 1) if alias_mask[b])
            alias_foldback_dbc = 10.0 * math.log10((alias_p + EPS) / (harm_p + EPS))

    # Sub-octave-aware HNR + expected-f0 & sub-f0 aliasing diagnostics
    sub_octave_db_vs_f0 = None
    hnr_excl_sub_db = None
    harmonic_ratio_excl_sub = None
    alias_foldback_expected_dbc = None
    sub_f0_alias_dbc = None
    if expected_note is not None and not silent and power2 is not None:
        f0_ref = pitch_hz if (pitch_hz and pitch_info["confident"]) else midi_to_hz(expected_note)
        half2 = N2 // 2
        harm_mask2 = [False] * (half2 + 1)
        max_k2 = int((sr * 0.5 - 20.0) / f0_ref)
        for k in range(1, min(max_k2, 80) + 1):
            fh = k * f0_ref
            # +-1.5 % (26 c) keeps real vibrato from counting as aliasing; the cap keeps 70 % of each harmonic gap visible
            tol = 3.0 * bin2 + max(0.003 * fh, min(0.015 * fh, 0.15 * f0_ref))
            b0 = max(1, int(math.floor((fh - tol) / bin2)))
            b1 = min(half2, int(math.ceil((fh + tol) / bin2)))
            for b in range(b0, b1 + 1):
                harm_mask2[b] = True
        sub_mask2 = [False] * (half2 + 1)
        for mult in (0.5, 1.5):
            fh = mult * f0_ref
            if 30.0 <= fh <= sr * 0.5 - 20.0:
                tol = 3.0 * bin2 + 0.004 * fh
                b0 = max(1, int(math.floor((fh - tol) / bin2)))
                b1 = min(half2, int(math.ceil((fh + tol) / bin2)))
                for b in range(b0, b1 + 1):
                    if not harm_mask2[b]:
                        sub_mask2[b] = True
        k40_2 = max(1, int(40.0 / bin2))
        harm_p2 = sum(power2[b] for b in range(k40_2, half2 + 1) if harm_mask2[b])
        sub_p2 = sum(power2[b] for b in range(k40_2, half2 + 1) if sub_mask2[b])
        tot_p2 = sum(power2[b] for b in range(k40_2, half2 + 1))
        if tot_p2 > 0.0:
            harmonic_ratio_excl_sub = (harm_p2 + sub_p2) / tot_p2
            non_harm_p2 = max(0.0, tot_p2 - harm_p2 - sub_p2)
            hnr_excl_sub_db = 10.0 * math.log10((harm_p2 + sub_p2 + EPS) / (non_harm_p2 + EPS))
        # Lobe-integrated sub-octave level relative to f0 (immune to bin scalloping)
        sub_hz = 0.5 * f0_ref
        if sub_hz >= 25.0:
            f0_tol = max(2.5 * bin2, 0.02 * f0_ref)
            f0_lo = max(1, int(math.floor((f0_ref - f0_tol) / bin2)))
            f0_hi = min(half2, int(math.ceil((f0_ref + f0_tol) / bin2)))
            f0_lobe_p = sum(power2[b] for b in range(f0_lo, f0_hi + 1))
            sub_tol = max(2.5 * bin2, 0.02 * sub_hz)
            s_b0 = max(1, int(math.floor((sub_hz - sub_tol) / bin2)))
            s_b1 = min(half2, int(math.ceil((sub_hz + sub_tol) / bin2)))
            sub_lobe_p = sum(power2[b] for b in range(s_b0, s_b1 + 1))
            if f0_lobe_p > 0.0:
                sub_octave_db_vs_f0 = 10.0 * math.log10((sub_lobe_p + EPS) / (f0_lobe_p + EPS))
        # Expected-f0 Nyquist foldback aliasing
        alias_mask2 = [False] * (half2 + 1)
        for k in range(max_k2 + 1, min(max_k2 + 60, 140)):
            fh = k * f0_ref
            folded = abs(fh - round(fh / sr) * sr)
            if 40.0 <= folded <= sr * 0.5 - 20.0:
                b0 = max(k40_2, int(math.floor((folded - 3.0 * bin2) / bin2)))
                b1 = min(half2, int(math.ceil((folded + 3.0 * bin2) / bin2)))
                for b in range(b0, b1 + 1):
                    if not harm_mask2[b] and not sub_mask2[b]:
                        alias_mask2[b] = True
        if harm_p2 > 0.0:
            alias_p2 = sum(power2[b] for b in range(k40_2, half2 + 1) if alias_mask2[b])
            alias_foldback_expected_dbc = 10.0 * math.log10((alias_p2 + EPS) / (harm_p2 + EPS))
            if f0_ref >= 500.0:
                hi_sub = min(half2, int(0.85 * f0_ref / bin2))
                spur_p = sum(power2[b] for b in range(k40_2, hi_sub + 1)
                             if not harm_mask2[b] and not sub_mask2[b])
                sub_f0_alias_dbc = 10.0 * math.log10((spur_p + EPS) / (harm_p2 + EPS))
    elif pitch_hz and pitch_info["confident"] and total_p > 0.0:
        # No expected_note supplied: compute sub-octave HNR & sub-f0 aliasing on N=8192 FFT
        f0_ref = pitch_hz
        half1 = N // 2
        sub_mask1 = [False] * (half1 + 1)
        for mult in (0.5, 1.5):
            fh = mult * f0_ref
            if 30.0 <= fh <= sr * 0.5 - 20.0:
                tol = 2.5 * bin_hz + 0.004 * fh
                b0 = max(1, int(math.floor((fh - tol) / bin_hz)))
                b1 = min(half1, int(math.ceil((fh + tol) / bin_hz)))
                for b in range(b0, b1 + 1):
                    if not mask[b]:
                        sub_mask1[b] = True
        k40_1 = max(1, int(40.0 / bin_hz))
        sub_p1 = sum(power[b] for b in range(k40_1, half1 + 1) if sub_mask1[b])
        if tonal_p > 0.0:
            harmonic_ratio_excl_sub = (harm_p + sub_p1) / tonal_p
            non_harm_p1 = max(0.0, tonal_p - harm_p - sub_p1)
            hnr_excl_sub_db = 10.0 * math.log10((harm_p + sub_p1 + EPS) / (non_harm_p1 + EPS))
        sub_hz = 0.5 * f0_ref
        if sub_hz >= 25.0:
            f0_tol = max(2.5 * bin_hz, 0.02 * f0_ref)
            f0_lo = max(1, int(math.floor((f0_ref - f0_tol) / bin_hz)))
            f0_hi = min(half1, int(math.ceil((f0_ref + f0_tol) / bin_hz)))
            f0_lobe_p = sum(power[b] for b in range(f0_lo, f0_hi + 1))
            sub_tol = max(2.5 * bin_hz, 0.02 * sub_hz)
            s_b0 = max(1, int(math.floor((sub_hz - sub_tol) / bin_hz)))
            s_b1 = min(half1, int(math.ceil((sub_hz + sub_tol) / bin_hz)))
            sub_lobe_p = sum(power[b] for b in range(s_b0, s_b1 + 1))
            if f0_lobe_p > 0.0:
                sub_octave_db_vs_f0 = 10.0 * math.log10((sub_lobe_p + EPS) / (f0_lobe_p + EPS))
        if f0_ref >= 500.0 and harm_p > 0.0:
            hi_sub = min(half1, int(0.85 * f0_ref / bin_hz))
            spur_p = sum(power[b] for b in range(k40_1, hi_sub + 1)
                         if not mask[b] and not sub_mask1[b])
            sub_f0_alias_dbc = 10.0 * math.log10((spur_p + EPS) / (harm_p + EPS))

    # ---- reverb tail analysis: RT60, decay smoothness, metallic/comb index ----
    tail_start_idx = int(round((gate_s + 0.15) * sr))
    rt60_s = None
    decay_mono = None
    decay_r2 = None
    max_bump_db = None
    tail_ac_peak = None
    tail_ac_lag_ms = None
    tail_ac_peak_hp300 = None
    tail_spec_p99_med_db = None
    tail_spec_p95_med_db = None
    tail_spec_p2m_db = None
    tail_ceps_z = None
    tail_ceps_quefrency_ms = None
    if n - tail_start_idx >= int(0.40 * sr):
        thop = int(0.020 * sr)
        t_env = []
        for i in range(tail_start_idx, n - thop + 1, thop):
            s2 = 0.0
            for j in range(i, i + thop):
                m = 0.5 * (left[j] + right[j]) / 32768.0
                s2 += m * m
            t_env.append(s2 / thop)
        if len(t_env) >= 8 and max(t_env) > 1e-10:
            edc = [0.0] * len(t_env)
            acc_e = 0.0
            for i in range(len(t_env) - 1, -1, -1):
                acc_e += t_env[i]
                edc[i] = acc_e
            e0 = edc[0]
            edc_db = [10.0 * math.log10(v / e0 + EPS) for v in edc]
            pts = [(i * 0.020, d) for i, d in enumerate(edc_db) if -25.0 <= d <= -5.0]
            if len(pts) < 4:
                pts = [(i * 0.020, d) for i, d in enumerate(edc_db) if -18.0 <= d <= -3.0]
            if len(pts) >= 4:
                xs = [pt[0] for pt in pts]
                ys = [pt[1] for pt in pts]
                mx = sum(xs) / len(xs)
                my = sum(ys) / len(ys)
                sxx = sum((x - mx) ** 2 for x in xs)
                sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
                if sxx > 0 and sxy < 0:
                    rt60_s = -60.0 / (sxy / sxx)

            raw_db = [10.0 * math.log10(v + EPS) for v in t_env]
            floor = max(-82.0, raw_db[0] - 50.0)
            active_db = []
            for i in range(len(raw_db)):
                lo = max(0, i - 1)
                hi = min(len(raw_db), i + 2)
                smv = sum(raw_db[lo:hi]) / (hi - lo)
                if smv >= floor:
                    active_db.append(smv)
                elif len(active_db) >= 6:
                    break
            if len(active_db) >= 6:
                drops = 0
                bumps = []
                for i in range(1, len(active_db)):
                    diff = active_db[i] - active_db[i - 1]
                    if diff <= 0.3:
                        drops += 1
                    bumps.append(diff)
                decay_mono = drops / (len(active_db) - 1)
                max_bump_db = max(bumps)
                xs = [i * 0.020 for i in range(len(active_db))]
                ys = active_db
                mx = sum(xs) / len(xs)
                my = sum(ys) / len(ys)
                sxx = sum((x - mx) ** 2 for x in xs)
                sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
                sst = sum((y - my) ** 2 for y in ys)
                if sxx > 0 and sst > 0:
                    sl = sxy / sxx
                    ic = my - sl * mx
                    ssr = sum((y - (ic + sl * x)) ** 2 for x, y in zip(xs, ys))
                    decay_r2 = 1.0 - ssr / sst

        Nt = 8192
        lat_st = min(n - Nt, max(tail_start_idx, int(round((gate_s + 0.35) * sr))))
        if lat_st >= tail_start_idx and lat_st + Nt <= n:
            tseg = [((left[lat_st + k] + right[lat_st + k]) * 0.5 / 32768.0) for k in range(Nt)]
            t_rms = math.sqrt(sum(x * x for x in tseg) / Nt)
            if t_rms < 10.0 ** (-70.0 / 20.0):
                lat_st = max(0, min(n - Nt, tail_start_idx))
                tseg = [((left[lat_st + k] + right[lat_st + k]) * 0.5 / 32768.0) for k in range(Nt)]
                t_rms = math.sqrt(sum(x * x for x in tseg) / Nt)
            if t_rms > 10.0 ** (-82.0 / 20.0):
                tm = sum(tseg) / Nt
                hwt = hann(Nt)
                tsp = [complex((tseg[k] - tm) * hwt[k], 0.0) for k in range(Nt)]
                fft(tsp)
                tpow = [c.real * c.real + c.imag * c.imag for c in tsp]
                tbin = sr / float(Nt)
                p_band = [tpow[k] for k in range(1, Nt // 2 + 1)
                          if 200.0 <= k * tbin <= 8000.0]
                if len(p_band) >= 20:
                    sb = sorted(p_band)
                    med_p = sb[len(sb) // 2] + 1e-20
                    p95_p = sb[int(0.95 * (len(sb) - 1))]
                    p99_p = sb[int(0.99 * (len(sb) - 1))]
                    mean_p = sum(p_band) / len(p_band) + 1e-20
                    max_p = sb[-1]
                    tail_spec_p99_med_db = 10.0 * math.log10((p99_p + 1e-20) / med_p)
                    tail_spec_p95_med_db = 10.0 * math.log10((p95_p + 1e-20) / med_p)
                    tail_spec_p2m_db = 10.0 * math.log10((max_p + 1e-20) / mean_p)
                ac_sp = [complex(p, 0.0) for p in tpow]
                fft(ac_sp, invert=True)
                r0_t = ac_sp[0].real
                lag_lo = int(0.002 * sr)
                lag_hi = min(Nt // 2 - 1, int(0.060 * sr))
                if r0_t > 1e-18:
                    best_ac = -1.0
                    best_lag = lag_lo
                    for l in range(lag_lo, lag_hi + 1):
                        v = abs(ac_sp[l].real) / r0_t
                        if v > best_ac:
                            best_ac = v
                            best_lag = l
                    tail_ac_peak = best_ac
                    tail_ac_lag_ms = best_lag * 1000.0 / sr
                ac_hp = [complex(tpow[k] if min(k, Nt - k) * tbin >= 300.0 else 0.0, 0.0)
                         for k in range(Nt)]
                fft(ac_hp, invert=True)
                r0_hp = ac_hp[0].real
                if r0_hp > 1e-18:
                    tail_ac_peak_hp300 = max(abs(ac_hp[l].real) / r0_hp
                                             for l in range(lag_lo, lag_hi + 1))
                log_sp = [complex(0.5 * math.log(p + 1e-18), 0.0) for p in tpow]
                fft(log_sp, invert=True)
                qmax = -1.0
                qlag = lag_lo
                qsum2 = 0.0
                qcnt = 0
                for l in range(lag_lo, lag_hi + 1):
                    v = abs(log_sp[l].real)
                    qsum2 += v * v
                    qcnt += 1
                    if v > qmax:
                        qmax = v
                        qlag = l
                if qcnt:
                    qrms = math.sqrt(qsum2 / qcnt)
                    tail_ceps_z = (qmax / qrms) if qrms > 1e-18 else 0.0
                    tail_ceps_quefrency_ms = qlag * 1000.0 / sr

    # Optional full reverb metrology: 4-band RT60, FFT ISO-3382 IACC, Abel-Huang NED
    rt60_125hz_s = None
    rt60_500hz_s = None
    rt60_2000hz_s = None
    rt60_8000hz_s = None
    rt60_hf_mid_ratio = None
    rt60_lf_mid_ratio = None
    iacc_early_0_80ms = None
    iacc_early_lag_ms = None
    iacc_late = None
    iacc_late_lag_ms = None
    iacc_late_mid_500_2k = None
    ned_100ms = None
    ned_500ms = None
    if full_reverb and not silent:
        lf = [left[i] * inv_fs for i in range(n)]
        rf = [right[i] * inv_fs for i in range(n)]
        mono = [0.5 * (lf[i] + rf[i]) for i in range(n)]

        tail_start_idx_ir = int(round((gate_s + 0.18) * sr))
        if n - tail_start_idx_ir >= int(0.20 * sr):
            pre = max(0, tail_start_idx_ir - 4096)
            mono_tail = mono[pre:]
            rel_start = tail_start_idx_ir - pre
            rt60_125hz_s = _schroeder_rt60(bandpass_octave(mono_tail, 125.0, sr), sr, rel_start)["rt60_t20_s"]
            rt60_500hz_s = _schroeder_rt60(bandpass_octave(mono_tail, 500.0, sr), sr, rel_start)["rt60_t20_s"]
            rt60_2000hz_s = _schroeder_rt60(bandpass_octave(mono_tail, 2000.0, sr), sr, rel_start)["rt60_t20_s"]
            rt60_8000hz_s = _schroeder_rt60(bandpass_octave(mono_tail, 8000.0, sr), sr, rel_start)["rt60_t20_s"]
            if rt60_500hz_s and rt60_500hz_s > 0.0:
                if rt60_8000hz_s is not None:
                    rt60_hf_mid_ratio = round(rt60_8000hz_s / rt60_500hz_s, 3)
                if rt60_125hz_s is not None:
                    rt60_lf_mid_ratio = round(rt60_125hz_s / rt60_500hz_s, 3)

        ie = compute_iacc(lf, rf, sr, 0.0, 0.080)
        iacc_early_0_80ms = ie["iacc"]
        iacc_early_lag_ms = ie["lag_ms"]

        if duration - (gate_s + 0.35) >= 0.15:
            late_lo, late_hi = gate_s + 0.35, min(duration - 0.05, gate_s + 1.80)
        elif duration - (gate_s + 0.08) >= 0.15:
            late_lo, late_hi = gate_s + 0.08, min(duration - 0.02, gate_s + 0.80)
        else:
            late_lo, late_hi = 0.080, min(duration - 0.01, 0.800)

        il = compute_iacc(lf, rf, sr, late_lo, late_hi)
        iacc_late = il["iacc"]
        iacc_late_lag_ms = il["lag_ms"]

        m_pre = max(0, int(round(late_lo * sr)) - 2048)
        m_end = min(n, int(round(late_hi * sr)) + 256)
        if m_end - m_pre > 256:
            hp500 = biquad_hp_coeffs(500.0, sr)
            lp2k = biquad_lp_coeffs(2000.0, sr)
            lf_mid = apply_biquad(apply_biquad(lf[m_pre:m_end], *hp500), *lp2k)
            rf_mid = apply_biquad(apply_biquad(rf[m_pre:m_end], *hp500), *lp2k)
            off_s = m_pre / float(sr)
            ilm = compute_iacc(lf_mid, rf_mid, sr, max(0.0, late_lo - off_s),
                               max(0.0, late_hi - off_s))
            iacc_late_mid_500_2k = ilm["iacc"]

        ned_100ms = _compute_ned(mono, sr, gate_s, 100.0)
        ned_500ms = _compute_ned(mono, sr, gate_s, 500.0)

    # ---- failures (hard defects) ----
    failures = []
    if silent:
        failures.append("audio is silent")
    if clip_samples > 240:
        failures.append(f"clipping: {clip_samples} full-scale frames > 240")
    if peak_dbfs > -0.05:
        failures.append(f"peak {peak_dbfs:.3f} dBFS exceeds -0.05 dBFS")
    if abs(dc_l) > 0.01 or abs(dc_r) > 0.01:
        failures.append(f"DC offset too high (L {dc_l:+.4f}, R {dc_r:+.4f})")
    if rms_dbfs < -50.0:
        failures.append(f"RMS {rms_dbfs:.2f} dBFS below -50 dBFS")

    return {
        "frames": n,
        "duration_s": round(duration, 4),
        "sample_rate": sr,
        "peak_dbfs": round(peak_dbfs, 3),
        "true_peak_dbtp": round(tp_dbtp, 3),
        "rms_dbfs": round(rms_dbfs, 3),
        "rms_l_dbfs": round(db(rms_l), 3),
        "rms_r_dbfs": round(db(rms_r), 3),
        "lufs_integrated": round(lufs_integrated, 3),
        "active_rms_dbfs": round(active_rms_dbfs, 3),
        "active_ratio": round(active_ratio, 4),
        "crest_db": round(crest_db, 2),
        "clip_samples": clip_samples,
        "silent_samples_ratio": round(silent_ratio, 4),
        "silent": bool(silent),
        "dc_l": round(dc_l, 6),
        "dc_r": round(dc_r, 6),
        "correlation": round(corr, 4),
        "low_corr_150hz": round(low_corr, 4),
        "low_corr_80hz": round(low_corr_80, 4),
        "low_side_mid_db_150hz": round(low_side_mid_db_150, 2),
        "low_mono_fold_db_150hz": round(low_mono_fold_db_150, 2),
        "low_energy_pct_150hz": round(low_energy_pct_150, 2),
        "side_mid_db": round(side_mid_db, 2),
        "width": round(width, 4),
        "mono_fold_db": round(mono_fold_db, 2),
        "short_term_rms": {
            "p95_dbfs": round(st_p95, 2),
            "median_dbfs": round(st_median, 2),
            "p5_dbfs": round(st_p5, 2),
        },
        "noise_floor_dbfs": round(noise_floor_db, 2),
        "tail_last50ms_dbfs": round(tail_rms_db, 2),
        "tail_last50ms_peak": int(tail_peak),
        "envelope": {
            "attack_ms_10_90": round(attack_ms, 1),
            "time_to_peak_ms": round(time_to_peak_ms, 1),
            "sustain_modulation_db": round(env_mod_db, 2),
            "gate_s": round(gate_s, 3),
            "release_slope_db_per_s": round(release_slope, 2) if release_slope is not None else None,
            "release_r2": round(release_r2, 3) if release_r2 is not None else None,
            "time_to_minus40db_ms": round(t40, 1) if t40 is not None else None,
        },
        "reverb_tail": {
            "rt60_s": round(rt60_s, 2) if rt60_s is not None else None,
            "decay_monotonicity": round(decay_mono, 3) if decay_mono is not None else None,
            "decay_r2": round(decay_r2, 3) if decay_r2 is not None else None,
            "max_bump_db": round(max_bump_db, 2) if max_bump_db is not None else None,
            "tail_ac_peak": round(tail_ac_peak, 3) if tail_ac_peak is not None else None,
            "tail_ac_lag_ms": round(tail_ac_lag_ms, 2) if tail_ac_lag_ms is not None else None,
            "tail_ac_peak_hp300": round(tail_ac_peak_hp300, 3) if tail_ac_peak_hp300 is not None else None,
            "tail_spec_p99_med_db": round(tail_spec_p99_med_db, 2) if tail_spec_p99_med_db is not None else None,
            "tail_spec_p95_med_db": round(tail_spec_p95_med_db, 2) if tail_spec_p95_med_db is not None else None,
            "tail_spec_p2m_db": round(tail_spec_p2m_db, 2) if tail_spec_p2m_db is not None else None,
            "tail_ceps_z": round(tail_ceps_z, 2) if tail_ceps_z is not None else None,
            "tail_ceps_quefrency_ms": round(tail_ceps_quefrency_ms, 2) if tail_ceps_quefrency_ms is not None else None,
            "rt60_125hz_s": rt60_125hz_s,
            "rt60_500hz_s": rt60_500hz_s,
            "rt60_2000hz_s": rt60_2000hz_s,
            "rt60_8000hz_s": rt60_8000hz_s,
            "rt60_hf_mid_ratio": rt60_hf_mid_ratio,
            "rt60_lf_mid_ratio": rt60_lf_mid_ratio,
            "iacc_early_0_80ms": iacc_early_0_80ms,
            "iacc_early_lag_ms": iacc_early_lag_ms,
            "iacc_late": iacc_late,
            "iacc_late_lag_ms": iacc_late_lag_ms,
            "iacc_late_mid_500_2k": iacc_late_mid_500_2k,
            "ned_100ms": ned_100ms,
            "ned_500ms": ned_500ms,
        },
        "clicks": {
            "max_sample_delta": int(max_delta),
            "max_step_db": round(max_step_db, 2),
            "max_d2_ratio": round(max_d2_ratio, 2),
            "gate_delta_ratio": round(gate_delta_ratio, 3) if gate_delta_ratio is not None else None,
            "gate_step_db": round(gate_step_db, 2) if gate_step_db is not None else None,
            "gate_d2_ratio": round(gate_d2_ratio, 2) if gate_d2_ratio is not None else None,
            "zipper_spike_count": int(zipper_spike_count),
            "local_zipper_spike_count": int(local_zipper_spike_count),
            "d2_rms_lsb": round(d2_rms_lsb, 2),
            "d2_rms_dbfs": round(d2_rms_dbfs, 2),
            "d2_p999_lsb": int(d2_p999_lsb),
            "block96_boundary_ratio": round(block96_boundary_ratio, 3),
        },
        "spectrum": {
            "centroid_hz": round(centroid_hz, 1),
            "rolloff_85_hz": round(rolloff_85_hz, 1),
            "rolloff_95_hz": round(rolloff_95_hz, 1),
            "tilt_db_oct": round(tilt_db_oct, 2) if tilt_db_oct is not None else None,
            "flatness": round(spectral_flatness, 4),
            "bands_db": {k: round(v, 2) for k, v in band_db.items()},
            "bands_pct": {k: round(v, 2) for k, v in bands_pct.items()},
            "harmonic_ratio": round(harmonic_ratio, 4) if harmonic_ratio is not None else None,
            "inharmonic_db": round(inharmonic_db, 2) if inharmonic_db is not None else None,
            "hnr_db": round(hnr_db, 2) if hnr_db is not None else None,
            "alias_foldback_dbc": round(alias_foldback_dbc, 2) if alias_foldback_dbc is not None else None,
            "sub_octave_db_vs_f0": round(sub_octave_db_vs_f0, 2) if sub_octave_db_vs_f0 is not None else None,
            "hnr_excl_sub_db": round(hnr_excl_sub_db, 2) if hnr_excl_sub_db is not None else None,
            "harmonic_ratio_excl_sub": round(harmonic_ratio_excl_sub, 4) if harmonic_ratio_excl_sub is not None else None,
            "alias_foldback_expected_dbc": round(alias_foldback_expected_dbc, 2) if alias_foldback_expected_dbc is not None else None,
            "sub_f0_alias_dbc": round(sub_f0_alias_dbc, 2) if sub_f0_alias_dbc is not None else None,
        },
        "pitch": pitch_info,
        "failures": failures,
    }


def analyze_file(path: str, gate_ms: float | None = None,
                 expected_note: float | None = None,
                 full_reverb: bool = False,
                 strum_end_ms: float = 0.0) -> dict:
    try:
        left, right, sr, nch, issues = load_wav(path)
    except Exception as exc:  # noqa: BLE001
        return {"file": path, "failures": [f"could not read WAV: {exc}"]}
    gate_s = gate_ms / 1000.0 if gate_ms is not None else None
    res = analyze_samples(left, right, sr, gate_s, expected_note,
                          full_reverb=full_reverb, strum_end_ms=strum_end_ms)
    res["file"] = path
    res["file_bytes"] = os.path.getsize(path)
    res["format_issues"] = issues
    if issues:
        res["failures"] = list(dict.fromkeys(issues + res.get("failures", [])))
    return res


def compute_velocity_bloom(r_soft: dict, r_loud: dict) -> dict:
    """Compare soft vs loud renders (e.g. vel=45 vs vel=120) for expressive dynamic & timbral bloom."""
    c_soft = r_soft["spectrum"]["centroid_hz"]
    c_loud = r_loud["spectrum"]["centroid_hz"]
    bp_soft = r_soft["spectrum"].get("bands_pct", {})
    bp_loud = r_loud["spectrum"].get("bands_pct", {})
    hf_soft_pct = bp_soft.get("highmid", 0.0) + bp_soft.get("air", 0.0)
    hf_loud_pct = bp_loud.get("highmid", 0.0) + bp_loud.get("air", 0.0)
    hf_soft_db = r_soft["rms_dbfs"] + 10.0 * math.log10(max(hf_soft_pct / 100.0, 1e-8))
    hf_loud_db = r_loud["rms_dbfs"] + 10.0 * math.log10(max(hf_loud_pct / 100.0, 1e-8))
    return {
        "delta_rms_db": round(r_loud["rms_dbfs"] - r_soft["rms_dbfs"], 2),
        "delta_lufs": round(r_loud.get("lufs_integrated", r_loud["rms_dbfs"])
                            - r_soft.get("lufs_integrated", r_soft["rms_dbfs"]), 2),
        "delta_peak_db": round(r_loud["peak_dbfs"] - r_soft["peak_dbfs"], 2),
        "soft_centroid_hz": round(c_soft, 1),
        "loud_centroid_hz": round(c_loud, 1),
        "delta_centroid_hz": round(c_loud - c_soft, 1),
        "centroid_ratio": round(c_loud / c_soft, 3) if c_soft > 1.0 else None,
        "delta_centroid_octaves": round(math.log2(c_loud / c_soft), 3) if (c_soft > 1.0 and c_loud > 1.0) else None,
        "delta_hf_gt2k_db": round(hf_loud_db - hf_soft_db, 2),
        "delta_attack_ms": round(r_loud["envelope"]["attack_ms_10_90"]
                                 - r_soft["envelope"]["attack_ms_10_90"], 1),
    }


# ---------------------------------------------------------------------------
# text rendering
# ---------------------------------------------------------------------------
def format_report(r: dict) -> str:
    if "rms_dbfs" not in r:
        return f"FAIL  {r.get('file', '?')}: {'; '.join(r.get('failures', ['unreadable']))}"
    e = r["envelope"]
    c = r["clicks"]
    s = r["spectrum"]
    p = r["pitch"]
    rt = r.get("reverb_tail", {})
    lines = []
    status = "PASS" if not r["failures"] else "FAIL"
    lufs_v = r.get("lufs_integrated")
    lufs_txt = f"  lufs {lufs_v:.1f} LUFS" if (lufs_v is not None and lufs_v > -900.0) else ""
    lines.append(f"{status}  {os.path.basename(r['file'])}  {r['duration_s']:.2f}s  "
                 f"peak {r['peak_dbfs']:.2f} dBFS ({r.get('true_peak_dbtp', r['peak_dbfs']):.2f} dBTP)  "
                 f"rms {r['rms_dbfs']:.2f} dBFS  crest {r['crest_db']:.1f} dB{lufs_txt}")
    lines.append(f"  stereo: corr {r['correlation']:+.3f} lo<150 {r.get('low_corr_150hz', 0):+.3f} "
                 f"lo<80 {r.get('low_corr_80hz', 0):+.3f} loE {r.get('low_energy_pct_150hz', 0):.1f}% "
                 f"S/M {r.get('side_mid_db', 0):+.1f} dB width {r['width']:.2f} "
                 f"mono-fold {r['mono_fold_db']:+.1f} dB  DC L {r['dc_l']:+.5f} R {r['dc_r']:+.5f}")
    lines.append(f"  dynamics: short-term p95/med/p5 "
                 f"{r['short_term_rms']['p95_dbfs']:.1f}/{r['short_term_rms']['median_dbfs']:.1f}/"
                 f"{r['short_term_rms']['p5_dbfs']:.1f} dBFS  active {r.get('active_rms_dbfs', r['rms_dbfs']):.1f} dBFS  "
                 f"noise floor {r['noise_floor_dbfs']:.1f} dBFS  "
                 f"sustain mod {e['sustain_modulation_db']:.2f} dB")
    pitch_txt = "-"
    if p.get("hz"):
        pitch_txt = f"{p['hz']:.2f} Hz ({p.get('nearest_note', '?')} {p.get('cents_from_nearest', 0):+.1f} c), conf {p['confidence']:.2f}"
        if "cents_error" in p:
            pitch_txt += f", error {p['cents_error']:+.2f} c vs note {p['expected_note']}"
    sub_txt = ""
    if s.get("hnr_excl_sub_db") is not None:
        sub_txt += f"  hnrXsub {s['hnr_excl_sub_db']:.1f} dB"
    if s.get("sub_f0_alias_dbc") is not None:
        sub_txt += f"  subF0 {s['sub_f0_alias_dbc']:.1f} dBc"
    lines.append(f"  spectrum: centroid {s['centroid_hz']:.0f} Hz  r95 {s.get('rolloff_95_hz', 0):.0f} Hz  "
                 f"tilt {s['tilt_db_oct'] if s.get('tilt_db_oct') is not None else '-'} dB/oct  "
                 f"flatness {s['flatness']:.3f}  "
                 f"harmonic {s['harmonic_ratio'] if s['harmonic_ratio'] is not None else '-'}  "
                 f"inharmonic {s['inharmonic_db'] if s['inharmonic_db'] is not None else '-'} dB  "
                 f"alias {s['alias_foldback_dbc'] if s.get('alias_foldback_dbc') is not None else '-'} dBc{sub_txt}")
    lines.append(f"  bands dB: " + " ".join(f"{k} {v:.0f}" for k, v in s["bands_db"].items()))
    lines.append(f"  pitch: {pitch_txt}")
    lines.append(f"  envelope: attack10-90 {e['attack_ms_10_90']:.0f} ms  peak {e['time_to_peak_ms']:.0f} ms  "
                 f"release {e['release_slope_db_per_s'] if e['release_slope_db_per_s'] is not None else '-'} dB/s  "
                 f"R2 {e['release_r2'] if e['release_r2'] is not None else '-'}  "
                 f"t-40dB {e['time_to_minus40db_ms'] if e['time_to_minus40db_ms'] is not None else '-'} ms")
    lines.append(f"  reverb: rt60 {rt.get('rt60_s') if rt.get('rt60_s') is not None else '-'} s  "
                 f"mono {rt.get('decay_monotonicity') if rt.get('decay_monotonicity') is not None else '-'}  "
                 f"ac {rt.get('tail_ac_peak') if rt.get('tail_ac_peak') is not None else '-'}  "
                 f"p99/med {rt.get('tail_spec_p99_med_db') if rt.get('tail_spec_p99_med_db') is not None else '-'} dB  "
                 f"p2m {rt.get('tail_spec_p2m_db') if rt.get('tail_spec_p2m_db') is not None else '-'} dB  "
                 f"cepsZ {rt.get('tail_ceps_z') if rt.get('tail_ceps_z') is not None else '-'}")
    if any(rt.get(k) is not None for k in ("rt60_500hz_s", "iacc_late", "ned_500ms")):
        lines.append(
            f"  reverb4b: rt60(125/500/2k/8k) "
            f"{rt.get('rt60_125hz_s') or '-'}/{rt.get('rt60_500hz_s') or '-'}/"
            f"{rt.get('rt60_2000hz_s') or '-'}/{rt.get('rt60_8000hz_s') or '-'} s  "
            f"8k/500 {rt.get('rt60_hf_mid_ratio') if rt.get('rt60_hf_mid_ratio') is not None else '-'}  "
            f"IACC E/L/Lm {rt.get('iacc_early_0_80ms') if rt.get('iacc_early_0_80ms') is not None else '-'}/"
            f"{rt.get('iacc_late') if rt.get('iacc_late') is not None else '-'}/"
            f"{rt.get('iacc_late_mid_500_2k') if rt.get('iacc_late_mid_500_2k') is not None else '-'}  "
            f"NED 100/500 {rt.get('ned_100ms') if rt.get('ned_100ms') is not None else '-'}/"
            f"{rt.get('ned_500ms') if rt.get('ned_500ms') is not None else '-'}")
    lines.append(f"  clicks: gate_delta_ratio {c['gate_delta_ratio']}  gate_step {c['gate_step_db']} dB  "
                 f"max_step {c['max_step_db']} dB  max_d2_ratio {c['max_d2_ratio']}  "
                 f"zipper {c.get('zipper_spike_count', 0)}  locZip {c.get('local_zipper_spike_count', 0)}  "
                 f"blk96 {c.get('block96_boundary_ratio', 1.0):.2f}  tail50ms {r['tail_last50ms_dbfs']:.1f} dBFS")
    for f in r["failures"]:
        lines.append(f"  FAIL  {f}")
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# built-in selftest
# ---------------------------------------------------------------------------
def write_test_wav(path: str, left, right, sr: int = FS) -> None:
    data = array.array("h", [0] * (2 * len(left)))
    for i, (l, r) in enumerate(zip(left, right)):
        data[2 * i] = max(-32768, min(32767, int(round(l))))
        data[2 * i + 1] = max(-32768, min(32767, int(round(r))))
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())


def selftest() -> int:
    fails = 0
    passed = 0

    def check(name: str, cond: bool, detail: str = "") -> None:
        nonlocal fails, passed
        if cond:
            passed += 1
            print(f"PASS  {name}" + (f"  [{detail}]" if detail else ""))
        else:
            fails += 1
            print(f"FAIL  {name}" + (f"  [{detail}]" if detail else ""))

    with tempfile.TemporaryDirectory(prefix="celluloid_qlab_") as td:
        td = Path(td)
        n = int(1.5 * FS)
        amp = 0.5 * 32767.0

        # 1. clean 440 Hz stereo tone
        L = []
        R = []
        for i in range(n):
            v = amp * math.sin(2.0 * math.pi * 440.0 * i / FS)
            L.append(v)
            R.append(v)
        p = str(td / "clean.wav")
        write_test_wav(p, L, R)
        r = analyze_file(p)
        r_clean = r
        cents = r["pitch"].get("cents_error") if "cents_error" in r["pitch"] else None
        hz = r["pitch"]["hz"]
        check("clean tone detected as non-silent", not r["silent"] and not r["failures"])
        check("clean tone pitch ~440 Hz", hz is not None and abs(hz - 440.0) < 0.5,
              f"{hz} Hz")
        check("clean tone harmonic ratio > 0.9", (r["spectrum"]["harmonic_ratio"] or 0) > 0.9,
              str(r["spectrum"]["harmonic_ratio"]))
        check("mono-identical tone is correlated", r["correlation"] > 0.99,
              f"corr {r['correlation']}")
        check("clean tone gate is smooth", (r["clicks"]["gate_delta_ratio"] or 0) < 1.5,
              f"ratio {r['clicks']['gate_delta_ratio']}")

        # 2. clipped tone
        Lc = []
        Rc = []
        for i in range(n):
            v = 3.2 * amp * math.sin(2.0 * math.pi * 440.0 * i / FS)
            v = max(-32768.0, min(32767.0, v))
            Lc.append(v)
            Rc.append(v)
        p = str(td / "clipped.wav")
        write_test_wav(p, Lc, Rc)
        r = analyze_file(p)
        check("clipped tone detected", r["clip_samples"] > 1000 and
              any("clipping" in f for f in r["failures"]), f"{r['clip_samples']} clips")

        # 3. hard cut click at 70%
        Ll = []
        Rl = []
        cut = int(0.70 * n)
        for i in range(n):
            v = (0.4 * 32767.0 * math.cos(2.0 * math.pi * 440.0 * i / FS)) if i < cut else 0.0
            Ll.append(v)
            Rl.append(v)
        p = str(td / "click.wav")
        write_test_wav(p, Ll, Rl)
        r = analyze_file(p, gate_ms=1050.0)
        ratio = r["clicks"]["gate_delta_ratio"] or 0.0
        check("hard gate cut detected as click", ratio > 5.0, f"gate_delta_ratio {ratio:.2f}")

        # 4. smooth exponential release is NOT a click
        Ls = []
        Rs = []
        for i in range(n):
            if i < cut:
                env = 1.0
            else:
                env = math.exp(-(i - cut) / (0.08 * FS))
            v = 0.4 * 32767.0 * env * math.cos(2.0 * math.pi * 440.0 * i / FS)
            Ls.append(v)
            Rs.append(v)
        p = str(td / "smooth.wav")
        write_test_wav(p, Ls, Rs)
        r = analyze_file(p, gate_ms=1050.0)
        ratio = r["clicks"]["gate_delta_ratio"] or 0.0
        check("smooth release not flagged as click", ratio < 2.0, f"gate_delta_ratio {ratio:.2f}")
        check("smooth release decay slope negative", (r["envelope"]["release_slope_db_per_s"] or 0) < -10,
              str(r["envelope"]["release_slope_db_per_s"]))

        # 5. stereo decorrelation
        Ld = []
        Rd = []
        for i in range(n):
            s1 = math.sin(2.0 * math.pi * 440.0 * i / FS)
            s2 = math.sin(2.0 * math.pi * 440.0 * i / FS + 0.8) + 0.2 * math.sin(2.0 * math.pi * 1230.0 * i / FS)
            Ld.append(0.4 * 32767.0 * s1)
            Rd.append(0.4 * 32767.0 * s2)
        p = str(td / "stereo.wav")
        write_test_wav(p, Ld, Rd)
        r = analyze_file(p)
        check("decorrelated stereo has low correlation", r["correlation"] < 0.9,
              f"corr {r['correlation']}")

        # 6. DC offset
        Ldc = [0.4 * 32767.0 * math.sin(2.0 * math.pi * 440.0 * i / FS) + 0.08 * 32767.0 for i in range(n)]
        Rdc = list(Ldc)
        p = str(td / "dc.wav")
        write_test_wav(p, Ldc, Rdc)
        r = analyze_file(p)
        check("DC offset detected", any("DC offset" in f for f in r["failures"]),
              f"dc {r['dc_l']:+.4f}")

        # 7. noisy / aliased material: naive 7 kHz saw + noise
        Ln = []
        Rn = []
        seed = 12345
        for i in range(n):
            ph = (7000.0 * i / FS) % 1.0
            saw = 2.0 * ph - 1.0
            seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF
            noise = ((seed >> 16) / 32767.5 - 1.0) * 0.5
            v = 0.35 * 32767.0 * (0.7 * saw + noise)
            Ln.append(v)
            Rn.append(v)
        p = str(td / "aliased.wav")
        write_test_wav(p, Ln, Rn)
        r = analyze_file(p)
        flat = r["spectrum"]["flatness"]
        check("noisy/aliased material has higher spectral flatness", flat > 0.05, f"flatness {flat:.4f}")
        check("noisy/aliased material has less harmonic purity",
              (r["spectrum"]["harmonic_ratio"] or 0) < 0.8, str(r["spectrum"]["harmonic_ratio"]))

        # 8. silent file
        p = str(td / "silent.wav")
        write_test_wav(p, [0] * n, [0] * n)
        r = analyze_file(p)
        check("silent file detected", r["silent"] and any("silent" in f for f in r["failures"]))

        # 9. intersample true peak (+3.01 dBTP above sample peak on fs/4 @ pi/4)
        Ltp = [0.70 * 32767.0 * math.sin(2.0 * math.pi * (FS / 4.0) * i / FS + math.pi / 4.0)
               for i in range(n)]
        p = str(td / "isp.wav")
        write_test_wav(p, Ltp, Ltp)
        r = analyze_file(p)
        tp_gain = r["true_peak_dbtp"] - r["peak_dbfs"]
        check("4x true peak detects intersample overshoot", tp_gain > 2.5,
              f"peak {r['peak_dbfs']:.2f} dBFS, tp {r['true_peak_dbtp']:.2f} dBTP (+{tp_gain:.2f} dB)")

        # 10. inverted bass (<150 Hz out of phase)
        Llo = [0.4 * 32767.0 * math.sin(2.0 * math.pi * 80.0 * i / FS) for i in range(n)]
        Rlo = [-x for x in Llo]
        p = str(td / "bass_phase.wav")
        write_test_wav(p, Llo, Rlo)
        r = analyze_file(p)
        check("out-of-phase bass detected by low_corr_150hz", r["low_corr_150hz"] < -0.9,
              f"lo<150 {r['low_corr_150hz']:+.3f}")

        # 11. mid-sustain zipper/click glitch
        Lzip = [0.4 * 32767.0 * math.sin(2.0 * math.pi * 440.0 * i / FS) for i in range(n)]
        Lzip[int(0.35 * n)] += 0.35 * 32767.0
        p = str(td / "zipper.wav")
        write_test_wav(p, Lzip, Lzip)
        r = analyze_file(p)
        check("mid-sustain zipper/click detected", r["clicks"]["zipper_spike_count"] >= 1,
              f"zipper {r['clicks']['zipper_spike_count']}")

        # 12. high-note naive saw vs bandlimited additive saw aliasing proxy (MIDI 96 = 2093 Hz)
        f96 = midi_to_hz(96)
        L_naive = [0.35 * 32767.0 * (2.0 * ((f96 * i / FS) % 1.0) - 1.0) for i in range(n)]
        max_h = int((FS * 0.5 - 50.0) / f96)
        L_bl = [0.0] * n
        for i in range(n):
            ph = 2.0 * math.pi * f96 * i / FS
            acc = 0.0
            for h in range(1, max_h + 1):
                acc += math.sin(h * ph) / h
            L_bl[i] = 0.35 * 32767.0 * (2.0 / math.pi) * acc
        p1 = str(td / "saw96_naive.wav")
        p2 = str(td / "saw96_bl.wav")
        write_test_wav(p1, L_naive, L_naive)
        write_test_wav(p2, L_bl, L_bl)
        r_nv = analyze_file(p1, expected_note=96)
        r_bl = analyze_file(p2, expected_note=96)
        a_nv = r_nv["spectrum"]["alias_foldback_dbc"]
        a_bl = r_bl["spectrum"]["alias_foldback_dbc"]
        check("naive high saw aliases worse than bandlimited saw",
              a_nv is not None and a_bl is not None and a_nv > a_bl + 20.0,
              f"naive {a_nv} dBc vs bl {a_bl} dBc")

        # 13. metallic 11 ms comb tail vs diffuse exponential noise tail
        n_tail = int(2.5 * FS)
        gate_t = int(0.5 * FS)
        comb_d = int(0.011 * FS)
        L_comb = [0.0] * n_tail
        L_diff = [0.0] * n_tail
        seed = 424242
        for i in range(n_tail):
            seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF
            noise = (seed >> 16) / 32767.5 - 1.0
            if i < gate_t:
                L_comb[i] = 0.35 * 32767.0 * math.sin(2.0 * math.pi * 440.0 * i / FS)
                L_diff[i] = L_comb[i]
            else:
                dt = (i - gate_t) / float(FS)
                env_t = math.exp(-dt / 0.65)
                if i < gate_t + comb_d:
                    L_comb[i] = 0.3 * 32767.0 * noise
                else:
                    L_comb[i] = 0.96 * L_comb[i - comb_d]
                L_diff[i] = 0.3 * 32767.0 * env_t * noise
        pc = str(td / "comb_tail.wav")
        pd = str(td / "diff_tail.wav")
        write_test_wav(pc, L_comb, L_comb)
        write_test_wav(pd, L_diff, L_diff)
        rc = analyze_file(pc, gate_ms=500.0)
        rd = analyze_file(pd, gate_ms=500.0)
        ac_c = rc["reverb_tail"]["tail_ac_peak"] or 0.0
        ac_d = rd["reverb_tail"]["tail_ac_peak"] or 1.0
        check("metallic comb tail flagged vs diffuse tail",
              ac_c > 0.7 and ac_c > ac_d + 0.4,
              f"comb ac {ac_c:.3f} vs diff ac {ac_d:.3f}")
        mono_d = rd["reverb_tail"]["decay_monotonicity"] or 0.0
        check("smooth decaying tail has high monotonicity", mono_d >= 0.85,
              f"mono {mono_d:.3f}")

        # 21. BS.1770-4 K-weighted LUFS calibration (1 kHz @ -20 dBFS peak = -20.00 LUFS,
        #     and K-weighting boosts 4 kHz > 3 LU above 100 Hz)
        n_lufs = int(1.2 * FS)
        amp_20 = 0.1 * 32768.0
        s_1k = [amp_20 * math.sin(2.0 * math.pi * 1000.0 * i / FS) for i in range(n_lufs)]
        s_4k = [amp_20 * math.sin(2.0 * math.pi * 4000.0 * i / FS) for i in range(n_lufs)]
        s_100 = [amp_20 * math.sin(2.0 * math.pi * 100.0 * i / FS) for i in range(n_lufs)]
        p_1k = str(td / "lufs_1k.wav")
        p_4k = str(td / "lufs_4k.wav")
        p_100 = str(td / "lufs_100.wav")
        write_test_wav(p_1k, s_1k, s_1k)
        write_test_wav(p_4k, s_4k, s_4k)
        write_test_wav(p_100, s_100, s_100)
        lufs_1k = analyze_file(p_1k)["lufs_integrated"]
        lufs_4k = analyze_file(p_4k)["lufs_integrated"]
        lufs_100 = analyze_file(p_100)["lufs_integrated"]
        check("BS.1770-4 K-weighted LUFS calibration",
              abs(lufs_1k - (-20.00)) < 0.25 and (lufs_4k - lufs_100) > 3.0,
              f"1k={lufs_1k:.2f} LUFS, 4k-100={lufs_4k - lufs_100:+.2f} LU")

        # 22. 4-band RT60 accuracy & HF damping
        rng = random.Random(202601)
        n_rt = int(2.5 * FS)
        tau_2s = 2.0 / math.log(1000.0)
        tau_hf = 0.7 / math.log(1000.0)
        g_raw = [rng.gauss(0.0, 1.0) for _ in range(n_rt)]
        L_rt = [0.0] * n_rt
        for i in range(n_rt):
            env = math.exp(-(i / float(FS)) / tau_2s)
            v = (0.4 * 32767.0) if i < 24 else (0.14 * 32767.0 * env * g_raw[i])
            L_rt[i] = max(-30000.0, min(30000.0, v))
        lp_c = biquad_lp_coeffs(1500.0, FS)
        hp_c = biquad_hp_coeffs(3000.0, FS)
        g_lp = apply_biquad(apply_biquad(apply_biquad(g_raw, *lp_c), *lp_c), *lp_c)
        g_hp = apply_biquad(apply_biquad(g_raw, *hp_c), *hp_c)
        L_damp = [0.0] * n_rt
        for i in range(n_rt):
            t = i / float(FS)
            v = (0.4 * 32767.0) if i < 24 else (
                0.14 * 32767.0 * (math.exp(-t / tau_2s) * g_lp[i] + math.exp(-t / tau_hf) * g_hp[i]))
            L_damp[i] = max(-30000.0, min(30000.0, v))
        p_rt = str(td / "rt60_2s.wav")
        p_dp = str(td / "rt60_damped.wav")
        write_test_wav(p_rt, L_rt, L_rt)
        write_test_wav(p_dp, L_damp, L_damp)
        r_rt = analyze_file(p_rt, gate_ms=15.0, full_reverb=True)
        r_dp = analyze_file(p_dp, gate_ms=15.0, full_reverb=True)
        rt_bb = r_rt["reverb_tail"]["rt60_s"]
        rt_500 = r_rt["reverb_tail"]["rt60_500hz_s"]
        hf_rat = r_dp["reverb_tail"]["rt60_hf_mid_ratio"]
        check("4-band RT60 accuracy & HF damping",
              rt_bb is not None and 1.65 <= rt_bb <= 2.35
              and rt_500 is not None and 1.65 <= rt_500 <= 2.35
              and hf_rat is not None and hf_rat < 0.75,
              f"bb={rt_bb}s 500Hz={rt_500}s damped_8k/500={hf_rat}")

        # 23. ISO 3382-1 Stereo IACC discrimination (mono, 0.5 ms delay, independent L/R)
        n_ia = int(2.0 * FS)
        ia_l = [max(-30000.0, min(30000.0, 0.14 * 32767.0 * rng.gauss(0.0, 1.0)))
                for _ in range(n_ia)]
        d_24 = int(round(0.0005 * FS))  # 24 samples = 0.500 ms
        ia_r_del = [0.0] * d_24 + ia_l[:-d_24]
        ia_r_ind = [max(-30000.0, min(30000.0, 0.14 * 32767.0 * rng.gauss(0.0, 1.0)))
                    for _ in range(n_ia)]
        p_ia_m = str(td / "iacc_mono.wav")
        p_ia_d = str(td / "iacc_delay.wav")
        p_ia_i = str(td / "iacc_indep.wav")
        write_test_wav(p_ia_m, ia_l, ia_l)
        write_test_wav(p_ia_d, ia_l, ia_r_del)
        write_test_wav(p_ia_i, ia_l, ia_r_ind)
        r_im = analyze_file(p_ia_m, gate_ms=15.0, full_reverb=True)["reverb_tail"]
        r_id = analyze_file(p_ia_d, gate_ms=15.0, full_reverb=True)["reverb_tail"]
        r_ii = analyze_file(p_ia_i, gate_ms=15.0, full_reverb=True)["reverb_tail"]
        check("ISO 3382-1 stereo IACC discrimination",
              (r_im["iacc_late"] or 0.0) > 0.95
              and (r_id["iacc_late"] or 0.0) > 0.90
              and r_id["iacc_late_lag_ms"] is not None
              and abs(r_id["iacc_late_lag_ms"] - 0.5) < 0.08
              and (r_ii["iacc_late"] if r_ii["iacc_late"] is not None else 1.0) < 0.15,
              f"mono={r_im['iacc_late']} del={r_id['iacc_late']}@{r_id['iacc_late_lag_ms']}ms indep={r_ii['iacc_late']}")

        # 24. 96-frame control-rate zipper detector
        L_blk = []
        for i in range(n):
            step_g = 1.0 + 0.02 * ((i // 96) & 1)
            L_blk.append(0.45 * 32767.0 * step_g * math.sin(2.0 * math.pi * 440.0 * i / FS))
        p_blk = str(td / "blk96_step.wav")
        write_test_wav(p_blk, L_blk, L_blk)
        r_blk = analyze_file(p_blk)
        blk_step = r_blk["clicks"]["block96_boundary_ratio"]
        blk_clean = r_clean["clicks"]["block96_boundary_ratio"]
        check("96-frame control-rate zipper detector",
              blk_step > 2.5 and blk_clean < 1.25,
              f"stepped={blk_step:.2f} vs clean={blk_clean:.2f}")

        # 25. Local zipper spike immunity (smooth decaying transient) + sensitivity (impulse)
        L_tr = []
        for i in range(n):
            t = i / float(FS)
            env_tr = math.exp(-t / 0.050)
            sig = (0.5 * math.sin(2.0 * math.pi * 800.0 * t)
                   + 0.35 * math.sin(2.0 * math.pi * 2400.0 * t)
                   + 0.25 * math.sin(2.0 * math.pi * 5600.0 * t))
            L_tr.append(0.45 * 32767.0 * (0.08 + 0.92 * env_tr) * sig)
        L_tr_g = list(L_tr)
        L_tr_g[int(0.60 * FS)] += 0.35 * 32767.0
        p_tr = str(td / "loczip_clean.wav")
        p_trg = str(td / "loczip_glitch.wav")
        write_test_wav(p_tr, L_tr, L_tr)
        write_test_wav(p_trg, L_tr_g, L_tr_g)
        loc_clean = analyze_file(p_tr, gate_ms=1050.0)["clicks"]["local_zipper_spike_count"]
        loc_glitch = analyze_file(p_trg, gate_ms=1050.0)["clicks"]["local_zipper_spike_count"]
        check("local zipper spike immunity + sensitivity",
              loc_clean == 0 and loc_glitch >= 1,
              f"decay_clean={loc_clean} glitch={loc_glitch}")

        # 26. Cepstral metallic ringing detector (reuses comb_tail.wav vs diff_tail.wav)
        cz_c = rc["reverb_tail"]["tail_ceps_z"] or 0.0
        cq_c = rc["reverb_tail"]["tail_ceps_quefrency_ms"]
        cz_d = rd["reverb_tail"]["tail_ceps_z"] or 99.0
        check("cepstral metallic ringing detector",
              cz_c > 8.0 and cq_c is not None and abs(cq_c - 11.0) < 0.5 and cz_d < 5.5,
              f"comb cepsZ={cz_c:.2f}@{cq_c}ms vs diff cepsZ={cz_d:.2f}")

        # 27. Sub-octave-aware HNR (261.63 Hz + -2 dB sub-octave 130.81 Hz)
        f60 = midi_to_hz(60)
        sub_amp = 10.0 ** (-2.0 / 20.0)
        L_sub = [0.25 * 32767.0 * (math.sin(2.0 * math.pi * f60 * i / FS)
                                   + sub_amp * math.sin(2.0 * math.pi * (0.5 * f60) * i / FS))
                 for i in range(n)]
        p_sub = str(td / "sub_octave.wav")
        write_test_wav(p_sub, L_sub, L_sub)
        r_sub = analyze_file(p_sub, expected_note=60)
        hr_strict = r_sub["spectrum"]["harmonic_ratio"]
        hnr_xsub = r_sub["spectrum"]["hnr_excl_sub_db"]
        sub_db = r_sub["spectrum"]["sub_octave_db_vs_f0"]
        check("sub-octave-aware HNR",
              hr_strict is not None and hr_strict < 0.70
              and hnr_xsub is not None and hnr_xsub > 25.0
              and sub_db is not None and abs(sub_db - (-2.0)) < 1.0,
              f"strict_hr={hr_strict} hnrXsub={hnr_xsub} dB sub={sub_db} dB")

        # 28. Sub-f0 aliasing (reuses saw96_naive/bl) & Abel-Huang Normalized Echo Density
        sf0_nv = r_nv["spectrum"]["sub_f0_alias_dbc"]
        sf0_bl = r_bl["spectrum"]["sub_f0_alias_dbc"]
        n_sp = int(1.5 * FS)
        L_sp = [0.0] * n_sp
        step_30ms = int(round(0.030 * FS))
        start_sp = int(round((0.015 + 0.017) * FS))  # lands at gate+107ms and gate+497ms
        for idx in range(start_sp, n_sp, step_30ms):
            L_sp[idx] = 0.6 * 32767.0
        p_sp = str(td / "sparse_clicks.wav")
        write_test_wav(p_sp, L_sp, L_sp)
        r_sp = analyze_file(p_sp, gate_ms=15.0, full_reverb=True)
        sparse_ned = r_sp["reverb_tail"]["ned_500ms"]
        gauss_ned = r_rt["reverb_tail"]["ned_500ms"]
        check("sub-f0 aliasing & Abel-Huang echo density",
              sf0_nv is not None and sf0_bl is not None and sf0_nv > sf0_bl + 25.0
              and sparse_ned is not None and sparse_ned < 0.45
              and gauss_ned is not None and 0.85 <= gauss_ned <= 1.15,
              f"subF0 nv={sf0_nv} vs bl={sf0_bl} dBc; NED sparse={sparse_ned} gauss={gauss_ned}")

    print(f"\nSELFTEST  PASS={passed}  FAIL={fails}")
    return 0 if fails == 0 else 1


# ---------------------------------------------------------------------------
# sweep mode
# ---------------------------------------------------------------------------
DEFAULT_SWEEP = [0, 173, 373, 512, 589, 741, 888, 1029, 1069, 1290, 1479,
                 1578, 1599, 1869, 1880, 2133, 2192, 2335, 2389, 2560, 2770,
                 2851, 2917, 2937, 3089, 3308, 3328, 3594, 3669, 4062, 4095]


def render_one(bin_path: str, preset: int, out_path: str, note: int, velocity: int,
               duration: float, gate_ms: int | None,
               notes: tuple[int, ...] | list[int] | None = None,
               strum_ms: int = 0,
               macros: tuple[int, ...] | list[int] | None = None) -> tuple[int, str]:
    cmd = [bin_path, "--render", out_path, "--preset", str(preset)]
    if notes and len(notes) > 1:
        cmd += ["--notes", ",".join(str(x) for x in notes)]
        if strum_ms > 0:
            cmd += ["--strum-ms", str(int(strum_ms))]
    else:
        n_arg = notes[0] if notes else note
        cmd += ["--note", str(n_arg)]
    cmd += ["--velocity", str(int(velocity)), "--duration", f"{duration:.2f}"]
    if gate_ms is not None:
        cmd += ["--gate-ms", str(int(gate_ms))]
    if macros is not None:
        cmd += ["--macros", ",".join(str(int(m)) for m in macros)]
    proc = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    return proc.returncode, proc.stderr


def _needs_full_reverb(args) -> bool:
    return bool(
        getattr(args, "full_reverb", False)
        or getattr(args, "max_iacc_late", None) is not None
        or getattr(args, "max_rt60_hf_ratio", None) is not None
        or getattr(args, "min_ned_500ms", None) is not None
    )


def _sweep_worker(task):
    (bin_path, preset, wav, note, velocity, duration, gate_arg, gate_ms,
     expected_note, full_reverb, strum_end_ms) = task
    rc, err = render_one(bin_path, preset, wav, note, velocity, duration, gate_arg)
    if rc != 0 or not os.path.exists(wav):
        return {"preset": preset, "file": f"preset_{preset}",
                "failures": [f"render failed rc={rc}: {err.strip()[:160]}"]}
    res = analyze_file(wav, gate_ms=gate_ms, expected_note=expected_note,
                       full_reverb=full_reverb, strum_end_ms=strum_end_ms)
    res["preset"] = preset
    res["file"] = f"preset_{preset}"
    return res


def sweep(args) -> int:
    bin_path = str(Path(args.bin).resolve())
    if not os.path.isfile(bin_path):
        print(f"ERROR  binary not found: {bin_path}", file=sys.stderr)
        return 2
    if args.start is not None or args.end is not None:
        start = args.start if args.start is not None else 0
        end = args.end if args.end is not None else 4095
        step = args.step if args.step else 1
        presets = list(range(start, end + 1, step))
    elif args.presets:
        presets = [int(x) for x in args.presets.replace(" ", ",").split(",") if x != ""]
    else:
        presets = list(DEFAULT_SWEEP)
    if not presets:
        print("ERROR  no presets selected", file=sys.stderr)
        return 2
    duration = args.duration
    sweep_note = 60 if args.note is None else args.note
    gate_ms = args.gate_ms if args.gate_ms is not None else int(round(duration * 0.7 * 1000))
    gate_click_limit = args.max_gate_click if args.max_gate_click is not None else 2.5
    full_rev = _needs_full_reverb(args)
    results = []
    with tempfile.TemporaryDirectory(prefix="celluloid_sweep_") as td:
        tasks = [(bin_path, p, os.path.join(td, f"p{p:04d}.wav"), sweep_note,
                  args.velocity, duration, args.gate_ms, gate_ms,
                  sweep_note if args.check_pitch else None, full_rev, args.strum_end_ms)
                 for p in presets]
        workers = max(1, args.jobs)
        if workers > 1 and len(tasks) > 1:
            with concurrent.futures.ProcessPoolExecutor(max_workers=workers) as ex:
                results = list(ex.map(_sweep_worker, tasks))
        else:
            results = [_sweep_worker(t) for t in tasks]

    # aggregate
    valid = [r for r in results if "rms_dbfs" in r]
    summary = {"presets": len(presets), "analyzed": len(valid), "failures": []}

    def col(key_path, vals):
        out = []
        for r in vals:
            v = r
            for k in key_path:
                v = v.get(k) if isinstance(v, dict) else None
                if v is None:
                    break
            if isinstance(v, (int, float)) and not isinstance(v, bool) and v > -900.0:
                out.append(float(v))
        return out

    metrics = {
        "peak_dbfs": (["peak_dbfs"], "dBFS"),
        "true_peak_dbtp": (["true_peak_dbtp"], "dBTP"),
        "rms_dbfs": (["rms_dbfs"], "dBFS"),
        "lufs_integrated": (["lufs_integrated"], "LUFS"),
        "active_rms_dbfs": (["active_rms_dbfs"], "dBFS"),
        "crest_db": (["crest_db"], "dB"),
        "centroid_hz": (["spectrum", "centroid_hz"], "Hz"),
        "rolloff_95_hz": (["spectrum", "rolloff_95_hz"], "Hz"),
        "tilt_db_oct": (["spectrum", "tilt_db_oct"], "dB/oct"),
        "width": (["width"], ""),
        "correlation": (["correlation"], ""),
        "low_corr_150hz": (["low_corr_150hz"], ""),
        "low_corr_80hz": (["low_corr_80hz"], ""),
        "gate_delta_ratio": (["clicks", "gate_delta_ratio"], ""),
        "zipper_spike_count": (["clicks", "zipper_spike_count"], ""),
        "local_zipper_spike_count": (["clicks", "local_zipper_spike_count"], ""),
        "block96_boundary_ratio": (["clicks", "block96_boundary_ratio"], ""),
        "release_slope_db_per_s": (["envelope", "release_slope_db_per_s"], "dB/s"),
        "inharmonic_db": (["spectrum", "inharmonic_db"], "dB"),
        "tail_ac_peak": (["reverb_tail", "tail_ac_peak"], ""),
        "tail_ceps_z": (["reverb_tail", "tail_ceps_z"], ""),
        "tail_spec_p2m_db": (["reverb_tail", "tail_spec_p2m_db"], "dB"),
        "decay_monotonicity": (["reverb_tail", "decay_monotonicity"], ""),
    }
    if args.check_pitch:
        metrics["pitch_cents_error"] = (["pitch", "cents_error"], "c")
        metrics["alias_foldback_dbc"] = (["spectrum", "alias_foldback_dbc"], "dBc")
        metrics["alias_foldback_expected_dbc"] = (["spectrum", "alias_foldback_expected_dbc"], "dBc")
        metrics["sub_f0_alias_dbc"] = (["spectrum", "sub_f0_alias_dbc"], "dBc")
        metrics["hnr_excl_sub_db"] = (["spectrum", "hnr_excl_sub_db"], "dB")
    if full_rev:
        metrics["rt60_500hz_s"] = (["reverb_tail", "rt60_500hz_s"], "s")
        metrics["rt60_hf_mid_ratio"] = (["reverb_tail", "rt60_hf_mid_ratio"], "")
        metrics["iacc_late"] = (["reverb_tail", "iacc_late"], "")
        metrics["ned_500ms"] = (["reverb_tail", "ned_500ms"], "")
    aggregate = {}
    for name, (path, unit) in metrics.items():
        vals = col(path, valid)
        if vals:
            aggregate[name] = {
                "min": round(min(vals), 3), "median": round(statistics.median(vals), 3),
                "max": round(max(vals), 3), "unit": unit,
            }

    # per-cue hard checks
    for r in results:
        fails = list(r.get("failures", []))
        if args.check_pitch and "rms_dbfs" in r:
            p = r.get("pitch", {})
            if not p.get("confident"):
                fails.append(f"pitch not confident (conf {p.get('confidence', 0)})")
            elif abs(p.get("cents_error", 0.0)) > args.max_pitch_cents:
                fails.append(f"pitch error {p['cents_error']:+.1f} cents > {args.max_pitch_cents}")
        if "rms_dbfs" in r:
            gdr = (r.get("clicks", {}) or {}).get("gate_delta_ratio")
            if gdr is not None and gdr > gate_click_limit:
                fails.append(f"gate click ratio {gdr:.2f} > {gate_click_limit}")
        if args.min_rms is not None and "rms_dbfs" in r and r["rms_dbfs"] < args.min_rms:
            fails.append(f"RMS {r['rms_dbfs']:.2f} < {args.min_rms:.2f} dBFS")
        if args.max_centroid is not None and "spectrum" in r and r["spectrum"]["centroid_hz"] > args.max_centroid:
            fails.append(f"centroid {r['spectrum']['centroid_hz']:.0f} Hz > {args.max_centroid:.0f} Hz")
        if args.max_true_peak is not None and r.get("true_peak_dbtp") is not None and r["true_peak_dbtp"] > args.max_true_peak:
            fails.append(f"true peak {r['true_peak_dbtp']:.2f} dBTP > {args.max_true_peak:.2f}")
        if args.min_low_corr is not None and r.get("low_corr_150hz") is not None:
            min_e = args.min_low_corr_energy_pct
            if min_e is None or r.get("low_energy_pct_150hz", 100.0) >= min_e:
                if r["low_corr_150hz"] < args.min_low_corr:
                    fails.append(f"low<150 corr {r['low_corr_150hz']:+.3f} < {args.min_low_corr:+.3f}")
        if args.max_alias_dbc is not None:
            ad = (r.get("spectrum", {}) or {}).get("alias_foldback_dbc")
            if ad is None:
                ad = (r.get("spectrum", {}) or {}).get("alias_foldback_expected_dbc")
            if ad is not None and ad > args.max_alias_dbc:
                fails.append(f"aliasing {ad:.1f} dBc > {args.max_alias_dbc:.1f}")
        if args.max_sub_f0_alias_dbc is not None:
            sfa = (r.get("spectrum", {}) or {}).get("sub_f0_alias_dbc")
            if sfa is not None and sfa > args.max_sub_f0_alias_dbc:
                fails.append(f"sub-f0 aliasing {sfa:.1f} dBc > {args.max_sub_f0_alias_dbc:.1f}")
        if args.min_hnr_excl_sub is not None:
            hx = (r.get("spectrum", {}) or {}).get("hnr_excl_sub_db")
            if hx is not None and hx < args.min_hnr_excl_sub:
                fails.append(f"HNR(excl sub) {hx:.1f} dB < {args.min_hnr_excl_sub:.1f}")
        if args.max_tail_ac is not None and (r.get("reverb_tail", {}) or {}).get("tail_ac_peak") is not None:
            tac = r["reverb_tail"]["tail_ac_peak"]
            if tac > args.max_tail_ac:
                fails.append(f"tail_ac {tac:.3f} > {args.max_tail_ac:.3f}")
        if args.max_tail_ceps_z is not None and (r.get("reverb_tail", {}) or {}).get("tail_ceps_z") is not None:
            tcz = r["reverb_tail"]["tail_ceps_z"]
            if tcz > args.max_tail_ceps_z:
                fails.append(f"tail_ceps_z {tcz:.2f} > {args.max_tail_ceps_z:.2f}")
        if args.max_tail_p2m_db is not None and (r.get("reverb_tail", {}) or {}).get("tail_spec_p2m_db") is not None:
            p2m = r["reverb_tail"]["tail_spec_p2m_db"]
            if p2m > args.max_tail_p2m_db:
                fails.append(f"tail_p2m {p2m:.1f} dB > {args.max_tail_p2m_db:.1f}")
        if args.max_iacc_late is not None and (r.get("reverb_tail", {}) or {}).get("iacc_late") is not None:
            il = r["reverb_tail"]["iacc_late"]
            if il > args.max_iacc_late:
                fails.append(f"iacc_late {il:.3f} > {args.max_iacc_late:.3f}")
        if args.max_rt60_hf_ratio is not None and (r.get("reverb_tail", {}) or {}).get("rt60_hf_mid_ratio") is not None:
            hfr = r["reverb_tail"]["rt60_hf_mid_ratio"]
            if hfr > args.max_rt60_hf_ratio:
                fails.append(f"rt60_hf_mid_ratio {hfr:.3f} > {args.max_rt60_hf_ratio:.3f}")
        if args.min_ned_500ms is not None and (r.get("reverb_tail", {}) or {}).get("ned_500ms") is not None:
            ned5 = r["reverb_tail"]["ned_500ms"]
            if ned5 < args.min_ned_500ms:
                fails.append(f"ned_500ms {ned5:.3f} < {args.min_ned_500ms:.3f}")
        if args.min_decay_mono is not None and (r.get("reverb_tail", {}) or {}).get("decay_monotonicity") is not None:
            dm = r["reverb_tail"]["decay_monotonicity"]
            if dm < args.min_decay_mono:
                fails.append(f"decay_mono {dm:.3f} < {args.min_decay_mono:.3f}")
        if args.max_zipper_clicks is not None and (r.get("clicks", {}) or {}).get("zipper_spike_count", 0) > args.max_zipper_clicks:
            fails.append(f"zipper spikes {r['clicks']['zipper_spike_count']} > {args.max_zipper_clicks}")
        if args.max_local_zipper is not None and (r.get("clicks", {}) or {}).get("local_zipper_spike_count", 0) > args.max_local_zipper:
            fails.append(f"local zipper spikes {r['clicks']['local_zipper_spike_count']} > {args.max_local_zipper}")
        if args.max_block_zipper is not None and (r.get("clicks", {}) or {}).get("block96_boundary_ratio", 1.0) > args.max_block_zipper:
            fails.append(f"block96 ratio {r['clicks']['block96_boundary_ratio']:.3f} > {args.max_block_zipper:.3f}")
        r["failures"] = list(dict.fromkeys(fails))
        if r["failures"]:
            summary["failures"].append({"preset": r.get("preset"), "failures": r["failures"]})

    # Sweep aggregate loudness parity guards
    agg_fails = []
    if args.max_rms_spread is not None and "rms_dbfs" in aggregate:
        sp = aggregate["rms_dbfs"]["max"] - aggregate["rms_dbfs"]["min"]
        if sp > args.max_rms_spread:
            agg_fails.append(f"RMS spread {sp:.2f} dB > {args.max_rms_spread:.2f} dB")
    if args.max_lufs_spread is not None and "lufs_integrated" in aggregate:
        sp = aggregate["lufs_integrated"]["max"] - aggregate["lufs_integrated"]["min"]
        if sp > args.max_lufs_spread:
            agg_fails.append(f"LUFS spread {sp:.2f} LU > {args.max_lufs_spread:.2f} LU")
    if agg_fails:
        summary["failures"].append({"preset": "aggregate", "failures": agg_fails})

    summary["aggregate"] = aggregate

    # print compact table
    print(f"{'preset':>6} {'rms':>7} {'peak':>7} {'crest':>6} {'centroid':>9} "
          f"{'width':>5} {'gateΔ':>6} {'relSlope':>8} {'inharm':>7} {'pitchErr':>8}  flags")
    for r in results:
        if "rms_dbfs" not in r:
            print(f"{r.get('preset', 0):>6}  RENDER FAILED: {'; '.join(r['failures'])}")
            continue
        p = r["pitch"]
        pe = f"{p.get('cents_error', 0):+.1f}" if "cents_error" in p else "-"
        fl = ",".join(r["failures"]) if r["failures"] else "ok"
        print(f"{r['preset']:>6} {r['rms_dbfs']:>7.2f} {r['peak_dbfs']:>7.2f} {r['crest_db']:>6.1f} "
              f"{r['spectrum']['centroid_hz']:>9.0f} {r['width']:>5.2f} "
              f"{(r['clicks']['gate_delta_ratio'] if r['clicks']['gate_delta_ratio'] is not None else 0):>6.2f} "
              f"{(r['envelope']['release_slope_db_per_s'] if r['envelope']['release_slope_db_per_s'] is not None else 0):>8.1f} "
              f"{(r['spectrum']['inharmonic_db'] if r['spectrum']['inharmonic_db'] is not None else 0):>7.1f} "
              f"{pe:>8}  {fl}")
    print("\nAggregate:")
    for name, a in aggregate.items():
        print(f"  {name:28s} min {a['min']:>9.2f}  median {a['median']:>9.2f}  max {a['max']:>9.2f} {a['unit']}")
    if summary["failures"]:
        print(f"\nFAILURES ({len(summary['failures'])}):")
        for f in summary["failures"]:
            print(f"  preset {f['preset']}: {'; '.join(f['failures'])}")
    print(f"\nSWEEP  presets={len(presets)} analyzed={len(valid)} failures={len(summary['failures'])}")
    if args.json_out:
        payload = {"summary": summary, "results": results}
        Path(args.json_out).write_text(json.dumps(payload, indent=2))
        print(f"JSON written to {args.json_out}")
    return 0 if not summary["failures"] else 1


# ---------------------------------------------------------------------------
# batch mode + threshold checks
# ---------------------------------------------------------------------------
def _file_worker(task):
    path, gate_ms, expected_note, full_reverb, strum_end_ms = task
    return analyze_file(path, gate_ms=gate_ms, expected_note=expected_note,
                        full_reverb=full_reverb, strum_end_ms=strum_end_ms)


def apply_checks(res: dict, args) -> list[str]:
    failures = list(res.get("failures", []))
    if "peak_dbfs" not in res:
        return list(dict.fromkeys(failures))
    if res["peak_dbfs"] > args.max_peak and not any("peak" in f for f in failures):
        failures.append(f"peak {res['peak_dbfs']:.3f} dBFS exceeds {args.max_peak:.3f} dBFS")
    if res["clip_samples"] > args.max_clip_samples and not any("clipping" in f for f in failures):
        failures.append(f"clipping: {res['clip_samples']} frames > {args.max_clip_samples}")
    if max(abs(res["dc_l"]), abs(res["dc_r"])) > args.max_dc and not any("DC" in f for f in failures):
        failures.append(f"DC offset exceeds {args.max_dc}")
    if args.min_rms is not None and res["rms_dbfs"] < args.min_rms:
        failures.append(f"RMS {res['rms_dbfs']:.2f} dBFS < {args.min_rms:.2f}")
    if args.note is not None:
        p = res.get("pitch", {})
        if not p.get("confident"):
            failures.append(f"pitch not confidently detected (conf {p.get('confidence', 0)})")
        elif abs(p.get("cents_error", 0.0)) > args.max_pitch_cents:
            failures.append(f"pitch error {p['cents_error']:+.2f} cents exceeds "
                            f"{args.max_pitch_cents:.1f} cents")
    if args.max_gate_click is not None:
        gdr = res.get("clicks", {}).get("gate_delta_ratio")
        if gdr is None:
            failures.append("gate click ratio unavailable")
        elif gdr > args.max_gate_click:
            failures.append(f"gate click ratio {gdr:.2f} > {args.max_gate_click:.2f}")
    if args.min_harmonic_ratio is not None:
        hr = res.get("spectrum", {}).get("harmonic_ratio")
        if hr is None:
            failures.append("harmonic ratio unavailable (pitch not detected)")
        elif hr < args.min_harmonic_ratio:
            failures.append(f"harmonic ratio {hr:.3f} < {args.min_harmonic_ratio:.3f} (inharmonic/aliased content)")
    if args.max_true_peak is not None and res.get("true_peak_dbtp") is not None:
        if res["true_peak_dbtp"] > args.max_true_peak:
            failures.append(f"true peak {res['true_peak_dbtp']:.3f} dBTP exceeds {args.max_true_peak:.3f} dBTP")
    if args.min_low_corr is not None and res.get("low_corr_150hz") is not None:
        min_e = getattr(args, "min_low_corr_energy_pct", None)
        if min_e is None or res.get("low_energy_pct_150hz", 100.0) >= min_e:
            if res["low_corr_150hz"] < args.min_low_corr:
                failures.append(f"low-end (<150 Hz) corr {res['low_corr_150hz']:+.3f} < {args.min_low_corr:+.3f}")
    if args.max_alias_dbc is not None:
        ad = res.get("spectrum", {}).get("alias_foldback_dbc")
        if ad is None:
            ad = res.get("spectrum", {}).get("alias_foldback_expected_dbc")
        if ad is not None and ad > args.max_alias_dbc:
            failures.append(f"aliasing foldback {ad:.1f} dBc > {args.max_alias_dbc:.1f} dBc")
    if getattr(args, "max_sub_f0_alias_dbc", None) is not None:
        sfa = res.get("spectrum", {}).get("sub_f0_alias_dbc")
        if sfa is not None and sfa > args.max_sub_f0_alias_dbc:
            failures.append(f"sub-f0 aliasing {sfa:.1f} dBc > {args.max_sub_f0_alias_dbc:.1f} dBc")
    if getattr(args, "min_hnr_excl_sub", None) is not None:
        hx = res.get("spectrum", {}).get("hnr_excl_sub_db")
        if hx is None:
            failures.append("HNR (excl sub) unavailable")
        elif hx < args.min_hnr_excl_sub:
            failures.append(f"HNR (excl sub) {hx:.1f} dB < {args.min_hnr_excl_sub:.1f} dB")
    if args.max_tail_ac is not None:
        tac = res.get("reverb_tail", {}).get("tail_ac_peak")
        if tac is not None and tac > args.max_tail_ac:
            failures.append(f"reverb tail periodicity (AC peak) {tac:.3f} > {args.max_tail_ac:.3f}")
    if getattr(args, "max_tail_ceps_z", None) is not None:
        tcz = res.get("reverb_tail", {}).get("tail_ceps_z")
        if tcz is not None and tcz > args.max_tail_ceps_z:
            failures.append(f"reverb tail cepstral Z {tcz:.2f} > {args.max_tail_ceps_z:.2f}")
    if getattr(args, "max_tail_p2m_db", None) is not None:
        p2m = res.get("reverb_tail", {}).get("tail_spec_p2m_db")
        if p2m is not None and p2m > args.max_tail_p2m_db:
            failures.append(f"reverb tail peak-to-mean {p2m:.1f} dB > {args.max_tail_p2m_db:.1f} dB")
    if getattr(args, "max_iacc_late", None) is not None:
        il = res.get("reverb_tail", {}).get("iacc_late")
        if il is not None and il > args.max_iacc_late:
            failures.append(f"reverb late IACC {il:.3f} > {args.max_iacc_late:.3f}")
    if getattr(args, "max_rt60_hf_ratio", None) is not None:
        hfr = res.get("reverb_tail", {}).get("rt60_hf_mid_ratio")
        if hfr is not None and hfr > args.max_rt60_hf_ratio:
            failures.append(f"reverb RT60 8k/500 ratio {hfr:.3f} > {args.max_rt60_hf_ratio:.3f}")
    if getattr(args, "min_ned_500ms", None) is not None:
        ned5 = res.get("reverb_tail", {}).get("ned_500ms")
        if ned5 is not None and ned5 < args.min_ned_500ms:
            failures.append(f"reverb echo density NED@500ms {ned5:.3f} < {args.min_ned_500ms:.3f}")
    if args.min_decay_mono is not None:
        dm = res.get("reverb_tail", {}).get("decay_monotonicity")
        if dm is not None and dm < args.min_decay_mono:
            failures.append(f"reverb tail decay monotonicity {dm:.3f} < {args.min_decay_mono:.3f}")
    if args.max_zipper_clicks is not None:
        zc = res.get("clicks", {}).get("zipper_spike_count", 0)
        if zc > args.max_zipper_clicks:
            failures.append(f"zipper/click spikes {zc} > {args.max_zipper_clicks}")
    if getattr(args, "max_local_zipper", None) is not None:
        lzc = res.get("clicks", {}).get("local_zipper_spike_count", 0)
        if lzc > args.max_local_zipper:
            failures.append(f"local zipper spikes {lzc} > {args.max_local_zipper}")
    if getattr(args, "max_block_zipper", None) is not None:
        br = res.get("clicks", {}).get("block96_boundary_ratio", 1.0)
        if br > args.max_block_zipper:
            failures.append(f"block96 boundary ratio {br:.3f} > {args.max_block_zipper:.3f}")
    return list(dict.fromkeys(failures))


def batch(args) -> int:
    files = [f for f in args.files if os.path.isfile(f)]
    missing = [f for f in args.files if not os.path.isfile(f)]
    if missing:
        for m in missing:
            print(f"ERROR  file not found: {m}", file=sys.stderr)
        return 2
    if not files:
        print("ERROR  no WAV files given", file=sys.stderr)
        return 2
    full_rev = _needs_full_reverb(args)
    tasks = [(f, args.gate_ms, args.note, full_rev, args.strum_end_ms) for f in files]
    workers = max(1, args.jobs)
    if workers > 1 and len(tasks) > 1:
        with concurrent.futures.ProcessPoolExecutor(max_workers=workers) as ex:
            results = list(ex.map(_file_worker, tasks))
    else:
        results = [_file_worker(t) for t in tasks]
    nfail = 0
    for res in results:
        res["failures"] = apply_checks(res, args)
        if res["failures"]:
            nfail += 1
    if args.json:
        print(json.dumps(results, indent=2))
    else:
        for res in results:
            name = os.path.basename(res.get("file", "?"))
            if "rms_dbfs" not in res:
                print(f"FAIL  {name}: {'; '.join(res.get('failures', ['unreadable']))}")
                continue
            e = res["envelope"]
            c = res["clicks"]
            s = res["spectrum"]
            p = res["pitch"]
            st = "PASS" if not res["failures"] else "FAIL"
            pitch_txt = "-"
            if p.get("hz"):
                pitch_txt = f"{p['hz']:.1f}Hz"
                if "cents_error" in p:
                    pitch_txt += f" ({p['cents_error']:+.1f}c)"
            print(f"{st}  {name}  rms {res['rms_dbfs']:.2f} peak {res['peak_dbfs']:.2f} "
                  f"centroid {s['centroid_hz']:.0f}Hz wide {res['width']:.2f} "
                  f"gateD {c['gate_delta_ratio']} pitch {pitch_txt}")
            for f in res["failures"]:
                print(f"      FAIL  {f}")
        print(f"\nBATCH  files={len(results)} pass={len(results) - nfail} fail={nfail}")
    return 0 if nfail == 0 else 1


# ---------------------------------------------------------------------------
# --reverb-probe & --hyperrealism-suite modes
# ---------------------------------------------------------------------------

REVERB_PROBES = [
    ("pure_fdn_hit_2975",   2975, 84, 15, (0, -100, 0, -100, -100, 0,  0, -100)),
    ("pure_fdn_noise_2891", 2891, 36, 25, (0, -100, 0, -100, -100, 0,  0, -100)),
    ("stage_noise_2891",    2891, 36, 25, (0,   60, 0,    0, -100, 0, 10, -100)),
]


def _render_job_worker(job: dict) -> tuple[str, dict]:
    key = job["key"]
    wav = job["wav"]
    rc, err = render_one(
        job["bin"], job["preset"], wav, job["note"], job["velocity"],
        job["duration"], job["gate_ms"],
        notes=job.get("notes"), strum_ms=job.get("strum_ms", 0),
        macros=job.get("macros"),
    )
    if rc != 0 or not os.path.exists(wav):
        return key, {"preset": job["preset"], "file": key,
                     "failures": [f"render failed rc={rc}: {err.strip()[:160]}"]}
    res = analyze_file(
        wav, gate_ms=job["gate_ms"], expected_note=job.get("expected_note"),
        full_reverb=job.get("full_reverb", False),
        strum_end_ms=job.get("strum_end_ms", 0.0),
    )
    res["preset"] = job["preset"]
    res["probe_id"] = key
    return key, res


def _fmt_opt(val, fmt: str = ".2f") -> str:
    if val is None:
        return "-"
    return format(val, fmt)


def reverb_probe(args) -> int:
    bin_path = str(Path(args.bin).resolve())
    if not os.path.isfile(bin_path):
        print(f"ERROR  binary not found: {bin_path}", file=sys.stderr)
        return 2
    t0 = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="celluloid_revprobe_") as td:
        jobs = [
            {
                "key": pid, "bin": bin_path, "preset": preset, "note": note,
                "velocity": 127, "duration": 6.5, "gate_ms": gate_ms,
                "macros": macros, "full_reverb": True,
                "wav": os.path.join(td, f"{pid}.wav"),
            }
            for pid, preset, note, gate_ms, macros in REVERB_PROBES
        ]
        workers = max(1, min(args.jobs, len(jobs)))
        if workers > 1 and len(jobs) > 1:
            with concurrent.futures.ProcessPoolExecutor(max_workers=workers) as ex:
                out_pairs = list(ex.map(_render_job_worker, jobs))
        else:
            out_pairs = [_render_job_worker(j) for j in jobs]

    results = []
    nfail = 0
    for pid, res in out_pairs:
        res["failures"] = apply_checks(res, args)
        if res["failures"]:
            nfail += 1
        results.append(res)

    wall_s = time.monotonic() - t0
    if args.json:
        print(json.dumps({"wall_s": round(wall_s, 2), "probes": results}, indent=2))
    else:
        print(f"{'probe':<20} {'rtBB':>5} {'125':>5} {'500':>5} {'2k':>5} {'8k':>5} "
              f"{'8k/5':>5} {'mono':>5} {'acPk':>5} {'cepZ':>5} {'p2m':>5} "
              f"{'IA_E':>5} {'IA_L':>5} {'IA_m':>5} {'N100':>5} {'N500':>5}  status")
        for res in results:
            pid = res.get("probe_id", "?")
            if "rms_dbfs" not in res:
                print(f"{pid:<20}  RENDER FAILED: {'; '.join(res.get('failures', []))}")
                continue
            rt = res["reverb_tail"]
            st = "PASS" if not res["failures"] else "FAIL"
            print(f"{pid:<20} {_fmt_opt(rt['rt60_s']):>5} "
                  f"{_fmt_opt(rt['rt60_125hz_s']):>5} {_fmt_opt(rt['rt60_500hz_s']):>5} "
                  f"{_fmt_opt(rt['rt60_2000hz_s']):>5} {_fmt_opt(rt['rt60_8000hz_s']):>5} "
                  f"{_fmt_opt(rt['rt60_hf_mid_ratio']):>5} {_fmt_opt(rt['decay_monotonicity']):>5} "
                  f"{_fmt_opt(rt['tail_ac_peak']):>5} {_fmt_opt(rt['tail_ceps_z'], '.1f'):>5} "
                  f"{_fmt_opt(rt['tail_spec_p2m_db'], '.1f'):>5} "
                  f"{_fmt_opt(rt['iacc_early_0_80ms']):>5} {_fmt_opt(rt['iacc_late']):>5} "
                  f"{_fmt_opt(rt['iacc_late_mid_500_2k']):>5} "
                  f"{_fmt_opt(rt['ned_100ms']):>5} {_fmt_opt(rt['ned_500ms']):>5}  {st}")
            for f in res["failures"]:
                print(f"    FAIL  {f}")
        print(f"\nREVERB_PROBE  probes={len(results)} pass={len(results) - nfail} fail={nfail} ({wall_s:.2f}s)")
    if args.json_out:
        Path(args.json_out).write_text(json.dumps({"wall_s": round(wall_s, 2), "probes": results}, indent=2))
        if not args.json:
            print(f"JSON written to {args.json_out}")
    return 0 if nfail == 0 else 1


def hyperrealism_suite(args) -> int:
    bin_path = str(Path(args.bin).resolve())
    if not os.path.isfile(bin_path):
        print(f"ERROR  binary not found: {bin_path}", file=sys.stderr)
        return 2
    t0 = time.monotonic()

    # Configurable hyperrealism targets (CLI flags override defaults)
    t_mono = args.min_decay_mono if args.min_decay_mono is not None else 0.85
    t_hfr = args.max_rt60_hf_ratio if args.max_rt60_hf_ratio is not None else 0.95
    t_ac = args.max_tail_ac if args.max_tail_ac is not None else 0.45
    t_cz = args.max_tail_ceps_z if args.max_tail_ceps_z is not None else 7.0
    t_iacc = args.max_iacc_late if args.max_iacc_late is not None else 0.45
    t_ned = args.min_ned_500ms if args.min_ned_500ms is not None else 0.75
    t_alias = args.max_alias_dbc if args.max_alias_dbc is not None else -32.0
    t_sub_f0 = args.max_sub_f0_alias_dbc if args.max_sub_f0_alias_dbc is not None else -28.0
    t_low_corr = args.min_low_corr if args.min_low_corr is not None else 0.65
    t_min_rms = args.min_rms if args.min_rms is not None else -23.0
    t_gate = args.max_gate_click if args.max_gate_click is not None else 2.0
    t_loc_zip = args.max_local_zipper if args.max_local_zipper is not None else 0
    t_blk96 = args.max_block_zipper if args.max_block_zipper is not None else 1.35

    with tempfile.TemporaryDirectory(prefix="celluloid_hsuite_") as td:
        jobs_map: dict[str, dict] = {}

        def add_job(preset: int, note: int, velocity: int, duration: float,
                    gate_ms: int, macros=None, expected_note=None,
                    full_reverb: bool = False) -> str:
            key = f"p{preset}_n{note}_v{velocity}_d{duration:.2f}_g{gate_ms}_m{macros}"
            if key not in jobs_map:
                jobs_map[key] = {
                    "key": key, "bin": bin_path, "preset": preset, "note": note,
                    "velocity": velocity, "duration": duration, "gate_ms": gate_ms,
                    "macros": macros, "expected_note": expected_note,
                    "full_reverb": full_reverb,
                    "wav": os.path.join(td, f"j{len(jobs_map):03d}.wav"),
                }
            else:
                if full_reverb:
                    jobs_map[key]["full_reverb"] = True
                if expected_note is not None and jobs_map[key]["expected_note"] is None:
                    jobs_map[key]["expected_note"] = expected_note
            return key

        # 1. Reverb IR Quality (3 probes)
        rev_refs = [
            (pid, preset, add_job(preset, note, 127, 6.5, gm, macros=mac, full_reverb=True))
            for pid, preset, note, gm, mac in REVERB_PROBES
        ]
        # 2. High-Note Aliasing Stress (MIDI 96 & 108 x 7 textures = 14 renders)
        alias_tex = [(0, "Piano"), (1, "Strings"), (5, "Brass"), (6, "Choir"),
                     (8, "Flute"), (9, "Organ"), (10, "Supersaw")]
        alias_refs = [
            (p, nm, nt, add_job(p, nt, 115, 1.8, 1260, expected_note=nt))
            for p, nm in alias_tex for nt in (96, 108)
        ]
        # 3. Expressive Velocity Bloom (vel=45 vs vel=120 @ C4 on 5 acoustic textures = 10 renders)
        bloom_tex = [(0, "Piano"), (1, "Strings"), (5, "Brass"), (7, "Harp"), (8, "Flute")]
        bloom_refs = [
            (p, nm,
             add_job(p, 60, 45, 2.0, 1400, expected_note=60),
             add_job(p, 60, 120, 2.0, 1400, expected_note=60))
            for p, nm in bloom_tex
        ]
        # 4. Low-End Coherence & Phase-Cancellation Guard (8 renders)
        low_specs = [(2192, "RomPiano_C4", 60), (2192, "RomPiano_A4", 69),
                     (0, "Piano", 60), (1, "Strings", 60), (4, "SubPulse", 60),
                     (5, "Brass", 60), (6, "Choir", 60), (13, "WarmBass", 60)]
        low_refs = [
            (p, nm, nt, add_job(p, nt, 110, 2.2, 1540, expected_note=nt))
            for p, nm, nt in low_specs
        ]
        # 5. Arp Pulse (tex 12) Click & Zipper Stress (3 presets x 2 gates = 6 renders)
        arp_refs = [
            (p, gm, add_job(p, 60, 115, 1.5 if gm == 150 else 2.2, gm, expected_note=60))
            for p in (12, 268, 3308) for gm in (150, 1750)
        ]

        all_jobs = list(jobs_map.values())
        workers = max(1, args.jobs)
        cache: dict[str, dict] = {}
        if workers > 1 and len(all_jobs) > 1:
            with concurrent.futures.ProcessPoolExecutor(max_workers=workers) as ex:
                for k, res in ex.map(_render_job_worker, all_jobs):
                    cache[k] = res
        else:
            for j in all_jobs:
                k, res = _render_job_worker(j)
                cache[k] = res

    hard_failures = []
    target_misses = []
    for k, res in cache.items():
        if res.get("failures"):
            hard_failures.append(f"{k}: {'; '.join(res['failures'])}")

    # Evaluate sub-suites
    rev_report = []
    for pid, preset, k in rev_refs:
        r = cache[k]
        rt = r.get("reverb_tail", {})
        bass_heavy = (r.get("low_energy_pct_150hz") or 0.0) >= 40.0
        ac_val = (rt.get("tail_ac_peak_hp300")
                  if bass_heavy and rt.get("tail_ac_peak_hp300") is not None
                  else rt.get("tail_ac_peak"))
        iacc_val = (rt.get("iacc_late_mid_500_2k")
                    if bass_heavy and rt.get("iacc_late_mid_500_2k") is not None
                    else rt.get("iacc_late"))
        misses = []
        if rt.get("decay_monotonicity") is not None and rt["decay_monotonicity"] < t_mono:
            misses.append(f"mono {rt['decay_monotonicity']:.3f} < {t_mono}")
        if pid.startswith("pure_fdn") and rt.get("rt60_hf_mid_ratio") is not None and rt["rt60_hf_mid_ratio"] > t_hfr:
            misses.append(f"8k/500 {rt['rt60_hf_mid_ratio']:.2f} > {t_hfr}")
        if ac_val is not None and ac_val > t_ac:
            misses.append(f"ac {ac_val:.3f} > {t_ac}")
        if rt.get("tail_ceps_z") is not None and rt["tail_ceps_z"] > t_cz:
            misses.append(f"cepsZ {rt['tail_ceps_z']:.2f} > {t_cz}")
        if iacc_val is not None and iacc_val > t_iacc:
            misses.append(f"iaccL {iacc_val:.3f} > {t_iacc}")
        if rt.get("ned_500ms") is not None and rt["ned_500ms"] < t_ned:
            misses.append(f"ned500 {rt['ned_500ms']:.3f} < {t_ned}")
        for m in misses:
            target_misses.append(f"[reverb] {pid}: {m}")
        rev_report.append({"probe_id": pid, "preset": preset, "reverb_tail": rt, "misses": misses})

    alias_report = []
    for p, nm, nt, k in alias_refs:
        r = cache[k]
        s = r.get("spectrum", {})
        ae = s.get("alias_foldback_expected_dbc")
        sf = s.get("sub_f0_alias_dbc")
        misses = []
        if ae is not None and ae > t_alias:
            misses.append(f"alias_exp {ae:.1f} > {t_alias:.1f} dBc")
        if sf is not None and sf > t_sub_f0:
            misses.append(f"sub_f0 {sf:.1f} > {t_sub_f0:.1f} dBc")
        for m in misses:
            target_misses.append(f"[alias] p{p}({nm}) M{nt}: {m}")
        alias_report.append({"preset": p, "name": nm, "note": nt,
                             "alias_foldback_expected_dbc": ae, "sub_f0_alias_dbc": sf,
                             "misses": misses})

    bloom_report = []
    bloom_octs = []
    bloom_drms = []
    for p, nm, k45, k120 in bloom_refs:
        r45, r120 = cache[k45], cache[k120]
        if "rms_dbfs" not in r45 or "rms_dbfs" not in r120:
            continue
        b = compute_velocity_bloom(r45, r120)
        bloom_drms.append(b["delta_rms_db"])
        if b["delta_centroid_octaves"] is not None:
            bloom_octs.append(b["delta_centroid_octaves"])
        misses = []
        if b["delta_rms_db"] < 8.0:
            misses.append(f"dRMS {b['delta_rms_db']:+.2f} < +8.0 dB")
        for m in misses:
            target_misses.append(f"[bloom] p{p}({nm}): {m}")
        bloom_report.append({"preset": p, "name": nm, "bloom": b, "misses": misses})
    med_bloom_oct = round(statistics.median(bloom_octs), 3) if bloom_octs else 0.0
    if med_bloom_oct < 0.15:
        target_misses.append(f"[bloom] median delta_centroid_octaves {med_bloom_oct:+.3f} < +0.150 oct")

    low_report = []
    for p, nm, nt, k in low_refs:
        r = cache[k]
        misses = []
        if "rms_dbfs" in r:
            if r["low_corr_150hz"] < t_low_corr:
                misses.append(f"lo<150 {r['low_corr_150hz']:+.3f} < {t_low_corr:+.2f}")
            if r["rms_dbfs"] < t_min_rms:
                misses.append(f"rms {r['rms_dbfs']:.2f} < {t_min_rms:.1f} dBFS")
        for m in misses:
            target_misses.append(f"[low_end] p{p}({nm}) M{nt}: {m}")
        low_report.append({"preset": p, "name": nm, "note": nt,
                           "rms_dbfs": r.get("rms_dbfs"), "lufs_integrated": r.get("lufs_integrated"),
                           "low_corr_150hz": r.get("low_corr_150hz"), "low_corr_80hz": r.get("low_corr_80hz"),
                           "misses": misses})

    arp_report = []
    for p, gm, k in arp_refs:
        r = cache[k]
        c = r.get("clicks", {})
        misses = []
        gdr = c.get("gate_delta_ratio")
        lz = c.get("local_zipper_spike_count", 0)
        b96 = c.get("block96_boundary_ratio", 1.0)
        if gdr is not None and gdr > t_gate:
            misses.append(f"gateD {gdr:.2f} > {t_gate:.2f}")
        if lz > t_loc_zip:
            misses.append(f"locZip {lz} > {t_loc_zip}")
        if b96 > t_blk96:
            misses.append(f"blk96 {b96:.3f} > {t_blk96:.2f}")
        for m in misses:
            target_misses.append(f"[arp] p{p} g{gm}ms: {m}")
        arp_report.append({"preset": p, "gate_ms": gm, "gate_delta_ratio": gdr,
                           "local_zipper_spike_count": lz, "block96_boundary_ratio": b96,
                           "misses": misses})

    wall_s = time.monotonic() - t0
    payload = {
        "wall_s": round(wall_s, 2),
        "unique_renders": len(all_jobs),
        "strict": bool(args.strict),
        "hard_failures": hard_failures,
        "target_misses": target_misses,
        "subsuites": {
            "reverb_ir": rev_report,
            "high_note_aliasing": alias_report,
            "velocity_bloom": {"median_centroid_octaves": med_bloom_oct, "items": bloom_report},
            "low_end_coherence": low_report,
            "arp_zipper_stress": arp_report,
        },
    }

    if args.json:
        print(json.dumps(payload, indent=2))
    else:
        tag = "FAIL" if args.strict else "WARN"
        print(f"HYPERREALISM SUITE ({len(all_jobs)} unique renders in {wall_s:.2f}s, strict={bool(args.strict)})")
        print("\n1) Reverb IR Quality (3 probes):")
        for x in rev_report:
            rt = x["reverb_tail"]
            st = "PASS" if not x["misses"] else f"{tag} ({'; '.join(x['misses'])})"
            print(f"   {x['probe_id']:<20} rt500={_fmt_opt(rt.get('rt60_500hz_s'))}s "
                  f"8k/500={_fmt_opt(rt.get('rt60_hf_mid_ratio'))} mono={_fmt_opt(rt.get('decay_monotonicity'))} "
                  f"ac={_fmt_opt(rt.get('tail_ac_peak'))} cepsZ={_fmt_opt(rt.get('tail_ceps_z'), '.1f')} "
                  f"IACC_L={_fmt_opt(rt.get('iacc_late'))} NED500={_fmt_opt(rt.get('ned_500ms'))}  {st}")
        print(f"\n2) High-Note Aliasing Stress (14 renders, target alias<={t_alias:.0f} / subF0<={t_sub_f0:.0f} dBc):")
        a_miss = sum(1 for x in alias_report if x["misses"])
        ae_vals = [x["alias_foldback_expected_dbc"] for x in alias_report if x["alias_foldback_expected_dbc"] is not None]
        sf_vals = [x["sub_f0_alias_dbc"] for x in alias_report if x["sub_f0_alias_dbc"] is not None]
        print(f"   alias_exp med/max={_fmt_opt(statistics.median(ae_vals) if ae_vals else None, '.1f')}/"
              f"{_fmt_opt(max(ae_vals) if ae_vals else None, '.1f')} dBc  "
              f"sub_f0 med/max={_fmt_opt(statistics.median(sf_vals) if sf_vals else None, '.1f')}/"
              f"{_fmt_opt(max(sf_vals) if sf_vals else None, '.1f')} dBc  misses={a_miss}/14")
        print(f"\n3) Expressive Velocity Bloom (vel 45 vs 120, target dRMS>=+8 dB, med dOct>=+0.15):")
        for x in bloom_report:
            b = x["bloom"]
            print(f"   p{x['preset']:<2} {x['name']:<8} dRMS={b['delta_rms_db']:+6.2f} dB  "
                  f"dCent={b['delta_centroid_hz']:+6.1f} Hz ({_fmt_opt(b['delta_centroid_octaves'], '+.3f')} oct)  "
                  f"dHF>2k={b['delta_hf_gt2k_db']:+6.2f} dB")
        print(f"   median delta_centroid_octaves = {med_bloom_oct:+.3f} oct  "
              f"({'PASS' if med_bloom_oct >= 0.15 else tag})")
        print(f"\n4) Low-End Coherence & Phase Guard (8 renders, target lo<150>={t_low_corr:+.2f}, rms>={t_min_rms:.1f}):")
        for x in low_report:
            st = "PASS" if not x["misses"] else f"{tag} ({'; '.join(x['misses'])})"
            print(f"   p{x['preset']:<4} {x['name']:<12} M{x['note']:<2} rms={_fmt_opt(x['rms_dbfs'])} "
                  f"lufs={_fmt_opt(x['lufs_integrated'], '.1f')} lo<150={_fmt_opt(x['low_corr_150hz'], '+.3f')} "
                  f"lo<80={_fmt_opt(x['low_corr_80hz'], '+.3f')}  {st}")
        print(f"\n5) Arp Pulse Click & Zipper Stress (6 renders, target gateD<={t_gate}, locZip<={t_loc_zip}, blk96<={t_blk96}):")
        for x in arp_report:
            st = "PASS" if not x["misses"] else f"{tag} ({'; '.join(x['misses'])})"
            print(f"   p{x['preset']:<4} g{x['gate_ms']:<4}ms gateD={_fmt_opt(x['gate_delta_ratio'])} "
                  f"locZip={x['local_zipper_spike_count']} blk96={_fmt_opt(x['block96_boundary_ratio'], '.3f')}  {st}")
        print(f"\nHYPERREALISM_SUITE  renders={len(all_jobs)} hard_fail={len(hard_failures)} "
              f"target_misses={len(target_misses)} ({wall_s:.2f}s)")
    if args.json_out:
        Path(args.json_out).write_text(json.dumps(payload, indent=2))
        if not args.json:
            print(f"JSON written to {args.json_out}")
    if hard_failures:
        return 1
    if args.strict and target_misses:
        return 1
    return 0


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
def main(argv=None) -> int:
    ap = argparse.ArgumentParser(
        description="CELLULOID 86 objective audio-quality analyzer (stdlib only).",
        epilog="Examples:\n"
               "  quality_lab.py build/preview.wav --note 60 --gate-ms 5600\n"
               "  quality_lab.py --batch build/*.wav --max-gate-click 2.5 --jobs 4\n"
               "  quality_lab.py --selftest\n"
               "  quality_lab.py --sweep --start 0 --end 4095 --step 256 --json-out sweep.json\n"
               "  quality_lab.py --reverb-probe --bin build/celluloid86.raw\n"
               "  quality_lab.py --hyperrealism-suite --bin build/celluloid86.raw --jobs 4\n")
    ap.add_argument("files", nargs="*", help="WAV file(s) to analyze")
    ap.add_argument("--batch", action="store_true", help="analyze every given file and summarize")
    ap.add_argument("--json", action="store_true", help="emit JSON")
    ap.add_argument("--note", type=int, default=None,
                    help="expected MIDI note for pitch-error check")
    ap.add_argument("--gate-ms", type=float, default=None,
                    help="note-off time in ms (default 70%% of duration, like --render)")
    ap.add_argument("--full-reverb", action="store_true",
                    help="enable 4-band RT60, FFT ISO-3382 IACC, and Abel-Huang NED")
    ap.add_argument("--strum-end-ms", type=float, default=0.0,
                    help="strum end time in ms for local_zipper_spike_count offset")
    ap.add_argument("--max-pitch-cents", type=float, default=15.0,
                    help="max allowed pitch error in cents when --note is given (default 15)")
    ap.add_argument("--max-gate-click", type=float, default=None,
                    help="max allowed gate_delta_ratio (optional click guard)")
    ap.add_argument("--min-rms", type=float, default=None, help="minimum RMS dBFS (optional)")
    ap.add_argument("--min-harmonic-ratio", type=float, default=None,
                    help="minimum harmonic_ratio (optional tonal-purity guard)")
    ap.add_argument("--min-hnr-excl-sub", type=float, default=None,
                    help="minimum sub-octave-aware HNR dB (optional)")
    ap.add_argument("--max-peak", type=float, default=-0.05, help="max peak dBFS (default -0.05)")
    ap.add_argument("--max-true-peak", type=float, default=None,
                    help="max 4x oversampled true peak dBTP (optional)")
    ap.add_argument("--max-alias-dbc", type=float, default=None,
                    help="max Nyquist-folded aliasing proxy dBc (optional)")
    ap.add_argument("--max-sub-f0-alias-dbc", type=float, default=None,
                    help="max sub-f0 aliasing foldback dBc for f0>=500 Hz (optional)")
    ap.add_argument("--max-tail-ac", type=float, default=None,
                    help="max late-tail 2-60 ms autocorrelation peak (optional metallic guard)")
    ap.add_argument("--max-tail-ceps-z", type=float, default=None,
                    help="max late-tail cepstral peak z-score (optional metallic guard)")
    ap.add_argument("--max-tail-p2m-db", type=float, default=None,
                    help="max late-tail spectral peak-to-mean dB (optional)")
    ap.add_argument("--max-iacc-late", type=float, default=None,
                    help="max late-tail stereo IACC (optional, auto-enables --full-reverb)")
    ap.add_argument("--max-rt60-hf-ratio", type=float, default=None,
                    help="max RT60 8kHz/500Hz decay ratio (optional, auto-enables --full-reverb)")
    ap.add_argument("--min-ned-500ms", type=float, default=None,
                    help="min Abel-Huang echo density at 500 ms (optional, auto-enables --full-reverb)")
    ap.add_argument("--min-low-corr", type=float, default=None,
                    help="min <150 Hz L/R correlation (optional bass mono guard)")
    ap.add_argument("--min-low-corr-energy-pct", type=float, default=None,
                    help="only enforce --min-low-corr when <150 Hz energy >= pct (optional)")
    ap.add_argument("--min-decay-mono", type=float, default=None,
                    help="min tail decay monotonicity 0..1 (optional)")
    ap.add_argument("--max-zipper-clicks", type=int, default=None,
                    help="max isolated mid-sustain zipper/click windows (optional)")
    ap.add_argument("--max-local-zipper", type=int, default=None,
                    help="max local-neighborhood sustain zipper windows (optional)")
    ap.add_argument("--max-block-zipper", type=float, default=None,
                    help="max 96-frame control-rate block-boundary d2 ratio (optional)")
    ap.add_argument("--max-rms-spread", type=float, default=None,
                    help="sweep: max RMS spread (max - min) in dB (optional)")
    ap.add_argument("--max-lufs-spread", type=float, default=None,
                    help="sweep: max LUFS spread (max - min) in LU (optional)")
    ap.add_argument("--max-clip-samples", type=int, default=240,
                    help="max full-scale sample frames (default 240)")
    ap.add_argument("--max-dc", type=float, default=0.01, help="max |DC| (default 0.01)")
    ap.add_argument("--selftest", action="store_true", help="run analyzer selftest")
    ap.add_argument("--sweep", action="store_true", help="render + analyze a preset set")
    ap.add_argument("--reverb-probe", action="store_true",
                    help="render + analyze 3 short-gate pure-FDN/stage reverb IR probes")
    ap.add_argument("--hyperrealism-suite", action="store_true",
                    help="run 5-part hyperrealism verification suite")
    ap.add_argument("--strict", action="store_true",
                    help="hyperrealism-suite: exit 1 if any hyperrealism target is missed")
    ap.add_argument("--bin", default="build/celluloid86", help="binary for --sweep/--reverb-probe/--hyperrealism-suite")
    ap.add_argument("--presets", default="", help="comma-separated preset indices")
    ap.add_argument("--start", type=int, default=None, help="sweep start preset")
    ap.add_argument("--end", type=int, default=None, help="sweep end preset")
    ap.add_argument("--step", type=int, default=1, help="sweep step")
    ap.add_argument("--duration", type=float, default=2.5, help="sweep duration seconds")
    ap.add_argument("--velocity", type=int, default=110, help="sweep MIDI velocity")
    ap.add_argument("--jobs", type=int, default=min(4, os.cpu_count() or 1),
                    help="parallel workers (default min(4, cpus))")
    ap.add_argument("--check-pitch", action="store_true",
                    help="sweep: verify pitch against --note (tonal cues only)")
    ap.add_argument("--max-centroid", type=float, default=None,
                    help="sweep: optional upper bound on spectral centroid Hz")
    ap.add_argument("--json-out", default="", help="write full JSON report here")
    args = ap.parse_args(argv)

    if args.selftest:
        return selftest()
    if args.reverb_probe:
        return reverb_probe(args)
    if args.hyperrealism_suite:
        return hyperrealism_suite(args)
    if args.sweep:
        return sweep(args)
    if args.batch:
        return batch(args)
    if not args.files:
        ap.error("FILE.wav is required (or use --batch / --sweep / --reverb-probe / --hyperrealism-suite / --selftest)")
    path = args.files[0]
    if not os.path.isfile(path):
        print(f"ERROR  file not found: {path}", file=sys.stderr)
        return 2
    res = analyze_file(path, gate_ms=args.gate_ms, expected_note=args.note,
                       full_reverb=_needs_full_reverb(args),
                       strum_end_ms=args.strum_end_ms)
    res["failures"] = apply_checks(res, args)
    if args.json:
        print(json.dumps(res, indent=2))
    else:
        print(format_report(res))
    return 0 if not res.get("failures") else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
