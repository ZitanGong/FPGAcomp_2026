"""Build v21 five-octave white-key RTL from the preserved v20 engines.

The inner 21 keys retain the fitted coefficients exactly. Outside the measured
range use the nearest same-note register's modal coefficients, with actual C2
or C6 frequency. This is extrapolation, not a new acoustic measurement.
"""
from pathlib import Path
import re,math,json

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'src/natural35'
WHITE = [0, 2, 4, 5, 7, 9, 11]
PHYSICAL = [4, 5, 6, 0, 1, 2, 3]

def emit(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding='utf-8')

def main():
    base = int((ROOT/'rom/notes.hex').read_text().split()[4], 16)
    frequencies = [round(base * 2 ** ((12*(n//7-1)+WHITE[n%7])/12)) for n in range(35)]
    emit(ROOT/'rom/natural35_fcw.hex', ''.join(f'{v:08x}\n' for v in frequencies))
    original = [int(s, 16) for s in (ROOT/'rom/notes.hex').read_text().split()]
    # Preserve exact integer FCWs on the original three octaves.
    for n in range(7, 28):
        frequencies[n] = original[7*(n//7-1)+PHYSICAL[n%7]]
    emit(ROOT/'rom/natural35_fcw.hex', ''.join(f'{v:08x}\n' for v in frequencies))
    mapped = [7*min(2, max(0, n//7-1))+PHYSICAL[n%7] for n in range(36)]
    words = []; muted=[]
    for n in range(36):
        records=[int(x,16) for x in (ROOT/f'rom/piano_{mapped[n]:02}.hex').read_text().split()]
        if 28<=n<35:
            for h,w in enumerate(records):
                if frequencies[n]*((w>>80)&0xffffff)>=1<<47:
                    records[h]=w&~((1<<48)-1);muted.append([n,h])
        words.extend(f'{w:052x}' for w in records)
    for engine in range(9):
        emit(ROOT/f'rom/natural35_piano_{engine:02}.hex', '\n'.join(words[engine*64:engine*64+64])+'\n')
    bank = (ROOT/'src/synth/piano_bank.v').read_text()
    bank = bank.replace('module piano_bank #(', 'module natural35_piano_bank #(').replace('NVOX = 21', 'NVOX = 36')
    bank = bank.replace('VPV  = 3', 'VPV  = 4')
    bank = bank.replace('wire [4:0] actv', 'wire [5:0] actv')
    bank = bank.replace('piano_config_rom #(.ENGINE(e))', 'natural35_config_rom #(.ENGINE(e))')
    bank = bank.replace('case(index)', 'case(reference_index(index))')
    mapping_fn = 'function integer reference_index;input integer n;begin case(n)\n'+''.join(f'{n}:reference_index={mapped[n]};\n' for n in range(36))+'default:reference_index=11;endcase end endfunction\n'
    bank = bank.replace('    // Physical-key order', mapping_fn+'    // Physical-key order',1)
    bank=bank.replace('always @(posedge clk) ctx_q <= ctxm[caddr];', "wire[6:0]read_addr=(ephase==E_SWIN && sub && widx<NWORD-1)?caddr+7'd1:caddr;\n        always @(posedge clk) ctx_q <= ctxm[read_addr];")
    bank=bank.replace('load_word(widx,ctx_q);\n                        sub<=0;', 'load_word(widx,ctx_q);')
    bank=bank.replace('''                    if(!sub) sub<=1;
                    else begin
                        ctx_we<=1;''', '''                    begin
                        ctx_we<=1;''')
    bank=bank.replace('assign v_pcm[(VPV*e+2)*16 +: 16] = pcm_hold[2];', 'assign v_pcm[(VPV*e+2)*16 +: 16] = pcm_hold[2];\n        assign v_pcm[(VPV*e+3)*16 +: 16] = pcm_hold[3];')
    bank=bank.replace('pcm_hold[0]<=0; pcm_hold[1]<=0; pcm_hold[2]<=0;', 'pcm_hold[0]<=0; pcm_hold[1]<=0; pcm_hold[2]<=0; pcm_hold[3]<=0;')
    from natural35_piano_memory import optimize
    emit(OUT/'natural35_piano_bank.v', optimize(bank))
    logic = (ROOT/'tools/gen_piano_logic.py').read_text(encoding='utf-8')
    logic = logic.replace('for e in range(7):', 'for e in range(9):')
    logic = logic.replace("words=[int(s,16) for n in range(e*3,e*3+3) for s in (ROOT/f'rom/piano_{n:02}.hex').read_text().split()]", "words=[int(s,16) for s in (ROOT/f'rom/natural35_piano_{e:02}.hex').read_text().split()]")
    logic = logic.replace('assert len(words)==48', 'assert len(words)==64').replace('words += [0]*16', '# All four slots occupied')
    logic = logic.replace('for group in range(6):','for group in range(8):').replace('records=336','records=576')
    logic = logic.replace("src/synth/piano_config_blocks.vh", "src/natural35/natural35_config_blocks.vh")
    emit(ROOT/'tools/gen_natural35_logic.py', logic)
    emit(OUT/'natural35_config_rom.v', 'module natural35_config_rom #(parameter ENGINE=0)(input clk,rst,en,input[5:0]addr,output[207:0]q);\n`include "src/natural35/natural35_config_blocks.vh"\nendmodule\n')
    voice = (ROOT/'src/synth/voice.v').read_text(encoding='utf-8').replace('module voice #(', 'module natural35_voice #(')
    # C2 needs ~783 samples: never wrap a 9-bit delay pointer at 511.
    voice = voice.replace('reg signed [23:0] ks_mem [0:511]', 'localparam KS_AW = KS_DELAY>512 ? 10 : 9;\n    reg signed [23:0] ks_mem [0:(1<<KS_AW)-1]')
    voice = voice.replace('reg [8:0] ks_ptr', 'reg [KS_AW-1:0] ks_ptr').replace('reg [8:0] ks_feedback_addr', 'reg [KS_AW-1:0] ks_feedback_addr')
    voice = voice.replace('sine_rom #(', 'natural35_wave_rom #(')
    # For sine/organ colour is65535; round(body*65535/65536)==body
    # for ALL signed16 inputs. Piano/pluck ignore this path. Keep its timing.
    voice=voice.replace('reg [15:0] amp, colour;', 'reg [15:0] amp;reg signed[15:0]body_delay;')
    voice=voice.replace('reg [15:0] spectral_age;', '')
    voice=voice.replace('reg signed [32:0] attack_product, body_product;', '')
    voice=re.sub(r'    wire signed \[16:0\] attack_weight=.*?(?=    wire signed \[33:0\] pcm_rounded)', '', voice, flags=re.S)
    voice=voice.replace('phase<=0; amp<=0; colour<=0; spectral_age<=0;', 'phase<=0; amp<=0; body_delay<=0;')
    voice=voice.replace('attack_product<=0; body_product<=0; ', '')
    voice=re.sub(r'                // 16/65536.*?spectral_age<=0;\n', '', voice, count=1, flags=re.S)
    voice=re.sub(r'                else if \(\(gate \|\| selected_env!=0\).*?else if \(!gate && selected_env==0\) spectral_age<=0;\n','',voice,flags=re.S)
    voice=voice.replace("                colour <= (timbre==2'd2 || timbre==2'd3) ? spectral_age : 16'hffff;", '')
    voice=voice.replace('attack_product <= wave_attack*attack_weight;\n                body_product <= wave_body*body_weight;', 'body_delay <= wave_body;')
    voice=voice.replace('wave_mix <= blend_rounded[31:16]', 'wave_mix <= body_delay')
    voice=voice.replace('parameter integer KS_DELAY = 195,', 'parameter integer KS_DELAY = 195,\n    parameter [12:0] KS_BLEND = 13\'d2048,')
    voice=voice.replace('wire signed [23:0] ks_average=ks_pair_unbiased>>>1;', '''wire signed[24:0]ks_difference=$signed({ks_z1[23],ks_z1})-$signed({ks_read[23],ks_read});
    wire signed[38:0]weighted_difference=ks_difference*$signed({1'b0,KS_BLEND});
    wire signed[38:0]ks_read_ext={{15{ks_read[23]}},ks_read};
    wire signed[38:0]weighted_sum=(ks_read_ext<<<12)+weighted_difference;
    wire signed[38:0]weighted_truncated=weighted_sum+(weighted_sum[38]?39'sd4095:39'sd0);
    wire signed [23:0] ks_average=KS_BLEND==2048 ? ks_pair_unbiased>>>1 : weighted_truncated>>>12;''')
    voice=voice.replace('output reg valid\n', 'output reg valid,output div_request,output[15:0]div_num,div_den,input[15:0]div_quo,div_rem\n')
    voice=voice.replace('adsr u_env(clk,rst,ce,gate,a_n,d_n,s_lv,r_n,adsr_env,state);', 'natural35_adsr u_env(clk,rst,ce,gate,a_n,d_n,s_lv,r_n,adsr_env,state,div_request,div_num,div_den,div_quo,div_rem);')
    emit(OUT/'natural35_voice.v', voice)
    adsr=(ROOT/'src/synth/adsr.v').read_text()
    adsr=adsr.replace('module adsr(', 'module natural35_adsr(').replace('output reg [2:0] state\n','output reg [2:0] state,output div_request,output[15:0]div_num,div_den,input[15:0]div_quo,div_rem\n')
    adsr=adsr.replace('div16 u_div(clk,rst,go,span,den,quo,rem,busy,done);', 'assign div_request=go;assign div_num=span;assign div_den=den;assign quo=div_quo;assign rem=div_rem;')
    emit(OUT/'natural35_adsr.v',adsr)
    wave = (ROOT/'rom/timbres4_half.hex').read_text().split()[:1024]
    emit(ROOT/'rom/natural35_waves.hex', '\n'.join(wave)+'\n')
    emit(ROOT/'rom/natural35_body.hex',''.join(f'{int(w,16)>>16:04x}\n' for w in wave))
    emit(OUT/'natural35_wave_rom.v', '''// Piano/pluck samples use their physical models, never wavetable banks 2/3.
// Keep the ORIGINAL sine/organ samples and read latency, drop unused banks.
module natural35_wave_rom #(parameter FILE="rom/timbres4.hex",AW=12,COMPACT=1)(input clk,en,input[AW-1:0]addr,output signed[15:0]q_attack,q_body);
reg[15:0]mem[0:1023] /* synthesis syn_romstyle="block_rom" */;
reg[15:0]data;reg negative;
wire[8:0]reflected=addr[9]?(9'd0-addr[8:0]):addr[8:0];
initial $readmemh("rom/natural35_body.hex",mem);
always @(posedge clk)if(en)begin data<=mem[{addr[10],reflected}];negative<=addr[9];end
assign q_attack=16'sd0;
assign q_body=negative?-$signed(data):$signed(data);
endmodule
''')
    synth = (ROOT/'src/synth/synth21.v').read_text()
    synth = synth.replace('module synth21 #(', 'module natural35_synth #(').replace('"rom/notes.hex"', '"rom/natural35_fcw.hex"')
    synth = synth.replace('[20:0]', '[34:0]').replace('[0:20]', '[0:34]').replace('[335:0]', '[559:0]').replace('[167:0]', '[279:0]')
    synth = synth.replace('<21;', '<35;').replace('21*16', '36*16').replace('21*32', '36*32')
    synth = synth.replace('case(index)', 'case(legacy_index(index))')
    insert = '    function integer legacy_index;input integer n;begin case(n)\n'
    insert += ''.join(f'        {n}:legacy_index={mapped[n]};\n' for n in range(35))
    insert += '        default:legacy_index=11;endcase end endfunction\n'
    synth = synth.replace('    reg [31:0] init_fcw', insert+'    reg [31:0] init_fcw', 1)
    # Delay and loss depend on actual frequency rather than the extrapolated
    # reference coefficient bank. Existing inner pitches retain exact delays.
    delay = [round(51269.53125/(440*2**((36+12*(n//7)+WHITE[n%7]-69)/12))-.5) for n in range(35)]
    old_delay = [293,261,232,207,391,348,310,146,130,116,103,195,174,155,73,65,58,51,97,87,77]
    for n in range(7,28): delay[n]=old_delay[mapped[n]]
    blend=[2048]*35;tuning=[]
    for n in range(28,35):
        period=(1<<32)/frequencies[n];delay[n]=math.floor(period)
        omega=2*math.pi/period;phi=omega*(period-delay[n])
        alpha=math.sin(phi)/(math.sin(omega-phi)+math.sin(phi))
        blend[n]=round(alpha*4096)
        assert 0<=blend[n]<=4096
        tuning.append(dict(key=n,delay=delay[n],blend_q12=blend[n],period=period))
    bfn='function[12:0]ks_blend;input integer index;begin case(index)\n'+''.join(f'{n}:ks_blend=13\'d{blend[n]};\n' for n in range(28,35))+"default:ks_blend=13'd2048;endcase end endfunction\n"
    dfn = 'function integer ks_delay;input integer index;begin case(index)\n'+''.join(f'{n}:ks_delay={d};\n' for n,d in enumerate(delay))+'default:ks_delay=195;endcase end endfunction'
    synth = re.sub(r'function integer ks_delay;.*?endfunction', dfn, synth, flags=re.S)
    synth=synth.replace('    // Choose the damping shift', bfn+'    // Choose the damping shift')
    synth=synth.replace('.KS_DELAY(ks_delay(g)),', '.KS_DELAY(ks_delay(g)),.KS_BLEND(ks_blend(g)),')
    synth = synth.replace('piano_bank u_piano_bank', 'natural35_piano_bank u_piano_bank')
    synth = synth.replace('.v_gate(keys)', ".v_gate({1'b0,keys})").replace(".v_enable({21{timbre==2'd3}})", ".v_enable({1'b0,{35{timbre==2'd3}}})")
    synth = synth.replace('    genvar pg;', "    assign piano_fcw[35*32+:32]=32'd0;\n    genvar pg;")
    synth = synth.replace('voice #(', 'natural35_voice #(').replace('strike_gain u_gain', 'strike_gain #(.N(35)) u_gain')
    synth=synth.replace('    genvar g;', '''    wire[34:0]div_req;wire[559:0]div_num,div_den,div_quo,div_rem;wire div_overrun;
    natural35_divbank divs(clk,rst,div_req,div_num,div_den,div_quo,div_rem,div_overrun,ce);
    genvar g;''')
    synth=synth.replace('.pcm(voices[g*16 +: 16]),.valid(vv[g])', '.pcm(voices[g*16 +: 16]),.valid(vv[g]),.div_request(div_req[g]),.div_num(div_num[g*16+:16]),.div_den(div_den[g*16+:16]),.div_quo(div_quo[g*16+:16]),.div_rem(div_rem[g*16+:16])')
    synth = synth.replace('mix21 #(', 'natural35_mix #(')
    start=synth.index('    wire [559:0] mix_pcm;')
    synth=synth[:start]+'''    wire mix_clip;
    natural35_mix #(.SHIFT(SHIFT),.GAIN(GAIN),.VEL_EN(VEL_EN)) u_mix(
      .clk(clk),.rst(rst),.valid(vv[0]),.pcm(voices),.volume(volume),.out(pcm),.done(valid),.clip(mix_clip),
      .ce(ce),.gates(keys),.velocity(key_vel));
    assign clip=mix_clip|div_overrun;
endmodule
'''
    emit(OUT/'natural35_synth.v', synth)
    mix = (ROOT/'src/synth/mix21.v').read_text().replace('module mix21 #(', 'module natural35_mix #(')
    mix = mix.replace('[335:0]', '[559:0]')
    # Serial accumulation replaces a 64-input addition tree. 35 clocks are
    # hidden inside the existing frame handoff and do not change sample rate.
    emit(OUT/'natural35_mix.v', '''module natural35_mix #(parameter SHIFT=6,GAIN=3,VEL_EN=0)(input clk,rst,valid,input[559:0]pcm,input[2:0]volume,output reg signed[15:0]out,output reg done,clip,input ce,input[34:0]gates,input[279:0]velocity);
reg[5:0]idx;reg[1:0]state;reg signed[21:0]sum;reg[4:0]vg;reg signed[31:0]product;reg finish;
reg[34:0]old_gate;reg[7:0]strike[0:34];integer i;
reg signed[24:0]strike_product;reg signed[15:0]scaled_sample;
wire signed[24:0]strike_rounded=strike_product+25'sd64-(strike_product[24]?25'sd1:25'sd0);
wire signed[15:0]sample=pcm[idx*16+:16];
wire signed[21:0]total=sum+scaled_sample;
wire signed[31:0]rounded=product+(32'sd1<<<(SHIFT+2))-(product[31]?32'sd1:32'sd0);
wire signed[31:0]scaled=rounded>>>(SHIFT+3);
always @(posedge clk)begin
 if(rst)begin idx<=0;state<=0;sum<=0;vg<=0;product<=0;finish<=0;done<=0;clip<=0;out<=0;old_gate<=0;strike_product<=0;scaled_sample<=0;for(i=0;i<35;i=i+1)strike[i]<=128;end
 else begin
  done<=0;finish<=0;
  if(ce)begin old_gate<=gates;for(i=0;i<35;i=i+1)if(gates[i]&&!old_gate[i])strike[i]<=velocity[i*8+:8]>128?128:velocity[i*8+:8];end
  case(state)
  0:if(valid)begin state<=1;idx<=0;sum<=0;
   case(volume)0:vg<=0;1:vg<=1;2:vg<=2;3:vg<=4;4:vg<=8;5:vg<=14;6:vg<=18;7:vg<=24;endcase
  end
  1:begin strike_product<=sample*$signed({1'b0,VEL_EN?strike[idx]:8'd128});state<=2;end
  2:begin scaled_sample<=strike_rounded[22:7];state<=3;end
  3:begin
   sum<=total;
   if(idx==34)begin product<=(GAIN==3?total+(total<<<1):total)*$signed({1'b0,vg});state<=0;finish<=1;end
   else begin idx<=idx+1'b1;state<=1;end
  end
  endcase
  if(finish)begin done<=1;clip<=0;
   if(scaled>32767)begin out<=16'sh7fff;clip<=1;end
   else if(scaled< -32768)begin out<=16'sh8000;clip<=1;end
   else out<=scaled[15:0];
  end
 end
end
endmodule
''')
    emit(ROOT/'rom/natural35_model.json',json.dumps(dict(muted_above_nyquist=muted,high_pluck_tuning=tuning,original_middle_octaves_unchanged=True),indent=2)+'\n')
    print('Generated natural35 engine candidate; not integrated or physically qualified.')

if __name__ == '__main__': main()
