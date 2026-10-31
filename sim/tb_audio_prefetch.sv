`timescale 1ns/1ps
module tb_audio_prefetch;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=1;always #5 clk=~clk;
 reg valid=0,ce=0;reg[607:0]samples=0;reg[2:0]volume=0;
 reg[37:0]gates=0;reg[303:0]velocity=0;
 wire[15:0]mix_new[0:1],mix_old[0:1];wire[1:0]done_new,done_old,clip_new,clip_old;
 integer mixed=0,checked=0,energy=0;
 genvar g;
 generate for(g=0;g<2;g=g+1)begin: MIX
  natural38_mix #(.VEL_EN(g)) dut(clk,rst,valid,samples,volume,mix_new[g],done_new[g],clip_new[g],ce,gates,velocity);
  natural38_mix_before_onehot #(.VEL_EN(g)) refmix(clk,rst,valid,samples,volume,mix_old[g],done_old[g],clip_old[g],ce,gates,velocity);
  always @(posedge clk)begin #1;
   if(!rst && {mix_new[g],done_new[g],clip_new[g]} !== {mix_old[g],done_old[g],clip_old[g]})$fatal(1,"mix mismatch VEL_EN=%0d",g);
  end
 end endgenerate
 reg piano_ce=0,expression=0;reg[11:0]pgate=0,enable=0;
 reg[383:0]fcw=0;reg[59:0]notes=0;wire[191:0]pcm_new,pcm_old;
 natural38_piano_bank #(.NVOX(12),.EXPR_VOICES(10),.EXPRESSION(1)) piano(
  .clk(clk),.rst(rst),.ce(piano_ce),.v_gate(pgate),.v_enable(enable),.v_fcw(fcw),.v_pcm(pcm_new),
  .expression_active(expression),.expression_notes(notes));
 natural38_piano_bank_before_prefetch #(.NVOX(12),.EXPR_VOICES(10),.EXPRESSION(1)) refpiano(
  .clk(clk),.rst(rst),.ce(piano_ce),.v_gate(pgate),.v_enable(enable),.v_fcw(fcw),.v_pcm(pcm_old),
  .expression_active(expression),.expression_notes(notes));
 always @(posedge clk)begin #1;
  if(!rst)begin
   checked=checked+1;
   if(pcm_new!==pcm_old)$fatal(1,"piano PCM mismatch at cycle %0d",checked);
   if(done_new[0])mixed=mixed+1;
   if(piano_ce && pcm_new!=0)energy=energy+1;
  end
 end
 integer cycle,n,frame;reg[31:0]random_state=32'h93ab72c1;
 initial begin
  repeat(8)@(negedge clk);rst=0;
  for(cycle=0;cycle<262144;cycle=cycle+1)begin
   @(negedge clk);rst=(cycle>=131111 && cycle<131115);
   valid=cycle%128==0;ce=valid;piano_ce=cycle%1024==0;
   volume=(cycle/128)%8;
   // Changing samples every clock proves sampling time stayed unchanged.
   for(n=0;n<38;n=n+1)begin
    random_state={random_state[30:0],random_state[31]^random_state[21]^random_state[1]^random_state[0]};
    samples[n*16+:16]=random_state[15:0];
    if(ce)begin gates[n]=random_state[20];velocity[n*8+:8]=random_state[31:24];end
   end
   if(piano_ce)begin
    frame=cycle/1024;expression=(frame%48)<36;
    enable=frame%31==0?12'd0:12'hfff;pgate=frame%12<9?12'hfff:12'd0;
    for(n=0;n<12;n=n+1)begin
     fcw[n*32+:32]=32'd5400000+((frame/4+n)%60)*32'd1700000;
     if(n<10)notes[n*6+:6]=(frame/4+n*3)%35;
    end
   end
  end
  if(mixed<2000 || energy<100)$fatal(1,"insufficient audio coverage: mixes=%0d energy=%0d",mixed,energy);
  $display("PASS audio prefetch: %0d cycle comparisons, %0d mix frames, expression/fixed models, volume, velocity, reset and sample timing",checked,mixed);
  $finish;
 end
endmodule
