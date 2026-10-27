"""Exercise actual continuous voice routing against existing fixed-key voices."""
from pathlib import Path
import hashlib,json,os,subprocess,argparse,xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/reverb-organ-fix/expression'

def main():
    global OUT
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--top',choices=['tb_expression_engine','tb_expression_legacy'],default='tb_expression_engine')
    args=ap.parse_args()
    if args.top=='tb_expression_legacy':OUT=OUT.parent/'legacy'
    OUT.mkdir(parents=True,exist_ok=True)
    files=[ROOT/f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').iter('File')
           if f.attrib.get('enable')=='1' and f.attrib['path'].endswith('.v')]
    bench=ROOT/('sim/'+args.top+'.sv')
    prim=Path(os.environ['GOWIN_PRIM'])
    paths=files+[bench,prim]+list((ROOT/'rom').glob('*.hex'))
    sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
    frozen={str(p):sha(p) for p in paths}
    binary=Path(os.environ['IVERILOG_BIN']);image=OUT/'test.vvp'
    for name,command in [('compile',[binary/'iverilog.exe','-g2012','-grelative-include','-s',args.top,'-o',image,*files,bench,prim]),
                      ('run',[binary/'vvp.exe',image])]:
        with (OUT/f'{name}.log').open('w') as log:
            subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    result=(OUT/'run.log').read_text()
    assert 'PASS expression' in result and 'FATAL' not in result
    assert frozen=={str(p):sha(p) for p in paths}
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,inputs=frozen,log=result),indent=2))
    print(result,flush=True)

if __name__=='__main__':main()
