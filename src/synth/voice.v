module voice #(
    parameter FILE = "rom/timbres4.hex",
    parameter PIANO_FILE = "rom/piano_modes.hex",
    parameter [15:0] NOTE_GAIN = 16'd32768,
    parameter integer KS_DELAY = 195,
    parameter [4:0] KS_LOSS_SHIFT = 5'd8,
    parameter [15:0] KS_NOTE_GAIN = 16'd32768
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
    reg [1:0] mode_q /* synthesis syn_preserve=1 */;
    reg [15:0] aq /* synthesis syn_preserve=1 */;
    reg [15:0] dq /* synthesis syn_preserve=1 */;
    reg [15:0] sq /* synthesis syn_preserve=1 */;
    reg [15:0] rq /* synthesis syn_preserve=1 */;
    always @(posedge clk) begin
        if(rst) begin mode_q<=0;aq<=0;dq<=0;sq<=0;rq<=0;end
        else begin mode_q<=timbre;aq<=a_n;dq<=d_n;sq<=s_lv;rq<=r_n;end
    end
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
    reg signed [15:0] ks_mem [0:511] /* synthesis syn_ramstyle="block_ram" */;
    reg [8:0] ks_ptr, ks_read_ptr, ks_fill_ptr;
    reg [15:0] ks_lfsr;
    reg signed [15:0] ks_noise_z1;
    reg signed [15:0] ks_read, ks_z1, ks_out;
    reg ks_filling, ks_active, ks_pending;
    wire ks_feedback_bit=ks_lfsr[15]^ks_lfsr[13]^ks_lfsr[12]^ks_lfsr[10];
    wire signed [16:0] ks_noise_sum=$signed(ks_lfsr)+ks_noise_z1;
    wire signed [15:0] ks_excitation=ks_noise_sum>>>1;
    // Explicitly pipeline the organ bend multiplier and FCW addition. The
    // base and product are sampled together; other timbres retain direct FCW.
    reg signed [48:0] pitch_product_q /* synthesis syn_preserve=1 */;
    reg [31:0] pitch_base_q /* synthesis syn_preserve=1 */;
    reg [31:0] organ_fcw_q /* synthesis syn_preserve=1 */;
    wire signed [48:0] pitch_delta=pitch_product_q>>>15;
    wire [31:0] fcw_eff=(mode_q==2'd1) ?
        organ_fcw_q : fcw;
    wire signed [16:0] ks_pair_sum=ks_read+ks_z1;
    wire signed [15:0] ks_average=ks_pair_sum>>>1;
    wire [4:0] ks_loss_shift = gate ? KS_LOSS_SHIFT :
        (KS_LOSS_SHIFT > 5'd2 ? KS_LOSS_SHIFT-5'd2 : 5'd2);
    wire signed [15:0] ks_loss=ks_average>>>ks_loss_shift;
    wire signed [16:0] ks_damped={ks_average[15],ks_average}
                                  -{ks_loss[15],ks_loss};
    wire [15:0] ks_abs=ks_read[15] ? (~ks_read+1'b1) : ks_read;
    wire [15:0] ks_z1_abs=ks_z1[15] ? (~ks_z1+1'b1) : ks_z1;

    wire note_trigger = gate && (!old_gate || mode_q != old_timbre);
    wire [15:0] selected_env = (mode_q==2'd2 || mode_q==2'd3) ? 16'hffff : adsr_env;
    wire [15:0] active_note_gain = (mode_q==2'd2) ? KS_NOTE_GAIN : NOTE_GAIN;
    wire [32:0] tracked_amp={1'b0,selected_env}*active_note_gain+33'd16384;
    wire signed [16:0] attack_weight={1'b0,16'hffff-colour};
    wire signed [16:0] body_weight={1'b0,colour};
    wire signed [33:0] blend_sum={{1{attack_product[32]}},attack_product}
                                  +{{1{body_product[32]}},body_product};
    wire signed [33:0] blend_rounded=blend_sum+34'sd32768
                                      -(blend_sum[33] ? 34'sd1 : 34'sd0);
    wire signed [33:0] pcm_rounded=prod+34'sd32768-(prod[33] ? 34'sd1 : 34'sd0);
    // Legacy piano banks remain in the original ROM for reproducibility.
    // Timbre 3 now takes its output from u_piano, not these periodic tables.
    wire [1:0] rom_bank=(mode_q==2'd3 && KS_DELAY>=207) ? 2'd2 : mode_q;

    adsr u_env(clk,rst,ce,gate,aq,dq,sq,rq,adsr_env,state);
    sine_rom #(.FILE(FILE),.AW(12)) u_rom(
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
            pcm<=0; v<=0; valid<=0;
        end else begin
            pitch_product_q<=$signed({1'b0,fcw})*$signed(pitch_bend);
            pitch_base_q<=fcw;
            organ_fcw_q<=pitch_base_q+pitch_delta[31:0];
            v <= {v[3:0],ce};
            valid<=v[4];
            if (ce) begin
                phase <= phase + fcw_eff;
                old_gate <= gate;
                old_timbre <= mode_q;

                // 16/65536 at 51.2 kHz: attack spectrum reaches body in 80 ms.
                if (note_trigger) spectral_age<=0;
                else if ((gate || selected_env!=0) && spectral_age<16'hfff0)
                    spectral_age<=spectral_age+16'd16;
                else if (!gate && selected_env==0) spectral_age<=0;

            end

            // Noise-burst initialization has priority over loop playback.
            if (ce && mode_q==2'd2 && note_trigger) begin
                ks_fill_ptr<=0;
                //ks_lfsr<=16'hace1^KS_DELAY;
                ks_lfsr<=ks_seed;
                ks_noise_z1<=0;
                ks_filling<=1;
                ks_active<=0;
                ks_pending<=0;
                ks_out<=0;
            end else if (ks_filling) begin
                ks_mem[ks_fill_ptr]<=ks_excitation;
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
                if (ce && mode_q==2'd2 && ks_active) begin
                    ks_read<=ks_mem[ks_ptr];
                    ks_read_ptr<=ks_ptr;
                    ks_ptr<=(ks_ptr==KS_DELAY-1) ? 9'd0 : ks_ptr+1'b1;
                    ks_pending<=1;
                end else if (ks_pending) begin
                    ks_mem[ks_read_ptr]<=ks_damped[15:0];
                    ks_z1<=ks_read;
                    ks_out<=ks_read;
                    ks_pending<=0;
                    if (ks_abs<16'd8 && ks_z1_abs<16'd8) begin
                        ks_active<=0;
                        ks_out<=0;
                    end
                end
            end

            if (v[0]) begin
                amp <= tracked_amp[30:15];
                colour <= (mode_q==2'd2 || mode_q==2'd3) ? spectral_age : 16'hffff;
            end
            if (v[1]) begin
                attack_product <= wave_attack*attack_weight;
                body_product <= wave_body*body_weight;
            end
            if (v[2]) wave_mix <= blend_rounded[31:16];
            if (v[3]) prod <= (mode_q==2'd2 ? ks_out :
                              mode_q==2'd3 ? piano_sample : wave_mix)
                              *$signed({1'b0,amp});
            if (v[4]) pcm <= pcm_rounded[31:16];
        end
    end
endmodule
