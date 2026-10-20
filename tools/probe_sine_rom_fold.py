"""Lossless odd-symmetric wavetable experiment; no main-project source edits."""
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/touch-patches-v15/sine-fold-probe'
GOWIN=Path('C:/Gowin/Gowin_V1.9.12.03_x64/IDE')
ICARUS=ROOT.parent/'tmp/piano-iverilog/bin'


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    original=ROOT/'rom/timbres4.hex'
    words=[int(s,16) for s in original.read_text().split()]
    assert len(words)==4096
    def signed(v):return v-65536 if v>=32768 else v
    half=[words[b*1024+i] for b in range(4) for i in range(512)]
    for a,expected in enumerate(words):
        idx=(a//1024)*512+((-a if a&512 else a)&511)
        restored=0
        for h in range(2):
            v=signed((half[idx]>>(h*16))&65535)
            if a&512:v=-v
            restored|=(v&65535)<<(h*16)
        assert restored==expected,(a,expected,restored)
    (OUT/'timbres4_half.hex').write_text(''.join(f'{w:08x}\n' for w in half))
    text='''// Exact odd reflection for the verified default table; generic files retain full storage.
module sine_rom #(parameter FILE="rom/timbres4.hex",parameter AW=12)(
    input clk,input en,input [AW-1:0] addr,
    output signed [15:0] q_attack,output signed [15:0] q_body);
    generate if(FILE=="rom/timbres4.hex" && AW==12)begin: folded
        reg [31:0] mem[0:2047] /* synthesis syn_romstyle="block_rom" */;
        reg [31:0] data;
        reg negative;
        wire [8:0] reflected=addr[9] ? (9'd0-addr[8:0]) : addr[8:0];
        initial $readmemh("sim_out/touch-patches-v15/sine-fold-probe/timbres4_half.hex",mem);
        always @(posedge clk)if(en)begin
            data<=mem[{addr[11:10],reflected}];
            negative<=addr[9];
        end
        assign q_attack=negative ? -$signed(data[15:0]) : $signed(data[15:0]);
        assign q_body=negative ? -$signed(data[31:16]) : $signed(data[31:16]);
    end else begin: generic_table
        reg [31:0] mem[0:(1<<AW)-1] /* synthesis syn_romstyle="block_rom" */;
        reg [31:0] data;
        initial $readmemh(FILE,mem);
        always @(posedge clk)if(en)data<=mem[addr];
        assign q_attack=data[15:0];assign q_body=data[31:16];
    end endgenerate
endmodule
'''
    source=OUT/'sine_rom.v';source.write_text(text)
    (OUT/'reference.v').write_text((ROOT/'src/synth/sine_rom.v').read_text().replace('module sine_rom','module reference_rom'))
    bench='''`timescale 1ns/1ps
module tb_sine_fold;
reg clk=0,en=0;reg [11:0] addr=0;always #5 clk=~clk;
wire signed [15:0] a,b,ra,rb;
`ifdef GATE
sine_rom dut(clk,en,addr,a,b);
`else
sine_rom dut(clk,en,addr,a,b);
`endif
reference_rom refrom(clk,en,addr,ra,rb);
integer i,k,checks=0;
task compare;begin @(posedge clk);#1;
    if(a!==ra || b!==rb)$fatal(1,"ROM mismatch addr=%d en=%b got=%h/%h ref=%h/%h",addr,en,a,b,ra,rb);
    checks=checks+1;@(negedge clk);
end endtask
initial begin
    @(negedge clk);
    for(i=0;i<4096;i=i+1)begin
        addr=i;en=1;compare;
        if(i%29==0)begin en=0;addr=i^12'hfff;repeat(3)compare;end
    end
    for(i=0;i<4096;i=i+1)begin addr=(i*1367+103)&4095;en=i%5!=0;compare;end
    $display("PASS folded ROM: %0d comparisons, all4096 addresses, signed values, enabled/held reads",checks);$finish;
end
endmodule
'''
    (OUT/'tb.sv').write_text(bench)
    def replay(label,netlist):
        image=OUT/f'{label}.vvp'
        cmd=[ICARUS/'iverilog.exe','-g2012','-s','tb_sine_fold','-o',image,netlist,OUT/'reference.v',OUT/'tb.sv']
        if label=='gate':cmd.append(GOWIN/'simlib/gw5a/prim_sim.v')
        for step,command in [('compile',cmd),('replay',[ICARUS/'vvp.exe',image])]:
            with (OUT/f'{label}-{step}.log').open('w') as log:
                subprocess.run(list(map(str,command)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
        assert 'PASS folded ROM' in (OUT/f'{label}-replay.log').read_text()
    replay('rtl',source)
    # Use an isolated working directory and absolute ROM path for synthesis.
    synsource=OUT/'sine_rom_syn.v'
    synsource.write_text(text.replace('sim_out/touch-patches-v15/sine-fold-probe/timbres4_half.hex',(OUT/'timbres4_half.hex').as_posix()))
    tcl=OUT/'synth.tcl'
    tcl.write_text('''set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0
add_file sine_rom_syn.v
set_option -top_module sine_rom
set_option -verilog_std v2001
set_option -output_base_name sine_rom_fold_probe
run syn
''')
    with (OUT/'synthesis.log').open('w') as log:
        subprocess.run([str(GOWIN/'bin/gw_sh.exe'),str(tcl)],cwd=OUT,stdout=log,stderr=subprocess.STDOUT,check=True)
    net=OUT/'impl/gwsynthesis/sine_rom_fold_probe.vg'
    replay('gate',net)
    record=dict(passed=True,all_addresses=4096,original_rom_sha256=hashlib.sha256(original.read_bytes()).hexdigest(),
                source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                folded_rom_sha256=hashlib.sha256((OUT/'timbres4_half.hex').read_bytes()).hexdigest(),
                netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest(),
                latency_cycles=1,enable_hold_preserved=True)
    (OUT/'check.json').write_text(json.dumps(record,indent=2)+'\n')
    print(json.dumps(record,indent=2),flush=True)


if __name__=='__main__':main()
