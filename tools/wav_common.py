#!/usr/bin/env python3
"""wav_common.py — shared WAV parsing helpers for CELLULOID 86 tools.

Provides RIFF chunk validation, wave-module frame reading, 16-bit PCM decoding,
format checks and load_wav()/db() for verify_wav.py and quality_lab.py.
Standard library only.
"""
from __future__ import annotations

import array
import math
import os
import struct
import sys
import wave

EXPECTED_SAMPLE_RATE = 48000


def db(val: float) -> float:
    """Convert a linear amplitude to dBFS (-999.0 for silence)."""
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
        if rate != EXPECTED_SAMPLE_RATE:
            issues.append(f"sample rate {rate} != {EXPECTED_SAMPLE_RATE}")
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


def read_wave_frames(path: str):
    """Read PCM frame bytes with the wave module.

    Returns (raw_frames, nframes, channels, sample_width, sample_rate).
    Raises on files the wave module cannot open.
    """
    with wave.open(path, "rb") as w:
        nch = w.getnchannels()
        sw = w.getsampwidth()
        fr = w.getframerate()
        nframes = w.getnframes()
        frames = w.readframes(nframes)
    return frames, nframes, nch, sw, fr


def decode_pcm16(raw: bytes, channels: int = 2):
    """Decode little-endian signed 16-bit PCM bytes into (left, right).

    For non-stereo input the decoded samples are returned for both channels.
    """
    data = array.array("h")
    data.frombytes(raw)
    if sys.byteorder != "little":
        data.byteswap()
    if channels != 2:
        left = data
        right = data
    else:
        left = data[0::2]
        right = data[1::2]
    return left, right


def wav_format_issues(channels: int, sample_width: int, sample_rate: int) -> list[str]:
    """Return deviations from stereo 16-bit 48 kHz PCM."""
    issues = []
    if channels != 2:
        issues.append(f"channels {channels} != 2")
    if sample_width != 2:
        issues.append(f"sample width {sample_width * 8} != 16 bits")
    if sample_rate != EXPECTED_SAMPLE_RATE:
        issues.append(f"sample rate {sample_rate} != {EXPECTED_SAMPLE_RATE}")
    return issues


def load_wav(path: str):
    """Decode a WAV file for analysis.

    Returns (left, right, sample_rate, channels, issues) where issues lists
    format deviations from stereo 16-bit 48 kHz PCM.
    """
    raw, _nframes, nch, sw, fr = read_wave_frames(path)
    left, right = decode_pcm16(raw, nch)
    return left, right, fr, nch, wav_format_issues(nch, sw, fr)


def _normalize_polyphase(phases):
    return tuple(tuple(c / sum(p) for c in p) for p in phases)


# Official ITU-R BS.1770-4 Annex 2 48-tap (4-phase x 12-tap) polyphase FIR,
# normalized to exact unit DC gain per phase.
BS1770_TP_PHASES = _normalize_polyphase([
    (0.0017089843750, 0.0109863281250, -0.0196533203125, 0.0332031250000,
     -0.0594482421875, 0.1373291015625, 0.9721679687500, -0.1022949218750,
     0.0476074218750, -0.0266113281250, 0.0148925781250, -0.0083007812500),
    (-0.0291748046875, 0.0292968750000, -0.0517578125000, 0.0891113281250,
     -0.1665039062500, 0.4650878906250, 0.7797851562500, -0.2003173828125,
     0.1015625000000, -0.0582275390625, 0.0330810546875, -0.0189208984375),
    (-0.0189208984375, 0.0330810546875, -0.0582275390625, 0.1015625000000,
     -0.2003173828125, 0.7797851562500, 0.4650878906250, -0.1665039062500,
     0.0891113281250, -0.0517578125000, 0.0292968750000, -0.0291748046875),
    (-0.0083007812500, 0.0148925781250, -0.0266113281250, 0.0476074218750,
     -0.1022949218750, 0.9721679687500, 0.1373291015625, -0.0594482421875,
     0.0332031250000, -0.0196533203125, 0.0109863281250, 0.0017089843750),
])
_TP_MAX_L1 = max(sum(abs(c) for c in ph) for ph in BS1770_TP_PHASES)


def true_peak_dbtp(left, right, sample_peak_abs: int | None = None) -> float:
    """Compute exact 4x-oversampled true peak (ITU-R BS.1770-4) in dBTP."""
    n = min(len(left), len(right))
    if n == 0:
        return -999.0
    if sample_peak_abs is None:
        sample_peak_abs = 0
        for i in range(n):
            al = -left[i] if left[i] < 0 else left[i]
            ar = -right[i] if right[i] < 0 else right[i]
            if al > sample_peak_abs:
                sample_peak_abs = al
            if ar > sample_peak_abs:
                sample_peak_abs = ar
    if sample_peak_abs <= 0:
        return -999.0
    # L1-norm bound guarantees any window below thresh cannot beat sample_peak_abs.
    thresh = max(1, int(sample_peak_abs / _TP_MAX_L1) - 1)
    windows = []
    for i in range(n):
        al = -left[i] if left[i] < 0 else left[i]
        ar = -right[i] if right[i] < 0 else right[i]
        if al >= thresh or ar >= thresh:
            lo = 0 if i < 6 else i - 6
            hi = n if i + 7 > n else i + 7
            if windows and lo <= windows[-1][1]:
                windows[-1] = (windows[-1][0], hi)
            else:
                windows.append((lo, hi))
    max_tp = float(sample_peak_abs)
    for lo, hi in windows:
        for ch in (left, right):
            for idx in range(lo, hi):
                s0 = ch[idx - 6] if idx >= 6 else 0
                s1 = ch[idx - 5] if idx >= 5 else 0
                s2 = ch[idx - 4] if idx >= 4 else 0
                s3 = ch[idx - 3] if idx >= 3 else 0
                s4 = ch[idx - 2] if idx >= 2 else 0
                s5 = ch[idx - 1] if idx >= 1 else 0
                s6 = ch[idx]
                s7 = ch[idx + 1] if idx + 1 < n else 0
                s8 = ch[idx + 2] if idx + 2 < n else 0
                s9 = ch[idx + 3] if idx + 3 < n else 0
                s10 = ch[idx + 4] if idx + 4 < n else 0
                s11 = ch[idx + 5] if idx + 5 < n else 0
                for ph in BS1770_TP_PHASES:
                    v = (s0 * ph[0] + s1 * ph[1] + s2 * ph[2] + s3 * ph[3] +
                         s4 * ph[4] + s5 * ph[5] + s6 * ph[6] + s7 * ph[7] +
                         s8 * ph[8] + s9 * ph[9] + s10 * ph[10] + s11 * ph[11])
                    if v < 0.0:
                        v = -v
                    if v > max_tp:
                        max_tp = v
    return db(max_tp / 32768.0)


def biquad_lp_coeffs(fc: float, sr: int, q: float = 0.7071067811865476):
    """Return normalized DF2T biquad LPF coefficients (b0, b1, b2, a1, a2)."""
    w0 = 2.0 * math.pi * fc / sr
    cw = math.cos(w0)
    sw = math.sin(w0)
    alpha = sw / (2.0 * q)
    a0 = 1.0 + alpha
    b0 = ((1.0 - cw) * 0.5) / a0
    b1 = (1.0 - cw) / a0
    return b0, b1, b0, (-2.0 * cw) / a0, (1.0 - alpha) / a0


def low_band_correlation(left, right, sr: int, fc: float = 150.0) -> float:
    """Measure L/R Pearson correlation below fc Hz via 2-pole Butterworth LPF."""
    n = min(len(left), len(right))
    if n == 0:
        return 1.0
    b0, b1, b2, a1, a2 = biquad_lp_coeffs(fc, sr)
    zl1 = zl2 = zr1 = zr2 = 0.0
    sum_l2 = sum_r2 = sum_lr = 0.0
    for i in range(n):
        xl = left[i]
        yl = b0 * xl + zl1
        zl1 = b1 * xl - a1 * yl + zl2
        zl2 = b2 * xl - a2 * yl

        xr = right[i]
        yr = b0 * xr + zr1
        zr1 = b1 * xr - a1 * yr + zr2
        zr2 = b2 * xr - a2 * yr

        sum_l2 += yl * yl
        sum_r2 += yr * yr
        sum_lr += yl * yr
    denom = math.sqrt(sum_l2 * sum_r2)
    if denom <= 1e-12:
        return 1.0
    return max(-1.0, min(1.0, sum_lr / denom))

