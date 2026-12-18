#!/usr/bin/env python3
"""verify_presets.py — validate the 4096-cue CELLULOID 86 preset listing.

Usage:
    tools/verify_presets.py --bin build/celluloid86
    tools/verify_presets.py --list-file build/presets.txt

Preferred line format (pipe separated):
    0000 | AWE | Amber Cathedral | Standing ... — warm felted piano ...
Fallback formats: tab-separated, or 2+ spaces between fields.

Checks: 4096 lines, indices 0..4095 in order, exactly 16 feels, 256 cues per
feel, 4096 unique names, 4096 unique descriptions, and a scene/texture split.
Exit 0 when valid, 1 on validation failure, 2 on usage / IO / binary errors.
"""
from __future__ import annotations

import argparse
import collections
import os
import re
import subprocess
import sys

EXPECTED_TOTAL = 4096
EXPECTED_FEELS = 16
EXPECTED_PER_FEEL = 256
DASH_SPLIT = re.compile(r"\s+(?:\u2014|\u2013|--|-)\s+")


def parse_line(line: str):
    """Return (index, feel, name, desc) or None when the line is not an entry.

    Raises ValueError when the line looks like an entry but is malformed.
    """
    raw = line.rstrip("\r\n")
    stripped = raw.strip()
    if not stripped:
        return None

    # Strip an optional leading list marker/bullet or bracket around the index.
    work = stripped
    if work.startswith(("-", "*", "\u2022")):
        work = work.lstrip("-*\u2022 ").strip()

    # Find the leading index (0000..4095). Lines without a leading digit are
    # treated as headers/footers unless they clearly look like broken entries.
    m = re.match(r"^\[?(\d{1,5})\]?(.*)$", work)
    if not m:
        if re.search(r"\|\s*\d+\s*\|", work):
            raise ValueError(f"unparseable entry line: {raw[:100]}")
        return None
    idx = int(m.group(1))
    rest = m.group(2).lstrip()
    # Non-tabular lines with an out-of-range leading number ("4096 cues ...",
    # summary footers) are not preset entries; skip them quietly.
    if not (0 <= idx < EXPECTED_TOTAL) and "|" not in work and "\t" not in work:
        return None
    # Remove decorative separators right after the index.
    rest = re.sub(r"^[\s|:;\-\[\]]+", "", rest)

    if "|" in work:
        parts = [p.strip() for p in work.split("|")]
        # Drop a leading empty part if the line began with "|".
        if parts and parts[0] == "" and len(parts) >= 5:
            parts = parts[1:]
        if len(parts) == 4:
            return idx, parts[1], parts[2], parts[3]
        if len(parts) == 3:
            first = parts[0].strip()
            m3 = re.match(r"^\[?(\d{1,5})\]?\s+(\S.*)$", first)
            if m3:
                # "[0000] FEEL | Name | Description" variant.
                return int(m3.group(1)), m3.group(2).strip(), parts[1], parts[2]
            if first.lstrip("[").rstrip("]").isdigit():
                return int(first.strip(" []")), parts[1], parts[2], ""
        if len(parts) > 4:
            # Description may itself contain a pipe; keep the remainder joined.
            return idx, parts[1], parts[2], " | ".join(parts[3:])
        raise ValueError(f"pipe line has {len(parts)} fields (need 3-4): {raw[:100]}")

    if "\t" in work:
        parts = [p.strip() for p in work.split("\t") if p.strip() != ""]
        # Drop the standalone index part if present.
        if parts and parts[0].lstrip("[").rstrip("]").isdigit() and len(parts) >= 4:
            parts = parts[1:]
        if len(parts) >= 3:
            return idx, parts[0], parts[1], " ".join(parts[2:])
        raise ValueError(f"tab line has too few fields: {raw[:100]}")

    if " \u00b7 " in work:
        # Middle-dot table variant: IDX · FEEL · Name · Description
        parts = [p.strip() for p in work.split("\u00b7")]
        if len(parts) >= 4 and parts[0].lstrip("[").rstrip("]").isdigit():
            return int(parts[0].strip(" []")), parts[1], parts[2], " \u00b7 ".join(parts[3:])
        raise ValueError(f"middle-dot line has too few fields: {raw[:100]}")

    # 2+ spaces / multiple whitespace columns: IDX  FEEL  NAME  DESCRIPTION
    cols = re.split(r"\s{2,}|\t+", rest)
    cols = [c.strip() for c in cols if c.strip()]
    if len(cols) >= 3:
        return idx, cols[0], cols[1], "  ".join(cols[2:])
    # Single-space fallback: IDX FEEL NAME... — split first token as feel.
    bits = rest.split(None, 1)
    if len(bits) == 2 and re.match(r"^[A-Za-z][A-Za-z0-9 &/'-]{1,24}$", bits[0]):
        raise ValueError(f"line lacks name/description columns: {raw[:100]}")
    raise ValueError(f"unparseable entry line: {raw[:100]}")


def load_listing(args):
    if args.list_file:
        with open(args.list_file, "r", encoding="utf-8", errors="replace") as fh:
            return fh.read(), f"file:{args.list_file}"
    binary = args.bin
    if not os.path.isfile(binary):
        raise OSError(f"binary not found: {binary}")
    proc = subprocess.run([binary, "--list"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
    if proc.returncode != 0:
        raise OSError(f"{binary} --list exited {proc.returncode}: {proc.stderr.decode('utf-8', 'replace')[:300]}")
    return proc.stdout.decode("utf-8", errors="replace"), f"binary:{binary}"


def main(argv=None):
    ap = argparse.ArgumentParser(description="Validate the CELLULOID 86 preset listing.")
    ap.add_argument("--bin", default="build/celluloid86", help="path to the celluloid86 binary")
    ap.add_argument("--list-file", default=None, help="use a saved --list output instead of running the binary")
    ap.add_argument("--show", type=int, default=12, help="how many problem lines to print (default 12)")
    ap.add_argument("--quiet", action="store_true", help="only print the final summary")
    args = ap.parse_args(argv)

    try:
        text, source = load_listing(args)
    except Exception as exc:  # noqa: BLE001
        print(f"ERROR  {exc}", file=sys.stderr)
        return 2

    entries = []
    problems = []
    skipped = 0
    for lineno, line in enumerate(text.splitlines(), 1):
        try:
            parsed = parse_line(line)
        except ValueError as exc:
            problems.append(f"line {lineno}: {exc}")
            continue
        if parsed is None:
            skipped += 1
            continue
        entries.append(parsed)

    # Structural checks.
    if len(entries) != EXPECTED_TOTAL:
        problems.append(f"expected {EXPECTED_TOTAL} entries, found {len(entries)}")

    indices = [e[0] for e in entries]
    if len(set(indices)) != len(indices):
        dupes = [i for i, c in collections.Counter(indices).items() if c > 1]
        problems.append(f"duplicate indices: {dupes[:10]}")
    if len(entries) == EXPECTED_TOTAL and indices != list(range(EXPECTED_TOTAL)):
        first_bad = next((i for i, v in enumerate(indices) if i != v), None)
        problems.append(f"indices are not sequential 0..{EXPECTED_TOTAL - 1} (first mismatch at position {first_bad}: {indices[first_bad] if first_bad is not None else '?'})")
    if indices and (min(indices) < 0 or max(indices) >= EXPECTED_TOTAL):
        problems.append(f"index out of range: min {min(indices)}, max {max(indices)}")

    feel_counts = collections.OrderedDict()
    for e in entries:
        feel = e[1].strip()
        feel_counts[feel] = feel_counts.get(feel, 0) + 1
    if len(feel_counts) != EXPECTED_FEELS:
        problems.append(f"expected {EXPECTED_FEELS} feels, found {len(feel_counts)}: {list(feel_counts)}")
    for feel, count in feel_counts.items():
        if count != EXPECTED_PER_FEEL:
            problems.append(f"feel {feel!r} has {count} cues (expected {EXPECTED_PER_FEEL})")
        if not feel:
            problems.append("empty feel name")

    names = [e[2].strip() for e in entries]
    descs = [e[3].strip() for e in entries]
    empty_names = sum(1 for n in names if not n)
    if empty_names:
        problems.append(f"{empty_names} entries have an empty preset name")
    name_counts = collections.Counter(names)
    dup_names = [n for n, c in name_counts.items() if c > 1]
    if dup_names:
        problems.append(f"{len(dup_names)} duplicate preset names (e.g. {dup_names[:5]})")
    name_counts_ci = collections.Counter(n.casefold() for n in names if n)
    dup_names_ci = [n for n, c in name_counts_ci.items() if c > 1]
    if dup_names_ci:
        problems.append(f"{len(dup_names_ci)} duplicate preset names ignoring case (e.g. {dup_names_ci[:5]})")

    empty_descs = sum(1 for d in descs if not d)
    if empty_descs:
        problems.append(f"{empty_descs} entries have an empty description")
    desc_counts = collections.Counter(descs)
    dup_descs = [d for d, c in desc_counts.items() if c > 1]
    if dup_descs:
        problems.append(f"{len(dup_descs)} duplicate descriptions (e.g. {[d[:50] for d in dup_descs[:3]]})")

    # Scene / texture split: prefer the U+2014 em dash from the contract, but
    # accept en dash or hyphen separators for hand-made listings.
    split_ok = 0
    em_dash = 0
    split_bad = []
    for e in entries:
        d = e[3]
        if "\u2014" in d:
            em_dash += 1
        parts = DASH_SPLIT.split(d, maxsplit=1)
        if len(parts) == 2 and parts[0].strip() and parts[1].strip():
            split_ok += 1
            if not d.rstrip().endswith("."):
                split_bad.append((e[0], "description does not end with a period"))
        else:
            split_bad.append((e[0], "missing scene/texture dash split"))
    if split_bad:
        problems.append(f"{len(split_bad)} descriptions lack a scene/texture split (e.g. {split_bad[:3]})")
    if entries and em_dash < len(entries):
        problems.append(f"only {em_dash}/{len(entries)} descriptions use the em dash (U+2014) separator")

    # Contiguous feel blocks are expected from index = cat*256 + ...; allow any
    # order of feel labels but each label must occupy one contiguous 256 block.
    seen_blocks = set()
    order = []
    for e in entries:
        if not order or order[-1] != e[1]:
            if e[1] in seen_blocks:
                problems.append(f"feel {e[1]!r} appears in non-contiguous blocks")
                break
            seen_blocks.add(e[1])
            order.append(e[1])

    ok = not problems
    if not args.quiet or not ok:
        for p in problems[:args.show]:
            print(f"FAIL  {p}")
        if len(problems) > args.show:
            print(f"FAIL  ... and {len(problems) - args.show} more problems")
    if ok:
        print(f"PASS  presets: {len(entries)} cues, {len(feel_counts)} feels x {EXPECTED_PER_FEEL}, "
              f"{len(name_counts)} unique names, {len(descs_and_unique(descs))} unique descriptions, "
              f"{split_ok}/{len(entries)} scene/texture splits ({em_dash} em dash)")
        # Compact per-feel summary.
        if not args.quiet:
            summary = ", ".join(f"{i + 1:02d} {f}({c})" for i, (f, c) in enumerate(feel_counts.items()))
            print(f"      feels: {summary}")
            if skipped:
                print(f"      ignored {skipped} header/footer/blank lines ({source})")
    else:
        print(f"FAIL  presets: {len(entries)} entries, {len(feel_counts)} feels, "
              f"{len(name_counts)} unique names, {len(descs)} descriptions; {len(problems)} problem(s) [{source}]")
    return 0 if ok else 1


def descs_and_unique(descs):
    return set(descs)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
