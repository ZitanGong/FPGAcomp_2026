"""Check complete v10 captures against preserved v9 PCM, with hash validation."""
import hashlib
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]


def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    reports=ROOT/"docs/validation"
    raw9=ROOT/"sim_out/pluck_registers_v9"
    raw10=ROOT/"sim_out/pluck_registers_v10"
    a=json.loads((raw9/"capture_manifest.json").read_text(encoding="utf-8"))
    b=json.loads((raw10/"capture_manifest.json").read_text(encoding="utf-8"))
    assert a["params"]==b["params"] and a["n"]==b["n"]
    assert a["source_evidence"]["src/synth/synth21.v"]==b["source_evidence"]["src/synth/synth21.v"], "v9 voicing changed"
    assert a["source_evidence"]["src/synth/mix21.v"]==b["source_evidence"]["src/synth/mix21.v"], "mixer changed"
    assert set(a["captures"])==set(b["captures"])
    frames=0
    for name in a["captures"]:
        old,new=raw9/name,raw10/name
        assert sha(old)==a["captures"][name], f"v9 capture changed {name}"
        assert sha(new)==b["captures"][name], f"v10 capture changed {name}"
        assert a["captures"][name]==b["captures"][name], f"PCM differs {name}"
        assert old.read_bytes()==new.read_bytes(), f"binary PCM differs {name}"
        frames+=new.stat().st_size//4
    old=json.loads((reports/"pluck-registers-v9/metrics.json").read_text(encoding="utf-8"))
    new=json.loads((reports/"pluck-registers-v10/metrics.json").read_text(encoding="utf-8"))
    assert old["measurements"]==new["measurements"], "metric rows changed"
    result=dict(passed=True,reference="v9 preserved RTL captures",
                capture_files=len(a["captures"]),frames_with_voice_and_mix=frames,
                signed_16bit_pcm_words=frames*2,primary_samples_per_channel=42*b["n"],
                all_measurement_rows_identical=True,
                register_spread_db=new["initial_spread_db"],
                v9_capture_manifest_sha256=sha(raw9/"capture_manifest.json"),
                v10_capture_manifest_sha256=sha(raw10/"capture_manifest.json"))
    out=reports/"pluck-gain-fold-v10";out.mkdir(parents=True,exist_ok=True)
    (out/"pcm-equivalence.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    (reports/"pluck-registers-v10/capture_manifest.json").write_text((raw10/"capture_manifest.json").read_text(encoding="utf-8"),encoding="utf-8")
    print(f"PASS {len(a['captures'])} capture files, {frames*2:,} exact 16-bit PCM values vs v9")
    print("PASS all 42 measurement rows identical; v9 gain table and mixer unchanged")


if __name__=="__main__":main()
