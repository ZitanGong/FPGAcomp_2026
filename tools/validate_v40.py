"""Current v40 regression entry point; never synthesizes or programs hardware."""
from pathlib import Path
import hashlib, json, subprocess, sys, time
from toolchain import ROOT, executable, primitive_library

def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()

def main():
    out=ROOT/'sim_out/validation-v40'; out.mkdir(parents=True,exist_ok=True)
    frozen=json.loads((ROOT/'artifacts/v40/build-result.json').read_text())['inputs']
    def unchanged():
        assert all(sha(ROOT/p)==h for p,h in frozen.items()), 'Frozen build inputs changed'
    unchanged()
    refs=json.loads((ROOT/'tests/references/sha256.json').read_text())
    assert all(sha(ROOT/p)==h for p,h in refs.items()), 'Reference changed'
    versions={}
    for name in ('iverilog','vvp'):
        p=subprocess.run([str(executable(name)),'-V'],capture_output=True,text=True)
        assert p.returncode==0, p.stderr
        versions[name]=(p.stdout+p.stderr).splitlines()[0]
    lib=primitive_library()
    steps=[['check_gui_project.py'],['fast_lut_sim.py'],['fast_natural35_config.py'],
           ['fast_natural38_config.py'],['check_label_retime.py'],['check_display_v39.py'],
           ['check_piano_retime40.py'],['check_piano_retime40.py','--reset'],
           ['check_whole_v31.py','--whole'],['check_fx_ble.py'],['check_fx_enabled.py','--uart']]
    result=dict(passed=False,hardware_tested=False,new_physical_build=False,
                tested_commit=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
                versions=versions,vendor_library_sha256=sha(lib),inputs=frozen,references=refs,steps=[])
    try:
        for i,args in enumerate(steps):
            print('RUN',*args,flush=True); start=time.monotonic()
            log=out/f'{i:02}-{Path(args[0]).stem}.log'
            with log.open('w',encoding='utf-8') as f:
                p=subprocess.run([sys.executable,'-X','utf8',str(ROOT/'tools'/args[0]),*args[1:]],cwd=ROOT,stdout=f,stderr=subprocess.STDOUT)
            result['steps'].append(dict(command='python tools/'+' '.join(args),returncode=p.returncode,seconds=round(time.monotonic()-start,2),log=log.name))
            if p.returncode: raise RuntimeError(f'Failed {args}; see {log}')
            unchanged()
        result['passed']=True
    finally:
        result['source_unchanged']=all(sha(ROOT/p)==h for p,h in frozen.items())
        (out/'result.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    print('PASS v40 regression; no new timing or hardware qualification',flush=True)

if __name__=='__main__':main()
