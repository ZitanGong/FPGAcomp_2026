from pathlib import Path
import zipfile,subprocess,json,hashlib
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'sim_out/natural35-v29/ce-proof';BIN=Path('C:/Users/25364/Desktop/FPGA/tmp/iverilog12/app/bin')
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    with zipfile.ZipFile(ROOT/'baseline-v27.zip') as z:s=z.read('src/audio/pt8211_tx.v').decode().replace('module pt8211_tx(', 'module old_pt8211_tx(')
    old=OUT/'old.v';old.write_text(s)
    bench=OUT/'tb.sv';bench.write_text('''module tb;
reg clk=0,rst=1;always #5 clk=~clk;
reg[15:0]pcm=0;reg valid=0;
wire[5:0]a,b;
pt8211_tx dut(clk,rst,pcm,valid,a[0],a[1],a[2],a[3],a[4],a[5]);
old_pt8211_tx refdut(clk,rst,pcm,valid,b[0],b[1],b[2],b[3],b[4],b[5]);
integer i,pulses=0;
initial begin
for(i=0;i<200000;i=i+1)begin
 @(negedge clk);rst=(i<2 || i%4093==0);pcm=$random;valid=($random & 255)==0;
 @(posedge clk);#1;
 if(a!==b)$fatal(1,"cycle mismatch %0d: %h %h",i,a,b);
 if(a[3])pulses=pulses+1;
end
if(pulses<100)$fatal(1,"no sample coverage");
$display("PASS v29 CE: 200000 cycles exact including serial output, enables, underrun/overrun and resets; pulses=%0d",pulses);$finish;
end
endmodule
''')
    src=ROOT/'src/audio/pt8211_tx.v'
    subprocess.run([str(BIN/'iverilog.exe'),'-g2012','-s','tb','-o',str(OUT/'sim.vvp'),str(bench),str(old),str(src)],check=True)
    r=subprocess.run([str(BIN/'vvp.exe'),str(OUT/'sim.vvp')],capture_output=True,text=True);(OUT/'run.log').write_text(r.stdout+r.stderr);print(r.stdout);assert r.returncode==0 and 'PASS v29' in r.stdout
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,inputs={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in [src,old,bench,Path(__file__)]}),indent=2))
if __name__=='__main__':main()
