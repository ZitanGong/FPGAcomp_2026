"""Zero-cycle equivalence for refactored source selection, count and heatmap."""
from pathlib import Path
import json,hashlib,subprocess,zipfile
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v27/local-proof'
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    top=(ROOT/'src/natural35/top_natural35.v').read_text()
    select=top[top.index('wire have_matrix_remote'):top.index('wire[34:0]matrix_display')]
    count=top[top.index('wire[5:0]matrix_count_tree'):top.index('reg[1:0]matrix_previous_layout')]
    with zipfile.ZipFile(ROOT/'baseline-v25.zip') as z:
        old=z.read('src/hdmi/touch_heatmap.v').decode().replace('module touch_heatmap(','module old_heatmap(')
    (OUT/'old_heatmap.v').write_text(old)
    bench='''module tb;
reg clk=0,rst=1;always #5 clk=~clk;
reg matrix_active,expression_mode,auto_mode,song_sel;
reg[34:0]matrix_remote,legacy_natural_keys,matrix_touch_keys,matrix_display;
reg[37:0]full_song_gate;reg[20:0]remote_gate;
wire matrix_expression_active=matrix_active && expression_mode && !(|matrix_remote);
wire[34:0]expected=matrix_active && !matrix_expression_active ? (|matrix_remote ? matrix_remote:(auto_mode && song_sel)?full_song_gate[34:0]:(auto_mode || |remote_gate)?legacy_natural_keys:matrix_touch_keys):35'd0;
'''+select+count+'''
reg[13:0]x=0,y=0;reg[863:0]delta=0;reg[107:0]oor=0;reg[8:0]ready=0,fault=0;reg[17:0]reason=0;
wire[23:0]ca,cb;wire ra,rb;
touch_heatmap a(clk,rst,x,y,delta,oor,ready,fault,reason,ca,ra);
old_heatmap b(clk,rst,x,y,delta,oor,ready,fault,reason,cb,rb);
integer i,j,pop;
initial begin
for(i=0;i<250000;i=i+1)begin
 @(negedge clk);rst=i<10;x=i%640;y=(i/640)%380;
 {matrix_active,expression_mode,auto_mode,song_sel}=i%16;
 matrix_remote=(i%3==0)?0:{$random,$random};remote_gate=(i%5==0)?0:$random;
 full_song_gate={$random,$random};legacy_natural_keys={$random,$random};matrix_touch_keys={$random,$random};matrix_display={$random,$random};
 if(i%1024==0)begin for(j=0;j<27;j=j+1)delta[j*32+:32]=$random;oor={$random,$random,$random,$random};ready=$random;fault=$random;reason=$random;end
 #1;pop=0;for(j=0;j<35;j=j+1)pop=pop+matrix_display[j];
 if(matrix_requests!==expected || matrix_voices!==pop[5:0])$fatal(1,"control/count mismatch %0d",i);
 @(posedge clk);#1;if(i>12 && {ca,ra}!=={cb,rb})$fatal(1,"heatmap mismatch %0d",i);
end
$display("PASS local26: 250000 control/count vectors and pixel cycles, same-cycle outputs");$finish;
end endmodule
'''
    (OUT/'tb.sv').write_text(bench)
    paths=[ROOT/'src/natural35/top_natural35.v',ROOT/'src/hdmi/touch_heatmap.v',OUT/'old_heatmap.v',OUT/'tb.sv',Path(__file__)]
    sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
    frozen={p.relative_to(ROOT).as_posix():sha(p) for p in paths+list((ROOT/'rom').glob('touch_heat*.hex'))}
    for phase,args in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb','-o',OUT/'test.vvp',OUT/'tb.sv',OUT/'old_heatmap.v',ROOT/'src/hdmi/touch_heatmap.v']),('run',[BIN/'vvp.exe',OUT/'test.vvp'])]:
        with (OUT/f'{phase}.log').open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    log=(OUT/'run.log').read_text();assert 'PASS local26' in log
    assert all(sha(ROOT/p)==h for p,h in frozen.items())
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs=frozen,log=log),indent=2));print(log,flush=True)
if __name__=='__main__':main()
