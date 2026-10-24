`timescale 1ns/1ps
module tb_bend_pipeline;
    reg clk=0,rst=1,ce=0,gate=0;
    reg [1:0] timbre=1;
    reg signed [15:0] bend=0;
    reg [31:0] fcw=32'd21949333;
    wire signed [15:0] pcm;
    wire valid;
    always #10 clk=~clk;
    voice dut(.clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),
        .pitch_bend(bend),.fcw(fcw),.piano_in(16'sd0),
        .a_n(16'd0),.d_n(16'd0),.s_lv(16'hffff),.r_n(16'd0),.pcm(pcm),.valid(valid));
    reg valid_touch=0,ready=1;
    reg [79:0] filt=0,base=0;
    reg [7:0] touch=0;
    wire signed [15:0] touch_bend;
    wire active;
    touch_expr expr(clk,rst,valid_touch,ready,filt,base,touch,touch_bend,active);
    reg [31:0] expected_phase=0;
    reg signed [63:0] product;
    reg [31:0] expected_fcw;
    integer i,filtered=0,anchor=-8,target;
    task phase_sample;
        begin
            repeat(8) @(negedge clk);
            product=$signed({1'b0,fcw})*$signed(bend);
            expected_fcw=timbre==1?fcw+(product>>>15):fcw;
            expected_phase=expected_phase+expected_fcw;
            ce=1; @(negedge clk); ce=0;
            if(dut.phase!==expected_phase) $fatal(1,"bend sign/base/pipeline mismatch");
            repeat(110) @(negedge clk);
        end
    endtask
    task touch_sample;
        input integer electrode;
        input integer expected;
        begin
            base=0; filt=0; touch=0;
            if(electrode>=0) begin
                base[electrode*10+:10]=10'd900;
                filt[electrode*10+:10]=10'd100;
                touch[electrode]=1;
            end
            @(negedge clk); valid_touch=1;
            @(negedge clk); valid_touch=0;
            repeat(48) @(negedge clk);
            if(touch_bend!==expected) $fatal(1,"touch output %d expected %d",touch_bend,expected);
        end
    endtask
    initial begin
        repeat(4) @(negedge clk); rst=0;
        bend=16'sd4096; phase_sample();
        bend=-16'sd4096; phase_sample();
        bend=0; phase_sample();
        fcw=32'd88000000; bend=16'sd32767; phase_sample();
        bend=-16'sd32768; phase_sample();
        timbre=0; bend=16'sd4096; phase_sample();
        timbre=2; phase_sample(); timbre=3; phase_sample();
        touch_sample(3,0); // first contact anchors at P4
        for(i=0;i<8;i=i+1) begin
            target=56; filtered=filtered+((target-filtered)>>>3);
            touch_sample(7,filtered*72);
        end
        target=-48; filtered=filtered+((target-filtered)>>>3);
        touch_sample(0,filtered*72);
        filtered=filtered+((0-filtered)>>>3);
        touch_sample(-1,filtered*72);
        if(active) $fatal(1,"release active flag");
        touch_sample(0,0); // new anchor must not inherit old bend
        $display("PASS tb_bend_pipeline: signed pitch, paired FCW, timbre bypass, touch anchor/filter/release");
        $finish;
    end
endmodule
