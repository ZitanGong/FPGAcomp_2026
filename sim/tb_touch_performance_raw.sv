`timescale 1ns/1ps
// Captured raw baseline/filtered -> real frontend -> 21 engine gates -> PCM.
module tb_touch_performance_raw;
    GSR GSR(.GSRI(1'b1));
    tri1 [2:0] scl,sda;
    reg [1943:0] raw=0;
    reg [8:0] fresh=0,ready=0;
    reg [1943:0] calibration[0:63];
    reg [2547:0] vectors[0:119];
    integer i,j,waits,nonzero=0;
    top #(.TOUCH_PATCH(1),.TOUCH_AUDIO(1)) dut(
        .key0_n(1'b1),.key1_n(1'b1),.key2_n(1'b1),
        .touch_scl(scl),.touch_sda(sda),.uart_rx_pin(1'b1),.hdmi_clk(1'b0));
    always @(posedge dut.clk)if(dut.valid && dut.pcm!=0)nonzero=nonzero+1;
    function [20:0] engine_order(input [20:0] mask);
        integer k,e;
        begin
            engine_order=0;
            for(k=0;k<21;k=k+1)begin
                e=(k/7)*7+(k%7<3 ? k%7+4 : k%7-3);engine_order[e]=mask[k];
            end
        end
    endfunction
    task commit;
        begin @(negedge dut.clk);fresh=511;@(negedge dut.clk);fresh=0;end
    endtask
    task await_frontend;
        begin
            waits=0;
            while(!dut.patch_visual.frontend.done && waits<260000)begin @(negedge dut.clk);waits=waits+1;end
            if(waits==260000)$fatal(1,"raw processing timeout i=%0d frontend=%0d input=%0d pending=%h fresh=%h valid=%b calibration=%h",i,dut.patch_visual.frontend.state,dut.patch_visual.frontend.input_stage.state,dut.patch_visual.frontend.input_stage.pending,fresh,dut.patch_visual.frontend.valid_frame,dut.patch_calibrated);
        end
    endtask
    task audio_settle;
        begin repeat(5)begin @(posedge dut.ce);@(negedge dut.ce);end end
    endtask
    initial begin
        $readmemh("sim_out/touch-patches-v15/calibration-vectors.hex",calibration);
        $readmemh("sim_out/touch-performance-v16/raw-audio-vectors.hex",vectors);
        force dut.touch_raw_debug=raw;force dut.touch_fresh=fresh;
        force dut.touch_ready=ready;force dut.touch_fault=0;force dut.touch_oor=0;
        wait(!dut.rst);repeat(3)@(negedge dut.clk);
        // Publish readiness with the first raw commit. Otherwise an earlier
        // health-only job can still be completing when calibration starts.
        ready=511;raw=calibration[0];
        // Let the readiness-only transaction complete before counting the
        // 64 explicit commits, just as a real scanner publishes ready first.
        repeat(500)@(negedge dut.clk);
        for(i=0;i<64;i=i+1)begin
            raw=calibration[i];commit;
            wait(dut.patch_visual.frontend.input_stage.done);repeat(3)@(negedge dut.clk);
        end
        if(dut.patch_calibrated!==511)$fatal(1,"initial empty calibration failed mask=%h warm0=%0d samples0=%0d fresh=%h",dut.patch_calibrated,dut.patch_visual.frontend.input_stage.warm[0],dut.patch_visual.frontend.input_stage.samples[0],dut.patch_visual.frontend.input_stage.job_fresh);
        for(i=0;i<120;i=i+1)begin
            raw=vectors[i][1943:0];commit;await_frontend;
            if(dut.patch_notes!==vectors[i][2544:2524] || dut.patch_error!==0)
                $fatal(1,"raw mapped note mismatch vector=%0d got=%h expected=%h",i,dut.patch_notes,vectors[i][2544:2524]);
            repeat(3)@(negedge dut.clk);audio_settle;
            if(dut.engine_gate!==engine_order(vectors[i][2544:2524]))$fatal(1,"raw touch did not reach correct engine voices");
            for(j=0;j<21;j=j+1)if(dut.engine_gate[j] &&
                (dut.key_vel[j*8 +: 8]<32 || dut.key_vel[j*8 +: 8]>128))
                $fatal(1,"invalid dynamic touch gain");
        end
        // A full palm exceeds the explicit local solver capacity. It must
        // release the old notes; healthy communication alone cannot hold them.
        for(j=0;j<108;j=j+1)raw[j*18 +: 18]={10'd452,8'd128};
        commit;await_frontend;repeat(3)@(negedge dut.clk);audio_settle;
        if(dut.patch_error==0 || dut.engine_gate!==0)$fatal(1,"capacity error left a stuck note");
        raw=calibration[63];commit;await_frontend;repeat(3)@(negedge dut.clk);audio_settle;
        if(dut.patch_error!==0 || dut.engine_gate!==0 || nonzero<10 || dut.fault)$fatal(1,"error recovery/audio failed");
        $display("PASS raw touch audio: 64 calibration commits, 120 real snapshots across all30 trials (adjacent/same-key/six), proper per-note voices, overflow release/recovery, PCM output");
        $finish;
    end
    initial begin #90000000;$fatal(1,"raw touch audio timeout");end
endmodule
