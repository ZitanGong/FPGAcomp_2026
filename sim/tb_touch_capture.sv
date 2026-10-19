`timescale 1ns/1ps
module tb_touch_capture;
    localparam CLK=4000000;
    reg clk=0,rst=1,rx=1;
    always #125 clk=~clk;
    wire tx;
    reg [1943:0] raw=0;
    reg [107:0] oor=0;
    reg [8:0] fresh=0;
    reg [83:0] points=0;
    wire [7:0] byte_out;
    wire byte_valid;
    integer wirefile,expectedfile,i,src_i,n=0,write_frames=0,cycles=0;
    reg [31:0] previous_tick;
    reg changed=0,started=0;
    touch_capture_uart #(.CLK_HZ(CLK),.FRAMES(4)) dut(
        .clk(clk),.rst(rst),.rx(rx),.tx(tx),.raw(raw),.oor(oor),
        .ready(9'h1ff),.fault(9'd0),.reason(18'd0),.fresh(fresh),
        .points(points),.raw_points(points),.notes(21'h100001),.mapping_update(|fresh));
    uart_rx #(.CLK_HZ(CLK)) monitor(.clk(clk),.rst(rst),.rx(tx),.data(byte_out),.valid(byte_valid));
    function [15:0] crc(input [15:0] c,input [7:0] b);
        integer j;
        begin
            crc=c^{b,8'b0};
            for(j=0;j<8;j=j+1) crc=crc[15] ? (crc<<1)^16'h1021 : crc<<1;
        end
    endfunction
    task send_byte(input [7:0] b);
        integer j;
        begin
            rx=0; #8680.5556;
            for(j=0;j<8;j=j+1) begin rx=b[j]; #8680.5556; end
            rx=1; #8680.5556;
        end
    endtask
    task command(input [7:0] c,input integer length,input [7:0] a,input bit bad=0);
        reg [15:0] v;
        begin
            v=crc(crc(crc(crc(16'hffff,1),c),length),0);
            send_byte(8'hd3);send_byte(8'h91);send_byte(1);send_byte(c);
            send_byte(length);send_byte(0);
            if(length) begin send_byte(a); v=crc(v,a); end
            send_byte(v[7:0]^(bad ? 8'h01 : 8'h00));send_byte(v[15:8]);
            #100000;
        end
    endtask
    task idle_tx;
        begin wait(dut.ts==0 && !dut.dumping && !dut.req_status && !dut.writing && !dut.req_snapshot); #100000; end
    endtask
    always @(posedge clk) begin
        if(byte_valid) begin $fdisplay(wirefile,"%02x",byte_out); n=n+1; end
        if(!rst) begin
            cycles=cycles+1;
            if(dut.writing && dut.write_left==323) begin
                $fdisplay(expectedfile,"%0646x",dut.frame_shift);
                write_frames=write_frames+1;
                if(dut.capturing) begin
                    if(started && dut.ticks-previous_tick!=50)
                        $fatal(1,"period not exactly 5ms: %d",dut.ticks-previous_tick);
                    started=1; previous_tick=dut.ticks;
                end
            end
        end
    end
    // Fresh samples and raw data keep changing even throughout UART export.
    always @(negedge clk) if(!rst) begin
        fresh=0;
        if(cycles%4000==0) begin
            fresh=9'h049;
            if(changed) for(src_i=0;src_i<108;src_i=src_i+1)
                raw[src_i*18 +: 18]={(10'(400+(src_i%80))),8'(110+(src_i%80))};
        end
        if(cycles%4000==1300) fresh=9'h092;
        if(cycles%4000==2600) fresh=9'h124;
    end
    initial begin
        wirefile=$fopen("sim_out/touch_capture_v13/wire.hex","w");
        expectedfile=$fopen("sim_out/touch_capture_v13/expected.hex","w");
        for(i=0;i<108;i=i+1) raw[i*18 +: 18]={(10'(4*(100+i%100)+(i%2 ? 17 : -60))),8'(100+i%100)};
        points[20:0]={1'b1,10'd123,10'd456}; oor[5]=1;
        #2000; rst=0;
        command(1,0,0,1); // Corrupt request cannot start an operation.
        if(dut.bad_packets!=1 || dut.req_status || dut.ts!=0) $fatal(1,"bad CRC executed");
        // Truncated request times out, then a valid request works.
        send_byte(8'hd3);send_byte(8'h91);send_byte(1); #210000000;
        command(1,0,0); idle_tx();
        command(2,0,0);
        changed=1; idle_tx();
        if(dut.count!=0) $fatal(1,"snapshot changed capture count");
        command(3,1,5); wait(dut.capturing);
        // A second capture request is rejected rather than overwriting RAM.
        command(3,1,10); wait(!dut.capturing); idle_tx();
        if(dut.count!=4 || dut.session!=1 || dut.period_ms!=5) $fatal(1,"capture/capacity rejection");
        // Frozen records survive live snapshot and repeated host-paced reads.
        command(2,0,0); idle_tx();
        for(i=0;i<4;i=i+1) begin command(6,1,i); idle_tx(); end
        command(6,1,0); idle_tx();
        command(4,0,0); idle_tx();
        // Reject malformed period, then cancel a valid partial capture.
        command(3,1,1); idle_tx();
        if(dut.session!=1) $fatal(1,"invalid period accepted");
        started=0;
        command(3,1,20); #1000000; command(5,0,0); idle_tx();
        if(dut.capturing || dut.count==0 || dut.count>=4) $fatal(1,"abort lost partial capture");
        if(write_frames!=7 || n<3000) $fatal(1,"incomplete test %d %d",write_frames,n);
        $fclose(wirefile); $fclose(expectedfile);
        $display("PASS capture UART: actual serial CRC/timeout, coherent snapshots, 5ms capture, busy rejection, frozen/repeated export, cancellation");
        $finish;
    end
    initial begin #1000000000; $fatal(1,"capture timeout state %d count %d",dut.ts,dut.count); end
endmodule
