"""v10 exact-amplitude, sample/valid timing, and UART/audio RTL regressions."""
import argparse
import re
import subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--icarus",type=Path,default=ROOT.parent/"tmp/piano-iverilog/bin")
    parser.add_argument("--gowin",type=Path,default=Path("C:/Gowin/Gowin_V1.9.12.03_x64/IDE"))
    args=parser.parse_args()
    raw=ROOT/"sim_out/pluck_gain_fold_v10";raw.mkdir(parents=True,exist_ok=True)
    report=ROOT/"docs/validation/pluck-gain-fold-v10";report.mkdir(parents=True,exist_ok=True)
    synth=(ROOT/"src/synth/synth21.v").read_text(encoding="utf-8")
    functions=[]
    for name in ("note_gain","ks_note_gain","ks_delay","ks_loss_shift"):
        match=re.search(r"    function [^\n]*\b"+name+r";.*?endfunction",synth,re.S)
        if not match: raise RuntimeError(f"missing production function {name}")
        functions.append(match.group())
    (raw/"gain_fold_functions.vh").write_text("\n".join(functions),encoding="utf-8")
    sources=list((ROOT/"src").rglob("*.v"))
    for name in ("tb_amp_fold_exhaustive","tb_pluck_gain_fold","tb_gain_fold_synth","tb_web_audio_top"):
        extra=[ROOT/"sim/reference/voice_v9.v"] if name!="tb_web_audio_top" else [args.gowin/"simlib/gw5a/prim_sim.v"]
        if name=="tb_gain_fold_synth": extra.append(ROOT/"sim/reference/synth21_v9.v")
        image=raw/f"{name}.vvp"
        print(f"Compile {name}",flush=True)
        with (report/f"{name}_compile.log").open("w",encoding="utf-8") as log:
            subprocess.run([str(args.icarus/"iverilog.exe"),"-g2012","-s",name,"-I",str(raw),
                            "-o",str(image),*[str(p) for p in sources+extra+[ROOT/f"sim/{name}.sv"]]],
                           cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(f"Run {name}",flush=True)
        with (report/f"{name}.log").open("w",encoding="utf-8") as log:
            subprocess.run([str(args.icarus/"vvp.exe"),"-i",str(image)],cwd=ROOT,
                           stdout=log,stderr=subprocess.STDOUT,check=True)
        print((report/f"{name}.log").read_text(encoding="utf-8").splitlines()[-2],flush=True)


if __name__=="__main__":main()
