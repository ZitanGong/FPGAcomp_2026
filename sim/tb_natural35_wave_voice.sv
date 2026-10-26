`timescale 1ns/1ps
module wave_voice #(parameter N=0)(input clk,rst,ce,input[1:0]timbre,
 input gate,input[31:0]fcw,input signed[15:0]piano,input signed[15:0]wave,
 output en,output[11:0]addr,output reg[31:0]checks=0,output reg[3:0]heard=0);
 wire signed[15:0]pa,pb;wire va,vb,ra,rb;wire[15:0]na,nb,da,db;reg seen=0;
 wire[559:0]qs,rs;wire over;
 natural35_divbank divs(clk,rst,{34'd0,rb},{544'd0,nb},{544'd0,db},qs,rs,over,ce);
 natural35_voice #(.EXTERNAL_WAVE(1),.EXTERNAL_BEND(1),.OUTER_ADSR(1),.NOTE_GAIN(18022),
  .KS_DELAY(N==0?195:783),.KS_BLEND(N==0?2048:3899),.KS_NOTE_GAIN(20812)) dut(
  .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.pitch_bend(16'sd0),
  .physical_adsr(1'b1),.fcw(fcw),.piano_in(piano),.a_n(16'd5),.d_n(16'd100),.s_lv(16'd32768),.r_n(16'd80),
  .pcm(pa),.valid(va),.div_request(ra),.div_num(na),.div_den(da),.div_quo(qs[15:0]),.div_rem(rs[15:0]),
  .wave_en(en),.wave_addr(addr),.wave_in(wave));
 natural35_voice #(.EXTERNAL_BEND(1),.OUTER_ADSR(1),.NOTE_GAIN(18022),
  .KS_DELAY(N==0?195:783),.KS_BLEND(N==0?2048:3899),.KS_NOTE_GAIN(20812)) refv(
  .clk(clk),.rst(rst),.ce(ce),.gate(gate),.timbre(timbre),.pitch_bend(16'sd0),
  .physical_adsr(1'b1),.fcw(fcw),.piano_in(piano),.a_n(16'd5),.d_n(16'd100),.s_lv(16'd32768),.r_n(16'd80),
  .pcm(pb),.valid(vb),.div_request(rb),.div_num(nb),.div_den(db),.div_quo(qs[15:0]),.div_rem(rs[15:0]),
  .wave_en(),.wave_addr(),.wave_in(16'd0));
 always @(posedge clk)begin if(en)seen=1;#1;
  if(!rst)begin
   checks=checks+1;
   if({pa,va,ra,na,da,dut.phase,dut.adsr_env,dut.body_delay,dut.wave_mix,dut.prod,dut.v}!==
      {pb,vb,rb,nb,db,refv.phase,refv.adsr_env,refv.body_delay,refv.wave_mix,refv.prod,refv.v})
    $fatal(1,"paired voice mismatch N=%0d cycle=%0d",N,checks);
   if(seen && dut.wave_body!==refv.wave_body)$fatal(1,"paired voice ROM mismatch N=%0d",N);
   if(va && pa!=0)heard[timbre]=1;
   if(over)$fatal(1,"divider deadline");
  end
 end
endmodule

module tb_natural35_wave_voice;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=1,ce=0;always #5 clk=~clk;
 reg[1:0]timbre=0;reg[1:0]gates=0;reg[31:0]fcw0=32'h014e6d33,fcw1=32'h0213f1d4;
 reg signed[15:0]piano=0;reg[31:0]rng=32'h25102577;
 wire en0,en1;wire[11:0]a0,a1;wire signed[15:0]q0,q1;
 wire[31:0]checks0,checks1;wire[3:0]heard0,heard1;
 natural35_wave_pair pair(clk,en0,en1,a0,a1,q0,q1);
 wave_voice #(.N(0)) a(clk,rst,ce,timbre,gates[0],fcw0,piano,q0,en0,a0,checks0,heard0);
 wave_voice #(.N(1)) b(clk,rst,ce,timbre,gates[1],fcw1,piano,q1,en1,a1,checks1,heard1);
 integer f,c;
 initial begin
  repeat(6)@(negedge clk);rst=0;
  for(f=0;f<256;f=f+1)begin
   timbre=f/64;gates[0]=f%64<35 || f%64>50;gates[1]=f%64<23 || f%64>45;ce=1;
   for(c=0;c<1024;c=c+1)begin
    @(negedge clk);ce=0;
    rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
    if(c%31==0)begin fcw0=32'h014e6d33+{8'd0,rng[23:0]};fcw1=32'h0213f1d4+{8'd0,rng[31:8]};piano=rng[31:16];end
    if(f==133)rst=c==31 || c==32;else rst=0;
   end
  end
  if(heard0!==4'hf || heard1!==4'hf)$fatal(1,"missing timbre coverage %h/%h",heard0,heard1);
  $display("PASS paired wave voices: 2 x %0d clock comparisons, four timbres, release/retrigger/reset/pitch",checks0);$finish;
 end
 initial begin #3000000;$fatal(1,"timeout");end
endmodule
