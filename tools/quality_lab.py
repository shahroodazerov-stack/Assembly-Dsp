#!/usr/bin/env python3
"""quality_lab.py — objective sound-realism and quality analysis for CELLULOID 86.

Standard library only (no numpy).  Three modes:

  quality_lab.py FILE.wav [options]
      Full quality report for one render: loudness/dynamics, stereo field,
      spectral balance, pitch accuracy, harmonic vs inharmonic energy (tonal
      purity / aliasing proxy), attack, release decay shape, click and
      discontinuity guards, and noise floor.

  quality_lab.py --sweep [options]
      Render a representative set of presets with build/celluloid86 and print
      a compact aggregate table (min/median/max) plus per-cue outliers.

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
import stat
import statistics
import struct
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

FS = 48000
EPS = 1e-12


# ---------------------------------------------------------------------------
# small helpers
# ---------------------------------------------------------------------------
def db(x: float) -> float:
    if x <= 0.0:
        return -999.0
    return 20.0 * math.log10(x)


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
# WAV loading
# ---------------------------------------------------------------------------
def load_wav(path: str):
    issues = []
    with wave.open(path, "rb") as w:
        nch = w.getnchannels()
        sw = w.getsampwidth()
        fr = w.getframerate()
        nframes = w.getnframes()
        raw = w.readframes(nframes)
    if nch != 2:
        issues.append(f"channels {nch} != 2")
    if sw != 2:
        issues.append(f"sample width {sw * 8} != 16 bits")
    if fr != FS:
        issues.append(f"sample rate {fr} != {FS}")
    data = array.array("h")
    data.frombytes(raw)
    if sys.byteorder != "little":
        data.byteswap()
    if nch != 2:
        # still analyze what we can as mono pairs
        left = data[0::1] if len(data) else array.array("h")
        right = left
    else:
        left = data[0::2]
        right = data[1::2]
    return left, right, fr, nch, issues


# ---------------------------------------------------------------------------
# core waveform analysis
# ---------------------------------------------------------------------------
def analyze_samples(left, right, sr: int, gate_s: float | None,
                    expected_note: float | None = None) -> dict:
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

    # envelope hop windows (10 ms)
    hop = max(1, int(round(0.010 * sr)))
    env_sq = []
    env_max = []
    acc_sq = 0.0
    acc_max = 0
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

    last_l = None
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
        l2 = float(l) * l
        r2 = float(r) * r
        sum_l2 += l2
        sum_r2 += r2
        sum_lr += float(l) * r
        m = (l + r) * 0.5
        sum_mono2 += m * m
        acc_sq += (l2 + r2) * 0.5
        if al > acc_max:
            acc_max = al
        if ar > acc_max:
            acc_max = ar
        acc_n += 1
        if acc_n >= hop:
            env_sq.append(acc_sq / acc_n)
            env_max.append(acc_max)
            acc_sq = 0.0
            acc_max = 0
            acc_n = 0

        # deltas (max over L/R)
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
            if gate_lo <= i < gate_hi:
                if ad > gate_delta_max_abs:
                    gate_delta_max_abs = ad
                d2 = dl - prev_dl
                dr2 = dr - prev_dr
                ad2 = abs(d2) if abs(d2) > abs(dr2) else abs(dr2)
                if ad2 > gate_delta_max:
                    gate_delta_max = ad2
            if i >= 2:
                d2l = dl - prev_dl
                d2r = dr - prev_dr
                a2 = abs(d2l) if abs(d2l) > abs(d2r) else abs(d2r)
                if a2 > max_d2:
                    max_d2 = a2
                sum_d2_2 += float(d2l) * d2l + float(d2r) * d2r
                d2_count += 2
            prev_dl = dl
            prev_dr = dr
        prev_l = l
        prev_r = r
    if acc_n > 0:
        env_sq.append(acc_sq / acc_n)
        env_max.append(acc_max)

    peak_lin = peak_abs / 32768.0
    peak_dbfs = db(peak_lin)
    rms_l = math.sqrt(sum_l2 / n) / 32768.0
    rms_r = math.sqrt(sum_r2 / n) / 32768.0
    rms = math.sqrt((sum_l2 + sum_r2) / (2.0 * n)) / 32768.0
    rms_dbfs = db(rms)
    mono_rms = math.sqrt(sum_mono2 / n) / 32768.0
    dc_l = (sum_l / n) / 32768.0
    dc_r = (sum_r / n) / 32768.0
    denom = math.sqrt(sum_l2 * sum_r2)
    corr = (sum_lr / denom) if denom > 0 else 0.0
    corr = max(-1.0, min(1.0, corr))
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
        if abs(l) > tail_peak:
            tail_peak = abs(l)
        if abs(r) > tail_peak:
            tail_peak = abs(r)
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
    seg = [x - (sum(seg) / N) for x in seg]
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
    band_power = {name: 0.0 for _, _, name in band_edges}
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
    centroid_hz = (num / den) if den > 0 else 0.0
    band_db = {name: (10.0 * math.log10(v / total_p + EPS) if total_p > 0 else -999.0)
               for name, v in band_power.items()}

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
    #    fundamental (accurate to a few cents and immune to sub-octave picking).
    pitch_hz = None
    pitch_conf = 0.0
    pitch_method = "autocorr"
    spectral_hz = None
    spec_prom = 0.0
    if expected_note is not None and not silent:
        N2 = 16384
        st2 = int(0.20 * n)
        if st2 + N2 > n:
            st2 = max(0, n - N2)
        seg2 = []
        mean2 = 0.0
        for i in range(N2):
            idx = st2 + i
            v = ((left[idx] + right[idx]) * 0.5 / 32768.0) if idx < n else 0.0
            seg2.append(v)
            mean2 += v
        mean2 /= N2
        hw2 = hann(N2)
        spec2 = [complex((seg2[i] - mean2) * hw2[i], 0.0) for i in range(N2)]
        fft(spec2)
        mags2 = [abs(spec2[k]) for k in range(N2 // 2 + 1)]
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

    # harmonic vs inharmonic energy (using pitch when confident)
    inharmonic_db = None
    harmonic_ratio = None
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
        "rms_dbfs": round(rms_dbfs, 3),
        "rms_l_dbfs": round(db(rms_l), 3),
        "rms_r_dbfs": round(db(rms_r), 3),
        "crest_db": round(crest_db, 2),
        "clip_samples": clip_samples,
        "silent_samples_ratio": round(silent_ratio, 4),
        "silent": bool(silent),
        "dc_l": round(dc_l, 6),
        "dc_r": round(dc_r, 6),
        "correlation": round(corr, 4),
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
        "clicks": {
            "max_sample_delta": int(max_delta),
            "max_step_db": round(max_step_db, 2),
            "max_d2_ratio": round(max_d2_ratio, 2),
            "gate_delta_ratio": round(gate_delta_ratio, 3) if gate_delta_ratio is not None else None,
            "gate_step_db": round(gate_step_db, 2) if gate_step_db is not None else None,
            "gate_d2_ratio": round(gate_d2_ratio, 2) if gate_d2_ratio is not None else None,
        },
        "spectrum": {
            "centroid_hz": round(centroid_hz, 1),
            "flatness": round(spectral_flatness, 4),
            "bands_db": {k: round(v, 2) for k, v in band_db.items()},
            "harmonic_ratio": round(harmonic_ratio, 4) if harmonic_ratio is not None else None,
            "inharmonic_db": round(inharmonic_db, 2) if inharmonic_db is not None else None,
        },
        "pitch": pitch_info,
        "failures": failures,
    }


def analyze_file(path: str, gate_ms: float | None = None,
                 expected_note: float | None = None) -> dict:
    try:
        left, right, sr, nch, issues = load_wav(path)
    except Exception as exc:  # noqa: BLE001
        return {"file": path, "failures": [f"could not read WAV: {exc}"]}
    gate_s = gate_ms / 1000.0 if gate_ms is not None else None
    res = analyze_samples(left, right, sr, gate_s, expected_note)
    res["file"] = path
    res["file_bytes"] = os.path.getsize(path)
    res["format_issues"] = issues
    if issues:
        res["failures"] = list(dict.fromkeys(issues + res.get("failures", [])))
    return res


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
    lines = []
    status = "PASS" if not r["failures"] else "FAIL"
    lines.append(f"{status}  {os.path.basename(r['file'])}  {r['duration_s']:.2f}s  "
                 f"peak {r['peak_dbfs']:.2f} dBFS  rms {r['rms_dbfs']:.2f} dBFS  "
                 f"crest {r['crest_db']:.1f} dB")
    lines.append(f"  stereo: corr {r['correlation']:+.3f} width {r['width']:.2f} "
                 f"mono-fold {r['mono_fold_db']:+.1f} dB  DC L {r['dc_l']:+.5f} R {r['dc_r']:+.5f}")
    lines.append(f"  dynamics: short-term p95/med/p5 "
                 f"{r['short_term_rms']['p95_dbfs']:.1f}/{r['short_term_rms']['median_dbfs']:.1f}/"
                 f"{r['short_term_rms']['p5_dbfs']:.1f} dBFS  noise floor {r['noise_floor_dbfs']:.1f} dBFS  "
                 f"sustain mod {e['sustain_modulation_db']:.2f} dB")
    pitch_txt = "-"
    if p.get("hz"):
        pitch_txt = f"{p['hz']:.2f} Hz ({p.get('nearest_note', '?')} {p.get('cents_from_nearest', 0):+.1f} c), conf {p['confidence']:.2f}"
        if "cents_error" in p:
            pitch_txt += f", error {p['cents_error']:+.2f} c vs note {p['expected_note']}"
    lines.append(f"  spectrum: centroid {s['centroid_hz']:.0f} Hz  flatness {s['flatness']:.3f}  "
                 f"harmonic {s['harmonic_ratio'] if s['harmonic_ratio'] is not None else '-'}  "
                 f"inharmonic {s['inharmonic_db'] if s['inharmonic_db'] is not None else '-'} dB")
    lines.append(f"  bands dB: " + " ".join(f"{k} {v:.0f}" for k, v in s["bands_db"].items()))
    lines.append(f"  pitch: {pitch_txt}")
    lines.append(f"  envelope: attack10-90 {e['attack_ms_10_90']:.0f} ms  peak {e['time_to_peak_ms']:.0f} ms  "
                 f"release {e['release_slope_db_per_s'] if e['release_slope_db_per_s'] is not None else '-'} dB/s  "
                 f"R2 {e['release_r2'] if e['release_r2'] is not None else '-'}  "
                 f"t-40dB {e['time_to_minus40db_ms'] if e['time_to_minus40db_ms'] is not None else '-'} ms")
    lines.append(f"  clicks: gate_delta_ratio {c['gate_delta_ratio']}  gate_step {c['gate_step_db']} dB  "
                 f"max_step {c['max_step_db']} dB  max_d2_ratio {c['max_d2_ratio']}  "
                 f"tail50ms {r['tail_last50ms_dbfs']:.1f} dBFS")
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

    print(f"\nSELFTEST  PASS={passed}  FAIL={fails}")
    return 0 if fails == 0 else 1


# ---------------------------------------------------------------------------
# sweep mode
# ---------------------------------------------------------------------------
DEFAULT_SWEEP = [0, 173, 373, 512, 589, 741, 888, 1029, 1069, 1290, 1479,
                 1578, 1599, 1869, 1880, 2133, 2192, 2335, 2389, 2560, 2770,
                 2851, 2917, 2937, 3089, 3308, 3328, 3594, 3669, 4062, 4095]


def render_one(bin_path: str, preset: int, out_path: str, note: int, velocity: int,
               duration: float, gate_ms: int | None) -> tuple[int, str]:
    cmd = [bin_path, "--render", out_path, "--preset", str(preset),
           "--note", str(note), "--velocity", str(velocity),
           "--duration", f"{duration:.2f}"]
    if gate_ms is not None:
        cmd += ["--gate-ms", str(gate_ms)]
    proc = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    return proc.returncode, proc.stderr


def _sweep_worker(task):
    (bin_path, preset, wav, note, velocity, duration, gate_arg, gate_ms,
     expected_note) = task
    rc, err = render_one(bin_path, preset, wav, note, velocity, duration, gate_arg)
    if rc != 0 or not os.path.exists(wav):
        return {"preset": preset, "file": f"preset_{preset}",
                "failures": [f"render failed rc={rc}: {err.strip()[:160]}"]}
    res = analyze_file(wav, gate_ms=gate_ms, expected_note=expected_note)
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
    results = []
    with tempfile.TemporaryDirectory(prefix="celluloid_sweep_") as td:
        tasks = [(bin_path, p, os.path.join(td, f"p{p:04d}.wav"), sweep_note,
                  args.velocity, duration, args.gate_ms, gate_ms,
                  sweep_note if args.check_pitch else None) for p in presets]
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
            if isinstance(v, (int, float)) and not isinstance(v, bool):
                out.append(float(v))
        return out

    metrics = {
        "peak_dbfs": (["peak_dbfs"], "dBFS"),
        "rms_dbfs": (["rms_dbfs"], "dBFS"),
        "crest_db": (["crest_db"], "dB"),
        "centroid_hz": (["spectrum", "centroid_hz"], "Hz"),
        "width": (["width"], ""),
        "correlation": (["correlation"], ""),
        "gate_delta_ratio": (["clicks", "gate_delta_ratio"], ""),
        "release_slope_db_per_s": (["envelope", "release_slope_db_per_s"], "dB/s"),
        "inharmonic_db": (["spectrum", "inharmonic_db"], "dB"),
    }
    if args.check_pitch:
        metrics["pitch_cents_error"] = (["pitch", "cents_error"], "c")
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
        r["failures"] = list(dict.fromkeys(fails))
        if r["failures"]:
            summary["failures"].append({"preset": r.get("preset"), "failures": r["failures"]})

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
        print(f"  {name:24s} min {a['min']:>9.2f}  median {a['median']:>9.2f}  max {a['max']:>9.2f} {a['unit']}")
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
    path, gate_ms, expected_note = task
    return analyze_file(path, gate_ms=gate_ms, expected_note=expected_note)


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
    tasks = [(f, args.gate_ms, args.note) for f in files]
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
# main
# ---------------------------------------------------------------------------
def main(argv=None) -> int:
    ap = argparse.ArgumentParser(
        description="CELLULOID 86 objective audio-quality analyzer (stdlib only).",
        epilog="Examples:\n"
               "  quality_lab.py build/preview.wav --note 60 --gate-ms 5600\n"
               "  quality_lab.py --batch build/*.wav --max-gate-click 2.5 --jobs 4\n"
               "  quality_lab.py --selftest\n"
               "  quality_lab.py --sweep --start 0 --end 4095 --step 256 --json-out sweep.json\n")
    ap.add_argument("files", nargs="*", help="WAV file(s) to analyze")
    ap.add_argument("--batch", action="store_true", help="analyze every given file and summarize")
    ap.add_argument("--json", action="store_true", help="emit JSON")
    ap.add_argument("--note", type=int, default=None,
                    help="expected MIDI note for pitch-error check")
    ap.add_argument("--gate-ms", type=float, default=None,
                    help="note-off time in ms (default 70%% of duration, like --render)")
    ap.add_argument("--max-pitch-cents", type=float, default=15.0,
                    help="max allowed pitch error in cents when --note is given (default 15)")
    ap.add_argument("--max-gate-click", type=float, default=None,
                    help="max allowed gate_delta_ratio (optional click guard)")
    ap.add_argument("--min-rms", type=float, default=None, help="minimum RMS dBFS (optional)")
    ap.add_argument("--min-harmonic-ratio", type=float, default=None,
                    help="minimum harmonic_ratio (optional tonal-purity guard)")
    ap.add_argument("--max-peak", type=float, default=-0.05, help="max peak dBFS (default -0.05)")
    ap.add_argument("--max-clip-samples", type=int, default=240,
                    help="max full-scale sample frames (default 240)")
    ap.add_argument("--max-dc", type=float, default=0.01, help="max |DC| (default 0.01)")
    ap.add_argument("--selftest", action="store_true", help="run analyzer selftest")
    ap.add_argument("--sweep", action="store_true", help="render + analyze a preset set")
    ap.add_argument("--bin", default="build/celluloid86", help="binary for --sweep")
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
    ap.add_argument("--json-out", default="", help="sweep: write full JSON here")
    args = ap.parse_args(argv)

    if args.selftest:
        return selftest()
    if args.sweep:
        return sweep(args)
    if args.batch:
        return batch(args)
    if not args.files:
        ap.error("FILE.wav is required (or use --batch / --sweep / --selftest)")
    path = args.files[0]
    if not os.path.isfile(path):
        print(f"ERROR  file not found: {path}", file=sys.stderr)
        return 2
    res = analyze_file(path, gate_ms=args.gate_ms, expected_note=args.note)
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
