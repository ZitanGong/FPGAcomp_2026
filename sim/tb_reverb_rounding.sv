`timescale 1ns/1ps
module tb_reverb_rounding;
room_reverb dut(.clk(1'b0),.rst(1'b1),.in_valid(1'b0),.in_pcm(16'sd0),
 .enable(1'b0),.wet(16'd0),.decay(2'd0),.damping(2'd1));
integer v,n,expected,count=0,k;
reg[63:0]rng=64'h0525202610263245;
reg signed[38:0]wide;
reg signed[63:0]reference;
initial begin
 for(n=0;n<=10;n=n+1)for(v=-524288;v<=524287;v=v+1)begin
  expected=v/(1<<n);
  if($signed(dut.shr(v[23:0],n))!==expected)$fatal(1,"shift v%0d n%0d",v,n);
  count=count+1;
 end
 for(k=0;k<500000;k=k+1)begin
  rng=rng^(rng<<13);rng=rng^(rng>>7);rng=rng^(rng<<17);
  wide=rng[38:0];
  if(k==0)wide=39'sh4000000000;
  if(k==1)wide=39'sh3fffffffff;
  if(k==2)wide=-1;
  reference=wide;reference=reference/131072;
  if($signed(dut.scale(wide))!==reference)$fatal(1,"scale v%0d",wide);
  count=count+1;
 end
 $display("PASS reverb rounding:%0d comparisons,signed20 subrange of signed24 shifts0..10,signed39 scaling random/rails",count);$finish;
end
endmodule
