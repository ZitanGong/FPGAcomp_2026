// Eight short pixel stages: coordinates, address, ROM, channel register,
// channel decode, per-chip electrode mux, chip mux, palette.
module touch_heatmap(
    input clk, input rst, input [13:0] x, input [13:0] y,
    input [863:0] delta, input [107:0] oor,
    input [8:0] ready, input [8:0] fault,
    input [17:0] reason,
    output reg [23:0] color, output reg region
);
    (* syn_preserve = 1 *) reg [13:0] px, py;
    // Exact 4x4 tile deduplication. Reuse the original address/ROM/channel
    // stages: lookup at P3 and pixel read at P4, no additional pixel latency.
    reg [9:0] tile_map [0:4095] /* synthesis syn_romstyle="block_rom" */;
    reg [6:0] tile_pixels [0:16383] /* synthesis syn_romstyle="block_rom" */;
    initial begin
        $readmemh("rom/touch_heat_map.hex",tile_map);
        $readmemh("rom/touch_heat_pixels.hex",tile_pixels);
    end
    wire inside_map=(px>=16 && px<624 && py>=16 && py<360);
    wire [8:0] mx=(px-14'd16)>>1;
    wire [7:0] my=(py-14'd16)>>1;
    wire [11:0] tile_row={6'd0,my[7:2]};
    wire [11:0] address=(tile_row<<6)+(tile_row<<3)+(tile_row<<2)+{5'd0,mx[8:2]};
    reg [11:0] address_p2;
    reg [3:0] subpixel_p2,subpixel_p3;
    reg [9:0] tile_p3;
    // This is the synchronous pixel-ROM output, not a separate preserved FF.
    // Preserving it prevents Gowin from absorbing the register into block ROM.
    reg [6:0] channel_p4;
    reg [3:0] chip_p5, electrode_p5, chip_p6;
    reg [7:0] banks_p6 [0:8];
    reg [8:0] oor_p6;
    reg [7:0] level_p7;
    reg ready_p7, fault_p7, oor_p7;
    reg [1:0] reason_p7;
    // [region, inside_map, status_dot, status_chip] travels with each pixel.
    reg [6:0] meta_p2,meta_p3,meta_p4;
    reg [2:0] meta_p5,meta_p6,meta_p7;
    reg dot;
    reg [3:0] dot_chip;
    wire[95:0]local_delta[0:8];wire[11:0]local_oor[0:8];
    genvar hb;generate for(hb=0;hb<9;hb=hb+1)begin: LOCAL_CHANNELS
      assign local_delta[hb]=delta[hb*96+:96];
      assign local_oor[hb]=oor[hb*12+:12];
    end endgenerate
    integer n,b;
    always @* begin
        dot=0; dot_chip=0;
        for(n=0;n<9;n=n+1) if(px>=16+n*16 && px<26+n*16 && py>=4 && py<12) begin
            dot=1; dot_chip=n;
        end
    end
    function [3:0] chip_of;
        input [6:0] c;
        begin
            if(c<12) chip_of=0; else if(c<24) chip_of=1;
            else if(c<36) chip_of=2; else if(c<48) chip_of=3;
            else if(c<60) chip_of=4; else if(c<72) chip_of=5;
            else if(c<84) chip_of=6; else if(c<96) chip_of=7;
            else chip_of=8;
        end
    endfunction
    function [3:0] electrode_of;
        input [6:0] c;
        begin
            if(c<12) electrode_of=c;
            else if(c<24) electrode_of=c-12;
            else if(c<36) electrode_of=c-24;
            else if(c<48) electrode_of=c-36;
            else if(c<60) electrode_of=c-48;
            else if(c<72) electrode_of=c-60;
            else if(c<84) electrode_of=c-72;
            else if(c<96) electrode_of=c-84;
            else if(c<108) electrode_of=c-96;
            else electrode_of=0;
        end
    endfunction
    function [23:0] heat;
        input [7:0] v;
        reg [7:0] ramp;
        reg [7:0] scaled;
        begin
            // Display gain only; preserve the raw measurements in the mailbox.
            scaled=v[7] ? 8'hff : {v[6:0],1'b0};
            ramp={scaled[5:0],2'b00};
            case(scaled[7:6])
                0:heat={8'd0,ramp,8'd96+(scaled>>1)};
                1:heat={ramp,8'hff,8'd128-(scaled[5:0]<<1)};
                2:heat={8'hff,8'hff-(scaled[5:0]<<1),8'd0};
                3:heat={8'hff,8'd126-(scaled[5:0]<<1),8'd0};
            endcase
        end
    endfunction
    always @(posedge clk) begin
        px<=x; py<=y;
        address_p2<=inside_map ? address : 12'd0;
        subpixel_p2<=inside_map ? {my[1:0],mx[1:0]} : 4'd0;
        meta_p2<={(px<640 && py<360),inside_map,dot,dot_chip};
        tile_p3<=tile_map[address_p2];subpixel_p3<=subpixel_p2; meta_p3<=meta_p2;
        channel_p4<=tile_pixels[{tile_p3,subpixel_p3}]; meta_p4<=meta_p3;
        chip_p5<=meta_p4[4] ? meta_p4[3:0] : chip_of(channel_p4);
        electrode_p5<=electrode_of(channel_p4);
        meta_p5<={meta_p4[6],(meta_p4[5] && channel_p4<108),meta_p4[4]};
        // Nine small 12:1 muxes, then one 9:1 mux in the following cycle.
        for(b=0;b<9;b=b+1) begin
            banks_p6[b]<=local_delta[b][electrode_p5*8+:8];
            oor_p6[b]<=local_oor[b][electrode_p5];
        end
        chip_p6<=chip_p5; meta_p6<=meta_p5;
        level_p7<=banks_p6[chip_p6]; oor_p7<=oor_p6[chip_p6];
        ready_p7<=ready[chip_p6]; fault_p7<=fault[chip_p6]; meta_p7<=meta_p6;
        reason_p7<=reason[chip_p6*2 +: 2];
        region<=meta_p7[2]; color<=24'h080c12;
        if(meta_p7[0]) begin
            if(fault_p7) case(reason_p7)
                2: color<=24'hffffff; // Configuration lost / unexpected ECR.
                3: color<=24'hff00ff; // OVCF confirmed by a second read.
                default: color<=24'hff3040; // Persistent transport failure.
            endcase
            else color<=(ready_p7 && reason_p7==0) ? 24'h28e090 : 24'hc08020;
        end
        else if(meta_p7[1]) color<=fault_p7 ? 24'h802030 :
            (!ready_p7 ? 24'h403020 : (oor_p7 ? 24'hb040ff : heat(level_p7)));
        if(rst) begin
            px<=0; py<=0; address_p2<=0;subpixel_p2<=0;
            meta_p2<=0; meta_p3<=0; meta_p4<=0;
            meta_p5<=0; meta_p6<=0; meta_p7<=0;
            region<=0; color<=24'h080c12;
        end
    end
endmodule
