module touch_scope_hdmi(
    input hdmi_clk,
    input ext_rst,
    input [79:0] filt,
    input [79:0] base,
    input sample_toggle,
    output tmds_clk_n_0,
    output tmds_clk_p_0,
    output [2:0] tmds_d_n_0,
    output [2:0] tmds_d_p_0
);

    localparam X0 = 14'd64;
    localparam X1 = 14'd128;
    localparam X2 = 14'd192;
    localparam X3 = 14'd256;
    localparam X4 = 14'd320;
    localparam X5 = 14'd384;
    localparam X6 = 14'd448;
    localparam X7 = 14'd512;
    localparam Y_AXIS = 14'd40;
    localparam Y_TOP = 10'd40;
    localparam Y_BOT = 10'd320;
    localparam QUARTER_W = 14'd640;
    localparam QUARTER_H = 14'd360;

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
    wire video_line_start;

    video_timing_ctrl video_timing_inst(
        .pixel_clock(pixel_clk),
        .reset(hdmi_rst),
        .ext_sync(1'b0),
        .timing_h_pos(),
        .timing_v_pos(),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .video_vsync(video_vsync),
        .video_hsync(video_hsync),
        .video_den(video_den),
        .video_line_start(video_line_start)
    );

    reg [11:0] latest [0:7];
    reg [2:0] wr_ch;
    reg wr_busy;
    reg [79:0] cap_filt;
    reg [79:0] cap_base;
    reg [1:0] toggle_sync;
    wire sample_edge = toggle_sync[1] ^ toggle_sync[0];

    reg [9:0] cur_filt;
    reg [9:0] cur_base;
    reg signed [11:0] cur_delta;
    reg [11:0] cur_sample;

    always @* begin
        case(wr_ch)
            3'd0: begin cur_filt = cap_filt[9:0];   cur_base = cap_base[9:0];   end
            3'd1: begin cur_filt = cap_filt[19:10]; cur_base = cap_base[19:10]; end
            3'd2: begin cur_filt = cap_filt[29:20]; cur_base = cap_base[29:20]; end
            3'd3: begin cur_filt = cap_filt[39:30]; cur_base = cap_base[39:30]; end
            3'd4: begin cur_filt = cap_filt[49:40]; cur_base = cap_base[49:40]; end
            3'd5: begin cur_filt = cap_filt[59:50]; cur_base = cap_base[59:50]; end
            3'd6: begin cur_filt = cap_filt[69:60]; cur_base = cap_base[69:60]; end
            default: begin cur_filt = cap_filt[79:70]; cur_base = cap_base[79:70]; end
        endcase
    end

    always @* begin
        cur_delta = $signed({2'b00, cur_filt}) - $signed({2'b00, cur_base});
        if(cur_delta < -512)
            cur_sample = 12'd0;
        else if(cur_delta > 511)
            cur_sample = 12'd1023;
        else
            cur_sample = cur_delta[11:0] + 12'd512;
    end

    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            wr_ch <= 3'd0;
            wr_busy <= 1'b0;
            toggle_sync <= 2'b00;
            cap_filt <= 80'd0;
            cap_base <= 80'd0;
            latest[0] <= 12'd512;
            latest[1] <= 12'd512;
            latest[2] <= 12'd512;
            latest[3] <= 12'd512;
            latest[4] <= 12'd512;
            latest[5] <= 12'd512;
            latest[6] <= 12'd512;
            latest[7] <= 12'd512;
        end else begin
            toggle_sync <= {toggle_sync[0], sample_toggle};
            if(sample_edge) begin
                cap_filt <= filt;
                cap_base <= base;
                wr_ch <= 3'd0;
                wr_busy <= 1'b1;
            end else if(wr_busy) begin
                latest[wr_ch] <= cur_sample;
                if(wr_ch == 3'd7)
                    wr_busy <= 1'b0;
                else
                    wr_ch <= wr_ch + 1'b1;
            end
        end
    end

    function [9:0] map_sample_y;
        input [11:0] sample;
        reg [9:0] s;
        reg [9:0] scaled;
        begin
            if(sample >= 12'd1024)
                s = 10'd1023;
            else
                s = sample[9:0];

            scaled = {2'b00, s[9:2]} +
                     {6'b000000, s[9:4]} +
                     {7'b0000000, s[9:5]};
            if(scaled > 10'd280)
                scaled = 10'd280;
            map_sample_y = Y_BOT - scaled;
        end
    endfunction

    reg [9:0] plot_y [0:7];
    reg vsync_r;

    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            plot_y[0] <= Y_BOT;
            plot_y[1] <= Y_BOT;
            plot_y[2] <= Y_BOT;
            plot_y[3] <= Y_BOT;
            plot_y[4] <= Y_BOT;
            plot_y[5] <= Y_BOT;
            plot_y[6] <= Y_BOT;
            plot_y[7] <= Y_BOT;
            vsync_r <= 1'b0;
        end else begin
            vsync_r <= video_vsync;
            if(video_vsync && !vsync_r) begin
                plot_y[0] <= map_sample_y(latest[0]);
                plot_y[1] <= map_sample_y(latest[1]);
                plot_y[2] <= map_sample_y(latest[2]);
                plot_y[3] <= map_sample_y(latest[3]);
                plot_y[4] <= map_sample_y(latest[4]);
                plot_y[5] <= map_sample_y(latest[5]);
                plot_y[6] <= map_sample_y(latest[6]);
                plot_y[7] <= map_sample_y(latest[7]);
            end
        end
    end

    function [4:0] font_row;
        input [3:0] digit;
        input [2:0] row;
        begin
            font_row = 5'b00000;
            case(digit)
                4'd1: case(row)
                    3'd0: font_row = 5'b00100;
                    3'd1: font_row = 5'b01100;
                    3'd2: font_row = 5'b00100;
                    3'd3: font_row = 5'b00100;
                    3'd4: font_row = 5'b00100;
                    3'd5: font_row = 5'b00100;
                    default: font_row = 5'b01110;
                endcase
                4'd2: case(row)
                    3'd0: font_row = 5'b01110;
                    3'd1: font_row = 5'b10001;
                    3'd2: font_row = 5'b00001;
                    3'd3: font_row = 5'b00010;
                    3'd4: font_row = 5'b00100;
                    3'd5: font_row = 5'b01000;
                    default: font_row = 5'b11111;
                endcase
                4'd3: case(row)
                    3'd0: font_row = 5'b11110;
                    3'd1: font_row = 5'b00001;
                    3'd2: font_row = 5'b00001;
                    3'd3: font_row = 5'b01110;
                    3'd4: font_row = 5'b00001;
                    3'd5: font_row = 5'b00001;
                    default: font_row = 5'b11110;
                endcase
                4'd4: case(row)
                    3'd0: font_row = 5'b00010;
                    3'd1: font_row = 5'b00110;
                    3'd2: font_row = 5'b01010;
                    3'd3: font_row = 5'b10010;
                    3'd4: font_row = 5'b11111;
                    3'd5: font_row = 5'b00010;
                    default: font_row = 5'b00010;
                endcase
                4'd5: case(row)
                    3'd0: font_row = 5'b11111;
                    3'd1: font_row = 5'b10000;
                    3'd2: font_row = 5'b10000;
                    3'd3: font_row = 5'b11110;
                    3'd4: font_row = 5'b00001;
                    3'd5: font_row = 5'b00001;
                    default: font_row = 5'b11110;
                endcase
                4'd6: case(row)
                    3'd0: font_row = 5'b01110;
                    3'd1: font_row = 5'b10000;
                    3'd2: font_row = 5'b10000;
                    3'd3: font_row = 5'b11110;
                    3'd4: font_row = 5'b10001;
                    3'd5: font_row = 5'b10001;
                    default: font_row = 5'b01110;
                endcase
                4'd7: case(row)
                    3'd0: font_row = 5'b11111;
                    3'd1: font_row = 5'b00001;
                    3'd2: font_row = 5'b00010;
                    3'd3: font_row = 5'b00100;
                    3'd4: font_row = 5'b01000;
                    3'd5: font_row = 5'b01000;
                    default: font_row = 5'b01000;
                endcase
                default: case(row)
                    3'd0: font_row = 5'b01110;
                    3'd1: font_row = 5'b10001;
                    3'd2: font_row = 5'b10001;
                    3'd3: font_row = 5'b01110;
                    3'd4: font_row = 5'b10001;
                    3'd5: font_row = 5'b10001;
                    default: font_row = 5'b01110;
                endcase
            endcase
        end
    endfunction

    function label_pixel;
        input [3:0] digit;
        input [13:0] px;
        input [13:0] py;
        input [13:0] bx;
        input [13:0] by;
        reg [4:0] row_bits;
        begin
            label_pixel = 1'b0;
            if((px >= bx) && (px < (bx + 14'd10)) &&
               (py >= by) && (py < (by + 14'd14))) begin
                row_bits = font_row(digit, (py - by) >> 1);
                if(row_bits[4 - ((px - bx) >> 1)])
                    label_pixel = 1'b1;
            end
        end
    endfunction

    wire [2:0] segment =
        (pixel_x < X1) ? 3'd0 :
        (pixel_x < X2) ? 3'd1 :
        (pixel_x < X3) ? 3'd2 :
        (pixel_x < X4) ? 3'd3 :
        (pixel_x < X5) ? 3'd4 :
        (pixel_x < X6) ? 3'd5 :
        (pixel_x < X7) ? 3'd6 : 3'd7;

    reg [13:0] x_start;
    reg [9:0] y_start;
    reg [9:0] y_finish;

    always @* begin
        case(segment)
            3'd0: begin x_start = X0; y_start = plot_y[0]; y_finish = plot_y[1]; end
            3'd1: begin x_start = X1; y_start = plot_y[1]; y_finish = plot_y[2]; end
            3'd2: begin x_start = X2; y_start = plot_y[2]; y_finish = plot_y[3]; end
            3'd3: begin x_start = X3; y_start = plot_y[3]; y_finish = plot_y[4]; end
            3'd4: begin x_start = X4; y_start = plot_y[4]; y_finish = plot_y[5]; end
            3'd5: begin x_start = X5; y_start = plot_y[5]; y_finish = plot_y[6]; end
            3'd6: begin x_start = X6; y_start = plot_y[6]; y_finish = plot_y[7]; end
            default: begin x_start = X7; y_start = plot_y[7]; y_finish = plot_y[7]; end
        endcase
    end

    wire [6:0] t_frac = pixel_x[6:0] - x_start[6:0];
    wire signed [11:0] dy_line = $signed({2'b00, y_finish}) -
                                 $signed({2'b00, y_start});
    wire signed [23:0] line_mul = dy_line * $signed({5'b0, t_frac});
    wire signed [23:0] curve_y_full = $signed({2'b00, y_start}) +
                                      (line_mul >>> 6);
    wire [11:0] curve_y = (curve_y_full < 0) ? 12'd0 :
                          (curve_y_full > 320) ? 12'd320 :
                          curve_y_full[11:0];

    reg [13:0] px_a;
    reg [13:0] py_a;
    reg [6:0] t_a;
    reg signed [11:0] dy_a;
    reg [11:0] y_start_a;
    reg in_quarter_a;

    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            px_a <= 14'd0;
            py_a <= 14'd0;
            t_a <= 7'd0;
            dy_a <= 12'sd0;
            y_start_a <= 12'd0;
            in_quarter_a <= 1'b0;
        end else begin
            px_a <= pixel_x;
            py_a <= pixel_y;
            t_a <= t_frac;
            dy_a <= dy_line;
            y_start_a <= {2'b00, y_start};
            in_quarter_a <= (pixel_x < QUARTER_W) && (pixel_y < QUARTER_H);
        end
    end

    wire signed [23:0] line_mul_b = dy_a * $signed({5'b0, t_a});
    wire signed [23:0] curve_full_b = $signed({2'b00, y_start_a}) +
                                      (line_mul_b >>> 6);
    wire [11:0] curve_b = (curve_full_b < 0) ? 12'd0 :
                          (curve_full_b > 320) ? 12'd320 :
                          curve_full_b[11:0];

    reg [13:0] px_b;
    reg [13:0] py_b;
    reg [11:0] curve_y_b;
    reg in_quarter_b;

    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            px_b <= 14'd0;
            py_b <= 14'd0;
            curve_y_b <= 12'd0;
            in_quarter_b <= 1'b0;
        end else begin
            px_b <= px_a;
            py_b <= py_a;
            curve_y_b <= curve_b;
            in_quarter_b <= in_quarter_a;
        end
    end

    wire in_plot_b = (px_b >= X0) && (px_b <= X7) &&
                     (py_b >= Y_TOP) && (py_b <= Y_BOT);
    wire curve_on_b = in_plot_b &&
                      ((py_b == curve_y_b[9:0]) ||
                       (py_b == (curve_y_b[9:0] + 10'd1)));

    wire point0_b = (px_b >= X0-14'd2) && (px_b <= X0+14'd2) &&
                    (py_b >= {1'b0, plot_y[0]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[0]}+10'd2);
    wire point1_b = (px_b >= X1-14'd2) && (px_b <= X1+14'd2) &&
                    (py_b >= {1'b0, plot_y[1]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[1]}+10'd2);
    wire point2_b = (px_b >= X2-14'd2) && (px_b <= X2+14'd2) &&
                    (py_b >= {1'b0, plot_y[2]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[2]}+10'd2);
    wire point3_b = (px_b >= X3-14'd2) && (px_b <= X3+14'd2) &&
                    (py_b >= {1'b0, plot_y[3]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[3]}+10'd2);
    wire point4_b = (px_b >= X4-14'd2) && (px_b <= X4+14'd2) &&
                    (py_b >= {1'b0, plot_y[4]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[4]}+10'd2);
    wire point5_b = (px_b >= X5-14'd2) && (px_b <= X5+14'd2) &&
                    (py_b >= {1'b0, plot_y[5]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[5]}+10'd2);
    wire point6_b = (px_b >= X6-14'd2) && (px_b <= X6+14'd2) &&
                    (py_b >= {1'b0, plot_y[6]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[6]}+10'd2);
    wire point7_b = (px_b >= X7-14'd2) && (px_b <= X7+14'd2) &&
                    (py_b >= {1'b0, plot_y[7]}-10'd2) &&
                    (py_b <= {1'b0, plot_y[7]}+10'd2);
    wire point_on_b = point0_b || point1_b || point2_b || point3_b ||
                      point4_b || point5_b || point6_b || point7_b;

    wire label_on_b =
        label_pixel(4'd1, px_b, py_b, X0 - 14'd5, 14'd328) ||
        label_pixel(4'd2, px_b, py_b, X1 - 14'd5, 14'd328) ||
        label_pixel(4'd3, px_b, py_b, X2 - 14'd5, 14'd328) ||
        label_pixel(4'd4, px_b, py_b, X3 - 14'd5, 14'd328) ||
        label_pixel(4'd5, px_b, py_b, X4 - 14'd5, 14'd328) ||
        label_pixel(4'd6, px_b, py_b, X5 - 14'd5, 14'd328) ||
        label_pixel(4'd7, px_b, py_b, X6 - 14'd5, 14'd328) ||
        label_pixel(4'd8, px_b, py_b, X7 - 14'd5, 14'd328);

    reg [23:0] pixel_color_comb;

    always @* begin
        pixel_color_comb = 24'h000000;

        if(in_quarter_b) begin
            pixel_color_comb = 24'h000000;

            if(((px_b == Y_AXIS) && (py_b >= Y_TOP) && (py_b <= Y_BOT)) ||
               ((py_b == Y_BOT) && (px_b >= Y_AXIS) && (px_b <= 14'd600)))
                pixel_color_comb = 24'h808080;

            if((px_b >= Y_AXIS) && (px_b <= 14'd600) &&
               (py_b >= Y_TOP) && (py_b < Y_BOT) &&
               ((py_b == 14'd80) || (py_b == 14'd120) ||
                (py_b == 14'd160) || (py_b == 14'd200) ||
                (py_b == 14'd240) || (py_b == 14'd280)))
                pixel_color_comb = 24'h303030;

            if((py_b >= Y_TOP) && (py_b < Y_BOT) &&
               ((px_b == X0) || (px_b == X1) || (px_b == X2) ||
                (px_b == X3) || (px_b == X4) || (px_b == X5) ||
                (px_b == X6) || (px_b == X7)))
                pixel_color_comb = 24'h303030;

            if((py_b > Y_BOT) && (py_b <= 14'd327) &&
               ((px_b == X0) || (px_b == X1) || (px_b == X2) ||
                (px_b == X3) || (px_b == X4) || (px_b == X5) ||
                (px_b == X6) || (px_b == X7)))
                pixel_color_comb = 24'h808080;

            if((px_b >= 14'd35) && (px_b < Y_AXIS) &&
               ((py_b == 14'd80) || (py_b == 14'd120) ||
                (py_b == 14'd160) || (py_b == 14'd200) ||
                (py_b == 14'd240) || (py_b == 14'd280) ||
                (py_b == Y_BOT)))
                pixel_color_comb = 24'h808080;

            if(label_on_b)
                pixel_color_comb = 24'hC0C0C0;
            if(curve_on_b)
                pixel_color_comb = 24'h00FFFF;
            if(point_on_b)
                pixel_color_comb = 24'hFFFFFF;
        end
    end

    reg [23:0] pixel_color;
    reg [2:0] den_pipe;
    reg [2:0] hsync_pipe;
    reg [2:0] vsync_pipe;

    always @(posedge pixel_clk) begin
        if(hdmi_rst) begin
            pixel_color <= 24'h000000;
            den_pipe <= 3'b000;
            hsync_pipe <= 3'b000;
            vsync_pipe <= 3'b000;
        end else begin
            pixel_color <= pixel_color_comb;
            den_pipe <= {den_pipe[1:0], video_den};
            hsync_pipe <= {hsync_pipe[1:0], video_hsync};
            vsync_pipe <= {vsync_pipe[1:0], video_vsync};
        end
    end

    dvi_tx_top dvi_tx_top_inst(
        .pixel_clock(pixel_clk),
        .ddr_bit_clock(pixel_clk_5x),
        .reset(hdmi_rst),
        .den(den_pipe[2]),
        .hsync(hsync_pipe[2]),
        .vsync(vsync_pipe[2]),
        .pixel_data(pixel_color),
        .tmds_clk({tmds_clk_p_0, tmds_clk_n_0}),
        .tmds_d0({tmds_d_p_0[0], tmds_d_n_0[0]}),
        .tmds_d1({tmds_d_p_0[1], tmds_d_n_0[1]}),
        .tmds_d2({tmds_d_p_0[2], tmds_d_n_0[2]})
    );

endmodule
