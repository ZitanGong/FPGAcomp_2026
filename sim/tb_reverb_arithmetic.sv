`timescale 1ns/1ps
module tb_reverb_arithmetic;
room_reverb dut(.clk(1'b0),.rst(1'b1),.in_valid(1'b0),.in_pcm(16'sd0),
 .enable(1'b0),.wet(16'd0),.decay(2'd0),.damping(2'd1));
integer v,s,expected,count=0,n;
integer a,b,weighted;reg[31:0]rng=32'h20261026;
initial begin
 for(s=0;s<4;s=s+1)for(v=-2097152;v<=2097151;v=v+1)begin
  case(s)0:expected=(v*3)/4;1:expected=(v*7)/8;2:expected=(v*29)/32;3:expected=(v*15)/16;endcase
  if($signed(dut.feedback(v[21:0],s[1:0]))!==expected)$fatal(1,"feedback v=%0d setting=%0d",v,s);
  count=count+1;
 end
 for(n=1;n<=10;n=n+1)begin
  expected=-8388608/(1<<n);
  if($signed(dut.shr(-24'sd8388608,n))!==expected)$fatal(1,"minimum signed shift n=%0d",n);
 end
 for(v=0;v<12000;v=v+1)begin
  rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};a=$signed(rng[21:0]);
  rng={rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};b=$signed(rng[21:0]);
  if(v==0)begin a=-2097152;b=-2097152;end
  if(v==1)begin a=2097151;b=2097151;end
  for(s=0;s<3;s=s+1)begin
   weighted=s==0?3*a+b:s==2?a+3*b:2*(a+b);expected=weighted/4;
   if($signed(dut.damp_sample(a[21:0],b[21:0],s[1:0]))!==expected)$fatal(1,"damping rails");
   count=count+1;
  end
 end
 if(dut.sat16(23'sd557051)!==16'sh7fff || dut.sat16(-23'sd557056)!==16'sh8000)$fatal(1,"wide wet sum saturation");
 $display("PASS reverb arithmetic: %0d comparisons, exhaustive signed22 feedback, damping rails, signed24 minimum, wide wet saturation",count);$finish;
end
endmodule
