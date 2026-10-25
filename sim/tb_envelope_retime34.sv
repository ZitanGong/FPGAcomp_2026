`timescale 1ns/1ps
module tb_envelope_retime34;
reg clk=0,rst=1,ce=0,gate=0,outer=0;always #5 clk=~clk;
reg[1:0]t=0;reg[15:0]a=4,d=4,s=32768,r=4;
reg signed[15:0] piano=10000;reg[31:0]fcw=21917424;
wire signed[15:0]x,y,z;wire vx,vy,vz;
wire[2:0] req;wire[47:0]num,den,quo,rem;
genvar g;generate for(g=0;g<3;g=g+1)begin
div16 dv(clk,rst,req[g],num[g*16+:16],den[g*16+:16],quo[g*16+:16],rem[g*16+:16],,);
end endgenerate
natural35_voice #(.OUTER_ADSR(1),.EXTERNAL_BEND(1),.KS_DELAY(64),.NOTE_GAIN(31000),.KS_NOTE_GAIN(27000)) dut(
.clk(clk),.rst(rst),.ce(ce),.gate(gate),.physical_adsr(outer),.timbre(t),.pitch_bend(16'd0),.fcw(fcw),.piano_in(piano),
.a_n(a),.d_n(d),.s_lv(s),.r_n(r),.pcm(x),.valid(vx),.div_request(req[0]),.div_num(num[0+:16]),.div_den(den[0+:16]),.div_quo(quo[0+:16]),.div_rem(rem[0+:16]));
reference_voice32 #(.OUTER_ADSR(1),.EXTERNAL_BEND(1),.KS_DELAY(64),.NOTE_GAIN(31000),.KS_NOTE_GAIN(27000)) refv(
.clk(clk),.rst(rst),.ce(ce),.gate(gate),.physical_adsr(outer),.timbre(t),.pitch_bend(16'd0),.fcw(fcw),.piano_in(piano),
.a_n(a),.d_n(d),.s_lv(s),.r_n(r),.pcm(y),.valid(vy),.div_request(req[1]),.div_num(num[16+:16]),.div_den(den[16+:16]),.div_quo(quo[16+:16]),.div_rem(rem[16+:16]));
reg[63:0]cfg;
always @(posedge clk)if(rst)cfg<=0;else if(ce)cfg<={a,d,s,r};
natural35_voice #(.ENV_CFG_REGISTERED(1),.OUTER_ADSR(1),.EXTERNAL_BEND(1),.KS_DELAY(64),.NOTE_GAIN(31000),.KS_NOTE_GAIN(27000)) shared(
.clk(clk),.rst(rst),.ce(ce),.gate(gate),.physical_adsr(outer),.timbre(t),.pitch_bend(16'd0),.fcw(fcw),.piano_in(piano),
.a_n(cfg[63:48]),.d_n(cfg[47:32]),.s_lv(cfg[31:16]),.r_n(cfg[15:0]),.pcm(z),.valid(vz),.div_request(req[2]),.div_num(num[32+:16]),.div_den(den[32+:16]),.div_quo(quo[32+:16]),.div_rem(rem[32+:16]));
integer f,k,checks=0;reg[31:0]seed=32'h1248ace7;
task controls;begin
 seed=seed^(seed<<13);seed=seed^(seed>>17);seed=seed^(seed<<5);
 a=seed[4:0];d=seed[9:5];r=seed[14:10];s=seed[31:16];
 if(f%11==0)a=0;if(f%13==0)d=0;if(f%17==0)r=0;
 if(f%29==0)begin a=65535;d=65535;r=65535;end
 gate=seed[15];outer=seed[17];t=seed[19:18];piano=seed[31:16];
end endtask
always @(posedge clk)begin #1;
 if(!rst)begin
 if(vx!==vy||vz!==vy)$fatal(1,"valid mismatch f=%0d k=%0d",f,k);
 if(vy)begin
 if(x!==y||z!==y)$fatal(1,"PCM mismatch f=%0d k=%0d t=%0d: %0d %0d %0d",f,k,t,x,y,z);
 checks=checks+1;
 end
 end
end
initial begin
 repeat(5)@(negedge clk);rst=0;repeat(5)@(negedge clk);
 for(f=0;f<2400;f=f+1)begin
  // Exercise parameter/gate/timbre writes before CE and on each pipeline slot.
  for(k=0;k<1024;k=k+1)begin
   ce=k==0;
   if(k==f%8)controls();
   @(negedge clk);
  end
 end
 if(checks!=2400)$fatal(1,"sample count %0d",checks);
 $display("PASS v34: 2400 exact v32 PCM samples + all-cycle valid; local/shared cfg, CE-boundary controls, four timbres, outer ADSR");$finish;
end
endmodule
