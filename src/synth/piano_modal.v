// Hybrid signal model: measured modes, note-off damping, broadband transient.
// Shared signed 29x18 multiplier, Q16.12 envelopes; 182 clocks/frame.
module piano_modal #(
    parameter MODE_FILE="rom/piano_modes.hex",
    parameter SINE_FILE="rom/piano_sine.hex",
    parameter integer RELEASE_SAMPLES=31232,
    parameter TRANSIENT_ENABLE=1,
    parameter [15:0] NOISE_SEED=16'hace1
)(
    input clk, input rst, input ce, input enable, input gate,
    input [31:0] fcw,
    output reg signed [15:0] pcm,
    output reg busy
);
    reg [207:0] modes[0:15] /* synthesis syn_romstyle="logic" */;
    reg signed [15:0] sine[0:1023] /* synthesis syn_romstyle="block_rom" */;
    initial begin
        $readmemh(MODE_FILE,modes);
        $readmemh(SINE_FILE,sine);
    end
    reg [31:0] phases[0:15] /* synthesis syn_ramstyle="registers" */;
    reg [27:0] fast[0:15] /* synthesis syn_ramstyle="registers" */;
    reg [27:0] slow[0:15] /* synthesis syn_ramstyle="registers" */;
    reg [15:0] modal_attack[0:15] /* synthesis syn_ramstyle="registers" */;
    reg [3:0] index;
    reg [4:0] state;
    reg old_gate,old_enable,trigger,frame_gate;
    reg [207:0] cfg;
    reg [31:0] frame_fcw,phase_value;
    reg [55:0] frequency_product;
    reg [27:0] ef,es;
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
    wire noise_bit=noise_lfsr[15]^noise_lfsr[13]^noise_lfsr[12]^noise_lfsr[10];
    wire signed [18:0] noise_difference=$signed(noise_lfsr)-$signed(noise_previous);
    wire signed [18:0] noise_next=$signed(noise_lowpass)+
        ((noise_difference-$signed(noise_lowpass))>>>1);
    localparam [31:0] RELEASE_STEP=32'hffff0000/RELEASE_SAMPLES;
    wire [16:0] rate_fast={1'b0,cfg[63:48]}+(frame_gate?17'd0:{1'b0,cfg[167:152]});
    wire [16:0] rate_slow={1'b0,cfg[79:64]}+(frame_gate?17'd0:{1'b0,cfg[167:152]});
    wire [27:0] loss=(mul_result[46:24]==0)?28'd1:{5'd0,mul_result[46:24]};
    wire [28:0] level_sum={1'b0,ef}+{1'b0,es};
    wire [16:0] level={1'b0,level_sum[27:12]};
    wire [16:0] attack_sum={1'b0,ea}+{1'b0,cfg[151:136]};
    wire signed [21:0] next_sum=accumulator+(sample_product>>>15);
    wire signed [46:0] scaled=mul_result>>>16;
    wire new_note=enable && gate && (!old_gate || !old_enable);
    integer j;
    always @(posedge clk) begin
        if(rst) begin
            pcm<=0; busy<=0; state<=0; index<=0;
            old_gate<=0; old_enable<=0; trigger<=0; frame_gate<=0;
            cfg<=0; frame_fcw<=0; phase_value<=0; frequency_product<=0;
            ef<=0; es<=0; ea<=0; level_product<=0; sine_address<=0; sine_value<=0;
            sample_product<=0; accumulator<=0; mul_a<=0; mul_b<=0; mul_result<=0;
            attack<=0; release_level<=0; release_left<=0; frame_gain<=0;
            noise_lfsr<=NOISE_SEED; noise_rate<=0; noise_env<=0;
            noise_previous<=0; noise_lowpass<=0; frame_noise<=0;
            for(j=0;j<16;j=j+1) begin
                phases[j]<=0; fast[j]<=0; slow[j]<=0; modal_attack[j]<=0;
            end
        end else begin
            mul_result<=mul_a*mul_b;
            if(ce) begin
                old_gate<=gate; old_enable<=enable; frame_gate<=gate;
                if(!enable) begin
                    pcm<=0; busy<=0; state<=0;
                    attack<=0; release_level<=0; release_left<=0;
                    noise_env<=0; noise_lowpass<=0; noise_previous<=0; frame_noise<=0;
                end else begin
                    trigger<=new_note; frame_fcw<=fcw;
                    accumulator<=0; index<=0; state<=1; busy<=1;
                    if(new_note) begin
                        attack<=16'd1285; release_level<=32'hffff0000;
                        release_left<=RELEASE_SAMPLES; frame_gain<=16'd1285;
                        noise_lfsr<=NOISE_SEED; noise_previous<=0; noise_lowpass<=0; frame_noise<=0;
                    end else begin
                        noise_lfsr<={noise_lfsr[14:0],noise_bit};
                        noise_previous<=$signed(noise_lfsr); noise_lowpass<=noise_next[17:0];
                        if(noise_lowpass>32767) frame_noise<=16'sh7fff;
                        else if(noise_lowpass< -32768) frame_noise<=16'sh8000;
                        else frame_noise<=noise_lowpass[15:0];
                        if(gate) begin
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
            end else case(state)
                1: begin cfg<=modes[index]; state<=2; end
                2: begin
                    frequency_product<=frame_fcw*cfg[103:80];
                    phase_value<=trigger?cfg[135:104]:phases[index];
                    ef<=trigger?{cfg[23:0],4'd0}:fast[index];
                    es<=trigger?{cfg[47:24],4'd0}:slow[index];
                    ea<=trigger?cfg[151:136]:modal_attack[index];
                    if(index==0) begin
                        if(trigger) noise_env<=TRANSIENT_ENABLE?{cfg[183:168],8'd0}:24'd0;
                        noise_rate<=cfg[199:184];
                    end
                    state<=3;
                end
                3: begin
                    phases[index]<=phase_value+frequency_product[47:16];
                    sine_address<=phase_value[31:22];
                    mul_a<=$signed({1'b0,ef}); mul_b<=$signed({1'b0,rate_fast}); state<=4;
                end
                4: begin
                    sine_value<=sine[sine_address];
                    mul_a<=$signed({1'b0,es}); mul_b<=$signed({1'b0,rate_slow}); state<=5;
                end
                5: begin
                    fast[index]<=(frame_gain==0 || ef<512 || loss>=ef)?28'd0:ef-loss;
                    modal_attack[index]<=attack_sum[16]?16'hffff:attack_sum[15:0];
                    mul_a<=$signed({1'b0,level}); mul_b<=$signed({2'b0,ea}); state<=6;
                end
                6: begin
                    slow[index]<=(frame_gain==0 || es<512 || loss>=es)?28'd0:es-loss;
                    state<=7;
                end
                7: begin level_product<=mul_result[32:0]; state<=8; end
                8: begin
                    mul_a<=sine_value; mul_b<=$signed({2'b0,level_product[31:16]}); state<=9;
                end
                9: state<=10;
                10: begin sample_product<=mul_result[32:0]; state<=11; end
                11: begin
                    accumulator<=next_sum;
                    if(index==15) begin
                        mul_a<=frame_noise; mul_b<=$signed({2'b0,noise_env[23:8]}); state<=12;
                    end else begin index<=index+1'b1; state<=1; end
                end
                12: state<=13;
                13: begin
                    accumulator<=accumulator+(mul_result>>>16);
                    mul_a<=$signed({1'b0,noise_env}); mul_b<=$signed({2'b0,noise_rate}); state<=14;
                end
                14: state<=15;
                15: begin
                    noise_env<=(frame_gain==0 || noise_env<32 || loss>=noise_env)?24'd0:noise_env-loss;
                    mul_a<=accumulator; mul_b<=$signed({2'b0,frame_gain}); state<=16;
                end
                16: state<=17;
                17: begin
                    if(scaled>32767) pcm<=16'sh7fff;
                    else if(scaled< -32768) pcm<=16'sh8000;
                    else pcm<=scaled[15:0];
                    state<=0; busy<=0;
                end
                default: ;
            endcase
        end
    end
endmodule
