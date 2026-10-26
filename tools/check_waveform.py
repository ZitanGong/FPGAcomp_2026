"""HDMI PCM snapshots, renderer and full 720p frame; no PnR or bitstream."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/waveform'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--modelsim', type=Path, default=Path('D:/altera/14.1/modelsim_ase/win32aloem'))
    parser.add_argument('--prim', type=Path, default=Path('E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'))
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    result = dict(passed=False, hardware_tested=False, pnr_run=False, bitstream_generated=False)
    result_path = OUT / 'result.json'
    result_path.write_text(json.dumps(result))
    def run(cmd, name):
        with (OUT / (name+'.log')).open('w') as log:
            subprocess.run(list(map(str, cmd)), cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
    src = [ROOT / f.attrib['path'] for f in ET.parse(ROOT/'fpga_v40.gprj').getroot().findall('FileList/File')
           if f.attrib['path'].endswith('.v')]
    tests = ['tb_pcm_capture','tb_wave_layout','tb_natural35_hdmi','tb_wave_frame']
    benches = [ROOT/'sim'/(name+'.sv') for name in tests]
    inputs = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
              for p in src+benches+list((ROOT/'rom').glob('*.hex'))+[Path(__file__),ROOT/'fpga_v40.gprj']}
    work = OUT / 'work'
    if not work.exists(): run([args.modelsim/'vlib.exe', work], 'vlib')
    run([args.modelsim/'vlog.exe','-quiet','-work',work,'+incdir+'+str(ROOT),args.prim,*src], 'compile_rtl')
    run([args.modelsim/'vlog.exe','-quiet','-sv','-work',work,*benches], 'compile_tb')
    result['tests'] = {}
    for name in tests:
        run([args.modelsim/'vsim.exe','-c','-quiet','-lib',work,name,'-do',
             'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'],name)
        log = (OUT/(name+'.log')).read_text(errors='replace')
        assert 'PASS ' in log and '** Fatal' not in log and '** Error' not in log, log[-3000:]
        result['tests'][name] = [line for line in log.splitlines() if 'PASS ' in line]
        print('\n'.join(result['tests'][name]),flush=True)
    assert all(hashlib.sha256((ROOT/p).read_bytes()).hexdigest()==h for p,h in inputs.items())
    from PIL import Image
    im=Image.open(OUT/'frame.ppm')
    assert im.size==(1280,720)
    im.save(OUT/'frame.png')
    result.update(passed=True, inputs=inputs, vendor_prim_sha256=hashlib.sha256(args.prim.read_bytes()).hexdigest())
    result_path.write_text(json.dumps(result, indent=2))
    print(result_path)


if __name__=='__main__': main()
