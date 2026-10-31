`timescale 1ns/1ps
module tb_touch_scan #(parameter CLK_HZ=4000000, BUS_HZ=100000, FILM=0);
    reg clk=0, rst=1;
    always #(500000000.0/CLK_HZ) clk=~clk;
    tri1 [2:0] scl,sda;
    wire [863:0] delta;
    wire [107:0] oor;
    wire [8:0] ready,fault;
    wire [17:0] reason;
    reg [8:0] present=9'h1ff;
    reg [8:0] inject_oc=0,inject_bad=0;
    reg [2:0] hold_scl=0;
    assign scl[0]=hold_scl[0] ? 1'b0 : 1'bz;
    assign scl[1]=hold_scl[1] ? 1'b0 : 1'bz;
    assign scl[2]=hold_scl[2] ? 1'b0 : 1'bz;
    genvar b,c;
    generate for(b=0;b<3;b=b+1) begin: buses
        mpr121_bus_scan #(.CLK_HZ(CLK_HZ),.BUS_HZ(BUS_HZ),
            .TOUCH_THRESHOLD(FILM ? 7 : 12),.RELEASE_THRESHOLD(FILM ? 4 : 6),
            .BOOT_N(10),.RESET_N(5),.SETTLE_N(20),.RETRY_N(CLK_HZ/200)) dut(
            .clk(clk),.rst(rst),.scl(scl[b]),.sda(sda[b]),
            .delta(delta[b*288 +: 288]),.oor(oor[b*36 +: 36]),
            .ready(ready[b*3 +: 3]),.fault(fault[b*3 +: 3]),.reason(reason[b*6 +: 6]));
        for(c=0;c<3;c=c+1) begin: chips
            mpr_model #(.ADDR(7'h5a+c)) slave(.scl(scl[b]),.sda(sda[b]),.present(present[b*3+c]));
            integer e, f;
            integer threshold_e;
            // Inspect the actual I2C slave registers, after initialization and
            // every recovery that reconfigures a sensor. Covers 108 electrodes.
            always @(posedge ready[b*3+c]) begin
                for(threshold_e=0;threshold_e<12;threshold_e=threshold_e+1) begin
                    if(slave.mem[8'h41+threshold_e*2] !== (FILM ? 8'd7 : 8'd12))
                        $fatal(1,"touch threshold bus=%0d chip=%0d electrode=%0d",b,c,threshold_e);
                    if(slave.mem[8'h42+threshold_e*2] !== (FILM ? 8'd4 : 8'd6))
                        $fatal(1,"release threshold bus=%0d chip=%0d electrode=%0d",b,c,threshold_e);
                end
            end
            // Sensor outputs change independently of I2C control registers.
            always @(slave.mem[8'h5e] or inject_oc[b*3+c] or inject_bad[b*3+c]) if(slave.mem[8'h5e]==8'h8f) begin
                slave.mem[0]=8'hff;
                slave.mem[1]=inject_oc[b*3+c] ? 8'h80 : 8'h0f;
                slave.mem[2]=8'h04; slave.mem[3]=0;
                for(e=0;e<12;e=e+1) begin
                    f=600-((b*3+c)*12+e);
                    if(b==0 && c==0 && e==0) f=200;
                    if(b==0 && c==0 && e==1) f=650;
                    slave.mem[4+2*e]=f&255;
                    slave.mem[5+2*e]=(f>>8)&3;
                    slave.mem[30+e]=150;
                end
                if(inject_bad[b*3+c]) slave.mem[5]=8'hff;
            end
        end
    end endgenerate
    integer i,expected,saved_writes;
    task check;
        begin
            for(i=0;i<108;i=i+1) begin
                expected=i;
                if(i==0) expected=255;
                if(i==1) expected=0;
                if(delta[i*8 +: 8]!==expected[7:0])
                    $fatal(1,"delta channel %0d got %0d expected %0d",i,delta[i*8 +: 8],expected);
            end
            for(i=0;i<9;i=i+1) if(oor[i*12 +: 12]!==12'h004) $fatal(1,"OOR mapping");
        end
    endtask
    initial begin
        #10000; rst=0;
        wait(ready==9'h1ff); wait(delta[107*8 +: 8]==107); #10000; check();
        $display("scan: initialized at %t",$time);
        // Full 12-finger digital touch status is not an overcurrent fault.
        #10000000; if(fault!==0) $fatal(1,"ordinary multi-touch caused fault");
        saved_writes=buses[0].chips[1].slave.writes;
        present[1]=0; wait(reason[3:2]==1);
        if(!ready[1] || fault[1] || delta[96 +: 8]!==12) $fatal(1,"single NACK invalidated a live chip");
        present[1]=1; wait(reason[3:2]==0);
        if(buses[0].chips[1].slave.writes!=saved_writes) $fatal(1,"single NACK recalibrated sensor");
        $display("scan: transient NACK recovered at %t",$time);
        inject_bad[1]=1; wait(fault[1]);
        if(reason[3:2]!==1) $fatal(1,"corrupt data classification");
        inject_bad[1]=0; wait(ready==9'h1ff); wait(reason[3:2]==0);
        if(buses[0].chips[1].slave.writes!=saved_writes) $fatal(1,"transport recovery recalibrated sensor");
        $display("scan: corrupt data recovered at %t",$time);
        present[1]=0; wait(fault[1]);
        if(delta[96 +: 96]!==0 || ready[1]) $fatal(1,"offline data not cleared");
        #15000000;
        if((ready & 9'h1fd)!==9'h1fd) $fatal(1,"one missing chip blocked healthy chips");
        present[1]=1; wait(ready==9'h1ff); wait(delta[12*8 +: 8]==12); #10000; check();
        $display("scan: persistent NACK recovered at %t",$time);
        // A chip brownout still ACKs but has lost its run configuration.
        @(negedge clk); buses[0].chips[1].slave.mem[8'h5e]=0;
        wait(reason[3:2]==2); if(ready[1] || !fault[1]) $fatal(1,"lost ECR not detected");
        wait(ready==9'h1ff); #10000; check();
        $display("scan: ECR loss recovered at %t",$time);
        // Confirm OVCF with a separate register read, isolate, then recover.
        inject_oc[1]=1; wait(reason[3:2]==3);
        if(ready[1] || !fault[1]) $fatal(1,"OVCF not isolated");
        inject_oc[1]=0; wait(ready==9'h1ff); #10000; check();
        // A stuck bus times out without preventing the two healthy buses.
        hold_scl[1]=1; wait(fault[3]);
        #20000000; if((ready & 9'h1c7)!==9'h1c7) $fatal(1,"stuck bus blocked other buses");
        hold_scl[1]=0; wait(ready==9'h1ff); #10000; check();
        $display("PASS nine-chip scan FILM=%0d: 108 electrode thresholds, multi-touch, transient/persistent NACK, corrupt data, ECR loss, confirmed OVCF, stuck SCL and isolated recovery",FILM);
        $finish;
    end
    initial begin #1000000000; $fatal(1,"scan timeout ready=%h fault=%h reason=%h step=%0d state=%0d",ready,fault,reason,buses[0].dut.step,buses[0].dut.state); end
endmodule
