// Local motion uses reduced bend sensitivity; wider motion joins the glide map.
module organ_rub #(
    parameter VOICES=4, parameter MS_N=51, parameter[9:0] DEAD_X=2, HOLD_X=16,
    parameter QUIET_MS=80
)(
    input clk,rst,ce,enable,update,input[VOICES-1:0]gate,
    input[VOICES*21-1:0]points,input[VOICES*32-1:0]target,
    output[VOICES*32-1:0]base,output reg overrun
);
    localparam[9:0] BLEND_X=HOLD_X+10'd32;
    reg[5:0]ms_div;
    reg[VOICES-1:0]live;
    reg[9:0]ax[0:VOICES-1],mx[0:VOICES-1];
    reg[7:0]idle_ms[0:VOICES-1];
    reg[31:0]anchor[0:VOICES-1],pitch[0:VOICES-1];
    reg[2:0]state;
    reg[$clog2(VOICES)-1:0]slot;
    reg[VOICES*21-1:0]pts;
    reg[VOICES*32-1:0]pitches;
    reg[VOICES-1:0]gates;
    reg[9:0]x;
    reg[9:0]ax_q,mx_q;
    reg[31:0]anchor_q;
    reg[31:0]raw,rub;
    reg signed[32:0]lhs;
    reg signed[10:0]rhs;
    reg signed[43:0]prod;
    wire[20:0]point[0:VOICES-1];
    wire[9:0]dx=x>ax_q?x-ax_q:ax_q-x;
    wire[9:0]moved=x>mx_q?x-mx_q:mx_q-x;
    wire[9:0]travel=dx>HOLD_X?HOLD_X:dx;
    wire[9:0]offset=travel>DEAD_X?travel-DEAD_X:10'd0;
    wire[14:0]gain_w=({5'd0,offset}<<5)-({5'd0,offset}<<2);
    wire signed[10:0]ratio=x>=ax_q?$signed({1'b0,gain_w[9:0]}):-$signed({1'b0,gain_w[9:0]});
    wire[9:0]weight_full=dx-HOLD_X;
    wire[5:0]weight=dx<=HOLD_X?6'd0:dx>=BLEND_X?6'd32:weight_full[5:0];
    wire signed[43:0]rub_sum=$signed({12'd0,anchor_q})+((prod+44'sd64)>>>7);
    wire signed[43:0]mix_sum=$signed({12'd0,rub})+(prod>>>5);
    wire[31:0]join_pitch=x>=ax_q?(raw>rub?raw:rub):(raw<rub?raw:rub);
    // Equality with the selected max/min is just its ordering condition.
    // Avoid compare -> 32-bit select -> equality on the recenter enable.
    wire raw_joins=x>=ax_q ? raw>=rub : raw<=rub;
    integer i;
    genvar v;
    generate for(v=0;v<VOICES;v=v+1)begin: OUT
        assign point[v]=pts[v*21+:21];
        assign base[v*32+:32]=enable && live[v] && gate[v]?pitch[v]:target[v*32+:32];
    end endgenerate
    always @(posedge clk)begin
        if(rst || !enable)begin
            ms_div<=0;live<=0;state<=0;slot<=0;pts<=0;pitches<=0;gates<=0;
            x<=0;ax_q<=0;mx_q<=0;anchor_q<=0;raw<=0;rub<=0;lhs<=0;rhs<=0;prod<=0;overrun<=0;
            for(i=0;i<VOICES;i=i+1)begin
                ax[i]<=0;mx[i]<=0;idle_ms[i]<=0;anchor[i]<=0;pitch[i]<=0;
            end
        end else begin
            if(ce)begin
                if(ms_div==MS_N-1)begin
                    ms_div<=0;
                    for(i=0;i<VOICES;i=i+1)
                        if(!gate[i])idle_ms[i]<=0;
                        else if(idle_ms[i]!=255)idle_ms[i]<=idle_ms[i]+1'b1;
                end else ms_div<=ms_div+1'b1;
                for(i=0;i<VOICES;i=i+1)if(!gate[i])live[i]<=0;
            end
            if(update && state!=0)overrun<=1;
            case(state)
                0:if(update)begin pts<=points;pitches<=target;gates<=gate;slot<=0;state<=1;end
                // Read the voice context before arithmetic; slot selection no
                // longer feeds the full join/recenter decision in one cycle.
                1:begin x<=point[slot][19:10];raw<=pitches[slot*32+:32];ax_q<=ax[slot];mx_q<=mx[slot];anchor_q<=anchor[slot];state<=2;end
                2:begin lhs<=$signed({9'd0,anchor_q[31:8]});rhs<=ratio;state<=3;end
                3:begin prod<=lhs*rhs;state<=4;end
                4:begin rub<=rub_sum[31:0];state<=5;end
                5:begin lhs<=$signed({1'b0,join_pitch})-$signed({1'b0,rub});rhs<=$signed({5'd0,weight});state<=6;end
                6:begin prod<=lhs*rhs;state<=7;end
                7:begin
                    live[slot]<=gates[slot] && gate[slot];
                    if(!gates[slot] || !live[slot])begin
                        ax[slot]<=x;mx[slot]<=x;idle_ms[slot]<=0;
                        anchor[slot]<=raw;pitch[slot]<=raw;
                    end else begin
                        pitch[slot]<=dx>=BLEND_X?join_pitch:mix_sum[31:0];
                        if(moved>DEAD_X)begin mx[slot]<=x;idle_ms[slot]<=0;end
                        if(dx>=BLEND_X && raw_joins && moved<=DEAD_X && idle_ms[slot]>=QUIET_MS)begin
                            ax[slot]<=x;mx[slot]<=x;anchor[slot]<=raw;pitch[slot]<=raw;idle_ms[slot]<=0;
                        end
                    end
                    if(slot==VOICES-1)state<=0;else begin slot<=slot+1'b1;state<=1;end
                end
                default:state<=0;
            endcase
        end
    end
endmodule
