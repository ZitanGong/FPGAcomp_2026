"""Convert a Standard MIDI File (or a simple note list) into the song event
table used by src/song/song_player.v.

Event word, 64 bit, written as one 16-hex-digit line for $readmemh:

    [63:48] t_delta_ms   milliseconds since the previous event
    [47:40] note         MIDI pitch; player only accepts C3..B5 (48..83)
    [39:32] dur          note length in 8 ms units
    [31:24] vel          velocity (kept for later, player ignores it today)
    [23:16] flags        bit0 = note event
    [15:0]  reserved

Only note timing, pitch and length are used: the instrument synthesises every
note in real time, nothing is sampled or replayed.

Usage:
    python tools/midi_to_song.py --mid "normal no more.mid" --name normal_no_more
    python tools/midi_to_song.py --notes scores/little_star.txt --name little_star
"""
import argparse
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NOTES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def note_name(n):
    return NOTES[n % 12] + str(n // 12 - 1)


def name_to_note(s):
    s = s.strip()
    letter = s[0].upper()
    idx = NOTES.index(letter)
    rest = s[1:]
    if rest.startswith("#"):
        idx += 1
        rest = rest[1:]
    elif rest.startswith("b"):
        idx -= 1
        rest = rest[1:]
    return idx + (int(rest) + 1) * 12


def read_vlq(buf, i):
    v = 0
    while True:
        c = buf[i]
        i += 1
        v = (v << 7) | (c & 0x7F)
        if not c & 0x80:
            return v, i


def parse_midi(path):
    """Return (division, tempo list, note list) with notes as (tick, note, vel)."""
    data = Path(path).read_bytes()
    if data[0:4] != b"MThd":
        raise SystemExit("not a MIDI file: %s" % path)
    hlen = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    if division >= 0x8000:
        raise SystemExit("SMPTE time division is not supported")
    pos = 8 + hlen
    tracks = []
    while pos < len(data) - 3:
        if data[pos:pos + 4] == b"MTrk":
            tl = int.from_bytes(data[pos + 4:pos + 8], "big")
            tracks.append(data[pos + 8:pos + 8 + tl])
            pos += 8 + tl
        else:
            cl = int.from_bytes(data[pos + 4:pos + 8], "big")
            pos += 8 + cl

    tempos = [(0, 500000)]
    raw = []
    for ti, t in enumerate(tracks):
        i = 0
        tick = 0
        run = None
        while i < len(t):
            dt, i = read_vlq(t, i)
            tick += dt
            st = t[i]
            if st == 0xFF:
                i += 1
                mt = t[i]
                i += 1
                ml, i = read_vlq(t, i)
                md = t[i:i + ml]
                i += ml
                if mt == 0x51 and ml == 3:
                    tempos.append((tick, int.from_bytes(md, "big")))
                if mt == 0x2F:
                    break
                continue
            if st in (0xF0, 0xF7):
                i += 1
                ml, i = read_vlq(t, i)
                i += ml
                continue
            if st & 0x80:
                run = st
                i += 1
            s = run
            hi = s & 0xF0
            ch = s & 0x0F
            if hi in (0x80, 0x90, 0xA0, 0xB0, 0xE0):
                a, b = t[i], t[i + 1]
                i += 2
                if hi == 0x90 and b > 0 and ch != 9:      # ignore drum channel
                    raw.append((ti, tick, a, b, 1))
                elif hi == 0x80 or (hi == 0x90 and b == 0):
                    raw.append((ti, tick, a, 0, 0))
            elif hi in (0xC0, 0xD0):
                i += 1
            else:
                i += 1

    # Pair note-on with the next matching note-off, per track and pitch. A FIFO
    # per pitch is needed: many MIDI rips emit a second note-on before the first
    # note-off, and a plain "last one wins" map would mis-pair those notes.
    from collections import deque
    notes = []
    open_notes = {}
    for ti, tick, pitch, vel, is_on in sorted(raw, key=lambda e: (e[1], -e[4])):
        key = (ti, pitch)
        if is_on:
            open_notes.setdefault(key, deque()).append((tick, vel))
        elif open_notes.get(key):
            start, v = open_notes[key].popleft()
            notes.append((start, pitch, v, tick))
    for (ti, pitch), pending in open_notes.items():
        while pending:
            start, v = pending.popleft()
            notes.append((start, pitch, v, start + division))
    notes.sort()
    return division, sorted(tempos), notes


def tick_to_ms(division, tempos, tick):
    ms = 0.0
    last = 0
    us = 500000
    for tk, uv in tempos:
        if tk >= tick:
            break
        ms += (tk - last) * us / division / 1000.0
        last = tk
        us = uv
    return ms + (tick - last) * us / division / 1000.0


def load_note_list(path):
    """Text format: 'C4 400' per line, R = rest, # = comment."""
    notes = []
    t = 0.0
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        line = line.split("#")[0].strip()
        if not line:
            continue
        parts = line.replace(",", " ").split()
        if len(parts) < 2:
            continue
        pitch = parts[0]
        dur = float(parts[1])
        if pitch.upper() != "R":
            notes.append((t, name_to_note(pitch), 100, t + dur))
        t += dur
    return notes


def next_pow2(n):
    p = 1
    while p < n:
        p <<= 1
    return p


def main():
    ap = argparse.ArgumentParser()
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--mid")
    src.add_argument("--notes")
    ap.add_argument("--name", required=True)
    ap.add_argument("--min", type=int, default=48)     # C3
    ap.add_argument("--max", type=int, default=83)     # B5
    ap.add_argument("--outdir", default=str(ROOT / "rom"))
    ap.add_argument("--listdir", default=str(ROOT / "scores"))
    args = ap.parse_args()

    if args.mid:
        division, tempos, raw = parse_midi(args.mid)
        notes = [(tick_to_ms(division, tempos, s), p, v, tick_to_ms(division, tempos, e))
                 for s, p, v, e in raw]
    else:
        notes = load_note_list(args.notes)

    dropped = [n for n in notes if not (args.min <= n[1] <= args.max)]
    kept = [n for n in notes if args.min <= n[1] <= args.max]
    kept.sort(key=lambda n: n[0])

    # A repeated pitch that starts exactly when the previous one ends would hold
    # the gate high and never re-articulate, so leave a small gap for those.
    GAP_MS = 30
    ends = {}
    trimmed = []
    for start, pitch, vel, end in kept:
        if pitch in ends and abs(ends[pitch] - start) < 1.0:
            prev_start, prev_vel, prev_end = trimmed[-1][0], trimmed[-1][2], trimmed[-1][3]
            if trimmed and trimmed[-1][1] == pitch:
                trimmed[-1] = (prev_start, pitch, prev_vel, max(prev_start + 20.0, start - GAP_MS))
        trimmed.append((start, pitch, vel, end))
        ends[pitch] = end
    kept = trimmed

    # The player advances with "milliseconds until the next event", which is more
    # direct for a streaming ROM: delta_k = T(k+1) - T(k), last event 0.
    starts = [int(round(n[0])) for n in kept]
    events = []
    for i, (start, pitch, vel, end) in enumerate(kept):
        dur_ms = max(8, int(round(end - start)))
        gap = (starts[i + 1] - starts[i]) if i + 1 < len(kept) else 0
        events.append((min(65535, max(0, gap)), pitch, min(255, max(1, dur_ms // 8)), vel))
    total_ms = int(round(max((n[3] for n in kept), default=0.0)))

    out_hex = Path(args.outdir) / ("song_%s.hex" % args.name)
    # Readable listing goes to <name>_events.txt: <name>.txt is reserved for the
    # hand-written note-list input format.
    out_txt = Path(args.listdir) / ("%s_events.txt" % args.name)
    Path(args.outdir).mkdir(parents=True, exist_ok=True)
    Path(args.listdir).mkdir(parents=True, exist_ok=True)
    with out_hex.open("w", encoding="ascii") as f:
        for delta, pitch, dur, vel in events:
            word = (delta << 48) | (pitch << 40) | (dur << 32) | (vel << 24) | (1 << 16)
            f.write("%016x\n" % word)
        # Pad to a power of two so the RTL ROM depth is a compile-time constant
        # and every unused entry is an explicit no-op event.
        depth = next_pow2(max(16, len(events) + 1))
        for _ in range(depth - len(events)):
            f.write("0000000000000000\n")
    with out_txt.open("w", encoding="utf-8") as f:
        t = 0
        for delta, pitch, dur, vel in events:
            t += delta
            f.write("%7d ms  %-4s  %4d ms  vel=%d\n" % (t, note_name(pitch), dur * 8, vel))

    print("events=%d  total=%.1f s  dropped(out of range)=%d" % (len(events), total_ms / 1000.0, len(dropped)))
    print("rom depth (padded) = %d" % depth)
    if dropped:
        print("dropped pitch range: %s..%s" % (note_name(min(p for _, p, _, _ in dropped)),
                                              note_name(max(p for _, p, _, _ in dropped))))
    print("wrote %s" % out_hex)
    print("wrote %s" % out_txt)


if __name__ == "__main__":
    main()
