#!/bin/sh
# mock_aplay.sh — stand-in for aplay used by the X11 smoke test.
# Consumes raw PCM from stdin in ~4 KiB chunks at roughly real-time pace
# (one 4096-byte block every 20 ms) and appends it to $MOCK_APLAY_OUT.
# Exit status 0 on EOF. No external tools beyond POSIX dd/tee/wc/sleep.
out="${MOCK_APLAY_OUT:-/tmp/celluloid_mock_aplay.raw}"
: > "$out" 2>/dev/null || exit 1
while :; do
    n=$(dd bs=4096 count=1 2>/dev/null | tee -a "$out" | wc -c | tr -d ' ')
    [ "${n:-0}" -eq 0 ] && break
    sleep 0.02
done
exit 0
