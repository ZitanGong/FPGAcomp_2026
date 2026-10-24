`timescale 1ns/1ps
module tb_latency_audio;
GSR GSR(.GSRI(1'b1));
reg clk=0,rst=1;always #9.523809523 clk=~clk;
reg [20:0] gate=0;reg [1:0] style=3;integer note,mode,phase;
wire signed [15:0] pcm;wire valid,ce,fault;
wire bclk,lrck,sd;reg active=0;realtime started,first_pcm=-1;
audio_core #(.CLK_HZ(52500000),.PT_MODE(1),.VEL_EN(1),.WAVE_COMPACT(1),.GAIN(3),.SHIFT(6),.A_N(51),.D_N(2563),.S_LV(32768),.R_N(5127)) core(
.clk(clk),.rst(rst),.key_in(3'b111),.timbre(style),.volume(3'd5),.test_en(1'b0),.ext_gate(gate),.pitch_bend(16'sd0),.cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),.pcm(pcm),.valid(valid),.ce(ce),.fault(fault),.key_vel({21{8'd128}}));
i2s_tx tx(.clk(clk),.rst(rst),.pcm(pcm),.valid(valid),.bclk(bclk),.lrck(lrck),.sd(sd));
always @(posedge clk)begin #1;if(active && valid && pcm!=0 && first_pcm<0)first_pcm=$realtime;end
reg prev_lrck=1;integer bits=0;reg [15:0] word=0;
always @(posedge bclk)begin
 #1;
 if(rst)begin prev_lrck=1;bits=0;word=0;end
 else if(lrck!=prev_lrck)begin prev_lrck=lrck;bits=0;word=0;end
 else if(!lrck && bits<16)begin
  word={word[14:0],sd};bits=bits+1;
  if(bits==16 && active && word!=0)begin
   if(fault || first_pcm<0)$fatal(1,"audio fault or invalid timestamp");
   $display("LATENCY_AUDIO %0d %0d %0d %0.6f %0.6f",mode,note,phase,(first_pcm-started)/1000.0,($realtime-started)/1000.0);$finish;
  end
 end
end
initial begin
 if(!$value$plusargs("NOTE=%d",note))note=4;
 if(!$value$plusargs("STYLE=%d",mode))mode=3;style=mode;
 if(!$value$plusargs("PHASE=%d",phase))phase=976;
 repeat(8)@(negedge clk);rst=0;
 repeat(3)@(negedge lrck);wait(tx.cnt==phase);@(negedge clk);
 started=$realtime;active=1;gate=21'd1<<note;
end
initial begin #1000000;$fatal(1,"no decoded nonzero I2S word");end
endmodule
