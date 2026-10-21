`timescale 1ns/1ps
module tb_config_lanes;
 GSR GSR(.GSRI(1'b1));
 reg clk=0,rst=0,en=0;reg [5:0] addr=0;always #5 clk=~clk;
 wire [1455:0] q;reg [207:0] expected[0:335],held[0:6];integer i,k,checks=0;
 config_bank dut(clk,rst,en,addr,q);
 task compare;
 begin
  @(posedge clk);
  for(k=0;k<7;k=k+1)if(rst)held[k]=0;else if(en)held[k]=expected[k*48+addr];
  #1;for(k=0;k<7;k=k+1)begin
   if(q[k*208 +: 208]!==held[k])$fatal(1,"config lanes mismatch engine=%0d address=%0d reset=%b enable=%b",k,addr,rst,en);
   checks=checks+1;
  end
  @(negedge clk);
 end endtask
 initial begin
$readmemh("rom/piano_00.hex",expected,0,15);
$readmemh("rom/piano_01.hex",expected,16,31);
$readmemh("rom/piano_02.hex",expected,32,47);
$readmemh("rom/piano_03.hex",expected,48,63);
$readmemh("rom/piano_04.hex",expected,64,79);
$readmemh("rom/piano_05.hex",expected,80,95);
$readmemh("rom/piano_06.hex",expected,96,111);
$readmemh("rom/piano_07.hex",expected,112,127);
$readmemh("rom/piano_08.hex",expected,128,143);
$readmemh("rom/piano_09.hex",expected,144,159);
$readmemh("rom/piano_10.hex",expected,160,175);
$readmemh("rom/piano_11.hex",expected,176,191);
$readmemh("rom/piano_12.hex",expected,192,207);
$readmemh("rom/piano_13.hex",expected,208,223);
$readmemh("rom/piano_14.hex",expected,224,239);
$readmemh("rom/piano_15.hex",expected,240,255);
$readmemh("rom/piano_16.hex",expected,256,271);
$readmemh("rom/piano_17.hex",expected,272,287);
$readmemh("rom/piano_18.hex",expected,288,303);
$readmemh("rom/piano_19.hex",expected,304,319);
$readmemh("rom/piano_20.hex",expected,320,335);
 @(negedge clk);rst=1;en=0;compare;rst=0;
 for(i=0;i<48;i=i+1)begin addr=i;en=1;compare;en=0;addr=47-i;compare;compare;end
 for(i=0;i<192;i=i+1)begin
  addr=(i*13+7)%48;en=1;compare;
  if(i%17==0)begin rst=1;en=0;compare;rst=0;en=1;compare;end
 end
 $display("PASS split config ROM: all 336 original 208-bit records, %0d comparisons, one-cycle output, enable hold, reset priority",checks);$finish;
 end
endmodule
