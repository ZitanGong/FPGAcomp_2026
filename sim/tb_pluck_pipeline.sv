`timescale 1ns/1ps
module pipeline_case #(parameter D=195,S=8,PERIOD=8,N=5120)(output reg done=0);
    reg clk=0,rst=1,ce=0,gate=1;
    reg [1:0] timbre=2;
    reg signed [15:0] bend=0,piano=0;
    wire signed [15:0] pcm_new,pcm_old;
    wire valid_new,valid_old;
    integer n,phase,i,checks=0;
    always #5 clk=~clk;
    voice #(.KS_DELAY(D),.KS_LOSS_SHIFT(S)) dut(
        .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),
        .pitch_bend(bend),.fcw(32'd21949333),.piano_in(piano),
        .a_n(16'd4),.d_n(16'd16),.s_lv(16'h8000),.r_n(16'd12),.pcm(pcm_new),.valid(valid_new));
    voice_v7 #(.KS_DELAY(D),.KS_LOSS_SHIFT(S)) ref_v7(
        .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),
        .pitch_bend(bend),.fcw(32'd21949333),.piano_in(piano),
        .a_n(16'd4),.d_n(16'd16),.s_lv(16'h8000),.r_n(16'd12),.pcm(pcm_old),.valid(valid_old));
    always @(posedge clk) begin
        #1;
        if(!rst) begin
            if(valid_new!==valid_old) $fatal(1,"PCM valid timing changed D=%0d",D);
            if(valid_new) begin
                checks=checks+1;
                if(pcm_new!==pcm_old) $fatal(1,"PCM mismatch D=%0d n=%0d new=%0d old=%0d",D,n,pcm_new,pcm_old);
            end
        end
    end
    task tick(input integer test_mid);
        begin
            for(phase=0;phase<PERIOD;phase=phase+1) begin
                @(negedge clk); ce=(phase==0);
                // Change gate immediately before v7's write, or afterwards.
                // The new loss pipeline must use exactly that v7 gate value.
                if(test_mid==1 && phase==1) gate=~gate;
                if(test_mid==2 && phase==2) gate=~gate;
                if(test_mid==3 && phase==3) gate=~gate;
                if(test_mid==4 && phase==2) rst=1;
                if(test_mid==4 && phase==5) rst=0;
            end
            if(dut.ks_feedback_v!==0 || dut.ks_pending!==0)
                $fatal(1,"feedback missed next-sample deadline D=%0d",D);
            if(dut.ks_active!==ref_v7.ks_active || dut.ks_out!==ref_v7.ks_out ||
               dut.ks_z1!==ref_v7.ks_z1 || dut.ks_cycle_peak!==ref_v7.ks_cycle_peak ||
               dut.ks_quiet_cycles!==ref_v7.ks_quiet_cycles)
                $fatal(1,"string state mismatch D=%0d n=%0d",D,n);
            if(n%128==0 && !dut.ks_filling && !ref_v7.ks_filling) begin
                for(i=0;i<D;i=i+1)
                    if(dut.ks_mem[i]!==ref_v7.ks_mem[i]) $fatal(1,"RAM mismatch D=%0d n=%0d addr=%0d",D,n,i);
            end
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        n=0; tick(0); repeat(512) @(negedge clk);
        for(n=0;n<N;n=n+1) begin
            if(n%257==0) gate=0;
            if(n%257==1) gate=1;
            if(n==4096) begin timbre=0; gate=1; end
            if(n==4208) begin timbre=1; gate=1; end
            if(n==4352) begin timbre=3; gate=1; end
            if(n==4608) begin timbre=2; gate=1; end
            piano=(n*197)^16'h5a35;
            bend=(n%2) ? 16'sd4096 : -16'sd4096;
            if(n==4800) tick(4);
            else if(n%37==0) tick(1+(n%3));
            else tick(0);
        end
        if(checks<N-8) $fatal(1,"insufficient PCM comparisons");
        $display("PASS pipeline D=%0d S=%0d period=%0d samples=%0d: bit-exact PCM/valid, RAM, mid-cycle gate, retrigger/reset",D,S,PERIOD,checks);
        done=1;
    end
endmodule

module tb_pluck_pipeline;
    function integer delay_for(input integer idx);
        case(idx)
            0:delay_for=293;1:delay_for=261;2:delay_for=232;3:delay_for=207;
            4:delay_for=391;5:delay_for=348;6:delay_for=310;7:delay_for=146;
            8:delay_for=130;9:delay_for=116;10:delay_for=103;11:delay_for=195;
            12:delay_for=174;13:delay_for=155;14:delay_for=73;15:delay_for=65;
            16:delay_for=58;17:delay_for=51;18:delay_for=97;19:delay_for=87;
            default:delay_for=77;
        endcase
    endfunction
    function integer loss_for(input integer idx);
        if(idx<7) loss_for=7;
        else if(idx<14) loss_for=8;
        else if(idx==17) loss_for=10;
        else loss_for=9;
    endfunction
    wire [22:0] done;
    genvar g;
    generate for(g=0;g<21;g=g+1) begin: NOTES
        pipeline_case #(.D(delay_for(g)),.S(loss_for(g))) test_note(done[g]);
    end endgenerate
    pipeline_case #(.D(195),.S(8),.PERIOD(11)) uneven_ce(done[21]);
    pipeline_case #(.D(195),.S(8),.PERIOD(1024),.N(512)) real_ce(done[22]);
    initial begin wait(&done); $display("PASS tb_pluck_pipeline: 21 pitches, four timbres, original PCM timing, v7 sample equivalence"); $finish; end
    initial begin #60000000; $fatal(1,"pipeline comparison timeout"); end
endmodule
