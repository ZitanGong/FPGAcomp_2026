`timescale 1ns/1ps
module tb_reverb_dac;
reg clk=0,rst=1;always #5 clk=~clk;
wire ce,bclk,ws,sd,under,over,eb,ew,es,em,ec,eu,eo;
reg iv=0,en=0,den=0;reg signed[15:0]x=0;reg[15:0]wet=8192;
wire signed[15:0]d,y;wire dv,yv,df,rf,act;wire[15:0]level;
short_delay #(.AW(6)) echo(.clk(clk),.rst(rst),.in_valid(iv),.in_pcm(x),.enable(den),
 .delay_samples(6'd31),.feedback(16'd8192),.wet(16'd4096),.out_pcm(d),.out_valid(dv),.overrun(df));
room_reverb room(clk,rst,dv,d,en,wet,y,yv,,rf,act,level,2'd2,2'd1,,);
pt8211_tx pt(clk,rst,y,yv,bclk,ws,sd,ce,under,over);
i2s_tx ext(clk,rst,y,yv,ec,eb,ew,es,em,eu,eo);
integer age=0,n=0,got=0,latest=0,changed=0,k=0;
reg signed[15:0]pending=0,left=0,ext_sample=0;
reg[15:0]word=0,eword=0;
reg[31:0]random_bits=32'h12345678;
integer bitno=0,slots=0,words=0,ewords=0;
reg last_ws=1,last_ew=1;
always @(negedge clk)begin
 if(!rst)begin
  if(ce)begin age=0;n=n+1;end else age=age+1;
  iv=(n>0 && age==17);
  if(iv)begin
   en=n>=20&&n<10000;den=n>=4000&&n<8000;
   wet=n<6000?8192:32768;
   random_bits={random_bits[30:0],random_bits[31]^random_bits[21]^random_bits[1]^random_bits[0]};
   x=n<10000?$signed(random_bits[15:0])>>>2:0;
  end
  if(yv)begin
   if(age!=34 || age>=56)$fatal(1,"serializer deadline %0d",age);
   if(n<20 && y!==x)$fatal(1,"bypass changed");
   pending=y;got=got+1;latest=age;
   if(en && y!=d)changed=changed+1;
  end
  if(under||over||eu||eo||df||rf)$fatal(1,"audio scheduling fault PT=%b%b I2S=%b%b delay=%b room=%b age=%0d",under,over,eu,eo,df,rf,age);
 end
end
always @(negedge ew)ext_sample=pending;
always @(posedge eb)if(!rst)begin
 if(ew!=last_ew)begin
  last_ew=ew;slots=0;eword=0;
  if(es!==0)$fatal(1,"I2S missing delay bit");
 end else begin
  slots=slots+1;
  if(slots>=1&&slots<=16)eword={eword[14:0],es};
  if(slots==16)begin
   if(eword!==ext_sample)$fatal(1,"I2S sample mismatch %h %h",eword,ext_sample);
   ewords=ewords+1;
  end
  if(slots>16 && es!==0)$fatal(1,"I2S padding");
 end
end
always @(posedge bclk)if(!rst)begin
 if(ws!=last_ws)begin last_ws=ws;bitno=0;word=0;if(!ws)left=pending;end
 word={word[14:0],sd};bitno=bitno+1;
 if(bitno==16)begin
  if(word!==left)$fatal(1,"PT8211 sample mismatch %h %h",word,left);
  words=words+1;
 end
end
initial begin
 repeat(5)@(negedge clk);rst=0;
 wait(n>=12000);repeat(1024)@(negedge clk);
 if(got<12000 || words<23990 || ewords<23990 || changed<5000)$fatal(1,"insufficient output coverage");
 $display("PASS reverb DAC: samples=%0d changed=%0d latest_CE=%0d PTwords=%0d I2Swords=%0d",got,changed,latest,words,ewords);
 $finish;
end
initial begin #130000000;$fatal(1,"timeout");end
endmodule
