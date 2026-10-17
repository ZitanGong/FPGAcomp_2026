`timescale 1ns/1ps
// Native 52.5 MHz scanner clock, selectable bus settings, normal steady operation.
// Boot/settle delays are shortened; normal transaction/poll timing is unchanged.
module tb_touch_scan_timing #(
    parameter BUS_HZ=100000, REFERENCE_BUS_HZ=BUS_HZ, REFERENCE_FAST_READ=0
);
    reg clk=0,rst=1,measure=0;
    always #9.5238095 clk=~clk;
    tri1 [1:0] scl,sda;
    wire [5:0] ready,fault;
    integer count[0:1];
    time last_time[0:1],total[0:1],longest[0:1],shortest[0:1],gap;
    genvar m,c;
    generate for(m=0;m<2;m=m+1) begin: modes
        mpr121_bus_scan #(.BUS_HZ(m==0 ? REFERENCE_BUS_HZ : BUS_HZ),
            .FAST_READ(m==0 ? REFERENCE_FAST_READ : 1),
            .BOOT_N(10),.RESET_N(5),.SETTLE_N(20)) dut(
            .clk(clk),.rst(rst),.scl(scl[m]),.sda(sda[m]),.delta(),.oor(),
            .ready(ready[m*3 +: 3]),.fault(fault[m*3 +: 3]),.reason());
        for(c=0;c<3;c=c+1) begin: chips
            mpr_model #(.ADDR(7'h5a+c)) slave(.scl(scl[m]),.sda(sda[m]),.present(1'b1));
            integer e;
            always @(slave.mem[8'h5e]) if(slave.mem[8'h5e]==8'h8f) begin
                slave.mem[0]=0; slave.mem[1]=0; slave.mem[2]=0; slave.mem[3]=0;
                for(e=0;e<12;e=e+1) begin
                    slave.mem[4+2*e]=8'h44; slave.mem[5+2*e]=2;
                    slave.mem[30+e]=150;
                end
            end
        end
        always @(posedge clk) if(measure && dut.state==6 && dut.chip==0 &&
            (dut.full_read || (dut.baseline_valid[0] && dut.baseline_age[0]<2625000))) begin
            if(count[m]!=0) begin
                gap=$time-last_time[m]; total[m]=total[m]+gap;
                if(gap>longest[m]) longest[m]=gap;
                if(gap<shortest[m]) shortest[m]=gap;
            end
            last_time[m]=$time; count[m]=count[m]+1;
        end
    end endgenerate
    integer i;
    initial begin
        for(i=0;i<2;i=i+1) begin
            count[i]=0; total[i]=0; longest[i]=0; shortest[i]=64'hffffffffffffffff;
        end
        #1000; rst=0;
        wait(ready==6'h3f); measure=1;
        #70000000; measure=0;
        if(fault!=0) $fatal(1,"native timing run fault");
        for(i=0;i<2;i=i+1) begin
            if(count[i]<4) $fatal(1,"native timing insufficient samples");
            $display("native mode=%0d BUS_HZ=%0d FAST_READ=%0d avg_us=%0d min_us=%0d max_us=%0d intervals=%0d",
                i,i==0 ? REFERENCE_BUS_HZ : BUS_HZ,i==0 ? REFERENCE_FAST_READ : 1,
                total[i]/(count[i]-1)/1000,shortest[i]/1000,longest[i]/1000,count[i]-1);
        end
        if(total[1]/(count[1]-1)>=total[0]/(count[0]-1)) $fatal(1,"native fast mode not faster");
        $display("PASS native 52.5 MHz scan timing comparison (simulation only)");
        $finish;
    end
    initial begin #200000000; $fatal(1,"native timing timeout"); end
endmodule
