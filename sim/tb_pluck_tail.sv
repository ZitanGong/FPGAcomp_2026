`timescale 1ns/1ps
module pluck_tail_case #(parameter D=195,S=8,RELEASE=0,DROP=1,EXPECTED=0)(output reg done=0);
    reg clk=0,rst=1,ce=0,gate=1;
    always #5 clk=~clk;
    wire signed [15:0] pcm;
    voice #(.KS_DELAY(D),.KS_LOSS_SHIFT(S),.KS_RELEASE_DROP(DROP)) dut(
        .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(2'd2),
        .pitch_bend(16'sd0),.fcw(32'd21900000),.piano_in(16'sd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'hffff),.r_n(16'd0),.pcm(pcm),.valid());
    integer n,i,x,peak;
    task tick;
        begin
            @(negedge clk); ce=1;
            @(negedge clk); ce=0;
            repeat(6) @(negedge clk);
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        tick(); repeat(512) @(negedge clk);
        // Survive ALL three former premature-stop points while held.
        n=0;
        while(dut.ks_active && n<600000) begin
            tick(); n=n+1;
            if(RELEASE && n==7690) gate=0; // short press, ~150 ms
            if(!RELEASE && n==51270 && !dut.ks_active)
                $fatal(1,"held string died before one second D=%0d",D);
        end
        if(dut.ks_active) $fatal(1,"tail/DC did not terminate D=%0d",D);
        if(!RELEASE && n<51270) $fatal(1,"premature held stop D=%0d n=%0d",D,n);
        if(RELEASE && n<8000) $fatal(1,"release truncated immediately D=%0d",D);
        if(EXPECTED && n!=EXPECTED) $fatal(1,"decay regression D=%0d drop=%0d got=%0d want=%0d",D,DROP,n,EXPECTED);
        peak=0;
        for(i=0;i<D;i=i+1) begin
            x=$signed(dut.ks_mem[i]); if(x<0)x=-x; if(x>peak)peak=x;
        end
        if(peak>=2048 || dut.ks_out!==0) $fatal(1,"stopped with audible buffer D=%0d peak_Q16_8=%0d",D,peak);
        $display("PASS pluck D=%0d S=%0d release=%0d drop=%0d stop_samples=%0d stop_ms=%0f residual_peak=%0d",
                 D,S,RELEASE,DROP,n,n*1024.0/52500.0,peak>>8);
        // Retrigger must re-excite a terminated string, without resetting FPGA.
        gate=0; tick(); gate=1; tick(); repeat(512) @(negedge clk);
        if(!dut.ks_active) $fatal(1,"retrigger failed D=%0d",D);
        done=1;
    end
endmodule

module tb_pluck_tail;
    wire [8:0] done;
    // Held counts must remain exactly equal to the v6 baseline.
    pluck_tail_case #(.D(348),.S(7),.EXPECTED(195228)) low_hold(done[0]);
    pluck_tail_case #(.D(195),.S(8),.EXPECTED(211965)) mid_hold(done[1]);
    pluck_tail_case #(.D(51),.S(10),.EXPECTED(208386)) high_hold(done[2]);
    pluck_tail_case #(.D(348),.S(7),.RELEASE(1),.EXPECTED(111012)) low_release(done[3]);
    pluck_tail_case #(.D(195),.S(8),.RELEASE(1),.EXPECTED(121095)) mid_release(done[4]);
    pluck_tail_case #(.D(51),.S(10),.RELEASE(1),.EXPECTED(111690)) high_release(done[5]);
    pluck_tail_case #(.D(348),.S(7),.RELEASE(1),.DROP(2),.EXPECTED(63684)) low_v6(done[6]);
    pluck_tail_case #(.D(195),.S(8),.RELEASE(1),.DROP(2),.EXPECTED(69225)) mid_v6(done[7]);
    pluck_tail_case #(.D(51),.S(10),.RELEASE(1),.DROP(2),.EXPECTED(62628)) high_v6(done[8]);
    initial begin wait(&done); $display("PASS tb_pluck_tail: v6/v7 release comparison, held decay unchanged, cleanup and retrigger"); $finish; end
    initial begin #60000000; $fatal(1,"pluck tail timeout"); end
endmodule
