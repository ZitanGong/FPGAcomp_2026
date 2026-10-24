module synth21 #(
    parameter FILE = "rom/timbres4.hex",
    parameter NOTES = "rom/notes.hex",
    parameter SHIFT = 5, parameter GAIN=1, parameter VEL_EN=0, parameter WAVE_COMPACT=0,
    parameter FCW_WRITABLE=21, parameter PIANO_FIXED_FCW=0
)(
    input clk, input rst, input ce, input [20:0] keys,
    input [1:0] timbre, input [2:0] volume,
    input signed [15:0] pitch_bend,
    input cfg_we, input [4:0] cfg_idx, input [31:0] cfg_fcw,
    input [15:0] a_n, input [15:0] d_n,
    input [15:0] s_lv, input [15:0] r_n,
    output signed [15:0] pcm, output valid, output clip,
    input [167:0] key_vel
);
    reg [31:0] init_fcw [0:20];
    reg [31:0] fcw [0:20];
    wire [335:0] voices;
    wire [20:0] vv;
    initial $readmemh(NOTES,init_fcw);
    integer i;
    // Separate small parameter ROM per physical key; no recorded PCM.
    function [127:0] piano_file;
        input integer index;
        begin
            case(index)
                0:piano_file="rom/piano_00.hex"; 1:piano_file="rom/piano_01.hex";
                2:piano_file="rom/piano_02.hex"; 3:piano_file="rom/piano_03.hex";
                4:piano_file="rom/piano_04.hex"; 5:piano_file="rom/piano_05.hex";
                6:piano_file="rom/piano_06.hex"; 7:piano_file="rom/piano_07.hex";
                8:piano_file="rom/piano_08.hex"; 9:piano_file="rom/piano_09.hex";
               10:piano_file="rom/piano_10.hex";11:piano_file="rom/piano_11.hex";
               12:piano_file="rom/piano_12.hex";13:piano_file="rom/piano_13.hex";
               14:piano_file="rom/piano_14.hex";15:piano_file="rom/piano_15.hex";
               16:piano_file="rom/piano_16.hex";17:piano_file="rom/piano_17.hex";
               18:piano_file="rom/piano_18.hex";19:piano_file="rom/piano_19.hex";
               20:piano_file="rom/piano_20.hex";
               default:piano_file="rom/piano_11.hex";
            endcase
        end
    endfunction
    // Q1.15 key-tracking curve in physical pitch order C3..B5.  The keyboard
    // scan order is non-linear, so map every switch explicitly.  This gently
    // reduces the naturally prominent upper register instead of making a hard
    // gain jump at each octave boundary.
    function [15:0] note_gain;
        input integer index;
        begin
            case(index)
                4: note_gain=16'd32768; // C3: low octave at full level
                5: note_gain=16'd32768; // D3
                6: note_gain=16'd32768; // E3
                0: note_gain=16'd32768; // F3
                1: note_gain=16'd32768; // G3
                2: note_gain=16'd32768; // A3
                3: note_gain=16'd32768; // B3
               11: note_gain=16'd18022; // C4: 55%
               12: note_gain=16'd17564; // D4
               13: note_gain=16'd17105; // E4
                7: note_gain=16'd16646; // F4
                8: note_gain=16'd16187; // G4
                9: note_gain=16'd15729; // A4
               10: note_gain=16'd15073; // B4: 46%
               18: note_gain=16'd13435; // C5: 41%
               19: note_gain=16'd12911; // D5
               20: note_gain=16'd12386; // E5
               14: note_gain=16'd11862; // F5
               15: note_gain=16'd11338; // G5
               16: note_gain=16'd10813; // A5
               17: note_gain=16'd10158; // B5: 31%
              default: note_gain=16'd32768;
            endcase
        end
    endfunction
    // Pluck-only register voicing: a smooth -6 dB at C3 to 0 dB at B5
    // attenuation curve, linear in semitone/dB. This halves the measured
    // register imbalance without forcing equal RMS or boosting transients.
    // It is a musical voicing choice, not a measured universal guitar curve.
    // Keep <=32768: the existing unsigned envelope path has no boost headroom.
    function [15:0] ks_note_gain;
        input integer index;
        begin
            case(index)
                 4: ks_note_gain=16'd16423; // C3: -6.000 dB
                 5: ks_note_gain=16'd17084; // D3: -5.657 dB
                 6: ks_note_gain=16'd17772; // E3: -5.314 dB
                 0: ks_note_gain=16'd18126; // F3: -5.143 dB
                 1: ks_note_gain=16'd18856; // G3: -4.800 dB
                 2: ks_note_gain=16'd19615; // A3: -4.457 dB
                 3: ks_note_gain=16'd20405; // B3: -4.114 dB
                11: ks_note_gain=16'd20812; // C4: -3.943 dB
                12: ks_note_gain=16'd21650; // D4: -3.600 dB
                13: ks_note_gain=16'd22521; // E4: -3.257 dB
                 7: ks_note_gain=16'd22970; // F4: -3.086 dB
                 8: ks_note_gain=16'd23895; // G4: -2.743 dB
                 9: ks_note_gain=16'd24857; // A4: -2.400 dB
                10: ks_note_gain=16'd25858; // B4: -2.057 dB
                18: ks_note_gain=16'd26373; // C5: -1.886 dB
                19: ks_note_gain=16'd27435; // D5: -1.543 dB
                20: ks_note_gain=16'd28540; // E5: -1.200 dB
                14: ks_note_gain=16'd29109; // F5: -1.029 dB
                15: ks_note_gain=16'd30281; // G5: -0.686 dB
                16: ks_note_gain=16'd31500; // A5: -0.343 dB
                17: ks_note_gain=16'd32768; // B5: 0.000 dB
                default: ks_note_gain=16'd32768;
            endcase
        end
    endfunction
    // Integer delay including the 0.5-sample loop-average delay, for 51.2 kHz.
    // Indices follow the physical 74HC165 scan wiring rather than pitch order.
    function integer ks_delay;
        input integer index;
        begin
            case(index)
                 0: ks_delay=293;  1: ks_delay=261;  2: ks_delay=232;
                 3: ks_delay=207;  4: ks_delay=391;  5: ks_delay=348;
                 6: ks_delay=310;  7: ks_delay=146;  8: ks_delay=130;
                 9: ks_delay=116; 10: ks_delay=103; 11: ks_delay=195;
                12: ks_delay=174; 13: ks_delay=155; 14: ks_delay=73;
                15: ks_delay=65;  16: ks_delay=58;  17: ks_delay=51;
                18: ks_delay=97;  19: ks_delay=87;  20: ks_delay=77;
              default: ks_delay=195;
            endcase
        end
    endfunction
    // Choose the damping shift from the string length so that the T60 time is
    // roughly constant across the keyboard.  A fixed shift makes short
    // (high-pitch) delay lines decay much faster than long ones.
    function [4:0] ks_loss_shift;
        input integer index;
        begin
            case(index)
                 0: ks_loss_shift=5'd7;  1: ks_loss_shift=5'd7;
                 2: ks_loss_shift=5'd7;  3: ks_loss_shift=5'd7;
                 4: ks_loss_shift=5'd7;  5: ks_loss_shift=5'd7;
                 6: ks_loss_shift=5'd7;  7: ks_loss_shift=5'd8;
                 8: ks_loss_shift=5'd8;  9: ks_loss_shift=5'd8;
                10: ks_loss_shift=5'd8; 11: ks_loss_shift=5'd8;
                12: ks_loss_shift=5'd8; 13: ks_loss_shift=5'd8;
                14: ks_loss_shift=5'd9; 15: ks_loss_shift=5'd9;
                16: ks_loss_shift=5'd9; 17: ks_loss_shift=5'd10;
                18: ks_loss_shift=5'd9; 19: ks_loss_shift=5'd9;
                20: ks_loss_shift=5'd9;
              default: ks_loss_shift=5'd8;
            endcase
        end
    endfunction
    // Constant-bound write decoders keep unused keys as constants. The touch
    // build needs only four writable pitches, not 21 dynamic 32-bit registers.
    genvar fi;
    generate for(fi=0;fi<21;fi=fi+1)begin: frequency_config
        always @(posedge clk)begin
            if(rst)fcw[fi]<=init_fcw[fi];
            else if(fi<FCW_WRITABLE && cfg_we && cfg_idx==fi)fcw[fi]<=cfg_fcw;
        end
    end endgenerate
    // Shared hybrid-modal piano bank: one engine per three voices, per-voice
    // state kept in the engine's context RAM. Replaces the per-voice
    // piano_modal instances (see src/synth/piano_bank.v).
    wire [21*16-1:0] piano_pcm;
    wire [21*32-1:0] piano_fcw;
    genvar pg;
    generate for(pg=0;pg<21;pg=pg+1) begin: PF
        // Continuous performance is restricted to sine/organ. The touch build
        // must not route the new mutable pitch bus through the modal piano;
        // its physical-key parameter bank remains tuned to its original key.
        assign piano_fcw[pg*32 +: 32] = PIANO_FIXED_FCW ? init_fcw[pg] : fcw[pg];
    end endgenerate
    piano_bank u_piano_bank(
        .clk(clk),.rst(rst),.ce(ce),
        .v_gate(keys),
        .v_enable({21{timbre==2'd3}}),
        .v_fcw(piano_fcw),
        .v_pcm(piano_pcm));
    genvar g;
    generate for(g=0;g<21;g=g+1) begin: V
        voice #(.FILE(FILE),.PIANO_FILE(piano_file(g)),.NOTE_GAIN(note_gain(g)),.WAVE_COMPACT(WAVE_COMPACT),
                .KS_DELAY(ks_delay(g)),.KS_LOSS_SHIFT(ks_loss_shift(g)),
                .KS_NOTE_GAIN(ks_note_gain(g))) u_voice(
            .clk(clk),.rst(rst),.ce(ce),.gate(keys[g]),
            .timbre(timbre),.pitch_bend(pitch_bend),
            .fcw(fcw[g]),.piano_in(piano_pcm[g*16 +: 16]),
            .a_n(a_n),.d_n(d_n),.s_lv(s_lv),.r_n(r_n),
            .pcm(voices[g*16 +: 16]),.valid(vv[g]));
    end endgenerate
    wire [335:0] mix_pcm;
    wire mix_valid;
    generate if(VEL_EN) begin: VELOCITY
        strike_gain u_gain(.clk(clk),.rst(rst),.ce(ce),.gate(keys),.velocity(key_vel),
            .valid(vv[0]),.pcm(voices),.out(mix_pcm),.done(mix_valid));
    end else begin: FIXED_GAIN
        assign mix_pcm=voices;
        assign mix_valid=vv[0];
    end endgenerate
    mix21 #(.SHIFT(SHIFT),.GAIN(GAIN)) u_mix(clk,rst,mix_valid,mix_pcm,volume,pcm,valid,clip);
endmodule
