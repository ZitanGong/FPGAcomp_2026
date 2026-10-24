"""Exercise actual generated telemetry pipeline and its field alignment."""
from pathlib import Path
import subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v28/telemetry-proof'
BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    source=ROOT/'src/natural35/natural35_ble_link.v';s=source.read_text()
    block=s[s.index('    // V27_TELEMETRY_BEGIN'):s.index('    // V27_TELEMETRY_END')]
    assert 'matrix_prev!=tele_keys' in s and 'matrix_prev<=tele_keys' in s
    snap=s[s.index('matrix_snapshot<=',s.index('end else if(req_matrix)')):]
    assert 'stat_matrix_' not in snap.split(';')[0]
    bench='''module tb;
reg clk=0,rst=1;always #5 clk=~clk;
reg[34:0]stat_matrix_keys=0;reg[5:0]stat_matrix_waiting=0;
reg[1:0]stat_timbre=0,stat_matrix_layout=0;
reg stat_expression_active=0,stat_matrix_active=0;
'''+block+'''
reg[46:0]previous=0,expected=0;integer i,k,pop;
initial begin
for(i=0;i<100000;i=i+1)begin
 @(negedge clk);
 rst=(i<2 || i%997==0);
 stat_matrix_keys={$random,$random};stat_matrix_waiting=$random;
 stat_timbre=$random;stat_matrix_layout=$random;
 stat_expression_active=$random;stat_matrix_active=$random;
 if(rst)begin previous=0;expected=0;end
 else begin expected=previous;previous={stat_matrix_keys,stat_matrix_waiting,stat_timbre,stat_expression_active,stat_matrix_active,stat_matrix_layout};end
 @(posedge clk);#1;
 pop=0;for(k=12;k<47;k=k+1)pop=pop+expected[k];
 if(matrix_meta_s2!==expected || matrix_count_s2!==pop ||
 {tele_keys,tele_waiting,tele_timbre,tele_expression,tele_active,tele_layout}!==expected)$fatal(1,"telemetry mismatch %0d",i);
end
$display("PASS v28 telemetry: 100000 randomized coherent snapshots, resets, two-cycle alignment");$finish;
end
endmodule
'''
    p=OUT/'tb.sv';p.write_text(bench)
    subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb','-o',str(OUT/'sim.vvp'),str(p)],check=True,cwd=ROOT)
    r=subprocess.run([str(BIN/'vvp.exe'),str(OUT/'sim.vvp')],capture_output=True,text=True,cwd=ROOT)
    (OUT/'run.log').write_text(r.stdout+r.stderr);print(r.stdout);assert r.returncode==0 and 'PASS v28' in r.stdout
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs={str(x.relative_to(ROOT)):hashlib.sha256(x.read_bytes()).hexdigest() for x in [source,p,Path(__file__)]}),indent=2))
if __name__=='__main__':main()
