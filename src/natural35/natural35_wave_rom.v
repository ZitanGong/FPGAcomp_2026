// Piano/pluck samples use their physical models, never wavetable banks 2/3.
// Keep the ORIGINAL sine/organ samples and read latency, drop unused banks.
module natural35_wave_rom #(parameter FILE="rom/timbres4.hex",AW=12,COMPACT=1)(input clk,en,input[AW-1:0]addr,output signed[15:0]q_attack,q_body);
reg[15:0]mem[0:1023] /* synthesis syn_romstyle="block_rom" */;
reg[15:0]data;reg negative;
wire[8:0]reflected=addr[9]?(9'd0-addr[8:0]):addr[8:0];
initial $readmemh("rom/natural35_body.hex",mem);
always @(posedge clk)if(en)begin data<=mem[{addr[10],reflected}];negative<=addr[9];end
assign q_attack=16'sd0;
assign q_body=negative?-$signed(data):$signed(data);
endmodule
