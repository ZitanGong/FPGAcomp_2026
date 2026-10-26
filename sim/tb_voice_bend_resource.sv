`timescale 1ns/1ps
module bend_pair #(parameter BEND=1,DELAY=195,BLEND=2048)(
 input clk,rst,ce,gate,input[1:0]timbre,input signed[15:0]bend,piano,
 input[31:0]fcw,input[15:0]a,d,s,r,input physical,
 output reg[31:0]checks=0,output reg[31:0]writes=0,output reg[31:0]feedbacks=0,
 output reg[3:0]heard=0
);
 wire signed[15:0]pa,pb;wire va,vb,ra,rb;wire[15:0]na,nb,da,db;
 wire[559:0]qs,rs;wire over;
 natural35_divbank divs(clk,rst,{34'd0,rb},{544'd0,nb},{544'd0,db},qs,rs,over,ce);
 natural35_voice #(.EXTERNAL_BEND(BEND),.OUTER_ADSR(1),.NOTE_GAIN(18022),
  .KS_DELAY(DELAY),.KS_BLEND(BLEND),.KS_NOTE_GAIN(20812)) dut(
  .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.pitch_bend(bend),
  .physical_adsr(physical),.fcw(fcw),.piano_in(piano),.a_n(a),.d_n(d),.s_lv(s),.r_n(r),
  .pcm(pa),.valid(va),.div_request(ra),.div_num(na),.div_den(da),.div_quo(qs[15:0]),.div_rem(rs[15:0]));
 reference_voice #(.EXTERNAL_BEND(BEND),.OUTER_ADSR(1),.NOTE_GAIN(18022),
  .KS_DELAY(DELAY),.KS_BLEND(BLEND),.KS_NOTE_GAIN(20812)) refv(
  .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.pitch_bend(bend),
  .physical_adsr(physical),.fcw(fcw),.piano_in(piano),.a_n(a),.d_n(d),.s_lv(s),.r_n(r),
  .pcm(pb),.valid(vb),.div_request(rb),.div_num(nb),.div_den(db),.div_quo(qs[15:0]),.div_rem(rs[15:0]));
 reg write_now,feedback_now;integer write_addr;
 always @(posedge clk)begin
  write_now=!rst && !(ce && timbre==2 && refv.note_trigger) &&
   (refv.ks_filling || refv.ks_feedback_v[2]);
  feedback_now=!refv.ks_filling && refv.ks_feedback_v[2];
  write_addr=refv.ks_filling?refv.ks_fill_ptr:refv.ks_feedback_addr;
  #1;
  if(!rst)begin
   checks=checks+1;
   if({pa,va,ra,na,da,dut.fcw_eff,dut.phase,dut.adsr_env,dut.state,dut.amp,dut.amp_wide,
      dut.body_delay,dut.gain_q,dut.envelope_used_q,dut.old_gate,dut.old_timbre,dut.wave_mix,dut.prod,dut.v,
      dut.ks_ptr,dut.ks_read_ptr,dut.ks_fill_ptr,dut.ks_lfsr,dut.ks_noise_z1,dut.ks_read,dut.ks_z1,
      dut.ks_out,dut.ks_filling,dut.ks_active,dut.ks_pending,dut.ks_feedback_v,dut.ks_feedback_addr,
      dut.ks_average_q,dut.ks_avg_abs_q,dut.ks_loss_mag_q,dut.ks_loss_shift_q,dut.ks_cycle_peak,dut.ks_quiet_cycles} !==
     {pb,vb,rb,nb,db,refv.fcw_eff,refv.phase,refv.adsr_env,refv.state,refv.amp,refv.amp_wide,
      refv.body_delay,refv.gain_q,refv.envelope_used_q,refv.old_gate,refv.old_timbre,refv.wave_mix,refv.prod,refv.v,
      refv.ks_ptr,refv.ks_read_ptr,refv.ks_fill_ptr,refv.ks_lfsr,refv.ks_noise_z1,refv.ks_read,refv.ks_z1,
      refv.ks_out,refv.ks_filling,refv.ks_active,refv.ks_pending,refv.ks_feedback_v,refv.ks_feedback_addr,
      refv.ks_average_q,refv.ks_avg_abs_q,refv.ks_loss_mag_q,refv.ks_loss_shift_q,refv.ks_cycle_peak,refv.ks_quiet_cycles})
    $fatal(1,"voice equivalence bend=%0d delay=%0d cycle=%0d",BEND,DELAY,checks);
   if(write_now)begin
    writes=writes+1;
    if(feedback_now)feedbacks=feedbacks+1;
    if(dut.ks_mem[write_addr]!==refv.ks_mem[write_addr])$fatal(1,"KS RAM mismatch");
   end
   if(va && pa!=0)heard[timbre]=1;
   if(over)$fatal(1,"divider deadline");
  end
 end
 generate if(!BEND)begin
  always @(posedge clk)begin #1;if(!rst &&
   {dut.LOCAL_BEND.pitch_product_q,dut.LOCAL_BEND.pitch_base_q,dut.LOCAL_BEND.organ_fcw_q} !==
   {refv.pitch_product_q,refv.pitch_base_q,refv.organ_fcw_q})$fatal(1,"local bend pipeline differs");end
 end endgenerate
endmodule

module tb_voice_bend_resource;
 reg clk=0,rst=1,ce=0,gate=0,physical=0;always #5 clk=~clk;
 reg[1:0]timbre=0;reg signed[15:0]bend=0,piano=0;
 reg[31:0]fcw=32'h014e6d33,rng=32'h25101942;
 reg[15:0]a=51,d=211,s=32768,r=173;
 wire[127:0]checks,writes,feedbacks;wire[15:0]heard;
 genvar i;generate for(i=0;i<4;i=i+1)begin: pairs
  bend_pair #(.BEND(i%2),.DELAY(i<2?195:783),.BLEND(i<2?2048:3899)) pair(
   clk,rst,ce,gate,timbre,bend,piano,fcw,a,d,s,r,physical,
   checks[i*32+:32],writes[i*32+:32],feedbacks[i*32+:32],heard[i*4+:4]);
 end endgenerate
 integer f,c,j;
 initial begin
  repeat(6)@(negedge clk);rst=0;
  for(f=0;f<768;f=f+1)begin
   timbre=f/192;
   gate=f%192<96 || (f%192>=112 && f%192<118) || f%192>=150;
   physical=f[5];ce=1;
   for(c=0;c<1024;c=c+1)begin
    @(negedge clk);ce=0;
    rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
    if(c<9 || c%53==0)begin fcw=32'h014e6d33+{8'd0,rng[23:0]};bend=rng[15:0];piano=rng[31:16];end
    if(c%97==0)begin a=rng[3:0];d=rng[15:8];s=rng[31:16];r=rng[23:16];end
    if(f%192>=128 && c%127==5)gate=~gate;
    if(f==341 || f==629)rst=c==31 || c==32;else rst=0;
   end
  end
  for(j=0;j<4;j=j+1)begin
   if(heard[j*4+:4]!==4'hf || writes[j*32+:32]<500 || feedbacks[j*32+:32]<64)
    $fatal(1,"coverage pair=%0d heard=%h writes=%0d feedback=%0d",j,heard[j*4+:4],writes[j*32+:32],feedbacks[j*32+:32]);
  end
  $display("PASS voice bend resource: 4 pairs x %0d clocks; both bend paths, four timbres, KS writes=%0d/%0d/%0d/%0d",
   checks[31:0],writes[31:0],writes[63:32],writes[95:64],writes[127:96]);
  $display("KS feedback writes=%0d/%0d/%0d/%0d",feedbacks[31:0],feedbacks[63:32],feedbacks[95:64],feedbacks[127:96]);$finish;
 end
 initial begin #9000000;$fatal(1,"timeout");end
endmodule
