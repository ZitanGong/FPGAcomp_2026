// Shared hybrid-modal piano bank.
//
// One piano_modal engine is reused by VPV voices per audio frame: the engine
// keeps the same per-mode FSM, the same shared 29x18 multiplier and the same
// Q16.12 envelope arithmetic as src/synth/piano_modal.v, but each voice's state
// (16 modes plus the frame-level scalars) is swapped through a context RAM.
// Arithmetic, precision, envelopes, event order and the "computed in frame N,
// consumed in frame N+1" relationship are unchanged; sim/tb_piano_bank.sv
// checks the per-voice output against piano_modal sample by sample.
module natural38_piano_bank #(
    parameter integer NVOX = 42,
    parameter integer VPV  = 6,
    parameter SINE_FILE = "rom/piano_sine.hex",
    parameter integer RELEASE_SAMPLES = 31232,
    parameter TRANSIENT_ENABLE = 1, parameter EXPR_VOICES=4, parameter EXPRESSION=0
)(
    input clk, input rst, input ce,
    input [NVOX-1:0] v_gate,
    input [NVOX-1:0] v_enable,
    input [NVOX*32-1:0] v_fcw,
    output [NVOX*16-1:0] v_pcm,
    input expression_active,input[EXPR_VOICES*6-1:0]expression_notes
);
function integer reference_index;input integer n;begin case(n)
0:reference_index=4;
1:reference_index=5;
2:reference_index=6;
3:reference_index=0;
4:reference_index=1;
5:reference_index=2;
6:reference_index=3;
7:reference_index=4;
8:reference_index=5;
9:reference_index=6;
10:reference_index=0;
11:reference_index=1;
12:reference_index=2;
13:reference_index=3;
14:reference_index=11;
15:reference_index=12;
16:reference_index=13;
17:reference_index=7;
18:reference_index=8;
19:reference_index=9;
20:reference_index=10;
21:reference_index=18;
22:reference_index=19;
23:reference_index=20;
24:reference_index=14;
25:reference_index=15;
26:reference_index=16;
27:reference_index=17;
28:reference_index=18;
29:reference_index=19;
30:reference_index=20;
31:reference_index=14;
32:reference_index=15;
33:reference_index=16;
34:reference_index=17;
35:reference_index=3;
36:reference_index=0;
37:reference_index=7;
38:reference_index=3;
39:reference_index=3;
default:reference_index=3;endcase end endfunction
    // Physical-key order, same tables as synth21.v hands to each voice.
    function [127:0] piano_file;
        input integer index;
        begin
            case(reference_index(index))
                0:piano_file="rom/piano_00.hex";  1:piano_file="rom/piano_01.hex";
                2:piano_file="rom/piano_02.hex";  3:piano_file="rom/piano_03.hex";
                4:piano_file="rom/piano_04.hex";  5:piano_file="rom/piano_05.hex";
                6:piano_file="rom/piano_06.hex";  7:piano_file="rom/piano_07.hex";
                8:piano_file="rom/piano_08.hex";  9:piano_file="rom/piano_09.hex";
               10:piano_file="rom/piano_10.hex"; 11:piano_file="rom/piano_11.hex";
               12:piano_file="rom/piano_12.hex"; 13:piano_file="rom/piano_13.hex";
               14:piano_file="rom/piano_14.hex"; 15:piano_file="rom/piano_15.hex";
               16:piano_file="rom/piano_16.hex"; 17:piano_file="rom/piano_17.hex";
               18:piano_file="rom/piano_18.hex"; 19:piano_file="rom/piano_19.hex";
               20:piano_file="rom/piano_20.hex";
               default:piano_file="rom/piano_11.hex";
            endcase
        end
    endfunction
    // Same seeds as voice.v passes to its own piano_modal instance.
    function integer ks_delay;
        input integer index;
        begin
            case(reference_index(index))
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

    localparam integer NENG = (NVOX + VPV - 1) / VPV;
    localparam [31:0] RELEASE_STEP = 32'hffff0000 / RELEASE_SAMPLES;
    localparam integer NWORD = 19;                 // context words per voice

    genvar e;
    generate for(e=0; e<NENG; e=e+1) begin: ENG
        localparam integer K0 = VPV*e;
        localparam integer K1 = VPV*e + 1;
        localparam integer K2 = VPV*e + 2;

        // Losslessly split constant records into 32-bit physical-ROM lanes.
        // Every lane is read in parallel in the ORIGINAL state-1 clock edge.
        // The small final field stays in logic to avoid a mostly empty block.

        // ---- one sine ROM per engine (block RAM, registered read) ----
        reg signed [15:0] sine[0:1023] /* synthesis syn_romstyle="block_rom" */;
        initial $readmemh(SINE_FILE,sine);

        // ---- context RAM: VPV voices x NWORD words ----
        reg [103:0] ctxm[0:VPV*NWORD-1] /* synthesis syn_ramstyle="block_ram" */;
        integer ci;
        initial for(ci=0; ci<VPV*NWORD; ci=ci+1) ctxm[ci]=104'd0;

        // Modal state lives directly in ctxm, one read/write per mode.
        reg [31:0] next_phase;
        reg [27:0] next_fast,next_slow;
        reg [15:0] next_attack;

        // ---- FSM and engine registers, copied from piano_modal ----
        reg [3:0] index;
        reg [4:0] state;
        reg old_gate,old_enable,trigger,frame_gate;
        wire [207:0] cfg;
        reg [31:0] frame_fcw,phase_value;
        reg [55:0] frequency_product;
        reg [27:0] ef,es;
        reg [44:0] fast_product,slow_product /* synthesis syn_dspstyle="dsp" */;
        wire [27:0] fast_loss=(fast_product[44:24]==0)?28'd1:{7'd0,fast_product[44:24]};
        wire [27:0] slow_loss=(slow_product[44:24]==0)?28'd1:{7'd0,slow_product[44:24]};
        reg [15:0] ea;
        reg [32:0] level_product;
        reg [9:0] sine_address;
        reg signed [15:0] sine_value;
        reg signed [32:0] sample_product;
        reg signed [21:0] accumulator;
        reg signed [28:0] mul_a;
        reg signed [17:0] mul_b;
        reg signed [46:0] mul_result /* synthesis syn_dspstyle="dsp" */;
        reg [15:0] attack,frame_gain;
        reg [31:0] release_level;
        reg [15:0] release_left;
        reg [15:0] noise_lfsr,noise_rate;
        reg signed [15:0] noise_previous,frame_noise;
        reg signed [17:0] noise_lowpass;
        reg [23:0] noise_env;
        reg signed [15:0] pcm;
        reg busy;
        wire noise_bit=noise_lfsr[15]^noise_lfsr[13]^noise_lfsr[12]^noise_lfsr[10];
        wire signed [18:0] noise_difference=$signed(noise_lfsr)-$signed(noise_previous);
        wire signed [18:0] noise_next=$signed(noise_lowpass)+
            ((noise_difference-$signed(noise_lowpass))>>>1);
        wire [16:0] rate_fast={1'b0,cfg[63:48]}+(frame_gate?17'd0:{1'b0,cfg[167:152]});
        wire [16:0] rate_slow={1'b0,cfg[79:64]}+(frame_gate?17'd0:{1'b0,cfg[167:152]});
        wire [27:0] loss=(mul_result[46:24]==0)?28'd1:{5'd0,mul_result[46:24]};
        wire [28:0] level_sum={1'b0,ef}+{1'b0,es};
        wire [16:0] level={1'b0,level_sum[27:12]};
        wire [16:0] attack_sum={1'b0,ea}+{1'b0,cfg[151:136]};
        wire signed [21:0] next_sum=accumulator+(sample_product>>>15);
        wire signed [46:0] scaled=mul_result>>>16;

        // ---- scheduling ----
        localparam [2:0] E_IDLE=3'd0, E_SWIN=3'd1, E_RUN=3'd2, E_SWOUT=3'd3, E_NEXT=3'd4;
        reg [2:0] ephase;
        reg [2:0] slot;
        reg [6:0] widx;
        reg sub;                       // 0 = address phase, 1 = data phase
        reg [103:0] ctx_q;
        reg ctx_we;
        reg [6:0] ctx_wa;
        reg [103:0] ctx_wd;
        reg [15:0] pcm_hold[0:VPV-1];

        wire expression_slot;
        wire[31:0]expression_pitch;
        wire expression_retrigger;
        wire[15:0]expression_seed;
        if(EXPRESSION && e*VPV<EXPR_VOICES)begin: PHYSICAL_EXPRESSION
            localparam EV=(EXPR_VOICES-e*VPV<VPV)?EXPR_VOICES-e*VPV:VPV;
            reg[EV*6-1:0]notes_q;
            reg[EV*32-1:0]pitch_q;
            reg[EV-1:0]retrigger_q;
            reg active_q;
            integer pn;
            always @(posedge clk)begin
                if(rst)begin notes_q<=0;pitch_q<=0;retrigger_q<=0;active_q<=0;end
                else if(ce)begin
                    notes_q<=expression_notes[e*VPV*6+:EV*6];pitch_q<=v_fcw[e*VPV*32+:EV*32];active_q<=expression_active;
                    for(pn=0;pn<EV;pn=pn+1)retrigger_q[pn]<=v_fcw[(e*VPV+pn)*32+:32]!=pitch_q[pn*32+:32];
                end
            end
            assign expression_slot=active_q && slot<EV;
            assign expression_pitch=pitch_q[slot*32+:32];
            assign expression_retrigger=expression_slot && retrigger_q[slot];
            wire[5:0]note_id=expression_slot?notes_q[slot*6+:6]:(e*VPV+slot);
            assign expression_seed=ks_delay(note_id);
            // Swap-in already provides six clocks before this voice runs. Resolve
            // its model in that window, splitting slot -> note -> ROM address.
            reg[5:0]model_note;
            reg[4:0]reference_id;
            always @(posedge clk)begin
                if(rst)begin model_note<=0;reference_id<=0;end
                else begin model_note<=note_id;reference_id<=reference_index(model_note);end
            end
            reg[207:0]model[0:511] /* synthesis syn_romstyle="block_rom" */;
            reg[207:0]model_q;
            initial $readmemh("rom/expression_piano_models.hex",model);
            always @(posedge clk)begin
                if(rst)model_q<=0;
                else if(ephase==E_RUN && state==1)model_q<=model[{reference_id,index}];
            end
            assign cfg=model_q;
        end else begin: FIXED_CONFIG
        assign expression_slot=0;assign expression_pitch=0;assign expression_retrigger=0;assign expression_seed=0;
        natural38_config_rom #(.ENGINE(e)) config_rom(
            .clk(clk),.rst(rst),.en(ephase==E_RUN && state==1),
            .addr({slot,index}),.q(cfg));
        end

        wire [6:0] caddr = slot*NWORD + widx;
        wire [5:0] actv  = VPV*e + slot;
        // Only these five voices may route into this engine. Global variable
        // part selects otherwise admit unreachable slots from adjacent engines.
        wire [VPV-1:0] local_gates=v_gate[e*VPV+:VPV];
        wire [VPV-1:0] local_enables=v_enable[e*VPV+:VPV];
        wire [VPV*32-1:0] local_fcw=v_fcw[e*VPV*32+:VPV*32];
        localparam [15:0] S0=ks_delay(e*VPV),S1=ks_delay(e*VPV+1),S2=ks_delay(e*VPV+2),S3=ks_delay(e*VPV+3),S4=ks_delay(e*VPV+4),S5=ks_delay(e*VPV+5);
        localparam [95:0] LOCAL_SEEDS={S5,S4,S3,S2,S1,S0};
        wire [15:0] act_seed_delay=expression_slot?expression_seed:LOCAL_SEEDS[slot*16+:16];
        wire act_gate = local_gates[slot];
        wire act_enable  = local_enables[slot];
        wire [31:0] act_fcw = expression_slot?expression_pitch:local_fcw[slot*32 +: 32];
        wire new_note = act_enable && act_gate && (!old_gate || !old_enable || expression_retrigger);

        // context RAM ports: one synchronous read, one synchronous write
        wire[6:0]read_addr=ephase==E_RUN ? slot*NWORD+index : ((ephase==E_SWIN && sub && widx<NWORD-1)?caddr+7'd1:caddr);
        always @(posedge clk) ctx_q <= ctxm[read_addr];
        always @(posedge clk) if(ctx_we) ctxm[ctx_wa] <= ctx_wd;

        // word index -> live state / live state -> word
        task load_word;
            input [6:0] w;
            input [103:0] d;
            begin
                if(w==7'd16) begin
                    noise_env<=d[23:0]; noise_lowpass<=d[41:24];
                    frame_noise<=d[57:42]; noise_previous<=d[73:58];
                    noise_lfsr<=d[89:74];
                end else if(w==7'd17) begin
                    release_level<=d[31:0]; release_left<=d[47:32];
                    attack<=d[63:48]; frame_gain<=d[79:64];
                    accumulator<=d[101:80];
                end else begin
                    old_gate<=d[0]; old_enable<=d[1];
                end
            end
        endtask

        reg [103:0] pack_w;
        always @* begin
            pack_w=104'd0;
            if(widx==7'd16) begin
                pack_w[23:0]=noise_env; pack_w[41:24]=noise_lowpass;
                pack_w[57:42]=frame_noise; pack_w[73:58]=noise_previous;
                pack_w[89:74]=noise_lfsr;
            end else if(widx==7'd17) begin
                pack_w[31:0]=release_level; pack_w[47:32]=release_left;
                pack_w[63:48]=attack; pack_w[79:64]=frame_gain;
                pack_w[101:80]=accumulator;
            end else begin
                pack_w[0]=old_gate; pack_w[1]=old_enable;
            end
        end

        always @(posedge clk) begin
            if(rst) begin
                next_phase<=0;next_fast<=0;next_slow<=0;next_attack<=0;
                ephase<=E_IDLE; slot<=0; widx<=16; sub<=0; ctx_we<=0;
                ctx_wa<=0; ctx_wd<=0;
                pcm<=0; busy<=0; state<=0; index<=0;
                pcm_hold[0]<=0; pcm_hold[1]<=0; pcm_hold[2]<=0; pcm_hold[3]<=0; pcm_hold[4]<=0;pcm_hold[5]<=0;
                old_gate<=0; old_enable<=0; trigger<=0; frame_gate<=0;
                frame_fcw<=0; phase_value<=0; frequency_product<=0;
                fast_product<=0;slow_product<=0;ef<=0; es<=0; ea<=0; level_product<=0; sine_address<=0; sine_value<=0;
                sample_product<=0; accumulator<=0; mul_a<=0; mul_b<=0; mul_result<=0;
                attack<=0; release_level<=0; release_left<=0; frame_gain<=0;
                noise_lfsr<=16'hace1 ^ ks_delay(VPV*e); noise_rate<=0; noise_env<=0;
                noise_previous<=0; noise_lowpass<=0; frame_noise<=0;
            end else begin
                mul_result<=mul_a*mul_b;
                ctx_we<=0;
                case(ephase)
                // ------------------------------------------------ idle
                E_IDLE: begin
                    pcm<=0; busy<=0;
                    if(ce) begin
                        slot<=0; widx<=16; sub<=0; state<=0; index<=0;
                        ephase<=E_SWIN;
                    end
                end
                // ------------------------------------------------ swap in
                E_SWIN: begin
                    busy<=1;
                    if(!sub) sub<=1;
                    else begin
                        load_word(widx,ctx_q);
                        if(widx==NWORD-1) begin
                            widx<=16; ephase<=E_RUN; state<=0;
                        end else widx<=widx+1;
                    end
                end
                // ------------------------------------------------ run
                E_RUN: begin
                    case(state)
                    // frame-level update for the active voice; this mirrors the
                    // if(ce) block of piano_modal and lives in this always block
                    // so every register has a single driver.
                    0: begin
                        old_gate<=act_gate; old_enable<=act_enable; frame_gate<=act_gate;
                        if(!act_enable) begin
                            pcm<=0;
                            attack<=0; release_level<=0; release_left<=0;
                            noise_env<=0; noise_lowpass<=0; noise_previous<=0; frame_noise<=0;
                            widx<=16; sub<=0; ephase<=E_SWOUT;
                        end else begin
                            trigger<=new_note; frame_fcw<=act_fcw; accumulator<=0;
                            state<=1;
                        end
                    end
                    // Use the existing ROM wait cycle, not an additional state.
                    // Controls remain sampled in state0; later mode iterations
                    // visit state1 too, so update frame scalars only at index0.
                    1: begin
                        if(index==0) begin
                            if(trigger) begin
                                attack<=16'd1285; release_level<=32'hffff0000;
                                release_left<=RELEASE_SAMPLES; frame_gain<=16'd1285;
                                noise_lfsr<=16'hace1 ^ act_seed_delay;
                                noise_previous<=0; noise_lowpass<=0; frame_noise<=0;
                            end else begin
                                noise_lfsr<={noise_lfsr[14:0],noise_bit};
                                noise_previous<=$signed(noise_lfsr);
                                noise_lowpass<=noise_next[17:0];
                                if(noise_lowpass>32767) frame_noise<=16'sh7fff;
                                else if(noise_lowpass< -32768) frame_noise<=16'sh8000;
                                else frame_noise<=noise_lowpass[15:0];
                                if(frame_gate) begin
                                    attack<=(attack>16'd64250)?16'hffff:attack+16'd1285;
                                    frame_gain<=(attack>16'd64250)?16'hffff:attack+16'd1285;
                                end else if(release_left>1 && release_level>RELEASE_STEP) begin
                                    release_left<=release_left-1'b1;
                                    release_level<=release_level-RELEASE_STEP;
                                    frame_gain<=(release_level-RELEASE_STEP)>>16;
                                end else begin
                                    release_left<=0; release_level<=0; frame_gain<=0;
                                end
                            end
                        end
                        state<=2;
                    end
                    2: begin
                        frequency_product<=frame_fcw*cfg[103:80];
                        phase_value<=trigger?cfg[135:104]:ctx_q[31:0];
                        ef<=trigger?{cfg[23:0],4'd0}:ctx_q[59:32];
                        es<=trigger?{cfg[47:24],4'd0}:ctx_q[87:60];
                        ea<=trigger?cfg[151:136]:ctx_q[103:88];
                        if(index==0) begin
                            if(trigger) noise_env<=TRANSIENT_ENABLE?{cfg[183:168],8'd0}:24'd0;
                            noise_rate<=cfg[199:184];
                        end
                        state<=3;
                    end
                    3: begin
                        next_phase<=phase_value+frequency_product[47:16];
                        sine_address<=phase_value[31:22];
                        fast_product<=ef*rate_fast;
                        slow_product<=es*rate_slow;
                        mul_a<=$signed({1'b0,level}); mul_b<=$signed({2'b0,ea});
                        state<=4;
                    end
                    4: begin
                        sine_value<=sine[sine_address];
                        next_fast<=(frame_gain==0 || ef<512 || fast_loss>=ef)?28'd0:ef-fast_loss;
                        next_slow<=(frame_gain==0 || es<512 || slow_loss>=es)?28'd0:es-slow_loss;
                        next_attack<=attack_sum[16]?16'hffff:attack_sum[15:0];
                        state<=5;
                    end
                    5: begin level_product<=mul_result[32:0]; state<=6; end
                    6: begin
                        mul_a<=sine_value;
                        mul_b<=$signed({2'b0,level_product[31:16]});
                        ctx_we<=1;ctx_wa<=slot*NWORD+index;
                        ctx_wd<={next_attack,next_slow,next_fast,next_phase};
                        state<=7;
                    end
                    7: state<=8;
                    8: begin sample_product<=mul_result[32:0]; state<=9; end
                    9: begin
                        accumulator<=next_sum;
                        if(index==15) begin
                            mul_a<=frame_noise;
                            mul_b<=$signed({2'b0,noise_env[23:8]});
                            state<=12;
                        end else begin index<=index+1'b1; state<=1; end
                    end
                    12: state<=13;
                    13: begin
                        accumulator<=accumulator+(mul_result>>>16);
                        mul_a<=$signed({1'b0,noise_env});
                        mul_b<=$signed({2'b0,noise_rate});
                        state<=14;
                    end
                    14: state<=15;
                    15: begin
                        noise_env<=(frame_gain==0 || noise_env<32 || loss>=noise_env)?24'd0:noise_env-loss;
                        mul_a<=accumulator; mul_b<=$signed({2'b0,frame_gain});
                        state<=16;
                    end
                    16: state<=17;
                    17: begin
                        if(scaled>32767) pcm<=16'sh7fff;
                        else if(scaled< -32768) pcm<=16'sh8000;
                        else pcm<=scaled[15:0];
                        state<=0; widx<=16; sub<=0; ephase<=E_SWOUT;
                    end
                    default: state<=1;
                    endcase
                end
                // ------------------------------------------------ swap out
                E_SWOUT: begin
                    begin
                        ctx_we<=1; ctx_wa<=caddr; ctx_wd<=pack_w;
                        sub<=0;
                        if(widx==NWORD-1) begin
                            widx<=16; pcm_hold[slot]<=pcm; ephase<=E_NEXT;
                        end else widx<=widx+1;
                    end
                end
                // ------------------------------------------------ next voice
                E_NEXT: begin
                    if(slot==VPV-1) begin
                        slot<=0; ephase<=E_IDLE;
                    end else begin
                        slot<=slot+1'b1; widx<=16; sub<=0; state<=0; index<=0;
                        ephase<=E_SWIN;
                    end
                end
                default: ephase<=E_IDLE;
                endcase
            end
        end

        // publish per-voice samples
        assign v_pcm[(VPV*e+0)*16 +: 16] = pcm_hold[0];
        assign v_pcm[(VPV*e+1)*16 +: 16] = pcm_hold[1];
        assign v_pcm[(VPV*e+2)*16 +: 16] = pcm_hold[2];
        assign v_pcm[(VPV*e+3)*16 +: 16] = pcm_hold[3];
        assign v_pcm[(VPV*e+4)*16 +: 16] = pcm_hold[4];
        assign v_pcm[(VPV*e+5)*16 +: 16] = pcm_hold[5];
    end endgenerate
endmodule
