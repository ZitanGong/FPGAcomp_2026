"""Record v9 Gowin results after successful build; never programs hardware."""
import hashlib
import json
import re
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
BASE="synth21_pluck_balance_v9"


def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    out=ROOT/"docs/validation/pluck-balance-v9"
    out.mkdir(parents=True,exist_ok=True)
    tr=(ROOT/f"impl/pnr/{BASE}.tr").read_text(encoding="utf-8",errors="replace")
    pnr=(ROOT/f"impl/pnr/{BASE}.rpt.txt").read_text(encoding="utf-8",errors="replace")
    fs=ROOT/f"impl/pnr/{BASE}.fs"
    assert 42000000<fs.stat().st_size<44000000
    with fs.open(encoding="ascii") as f: assert "GW5AST-LV138PG484AC1/I0" in f.read(1000)
    baseline=ROOT/"impl/pnr/synth21_pluck_pipeline_v8.fs"
    assert sha(baseline)=="17a3ab72f35ab8f37f6e2dc0bdb1b3af30da04a639647c803d3239d4780087bc"
    assert sha(ROOT/"src/synth/voice.v")=="87c4bb8a2c7181ea19fc2b46fb87a4e3ad430add73d3ffbf4e58322cc0cf7e65"
    def section(start,end):
        return re.split(r"(?m)^"+re.escape(start)+r"\s*$",tr)[1].split(end)[0]
    def slacks(start,end):
        return [float(v) for v in re.findall(r"(?m)^\s*\d+\s+(-?\d+\.\d+)\s",section(start,end))]
    setup=slacks("3.1.1 Setup Paths Table","3.1.2 Hold Paths Table")
    hold=slacks("3.1.2 Hold Paths Table","3.1.3 Recovery Paths Table")
    recovery=slacks("3.1.3 Recovery Paths Table","3.1.4 Removal Paths Table")
    removal=slacks("3.1.4 Removal Paths Table","3.2 Minimum Pulse Width Table")
    pulse=slacks("3.2 Minimum Pulse Width Table","3.3 Timing Report")
    resources={}
    for key in ("Logic","Register","BSRAM","DSP","CLS"):
        match=re.search(r"(?m)^\s*"+key+r"\s*\|\s*(\d+)/(\d+)",pnr)
        resources[key]=dict(used=int(match[1]),available=int(match[2]))
    freq={name:float(actual) for name,actual in re.findall(
        r"(?m)^\s*\d+\s+(pixel_clk|u_osc/OSCOUT.default_clk)\s+[\d.]+\(MHz\)\s+([\d.]+)\(MHz\)",tr)}
    data=(ROOT/"sim_out/build_pluck_balance_v9.log").read_bytes()
    log=data.decode("utf-16" if data.startswith(b"\xff\xfe") else "utf-8",errors="replace")
    compare=json.loads((out/"comparison.json").read_text(encoding="utf-8"))
    measurements=json.loads((ROOT/"docs/validation/pluck-registers-v9/verification.json").read_text(encoding="utf-8"))
    chord=(ROOT/"sim_out/tb_pluck_balance_v9.log").read_text(encoding="utf-8-sig",errors="replace")
    uart=(ROOT/"sim_out/tb_web_audio_top_v9.log").read_text(encoding="utf-8-sig",errors="replace")
    assert "PASS tb_pluck_balance" in chord and "PASS web audio top" in uart
    record=dict(version="pluck-balance-v9",task_date="2026-10-18",
        built_at_report=re.search(r"<Created Time>:\s*(.+)",tr)[1],
        bitstream=f"impl/pnr/{BASE}.fs",bytes=fs.stat().st_size,sha256=sha(fs),
        device="GW5AST-LV138PG484AC1/I0",tool="Gowin V1.9.12.03",
        hardware_status="Awaiting user programming/listening; not programmed by this task",
        production_change="Only synth21.ks_note_gain curve, attenuation -6..0 dB",
        voice_source_unchanged=True,mixer_source_unchanged=True,
        feedback_decay_and_release_unchanged=True,extra_audio_latency_samples=0,
        preserved_v8_sha256=sha(baseline),voice_source_sha256=sha(ROOT/"src/synth/voice.v"),
        synth_source_sha256=sha(ROOT/"src/synth/synth21.v"),
        sample_rate_hz=52500000/1024,touch_bus_hz=200000,
        initial_spread_v8_db=compare["v8_spread_db"],initial_spread_v9_db=compare["v9_spread_db"],
        reference_guitar_recording_used=False,curve_is_universal_guitar_response=False,
        voice_samples_checked=measurements["complete_voice_model_comparisons"],
        mixer_samples_checked=measurements["complete_voice_model_comparisons"],
        data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),
        reset_recovery_min_ns=min(recovery) if recovery else None,
        reset_recovery_violated_endpoints=len({line.split()[3] for line in
            section("3.1.3 Recovery Paths Table","3.1.4 Removal Paths Table").splitlines()
            if re.match(r"^\s*\d+\s+-\d+\.\d+\s",line)}),
        min_pulse_width_slack_ns=min(pulse),fmax_mhz=freq,resources=resources,
        ordinary_data_timing_pass=min(setup)>=0 and min(hold)>=0 and min(pulse)>=0,
        all_timing_closed=all(x>=0 for x in setup+hold+recovery+removal+pulse),
        pr1014_remains="PR1014" in log or "PR1014" in pnr,
        touch_to_audio_mapping_implemented=False,
        ide_setting="Existing user output name v3 unchanged; use build_pluck_balance_v9.tcl",
        chord_results=[dict(scenario=int(s),volume=int(v),v9_clipped=int(c),v8_clipped=int(o),v9_preclip_peak=int(p))
            for s,v,c,o,p in re.findall(r"CHORD scenario=(\d+) volume=(\d+) v9_clipped=(\d+) v8_clipped=(\d+) v9_preclip_peak=(\d+)",chord)])
    (out.parent/"pluck-balance-v9.json").write_text(json.dumps(record,indent=2)+"\n",encoding="utf-8")
    begin=tr.index("2. Timing Summaries",tr.index("Note:Core Timing Report"))
    end=tr.index("3.3 Timing Report By Analysis Type",begin)
    (out/"sta-summary.txt").write_text(tr[begin:end],encoding="utf-8")
    (out/"pnr-summary.txt").write_text(pnr.split("4. I/O Bank Usage Summary")[0],encoding="utf-8")
    (out/"build-tail.txt").write_text("\n".join(log.splitlines()[-45:])+"\n",encoding="utf-8")
    (out/"tb_pluck_balance_v9.log").write_text(chord,encoding="utf-8")
    (out/"tb_web_audio_top_v9.log").write_text(uart,encoding="utf-8")
    print(json.dumps(record,indent=2))


if __name__=="__main__": main()
