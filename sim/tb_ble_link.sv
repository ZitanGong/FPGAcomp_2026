// 蓝牙链路层自测：收帧解析 + CRC 校验 + 命令分发 + 上行遥测组帧。
// 运行：iverilog -g2012 -o tb_ble_link.vvp sim/tb_ble_link.sv src/uart/*.v
`timescale 1ns/1ps

module tb_ble_link;
    localparam real BIT_NS = 8680.55;      // 1 / 115200 s
    localparam real CLK_HALF = 9.524;      // 52.5 MHz

    reg clk = 0, rst = 1;
    reg rx_line = 1;

    wire        uart_tx_o;
    wire        set_timbre, set_volume, cmd_play, cmd_pause, cmd_stop, set_song;
    wire [1:0]  timbre_val;
    wire [2:0]  volume_val;
    wire        song_val;
    wire [7:0]  dbg_cmd;
    wire [15:0] dbg_bad_frames;

    reg [1:0]  stat_timbre = 2'd0;
    reg [2:0]  stat_volume = 3'd5;
    reg        stat_auto = 1'b0, stat_paused = 1'b0, stat_song = 1'b0;
    reg [20:0] stat_keys = 21'd0;
    reg [19:0] stat_elapsed = 20'd0;

    integer errors = 0;

    // 频谱快照打桩。真板上这段在 HDMI 像素时钟域（src/uart/spec_snapshot.v），
    // 仿真里两个域同频即可，重点是验证握手和 0x84 帧的内容。
    wire [4:0]  spec_idx;
    wire        spec_req, spec_ack;
    wire [7:0]  spec_data;
    reg  [167:0] lv = 168'd0;
    reg  [4:0]  sidx_s1, sidx_s2;
    reg         sreq_s1, sreq_s2, sreq_s3;
    reg  [7:0]  sdata_r;
    reg         sack_r;
    wire [8:0]  sbase = sidx_s2 * 9'd8;
    always @(posedge clk) begin
        sidx_s1 <= spec_idx;
        sidx_s2 <= sidx_s1;
        sreq_s1 <= spec_req;
        sreq_s2 <= sreq_s1;
        sreq_s3 <= sreq_s2;
        sdata_r <= lv[sbase[7:0] +: 8];
        sack_r  <= sreq_s3;
    end
    assign spec_data = sdata_r;
    assign spec_ack  = sack_r;

    // 周期帧率压到 1 Hz：测试期间不会有背景频谱帧干扰，需要时用 0x42 主动要一帧。
    ble_link #(.CLK_HZ(52500000), .BAUD(115200), .SPEC_HZ(1)) dut(
        .clk(clk), .rst(rst), .uart_rx_i(rx_line), .uart_tx_o(uart_tx_o),
        .set_timbre(set_timbre), .timbre_val(timbre_val),
        .set_volume(set_volume), .volume_val(volume_val),
        .cmd_play(cmd_play), .cmd_pause(cmd_pause), .cmd_stop(cmd_stop),
        .set_song(set_song), .song_val(song_val),
        .stat_timbre(stat_timbre), .stat_volume(stat_volume),
        .stat_auto(stat_auto), .stat_paused(stat_paused), .stat_song(stat_song),
        .stat_keys(stat_keys), .stat_elapsed(stat_elapsed),
        .spec_idx(spec_idx), .spec_req(spec_req),
        .spec_ack(spec_ack), .spec_data(spec_data),
        .dbg_cmd(dbg_cmd), .dbg_bad_frames(dbg_bad_frames)
    );

    always #(CLK_HALF) clk = ~clk;

    reg [7:0] payload[0:15];

    // ------------------------------------------------------------ CRC8
    // CRC covers CMD, LEN and every data byte, exactly like ble_link.v.
    function [7:0] crc8;
        input [7:0] cmd;
        input integer len;
        integer i, k;
        reg [7:0] c, d;
        begin
            c = 8'h00;
            for (k = -2; k < len; k = k + 1) begin
                if      (k == -2) d = cmd;
                else if (k == -1) d = len[7:0];
                else              d = payload[k];
                c = c ^ d;
                for (i = 0; i < 8; i = i + 1)
                    c = c[7] ? ((c << 1) ^ 8'h07) : (c << 1);
            end
            crc8 = c;
        end
    endfunction

    task send_byte(input [7:0] b);
        integer i;
        begin
            rx_line = 1'b0; #(BIT_NS);
            for (i = 0; i < 8; i = i + 1) begin
                rx_line = b[i]; #(BIT_NS);
            end
            rx_line = 1'b1; #(BIT_NS);
        end
    endtask

    task send_frame(input [7:0] cmd, input integer len);
        integer i;
        begin
            send_byte(8'hA5);
            send_byte(cmd);
            send_byte(len[7:0]);
            for (i = 0; i < len; i = i + 1) send_byte(payload[i]);
            send_byte(crc8(cmd, len));
        end
    endtask

    reg [7:0] got[0:31];
    integer   got_n;

    // 等一帧下行：必须见到 A5 头，并且校验正确。
    // 收一帧指定命令号的上行帧；中间的心跳帧会被跳过。
    task recv_frame(input [7:0] want, output [7:0] cmd, output integer len);
        integer i, tries, k, m, n, wait_cycles;
        reg tmo, hit;
        reg [7:0] b, c;
        begin
            cmd = 8'hFF;
            hit = 1'b0;
            for (tries = 0; tries < 6 && !hit; tries = tries + 1) begin
                got_n = 0;
                // 读满一帧：A5 CMD LEN .. DATA .. CRC
                for (i = 0; i < 26 && !hit; i = i + 1) begin
                    tmo = 1'b0;
                    wait_cycles=0;
                    while(uart_tx_o && wait_cycles<184000) begin
                        @(posedge clk); wait_cycles=wait_cycles+1;
                    end
                    tmo=wait_cycles==184000;
                    if (tmo) begin
                        $display("FAIL: recv timeout waiting %02h", want);
                        errors = errors + 1;
                        i = 26;
                    end else begin
                        b = 8'h00;
                        #(BIT_NS * 1.5);
                        for (k = 0; k < 8; k = k + 1) begin
                            b[k] = uart_tx_o; #(BIT_NS);
                        end
                        got[got_n] = b; got_n = got_n + 1;
                        if (got_n == 1 && b != 8'hA5) begin
                            $display("FAIL: frame header %02h", b);
                            errors = errors + 1; i = 26;
                        end else if (got_n == 3) begin
                            len = b;
                        end else if (got_n > 3 && got_n == len + 4) begin
                            c = 8'h00;
                            for (m = 1; m < got_n - 1; m = m + 1) begin
                                c = c ^ got[m];
                                for (n = 0; n < 8; n = n + 1)
                                    c = c[7] ? ((c << 1) ^ 8'h07) : (c << 1);
                            end
                            if (c != got[got_n-1]) begin
                                $display("FAIL: rx frame crc calc=%02h sent=%02h", c, got[got_n-1]);
                                errors = errors + 1;
                            end
                            if (got[1] == want) begin
                                cmd = got[1];
                                hit = 1'b1;
                            end
                            i = 26;
                        end
                    end
                end
            end
        end
    endtask
    task chk(input cond, input [255:0] msg);
        begin
            if (!cond) begin
                $display("FAIL: %0s", msg);
                errors = errors + 1;
            end
        end
    endtask

    reg [7:0]  rcmd;
    integer    rlen;
    reg [15:0] bad_before;
    integer    n;
    // 命令是单拍脉冲，用“曾经拉高”的方式记录，避免采样时机错过。
    reg cmd_play_done = 0, cmd_pause_done = 0, cmd_stop_done = 0;

    initial begin
        #(60_000_000); $fatal(1,"simulation timeout");
    end
    initial begin
        payload[0] = 8'h00;
        #(CLK_HALF * 20);
        rst = 0;
        #(CLK_HALF * 20);

        // 1) PING -> PONG（顺带验证发帧引擎和 CRC）
        payload[0] = 8'h00;
        fork
            recv_frame(8'hC0, rcmd, rlen);
            send_frame(8'h40, 0);
        join
        chk(rcmd == 8'hC0, "no PONG for PING");
        chk(got[3] == 8'h01 && got[6] == 8'h57, "PONG payload wrong");

        // 2) 音色 / 音量（音量超范围要夹到 7）
        payload[0] = 8'h02;
        send_frame(8'h01, 1);
        #(CLK_HALF * 20);
        chk(timbre_val == 2'd2, "timbre cmd failed");

        payload[0] = 8'h09;
        send_frame(8'h02, 1);
        #(CLK_HALF * 20);
        chk(volume_val == 3'd7, "volume not clamped");

        // 3) 播放 / 暂停 / 停止 / 选曲
        payload[0] = 8'h00;
        send_frame(8'h03, 0); #(CLK_HALF * 20);
        chk(cmd_play || cmd_play_done, "no play cmd");
        send_frame(8'h04, 0); #(CLK_HALF * 20);
        chk(cmd_pause || cmd_pause_done, "no pause cmd");
        send_frame(8'h05, 0); #(CLK_HALF * 20);
        chk(cmd_stop || cmd_stop_done, "no stop cmd");
        payload[0] = 8'h01;
        send_frame(8'h06, 1); #(CLK_HALF * 20);
        chk(song_val == 1'b1, "song cmd failed");

        // 4) 取状态 -> 0x81 负载
        stat_timbre = 2'd2; stat_volume = 3'd7; stat_auto = 1'b1;
        stat_paused = 1'b0;
        stat_song = 1'b1; stat_keys = 21'h000005; stat_elapsed = 20'd1234;
        fork
            recv_frame(8'h81, rcmd, rlen);
            send_frame(8'h41, 0);
        join
        chk(rcmd == 8'h81, "no 0x81 for status");
        chk(rlen == 8'd8, "status len wrong");
        chk(got[3] == 8'h02, "status timbre wrong");
        chk(got[4] == 8'h07, "status volume wrong");
        chk(got[5] == 8'd2, "voices wrong");
        chk(got[6] == 8'd7, "engines wrong");
        chk(got[7] == 8'h01, "song id wrong");
        chk(got[8] == 8'h01, "flags wrong");
        chk(got[9] == 8'hD2 && got[10] == 8'h04, "elapsed wrong");

        // 5) 坏校验的帧必须被丢掉，且不产生任何命令
        bad_before = dbg_bad_frames;
        send_byte(8'hA5); send_byte(8'h01); send_byte(8'h01);
        send_byte(8'h03); send_byte(8'h00);
        #(CLK_HALF * 40);
        chk(dbg_bad_frames == bad_before + 1'b1, "bad frame not counted");

        // 6) 频谱遥测：0x84 帧的 21 个字节要等于打桩里的柱高
        for (n = 0; n < 21; n = n + 1) lv[n*8 +: 8] = 8'h10 + n;
        fork
            recv_frame(8'h84, rcmd, rlen);
            send_frame(8'h42, 0);
        join
        chk(rcmd == 8'h84, "no 0x84 spectrum frame");
        chk(rlen == 8'd21, "spectrum len wrong");
        for (n = 0; n < 21; n = n + 1) begin
            if (got[3 + n] !== (8'h10 + n)) begin
                $display("FAIL: spectrum byte %0d = %02h, want %02h",
                         n, got[3 + n], 8'h10 + n);
                errors = errors + 1;
            end
        end

        // Timestamp negotiation and quick press/release under 20 ms.
        stat_auto=0;
        payload[0]=8'h12;payload[1]=8'h34;payload[2]=8'h56;payload[3]=8'h78;
        fork
            recv_frame(8'hC3,rcmd,rlen);
            send_frame(8'h43,4);
        join
        chk(rlen==19 && got[3]==8'h12 && got[6]==8'h78,"sync token or length wrong");
        chk(dut.event_mode,"events not enabled");
        fork
            begin
                recv_frame(8'h86,rcmd,rlen);
                chk(rlen==11 && got[9]==8'h15,"press snapshot wrong");
                recv_frame(8'h86,rcmd,rlen);
                chk(got[9]==8'h05,"quick release lost");
            end
            begin
                #(BIT_NS); stat_keys=21'h15;
                #(BIT_NS*3); stat_keys=21'h05;
            end
        join
        chk(dut.event_dropped==0,"unexpected FIFO drop");
        if (errors == 0) $display("PASS tb_ble_link: rx/cmd/telemetry/crc/event/sync ok");
        else $fatal(1,"tb_ble_link: %0d errors", errors);
        $finish;
    end

    always @(posedge clk) begin
        if (cmd_play)  cmd_play_done  <= 1'b1;
        if (cmd_pause) cmd_pause_done <= 1'b1;
        if (cmd_stop)  cmd_stop_done  <= 1'b1;
    end
endmodule




