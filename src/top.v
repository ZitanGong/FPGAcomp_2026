module top #(
    parameter GAIN=3, parameter SHIFT=6,
    parameter DB_N=3,
    parameter A_N=51, parameter D_N=2563,
    parameter S_LV=32768, parameter R_N=5127
)(
    input key0_n, input key1_n, input key2_n, input [2:0] key_in,
    output shld, output key_clk,
    output hp_bclk, output hp_ws, output hp_sd, output pa_n,
    output ext_i2s_bclk, output ext_i2s_lrck, output ext_i2s_din, output ext_i2s_mclk,
    output dbg_key, output dbg_err,
    output dbg_ref, output dbg_lock, output dbg_rst,
    output dvi_dir_sel,
    input hdmi_clk,
    output tmds_clk_n_0, output tmds_clk_p_0,
    output [2:0] tmds_d_n_0, output [2:0] tmds_d_p_0
);
    wire clk,ce,valid,fault;
    wire [20:0] keys;
    wire signed [15:0] pcm;
    reg [9:0] ref_div=0;
    reg [1:0] timbre;
    reg [2:0] volume;
    reg scope_toggle=0;
    reg [20:0] scope_keys=0;
    reg [7:0]  scope_amp=0;
    reg [15:0] scope_peak=0;
    reg [7:0]  scope_div=0;
    reg [15:0] por=16'hffff;
    wire rst=|por;
    wire timbre_press,volume_down_press,volume_up_press;
    wire [15:0] pcm_abs = pcm[15] ? (~pcm + 1'b1) : pcm;

    // 16-bit sample magnitude -> 8-bit display level, saturating at 255.
    function [7:0] peak_level;
        input [15:0] mag;
        begin
            if(mag >= 16'd8160) peak_level = 8'hFF;   // 255 * 32
            else peak_level = mag[12:5];
        end
    endfunction

    OSC #(.FREQ_DIV(4)) u_osc(.OSCOUT(clk));
    button_debounce #(.COUNT(525000)) u_key0(clk,rst,key0_n,timbre_press);
    button_debounce #(.COUNT(525000)) u_key1(clk,rst,key1_n,volume_down_press);
    button_debounce #(.COUNT(525000)) u_key2(clk,rst,key2_n,volume_up_press);
    always @(posedge clk) begin
        if(rst) por<=por-1'b1;
        if(rst) begin
            timbre<=0; volume<=3'd5; ref_div<=0;
            scope_keys<=0; scope_amp<=0; scope_peak<=0; scope_toggle<=0; scope_div<=0;
        end
        else begin
            if(timbre_press) timbre<=timbre+1'b1;
            if(volume_down_press && volume!=0) volume<=volume-1'b1;
            else if(volume_up_press && volume!=7) volume<=volume+1'b1;
            ref_div<=ref_div+1'b1;
            // One display update every 128 audio samples (~2.7 ms at 48 kHz).
            if(valid) begin
                if(scope_div==8'd127) begin
                    scope_keys <= keys;
                    // The mixer runs one full-level note at about +-2700 LSB
                    // (GAIN=3, volume_gain=14, VSHIFT=9), so |pcm| >> 5 puts a
                    // single note near one third of the column and still leaves
                    // headroom for chords. Peak-hold over the update window
                    // keeps the bar steady instead of sampling one waveform point.
                    scope_amp  <= (scope_peak > pcm_abs) ? peak_level(scope_peak)
                                                         : peak_level(pcm_abs);
                    scope_peak <= pcm_abs;
                    scope_toggle <= ~scope_toggle;
                    scope_div <= 8'd0;
                end else begin
                    if(pcm_abs > scope_peak) scope_peak <= pcm_abs;
                    scope_div <= scope_div + 1'b1;
                end
            end
        end
    end
    audio_core #(.CLK_HZ(52500000),.PT_MODE(1),.NOTES("rom/notes.hex"),
        .GAIN(GAIN),.SHIFT(SHIFT),.DB_N(DB_N),
        .A_N(A_N),.D_N(D_N),.S_LV(S_LV),.R_N(R_N)) u_core(
        .clk(clk),.rst(rst),.key_in(key_in),.timbre(timbre),.volume(volume),.test_en(1'b0),
        .pitch_bend(16'sd0),
        .cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),
        .shld(shld),.key_clk(key_clk),.bclk(hp_bclk),.lrck(hp_ws),.sd(hp_sd),
        .mclk(),.keys(keys),.pcm(pcm),.valid(valid),.ce(ce),.fault(fault));
    spectrum_scope_hdmi u_scope(
        .hdmi_clk(hdmi_clk),
        .ext_rst(~rst),
        .keys(scope_keys),
        .amp(scope_amp),
        .sample_toggle(scope_toggle),
        .timbre(timbre),
        .tmds_clk_n_0(tmds_clk_n_0),
        .tmds_clk_p_0(tmds_clk_p_0),
        .tmds_d_n_0(tmds_d_n_0),
        .tmds_d_p_0(tmds_d_p_0)
    );
    assign pa_n=rst;
    assign dbg_key=|keys;
    assign dbg_err=fault;
    assign dbg_ref=ref_div[9];
    assign dbg_lock=1'b1;
    assign dbg_rst=rst;
    // External DAC on J13. The onboard PT8211 takes a left-justified (MSB on
    // the WS edge) stream, but PCM5102A-class parts default to standard
    // Philips I2S, so drive the header from a second transmitter in that
    // format, together with 52.5 MHz / 4 = 13.125 MHz = 256 x 51.27 kHz MCLK.
    // See constraints/neo31005.cst for the pin map.
    wire ext_bclk, ext_lrck, ext_sd, ext_mclk, ext_ce;
    i2s_tx u_ext_i2s(
        .clk(clk), .rst(rst), .pcm(pcm), .valid(valid), .ce(ext_ce),
        .bclk(ext_bclk), .lrck(ext_lrck), .sd(ext_sd), .mclk(ext_mclk),
        .underrun(), .overrun()
    );
    assign ext_i2s_bclk = ext_bclk;
    assign ext_i2s_lrck = ext_lrck;
    assign ext_i2s_din  = ext_sd;
    assign ext_i2s_mclk = ext_mclk;
    // 1 = DVI/HDMI TX, 0 = RX (Tang Mega NEO Dock schematic note).
    assign dvi_dir_sel=1'b1;
endmodule
