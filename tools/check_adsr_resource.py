"""Isolated cycle equivalence and synthesis probes for envelope resources."""
from pathlib import Path
import argparse
import hashlib
import json
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/adsr-resource'
BASE = ROOT / 'sim_out/resource-opt-base/src/natural35'
MSIM = Path('D:/altera/14.1/modelsim_ase/win32aloem')
GOWIN = Path('E:/Program Files/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(cmd, folder, label):
    with (folder / (label + '.log')).open('w') as log:
        subprocess.run(list(map(str, cmd)), cwd=folder, stdout=log,
                       stderr=subprocess.STDOUT, check=True)


def candidate_adsr(text):
    text = text.replace('span, den, left, target, err;', 'span, den, left, err;')
    text = text.replace('    wire [15:0] quo, rem;',
        "    wire [15:0] target = state==ATT ? 16'hffff : state==DEC ? ~span : 16'd0;\n"
        '    wire [15:0] quo, rem;')
    text = text.replace('target <= dest; den <= dur;', 'den <= dur;')
    text = text.replace('left<=0; target<=0; err<=0;', 'left<=0; err<=0;')
    assert 'target <=' not in text and 'target<=' not in text
    return text


def candidate_bank(text):
    text = text.replace('output reg[559:0]quotients,remainders,',
                        'output wire[559:0]quotients,remainders,')
    text = text.replace('quotients<=0;remainders<=0;', '')
    text = text.replace('quotients[idx*16+:16]<=quo;remainders[idx*16+:16]<=rem;', '')
    text = text.replace('always @(posedge clk)begin', '''genvar k;
generate for(k=0;k<35;k=k+1)begin:RESULT
 reg[15:0]q,r;
 assign quotients[k*16+:16]=q;
 assign remainders[k*16+:16]=r;
 always @(posedge clk)begin
  if(rst)begin q<=0;r<=0;end
  else if(state==2 && done && idx==k)begin q<=quo;r<=rem;end
 end
end endgenerate
always @(posedge clk)begin''', 1)
    return text


BENCH = '''`timescale 1ns/1ps
module tb;
reg clk=0,rst=1,ce=0; always #5 clk=~clk;
reg[34:0]gate=0;reg[15:0]a=51,d=2400,s=32768,r=4800;
wire[34:0]rq0,rq1;wire[559:0]nm0,nm1,dn0,dn1,q0,q1,rm0,rm1,ev0,ev1;
wire[104:0]st0,st1;wire ov0,ov1;
natural35_divbank_reference bank0(clk,rst,rq0,nm0,dn0,q0,rm0,ov0,ce);
natural35_divbank_candidate bank1(clk,rst,rq1,nm1,dn1,q1,rm1,ov1,ce);
genvar k;generate for(k=0;k<35;k=k+1)begin:V
natural35_adsr_reference e0(clk,rst,ce,gate[k],a,d,s,r,ev0[k*16+:16],st0[k*3+:3],rq0[k],nm0[k*16+:16],dn0[k*16+:16],q0[k*16+:16],rm0[k*16+:16]);
natural35_adsr_candidate e1(clk,rst,ce,gate[k],a,d,s,r,ev1[k*16+:16],st1[k*3+:3],rq1[k],nm1[k*16+:16],dn1[k*16+:16],q1[k*16+:16],rm1[k*16+:16]);
end endgenerate
integer n,j,checks=0,seed=59179,frames=0,att=0,decay=0,sus=0,rel=0;
always @(negedge clk)if(!rst)begin
 checks=checks+1;
 if({ev0,st0,rq0,nm0,dn0,q0,rm0,ov0}!=={ev1,st1,rq1,nm1,dn1,q1,rm1,ov1})
  $fatal(1,"cycle mismatch frame=%0d clock=%0d",frames,checks);
 if(st0[2:0]==1)att=att+1;if(st0[2:0]==2)decay=decay+1;
 if(st0[2:0]==3)sus=sus+1;if(st0[2:0]==4)rel=rel+1;
end
initial begin
 repeat(4)@(negedge clk);rst=0;
 for(n=0;n<2500;n=n+1)begin
  frames=n;
  if(n%61==0)gate={35{1'b1}};
  if(n%61==37)gate=0;
  if(n%7==0 && n>500)gate={$random(seed),$random(seed)};
  if(n%29==0)begin a=$random(seed)%16;d=$random(seed)%32;s=$random(seed);r=$random(seed)%20;end
  if(n%113==0)begin a=0;d=0;r=0;end
  if(n==1500)begin a=65535;d=65535;r=65535;s=65535;end
  if(n==1600)begin a=1;d=1;r=1;s=0;end
  if(n==1800)begin a=17;d=65;r=33;s=32768;end
  ce=1;@(negedge clk);ce=0;
  repeat(1023)@(negedge clk);
  if(ov0 || ov1)$fatal(1,"frame overrun");
  if(n==999 || n==1999)begin rst=1;repeat(3)@(negedge clk);rst=0;end
 end
 if(att==0 || decay==0 || sus==0 || rel==0)$fatal(1,"state coverage");
 $display("PASS ADSR resource: %0d clocks, %0d frames x35; ATT/DEC/SUS/REL=%0d/%0d/%0d/%0d, all ports cycle-equal",checks,frames+1,att,decay,sus,rel);
 $finish;
end
endmodule
'''


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--synth', action='store_true')
    p.add_argument('--production', action='store_true')
    args = p.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    files = []
    for module, transform in [('natural35_adsr', candidate_adsr),
                              ('natural35_divbank', candidate_bank)]:
        base = BASE / (module + '.v')
        if not base.exists():
            base.parent.mkdir(parents=True, exist_ok=True)
            base.write_bytes((ROOT / 'src/natural35' / base.name).read_bytes())
        old = base.read_text()
        new = ((ROOT / 'src/natural35' / base.name).read_text()
               if args.production else transform(old))
        for label, text in [('reference', old), ('candidate', new)]:
            path = OUT / (module + '_' + label + '.v')
            path.write_text(text.replace('module ' + module + '(',
                                        'module ' + module + '_' + label + '(', 1))
            files.append(path)
    bench = OUT / 'tb.sv'
    bench.write_text(BENCH)
    files += [ROOT / 'src/synth/div16.v', bench]
    frozen = {str(f): sha(f) for f in files}
    if args.production:
        frozen.update({str(ROOT / 'src/natural35' / name):
                       sha(ROOT / 'src/natural35' / name)
                       for name in ['natural35_adsr.v', 'natural35_divbank.v']})
    work = OUT / 'work'
    if not work.exists():
        run([MSIM / 'vlib.exe', work], OUT, 'vlib')
    run([MSIM / 'vlog.exe', '-quiet', '-sv', '-work', work, *files], OUT, 'compile')
    run([MSIM / 'vsim.exe', '-c', '-quiet', '-lib', work, 'tb',
         '-do', 'onerror {quit -code 1}; run -all; quit -code 0'], OUT, 'run')
    log = (OUT / 'run.log').read_text()
    assert 'PASS ADSR resource' in log and 'Fatal' not in log, log[-2000:]
    assert all(sha(Path(f)) == h for f, h in frozen.items())
    result = dict(passed=True, production=args.production, inputs=frozen,
                  log=log, hardware_tested=False)
    if args.synth:
        resources = {}
        for module in ['natural35_adsr', 'natural35_divbank']:
            resources[module] = {}
            for label in ['reference', 'candidate']:
                folder = OUT / (module + '_' + label)
                folder.mkdir(exist_ok=True)
                top = module + '_' + label
                tcl = folder / 'synth.tcl'
                tcl.write_text('set_device -name GW5AST-138B GW5AST-LV138PG484AC1/I0\n' +
                    f'add_file {{{(OUT / (top+".v")).as_posix()}}}\n' +
                    f'add_file {{{(ROOT/"src/synth/div16.v").as_posix()}}}\n' +
                    f'set_option -top_module {top}\nset_option -output_base_name probe\n' +
                    'set_option -verilog_std v2001\nrun syn\n')
                run([GOWIN, tcl], folder, 'synth')
                resources[module][label] = ET.parse(
                    folder / 'impl/gwsynthesis/probe_syn_rsc.xml').getroot().attrib
        result['resources'] = resources
        (OUT / 'synthesis-result.json').write_text(json.dumps(result, indent=2))
    (OUT / 'result.json').write_text(json.dumps(result, indent=2))
    print('\n'.join(line for line in log.splitlines() if 'PASS ADSR resource' in line))
    if args.synth:
        print(json.dumps(result['resources'], indent=2))


if __name__ == '__main__':
    main()
