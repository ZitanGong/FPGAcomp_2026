module room_reverb #(
    parameter SLEW=64
)(
    input clk,rst,in_valid,input signed[15:0]in_pcm,
    input enable,input[15:0]wet,
    output reg signed[15:0]out_pcm,output reg out_valid,
    output busy,output reg overrun,active,
    output reg[15:0]wet_current
);
    reg[3:0]state;
    reg signed[15:0]dry;
    reg[15:0]wet_q;
    wire start=in_valid && !busy && !rst;
    wire clear=start && enable!=active && wet_current==0;
    wire[15:0]target=enable ? (wet>32768 ? 16'd32768:wet):16'd0;
    wire[15:0]next_wet=wet_current<target ?
        (target-wet_current>SLEW ? wet_current+SLEW:target):
        (wet_current-target>SLEW ? wet_current-SLEW:target);
    wire signed[17:0]tap[0:5];
    reg signed[17:0]lp[0:3],cb[0:3];
    reg signed[18:0]s0,s1;
    reg signed[17:0]avg,v0,y0,v1,y1;
    reg signed[34:0]product;
    reg signed[19:0]mix;
    integer i;
    assign busy=state!=0;

    // Truncate toward zero so feedback eventually reaches exact silence.
    function signed[19:0]shr;
        input signed[19:0]v;input integer n;
        begin shr=v<0 ? -((-v)>>>n):v>>>n;end
    endfunction
    function signed[17:0]sat18;
        input signed[19:0]v;
        begin sat18=v>131071 ? 18'sd131071:v< -131072 ? -18'sd131072:v[17:0];end
    endfunction
    function signed[15:0]sat16;
        input signed[19:0]v;
        begin sat16=v>32767 ? 16'sd32767:v< -32768 ? -16'sd32768:v[15:0];end
    endfunction
    function signed[19:0]scale;
        input signed[34:0]v;
        begin scale=v<0 ? -((-v)>>>15):v>>>15;end
    endfunction

    genvar g;
    generate for(g=0;g<4;g=g+1)begin: C
        localparam N=g==0?1559:g==1?1619:g==2?1747:1861;
        room_reverb_ram #(.AW(11),.N(N)) mem(
            .clk(clk),.rst(rst || clear),.rd(start && active && !clear),
            .wr(state==3 && active),.d(cb[g]),.q(tap[g]));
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
            s0<=0;s1<=0;avg<=0;v0<=0;y0<=0;v1<=0;y1<=0;
            product<=0;mix<=0;out_pcm<=0;out_valid<=0;overrun<=0;
            for(i=0;i<4;i=i+1)begin lp[i]<=0;cb[i]<=0;end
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
                end
                1:begin
                    for(i=0;i<4;i=i+1)
                        lp[i]<=shr($signed({{2{tap[i][17]}},tap[i]})+
                                   $signed({{2{lp[i][17]}},lp[i]}),1);
                    s0<=$signed({tap[0][17],tap[0]})+$signed({tap[1][17],tap[1]});
                    s1<=$signed({tap[2][17],tap[2]})+$signed({tap[3][17],tap[3]});
                    state<=2;
                end
                2:begin
                    for(i=0;i<4;i=i+1)
                        cb[i]<=sat18(shr($signed({{4{dry[15]}},dry}),2)+
                            shr(($signed({{2{lp[i][17]}},lp[i]})<<<1)+
                                 $signed({{2{lp[i][17]}},lp[i]}),2));
                    avg<=shr($signed({s0[18],s0})+$signed({s1[18],s1}),2);
                    state<=3;
                end
                3:begin
                    v0<=sat18($signed({{2{avg[17]}},avg})+shr($signed({{2{tap[4][17]}},tap[4]}),1));
                    state<=4;
                end
                4:begin
                    y0<=sat18($signed({{2{tap[4][17]}},tap[4]})-shr($signed({{2{v0[17]}},v0}),1));
                    state<=5;
                end
                5:begin
                    v1<=sat18($signed({{2{y0[17]}},y0})+shr($signed({{2{tap[5][17]}},tap[5]}),1));
                    state<=6;
                end
                6:begin
                    y1<=sat18($signed({{2{tap[5][17]}},tap[5]})-shr($signed({{2{v1[17]}},v1}),1));
                    state<=7;
                end
                7:begin product<=y1*$signed({1'b0,wet_q});state<=8;end
                8:begin mix<=$signed({{4{dry[15]}},dry})+scale(product);state<=9;end
                9:begin out_pcm<=sat16(mix);out_valid<=1;state<=0;end
                default:state<=0;
            endcase
        end
    end
endmodule

module room_reverb_ram #(parameter AW=11,N=1559)(
    input clk,rst,rd,wr,input signed[17:0]d,output signed[17:0]q
);
    reg signed[17:0]mem[0:(1<<AW)-1] /* synthesis syn_ramstyle="block_ram" */;
    reg signed[17:0]data;
    reg[AW-1:0]ptr;
    reg[AW:0]filled;
    reg good;
    assign q=good ? data:18'sd0;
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
