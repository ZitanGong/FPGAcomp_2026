"""Reproducible v22 interaction/display changes, applied after v21 generation.

The filter is a bounded-error, shift-only adaptive smoother, NOT an exact
One Euro implementation. Slow movement is smoothed; larger gestures bypass
it. No waveform, envelope, gain or voice scheduling coefficients are changed.
"""
from pathlib import Path
import math

def replace(text, old, new):
    assert old in text, old
    return text.replace(old, new)

def apply(root):
    root=Path(root)
    def edit(name, fn):
        p=root/name
        p.write_text(fn(p.read_text(encoding='utf-8')),encoding='utf-8')
    # Row centres, not boundaries, define exact octave landing pitches.
    centres=[57,172,288,403,518]
    values=[]
    for y in range(1024):
        if y<=centres[0]: value=6144
        elif y>=centres[-1]: value=0
        else:
            r=next(r for r in range(4) if centres[r]<=y<centres[r+1])
            value=round((4-r)*1536-(y-centres[r])*1536/(centres[r+1]-centres[r]))
        values.append(f'{value:04x}\n')
    (root/'rom/natural35_y_pitch.hex').write_text(''.join(values))
    thresholds=[round(32768*10**((n-60)/20)) for n in range(61)]+[65535]*3
    thresholds[60]=32767
    (root/'rom/natural35_meter_threshold.hex').write_text(''.join(f'{n:04x}\n' for n in thresholds))
    def expression(s):
        s=replace(s,'output reg[34:0]display_keys','output reg[34:0]display_keys,output[23:0]voice_notes')
        s=replace(s,'reg[5:0]note_index[0:3];integer dk;', 'reg[5:0]note_index[0:3];integer dk;\n    assign voice_notes={note_index[3],note_index[2],note_index[1],note_index[0]};')
        s=replace(s,'    reg [3:0] state,scan;', '''    reg [3:0] state,scan;
    reg [12:0] y_rom[0:1023] /* synthesis syn_romstyle="block_rom" */;
    reg [12:0] y_q;
    reg signed [14:0] start_abs[0:3], start_bias[0:3], filtered[0:3];
    reg moved[0:3];
    reg [9:0] held_y[0:3];
    wire signed[10:0] y_change=$signed({1'b0,point_q[9:0]})-$signed({1'b0,held_y[slot]});
    wire[9:0] stable_y=(new_voice[slot] || y_change>1 || y_change< -1)?point_q[9:0]:held_y[slot];
    reg signed [14:0] absolute_q, desired_q;
    reg signed [23:0] bias_product;
    initial $readmemh("rom/natural35_y_pitch.hex",y_rom);
    always @(posedge clk) y_q<=y_rom[stable_y];
    wire signed [14:0] absolute_pitch=$signed({2'b0,y_q})+$signed({4'b0,position})-15'sd128;
    wire signed [14:0] travel=absolute_pitch-start_abs[slot];
    wire [14:0] distance=travel[14] ? -travel : travel;
    wire [7:0] bias_weight=(moved[slot] || distance>=128)?8'd0:8'd128-distance[7:0];
    wire signed [14:0] error_pitch=desired_q-filtered[slot];
    // <= 2.35 cents is held. Small motion gets half-error smoothing;
    // > 25 cents goes directly to the sample-rate interpolator.
    wire signed [14:0] filtered_next=(error_pitch>32 || error_pitch< -32)?desired_q:
        (error_pitch>3 || error_pitch< -3)?filtered[slot]+(error_pitch>>>1):filtered[slot];''')
        s=replace(s,'for(i=0;i<4;i=i+1)begin track[i]<=0;', 'absolute_q<=0;desired_q<=0;bias_product<=0;\n            for(i=0;i<4;i=i+1)begin held_y[i]<=0;start_abs[i]<=0;start_bias[i]<=0;filtered[i]<=0;moved[i]<=0;track[i]<=0;')
        s=replace(s,'PITCH:begin\n                    if(live[slot])begin','PITCH:begin\n                    held_y[slot]<=stable_y;\n                    if(live[slot])begin')
        s=replace(s,'pitch_q<={onset_note,7\'d0};', '''pitch_q<={onset_note,7'd0};
                            start_abs[slot]<=absolute_pitch;
                            start_bias[slot]<=$signed({2'b0,onset_note,7'd0})-absolute_pitch;
                            filtered[slot]<=$signed({2'b0,onset_note,7'd0});moved[slot]<=0;''')
        s=replace(s,'anchor_delta<=$signed({2\'b00,anchor_pitch[slot]})', '''absolute_q<=absolute_pitch;
                            bias_product<=start_bias[slot]*$signed({1'b0,bias_weight});
                            if(distance>=128)moved[slot]<=1;
                            anchor_delta<=$signed({2'b00,anchor_pitch[slot]})''')
        s=replace(s,'SUM_PITCH:begin moving_q<=anchor_delta+row_delta+$signed({4\'b0000,pos_delta});state<=CLAMP_PITCH;end', '''SUM_PITCH:begin desired_q<=absolute_q+(bias_product>>>7);state<=12;end
                12:begin moving_q<=filtered_next;filtered[slot]<=filtered_next;state<=CLAMP_PITCH;end''')
        # Bound a confirmed invalid track's grace to 128 audio samples (2.50ms).
        # New IDs may inherit a nearby missing voice; held voices are never stolen.
        s=replace(s,'    reg [3:0] track[0:3];', '''    reg[3:0]missing;
    reg[7:0]gap_age[0:3];reg[20:0]last_point[0:3];
    reg[1:0]match_slot;reg[2:0]best_slot;reg[10:0]best_distance;
    wire[9:0]mx=last_point[match_slot][19:10],my=last_point[match_slot][9:0];
    wire[9:0]sx=point[scan][19:10],sy=point[scan][9:0];
    wire[10:0]dx=mx>sx?{1'b0,mx}-{1'b0,sx}:{1'b0,sx}-{1'b0,mx};
    wire[10:0]dy=my>sy?{1'b0,my}-{1'b0,sy}:{1'b0,sy}-{1'b0,my};
    wire[10:0]match_distance=dx+dy;
    reg [3:0] track[0:3];''')
        s=replace(s,'live<=0;new_voice<=0;', 'missing<=0;match_slot<=0;best_slot<=4;best_distance<=65;live<=0;new_voice<=0;')
        s=replace(s,'begin held_y[i]<=0;', 'begin gap_age[i]<=0;last_point[i]<=0;held_y[i]<=0;')
        s=replace(s,'            case(state)', '''            if(ce)for(i=0;i<4;i=i+1)if(missing[i])begin
                if(gap_age[i]==127)begin live[i]<=0;gate[i]<=0;missing[i]<=0;end
                else gap_age[i]<=gap_age[i]+1'b1;
            end
            case(state)''')
        s=replace(s,'if(live[slot] && point[track[slot]][20])used[track[slot]]<=1;\n                    else live[slot]<=0;', '''if(live[slot] && point[track[slot]][20])begin
                        live[slot]<=1;used[track[slot]]<=1;missing[slot]<=0;gap_age[slot]<=0;
                        last_point[slot]<=point[track[slot]];
                    end else if(live[slot] && !missing[slot])begin missing[slot]<=1;gap_age[slot]<=0;end''')
        a=s.index('                ALLOC:begin');b=s.index('                READ_POINT:begin',a)
        s=s[:a]+'''                ALLOC:begin
                    match_slot<=0;best_slot<=4;best_distance<=65;state<=13;
                end
                13:begin
                    if(point[scan][20] && !used[scan] && live[match_slot] && missing[match_slot] && match_distance<best_distance)begin
                        best_slot<={1'b0,match_slot};best_distance<=match_distance;
                    end
                    if(match_slot==3)state<=14;else match_slot<=match_slot+1'b1;
                end
                14:begin
                    if(point[scan][20] && !used[scan])begin
                        if(best_slot<4 && live[best_slot] && missing[best_slot])begin
                            track[best_slot]<=scan;missing[best_slot]<=0;gap_age[best_slot]<=0;
                            last_point[best_slot]<=point[scan];used[scan]<=1;
                        end else if(free_slot<4)begin
                            track[free_slot]<=scan;live[free_slot]<=1;missing[free_slot]<=0;gap_age[free_slot]<=0;
                            last_point[free_slot]<=point[scan];new_voice[free_slot]<=1;used[scan]<=1;
                        end
                    end
                    if(scan==9)begin slot<=0;state<=READ_POINT;end else begin scan<=scan+1'b1;state<=ALLOC;end
                end
'''+s[b:]
        s=replace(s,'point_q<=point[track[slot]];', 'point_q<=missing[slot]?last_point[slot]:point[track[slot]];')
        s=replace(s,'PUBLISH:begin gate<=live;', "PUBLISH:begin gate<=live & ~(ce?{(missing[3] && gap_age[3]==127),(missing[2] && gap_age[2]==127),(missing[1] && gap_age[1]==127),(missing[0] && gap_age[0]==127)}:4'd0);")
        from natural35_monotone_glide import refine
        return refine(s)
    edit('src/natural35/natural35_expression.v',expression)
    def synth(s):
        if 'u_activity' in s:return s
        s=replace(s,'input [279:0] key_vel','input [279:0] key_vel,output[34:0]recent_activity')
        return replace(s,'    wire mix_clip;', '''    natural35_activity u_activity(.clk(clk),.rst(rst),.valid(vv[0]),.samples(voices),.volume(volume),.active(recent_activity));
    wire mix_clip;''')
    edit('src/natural35/natural35_synth.v',synth)
    def core(s):
        s=replace(s,'input tx_valid','input tx_valid,output[34:0]recent_activity')
        return replace(s,'.key_vel(key_vel));','.key_vel(key_vel),.recent_activity(recent_activity));')
    edit('src/natural35/natural35_audio_core.v',core)
    def top(s):
        s=replace(s,'wire[34:0]legacy_natural_keys;', '''wire[34:0]legacy_natural_keys;
    wire[34:0]recent_activity;wire[23:0]expression_note_ids;reg[34:0]expression_activity;integer ai;
    always @*begin
        expression_activity=0;
        for(ai=0;ai<4;ai=ai+1)if(matrix_audible[ai] && expression_note_ids[ai*6+:6]<35)
            expression_activity[expression_note_ids[ai*6+:6]]=1;
    end''')
        s=replace(s,'.display_keys(matrix_expr_keys));','.display_keys(matrix_expr_keys),.voice_notes(expression_note_ids));')
        s=replace(s,'assign matrix_expr_keys=0;', 'assign matrix_expr_keys=0;assign expression_note_ids=0;')
        s=replace(s,'.tx_valid(valid));','.tx_valid(valid),.recent_activity(recent_activity));')
        s=replace(s,'.matrix_keys(matrix_display)', '.matrix_keys(matrix_display),.sounding_keys(matrix_expression_active?expression_activity:recent_activity)')
        s=replace(s,'    // 16-bit sample magnitude', '''    wire [5:0] output_db;
    natural35_peak_meter u_output_meter(.clk(clk),.rst(rst),.valid(valid),.pcm(pcm),.level(output_db));
    // 16-bit sample magnitude''')
        return replace(s,'.amp(scope_amp),','.amp(scope_amp),.output_db(output_db),')
    edit('src/natural35/top_natural35.v',top)
    def scope(s):
        s=replace(s,'input [7:0] amp,','input [7:0] amp,input [5:0] output_db,input[34:0]sounding_keys,')
        s=s.replace('TOUCH_BASE+37','TOUCH_BASE+78')
        s=replace(s,'.src_data({MATRIX_EN?', '.src_data({sounding_keys,output_db,MATRIX_EN?')
        s=replace(s,'    wire [23:0] pixel_color =', '''    wire [23:0] meter_color;wire meter_region;
    natural35_meter_hdmi meter(.clk(pixel_clk),.rst(hdmi_rst),.x(pixel_x),.y(pixel_y),
        .level(touch_front[TOUCH_BASE+37+:6]),.keys(touch_front[TOUCH_BASE+:35]),
        .active(touch_front[TOUCH_BASE+43+:35]),.color(meter_color),.region(meter_region));
    wire [23:0] pixel_color =''')
        return replace(s,': xy_region ? xy_color : bar_delay[8];', ': xy_region ? xy_color : meter_region ? meter_color : 24\'h080C12;')
    edit('src/natural35/natural35_scope_hdmi.v',scope)
    # Old visible bar_top registers disappear when the old drawing is removed.
    # Remove only that nonexistent endpoint; no new timing exception is added.
    original=(root/'constraints/hdmi_capture.sdc').read_text(encoding='utf-8')
    (root/'constraints/natural35_hdmi_capture.sdc').write_text(
        original.replace(' u_top/u_scope/bar_top_r*',''),encoding='utf-8')
    edit('build_natural35.tcl',lambda s:s.replace('synth_natural35_v21','synth_natural35_v22').replace('constraints/hdmi_capture.sdc','constraints/natural35_hdmi_capture.sdc'))

if __name__=='__main__':apply(Path(__file__).resolve().parents[1])
