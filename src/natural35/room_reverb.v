module room_reverb #(
    parameter SLEW=64
)(
    input clk,rst,in_valid,input signed[15:0]in_pcm,
    input enable,input[15:0]wet,
    output reg signed[15:0]out_pcm,output reg out_valid,
    output busy,output reg overrun,active,
    output reg[15:0]wet_current,
    input [1:0]decay,damping,
    output reg[1:0]decay_current,damping_current
);
    // Comb/allpass state is Q18.4: four fractional bits, unchanged headroom.
    reg[3:0]state;
    reg signed[15:0]dry;
    reg[15:0]wet_q;
    wire start=in_valid && !busy && !rst;
    wire clear=start && enable!=active && wet_current==0;
    wire[15:0]target=enable ? (wet>32768 ? 16'd32768:wet):16'd0;
    wire[15:0]next_wet=wet_current<target ?
        (target-wet_current>SLEW ? wet_current+SLEW:target):
        (wet_current-target>SLEW ? wet_current-SLEW:target);
    wire signed[21:0]tap[0:5];
    reg signed[21:0]lp[0:3],cb[0:3];
    reg signed[23:0]feedback_q[0:3];
    reg signed[22:0]s0,s1;
    reg signed[21:0]avg,v0,y0,v1,y1;
    reg signed[38:0]product;
    reg signed[22:0]mix;
    wire signed[21:0]wet_sample=scale(product);
    integer i;
    assign busy=state!=0;

    // Truncate toward zero so feedback eventually reaches exact silence.
    function signed[23:0]shr;
        input signed[23:0]v;input integer n;
        begin shr=(v>>>n)+((v[23] && |(v & ((24'd1<<n)-1'b1))) ? 24'sd1:24'sd0);end
    endfunction
    function signed[21:0]sat22;
        input signed[23:0]v;
        begin sat22=v>2097151 ? 22'sd2097151:v< -2097152 ? -22'sd2097152:v[21:0];end
    endfunction
    function signed[15:0]sat16;
        input signed[22:0]v;
        begin sat16=v>32767 ? 16'sd32767:v< -32768 ? -16'sd32768:v[15:0];end
    endfunction

    // Shift/add feedback gains: 3/4, 7/8, 29/32, 15/16.
    // Round the loss away from zero so even a quiet feedback loop drains.
    function signed[23:0]feedback;
        input signed[21:0]v;input[1:0]setting;
        reg[21:0]mag,leftover;
        reg[23:0]loss_sum,loss;
        begin
            mag=v[21] ? -v:v;
            case(setting)
                0:begin loss_sum={2'b0,mag}+24'd3;loss=loss_sum>>2;end
                1:begin loss_sum={2'b0,mag}+24'd7;loss=loss_sum>>3;end
                2:begin loss_sum=({2'b0,mag}<<1)+{2'b0,mag}+24'd31;loss=loss_sum>>5;end
                default:begin loss_sum={2'b0,mag}+24'd15;loss=loss_sum>>4;end
            endcase
            leftover=mag-loss;
            feedback=v[21] ? -$signed({2'b0,leftover}):$signed({2'b0,leftover});
        end
    endfunction

    function signed[21:0]damp_sample;
        input signed[21:0]tap_value,previous;input[1:0]setting;
        reg signed[23:0]t,p,sum,weighted;
        begin
            t={{2{tap_value[21]}},tap_value};p={{2{previous[21]}},previous};
            sum=t+p;
            weighted=sum+(setting==0 ? (t<<<1):setting==2 ? (p<<<1):sum);
            damp_sample=shr(weighted,2);
        end
    endfunction
    function signed[21:0]scale;
        input signed[38:0]v;
        begin scale=$signed(v[38:17])+((v[38] && |v[16:0]) ? 24'sd1:24'sd0);end
    endfunction

    genvar g;
    generate for(g=0;g<4;g=g+1)begin: C
        localparam N=g==0?1559:g==1?1619:g==2?1747:1861;
        room_reverb_ram #(.AW(11),.N(N)) mem(
            .clk(clk),.rst(rst || clear),.rd(start && active && !clear),
            .wr(state==4 && active),.d(cb[g]),.q(tap[g]));
    end endgenerate
    room_reverb_ram #(.AW(9),.N(257)) ap0(
        .clk(clk),.rst(rst || clear),.rd(start && active && !clear),
        .wr(state==4 && active),.d(v0),.q(tap[4]));
    room_reverb_ram #(.AW(9),.N(389)) ap1(
        .clk(clk),.rst(rst || clear),.rd(start && active && !clear),
        .wr(state==6 && active),.d(v1),.q(tap[5]));

    always @(posedge clk)begin
        if(rst)begin
            state<=0;dry<=0;wet_q<=0;wet_current<=0;active<=0;
            decay_current<=2;damping_current<=1;
            s0<=0;s1<=0;avg<=0;v0<=0;y0<=0;v1<=0;y1<=0;
            product<=0;mix<=0;out_pcm<=0;out_valid<=0;overrun<=0;
            for(i=0;i<4;i=i+1)begin lp[i]<=0;cb[i]<=0;feedback_q[i]<=0;end
        end else begin
            out_valid<=0;
            if(in_valid && busy)overrun<=1;
            if(clear)begin
                active<=enable;
                for(i=0;i<4;i=i+1)lp[i]<=0;
            end
            case(state)
                0:if(in_valid)begin
                    dry<=in_pcm;wet_q<=next_wet;wet_current<=next_wet;state<=1;
                    decay_current<=decay;damping_current<=damping;
                end
                1:begin
                    for(i=0;i<4;i=i+1)
                        lp[i]<=damp_sample(tap[i],lp[i],damping_current);
                    s0<=$signed({tap[0][21],tap[0]})+$signed({tap[1][21],tap[1]});
                    s1<=$signed({tap[2][21],tap[2]})+$signed({tap[3][21],tap[3]});
                    state<=2;
                end
                2:begin
                    for(i=0;i<4;i=i+1)
                        feedback_q[i]<=feedback(lp[i],decay_current);
                    avg<=shr($signed({s0[22],s0})+$signed({s1[22],s1}),2);
                    state<=3;
                end
                3:begin
                    // Use an existing allpass cycle; output schedule is unchanged.
                    for(i=0;i<4;i=i+1)
                        cb[i]<=sat22(($signed({{8{dry[15]}},dry})<<<2)+feedback_q[i]);
                    v0<=sat22($signed({{2{avg[21]}},avg})+shr($signed({{2{tap[4][21]}},tap[4]}),1));
                    state<=4;
                end
                4:begin
                    y0<=sat22($signed({{2{tap[4][21]}},tap[4]})-shr($signed({{2{v0[21]}},v0}),1));
                    state<=5;
                end
                5:begin
                    v1<=sat22($signed({{2{y0[21]}},y0})+shr($signed({{2{tap[5][21]}},tap[5]}),1));
                    state<=6;
                end
                6:begin
                    y1<=sat22($signed({{2{tap[5][21]}},tap[5]})-shr($signed({{2{v1[21]}},v1}),1));
                    state<=7;
                end
                7:begin product<=y1*$signed({1'b0,wet_q});state<=8;end
                // Four internal fractional bits avoid amplifying repeated truncation noise.
                // Return scaling preserves the existing +12 dB wet normalization.
                8:begin mix<=$signed({{7{dry[15]}},dry})+$signed({wet_sample[21],wet_sample});state<=9;end
                9:begin out_pcm<=sat16(mix);out_valid<=1;state<=0;end
                default:state<=0;
            endcase
        end
    end
endmodule

module room_reverb_ram #(parameter AW=11,N=1559)(
    input clk,rst,rd,wr,input signed[21:0]d,output signed[21:0]q
);
    reg signed[21:0]mem[0:(1<<AW)-1] /* synthesis syn_ramstyle="block_ram" */;
    reg signed[21:0]data;
    reg[AW-1:0]ptr;
    reg[AW:0]filled;
    reg good;
    assign q=good ? data:22'sd0;
    // RAM has no reset; valid depth hides old contents after every restart.
    always @(posedge clk)begin
        if(rd)data<=mem[ptr];
        if(wr && !rst)mem[ptr]<=d;
        if(rst)begin ptr<=0;filled<=0;good<=0;end
        else begin
            if(rd)good<=filled>=N;
            if(wr)begin
                ptr<=ptr==N-1 ? 0:ptr+1'b1;
                if(filled<N)filled<=filled+1'b1;
            end
        end
    end
endmodule
