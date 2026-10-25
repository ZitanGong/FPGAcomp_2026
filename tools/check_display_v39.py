"""Check unchanged display pipeline, label proof provenance and grid regression."""
from pathlib import Path
import hashlib,json,re,subprocess
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/'tests/references/v38'
OUT=ROOT/'sim_out/display-v40'
from toolchain import BIN
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    proof=json.loads((ROOT/'sim_out/label-proof/result.json').read_text())
    assert proof['passed'] and all(sha(Path(p))==h for p,h in proof['inputs'].items())
    rel='src/natural35/natural35_scope_hdmi.v'
    old=(BASE/rel).read_text(encoding='utf-8');new=(ROOT/rel).read_text(encoding='utf-8')
    # Only this label cone is changed. All category, colour, sync, overlays,
    # reset and bar pipelines are structurally identical outside the cone.
    def remove(s,start):
        a=s.index(start);b=s.index('    wire in_panel',a)
        return s[:a]+s[b:]
    assert remove(old,'    integer label_i;')==remove(new,'    // Split horizontal constant glyph lookup')
    frozen=json.loads((ROOT/'tests/references/v39/source-v39-build-result.json').read_text())['inputs']
    changes=[p for p,h in frozen.items() if sha(ROOT/p)!=h]
    assert set(changes)=={rel,'src/natural35/natural38_piano_bank.v','build_natural35.tcl'},changes
    old_tcl=ROOT/'tests/references/v39/build_natural35.tcl'
    assert sha(old_tcl)==frozen['build_natural35.tcl']
    assert (ROOT/'build_natural35.tcl').read_text()==old_tcl.read_text().replace('synth_natural35_v39','synth_natural35_v40')
    files=[ROOT/'src/natural35/natural35_grid_hdmi.v',ROOT/'sim/tb_natural35_hdmi.sv']
    subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb_natural35_hdmi','-o',str(OUT/'grid.vvp'),*map(str,files)],check=True)
    p=subprocess.run([str(BIN/'vvp.exe'),str(OUT/'grid.vvp')],capture_output=True,text=True,check=True,cwd=ROOT)
    assert 'PASS natural35 HDMI' in p.stdout
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,label_proof=proof,changed_inputs=changes,scope_sha256=sha(ROOT/rel),unchanged_pipeline=True,grid_log=p.stdout),indent=2))
    print(p.stdout);print('PASS unchanged downstream display pipeline/ROM/constraints; piano change checked separately')
if __name__=='__main__':main()
