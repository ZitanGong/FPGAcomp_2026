"""Measure production voice + mix21 RTL, without modifying synthesis sources.

Requires Python numpy/matplotlib and Icarus. Run from the repository root:
  python tools/measure_pluck_registers.py
Raw PCM/WAVs go to ignored sim_out; reports/figures go to docs/validation.
CE is accelerated after the initial 1024-clock excitation frame; separate
1024-clock captures verify 256 samples per note for held and early note-off.
This is an offline isolated-note audio test, not a whole-device latency test.
"""
import argparse
import csv
import hashlib
import json
import math
import re
import subprocess
import time
import wave
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
FS = 52500000 / 1024
ORDER = [4, 5, 6, 0, 1, 2, 3, 11, 12, 13, 7, 8, 9, 10, 18, 19, 20, 14, 15, 16, 17]
NAMES = [f"{n}{octave}" for octave in (3, 4, 5) for n in "CDEFGAB"]
OFF = round(.150 * FS)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def command(args, logfile):
    print("Running", Path(args[0]).name, logfile.name, flush=True)
    started = time.monotonic()
    with logfile.open("w", encoding="utf-8") as log:
        subprocess.run([str(a) for a in args], cwd=ROOT, stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    print(f"  finished in {time.monotonic()-started:.1f}s", flush=True)


def prepare(raw):
    synth = (ROOT / "src/synth/synth21.v").read_text(encoding="utf-8")
    functions = []
    for name in ("ks_note_gain", "ks_delay", "ks_loss_shift"):
        match = re.search(r"    function [^\n]*\b" + name + r";.*?endfunction", synth, re.S)
        if not match:
            raise RuntimeError(f"cannot extract production function {name}")
        functions.append(match.group())
    (raw / "pluck_register_functions.vh").write_text("\n".join(functions), encoding="utf-8")
    top = (ROOT / "src/top.v").read_text(encoding="utf-8")
    gain, shift = re.search(r"parameter GAIN=(\d+), parameter SHIFT=(\d+)", top).groups()
    volume = re.search(r"volume<=3'd(\d+)", top).group(1)
    return dict(mix_gain=int(gain), mix_shift=int(shift), volume=int(volume))


def simulate(raw, report, icarus, params, n, off, period, tag, first=0, last=21):
    image = raw / f"{tag}.vvp"
    sources = [ROOT / f"src/synth/{name}.v" for name in
               ("voice", "mix21", "adsr", "div16", "sine_rom")]
    command([icarus / "iverilog.exe", "-g2012", "-s", "tb_pluck_registers",
             "-I", raw, "-o", image,
             f"-Ptb_pluck_registers.N={n}", f"-Ptb_pluck_registers.OFF={off}",
             f"-Ptb_pluck_registers.PERIOD={period}",
             f"-Ptb_pluck_registers.FIRST={first}",f"-Ptb_pluck_registers.LAST={last}",
             f"-Ptb_pluck_registers.MIX_GAIN={params['mix_gain']}",
             f"-Ptb_pluck_registers.MIX_SHIFT={params['mix_shift']}",
             f"-Ptb_pluck_registers.VOLUME={params['volume']}",
             *sources, ROOT / "sim/tb_pluck_registers.sv"], report / f"{tag}_compile.log")
    command([icarus / "vvp.exe", "-i", image, f"+OUT={raw.as_posix()}"], report / f"{tag}.log")
    if "PASS tb_pluck_registers" not in (report / f"{tag}.log").read_text(encoding="utf-8"):
        raise AssertionError("missing simulation completion marker")


def read_pcm(raw, index, off, period, n):
    path = raw / f"note_{index:02d}_off{off}_p{period}.bin"
    data = np.fromfile(path, dtype="<i2")
    if data.size != n * 2:
        raise AssertionError(f"bad capture length {path}: {data.size}")
    return data.reshape(-1, 2)


def ac_rms(x):
    return float(np.std(x.astype(np.float64)))


def db(rms):
    # Explicit PCM-peak reference: full-scale sine RMS reads -3.0103 dBFS.
    return 20 * math.log10(max(rms, 1e-15) / 32768)


def envelope(x):
    width, hop = round(.050 * FS), round(.010 * FS)
    start = np.arange(0, len(x) - width + 1, hop)
    y = x.astype(np.float64)
    sums = np.r_[0, np.cumsum(y)]
    squares = np.r_[0, np.cumsum(y*y)]
    means = (sums[start+width] - sums[start]) / width
    rms = np.sqrt(np.maximum(0, (squares[start+width]-squares[start])/width-means*means))
    return (start+width/2)/FS, rms


def crossing(t, rms, reference, start, drop):
    # First of three consecutive windows below threshold; timestamp uses
    # window center. This is a measured broadband envelope crossing, not RT60.
    below = (t >= start) & (rms <= reference * 10**(-drop/20))
    for i in range(len(t)-2):
        if below[i:i+3].all():
            return round(float(t[i] - start), 4)
    return None


def metrics(data, off):
    row = {}
    x = data[:, 1]
    initial = ac_rms(x[round(.020*FS):round(.120*FS)])
    t, env = envelope(x)
    row["initial_rms_lsb"] = round(initial, 5)
    row["initial_dbfs"] = round(db(initial), 3)
    row["peak_dbfs"] = round(db(float(np.max(np.abs(x.astype(np.int32))))), 3)
    row["pcm_peak_lsb"] = int(np.max(np.abs(x.astype(np.int32))))
    row["rail_samples"] = int(np.count_nonzero((x == 32767) | (x == -32768)))
    row["last_nonzero_s"] = round(float(np.flatnonzero(x)[-1]/FS), 6) if np.any(x) else None
    # Held crossing times measured from end of the initial reference window.
    for drop in (20, 30):
        row[f"held_drop{drop}_from_120ms_s"] = crossing(t, env, initial, .120, drop) if not off else None
    if off:
        # Gate boundary is sample OFF. Use the preceding 50ms for reference;
        # first eligible window is fully after the boundary (+25ms center).
        release_time = off / FS
        release_rms = ac_rms(x[off-round(.050*FS):off])
        row["release_reference_dbfs"] = round(db(release_rms), 3)
        valid_t = t >= release_time+.025
        for drop in (20, 30):
            row[f"release_drop{drop}_s"] = crossing(t[valid_t], env[valid_t], release_rms, release_time, drop)
    else:
        row["release_reference_dbfs"] = None
        row["release_drop20_s"] = row["release_drop30_s"] = None
    return row, t, env


def wav(path, samples):
    with wave.open(str(path), "wb") as f:
        f.setparams((1, 2, round(FS), 0, "NONE", "not compressed"))
        f.writeframes(np.asarray(samples, dtype="<i2").tobytes())


def analyze(raw, report, n, params, evidence, version="v8"):
    rows, captures, curves = [], {}, {}
    for label, off in (("hold", 0), ("release", OFF)):
        for note, index in zip(NAMES, ORDER):
            data = read_pcm(raw, index, off, 16, n)
            values, t, env = metrics(data, off)
            row = dict(note=note, physical_index=index, scenario=label, **values)
            # Pre-mixer RMS separates string/voice behavior from mixer rounding.
            row["voice_initial_dbfs"] = round(db(ac_rms(data[round(.02*FS):round(.12*FS), 0])), 3)
            rows.append(row)
            captures[(label, note)] = data
            curves[(label, note)] = (t, env)
    for label in ("hold", "release"):
        subset = [r for r in rows if r["scenario"] == label]
        reference = next(r["initial_dbfs"] for r in subset if r["note"] == "C4")
        for row in subset:
            row["initial_vs_c4_db"] = round(row["initial_dbfs"]-reference, 3)
    # Short cadence checks cover all notes, excitation and note-off. The early
    # 128-frame note-off is a cadence equivalence probe, not the 150ms test.
    for off in (0,128):
        check_n = 256
        for note, index in zip(NAMES, ORDER):
            actual = read_pcm(raw, index, off, 1024, check_n)
            fast = captures[("hold",note)][:check_n] if not off else read_pcm(raw,index,off,16,check_n)
            if not np.array_equal(actual, fast):
                raise AssertionError(f"accelerated/1024-clock capture mismatch off={off} {note}")
    # Independently verify binary lane pairing and exact mixer math on every
    # sample, including sign-aware rounding and saturation.
    volume_gain = [0,1,2,4,8,14,18,24][params["volume"]]
    total = 0
    for data in captures.values():
        v = data[:,0].astype(np.int64)
        product = v * params["mix_gain"] * volume_gain
        shift = params["mix_shift"]+3
        expected = np.clip((product+(1 << (shift-1))-(product<0)) >> shift, -32768,32767)
        if not np.array_equal(expected, data[:,1]):
            raise AssertionError("mixer PCM lane alignment/arithmetic mismatch")
        total += len(data)
    hold = [r for r in rows if r["scenario"] == "hold"]
    spread = max(r["initial_dbfs"] for r in hold)-min(r["initial_dbfs"] for r in hold)
    adjacent = []
    for a,b in zip(hold,hold[1:]):
        adjacent.append(dict(pair=f"{a['note']}->{b['note']}",
                             initial_delta_db=round(b["initial_dbfs"]-a["initial_dbfs"],3)))
    result = dict(version=version,kind="isolated production voice + production mix21 RTL, not hardware recording",
                  sample_rate_hz=FS, duration_s=n/FS, samples_per_capture=n,
                  release_sample=OFF, release_s=OFF/FS, **params,
                  initial_reference_window_s=[.02,.12], envelope_window_s=.05,
                  envelope_hop_samples=round(.01*FS), crossing_consecutive_windows=3,
                  dbfs_reference="RMS or sample-peak amplitude divided by 32768; no per-note normalization",
                  held_time_origin_s=.120,
                  release_reference="AC RMS of 50 ms immediately before gate-off",
                  accelerated_ce_period=16, initial_ce_period=1024,
                  cadence_check=dict(period=1024,hold_samples_per_note=256,
                                     early_release_sample=128,early_release_samples_per_note=256,
                                     all_21_notes_bit_exact=True),
                  exact_mixer_samples_checked=total, initial_spread_db=round(spread,3),
                  adjacent_notes=adjacent, source_evidence=evidence, measurements=rows)
    (report / "metrics.json").write_text(json.dumps(result,indent=2,ensure_ascii=False)+"\n", encoding="utf-8")
    with (report / "metrics.csv").open("w",newline="",encoding="utf-8-sig") as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0])); writer.writeheader(); writer.writerows(rows)
    fig, ax = plt.subplots(2,1,figsize=(12,8),layout="constrained")
    names=np.arange(21)
    ax[0].bar(names,[r["initial_vs_c4_db"] for r in hold],color="#237aaf")
    ax[0].axhline(0,color="gray",lw=.8); ax[0].set_ylabel("Initial RMS relative to C4 (dB)")
    ax[0].set_title(f"{version} isolated-note output: production gains, volume {params['volume']}, no clip normalization")
    release=[r for r in rows if r["scenario"]=="release"]
    ax[1].plot(names,[r["held_drop20_from_120ms_s"] for r in hold],"o-",label="Held: -20 dB from t=120 ms")
    ax[1].plot(names,[r["release_drop20_s"] for r in release],"s-",label="Released: -20 dB from gate-off")
    ax[1].set_ylabel("Time (s)"); ax[1].legend(); ax[1].grid(alpha=.2)
    for a in ax: a.set_xticks(names,NAMES,rotation=45)
    fig.savefig(report / "register_overview.png",dpi=160); plt.close(fig)
    fig, axes=plt.subplots(2,2,figsize=(13,8),layout="constrained")
    colors=plt.colormaps["turbo"](np.linspace(.03,.97,21))
    curve_rows=[]
    for rownum,label in enumerate(("hold","release")):
        for note,color in zip(NAMES,colors):
            t,e=curves[(label,note)]
            ref=next(r["initial_rms_lsb"] for r in rows if r["scenario"]==label and r["note"]==note)
            level=20*np.log10(np.maximum(e,1e-10)/32768)
            relative=20*np.log10(np.maximum(e,1e-10)/ref)
            axes[rownum,0].plot(t,level,color=color,lw=1,label=note)
            axes[rownum,1].plot(t,relative,color=color,lw=1)
            for ti,ei,li in zip(t,e,level):
                curve_rows.append(dict(scenario=label,note=note,time_s=round(float(ti),6),
                                       ac_rms_lsb=round(float(ei),6),dbfs=round(float(li),4)))
        for col in (0,1):
            a=axes[rownum,col]; a.set_xlim(0,3); a.set_ylim((-95,-15) if col==0 else (-60,10))
            a.set_xlabel("Time since gate-on (s)"); a.set_ylabel("dBFS" if col==0 else "dB relative to own initial RMS")
            a.set_title(f"{label}: {'absolute level' if col==0 else 'normalized decay'}"); a.grid(alpha=.2)
            if label=="release": a.axvline(OFF/FS,color="black",ls="--",lw=.8)
    axes[0,0].legend(ncol=3,fontsize=7)
    fig.savefig(report / "decay_curves.png",dpi=160); plt.close(fig)
    with (report / "envelopes.csv").open("w",newline="",encoding="utf-8") as f:
        writer=csv.DictWriter(f,fieldnames=list(curve_rows[0]));writer.writeheader();writer.writerows(curve_rows)
    audio=raw / "audio";audio.mkdir(exist_ok=True)
    for label in ("hold","release"):
        parts=[]
        for note in NAMES:
            x=captures[(label,note)][:,1]
            wav(audio / f"{note}_{label}.wav",x)
            # Full 5.2s clips, then .3s of silence, ascending pitch order.
            parts.extend([x,np.zeros(round(.3*FS),dtype=np.int16)])
        wav(audio / f"all21_{label}_fixed_gain.wav",np.concatenate(parts))
    (audio / "README.txt").write_text(
        "RTL simulation, not hardware recording. All files use final mixer PCM, fixed gain, no normalization.\n"
        f"Order: {' '.join(NAMES)}. Each note {n/FS:.6f}s, then 0.3s silence.\n"
        f"Nominal fs={FS}Hz; WAV header rounds to {round(FS)}Hz.\n"
        "Quiet level is intentional: do not normalize files separately when comparing registers.\n",encoding="utf-8")
    print(f"PASS analysis: {total:,} exact mixer sample checks, initial spread {spread:.3f} dB",flush=True)
    for r in hold:
        rel=next(v for v in release if v["note"]==r["note"])
        print(f"{r['note']}: {r['initial_vs_c4_db']:+.2f}dB; held20={r['held_drop20_from_120ms_s']}s release20={rel['release_drop20_s']}s")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--icarus",type=Path,default=ROOT.parent/"tmp/piano-iverilog/bin")
    parser.add_argument("--raw",type=Path,default=ROOT/"sim_out/pluck_registers_v8")
    parser.add_argument("--report",type=Path,default=ROOT/"docs/validation/pluck-registers-v8")
    parser.add_argument("--skip-sim",action="store_true")
    parser.add_argument("--smoke",action="store_true",help="Only 2048 accelerated held samples, no analysis")
    parser.add_argument("--workers",type=int,default=14,help="Concurrent simulator processes; lower on smaller machines")
    parser.add_argument("--label",default="v8",help="Report version label")
    args=parser.parse_args()
    raw,report=args.raw.resolve(),args.report.resolve()
    raw.mkdir(parents=True,exist_ok=True);report.mkdir(parents=True,exist_ok=True)
    params=prepare(raw)
    paths=["src/synth/voice.v","src/synth/mix21.v","src/synth/synth21.v","src/top.v",
           "src/synth/adsr.v","src/synth/div16.v","src/synth/sine_rom.v","rom/timbres4.hex",
           "sim/tb_pluck_registers.sv","tools/measure_pluck_registers.py"]
    evidence={p:sha(ROOT/p) for p in paths}
    manifest=raw/"capture_manifest.json"
    n=round(5.2*FS)
    if args.skip_sim:
        previous=json.loads(manifest.read_text(encoding="utf-8"))
        if previous["source_evidence"]!=evidence or previous["params"]!=params or previous["n"]!=n:
            raise AssertionError("capture source/parameter manifest changed; rerun simulation")
        for filename,digest in previous["captures"].items():
            if sha(raw/filename)!=digest: raise AssertionError(f"capture hash mismatch: {filename}")
    else:
        if args.smoke:
            simulate(raw,report,args.icarus,params,2048,0,16,"smoke")
            return
        jobs=[]
        for off,label in ((0,"hold"),(OFF,"release")):
            for first in range(0,21,3):
                jobs.append((n,off,16,f"{label}_{first:02d}",first,min(first+3,21)))
        jobs.extend([(256,0,1024,"hold_real_cadence"),(256,128,1024,"release_real_cadence"),
                     (256,128,16,"release_fast_cadence")])
        with ThreadPoolExecutor(max_workers=max(1,args.workers)) as pool:
            futures=[pool.submit(simulate,raw,report,args.icarus,params,*job) for job in jobs]
            for future in futures: future.result()
        captures={p.name:sha(p) for p in raw.glob("note_*.bin")}
        manifest.write_text(json.dumps(dict(source_evidence=evidence,params=params,n=n,captures=captures),indent=2)+"\n",encoding="utf-8")
    analyze(raw,report,n,params,evidence,args.label)


if __name__=="__main__":
    main()
