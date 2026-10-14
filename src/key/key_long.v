// Debounced key with short-press and long-press outputs.
//
// level      : debounced pressed state (1 = pressed)
// press      : one-clock pulse when the key is released before LONG_MS
//              (short press is reported on release so a hold can be told apart)
// long_press : one-clock pulse the moment the hold reaches LONG_MS
module key_long #(
    parameter integer CLK_HZ = 52500000,
    parameter integer DEBOUNCE_MS = 10,
    parameter integer LONG_MS = 1000,
    parameter integer ACTIVE_LOW = 1
)(
    input clk, input rst, input key_n,
    output reg level,
    output reg press,
    output reg long_press
);
    localparam integer DBN  = (CLK_HZ/1000)*DEBOUNCE_MS;
    localparam integer LONGN = (CLK_HZ/1000)*LONG_MS;

    wire raw = ACTIVE_LOW ? ~key_n : key_n;
    reg [2:0] sync;
    reg [23:0] dcount;
    reg [26:0] hold;

    always @(posedge clk) begin
        if(rst) begin
            sync<=3'b000; dcount<=24'd0; level<=1'b0;
            hold<=27'd0; press<=1'b0; long_press<=1'b0;
        end else begin
            sync <= {sync[1:0], raw};
            press<=1'b0; long_press<=1'b0;

            if(sync[2]==level) dcount<=24'd0;
            else if(dcount>=DBN[23:0]) begin level<=sync[2]; dcount<=24'd0; end
            else dcount<=dcount+1'b1;

            if(level) begin
                if(hold<LONGN[26:0]) begin
                    hold<=hold+1'b1;
                    if(hold+1'b1>=LONGN[26:0]) long_press<=1'b1;
                end
            end else begin
                if(hold!=27'd0) press<=1'b1;   // released before the long threshold
                hold<=27'd0;
            end
        end
    end
endmodule
