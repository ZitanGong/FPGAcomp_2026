"""Compare generated piano ROMs with frozen RTL using Gowin primitive models."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

from gen_natural38_config import ROOT, generate, records


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--baseline', type=Path, default=Path('E:/FPGA/review_v40_77c30d1'))
    parser.add_argument('--modelsim', type=Path, default=Path('D:/altera/14.1/modelsim_ase/win32aloem'))
    parser.add_argument('--primitive', type=Path, default=Path(
        'E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'))
    args = parser.parse_args()
    out = ROOT / 'sim_out/config-resource-eq'
    out.mkdir(parents=True, exist_ok=True)
    source = ROOT / 'src/natural35/natural38_config_rom.v'
    original = args.baseline / 'src/natural35/natural38_config_rom.v'
    expected_text, stats = generate()
    assert source.read_text() == expected_text, 'Production ROM is not default all-BSRAM version'
    reference = out / 'reference.v'
    reference.write_text(original.read_text().replace('module natural38_config_rom', 'module reference_config'), encoding='ascii')
    expected = out / 'expected.hex'
    expected.write_text(''.join(f'{w:052x}\n' for block in records(args.baseline) for w in block), encoding='ascii')
    tb = out / 'tb.sv'
    tb.write_text('''`timescale 1ns/1ps
module tb;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=1,en=0; reg[6:0]addr=0;
always #10 clk=~clk;
reg[207:0]table_data[0:895];
wire[207:0]original[0:6],actual[0:6];
reg[207:0]expected[0:6];
genvar g;
generate for(g=0;g<7;g=g+1)begin: ENGINES
 reference_config #(.ENGINE(g)) refrom(clk,rst,en,addr,original[g]);
 natural38_config_rom #(.ENGINE(g)) dut(clk,rst,en,addr,actual[g]);
end endgenerate
integer i,k,count=0,resets=0,holds=0;reg[31:0]rng=32'h38c0ffee;
task tick;
 begin
  @(posedge clk); #1;
  if(rst)resets=resets+1;else if(!en)holds=holds+1;
  for(k=0;k<7;k=k+1)begin
   if(rst)expected[k]=0;else if(en)expected[k]=table_data[k*128+addr];
   if(actual[k]!==expected[k] || original[k]!==expected[k])
    $fatal(1,"ROM mismatch engine=%0d addr=%0d rst=%0b en=%0b got=%h original=%h expected=%h",k,addr,rst,en,actual[k],original[k],expected[k]);
   count=count+1;
  end
  @(negedge clk);
 end
endtask
initial begin
 $readmemh("expected.hex",table_data);
 tick();en=1;tick();rst=0;
 for(i=0;i<128;i=i+1)begin
  addr=i;en=1;tick();
  en=0;addr=127-i;tick();tick();
 end
 for(i=0;i<1024;i=i+1)begin
  rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
  addr=rng[6:0];en=rng[8:7]!=0;rst=(i%113==0 || i%113==1);
  tick();
 end
 rst=1;en=0;tick();rst=0;repeat(4)tick();
 for(i=0;i<128;i=i+1)begin en=1;addr=i;tick();end
 if(resets<10 || holds<100)$fatal(1,"Missing reset/hold coverage");
 $display("PASS piano config vendor equivalence: %0d engine-clocks, all896 records, baseline vs all-BSRAM, reset=%0d hold=%0d",count,resets,holds);
 $finish;
end
endmodule
''', encoding='ascii')
    files = [args.primitive, reference, source, tb]
    inputs = {str(p): sha(p) for p in files + [original, expected]}

    def run(label, command):
        with (out / f'{label}.log').open('w') as log:
            subprocess.run([str(x) for x in command], cwd=out, stdout=log, stderr=subprocess.STDOUT, check=True)

    run('vlib', [args.modelsim / 'vlib.exe', 'work'])
    run('compile', [args.modelsim / 'vlog.exe', '-sv', '-work', 'work', *files])
    run('run', [args.modelsim / 'vsim.exe', '-c', '-l', 'transcript.log', '-novopt', 'work.tb', '-do',
                'onbreak {quit -f -code 1}; onerror {quit -f -code 1}; run -all; quit -f -code 0'])
    log = (out / 'run.log').read_text(errors='replace')
    assert 'PASS piano config vendor equivalence' in log and '** Fatal' not in log, log
    assert all(sha(Path(p)) == h for p, h in inputs.items()), 'Inputs changed during test'
    result = dict(passed=True, vendor_primitive_model=str(args.primitive), inputs=inputs,
                  engines=stats, budgets=['all'], log=log, hardware_tested=False)
    (out / 'result.json').write_text(json.dumps(result, indent=2), encoding='utf-8')
    print(log)


if __name__ == '__main__':
    main()
