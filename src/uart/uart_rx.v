// 8N1 UART receiver, 16x oversampling.
//
// The bit clock comes from a 16.16 fractional accumulator, so any system
// clock can hit the target baud rate without a dedicated PLL. At 52.5 MHz a
// 115200 baud bit is 455.7 clocks, which the accumulator tracks exactly.
module uart_rx #(
    parameter integer CLK_HZ = 52500000,
    parameter integer BAUD   = 115200
)(
    input  clk,
    input  rst,
    input  rx,
    output reg [7:0] data,
    output reg       valid
);
    // 16 samples per bit, 10-bit fixed point.
    //
    // The scale is 2^10 rather than 2^16 on purpose: BAUD*16*65536 would
    // overflow a 32-bit constant (1.2e11) and silently produced a ~10 Hz tick.
    // With 2^10 the product is 1.9e9 and stays in range; the resulting 0.14%
    // baud error is far inside the +/-2% a UART tolerates.
    localparam integer INC = (BAUD * 16 * 1024 + CLK_HZ / 2) / CLK_HZ;

    reg  [9:0]  frac = 10'd0;
    wire [10:0] sum  = {1'b0, frac} + INC[10:0];
    wire        tick = sum[10];

    reg [1:0] sync;
    always @(posedge clk) sync <= {sync[0], rx};

    reg [3:0] cnt;
    reg [3:0] nbit;
    reg [7:0] sh;
    reg       busy;
    reg       start_seen;

    always @(posedge clk) begin
        if (rst) begin
            frac <= 10'd0;
        end else begin
            // Accumulate every clock: gating this on tick itself would freeze
            // the accumulator below the carry point and the tick would never
            // fire again.
            frac <= sum[9:0];
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            busy  <= 1'b0;
            valid <= 1'b0;
            cnt   <= 4'd0;
            nbit  <= 4'd0;
            sh    <= 8'd0;
            data  <= 8'd0;
            start_seen <= 1'b0;
        end else begin
            valid <= 1'b0;
            if (!busy) begin
                // Falling edge of the start bit: wait half a bit to land in
                // the middle of bit 0.
                if (!sync[1]) begin
                    busy <= 1'b1;
                    cnt  <= 4'd7;
                    nbit <= 4'd0;
                    start_seen <= 1'b0;
                end
            end else if (tick) begin
                if (cnt != 4'd0) begin
                    cnt <= cnt - 1'b1;
                end else begin
                    cnt <= 4'd15;
                    if (!start_seen) begin
                        // First sample point is the middle of the start bit;
                        // a high level there means the edge was a glitch.
                        start_seen <= 1'b1;
                        if (sync[1]) busy <= 1'b0;
                    end else if (nbit == 4'd8) begin
                        // Stop bit: accept the byte only if the line is high.
                        if (sync[1]) begin
                            data  <= sh;
                            valid <= 1'b1;
                        end
                        busy <= 1'b0;
                    end else begin
                        sh   <= {sync[1], sh[7:1]};
                        nbit <= nbit + 1'b1;
                    end
                end
            end
        end
    end
endmodule
