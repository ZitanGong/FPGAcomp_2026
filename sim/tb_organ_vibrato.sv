`timescale 1ns/1ps
module tb_organ_vibrato;
    reg clk=0,rst=1,ce=0,update=0,en=1;
    always #5 clk=~clk;
    reg[209:0]points=0;
    wire[83:0]vp;wire[3:0]gate;wire[127:0]target,base,tuned,old;
    wire done,busy,fault,overrun;
    natural35_expression mapper(.clk(clk),.rst(rst),.enable(1'b1),.ce(ce),.update(update),
        .points(points),.track_velocity({10{8'd70}}),.gate(gate),.target(target),
        .velocity(),.busy(busy),.done(done),.overrun(overrun),.layout(2'd1),
        .display_keys(),.voice_notes(),.voice_points(vp));
    organ_rub gesture(clk,rst,ce,en,done,gate,vp,target,base,fault);
    touch_glide slew(clk,rst,ce,gate,base,tuned);
    touch_glide previous(clk,rst,ce,gate,target,old);
    integer fin,fout,rc,n,mode,k,v,samples=0,phase=0;
    reg[83:0]next_points;
    always @(posedge clk)if(!rst && (fault || overrun))$fatal(1,"control overrun");
    initial begin
        fin=$fopen("sim_out/organ-vibrato/input.txt","r");
        fout=$fopen("sim_out/organ-vibrato/control.csv","w");
        if(!fin || !fout)$fatal(1,"cannot open vectors");
        repeat(4)@(negedge clk);rst=0;
        rc=$fscanf(fin,"%d %d %h\n",n,mode,next_points);
        while(rc==3)begin
            while(samples<n)begin
                @(negedge clk);ce=1;
                $fwrite(fout,"%0d,%0d,%0d",samples,en,gate);
                for(v=0;v<4;v=v+1)$fwrite(fout,",%0d,%0d,%0d,%0d",old[v*32+:32],tuned[v*32+:32],vp[v*21+10+:10],base[v*32+:32]);
                $fwrite(fout,"\n");
                @(negedge clk);ce=0;
                repeat(30)@(negedge clk);
                samples=samples+1;
            end
            en=mode!=0;points={126'd0,next_points};update=1;
            @(negedge clk);update=0;
            rc=$fscanf(fin,"%d %d %h\n",n,mode,next_points);
        end
        $fclose(fin);$fclose(fout);
        $display("PASS organ control: %0d samples, four slots, no mapper/gesture overrun",samples);$finish;
    end
    initial begin #400000000;$fatal(1,"control timeout");end
endmodule
