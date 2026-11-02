module natural35_scope_hdmi #(parameter MAX_TOUCH=4,parameter MATRIX_EN=0,parameter MENU_EN=0)(
    input hdmi_clk,input[113:0]ui_data,input[205:0]practice_data,
    input touch_clk, input touch_rst, input [1007:0] touch_data,
    input [MAX_TOUCH*21-1:0] touch_points,
    input [11:0] touch_status,
    input[1:0]matrix_layout,input[34:0]matrix_keys,
    input ext_rst,
    input [20:0] keys,
    input [7:0] amp,input [5:0] output_db,input[34:0]sounding_keys,
    input sample_toggle,
    input signed[15:0]audio_pcm,input audio_valid,
    input [1:0] timbre,
    input auto_mode,
    input song_sel,
    input [19:0] elapsed_ms,
    input [19:0] total_ms,
    input [10:0] progress_px,
    // 串口频谱遥测用的握手口。idx/req 来自音频时钟域，data/ack 是像素时钟域
    // 的寄存器，由调用方用两级同步器取回（见 src/uart/spec_snapshot.v）。
    input  [4:0]  spec_idx_i,
    input         spec_req_i,
    output [7:0]  spec_data_o,
    output        spec_ack_o,
    output tmds_clk_n_0,
    output tmds_clk_p_0,
    output [2:0] tmds_d_n_0,
    output [2:0] tmds_d_p_0
);

    localparam X_START  = 14'd44;
    localparam BAR_PITCH= 14'd34;
    localparam BAR_W    = 14'd26;
    localparam Y_TOP    = 14'd400;
    localparam Y_BOT    = 14'd656;
    localparam LABEL_Y  = 14'd676;
    localparam PANEL_X0 = 14'd20;
    localparam PANEL_X1 = 14'd1260;
    localparam PANEL_Y0 = 14'd380;
    localparam PANEL_Y1 = 14'd710;

    localparam [23:0] COL_BG     = 24'h080C12;
    localparam [23:0] COL_PANEL  = 24'h0F1822;
    localparam [23:0] COL_GRID   = 24'h1C3040;
    localparam [23:0] COL_TRACK  = 24'h152230;
    localparam [23:0] COL_BAR    = 24'h00D8FF;
    localparam [23:0] COL_LABEL  = 24'hC8D8E8;

    localparam TOUCH_BASE=1020+MAX_TOUCH*21;
    wire [TOUCH_BASE+78+114+206-1:0] touch_front;
    wire[205:0]practice_front=touch_front[TOUCH_BASE+78+114+:206];
    wire[113:0]ui_front=touch_front[TOUCH_BASE+78+:114];

    wire pixel_clk;
    wire pixel_clk_5x;
    wire pll_lock;
    wire hdmi_rst;

    Gowin_PLL_HDMI pll_inst(
        .lock(pll_lock),
        .clkout0(pixel_clk),
        .clkout1(pixel_clk_5x),
        .clkin(hdmi_clk)
    );

    reset_sync reset_inst(
        .clk(pixel_clk),
        .rst_n(ext_rst),
        .lock(pll_lock),
        .rst(hdmi_rst)
    );

    wire [13:0] pixel_x;
    wire [13:0] pixel_y;
    wire video_vsync;
    wire video_hsync;
    wire video_den;
    wire [13:0] timing_h_pos,timing_v_pos;
    // Fixed720p: visible origin is sync+backporch=(40+220,5+20).
    // Decode the counters directly, without visible-range and x/y subtractors.
    // Exactly the same first-visible-pixel commit pulse, with fewer logic levels.
    wire frame_commit_raw=timing_h_pos==14'd260 && timing_v_pos==14'd25;
    reg frame_commit_q;
    always @(posedge pixel_clk)if(hdmi_rst)frame_commit_q<=0;else frame_commit_q<=frame_commit_raw;
    wire touch_frame_commit=MENU_EN?frame_commit_q:frame_commit_raw;

    video_timing_ctrl #(.OUTPUT_PIPELINE(MENU_EN)) video_timing_inst(
        .pixel_clock(pixel_clk),
        .reset(hdmi_rst),
        .ext_sync(1'b0),
        .timing_h_pos(timing_h_pos),
        .timing_v_pos(timing_v_pos),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .video_vsync(video_vsync),
        .video_hsync(video_hsync),
        .video_den(video_den),
        .video_line_start()
    );

    reg [1:0] toggle_sync;
    wire sample_edge = toggle_sync[1] ^ toggle_sync[0];

    always @(posedge pixel_clk) begin
        if(hdmi_rst)
            toggle_sync <= 2'b00;
        else
            toggle_sync <= {toggle_sync[0], sample_toggle};
    end

    // Physical 74HC165 scan order -> pitch order C3..B5.
    function [4:0] pitch_source;
        input [4:0] p;
        begin
            case(p)
                5'd0:  pitch_source=5'd4;   // C3
                5'd1:  pitch_source=5'd5;   // D3
                5'd2:  pitch_source=5'd6;   // E3
                5'd3:  pitch_source=5'd0;   // F3
                5'd4:  pitch_source=5'd1;   // G3
                5'd5:  pitch_source=5'd2;   // A3
                5'd6:  pitch_source=5'd3;   // B3
                5'd7:  pitch_source=5'd11;  // C4
                5'd8:  pitch_source=5'd12;  // D4
                5'd9:  pitch_source=5'd13;  // E4
                5'd10: pitch_source=5'd7;   // F4
                5'd11: pitch_source=5'd8;   // G4
                5'd12: pitch_source=5'd9;   // A4
                5'd13: pitch_source=5'd10;  // B4
                5'd14: pitch_source=5'd18;  // C5
                5'd15: pitch_source=5'd19;  // D5
                5'd16: pitch_source=5'd20;  // E5
                5'd17: pitch_source=5'd14;  // F5
                5'd18: pitch_source=5'd15;  // G5
                5'd19: pitch_source=5'd16;  // A5
                default: pitch_source=5'd17; // B5
            endcase
        end
    endfunction

    // Integer equal-tempered frequencies, three digits under each bar.
    function [3:0] freq_digit;input[5:0]idx;input[1:0]sel;begin case(idx)
      6'd0:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd0;2'd2:freq_digit=4'd6;2'd3:freq_digit=4'd5;endcase
      6'd1:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd0;2'd2:freq_digit=4'd7;2'd3:freq_digit=4'd3;endcase
      6'd2:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd0;2'd2:freq_digit=4'd8;2'd3:freq_digit=4'd2;endcase
      6'd3:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd0;2'd2:freq_digit=4'd8;2'd3:freq_digit=4'd7;endcase
      6'd4:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd0;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd8;endcase
      6'd5:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd1;2'd3:freq_digit=4'd0;endcase
      6'd6:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd2;2'd3:freq_digit=4'd3;endcase
      6'd7:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd3;2'd3:freq_digit=4'd1;endcase
      6'd8:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd4;2'd3:freq_digit=4'd7;endcase
      6'd9:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd6;2'd3:freq_digit=4'd5;endcase
      6'd10:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd7;2'd3:freq_digit=4'd5;endcase
      6'd11:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd6;endcase
      6'd12:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd2;2'd2:freq_digit=4'd2;2'd3:freq_digit=4'd0;endcase
      6'd13:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd2;2'd2:freq_digit=4'd4;2'd3:freq_digit=4'd7;endcase
      6'd14:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd2;2'd2:freq_digit=4'd6;2'd3:freq_digit=4'd2;endcase
      6'd15:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd2;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd4;endcase
      6'd16:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd3;2'd2:freq_digit=4'd3;2'd3:freq_digit=4'd0;endcase
      6'd17:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd3;2'd2:freq_digit=4'd4;2'd3:freq_digit=4'd9;endcase
      6'd18:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd3;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd2;endcase
      6'd19:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd4;2'd2:freq_digit=4'd4;2'd3:freq_digit=4'd0;endcase
      6'd20:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd4;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd4;endcase
      6'd21:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd5;2'd2:freq_digit=4'd2;2'd3:freq_digit=4'd3;endcase
      6'd22:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd5;2'd2:freq_digit=4'd8;2'd3:freq_digit=4'd7;endcase
      6'd23:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd6;2'd2:freq_digit=4'd5;2'd3:freq_digit=4'd9;endcase
      6'd24:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd6;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd8;endcase
      6'd25:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd7;2'd2:freq_digit=4'd8;2'd3:freq_digit=4'd4;endcase
      6'd26:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd8;2'd2:freq_digit=4'd8;2'd3:freq_digit=4'd0;endcase
      6'd27:case(sel)2'd0:freq_digit=4'd0;2'd1:freq_digit=4'd9;2'd2:freq_digit=4'd8;2'd3:freq_digit=4'd8;endcase
      6'd28:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd0;2'd2:freq_digit=4'd4;2'd3:freq_digit=4'd7;endcase
      6'd29:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd1;2'd2:freq_digit=4'd7;2'd3:freq_digit=4'd5;endcase
      6'd30:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd3;2'd2:freq_digit=4'd1;2'd3:freq_digit=4'd9;endcase
      6'd31:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd3;2'd2:freq_digit=4'd9;2'd3:freq_digit=4'd7;endcase
      6'd32:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd5;2'd2:freq_digit=4'd6;2'd3:freq_digit=4'd8;endcase
      6'd33:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd7;2'd2:freq_digit=4'd6;2'd3:freq_digit=4'd0;endcase
      6'd34:case(sel)2'd0:freq_digit=4'd1;2'd1:freq_digit=4'd9;2'd2:freq_digit=4'd7;2'd3:freq_digit=4'd6;endcase
      default:freq_digit=0;endcase end endfunction

    function [4:0] digit_row;
        input [3:0] d;
        input [2:0] row;
        begin
            case(d)
                4'd0: case(row) 3'd0:digit_row=5'b01110;3'd1:digit_row=5'b10001;3'd2:digit_row=5'b10011;3'd3:digit_row=5'b10101;3'd4:digit_row=5'b11001;3'd5:digit_row=5'b10001;default:digit_row=5'b01110; endcase
                4'd1: case(row) 3'd0:digit_row=5'b00100;3'd1:digit_row=5'b01100;3'd2:digit_row=5'b00100;3'd3:digit_row=5'b00100;3'd4:digit_row=5'b00100;3'd5:digit_row=5'b00100;default:digit_row=5'b01110; endcase
                4'd2: case(row) 3'd0:digit_row=5'b01110;3'd1:digit_row=5'b10001;3'd2:digit_row=5'b00001;3'd3:digit_row=5'b00010;3'd4:digit_row=5'b00100;3'd5:digit_row=5'b01000;default:digit_row=5'b11111; endcase
                4'd3: case(row) 3'd0:digit_row=5'b11110;3'd1:digit_row=5'b00001;3'd2:digit_row=5'b00001;3'd3:digit_row=5'b01110;3'd4:digit_row=5'b00001;3'd5:digit_row=5'b00001;default:digit_row=5'b11110; endcase
                4'd4: case(row) 3'd0:digit_row=5'b00010;3'd1:digit_row=5'b00110;3'd2:digit_row=5'b01010;3'd3:digit_row=5'b10010;3'd4:digit_row=5'b11111;3'd5:digit_row=5'b00010;default:digit_row=5'b00010; endcase
                4'd5: case(row) 3'd0:digit_row=5'b11111;3'd1:digit_row=5'b10000;3'd2:digit_row=5'b10000;3'd3:digit_row=5'b11110;3'd4:digit_row=5'b00001;3'd5:digit_row=5'b00001;default:digit_row=5'b11110; endcase
                4'd6: case(row) 3'd0:digit_row=5'b01110;3'd1:digit_row=5'b10000;3'd2:digit_row=5'b10000;3'd3:digit_row=5'b11110;3'd4:digit_row=5'b10001;3'd5:digit_row=5'b10001;default:digit_row=5'b01110; endcase
                4'd7: case(row) 3'd0:digit_row=5'b11111;3'd1:digit_row=5'b00001;3'd2:digit_row=5'b00010;3'd3:digit_row=5'b00100;3'd4:digit_row=5'b01000;3'd5:digit_row=5'b01000;default:digit_row=5'b01000; endcase
                4'd8: case(row) 3'd0:digit_row=5'b01110;3'd1:digit_row=5'b10001;3'd2:digit_row=5'b10001;3'd3:digit_row=5'b01110;3'd4:digit_row=5'b10001;3'd5:digit_row=5'b10001;default:digit_row=5'b01110; endcase
                default: case(row) 3'd0:digit_row=5'b01110;3'd1:digit_row=5'b10001;3'd2:digit_row=5'b10001;3'd3:digit_row=5'b01111;3'd4:digit_row=5'b00001;3'd5:digit_row=5'b00001;default:digit_row=5'b01110; endcase
            endcase
        end
    endfunction

    function digit_pixel;
        input [3:0] d;
        input [13:0] px;
        input [13:0] py;
        input [13:0] bx;
        input [13:0] by;
        reg [4:0] row_bits;
        begin
            digit_pixel = 1'b0;
            if((px >= bx) && (px < (bx + 14'd5)) &&
               (py >= by) && (py < (by + 14'd7))) begin
                row_bits = digit_row(d, (py - by));
                digit_pixel = row_bits[4 - (px - bx)];
            end
        end
    endfunction

    reg [7:0] bar_level [0:34];
    // Top edge of each bar, precomputed so the per-pixel path is a compare only.
    reg [13:0] bar_top_r [0:34];

    // 拉平成一个向量便于跨时钟域：第 i 个音高的电平在 [8*i +: 8]。
    // Legacy telemetry still reports the middle C3..B5 columns.
    wire[167:0]bar_levels={bar_level[27],bar_level[26],bar_level[25],bar_level[24],bar_level[23],bar_level[22],bar_level[21],bar_level[20],bar_level[19],bar_level[18],bar_level[17],bar_level[16],bar_level[15],bar_level[14],bar_level[13],bar_level[12],bar_level[11],bar_level[10],bar_level[9],bar_level[8],bar_level[7]};

    wire [7:0] spec_data_pix;
    spec_snapshot u_spec_snapshot(
        .pixel_clk(pixel_clk),
        .levels(bar_levels),
        .idx_async(spec_idx_i),
        .req_async(spec_req_i),
        .data_pix(spec_data_pix),
        .ack_pix(spec_ack_o)
    );
    assign spec_data_o = spec_data_pix;

    // NOTE_GAIN in synth21.v tapers the upper octaves (B5 sits at 31% of the
    // low octave), which would show up as much shorter bars for high keys, so
    // lift those keys back up. The physical-model timbre (2) uses a flat
    // KS_NOTE_GAIN and needs no lift.
    function [1:0] octave_lift;
        input [4:0] idx;
        begin
            case(idx)
                5'd7,5'd8,5'd9,5'd10,5'd11,5'd12,5'd13: octave_lift = 2'd2;
                5'd14,5'd15,5'd16,5'd17,5'd18,5'd19,5'd20: octave_lift = 2'd3;
                default: octave_lift = 2'd1;
            endcase
        end
    endfunction

    function [7:0] boost_level;
        input [7:0] lvl;
        input [4:0] idx;
        reg [9:0] lifted;
        begin
            lifted = (timbre == 2'd2)
                   ? {2'b00, lvl}
                   : {2'b00, lvl} * {8'd0, octave_lift(idx)};
            boost_level = (lifted > 10'd255) ? 8'hFF : lifted[7:0];
        end
    endfunction

    integer level_i;
    reg [4:0] level_src;
    reg [7:0] level_target;
    reg [7:0] level_delta;
    reg [7:0] level_next;
    reg [13:0] top_calc;

    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            for(level_i=0; level_i<35; level_i=level_i+1) begin
                bar_level[level_i] <= 8'd0;
                bar_top_r[level_i] <= Y_BOT + 14'd1;
            end
        end else if(sample_edge) begin
            for(level_i=0; level_i<35; level_i=level_i+1) begin
                // Height is derived from the level latched at the previous
                // update, so the multiply/subtract chain is not stacked behind
                // the envelope update in the same cycle. One update is 2.7 ms.
                top_calc = {6'd0,bar_level[level_i]};
                if(bar_level[level_i] == 8'd0)
                    bar_top_r[level_i] <= Y_BOT + 14'd1;
                else
                    bar_top_r[level_i] <= Y_BOT - top_calc;

                level_src = pitch_source(level_i);
                level_target = touch_front[TOUCH_BASE+level_i] ? amp : 8'd0;
                if(level_target > bar_level[level_i]) begin
                    level_delta = level_target - bar_level[level_i];
                    level_next = bar_level[level_i] + (level_delta >> 1) + 1'b1;
                end else if(bar_level[level_i] > 8'd5) begin
                    level_next = bar_level[level_i] - ((bar_level[level_i] >> 3) + 1'b1);
                end else begin
                    level_next = 8'd0;
                end
                bar_level[level_i] <= level_next;
            end
        end
    end

    reg [13:0] draw_x,draw_y;
    always @(posedge pixel_clk) begin draw_x<=pixel_x; draw_y<=pixel_y; end
    // Decode X alongside draw_x, then reduce seven bars per group at the
    // existing class-register stage. The color and sync latency stays eight.
    reg [34:0] bar_hit_x_q;
    genvar bar_hit;
    generate for(bar_hit=0;bar_hit<35;bar_hit=bar_hit+1)begin: BAR_HIT
        always @(posedge pixel_clk)
            bar_hit_x_q[bar_hit] <= (pixel_x >= X_START+bar_hit*BAR_PITCH) &&
                (pixel_x < X_START+bar_hit*BAR_PITCH+BAR_W);
    end endgenerate
    integer draw_i;
    reg bar_track_on;
    reg [4:0] bar_fill_groups;
    reg [4:0] bar_fill_groups_q;
    wire bar_fill_on_q=|bar_fill_groups_q;

    always @* begin
        bar_track_on = 1'b0;
        bar_fill_groups = 5'd0;
        for(draw_i=0; draw_i<35; draw_i=draw_i+1) begin
            if(bar_hit_x_q[draw_i] &&
               (draw_y >= Y_TOP) && (draw_y < Y_BOT)) begin
                bar_track_on = 1'b1;
                if(draw_y >= bar_top_r[draw_i])
                    bar_fill_groups[draw_i/7] = 1'b1;
            end
        end
    end

    // Static horizontal glyph rows share one synchronous ROM; latency is unchanged.
    reg [6:0] label_rom [0:2047] /* synthesis syn_romstyle="block_rom" */;
    reg [6:0] label_rows_q;
    reg label_xvalid_q;
    initial $readmemh("rom/natural35_labels.hex",label_rom);
    always @(posedge pixel_clk) begin
        label_rows_q <= label_rom[pixel_x[10:0]];
        label_xvalid_q <= pixel_x[13:11]==3'd0;
    end
    wire [6:0] label_rows;
    genvar label_row;
    generate for(label_row=0;label_row<7;label_row=label_row+1) begin: LABEL_ROW
        assign label_rows[label_row] = label_rows_q[label_row] && (draw_y==LABEL_Y+label_row);
    end endgenerate
    wire label_on = label_xvalid_q && |label_rows;

    wire in_panel = (draw_x >= PANEL_X0) && (draw_x < PANEL_X1) &&
                    (draw_y >= PANEL_Y0) && (draw_y < PANEL_Y1);

    // Status decorations: an AUTO strip along the top edge, the selected song
    // number in the existing digit font, and a progress bar under the labels.
    wire auto_strip = auto_mode && (draw_y >= 14'd380) && (draw_y < 14'd384);
    // The coordinate renderer supplies the upper-right quadrant.
    wire song_digit_on = digit_pixel(song_sel ? 4'd2 : 4'd1, draw_x, draw_y,
                                     14'd1236, 14'd386);
    wire prog_bg = (draw_y >= 14'd700) && (draw_y < 14'd708) &&
                   (draw_x >= PANEL_X0) && (draw_x < PANEL_X1);
    wire prog_fill = prog_bg && (draw_x < (PANEL_X0 + progress_px));
    wire grid_h = (draw_y == Y_TOP) || (draw_y == 14'd451) ||
                  (draw_y == 14'd502) || (draw_y == 14'd553) ||
                  (draw_y == 14'd604) || (draw_y == Y_BOT);
    wire grid_v = (draw_x == 14'd31) || (draw_x == 14'd1250);

    // 颜色优先级链的组合深度太大：draw_x/draw_y 要先穿过 21 组数字标签的
    // 字模查表才能定出颜色，实测在 75 MHz 的 pixel_clk 域里差 0.79 ns。
    // 这里切成两级流水：先寄存每个像素的“类别”，再由类别译码颜色。
    // All color paths and video sync signals have eight matching stages.
    reg in_panel_q, grid_h_q, grid_v_q, bar_track_on_q;
    reg label_on_q, prog_bg_q, prog_fill_q, song_digit_on_q, auto_strip_q;
    always @(posedge pixel_clk) begin
        in_panel_q      <= in_panel;
        grid_h_q        <= grid_h;
        grid_v_q        <= grid_v;
        bar_track_on_q  <= bar_track_on;
        bar_fill_groups_q <= bar_fill_groups;
        label_on_q      <= label_on;
        prog_bg_q       <= prog_bg;
        prog_fill_q     <= prog_fill;
        song_digit_on_q <= song_digit_on;
        auto_strip_q    <= auto_strip;
    end

    reg [23:0] pixel_color_comb;

    always @* begin
        pixel_color_comb = COL_BG;
        if(in_panel_q) begin
            pixel_color_comb = COL_PANEL;
            if(grid_h_q || grid_v_q)
                pixel_color_comb = COL_GRID;
            if(bar_track_on_q)
                pixel_color_comb = COL_TRACK;
            if(bar_fill_on_q)
                pixel_color_comb = COL_BAR;
            if(label_on_q)
                pixel_color_comb = COL_LABEL;
        end
        if(prog_bg_q)
            pixel_color_comb = COL_TRACK;
        if(prog_fill_q)
            pixel_color_comb = COL_BAR;
        if(song_digit_on_q)
            pixel_color_comb = COL_LABEL;
        if(auto_strip_q)
            pixel_color_comb = COL_BAR;
    end

    reg video_vsync_last;
    always @(posedge pixel_clk) begin
        if(hdmi_rst) video_vsync_last<=0;
        else video_vsync_last<=video_vsync;
    end
    touch_snapshot_cdc #(.WIDTH(TOUCH_BASE+78+114+206),.DIRECT_COMMIT(MATRIX_EN)) u_touch_snapshot(
        .src_clk(touch_clk),.src_rst(touch_rst),.src_data({MENU_EN?practice_data:206'd0,MENU_EN?ui_data:114'd0,sounding_keys,output_db,MATRIX_EN?matrix_layout:2'd0,MATRIX_EN?matrix_keys:35'd0,touch_status,touch_points,touch_data}),
        .dst_clk(pixel_clk),.dst_rst(hdmi_rst),
        .request(video_vsync && !video_vsync_last),
        .commit(touch_frame_commit),.front(touch_front));
    wire [23:0] heat_color;
    wire heat_region;
    generate if(!MENU_EN)begin: diagnostic_heatmap
    touch_heatmap u_touch_heatmap(
        .clk(pixel_clk),.rst(hdmi_rst),.x(pixel_x),.y(pixel_y),
        .delta(touch_front[863:0]),.oor(touch_front[971:864]),
        .ready(touch_front[980:972]),.fault(touch_front[989:981]),
        .reason(touch_front[1007:990]),
        .color(heat_color),.region(heat_region));
    end else begin assign heat_color=0;assign heat_region=0;end endgenerate
    reg [23:0] bar_color_p3;
    reg [23:0] bar_delay [4:8];
    wire [23:0] xy_color;
    wire xy_region;
    generate if(!MENU_EN)begin: diagnostic_xy
    touch_xy_view #(.MAX_TOUCH(MAX_TOUCH)) u_touch_xy_view(.clk(pixel_clk),.rst(hdmi_rst),
        .x(pixel_x),.y(pixel_y),.points(touch_front[1008+MAX_TOUCH*21-1:1008]),
        .status(touch_front[1020+MAX_TOUCH*21-1:1008+MAX_TOUCH*21]),
        .color(xy_color),.region(xy_region));
    end else begin assign xy_color=0;assign xy_region=0;end endgenerate
    wire[23:0]matrix_color;wire matrix_region;
    generate if(MATRIX_EN)begin: matrix_view
      natural35_grid_hdmi #(.COMPACT(1)) grid(.clk(pixel_clk),.rst(hdmi_rst),.x(pixel_x),.y(pixel_y),
        .layout(touch_front[TOUCH_BASE+35+:2]),.keys(touch_front[TOUCH_BASE+:35]),.color(matrix_color),.region(matrix_region));
    end else begin: no_matrix_view
      assign matrix_color=0;assign matrix_region=0;
    end endgenerate
    wire live_ink,live_visible;
    wire[7:0]live_x=(pixel_x-14'd64)>>1;
    wire[6:0]live_y=(pixel_y-14'd112)>>2;
    generate if(MENU_EN)begin: live_portrait
     audio_lissajous portrait(.audio_clk(touch_clk),.audio_rst(touch_rst),.pcm(audio_pcm),.valid(audio_valid),
      .pixel_clk(pixel_clk),.pixel_rst(hdmi_rst),.frame_commit(frame_commit_q),.read_x(live_x),.read_y(live_y),.ink(live_ink),.visible(live_visible));
    end else begin assign live_ink=0;assign live_visible=0;end endgenerate
    wire[23:0]wave_color;wire wave_region;
    pcm_wave_hdmi u_wave(.aclk(touch_clk),.arst(touch_rst),.pcm(audio_pcm),.valid(audio_valid),
        .clk(pixel_clk),.rst(hdmi_rst),.commit(touch_frame_commit),.x(pixel_x),.y(pixel_y),
        .color(wave_color),.region(wave_region));
    wire[23:0]ui_color;wire ui_region;
    generate if(MENU_EN)begin: menu_view
      touch_menu_hdmi menu(.clk(pixel_clk),.rst(hdmi_rst),.x(pixel_x),.y(pixel_y),
       .live_ink(live_ink),.live_visible(live_visible),.practice_data(practice_front),.page(ui_front[1:0]),.category(ui_front[4:2]),.item(ui_front[7:5]),.note(ui_front[13:8]),
       .value(ui_front[29:14]),.cursor_x(ui_front[39:30]),.cursor_y(ui_front[49:40]),
       .a_n(ui_front[65:50]),.d_n(ui_front[81:66]),.s_lv(ui_front[97:82]),.r_n(ui_front[113:98]),
       .color(ui_color),.region(ui_region));
    end else begin assign ui_color=0;assign ui_region=0;end endgenerate
    wire [23:0] pixel_color = ui_region?ui_color: wave_region?wave_color:matrix_region?matrix_color:heat_region ? heat_color :
        (!MATRIX_EN && xy_region) ? xy_color : bar_delay[8];
    reg [7:0] den_pipe,hsync_pipe,vsync_pipe;
    integer pipe_i;
    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            bar_color_p3<=COL_BG;
            for(pipe_i=4;pipe_i<=8;pipe_i=pipe_i+1) bar_delay[pipe_i]<=COL_BG;
            den_pipe<=0; hsync_pipe<=0; vsync_pipe<=0;
        end else begin
            bar_color_p3<=pixel_color_comb;
            bar_delay[4]<=bar_color_p3;
            for(pipe_i=5;pipe_i<=8;pipe_i=pipe_i+1) bar_delay[pipe_i]<=bar_delay[pipe_i-1];
            den_pipe<={den_pipe[6:0],video_den};
            hsync_pipe<={hsync_pipe[6:0],video_hsync};
            vsync_pipe<={vsync_pipe[6:0],video_vsync};
        end
    end

    dvi_tx_top dvi_tx_top_inst(
        .pixel_clock(pixel_clk),
        .ddr_bit_clock(pixel_clk_5x),
        .reset(hdmi_rst),
        .den(den_pipe[7]),
        .hsync(hsync_pipe[7]),
        .vsync(vsync_pipe[7]),
        .pixel_data(pixel_color),
        .tmds_clk({tmds_clk_p_0, tmds_clk_n_0}),
        .tmds_d0({tmds_d_p_0[0], tmds_d_n_0[0]}),
        .tmds_d1({tmds_d_p_0[1], tmds_d_n_0[1]}),
        .tmds_d2({tmds_d_p_0[2], tmds_d_n_0[2]})
    );

endmodule
