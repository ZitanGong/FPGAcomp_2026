"""Replay the tracker extracted from the ACTUAL full v16 synthesis netlist.

Full context prunes unused strength/key outputs and one coordinate LSB because
HDMI draws at half scale. Compare every retained coordinate/valid bit, including
the actual optimized count/reset port mapping. No inferred datapath is forced.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT=Path(__file__).resolve().parents[1];RAW=ROOT/'sim_out/touch-patches-v15';OUT=ROOT/'docs/validation/touch-performance-v16'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin';PRIM=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--netlist',type=Path,default=ROOT/'impl/gwsynthesis/synth21_touch_performance_v16.vg')
    parser.add_argument('--label',default='actual-tracks')
    args=parser.parse_args();label=args.label
    assert re.fullmatch(r'[a-z0-9-]+',label),label
    source=args.netlist;s=source.read_text(encoding='utf-8')
    module=re.search(r'(?ms)^module touch_patch_tracks \(.*?^endmodule',s)[0]
    assert not re.search(r'(?m)^\s*pROM\s+xy_q',module),'Unintended registered-geometry block ROM'
    parent=re.search(r'(?ms)^module touch_patch_frontend \(.*?^endmodule',s)[0]
    # Recover and validate each optimized count gate by its truth table rather
    # than the temporary net numbers, which change between full syntheses.
    count_ports={}
    instance=re.search(r'(?s)touch_patch_tracks\s+tracks\s*\((.*?)\);',parent)[1]
    connections_to_parent=dict(re.findall(r'\.(\w+)\(([^()]*)\)',instance))
    for match in re.finditer(r"(?s)LUT3\s+(\w+)\s*\((.*?)\);\s*defparam\s+\1.INIT=8'h([0-9a-fA-F]+);",parent):
        wires=dict(re.findall(r'\.(\w+)\(([^()]*)\)',match[2]));args=[wires[f'I{i}'] for i in range(3)]
        for i,arg in enumerate(args):
            count_match=re.fullmatch(r'count_Z\[(\d)\]',arg)
            if not count_match:continue
            if set(args)-{arg}!={'detect_error[0]','detect_error[1]'}:continue
            assert int(match[3],16)==1<<(1<<i),('Count gate is not count & ~error',match[0])
            port=next(p for p,v in connections_to_parent.items() if v==wires['F'])
            count_ports[port]=int(count_match[1])
    assert set(count_ports.values())==set(range(4)),count_ports
    # Verify that the oddly named shared signal is ~rst (NOR of all POR bits),
    # never assume it from its progress-counter-like optimized net name.
    assert "defparam progress_px_10_s8.INIT=16'h8000;" in s
    for n in range(3,7):assert f"defparam progress_px_10_s{n}.INIT=16'h0001;" in s
    module=module.replace('module touch_patch_tracks (','module actual_touch_patch_tracks (',1)
    ports=re.findall(r'(?m)^output (display_points_\d+);',module)
    retained={int(p.rsplit('_',1)[1]) for p in ports}
    assert retained=={i for i in range(210) if i%21 not in [0,10]}
    wrapper='''module touch_patch_tracks(input clk,rst,start,input [3:0] count,input [863:0] delta,
input [1079:0] patches,output busy,done,error,output [209:0] points,owners,
output [159:0] strength,output [20:0] notes,note_on,note_off,output [19:0] cycles);
assign busy=0;assign owners=0;assign strength=0;assign note_on=0;assign note_off=0;assign cycles=0;
wire [4:0] state=0; // testbench diagnostic only; actual FSM is not forced
// Reserved test count 15 denotes a failed completed detector transaction.
// Reproduce the parent's verified count & ~detect_error gating.
wire [3:0] gate_count=count>10 ? 4'd0 : count;
wire [1:0] gate_detect_error=count>10 ? 2'd1 : 2'd0;
'''
    for i in range(210):
        if i not in retained:wrapper+=f'assign points[{i}]=0;\n'
    connections=['.clk(clk)','.dbg_rst_d(rst)','.progress_px_10_12(~rst)',
        '.track_start(start)',
        '.track_done(done)','.track_error(error)','.patch_notes(notes)']
    if 'input [1079:0] patches_Z;' in module:
        assert connections_to_parent['patches_Z']=='patches_Z[1079:0]'
        connections.append('.patches_Z(patches)')
    else:
        assert 'input [1079:0] work_patches;' in module
        assert connections_to_parent['work_patches']=='work_patches[1079:0]'
        assert connections_to_parent['detect_error']=='detect_error[1:0]'
        # The shared-bank compiler moves the error mask into the consumer.
        # Replay valid completed transactions plus one explicit detector error.
        connections+=['.work_patches(patches)','.detect_error(gate_detect_error)']
    if re.search(r'(?m)^input \[863:0\] job_level;',module):
        assert connections_to_parent['job_level']=='job_level[863:0]'
        connections.append('.job_level(delta)')
    else:
        level_ports=re.findall(r'(?m)^input (level_Z_\d+);',module)
        # Four unpopulated physical channels are constant zero in this top.
        assert {int(p.rsplit('_',1)[1]) for p in level_ports}==set(range(864))-set(range(63*8,67*8))
        for port in level_ports:
            bit=int(port.rsplit('_',1)[1]);assert connections_to_parent[port]==f'level_Z[{bit}]'
            connections.append(f'.{port}(delta[{bit}])')
    connections += [f'.{port}(gate_count[{bit}])' for port,bit in count_ports.items()]
    connections += [f'.{p}(points[{int(p.rsplit("_",1)[1])}])' for p in ports]
    wrapper+='actual_touch_patch_tracks gate('+',\n'.join(connections)+');\nendmodule\n'
    net=RAW/f'{label}-wrapper.v';net.write_text(module+'\n'+wrapper,encoding='utf-8')
    rows=(RAW/'gate-tracks-vectors.hex').read_text(encoding='ascii').splitlines()
    selected=[row for first in range(0,len(rows),8) for row in rows[first:first+2]]
    # Inject a completed error while the last six-finger result is live. Keep
    # nonzero working data, but require all old coordinates to release.
    failed=int(selected[-1],16)
    failed=(failed&~(15<<864))|(15<<864)
    failed&=~(((1<<210)-1)<<1948)
    failed&=~(1<<2591)
    failed&=~(((1<<21)-1)<<2528)
    selected.append(f'{failed:0648x}')
    capacity=(RAW/'tracks-vectors.hex').read_text(encoding='ascii').splitlines()[-7:-3]
    selected+=capacity
    vectors=RAW/f'{label}-vectors.hex';vectors.write_text('\n'.join(selected)+'\n',encoding='ascii')
    bench=RAW/f'{label}-tb.sv'
    bench_text=(ROOT/'sim/tb_touch_patch_tracks.sv').read_text(encoding='utf-8')
    marker='            if((points&compare_mask)'
    assert marker in bench_text
    bench_text=bench_text.replace(marker,'            if(notes!==v[2548:2528])$fatal(1,"Actual audio note mask differs case=%0d got=%h expected=%h points=%h expected_points=%h",c,notes,v[2548:2528],points&compare_mask,v[2157:1948]&compare_mask);\n'+marker)
    bench.write_text(bench_text,encoding='utf-8')
    image=RAW/f'{label}.vvp'
    cmds=[(label+'-compile',[ICARUS/'iverilog.exe','-g2012','-DGATE','-s','tb_touch_patch_tracks',
        f'-Ptb_touch_patch_tracks.CASES={len(selected)}','-Ptb_touch_patch_tracks.COORD_ONLY=1',
        f'-Ptb_touch_patch_tracks.VECTOR_FILE="{vectors.relative_to(ROOT).as_posix()}"',
        '-o',image,net,PRIM,bench]),(label+'-replay',[ICARUS/'vvp.exe',image])]
    for name,cmd in cmds:
        with (OUT/f'{name}.log').open('w',encoding='utf-8') as log:subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        print(name+' completed',flush=True)
    log=(OUT/f'{label}-replay.log').read_text(encoding='utf-8');assert 'PASS ' in log
    (OUT/f'{label}-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,cases=len(selected),
        actual_full_netlist_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
        retained_coordinate_and_valid_bits=len(retained),unused_coordinate_lsb_pruned=True,
        detector_error_releases_old_tracks=True,retained_audio_note_bits=21,note_outputs_verified=True,geometry_block_rom_inferred=False,
        actual_module_sha256=hashlib.sha256(module.encode()).hexdigest()),indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
