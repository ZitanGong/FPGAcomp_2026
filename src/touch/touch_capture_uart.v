// Diagnostic-only, bounded capture; scanner/audio never wait for this module.
// TCAP v1: D3 91 01 KIND LEN_LO LEN_HI PAYLOAD CRC16_LO CRC16_HI.
// CRC16/CCITT-FALSE covers version through payload. See docs/touch-capture-v13.md.
module touch_capture_uart #(
    parameter CLK_HZ=52500000, BAUD=115200, FRAMES=96
)(
    input clk, input rst, input rx, output tx,
    input [1943:0] raw, input [107:0] oor,
    input [8:0] ready, fault, fresh, input [17:0] reason,
    input [83:0] points, raw_points, input [20:0] notes,
    input mapping_update
);
    localparam BODY=323, SNAP_ADDR=FRAMES*BODY;
    localparam [7:0] CAPACITY=FRAMES;
    function [15:0] crc_step;
        input [15:0] c; input [7:0] b; integer k;
        begin
            crc_step=c^{b,8'b0};
            for(k=0;k<8;k=k+1)
                crc_step=crc_step[15] ? (crc_step<<1)^16'h1021 : crc_step<<1;
        end
    endfunction
    wire [7:0] rx_data;
    wire rx_valid, tx_busy;
    reg [7:0] tx_data;
    reg tx_start;
    uart_rx #(.CLK_HZ(CLK_HZ),.BAUD(BAUD)) receiver(
        .clk(clk),.rst(rst),.rx(rx),.data(rx_data),.valid(rx_valid));
    uart_tx #(.CLK_HZ(CLK_HZ),.BAUD(BAUD)) transmitter(
        .clk(clk),.rst(rst),.data(tx_data),.start(tx_start),.tx(tx),.busy(tx_busy));

    // Commands have at most one payload byte. A timeout also recovers truncation.
    reg [3:0] rs;
    reg [7:0] command, arg;
    reg [15:0] rx_crc, rx_crc_low;
    reg [15:0] rx_len;
    reg exec;
    reg [31:0] rx_timeout;
    reg [15:0] bad_packets;
    always @(posedge clk) begin
        if(rst) begin
            rs<=0; command<=0; arg<=0; rx_crc<=16'hffff; rx_len<=0;
            rx_crc_low<=0; exec<=0; rx_timeout<=0; bad_packets<=0;
        end else begin
            exec<=0;
            if(rs!=0) begin
                if(rx_timeout==CLK_HZ/5) begin rs<=0; rx_timeout<=0; end
                else rx_timeout<=rx_timeout+1'b1;
            end
            if(rx_valid) begin
                rx_timeout<=0;
                case(rs)
                    0: if(rx_data==8'hd3) rs<=1;
                    1: if(rx_data==8'h91) rs<=2; else rs<=rx_data==8'hd3 ? 1 : 0;
                    2: if(rx_data==1) begin rx_crc<=crc_step(16'hffff,rx_data); rs<=3; end
                       else rs<=0;
                    3: begin command<=rx_data; rx_crc<=crc_step(rx_crc,rx_data); rs<=4; end
                    4: begin rx_len<={8'b0,rx_data}; rx_crc<=crc_step(rx_crc,rx_data); rs<=5; end
                    5: if(rx_data==0 && rx_len<=1) begin
                        rx_crc<=crc_step(rx_crc,rx_data); arg<=0; rs<=rx_len==0 ? 7 : 6;
                       end else begin rs<=0; bad_packets<=bad_packets+1'b1; end
                    6: begin arg<=rx_data; rx_crc<=crc_step(rx_crc,rx_data); rs<=7; end
                    7: begin rx_crc_low<={8'b0,rx_data}; rs<=8; end
                    8: begin
                        if({rx_data,rx_crc_low[7:0]}==rx_crc) exec<=1;
                        else bad_packets<=bad_packets+1'b1;
                        rs<=0;
                       end
                    default:rs<=0;
                endcase
            end
        end
    end

    reg [31:0] tick_div, ticks;
    wire tick100=tick_div==CLK_HZ/10000-1;
    reg [15:0] age[0:8], map_age;
    reg map_seen;
    reg [8:0] seen_fresh;
    wire [143:0] ages;
    genvar g;
    generate for(g=0;g<9;g=g+1) begin: pack_age
        assign ages[g*16 +: 16]=age[g];
    end endgenerate

    reg [7:0] ram[0:32767];
    reg [14:0] write_addr, read_addr;
    reg [7:0] read_data;
    reg [2583:0] frame_shift;
    reg writing, snapshot_write;
    reg [8:0] write_left;
    // Synchronous read is required for BSRAM inference. RAM is not reset.
    always @(posedge clk) begin
        if(writing) ram[write_addr]<=frame_shift[7:0];
        read_data<=ram[read_addr];
    end

    reg capturing;
    reg [7:0] count;
    reg [7:0] period_ms;
    reg [8:0] interval_left;
    reg [15:0] session;
    reg req_status, req_snapshot, req_dump;
    reg [7:0] result;

    // Transmit frozen RAM; no memory read can delay sensor collection.
    reg [2:0] ts;
    reg [7:0] kind;
    reg [15:0] payload_len, tx_index, tx_crc;
    reg [159:0] status_shift;
    reg tx_seen;
    reg dumping, single_dump, dump_end_status;
    reg [7:0] dump_index, dump_count;
    reg [14:0] dump_base;
    wire busy=capturing || writing || dumping || ts!=0 || req_snapshot || req_dump;
    integer i;
    reg [7:0] byte_value;
    always @* begin
        case(tx_index)
            0:byte_value=8'hd3;
            1:byte_value=8'h91;
            2:byte_value=1;
            3:byte_value=kind;
            4:byte_value=payload_len[7:0];
            5:byte_value=payload_len[15:8];
            default: begin
                if(tx_index==payload_len+6) byte_value=tx_crc[7:0];
                else if(tx_index==payload_len+7) byte_value=tx_crc[15:8];
                else byte_value=kind==8'h80 ? status_shift[7:0] : read_data;
            end
        endcase
    end

    always @(posedge clk) begin
        if(rst) begin
            tick_div<=0; ticks<=0; map_age<=16'hffff; map_seen<=0; seen_fresh<=0;
            for(i=0;i<9;i=i+1) age[i]<=16'hffff;
            writing<=0; snapshot_write<=0; write_addr<=0; write_left<=0; frame_shift<=0;
            capturing<=0; count<=0; period_ms<=5; interval_left<=0; session<=0;
            req_status<=0; req_snapshot<=0; req_dump<=0; result<=0;
            ts<=0; kind<=0; payload_len<=0; tx_index<=0; tx_crc<=16'hffff;
            status_shift<=0; tx_seen<=0; tx_start<=0; tx_data<=0;
            dumping<=0; single_dump<=0; dump_end_status<=0;
            dump_index<=0; dump_count<=0; dump_base<=0; read_addr<=0;
        end else begin
            tx_start<=0;
            if(tick100) begin
                tick_div<=0; ticks<=ticks+1'b1;
                for(i=0;i<9;i=i+1) if(age[i]!=16'hffff) age[i]<=age[i]+1'b1;
                if(map_age!=16'hffff) map_age<=map_age+1'b1;
                if(capturing && interval_left!=0) interval_left<=interval_left-1'b1;
            end else tick_div<=tick_div+1'b1;
            for(i=0;i<9;i=i+1) if(fresh[i]) age[i]<=0;
            if(mapping_update) begin map_age<=0; map_seen<=1; end
            seen_fresh<=seen_fresh|fresh;

            if(exec) begin
                if(command==1 && rx_len==0) req_status<=1;
                else if(command==2 && rx_len==0) begin
                    if(!busy) req_snapshot<=1;
                    else begin result<=1; req_status<=1; end
                end else if(command==3 && rx_len==1 && (arg==5 || arg==10 || arg==20)) begin
                    if(!busy) begin
                        capturing<=1; count<=0; period_ms<=arg; interval_left<=0;
                        session<=session+1'b1; result<=0; seen_fresh<=fresh; req_status<=1;
                    end else begin result<=1; req_status<=1; end
                end else if(command==4 && rx_len==0) begin
                    if(!busy && count!=0) req_dump<=1;
                    else begin result<=1; req_status<=1; end
                end else if(command==5 && rx_len==0) begin
                    // Finish any in-flight frame; previously completed frames remain exportable.
                    capturing<=0; req_status<=1; result<=2;
                end else if(command==6 && rx_len==1) begin
                    // Host-paced export, especially useful on a slower BLE link.
                    if(!busy && arg<count) begin
                        dumping<=1; single_dump<=0; dump_end_status<=0;
                        dump_index<=0; dump_count<=1; dump_base<=arg*BODY;
                    end else begin result<=1; req_status<=1; end
                end else begin result<=3; req_status<=1; end
            end

            if(!writing && ((capturing && interval_left==0) || req_snapshot) &&
               !(exec && command==5)) begin
                // Bytes 0..79 metadata, then 108 little-endian packed 18-bit
                // words: baseline[7:0], filtered[9:0]. Zero padding is explicit.
                frame_shift<={raw,16'd0,session,{7'd0,map_seen},
                    (req_snapshot ? 8'd0 : period_ms),map_age,{4'd0,raw_points},
                    {3'd0,notes},{4'd0,points},{4'd0,oor},ages,
                    {7'd0,seen_fresh|fresh},{6'd0,reason},{7'd0,fault},{7'd0,ready},
                    (req_snapshot ? 16'hffff : {8'd0,count}),ticks};
                writing<=1; write_left<=BODY; snapshot_write<=req_snapshot;
                write_addr<=req_snapshot ? SNAP_ADDR : count*BODY;
                req_snapshot<=0; seen_fresh<=0;
                interval_left<=period_ms==5 ? 9'd50 : period_ms==10 ? 9'd100 : 9'd200;
            end
            if(writing) begin
                frame_shift<=frame_shift>>8; write_addr<=write_addr+1'b1;
                write_left<=write_left-1'b1;
                if(write_left==1) begin
                    writing<=0;
                    if(snapshot_write) begin
                        dumping<=1; single_dump<=1; dump_end_status<=0;
                        dump_index<=0; dump_count<=1; dump_base<=SNAP_ADDR;
                    end else begin
                        count<=count+1'b1;
                        if(count==FRAMES-1) begin capturing<=0; req_status<=1; end
                    end
                end
            end

            case(ts)
                0: begin
                    if(req_dump) begin
                        req_dump<=0; dumping<=1; single_dump<=0; dump_end_status<=1;
                        dump_index<=0; dump_count<=count; dump_base<=0;
                    end else if(dumping) begin
                        kind<=single_dump ? 8'h81 : 8'h82; payload_len<=BODY;
                        tx_index<=0; tx_crc<=16'hffff; ts<=1;
                    end else if(req_status) begin
                        req_status<=0; kind<=8'h80; payload_len<=20;
                        // [format,capacity,count,period,state,result,session16,
                        //  tick_us16,body16,time32,bad_crc16,reserved16]
                        status_shift<={16'd0,bad_packets,ticks,16'd323,16'd100,
                            session,result,{6'd0,writing,capturing},period_ms,count,CAPACITY,8'd1};
                        tx_index<=0; tx_crc<=16'hffff; ts<=1;
                    end
                   end
                1: begin
                    read_addr<=dump_base+(tx_index-6); ts<=2;
                   end
                2: ts<=3;
                3: begin
                    tx_data<=byte_value; tx_start<=1; tx_seen<=0;
                    if(tx_index>=2 && tx_index<payload_len+6) tx_crc<=crc_step(tx_crc,byte_value);
                    if(kind==8'h80 && tx_index>=6 && tx_index<payload_len+6) status_shift<=status_shift>>8;
                    ts<=4;
                   end
                4: if(tx_busy) tx_seen<=1;
                   else if(tx_seen) begin
                    if(tx_index==payload_len+7) begin
                        ts<=0;
                        if(kind!=8'h80 && dumping) begin
                            if(dump_index+1==dump_count) begin
                                dumping<=0; if(dump_end_status) req_status<=1;
                            end
                            else begin dump_index<=dump_index+1'b1; dump_base<=dump_base+BODY; end
                        end
                    end else begin tx_index<=tx_index+1'b1; ts<=1; end
                   end
                default:ts<=0;
            endcase
        end
    end
endmodule
