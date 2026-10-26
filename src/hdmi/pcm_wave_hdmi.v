module pcm_wave_hdmi(
    input aclk,arst,input signed[15:0]pcm,input valid,
    input clk,rst,commit,input[13:0]x,y,
    output[23:0]color,output region
);
    reg[8:0]addr;
    wire signed[15:0]sample;
    wire ready;
    wire[3:0]shift;
    pcm_capture capture(.aclk(aclk),.arst(arst),.pcm(pcm),.valid(valid),
        .pclk(clk),.prst(rst),.commit(commit),.addr(addr),.q(sample),.ready(ready),.shift(shift));
    reg[13:0]px[1:3],py[1:3];
    reg[7:0]vp;
    reg[9:0]cy,prev;
    reg trace4,grid4,border4,title4;
    reg[23:0]rgb[5:8];
    integer i;
    wire signed[15:0]scaled=ready ? sample>>>shift:16'sd0;
    wire signed[15:0]height=16'sd288-scaled;
    wire[13:0]offset=x-14'd684;
    function[4:0]glyph;
        input[1:0]c;input[2:0]row;
        begin
            case(c)
                0:case(row)0,1,2:glyph=5'b10001;3,4,5:glyph=5'b10101;default:glyph=5'b01010;endcase
                1:case(row)0:glyph=5'b01110;3:glyph=5'b11111;default:glyph=5'b10001;endcase
                2:case(row)0,1,2,3:glyph=5'b10001;4,5:glyph=5'b01010;default:glyph=5'b00100;endcase
                3:case(row)0,3,6:glyph=5'b11111;default:glyph=5'b10000;endcase
            endcase
        end
    endfunction
    wire[13:0]tx=px[3]-14'd660,ty=py[3]-14'd194;
    wire[4:0]bits=glyph(tx[5:4],ty[3:1]);
    wire text_on=px[3]>=660 && px[3]<724 && py[3]>=194 && py[3]<208 && tx[3:1]<5 && bits[4-tx[3:1]];
    always @(posedge clk)begin
        if(rst)begin
            addr<=0;vp<=0;cy<=288;prev<=288;
            trace4<=0;grid4<=0;border4<=0;title4<=0;
            for(i=1;i<=3;i=i+1)begin px[i]<=0;py[i]<=0;end
            for(i=5;i<=8;i=i+1)rgb[i]<=24'h0f1822;
        end else begin
            addr<=x>=684 && x<1196 ? offset[8:0]:9'd0;
            px[1]<=x;py[1]<=y;
            for(i=2;i<=3;i=i+1)begin px[i]<=px[i-1];py[i]<=py[i-1];end
            vp<={vp[6:0],x>=640 && x<1280 && y>=190 && y<360};
            cy<=height[9:0];prev<=cy;
            trace4<=px[3]>=684 && px[3]<1196 && py[3]>=224 && py[3]<=352 &&
                (px[3]==684 ? py[3]==cy:
                (py[3]>=cy && py[3]<=prev) || (py[3]>=prev && py[3]<=cy));
            grid4<=(py[3]==256 || py[3]==288 || py[3]==320 ||
                    px[3]==812 || px[3]==940 || px[3]==1068) &&
                    px[3]>=684 && px[3]<1196 && py[3]>=224 && py[3]<=352;
            border4<=(px[3]==660 || px[3]==1219 || py[3]==212 || py[3]==359) &&
                     px[3]>=660 && px[3]<1220 && py[3]>=212 && py[3]<360;
            title4<=text_on;
            rgb[5]<=title4?24'hc8d8e8:trace4?24'h58ffce:border4?24'h365369:grid4?24'h1c3040:24'h0f1822;
            for(i=6;i<=8;i=i+1)rgb[i]<=rgb[i-1];
        end
    end
    assign color=rgb[8];assign region=vp[7];
endmodule
