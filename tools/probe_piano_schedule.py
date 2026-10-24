"""Isolated five-slot scheduling proof; no production files are overwritten."""
import json,hashlib,subprocess,zipfile
from pathlib import Path
import fast_natural35_config,fast_lut_sim,fast_natural38_config
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'sim_out/night-20261023/schedule-probe-v25'
BIN=ROOT.parents[1]/'tmp/iverilog12/app/bin'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    OUT.mkdir(parents=True,exist_ok=False)
    source=ROOT/'src/natural35/natural38_piano_bank.v'
    refs=[ROOT/'src/natural35'/f for f in ['natural35_piano_bank.v','natural35_extra_piano_bank.v','natural35_extra_config_rom.v']]
    refs += [fast_natural35_config.verified_model(),fast_lut_sim.verified_library(),fast_natural38_config.verified_model(),ROOT/'sim/tb_natural38_shared.sv']
    originals=[source,*refs,*sorted((ROOT/'rom').glob('*.hex')),Path(__file__)]
    hashes={p.relative_to(ROOT).as_posix():sha(p) for p in originals}
    with zipfile.ZipFile(OUT/'source-inputs.zip','w',zipfile.ZIP_DEFLATED) as z:
        for p in originals:z.write(p,p.relative_to(ROOT))
    s=source.read_text()
    s=s.replace('reg [27:0] ef,es;', '''reg [27:0] ef,es;
        reg [44:0] fast_product,slow_product /* synthesis syn_dspstyle="dsp" */;
        wire [27:0] fast_loss=(fast_product[44:24]==0)?28'd1:{7'd0,fast_product[44:24]};
        wire [27:0] slow_loss=(slow_product[44:24]==0)?28'd1:{7'd0,slow_product[44:24]};''')
    s=s.replace('ef<=0; es<=0;', 'fast_product<=0;slow_product<=0;ef<=0; es<=0;')
    start=s.index('                    3: begin\n')
    end=s.index('                    12: state<=13;',start)
    s=s[:start]+'''                    3: begin
                        next_phase<=phase_value+frequency_product[47:16];
                        sine_address<=phase_value[31:22];
                        fast_product<=ef*rate_fast;
                        slow_product<=es*rate_slow;
                        mul_a<=$signed({1'b0,level}); mul_b<=$signed({2'b0,ea});
                        state<=4;
                    end
                    4: begin
                        sine_value<=sine[sine_address];
                        next_fast<=(frame_gain==0 || ef<512 || fast_loss>=ef)?28'd0:ef-fast_loss;
                        next_slow<=(frame_gain==0 || es<512 || slow_loss>=es)?28'd0:es-slow_loss;
                        next_attack<=attack_sum[16]?16'hffff:attack_sum[15:0];
                        state<=5;
                    end
                    5: begin level_product<=mul_result[32:0]; state<=6; end
                    6: begin
                        mul_a<=sine_value;
                        mul_b<=$signed({2'b0,level_product[31:16]});
                        ctx_we<=1;ctx_wa<=slot*NWORD+index;
                        ctx_wd<={next_attack,next_slow,next_fast,next_phase};
                        state<=7;
                    end
                    7: state<=8;
                    8: begin sample_product<=mul_result[32:0]; state<=9; end
                    9: begin
                        accumulator<=next_sum;
                        if(index==15) begin
                            mul_a<=frame_noise;
                            mul_b<=$signed({2'b0,noise_env[23:8]});
                            state<=12;
                        end else begin index<=index+1'b1; state<=1; end
                    end
'''+s[end:]
    candidate=OUT/'natural38_piano_bank.v';candidate.write_text(s)
    files=[candidate,*refs];image=OUT/'test.vvp'
    for phase,args in [('compile',[BIN/'iverilog.exe','-g2012','-s','tb_natural38_shared','-o',image,*files]),('run',[BIN/'vvp.exe','-i',image])]:
        with (OUT/f'{phase}.log').open('w') as log:
            r=subprocess.run(list(map(str,args)),cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
        if r.returncode:raise RuntimeError(f'{phase} failed; see {OUT}')
    log=(OUT/'run.log').read_text()
    unchanged=all(sha(ROOT/p)==h for p,h in hashes.items())
    result=dict(passed='PASS shared38' in log and unchanged,source_unchanged=unchanged,inputs=hashes,candidate_sha256=sha(candidate),log=log,physical_tested=False)
    (OUT/'result.json').write_text(json.dumps(result,indent=2));print(log,flush=True)
    assert result['passed']
if __name__=='__main__':main()
