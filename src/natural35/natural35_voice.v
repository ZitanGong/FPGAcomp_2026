module natural35_voice #(
    parameter OUTER_ADSR=0,parameter EXTERNAL_BEND=0,parameter ENV_CFG_REGISTERED=0,parameter EXTERNAL_WAVE=0,
    parameter FILE = "rom/timbres4.hex",
    parameter PIANO_FILE = "rom/piano_modes.hex", parameter WAVE_COMPACT=0,
    parameter [15:0] NOTE_GAIN = 16'd32768,
    parameter integer KS_DELAY = 195,
    parameter [12:0] KS_BLEND = 13'd2048,
    parameter [4:0] KS_LOSS_SHIFT = 5'd8,
    parameter [15:0] KS_NOTE_GAIN = 16'd32768,
    // One shift gives 2x held loss after note-off; v6 used two (4x).
    parameter integer KS_RELEASE_DROP = 1, parameter EXPRESSION_GAIN=0, parameter CONTROL_PIPELINE=0
)(
    input clk, input rst, input ce, input gate,
    input [1:0] timbre,
    input signed [15:0] pitch_bend, input physical_adsr,
    input [31:0] fcw,
    input signed [15:0] piano_in,
    input [15:0] a_n, input [15:0] d_n,
    input [15:0] s_lv, input [15:0] r_n,
    output reg signed [15:0] pcm,
    output reg valid,output div_request,output[15:0]div_num,div_den,input[15:0]div_quo,div_rem,
    output wave_en,output[11:0]wave_addr,input signed[15:0]wave_in,
    input expression_active,input[15:0]expression_gain,input[43:0]pluck_params
);
    // 临时测试：D3 使用固定种子，其他音保持原种子
    wire [15:0] ks_seed =(KS_DELAY == 348) ? 16'hace1 : (16'hace1 ^ KS_DELAY);
    (* syn_preserve = 1 *) reg [31:0] phase;
    wire [15:0] adsr_env;
    wire [2:0] state;
    wire signed [15:0] wave_attack, wave_body;
    reg [15:0] amp;reg signed[15:0]body_delay;
    
    // The hybrid modal piano runs in the shared piano_bank (see synth21.v), so
    // this voice only consumes its own sample. PIANO_FILE is kept for backwards
    // compatibility with existing instantiations and is otherwise unused.
    wire signed [15:0] piano_sample = piano_in;
    reg old_gate;
    reg [1:0] old_timbre;
    reg [4:0] v;
    
    reg signed [15:0] wave_mix;
    reg signed [33:0] prod /* synthesis syn_dspstyle="dsp" */;

    // Timbre 2: one independent Karplus-Strong string per key.  The memory is
    // filled from the 52.5 MHz domain in under 10 us, then updated once per
    // audio sample.  The two-point average is the loop's dispersion/damping
    // filter and also contributes the familiar half-sample tuning delay.
    // Q16.8 state keeps sub-LSB feedback losses; 16-bit integer feedback alone
    // overdamps a quiet high string when a nonzero loss is rounded up.
    localparam KS_AW = (EXPRESSION_GAIN || KS_DELAY>512) ? 10 : 9;
    reg signed [23:0] ks_mem [0:(1<<KS_AW)-1] /* synthesis syn_ramstyle="block_ram" */;
    reg [KS_AW-1:0] ks_ptr, ks_read_ptr, ks_fill_ptr;
    reg [15:0] ks_lfsr;
    reg signed [15:0] ks_noise_z1;
    reg signed [23:0] ks_read, ks_z1;
    reg signed [15:0] ks_out;
    reg ks_filling, ks_active, ks_pending;
    wire physical_expression=EXPRESSION_GAIN && expression_active;
    reg[31:0]last_fcw;
    reg[9:0]dynamic_delay;
    reg[12:0]dynamic_blend;
    reg[4:0]dynamic_loss;
    wire[9:0]loop_delay=physical_expression?dynamic_delay:KS_DELAY;
    wire[12:0]loop_blend;
    generate if(CONTROL_PIPELINE && EXPRESSION_GAIN)begin: BLEND_STAGE
        reg[12:0]blend_q;
        always @(posedge clk)if(rst)blend_q<=KS_BLEND;else blend_q<=physical_expression?dynamic_blend:KS_BLEND;
        assign loop_blend=blend_q;
    end else assign loop_blend=physical_expression?dynamic_blend:KS_BLEND;
    endgenerate
    wire[4:0]loop_loss=physical_expression?dynamic_loss:KS_LOSS_SHIFT;
    // Read -> average -> magnitude -> rounded loss -> RAM write.
    // These stages finish before the next sample (1024 fabric clocks apart).
    // Output/z1/quiet tracking stay at read+1, preserving PCM sample timing.
    reg [2:0] ks_feedback_v;
    reg [KS_AW-1:0] ks_feedback_addr;
    (* syn_preserve = 1 *) reg signed [23:0] ks_average_q;
    (* syn_preserve = 1 *) reg [23:0] ks_avg_abs_q;
    (* syn_preserve = 1 *) reg [23:0] ks_loss_mag_q;
    reg [4:0] ks_loss_shift_q;
    reg [23:0] ks_cycle_peak;
    reg [1:0] ks_quiet_cycles;
    wire ks_feedback_bit=ks_lfsr[15]^ks_lfsr[13]^ks_lfsr[12]^ks_lfsr[10];
    wire signed [16:0] ks_noise_sum=$signed(ks_lfsr)+ks_noise_z1;
    wire signed [15:0] ks_excitation=ks_noise_sum>>>1;
    wire [31:0] fcw_eff;
    generate if(EXTERNAL_BEND)begin: SHARED_BEND
        assign fcw_eff=fcw;
    end else begin: LOCAL_BEND
        reg signed [48:0] pitch_product_q /* synthesis syn_preserve=1 */;
        reg [31:0] pitch_base_q /* synthesis syn_preserve=1 */;
        reg [31:0] organ_fcw_q /* synthesis syn_preserve=1 */;
        wire signed [48:0] pitch_delta=pitch_product_q>>>15;
        assign fcw_eff=timbre<2 ? organ_fcw_q : fcw;
        always @(posedge clk)begin
            if(rst)begin
                pitch_product_q<=0;pitch_base_q<=0;organ_fcw_q<=0;
            end else begin
                pitch_product_q<=$signed({1'b0,fcw})*$signed(pitch_bend);
                pitch_base_q<=fcw;
                organ_fcw_q<=pitch_base_q+pitch_delta[31:0];
            end
        end
    end endgenerate
    wire signed [24:0] ks_pair_sum=ks_read+ks_z1;
    // Truncate symmetrically so the averaging filter does not inject a DC bias.
    wire signed [24:0] ks_pair_unbiased=ks_pair_sum + (ks_pair_sum[24] ? 25'sd1 : 25'sd0);
    wire signed[24:0]ks_difference=$signed({ks_z1[23],ks_z1})-$signed({ks_read[23],ks_read});
    wire signed[38:0]weighted_difference=ks_difference*$signed({1'b0,loop_blend});
    wire signed[38:0]ks_read_ext={{15{ks_read[23]}},ks_read};
    wire signed[38:0]weighted_sum=(ks_read_ext<<<12)+weighted_difference;
    wire signed[38:0]weighted_truncated=weighted_sum+(weighted_sum[38]?39'sd4095:39'sd0);
    wire signed [23:0] ks_average=loop_blend==2048 ? ks_pair_unbiased>>>1 : weighted_truncated>>>12;
    localparam [4:0] KS_RELEASE_SHIFT =
        (KS_LOSS_SHIFT > KS_RELEASE_DROP+2) ? KS_LOSS_SHIFT-KS_RELEASE_DROP : 2;
    wire [4:0] ks_loss_shift = physical_expression ?
        (gate ? loop_loss : (loop_loss>KS_RELEASE_DROP+2?loop_loss-KS_RELEASE_DROP:5'd2)) :
        (gate ? KS_LOSS_SHIFT : KS_RELEASE_SHIFT);
    // Round the loss away from zero: even a sub-LSB loss must eventually
    // discharge the string, rather than leaving a fixed-point DC limit cycle.
    wire [23:0] ks_avg_abs=ks_average_q[23] ? (~ks_average_q+1'b1) : ks_average_q;
    wire [23:0] ks_loss_mag=(ks_avg_abs_q==0) ? 24'd0 :
        ((ks_avg_abs_q-24'd1)>>ks_loss_shift_q)+24'd1;
    wire signed [23:0] ks_loss=ks_average_q[23] ? -$signed(ks_loss_mag_q) : $signed(ks_loss_mag_q);
    wire signed [24:0] ks_damped={ks_average_q[23],ks_average_q}
                                  -{ks_loss[23],ks_loss};
    wire [23:0] ks_abs=ks_read[23] ? (~ks_read+1'b1) : ks_read;
    wire [23:0] ks_cycle_peak_next=(ks_abs>ks_cycle_peak) ? ks_abs : ks_cycle_peak;

    wire note_trigger = gate && (!old_gate || timbre != old_timbre || (physical_expression && timbre==2 && last_fcw!=fcw));
    // Snapshot the original CE decision, then address the string RAM one
    // fabric clock later. A gate/pitch change on CE cannot be missed. The
    // read still completes before v[3], so PCM/valid retain their schedule.
    reg ks_ce_q,ks_trigger_q,ks_timbre_q;
    reg[15:0]ks_seed_q;
    reg[27:0]params_ce_q;
    wire[15:0]selected_seed=physical_expression ?
        (pluck_params[43:34]==348?16'hace1:(16'hace1^{6'd0,pluck_params[43:34]})) : ks_seed;
    wire ks_tick=CONTROL_PIPELINE?ks_ce_q:ce;
    wire ks_trigger=CONTROL_PIPELINE?ks_trigger_q:note_trigger;
    wire ks_timbre=CONTROL_PIPELINE?ks_timbre_q:(timbre==2'd2);
    always @(posedge clk)begin
        if(rst)begin ks_ce_q<=0;ks_trigger_q<=0;ks_timbre_q<=0;ks_seed_q<=ks_seed;params_ce_q<=0;end
        else begin
            ks_ce_q<=ce;
            if(ce)begin ks_trigger_q<=note_trigger;ks_timbre_q<=timbre==2'd2;ks_seed_q<=selected_seed;params_ce_q<=pluck_params[43:16];end
        end
    end
    wire params_tick=CONTROL_PIPELINE ? (ks_ce_q && ks_timbre_q && ks_trigger_q) : (ce && timbre==2'd2 && note_trigger);
    wire[27:0]params_latched=CONTROL_PIPELINE ? params_ce_q : pluck_params[43:16];
    wire [15:0] selected_env = (timbre==2'd2 || timbre==2'd3) ? 16'hffff : adsr_env;
    // Fold the full-envelope timbres before runtime selection. Preserve the
    // original 33-bit multiply/add and [30:15] slice (including rounding).
    // Only the wavetable/organ envelope needs a runtime multiplication.
    localparam [32:0] KS_TRACKED_AMP = 33'd65535 * KS_NOTE_GAIN + 33'd16384;
    localparam [32:0] PIANO_TRACKED_AMP = 33'd65535 * NOTE_GAIN + 33'd16384;
    wire [32:0] envelope_amp = {1'b0,adsr_env} * NOTE_GAIN + 33'd16384;
    wire use_outer=OUTER_ADSR && physical_adsr;
    wire[15:0]gain_sel=timbre==2 ? (physical_expression?pluck_params[15:0]:KS_NOTE_GAIN) :
        (EXPRESSION_GAIN && expression_active ? expression_gain:NOTE_GAIN);
    wire[15:0]env_sel=(timbre<2 || use_outer) ? adsr_env : 16'hffff;
    reg[15:0]gain_q;(* syn_preserve=1,syn_keep=1 *) reg envelope_used_q;
    wire[15:0]env_retimed=envelope_used_q ? adsr_env : 16'hffff;
    wire[32:0]tracked_amp={1'b0,env_retimed}*gain_q+33'd16384;
    reg[32:0]amp_wide;
    wire signed [33:0] pcm_rounded=prod+34'sd32768-(prod[33] ? 34'sd1 : 34'sd0);
    // Legacy piano banks remain in the original ROM for reproducibility.
    // Timbre 3 now takes its output from u_piano, not these periodic tables.
    wire [1:0] rom_bank=(timbre==2'd3 && KS_DELAY>=207) ? 2'd2 : timbre;

    // Sample all envelope controls on the original CE. Process one fabric
    // clock later, then use the spare amplitude-pipeline slot. PCM/valid keep
    // their original cycle, including changes immediately around CE.
    reg env_ce,env_gate;
    wire[63:0]env_cfg;
    generate if(ENV_CFG_REGISTERED)begin: SHARED_ENV_CFG
        assign env_cfg={a_n,d_n,s_lv,r_n};
    end else begin: LOCAL_ENV_CFG
        reg[63:0]cfg_q;
        always @(posedge clk)if(rst)cfg_q<=0;else if(ce)cfg_q<={a_n,d_n,s_lv,r_n};
        assign env_cfg=cfg_q;
    end endgenerate
    always @(posedge clk)begin
        if(rst)begin env_ce<=0;env_gate<=0;end
        else begin env_ce<=ce;if(ce)env_gate<=gate;end
    end
    natural35_adsr u_env(clk,rst,env_ce,env_gate,env_cfg[63:48],env_cfg[47:32],env_cfg[31:16],env_cfg[15:0],adsr_env,state,div_request,div_num,div_den,div_quo,div_rem);
    assign wave_en=v[0];assign wave_addr={rom_bank,phase[31:22]};
    generate if(EXTERNAL_WAVE)begin: SHARED_WAVE
        assign wave_attack=16'sd0;assign wave_body=wave_in;
    end else begin: LOCAL_WAVE
        natural35_wave_rom #(.FILE(FILE),.AW(12),.COMPACT(WAVE_COMPACT)) u_rom(
            clk,wave_en,wave_addr,wave_attack,wave_body);
    end endgenerate

    always @(posedge clk) begin
        if (rst) begin
            phase<=0; amp<=0; amp_wide<=0;body_delay<=0;gain_q<=0;envelope_used_q<=0;
            old_gate<=0; old_timbre<=0;
            last_fcw<=0;dynamic_delay<=KS_DELAY;dynamic_blend<=KS_BLEND;dynamic_loss<=KS_LOSS_SHIFT;
            wave_mix<=0; prod<=0;
            ks_ptr<=0; ks_read_ptr<=0; ks_fill_ptr<=0;
            //ks_lfsr<=16'hace1^KS_DELAY; ks_noise_z1<=0;
            ks_lfsr<=ks_seed; ks_noise_z1<=0;
            ks_read<=0; ks_z1<=0; ks_out<=0;
            ks_filling<=0; ks_active<=0; ks_pending<=0;
            ks_feedback_v<=0; ks_feedback_addr<=0;
            ks_average_q<=0; ks_avg_abs_q<=0; ks_loss_mag_q<=0; ks_loss_shift_q<=0;
            ks_cycle_peak<=0; ks_quiet_cycles<=0;
            pcm<=0; v<=0; valid<=0;
        end else begin
            ks_feedback_v<={ks_feedback_v[1:0],ks_pending};
            v <= {v[3:0],ce};
            valid<=v[4];
            if (ce) begin
                phase <= phase + fcw_eff;
                old_gate <= gate;
                old_timbre <= timbre;
                last_fcw<=fcw;
            end
            if(params_tick)begin
                dynamic_delay<=params_latched[27:18];
                dynamic_blend<=params_latched[17:5];
                dynamic_loss<=params_latched[4:0];
            end

            // Noise-burst initialization has priority over loop playback.
            if (ks_tick && ks_timbre && ks_trigger) begin
                ks_fill_ptr<=0;
                //ks_lfsr<=16'hace1^KS_DELAY;
                ks_lfsr<=CONTROL_PIPELINE?ks_seed_q:selected_seed;
                ks_noise_z1<=0;
                ks_filling<=1;
                ks_active<=0;
                ks_pending<=0;
                ks_feedback_v<=0;
                ks_out<=0;
                ks_cycle_peak<=0;
                ks_quiet_cycles<=0;
            end else if (ks_filling) begin
                ks_mem[ks_fill_ptr]<={ks_excitation,8'd0};
                ks_noise_z1<=$signed(ks_lfsr);
                ks_lfsr<={ks_lfsr[14:0],ks_feedback_bit};
                if (ks_fill_ptr==loop_delay-1) begin
                    ks_fill_ptr<=0;
                    ks_ptr<=0;
                    ks_z1<=0;
                    ks_filling<=0;
                    ks_active<=1;
                end else ks_fill_ptr<=ks_fill_ptr+1'b1;
            end else begin
                if (ks_tick && ks_timbre && ks_active) begin
                    ks_read<=ks_mem[ks_ptr];
                    ks_read_ptr<=ks_ptr;
                    ks_ptr<=(ks_ptr==loop_delay-1) ? 0 : ks_ptr+1'b1;
                    ks_pending<=1;
                end else if (ks_pending) begin
                    ks_average_q<=ks_average;
                    ks_feedback_addr<=ks_read_ptr;
                    // v7 used gate on THIS clock, not on ce or writeback.
                    ks_loss_shift_q<=ks_loss_shift;
                    ks_z1<=ks_read;
                    ks_out<=ks_read[23:8];
                    ks_pending<=0;
                    // A zero crossing says nothing about the remaining string.
                    // End only after FOUR complete delay-line passes below
                    // 8 LSB. Converting Q16.8 to integer bounds the final
                    // discontinuity to 8 LSB before voice/mixer gain (-72 dBFS).
                    ks_cycle_peak<=ks_cycle_peak_next;
                    if (ks_read_ptr==loop_delay-1) begin
                        ks_cycle_peak<=0;
                        if (ks_cycle_peak_next<24'd2048) begin
                            if (ks_quiet_cycles==2'd3) begin
                                ks_active<=0;
                                ks_out<=0;
                            end else ks_quiet_cycles<=ks_quiet_cycles+1'b1;
                        end else ks_quiet_cycles<=0;
                    end
                end
                if (ks_feedback_v[0]) ks_avg_abs_q<=ks_avg_abs;
                if (ks_feedback_v[1]) ks_loss_mag_q<=ks_loss_mag;
                if (ks_feedback_v[2]) ks_mem[ks_feedback_addr]<=ks_damped[23:0];
            end

            if (v[0]) begin
                gain_q<=gain_sel;envelope_used_q<=timbre<2 || use_outer;
            end
            if (v[1]) begin
                amp_wide<=tracked_amp;
                body_delay <= wave_body;
            end
            if (v[2])begin wave_mix<=body_delay;amp<=amp_wide[30:15];end
            if (v[3]) prod <= (timbre==2'd2 ? ks_out :
                              timbre==2'd3 ? piano_sample : wave_mix)
                              *$signed({1'b0,amp});
            if (v[4]) pcm <= pcm_rounded[31:16];
        end
    end
endmodule
