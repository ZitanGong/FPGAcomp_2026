// 8N1 UART transmitter, one byte per start pulse, 16x oversampled bit clock.
module uart_tx #(
    parameter integer CLK_HZ = 52500000,
    parameter integer BAUD   = 115200
)(
    input  clk,
    input  rst,
    input  [7:0] data,
    input  start,
    output reg tx,
    output reg busy
);
    // See uart_rx.v: 2^10 scaling keeps the constant inside 32 bits.
    localparam integer INC = (BAUD * 16 * 1024 + CLK_HZ / 2) / CLK_HZ;

    reg  [9:0]  frac = 10'd0;
    wire [10:0] sum  = {1'b0, frac} + INC[10:0];
    wire        tick = sum[10];

    reg [3:0] cnt;
    reg [3:0] nbit;
    reg [7:0] sh;
    reg       stopping;

    always @(posedge clk) begin
        if (rst) begin
            frac <= 10'd0;
        end else begin
            // Accumulate every clock, not only on tick (see uart_rx.v).
            frac <= sum[9:0];
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            tx   <= 1'b1;
            busy <= 1'b0;
            cnt  <= 4'd0;
            nbit <= 4'd0;
            sh   <= 8'd0;
            stopping <= 1'b0;
        end else if (!busy) begin
            if (start) begin
                busy <= 1'b1;
                sh   <= data;
                nbit <= 4'd0;
                cnt  <= 4'd15;
                tx   <= 1'b0;             // start bit
                stopping <= 1'b0;
            end
        end else if (tick && cnt == 4'd0) begin
            cnt <= 4'd15;
            if (stopping) begin
                // The stop bit has now been on the wire for a full bit time.
                busy <= 1'b0;
            end else if (nbit == 4'd8) begin
                // Begin the stop bit and hold it for one whole bit period;
                // releasing busy immediately would let the next start bit
                // start a few clocks later and the receiver would lose frame
                // synchronisation.
                tx <= 1'b1;
                stopping <= 1'b1;
            end else begin
                tx   <= sh[0];
                sh   <= {1'b0, sh[7:1]};
                nbit <= nbit + 1'b1;
            end
        end else if (tick) begin
            cnt <= cnt - 1'b1;
        end
    end
endmodule
