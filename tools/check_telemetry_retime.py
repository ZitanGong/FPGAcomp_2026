from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1]; OUT=ROOT/'sim_out/telemetry-retime-proof'
OUT.mkdir(parents=True,exist_ok=True)
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
paths=[ROOT.parent/'v35-matrix-factor/src/natural35/natural35_ble_link.v',ROOT/'src/natural35/natural35_ble_link.v']
modules=[]
for i,p in enumerate(paths):
 s=p.read_text(encoding='utf-8'); block=s.split('// V27_TELEMETRY_BEGIN')[1].split('// V27_TELEMETRY_END')[0]
 modules.append(f'''module cone{i}(input clk,rst,input[34:0]stat_matrix_playing,stat_matrix_expression_keys,
 input stat_expression_active,stat_matrix_active,input[1:0]stat_timbre,stat_matrix_layout,
 input[5:0]stat_matrix_waiting,output[52:0]result);
 localparam SPLIT_MATRIX_TELEMETRY=1;
 wire[34:0]stat_matrix_keys=stat_matrix_active?(stat_expression_active?stat_matrix_expression_keys:stat_matrix_playing):35'd0;
 {block}
 assign result={{matrix_meta_s2,matrix_count_s2}};
 endmodule
''')
tb='''module tb;
reg clk=0;always #5 clk=~clk;
reg rst=1;reg[34:0]playing=0,exprkeys=0;reg expr=0,active=0;
reg[1:0]timbre=0,layout=0;reg[5:0]waiting=0;
wire[52:0]a,b;integer n;
cone0 old(clk,rst,playing,exprkeys,expr,active,timbre,layout,waiting,a);
cone1 dut(clk,rst,playing,exprkeys,expr,active,timbre,layout,waiting,b);
initial begin
repeat(3)@(negedge clk);
for(n=0;n<20000;n=n+1)begin
rst=(n%997==0);playing={$random,$random};exprkeys={$random,$random};
{expr,active,timbre,layout,waiting}=$random;
@(posedge clk);#1;if(a!==b)$fatal(1,"metadata mismatch cycle %d",n);
@(negedge clk);
end
$display("PASS telemetry retime 20000 cycle-exact keys/count/metadata comparisons");$finish;
end endmodule
'''
(OUT/'test.sv').write_text(''.join(modules)+tb,encoding='utf-8')
subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb','-o',str(OUT/'test.vvp'),str(OUT/'test.sv')],check=True,cwd=ROOT)
r=subprocess.run([str(BIN/'vvp.exe'),str(OUT/'test.vvp')],check=True,cwd=ROOT,capture_output=True,text=True)
assert 'PASS telemetry retime 20000' in r.stdout,r.stdout
(OUT/'result.json').write_text(json.dumps({'passed':True,'log':r.stdout,'inputs':{str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}},indent=2),encoding='utf-8')
print(r.stdout)
