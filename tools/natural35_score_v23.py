"""Three supplementary exact-pitch voices and original MIDI event scheduling.

The existing 35 models are untouched. B1 uses B3's modal envelope as an
extrapolation; F# uses adjacent F modal parameters with the correct FCW.
No recorded audio is embedded. Run only after base integration generation.
"""
from pathlib import Path
import re, math, json, hashlib
from collections import Counter,defaultdict
from midi_to_song import parse_midi, tick_to_ms, note_name

def apply(root):
    root=Path(root)
    def read(p):return (root/p).read_text(encoding='utf-8')
    def put(p,s):(root/p).write_text(s,encoding='utf-8')
    # Integration may be regenerated without regenerating the audio base.
    base=read('src/natural35/natural35_synth.v')
    if 'parameter EXTRA_EN=0,' in base:
        base=base.replace('parameter EXTRA_EN=0, ','').replace('input[2:0]extra_gate,','')
        a=base.index('    wire[47:0]extra_samples;');b=base.index('    wire mix_clip;',a)
        base=base[:a]+base[b:]
        base=base.replace('natural38_mix #(','natural35_mix #(').replace('.pcm({extra_samples,voices})','.pcm(voices)')
        base=base.replace(".gates({EXTRA_EN?extra_gate:3'd0,keys}),.velocity({{3{8'd128}},key_vel})",'.gates(keys),.velocity(key_vel)').replace('|div_overrun|extra_fault','|div_overrun')
        put('src/natural35/natural35_synth.v',base)
    pitches=[35,54,66] # B1, F#3, F#4
    refs=[3,0,7]
    fcw=[round(440*2**((m-69)/12)*2**32/(52500000/1024)) for m in pitches]
    put('rom/natural35_extra_fcw.hex',''.join(f'{x:08x}\n' for x in fcw))
    put('rom/natural35_extra_piano.hex',''.join(read(f'rom/piano_{r:02}.hex') for r in refs+[3]))
    records=[int(w,16) for w in read('rom/natural35_extra_piano.hex').split()]
    cols=[sum(((w>>b)&1)<<a for a,w in enumerate(records)) for b in range(208)]
    unique=sorted(set(cols)-{0,2**64-1})
    def dependencies(c):return sum(any(((c>>a)^(c>>(a^(1<<b))))&1 for a in range(64)) for b in range(6))
    stored=sorted(unique,key=lambda c:(-dependencies(c),c))[:64]
    other=[c for c in unique if c not in stored]
    code=['module natural35_extra_config_rom(input clk,rst,en,input[5:0]addr,output[207:0]q);',
          'reg[63:0]mem[0:63] /* synthesis syn_romstyle="block_rom" */; reg[63:0]ram_q;reg loaded;',
          f'reg[{len(other)-1}:0]held;wire[{len(other)-1}:0]logic_bits;','initial begin']
    for a in range(64):code.append(f"mem[{a}]=64'h{sum(((c>>a)&1)<<i for i,c in enumerate(stored)):016x};")
    code+=['end','always @(posedge clk)if(rst)begin ram_q<=0;held<=0;loaded<=0;end else if(en)begin ram_q<=mem[addr];held<=logic_bits;loaded<=1;end']
    for i,c in enumerate(other):
        deps=[b for b in range(6) if any(((c>>a)^(c>>(a^(1<<b))))&1 for a in range(64))]
        init=sum(((c>>sum(((j>>k)&1)<<b for k,b in enumerate(deps)))&1)<<j for j in range(1<<len(deps)))
        if len(deps)==1:
            code.append(f'assign logic_bits[{i}]='+('' if init==2 else '~')+f'addr[{deps[0]}];')
        else:
            pins=','.join(f'.I{k}(addr[{b}])' for k,b in enumerate(deps))
            code.append(f"LUT{len(deps)} #(.INIT({1<<len(deps)}'h{init:x})) c{i}(.F(logic_bits[{i}]),{pins});")
    for b,c in enumerate(cols):
        expr="1'b0" if c==0 else 'loaded' if c==2**64-1 else f'ram_q[{stored.index(c)}]' if c in stored else f'held[{other.index(c)}]'
        code.append(f'assign q[{b}]={expr};')
    code.append('endmodule');put('src/natural35/natural35_extra_config_rom.v','\n'.join(code)+'\n')
    assert all(sum(((cols[b]>>a)&1)<<b for b in range(208))==records[a] for a in range(64))
    bank=read('src/natural35/natural35_piano_bank.v').replace('module natural35_piano_bank','module natural35_extra_piano_bank').replace('NVOX = 36','NVOX = 4')
    bank=bank.replace('natural35_config_rom #(.ENGINE(e))','natural35_extra_config_rom')
    fn='function integer reference_index;input integer n;begin case(n)0:reference_index=3;1:reference_index=0;2:reference_index=7;default:reference_index=3;endcase end endfunction'
    bank=re.sub(r'function integer reference_index;.*?endfunction',fn,bank,flags=re.S)
    put('src/natural35/natural35_extra_piano_bank.v',bank)
    s=read('src/natural35/natural35_synth.v')
    s=s[:s.index('    natural35_activity u_activity')]+'''    assign samples=voices;assign sample_valid=vv[0];assign clip=div_overrun;
endmodule
'''
    s=s.replace('module natural35_synth','module natural35_extra_synth').replace('rom/natural35_fcw.hex','rom/natural35_extra_fcw.hex')
    s=s.replace('output signed [15:0] pcm, output valid, output clip,','output[47:0]samples,output sample_valid,output clip,')
    s=s.replace(',output[34:0]recent_activity','')
    for a,b in [('[34:0]','[2:0]'),('[0:34]','[0:2]'),('[559:0]','[47:0]'),('[279:0]','[23:0]'),('<35;','<3;'),('36*16','4*16'),('36*32','4*32'),('[35*32','[3*32'),('{35{','{3{')]:s=s.replace(a,b)
    s=s.replace('natural35_piano_bank u_piano_bank','natural35_extra_piano_bank u_piano_bank')
    s=re.sub(r'function integer legacy_index;.*?endfunction','function integer legacy_index;input integer n;begin case(n)0:legacy_index=3;1:legacy_index=0;default:legacy_index=7;endcase end endfunction',s,flags=re.S)
    delays=[];blends=[]
    for f in fcw:
        period=2**32/f;d=math.floor(period);omega=2*math.pi/period;phi=omega*(period-d)
        delays.append(d);blends.append(round(4096*math.sin(phi)/(math.sin(omega-phi)+math.sin(phi))))
    for name,values in [('ks_delay',delays),('ks_blend',blends)]:
        fn=f'function integer {name};input integer index;begin case(index)'+''.join(f'{i}:{name}={v};' for i,v in enumerate(values))+f'default:{name}=0;endcase end endfunction'
        s=re.sub(r'function (?:integer|\[12:0\])\s*'+name+r';.*?endfunction',fn,s,flags=re.S)
    s=s.replace('natural35_divbank divs(clk,rst,div_req,div_num,div_den,div_quo,div_rem,div_overrun,ce);', '''wire[559:0]all_quo,all_rem;
    assign div_quo=all_quo[47:0];assign div_rem=all_rem[47:0];
    natural35_divbank divs(clk,rst,{32'd0,div_req},{512'd0,div_num},{512'd0,div_den},all_quo,all_rem,div_overrun,ce);''')
    put('src/natural35/natural35_extra_synth.v',s)
    mix=read('src/natural35/natural35_mix.v').replace('module natural35_mix','module natural38_mix')
    # The three score-only voices have unity strike gain. Pre-sum them at the
    # existing valid edge: retain the exact original 35-slot mixer latency.
    mix=mix.replace('input[559:0]pcm','input[607:0]pcm').replace('input[34:0]gates','input[37:0]gates').replace('input[279:0]velocity','input[303:0]velocity')
    mix=mix.replace('wire signed[21:0]total=', '''wire signed[17:0]extra_sum=$signed({{2{pcm[575]}},pcm[575:560]})+
 $signed({{2{pcm[591]}},pcm[591:576]})+$signed({{2{pcm[607]}},pcm[607:592]});
wire signed[21:0]total=''')
    mix=mix.replace('0:if(valid)begin state<=1;idx<=0;sum<=0;', '0:if(valid)begin state<=1;idx<=0;sum<={{4{extra_sum[17]}},extra_sum};')
    put('src/natural35/natural38_mix.v',mix)
    s=read('src/natural35/natural35_synth.v')
    s=s.replace('parameter FCW_WRITABLE=21','parameter EXTRA_EN=0, parameter FCW_WRITABLE=21')
    s=s.replace('input [279:0] key_vel','input[2:0]extra_gate,input [279:0] key_vel')
    extra='''    wire[47:0]extra_samples;wire extra_fault;
    generate if(EXTRA_EN)begin: score_voices
      natural35_extra_synth #(.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.WAVE_COMPACT(WAVE_COMPACT)) extra(
       .clk(clk),.rst(rst),.ce(ce),.keys(extra_gate),.timbre(timbre),.volume(volume),.pitch_bend(pitch_bend),
       .cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),.a_n(a_n),.d_n(d_n),.s_lv(s_lv),.r_n(r_n),
       .samples(extra_samples),.sample_valid(),.clip(extra_fault),.key_vel({3{8'd128}}));
    end else begin assign extra_samples=0;assign extra_fault=0;end endgenerate
'''
    s=s.replace('    wire mix_clip;',extra+'    wire mix_clip;')
    s=s.replace('natural35_mix #(','natural38_mix #(').replace('.pcm(voices),.volume(volume)', '.pcm({extra_samples,voices}),.volume(volume)')
    s=s.replace('.gates(keys),.velocity(key_vel)', ".gates({EXTRA_EN?extra_gate:3'd0,keys}),.velocity({{3{8'd128}},key_vel})")
    s=s.replace('assign clip=mix_clip|div_overrun;', 'assign clip=mix_clip|div_overrun|extra_fault;')
    put('src/natural35/natural35_synth.v',s)
    s=read('src/natural35/natural35_audio_core.v').replace('input [34:0] ext_gate','input[2:0]extra_gate,input [34:0] ext_gate')
    s=s.replace('natural35_synth #(', 'natural35_synth #(.EXTRA_EN(1),').replace('.keys(gates),','.keys(gates),.extra_gate(extra_gate),')
    put('src/natural35/natural35_audio_core.v',s)

    path=root/'scores/normal_no_more_original.mid'
    division,tempos,notes=parse_midi(path)
    naturals=[36+12*(n//7)+[0,2,4,5,7,9,11][n%7] for n in range(35)]
    ids={m:i for i,m in enumerate(naturals+pitches)}
    events=[]
    for start,m,vel,end in notes:
        assert m in ids,f'Unsupported pitch {note_name(m)}'
        a=round(tick_to_ms(division,tempos,start));b=round(tick_to_ms(division,tempos,end))
        assert 0<=a<2**20 and 0<b-a<65536
        events.append(dict(start_ms=a,duration_ms=b-a,note=m,name=note_name(m),voice=ids[m],velocity=vel))
    events.sort(key=lambda e:e['start_ms'])
    # Offline gate-event compilation eliminates 38 parallel end-time comparators
    # and deadline registers. Original timing/pitch/duration stays in the JSON.
    # [63:44] absolute ms, [43:38] note-on ID (63 = off), [37:0] held mask.
    actions=sorted([(e['start_ms'],1,e['voice']) for e in events]+
                   [(e['start_ms']+e['duration_ms'],0,e['voice']) for e in events])
    active=Counter();mask=0;words=[];by_time=defaultdict(list)
    for at,on,n in actions:by_time[at].append((on,n))
    for at,changes in sorted(by_time.items()):
        for on,n in changes:
            active[n]+=1 if on else -1
            assert active[n]>=0
            if active[n]:mask|=1<<n
            else:mask&=~(1<<n)
        # Combine simultaneous releases, retaining every note-on/retrigger ID.
        triggers=[n for on,n in changes if on] or [63]
        words.extend((at<<44)|(n<<38)|mask for n in triggers)
    assert mask==0
    depth=1<<(len(words)-1).bit_length()
    put('rom/song_normal_full.hex',''.join(f'{w:016x}\n' for w in words+[0]*(depth-len(words))))
    result=dict(source_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),events=len(events),gate_events=len(words),depth=depth,dropped=0,folded=0,
                duration_ms=max(e['start_ms']+e['duration_ms'] for e in events),extra_pitches=[dict(midi=m,fcw=f,delay=d,blend=b) for m,f,d,b in zip(pitches,fcw,delays,blends)],notes=events)
    put('scores/normal_no_more_full.json',json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    s=read('src/natural35/top_natural35.v')
    marker='    wire [20:0] gate_s0,gate_s1;'
    lines='''    wire[37:0]full_song_raw;reg[37:0]full_song_gate=0;
    always @(posedge clk)full_song_gate<=(rst || paused || !auto_mode || !song_sel)?38'd0:full_song_raw;
'''
    s=s.replace(marker,lines+marker)
    a=s.index('    song_player #(.DEPTH(1024)');b=s.index('    assign song_gate_raw',a)
    projection=''.join(f'    assign gate_s1[{(i//7)*7+[4,5,6,0,1,2,3][i%7]}]=full_song_raw[{i+7}];\n' for i in range(21))
    s=s[:a]+f'''    natural35_score_player #(.EVENTS({len(words)}),.DEPTH({depth})) u_song1(
        .clk(clk),.rst(rst),.ce(song_ce),.run(auto_mode && song_sel),
        .gate(full_song_raw),.elapsed_ms(el_s1),.done(done_s1));
'''+projection+s[b:]
    s=s.replace('(|matrix_remote ? matrix_remote:(auto_mode || |remote_gate)?legacy_natural_keys:matrix_touch_keys)',
                '(|matrix_remote ? matrix_remote:(auto_mode && song_sel)?full_song_gate[34:0]:(auto_mode || |remote_gate)?legacy_natural_keys:matrix_touch_keys)')
    s=s.replace('.ext_gate(matrix_requests)', '.extra_gate(full_song_gate[37:35]),.ext_gate(matrix_requests)')
    s=s.replace("20'd204000",f"20'd{result['duration_ms']}")
    put('src/natural35/top_natural35.v',s)
    # New modules must be included in the generated Gowin project this run.
    s=read('build_natural35.tcl')
    for p in sorted((root/'src/natural35').glob('*.v')):
        line='add_file '+p.relative_to(root).as_posix()
        if line not in s:s=s.replace('add_file src/audio_core.v',line+'\nadd_file src/audio_core.v')
    put('build_natural35.tcl',s.replace('set_option -route_option 0','set_option -route_option 1'))
    html=read('web/natural35.html')
    card='<section class="card"><h2>完整曲谱试听</h2><div class="row"><button id="playFullScore" disabled>播放 Normal No More · 原调</button><button id="stopScore" disabled>停止曲谱</button></div><small>含 B1、F♯3、F♯4 专用声部；白键布局不变。手机只发送指令，全部声音由 FPGA 实时合成。</small></section>'
    if 'id="playFullScore"' not in html:html=html.replace('</main><script',card+'</main><script')
    put('web/natural35.html',html)
    js=read('web/natural35.js')
    if "$('playFullScore').onclick" not in js:
        js=js.replace("['layout','timbre','volume','expression','testC','release']", "['layout','timbre','volume','expression','testC','release','playFullScore','stopScore']")
        js=js.replace(' build(1);controls();', " $('playFullScore').onclick=()=>{release();send(6,[1]);send(3);log('请求播放完整原调曲谱（需配套 v23 位流）');};\n $('stopScore').onclick=()=>{release();send(5);};\n build(1);controls();")
    put('web/natural35.js',js)
    print(f'Full score: {len(events)} events, no dropped/folded pitches, {result["duration_ms"]} ms')
