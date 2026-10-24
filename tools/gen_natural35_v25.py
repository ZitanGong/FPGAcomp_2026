"""Regenerate v23, then losslessly share 38 piano voices across eight engines."""
from pathlib import Path
import re, subprocess, sys
ROOT=Path(__file__).resolve().parents[1]

def apply(root):
    def read(p):return (root/p).read_text(encoding='utf-8')
    def put(p,s):(root/p).write_text(s,encoding='utf-8')
    refs=[4,5,6,0,1,2,3]*2+[11,12,13,7,8,9,10]+[18,19,20,14,15,16,17]*2+[3,0,7,3,3,3,3]
    assert len(refs)==42
    bank=read('src/natural35/natural35_piano_bank.v')
    bank=bank.replace('module natural35_piano_bank','module natural38_piano_bank').replace('NVOX = 36','NVOX = 40').replace('VPV  = 4','VPV  = 5')
    fn='function integer reference_index;input integer n;begin case(n)\n'+''.join(f'{i}:reference_index={r};\n' for i,r in enumerate(refs))+'default:reference_index=3;endcase end endfunction'
    bank=re.sub(r'function integer reference_index;.*?endfunction',fn,bank,flags=re.S)
    bank=bank.replace('reg [1:0] slot;','reg [2:0] slot;').replace('natural35_config_rom','natural38_config_rom')
    bank=bank.replace('wire act_gate    = v_gate[actv];', '''// Only these five voices may route into this engine. Global variable
        // part selects otherwise admit unreachable slots from adjacent engines.
        wire [VPV-1:0] local_gates=v_gate[e*VPV+:VPV];
        wire [VPV-1:0] local_enables=v_enable[e*VPV+:VPV];
        wire [VPV*32-1:0] local_fcw=v_fcw[e*VPV*32+:VPV*32];
        localparam [15:0] S0=ks_delay(e*VPV),S1=ks_delay(e*VPV+1),S2=ks_delay(e*VPV+2),S3=ks_delay(e*VPV+3),S4=ks_delay(e*VPV+4);
        localparam [79:0] LOCAL_SEEDS={S4,S3,S2,S1,S0};
        wire [15:0] act_seed_delay=LOCAL_SEEDS[slot*16+:16];
        wire act_gate = local_gates[slot];''')
    bank=bank.replace('v_enable[actv]','local_enables[slot]').replace('v_fcw[actv*32 +: 32]','local_fcw[slot*32 +: 32]').replace('ks_delay(actv)','act_seed_delay')
    bank=bank.replace('pcm_hold[3]<=0;', 'pcm_hold[3]<=0; pcm_hold[4]<=0;')
    bank=bank.replace('assign v_pcm[(VPV*e+3)*16 +: 16] = pcm_hold[3];','assign v_pcm[(VPV*e+3)*16 +: 16] = pcm_hold[3];\n        assign v_pcm[(VPV*e+4)*16 +: 16] = pcm_hold[4];')
    bank=read('tools/templates/v25_fast_bank.v')
    bank=bank.replace('NVOX = 40','NVOX = 42').replace('VPV  = 5','VPV  = 6')
    bank=bank.replace('S4=ks_delay(e*VPV+4);','S4=ks_delay(e*VPV+4),S5=ks_delay(e*VPV+5);')
    bank=bank.replace('[79:0] LOCAL_SEEDS={S4,S3,S2,S1,S0}', '[95:0] LOCAL_SEEDS={S5,S4,S3,S2,S1,S0}')
    bank=bank.replace('pcm_hold[4]<=0;', 'pcm_hold[4]<=0;pcm_hold[5]<=0;')
    bank=bank.replace('assign v_pcm[(VPV*e+4)*16 +: 16] = pcm_hold[4];', 'assign v_pcm[(VPV*e+4)*16 +: 16] = pcm_hold[4];\n        assign v_pcm[(VPV*e+5)*16 +: 16] = pcm_hold[5];')
    put('src/natural35/natural38_piano_bank.v',bank)
    code=['// Exact 128-address hybrid parameter ROM; no coefficient changes.', 'module natural38_config_rom #(parameter ENGINE=0)(input clk,rst,en,input[6:0]addr,output[207:0]q);','generate']
    for e in range(7):
        words=sum(([int(x,16) for x in read(f'rom/piano_{r:02}.hex').split()] for r in refs[e*6:e*6+6]),[])+[0]*32
        assert len(words)==128
        cols=[sum(((w>>b)&1)<<a for a,w in enumerate(words)) for b in range(208)]
        uniq=sorted(set(cols)-{0,(1<<128)-1})
        def deps(c):return [b for b in range(7) if any(((c>>a)^(c>>(a^(1<<b))))&1 for a in range(128))]
        stored=sorted(uniq,key=lambda c:(-len(deps(c)),c))[:64]
        code += [f'if(ENGINE=={e})begin: bank{e}', 'wire[63:0]ram_q;reg[207:0]held;wire[207:0]data;']
        for lane in range(2):
            pars=['.BIT_WIDTH(32)',".READ_MODE(1'b0)",'.RESET_MODE("SYNC")']
            for g in range(16):
                v=sum(((stored[lane*32+b]>>(g*8+j))&1)<<(j*32+b) for j in range(8) for b in range(32))
                pars.append(f".INIT_RAM_{g:02X}(256'h{v:064x})")
            code.append('pROM #('+','.join(pars)+f') lane{lane}(.DO(ram_q[{lane*32}+:32]),.AD({{2\'d0,addr,5\'b11111}}),.CLK(clk),.CE(en|rst),.OCE(1\'b0),.RESET(rst));')
        for i,c in enumerate(uniq):
            if c in stored:continue
            code.append(f'wire bit{i};')
            halves=[c&((1<<64)-1),c>>64]
            for h,v in enumerate(halves):
                code.append(f"wire b{i}_{h}; LUT6 #(.INIT(64'h{v:016x})) lut{i}_{h}(.F(b{i}_{h}),"+','.join(f'.I{k}(addr[{k}])' for k in range(6))+');')
            code.append(f'assign bit{i}=addr[6]?b{i}_1:b{i}_0;')
        for b,c in enumerate(cols):
            value="1'b0" if c==0 else "1'b1" if c==(1<<128)-1 else f'bit{uniq.index(c)}' if c not in stored else "1'b0"
            code.append(f'assign data[{b}]={value};assign q[{b}]='+ (f'ram_q[{stored.index(c)}];' if c in stored else f'held[{b}];'))
        code+=['always @(posedge clk)if(rst)held<=0;else if(en)held<=data;','end']
    code+=['endgenerate','endmodule'];put('src/natural35/natural38_config_rom.v','\n'.join(code)+'\n')
    s=read('src/natural35/natural35_extra_synth.v')
    s=s.replace('parameter FCW_WRITABLE=21','parameter EXTERNAL_PIANO=0, parameter FCW_WRITABLE=21')
    s=s.replace('input [23:0] key_vel','input[47:0] external_piano,input [23:0] key_vel')
    s=s.replace('    natural35_extra_piano_bank u_piano_bank(', '    generate if(EXTERNAL_PIANO)begin assign piano_pcm={16\'d0,external_piano};end else begin: local_piano\n    natural35_extra_piano_bank u_piano_bank(')
    s=s.replace('.v_pcm(piano_pcm));','.v_pcm(piano_pcm));\n    end endgenerate')
    put('src/natural35/natural35_extra_synth.v',s)
    s=read('src/natural35/natural35_synth.v')
    s=s.replace('wire [36*16-1:0] piano_pcm;', 'wire [42*16-1:0] piano_pcm;')
    s=s.replace('wire [36*32-1:0] piano_fcw;', 'wire [42*32-1:0] piano_fcw;\n    reg[31:0]extra_fcw[0:2];initial $readmemh("rom/natural35_extra_fcw.hex",extra_fcw);')
    s=s.replace("assign piano_fcw[35*32+:32]=32'd0;", "assign piano_fcw[35*32+:224]={128'd0,extra_fcw[2],extra_fcw[1],extra_fcw[0]};")
    s=s.replace('natural35_piano_bank u_piano_bank(', 'natural38_piano_bank u_piano_bank(')
    s=s.replace(".v_gate({1'b0,keys})", ".v_gate({4'd0,EXTRA_EN?extra_gate:3'd0,keys})")
    s=s.replace(".v_enable({1'b0,{35{timbre==2'd3}}})", ".v_enable({4'd0,{3{EXTRA_EN && timbre==2'd3}},{35{timbre==2'd3}}})")
    s=s.replace('natural35_extra_synth #(', 'natural35_extra_synth #(.EXTERNAL_PIANO(1),')
    s=s.replace('.samples(extra_samples)', '.external_piano(piano_pcm[35*16+:48]),.samples(extra_samples)')
    put('src/natural35/natural35_synth.v',s)
    s=read('build_natural35.tcl').replace('synth_natural35_v23','synth_natural35_v25')
    for f in ['natural38_piano_bank','natural38_config_rom']:
        line=f'add_file src/natural35/{f}.v'
        s=s.replace(line+'\n','')
        s=s.replace('add_file src/audio_core.v',line+'\nadd_file src/audio_core.v')
    s=s.replace('set_option -route_option 1','set_option -route_option 0').replace('set_option -replicate_resources 1','set_option -replicate_resources 0')
    put('build_natural35.tcl',s)

def main():
    for name in ['gen_natural35.py','gen_natural35_logic.py','gen_natural35_integration.py']:
        subprocess.run([sys.executable,str(ROOT/'tools'/name)],cwd=ROOT,check=True)
    apply(ROOT)
    print('Generated v25: seven six-slot engines, parallel envelope scheduling.')
if __name__=='__main__':main()
