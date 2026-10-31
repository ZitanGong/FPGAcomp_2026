`timescale 1ns/1ps
module tb_delay_controls_pipeline;
 reg clk=0,rst=1,in_valid=0,enable=0;always #5 clk=~clk;
 reg signed[15:0]in_pcm=0;reg[5:0]delay_samples=0;reg[15:0]feedback=0,wet=0;
 wire[31:0]pcm,ref_pcm;wire[1:0]valid,ref_valid,overrun;
 integer n,samples=0;
 genvar g;generate for(g=0;g<2;g=g+1)begin: S
  short_delay #(.AW(6),.SLEW(g==0?64:4096)) dut(.clk(clk),.rst(rst),.in_valid(in_valid),.in_pcm(in_pcm),
   .enable(enable),.delay_samples(delay_samples),.feedback(feedback),.wet(wet),.out_pcm(pcm[g*16+:16]),.out_valid(valid[g]),.overrun(overrun[g]));
  short_delay_before_controls #(.AW(6),.SLEW(g==0?64:4096)) reference(.clk(clk),.rst(rst),.in_valid(in_valid),.in_pcm(in_pcm),
   .enable(enable),.delay_samples(delay_samples),.feedback(feedback),.wet(wet),.out_pcm(ref_pcm[g*16+:16]),.out_valid(ref_valid[g]));
 end endgenerate
 always @(posedge clk)begin
  #1;if(!rst)begin
   if(valid!==ref_valid || overrun!==0)$fatal(1,"delay schedule/overrun changed");
   if(|valid)begin
    samples=samples+1;if(pcm!==ref_pcm)$fatal(1,"delay PCM mismatch at %0d: %h %h",samples,pcm,ref_pcm);
   end
  end
 end
 initial begin
  repeat(5)@(negedge clk);rst=0;
  for(n=0;n<4000;n=n+1)begin
   enable=n%1600<1400;
   case((n/800)%4)0:delay_samples=0;1:delay_samples=1;2:delay_samples=17;3:delay_samples=63;endcase
   wet=n%1000<700?16'd65535:16'd8192;feedback=n%900<450?16'd10000:16'd60000;
   in_pcm=(n*197)%60000-30000;in_valid=1;
   @(negedge clk);in_valid=0;
   // Controls may change immediately after acceptance. The sample must use
   // its original length/enable/wet/feedback snapshot in both pipelines.
   enable=~enable;delay_samples=~delay_samples;feedback=0;wet=0;
   repeat(15)@(negedge clk);
  end
  if(samples!=4000)$fatal(1,"lost delay samples %0d",samples);
  $display("PASS delay control pipeline: 4000 exact sample pairs, two slew rates, ring wrap, zero/max delay, clamps, enable/length changes and mid-sample controls");$finish;
 end
 initial begin #1000000;$fatal(1,"delay timeout");end
endmodule
