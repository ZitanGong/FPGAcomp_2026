module natural35_config_rom #(parameter ENGINE=0)(input clk,rst,en,input[5:0]addr,output[207:0]q);
`include "src/natural35/natural35_config_blocks.vh"
endmodule
