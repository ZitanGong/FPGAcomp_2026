`timescale 1ns/1ps
module tb_touch_audio_handoff;
    GSR GSR(.GSRI(1'b1));
    tri1 [2:0] scl,sda;
    top dut(.key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
        .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1),.hdmi_clk(1'b0));
    reg [863:0] sample=0;
    reg [20:0] manual=0;
    integer i,zero_frames=0,sounding=0;
    reg count_gap=0;
    always @(posedge dut.clk) begin
        if(count_gap && dut.ce && dut.engine_gate==0) zero_frames=zero_frames+1;
        if(dut.valid && dut.pcm!=0) sounding=sounding+1;
    end
    task frames(input integer n);
        repeat(n) begin @(posedge dut.ce); @(negedge dut.ce); end
    endtask
    initial begin
        force dut.touch_delta=sample;
        force dut.touch_ready=9'h1ff;force dut.touch_fault=0;
        force dut.touch_oor=0;force dut.touch_fresh=9'h1ff;
        force dut.remote_gate=manual;
        wait(!dut.rst);
        // One stable touch, on electrode E10/channel 5, in piano mode.
        sample[5*8 +: 8]=60;
        wait(dut.touch_gate[0]);frames(60);
        if(!dut.touch_active_q || dut.engine_gate!=1 || sounding<10 || dut.fault)
            $fatal(1,"piano touch did not reach audio");
        if(dut.u_core.u_synth.fcw[0]!==dut.touch_fcw[31:0])
            $fatal(1,"touch FCW not configured");
        // Manual F3 uses physical slot zero, deliberately colliding with touch.
        count_gap=1;manual=1;frames(4);count_gap=0;
        if(zero_frames<1 || dut.touch_active_q || dut.engine_gate!=1 || dut.key_vel!=={21{8'd128}})
            $fatal(1,"manual source ownership/velocity/gate handoff failed");
        for(i=0;i<21;i=i+1)
            if(dut.u_core.u_synth.fcw[i]!==dut.base_fcw[i])
                $fatal(1,"manual FCW not restored slot %0d",i);
        if(!dut.touch_points[20]) $fatal(1,"manual input disabled visualization");
        zero_frames=0;count_gap=1;manual=0;frames(5);count_gap=0;
        if(zero_frames<1 || !dut.touch_active_q || dut.engine_gate!=1)
            $fatal(1,"touch ownership did not recover");
        // KS remains manually playable while coordinates remain visible.
        force dut.timbre=2'd2;frames(5);
        if(dut.engine_gate!=0 || !dut.touch_points[20]) $fatal(1,"KS touch isolation failed");
        manual=21'h040810;frames(5);
        if(dut.engine_gate!==manual || dut.fault) $fatal(1,"KS manual gate failed");
        manual=0;frames(3);
        $display("PASS touch/manual audio ownership: touch PCM, FCW restore, full manual velocity, sampled gate-off handoff, KS isolation, live coordinates");
        $finish;
    end
    initial begin #20000000;$fatal(1,"touch handoff timeout");end
endmodule
