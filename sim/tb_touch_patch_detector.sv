`timescale 1ns/1ps
module tb_touch_patch_detector;
    parameter CASES=1;
    parameter VECTOR_FILE="sim_out/touch-patches-v15/detector-vectors.hex";
`ifdef GATE
    GSR GSR(.GSRI(1'b1));
`endif
    reg clk=0,rst=1,start=0;
    always #10 clk=~clk;
    reg [2055:0] vectors[0:CASES-1],v;
    reg [863:0] delta;
    wire busy,done;
    wire [1:0] error;
    wire [3:0] count;
    wire [1079:0] patches;
    wire [19:0] cycles;
    integer c,wait_cycles,max_cycles=0,i;
    task extra;
        input [1:0] expected_error;
        begin
            start=1;@(negedge clk);start=0;wait_cycles=0;
            while(!done && wait_cycles<250010)begin @(negedge clk);wait_cycles=wait_cycles+1;end
            if(!done || error!==expected_error || count!=0 || patches!=0)
                $fatal(1,"overflow/health extra case error=%0d expected=%0d count=%0d",error,expected_error,count);
            @(negedge clk);
        end
    endtask
    touch_patch_detector dut(.clk(clk),.rst(rst),.start(start),.delta(delta),.healthy(v[971:864]),
        .busy(busy),.done(done),.error(error),.count(count),.patches(patches),.cycles(cycles));
    initial begin
        $readmemh(VECTOR_FILE,vectors);
        v=0;delta=0;repeat(4)@(negedge clk);rst=0;
        for(c=0;c<CASES;c=c+1)begin
            v=vectors[c];delta=v[863:0];start=1;@(negedge clk);start=0;
            // The incoming scanner is allowed to change during computation.
            // Detector outputs must still belong to the latched transaction.
            delta=0;wait_cycles=0;
            while(!done && wait_cycles<250010)begin @(negedge clk);wait_cycles=wait_cycles+1;end
            if(!done || error)$fatal(1,"timeout/error case=%0d error=%0d state=%0d n=%0d",c,error,dut.state,dut.n);
            if(count!==v[975:972] || patches!==v[2055:976])
                $fatal(1,"case=%0d count=%0d/%0d patches=%h/%h",c,count,v[975:972],patches,v[2055:976]);
            if(cycles>max_cycles)max_cycles=cycles;
            if(c%240==239)begin $display("MATCH detector frame=%0d cycles=%0d",c,cycles);$fflush();end
            @(negedge clk);
        end
        // Corner-opposite isolated peaks are two contacts; genuinely facing
        // neighboring edges may be one finger spanning an electrode boundary.
        v=0;v[971:864]={108{1'b1}};delta=0;delta[23*8 +: 8]=60;delta[15*8 +: 8]=60;
        start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
        if(error || count!=2)$fatal(1,"isolated E16/E24 peaks merged");
        @(negedge clk);delta=0;delta[12*8 +: 8]=60;delta[23*8 +: 8]=60;
        start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
        if(error || count!=1)$fatal(1,"one edge-spanning fingertip split");
        @(negedge clk);
        // Broad palm-like component: explicit rejection and no partial answer.
        v=0;v[971:864]={108{1'b1}};delta={108{8'd64}};extra(1);
        // Health invalidation takes precedence over the nonzero raw samples.
        v[971:864]=0;delta={108{8'd64}};extra(0);
        // Eleven mutually independent geometric patches exceed the track cap.
        v[971:864]={108{1'b1}};delta=0;
        for(i=0;i<108;i=i+1)if((108'h00000000000000000124120a449>>i)&1)delta[i*8 +: 8]=64;
        extra(2);
        // A valid empty transaction after either rejection must recover.
        delta=0;extra(0);
        $display("PASS %0d full-board frames: count/global support masks exact, input snapshots isolated, maximum cycles=%0d; palm/track overflow, health release and recovery",CASES,max_cycles);
        $finish;
    end
endmodule
