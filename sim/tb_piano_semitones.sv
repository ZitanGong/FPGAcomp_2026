`timescale 1ns/1ps
module tb_piano_semitones;
 reg clk=0,rst=1,ce=0,gate=0,en=0;always #5 clk=~clk;
 reg[81:0]params[0:63];integer note=0;reg distinct=0;
 function integer chosen;input integer voice;begin case(voice)0:chosen=0;1:chosen=15;2:chosen=30;default:chosen=59;endcase end endfunction
 wire[335:0]reference;wire[95:0]pcm;
 wire[31:0]pitch=params[note][81:50];
 wire[5:0]white=params[note][5:0];
 wire[31:0]ref_id=dut.reference_index(white);
 natural38_piano_bank #(.NVOX(6),.EXPRESSION(1)) dut(
 .clk(clk),.rst(rst),.ce(ce),.v_gate({6{gate}}),.v_enable({6{en}}),
 .v_fcw(distinct?{{2{pitch}},params[59][81:50],params[30][81:50],params[15][81:50],params[0][81:50]}:{6{pitch}}),.v_pcm(pcm),.expression_active(1'b1),.expression_notes(distinct?{params[59][5:0],params[30][5:0],params[15][5:0],params[0][5:0]}:{4{white}}));
 piano_modal #(.MODE_FILE("rom/piano_00.hex"),.NOISE_SEED(16'hace1^16'd293)) r0(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==0)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[0*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_01.hex"),.NOISE_SEED(16'hace1^16'd261)) r1(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==1)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[1*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_02.hex"),.NOISE_SEED(16'hace1^16'd232)) r2(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==2)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[2*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_03.hex"),.NOISE_SEED(16'hace1^16'd207)) r3(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==3)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[3*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_04.hex"),.NOISE_SEED(16'hace1^16'd391)) r4(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b1:ref_id==4)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[4*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_05.hex"),.NOISE_SEED(16'hace1^16'd348)) r5(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b1:ref_id==5)),.gate(gate),.fcw(distinct?params[15][81:50]:params[note][81:50]),.pcm(reference[5*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_06.hex"),.NOISE_SEED(16'hace1^16'd310)) r6(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==6)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[6*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_07.hex"),.NOISE_SEED(16'hace1^16'd146)) r7(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b1:ref_id==7)),.gate(gate),.fcw(distinct?params[30][81:50]:params[note][81:50]),.pcm(reference[7*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_08.hex"),.NOISE_SEED(16'hace1^16'd130)) r8(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==8)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[8*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_09.hex"),.NOISE_SEED(16'hace1^16'd116)) r9(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==9)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[9*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_10.hex"),.NOISE_SEED(16'hace1^16'd103)) r10(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==10)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[10*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_11.hex"),.NOISE_SEED(16'hace1^16'd195)) r11(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==11)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[11*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_12.hex"),.NOISE_SEED(16'hace1^16'd174)) r12(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==12)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[12*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_13.hex"),.NOISE_SEED(16'hace1^16'd155)) r13(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==13)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[13*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_14.hex"),.NOISE_SEED(16'hace1^16'd73)) r14(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==14)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[14*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_15.hex"),.NOISE_SEED(16'hace1^16'd65)) r15(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==15)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[15*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_16.hex"),.NOISE_SEED(16'hace1^16'd58)) r16(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==16)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[16*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_17.hex"),.NOISE_SEED(16'hace1^16'd51)) r17(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b1:ref_id==17)),.gate(gate),.fcw(distinct?params[59][81:50]:params[note][81:50]),.pcm(reference[17*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_18.hex"),.NOISE_SEED(16'hace1^16'd97)) r18(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==18)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[18*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_19.hex"),.NOISE_SEED(16'hace1^16'd87)) r19(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==19)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[19*16+:16]),.busy());
 piano_modal #(.MODE_FILE("rom/piano_20.hex"),.NOISE_SEED(16'hace1^16'd77)) r20(
 .clk(clk),.rst(rst),.ce(ce),.enable(en && (distinct?1'b0:ref_id==20)),.gate(gate),.fcw(distinct?params[0][81:50]:params[note][81:50]),.pcm(reference[20*16+:16]),.busy());
 integer n,f,c,j,checks=0,heard=0,max_busy=0,triggers=0;
 always @(negedge clk)if(!rst && dut.ENG[0].ephase==2 && dut.ENG[0].state==1 && dut.ENG[0].index==0 && dut.ENG[0].slot<4 && dut.ENG[0].trigger)triggers=triggers+1;
 task frame;input compare_pcm;begin
  ce=1;@(negedge clk);ce=0;
  for(c=1;c<1024;c=c+1)begin
   if(dut.ENG[0].ephase!=0 && c>max_busy)max_busy=c;
   @(negedge clk);
  end
  if(dut.ENG[0].ephase!=0)$fatal(1,"piano deadline");
  if(compare_pcm)for(j=0;j<4;j=j+1)begin
   checks=checks+1;
   if(pcm[j*16+:16]!==reference[(distinct?dut.reference_index(params[chosen(j)][5:0]):ref_id)*16+:16])$fatal(1,"piano mismatch note%0d frame%0d voice%0d actual%h ref%h",note,f,j,pcm[j*16+:16],reference[ref_id*16+:16]);
   if(pcm[j*16+:16]!=0)heard=heard+1;
  end
 end endtask
 initial begin
  $readmemh("rom/expression_physical.hex",params);
  for(n=0;n<60;n=n+1)begin
   rst=1;gate=0;en=0;repeat(5)@(negedge clk);rst=0;
   frame(0);note=n;en=1;gate=1;
   for(f=0;f<40;f=f+1)frame(1);
  end
  rst=1;gate=0;en=0;repeat(5)@(negedge clk);rst=0;frame(0);
  distinct=1;gate=1;en=1;for(f=0;f<64;f=f+1)frame(1);
  distinct=0;note=59;frame(0);
  // Held gates while changing pitch: all four physical voices must retrigger.
  triggers=0;
  for(n=0;n<60;n=n+1)begin note=n;frame(0);end
  if(triggers!=240)$fatal(1,"held step triggers=%0d",triggers);
  if(heard<100)$fatal(1,"missing audio coverage");
  $display("PASS piano60: %0d sample comparisons with independent modal engines, held retriggers=%0d, maximum busy=%0d/1024",checks,triggers,max_busy);$finish;
 end
endmodule
