"""Bit-exact string-loop audit; model output is not a hardware recording.

Run from the repository root:
  python tools/analyze_pluck_tail.py --out sim_out/pluck_analysis
Renders C4 A/B WAVs at the nearest integer sample rate (51270 Hz).
The RTL regression independently exercises the actual voice pipeline.
"""
import argparse
import csv
import json
import math
from array import array
from pathlib import Path
import wave

FS = 52500000 / 1024
# Physical voice order, matching synth21.v.
NOTES = ["F3", "G3", "A3", "B3", "C3", "D3", "E3", "F4", "G4", "A4", "B4",
         "C4", "D4", "E4", "F5", "G5", "A5", "B5", "C5", "D5", "E5"]
DELAYS = [293, 261, 232, 207, 391, 348, 310, 146, 130, 116, 103, 195, 174, 155,
          73, 65, 58, 51, 97, 87, 77]
SHIFTS = [7] * 7 + [8] * 7 + [9, 9, 9, 10, 9, 9, 9]


def signed16(n):
    return n if n < 32768 else n - 65536


def render(delay, shift, fixed, release_sample=None, release_drop=1):
    lfsr = 0xACE1 if delay == 348 else 0xACE1 ^ delay
    z1 = 0
    mem = []
    for _ in range(delay):
        sample = signed16(lfsr)
        excitation = (sample + z1) >> 1
        mem.append(excitation << (8 if fixed else 0))
        z1 = sample
        feedback = ((lfsr >> 15) ^ (lfsr >> 13) ^ (lfsr >> 12) ^ (lfsr >> 10)) & 1
        lfsr = ((lfsr << 1) | feedback) & 65535
    ptr = z1 = peak = quiet = 0
    samples = []
    stop = None
    for n in range(round(8 * FS)):
        value = mem[ptr]
        s = shift if release_sample is None or n < release_sample else max(2, shift - release_drop)
        pair = value + z1
        if fixed:
            average = (pair + int(pair < 0)) >> 1
            mag = abs(average)
            loss = 0 if mag == 0 else ((mag - 1) >> s) + 1
            mem[ptr] = average - (loss if average >= 0 else -loss)
            out = value >> 8
            peak = max(peak, abs(value))
            if ptr == delay - 1:
                quiet = quiet + 1 if peak < 8 * 256 else 0
                peak = 0
                if quiet == 4:
                    stop = n + 1
                    out = 0
        else:
            average = pair >> 1
            mem[ptr] = average - (average >> s)
            out = value
            if abs(value) < 8 and abs(z1) < 8:
                stop = n + 1
                out = 0
        samples.append(out)
        if stop is not None:
            break
        z1 = value
        ptr = (ptr + 1) % delay
    if stop is None:
        raise AssertionError(f"string failed to discharge: D={delay}, S={shift}")
    residual = max(map(abs, mem)) / (256 if fixed else 1)
    return samples, stop, residual


def ac_rms_at(samples, milliseconds):
    start = round(milliseconds * FS / 1000)
    segment = samples[start:start + round(0.05 * FS)]
    if not segment:
        return 0.0
    mean = sum(segment) / len(segment)
    return math.sqrt(sum((x - mean) ** 2 for x in segment) / len(segment))


def write_wav(path, samples):
    # Same fixed gain for A/B, no per-clip normalization or reverb.
    pcm = array("h", [round(x * 0.25) for x in samples])
    pcm.extend([0] * max(0, round(5 * FS) - len(pcm)))
    with wave.open(str(path), "wb") as target:
        target.setparams((1, 2, round(FS), 0, "NONE", "not compressed"))
        target.writeframes(pcm.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=Path("sim_out/pluck_analysis"))
    parser.add_argument("--release-drop", type=int, choices=[0,1,2], default=1,
                        help="note-off loss shift reduction; v7=1, v6=2")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    rows = []
    for note, delay, shift in zip(NOTES, DELAYS, SHIFTS):
        row = dict(note=note, delay=delay, loss_shift=shift)
        reference_release = None
        for fixed, label, release, drop in [(False, "old_hold", None, 2), (True, "new_hold", None, args.release_drop),
                                            (True, "v6_release_150ms", 7690, 2),
                                            (True, "new_release_150ms", 7690, args.release_drop)]:
            samples, stop, residual = render(delay, shift, fixed, release, drop)
            if label == "v6_release_150ms":
                reference_release = samples
            if label == "new_release_150ms":
                assert samples[:7690] == reference_release[:7690], "note-on/held sound changed"
                if args.release_drop < 2:
                    assert stop > len(reference_release), "release did not become longer"
            row[label + "_samples"] = stop
            row[label + "_ms"] = round(stop * 1000 / FS, 3)
            row[label + "_residual_peak"] = round(residual, 6)
            if fixed and residual >= 8:
                raise AssertionError("audible buffer remained at termination")
            if note == "C4":
                write_wav(args.out / ("c4_" + label + "_MODEL.wav"), samples)
                row[label + "_ac_rms"] = {
                    str(ms): round(ac_rms_at(samples, ms), 4) for ms in [50, 500, 1000, 2000, 3000]
                }
        rows.append(row)
    report = {"sample_rate": FS, "kind": "bit-exact model, not a hardware recording",
              "release_drop": args.release_drop, "reference_v6_release_drop": 2, "notes": rows}
    (args.out / "pluck_tail.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    flat_fields = [key for key in rows[0] if not key.endswith("_ac_rms")]
    with (args.out / "pluck_tail.csv").open("w", newline="", encoding="utf-8") as target:
        writer = csv.DictWriter(target, fieldnames=flat_fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)
    for label in ["old_hold", "new_hold", "v6_release_150ms", "new_release_150ms"]:
        values = [row[label + "_ms"] for row in rows]
        print(f"{label}: {min(values):.3f} .. {max(values):.3f} ms (21 notes)")
    print(f"PASS model: all 21 strings terminate quietly; reports in {args.out}")


if __name__ == "__main__":
    main()
