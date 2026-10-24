`timescale 1ns/1ps
module tb_matrix32;
 reg clk=0,rst=1,ce=0;always #5 clk=~clk;
 integer ticks=0,frames=0,samples=0,latency=0,max_latency=0,i,j;
 reg[34:0]keys=0;reg[279:0]gains={35{8'd128}};
 wire[31:0]gate,active;wire[1023:0]fcw;wire[255:0]gain;
 wire[191:0]ids;reg expression_mode=0;reg[127:0]expression_fcw=0;
 wire[31:0]play_gate=expression_mode?32'hf:gate;
 wire[1023:0]play_fcw=expression_mode?{896'd0,expression_fcw}:fcw;
 wire signed[15:0]ref_pcm;wire ref_valid,ref_overrun;wire[31:0]ref_active;
 wire[5:0]waiting;wire busy,valid,overrun;wire signed[15:0]pcm;
 reg organ=0;reg[31:0]held[0:31];
 integer recording=0,record_file;
 matrix_allocator alloc(.clk(clk),.rst(rst),.ce(ce),.keys(keys),.gains(gains),.gate(gate),.fcw(fcw),.gain(gain),.waiting(waiting),.busy(busy),.playing_keys(),.note_ids(ids));
 shared_synth32 #(.INDEXED(1)) synth(.clk(clk),.rst(rst),.ce(ce),.gate(play_gate),.fcw(play_fcw),.gain(gain),.organ(organ),.volume(3'd2),
  .pcm(pcm),.valid(valid),.overrun(overrun),.active(active),.note_ids(ids),.expression_mode(expression_mode),.expression_fcw(expression_fcw));
 shared_synth32 #(.INDEXED(0)) original(.clk(clk),.rst(rst),.ce(ce),.gate(play_gate),.fcw(play_fcw),.gain(gain),.organ(organ),.volume(3'd2),
  .pcm(ref_pcm),.valid(ref_valid),.overrun(ref_overrun),.active(ref_active),.note_ids(ids),.expression_mode(expression_mode),.expression_fcw(expression_fcw));
 always @(negedge clk)begin
  ce=(ticks==0);ticks=(ticks+1)%1024;
  if(ce)begin frames=frames+1;latency=0;end else latency=latency+1;
  if(valid)begin samples=samples+1;if(latency>max_latency)max_latency=latency;if(recording)$fwrite(record_file,"%0d\n",pcm);end
  if(!rst && overrun)$fatal(1,"32-voice engine missed sample deadline");
  if(!rst && ({valid,pcm,active,overrun}!=={ref_valid,ref_pcm,ref_active,ref_overrun}))$fatal(1,"indexed optimization changed audio or timing");
 end
 task audio_frames(input integer n);integer k;begin
 for(k=0;k<n;k=k+1)begin @(posedge ce);@(negedge ce);end
 end endtask
 initial begin
 repeat(5)@(negedge clk);rst=0;keys=35'h7ffffffff;
 audio_frames(5);
 if(gate!==32'hffffffff || waiting!=3)$fatal(1,"capacity is not 32 independent voices gate=%h wait=%0d",gate,waiting);
 for(i=0;i<32;i=i+1)begin
  held[i]=fcw[i*32+:32];if(held[i]==0)$fatal(1,"silent pitch");
  for(j=0;j<i;j=j+1)if(held[i]==held[j])$fatal(1,"duplicated voice frequency");
 end
 audio_frames(260);
 if(active!==32'hffffffff || pcm===16'bx || samples<200)$fatal(1,"inactive or unknown 32-voice output");
 record_file=$fopen("sim_out/matrix32-v20/sine32.txt","w");if(!record_file)$fatal(1,"cannot save spectral test");
 recording=1;audio_frames(32768);recording=0;$fclose(record_file);
 // Dropping key 0 must free a sampled-off slot and admit waiting key 32.
 keys[0]=0;audio_frames(6);
 if(waiting!=2 || gate!==32'hffffffff || alloc.id[0]!=32)$fatal(1,"waiting key not allocated after actual CE");
 for(i=1;i<32;i=i+1)if(fcw[i*32+:32]!==held[i])$fatal(1,"held voice stolen");
 organ=1;audio_frames(10);keys=0;audio_frames(5200);
 if(active!==0 || gate!==0 || pcm!==0)$fatal(1,"release did not reach silence");
 expression_fcw={alloc.notes[24],alloc.notes[12],alloc.notes[7],alloc.notes[0]};expression_mode=1;audio_frames(64);
 expression_fcw[31:0]=expression_fcw[31:0]+1000000;audio_frames(64);
 $display("PASS matrix32: 32 independent phases/FCWs/envelopes, 35-key capacity/waiting, CE-safe reuse, held voices stable, sine/organ/release and dynamic four-voice expression; indexed and direct engines identical every clock; max computation %0d clocks",max_latency);$finish;
 end
 initial begin #500000000;$fatal(1,"timeout");end
endmodule
