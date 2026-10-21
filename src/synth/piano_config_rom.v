// Exact hybrid ROM with shared bit columns. Logic and RAM read in parallel
// on the original state-1 edge, with identical reset and enable behavior.
module piano_config_rom #(parameter ENGINE=0)(
    input clk,input rst,input en,input [5:0] addr,output [207:0] q
);
    `include "src/synth/piano_config_blocks.vh"
endmodule
