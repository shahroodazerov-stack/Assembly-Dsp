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
import struct
import sys
import wave


def db(val: float) -> float:
    if val <= 0.0:
        return -999.0
    return 20.0 * math.log10(val)


def read_raw_chunks(path: str):
    """Parse RIFF chunks directly. Returns (issues, info)."""
    issues = []
    info = {}
    size = os.path.getsize(path)
    info["file_size"] = size
    if size < 12:
        return ["file too small for RIFF header"], info
    with open(path, "rb") as fh:
        data = fh.read()
    if data[0:4] != b"RIFF":
        issues.append("missing RIFF magic")
    if data[8:12] != b"WAVE":
        issues.append("missing WAVE magic")
    riff_size = struct.unpack_from("<I", data, 4)[0]
    info["riff_size"] = riff_size
    if riff_size + 8 != size:
        issues.append(f"RIFF size field {riff_size} + 8 != file size {size}")

    off = 12
    fmt = None
    pcm_off = None
    pcm_len = None
    chunks = []
    while off + 8 <= len(data):
        cid = data[off:off + 4]
        clen = struct.unpack_from("<I", data, off + 4)[0]
        body = off + 8
        end = body + clen
        chunks.append((cid.decode("latin-1"), clen, off))
        if cid == b"fmt ":
            if clen < 16 or body + clen > len(data):
                issues.append(f"fmt chunk length {clen} invalid")
            else:
                fmt = struct.unpack_from("<HHIIHH", data, body)
                fmt_raw = data[body:body + clen]
        elif cid == b"data":
            pcm_off = body
            pcm_len = clen
            if body + clen > len(data):
                issues.append(f"data chunk declares {clen} bytes, only {len(data) - body} available")
        if end > len(data):
            if cid != b"data":
                issues.append(f"chunk {cid!r} extends past end of file")
            break
        off = end + (clen & 1)
    info["chunks"] = [f"{c[0]}:{c[1]}" for c in chunks]
    if fmt is None:
        issues.append("missing fmt chunk")
    if pcm_off is None:
        issues.append("missing data chunk")
    if fmt is not None:
        audio_format, channels, rate, byte_rate, block_align, bits = fmt
        info["fmt"] = {
            "audio_format": audio_format,
            "channels": channels,
            "sample_rate": rate,
            "byte_rate": byte_rate,
            "block_align": block_align,
            "bits": bits,
        }
        if audio_format != 1:
            issues.append(f"audio format {audio_format} != PCM (1)")
        if channels != 2:
            issues.append(f"channels {channels} != 2")
        if rate != 48000:
            issues.append(f"sample rate {rate} != 48000")
        if bits != 16:
            issues.append(f"bits per sample {bits} != 16")
        if block_align != channels * bits // 8:
            issues.append(f"block align {block_align} != {channels * bits // 8}")
        if byte_rate != rate * block_align:
            issues.append(f"byte rate {byte_rate} != {rate * block_align}")
    if pcm_off is not None and pcm_len is not None:
        if pcm_len % 4 != 0:
            issues.append(f"data length {pcm_len} is not a multiple of 4 (stereo 16-bit frames)")
        if pcm_off + pcm_len < size:
            trailing = size - (pcm_off + pcm_len)
            # A trailing pad byte is legal; anything more is suspicious.
            if trailing > 1:
                issues.append(f"{trailing} unexpected trailing bytes after data chunk")
        info["pcm_offset"] = pcm_off
        info["pcm_len"] = pcm_len
    return issues, info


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
        with wave.open(path, "rb") as w:
            nch = w.getnchannels()
            sw = w.getsampwidth()
            fr = w.getframerate()
            nframes = w.getnframes()
            frames = w.readframes(nframes)
        if nch != 2 or sw != 2 or fr != 48000:
            failures.append(f"wave module sees {nch}ch/{sw * 8}bit/{fr}Hz (expected 2ch/16bit/48000Hz)")
        if len(frames) != nframes * 4:
            failures.append(f"wave read {len(frames)} bytes, expected {nframes * 4}")
    except Exception as exc:  # noqa: BLE001
        failures.append(f"wave module could not read file: {exc}")
        frames = b""
        nframes = 0

    # Use the smaller of wave frames and raw data chunk frames.
    pcm_len = info.get("pcm_len", 0) or 0
    usable_bytes = min(len(frames), pcm_len - (pcm_len % 4)) if frames else 0
    if usable_bytes < 4:
        failures.append("no audio frames available")
        usable_bytes = 0
    nframes = usable_bytes // 4
    duration = nframes / 48000.0 if nframes else 0.0

    samples = struct.unpack("<%dh" % (nframes * 2), frames[:usable_bytes]) if nframes else ()
    left = samples[0::2]
    right = samples[1::2]

    peak = 0
    clip_count = 0
    silence_count = 0
    sum_l = 0
    sum_r = 0
    sum_l2 = 0.0
    sum_r2 = 0.0
    sum_lr = 0.0
    zc = 0
    prev = 0
    last_mono = []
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
    rms_l = math.sqrt(sum_l2 / nframes) / 32768.0 if nframes else 0.0
    rms_r = math.sqrt(sum_r2 / nframes) / 32768.0 if nframes else 0.0
    rms = math.sqrt((sum_l2 + sum_r2) / (2.0 * nframes)) / 32768.0 if nframes else 0.0
    rms_db = db(rms)
    dc_l = (sum_l / nframes) / 32768.0 if nframes else 0.0
    dc_r = (sum_r / nframes) / 32768.0 if nframes else 0.0
    denom = math.sqrt(sum_l2 * sum_r2)
    correlation = (sum_lr / denom) if denom > 0 else 0.0
    width = max(0.0, 1.0 - correlation)  # 0 = mono, 1 = wide/decorrelated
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
            f = k * 48000.0 / 4096.0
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
        "rms_dbfs": round(rms_db, 3),
        "rms_l_dbfs": round(db(rms_l), 3),
        "rms_r_dbfs": round(db(rms_r), 3),
        "dc_l": round(dc_l, 6),
        "dc_r": round(dc_r, 6),
        "correlation": round(correlation, 4),
        "width": round(width, 4),
        "clip_samples": clip_count,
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
              f"peak {peak_db:.2f} dBFS  rms {rms_db:.2f} dBFS")
        print(f"      width corr {correlation:+.3f} ({(1 - correlation) * 100:.0f}% decorrelated)  "
              f"DC L {dc_l:+.5f} R {dc_r:+.5f}  clip {clip_count}  silence {silence_ratio * 100:.1f}%")
        print(f"      centroid ~{centroid_hz:.0f} Hz  zcr ~{zcr_hz:.0f} Hz  "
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
