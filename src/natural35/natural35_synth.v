module natural35_synth #(
    parameter OUTER_ADSR=0,
    parameter FILE = "rom/timbres4.hex",
    parameter NOTES = "rom/natural35_fcw.hex",
    parameter SHIFT = 5, parameter GAIN=1, parameter VEL_EN=0, parameter WAVE_COMPACT=0,
    parameter EXTRA_EN=0, parameter FCW_WRITABLE=21, parameter PIANO_FIXED_FCW=0,parameter WAVE_SHARED=1, parameter EXPR_VOICES=4, parameter EXPRESSION=0, parameter NOTE_TUNING=0
)(
    input clk, input rst, input ce, input [34:0] keys,
    input [1:0] timbre, input [2:0] volume,
    input signed [15:0] pitch_bend,input physical_adsr,
    input cfg_we, input [4:0] cfg_idx, input [31:0] cfg_fcw,
    input [15:0] a_n, input [15:0] d_n,
    input [15:0] s_lv, input [15:0] r_n,
    output signed [15:0] pcm, output valid, output clip,
    input[2:0]extra_gate,input [279:0] key_vel,output[34:0]recent_activity,
    input expression_active,input[EXPR_VOICES*32-1:0]expression_fcw,input[EXPR_VOICES*6-1:0]expression_notes,input[EXPR_VOICES*6-1:0]expression_chromatic, input[314:0]note_offsets,input[15:0]note_revision
);
    // A source switch used to select a separate engine. Clear this shared
    // voice pool at that boundary so a releasing voice cannot jump to the
    // restored fixed pitch or leak into the newly selected source.
    reg expression_previous;
    always @(posedge clk)if(rst)expression_previous<=0;else expression_previous<=expression_active;
    wire synth_rst=rst || (EXPRESSION && expression_active!=expression_previous);
    function integer legacy_index;input integer n;begin case(n)
        0:legacy_index=4;
        1:legacy_index=5;
        2:legacy_index=6;
        3:legacy_index=0;
        4:legacy_index=1;
        5:legacy_index=2;
        6:legacy_index=3;
        7:legacy_index=4;
        8:legacy_index=5;
        9:legacy_index=6;
        10:legacy_index=0;
        11:legacy_index=1;
        12:legacy_index=2;
        13:legacy_index=3;
        14:legacy_index=11;
        15:legacy_index=12;
        16:legacy_index=13;
        17:legacy_index=7;
        18:legacy_index=8;
        19:legacy_index=9;
        20:legacy_index=10;
        21:legacy_index=18;
        22:legacy_index=19;
        23:legacy_index=20;
        24:legacy_index=14;
        25:legacy_index=15;
        26:legacy_index=16;
        27:legacy_index=17;
        28:legacy_index=18;
        29:legacy_index=19;
        30:legacy_index=20;
        31:legacy_index=14;
        32:legacy_index=15;
        33:legacy_index=16;
        34:legacy_index=17;
        default:legacy_index=11;endcase end endfunction
    reg [31:0] init_fcw [0:34];
    reg [31:0] fcw [0:34];
    wire [559:0] voices;
    // Keep five identical CE-sampled copies local to groups of seven voices.
    // No extra sampling stage: each copy captures the same original inputs.
    wire[319:0]env_cfg_groups;
    genvar env_group;
    generate for(env_group=0;env_group<5;env_group=env_group+1)begin: ENV_GROUP
        (* syn_preserve=1, syn_keep=1 *) reg[63:0]cfg_q;
        always @(posedge clk)if(rst)cfg_q<=0;else if(ce)cfg_q<={a_n,d_n,s_lv,r_n};
        assign env_cfg_groups[env_group*64+:64]=cfg_q;
    end endgenerate
    wire[1215:0]tuned;wire bend_busy;
    generate if(FCW_WRITABLE==0)begin: SHARED_BEND
      if(NOTE_TUNING)begin: PER_NOTE
        natural38_tuning_bank bend_bank(clk,synth_rst,ce,pitch_bend,tuned,bend_busy,note_offsets,note_revision);
      end else begin: GLOBAL
        natural38_bend_bank bend_bank(clk,synth_rst,ce,pitch_bend,tuned,bend_busy);
      end
    end else begin assign tuned=0;assign bend_busy=0;end endgenerate
    wire [34:0] vv;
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
    function integer ks_delay;input integer index;begin case(index)
0:ks_delay=783;
1:ks_delay=698;
2:ks_delay=622;
3:ks_delay=587;
4:ks_delay=523;
5:ks_delay=466;
6:ks_delay=415;
7:ks_delay=391;
8:ks_delay=348;
9:ks_delay=310;
10:ks_delay=293;
11:ks_delay=261;
12:ks_delay=232;
13:ks_delay=207;
14:ks_delay=195;
15:ks_delay=174;
16:ks_delay=155;
17:ks_delay=146;
18:ks_delay=130;
19:ks_delay=116;
20:ks_delay=103;
21:ks_delay=97;
22:ks_delay=87;
23:ks_delay=77;
24:ks_delay=73;
25:ks_delay=65;
26:ks_delay=58;
27:ks_delay=51;
28:ks_delay=48;
29:ks_delay=43;
30:ks_delay=38;
31:ks_delay=36;
32:ks_delay=32;
33:ks_delay=29;
34:ks_delay=25;
default:ks_delay=195;endcase end endfunction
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
    generate for(fi=0;fi<35;fi=fi+1)begin: frequency_config
        always @(posedge clk)begin
            if(rst)fcw[fi]<=init_fcw[fi];
            else if(fi<FCW_WRITABLE && cfg_we && cfg_idx==fi)fcw[fi]<=cfg_fcw;
        end
    end endgenerate
    // Shared hybrid-modal piano bank: one engine per three voices, per-voice
    // state kept in the engine's context RAM. Replaces the per-voice
    // piano_modal instances (see src/synth/piano_bank.v).
    wire [42*16-1:0] piano_pcm;
    wire [42*32-1:0] piano_fcw;
    wire[EXPR_VOICES*82-1:0]physical_params;
    wire[EXPR_VOICES*6-1:0]physical_notes;
    genvar ep;
    generate for(ep=0;ep<EXPR_VOICES;ep=ep+1)begin: PHYSICAL_PARAMS
        if(EXPRESSION)begin
            // Lossless split: 60 varying tuning bits in two block ROMs;
            // the small gain table uses logic. Both retain the same read edge.
            reg[59:0]params[0:63] /* synthesis syn_romstyle="block_rom" */;
            reg[59:0]core_q;wire[15:0]gain_q;
            initial begin
                $readmemh("rom/expression_physical_core.hex",params);
            end
            always @(posedge clk)begin
                core_q<=params[expression_chromatic[ep*6+:6]];
            end
            natural35_physical_gain gain_lookup(clk,expression_chromatic[ep*6+:6],gain_q);
            wire[81:0]q={4'd0,core_q[59:22],1'b0,core_q[21:10],1'b0,core_q[9:6],gain_q,core_q[5:0]};
            assign physical_params[ep*82+:82]=q;
            assign physical_notes[ep*6+:6]=q[5:0];
        end else begin
            assign physical_params[ep*82+:82]=0;
            assign physical_notes[ep*6+:6]=0;
        end
    end endgenerate
    reg[31:0]extra_fcw[0:2];initial $readmemh("rom/natural35_extra_fcw.hex",extra_fcw);
    assign piano_fcw[35*32+:224]={128'd0,extra_fcw[2],extra_fcw[1],extra_fcw[0]};
    genvar pg;
    generate for(pg=0;pg<35;pg=pg+1) begin: PF
        // Continuous performance is restricted to sine/organ. The touch build
        // must not route the new mutable pitch bus through the modal piano;
        // its physical-key parameter bank remains tuned to its original key.
        if(EXPRESSION && pg<EXPR_VOICES)begin
            assign piano_fcw[pg*32+:32]=expression_active ? physical_params[pg*82+50+:32] :
                (PIANO_FIXED_FCW ? init_fcw[pg] : fcw[pg]);
        end else assign piano_fcw[pg*32 +: 32] = PIANO_FIXED_FCW ? init_fcw[pg] : fcw[pg];
    end endgenerate
    natural38_piano_bank #(.EXPR_VOICES(EXPR_VOICES),.EXPRESSION(EXPRESSION)) u_piano_bank(
        .clk(clk),.rst(synth_rst),.ce(ce),
        .v_gate({4'd0,EXTRA_EN?extra_gate:3'd0,keys}),
        .v_enable({4'd0,{3{EXTRA_EN && timbre==2'd3}},{35{timbre==2'd3}}}),
        .v_fcw(piano_fcw),
        .v_pcm(piano_pcm),.expression_active(expression_active),.expression_notes(physical_notes));
    wire[34:0]div_req;wire[559:0]div_num,div_den,div_quo,div_rem;wire div_overrun;
    natural35_divbank divs(clk,synth_rst,div_req,div_num,div_den,div_quo,div_rem,div_overrun,ce);
    wire[34:0]wave_en;wire[419:0]wave_addr;wire[559:0]wave_data;
    genvar wp;
    generate if(WAVE_SHARED)begin: WAVE_PAIRS
        for(wp=0;wp<17;wp=wp+1)begin: P
            natural35_wave_pair rom(.clk(clk),.en_a(wave_en[wp*2]),.en_b(wave_en[wp*2+1]),
                .addr_a(wave_addr[wp*24+:12]),.addr_b(wave_addr[wp*24+12+:12]),
                .q_a(wave_data[wp*32+:16]),.q_b(wave_data[wp*32+16+:16]));
        end
        assign wave_data[34*16+:16]=16'd0;
    end else begin: SEPARATE_WAVES
        assign wave_data=0;
    end endgenerate
    genvar g;
    generate for(g=0;g<35;g=g+1) begin: V
        wire[63:0]voice_cfg=env_cfg_groups[(g/7)*64+:64];
        wire[31:0]voice_fcw;
        wire[15:0]expression_gain;
        wire[43:0]pluck_params;
        if(EXPRESSION && g<EXPR_VOICES)begin: CONTINUOUS_PITCH
            assign voice_fcw=expression_active ? (timbre[1]?physical_params[g*82+50+:32]:expression_fcw[g*32+:32]) :
                (FCW_WRITABLE==0?tuned[g*32+:32]:fcw[g]);
            if(NOTE_TUNING)begin: GAIN_STAGE
                (* syn_preserve=1 *) reg[5:0]note_q;
                (* syn_preserve=1 *) reg[15:0]gain_q;
                always @(posedge clk)begin
                    note_q<=timbre[1]?physical_notes[g*6+:6]:expression_notes[g*6+:6];
                    gain_q<=note_gain(note_q);
                end
                assign expression_gain=gain_q;
            end else assign expression_gain=note_gain(timbre[1]?physical_notes[g*6+:6]:expression_notes[g*6+:6]);
            assign pluck_params=physical_params[g*82+6+:44];
        end else begin
            assign voice_fcw=FCW_WRITABLE==0?tuned[g*32+:32]:fcw[g];
            assign expression_gain=note_gain(g);
            assign pluck_params=0;
        end
        natural35_voice #(.CONTROL_PIPELINE(NOTE_TUNING),.EXPRESSION_GAIN(EXPRESSION && g<EXPR_VOICES),.EXTERNAL_WAVE(WAVE_SHARED && g<34),.ENV_CFG_REGISTERED(1),.OUTER_ADSR(OUTER_ADSR),.EXTERNAL_BEND(FCW_WRITABLE==0),.FILE(FILE),.PIANO_FILE(piano_file(g)),.NOTE_GAIN(note_gain(g)),.WAVE_COMPACT(WAVE_COMPACT),
                .KS_DELAY(ks_delay(g)),.KS_BLEND(ks_blend(g)),.KS_LOSS_SHIFT(ks_loss_shift(g)),
                .KS_NOTE_GAIN(ks_note_gain(g))) u_voice(
            .clk(clk),.rst(synth_rst),.ce(ce),.gate(keys[g]),
            .timbre(timbre),.pitch_bend(FCW_WRITABLE==0?16'sd0:pitch_bend),.physical_adsr(physical_adsr),
            .fcw(voice_fcw),.piano_in(piano_pcm[g*16 +: 16]),
            .a_n(voice_cfg[63:48]),.d_n(voice_cfg[47:32]),.s_lv(voice_cfg[31:16]),.r_n(voice_cfg[15:0]),
            .pcm(voices[g*16 +: 16]),.valid(vv[g]),.div_request(div_req[g]),.div_num(div_num[g*16+:16]),.div_den(div_den[g*16+:16]),.div_quo(div_quo[g*16+:16]),.div_rem(div_rem[g*16+:16]),
            .wave_en(wave_en[g]),.wave_addr(wave_addr[g*12+:12]),.wave_in(wave_data[g*16+:16]),
            .expression_active(expression_active),.expression_gain(expression_gain),.pluck_params(pluck_params));
    end endgenerate
    natural35_activity u_activity(.clk(clk),.rst(synth_rst),.valid(vv[0]),.samples(voices),.volume(volume),.active(recent_activity));
    wire[47:0]extra_samples;wire extra_fault;
    generate if(EXTRA_EN)begin: score_voices
      natural35_extra_synth #(.CONTROL_PIPELINE(NOTE_TUNING),.WAVE_SHARED(WAVE_SHARED),.OUTER_ADSR(OUTER_ADSR),.EXTERNAL_BEND(FCW_WRITABLE==0),.EXTERNAL_PIANO(1),.FCW_WRITABLE(0),.PIANO_FIXED_FCW(1),.WAVE_COMPACT(WAVE_COMPACT)) extra(
       .clk(clk),.rst(synth_rst),.ce(ce),.keys(extra_gate),.timbre(timbre),.volume(volume),.pitch_bend(pitch_bend),
       .cfg_we(1'b0),.cfg_idx(5'd0),.cfg_fcw(32'd0),.a_n(a_n),.d_n(d_n),.s_lv(s_lv),.r_n(r_n),
       .physical_adsr(physical_adsr),.tuned_fcw(tuned[35*32+:96]),.external_piano(piano_pcm[35*16+:48]),.samples(extra_samples),.sample_valid(),.clip(extra_fault),.key_vel({3{8'd128}}));
    end else begin assign extra_samples=0;assign extra_fault=0;end endgenerate
    wire mix_clip;
    natural38_mix #(.SHIFT(SHIFT),.GAIN(GAIN),.VEL_EN(VEL_EN)) u_mix(
      .clk(clk),.rst(synth_rst),.valid(vv[0]),.pcm({extra_samples,voices}),.volume(volume),.out(pcm),.done(valid),.clip(mix_clip),
      .ce(ce),.gates({EXTRA_EN?extra_gate:3'd0,keys}),.velocity({{3{8'd128}},key_vel}));
    assign clip=mix_clip|div_overrun|extra_fault;
endmodule

// Sample the address on the same edge as the tuning ROM. The preserved
// address register keeps this asynchronous lookup in logic; otherwise the
// memory merger absorbs it into the tuning block ROM. No extra read edge.
module natural35_physical_gain(input clk,input[5:0]addr,output[15:0]q)
 /* synthesis syn_romstyle="logic" */;
 reg[15:0]gains[0:63] /* synthesis syn_romstyle="logic" */;
 reg[5:0]address_q /* synthesis syn_preserve=1 */;
 initial $readmemh("rom/expression_physical_gain.hex",gains);
 always @(posedge clk)address_q<=addr;
 assign q=gains[address_q];
endmodule
