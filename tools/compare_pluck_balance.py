"""Compare saved v8/v9 RTL captures and create fixed-volume / C4-matched A/Bs.

Run after measure_pluck_registers.py with separate v9 output directories and
check_pluck_register_captures.py --raw ...v9 --report ...v9.
"""
import csv
import importlib.util
import json
import re
from pathlib import Path

import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("measure",ROOT/"tools/measure_pluck_registers.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)


def main():
    oldraw=ROOT/"sim_out/pluck_registers_v8"
    newraw=ROOT/"sim_out/pluck_registers_v9"
    dest=ROOT/"docs/validation/pluck-balance-v9"
    dest.mkdir(exist_ok=True,parents=True)
    old=json.loads((ROOT/"docs/validation/pluck-registers-v8/metrics.json").read_text(encoding="utf-8"))
    new=json.loads((ROOT/"docs/validation/pluck-registers-v9/metrics.json").read_text(encoding="utf-8"))
    assert old["samples_per_capture"]==new["samples_per_capture"]
    n=new["samples_per_capture"]
    # Historical v8 sources need not match today's worktree; its raw captures
    # must still match their saved manifest.
    for raw in (oldraw,newraw):
        manifest=json.loads((raw/"capture_manifest.json").read_text(encoding="utf-8"))
        for name,digest in manifest["captures"].items():
            assert m.sha(raw/name)==digest, f"historical/current capture changed {name}"
    assert new["source_evidence"]["src/synth/voice.v"]==old["source_evidence"]["src/synth/voice.v"], "voice pipeline changed"
    assert new["source_evidence"]["src/synth/mix21.v"]==old["source_evidence"]["src/synth/mix21.v"], "mixer changed"
    gains={int(k):int(v) for k,v in re.findall(r"(\d+):\s*ks_note_gain=16'd(\d+)",
           (newraw/"pluck_register_functions.vh").read_text(encoding="utf-8"))}
    rows=[]
    for note,index in zip(m.NAMES,m.ORDER):
        a=next(r for r in old["measurements"] if r["note"]==note and r["scenario"]=="hold")
        b=next(r for r in new["measurements"] if r["note"]==note and r["scenario"]=="hold")
        measured=b["initial_dbfs"]-a["initial_dbfs"]
        target=20*np.log10(gains[index]/32768)
        assert abs(measured-target)<.025, f"gain error {note}"
        rows.append(dict(note=note,gain_q15=gains[index],applied_db=round(float(target),4),
                         measured_change_db=round(measured,4),
                         v8_initial_vs_c4_db=a["initial_vs_c4_db"],
                         v9_initial_vs_c4_db=b["initial_vs_c4_db"],
                         v8_held_drop20_from_gate_s=round(a["held_drop20_from_120ms_s"]+.12,4),
                         v9_held_drop20_from_gate_s=round(b["held_drop20_from_120ms_s"]+.12,4)))
    with (dest/"comparison.csv").open("w",newline="",encoding="utf-8-sig") as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
    fig,axes=plt.subplots(2,1,figsize=(12,8),layout="constrained")
    x=np.arange(21)
    axes[0].bar(x-.18,[r["v8_initial_vs_c4_db"] for r in rows],width=.36,label="v8")
    axes[0].bar(x+.18,[r["v9_initial_vs_c4_db"] for r in rows],width=.36,label="v9")
    axes[0].set_ylabel("Initial RMS vs each version's C4 (dB)")
    axes[0].set_title("Plucked-string register balance: limited voicing, not equal-loudness calibration")
    axes[0].legend();axes[0].grid(axis="y",alpha=.2)
    axes[1].plot(x,[r["applied_db"] for r in rows],"o-")
    axes[1].set_ylabel("Gain change vs v8 (dB)");axes[1].set_title("Only attenuation; string-loop decay and excitation unchanged")
    axes[1].grid(alpha=.2)
    for ax in axes: ax.set_xticks(x,m.NAMES,rotation=45)
    fig.savefig(dest/"balance_comparison.png",dpi=160);plt.close(fig)
    audio=newraw/"audio"
    c4=next(r for r in rows if r["note"]=="C4")
    match_gain=10**(-c4["applied_db"]/20)
    # Compare five pitches, old then new for each pitch. Keep raw same-volume
    # and an explicitly labeled listening-only C4-matched alternative.
    peaks={}
    for scenario,off in (("hold",0),("release",m.OFF)):
        for matched in (False,True):
            parts=[]
            for note in ("C3","C4","C5","A5","B5"):
                index=m.ORDER[m.NAMES.index(note)]
                for raw in (oldraw,newraw):
                    pcm=m.read_pcm(raw,index,off,16,n)[:,1].astype(float)
                    if matched and raw==newraw: pcm=np.rint(pcm*match_gain)
                    assert np.max(np.abs(pcm))<32767, "listening A/B would clip"
                    parts.extend([pcm.astype(np.int16),np.zeros(round(.3*m.FS),dtype=np.int16)])
            samples=np.concatenate(parts)
            name=f"AB_v8_v9_{scenario}_{'C4_matched_listening_only' if matched else 'same_volume5'}.wav"
            m.wav(audio/name,samples)
            peaks[name]=int(np.max(np.abs(samples.astype(np.int32))))
    result=dict(v8_spread_db=old["initial_spread_db"],v9_spread_db=new["initial_spread_db"],
                curve="-6 dB at C3 to 0 dB at B5, linear in semitone/dB",
                curve_is_measured_guitar_response=False,
                voice_and_mixer_sources_unchanged=True,
                listening_only_c4_matching_gain=match_gain,
                hardware_c4_matching_hint="v9 volume 7 vs v8 volume 5: C4 about +0.74 dB; approximate, not exact matching",
                audio_peaks=peaks,rows=rows)
    (dest/"comparison.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    print(f"PASS v8/v9 comparison: initial spread {old['initial_spread_db']:.3f} -> {new['initial_spread_db']:.3f} dB")
    print(f"Listening-only C4 match: v9 common gain {match_gain:.6f}, not applied to hardware")


if __name__=="__main__": main()
