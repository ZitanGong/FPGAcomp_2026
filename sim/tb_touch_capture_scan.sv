`timescale 1ns/1ps
module tb_touch_capture_scan;
    reg clk=0,rst=1;
    always #125 clk=~clk;
    tri1 [1:0] scl,sda;
    wire [575:0] delta;
    wire [71:0] oor;
    wire [5:0] ready,fault,fresh;
    wire [11:0] reason;
    wire [1295:0] raw;
    reg bad=0;
    integer checks=0,e,chip;
    genvar m,c;
    generate for(m=0;m<2;m=m+1) begin: scanners
        mpr121_bus_scan #(.CLK_HZ(4000000),.BUS_HZ(200000),.RAW_DEBUG(m),
            .BOOT_N(10),.RESET_N(5),.SETTLE_N(20),.RETRY_N(20000)) dut(
            .clk(clk),.rst(rst),.scl(scl[m]),.sda(sda[m]),
            .delta(delta[m*288 +: 288]),.oor(oor[m*36 +: 36]),
            .ready(ready[m*3 +: 3]),.fault(fault[m*3 +: 3]),
            .fresh(fresh[m*3 +: 3]),.reason(reason[m*6 +: 6]),.raw_debug(raw[m*648 +: 648]));
        for(c=0;c<3;c=c+1) begin: chips
            mpr_model #(.ADDR(7'h5a+c)) slave(.scl(scl[m]),.sda(sda[m]),.present(1'b1));
            integer j,f;
            always @(negedge clk) if(slave.mem[8'h5e]==8'h8f) begin
                slave.mem[0]=0;slave.mem[1]=0;slave.mem[2]=4;slave.mem[3]=0;
                for(j=0;j<12;j=j+1) begin
                    f=j==0 ? 100 : j==1 ? 650 : 600-(c*12+j);
                    slave.mem[4+2*j]=f&255;slave.mem[5+2*j]=(f>>8)&3;
                    slave.mem[30+j]=150;
                end
                if(bad && c==0) slave.mem[5]=8'hff;
            end
        end
    end endgenerate
    always @(posedge clk) if(!rst) begin
        if({delta[287:0],oor[35:0],ready[2:0],fault[2:0],fresh[2:0],reason[5:0]} !==
           {delta[575:288],oor[71:36],ready[5:3],fault[5:3],fresh[5:3],reason[11:6]})
            $fatal(1,"debug changed scan data, timing or recovery");
        if(raw[647:0]!==0) $fatal(1,"disabled debug not zero");
        for(chip=0;chip<3;chip=chip+1) if(fresh[chip+3]) begin
            if(bad && chip==0) $fatal(1,"invalid sensor published raw");
            for(e=0;e<12;e=e+1) begin
                if(raw[648+(chip*12+e)*18 +: 8]!==8'd150) $fatal(1,"baseline packing");
                if(raw[656+(chip*12+e)*18 +: 10] !== 10'(e==0 ? 100 : e==1 ? 650 : 600-(chip*12+e)))
                    $fatal(1,"filtered packing");
                checks=checks+1;
            end
        end
    end
    initial begin
        #1000;rst=0; wait(ready==6'h3f); #40000000;
        bad=1; #25000000;
        if(fault[0]!==1 || fault[3]!==1) $fatal(1,"fault not detected");
        bad=0; #40000000;
        if(ready!==6'h3f || fault!==0 || checks<200) $fatal(1,"recovery/check coverage");
        $display("PASS raw debug scan: %0d channel checks; debug on/off cycle-identical, signed/overrange source preserved, corrupt read rejection/recovery",checks);
        $finish;
    end
    initial begin #250000000; $fatal(1,"scanner timeout"); end
endmodule
