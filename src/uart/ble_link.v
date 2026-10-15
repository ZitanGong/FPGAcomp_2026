// 蓝牙/串口链路层：把 UART 字节流变成帧，执行下行命令，回送上行遥测。
//
// 帧格式（与 web/index.html 里的实现一致）：
//     A5 | CMD | LEN | DATA[LEN] | CRC8
// CRC8 多项式 0x07、初值 0x00，覆盖 CMD..DATA；多字节字段小端。
//
// 本模块只负责“链路 + 命令分发”，不直接改音频状态：它把命令变成单拍
// 脉冲交给 top，由 top 决定和按键逻辑的优先级。状态遥测所需的数据由
// top 以输入形式回灌。
module ble_link #(
    parameter integer CLK_HZ = 52500000,
    parameter integer BAUD   = 115200,
    // 频谱遥测帧率（帧/秒）。21 字节一帧，10 Hz 在 BLE 4.2 上约占三成带宽。
    parameter integer SPEC_HZ = 5
)(
    input  clk,
    input  rst,
    input  uart_rx_i,
    output uart_tx_o,

    // 下行命令（到 top）
    output reg        set_timbre,
    output reg [1:0]  timbre_val,
    output reg        set_volume,
    output reg [2:0]  volume_val,
    output reg        cmd_play,
    output reg        cmd_pause,
    output reg        cmd_stop,
    output reg        set_song,
    output reg        song_val,

    // 状态回灌（来自 top，用于上行遥测）
    input      [1:0]  stat_timbre,
    input      [2:0]  stat_volume,
    input             stat_auto,
    input             stat_paused,
    input             stat_song,
    input      [20:0] stat_keys,
    input      [19:0] stat_elapsed,

    // 频谱快照接口（跨到 HDMI 像素域，见 spec_snapshot.v）
    output reg [4:0]  spec_idx,
    output reg        spec_req,
    input             spec_ack,
    input      [7:0]  spec_data,

    output     [7:0]  dbg_cmd,
    output reg [15:0] dbg_bad_frames
);
    // ---------------------------------------------------------------- CRC8
    function [7:0] crc8_step;
        input [7:0] c;
        input [7:0] d;
        integer i;
        begin
            crc8_step = c ^ d;
            for (i = 0; i < 8; i = i + 1)
                crc8_step = crc8_step[7] ? ((crc8_step << 1) ^ 8'h07)
                                         : (crc8_step << 1);
        end
    endfunction

    function [4:0] pop21;
        input [20:0] v;
        integer i;
        begin
            pop21 = 5'd0;
            for (i = 0; i < 21; i = i + 1) pop21 = pop21 + v[i];
        end
    endfunction

    // ------------------------------------------------------------- UART 层
    wire [7:0] rx_byte;
    wire       rx_byte_valid;
    reg  [7:0] tx_byte;
    reg        tx_start;
    wire       tx_busy;

    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_rx(
        .clk(clk), .rst(rst), .rx(uart_rx_i),
        .data(rx_byte), .valid(rx_byte_valid));

    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_tx(
        .clk(clk), .rst(rst), .data(tx_byte), .start(tx_start),
        .tx(uart_tx_o), .busy(tx_busy));

    // ------------------------------------------------------------- 收帧
    localparam RS_IDLE = 3'd0, RS_CMD = 3'd1, RS_LEN = 3'd2,
               RS_DATA = 3'd3, RS_CRC = 3'd4;

    reg [2:0]  rs;
    reg [7:0]  rx_cmd;
    reg [7:0]  rx_len;
    reg [4:0]  rx_cnt;
    reg [31:0] rx_data;         // 只保留前 4 个数据字节
    reg [7:0]  crc_rx;
    reg        rx_exec;

    // 数据字节从最低位开始装填，所以第一个字节的位置随 LEN 变化。
    // （只按 LEN=4 取 [31:24] 会让单字节命令全部读到 0。）
    wire [7:0] d0 = (rx_len == 8'd1) ? rx_data[7:0]   :
                    (rx_len == 8'd2) ? rx_data[15:8]  :
                    (rx_len == 8'd3) ? rx_data[23:16] :
                                       rx_data[31:24];

    assign dbg_cmd = rx_cmd;

    // Millisecond event clock; wraps every 49.7 days. Host uses modular deltas.
    reg [31:0] ms_div, clock_ms;
    reg event_mode;
    reg [20:0] event_prev;
    reg [15:0] event_seq, event_dropped;
    reg [84:0] event_fifo [0:15]; // drop count, mask, timestamp, sequence
    reg [3:0] event_wr, event_rd;
    reg [4:0] event_count;
    wire event_pop;
    wire event_change = stat_keys != event_prev;
    wire event_push = event_mode && event_change && (event_count < 16 || event_pop);
    reg sync_pending;
    reg [31:0] sync_token, sync_rx;
    reg take_sync;
    always @(posedge clk) begin
        if (rst) begin
            ms_div<=0; clock_ms<=0; event_mode<=0; event_prev<=0;
            event_seq<=0; event_dropped<=0; event_wr<=0; event_rd<=0; event_count<=0;
            sync_pending<=0; sync_token<=0; sync_rx<=0;
        end else begin
            if(ms_div == CLK_HZ/1000-1) begin ms_div<=0; clock_ms<=clock_ms+1'b1; end
            else ms_div<=ms_div+1'b1;
            event_prev<=stat_keys;
            if(event_change) event_seq<=event_seq+1'b1;
            if(event_mode && event_change && !event_push) event_dropped<=event_dropped+1'b1;
            if(event_push) begin
                event_fifo[event_wr]<={event_dropped,stat_keys,clock_ms,event_seq+16'd1};
                event_wr<=event_wr+1'b1;
            end
            if(event_pop) event_rd<=event_rd+1'b1;
            case({event_push,event_pop})
                2'b10: event_count<=event_count+1'b1;
                2'b01: event_count<=event_count-1'b1;
                default: ;
            endcase
            if(take_sync) sync_pending<=0;
            // 43 + 4-byte token enables event protocol, also after reconnect.
            if(rx_exec && rx_cmd==8'h43 && rx_len==4 && !sync_pending) begin
                event_mode<=1;
                sync_pending<=1;
                sync_token<={rx_data[7:0],rx_data[15:8],rx_data[23:16],rx_data[31:24]};
                sync_rx<=clock_ms;
            end
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            rs <= RS_IDLE;
            rx_cnt <= 5'd0;
            rx_data <= 32'd0;
            crc_rx <= 8'd0;
            rx_exec <= 1'b0;
            dbg_bad_frames <= 16'd0;
        end else begin
            rx_exec <= 1'b0;
            if (rx_byte_valid) begin
                case (rs)
                    RS_IDLE: if (rx_byte == 8'hA5) rs <= RS_CMD;
                    RS_CMD: begin
                        rx_cmd <= rx_byte;
                        crc_rx <= crc8_step(8'h00, rx_byte);
                        rs     <= RS_LEN;
                    end
                    RS_LEN: begin
                        rx_len  <= rx_byte;
                        rx_cnt  <= 5'd0;
                        rx_data <= 32'd0;
                        crc_rx  <= crc8_step(crc8_step(8'h00, rx_cmd), rx_byte);
                        // 命令参数最长 4 字节；更长的帧照样消费掉，保持同步。
                        // LEN=0 的帧（PING/播放等）直接进校验字节。
                        if (rx_byte == 8'd0)      rs <= RS_CRC;
                        else if (rx_byte <= 8'd32) rs <= RS_DATA;
                        else                       rs <= RS_IDLE;
                    end
                    RS_DATA: begin
                        crc_rx <= crc8_step(crc_rx, rx_byte);
                        if (rx_cnt < 5'd4) rx_data <= {rx_data[23:0], rx_byte};
                        rx_cnt <= rx_cnt + 1'b1;
                        if (rx_cnt + 1'b1 == {1'b0, rx_len}) rs <= RS_CRC;
                    end
                    RS_CRC: begin
                        if (rx_byte == crc_rx) rx_exec <= 1'b1;
                        else dbg_bad_frames <= dbg_bad_frames + 1'b1;
                        rs <= RS_IDLE;
                    end
                    default: rs <= RS_IDLE;
                endcase
            end
        end
    end

    // ------------------------------------------------------------- 命令
    localparam C_TIMBRE = 8'h01, C_VOLUME = 8'h02, C_PLAY = 8'h03,
               C_PAUSE  = 8'h04, C_STOP   = 8'h05, C_SONG = 8'h06,
               C_PING   = 8'h40, C_STATUS = 8'h41, C_SPEC = 8'h42;

    // 请求寄存器统一由“遥测节拍”那一段驱动，命令段只产生单拍脉冲，
    // 发帧引擎通过 take_* 回执把它清掉。
    reg       ping_pulse, status_pulse, spec_ready, spec_pulse;
    reg       req_pong, req_status, req_key, req_prog, req_spec;
    reg       take_pong, take_status, take_key, take_prog, take_spec;

    always @(posedge clk) begin
        if (rst) begin
            set_timbre <= 1'b0; set_volume <= 1'b0;
            cmd_play   <= 1'b0; cmd_pause  <= 1'b0; cmd_stop <= 1'b0;
            set_song   <= 1'b0;
            timbre_val <= 2'd0; volume_val <= 3'd5; song_val <= 1'b0;
            ping_pulse <= 1'b0; status_pulse <= 1'b0; spec_pulse <= 1'b0;
        end else begin
            set_timbre <= 1'b0; set_volume <= 1'b0;
            cmd_play   <= 1'b0; cmd_pause  <= 1'b0; cmd_stop <= 1'b0;
            set_song   <= 1'b0;
            ping_pulse <= 1'b0; status_pulse <= 1'b0; spec_pulse <= 1'b0;
            if (rx_exec) begin
                case (rx_cmd)
                    C_TIMBRE: if (rx_len >= 8'd1) begin
                        timbre_val <= d0[1:0];
                        set_timbre <= 1'b1;
                    end
                    C_VOLUME: if (rx_len >= 8'd1) begin
                        volume_val <= (d0 > 8'd7) ? 3'd7 : d0[2:0];
                        set_volume <= 1'b1;
                    end
                    C_PLAY:  cmd_play  <= 1'b1;
                    C_PAUSE: cmd_pause <= 1'b1;
                    C_STOP:  cmd_stop  <= 1'b1;
                    C_SONG:  if (rx_len >= 8'd1) begin
                        song_val <= d0[0];
                        set_song <= 1'b1;
                    end
                    C_PING:   ping_pulse   <= 1'b1;
                    C_STATUS: status_pulse <= 1'b1;
                    C_SPEC:   spec_pulse   <= 1'b1;
                    default: ; // 未知命令忽略
                endcase
            end
        end
    end

    // ------------------------------------------------------- 遥测节拍
    localparam integer ST_PERIOD = CLK_HZ / 2;        // 500 ms
    localparam integer PG_PERIOD = CLK_HZ / 4;        // 250 ms

    // 从“满周期”起步，否则复位后的第一个时钟就会立刻触发一次心跳，
    // 上电瞬间多发一帧状态。
    reg [24:0] st_cnt = ST_PERIOD[24:0] - 1'b1;
    reg [24:0] pg_cnt = PG_PERIOD[24:0] - 1'b1;
    reg [20:0] keys_prev = 21'd0;

    always @(posedge clk) begin
        if (rst) begin
            st_cnt <= ST_PERIOD[24:0] - 1'b1;
            pg_cnt <= PG_PERIOD[24:0] - 1'b1;
            keys_prev <= 21'd0;
            req_pong <= 1'b0; req_status <= 1'b0;
            req_key <= 1'b0; req_prog <= 1'b0; req_spec <= 1'b0;
        end else begin
            st_cnt <= (st_cnt == 25'd0) ? ST_PERIOD[24:0] - 1'b1 : st_cnt - 1'b1;
            pg_cnt <= (pg_cnt == 25'd0) ? PG_PERIOD[24:0] - 1'b1 : pg_cnt - 1'b1;
            // 置位与清除都发生在这里，保证每个请求只有单一驱动源。
            req_pong   <= (req_pong & ~take_pong) | ping_pulse;
            req_status <= (req_status & ~take_status) | status_pulse |
                          (st_cnt == 25'd0);
            req_prog   <= (req_prog & ~take_prog) |
                          (pg_cnt == 25'd0 && stat_auto);
            req_key    <= req_key & ~take_key;
            req_spec   <= (req_spec & ~take_spec) | spec_ready;
            keys_prev <= stat_keys;
            if ((!event_mode && stat_keys != keys_prev) || st_cnt == 0) begin
                req_key  <= 1'b1;
            end
        end
    end

    // ------------------------------------------------- 频谱快照取回
    // 像素域异步，一字节一次握手：像素域同步地址，翻 ack；这里把 ack 同步
    // 回来后取值。21 字节一轮，取完再交给发帧引擎。
    localparam integer SPEC_PERIOD = CLK_HZ / SPEC_HZ;

    reg [24:0]  spec_cnt = SPEC_PERIOD[24:0] - 1'b1;
    reg [1:0]   fs = 2'd0;              // 0 空闲, 1 发请求, 2 等 ack
    reg [4:0]   fi = 5'd0;
    reg [167:0] spec_buf;
    reg         ack_s1, ack_s2;
    reg [7:0]   dat_s1, dat_s2;
    wire [8:0]  spec_base = {2'b0, fi} * 9'd8;

    always @(posedge clk) begin
        if (rst) begin
            ack_s1 <= 1'b0; ack_s2 <= 1'b0;
            dat_s1 <= 8'd0; dat_s2 <= 8'd0;
        end else begin
            ack_s1 <= spec_ack;
            ack_s2 <= ack_s1;
            dat_s1 <= spec_data;
            dat_s2 <= dat_s1;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            fs <= 2'd0; fi <= 5'd0;
            spec_ready <= 1'b0;
            spec_idx <= 5'd0; spec_req <= 1'b0;
            spec_cnt <= SPEC_PERIOD[24:0] - 1'b1;
            spec_buf <= 168'd0;
        end else begin
            spec_ready <= 1'b0;
            spec_cnt <= (spec_cnt == 25'd0) ? SPEC_PERIOD[24:0] - 1'b1
                                            : spec_cnt - 1'b1;
            case (fs)
                // 周期到点，或者网页主动发了 0x42，都立刻取一轮新快照。
                2'd0: if (spec_cnt == 25'd0 || spec_pulse) begin
                          fi <= 5'd0;
                          fs <= 2'd1;
                      end
                2'd1: begin
                          spec_idx <= fi;
                          spec_req <= ~spec_req;
                          fs <= 2'd2;
                      end
                2'd2: if (ack_s2 == spec_req) begin
                          spec_buf[spec_base +: 8] <= dat_s2;
                          if (fi == 5'd20) begin
                              fs <= 2'd0;
                              spec_ready <= 1'b1;
                          end else begin
                              fi <= fi + 1'b1;
                              fs <= 2'd1;
                          end
                      end
                default: fs <= 2'd0;
            endcase
        end
    end

    // --------------------------------------------------------- 发帧引擎
    localparam FK_PONG = 3'd0, FK_STATUS = 3'd1, FK_KEY = 3'd2,
               FK_PROG = 3'd3, FK_SPEC = 3'd4, FK_EVENT = 3'd5, FK_SYNC = 3'd6;
    localparam TS_IDLE = 2'd0, TS_LOAD = 2'd1, TS_WAIT = 2'd2;

    reg [1:0]  ts;
    reg [2:0]  tx_kind;
    reg [7:0]  tx_cmd_r;
    reg [7:0]  tx_len_r;
    reg [6:0]  tx_idx;
    reg [7:0]  crc_acc;
    reg        tx_wait_seen;
    reg [13:0] tx_wait_cnt;

    wire tx_pending = req_pong | req_status | req_key | req_prog | req_spec | sync_pending | (event_count != 0);
    assign event_pop = ts == TS_IDLE && event_count != 0;
    reg [87:0] event_latch;
    reg [151:0] sync_latch;
    reg [20:0] key_latch;
    reg [167:0] spec_latch;

    // 频谱帧第 i 个数据字节取自快照缓冲。
    wire [8:0] tx_spec_base = ({2'b0, tx_idx} - 9'd3) * 9'd8;

    wire [7:0] voices   = pop21(stat_keys);
    wire [7:0] flags    = {6'b0, stat_paused, stat_auto};

    // 当前要发出去的字节：0=A5, 1=CMD, 2=LEN, 3..LEN+2=DATA, 末位=CRC。
    reg [7:0] cur;
    always @* begin
        cur = 8'h00;
        case (tx_idx)
            7'd0: cur = 8'hA5;
            7'd1: cur = tx_cmd_r;
            7'd2: cur = tx_len_r;
            default: begin
                if (tx_idx == tx_len_r + 7'd3) begin
                    cur = crc_acc;
                end else begin
                    case (tx_kind)
                        FK_EVENT: cur = event_latch >> ((tx_idx-3)*8);
                        FK_SYNC: cur = sync_latch >> ((tx_idx-3)*8);
                        FK_PONG: case (tx_idx - 7'd3)
                            4'd0: cur = 8'h01;      // 协议版本
                            4'd1: cur = 8'h00;
                            4'd2: cur = 8'h4D;      // 'M'
                            4'd3: cur = 8'h57;      // 'W'
                            default: cur = 8'h00;
                        endcase
                        FK_STATUS: case (tx_idx - 7'd3)
                            4'd0: cur = {6'b0, stat_timbre};
                            4'd1: cur = stat_volume;
                            4'd2: cur = voices;
                            4'd3: cur = 8'd7;       // 钢琴共享引擎数
                            4'd4: cur = {7'b0, stat_song};
                            4'd5: cur = flags;
                            4'd6: cur = stat_elapsed[7:0];
                            4'd7: cur = {4'b0, stat_elapsed[15:8]};
                            default: cur = 8'h00;
                        endcase
                        FK_KEY: case (tx_idx - 7'd3)
                            4'd0: cur = key_latch[7:0];
                            4'd1: cur = key_latch[15:8];
                            4'd2: cur = {3'b0, key_latch[20:16]};
                            default: cur = 8'h00;
                        endcase
                        FK_PROG: case (tx_idx - 7'd3)
                            4'd0: cur = stat_elapsed[7:0];
                            4'd1: cur = {4'b0, stat_elapsed[15:8]};
                            4'd2: cur = stat_elapsed[19:16];
                            default: cur = 8'h00;
                        endcase
                        FK_SPEC: cur = spec_latch[tx_spec_base[7:0] +: 8];
                        default: cur = 8'h00;
                    endcase
                end
            end
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            ts <= TS_IDLE; tx_start <= 1'b0;
            tx_idx <= 7'd0; crc_acc <= 8'd0; tx_wait_seen <= 1'b0;
            tx_kind <= FK_STATUS; tx_cmd_r <= 8'h00; tx_len_r <= 8'd0;
            tx_wait_cnt <= 14'd0;
            take_sync<=0; event_latch<=0; sync_latch<=0; key_latch<=0; spec_latch<=0;
            take_pong <= 1'b0; take_status <= 1'b0;
            take_key <= 1'b0; take_prog <= 1'b0; take_spec <= 1'b0;
        end else begin
            tx_start <= 1'b0;
            take_sync<=0;
            take_pong <= 1'b0; take_status <= 1'b0;
            take_key <= 1'b0; take_prog <= 1'b0; take_spec <= 1'b0;
            case (ts)
                TS_IDLE: if (tx_pending) begin
                    if (event_count != 0) begin
                        tx_kind<=FK_EVENT; tx_cmd_r<=8'h86; tx_len_r<=11;
                        event_latch<={event_fifo[event_rd][84:69],3'b0,event_fifo[event_rd][68:0]};
                    end else if (sync_pending) begin
                        tx_kind<=FK_SYNC; tx_cmd_r<=8'hC3; tx_len_r<=19;
                        sync_latch<={event_dropped,event_seq,3'b0,stat_keys,clock_ms,sync_rx,sync_token};
                        take_sync<=1;
                    end else if (req_key) begin
                        tx_kind<=FK_KEY; tx_cmd_r<=8'h82; tx_len_r<=3;
                        key_latch<=stat_keys; take_key<=1;
                    end else if (req_pong) begin
                        tx_kind <= FK_PONG;  tx_cmd_r <= 8'hC0; tx_len_r <= 8'd4;
                        take_pong <= 1'b1;
                    end else if (req_status) begin
                        tx_kind <= FK_STATUS; tx_cmd_r <= 8'h81; tx_len_r <= 8'd8;
                        take_status <= 1'b1;
                    end else if (req_spec) begin
                        spec_latch <= spec_buf;
                        tx_kind <= FK_SPEC;  tx_cmd_r <= 8'h84; tx_len_r <= 8'd21;
                        take_spec <= 1'b1;
                    end else begin
                        tx_kind <= FK_PROG;  tx_cmd_r <= 8'h83; tx_len_r <= 8'd3;
                        take_prog <= 1'b1;
                    end
                    tx_idx <= 7'd0;
                    crc_acc <= 8'd0;
                    tx_wait_cnt <= 14'd0;
                    ts <= TS_LOAD;
                end
                TS_LOAD: begin
                    tx_byte  <= cur;
                    tx_start <= 1'b1;
                    tx_wait_seen <= 1'b0;
                    tx_wait_cnt <= 14'd0;
                    // A5 不参与校验，最后一个字节本身就是校验值。
                    if (tx_idx >= 7'd1 && tx_idx <= tx_len_r + 7'd2)
                        crc_acc <= crc8_step(crc_acc, cur);
                    ts <= TS_WAIT;
                end
                TS_WAIT: begin
                    tx_wait_cnt <= tx_wait_cnt + 1'b1;
                    if (tx_busy) tx_wait_seen <= 1'b1;
                    // 超时兜底：一个字节在 115200 下约 4557 个时钟，
                    // 8000 个时钟还没发完就强制推进，避免死等。
                    else if (tx_wait_seen || tx_wait_cnt == 14'd8000) begin
                        if (tx_idx == tx_len_r + 7'd3) ts <= TS_IDLE;
                        else begin
                            tx_idx <= tx_idx + 1'b1;
                            ts <= TS_LOAD;
                        end
                    end
                end
                default: ts <= TS_IDLE;
            endcase
        end
    end
endmodule
