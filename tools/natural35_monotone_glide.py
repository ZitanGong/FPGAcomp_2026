"""Monotone, centre-exact onset warp for each touch axis.

For onset coordinate a0 with snapped pitch c, linearly interpolate from
(a0,c) to the adjacent white-note centres. Once either adjacent centre is
reached, that axis uses absolute pitch. X and Y are independent. A shared
24-cycle restoring divider avoids combinational division or reciprocal ROMs.
"""
def refine(s):
    s=s.replace('reg [3:0] state,scan;', 'reg [4:0] state;reg[3:0]scan;')
    s=s.replace('new_voice[slot] || y_change>1', 'new_voice[slot] || point_q[9:0]==57 || point_q[9:0]==172 || point_q[9:0]==288 || point_q[9:0]==403 || point_q[9:0]==518 || y_change>1')
    s=s.replace('(error_pitch>32 || error_pitch< -32)?desired_q:', "(desired_q[6:0]==0 || error_pitch>32 || error_pitch< -32)?desired_q:")
    a=s.index('    reg signed [14:0] start_abs');b=s.index('    reg [9:0] held_y',a)
    s=s[:a]+'''    reg signed[14:0]filtered[0:3];
    reg[12:0]start_x[0:3],start_y[0:3],centre_x[0:3],centre_y[0:3];
    reg[8:0]before_x[0:3],after_x[0:3];reg[3:0]absolute_x,absolute_y;
    reg axis;reg[12:0]a_coord,a_start,a_centre,interval_before,interval_after;
    reg signed[14:0]lower_bound,upper_bound;reg direction;
    reg[12:0]distance_q,denominator,remainder,axis_value,x_value;
    reg[23:0]numerator,quotient;reg[4:0]divide_bit;
    reg signed[14:0]desired_q;
    wire[12:0]x_pitch=position<128?13'd0:position>1536?13'd1408:{2'b0,position}-13'd128;
    wire[12:0]trial={remainder[11:0],numerator[23]};
    wire signed[14:0]axis_result=direction?$signed({2'b0,a_centre})-$signed({2'b0,quotient[12:0]}):
        $signed({2'b0,a_centre})+$signed({2'b0,quotient[12:0]});
    function[8:0]step_before;input[2:0]col;begin
        step_before=(col==0 || col==3)?9'd128:9'd256;end endfunction
    function[8:0]step_after;input[2:0]col;begin
        step_after=(col==2 || col==6)?9'd128:9'd256;end endfunction
'''+s[b:]
    a=s.index('    reg signed [14:0] absolute_q');b=s.index('    wire signed [14:0] error_pitch',a)
    s=s[:a]+'''    initial $readmemh("rom/natural35_y_pitch.hex",y_rom);
    always @(posedge clk) y_q<=y_rom[stable_y];
'''+s[b:]
    s=s.replace('absolute_q<=0;desired_q<=0;bias_product<=0;', '''absolute_x<=0;absolute_y<=0;axis<=0;a_coord<=0;a_start<=0;a_centre<=0;
            interval_before<=0;interval_after<=0;lower_bound<=0;upper_bound<=0;direction<=0;
            distance_q<=0;denominator<=1;remainder<=0;axis_value<=0;x_value<=0;
            numerator<=0;quotient<=0;divide_bit<=0;desired_q<=0;''')
    s=s.replace('start_abs[i]<=0;start_bias[i]<=0;filtered[i]<=0;moved[i]<=0;',
        'start_x[i]<=0;start_y[i]<=0;centre_x[i]<=0;centre_y[i]<=0;before_x[i]<=128;after_x[i]<=128;filtered[i]<=0;')
    a=s.index('                PITCH:begin');b=s.index('                OCTAVE:begin',a)
    s=s[:a]+'''                PITCH:begin
                    held_y[slot]<=stable_y;
                    if(live[slot] && new_voice[slot])begin
                        start_x[slot]<=x_pitch;start_y[slot]<=y_q;
                        centre_x[slot]<={2'd0,semitone(x7[12:10]),7'd0};
                        centre_y[slot]<={row_note,7'd0};
                        before_x[slot]<=step_before(x7[12:10]);after_x[slot]<=step_after(x7[12:10]);
                        absolute_x[slot]<=0;absolute_y[slot]<=0;
                        pitch_q<={onset_note,7'd0};filtered[slot]<=$signed({2'd0,onset_note,7'd0});
                        state<=OCTAVE;
                    end else if(live[slot])begin axis<=0;state<=15;end
                    else state<=OCTAVE;
                end
                15:begin
                    a_coord<=axis?y_q:x_pitch;
                    a_start<=axis?start_y[slot]:start_x[slot];
                    a_centre<=axis?centre_y[slot]:centre_x[slot];
                    interval_before<=axis?13'd1536:{4'd0,before_x[slot]};
                    interval_after<=axis?13'd1536:{4'd0,after_x[slot]};state<=16;
                end
                16:begin
                    lower_bound<=$signed({2'd0,a_centre})-$signed({2'd0,interval_before});
                    upper_bound<=$signed({2'd0,a_centre})+$signed({2'd0,interval_after});
                    direction<=a_coord<a_start;
                    distance_q<=a_coord<a_start?a_start-a_coord:a_coord-a_start;state<=17;
                end
                17:begin
                    if((axis?absolute_y[slot]:absolute_x[slot]) ||
                        $signed({2'd0,a_coord})<=lower_bound || $signed({2'd0,a_coord})>=upper_bound)begin
                        axis_value<=a_coord;
                        if(axis)absolute_y[slot]<=1;else absolute_x[slot]<=1;
                        state<=20;
                    end else begin
                        denominator<=direction?$signed({2'd0,a_start})-lower_bound:upper_bound-$signed({2'd0,a_start});
                        numerator<=axis?({11'd0,distance_q}<<10)+({11'd0,distance_q}<<9):
                          (direction?interval_before:interval_after)==256?({11'd0,distance_q}<<8):({11'd0,distance_q}<<7);
                        remainder<=0;quotient<=0;divide_bit<=23;state<=18;
                    end
                end
                18:begin
                    numerator<={numerator[22:0],1'b0};
                    if(trial>=denominator)begin remainder<=trial-denominator;quotient<={quotient[22:0],1'b1};end
                    else begin remainder<=trial;quotient<={quotient[22:0],1'b0};end
                    if(divide_bit==0)state<=19;else divide_bit<=divide_bit-1'b1;
                end
                19:begin
                    axis_value<=axis_result<0?13'd0:axis_result>(axis?15'sd6144:15'sd1408)?
                        (axis?13'd6144:13'd1408):axis_result[12:0];state<=20;
                end
                20:begin
                    if(!axis)begin x_value<=axis_value;axis<=1;state<=15;end
                    else begin desired_q<=$signed({2'd0,x_value})+$signed({2'd0,axis_value});state<=12;end
                end
                12:begin moving_q<=filtered_next;filtered[slot]<=filtered_next;state<=CLAMP_PITCH;end
                CLAMP_PITCH:begin pitch_q<=moving_q<0?13'd0:moving_q>$signed({2'b0,limit_pitch})?limit_pitch:moving_q[12:0];state<=OCTAVE;end
'''+s[b:]
    assert 'start_abs' not in s and 'bias_product' not in s
    return s
