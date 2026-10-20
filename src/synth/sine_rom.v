// Four 1024-sample timbres. Each word packs attack in the low half and body
// in the high half, read together through one address port per voice.
module sine_rom #(parameter FILE = "rom/timbres4.hex", parameter AW=12, parameter COMPACT=0)(
    input clk, input en, input [AW-1:0] addr,
    output signed [15:0] q_attack,
    output signed [15:0] q_body
);
    generate if(COMPACT && FILE=="rom/timbres4.hex" && AW==12)begin: folded
        // Exact odd reflection of the ORIGINAL waveform, not a new timbre.
        // Generator refuses tables whose 4096 words cannot all be restored.
        reg [31:0] mem[0:2047] /* synthesis syn_romstyle="block_rom" */;
        reg [31:0] data;
        reg negative;
        wire [8:0] reflected=addr[9] ? (9'd0-addr[8:0]) : addr[8:0];
        initial $readmemh("rom/timbres4_half.hex",mem);
        always @(posedge clk)if(en)begin
            data<=mem[{addr[11:10],reflected}];negative<=addr[9];
        end
        assign q_attack=negative ? -$signed(data[15:0]) : $signed(data[15:0]);
        assign q_body=negative ? -$signed(data[31:16]) : $signed(data[31:16]);
    end else begin: full_table
    reg [31:0] mem [0:(1<<AW)-1] /* synthesis syn_romstyle="block_rom" */;
    reg signed [15:0] attack,body;
    initial $readmemh(FILE,mem);
    always @(posedge clk) if (en) begin
        attack <= mem[addr][15:0];
        body <= mem[addr][31:16];
    end
    assign q_attack=attack;assign q_body=body;
    end endgenerate
endmodule
