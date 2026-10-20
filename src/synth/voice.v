module voice #(
    parameter FILE = "rom/timbres4.hex",
    parameter PIANO_FILE = "rom/piano_modes.hex", parameter WAVE_COMPACT=0,
    parameter [15:0] NOTE_GAIN = 16'd32768,
    parameter integer KS_DELAY = 195,
    parameter [4:0] KS_LOSS_SHIFT = 5'd8,
    parameter [15:0] KS_NOTE_GAIN = 16'd32768,
    // One shift gives 2x held loss after note-off; v6 used two (4x).
    parameter integer KS_RELEASE_DROP = 1
)(
    input clk, input rst, input ce, input gate,
    input [1:0] timbre,
    input signed [15:0] pitch_bend,
    input [31:0] fcw,
    input signed [15:0] piano_in,
    input [15:0] a_n, input [15:0] d_n,
    input [15:0] s_lv, input [15:0] r_n,
    output reg signed [15:0] pcm,
    output reg valid
);
    // 临时测试：D3 使用固定种子，其他音保持原种子
    wire [15:0] ks_seed =(KS_DELAY == 348) ? 16'hace1 : (16'hace1 ^ KS_DELAY);
    (* syn_preserve = 1 *) reg [31:0] phase;
    wire [15:0] adsr_env;
    wire [2:0] state;
    wire signed [15:0] wave_attack, wave_body;
    reg [15:0] amp, colour;
    reg [15:0] spectral_age;
    // The hybrid modal piano runs in the shared piano_bank (see synth21.v), so
    // this voice only consumes its own sample. PIANO_FILE is kept for backwards
    // compatibility with existing instantiations and is otherwise unused.
    wire signed [15:0] piano_sample = piano_in;
    reg old_gate;
    reg [1:0] old_timbre;
    reg [4:0] v;
    reg signed [32:0] attack_product, body_product;
    reg signed [15:0] wave_mix;
    reg signed [33:0] prod /* synthesis syn_dspstyle="dsp" */;

    // Timbre 2: one independent Karplus-Strong string per key.  The memory is
    // filled from the 52.5 MHz domain in under 10 us, then updated once per
    // audio sample.  The two-point average is the loop's dispersion/damping
    // filter and also contributes the familiar half-sample tuning delay.
    // Q16.8 state keeps sub-LSB feedback losses; 16-bit integer feedback alone
    // overdamps a quiet high string when a nonzero loss is rounded up.
    reg signed [23:0] ks_mem [0:511] /* synthesis syn_ramstyle="block_ram" */;
    reg [8:0] ks_ptr, ks_read_ptr, ks_fill_ptr;
    reg [15:0] ks_lfsr;
    reg signed [15:0] ks_noise_z1;
    reg signed [23:0] ks_read, ks_z1;
    reg signed [15:0] ks_out;
    reg ks_filling, ks_active, ks_pending;
    // Read -> average -> magnitude -> rounded loss -> RAM write.
    // These stages finish before the next sample (1024 fabric clocks apart).
    // Output/z1/quiet tracking stay at read+1, preserving PCM sample timing.
    reg [2:0] ks_feedback_v;
    reg [8:0] ks_feedback_addr;
    (* syn_preserve = 1 *) reg signed [23:0] ks_average_q;
    (* syn_preserve = 1 *) reg [23:0] ks_avg_abs_q;
    (* syn_preserve = 1 *) reg [23:0] ks_loss_mag_q;
    reg [4:0] ks_loss_shift_q;
    reg [23:0] ks_cycle_peak;
    reg [1:0] ks_quiet_cycles;
    wire ks_feedback_bit=ks_lfsr[15]^ks_lfsr[13]^ks_lfsr[12]^ks_lfsr[10];
    wire signed [16:0] ks_noise_sum=$signed(ks_lfsr)+ks_noise_z1;
    wire signed [15:0] ks_excitation=ks_noise_sum>>>1;
    // Explicitly pipeline the organ bend multiplier and FCW addition. The
    // base and product are sampled together; other timbres retain direct FCW.
    reg signed [48:0] pitch_product_q /* synthesis syn_preserve=1 */;
    reg [31:0] pitch_base_q /* synthesis syn_preserve=1 */;
    reg [31:0] organ_fcw_q /* synthesis syn_preserve=1 */;
    wire signed [48:0] pitch_delta=pitch_product_q>>>15;
    wire [31:0] fcw_eff=(timbre==2'd1) ?
        organ_fcw_q : fcw;
    wire signed [24:0] ks_pair_sum=ks_read+ks_z1;
    // Truncate symmetrically so the averaging filter does not inject a DC bias.
    wire signed [24:0] ks_pair_unbiased=ks_pair_sum + (ks_pair_sum[24] ? 25'sd1 : 25'sd0);
    wire signed [23:0] ks_average=ks_pair_unbiased>>>1;
    localparam [4:0] KS_RELEASE_SHIFT =
        (KS_LOSS_SHIFT > KS_RELEASE_DROP+2) ? KS_LOSS_SHIFT-KS_RELEASE_DROP : 2;
    wire [4:0] ks_loss_shift = gate ? KS_LOSS_SHIFT : KS_RELEASE_SHIFT;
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

    wire note_trigger = gate && (!old_gate || timbre != old_timbre);
    wire [15:0] selected_env = (timbre==2'd2 || timbre==2'd3) ? 16'hffff : adsr_env;
    // Fold the full-envelope timbres before runtime selection. Preserve the
    // original 33-bit multiply/add and [30:15] slice (including rounding).
    // Only the wavetable/organ envelope needs a runtime multiplication.
    localparam [32:0] KS_TRACKED_AMP = 33'd65535 * KS_NOTE_GAIN + 33'd16384;
    localparam [32:0] PIANO_TRACKED_AMP = 33'd65535 * NOTE_GAIN + 33'd16384;
    wire [32:0] envelope_amp = {1'b0,adsr_env} * NOTE_GAIN + 33'd16384;
    wire [32:0] tracked_amp = (timbre==2'd2) ? KS_TRACKED_AMP :
                             (timbre==2'd3) ? PIANO_TRACKED_AMP : envelope_amp;
    wire signed [16:0] attack_weight={1'b0,16'hffff-colour};
    wire signed [16:0] body_weight={1'b0,colour};
    wire signed [33:0] blend_sum={{1{attack_product[32]}},attack_product}
                                  +{{1{body_product[32]}},body_product};
    wire signed [33:0] blend_rounded=blend_sum+34'sd32768
                                      -(blend_sum[33] ? 34'sd1 : 34'sd0);
    wire signed [33:0] pcm_rounded=prod+34'sd32768-(prod[33] ? 34'sd1 : 34'sd0);
    // Legacy piano banks remain in the original ROM for reproducibility.
    // Timbre 3 now takes its output from u_piano, not these periodic tables.
    wire [1:0] rom_bank=(timbre==2'd3 && KS_DELAY>=207) ? 2'd2 : timbre;

    adsr u_env(clk,rst,ce,gate,a_n,d_n,s_lv,r_n,adsr_env,state);
    sine_rom #(.FILE(FILE),.AW(12),.COMPACT(WAVE_COMPACT)) u_rom(
        clk,v[0],{rom_bank,phase[31:22]},wave_attack,wave_body);

    always @(posedge clk) begin
        if (rst) begin
            pitch_product_q<=0; pitch_base_q<=0; organ_fcw_q<=0;
            phase<=0; amp<=0; colour<=0; spectral_age<=0;
            old_gate<=0; old_timbre<=0;
            attack_product<=0; body_product<=0; wave_mix<=0; prod<=0;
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
            pitch_product_q<=$signed({1'b0,fcw})*$signed(pitch_bend);
            pitch_base_q<=fcw;
            organ_fcw_q<=pitch_base_q+pitch_delta[31:0];
            v <= {v[3:0],ce};
            valid<=v[4];
            if (ce) begin
                phase <= phase + fcw_eff;
                old_gate <= gate;
                old_timbre <= timbre;

                // 16/65536 at 51.2 kHz: attack spectrum reaches body in 80 ms.
                if (note_trigger) spectral_age<=0;
                else if ((gate || selected_env!=0) && spectral_age<16'hfff0)
                    spectral_age<=spectral_age+16'd16;
                else if (!gate && selected_env==0) spectral_age<=0;

            end

            // Noise-burst initialization has priority over loop playback.
            if (ce && timbre==2'd2 && note_trigger) begin
                ks_fill_ptr<=0;
                //ks_lfsr<=16'hace1^KS_DELAY;
                ks_lfsr<=ks_seed;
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
                if (ks_fill_ptr==KS_DELAY-1) begin
                    ks_fill_ptr<=0;
                    ks_ptr<=0;
                    ks_z1<=0;
                    ks_filling<=0;
                    ks_active<=1;
                end else ks_fill_ptr<=ks_fill_ptr+1'b1;
            end else begin
                if (ce && timbre==2'd2 && ks_active) begin
                    ks_read<=ks_mem[ks_ptr];
                    ks_read_ptr<=ks_ptr;
                    ks_ptr<=(ks_ptr==KS_DELAY-1) ? 9'd0 : ks_ptr+1'b1;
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
                    if (ks_read_ptr==KS_DELAY-1) begin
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
                amp <= tracked_amp[30:15];
                colour <= (timbre==2'd2 || timbre==2'd3) ? spectral_age : 16'hffff;
            end
            if (v[1]) begin
                attack_product <= wave_attack*attack_weight;
                body_product <= wave_body*body_weight;
            end
            if (v[2]) wave_mix <= blend_rounded[31:16];
            if (v[3]) prod <= (timbre==2'd2 ? ks_out :
                              timbre==2'd3 ? piano_sample : wave_mix)
                              *$signed({1'b0,amp});
            if (v[4]) pcm <= pcm_rounded[31:16];
        end
    end
endmodule
