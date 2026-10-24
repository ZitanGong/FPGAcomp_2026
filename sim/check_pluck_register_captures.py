"""Verify complete register captures against the independent string-loop model."""
import importlib.util
import json
import argparse
import re
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT/path)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


def main():
    m = module("measure", "tools/measure_pluck_registers.py")
    model = module("loop_model", "tools/analyze_pluck_tail.py")
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--raw",type=Path,default=ROOT/"sim_out/pluck_registers_v8")
    parser.add_argument("--report",type=Path,default=ROOT/"docs/validation/pluck-registers-v8")
    args=parser.parse_args()
    raw,report=args.raw.resolve(),args.report.resolve()
    gains={int(k):int(v) for k,v in re.findall(r"(\d+):\s*ks_note_gain=16'd(\d+)",
            (raw/"pluck_register_functions.vh").read_text(encoding="utf-8"))}
    manifest_path = raw / "capture_manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    for path,digest in manifest["source_evidence"].items():
        assert m.sha(ROOT/path)==digest, f"source changed: {path}"
    for path,digest in manifest["captures"].items():
        assert m.sha(raw/path)==digest, f"capture changed: {path}"
    cases=[]
    total=0
    n=manifest["n"]
    for index,(note,delay,shift) in enumerate(zip(model.NOTES,model.DELAYS,model.SHIFTS)):
        held=m.read_pcm(raw,index,0,16,n)
        released=m.read_pcm(raw,index,m.OFF,16,n)
        np.testing.assert_array_equal(held[:m.OFF],released[:m.OFF],err_msg=f"prefix changed {note}")
        for off,data in ((0,held),(m.OFF,released)):
            # Model sample 0 corresponds to RTL frame 1: frame 0 initiates RAM
            # fill and produces zero PCM. Gate-off at frame OFF therefore
            # corresponds to model sample OFF-1.
            loop,stop,residual=model.render(delay,shift,True,off-1 if off else None,1)
            string=np.zeros(n,dtype=np.int64)
            string[1:len(loop)+1]=loop
            gain=gains.get(index,32768)
            assert 0<gain<=32768, "this test expects attenuation-only gains"
            amp=(65535*gain+16384)>>15
            product=string*amp
            expected=(product+32768-(product<0))>>16
            np.testing.assert_array_equal(data[:,0],expected,err_msg=f"loop/voice mismatch {note} off={off}")
            assert not np.any(data[-round(.3*m.FS):]), f"capture did not end in silence {note}"
            cases.append(dict(note=note,off_sample=off,samples_compared=n,
                              model_stop_samples=stop,residual_peak_lsb=residual))
            total+=n
    verification=dict(passed=True,complete_voice_model_comparisons=total,cases=len(cases),
                      note_off_prefix_comparisons=m.OFF*21,
                      final_300ms_all_zero=True,
                      capture_sha256_verified=len(manifest["captures"]),
                      source_sha256_verified=len(manifest["source_evidence"]),
                      capture_manifest_sha256=m.sha(manifest_path),
                      reference_model_sha256=m.sha(ROOT/"tools/analyze_pluck_tail.py"),
                      verification_script_sha256=m.sha(Path(__file__)),details=cases)
    (report/"verification.json").write_text(json.dumps(verification,indent=2)+"\n",encoding="utf-8")
    (report/"capture_manifest.json").write_text(manifest_path.read_text(encoding="utf-8"),encoding="utf-8")
    print(f"PASS complete captures: {total:,} voice samples vs independent model, 42 cases")
    print(f"PASS unchanged note-on prefix: {m.OFF*21:,} paired voice/mixer frames")
    print("PASS source/capture hashes and final 300ms silence")


if __name__=="__main__":
    main()
