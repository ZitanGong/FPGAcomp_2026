"""Record the v10 build and exact-v9-audio checks after Gowin completes."""
import difflib
import hashlib
import json
import re
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
BASE="synth21_pluck_gain_fold_v10"


def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    report=ROOT/"docs/validation/pluck-gain-fold-v10"
    report.mkdir(parents=True,exist_ok=True)
    old=json.loads((ROOT/"docs/validation/pluck-balance-v9.json").read_text(encoding="utf-8"))
    equality=json.loads((report/"pcm-equivalence.json").read_text(encoding="utf-8"))
    assert equality["passed"]
    capture=json.loads((ROOT/"sim_out/pluck_registers_v10/capture_manifest.json").read_text(encoding="utf-8"))
    production_sources={p:h for p,h in capture["source_evidence"].items() if p.startswith(("src/","rom/"))}
    for p,digest in production_sources.items():
        assert sha(ROOT/p)==digest, f"production source changed after capture: {p}"
    assert sha(ROOT/old["bitstream"])==old["sha256"], "v9 bitstream changed"
    assert sha(ROOT/"src/synth/synth21.v")==old["synth_source_sha256"], "v9 gain table changed"
    frozen=(ROOT/"sim/reference/voice_v9.v").read_text(encoding="utf-8").split("\n",1)[1].replace("module voice_v9 #(","module voice #(",1)
    assert old["voice_source_sha256"] in {
        hashlib.sha256(frozen.encode("utf-8")).hexdigest(),
        hashlib.sha256(frozen.replace("\n","\r\n").encode("utf-8")).hexdigest()
    }, "frozen reference is not the recorded v9 source"
    # Files may have CRLF on disk; retain the frozen source in the diff while
    # using the verified preserved v9 bitstream as the hardware reference.
    current=(ROOT/"src/synth/voice.v").read_text(encoding="utf-8")
    (report/"voice-v9-to-v10.patch").write_text("".join(difflib.unified_diff(
        frozen.splitlines(True),current.splitlines(True),fromfile="voice_v9",tofile="voice_v10")),encoding="utf-8")
    tr=(ROOT/f"impl/pnr/{BASE}.tr").read_text(encoding="utf-8",errors="replace")
    pnr=(ROOT/f"impl/pnr/{BASE}.rpt.txt").read_text(encoding="utf-8",errors="replace")
    fs=ROOT/f"impl/pnr/{BASE}.fs"
    assert 42000000<fs.stat().st_size<44000000
    with fs.open(encoding="ascii") as f: assert "GW5AST-LV138PG484AC1/I0" in f.read(1000)
    def section(start,end):return re.split(r"(?m)^"+re.escape(start)+r"\s*$",tr)[1].split(end)[0]
    def slacks(start,end):
        return [float(x) for x in re.findall(r"(?m)^\s*\d+\s+(-?\d+\.\d+)\s",section(start,end))]
    setup=slacks("3.1.1 Setup Paths Table","3.1.2 Hold Paths Table")
    hold=slacks("3.1.2 Hold Paths Table","3.1.3 Recovery Paths Table")
    recovery=slacks("3.1.3 Recovery Paths Table","3.1.4 Removal Paths Table")
    removal=slacks("3.1.4 Removal Paths Table","3.2 Minimum Pulse Width Table")
    pulse=slacks("3.2 Minimum Pulse Width Table","3.3 Timing Report")
    resources={}
    for key in ("Logic","Register","BSRAM","DSP","CLS"):
        m=re.search(r"(?m)^\s*"+key+r"\s*\|\s*(\d+)/(\d+)",pnr)
        resources[key]=dict(used=int(m[1]),available=int(m[2]))
    freq={name:float(value) for name,value in re.findall(
        r"(?m)^\s*\d+\s+(pixel_clk|u_osc/OSCOUT.default_clk)\s+[\d.]+\(MHz\)\s+([\d.]+)\(MHz\)",tr)}
    tests={}
    for name in ("tb_amp_fold_exhaustive","tb_pluck_gain_fold","tb_web_audio_top"):
        value=(report/f"{name}.log").read_text(encoding="utf-8")
        assert "PASS " in value and "FATAL" not in value
        tests[name]=value
    synth=(report/"tb_gain_fold_synth.log").read_text(encoding="utf-8-sig")
    assert "PASS tb_gain_fold_synth" in synth and "FATAL" not in synth
    (report/"tb_gain_fold_synth.log").write_text(synth,encoding="utf-8")
    data=(ROOT/"sim_out/build_pluck_gain_fold_v10.log").read_bytes()
    log=data.decode("utf-16" if data.startswith(b"\xff\xfe") else "utf-8",errors="replace")
    record=dict(version="pluck-gain-fold-v10",task_date="2026-10-19",
        built_at_report=re.search(r"<Created Time>:\s*(.+)",tr)[1],
        bitstream=f"impl/pnr/{BASE}.fs",bytes=fs.stat().st_size,sha256=sha(fs),
        tool="Gowin V1.9.12.03",device="GW5AST-LV138PG484AC1/I0",
        hardware_status="Awaiting user hardware test; not programmed by this task",
        production_change="voice.v amplitude constants for fixed-envelope timbres; runtime envelope coefficient fixed",
        preserved_v9_sha256=old["sha256"],synth_gain_table_unchanged=True,
        voice_source_sha256=sha(ROOT/"src/synth/voice.v"),synth_source_sha256=sha(ROOT/"src/synth/synth21.v"),
        frozen_v9_voice_sha256=sha(ROOT/"sim/reference/voice_v9.v"),
        production_sources_sha256=production_sources,
        pcm_sample_values_unchanged=True,pcm_valid_timing_unchanged=True,extra_audio_latency_samples=0,
        amplitude_expression_exact_comparisons=6815744,
        dynamic_voice_pcm_comparisons=sum(int(x) for x in re.findall(r"period=\d+ samples=(\d+)",tests["tb_pluck_gain_fold"])),
        final_synth_mixed_frames=512,pcm_capture_equality=equality,
        data_setup_min_ns=min(setup),data_hold_min_ns=min(hold),
        reset_recovery_min_ns=min(recovery) if recovery else None,
        reset_recovery_violated_endpoints=len({line.split()[3] for line in
            section("3.1.3 Recovery Paths Table","3.1.4 Removal Paths Table").splitlines()
            if re.match(r"^\s*\d+\s+-\d+\.\d+\s",line)}),
        min_pulse_width_slack_ns=min(pulse),fmax_mhz=freq,resources=resources,
        ordinary_data_timing_pass=min(setup)>=0 and min(hold)>=0 and min(pulse)>=0,
        all_timing_closed=all(x>=0 for x in setup+hold+recovery+removal+pulse),
        pr1014_remains="PR1014" in log or "PR1014" in pnr,
        sample_rate_hz=52500000/1024,touch_bus_hz=200000,touch_to_audio_mapping_implemented=False,
        known_limitations=["equivalence tests are not a formal proof of all input sequences",
                          "v9 maximum-volume 21-note saturation behavior is preserved",
                          "HDMI reset recovery requires separate attention"])
    (report.parent/"pluck-gain-fold-v10.json").write_text(json.dumps(record,indent=2)+"\n",encoding="utf-8")
    start=tr.index("2. Timing Summaries",tr.index("Note:Core Timing Report"))
    end=tr.index("3.3 Timing Report By Analysis Type",start)
    (report/"sta-summary.txt").write_text(tr[start:end],encoding="utf-8")
    (report/"pnr-summary.txt").write_text(pnr.split("4. I/O Bank Usage Summary")[0],encoding="utf-8")
    (report/"build-tail.txt").write_text("\n".join(log.splitlines()[-45:])+"\n",encoding="utf-8")
    print(json.dumps(record,indent=2))


if __name__=="__main__":main()
