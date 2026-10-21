"""Exhaustively replay the 42 parameter-ROM primitives from the FULL netlist.

Preserves actual INIT data, width, reset/read mode and address wiring. This
checks ROM inference, not the entire piano scheduler or post-route timing.
"""
from pathlib import Path
import re,json,hashlib,subprocess
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/piano-config-gate';OUT.mkdir(parents=True,exist_ok=True)
net=ROOT/'impl/gwsynthesis/synth21_touch_performance_v17.vg'
text=net.read_text(encoding='utf-8')
pattern=r'pROMX9\s+(\\ENG\[(\d+)\]\.mtab_ENG\[\d+\]\.mtab_0_(\d+)_s)\s+\((.*?)\);'
cells=list(re.finditer(pattern,text,re.S));assert len(cells)==42,len(cells)
instances=[]
for cell in cells:
    old,e,j,ports=cell.groups();e=int(e);j=int(j);name=f'rom_{e}_{j}'
    assert '.READ_MODE=1\'b0;' in text[text.index('defparam '+old):text.index('defparam '+old)+300]
    assert f'\\ENG[{e}].cfg [{min(199,j*36+35)}:{j*36}]' in ports
    ports=re.sub(r'\.DO\([^\n]+\)',f'.DO(q[{e}][{j*36+35}:{j*36}])',ports)
    ports=ports.replace(f'\\ENG[{e}].mtab_9 ','en').replace('dbg_rst_d','rst')
    ports=ports.replace(f'\\ENG[{e}].slot [1:0]','addr[5:4]').replace(f'\\ENG[{e}].index [3:0]','addr[3:0]')
    assert '\\' not in ports,ports
    params=re.findall(r'defparam '+re.escape(old)+r'\s+\.[^;]+;',text)
    assert len(params)>=6
    instances.append(f'pROMX9 {name} ({ports});\n'+'\n'.join(p.replace(old+' ',name) for p in params))
loads=[]
for note in range(21):
    path=ROOT/f'rom/piano_{note:02}.hex'
    words=[int(x,16) for x in path.read_text().split()]
    assert len(words)==16 and max(words)<(1<<200)
    loads.append(f'$readmemh("rom/piano_{note:02}.hex",expected,{note*16},{note*16+15});')
bench='''`timescale 1ns/1ps
module tb_config_rom;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=0,en=0;reg [5:0] addr=0;always #5 clk=~clk;
wire GND=1'b0,VCC=1'b1;
wire [215:0] q[0:6];reg [207:0] expected[0:335];reg [199:0] held[0:6];
integer i,k,checks=0;
'''+ '\n'.join(instances)+'''
task check;
begin
 @(posedge clk);
 if(en)for(k=0;k<7;k=k+1)held[k]=rst ? 200'd0 : expected[k*48+addr][199:0];
 #1;for(k=0;k<7;k=k+1)begin
  if(q[k][199:0]!==held[k])$fatal(1,"actual piano ROM mismatch engine=%0d address=%0d en=%b reset=%b",k,addr,en,rst);
  checks=checks+1;
 end
 @(negedge clk);
end endtask
initial begin
'''+ '\n'.join(loads)+'''
 @(negedge clk);en=1;rst=1;check;rst=0;
 for(i=0;i<48;i=i+1)begin
  addr=i;en=1;check;
  en=0;addr=47-i;check;check;
 end
 for(i=0;i<192;i=i+1)begin
  addr=(i*13+7)%48;en=1;check;
  if(i%17==0)begin rst=1;check;rst=0;check;end
 end
 $display("PASS actual full-netlist piano config ROM: 42 primitives, all 336 records, %0d comparisons, same one-cycle read and CE hold",checks);$finish;
end
endmodule
'''
source=OUT/'tb.sv';source.write_text(bench,encoding='utf-8')
binary=ROOT.parent/'tmp/iverilog12/app/bin';image=OUT/'check.vvp'
prim=Path('D:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v')
for stage,cmd in [('compile',[binary/'iverilog.exe','-g2012','-s','tb_config_rom','-o',image,source,prim]),('run',[binary/'vvp.exe','-i',image])]:
    with (OUT/f'{stage}.log').open('w') as log:
        subprocess.run(list(map(str,cmd)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
log=(OUT/'run.log').read_text();assert 'PASS actual' in log and 'FATAL' not in log,log
(OUT/'result.json').write_text(json.dumps(dict(passed=True,netlist_sha256=hashlib.sha256(net.read_bytes()).hexdigest(),primitives=42,records=336,log=log),indent=2))
print(log)
