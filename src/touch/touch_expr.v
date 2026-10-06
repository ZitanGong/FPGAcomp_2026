module touch_expr #(
    parameter REVERSE=0,
    parameter [10:0] DELTA_TH=11'd2,
    parameter [15:0] MIN_STRENGTH=16'd2,
    parameter [15:0] BEND_GAIN=16'd72
)(
    input clk, input rst,
    input valid, input ready,
    input [79:0] filt, input [79:0] base, input [7:0] touch,
    output reg signed [15:0] bend /* synthesis syn_preserve=1 */,
    output reg active
);
    function [10:0] delta;
        input [9:0] base_value;
        input [9:0] filt_value;
        reg [10:0] diff;
        begin
            diff=(base_value>filt_value) ?
                (base_value-filt_value) : 11'd0;
            delta=(diff>DELTA_TH) ? (diff-DELTA_TH) : 11'd0;
        end
    endfunction

    wire [10:0] d0=delta(base[9:0],filt[9:0]);
    wire [10:0] d1=delta(base[19:10],filt[19:10]);
    wire [10:0] d2=delta(base[29:20],filt[29:20]);
    wire [10:0] d3=delta(base[39:30],filt[39:30]);
    wire [10:0] d4=delta(base[49:40],filt[49:40]);
    wire [10:0] d5=delta(base[59:50],filt[59:50]);
    wire [10:0] d6=delta(base[69:60],filt[69:60]);
    wire [10:0] d7=delta(base[79:70],filt[79:70]);

    // Use 1/16-segment resolution so the 16-bit divider is sufficient.
    wire [6:0] e0=d0[10:4];
    wire [6:0] e1=d1[10:4];
    wire [6:0] e2=d2[10:4];
    wire [6:0] e3=d3[10:4];
    wire [6:0] e4=d4[10:4];
    wire [6:0] e5=d5[10:4];
    wire [6:0] e6=d6[10:4];
    wire [6:0] e7=d7[10:4];

    localparam [3:0] W0=REVERSE ? 4'd7 : 4'd0;
    localparam [3:0] W1=REVERSE ? 4'd6 : 4'd1;
    localparam [3:0] W2=REVERSE ? 4'd5 : 4'd2;
    localparam [3:0] W3=REVERSE ? 4'd4 : 4'd3;
    localparam [3:0] W4=REVERSE ? 4'd3 : 4'd4;
    localparam [3:0] W5=REVERSE ? 4'd2 : 4'd5;
    localparam [3:0] W6=REVERSE ? 4'd1 : 4'd6;
    localparam [3:0] W7=REVERSE ? 4'd0 : 4'd7;

    wire [12:0] sum_delta={6'd0,e0}+{6'd0,e1}+{6'd0,e2}+{6'd0,e3}+
                           {6'd0,e4}+{6'd0,e5}+{6'd0,e6}+{6'd0,e7};
    wire [15:0] sum_pos=e0*W0+e1*W1+e2*W2+e3*W3+
                        e4*W4+e5*W5+e6*W6+e7*W7;
    wire [15:0] div_num=sum_pos<<4;
    wire [15:0] div_den={3'd0,sum_delta};
    wire [15:0] pos_q4;
    wire [15:0] rem_unused;
    wire div_busy,div_done;
    reg div_go,div_dividing,div_active;
    reg anchored;
    reg signed [8:0] anchor_pos;
    reg signed [8:0] pos_filt /* synthesis syn_preserve=1 */;
    reg bend_pending;

    div16 u_div(clk,rst,div_go,div_num,div_den,
        pos_q4,rem_unused,div_busy,div_done);

    wire signed [8:0] pos_current=
        $signed({1'b0,pos_q4[7:0]})-9'sd56;
    wire signed [9:0] rel_full=pos_current-anchor_pos;
    wire signed [8:0] rel_clamped=
        (rel_full>10'sd56) ? 9'sd56 :
        (rel_full< -10'sd56) ? -9'sd56 : rel_full[8:0];
    wire signed [8:0] rel_step=(rel_clamped-pos_filt)>>>3;
    wire signed [8:0] rel_next=pos_filt+rel_step;
    // Preserve a register boundary between centroid/filter arithmetic and gain.
    // An expression update reaches bend one fabric clock later than before.
    wire signed [24:0] bend_scaled=pos_filt*$signed({1'b0,BEND_GAIN});
    wire signed [8:0] pos_release=pos_filt+((9'sd0-pos_filt)>>>3);
    wire touched=|touch;

    always @(posedge clk) begin
        if(rst) begin
            div_go<=0; div_dividing<=0; div_active<=0;
            anchored<=0; anchor_pos<=0;
            pos_filt<=0; bend<=0; active<=0; bend_pending<=0;
        end else begin
            div_go<=0;
            bend_pending<=0;
            if(bend_pending) bend<=bend_scaled[15:0];
            if(valid && ready && !div_dividing) begin
                if(touched && sum_delta>=MIN_STRENGTH) begin
                    div_active<=1;
                    div_go<=1;
                    div_dividing<=1;
                end else begin
                    div_active<=0;
                    anchored<=0;
                    pos_filt<=pos_release;
                    bend_pending<=1;
                    active<=0;
                end
            end
            if(div_done) begin
                div_dividing<=0;
                if(!anchored) begin
                    anchored<=1;
                    anchor_pos<=pos_current;
                    pos_filt<=9'sd0;
                end else begin
                    pos_filt<=rel_next;
                end
                bend_pending<=1;
                active<=1;
            end
        end
    end
endmodule
