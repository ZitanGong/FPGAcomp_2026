"""Exhaustively check all 21 ROM blocks extracted from the full synth netlist."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT=Path(__file__).resolve().parents[1]
RAW=ROOT/'sim_out/touch-performance-v16'
OUT=ROOT/'docs/validation/touch-performance-v16'
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'
PRIM=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--netlist',type=Path,required=True)
    parser.add_argument('--label',default='actual-wave-roms')
    args=parser.parse_args();label=args.label
    assert re.fullmatch(r'[a-z0-9-]+',label)
    text=args.netlist.read_text(encoding='utf-8')
    modules=re.findall(r'(?ms)^module sine_rom(?:_\d+)? \(.*?^endmodule',text)
    assert len(modules)==21,len(modules)
    instances=[]
    for k,module in enumerate(modules):
        for declaration in ['input [31:23] phase;','input [0:0] v;',
                            'input [0:0] \\folded.reflected ;',
                            'input [1:1] rom_bank;','output [15:1] wave_attack;',
                            'output [15:1] wave_body;','output \\folded.data_0 ;',
                            'output \\folded.data_16 ;']:
            assert declaration in module,(k,declaration)
        name=re.match(r'module (\w+)',module)[1]
        bank_port='a_cfg' if 'input [8:8] a_cfg;' in module else 'timbre'
        assert bank_port=='a_cfg' or 'input [0:0] timbre;' in module
        instances.append(f'''{name} dut{k}(.clk(clk),.phase(addr[9:1]),.v(en),
            .\\folded.reflected (addr[0]),.{bank_port}(addr[10]),.rom_bank(addr[11]),
            .\\folded.data_0 (a[{k}][0]),.\\folded.data_16 (b[{k}][0]),
            .wave_attack(a[{k}][15:1]),.wave_body(b[{k}][15:1]));''')
    bench='''`timescale 1ns/1ps
module tb_actual_wave_roms;
GSR GSR(.GSRI(1'b1));
reg clk=0,en=0;reg [11:0] addr=0;always #5 clk=~clk;
wire [15:0] a[0:20],b[0:20];
reg [31:0] mem[0:4095];reg [31:0] expected;
integer i,k,checks=0;
'''+ '\n'.join(instances)+'''
task compare;begin @(posedge clk);if(en)expected=mem[addr];#1;
    for(k=0;k<21;k=k+1)begin
        if({b[k],a[k]}!==expected)$fatal(1,"Actual ROM mismatch module=%0d addr=%0d en=%b got=%h expected=%h",k,addr,en,{b[k],a[k]},expected);
        checks=checks+1;
    end
    @(negedge clk);
end endtask
initial begin
    $readmemh("rom/timbres4.hex",mem);@(negedge clk);
    for(i=0;i<4096;i=i+1)begin
        addr=i;en=1;compare;
        if(i%29==0)begin en=0;addr=i^12'hfff;repeat(3)compare;end
    end
    for(i=0;i<4096;i=i+1)begin addr=(i*1367+103)&4095;en=i%5!=0;compare;end
    if(checks!=180978)$fatal(1,"missing actual ROM checks %0d",checks);
    $display("PASS 21 actual full-netlist folded ROMs: 180978 word comparisons, all4096 addresses per voice, enable hold and one-cycle output exact");$finish;
end
endmodule
'''
    source=RAW/f'{label}.v';source.write_text('\n'.join(modules)+'\n'+bench,encoding='utf-8')
    image=RAW/f'{label}.vvp'
    for phase,command in [('compile',[ICARUS/'iverilog.exe','-g2012','-s','tb_actual_wave_roms','-o',image,source,PRIM]),
                          ('replay',[ICARUS/'vvp.exe',image])]:
        with (OUT/f'{label}-{phase}.log').open('w',encoding='utf-8') as log:
            subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/f'{label}-replay.log').read_text(encoding='utf-8');assert 'PASS 21 ' in log
    (OUT/f'{label}-check.json').write_text(json.dumps(dict(passed=True,hardware_tested=False,
        actual_full_netlist_sha256=hashlib.sha256(args.netlist.read_bytes()).hexdigest(),
        original_rom_sha256=hashlib.sha256((ROOT/'rom/timbres4.hex').read_bytes()).hexdigest(),
        rom_modules=21,word_comparisons=180978,all_addresses_per_voice=4096,
        latency_cycles=1,enable_hold_preserved=True),indent=2)+'\n',encoding='utf-8')
    print(log.strip(),flush=True)


if __name__=='__main__':main()
