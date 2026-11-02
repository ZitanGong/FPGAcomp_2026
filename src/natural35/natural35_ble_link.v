// 蓝牙/串口链路层：把 UART 字节流变成帧，执行下行命令，回送上行遥测。
//
// 帧格式（与 web/index.html 里的实现一致）：
//     A5 | CMD | LEN | DATA[LEN] | CRC8
// CRC8 多项式 0x07、初值 0x00，覆盖 CMD..DATA；多字节字段小端。
//
// 本模块只负责“链路 + 命令分发”，不直接改音频状态：它把命令变成单拍
// 脉冲及带超时的手动门控交给 top，由 top 合并控制。状态遥测所需的数据由
// top 以输入形式回灌。
module natural35_ble_link #(
    parameter integer CLK_HZ = 52500000,
    parameter integer BAUD   = 115200,
    // 频谱遥测帧率（帧/秒）。21 字节一帧，10 Hz 在 BLE 4.2 上约占三成带宽。
    parameter integer SPEC_HZ = 10,
    parameter integer GATE_TIMEOUT_MS = 750,
    parameter EXPRESSION_EN=0, parameter MATRIX_EN=0, parameter SPLIT_MATRIX_TELEMETRY=0, parameter FX_EN=0, parameter PHYSICAL_SEMITONES=0,
    parameter REVERB_EN=0, parameter LOCAL_UI=0, parameter PRACTICE_EN=0, parameter LIVE_TOOLS=0, parameter RECORD_SAMPLES=384512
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
    output reg [20:0] remote_gate,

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
    output reg [15:0] dbg_bad_frames,
    output reg set_expression,output reg expression_val,
    input stat_expression,input stat_expression_active,
    output reg demo_enable,
    output reg signed[15:0] demo_bend,
    output reg[15:0] demo_a,demo_d,demo_s,demo_r,
    output reg[1:0]matrix_layout,output reg[34:0]matrix_remote,
    input[1:0]stat_matrix_layout,input stat_matrix_active,
    input[34:0]stat_matrix_keys,input[5:0]stat_matrix_voices,stat_matrix_waiting,
    input[34:0]stat_matrix_playing,stat_matrix_expression_keys,
    output reg fx_enable,output reg[13:0]fx_delay,
    output reg[15:0]fx_feedback,fx_wet,
    input stat_fx_active,stat_fx_overrun,input[13:0]stat_fx_delay,input[15:0]stat_fx_wet,
    output reg rv_enable,output reg[15:0]rv_wet,
    input stat_rv_active,stat_rv_overrun,input[15:0]stat_rv_wet,
    output reg[1:0]rv_decay,rv_damping,
    input[1:0]stat_rv_decay,stat_rv_damping,
    input local_valid,output local_ready,input[7:0]local_cmd,
    input[15:0]local_value,input[5:0]local_note,
    output reg note_we,output reg[5:0]note_index,output reg signed[15:0]note_cents,
    output reg[5:0]note_query,input signed[15:0]note_read,
    input[1:0]menu_page,input[2:0]menu_category,menu_item,input[5:0]menu_note,
    output reg[1:0]note_snapshot,
    output reg practice_valid,output reg[7:0]practice_cmd,practice_len,output reg[95:0]practice_data,
    input practice_changed,input[159:0]practice_status,
    output reg test_valid,output reg[1:0]test_selection,
    input test_changed,input[63:0]test_status,
    input signed[15:0]live_pcm,input live_valid
);
    // V27_TELEMETRY_BEGIN
    reg[46:0]matrix_meta_s1,matrix_meta_s2;
    reg[5:0]matrix_count_s2;
    reg[34:0]expression_keys_s1;
    wire[34:0]matrix_keys_s1=SPLIT_MATRIX_TELEMETRY ?
        (matrix_meta_s1[2] ? (matrix_meta_s1[3] ? expression_keys_s1 :
         matrix_meta_s1[46:12]) : 35'd0) : matrix_meta_s1[46:12];
    wire[5:0]tele_count[1:127];
    genvar tc;
    generate for(tc=0;tc<64;tc=tc+1)begin: TELE_LEAF
      if(tc<35)assign tele_count[64+tc]={5'd0,matrix_keys_s1[tc]};
      else assign tele_count[64+tc]=6'd0;
    end
    for(tc=1;tc<64;tc=tc+1)begin: TELE_SUM
      assign tele_count[tc]=tele_count[tc*2]+tele_count[tc*2+1];
    end endgenerate
    always @(posedge clk)begin
      if(rst)begin matrix_meta_s1<=0;matrix_meta_s2<=0;matrix_count_s2<=0;expression_keys_s1<=0;end
      else begin
        matrix_meta_s1<={(SPLIT_MATRIX_TELEMETRY ? stat_matrix_playing : stat_matrix_keys),stat_matrix_waiting,stat_timbre,
                        stat_expression_active,stat_matrix_active,stat_matrix_layout};
        expression_keys_s1<=stat_matrix_expression_keys;
        matrix_meta_s2<={matrix_keys_s1,matrix_meta_s1[11:0]};matrix_count_s2<=tele_count[1];
      end
    end
    wire[34:0]tele_keys=matrix_meta_s2[46:12];
    wire[5:0]tele_waiting=matrix_meta_s2[11:6];
    wire[1:0]tele_timbre=matrix_meta_s2[5:4];
    wire tele_expression=matrix_meta_s2[3],tele_active=matrix_meta_s2[2];
    wire[1:0]tele_layout=matrix_meta_s2[1:0];
    // V27_TELEMETRY_END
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
    reg[7:0]rx_fifth;reg[95:0]rx_wide;
    reg [7:0]  crc_rx;
    reg        rx_exec;

    wire use_local=LOCAL_UI && local_valid && !rx_exec;
    assign local_ready=!rx_exec;
    wire[7:0]incoming_cmd=use_local?local_cmd:rx_cmd;
    wire local_word=local_cmd==8'h52 || local_cmd==8'h23 || (local_cmd>=8'h24 && local_cmd<=8'h27) ||
      (local_cmd>=8'h29 && local_cmd<=8'h2b) || local_cmd==8'h2d;
    wire[7:0]incoming_len=use_local?(local_cmd==8'h30 ?3:local_word?2:1):rx_len;
    wire[31:0]incoming_data=use_local?(local_cmd==8'h30 ?{8'd0,2'd0,local_note,local_value[7:0],local_value[15:8]}:
      local_word?{16'd0,local_value[7:0],local_value[15:8]}:{24'd0,local_value[7:0]}):rx_data;
    wire[7:0]incoming_d0=incoming_len==1?incoming_data[7:0]:incoming_len==2?incoming_data[15:8]:
      incoming_len==3?incoming_data[23:16]:incoming_data[31:24];
    // Packet-format/arbitration stage: keep local command decoding out of
    // the parameter fanout. Capture every payload field with its valid bit.
    reg control_valid,control_local;
    reg[7:0]control_cmd,control_len,control_fifth,d0;
    reg[31:0]control_data;reg[95:0]control_wide;
    always @(posedge clk)begin
      if(rst)begin control_valid<=0;control_local<=0;control_cmd<=0;control_len<=0;
        control_data<=0;control_fifth<=0;control_wide<=0;d0<=0;end
      else begin
        control_valid<=rx_exec || use_local;control_local<=use_local;
        control_cmd<=incoming_cmd;control_len<=incoming_len;control_data<=incoming_data;d0<=incoming_d0;
        control_fifth<=rx_fifth;control_wide<=use_local?{80'd0,local_value}:rx_wide;
      end
    end
    reg tune_pulse,req_tune,take_tune;
    reg saved_valid;reg[156:0]saved;
    reg[2:0]tune_settle;
    always @(posedge clk)if(rst)tune_settle<=0;else tune_settle<={tune_settle[1:0],tune_pulse};
    assign dbg_cmd = rx_cmd;

    always @(posedge clk) begin
        if (rst) begin
            rs <= RS_IDLE;
            rx_cnt <= 5'd0;
            rx_data <= 32'd0;
            rx_fifth<=0;rx_wide<=0;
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
                        rx_fifth<=0;rx_wide<=0;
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
                        if(rx_cnt==4)rx_fifth<=rx_byte;
                        if(rx_cnt<12)rx_wide[rx_cnt*8+:8]<=rx_byte;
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
    reg req_practice,take_practice;reg[159:0]practice_snapshot;
    always @(posedge clk)begin
     if(rst)begin practice_valid<=0;practice_cmd<=0;practice_len<=0;practice_data<=0;end
     else begin
      practice_valid<=0;
      if(PRACTICE_EN && control_valid && (control_cmd==8'h48 || (control_cmd>=8'h50 && control_cmd<=8'h56)))begin
       practice_valid<=1;practice_cmd<=control_cmd;practice_len<=control_len;
       practice_data<=control_wide;
      end
      if(PRACTICE_EN && LIVE_TOOLS && control_valid && control_cmd==8'h57 && control_len==1 && d0>=1 && d0<=3)begin
       practice_valid<=1;practice_cmd<=8'h50;practice_len<=1;practice_data<=0;
      end
     end
    end
    reg recording_query,req_recording,take_recording,record_start,record_stop,record_read,record_take;
    reg[15:0]record_token,record_read_id;reg[17:0]record_read_offset;
    wire[191:0]record_status;reg[191:0]record_snapshot;
    wire record_changed,record_ready;wire[15:0]record_id;wire[17:0]record_offset;wire[6:0]record_count;
    wire[7:0]record_data;wire[6:0]record_index=tx_idx-10;
    generate if(LIVE_TOOLS)begin: recording
     performance_recorder #(.MAX_SAMPLES(RECORD_SAMPLES)) recorder(.clk(clk),.rst(rst),.pcm(live_pcm),.valid(live_valid),
      .start(record_start),.stop(record_stop),.token(record_token),.read_request(record_read),.read_id(record_read_id),.read_offset(record_read_offset),
      .take(record_take),.read_index(record_index),.read_data(record_data),.chunk_ready(record_ready),.chunk_id(record_id),.chunk_offset(record_offset),.chunk_count(record_count),
      .status(record_status),.changed(record_changed));
    end else begin assign record_status=0;assign record_changed=0;assign record_ready=0;assign record_id=0;assign record_offset=0;assign record_count=0;assign record_data=0;end endgenerate
    always @(posedge clk)begin
     recording_query<=0;record_start<=0;record_stop<=0;record_read<=0;
     if(rst)begin record_token<=0;record_read_id<=0;record_read_offset<=0;end
     else if(LIVE_TOOLS && control_valid)begin
      if(control_cmd==8'h5a && control_len==0)recording_query<=1;
      if(control_cmd==8'h5b)begin
       if(control_len==3 && d0==1)begin record_start<=1;record_token<=control_wide[23:8];recording_query<=1;end
       if(control_len==1 && d0==0)begin record_stop<=1;recording_query<=1;end
      end
      if(control_cmd==8'h5c && control_len==5 && control_wide[39:34]==0)begin
       record_read<=1;record_read_id<=control_wide[15:0];record_read_offset<=control_wide[33:16];
      end
     end
    end
    reg diagnostic_pulse,req_diagnostic,take_diagnostic;
    reg[63:0]diagnostic_snapshot;
    reg xy_subscribe,xy_enable,xy_take;
    wire xy_ready;wire[7:0]xy_data,xy_sequence;
    reg[1:0]xy_chunk;reg[7:0]xy_sequence_snapshot;
    wire[4:0]xy_byte=tx_idx-7;
    wire[6:0]xy_address={xy_chunk,xy_byte};
    generate if(LIVE_TOOLS)begin: live_capture
     audio_xy_telemetry #(.CLK_HZ(CLK_HZ)) capture(.clk(clk),.rst(rst),.pcm(live_pcm),.valid(live_valid),
      .subscribe(xy_subscribe),.enabled(xy_enable),.take(xy_take),.address(xy_address),.data(xy_data),.ready(xy_ready),.frame_seq(xy_sequence));
    end else begin assign xy_ready=0;assign xy_data=0;assign xy_sequence=0;end endgenerate
    always @(posedge clk)begin
     if(rst)begin test_valid<=0;test_selection<=0;diagnostic_pulse<=0;xy_subscribe<=0;xy_enable<=0;end
     else begin
      test_valid<=0;diagnostic_pulse<=0;xy_subscribe<=0;
      if(LIVE_TOOLS && control_valid)begin
       if(control_cmd==8'h57 && control_len==1 && d0<=3)begin
        test_valid<=1;test_selection<=d0[1:0];diagnostic_pulse<=1;
       end
       if(control_cmd==8'h58 && control_len==0)diagnostic_pulse<=1;
       if(control_cmd==8'h59 && control_len==1 && d0<=1)begin xy_subscribe<=1;xy_enable<=d0[0];end
       if(control_cmd==8'h05 || control_cmd==8'h20 || control_cmd==8'h01 || control_cmd==8'h0f ||
          control_cmd==8'h03 || control_cmd==8'h21 || (control_cmd>=8'h50 && control_cmd<=8'h56))begin
        test_valid<=1;test_selection<=0;
       end
      end
     end
    end
    localparam C_TIMBRE = 8'h01, C_VOLUME = 8'h02, C_PLAY = 8'h03,
               C_PAUSE  = 8'h04, C_STOP   = 8'h05, C_SONG = 8'h06,
               C_GATE   = 8'h0E, C_EXPRESSION=8'h0F,
               C_PING   = 8'h40, C_STATUS = 8'h41, C_SPEC = 8'h42;

    // Only a valid full-state gate frame renews this lease. Losing Bluetooth,
    // closing the page, or a stalled browser therefore cannot hold notes forever.
    localparam integer GATE_TICKS = (CLK_HZ / 1000) * GATE_TIMEOUT_MS;
    localparam integer GATE_BITS = (GATE_TICKS < 2) ? 1 : $clog2(GATE_TICKS+1);
    reg [GATE_BITS-1:0] gate_lease;
    reg[GATE_BITS-1:0]matrix_lease;
    reg matrix_pulse,req_matrix,take_matrix;
    reg fx_pulse,req_fx,take_fx;
    reg rv_pulse,req_rv,take_rv;
    reg rv_extra_pulse,req_rv_extra,take_rv_extra;
    wire[15:0]fx_u16={control_data[7:0],control_data[15:8]};

    // 请求寄存器统一由“遥测节拍”那一段驱动，命令段只产生单拍脉冲，
    // 发帧引擎通过 take_* 回执把它清掉。
    reg       ping_pulse, status_pulse, spec_ready, spec_pulse;
    reg       req_pong, req_status, req_key, req_prog, req_spec;
    reg       take_pong, take_status, take_key, take_prog, take_spec;

    always @(posedge clk) begin
        if (rst) begin
            note_we<=0;note_index<=0;note_cents<=0;note_query<=14;tune_pulse<=0;saved_valid<=0;saved<=0;note_snapshot<=0;
            matrix_layout<=1;matrix_remote<=0;matrix_lease<=0;matrix_pulse<=0;
            fx_enable<=0;fx_delay<=5127;fx_feedback<=8192;fx_wet<=8192;fx_pulse<=0;
            rv_enable<=0;rv_wet<=8192;rv_pulse<=0;
            rv_decay<=2;rv_damping<=1;rv_extra_pulse<=0;
            demo_enable<=0;demo_bend<=0;demo_a<=256;demo_d<=5127;demo_s<=32768;demo_r<=10254;
            set_expression<=0;expression_val<=0;
            set_timbre <= 1'b0; set_volume <= 1'b0;
            cmd_play   <= 1'b0; cmd_pause  <= 1'b0; cmd_stop <= 1'b0;
            set_song   <= 1'b0;
            timbre_val <= 2'd0; volume_val <= 3'd5; song_val <= 1'b0;
            ping_pulse <= 1'b0; status_pulse <= 1'b0; spec_pulse <= 1'b0;
            remote_gate <= 21'd0; gate_lease <= 0;
        end else begin
            note_we<=0;tune_pulse<=0;note_snapshot<=0;
            matrix_pulse<=0;
            fx_pulse<=0;
            rv_pulse<=0;
            rv_extra_pulse<=0;
            if(matrix_lease!=0)begin
                matrix_lease<=matrix_lease-1'b1;
                if(matrix_lease==1)matrix_remote<=0;
            end
            set_expression<=0;
            if (gate_lease != 0) begin
                gate_lease <= gate_lease - 1'b1;
                if (gate_lease == 1) remote_gate <= 21'd0;
            end
            set_timbre <= 1'b0; set_volume <= 1'b0;
            cmd_play   <= 1'b0; cmd_pause  <= 1'b0; cmd_stop <= 1'b0;
            set_song   <= 1'b0;
            ping_pulse <= 1'b0; status_pulse <= 1'b0; spec_pulse <= 1'b0;
            if (control_valid) begin
                if(control_local && control_cmd>=8'h24 && control_cmd<=8'h27)demo_enable<=1;
                case (control_cmd)
                    8'h50:if(PRACTICE_EN && control_len==1 && d0==1)begin
                        matrix_layout<=3;matrix_remote<=0;remote_gate<=0;matrix_lease<=0;gate_lease<=0;
                        expression_val<=0;set_expression<=1;cmd_stop<=1;matrix_pulse<=1;
                    end
                    8'h30:if(LOCAL_UI && control_len==3 && d0<35 && $signed(fx_u16)>=-200 && $signed(fx_u16)<=200)begin
                        note_we<=1;note_index<=d0[5:0];note_cents<=fx_u16;note_query<=d0[5:0];tune_pulse<=1;
                    end
                    8'h47:if(LOCAL_UI && control_len==1 && d0<35)begin note_query<=d0[5:0];tune_pulse<=1;end
                    8'h31:if(LOCAL_UI && control_len==1 && d0<7)begin
                        if(d0==5)note_snapshot<=1;
                        else if(d0==6 && saved_valid)note_snapshot<=2;
                        else if(d0==4)note_snapshot<=3;
                        matrix_pulse<=1;fx_pulse<=1;rv_pulse<=1;rv_extra_pulse<=1;
                        if(d0==5)begin
                            saved<={stat_timbre,stat_volume,stat_expression,matrix_layout,demo_enable,demo_bend,
                              demo_a,demo_d,demo_s,demo_r,fx_enable,fx_delay,fx_feedback,fx_wet,rv_enable,rv_wet,rv_decay,rv_damping};
                            saved_valid<=1;
                        end else if(d0==6)begin
                            if(saved_valid)begin
                                {timbre_val,volume_val,expression_val,matrix_layout,demo_enable,demo_bend,
                                 demo_a,demo_d,demo_s,demo_r,fx_enable,fx_delay,fx_feedback,fx_wet,rv_enable,rv_wet,rv_decay,rv_damping}<=saved;
                                set_timbre<=1;set_volume<=1;set_expression<=1;
                            end
                        end else begin
                            timbre_val<=d0==0 || d0==4?3:d0==1?2:d0==2?1:0;set_timbre<=1;
                            demo_enable<=d0==3;demo_bend<=0;demo_a<=d0==3?16'd25635:16'd256;
                            demo_d<=5127;demo_s<=45874;demo_r<=d0==3?16'd41016:16'd10254;
                            fx_enable<=0;rv_enable<=d0==3;rv_wet<=8192;
                            if(d0==4)begin volume_val<=5;set_volume<=1;matrix_layout<=1;expression_val<=0;set_expression<=1;
                                fx_delay<=5127;fx_feedback<=8192;fx_wet<=8192;rv_decay<=2;rv_damping<=1;end
                        end
                    end
                    8'h2c:if(REVERB_EN && control_len==1 && d0<2)begin rv_enable<=d0[0];rv_pulse<=1;end
                    8'h2d:if(REVERB_EN && control_len==2 && fx_u16<=32768)begin rv_wet<=fx_u16;rv_pulse<=1;end
                    8'h45:if(REVERB_EN && control_len==0)rv_pulse<=1;
                    8'h2e:if(REVERB_EN && control_len==1 && d0<4)begin rv_decay<=d0[1:0];rv_extra_pulse<=1;end
                    8'h2f:if(REVERB_EN && control_len==1 && d0<3)begin rv_damping<=d0[1:0];rv_extra_pulse<=1;end
                    8'h46:if(REVERB_EN && control_len==0)rv_extra_pulse<=1;
                    8'h28:if(FX_EN && control_len==1 && d0<2)begin fx_enable<=d0[0];fx_pulse<=1;end
                    8'h29:if(FX_EN && control_len==2 && fx_u16>=1 && fx_u16<=12817)begin fx_delay<=fx_u16[13:0];fx_pulse<=1;end
                    8'h2a:if(FX_EN && control_len==2 && fx_u16<=24576)begin fx_feedback<=fx_u16;fx_pulse<=1;end
                    8'h2b:if(FX_EN && control_len==2 && fx_u16<=32768)begin fx_wet<=fx_u16;fx_pulse<=1;end
                    8'h44:if(FX_EN && control_len==0)fx_pulse<=1;
                    // 0x10..0x12 remain reserved for score transfer. Matrix
                    // controls deliberately use a separate namespace.
                    8'h57:if(LIVE_TOOLS && control_len==1 && d0>=1 && d0<=3)begin
                        matrix_layout<=d0[1:0];matrix_remote<=0;matrix_lease<=0;matrix_pulse<=1;
                        remote_gate<=0;gate_lease<=0;cmd_stop<=1;set_expression<=1;expression_val<=0;
                        if(stat_volume>2)begin set_volume<=1;volume_val<=2;end
                    end
                    8'h20:if(MATRIX_EN && control_len==1 && (d0>=1 && d0<=3))begin
                        matrix_layout<=d0[1:0];matrix_remote<=0;matrix_lease<=0;matrix_pulse<=1;
                    end
                    8'h21:if(MATRIX_EN && control_len==5 && rx_fifth[7:3]==0 &&
                        (matrix_layout>=1 && matrix_layout<=3))begin
                        matrix_remote<={control_fifth[2:0],control_data[7:0],control_data[15:8],control_data[23:16],control_data[31:24]};
                        matrix_lease<=GATE_TICKS;matrix_pulse<=1;
                    end
                    8'h43:if(MATRIX_EN && control_len==0)matrix_pulse<=1;
                    // Explicit demo controls, little-endian 16-bit payloads.
                    // Durations are samples at 52.5 MHz / 1024, not milliseconds.
                    8'h22:if(MATRIX_EN && control_len==1 && d0<2)begin
                        demo_enable<=d0[0];matrix_pulse<=1;
                        if(!d0[0])demo_bend<=0;
                    end
                    8'h23:if(MATRIX_EN && control_len==2 &&
                        $signed({control_data[7:0],control_data[15:8]})>=-16'sd3575 &&
                        $signed({control_data[7:0],control_data[15:8]})<=16'sd4013)begin
                        if(control_local)demo_enable<=1;
                        demo_bend<={control_data[7:0],control_data[15:8]};matrix_pulse<=1;
                    end
                    8'h24:if(MATRIX_EN && control_len==2)begin demo_a<={control_data[7:0],control_data[15:8]};matrix_pulse<=1;end
                    8'h25:if(MATRIX_EN && control_len==2)begin demo_d<={control_data[7:0],control_data[15:8]};matrix_pulse<=1;end
                    8'h26:if(MATRIX_EN && control_len==2)begin demo_s<={control_data[7:0],control_data[15:8]};matrix_pulse<=1;end
                    8'h27:if(MATRIX_EN && control_len==2)begin demo_r<={control_data[7:0],control_data[15:8]};matrix_pulse<=1;end
                    C_EXPRESSION:if(EXPRESSION_EN && control_len==1 && d0<2)begin
                        set_expression<=1;expression_val<=d0[0];
                    end
                    C_TIMBRE: if (control_len >= 8'd1) begin
                        timbre_val <= d0[1:0];
                        set_timbre <= 1'b1;
                    end
                    C_VOLUME: if (control_len >= 8'd1) begin
                        volume_val <= (d0 > 8'd7) ? 3'd7 : d0[2:0];
                        set_volume <= 1'b1;
                    end
                    C_PLAY:  cmd_play  <= 1'b1;
                    C_PAUSE: cmd_pause <= 1'b1;
                    C_STOP: begin
                        matrix_remote<=0;matrix_lease<=0;matrix_pulse<=MATRIX_EN;
                        cmd_stop <= 1'b1;
                        remote_gate <= 21'd0; gate_lease <= 0;
                    end
                    C_GATE: if (control_len == 8'd3 && control_data[7:5] == 3'd0) begin
                        // DATA = bits[7:0], bits[15:8], {3'b0,bits[20:16]}.
                        remote_gate <= {control_data[4:0],control_data[15:8],control_data[23:16]};
                        gate_lease <= GATE_TICKS;
                    end
                    C_SONG:  if (control_len >= 8'd1) begin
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
    localparam integer KEY_GAP   = CLK_HZ / 50;       // 20 ms 最小间隔

    // 从“满周期”起步，否则复位后的第一个时钟就会立刻触发一次心跳，
    // 上电瞬间多发一帧状态。
    reg [24:0] st_cnt = ST_PERIOD[24:0] - 1'b1;
    reg [24:0] pg_cnt = PG_PERIOD[24:0] - 1'b1;
    reg [20:0] keys_prev = 21'd0;
    reg [20:0] key_gap = 21'd0;
    reg[34:0]matrix_prev;reg[20:0]matrix_gap;
    reg[2:0]matrix_prev_mode;

    always @(posedge clk) begin
        if (rst) begin
            st_cnt <= ST_PERIOD[24:0] - 1'b1;
            req_tune<=0;req_matrix<=0;req_practice<=0;req_diagnostic<=0;req_recording<=0;
            req_fx<=0;
            req_rv<=0;
            req_rv_extra<=0;
            matrix_prev<=0;matrix_gap<=0;matrix_prev_mode<=0;
            pg_cnt <= PG_PERIOD[24:0] - 1'b1;
            keys_prev <= 21'd0; key_gap <= 21'd0;
            req_pong <= 1'b0; req_status <= 1'b0;
            req_key <= 1'b0; req_prog <= 1'b0;
        end else begin
            req_recording<=LIVE_TOOLS && ((req_recording && !take_recording) || recording_query || record_changed || st_cnt==0);
            req_diagnostic<=LIVE_TOOLS && ((req_diagnostic && !take_diagnostic) || diagnostic_pulse || test_changed || st_cnt==0);
            req_matrix<=MATRIX_EN && ((req_matrix && !take_matrix) || matrix_pulse || st_cnt==0);
            req_fx<=FX_EN && ((req_fx && !take_fx) || fx_pulse || st_cnt==0);
            req_practice<=PRACTICE_EN && ((req_practice && !take_practice) || practice_changed || st_cnt==0);
            req_tune<=LOCAL_UI && ((req_tune && !take_tune) || tune_settle[2] || st_cnt==0);
            req_rv<=REVERB_EN && ((req_rv && !take_rv) || rv_pulse || st_cnt==0);
            req_rv_extra<=REVERB_EN && ((req_rv_extra && !take_rv_extra) || rv_extra_pulse || st_cnt==0);
            if(matrix_gap!=0)matrix_gap<=matrix_gap-1'b1;
            if(MATRIX_EN && matrix_gap==0 && (matrix_prev!=tele_keys || matrix_prev_mode!={tele_active,tele_layout}))begin
                matrix_prev<=tele_keys;matrix_prev_mode<={tele_active,tele_layout};
                matrix_gap<=KEY_GAP;req_matrix<=1;
            end
            st_cnt <= (st_cnt == 25'd0) ? ST_PERIOD[24:0] - 1'b1 : st_cnt - 1'b1;
            pg_cnt <= (pg_cnt == 25'd0) ? PG_PERIOD[24:0] - 1'b1 : pg_cnt - 1'b1;
            // 置位与清除都发生在这里，保证每个请求只有单一驱动源。
            req_pong   <= (req_pong & ~take_pong) | ping_pulse;
            req_status <= (req_status & ~take_status) | status_pulse |
                          (st_cnt == 25'd0);
            req_prog   <= (req_prog & ~take_prog) |
                          (pg_cnt == 25'd0 && stat_auto);
            req_key    <= req_key & ~take_key;
            req_spec   <= (req_spec & ~take_spec) | spec_ready | spec_pulse;
            if (key_gap != 21'd0) key_gap <= key_gap - 1'b1;
            if ((stat_keys != keys_prev) && key_gap == 21'd0) begin
                // Remember the last NOTIFIED state. A short press/release
                // inside the throttle window must send its final state later.
                keys_prev <= stat_keys;
                req_key  <= 1'b1;
                key_gap  <= KEY_GAP[20:0];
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
    localparam FK_PONG = 4'd0, FK_STATUS = 4'd1, FK_KEY = 4'd2,
               FK_PROG = 4'd3, FK_SPEC = 4'd4, FK_MATRIX=4'd5, FK_FX=4'd6, FK_RV=4'd7,FK_RV_EXTRA=4'd8,FK_TUNE=4'd9,FK_PRACTICE=4'd10,FK_DIAGNOSTIC=4'd11,FK_XY=4'd12,FK_RECORD_STATUS=4'd13,FK_RECORD_DATA=4'd14;
    localparam TS_IDLE=3'd0,TS_LOAD=3'd1,TS_WAIT=3'd2,TS_SEND=3'd3,TS_PREFETCH=3'd4;

    reg [2:0]  ts;
    reg [3:0]  tx_kind;
    reg [7:0]  tx_cmd_r;
    reg [7:0]  tx_len_r;
    reg [6:0]  tx_idx;
    reg [7:0]  crc_acc;
    reg        tx_wait_seen;
    reg [13:0] tx_wait_cnt;

    wire tx_pending = req_recording | (record_ready && !record_take) | req_diagnostic | (xy_ready && !xy_take) | req_practice | req_pong | req_status | req_key | req_prog | req_spec | req_matrix | req_fx | req_rv | req_rv_extra | req_tune;
    reg[79:0]tune_snapshot;
    reg[111:0]fx_snapshot;
    reg[63:0]rv_snapshot;
    reg[63:0]rv_extra_snapshot;
    reg[175:0]matrix_snapshot;

    // 频谱帧第 i 个数据字节取自快照缓冲。
    wire [8:0] tx_spec_base = ({2'b0, tx_idx} - 9'd3) * 9'd8;

    wire [7:0] voices   = pop21(stat_keys);
    wire [7:0] flags    = EXPRESSION_EN ? {3'b0,1'b1,stat_expression_active,stat_expression,stat_paused,stat_auto} : {6'b0, stat_paused, stat_auto};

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
                        FK_RECORD_STATUS:cur=record_snapshot[(tx_idx-3)*8+:8];
                        FK_RECORD_DATA:case(tx_idx)
                         3:cur=1;4:cur=record_id[7:0];5:cur=record_id[15:8];
                         6:cur=record_offset[7:0];7:cur=record_offset[15:8];8:cur={6'd0,record_offset[17:16]};9:cur={1'b0,record_count};
                         default:cur=record_data;
                        endcase
                        FK_PRACTICE:cur=practice_snapshot[(tx_idx-3)*8+:8];
                        FK_TUNE:cur=tune_snapshot[(tx_idx-3)*8+:8];
                        FK_FX:cur=fx_snapshot[(tx_idx-3)*8+:8];
                        FK_DIAGNOSTIC:cur=diagnostic_snapshot[(tx_idx-3)*8+:8];
                        FK_XY:case(tx_idx)
                         3:cur=1;4:cur=xy_sequence_snapshot;5:cur={6'd0,xy_chunk};6:cur=4;
                         default:cur=xy_data;
                        endcase
                        FK_RV:cur=rv_snapshot[(tx_idx-3)*8+:8];
                        FK_RV_EXTRA:cur=rv_extra_snapshot[(tx_idx-3)*8+:8];
                        FK_MATRIX:cur=matrix_snapshot[(tx_idx-3)*8+:8];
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
                            4'd0: cur = stat_keys[7:0];
                            4'd1: cur = stat_keys[15:8];
                            4'd2: cur = {3'b0, stat_keys[20:16]};
                            default: cur = 8'h00;
                        endcase
                        FK_PROG: case (tx_idx - 7'd3)
                            4'd0: cur = stat_elapsed[7:0];
                            4'd1: cur = {4'b0, stat_elapsed[15:8]};
                            4'd2: cur = stat_elapsed[19:16];
                            default: cur = 8'h00;
                        endcase
                        FK_SPEC: cur = spec_buf[tx_spec_base[7:0] +: 8];
                        default: cur = 8'h00;
                    endcase
                end
            end
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            ts <= TS_IDLE; tx_start <= 1'b0;
            take_tune<=0;tune_snapshot<=0;take_practice<=0;practice_snapshot<=0;take_diagnostic<=0;diagnostic_snapshot<=0;xy_take<=0;xy_chunk<=0;xy_sequence_snapshot<=0;
            take_matrix<=0;matrix_snapshot<=0;take_recording<=0;record_take<=0;record_snapshot<=0;
            take_fx<=0;fx_snapshot<=0;
            take_rv<=0;rv_snapshot<=0;
            take_rv_extra<=0;rv_extra_snapshot<=0;
            tx_idx <= 7'd0; crc_acc <= 8'd0; tx_wait_seen <= 1'b0;
            tx_kind <= FK_STATUS; tx_cmd_r <= 8'h00; tx_len_r <= 8'd0;
            tx_wait_cnt <= 14'd0;
            take_pong <= 1'b0; take_status <= 1'b0;
            take_key <= 1'b0; take_prog <= 1'b0; take_spec <= 1'b0;
        end else begin
            tx_start <= 1'b0;
            take_tune<=0;take_matrix<=0;take_practice<=0;take_diagnostic<=0;xy_take<=0;take_recording<=0;record_take<=0;
            take_fx<=0;
            take_rv<=0;
            take_rv_extra<=0;
            take_pong <= 1'b0; take_status <= 1'b0;
            take_key <= 1'b0; take_prog <= 1'b0; take_spec <= 1'b0;
            case (ts)
                TS_IDLE: if (tx_pending) begin
                    if (req_pong) begin
                        tx_kind <= FK_PONG;  tx_cmd_r <= 8'hC0; tx_len_r <= 8'd4;
                        take_pong <= 1'b1;
                    end else if(req_recording)begin
                        tx_kind<=FK_RECORD_STATUS;tx_cmd_r<=8'h8e;tx_len_r<=24;take_recording<=1;record_snapshot<=record_status;
                    end else if(record_ready && !record_take)begin
                        tx_kind<=FK_RECORD_DATA;tx_cmd_r<=8'h8f;tx_len_r<=7+record_count;
                    end else if(req_diagnostic)begin
                        tx_kind<=FK_DIAGNOSTIC;tx_cmd_r<=8'h8c;tx_len_r<=8;take_diagnostic<=1;diagnostic_snapshot<=test_status;
                    end else if(req_practice)begin
                        tx_kind<=FK_PRACTICE;tx_cmd_r<=8'h8b;tx_len_r<=20;take_practice<=1;practice_snapshot<=practice_status;
                    end else if(req_tune)begin
                        tx_kind<=FK_TUNE;tx_cmd_r<=8'h8a;tx_len_r<=10;take_tune<=1;
                        tune_snapshot<={2'd0,menu_note,5'd0,menu_item,5'd0,menu_category,6'd0,menu_page,
                          7'd0,saved_valid,note_read,2'd0,note_query,8'h03,8'd1};
                    end else if(req_matrix)begin
                        tx_kind<=FK_MATRIX;tx_cmd_r<=8'h86;tx_len_r<=22;take_matrix<=1;
                        matrix_snapshot<={demo_r,demo_s,demo_d,demo_a,demo_bend,7'd0,demo_enable,5'd0,tele_keys[34:32],tele_keys[31:0],
                            2'd0,tele_waiting,2'd0,matrix_count_s2,6'd0,tele_timbre,
                            5'd0,(PHYSICAL_SEMITONES!=0),tele_expression,tele_active,6'd0,tele_layout,8'd5};
                    end else if(req_fx)begin
                        tx_kind<=FK_FX;tx_cmd_r<=8'h87;tx_len_r<=14;take_fx<=1;
                        fx_snapshot<={stat_fx_wet,2'd0,stat_fx_delay,fx_wet,fx_feedback,2'd0,fx_delay,
                            6'd0,stat_fx_overrun,stat_fx_active,7'd0,fx_enable,8'h03,8'd1};
                    end else if(req_rv)begin
                        tx_kind<=FK_RV;tx_cmd_r<=8'h88;tx_len_r<=8;take_rv<=1;
                        rv_snapshot<={stat_rv_wet,rv_wet,6'd0,stat_rv_overrun,stat_rv_active,
                            7'd0,rv_enable,8'd1,8'd1};
                    end else if(req_rv_extra)begin
                        tx_kind<=FK_RV_EXTRA;tx_cmd_r<=8'h89;tx_len_r<=8;take_rv_extra<=1;
                        rv_extra_snapshot<={8'd0,8'd4,6'd0,stat_rv_damping,6'd0,stat_rv_decay,
                            6'd0,rv_damping,6'd0,rv_decay,8'd1,8'd1};
                    end else if (req_status) begin
                        tx_kind <= FK_STATUS; tx_cmd_r <= 8'h81; tx_len_r <= 8'd8;
                        take_status <= 1'b1;
                    end else if (req_key) begin
                        tx_kind <= FK_KEY;   tx_cmd_r <= 8'h82; tx_len_r <= 8'd3;
                        take_key <= 1'b1;
                    end else if (req_spec) begin
                        tx_kind <= FK_SPEC;  tx_cmd_r <= 8'h84; tx_len_r <= 8'd21;
                        take_spec <= 1'b1;
                    end else if(xy_ready && !xy_take)begin
                        tx_kind<=FK_XY;tx_cmd_r<=8'h8d;tx_len_r<=36;xy_sequence_snapshot<=xy_sequence;
                    end else begin
                        tx_kind <= FK_PROG;  tx_cmd_r <= 8'h83; tx_len_r <= 8'd3;
                        take_prog <= 1'b1;
                    end
                    tx_idx <= 7'd0;
                    crc_acc <= 8'd0;
                    tx_wait_cnt <= 14'd0;
                    ts <= TS_PREFETCH;
                end
                TS_PREFETCH:ts<=TS_LOAD;
                TS_LOAD: begin
                    tx_byte  <= cur;
                    ts <= TS_SEND;
                end
                TS_SEND: begin
                    tx_start <= 1'b1;
                    tx_wait_seen <= 1'b0;
                    tx_wait_cnt <= 14'd0;
                    // A5 不参与校验，最后一个字节本身就是校验值。
                    if (tx_idx >= 7'd1 && tx_idx <= tx_len_r + 7'd2)
                        crc_acc <= crc8_step(crc_acc, tx_byte);
                    ts <= TS_WAIT;
                end
                TS_WAIT: begin
                    tx_wait_cnt <= tx_wait_cnt + 1'b1;
                    if (tx_busy) tx_wait_seen <= 1'b1;
                    // 超时兜底：一个字节在 115200 下约 4557 个时钟，
                    // 8000 个时钟还没发完就强制推进，避免死等。
                    else if (tx_wait_seen || tx_wait_cnt == 14'd8000) begin
                        if (tx_idx == tx_len_r + 7'd3)begin
                            ts<=TS_IDLE;
                            if(tx_kind==FK_RECORD_DATA)record_take<=1;
                            if(tx_kind==FK_XY)begin
                             if(xy_chunk==3)begin xy_chunk<=0;xy_take<=1;end else xy_chunk<=xy_chunk+1'b1;
                            end
                        end
                        else begin
                            tx_idx <= tx_idx + 1'b1;
                            ts <= TS_PREFETCH;
                        end
                    end
                end
                default: ts <= TS_IDLE;
            endcase
        end
    end
endmodule
