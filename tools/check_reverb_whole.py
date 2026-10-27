"""Portable whole-top test using the production parameter ROMs."""
from pathlib import Path
import os,subprocess,json,hashlib,argparse,xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/reverb-controls-whole-localtiming'
BIN=Path(os.environ['IVERILOG_BIN'])
PRIM=Path(os.environ['GOWIN_PRIM'])

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def main():
    global OUT
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=OUT)
    OUT=parser.parse_args().out.resolve()
    OUT.mkdir(parents=True,exist_ok=True)
    files=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').iter('File') if f.attrib.get('enable')=='1' and f.attrib['path'].endswith('.v')]
    bench=ROOT/'sim/tb_natural35_whole.sv'
    inputs=files+[bench,PRIM]+list((ROOT/'rom').glob('*.hex'))+list((ROOT/'src').rglob('*.vh'))
    frozen={str(p):sha(p) for p in inputs}
    proof=os.environ.get('FAST_LUT_PROOF')
    if proof:
        record=json.loads(Path(proof).read_text())
        vendor=Path(os.environ['GOWIN_VENDOR_PRIM'])
        assert record['passed'] and record['vendor_sha256']==sha(vendor)
        assert record['test_library_sha256']==sha(PRIM)
    image=OUT/'whole.vvp'
    commands=[('compile',[BIN/'iverilog.exe','-g2012','-grelative-include','-s','tb_natural35_whole','-o',image,*files,bench,PRIM]),
              ('run',[BIN/'vvp.exe',image])]
    for name,args in commands:
        with (OUT/f'{name}.log').open('w') as log:
            subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'run.log').read_text()
    assert 'PASS natural35 whole' in log and 'PASS FX integrated bypass' in log and 'FATAL' not in log
    assert frozen=={str(p):sha(p) for p in inputs}
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=frozen,fast_lut_proof=proof,
        config38_model='Production ROM with vendor RAM primitives',score_event_loading_tested=False,log=log),indent=2))
    print(log)

if __name__=='__main__':main()
