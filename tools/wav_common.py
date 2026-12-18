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
