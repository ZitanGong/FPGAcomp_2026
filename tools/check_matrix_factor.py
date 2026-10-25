from pathlib import Path
import hashlib,json,subprocess
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/matrix-factor-proof';OUT.mkdir(parents=True,exist_ok=True)
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
paths=[ROOT.parent/'v34-envelope-retime/src/natural35/top_natural35.v',ROOT/'src/natural35/top_natural35.v']
modules=[]
for i,p in enumerate(paths):
    source=p.read_text(encoding='utf-8')
    cone=source[source.index('    wire matrix_expression_active='):source.index('    wire[34:0]matrix_display=')]
    modules.append(f'''module cone{i}(input matrix_active,expression_mode,auto_mode,song_sel,
input[34:0]matrix_remote,matrix_touch_keys,legacy_natural_keys,
input[37:0]full_song_gate,input[20:0]remote_gate,output[34:0]result);
{cone}
assign result=matrix_requests;
endmodule
''')
tb='''module tb;
reg active,expr,auto_mode,song;reg[34:0]remote,touch,legacy;
reg[37:0]score;reg[20:0]oldremote;wire[34:0]a,b;integer c,k,n=0;
cone0 old(active,expr,auto_mode,song,remote,touch,legacy,score,oldremote,a);
cone1 dut(active,expr,auto_mode,song,remote,touch,legacy,score,oldremote,b);
initial begin
for(c=0;c<32;c=c+1)begin
 {active,expr,auto_mode,song}=c[4:1];oldremote=c[0]?21'h100000:0;
 for(k=0;k<4096;k=k+1)begin
  remote=k<35?(35'b1<<k):k<2048?0:{$random,$random};
  touch={$random,$random};legacy={$random,$random};score={$random,$random};
  #1;if(a!==b)$fatal(1,"factor mismatch c=%d k=%d",c,k);n=n+1;
 end
end
$display("PASS matrix factoring %0d cases",n);$finish;
end endmodule
'''
(OUT/'test.sv').write_text(''.join(modules)+tb,encoding='utf-8')
subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb','-o',str(OUT/'test.vvp'),str(OUT/'test.sv')],check=True,cwd=ROOT)
r=subprocess.run([str(BIN/'vvp.exe'),str(OUT/'test.vvp')],check=True,cwd=ROOT,capture_output=True,text=True)
assert 'PASS matrix factoring 131072 cases' in r.stdout,r.stdout
(OUT/'result.json').write_text(json.dumps({'log':r.stdout,'sources':{str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}},indent=2),encoding='utf-8')
print(r.stdout)
