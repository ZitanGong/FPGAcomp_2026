"""Layout/orientation adapter and restored note columns. No audio-model edits.

Protocol 3: layout 1=5x7 C2..B6, 2=4x7 C3..B6, 3=3x7 C3..B5.
Sensor y=0 is the near edge per the user's board orientation. Canonical
engine coordinates remain screen-oriented; the v22 glide engine is unchanged.
"""
from pathlib import Path
import math


def apply(root):
    root = Path(root)
    def edit(path, fn):
        p = root/path
        p.write_text(fn(p.read_text(encoding='utf-8')), encoding='utf-8')
    # Each physical row maps onto one unchanged canonical five-row band.
    # Piecewise integer coordinates hit exactly the v22 row centres.
    edges = [0, 116, 231, 346, 461, 576]
    centres = [57, 172, 288, 403, 518]
    values = []
    for layout in range(4):
        rows = {1:5, 2:4, 3:3}.get(layout, 5)
        top = 1 if layout == 3 else 0
        for raw in range(1024):
            y = 575-min(raw, 575)
            row = min(rows-1, y*rows//576)
            lo = (row*576+rows-1)//rows
            hi = ((row+1)*576+rows-1)//rows
            mid = (lo+hi-1)//2
            dst = row+top
            if y <= mid:
                v = edges[dst]+round((y-lo)*(centres[dst]-edges[dst])/max(1,mid-lo))
            else:
                v = centres[dst]+round((y-mid)*(edges[dst+1]-1-centres[dst])/max(1,hi-1-mid))
            if layout==1:
                v=y  # Exactly preserve the v22 five-row glide coordinates.
            values.append(f'{v:03x}\n')
    (root/'rom/natural35_layout_y.hex').write_text(''.join(values))

    def top(s):
        s=s.replace('MATRIX32 && matrix_layout==1','MATRIX32 && matrix_layout!=0')
        marker='    generate if(TOUCH_AUDIO && TOUCH_PATCH)begin: continuous_touch'
        adapter='''    wire[209:0] layout_points,screen_points;
    wire[79:0] layout_velocity;
    wire layout_done;
    wire layout_changed=matrix_layout!=matrix_previous_layout;
    natural35_layout_adapter u_layout(.clk(clk),.rst(rst),.layout(matrix_layout),
        .update(patch_done),.points(display_points),.velocity(patch_track_velocity),
        .mapped(layout_points),.screen(screen_points),.gains(layout_velocity),.done(layout_done));
'''
        assert marker in s
        s=s.replace('natural35_expression mapper(.clk(clk),.rst(rst),.enable(expression_mode),.ce(ce),.update(patch_done)',
                    'natural35_expression mapper(.clk(clk),.rst(rst || layout_changed),.enable(expression_mode),.ce(ce),.update(layout_done)')
        s=s.replace('.points(display_points),.track_velocity(patch_track_velocity),.gate(expression_gate)',
                    '.points(layout_points),.track_velocity(layout_velocity),.gate(expression_gate)',1)
        s=s.replace('.layout(matrix_active?matrix_layout:2\'d0),.display_keys', '.layout(matrix_active?2\'d1:2\'d0),.display_keys')
        s=s.replace('natural35_keymap keymap(.clk(clk),.rst(rst),.layout(matrix_layout),.update(patch_done)',
                    'natural35_keymap keymap(.clk(clk),.rst(rst || layout_changed),.layout(matrix_active?2\'d1:2\'d0),.update(layout_done)')
        s=s.replace('.points(display_points),.velocity(patch_track_velocity)', '.points(layout_points),.velocity(layout_velocity)')
        s=s.replace('.touch_points(display_points)', '.touch_points(screen_points)')
        # Insert after consumer replacements: never rewrite the adapter input
        # into its own output (whole-top regression catches that wiring error).
        s=s.replace(marker,adapter+marker)
        return s
    edit('src/natural35/top_natural35.v',top)
    edit('src/natural35/natural35_ble_link.v',lambda s:s.replace('d0==1','(d0>=1 && d0<=3)').replace("stat_matrix_layout,8'd2", "stat_matrix_layout,8'd3").replace('(matrix_layout==1 || (matrix_layout==2 && rx_fifth==0))', '(matrix_layout>=1 && matrix_layout<=3)'))

    def grid(s):
        a=s.index(' wire[5:0]n=');b=s.index(' wire[3:0]pc=',a)
        s=s[:a]+''' // IDs are absolute natural-note indices, independent of viewport size.
 wire[5:0]n=(layout==3?6'd21:6'd28)-({row,3'd0}-row)+col;
 wire[3:0]cn=rx<80?0:rx<160?1:rx<240?2:rx<320?3:rx<400?4:rx<480?5:6;
 wire[3:0]rn=layout==3?(ry<94?0:ry<187?1:2):
     layout==2?(ry<70?0:ry<140?1:ry<210?2:3):
     (ry<56?0:ry<112?1:ry<168?2:ry<224?3:4);
 wire[9:0]cx={6'd0,cn},cy={6'd0,rn};
 wire[9:0]xb=(cx<<6)+(cx<<4);
 wire[9:0]yb=layout==3?(rn==0?0:rn==1?94:187):
     layout==2?((cy<<6)+(cy<<2)+(cy<<1)):((cy<<5)+(cy<<4)+(cy<<3));
'''+s[b:]
        return s.replace('// Numbers 01..35 are chromatic C3..A#5 (01..32 in the 4x8 layout).','// Numbers 01..35 are natural notes C2..B6. Lowest is bottom left.')
    edit('src/natural35/natural35_grid_hdmi.v',grid)

    def scope(s):
        s=s.replace(": xy_region ? xy_color : meter_region ? meter_color : 24'h080C12;", ': xy_region ? xy_color : bar_delay[8];')
        a=s.index('    wire [23:0] meter_color;');b=s.index('    wire [23:0] pixel_color =',a)
        s=s[:a]+s[b:]
        s=s.replace("BAR_PITCH= 14'd58", "BAR_PITCH= 14'd34").replace("BAR_W    = 14'd42", "BAR_W    = 14'd26")
        s=s.replace('bar_level [0:20]', 'bar_level [0:34]').replace('bar_top_r [0:20]', 'bar_top_r [0:34]')
        for var in ['level_i','draw_i','label_i']:
            s=s.replace(f'{var}<21',f'{var}<35')
        a=s.index('    wire [167:0] bar_levels = {');b=s.index('    wire [7:0] spec_data_pix;',a)
        s=s[:a]+'    // Legacy telemetry still reports the middle C3..B5 columns.\n    wire[167:0]bar_levels={'+','.join(f'bar_level[{i}]' for i in range(27,6,-1))+'};\n\n'+s[b:]
        s=s.replace("level_target = keys[level_src] ? boost_level(amp, level_src) : 8'd0;", "level_target = touch_front[TOUCH_BASE+level_i] ? amp : 8'd0;")
        a=s.index('    function [3:0] freq_digit;');b=s.index('    function [4:0] digit_row;',a)
        fn='    function [3:0] freq_digit;input[5:0]idx;input[1:0]sel;begin case(idx)\n'
        for n in range(35):
            f=round(440*2**((36+12*(n//7)+[0,2,4,5,7,9,11][n%7]-69)/12))
            fn+=f"      6'd{n}:case(sel)"+''.join(f"2'd{k}:freq_digit=4'd{d};" for k,d in enumerate(f'{f:04d}'))+'endcase\n'
        fn+='      default:freq_digit=0;endcase end endfunction\n\n'
        s=s[:a]+fn+s[b:]
        s=s.replace("bx + 14'd10", "bx + 14'd5").replace("by + 14'd14", "by + 14'd7").replace('(py - by) >> 1', '(py - by)').replace('((px - bx) >> 1)', '(px - bx)')
        s=s.replace("label_x + 14'd12", "label_x + 14'd6").replace("label_x + 14'd24", "label_x + 14'd12")
        s=s.replace("label_x + 14'd12, LABEL_Y))", "label_x + 14'd12, LABEL_Y) ||\n               digit_pixel(freq_digit(label_i, 2'd3), draw_x, draw_y, label_x + 14'd18, LABEL_Y))")
        return s
    edit('src/natural35/natural35_scope_hdmi.v',scope)
    # Restored bar registers are again endpoints of the existing bundled-data constraint.
    # Column gates now use the existing bundled touch snapshot, not scope_keys.
    # Remove that optimized-away source only; no new false paths are added.
    (root/'constraints/natural35_hdmi_capture.sdc').write_text((root/'constraints/hdmi_capture.sdc').read_text().replace(' u_top/scope_keys*',''))
    edit('build_natural35.tcl',lambda s:s.replace('synth_natural35_v22','synth_natural35_v23'))

    def web(s):
        s=s.replace('d[0]!==2 || d[1]!==1','d[0]!==3 || d[1]<1 || d[1]>3').replace('d[0]===2 && d[1]===1','d[0]===3 && d[1]>=1 && d[1]<=3')
        s=s.replace('received(134,[2,','received(134,[3,')
        s=s.replace("$('layout').disabled=true;", "$('layout').disabled=!linked || !matrixCapable;")
        s=s.replace('for(let row=4;row>=0;row--)', 'const lo=layout===1?0:1,hi=layout===3?3:4;\n  for(let row=hi;row>=lo;row--)')
        s=s.replace("$('range').textContent='上 C6–B6 / C5–B5 / C4–B4 / C3–B3 / 下 C2–B2';", "$('range').textContent=`左下 ${name(lo*7)} → 右上 ${name(hi*7+6)} · ${(hi-lo+1)}×7`;")
        s=s.replace("$('voiceLabel').textContent='当前按键 / 35'", "$('voiceLabel').textContent='当前按键 / 35声部'")
        s=s.replace('BigInt(actualLayout===2?32:35)', '35n')
        s=s.replace("if(actualLayout!==0){$('timbre').value='1';$('expression').checked=false;}", "$('expression').checked=false;")
        s=s.replace('v21 五八度固件','v23 多布局固件')
        s=s.replace('五八度白键：四种音色；高音在上，低音在下。','自然音白键：四种音色；实体板及屏幕左下角最低音。')
        return s
    edit('web/natural35.js',web)
    edit('web/natural35.html',lambda s:s.replace('<option value="1">5 × 7 / 35键</option>', '<option value="1">5 × 7 · C2–B6</option><option value="2">4 × 7 · C3–B6</option><option value="3">3 × 7 · C3–B5</option>').replace('v21 五八度','v23 多布局').replace('五个八度 · 35 个自然音键 · 高音在上、低音在下','3 / 4 / 5 排可切换 · 左下最低音 · 35声部引擎'))
    edit('android/build-natural35.ps1',lambda s:s.replace('natural35-v21-debug.apk','natural35-v23-debug.apk').replace("'build-natural35'", "'build-natural35-v23'"))


if __name__=='__main__':
    apply(Path(__file__).resolve().parents[1])
