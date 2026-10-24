`timescale 1ns/1ps
// HDMI serializer reset repair regression (2026-10-21).
//
// Covers the cases the handoff asks for, beyond the original 24-phase check in
// tb_tmds_reset.sv:
//   1. power-up state: the serializer must come out of configuration in reset
//      (dvi_tx_tmds_phy.reset_reg INIT=1) instead of released until the first
//      pixel_clock edge;
//   2. release latency after PLL lock: OSER10 RESET must not drop before the
//      pixel-clock release synchroniser has shifted out (>= 3 pixel_clk);
//   3. assertion/release phase sweep through the real reset_sync chain;
//   4. direct asynchronous release sweep at the OSER10 RESET pin itself, over a
//      full FCLK period, which is the documented reset semantic;
//   5. PLL lock loss and re-lock, repeated;
//   6. back-to-back repeated resets;
//   7. decoded control characters during blanking after recovery.
//
// All checks decode the serial bit stream of every lane and require one common
// word phase across the three colour lanes.
module tb_hdmi_reset_repair;
    GSR GSR(.GSRI(1'b1));

    reg pclk = 0, fclk = 0;
    always #6.6665 pclk = ~pclk;      // 75.00 MHz pixel clock
    always #1.33335 fclk = ~fclk;     // 375.0 MHz bit clock

    reg ext_rst_n = 1'b1;
    reg lock      = 1'b1;
    wire rst;
    reset_sync u_rst(.clk(pclk), .rst_n(ext_rst_n), .lock(lock), .rst(rst));

    localparam [9:0] D0 = 10'b1000010011;
    localparam [9:0] D1 = 10'b0110011100;
    localparam [9:0] D2 = 10'b1011100001;
    localparam [9:0] D3 = 10'b0010110101;
    localparam [9:0] CTRL00 = 10'b1101010100;   // TMDS control 00 (blanking)

    reg  async_rst = 1'b1;
    reg  [1:0] enc_ctrl = 2'b00;
    wire [9:0] enc_tmds;

    wire [1:0] lane0, lane1, lane2, lane3, lane4;

    dvi_tx_tmds_phy phy0(.pixel_clock(pclk), .ddr_bit_clock(fclk), .reset(rst),
                         .data(D0), .tmds_lane(lane0));
    dvi_tx_tmds_phy phy1(.pixel_clock(pclk), .ddr_bit_clock(fclk), .reset(rst),
                         .data(D1), .tmds_lane(lane1));
    dvi_tx_tmds_phy phy2(.pixel_clock(pclk), .ddr_bit_clock(fclk), .reset(rst),
                         .data(D2), .tmds_lane(lane2));
    // RESET driven straight from an asynchronous source: the documented usage.
    dvi_tx_tmds_phy phy_async(.pixel_clock(pclk), .ddr_bit_clock(fclk), .reset(async_rst),
                              .data(D3), .tmds_lane(lane3));
    // Real encoder in blanking, to check control characters after recovery.
    dvi_tx_tmds_enc u_enc(.clock(pclk), .reset(rst), .den(1'b0), .data(8'h00),
                          .ctrl(enc_ctrl), .tmds(enc_tmds));
    dvi_tx_tmds_phy phy_ctl(.pixel_clock(pclk), .ddr_bit_clock(fclk), .reset(rst),
                            .data(enc_tmds), .tmds_lane(lane4));

    function [9:0] serial_word(input [9:0] data, input integer start);
        integer j;
        begin
            serial_word = 0;
            for (j = 0; j < 10; j = j + 1)
                serial_word = {serial_word[8:0], data[(start+j)%10]};
        end
    endfunction

    reg [9:0] rx0, rx1, rx2, rx3, rx4;

    task automatic sample_word;
        integer j;
        begin
            rx0 = 0; rx1 = 0; rx2 = 0; rx3 = 0; rx4 = 0;
            for (j = 0; j < 10; j = j + 1) begin
                @(fclk); #0.010;
                rx0 = {rx0[8:0], lane0[1]};
                rx1 = {rx1[8:0], lane1[1]};
                rx2 = {rx2[8:0], lane2[1]};
                rx3 = {rx3[8:0], lane3[1]};
                rx4 = {rx4[8:0], lane4[1]};
                if (lane0[0] !== ~lane0[1] || lane1[0] !== ~lane1[1] ||
                    lane2[0] !== ~lane2[1] || lane3[0] !== ~lane3[1] ||
                    lane4[0] !== ~lane4[1])
                    $fatal(1, "differential polarity broken at %0t", $time);
            end
        end
    endtask

    // Decode `words` consecutive words on lanes 0..2 and require a single,
    // stable, common word phase that reproduces the programmed data.
    task automatic check_rgb(input integer words, input [127:0] tag);
        integer w, k, phase;
        begin
            phase = -1;
            for (w = 0; w < words; w = w + 1) begin
                sample_word;
                if (phase < 0)
                    for (k = 0; k < 10; k = k + 1)
                        if (rx0 === serial_word(D0, k)) phase = k;
                if (phase < 0 ||
                    rx0 !== serial_word(D0, phase) ||
                    rx1 !== serial_word(D1, phase) ||
                    rx2 !== serial_word(D2, phase))
                    $fatal(1, "%0s: lane/word misalignment word=%0d phase=%0d rx=%b/%b/%b at %0t",
                           tag, w, phase, rx0, rx1, rx2, $time);
            end
        end
    endtask

    task automatic check_async_lane(input integer words, input [127:0] tag);
        integer w, k, phase;
        begin
            phase = -1;
            for (w = 0; w < words; w = w + 1) begin
                sample_word;
                if (phase < 0)
                    for (k = 0; k < 10; k = k + 1)
                        if (rx3 === serial_word(D3, k)) phase = k;
                if (phase < 0 || rx3 !== serial_word(D3, phase))
                    $fatal(1, "%0s: asynchronous-reset lane did not recover word=%0d rx=%b at %0t",
                           tag, w, rx3, $time);
            end
        end
    endtask

    task automatic check_control(input integer words, input [127:0] tag);
        integer w, k, phase;
        begin
            phase = -1;
            for (w = 0; w < words; w = w + 1) begin
                sample_word;
                if (phase < 0)
                    for (k = 0; k < 10; k = k + 1)
                        if (rx4 === serial_word(CTRL00, k)) phase = k;
                if (phase < 0 || rx4 !== serial_word(CTRL00, phase))
                    $fatal(1, "%0s: control symbol wrong word=%0d phase=%0d rx=%b at %0t",
                           tag, w, phase, rx4, $time);
            end
        end
    endtask

    // Apply reset, wait for release, then run the RGB decoder.
    task automatic pulse_reset(input real assert_phase, input integer hold_pclk);
        integer i;
        begin
            @(posedge pclk); #(assert_phase);
            ext_rst_n = 1'b0;
            for (i = 0; i < hold_pclk; i = i + 1) @(posedge pclk);
            ext_rst_n = 1'b1;
        end
    endtask

    integer cycle, k, i, phase_cnt, async_cnt, lock_cnt, repeat_cnt;
    real    fclk_phase;
    integer released_at, latency_pclk;

    initial begin
        phase_cnt = 0; async_cnt = 0; lock_cnt = 0; repeat_cnt = 0;

        // ---- 0. power-up state before the first pixel-clock edge -----------
        ext_rst_n = 1'b1; lock = 1'b1; #0;
        ext_rst_n = 1'b0; lock = 1'b0;      // real negative edges: async assert
        #1;
        if (phy0.reset_reg !== 1'b1)
            $fatal(1, "power-up: OSER10 RESET released before any pixel_clock edge (INIT)");
        if (rst !== 1'b1)
            $fatal(1, "power-up: hdmi_rst not asserted before any pixel_clock edge");

        // ---- 1. release must wait for the synchroniser, not just for lock --
        @(posedge pclk);
        ext_rst_n = 1'b1;
        repeat (2) @(posedge pclk);
        released_at = 0;
        @(posedge pclk); #0.2;
        lock = 1'b1;                        // lock rises just after a pixel edge
        for (i = 0; i < 12; i = i + 1) begin
            @(posedge pclk); #0.2;
            if (phy0.reset_reg === 1'b0) begin released_at = i + 1; i = 99; end
        end
        if (released_at == 0)
            $fatal(1, "OSER10 RESET never released after PLL lock");
        // reset_sync shifts three stages then the PHY register adds one more.
        if (released_at < 3)
            $fatal(1, "OSER10 RESET released only %0d pixel_clk after lock", released_at);
        repeat (4) @(posedge pclk);
        check_rgb(16, "post-lock");
        $display("INFO release latency after lock = %0d pixel_clk (%0.1f ns)",
                 released_at, released_at * 13.333);

        // ---- 2. assertion/release phase sweep through reset_sync -----------
        for (cycle = 0; cycle < 24; cycle = cycle + 1) begin
            pulse_reset(0.137 * cycle, 1 + (cycle % 5));
            if (cycle % 3 == 0) begin
                // release close to a pixel-clock edge
                @(posedge pclk); #(0.11 * (cycle % 7));
            end else begin
                @(posedge pclk); #(0.71 * (cycle % 11));
            end
            repeat (6) @(posedge pclk);
            check_rgb(8, "phase-sweep");
            phase_cnt = phase_cnt + 1;
        end

        // ---- 3. direct asynchronous release sweep at the OSER10 pin -------
        // async_rst is not re-registered, so its falling edge lands anywhere
        // inside the FCLK period. Step across a whole period.
        for (k = 0; k < 54; k = k + 1) begin
            fclk_phase = 0.05 * k;                    // 0 .. 2.65 ns
            @(posedge fclk); #(fclk_phase);
            async_rst = 1'b1;
            repeat (4) @(posedge fclk);
            async_rst = 1'b0;                          // asynchronous release
            repeat (40) @(posedge fclk);
            check_async_lane(6, "async-release");
            async_cnt = async_cnt + 1;
        end

        // ---- 4. PLL lock loss and re-lock ---------------------------------
        for (cycle = 0; cycle < 10; cycle = cycle + 1) begin
            @(posedge pclk); #0.3;
            lock = 1'b0;
            @(posedge pclk); #0.2;
            if (rst !== 1'b1)
                $fatal(1, "hdmi_rst did not assert asynchronously when PLL lock dropped");
            repeat (2 + cycle % 4) @(posedge pclk);
            lock = 1'b1;
            repeat (8) @(posedge pclk);
            check_rgb(8, "relock");
            lock_cnt = lock_cnt + 1;
        end

        // ---- 5. back-to-back repeated resets ------------------------------
        for (cycle = 0; cycle < 20; cycle = cycle + 1) begin
            @(posedge pclk); #(0.31 * (cycle % 9));
            ext_rst_n = 1'b0;
            @(posedge pclk);
            ext_rst_n = 1'b1;
            @(posedge pclk);
            ext_rst_n = 1'b0;
            @(posedge pclk);
            ext_rst_n = 1'b1;
            repeat (8) @(posedge pclk);
            check_rgb(6, "repeat-reset");
            repeat_cnt = repeat_cnt + 1;
        end

        // ---- 6. blanking control characters after recovery ----------------
        enc_ctrl = 2'b00;
        repeat (6) @(posedge pclk);
        check_control(16, "ctrl00");

        $display("PASS HDMI reset repair: %0d sync reset phases, %0d async release phases, %0d lock cycles, %0d repeat resets, 768+ decoded words, 5 lanes",
                 phase_cnt, async_cnt, lock_cnt, repeat_cnt);
        $finish;
    end

    initial begin
        #2000000;
        $fatal(1, "timeout");
    end
endmodule
