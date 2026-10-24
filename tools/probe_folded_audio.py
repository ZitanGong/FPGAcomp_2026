"""Compare folded-ROM audio against the original ROM and v9 reference engine."""
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT=Path(__file__).resolve().parents[1]
FOLD=ROOT/'sim_out/touch-patches-v15/sine-fold-probe'
OUT=ROOT/'sim_out/touch-patches-v15/folded-audio'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'


def main():
    proof=json.loads((FOLD/'check.json').read_text())
    assert proof['passed']
    assert hashlib.sha256((FOLD/'sine_rom.v').read_bytes()).hexdigest()==proof['source_sha256']
    assert hashlib.sha256((ROOT/'rom/timbres4.hex').read_bytes()).hexdigest()==proof['original_rom_sha256']
    OUT.mkdir(parents=True,exist_ok=True)
    # Only the reference voice uses the original full ROM, preventing both
    # sides of the comparison from accidentally sharing the changed table.
    reference=(ROOT/'sim/reference/voice_v9.v').read_text(encoding='utf-8')
    assert 'sine_rom #(' in reference
    (OUT/'voice_v9.v').write_text(reference.replace('sine_rom #(','reference_rom #('),encoding='utf-8')
    synth=(ROOT/'src/synth/synth21.v').read_text(encoding='utf-8')
    functions=[re.search(r'    function [^\n]*\b'+name+r';.*?endfunction',synth,re.S)[0]
               for name in ['note_gain','ks_note_gain','ks_delay','ks_loss_shift']]
    (OUT/'gain_fold_functions.vh').write_text('\n'.join(functions))
    sources=[p for p in (ROOT/'src').rglob('*.v') if p!=ROOT/'src/synth/sine_rom.v']
    sources += [FOLD/'sine_rom.v',FOLD/'reference.v',OUT/'voice_v9.v']
    results={}
    for name in ['tb_gain_fold_synth','tb_pluck_gain_fold']:
        extra=[ROOT/'sim/reference/synth21_v9.v'] if name=='tb_gain_fold_synth' else []
        image=OUT/f'{name}.vvp'
        for phase,command in [('compile',[ICARUS/'iverilog.exe','-g2012','-s',name,'-I',OUT,'-o',image,
                                          *sources,*extra,ROOT/f'sim/{name}.sv']),
                              ('replay',[ICARUS/'vvp.exe',image])]:
            with (OUT/f'{name}-{phase}.log').open('w') as log:
                subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        lines=(OUT/f'{name}-replay.log').read_text().splitlines()
        results[name]=[s for s in lines if s.startswith('PASS ')]
        assert any(s.startswith('PASS '+name+':') for s in lines),name
        print(results[name][-1],flush=True)
    (OUT/'check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,
        original_rom_separate_from_changed_rom=True,folded_source_sha256=proof['source_sha256'],
        source_sha256={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in sources},
        tests=results),indent=2)+'\n')


if __name__=='__main__':main()
