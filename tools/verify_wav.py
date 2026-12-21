#!/usr/bin/env python3
"""verify_wav.py — standard-library WAV inspector for CELLULOID 86 renders.

Checks container integrity (raw RIFF + wave), format (PCM / 48 kHz / stereo /
16-bit), duration, level, DC, stereo width, hard clipping, silence, spectral
centroid (FFT subset), and end-of-file tail energy (click guard).

Exit code 0 when all checks pass, 1 when any check fails, 2 on usage/IO error.
No third-party modules are used.
"""
from __future__ import annotations

import argparse
import cmath
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wav_common import (EXPECTED_SAMPLE_RATE, db, decode_pcm16,
                        low_band_correlation, read_raw_chunks,
                        read_wave_frames, true_peak_dbtp, wav_format_issues)


def fft_power(samples, n=4096):
    """Iterative radix-2 FFT; returns magnitudes for bins 0..n/2."""
    if len(samples) < n:
        samples = list(samples) + [0.0] * (n - len(samples))
    else:
        samples = list(samples[:n])
    # Hann window reduces leakage.
    for i in range(n):
        samples[i] *= 0.5 - 0.5 * math.cos(2.0 * math.pi * i / (n - 1))
    # Bit-reversal permutation.
    j = 0
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j ^= bit
        if i < j:
            samples[i], samples[j] = samples[j], samples[i]
    length = 2
    while length <= n:
        ang = -2.0 * math.pi / length
        wlen = cmath.exp(1j * ang)
        half = length >> 1
        for i in range(0, n, length):
            w = 1.0 + 0.0j
            for k in range(half):
                u = samples[i + k]
                v = samples[i + k + half] * w
                samples[i + k] = u + v
                samples[i + k + half] = u - v
                w *= wlen
        length <<= 1
    mags = [0.0] * (n // 2 + 1)
    for k in range(n // 2 + 1):
        mags[k] = abs(samples[k])
    return mags


def main(argv=None):
    ap = argparse.ArgumentParser(description="Verify a CELLULOID 86 WAV render.")
    ap.add_argument("file", help="WAV file to inspect")
    ap.add_argument("--min-seconds", type=float, default=0.25, help="minimum duration (default 0.25 s)")
    ap.add_argument("--max-peak-db", type=float, default=-0.05,
                    help="maximum accepted peak in dBFS (default -0.05; above this counts as clipping)")
    ap.add_argument("--max-clip-samples", type=int, default=240,
                    help="maximum samples at full-scale count (default 240)")
    ap.add_argument("--max-silence-ratio", type=float, default=0.985,
                    help="maximum fraction of near-silent samples (default 0.985)")
    ap.add_argument("--min-rms-db", type=float, default=-50.0, help="minimum RMS level in dBFS")
    ap.add_argument("--tail-fail-db", type=float, default=-24.0,
                    help="fail when RMS of the last 50 ms exceeds this level (default -24 dBFS)")
    ap.add_argument("--max-true-peak-db", type=float, default=None,
                    help="optional maximum 4x oversampled true peak in dBTP")
    ap.add_argument("--min-low-corr", type=float, default=None,
                    help="optional minimum <150 Hz L/R correlation for bass mono safety")
    ap.add_argument("--allow-loud-tail", action="store_true", help="downgrade loud-tail failure to a warning")
    ap.add_argument("--json", action="store_true", help="emit JSON instead of text")
    args = ap.parse_args(argv)

    path = args.file
    if not os.path.isfile(path):
        print(f"ERROR  {path}: file not found", file=sys.stderr)
        return 2

    issues, info = read_raw_chunks(path)
    failures = list(issues)
    warnings = []

    # Independent wave-module view.
    try:
        frames, wave_frames, nch, sw, fr = read_wave_frames(path)
        if wav_format_issues(nch, sw, fr):
            failures.append(f"wave module sees {nch}ch/{sw * 8}bit/{fr}Hz "
                            f"(expected 2ch/16bit/{EXPECTED_SAMPLE_RATE}Hz)")
        if len(frames) != wave_frames * 4:
            failures.append(f"wave read {len(frames)} bytes, expected {wave_frames * 4}")
    except Exception as exc:  # noqa: BLE001
        failures.append(f"wave module could not read file: {exc}")
        frames = b""

    # Use the smaller of wave frames and raw data chunk frames.
    pcm_len = info.get("pcm_len", 0) or 0
    usable_bytes = min(len(frames), pcm_len - (pcm_len % 4)) if frames else 0
    if usable_bytes < 4:
        failures.append("no audio frames available")
        usable_bytes = 0
    nframes = usable_bytes // 4
    duration = nframes / float(EXPECTED_SAMPLE_RATE) if nframes else 0.0

    left, right = decode_pcm16(frames[:usable_bytes], 2)

    peak = 0
    clip_count = 0
    silence_count = 0
    sum_l = 0
    sum_r = 0
    sum_l2 = 0.0
    sum_r2 = 0.0
    sum_lr = 0.0
    sum_m2 = 0.0
    sum_s2 = 0.0
    max_delta = 0
    prev_l = left[0] if nframes else 0
    prev_r = right[0] if nframes else 0
    zc = 0
    prev = 0
    for i in range(nframes):
        l = left[i]
        r = right[i]
        al = -l if l < 0 else l
        ar = -r if r < 0 else r
        if al > peak:
            peak = al
        if ar > peak:
            peak = ar
        if al >= 32767 or ar >= 32767:
            clip_count += 1
        if al < 2 and ar < 2:
            silence_count += 1
        sum_l += l
        sum_r += r
        sum_l2 += float(l) * l
        sum_r2 += float(r) * r
        sum_lr += float(l) * r
        mf = 0.5 * (l + r)
        sf = 0.5 * (l - r)
        sum_m2 += mf * mf
        sum_s2 += sf * sf
        if i:
            dl = l - prev_l
            dr = r - prev_r
            adl = -dl if dl < 0 else dl
            adr = -dr if dr < 0 else dr
            ad = adl if adl > adr else adr
            if ad > max_delta:
                max_delta = ad
        prev_l = l
        prev_r = r
        m = (l + r) >> 1
        if i and ((m >= 0) != (prev >= 0)):
            zc += 1
        prev = m
    # Mono preview subset sampled across the file for spectral analysis.
    mono_for_fft = []
    if nframes:
        take = 4096
        start = max(0, min(nframes - take, nframes // 4))
        for i in range(start, min(nframes, start + take)):
            mono_for_fft.append((left[i] + right[i]) * 0.5 / 32768.0)

    peak_db = db(peak / 32768.0)
    tp_db = true_peak_dbtp(left, right, peak)
    rms_l = math.sqrt(sum_l2 / nframes) / 32768.0 if nframes else 0.0
    rms_r = math.sqrt(sum_r2 / nframes) / 32768.0 if nframes else 0.0
    rms = math.sqrt((sum_l2 + sum_r2) / (2.0 * nframes)) / 32768.0 if nframes else 0.0
    rms_db = db(rms)
    dc_l = (sum_l / nframes) / 32768.0 if nframes else 0.0
    dc_r = (sum_r / nframes) / 32768.0 if nframes else 0.0
    denom = math.sqrt(sum_l2 * sum_r2)
    correlation = (sum_lr / denom) if denom > 0 else 0.0
    width = max(0.0, 1.0 - correlation)  # 0 = mono, 1 = wide/decorrelated
    low_corr = low_band_correlation(left, right, EXPECTED_SAMPLE_RATE, 150.0) if nframes else 1.0
    side_mid_db = 10.0 * math.log10((sum_s2 / sum_m2) + 1e-18) if sum_m2 > 0 else -999.0
    max_step_db = db(max_delta / max(1, peak)) if peak > 0 else -999.0
    silence_ratio = silence_count / nframes if nframes else 1.0
    zcr_hz = (zc / 2.0) / duration if duration > 0 else 0.0

    # Spectral centroid from a 4096-point FFT subset (octave analysis, Hann windowed).
    centroid_hz = 0.0
    spectral_energy = 0.0
    if len(mono_for_fft) >= 64:
        mags = fft_power(mono_for_fft, 4096)
        num = 0.0
        den = 0.0
        for k in range(2, len(mags)):  # ignore DC and sub-40 Hz bins
            f = k * EXPECTED_SAMPLE_RATE / 4096.0
            m = mags[k]
            num += f * m
            den += m
            spectral_energy += m * m
        centroid_hz = (num / den) if den > 0 else 0.0

    # Tail guard: RMS and last-sample jump in the final 50 ms (2400 frames).
    tail_frames = min(nframes, 2400)
    tail_rms_db = -999.0
    tail_peak = 0
    end_jump = 0
    last_abs = 0
    if tail_frames:
        tl = 0.0
        tr = 0.0
        for i in range(nframes - tail_frames, nframes):
            l = left[i]
            r = right[i]
            tl += float(l) * l
            tr += float(r) * r
            if abs(l) > tail_peak:
                tail_peak = abs(l)
            if abs(r) > tail_peak:
                tail_peak = abs(r)
        tail_rms = math.sqrt((tl + tr) / (2.0 * tail_frames)) / 32768.0
        tail_rms_db = db(tail_rms)
        last_abs = max(abs(left[-1]), abs(right[-1]))
        # Delta on final 8 stereo samples.
        for i in range(max(1, nframes - 8), nframes):
            end_jump = max(end_jump, abs(left[i] - left[i - 1]), abs(right[i] - right[i - 1]))

    # ---------------- checks ----------------
    if duration < args.min_seconds:
        failures.append(f"duration {duration:.3f}s < minimum {args.min_seconds:.3f}s")
    if peak <= 0 or rms <= 0:
        failures.append("audio is silent (all samples zero)")
    if rms_db < args.min_rms_db:
        failures.append(f"RMS {rms_db:.2f} dBFS < minimum {args.min_rms_db:.2f} dBFS")
    if peak_db > args.max_peak_db:
        failures.append(f"peak {peak_db:.3f} dBFS exceeds {args.max_peak_db:.3f} dBFS (limiter/clipping guard)")
    if clip_count > args.max_clip_samples:
        failures.append(f"{clip_count} full-scale samples > {args.max_clip_samples} allowed")
    if silence_ratio > args.max_silence_ratio:
        failures.append(f"silence ratio {silence_ratio:.3f} > {args.max_silence_ratio:.3f}")
    if abs(dc_l) > 0.01 or abs(dc_r) > 0.01:
        failures.append(f"DC offset too high (L {dc_l:+.4f}, R {dc_r:+.4f}; limit +/-0.01)")
    if nframes and abs(left[-1]) > 2400 and abs(right[-1]) > 2400 and end_jump > 2400:
        failures.append(f"abrupt end-of-file jump (last={last_abs}, delta={end_jump})")
    if tail_rms_db > args.tail_fail_db:
        msg = f"loud tail: last 50 ms RMS {tail_rms_db:.1f} dBFS > {args.tail_fail_db:.1f} dBFS"
        if args.allow_loud_tail:
            warnings.append(msg + " (allowed)")
        else:
            failures.append(msg + " (possible truncated decay/click; use --allow-loud-tail or longer render)")
    if spectral_energy <= 0.0:
        failures.append("no spectral energy found")
    if args.max_true_peak_db is not None and tp_db > args.max_true_peak_db:
        failures.append(f"true peak {tp_db:.3f} dBTP exceeds {args.max_true_peak_db:.3f} dBTP")
    elif tp_db > -0.05:
        warnings.append(f"intersample true peak {tp_db:.2f} dBTP exceeds -0.05 dBTP")
    if args.min_low_corr is not None and low_corr < args.min_low_corr:
        failures.append(f"low-end (<150 Hz) correlation {low_corr:+.3f} < {args.min_low_corr:+.3f}")
    elif low_corr < 0.5:
        warnings.append(f"low-end (<150 Hz) correlation is weak ({low_corr:+.3f})")
    if correlation > 0.9999:
        warnings.append("channels are perfectly correlated (mono)")

    result = {
        "file": path,
        "passed": not failures,
        "failures": failures,
        "warnings": warnings,
        "duration_s": round(duration, 4),
        "frames": nframes,
        "peak_dbfs": round(peak_db, 3),
        "true_peak_dbtp": round(tp_db, 3),
        "rms_dbfs": round(rms_db, 3),
        "rms_l_dbfs": round(db(rms_l), 3),
        "rms_r_dbfs": round(db(rms_r), 3),
        "dc_l": round(dc_l, 6),
        "dc_r": round(dc_r, 6),
        "correlation": round(correlation, 4),
        "low_corr_150hz": round(low_corr, 4),
        "side_mid_db": round(side_mid_db, 2),
        "width": round(width, 4),
        "clip_samples": clip_count,
        "max_delta": int(max_delta),
        "max_step_db": round(max_step_db, 2),
        "silence_ratio": round(silence_ratio, 4),
        "zcr_hz": round(zcr_hz, 1),
        "spectral_centroid_hz": round(centroid_hz, 1),
        "tail_rms_dbfs": round(tail_rms_db, 2),
        "tail_peak": int(tail_peak),
        "last_abs": int(last_abs),
        "end_jump": int(end_jump),
        "file_size": info.get("file_size"),
        "riff_size": info.get("riff_size"),
        "chunks": info.get("chunks", []),
    }
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        status = "PASS" if not failures else "FAIL"
        print(f"{status}  {os.path.basename(path)}  {duration:.3f}s  {nframes} frames  "
              f"peak {peak_db:.2f} dBFS ({tp_db:.2f} dBTP)  rms {rms_db:.2f} dBFS")
        print(f"      width corr {correlation:+.3f} lo<150 {low_corr:+.3f} S/M {side_mid_db:+.1f} dB "
              f"({(1 - correlation) * 100:.0f}% decorrelated)  "
              f"DC L {dc_l:+.5f} R {dc_r:+.5f}  clip {clip_count}  silence {silence_ratio * 100:.1f}%")
        print(f"      centroid ~{centroid_hz:.0f} Hz  zcr ~{zcr_hz:.0f} Hz  max_step {max_step_db:.1f} dB  "
              f"tail(50ms) {tail_rms_db:.1f} dBFS  last |x| {last_abs}  end jump {end_jump}")
        for w in warnings:
            print(f"      WARN  {w}")
        for f in failures:
            print(f"      FAIL  {f}")
    return 0 if not failures else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
