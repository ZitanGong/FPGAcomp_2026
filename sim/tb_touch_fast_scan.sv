`timescale 1ns/1ps
// Same selected bus rate in both modes. A lower test clock reduces simulation cost;
// measured intervals describe this simulation, not physical touch latency.
module tb_touch_fast_scan #(parameter CLK_HZ=4000000, BUS_HZ=100000);
    reg clk=0, rst=1;
    always #(500000000.0/CLK_HZ) clk=~clk;
    tri1 [1:0] scl,sda;
    wire [575:0] delta;
    wire [5:0] ready,fault;
    wire [11:0] reason;
    reg [7:0] base_value=150;
    reg [9:0] filter_value=580;
    reg reset_sensor=0;
    reg measuring=0;
    integer short_reads=0,full_reads=0,health_reads=0;
    integer commits[0:1];
    time last_commit[0:1],sum_interval[0:1],max_interval[0:1],gap;
    integer byte_count[0:1], burst_len[0:1];
    genvar m,c;
    generate for(m=0;m<2;m=m+1) begin: modes
        // mode 0 = full read reference; mode 1 = fast mode.
        mpr121_bus_scan #(.CLK_HZ(CLK_HZ),.BUS_HZ(BUS_HZ),
            .BOOT_N(10),.RESET_N(5),.SETTLE_N(20),.RETRY_N(CLK_HZ/200),
            .FAST_READ(m)) dut(.clk(clk),.rst(rst),.scl(scl[m]),.sda(sda[m]),
            .delta(delta[m*288 +: 288]),.oor(),.ready(ready[m*3 +: 3]),
            .fault(fault[m*3 +: 3]),.reason(reason[m*6 +: 6]));
        for(c=0;c<3;c=c+1) begin: chips
            mpr_model #(.ADDR(7'h5a+c)) slave(.scl(scl[m]),.sda(sda[m]),.present(1'b1));
            integer e;
            always @(negedge clk) begin
                if(m==1 && c==0 && reset_sensor) begin
                    slave.mem[8'h5e]=0;
                    for(e=0;e<42;e=e+1) slave.mem[e]=0;
                end else if(slave.mem[8'h5e]==8'h8f) begin
                    slave.mem[0]=0; slave.mem[1]=0;
                    slave.mem[2]=0; slave.mem[3]=0;
                    for(e=0;e<12;e=e+1) begin
                        slave.mem[4+2*e]=filter_value[7:0];
                        slave.mem[5+2*e]={6'b0,filter_value[9:8]};
                        slave.mem[30+e]=base_value;
                    end
                end
            end
        end
        always @(posedge clk) if(!rst) begin
            if(dut.go && dut.step==45) begin
                byte_count[m]=0;
                burst_len[m]=dut.full_read ? 42 : 28;
            end
            if(dut.rx_v && dut.step==45) byte_count[m]=byte_count[m]+1;
            if(dut.done && dut.step==45 && !dut.err) begin
                if(byte_count[m]!=burst_len[m]) $fatal(1,"burst length mode %0d",m);
                if(m==1 && measuring) begin
                    if(burst_len[m]==28) short_reads=short_reads+1;
                    else full_reads=full_reads+1;
                end
            end
            if(m==1 && measuring && dut.go && dut.step==46) health_reads=health_reads+1;
            if(dut.state==6 && (dut.full_read ||
                (dut.baseline_valid[dut.chip] && dut.baseline_age[dut.chip]<CLK_HZ/20))) begin
                if(measuring && dut.chip==0) begin
                    if(commits[m]!=0) begin
                        gap=$time-last_commit[m];
                        sum_interval[m]=sum_interval[m]+gap;
                        if(gap>max_interval[m]) max_interval[m]=gap;
                    end
                    last_commit[m]=$time; commits[m]=commits[m]+1;
                end
            end
        end
    end endgenerate
    integer i,expiry_chip;
    task check_fast(input integer expected);
        begin
            for(i=0;i<36;i=i+1)
                if(delta[288+i*8 +: 8]!==expected[7:0])
                    $fatal(1,"fast channel %0d got %0d expected %0d",i,delta[288+i*8 +: 8],expected);
        end
    endtask
    initial begin
        for(i=0;i<2;i=i+1) begin
            commits[i]=0; last_commit[i]=0; sum_interval[i]=0; max_interval[i]=0;
            byte_count[i]=0; burst_len[i]=0;
        end
        #10000; rst=0;
        wait(ready==6'h3f); #1000; check_fast(20);
        measuring=1;
        #130000000;
        measuring=0;
        if(short_reads<15 || full_reads<3 || health_reads<3) $fatal(1,"missing fast/maintenance reads");
        for(i=0;i<2;i=i+1) begin
            if(commits[i]<5) $fatal(1,"insufficient benchmark commits");
            $display("mode=%0d chip revisit avg_us=%0d max_us=%0d intervals=%0d",i,
                sum_interval[i]/(commits[i]-1)/1000,max_interval[i]/1000,commits[i]-1);
        end
        if(sum_interval[1]/(commits[1]-1)>=sum_interval[0]/(commits[0]-1))
            $fatal(1,"fast mode did not improve revisit interval");
        $display("fast reads=%0d full refreshes=%0d ECR checks=%0d",short_reads,full_reads,health_reads);
        // Continuous filtered data must update even when digital touch bits stay 0.
        @(negedge clk); filter_value=570;
        #20000000; check_fast(30);
        // A changed baseline must reach every chip through maintenance reads.
        @(negedge clk); base_value=151;
        #65000000; check_fast(34);
        // Force cache expiry during a short read. No stale delta may be committed.
        wait(modes[1].dut.go && modes[1].dut.step==45 && !modes[1].dut.full_read);
        @(negedge clk); modes[1].dut.baseline_age[modes[1].dut.chip]=CLK_HZ/20-10;
        wait(modes[1].dut.full_read); wait(modes[1].dut.state==6);
        #1000; if(fault!=0) $fatal(1,"expiry caused fault");
        // Expiry after validation must also discard the short frame at COMMIT.
        wait(modes[1].dut.state==5 && !modes[1].dut.full_read);
        @(negedge clk); expiry_chip=modes[1].dut.chip;
        modes[1].dut.baseline_age[expiry_chip]=CLK_HZ/20;
        wait(modes[1].dut.state==6); @(posedge clk); #1;
        if(modes[1].dut.state!=2 || !modes[1].dut.full_read || modes[1].dut.chip!=expiry_chip)
            $fatal(1,"expired frame committed instead of full reacquisition");
        wait(modes[1].dut.state==6);
        #1000; if(fault!=0) $fatal(1,"late expiry caused fault");
        // Brownout-looking zeros must trigger ECR before a false saturated frame.
        wait(modes[1].dut.chip==0 && modes[1].dut.go &&
             modes[1].dut.step==45 && !modes[1].dut.full_read);
        @(negedge clk); reset_sensor=1;
        wait(reason[7:6]==2);
        if(ready[3] || !fault[3]) $fatal(1,"zero-data reset not detected");
        reset_sensor=0;
        wait(ready==6'h3f); #1000; check_fast(34);
        $display("PASS fast scan: exact 28/42 byte bursts, periodic baseline/ECR refresh, continuous values, cache expiry, zero-data reset and full-snapshot recovery");
        $finish;
    end
    // A healthy-looking all-zero frame against the old baseline would be 255.
    always @(negedge clk) if(reset_sensor && ready[3] && delta[288 +: 8]===255)
        $fatal(1,"false saturated frame during sensor reset");
    initial begin #500000000; $fatal(1,"fast scan timeout"); end
endmodule
