module natural35_audio_core #(
    parameter CLK_HZ=49152000, parameter PT_MODE=0,
    parameter NOTES="rom/notes.hex",
    parameter SHIFT=5, parameter GAIN=1, parameter VEL_EN=0, parameter WAVE_COMPACT=0,
    parameter DB_N=3, parameter FCW_WRITABLE=21, parameter PIANO_FIXED_FCW=0, parameter TX_OVERRIDE=0, parameter EXPR_VOICES=4, parameter EXPRESSION=0, parameter NOTE_TUNING=0,
    parameter A_N=48, parameter D_N=2400,
    parameter S_LV=32768, parameter R_N=4800
)(
    input clk, input rst, input [2:0] key_in,
    input [1:0] timbre, input [2:0] volume, input test_en,
    input[2:0]extra_gate,input [34:0] ext_gate,
    input signed [15:0] pitch_bend,
    input demo_enable,input[15:0] demo_a,demo_d,demo_s,demo_r,
    input cfg_we, input [4:0] cfg_idx, input [31:0] cfg_fcw,
    output shld, output key_clk,
    output bclk, output lrck, output sd, output mclk,
    output [20:0] keys,
    output signed [15:0] pcm, output valid, output ce,
    output reg fault,
    input [279:0] key_vel,input tx_override,input signed[15:0]tx_pcm,input tx_valid,output[34:0]recent_activity,
    input expression_active,input[EXPR_VOICES*32-1:0]expression_fcw,input[EXPR_VOICES*6-1:0]expression_notes,input[EXPR_VOICES*6-1:0]expression_chromatic, input[314:0]note_offsets,input[15:0]note_revision
);
    wire [20:0] raw;
    wire done, good, clip, under, over;
    // ext_gate lets the offline score player press keys alongside the player.
    wire [34:0] gates = ext_gate;
    reg [15:0] a_cfg, d_cfg, s_cfg, r_cfg;

    // Instrument-specific amplitude envelopes. Durations are audio samples.
    always @* begin
        a_cfg=A_N[15:0]; d_cfg=D_N[15:0];
        s_cfg=S_LV[15:0]; r_cfg=R_N[15:0];
        case(timbre)
            2'd1: begin // organ: fast attack, full sustain
                a_cfg=16'd256; d_cfg=16'd0;
                s_cfg=16'd65535; r_cfg=16'd5127;
            end
            2'd2: begin // Karplus-Strong owns its excitation and loop decay
                a_cfg=16'd0; d_cfg=16'd0;
                s_cfg=16'd65535; r_cfg=16'd0;
            end
            2'd3: begin // voice.v owns the piano's two-stage modal decay
                a_cfg=16'd0; d_cfg=16'd0;
                s_cfg=16'd65535; r_cfg=16'd0;
            end
        endcase
        if(demo_enable)begin
            a_cfg=demo_a;d_cfg=demo_d;s_cfg=demo_s;r_cfg=demo_r;
        end
    end
    scan165 #(.CLK_HZ(CLK_HZ)) u_scan(clk,rst,key_in,shld,key_clk,raw,done,good);
    key_filter u_filter(clk,rst,done,good,raw,DB_N[7:0],keys);
    natural35_synth #(.NOTE_TUNING(NOTE_TUNING),.EXPR_VOICES(EXPR_VOICES),.EXPRESSION(EXPRESSION),.OUTER_ADSR(1),.EXTRA_EN(1),.NOTES(NOTES),.SHIFT(SHIFT),.GAIN(GAIN),.VEL_EN(VEL_EN),.WAVE_COMPACT(WAVE_COMPACT),.FCW_WRITABLE(FCW_WRITABLE),.PIANO_FIXED_FCW(PIANO_FIXED_FCW)) u_synth(
        .clk(clk),.rst(rst),.ce(ce),.keys(gates),.extra_gate(extra_gate),.timbre(timbre),.volume(volume),
        .note_offsets(note_offsets),.note_revision(note_revision),.physical_adsr(demo_enable),.pitch_bend(pitch_bend),
        .cfg_we(cfg_we),.cfg_idx(cfg_idx),.cfg_fcw(cfg_fcw),
        .a_n(a_cfg),.d_n(d_cfg),.s_lv(s_cfg),.r_n(r_cfg),
        .pcm(pcm),.valid(valid),.clip(clip),.key_vel(key_vel),.recent_activity(recent_activity),
        .expression_active(expression_active),.expression_fcw(expression_fcw),.expression_notes(expression_notes),.expression_chromatic(expression_chromatic));
    generate if (PT_MODE) begin: PT
        pt8211_tx u_tx(clk,rst,TX_OVERRIDE && tx_override?tx_pcm:pcm,TX_OVERRIDE && tx_override?tx_valid:valid,bclk,lrck,sd,ce,under,over);
        assign mclk=1'b0;
    end else begin: I2S
        i2s_tx u_tx(clk,rst,TX_OVERRIDE && tx_override?tx_pcm:pcm,TX_OVERRIDE && tx_override?tx_valid:valid,ce,bclk,lrck,sd,mclk,under,over);
    end endgenerate
    always @(posedge clk) begin
        if(rst) fault<=0;
        else if((done && !good) || under || over || clip) fault<=1;
    end
endmodule
