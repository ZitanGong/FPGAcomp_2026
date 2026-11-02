// IMA differential encoder. The recording tap never feeds the instrument DAC.
// One code in eight clocks; no multiplier and no combinational subtract chain.
module ima_record_encoder(input clk,rst,input valid,input signed[15:0]sample,
 output reg[3:0]code,output reg code_valid,output busy);
 reg[15:0]steps[0:127] /* synthesis syn_romstyle="distributed_rom" */;
 initial $readmemh("rom/ima_steps.hex",steps);
 reg[3:0]state,bits;
 reg signed[15:0]predictor;
 reg[6:0]index;
 reg[15:0]step;
 reg signed[16:0]difference;
 reg[16:0]magnitude,delta;
 reg signed[17:0]next_predictor;
 reg signed[8:0]next_index;
 assign busy=state!=0;
 always @(posedge clk)begin
  code_valid<=0;
  if(rst)begin state<=0;predictor<=0;index<=0;code<=0;bits<=0;step<=7;difference<=0;magnitude<=0;delta<=0;next_predictor<=0;next_index<=0;end
  else case(state)
   0:if(valid)begin difference<=$signed({sample[15],sample})-$signed({predictor[15],predictor});step<=steps[index];state<=1;end
   1:begin bits<={difference[16],3'd0};magnitude<=difference[16]?-difference:difference;delta<=step>>3;state<=2;end
   2:begin if(magnitude>=step)begin bits[2]<=1;magnitude<=magnitude-step;delta<=delta+step;end state<=3;end
   3:begin if(magnitude>=(step>>1))begin bits[1]<=1;magnitude<=magnitude-(step>>1);delta<=delta+(step>>1);end state<=4;end
   4:begin if(magnitude>=(step>>2))begin bits[0]<=1;delta<=delta+(step>>2);end state<=5;end
   5:begin
    next_predictor<=$signed({{2{predictor[15]}},predictor})+(bits[3]?-$signed({1'b0,delta}):$signed({1'b0,delta}));
    case(bits[2:0])4:next_index<=$signed({2'd0,index})+2;5:next_index<=$signed({2'd0,index})+4;
     6:next_index<=$signed({2'd0,index})+6;7:next_index<=$signed({2'd0,index})+8;default:next_index<=$signed({2'd0,index})-1;endcase
    state<=6;
   end
   6:begin predictor<=next_predictor>32767?16'sd32767:next_predictor< -32768?-16'sd32768:next_predictor[15:0];
    index<=next_index<0?0:next_index>88?88:next_index[6:0];code<=bits;code_valid<=1;state<=0;end
   default:state<=0;
  endcase
 end
endmodule
