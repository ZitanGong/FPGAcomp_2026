`timescale 1ns/1ps
// Functional replay of the *actual v13 synthesized mapper*, not a rebuilt RTL
// approximation. Generated gate/ref sources and vectors live in sim_out.
module tb_touch_gate_replay;
    reg clk=0,rst=1;
    always #10 clk=~clk;
    GSR GSR(.GSRI(1'b1));
    reg [863:0] delta=0,vectors[0:4];
    wire [83:0] gp,rp,gr,rr;
    wire gu,ru;
    reg gd=0,rd=0;
    integer c,k,cycles,gn,rn;
    touch_piano gate(
        .clk(clk),.dbg_rst_d(rst),.progress_px_10_6(~rst),
        .touch_delta(delta[863:576]),.touch_delta_287(delta[575:288]),.touch_delta_288(delta[287:0]),
        .touch_fresh(3'b111),.touch_fresh_289(3'b111),.touch_fresh_290(3'b111),
        .touch_oor(36'd0),.touch_oor_291(36'd0),.touch_oor_294(36'd0),
        .touch_ready(3'b111),.touch_ready_293(3'b111),.touch_ready_296(3'b111),
        .touch_fault(3'd0),.touch_fault_292(3'd0),.touch_fault_295(3'd0),
        .touch_points(gp),.raw_points(gr),.touch_update(gu));
    touch_piano_ref reference(.clk(clk),.rst(rst),.enable(1'b1),
        .delta(delta),.oor(108'd0),.ready(9'h1ff),.fault(9'd0),.fresh(9'h1ff),
        .points(rp),.debug_raw_points(rr),.update(ru));
    always @(posedge clk) if(!rst) begin
        if(gu)gd<=1;
        if(ru)rd<=1;
    end
    initial begin
        $readmemh("sim_out/touch_dataset_20261019/gate_vectors.hex",vectors);
        for(c=0;c<5;c=c+1) begin
            rst=1;gd=0;rd=0;repeat(5)@(negedge clk);delta=vectors[c];rst=0;
            repeat(5)@(negedge clk);
            // Accelerate only the 1ms scheduler tick; all datapath/state-machine
            // cycles, inferred ROM/RAM/DSP primitives remain unmodified.
            force gate.tick=32'd52499;force reference.tick=32'd52499;
            repeat(2)@(negedge clk);release gate.tick;release reference.tick;
            cycles=0;
            while(!(gd&&rd) && cycles<16000) begin @(negedge clk);cycles=cycles+1;end
            if(!(gd&&rd))$fatal(1,"gate/reference replay timeout %0d gate=%b ref=%b state=%d",c,gd,rd,gate.state);
            gn=0;rn=0;
            for(k=0;k<4;k=k+1) begin gn=gn+gp[k*21+20];rn=rn+rp[k*21+20];end
            $display("REPLAY case=%0d gate_count=%0d rtl_count=%0d gate_points=%h rtl_points=%h cycles=%0d",c,gn,rn,gp,rp,cycles);
        end
        $display("PASS synthesized mapper replay completed (differences are diagnostic evidence)");
        $finish;
    end
endmodule
