"""Optional test-only LUT acceleration. Installed vendor library stays untouched.

Known addresses use a vector lookup; X/Z addresses use the same ternary mux
tree semantics as the vendor UDP. Exhaustive input tests compare these models
against the unmodified vendor models before use. Never used for synthesis.
"""
from pathlib import Path
import re,subprocess,hashlib,json,random
import validate_opt as config
ROOT=config.ROOT;OUT=ROOT/'sim_out/v17-validation/fast-lut-model'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def verified_library():
    result=json.loads((OUT/'result.json').read_text())
    library=OUT/'prim_fast_lut.v'
    assert result['passed'] and result['vendor_sha256']==sha(config.PRIM),'Vendor library changed; rerun fast_lut_sim.py.'
    assert result['test_library_sha256']==sha(library),'Test library changed; rerun fast_lut_sim.py.'
    assert result['helper_sha256']==sha(Path(__file__)),'Model generator changed; rerun fast_lut_sim.py.'
    return library
def model(n,name):
    def tree(bit,offset):
        if bit<0:return f'INIT[{offset}]'
        return f'(I{bit}?{tree(bit-1,offset+(1<<bit))}:{tree(bit-1,offset)})'
    pins=','.join(f'I{i}' for i in range(n));addr=','.join(f'I{i}' for i in reversed(range(n)))
    return f'''module {name}(F,{pins});
parameter INIT={1<<n}'h0;
input {pins}; output F; wire [{n-1}:0] address={{{addr}}};
assign F=((^address)===1'bx)?{tree(n-1,0)}:INIT[address];
endmodule
'''
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    if config.PRIM.resolve()==(OUT/'prim_fast_lut.v').resolve():
        raise SystemExit('GOWIN_PRIM must point at the unmodified vendor library, not the fast test library.')
    models='\n'.join(model(n,f'FAST_LUT{n}') for n in range(1,7))
    (OUT/'models.v').write_text(models)
    rng=random.Random(17);instances=[];checks=0
    for n in range(1,7):
        mask=(1<<(1<<n))-1
        values={0,mask,*[1<<i for i in range(1<<n)],*[mask^(1<<i) for i in range(1<<n)],*[rng.getrandbits(1<<n) for _ in range(16)]}
        for init in sorted(values):
            pins=','.join(f'.I{i}(a[{i}])' for i in range(n))
            for label,prefix in [('fast','FAST_'),('slow','')]:
                instances.append(f"{prefix}LUT{n} #(.INIT({1<<n}'h{init:x})) {label}_{checks}(.F({label}[{checks}]),{pins});")
            checks+=1
    bench=f'''`timescale 1ns/1ps
module tb_fast_lut;
reg [5:0] a;wire [{checks-1}:0] fast,slow;integer pattern,i,tmp,compares=0;
{chr(10).join(instances)}
initial begin
for(pattern=0;pattern<4096;pattern=pattern+1)begin
 tmp=pattern;
 for(i=0;i<6;i=i+1)begin
  case(tmp%4)0:a[i]=0;1:a[i]=1;2:a[i]=1'bx;3:a[i]=1'bz;endcase
  tmp=tmp/4;
 end
 #1;if(fast!==slow)$fatal(1,"LUT mismatch input=%b",a);
 compares=compares+{checks};
end
$display("PASS fast LUT models: %0d comparisons, all 4096 six-input 0/1/X/Z combinations",compares);$finish;
end
endmodule
'''
    (OUT/'tb.sv').write_text(bench);image=OUT/'test.vvp'
    for label,args in [('compile',[config.BIN/'iverilog.exe','-g2012','-s','tb_fast_lut','-o',image,config.PRIM,OUT/'models.v',OUT/'tb.sv']),('run',[config.BIN/'vvp.exe','-i',image])]:
        with (OUT/f'{label}.log').open('w') as log:subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True)
    result=(OUT/'run.log').read_text();assert 'PASS fast LUT models' in result and 'FATAL' not in result
    text=config.PRIM.read_bytes().decode('latin1')
    for n in range(1,7):
        text,count=re.subn(r'\bmodule LUT'+str(n)+r'\s*\(.*?\bendmodule',lambda m:model(n,f'LUT{n}'),text,count=1,flags=re.S)
        assert count==1
    library=OUT/'prim_fast_lut.v';library.write_bytes(text.encode('latin1'))
    (OUT/'result.json').write_text(json.dumps(dict(passed=True,comparisons=checks*4096,
        vendor_sha256=sha(config.PRIM),test_only_library=str(library),test_library_sha256=sha(library),
        helper_sha256=sha(Path(__file__)),log=result),indent=2))
    print(result);print(library)
if __name__=='__main__':main()
