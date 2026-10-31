`timescale 1ns/1ps
module tb_note_tuning;
reg clk=0;always #5 clk=~clk;reg rst=1,we=0,ce=0;
reg[5:0]index=14,read_index=14;reg signed[15:0]cents=0,bend=0;
reg[1:0]action=0;
wire signed[15:0]read_cents;wire[314:0]offsets;wire[1215:0]tuned;wire busy;
wire[15:0]revision;
natural35_note_tuning cfg(.clk(clk),.rst(rst),.we(we),.index(index),.cents(cents),.read_index(read_index),.read_cents(read_cents),.offsets(offsets),.ui_index(6'd14),.ui_cents(),.snapshot_action(action),.revision(revision));
natural38_tuning_bank bank(clk,rst,ce,bend,tuned,busy,offsets,revision);
reg[31:0]notes[0:34];reg[31:0]extra[0:2];integer i;reg signed[63:0]expected;
reg[1215:0]previous_bank,expected_bank;integer cycle;
task write_note(input integer n,c);begin @(negedge clk);index=n;cents=c;we=1;@(negedge clk);we=0;repeat(4)@(negedge clk);end endtask
task commit;begin repeat(512)@(negedge clk);ce=1;@(negedge clk);ce=0;repeat(4)@(negedge clk);end endtask
initial begin
 $readmemh("rom/natural35_fcw.hex",notes);$readmemh("rom/natural35_extra_fcw.hex",extra);repeat(4)@(negedge clk);rst=0;
 write_note(14,200);commit();
 if(read_cents!=200 || $signed(offsets[14*9+:9])!=200)$fatal(1,"cents lookup");
 for(i=0;i<35;i=i+1)begin
  expected=notes[i];if(i==14)expected=expected+((expected*4013)>>>15);
  if(tuned[i*32+:32]!==expected[31:0])$fatal(1,"independent note %d",i);
 end
 bend=-3575;commit();
 for(i=0;i<35;i=i+1)begin
  expected=notes[i];expected=expected+((expected*(-3575))>>>15);
  if(i==14)expected=expected+((expected*4013)>>>15);
  if(tuned[i*32+:32]!==expected[31:0])$fatal(1,"composed ratio %d",i);
 end
 // Change an already-scanned note, then another note, while a bank is being
 // calculated. Even frequent sample boundaries must never expose a mixed bank.
 previous_bank=tuned;expected_bank=tuned;
 write_note(2,100);repeat(40)@(negedge clk);write_note(2,-100);write_note(30,100);
 for(i=0;i<35;i=i+1)begin
  expected=notes[i];expected=expected+((expected*(-3575))>>>15);
  if(i==14)expected=expected+((expected*4013)>>>15);
  if(i==2)expected=expected+((expected*(-1839))>>>15);
  if(i==30)expected=expected+((expected*1948)>>>15);
  expected_bank[i*32+:32]=expected[31:0];
 end
 for(cycle=0;cycle<600;cycle=cycle+1)begin
  @(negedge clk);ce=(cycle%16)==0;
  if(tuned!==previous_bank && tuned!==expected_bank)$fatal(1,"partially updated tuning bank");
 end
 ce=0;if(tuned!==expected_bank || busy)$fatal(1,"tuning revision failed to converge");
 write_note(14,201);if(read_cents!=200)$fatal(1,"invalid cents accepted");
 write_note(35,-200);if(read_cents!=200)$fatal(1,"invalid note accepted");
 write_note(14,-200);commit();if(read_cents!=-200)$fatal(1,"negative cents");
 @(negedge clk);action=1;@(negedge clk);action=0;
 write_note(14,123);@(negedge clk);action=2;@(negedge clk);action=0;repeat(3)@(negedge clk);
 if(read_cents!=-200 || $signed(offsets[14*9+:9])!=-200)$fatal(1,"tuning snapshot");
 action=3;@(negedge clk);action=0;repeat(3)@(negedge clk);if(read_cents!=0 || offsets!=0)$fatal(1,"default tuning reset");
 // Reset with stale pending entries, both mid-scan and while waiting to
 // publish. Frequent CE after reset must never publish a partial old bank.
 for(cycle=0;cycle<2;cycle=cycle+1)begin
  bend=4013;ce=0;repeat(512)@(negedge clk);
  if(cycle==0)begin bend=-3575;repeat(100)@(negedge clk);end
  rst=1;@(negedge clk);rst=0;bend=0;ce=1;
  for(i=0;i<38;i=i+1)expected_bank[i*32+:32]=(i<35)?notes[i]:extra[i-35];
  repeat(300)begin @(negedge clk);if(tuned!==expected_bank)$fatal(1,"reset exposed stale pending bank");end
  if(busy)$fatal(1,"post-reset tuning failed to converge");
  ce=0;
 end
 $display("PASS note tuning: selected key, signed limits, composed ratio, coherent revisions and reset during pending scans");$finish;
end
endmodule
