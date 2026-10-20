"""Summarize v15 physical trials without treating routing completion as timing success."""
import json
import hashlib
from pathlib import Path
import re
from build_touch_patch_pnr import timing as read_timing

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'docs/validation/touch-patches-v15/physical-trials.json'


def main():
    rows=[]
    for candidate,base in [('original',ROOT),('tiled',ROOT/'sim_out/v15tiles_full'),
                           ('tiled-folded',ROOT/'sim_out/v15fold_full'),
                           ('tiled-folded-no-legacy',ROOT/'sim_out/v15lean_full')]:
        folder=base/'sim_out/touch-patches-v15'
        for path in sorted(folder.glob('pnr-p*/pnr-inputs.json')):
            trial=path.parent
            data=json.loads(path.read_text())
            result=trial/'pnr-result.json'
            complete=result.exists()
            if complete:data=json.loads(result.read_text())
            log=(trial/'gowin-pnr.log').read_text(errors='replace')
            unrouted=re.search(r'total (\d+) unrouted nets',log)
            clock_ok=False
            report=trial/'impl/pnr/synth21_touch_patches_v15.tr'
            if complete and report.exists():
                text=report.read_text(errors='replace')
                parts=re.split(r'(?m)^2\.2 Clock Summary\s*$',text)
                if len(parts)>1:
                    section=parts[1].split('2.3 Max Frequency Summary')[0]
                    clocks={n:float(f) for n,f in re.findall(r'(?m)^\s*\d+\s+(\S+)\s+Base\s+[\d.]+\s+([\d.]+)MHz',section)}
                    clock_ok=all(n in clocks and abs(clocks[n]-f)<.02 for n,f in
                        {'hdmi_clk':50,'pixel_clk':75,'pixel_clk_5x':375,'u_top/u_osc/OSCOUT.default_clk':52.5}.items())
            timing=data.get('timing') or (read_timing(report) if complete and report.exists() else {})
            fs=trial/'impl/pnr/synth21_touch_patches_v15.fs'
            actual_bytes=fs.stat().st_size if fs.exists() else None
            passed=complete and data['returncode']==0 and data['fresh_bitstream'] and clock_ok and timing.get('ordinary_data_timing_pass',False)
            rows.append(dict(candidate=candidate,directory=trial.relative_to(ROOT).as_posix(),
                place=data['place_option'],route=data['route_option'],netlist_sha256=data['netlist_sha256'],
                started_at=data['started_at'],completed=complete,returncode=data.get('returncode'),
                unrouted_nets=int(unrouted[1]) if unrouted else None,
                fresh_bitstream=data.get('fresh_bitstream',False),clock_constraints_verified=clock_ok,
                actual_bitstream_bytes=actual_bytes,
                actual_bitstream_sha256=hashlib.sha256(fs.read_bytes()).hexdigest() if fs.exists() else None,
                legacy_size_guard_rejected=bool(complete and data.get('returncode')==0 and fs.exists()
                    and actual_bytes<42000000 and not data.get('fresh_bitstream')),
                timing=timing,eligible_for_final_verification=passed))
    OUT.parent.mkdir(parents=True,exist_ok=True)
    OUT.write_text(json.dumps(dict(hardware_tested=False,trials=rows),indent=2)+'\n')
    for row in rows:
        if row['completed']:
            state='DATA PASS' if row['eligible_for_final_verification'] else 'FAILED'
            detail=row['timing'] or {'unrouted_nets':row['unrouted_nets']}
        else:state='RUNNING';detail=''
        print(row['candidate'],f"{row['place']}/{row['route']}",state,detail)


if __name__=='__main__':main()
