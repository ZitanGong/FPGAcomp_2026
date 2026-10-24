"""Generate the separate v21 candidate; never overwrite v20 source or flow."""
from pathlib import Path
import re
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'src/natural35'
def read(p):return (ROOT/p).read_text(encoding='utf-8')
def write(p,s): (ROOT/p).write_text(s,encoding='utf-8')
def main():
    keymap=read('src/matrix32/matrix_keymap.v').replace('module matrix_keymap','module natural35_keymap')
    keymap=keymap.replace('({r_q,3\'d0}-{3\'d0,r_q})+c_q', "6'd28-({r_q,3'd0}-{3'd0,r_q})+c_q")
    write('src/natural35/natural35_keymap.v',keymap)
    grid=read('src/matrix32/matrix_grid_hdmi.v').replace('module matrix_grid_hdmi','module natural35_grid_hdmi')
    grid=grid.replace('({row,3\'d0}-row)+col', "6'd28-({row,3'd0}-row)+col")
    grid=grid.replace('black3<=pc==1 || pc==3 || pc==6 || pc==8 || pc==10;', 'black3<=0;')
    write('src/natural35/natural35_grid_hdmi.v',grid)
    scope=read('src/hdmi/spectrum_scope_hdmi.v').replace('module spectrum_scope_hdmi','module natural35_scope_hdmi').replace('matrix_grid_hdmi ', 'natural35_grid_hdmi ')
    write('src/natural35/natural35_scope_hdmi.v',scope)
    expr=read('src/matrix32/matrix_expression.v').replace('module matrix_expression','module natural35_expression')
    expr=expr.replace('reg [1:0] octave_shift;', 'reg [2:0] octave_shift;')
    expr=expr.replace("layout==1?({raw_row,3'd0}-{3'd0,raw_row})", "layout==1?(6'd48-({raw_row,3'd0}+{raw_row,2'd0}))")
    expr=expr.replace("layout==1?{1'b0,x7[12:10]}", "layout==1?semitone(x7[12:10])")
    expr=expr.replace("layout==1 ? {1'b0,gx[12:3]}+11'd128 : position_q", 'layout==1 ? position_q : position_q')
    expr=expr.replace('layout==1?((row_ext<<<10)-(row_ext<<<7))', 'layout==1?-((row_ext<<<10)+(row_ext<<<9))')
    expr=expr.replace('layout==1?4352', 'layout==1?7552')
    expr=expr.replace('if(pitch_q>=3072)begin', 'if(pitch_q>=6144)begin octave_address<=pitch_q-6144;octave_shift<=4;end\n                    else if(pitch_q>=4608)begin octave_address<=pitch_q-4608;octave_shift<=3;end\n                    else if(pitch_q>=3072)begin')
    expr=expr.replace('target[slot*32 +: 32]<=octave_q<<octave_shift;', 'target[slot*32 +: 32]<=layout==1 ? ((octave_q>>1)<<octave_shift) : octave_q<<octave_shift;')
    expr=expr.replace('note_index[slot]<=(pitch_q+13\'d64)>>7;', "note_index[slot]<=layout==1?white_index((pitch_q+13'd64)>>7):(pitch_q+13'd64)>>7;")
    fn='function[5:0]white_index;input[5:0]semi;begin case(semi)\n'
    for s in range(60):
        n=min(range(35),key=lambda n:abs(12*(n//7)+[0,2,4,5,7,9,11][n%7]-s))
        fn+=f'{s}:white_index={n};\n'
    fn+='default:white_index=34;endcase end endfunction\n'
    expr=expr.replace('    integer i;',fn+'    integer i;')
    write('src/natural35/natural35_expression.v',expr)
    ble=read('src/uart/ble_link.v').replace('module ble_link','module natural35_ble_link')
    ble=ble.replace('matrix_layout<=0;', 'matrix_layout<=1;')
    ble=ble.replace('d0<3', 'd0==1').replace("stat_matrix_layout,8'd1", "stat_matrix_layout,8'd2")
    write('src/natural35/natural35_ble_link.v',ble)
    core=read('src/audio_core.v').replace('module audio_core','module natural35_audio_core')
    core=core.replace('input [20:0] ext_gate','input [34:0] ext_gate').replace('input [167:0] key_vel','input [279:0] key_vel')
    core=core.replace('wire [20:0] gates = (test_en ? 21\'h022110 : keys) | ext_gate;', 'wire [34:0] gates = ext_gate;')
    core=core.replace('synth21 #(', 'natural35_synth #(')
    write('src/natural35/natural35_audio_core.v',core)
    top=read('src/top.v').replace('module top #(', 'module top_natural35 #(')
    top=top.replace('wire clk,ce,valid,fault;', 'wire clk,ce,valid,fault,rst;').replace('wire rst=|por;', 'assign rst=|por;')
    top=top.replace('MATRIX32 && matrix_layout!=0 && !timbre[1] && !auto_mode && !(|remote_gate)', 'MATRIX32 && matrix_layout==1')
    top=top.replace('matrix_active && expression_enabled && !(|matrix_remote)', 'matrix_active && expression_mode && !(|matrix_remote)')
    top=top.replace('( |matrix_remote', '(|matrix_remote')
    top=top.replace('(|matrix_remote ? matrix_remote:matrix_touch_keys)', '(|matrix_remote ? matrix_remote:(auto_mode || |remote_gate)?legacy_natural_keys:matrix_touch_keys)')
    extra='wire[34:0]legacy_natural_keys;\n'
    for n in range(35):
        if 7<=n<28:
            p=(n//7-1)*7+[4,5,6,0,1,2,3][n%7]
            extra+=f'assign legacy_natural_keys[{n}]=play_gate[{p}];\n'
        else:extra+=f"assign legacy_natural_keys[{n}]=1'b0;\n"
    top=top.replace('    wire[5:0]matrix_waiting;', extra+'    wire[5:0]matrix_waiting;')
    top=top.replace('wire[5:0]matrix_voices=pop32(matrix_audible);', 'reg[5:0]matrix_voices;integer mv;always @*begin matrix_voices=0;for(mv=0;mv<35;mv=mv+1)matrix_voices=matrix_voices+matrix_display[mv];end')
    top=top.replace('.select_matrix(matrix_active)', '.select_matrix(matrix_expression_active)')
    top=top.replace('matrix_expression mapper', 'natural35_expression mapper').replace('matrix_keymap keymap', 'natural35_keymap keymap')
    start=top.index('        matrix_allocator alloc(')
    end=top.index('        assign matrix_gate=',start)
    top=top[:start]+'''        assign matrix_alloc_gate=0;assign matrix_alloc_fcw=0;assign matrix_alloc_gain=0;
        assign matrix_note_ids=0;assign matrix_waiting=0;assign matrix_playing_keys=matrix_requests;
'''+top[end:]
    top=top.replace('timbre<=1;auto_mode<=0;paused<=0;expression_enabled<=0;', 'auto_mode<=0;paused<=0;expression_enabled<=0;')
    top=top.replace("MATRIX32 && matrix_layout!=0?{1'b0,~timbre[0]}:timbre+1'b1", "timbre+1'b1")
    top=top.replace('audio_core #(', 'natural35_audio_core #(').replace('.NOTES("rom/notes.hex")', '.NOTES("rom/natural35_fcw.hex")')
    top=top.replace('.FCW_WRITABLE(TOUCH_AUDIO ? 4 : 21)', '.FCW_WRITABLE(0)')
    top=top.replace('.ext_gate(play_gate),.key_vel(key_vel)', '.ext_gate(matrix_requests),.key_vel((|matrix_remote || auto_mode || |remote_gate)?{35{8\'d128}}:matrix_touch_gain)')
    top=top.replace('spectrum_scope_hdmi #(', 'natural35_scope_hdmi #(').replace('ble_link #(', 'natural35_ble_link #(')
    write('src/natural35/top_natural35.v',top)
    wrapper=read('src/top_touch_performance.v').replace('top_touch_performance(', 'top_natural35_board(').replace('    top #(', '    top_natural35 #(')
    write('src/natural35/top_natural35_board.v',wrapper)
    build=read('build.tcl')
    build='set touch_patch_build 1\nset touch_performance_build 1\n'+build
    build=build.replace('set_option -top_module top_touch_performance', 'set_option -top_module top_natural35_board')
    build=build.replace('synth21_touch_performance_v17','synth_natural35_v21')
    build=build.replace('set_option -gen_text_timing_rpt 1', 'set_option -gen_text_timing_rpt 1\nset_option -place_option 3\nset_option -route_option 0\nset_option -route_maxfan 50\nset_option -replicate_resources 1')
    lines='\n'.join('add_file '+p.relative_to(ROOT).as_posix() for p in sorted(OUT.glob('*.v')))
    build=build.replace('add_file src/audio_core.v', lines+'\nadd_file src/audio_core.v')
    write('build_natural35.tcl',build)
    web=read('web/matrix32.js')
    web=web.replace("function name(n){return ['C','C♯','D','D♯','E','F','F♯','G','G♯','A','A♯','B'][n%12]+(3+Math.floor(n/12));}", "function name(n){return ['C','D','E','F','G','A','B'][n%7]+(2+Math.floor(n/7));}")
    a=web.index(' function build(layout)');b=web.index(' function controls()',a)
    web=web[:a]+''' function build(layout){$('keyboard').style.gridTemplateColumns='repeat(7,minmax(0,1fr))';$('keyboard').replaceChildren();
  for(let row=4;row>=0;row--)for(let col=0;col<7;col++){
   const n=row*7+col,b=document.createElement('button');b.type='button';b.dataset.note=n;
   const label=document.createElement('span');label.textContent=name(n);const number=document.createElement('small');number.textContent=['do','re','mi','fa','sol','la','si'][col];b.append(label,number);
   b.onpointerdown=e=>{if(!linked||!capable)return;e.preventDefault();b.setPointerCapture(e.pointerId);pointers.set(e.pointerId,n);updatePointers();};
   const up=e=>{pointers.delete(e.pointerId);updatePointers();};b.onpointerup=up;b.onpointercancel=up;b.onlostpointercapture=up;$('keyboard').append(b);
  }
  $('range').textContent='上 C6–B6 / C5–B5 / C4–B4 / C3–B3 / 下 C2–B2';$('voiceLabel').textContent='当前按键 / 35';paint();
 }
'''+web[b:]
    web=web.replace('d[0]!==1 || d[1]>2', 'd[0]!==2 || d[1]!==1').replace('d[0]===1 && d[1]<=2', 'd[0]===2 && d[1]===1')
    web=web.replace("received(134,[1,", "received(134,[2,")
    web=web.replace("if(!matrixReplySeen && legacyStatus && (legacyStatus[5]&16))", 'if(false)')
    web=web.replace("$('layout').disabled=!linked || !matrixCapable;", "$('layout').disabled=true;")
    web=web.replace("if(t>=2 && actualLayout!==0){release();send(CMD.LAYOUT,[0]);}", 'release();')
    web=web.replace('actualLayout===0?7:12', '14')
    web=web.replace('count<32','count<35')
    web=web.replace('半音键盘：32个声部，亮键按板卡实际分配显示。', '五八度白键：四种音色；高音在上，低音在下。')
    web=web.replace('连续模式：轻摆颤音，跨排变音；高亮为当前目标音高最近的半音，输出作短时平滑。', '连续模式：横向滑音，上移升八度；高亮为目标音高最近的白键。')
    web=web.replace('矩阵未生效：选择正弦/风琴或回原21键。','等待五八度引擎。')
    web=web.replace('未确认v19/v20固件能力。检查固件与UUID；不会假装支持32声部。', '需要配套 v21 五八度固件；旧版半音协议不兼容，演奏已禁用。')
    write('web/natural35.js',web)
    html=read('web/matrix32.html').replace('matrix32.js','natural35.js')
    html=html.replace('矩阵 · 32声部演奏台','五八度 · 35声部演奏台').replace('实际活跃 / 32','当前按键 / 35').replace('板卡回报的实际分配','板卡回报的按键状态')
    html=html.replace('两种布局，一个 32 声部共享实时引擎','五个八度 · 35 个自然音键 · 高音在上、低音在下')
    html=html.replace('<option value="2">4 × 8 / 32键</option><option value="0">原21键引擎</option>','')
    html=html.replace(' / 矩阵32·原21','').replace(' / 原21键','')
    html=html.replace('钢琴、拨弦自动回原21键；','四种音色使用同一五八度键盘；').replace('。不将简化模型冒充钢琴。','。')
    html=html.replace('关闭连续模式后，跨格依半音换音。','关闭连续模式后，跨格按白键音阶换音。')
    html=html.replace('旧v19固件仅开放原21键；新布局/32音需要配套v20位流。','仅配套 v21 五八度固件；旧版 v19/v20 协议会被拒绝。')
    html=html.replace('等待 v20 固件能力回报；旧固件不会显示为32声部。','等待 v21 五八度固件能力回报。')
    html=html.replace('C3 → A♯5 · 从左到右、从上到下','C2 → B6 · 高音在上、低音在下')
    write('web/natural35.html',html)
    apk=read('android/build.ps1')
    apk=apk.replace("Join-Path $appRoot 'build'", "Join-Path $appRoot 'build-natural35'")
    apk=apk.replace('matrix32-v20-debug.apk','natural35-v21-debug.apk').replace("'build-manifest.json'", "'natural35-build-manifest.json'")
    stage='''$assetRoot=Join-Path $buildRoot 'assets'
New-Item -ItemType Directory -Path $assetRoot -Force | Out-Null
Copy-Item -Path (Join-Path $projectRoot 'web/*') -Destination $assetRoot -Recurse -Force
Copy-Item -LiteralPath (Join-Path $projectRoot 'web/natural35.html') -Destination (Join-Path $assetRoot 'matrix32.html') -Force
'''
    apk=apk.replace("$unsigned=Join-Path $buildRoot 'unsigned.apk'", stage+"$unsigned=Join-Path $buildRoot 'unsigned.apk'")
    apk=apk.replace("-A (Join-Path $projectRoot 'web')", '-A $assetRoot')
    write('android/build-natural35.ps1',apk)
    from natural35_interaction_v22 import apply
    apply(ROOT)
    from natural35_layout_v23 import apply as apply_layout
    apply_layout(ROOT)
    from natural35_score_v23 import apply as apply_score
    apply_score(ROOT)
    print('Generated v23 layouts candidate; requires simulation and a fresh physical build.')
if __name__=='__main__':main()
