module natural35_extra_synth #(
    parameter OUTER_ADSR=0,parameter EXTERNAL_BEND=0,parameter CONTROL_PIPELINE=0,
    parameter FILE = "rom/timbres4.hex",
    parameter NOTES = "rom/natural35_extra_fcw.hex",
    parameter SHIFT = 5, parameter GAIN=1, parameter VEL_EN=0, parameter WAVE_COMPACT=0,
    parameter EXTERNAL_PIANO=0, parameter FCW_WRITABLE=21, parameter PIANO_FIXED_FCW=0,parameter WAVE_SHARED=1
)(
    input clk, input rst, input ce, input [2:0] keys,
    input [1:0] timbre, input [2:0] volume,
    input signed [15:0] pitch_bend,input physical_adsr,input[95:0]tuned_fcw,
    input cfg_we, input [4:0] cfg_idx, input [31:0] cfg_fcw,
    input [15:0] a_n, input [15:0] d_n,
    input [15:0] s_lv, input [15:0] r_n,
    output[47:0]samples,output sample_valid,output clip,
    input[47:0] external_piano,input [23:0] key_vel
);
    function integer legacy_index;input integer n;begin case(n)0:legacy_index=3;1:legacy_index=0;default:legacy_index=7;endcase end endfunction
    reg [31:0] init_fcw [0:2];
    reg [31:0] fcw [0:2];
    wire [47:0] voices;
    wire [2:0] vv;
    initial $readmemh(NOTES,init_fcw);
    integer i;
    // Separate small parameter ROM per physical key; no recorded PCM.
    function [127:0] piano_file;
        input integer index;
        begin
            case(legacy_index(index))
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
            case(legacy_index(index))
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
            case(legacy_index(index))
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
    function integer ks_delay;input integer index;begin case(index)0:ks_delay=830;1:ks_delay=277;2:ks_delay=138;default:ks_delay=0;endcase end endfunction
function[12:0]ks_blend;input integer index;begin case(index)
28:ks_blend=13'd4060;
29:ks_blend=13'd2646;
30:ks_blend=13'd3621;
31:ks_blend=13'd2874;
32:ks_blend=13'd2856;
33:ks_blend=13'd537;
34:ks_blend=13'd3899;
default:ks_blend=13'd2048;endcase end endfunction
    // Choose the damping shift from the string length so that the T60 time is
    // roughly constant across the keyboard.  A fixed shift makes short
    // (high-pitch) delay lines decay much faster than long ones.
    function [4:0] ks_loss_shift;
        input integer index;
        begin
            case(legacy_index(index))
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
    generate for(fi=0;fi<3;fi=fi+1)begin: frequency_config
        always @(posedge clk)begin
            if(rst)fcw[fi]<=init_fcw[fi];
            else if(fi<FCW_WRITABLE && cfg_we && cfg_idx==fi)fcw[fi]<=cfg_fcw;
        end
    end endgenerate
    // Shared hybrid-modal piano bank: one engine per three voices, per-voice
    // state kept in the engine's context RAM. Replaces the per-voice
    // piano_modal instances (see src/synth/piano_bank.v).
    wire [4*16-1:0] piano_pcm;
    wire [4*32-1:0] piano_fcw;
    assign piano_fcw[3*32+:32]=32'd0;
    genvar pg;
    generate for(pg=0;pg<3;pg=pg+1) begin: PF
        // Continuous performance is restricted to sine/organ. The touch build
        // must not route the new mutable pitch bus through the modal piano;
        // its physical-key parameter bank remains tuned to its original key.
        assign piano_fcw[pg*32 +: 32] = PIANO_FIXED_FCW ? init_fcw[pg] : fcw[pg];
    end endgenerate
    generate if(EXTERNAL_PIANO)begin assign piano_pcm={16'd0,external_piano};end else begin: local_piano
    natural35_extra_piano_bank u_piano_bank(
        .clk(clk),.rst(rst),.ce(ce),
        .v_gate({1'b0,keys}),
        .v_enable({1'b0,{3{timbre==2'd3}}}),
        .v_fcw(piano_fcw),
        .v_pcm(piano_pcm));
    end endgenerate
    wire[2:0]div_req;wire[47:0]div_num,div_den,div_quo,div_rem;wire div_overrun;
    wire[559:0]all_quo,all_rem;
    assign div_quo=all_quo[47:0];assign div_rem=all_rem[47:0];
    natural35_divbank divs(clk,rst,{32'd0,div_req},{512'd0,div_num},{512'd0,div_den},all_quo,all_rem,div_overrun,ce);
    wire[2:0]wave_en;wire[35:0]wave_addr;wire[47:0]wave_data;
    generate if(WAVE_SHARED)begin: WAVE_PAIRS
        natural35_wave_pair rom(.clk(clk),.en_a(wave_en[0]),.en_b(wave_en[1]),
            .addr_a(wave_addr[11:0]),.addr_b(wave_addr[23:12]),.q_a(wave_data[15:0]),.q_b(wave_data[31:16]));
        assign wave_data[47:32]=16'd0;
    end else begin: SEPARATE_WAVES
        assign wave_data=0;
    end endgenerate
    genvar g;
    generate for(g=0;g<3;g=g+1) begin: V
        natural35_voice #(.CONTROL_PIPELINE(CONTROL_PIPELINE),.EXTERNAL_WAVE(WAVE_SHARED && g<2),.OUTER_ADSR(OUTER_ADSR),.EXTERNAL_BEND(EXTERNAL_BEND),.FILE(FILE),.PIANO_FILE(piano_file(g)),.NOTE_GAIN(note_gain(g)),.WAVE_COMPACT(WAVE_COMPACT),
                .KS_DELAY(ks_delay(g)),.KS_BLEND(ks_blend(g)),.KS_LOSS_SHIFT(ks_loss_shift(g)),
                .KS_NOTE_GAIN(ks_note_gain(g))) u_voice(
            .clk(clk),.rst(rst),.ce(ce),.gate(keys[g]),
            .timbre(timbre),.pitch_bend(EXTERNAL_BEND?16'sd0:pitch_bend),.physical_adsr(physical_adsr),
            .fcw(EXTERNAL_BEND?tuned_fcw[g*32+:32]:fcw[g]),.piano_in(piano_pcm[g*16 +: 16]),
            .a_n(a_n),.d_n(d_n),.s_lv(s_lv),.r_n(r_n),
            .pcm(voices[g*16 +: 16]),.valid(vv[g]),.div_request(div_req[g]),.div_num(div_num[g*16+:16]),.div_den(div_den[g*16+:16]),.div_quo(div_quo[g*16+:16]),.div_rem(div_rem[g*16+:16]),
            .wave_en(wave_en[g]),.wave_addr(wave_addr[g*12+:12]),.wave_in(wave_data[g*16+:16]));
    end endgenerate
    assign samples=voices;assign sample_valid=vv[0];assign clip=div_overrun;
endmodule
